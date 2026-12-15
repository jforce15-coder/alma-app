import SwiftUI
import UIKit

extension Notification.Name {
    /// Ordenar el teléfono: Ajustes de Alma (Puente: accion "ordenar"), alma://ordenar o Siri («Ordena mi teléfono con Alma»).
    static let abrirOrdenar = Notification.Name("alma.ordenar.abrir")
}

/// Ordenar el teléfono (Juan, 14-dic-2026: la memoria del iPhone está llena). Dos pestañas: Fotos y Archivos.
/// Fotos es C · Río (Juan lo eligió el 14-dic-2026 en el banco «Ordenar el teléfono › Alma ordenando»): un solo botón
/// «Ordenar» que analiza y ordena en álbumes de una vez; Alma al centro; las fotos bajan del carrete, pasan por Alma y salen
/// a su carpeta por año; lo que sobra cae a «Para revisar». Al final, «Libera X GB» → Revisar (tocar una foto la guarda) →
/// Mover a eliminados (pregunta Alma y luego iOS) → el recordatorio de vaciar Eliminado con «Abrir Fotos».
/// Archivos sigue como antes (el selector de carpeta). Alma nunca borra sola: las fotos van a «Eliminado» solo con el toque
/// de Juan y la confirmación de iOS; los archivos nunca se borran.
struct OrdenarVista: View {
    @ObservedObject private var fotos = OrdenarFotos.shared
    @ObservedObject private var archivos = OrdenarArchivos.shared
    @Environment(\.dismiss) private var cerrar
    @State private var pestana = 0
    @State private var revisando = false
    @State private var eligiendoCarpeta = false
    @State private var confirmarEliminar = false
    @State private var confirmarMover = false
    /// Cómo arranca cuando la abre la Carpeta de archivos («Ordenar ahora», B · Ordenar todo) o un aviso del Ritmo
    /// (OrdenarRitmo): ya ordenando, en Archivos con el selector o en Para revisar. Sin arranque, como siempre.
    var arranque: CarpetaReglas.Arranque? = nil
    @State private var arrancado: CarpetaReglas.Arranque?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                cabeza
                Picker("Qué ordenar", selection: $pestana) {
                    Text("Fotos").tag(0)
                    Text("Archivos").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.bottom, 6)
                if pestana == 0 {
                    RioOrdenarVista { revisando = true }
                } else {
                    List {
                        TarjetaArchivosOrdenar(eligiendoCarpeta: $eligiendoCarpeta, confirmarMover: $confirmarMover)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(FondoAtardecer())
            .foregroundStyle(Tinta.tinta)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $revisando) {
                RevisarFotosVista { confirmarEliminar = true }
            }
            .sheet(isPresented: $eligiendoCarpeta) {
                SelectorCarpeta { u in archivos.elegida(u) }.ignoresSafeArea()
            }
            .confirmationDialog("¿Ordenar \(archivos.plan.count) archivos?", isPresented: $confirmarMover, titleVisibility: .visible) {
                Button("Ordenar") { archivos.ordenar() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se mueven y se renombran dentro de «\(archivos.carpetaNombre ?? "la carpeta")». No se borra nada y lo puedes deshacer.")
            }
        }
        // El sí de Alma antes del de iOS (va en el NavigationStack: se pide desde Revisar, que está encima).
        .confirmationDialog("¿Mover \(fotos.aEliminar.count) a Eliminado?", isPresented: $confirmarEliminar, titleVisibility: .visible) {
            Button("Mover a eliminados", role: .destructive) { fotos.moverAEliminados() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Quedan en Fotos › Álbumes › Eliminado 30 días; ahí puedes recuperarlas. iOS te va a preguntar otra vez. Si usas Fotos de iCloud, también se van de tus otros aparatos.")
        }
        // Ya se movieron: de Revisar vuelve al recordatorio de vaciar Eliminado.
        .onChange(of: fotos.eliminadas) { _, n in if n > 0 { revisando = false } }
        .onAppear { arrancar(arranque) }
        .onChange(of: arranque) { _, a in arrancar(a) }
        .tint(Tinta.peach)
    }

    /// El mismo Ordenar de siempre, arrancado (CarpetaReglas.arranque): fotos con el río, archivos de una vez (sin borrar
    /// nada), el selector de carpeta una sola vez o Para revisar si ya hay algo sugerido.
    @MainActor private func arrancar(_ a: CarpetaReglas.Arranque?) {
        guard let a, a != arrancado else { return }
        arrancado = a
        pestana = a.pestana
        if a.ordenarFotos { fotos.ordenarTodo() }
        if a.ordenarArchivos { Task { _ = await archivos.ordenarSolo() } }
        if a.revisar && !fotos.aEliminar.isEmpty && !fotos.paso.trabajando { revisando = true }
        if a.elegirCarpeta {
            // La hoja de Ordenar todavía está subiendo: el selector de iOS va un momento después.
            Task { try? await Task.sleep(nanoseconds: 500_000_000); eligiendoCarpeta = true }
        }
    }

    private var cabeza: some View {
        HStack {
            Button { cerrar() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                    .background(Circle().fill(Tinta.tinta.opacity(0.06)))
            }.buttonStyle(.plain).accessibilityLabel("Cerrar")
            Spacer()
            (Text("Ordenar ") + Text("el teléfono").italic()).font(Tipo.serif(26)).accessibilityAddTraits(.isHeader)
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }
}

// MARK: - Fotos · C · Río

/// La pantalla del río (OrdenarRioReglas). Un solo reloj: el TimelineView mueve todo lo que vuela (RioOrdenar.paso) y un
/// Canvas lo dibuja; nada de un timer por miniatura. Con «Reducir movimiento» o en pausa el reloj se para: nada vuela y las
/// carpetas se llenan en su lugar con la cuenta.
struct RioOrdenarVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    @StateObject private var rio = RioOrdenar()
    @Environment(\.accessibilityReduceMotion) private var quieto
    /// Cambió la Forma de ordenar: «¿Lo ordeno así ahora?» (Juan, 15-dic-2026).
    @State private var preguntarForma = false
    let revisar: () -> Void
    typealias Rio = OrdenarRioReglas
    typealias R = OrdenarReglas

    private var pantalla: Rio.Pantalla {
        Rio.pantalla(trabajando: f.paso.trabajando, ordenado: f.paso == .ordenado, eliminadas: f.eliminadas)
    }

    private var fase: Rio.Fase {
        switch f.paso {
        case .mirando: return .mirando
        case .ordenando: return .armando
        default: return .leyendo
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            escena
            abajo.padding(.horizontal, 20).padding(.bottom, 12)
        }
        .onAppear { rio.preparar(f) }
        .onChange(of: f.version) { _, _ in rio.preparar(f) }
        .onChange(of: pantalla) { _, p in if p == .ordenando { rio.reiniciar() } }
        // La forma nueva ya quedó guardada; «Sí, ordénalo» rehace los álbumes de Alma con ella (nunca borra fotos) y
        // «Después» la deja para la próxima vez que se ordene.
        .confirmationDialog(R.preguntaForma, isPresented: $preguntarForma, titleVisibility: .visible) {
            Button(R.siForma) { f.ordenarTodo() }
            Button(R.despuesForma, role: .cancel) {}
        } message: {
            Text(R.mensajeForma(f.forma))
        }
    }

    // MARK: La Forma de ordenar de este usuario (se guarda en este iPhone)

    /// «No lo quiero así, lo quiero de esta otra forma»: un menú con las formas; al elegir otra se guarda y Alma pregunta.
    private var selectorForma: some View {
        VStack(spacing: 3) {
            Menu {
                Picker("Forma de ordenar", selection: Binding(get: { f.forma }, set: { if f.cambiarForma($0) { preguntarForma = true } })) {
                    ForEach(R.Forma.allCases, id: \.self) { m in Text(m.nombre).tag(m) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 12, weight: .medium))
                    Text(f.forma.nombre).font(Tipo.sans(13, .medium))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Tinta.tinta)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Tinta.tinta.opacity(0.06)))
            }
            .disabled(f.paso.trabajando)
            .accessibilityLabel("Forma de ordenar: \(f.forma.nombre)")
            .accessibilityHint("Elige cómo arma Alma tus álbumes. Queda guardada.")
            Text(f.forma.ejemplo).font(Tipo.sans(11.5)).foregroundStyle(Tinta.suave).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: La escena: carrete, Alma, las carpetas y lo que vuela

