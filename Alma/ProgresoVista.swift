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

    /// Al abrir, la copia de la última vez (solo la forma; Hub Decisión 195) mientras llega lo fresco.
    @Published private(set) var lista: P.Lista? = ProgresoPedidos.copiaLeer()
    @Published private(set) var cargando = false
    @Published var aviso: String?
    /// Lo elegido A · B · C que espera en el aparato hasta el ok del Hub (Hub Decisión 137): nunca se pierde ni se desmarca.
    @Published private(set) var elegidas: [P.Elegida] = ProgresoPedidos.elegidasLeer()
    private static let elegidasClave = "progreso.elegidas"
    private var mandandoElegidas = Set<String>()
    /// «Ya lo hice» que espera en el aparato hasta el recibo del Hub (Hub Decisión 195): la hoja ya lo muestra hecho.
    @Published private(set) var hechos: [P.Hecho] = ProgresoPedidos.hechosLeer()
    /// Los que el Hub dijo que no (acción → por qué): su hoja vuelve el botón y lo dice, una vez.
    @Published var noLlegaron: [String: String] = [:]
    private static let hechosClave = "progreso.hechos"
    private static let copiaClave = "progreso.copia"
    private var mandandoHechos = Set<String>()
    /// El número de la última carga de la lista: una respuesta vieja (de una carga anterior) se ignora.
    private var nCarga = 0
    /// Los fijados que manda el Hub (también sin la lista entera) y los roles de la línea.
    private(set) var fijados: [P.Fijado] = []
    private var lineaRoles: [Int] = []

    /// El número de esta compilación (TestFlight): el Hub sabe así si el cambio ya está «En tu app».
    static var build: Int { Int((Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "").prefix { $0 != "." }) ?? 0 }   // la versión especial es 1281.1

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
        if !soloFijados { cargando = true; vaciarElegidas(); vaciarHechos(); nCarga += 1 }
        let mio = nCarga
        hub(["action": "progreso_lista", "solo_fijados": soloFijados, "build": Self.build]) { [weak self] j in
            guard let self else { return }
            // Una sola carga cuenta: la última. Si salió otra después, esta respuesta es vieja y no pisa nada.
            guard soloFijados || mio == self.nCarga else { fin?(false); return }
            if !soloFijados { self.cargando = false }
            guard let l = P.leer(j) else {
                if !soloFijados { self.aviso = (j?["error"] as? String) ?? "No pude traer el progreso. Revisa la conexión." }
                fin?(false); return
            }
            if !soloFijados {
                self.lista = l; self.aviso = nil
                self.copiaGuardar(l)
                let podadas = P.podar(self.elegidas, lista: l)
                if podadas != self.elegidas { self.elegidas = podadas; self.guardarElegidas() }
            }
            else if var x = self.lista, !x.copia {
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

    /// Decidir ahí mismo (Hub Decisión 143): manda lo que armó ProgresoReglas.cuerpo (pruebaElegir, pendienteResponder o
    /// pendienteResolver, los caminos de siempre) y, al guardarse, trae la lista otra vez.
    func actuar(_ cuerpo: [String: Any], _ fin: @escaping (Bool, String?) -> Void) {
        hub(cuerpo) { [weak self] j in
            let ok = j?["ok"] as? Bool == true
            fin(ok, ok ? nil : (j?["error"] as? String) ?? "No pude guardarlo. Inténtalo otra vez.")
            if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.cargar() } }
        }
    }

    /// Elegir A · B · C: se guarda primero en el aparato (con su cid y su hora) y sale sola; reintenta en cada carga hasta
    /// que el Hub dice ok. La marca no espera al Hub y no se quita nunca.
    func elegir(_ x: P.Elegida) {
        elegidas = P.encolar(elegidas, x)
        guardarElegidas()
        vaciarElegidas()
    }
    private func vaciarElegidas() {
        for x in P.porMandar(elegidas) where !mandandoElegidas.contains(x.cid) {
            mandandoElegidas.insert(x.cid)
            hub(P.cuerpo(de: x)) { [weak self] j in
                guard let self else { return }
                self.mandandoElegidas.remove(x.cid)
                // Con ok se anota que llegó y la marca se queda (se va sola cuando el Hub ya no ofrece ese grupo, P.podar);
                // un rechazo definitivo sale de la cola; si no, espera a la próxima carga.
                if j?["ok"] as? Bool == true { self.elegidas = P.llego(self.elegidas, cid: x.cid) }
                else if j?["definitivo"] as? Bool == true { self.elegidas.removeAll { $0.cid == x.cid } }
                else { return }
                self.guardarElegidas()
            }
        }
    }
    private static func elegidasLeer() -> [P.Elegida] {
        guard let d = UserDefaults.standard.data(forKey: elegidasClave) else { return [] }
        return (try? JSONDecoder().decode([P.Elegida].self, from: d)) ?? []
    }
    private func guardarElegidas() {
        if let d = try? JSONEncoder().encode(elegidas) { UserDefaults.standard.set(d, forKey: Self.elegidasClave) }
    }

    // MARK: - Al instante (Hub Decisión 195)

    /// «Ya lo hice» sin esperar: se anota aquí, la hoja lo muestra hecho en el acto y sale solo (sin señal, en la próxima
    /// carga). false si no se pudo anotar (sin sesión): la hoja espera al Hub como antes.
    func yaLoHice(_ a: P.Accion) -> Bool {
        guard let yo = Self.yo(), let x = P.hecho(a, cid: UUID().uuidString, creada: Int(Date().timeIntervalSince1970 * 1000), de: yo) else { return false }
        noLlegaron[a.id] = nil
        hechos = P.encolar(hechos, x)
        guardarHechos()
        vaciarHechos()
        return true
    }
    private func vaciarHechos() {
        let v = P.vencidos(hechos, ahora: Date())
        if !v.vencidos.isEmpty {
            hechos = v.siguen; guardarHechos()
            for x in v.vencidos { noLlegaron[x.id] = "Pasó un día sin poder anotarlo: tócalo otra vez." }
        }
        for x in P.porMandar(hechos, de: Self.yo() ?? "") where !mandandoHechos.contains(x.cid) {
            mandandoHechos.insert(x.cid)
            hub(P.cuerpo(de: x)) { [weak self] j in
                guard let self else { return }
                self.mandandoHechos.remove(x.cid)
                switch P.recibo(j) {
                case .espera: return
                case .llego:
                    self.hechos.removeAll { $0.cid == x.cid }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.cargar() }
                case .no(let e):
                    self.hechos.removeAll { $0.cid == x.cid }
                    self.noLlegaron[x.id] = e
                }
                self.guardarHechos()
            }
        }
    }
    private static func hechosLeer() -> [P.Hecho] {
        guard let d = UserDefaults.standard.data(forKey: hechosClave) else { return [] }
        return (try? JSONDecoder().decode([P.Hecho].self, from: d)) ?? []
    }
    private func guardarHechos() {
        if let d = try? JSONEncoder().encode(hechos) { UserDefaults.standard.set(d, forKey: Self.hechosClave) }
    }

    /// La última pantalla: la forma de la lista (ProgresoReglas.copia), de este usuario y de menos de 24 h.
    private static func copiaLeer() -> P.Lista? {
        guard let yo = yo() else { return nil }
        return P.deCopia(UserDefaults.standard.data(forKey: copiaClave), de: yo, ahora: Date())
    }
    private func copiaGuardar(_ l: P.Lista) {
        guard let yo = Self.yo(), let d = P.copia(l, de: yo, ahora: Date()) else { return }
        UserDefaults.standard.set(d, forKey: Self.copiaClave)
    }
    /// Cerrar sesión: la copia de la última vez se borra de verdad. Los «Ya lo hice» en espera se quedan: son de su dueño y
    /// solo salen con su sesión (ProgresoReglas.porMandar).
    func salir() {
        UserDefaults.standard.removeObject(forKey: Self.copiaClave)
        if lista?.copia == true { lista = nil }
    }
    /// El usuario de la sesión (correo), o nil sin sesión.
    private static func yo() -> String? {
        let e = ModoCalle.correoDeSesion()?.lowercased() ?? ""
        return e.isEmpty ? nil : e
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
            .onChange(of: abierta) { _, a in PantallasEncima.shared.poner("progreso", a) }   // tapa el inicio (Hub Decisión 142, IslaTapada)
    }
}

