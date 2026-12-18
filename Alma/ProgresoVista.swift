import BackgroundTasks
import SwiftUI
import UIKit

extension Notification.Name {
    /// alma://progreso[?id=…] (un toque en la isla o un enlace): la pantalla Progreso de cada pedido.
    static let abrirProgreso = Notification.Name("alma.progreso.abrir")
}

/// Progreso de cada pedido en la app (Juan, 17-dic-2026; Hub Decisión 100). Lo mismo que alma/progreso.html, nativo:
///   · La lista: cada pedido con su línea de tiempo, donde cada punto es el mini universo del de Los 4 que hace esa etapa
///     (Coordinador recibe, analiza y te pregunta · Buscador construye · Revisor prueba y repara · Navegador une y lo lleva
///     a tu app). La etapa la calcula el Hub (apps-script/progreso.js, una sola función); aquí solo se pinta.
///   · Fijar en la Isla: el botón de cada pedido (progreso_fijar). Los fijados viven en el Hub: se ven en la isla de la app
///     del Hub, en la Actividad en vivo «progreso» (IslaActividades) y en todos los aparatos.
///   · Con la app cerrada: la tarea de fondo (BGAppRefresh, iOS decide cuándo, desde 15 min) pide los fijados y pone al día
///     la Actividad; el completado se quita solo una hora después de llegar a tu app (lo decide el Hub, quitar_en).
@MainActor
final class ProgresoPedidos: ObservableObject {
    static let shared = ProgresoPedidos()
    typealias P = ProgresoReglas

    @Published private(set) var lista: P.Lista?
    @Published private(set) var cargando = false
    @Published var aviso: String?
    /// Los fijados que manda el Hub (también sin la lista entera) y los roles de la línea.
    private(set) var fijados: [P.Fijado] = []
    private var lineaRoles: [Int] = []

    /// El número de esta compilación (TestFlight): el Hub sabe así si el cambio ya está «En tu app».
    static var build: Int { Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0 }

    // MARK: - La tarea de fondo