    private var escena: some View {
        GeometryReader { geo in
            let g = Rio.Geometria(ancho: geo.size.width, alto: geo.size.height)
            let p = pantalla
            let anima = p == .ordenando && !quieto && !f.pausado
            let av = p == .ordenando ? f.avance : (p == .empezar ? 0 : 1)
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !anima)) { ctx in
                let _ = rio.paso(ctx.date, g: g, avance: av, anima: anima)
                ZStack {
                    Canvas { gc, _ in
                        rio.dibujar(&gc, g: g, avance: av, pantalla: p, vuela: anima || (p == .ordenando && f.pausado && !quieto))
                    }
                    RocaAlma(diametro: g.radio * 2)
                        .scaleEffect(1 + 0.045 * sin(Double.pi * rio.empuje))
                        .position(x: g.alma.x, y: g.alma.y)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(minHeight: 380)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiquetaEscena)
    }

    private var etiquetaEscena: String {
        let hoy = rio.hoy
        let partes = Rio.Carpeta.allCases.map { c -> String in
            let n = pantalla == .ordenando ? Rio.lleno(rio.cuentas[c.rawValue], avance: f.avance) : rio.cuentas[c.rawValue]
            return "\(c.titulo(hoy: hoy)): \(n)"
        }
        switch pantalla {
        case .empezar: return "Alma al centro, lista para ordenar tus fotos."
        case .ordenando: return "Alma ordenando tus fotos. " + partes.joined(separator: ", ")
        case .listo: return "Tus fotos en su lugar. " + partes.joined(separator: ", ")
        case .vaciar: return "Alma te recuerda vaciar Eliminado."
        }
    }