/// La pantalla (alma://progreso), por secciones (Juan, 18-dic-2026; eligió B · Secciones; Hub Decisión 143): arriba el
/// resumen y los filtros (filtran de verdad); luego «Trabajando ahora» con sus lugares, «En cola» con su turno, «Te espera»,
/// «Frenadas» con su motivo y «Listas», cada cabecera fija al bajar. Al tocar un pedido, su hoja deja decidir ahí mismo.
/// La sección, el lugar, el turno y lo que se puede hacer los manda el Hub; nada de GitHub a la vista (va al reporte
/// «Cambios por pedido» del Centro de mando).
struct ProgresoVista: View {
    var abrir: String?
    @ObservedObject private var p = ProgresoPedidos.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.colorScheme) private var esquema
    @State private var filtro = "todas"
    @State private var detalle: P.Pedido? = nil
    @State private var abrirPendiente: String? = nil
    @Environment(\.accessibilityReduceMotion) private var quieto
    @Environment(\.verticalSizeClass) private var alto
    private let reloj = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private typealias P = ProgresoReglas
    private var fondo: UInt32 { esquema == .dark ? TemaReglas.avisoOscuro : TemaReglas.fondo }

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8, pinnedViews: [.sectionHeaders]) {
                    if let l = p.lista {
                        if let a = p.aviso {
                            Text(a).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.acento)
                        } else if l.copia {
                            // La última pantalla (Hub Decisión 195): la forma de la última vez, dicho, hasta que llega lo fresco.
                            Text("actualizando…").font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).accessibilityLabel("Lo de la última vez, actualizando")
                        }
                        contenido(l, t)
                    } else if let a = p.aviso, !p.cargando {
                        // Sin nada que mostrar: el error y un botón para volver a intentar.
                        VStack(spacing: 10) {
                            Text("No pude traer el progreso").font(Tema.letra(TemaReglas.subtitulo)).foregroundStyle(t.principal)
                            Text(a).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).multilineTextAlignment(.center)
                            Button("Intentar de nuevo") { p.cargar() }.buttonStyle(.borderedProminent).tint(t.principal).clipShape(Capsule())
                        }
                        .frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        // Cargando: tres filas fantasma (el esqueleto de siempre), no una rueda sola.
                        ForEach(0 ..< 3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.suave.opacity(0.1)).frame(height: 64)
                        }
                        .padding(.top, 12)
                        .accessibilityLabel("Cargando el progreso")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 120)   // el mismo lugar que deja la roca de Alma abajo: la última fila no queda debajo
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let l = p.lista { cabecera(l, t) }
            }
            .background(Tema.color(fondo).ignoresSafeArea())
            .navigationTitle("Progreso de cada pedido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cerrar") { cerrar() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { p.cargar() } label: {
                        Image(systemName: "arrow.clockwise").rotationEffect(.degrees(p.cargando && !quieto ? 360 : 0))
                            .animation(p.cargando && !quieto ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: p.cargando)
                    }
                    .accessibilityLabel("Actualizar")
                }
            }
            .sheet(item: $detalle) { x in
                ProgresoDetalle(id: x.id, fondo: fondo).presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
            }
        }
        .onAppear { abrirPendiente = abrir; p.abrir(abrir); p.cargar() }
        .onReceive(reloj) { _ in p.cargar() }
        .onChange(of: "\(p.lista?.copia ?? true)·\(p.lista?.pedidos.count ?? 0)") { _, _ in
            if let id = abrirPendiente, let x = p.lista?.pedidos.first(where: { $0.id == id }) { abrirPendiente = nil; detalle = x }
        }
    }

    /// El resumen y los filtros: fijos arriba (safeAreaInset), fuera de la lista. «N te esperan» abre el filtro Te espera.
    /// Acostado (alto compacto), el resumen va en la misma fila que los filtros: la lista conserva su lugar.
    private func cabecera(_ l: P.Lista, _ t: Tema.Tintas) -> some View {
        let n = P.cuenta(l), espera = (n["decision"] ?? 0) > 0
        let resumen = Button {
            if espera { withAnimation(quieto ? nil : .easeInOut(duration: 0.2)) { filtro = "decision" } }
        } label: {
            Text(P.resumen(l)).font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(espera ? color("decision", t) : t.suave)
                .underline(espera).lineLimit(1).frame(minHeight: 32)
        }
        .buttonStyle(.plain).disabled(!espera)
        .accessibilityHint(espera ? "Muestra solo lo que te espera" : "")
        let chips = ForEach(["todas"] + l.grupos, id: \.self) { g in
            let si = filtro == g
            Button {
                withAnimation(quieto ? nil : .easeInOut(duration: 0.2)) { filtro = (si && g != "todas") ? "todas" : g }
            } label: {
                HStack(spacing: 5) {
                    if g != "todas" { Circle().fill(color(g, t)).frame(width: 7, height: 7) }
                    Text(P.filtroNombre(g)).font(Tema.letra(TemaReglas.nota, .seminegrita))
                    Text("\(g == "todas" ? l.pedidos.count : n[g] ?? 0)").font(Tema.letra(TemaReglas.nota, .negrita))
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(si ? Color.white : t.principal)
                .background(Capsule().fill(si ? Tema.color(TemaReglas.tinta) : Tema.color(tarjeta)))
                .overlay(Capsule().stroke(t.suave.opacity(si ? 0 : 0.25), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(si ? .isSelected : [])
        }
        return VStack(alignment: .leading, spacing: 6) {
            if alto != .compact { resumen.padding(.horizontal, 16) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if alto == .compact { resumen.padding(.trailing, 6) }
                    chips
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, alto == .compact ? 2 : 4).padding(.bottom, alto == .compact ? 4 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.color(fondo).ignoresSafeArea(edges: .horizontal))
        .overlay(alignment: .bottom) { Rectangle().fill(t.suave.opacity(0.15)).frame(height: 1) }
    }

    /// Cada sección con su propia cabecera fija al bajar (Section con pinnedViews).
    @ViewBuilder private func contenido(_ l: P.Lista, _ t: Tema.Tintas) -> some View {
        if l.pedidos.isEmpty {
            Text("Nada en curso. Cuando me pidas algo, aquí ves en qué va.").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave).padding(.top, 24)
        }
        ForEach(P.secciones(l, filtro: filtro), id: \.grupo) { s in
            Section {
                if s.pedidos.isEmpty {
                    vacio(vacioDe(s.grupo), t)
                }
                ForEach(s.pedidos) { x in
                    FilaProgreso(x: x, linea: P.lineaRoles(l), fondo: fondo, tarjeta: tarjeta, color: color(x.grupo, t), copia: l.copia) { detalle = x }
                }
                if s.grupo == "trabajando" {
                    ForEach(0 ..< P.libres(l), id: \.self) { k in
                        vacio("Lugar \(l.usados + k + 1) libre" + ((P.cuenta(l)["cola"] ?? 0) > 0 ? ": entra el turno 1 de la cola" : ""), t)
                    }
                }
            } header: {
                HStack {
                    Text(P.seccion(s.grupo).uppercased()).font(Tema.letra(TemaReglas.etiqueta, .negrita)).tracking(1.2).foregroundStyle(s.grupo == "cola" ? t.suave : s.grupo == "trabajando" ? t.principal : color(s.grupo, t))
                    Spacer()
                    Text(s.grupo == "trabajando" ? "\(l.usados) de \(l.lugares) lugares" : "\(s.pedidos.count)")
                        .font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
                }
                .padding(.top, 14).padding(.bottom, 6).padding(.horizontal, 2)
                .background(Tema.color(fondo))
            }
        }
    }

    private func vacio(_ s: String, _ t: Tema.Tintas) -> some View {
        Text(s).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).frame(maxWidth: .infinity).padding(12)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(t.suave.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
    }
    private func vacioDe(_ g: String) -> String {
        ["trabajando": "Nadie trabaja ahora", "cola": "No hay nada en cola", "decision": "Nada te espera: todo sigue solo", "frenada": "Nada frenado", "lista": "Nada listo todavía"][g] ?? ""
    }
    private var tarjeta: UInt32 { fondo == TemaReglas.fondo ? 0xFFFFFF : 0x2A2928 }
    /// El color de cada sección (lila te espera, rojo frenada, verde lista; lo que trabaja con el acento).
    private func color(_ g: String, _ t: Tema.Tintas) -> Color {
        switch g {
        case "decision": return Tema.acento(0x5E4B8B, sobre: fondo)
        case "frenada": return Tema.acento(0xB03A2E, sobre: fondo)
        case "lista": return Tema.acento(0x3D6B52, sobre: fondo)
        case "cola": return t.suave
        default: return t.acento
        }
    }
}

/// Un pedido en su sección: su chispa (o su turno en la cola), el nombre, qué pasa y su botón (Decidir, Turno…). Los que
/// trabajan llevan su línea de 7 puntos con Los 4.
private struct FilaProgreso: View {
    let x: ProgresoReglas.Pedido
    let linea: [Int]
    let fondo: UInt32
    let tarjeta: UInt32
    let color: Color
    /// Una fila de la copia de la última vez (Hub Decisión 195): el nombre y lo que pasa van como rayas y no se toca.
    var copia = false
    let tocar: () -> Void
    @Environment(\.colorScheme) private var esquema
    /// Con letra de accesibilidad grande, la fila se acomoda en columna y los textos usan dos renglones.
    @Environment(\.dynamicTypeSize) private var letra
    @ScaledMetric(relativeTo: .body) private var circulo: CGFloat = 28

    private func rol(_ i: Int) -> Int { i >= 0 && i < linea.count ? Swift.max(0, Swift.min(3, linea[i])) : 0 }
    private var sub: String {
        let e = x.etapa
        switch x.grupo {
        case "trabajando": return e.frase.isEmpty ? "\(e.quien) · \(e.t)" : "\(e.quien) · \(e.frase)"   // la etapa ya se ve en la línea
        case "cola": return x.turno <= 1 ? "Entra al siguiente lugar libre" : "Después del turno \(x.turno - 1)"
        case "decision": return x.accion?.pregunta.isEmpty == false ? x.accion!.pregunta : e.frase
        case "frenada": return x.motivo.isEmpty ? e.frase : x.motivo
        default: return e.frase
        }
    }
    private var boton: String {
        switch x.grupo {
        case "decision": return x.accion?.tipo == "esfera" ? "Ver" : "Decidir"
        case "frenada": return x.accion?.tipo == "hecho" ? "Destrabar" : x.accion?.tipo == "reintentar" ? "Reintentar" : "Ver por qué"
        case "lista": return "Listo"
        default: return ""
        }
    }

    var body: some View {
        let t = Tema.tintas(sobre: fondo), quien = ProgresoReglas.rolIndice(x.etapa.rol), lila = x.grupo == "decision"
        Button(action: tocar) {
            let grande = letra.isAccessibilitySize
            let capa = grande ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            capa {
                if x.grupo == "cola" {
                    Text("\(x.turno)").font(Tema.letra(TemaReglas.nota, .negrita)).foregroundStyle(t.suave)
                        .frame(width: circulo, height: circulo).background(Circle().fill(t.suave.opacity(0.12)))
                } else {
                    // Quieta: en lo que trabaja, el que se mueve es el punto de ahora de su línea (una sola chispa viva por fila).
                    PuntoProgreso(i: quien, lado: circulo, vivo: false, claro: esquema != .dark)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if copia {
                        Capsule().fill(t.principal.opacity(0.14)).frame(width: 150, height: 12).padding(.vertical, 4)
                        Capsule().fill(t.suave.opacity(0.12)).frame(width: 100, height: 9).padding(.vertical, 3)
                    } else {
                        Text(x.nombre.isEmpty ? x.corto : x.nombre).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal).lineLimit(grande ? 2 : 1)
                        Text(sub).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).lineLimit(grande ? 2 : 1)
                    }
                    if let tr = x.tramite { LineaTramite(t: tr, fondo: tarjeta, claro: esquema != .dark, vivo: x.grupo == "trabajando") } else if x.grupo == "trabajando" { pista }
                }
                if !grande { Spacer(minLength: 4) }
                if !boton.isEmpty && !copia {
                    Text(boton).font(Tema.letra(TemaReglas.nota, .negrita))
                        .foregroundStyle(lila ? Color.white : color)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(lila ? color : color.opacity(0.12)))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(lila ? color.opacity(0.1) : Tema.color(tarjeta)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(lila ? color.opacity(0.3) : t.suave.opacity(0.15), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(copia)
        .opacity(copia ? 0.6 : 1)
        .accessibilityLabel(copia ? "\(ProgresoReglas.seccion(x.grupo)), actualizando" : "\(x.nombre). \(ProgresoReglas.seccion(x.grupo)). \(sub)")
    }

    /// Los 7 puntos, chicos: los que pasaron, quietos; el de ahora, moviéndose; los que vienen, un aro tenue.
    private var pista: some View {
        let e = x.etapa, q = ProgresoReglas.puntos(n: e.n, hecho: e.hecho, desvio: e.desvio), quien = ProgresoReglas.rolIndice(e.rol)
        return HStack(spacing: 0) {
            ForEach(0 ..< 7, id: \.self) { i in
                Group {
                    switch q[i] {
                    case .hecho: PuntoProgreso(i: rol(i), lado: 12, vivo: false, claro: esquema != .dark)
                    case .ahora: PuntoProgreso(i: quien, lado: 22, vivo: true, claro: esquema != .dark)
                    case .futuro: Circle().stroke(Tema.color(LosCuatroIsla.claros[rol(i)]), lineWidth: 1.5).frame(width: 8, height: 8)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 24)
            }
        }
        .accessibilityHidden(true)
    }
}

/// La hoja de un pedido: lo que se necesita de ti y la acción ahí mismo (elegir, tocar una opción, responder, «Ya lo hice»,
/// reintentar), su historia con la hora y Fijar en la Isla. Sin enlaces de GitHub (Hub Decisión 143).
private struct ProgresoDetalle: View {
    let id: String
    let fondo: UInt32
    @ObservedObject private var p = ProgresoPedidos.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.colorScheme) private var esquema
    @State private var elegida: String? = nil
    @State private var texto = ""
    @State private var enviando = false
    @State private var listo: String? = nil
    /// El error al decidir: se ve aquí, en la hoja, junto a lo que tocaste (no en la lista de atrás).
    @State private var error: String? = nil
    /// Lo que elegiste en esta hoja (grupo → letra): mientras la hoja está abierta nunca se desmarca.
    @State private var marcadas: [String: String] = [:]
    /// El pedido como estaba al abrir la hoja: si al decidir cambia de sección, la hoja no salta.
    @State private var fijo: ProgresoReglas.Pedido? = nil
    @ScaledMetric(relativeTo: .body) private var etiqueta: CGFloat = 96
    @ScaledMetric(relativeTo: .caption) private var hora: CGFloat = 122
    @ScaledMetric(relativeTo: .body) private var circulo: CGFloat = 28

    private var x: ProgresoReglas.Pedido? { fijo ?? p.lista?.pedidos.first { $0.id == id } }

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        ScrollView {
            if let x {
                VStack(alignment: .leading, spacing: 10) {
                    Text(x.nombre.isEmpty ? x.corto : x.nombre).font(Tema.letra(TemaReglas.titulo)).foregroundStyle(t.principal)
                    HStack(spacing: 6) {
                        PuntoProgreso(i: ProgresoReglas.rolIndice(x.etapa.rol), lado: 20, vivo: x.grupo == "trabajando" && x.tramite == nil, claro: esquema != .dark)   // en un trámite se mueve solo el de su paso
                        Text(estado(x)).font(Tema.letra(TemaReglas.nota, .negrita)).foregroundStyle(t.principal)
                    }
                    if let tr = x.tramite {
                        // Un trámite (Hub Decisión 124): todos sus pasos y, si te toca, «Ya lo hice» y «Abrir» ahí mismo.
                        PasosTramite(t: tr, fondo: fondo, claro: esquema != .dark)
                        if let i = tr.teToca {
                            HStack(spacing: 8) {
                                Button("Ya lo hice") { mandar(x, TramiteReglas.cuerpoYaLoHice(pedido: tr.pedido, paso: i), marca: "hecho", listo: "Anotado: lo hiciste. Los 4 siguen.") }
                                    .buttonStyle(.borderedProminent).controlSize(.large).tint(Tema.acento(ProgresoReglas.lila, sobre: fondo)).clipShape(Capsule()).disabled(enviando || listo != nil)
                                if let u = TramiteReglas.pagina(tr.abrir) {
                                    Link(destination: u) { Text("Abrir").font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).frame(minHeight: 44).padding(.horizontal, 18) }
                                        .foregroundStyle(t.principal).background(Capsule().fill(t.suave.opacity(0.12)))
                                }
                            }
                        }
                    } else if let a = x.accion, x.grupo == "decision" || x.grupo == "frenada" {
                        if x.grupo == "frenada" { dato("Por qué", x.motivo.isEmpty ? x.etapa.frase : x.motivo, t) }
                        accion(a, x, t)
                    } else {
                        cuerpo(x, t)
                    }
                    if let l = listo {
                        Text(l).font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Tema.acento(0x3D6B52, sobre: fondo))
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tema.color(0x3D6B52, 0.12)))
                    }
                    if let e = error {
                        Text(e).font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(Tema.acento(0xB03A2E, sobre: fondo))
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tema.color(0xB03A2E, 0.12)))
                            .accessibilityAddTraits(.isStaticText)
                    }
                    historia(x, t)
                    HStack(spacing: 8) {
                        if x.accion?.tipo != "elegir" {
                            Button(x.fijado ? "Soltar de la Isla" : "Fijar en la Isla") { p.fijar(x.id, !x.fijado); fijo = nil }
                                .buttonStyle(.bordered).clipShape(Capsule())
                        }
                        Button("Cerrar") { cerrar() }.buttonStyle(.bordered).clipShape(Capsule())
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 20).padding(.top, 20)
                .padding(.bottom, 110)   // lugar para Alma abajo: la roca no tapa los botones
            }
        }
        .background(Tema.color(fondo).ignoresSafeArea())
        // Un «Ya lo hice» que el Hub no aceptó (Hub Decisión 195): el botón vuelve como estaba y la hoja dice por qué.
        .onChange(of: p.noLlegaron) { _, no in
            guard let a = x?.accion, let e = no[a.id] else { return }
            p.noLlegaron[a.id] = nil
            elegida = nil; listo = nil; error = e
        }
        // Con varias preguntas, al llegar la siguiente la hoja se limpia para contestarla.
        .onChange(of: p.lista?.pedidos.first(where: { $0.id == id })?.accion?.id ?? "") { _, nuevo in
            guard fijo == nil, !nuevo.isEmpty else { return }
            elegida = nil; listo = nil; error = nil; texto = ""
        }
    }

    private func estado(_ x: ProgresoReglas.Pedido) -> String {
        switch x.grupo {
        case "trabajando": return "Trabajando" + (x.lugar > 0 ? " · lugar \(x.lugar)" : "") + " · \(x.etapa.quien)"
        case "cola": return "En cola · turno \(x.turno)"
        case "decision": return "Te espera"
        case "frenada": return "Frenada"
        default: return "Lista"
        }
    }

    private func dato(_ k: String, _ v: String, _ t: Tema.Tintas) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(k).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).frame(width: etiqueta, alignment: .leading)
            Text(v).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.principal)
        }
    }

    @ViewBuilder private func cuerpo(_ x: ProgresoReglas.Pedido, _ t: Tema.Tintas) -> some View {
        switch x.grupo {
        case "cola":
            dato("Su turno", "\(x.turno)", t)
            dato("Cuándo entra", x.turno == 1 ? "Al siguiente lugar libre" : "Después del turno \(x.turno - 1)", t)
        case "frenada":
            dato("Por qué", x.motivo.isEmpty ? x.etapa.frase : x.motivo, t)
            Text("No necesitas hacer nada: \(x.etapa.quien) lo está viendo.").font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
        default:
            Text(x.etapa.frase).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave)
        }
    }

    @ViewBuilder private func accion(_ a: ProgresoReglas.Accion, _ x: ProgresoReglas.Pedido, _ t: Tema.Tintas) -> some View {
        let lila = Tema.acento(0x5E4B8B, sobre: fondo)
        Text(a.pregunta).font(Tema.letra(TemaReglas.subtitulo)).foregroundStyle(t.principal).padding(.top, 4)
        if !a.porque.isEmpty { Text(a.porque).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave) }
        switch a.tipo {
        case "elegir":
            // Hub Decisión 137: se marca al instante, se guarda en el aparato y sale sola; nunca se desmarca. Solo se apaga
            // el grupo que contestaste.
            let ya = ProgresoReglas.elegidas(p.elegidas, proyecto: a.proyectoId).merging(marcadas) { _, local in local }
            ForEach(a.grupos, id: \.grupo) { g in
                if a.grupos.count > 1 && !g.titulo.isEmpty { Text(g.titulo.uppercased()).font(Tema.letra(TemaReglas.etiqueta, .negrita)).foregroundStyle(t.suave) }
                ForEach(g.opciones, id: \.k) { o in
                    opcion(letra: o.k, texto: o.t, si: ya[g.grupo] == o.k, lila: lila, t: t, apagada: ya[g.grupo] != nil) {
                        guard ya[g.grupo] == nil, let e = ProgresoReglas.elegida(a, opcion: o.k, grupo: g.grupo, cid: UUID().uuidString,
                                                                                    creada: Int(Date().timeIntervalSince1970 * 1000)) else { return }
                        fijo = x
                        marcadas[g.grupo] = o.k
                        p.elegir(e)
                        let faltan = a.grupos.contains { $0.grupo != g.grupo && ya[$0.grupo] == nil }
                        listo = faltan ? "Elegiste la \(o.k). Falta la otra pregunta." : "Elegiste la \(o.k). Queda guardada aunque salgas; entra a la cola para construirla."
                    }
                }
            }
        case "opciones":
            ForEach(a.opciones, id: \.self) { o in
                opcion(letra: nil, texto: o + (o == a.recomendada ? " (la que te recomiendo)" : ""), si: elegida == o, lila: lila, t: t, apagada: enviando || listo != nil) {
                    mandar(x, ProgresoReglas.cuerpo(a, eleccion: o), marca: o, listo: a.quedan > 1 ? "Elegiste «\(o)». Ahora sale la siguiente pregunta." : "Elegiste «\(o)». Sigo con eso.", otra: a.quedan > 1)
                }
            }
        case "texto":
            TextField("Escribe tu respuesta", text: $texto, axis: .vertical).lineLimit(3 ... 6).textFieldStyle(.roundedBorder)
            Button("Responder") { mandar(x, ProgresoReglas.cuerpo(a, eleccion: texto), marca: "texto", listo: "Respondiste. Sigo con eso.") }
                .buttonStyle(.borderedProminent).tint(lila).clipShape(Capsule()).disabled(enviando || listo != nil)
        case "hecho":
            ForEach(Array(a.pasos.enumerated()), id: \.offset) { i, s in
                Text("\(i + 1). \(s)").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.principal)
            }
            if let u = URL(string: a.url), !a.url.isEmpty { Link("Ir a hacerlo", destination: u).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)) }
            // Tocar sin esperar (Hub Decisión 195): se anota en el aparato y responde en el acto; sale solo, también sin señal.
            // Sin sesión para anotarlo, espera al Hub como antes.
            let enCola = ProgresoReglas.enCola(p.hechos, id: a.id, de: ModoCalle.correoDeSesion() ?? "")
            Button("Ya lo hice") {
                if p.yaLoHice(a) { fijo = x; elegida = "hecho"; error = nil; listo = "Anotado: lo hiciste. Sigo solo." }
                else { mandar(x, ProgresoReglas.cuerpo(a, eleccion: ""), marca: "hecho", listo: "Anotado: lo hiciste. Sigo solo.") }
            }
                .buttonStyle(.borderedProminent).tint(t.principal).clipShape(Capsule()).disabled(enviando || listo != nil || enCola)
            if enCola && listo == nil {
                Text("Ya lo anotaste: sale solo en cuanto haya señal.").font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
            }
        case "reintentar":
            Button("Reintentar") { mandar(x, ProgresoReglas.cuerpo(a, eleccion: ""), marca: "reintentar", listo: "Lo volví a pedir: en 5 a 10 minutos está.") }
                .buttonStyle(.borderedProminent).tint(t.principal).clipShape(Capsule()).disabled(enviando || listo != nil)
        default:
            Text("Contéstalo en el inicio, en la Esfera de encargo.").font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
        }
    }

    private func opcion(letra: String?, texto: String, si: Bool, lila: Color, t: Tema.Tintas, apagada: Bool, _ hacer: @escaping () -> Void) -> some View {
        Button(action: hacer) {
            HStack(spacing: 10) {
                if let letra {
                    Text(letra).font(Tema.letra(TemaReglas.nota, .negrita)).foregroundStyle(si ? Color.white : t.principal)
                        .frame(width: circulo, height: circulo).background(Circle().fill(si ? lila : t.suave.opacity(0.12)))
                }
                Text(texto).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12).frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(si ? lila.opacity(0.12) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(si ? lila : t.suave.opacity(0.25), lineWidth: si ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(apagada)
        .opacity(apagada && !si ? 0.55 : 1)
        .accessibilityAddTraits(si ? .isSelected : [])
    }

    /// Una opción, un texto, «Ya lo hice» o «Reintentar»: se marca al instante; si el Hub no lo guarda, se desmarca y el
    /// error sale aquí en la hoja. otra: quedan más preguntas (la hoja se suelta para traer la siguiente).
    private func mandar(_ x: ProgresoReglas.Pedido, _ c: [String: Any]?, marca: String, listo l: String, otra: Bool = false) {
        guard let c, !enviando else { return }
        fijo = x; elegida = marca; enviando = true; error = nil
        p.actuar(c) { ok, e in
            enviando = false
            if ok { listo = l; if otra { fijo = nil } } else { elegida = nil; listo = nil; error = e }
        }
    }

    @ViewBuilder private func historia(_ x: ProgresoReglas.Pedido, _ t: Tema.Tintas) -> some View {
        if !x.log.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(x.log.reversed().enumerated()), id: \.offset) { _, paso in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(cuando(paso.ts)).font(Tema.letra(TemaReglas.etiqueta)).foregroundStyle(t.suave).lineLimit(1).frame(width: hora, alignment: .leading)
                        Text(paso.t.isEmpty ? paso.frase : paso.t).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.principal)
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    /// La hora en 12 horas como en todo Alma (SesionesReglas.hora12); otro día, con su fecha.
    private func cuando(_ d: Date) -> String {
        let h = SesionesReglas.hora12(d.timeIntervalSince1970 * 1000)
        guard !Calendar.current.isDateInToday(d) else { return h }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es"); f.setLocalizedDateFormatFromTemplate("d MMM")
        return f.string(from: d) + " · " + h
    }
}

/// La línea de un trámite en su fila (Hub Decisión 124; Juan, 18-dic-2026, banco «Trámite en la isla»): un punto por paso
/// con el mismo estilo de la línea de 7 (ProgresoReglas.puntosTramite, la única); lila = te toca a ti, rojo = atorado.
private struct LineaTramite: View {
    let t: ProgresoReglas.Tramite
    let fondo: UInt32
    let claro: Bool
    /// Solo lo que trabaja se mueve en la lista (un punto vivo por fila, como la línea de 7).
    let vivo: Bool
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(ProgresoReglas.puntosTramite(ProgresoReglas.pasosIsla(t)).enumerated()), id: \.offset) { _, q in
                NodoTramite(q: q, chico: 12, grande: 22, fondo: fondo, claro: claro, vivo: vivo).frame(maxWidth: .infinity, minHeight: 24)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Un punto de la línea del trámite (en la fila y en la hoja). Lila y rojo con su acento sobre el fondo (modo oscuro).
private struct NodoTramite: View {
    let q: ProgresoReglas.PuntoTramite
    let chico: CGFloat
    let grande: CGFloat
    let fondo: UInt32
    let claro: Bool
    var vivo = true
    var body: some View {
        switch q {
        case .hecho(let r): PuntoProgreso(i: r, lado: chico, vivo: false, claro: claro)
        case .ahora(let r): PuntoProgreso(i: r, lado: grande, vivo: vivo, claro: claro)
        case .teToca:
            Circle().fill(Tema.acento(ProgresoReglas.lila, sobre: fondo)).frame(width: chico, height: chico)
                .background(Circle().fill(Tema.color(ProgresoReglas.lila, 0.18)).frame(width: chico + 6, height: chico + 6))
        case .atorado:
            Circle().fill(Tema.acento(ProgresoReglas.rojo, sobre: fondo)).frame(width: chico, height: chico)
                .overlay(Circle().stroke(Tema.acento(ProgresoReglas.rojo, sobre: fondo), lineWidth: 1.5).frame(width: chico + 8, height: chico + 8))
        case .futuro(let r): Circle().stroke(Tema.color(LosCuatroIsla.claros[r]), lineWidth: 1.5).frame(width: 8, height: 8).opacity(0.5)
        }
    }
}

/// Todos los pasos del trámite, de arriba abajo, unidos por su línea (como la página): su punto, su texto, su estado y, en
/// «Te toca a ti» o «Atorado», su porqué. El texto del estado es el de TramiteReglas.Estado.
private struct PasosTramite: View {
    let t: ProgresoReglas.Tramite
    let fondo: UInt32
    let claro: Bool
    private func etiqueta(_ p: ProgresoReglas.PasoTramite) -> String {
        if p.trabaja { return ProgresoReglas.roles[max(0, min(3, p.rol))].capitalized + " · ahora" }
        return TramiteReglas.Estado(rawValue: p.estado)?.texto ?? ""
    }
    var body: some View {
        let ti = Tema.tintas(sobre: fondo), q = ProgresoReglas.puntosTramite(ProgresoReglas.pasosIsla(t))
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(t.pasos.enumerated()), id: \.offset) { i, p in
                let color: UInt32? = p.estado == "te_toca" ? ProgresoReglas.lila : p.estado == "atorado" ? ProgresoReglas.rojo : nil
                HStack(alignment: .top, spacing: 10) {
                    NodoTramite(q: i < q.count ? q[i] : .futuro(p.rol), chico: 14, grande: 26, fondo: fondo, claro: claro).frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.t).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(ti.principal)
                        HStack(spacing: 6) {
                            Text(etiqueta(p)).font(Tema.letra(TemaReglas.nota, .negrita))
                                .foregroundStyle(color.map { Tema.acento($0, sobre: fondo) } ?? (p.estado == "listo" ? Tema.acento(ProgresoReglas.ok, sobre: fondo) : ti.suave))
                            if p.previo { Text("Paso previo").font(Tema.letra(TemaReglas.etiqueta, .seminegrita)).foregroundStyle(ti.suave)
                                .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(ti.suave.opacity(0.12))) }
                        }
                        if color != nil, !p.porque.isEmpty { Text(p.porque).font(Tema.letra(TemaReglas.nota)).foregroundStyle(ti.suave) }
                    }
                    .padding(color == nil ? 0 : 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.map { Tema.color($0, 0.12) } ?? Color.clear))
                }
                // La línea que une este paso con el siguiente: acento si ya está listo, gris si falta.
                .background(alignment: .topLeading) {
                    if i < t.pasos.count - 1 {
                        Rectangle().fill(p.estado == "listo" ? Tema.color(ProgresoReglas.ok, 0.5) : ti.suave.opacity(0.25))
                            .frame(width: 2).padding(.leading, 14).padding(.top, 30).padding(.bottom, -8)
                    }
                }
                .accessibilityElement(children: .combine)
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