    /// Desde didFinishLaunching (RespuestaSiri): iOS exige registrar la tarea antes de que termine de abrir.
    nonisolated static func registrar() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: ProgresoReglas.tareaFondo, using: nil) { t in
            guard let r = t as? BGAppRefreshTask else { t.setTaskCompleted(success: false); return }
            Task { @MainActor in ProgresoPedidos.shared.deFondo(r) }
        }
    }

    /// Pide la próxima vuelta solo si hay fijados vivos (sin ellos, nada corre de fondo).
    func programarFondo() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: P.tareaFondo)
        guard !P.vivos(fijados, ahora: Date()).isEmpty else { return }
        let q = BGAppRefreshTaskRequest(identifier: P.tareaFondo)
        q.earliestBeginDate = Date().addingTimeInterval(P.fondoCada)
        do { try BGTaskScheduler.shared.submit(q) } catch { print("Progreso de fondo: iOS no aceptó la tarea: \(error)") }
    }

    private func deFondo(_ t: BGAppRefreshTask) {
        var cerrada = false
        let cerrar: (Bool) -> Void = { ok in
            guard !cerrada else { return }
            cerrada = true
            t.setTaskCompleted(success: ok)
        }
        t.expirationHandler = { DispatchQueue.main.async { cerrar(false) } }
        cargar(soloFijados: true) { [weak self] ok in
            self?.programarFondo()
            // La Actividad se cambia con un Task: se le da un momento antes de avisarle a iOS que terminó.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cerrar(ok) }
        }
    }

    // MARK: - Lo que se le pide al Hub

    /// La lista (o solo los fijados, para la isla). Al llegar, la Actividad en vivo se pone al día.
    func cargar(soloFijados: Bool = false, _ fin: ((Bool) -> Void)? = nil) {
        if !soloFijados { cargando = true }
        hub(["action": "progreso_lista", "solo_fijados": soloFijados, "build": Self.build]) { [weak self] j in
            guard let self else { return }
            if !soloFijados { self.cargando = false }
            guard let l = P.leer(j) else {
                if !soloFijados { self.aviso = (j?["error"] as? String) ?? "No pude traer el progreso. Revisa la conexión." }
                fin?(false); return
            }
            if !soloFijados { self.lista = l; self.aviso = nil }
            else if var x = self.lista {
                // Solo los fijados: se ponen al día ellos y sus pedidos en la lista que ya estaba.
                let porId = Dictionary(l.pedidos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                x.pedidos = x.pedidos.map { p in var q = porId[p.id] ?? p; q.fijado = l.fijados.contains { $0.id == p.id }; return q }
                x.fijados = l.fijados
                self.lista = x
            }
            self.fijados = l.fijados
            self.lineaRoles = P.lineaRoles(l)
            IslaActividades.shared.progreso(self.fijados, linea: self.lineaRoles)
            self.revisarPorVer()
            fin?(true)
        }
    }

    /// El botón Fijar · Soltar de un pedido.
    func fijar(_ id: String, _ si: Bool) {
        hub(["action": "progreso_fijar", "id": id, "fijar": si]) { [weak self] j in
            guard let self else { return }
            if j?["ok"] as? Bool == true { self.cargar() } else { self.aviso = (j?["error"] as? String) ?? "No pude fijarlo. Inténtalo otra vez." }
        }
    }

    /// Un toque en la isla o un enlace con id: si ya está en tu app, cuenta como revisado y se quita de la isla. Con la app
    /// recién abierta los fijados todavía no llegaron: se revisa cuando lleguen.
    func abrir(_ id: String?) {
        porVer = id
        revisarPorVer()
    }
    private var porVer: String?
    private func revisarPorVer() {
        guard let id = porVer, !fijados.isEmpty else { return }
        porVer = nil
        guard let f = fijados.first(where: { $0.id == id }), case .visto = P.toque(f) else { return }
        hub(["action": "progreso_visto", "id": id]) { [weak self] _ in self?.cargar(soloFijados: true) }
    }

    private func hub(_ cuerpo: [String: Any], _ fin: @escaping ([String: Any]?) -> Void) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            DispatchQueue.main.async { fin(nil) }; return
        }
        var b = cuerpo; b["hub"] = 1; b["token"] = token; b["session"] = sesion
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 25
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        URLSession.shared.dataTask(with: r) { d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { fin(j) }
        }.resume()
    }
}

// MARK: - La pantalla

/// La hoja de la pantalla (ContentView): se abre con alma://progreso[?id=…] (AlmaApp.abrirEnlace) y baja la llamada.
struct ProgresoHoja: ViewModifier {
    @Binding var llamadaOculta: Bool
    @State private var abierta = false
    @State private var id: String? = nil

    func body(content: Content) -> some View {
        content
            .background { Color.clear.sheet(isPresented: $abierta) { ProgresoVista(abrir: id).presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirProgreso)) { n in
                id = n.userInfo?["id"] as? String; llamadaOculta = true; abierta = true
            }
            .onChange(of: abierta) { _, a in PantallasEncima.shared.poner("progreso", a) }   // tapa el inicio (Hub Decisión 134, IslaTapada)
    }
}