    // MARK: Abajo: lo que dice Alma y el botón

    @ViewBuilder private var abajo: some View {
        switch pantalla {
        case .empezar: empezar
        case .ordenando: ordenando
        case .listo: listo
        case .vaciar: vaciar
        }
    }

    private var empezar: some View {
        VStack(spacing: 8) {
            Text(f.analizado ? "\(ActividadReglas.miles(f.resumen.total.cantidad)) fotos · \(R.texto(bytes: f.resumen.total.bytes))" : "Tus fotos")
                .font(Tipo.serif(30)).multilineTextAlignment(.center)
            Text("Alma las ordena en álbumes \(f.forma.frase). Todo pasa en tu teléfono y nunca borra sin tu sí.")
                .font(Tipo.sans(13)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center)
            switch f.paso {
            case .sinPermiso:
                Text("Alma no tiene permiso para ver tus fotos.").font(Tipo.sans(13, .medium))
                Button("Abrir Ajustes › Alma › Fotos") { abrirAjustes() }.font(Tipo.sans(13, .medium))
            case .fallo(let t):
                Text(t).font(Tipo.sans(13)).foregroundStyle(.red).multilineTextAlignment(.center)
            default:
                EmptyView()
            }
            if f.limitado {
                Text("Alma solo ve las fotos que le diste. Para ordenarlas todas: Ajustes › Alma › Fotos › Acceso total.")
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center)
            }
            selectorForma.padding(.top, 2)
            BotonRio(titulo: "Ordenar", oscuro: true) { f.ordenarTodo() }.padding(.top, 4)
        }
    }

    private var ordenando: some View {
        VStack(spacing: 6) {
            Text(f.pausado ? "En pausa" : "Ordenando…").font(Tipo.serif(30))
            if f.totalFotos > 0 {
                Text(Rio.contador(avance: f.avance, total: f.totalFotos) + " fotos")
                    .font(Tipo.sans(14, .medium)).foregroundStyle(Tinta.suave).monospacedDigit()
                    .contentTransition(.numericText())
            }
            Text(Rio.queHace(fase)).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            BotonRio(titulo: f.pausado ? "Seguir" : "Pausar", oscuro: f.pausado) {
                if f.pausado { f.seguir() } else { f.pausar() }
            }.padding(.top, 6)
            if f.pausado {
                Button("Parar") { f.cancelar() }.font(Tipo.sans(13, .medium)).foregroundStyle(Tinta.suave)
            }
        }
    }

    private var listo: some View {
        let sobra = !f.aEliminar.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            Text(sobra ? "LO QUE SOBRA" : "LISTO").font(Tipo.sans(11, .bold)).tracking(1.6).foregroundStyle(Tinta.peach)
            Text(sobra ? Rio.libera(bytes: f.liberable) : "Todo en su lugar").font(Tipo.serif(32))
            Text(Rio.detalleSobra(f.sugerencias, sin: f.guardar)).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                .fixedSize(horizontal: false, vertical: true)
            if sobra {
                BotonRio(titulo: "Revisar lo que sobra", oscuro: true) { revisar() }.padding(.top, 6)
            }
            Text("Ya están en Fotos › Álbumes: \((f.formaArmada ?? f.forma).carpetas.joined(separator: " y "))")
                .font(Tipo.sans(11.5)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            selectorForma.padding(.top, 2)
            Button("Ordenar otra vez") { f.ordenarTodo() }.font(Tipo.sans(12, .medium)).frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white)
            .shadow(color: Color.black.opacity(0.12), radius: 18, y: -4))
    }

    private var vaciar: some View {
        VStack(spacing: 8) {
            Text(Rio.tituloVaciar(cantidad: f.eliminadas)).font(Tipo.serif(30)).multilineTextAlignment(.center)
            Text(Rio.textoVaciar(bytes: f.bytesEliminados)).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(["Fotos", "Álbumes", "Eliminado", "Eliminar todo"], id: \.self) { p in
                    Text(p).font(Tipo.sans(11.5, .medium)).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Capsule().fill(p == "Eliminar todo" ? Tinta.peach.opacity(0.18) : Tinta.tinta.opacity(0.06)))
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Fotos, Álbumes, Eliminado, Eliminar todo")
            BotonRio(titulo: "Abrir Fotos", oscuro: true) {
                if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) }
            }.padding(.top, 6)
            Button("Ordenar otra vez") { f.ordenarTodo() }.font(Tipo.sans(12, .medium))
        }
    }

    private func abrirAjustes() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}