/// La pantalla (alma://progreso): Los 4 y lo que hace cada uno arriba; abajo cada pedido con su línea y su botón Fijar.
struct ProgresoVista: View {
    var abrir: String?
    @ObservedObject private var p = ProgresoPedidos.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.colorScheme) private var esquema
    @State private var abierto: String? = nil
    private let reloj = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private var fondo: UInt32 { esquema == .dark ? TemaReglas.avisoOscuro : TemaReglas.fondo }

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        NavigationStack {
            ScrollViewReader { lector in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        leyenda(t)
                        if let a = p.aviso {
                            Text(a).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.acento)
                        }
                        if let l = p.lista {
                            if l.pedidos.isEmpty {
                                Text("No hay pedidos en camino.").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave).padding(.top, 24)
                            }
                            ForEach(l.pedidos) { x in
                                FilaProgreso(x: x, linea: P.lineaRoles(l), abierta: abierto == x.id, max: l.max,
                                             fijados: l.fijados.count, fondo: fondo) {
                                    withAnimation(.easeInOut(duration: 0.25)) { abierto = abierto == x.id ? nil : x.id }
                                } fijar: { si in p.fijar(x.id, si) }
                                .id(x.id)
                            }
                        } else if p.cargando {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: p.lista?.pedidos.count ?? 0) { _, _ in
                    if let id = abrir, p.lista?.pedidos.contains(where: { $0.id == id }) == true {
                        abierto = id
                        withAnimation { lector.scrollTo(id, anchor: .center) }
                    }
                }
            }
            .background(Tema.color(fondo).ignoresSafeArea())
            .navigationTitle("Progreso de cada pedido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { p.cargar() } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Actualizar")
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Listo") { cerrar() } }
            }
        }
        .onAppear { p.abrir(abrir); p.cargar() }
        .onReceive(reloj) { _ in p.cargar() }
    }

    private typealias P = ProgresoReglas

    /// Los 4 y lo que hace cada uno (la misma leyenda que alma/progreso.html).
    private func leyenda(_ t: Tema.Tintas) -> some View {
        let hace = ["recibe, analiza y te pregunta", "construye", "une y lo lleva a tu app", "prueba y repara"]
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
            ForEach(Array(SesionesReglas.Rol.allCases.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    PuntoProgreso(i: i, lado: 26, vivo: false, claro: esquema != .dark)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.nombre).font(Tema.letra(TemaReglas.etiqueta, .seminegrita)).foregroundStyle(t.principal)
                        Text(hace[i]).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).lineLimit(2)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Un pedido: su nombre, la etapa de ahora (quién y qué), la línea de 7 puntos y el botón Fijar. Al tocarlo, su historia
/// con la hora de cada etapa y los enlaces a sus cambios.
private struct FilaProgreso: View {
    let x: ProgresoReglas.Pedido
    let linea: [Int]
    let abierta: Bool
    let max: Int
    let fijados: Int
    let fondo: UInt32
    let tocar: () -> Void
    let fijar: (Bool) -> Void
    @Environment(\.colorScheme) private var esquema

    private func rol(_ i: Int) -> Int { i >= 0 && i < linea.count ? Swift.max(0, Swift.min(3, linea[i])) : 0 }

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        let e = x.etapa, quien = ProgresoReglas.rolIndice(e.rol)
        let acento = e.tono == "decision" ? TemaReglas.coral : LosCuatroIsla.colores[quien]
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(x.nombre.isEmpty ? x.corto : x.nombre).font(Tema.letra(TemaReglas.subtitulo)).foregroundStyle(t.principal).lineLimit(2)
                    Text("\(e.quien) · \(e.t)").font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Tema.acento(acento, sobre: fondo))
                    if !e.frase.isEmpty { Text(e.frase).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).lineLimit(abierta ? nil : 2) }
                }
                Spacer(minLength: 4)
                Button { fijar(!x.fijado) } label: {
                    Image(systemName: x.fijado ? "pin.fill" : "pin").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(x.fijado ? t.acento : t.suave)
                        .frame(width: 44, height: 44)
                }
                .disabled(!x.fijado && fijados >= max && max > 0)
                .accessibilityLabel(x.fijado ? "Soltar de la Isla" : "Fijar en la Isla")
            }
            pista
            if abierta { historia(t) }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tema.color(fondo == TemaReglas.fondo ? 0xFFFFFF : 0x2A2928)))
        .contentShape(Rectangle())
        .onTapGesture(perform: tocar)
        .accessibilityAddTraits(.isButton)
    }

    /// Los 7 puntos: los que pasaron, quietos; el de ahora, grande y moviéndose; los que vienen, un aro tenue. En un desvío
    /// (chocó, adaptando, reintentando) el de ahora va abajo, en el lazo.
    private var pista: some View {
        let e = x.etapa, q = ProgresoReglas.puntos(n: e.n, hecho: e.hecho, desvio: e.desvio), quien = ProgresoReglas.rolIndice(e.rol)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                ForEach(0 ..< 7, id: \.self) { i in
                    Group {
                        switch q[i] {
                        case .hecho: PuntoProgreso(i: rol(i), lado: 18, vivo: false, claro: esquema != .dark)
                        case .ahora: PuntoProgreso(i: quien, lado: 34, vivo: true, claro: esquema != .dark)
                        case .futuro: Circle().stroke(Tema.color(LosCuatroIsla.claros[rol(i)]), lineWidth: 1.5).frame(width: 10, height: 10)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                }
            }
            if e.desvio && !e.hecho {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tema.acento(0xF2A93B, sobre: fondo))
                    PuntoProgreso(i: quien, lado: 28, vivo: true, claro: esquema != .dark)
                    Text(e.t).font(Tema.letra(TemaReglas.nota, .medio)).foregroundStyle(Tema.acento(0xF2A93B, sobre: fondo))
                }
                .padding(.leading, CGFloat(Swift.max(0, e.n)) * 40)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Etapa \(Swift.min(7, e.n + 1)) de 7: \(e.t), la hace \(e.quien)")
    }

    /// La hora en 12 horas como en todo Alma (SesionesReglas.hora12, el SAHora.texto del Hub); otro día, con su fecha.
    private func cuando(_ d: Date) -> String {
        let h = SesionesReglas.hora12(d.timeIntervalSince1970 * 1000)
        guard !Calendar.current.isDateInToday(d) else { return h }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es"); f.setLocalizedDateFormatFromTemplate("d MMM")
        return f.string(from: d) + " · " + h
    }

    private func historia(_ t: Tema.Tintas) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(x.log.reversed().enumerated()), id: \.offset) { _, paso in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(cuando(paso.ts)).font(Tema.letra(TemaReglas.etiqueta)).foregroundStyle(t.suave).lineLimit(1).frame(width: 122, alignment: .leading)
                    Text(paso.t.isEmpty ? paso.frase : paso.t).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.principal)
                }
            }
            ForEach(x.prs, id: \.self) { s in
                if let u = URL(string: s) {
                    Link(destination: u) {
                        Label(u.pathComponents.suffix(3).joined(separator: " "), systemImage: "arrow.up.right.square")
                            .font(Tema.letra(TemaReglas.nota, .medio)).foregroundStyle(t.acento)
                    }
                }
            }
        }
        .padding(.top, 4)
    }
}

/// Uno de Los 4 como punto de la línea: el mismo mini universo de siempre (LosCuatroIsla.punto). Quieto si ya pasó o en la
/// leyenda (sin reloj); el de ahora con su reloj (en pausa con «Reducir movimiento»).
struct PuntoProgreso: View {
    let i: Int
    var lado: CGFloat
    var vivo: Bool
    var claro = true
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        Group {
            if vivo {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
                    lienzo(t: ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600), quieto: quieto)
                }
            } else {
                lienzo(t: 0, quieto: true)
            }
        }
        .frame(width: lado, height: lado)
        .accessibilityHidden(true)
    }

    private func lienzo(t: Double, quieto: Bool) -> some View {
        Canvas { gc, size in
            let radio = Double(min(size.width, size.height)) / 2
            let rad = radio / (LosCuatroIslaReglas.Chispa.lado * LosCuatroIslaReglas.Chispa.porRadio)
            LosCuatroIsla.punto(&gc, max(0, min(3, i)), en: CGPoint(x: size.width / 2, y: size.height / 2),
                                escala: rad / (5.5 * LosCuatroIslaReglas.Num.tamano), claro: claro, t: t, quieto: quieto, grande: vivo)
        }
    }
}