/// El botón grande de la pantalla del río (Ordenar · Pausar · Revisar · Abrir Fotos).
struct BotonRio: View {
    let titulo: String
    var oscuro = false
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Text(titulo).font(Tipo.sans(16, .semibold))
                .frame(maxWidth: .infinity).frame(height: 54)
                .foregroundStyle(oscuro ? Color.white : Tinta.tinta)
                .background(Capsule().fill(oscuro ? Tinta.tinta : Tinta.tinta.opacity(0.07)))
        }
        .buttonStyle(.plain)
    }
}

/// El estado del río: las miniaturas que vuelan, lo que late (Alma, Los 4, las carpetas) y la última foto de cada carpeta.
/// Lo mueve el único reloj (TimelineView de RioOrdenarVista); las cuentas y los caminos son OrdenarRioReglas. Las miniaturas
/// son chicas (MiniaturasFotos, PHCachingImageManager, sin internet) y nunca hay más de `maxEnPantalla` a la vez.
@MainActor
final class RioOrdenar: ObservableObject {
    typealias Rio = OrdenarRioReglas
    /// Sube cuando llega la miniatura de una carpeta (con el reloj parado, para que se vea).
    @Published private(set) var listas = 0
    private(set) var cuentas = [0, 0, 0, 0]
    private(set) var hoy = Date()
    private(set) var empuje = 0.0
    private var gotas: [Rio.Gota] = []
    private var orden: [(id: String, carpeta: Rio.Carpeta)] = []
    private var muestra: [String?] = [nil, nil, nil, nil]
    private var ultimaEn: [String?] = [nil, nil, nil, nil]
    private var latido4 = [0.0, 0.0, 0.0, 0.0]
    private var latidoCarpeta = [0.0, 0.0, 0.0, 0.0]
    private var ultimo: Date?
    private var relojNacer = 0.0
    private var nacidas = 0
    /// Segundos desde que Los 4 salieron a sus puestos.
    private var fuera = 0.0
    private var imagenes: [String: UIImage] = [:]
    private var pedidas: [String] = []

    /// Reparte las fotos (cada una a su carpeta) y busca una foto de muestra por carpeta.
    func preparar(_ f: OrdenarFotos) {
        hoy = Date()
        let sobran = Set(f.aEliminar)
        orden = f.fotos.map { (id: $0.id, carpeta: Rio.carpeta($0, sobra: sobran.contains($0.id), hoy: hoy)) }
        cuentas = Rio.cuentas(f.fotos, sobran: sobran, hoy: hoy)
        var m: [String?] = [nil, nil, nil, nil]
        for o in orden.reversed() where m[o.carpeta.rawValue] == nil {
            m[o.carpeta.rawValue] = o.id
            if !m.contains(where: { $0 == nil }) { break }
        }
        muestra = m
        for case let id? in m { pedir(id, aviso: true) }
    }

    func reiniciar() {
        gotas = []; ultimaEn = [nil, nil, nil, nil]
        latido4 = [0, 0, 0, 0]; latidoCarpeta = [0, 0, 0, 0]
        relojNacer = 0; nacidas = 0; fuera = 0; empuje = 0; ultimo = nil
    }

    /// Un cuadro del reloj. Sin animar solo anota la hora (al volver, el primer cuadro no salta).
    func paso(_ ahora: Date, g: Rio.Geometria, avance: Double, anima: Bool) {
        defer { ultimo = ahora }
        guard anima, let u = ultimo else { return }
        let dt = min(0.05, max(0, ahora.timeIntervalSince(u)))
        guard dt > 0 else { return }
        fuera += dt
        if !orden.isEmpty && avance < 1 {
            let n = Rio.nacen(reloj: relojNacer, dt: dt, vivas: gotas.count)
            relojNacer = n.reloj
            for _ in 0..<n.cuantas { nacer(avance: avance, g: g) }
        }
        var vivas: [Rio.Gota] = []
        vivas.reserveCapacity(gotas.count)
        for var o in gotas {
            for e in Rio.avanzar(&o, dt: dt, g) {
                switch e {
                case .llegaAlma: empuje = 1
                case .pasaGuardia(let c): latido4[c.rawValue] = 1
                case .llega(let c): latidoCarpeta[c.rawValue] = 1; ultimaEn[c.rawValue] = o.id
                }
            }
            if o.tramo != .fin { vivas.append(o) }
        }
        gotas = vivas
        empuje = Rio.apaga(empuje, dt: dt, rapidez: 5)
        latido4 = latido4.map { Rio.apaga($0, dt: dt) }
        latidoCarpeta = latidoCarpeta.map { Rio.apaga($0, dt: dt, rapidez: 4) }
    }

    private func nacer(avance: Double, g: Rio.Geometria) {
        guard let i = Rio.indice(avance: avance, total: orden.count, k: nacidas) else { return }
        nacidas += 1
        let o = orden[i]
        gotas.append(Rio.nueva(id: o.id, destino: o.carpeta, azar: .random(in: 0...1), azarGiro: .random(in: 0...1),
                               azarDur: .random(in: 0...1), g))
        pedir(o.id, aviso: false)
    }

    /// Pide la miniatura chica (una vez); guarda como mucho 64 y suelta las más viejas (menos las de las carpetas).
    private func pedir(_ id: String, aviso: Bool) {
        guard imagenes[id] == nil, !pedidas.contains(id) else { return }
        pedidas.append(id)
        MiniaturasFotos.shared.pedir(id, lado: 24) { [weak self] im in
            guard let self, let im else { return }
            self.imagenes[id] = im
            if aviso { self.listas += 1 }
        }
        while pedidas.count > 64 {
            let viejo = pedidas.removeFirst()
            if !muestra.contains(viejo) && !ultimaEn.contains(viejo) { imagenes[viejo] = nil }
        }
    }

    // MARK: Dibujar (un solo Canvas)

    private static let papel = Color(hex: 0xE9DFD3)
    private static let papelOscuro = Color(hex: 0xDED2C4)
    private static let coral = Color(hex: 0xE9826A)
    private static let colores4: [UInt32] = SesionesReglas.Rol.allCases.map { $0.colorHex }

    func dibujar(_ gc: inout GraphicsContext, g: Rio.Geometria, avance: Double, pantalla: Rio.Pantalla, vuela: Bool) {
        guard pantalla != .vaciar else { return }
        carrete(&gc, g, avance: avance)
        for c in Rio.Carpeta.allCases {
            let total = cuentas[c.rawValue]
            // Antes de empezar, las carpetas esperan vacías y sin cuenta.
            let n: Int? = pantalla == .empezar ? nil : Rio.lleno(total, avance: avance)
            if c == .revisar { cubeta(&gc, g, n: n) } else { carpeta(&gc, c, g, n: n) }
        }
        guard pantalla == .ordenando, vuela else { return }
        for o in gotas { gota(&gc, o) }
        for i in 0..<4 { punto(&gc, i, g) }
    }

    private func carrete(_ gc: inout GraphicsContext, _ g: Rio.Geometria, avance: Double) {
        var c = gc
        c.opacity = 1 - 0.75 * min(1, max(0, avance))
        let r = CGRect(x: g.carreteX, y: g.carreteY, width: g.carreteAncho, height: g.carreteAlto)
        let forma = Path(roundedRect: r, cornerRadius: 12)
        c.fill(forma, with: .color(Tinta.tinta.opacity(0.05)))
        var k = c
        k.clip(to: forma)
        var x = r.minX + 3
        while x < r.maxX {
            k.fill(Path(roundedRect: CGRect(x: x, y: r.minY + 4, width: 14, height: r.height - 8), cornerRadius: 3),
                   with: .color(Tinta.tinta.opacity(0.07)))
            x += 17
        }
        c.draw(Text("TU CARRETE").font(.system(size: 10.5, weight: .semibold)).tracking(0.9).foregroundStyle(Tinta.suave),
               at: CGPoint(x: r.midX, y: r.maxY + 10), anchor: .center)
    }

    private func carpeta(_ gc: inout GraphicsContext, _ cp: Rio.Carpeta, _ g: Rio.Geometria, n: Int?) {
        let p = g.centro(cp), i = cp.rawValue
        var c = gc
        c.translateBy(x: p.x, y: p.y)
        let s = 1 + 0.08 * latidoCarpeta[i]
        c.scaleBy(x: s, y: s)
        let cuerpo = CGRect(x: -35, y: -26, width: 70, height: 52)
        c.fill(Path(roundedRect: CGRect(x: -29, y: -32, width: 26, height: 10), cornerRadius: 4), with: .color(Self.papel))
        c.fill(Path(roundedRect: cuerpo, cornerRadius: 9), with: .color(Self.papel))
        c.fill(Path(roundedRect: CGRect(x: -35, y: 12, width: 70, height: 14), cornerRadius: 9), with: .color(Self.papelOscuro))
        c.fill(Path(ellipseIn: CGRect(x: -5, y: -22, width: 10, height: 10)), with: .color(Color(hex: Self.colores4[i])))
        if (n ?? 0) > 0, let id = ultimaEn[i] ?? muestra[i] {
            var m = c
            m.translateBy(x: 0, y: -6)
            m.rotate(by: .degrees(Double(i % 2 == 0 ? -4 : 3)))
            miniatura(&m, id, lado: 26)
        }
        gc.draw(Text(cp.titulo(hoy: hoy)).font(.system(size: 11.5, weight: .bold)).foregroundStyle(Tinta.tinta),
                at: CGPoint(x: p.x, y: p.y + 34), anchor: .top)
        if let n {
            gc.draw(Text(ActividadReglas.miles(n)).font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(Tinta.suave),
                    at: CGPoint(x: p.x, y: p.y + 49), anchor: .top)
        }
    }

    /// «Para revisar»: una cubeta abierta, con borde de rayas coral.
    private func cubeta(_ gc: inout GraphicsContext, _ g: Rio.Geometria, n: Int?) {
        let p = g.centro(.revisar)
        var c = gc
        c.translateBy(x: p.x, y: p.y)
        let s = 1 + 0.08 * latidoCarpeta[Rio.Carpeta.revisar.rawValue]
        c.scaleBy(x: s, y: s)
        var borde = Path()
        borde.move(to: CGPoint(x: -42, y: -20))
        borde.addLine(to: CGPoint(x: -42, y: 4))
        borde.addQuadCurve(to: CGPoint(x: -26, y: 20), control: CGPoint(x: -42, y: 20))
        borde.addLine(to: CGPoint(x: 26, y: 20))
        borde.addQuadCurve(to: CGPoint(x: 42, y: 4), control: CGPoint(x: 42, y: 20))
        borde.addLine(to: CGPoint(x: 42, y: -20))
        c.fill(borde, with: .color(Self.coral.opacity(0.07)))
        c.stroke(borde, with: .color(Self.coral), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
        if (n ?? 0) > 0, let id = ultimaEn[Rio.Carpeta.revisar.rawValue] ?? muestra[Rio.Carpeta.revisar.rawValue] {
            var m = c
            m.translateBy(x: -14, y: 2)
            m.rotate(by: .degrees(-8))
            miniatura(&m, id, lado: 22)
        }
        gc.draw(Text("Para revisar").font(.system(size: 11.5, weight: .bold)).foregroundStyle(Self.coral),
                at: CGPoint(x: p.x, y: p.y + 26), anchor: .top)
        if let n {
            gc.draw(Text(ActividadReglas.miles(n)).font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(Tinta.suave),
                    at: CGPoint(x: p.x, y: p.y + 41), anchor: .top)
        }
    }

    private func gota(_ gc: inout GraphicsContext, _ o: Rio.Gota) {
        var c = gc
        c.translateBy(x: o.pos.x, y: o.pos.y)
        c.rotate(by: .degrees(o.giro))
        let e = max(0.05, o.escala)
        c.scaleBy(x: e, y: e)
        miniatura(&c, o.id, lado: Rio.lado)
    }

    /// Una miniatura con su borde blanco y su sombra, centrada en el origen.
    private func miniatura(_ c: inout GraphicsContext, _ id: String, lado l: Double) {
        let r = CGRect(x: -l / 2, y: -l / 2, width: l, height: l)
        c.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 1.5), cornerRadius: l * 0.24), with: .color(Color.black.opacity(0.12)))
        c.fill(Path(roundedRect: r.insetBy(dx: -1.5, dy: -1.5), cornerRadius: l * 0.26), with: .color(Color.white))
        let forma = Path(roundedRect: r, cornerRadius: l * 0.22)
        guard let im = imagenes[id] else {
            c.fill(forma, with: .color(Self.papel))
            return
        }
        var k = c
        k.clip(to: forma)
        let t = im.size, esc = max(r.width / max(1, t.width), r.height / max(1, t.height))
        let w = t.width * esc, h = t.height * esc
        k.draw(Image(uiImage: im), in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
    }

    /// Uno de Los 4: baja de arriba (de la isla) a cuidar su desvío, flota apenas y late cuando pasa una foto.
    private func punto(_ gc: inout GraphicsContext, _ i: Int, _ g: Rio.Geometria) {
        let destino = Rio.guardia(i, g)
        let salida = Rio.P(g.ancho / 2 + Double(i) * 14 - 21, -12)
        let u = Rio.suave(min(1, max(0, (fuera - Double(i) * 0.15) / 1.1)))
        let ctrl = Rio.P((salida.x + destino.x) / 2 + Double(i * 2 - 3) * 25, min(salida.y, destino.y) + 40)
        var q = Rio.bezier(salida, ctrl, destino, u)
        if u >= 1 { q.y += sin(fuera * 3 + Double(i)) * 2.2 }
        let rad = 5.5 * (1 + 0.7 * latido4[i])
        let color = Color(hex: Self.colores4[i])
        let centro = CGPoint(x: q.x, y: q.y)
        func circulo(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: centro.x - r, y: centro.y - r, width: r * 2, height: r * 2)) }
        gc.fill(circulo(rad * 2.1), with: .color(color.opacity(0.22)))
        gc.fill(circulo(rad + 1.6), with: .color(i == 3 ? Color(hex: 0xAEB8D0) : Color.white))
        gc.fill(circulo(rad), with: .color(color))
    }
}

/// Revisar lo que sobra: cada foto con su motivo; un toque la guarda (corazón: sale del plan), otro la vuelve a poner.
/// Abajo, «Mover a eliminados»: pide el sí de Alma (el confirmationDialog de OrdenarVista) y después iOS pregunta el suyo.
struct RevisarFotosVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    /// Abre la pregunta de Alma en OrdenarVista (nunca mueve nada por sí sola).
    let mover: () -> Void
    typealias R = OrdenarReglas
    private let columnas = [GridItem(.adaptive(minimum: 96), spacing: 4)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Revisar lo que sobra").font(Tipo.serif(30)).accessibilityAddTraits(.isHeader)
                Text("Toca una foto para guardarla: sale del plan y no se elimina. Nunca se sugieren fotos con personas, paisajes, arte, fotos bonitas ni favoritas.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                HStack {
                    Button("Guardar todas") { f.guardar = Set(f.sugerencias.map { $0.id }) }
                    Spacer()
                    Button("Marcar todas") { f.guardar = [] }
                }.font(Tipo.sans(13, .medium))
                ForEach(motivos, id: \.self) { m in
                    let ids = f.sugerencias.filter { $0.motivo == m }.map { $0.id }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(m.texto) · \(ids.count)").font(Tipo.sans(12, .medium)).foregroundStyle(Tinta.suave)
                        LazyVGrid(columns: columnas, spacing: 4) {
                            ForEach(ids, id: \.self) { id in
                                CeldaFotoOrdenar(id: id, guardada: f.guardar.contains(id)) { f.alternar(id) }
                            }
                        }
                    }
                }
                if f.sugerencias.isEmpty {
                    Text("No hay nada sugerido para eliminar.").font(Tipo.sans(14))
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            BotonRio(titulo: f.aEliminar.isEmpty ? "No queda nada por mover" : "Mover a eliminados (\(f.aEliminar.count) · \(R.texto(bytes: f.liberable)))",
                     oscuro: true) { mover() }
                .disabled(f.aEliminar.isEmpty)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(Tinta.papel.opacity(0.96))
        }
        .background(FondoAtardecer())
        .navigationTitle("\(f.aEliminar.count) · \(R.texto(bytes: f.liberable))")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var motivos: [R.Motivo] {
        var vistos: [R.Motivo] = []
        for s in f.sugerencias where !vistos.contains(s.motivo) { vistos.append(s.motivo) }
        return vistos
    }
}


struct CeldaFotoOrdenar: View {
    let id: String
    let guardada: Bool
    let tocar: () -> Void
    @State private var imagen: UIImage?

    var body: some View {
        Button(action: tocar) {
            ZStack(alignment: .topTrailing) {
                Color.black.opacity(0.06)
                    .overlay { if let i = imagen { Image(uiImage: i).resizable().scaledToFill() } }
                    .clipped()
                    .opacity(guardada ? 0.45 : 1)
                Image(systemName: guardada ? "heart.circle.fill" : "trash.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.white, guardada ? Tinta.peach : Color.black.opacity(0.55))
                    .padding(5)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(guardada ? "Se guarda. Toca para eliminarla." : "Se elimina. Toca para guardarla.")
        .onAppear { MiniaturasFotos.shared.pedir(id, lado: 110) { imagen = $0 } }
    }
}

// MARK: - Archivos

struct TarjetaArchivosOrdenar: View {
    @ObservedObject private var a = OrdenarArchivos.shared
    @Binding var eligiendoCarpeta: Bool
    @Binding var confirmarMover: Bool
    typealias R = OrdenarReglas

    var body: some View {
        Section {
            Button { eligiendoCarpeta = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(a.carpetaNombre == nil ? "Elegir una carpeta" : "Carpeta: \(a.carpetaNombre!)", systemImage: "folder").font(Tipo.sans(15, .medium))
                    Text("El mismo selector de Archivos de cuando subes un archivo: iCloud Drive, En mi iPhone o la que quieras.")
                        .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }.disabled(a.paso.trabajando)
            if a.carpetaNombre != nil {
                Toggle("Incluir subcarpetas", isOn: $a.incluirSubcarpetas).font(Tipo.sans(14)).disabled(a.paso.trabajando)
                estado
                if !a.plan.isEmpty { planVista }
                botones
            }
            if let t = a.aviso { Text(t).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        } header: {
            Text("Archivos").font(Tipo.sans(12, .medium))
        } footer: {
            Text("Cada archivo va a Categoría/Año (Documentos/2026, Fotos/2025, Contratos, Facturas, Capturas…) con un nombre claro: AAAA-MM-DD · nombre. Lo repetido, las capturas de más de 30 días y los comprimidos de más de un año van a «Para revisar · eliminar». Nada se borra.")
                .font(Tipo.sans(11))
        }
    }

    @ViewBuilder private var estado: some View {
        switch a.paso {
        case .inicio:
            EmptyView()
        case .analizando:
            HStack { ProgressView(); Text("Analizando la carpeta…").font(Tipo.sans(13)); Spacer(); Button("Cancelar") { a.cancelar() }.font(Tipo.sans(12)) }
        case .ordenando(let h, let t):
            VStack(alignment: .leading, spacing: 6) {
                Text("Moviendo: \(h) de \(t)").font(Tipo.sans(13))
                ProgressView(value: t > 0 ? Double(h) / Double(t) : 0)
            }
        case .listo:
            Label(a.plan.isEmpty ? "Todo está en su lugar (\(a.revisados) archivos)." : "\(a.revisados) archivos · \(a.plan.count) por mover",
                  systemImage: "checkmark.circle.fill").font(Tipo.sans(14, .medium))
            if a.enNube > 0 {
                Text("\(a.enNube) están solo en iCloud y no se tocan. Bájalos en Archivos si quieres ordenarlos.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
        case .ordenado:
            EmptyView()
        case .fallo(let t):
            Text(t).font(Tipo.sans(13)).foregroundStyle(.red)
        }
    }

    @ViewBuilder private var planVista: some View {
        if !a.aOrdenar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aOrdenar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aOrdenar.count > 300 { Text("y \(a.aOrdenar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Se ordenan \(a.aOrdenar.count)").font(Tipo.sans(14, .medium))
            }
        }
        if !a.aRevisar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aRevisar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aRevisar.count > 300 { Text("y \(a.aRevisar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Para revisar · eliminar: \(a.aRevisar.count) · \(R.texto(bytes: a.bytesRevisar))").font(Tipo.sans(14, .medium))
            }
        }
    }

    private func filaMovimiento(_ m: R.Movimiento) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text((m.desde as NSString).lastPathComponent).font(Tipo.sans(13)).lineLimit(1)
            Text("→ " + m.hasta).font(Tipo.sans(11)).foregroundStyle(Tinta.suave).lineLimit(2)
            if let mo = m.motivo { Text(mo.texto).font(Tipo.sans(11, .medium)).foregroundStyle(Tinta.peach) }
        }
    }

    @ViewBuilder private var botones: some View {
        if !a.paso.trabajando {
            Button { a.analizar() } label: {
                Label(a.plan.isEmpty && a.paso != .listo ? "Analizar la carpeta" : "Analizar otra vez", systemImage: "magnifyingglass").font(Tipo.sans(15, .medium))
            }
            if !a.plan.isEmpty {
                Button { confirmarMover = true } label: {
                    Label("Ordenar (\(a.plan.count))", systemImage: "folder.badge.gearshape").font(Tipo.sans(15, .medium))
                }
            }
            if !a.hechos.isEmpty {
                Button { a.deshacer() } label: {
                    Label("Deshacer lo último", systemImage: "arrow.uturn.backward").font(Tipo.sans(15, .medium))
                }
            }
        }
    }
}
