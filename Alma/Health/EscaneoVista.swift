import AVFoundation
import SceneKit
import SwiftUI
#if !targetEnvironment(simulator)
import RealityKit
#endif

/// Dónde vive un escaneo: solo en este teléfono, cifrado con el bloqueo del iPhone y fuera de la copia de iCloud.
/// Nada de esta pantalla usa la red ni el Hub: lo cuida «Probar el escaneo» (testflight.yml). Es privado a este archivo a
/// propósito: el compilador no deja que otra parte de la app lea el cuerpo de nadie.
private enum EscaneoGuardado {
    static var raiz: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Escaneo", isDirectory: true) }
    static func carpeta(_ p: EscaneoParte, enCurso: Bool = false) -> URL { raiz.appendingPathComponent(EscaneoReglas.carpeta(p, enCurso: enCurso), isDirectory: true) }
    static func modelo(_ p: EscaneoParte) -> URL? {
        let u = carpeta(p).appendingPathComponent(EscaneoReglas.archivo)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    static func nueva(_ p: EscaneoParte) throws -> URL {
        let f = FileManager.default, u = carpeta(p, enCurso: true), cifrado: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
        try? f.removeItem(at: u)
        try f.createDirectory(at: raiz, withIntermediateDirectories: true, attributes: cifrado)
        var r = raiz, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try r.setResourceValues(v)
        for n in ["Fotos", "Puntos"] { try f.createDirectory(at: u.appendingPathComponent(n, isDirectory: true), withIntermediateDirectories: true, attributes: cifrado) }
        return u
    }
    /// El nuevo reemplaza al anterior solo cuando ya está armado. Las fotos se borran ahí mismo: ya no hacen falta.
    static func acepta(_ p: EscaneoParte) throws {
        let f = FileManager.default, nuevo = carpeta(p, enCurso: true), final = carpeta(p), m = nuevo.appendingPathComponent(EscaneoReglas.archivo)
        for n in ["Fotos", "Puntos"] {
            let u = nuevo.appendingPathComponent(n, isDirectory: true)
            if f.fileExists(atPath: u.path) { try f.removeItem(at: u) }
        }
        // Se pone y se lee de vuelta: si el modelo no queda cifrado, no se guarda.
        try f.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: m.path)
        guard try f.attributesOfItem(atPath: m.path)[.protectionKey] as? FileProtectionType == .complete else { throw CocoaError(.fileWriteNoPermission) }
        if f.fileExists(atPath: final.path) { _ = try f.replaceItemAt(final, withItemAt: nuevo) } else { try f.moveItem(at: nuevo, to: final) }
    }
    /// Borra lo guardado y lo que haya quedado a medias (o solo una de las dos cosas: EscaneoReglas.carpetasQueBorra), y dice
    /// si de verdad ya no está.
    @discardableResult static func borra(_ p: EscaneoParte, soloEnCurso: Bool = false, soloGuardado: Bool = false) -> Bool {
        let f = FileManager.default
        let us = EscaneoReglas.carpetasQueBorra(p, soloEnCurso: soloEnCurso, soloGuardado: soloGuardado).map { raiz.appendingPathComponent($0, isDirectory: true) }
        us.forEach { try? f.removeItem(at: $0) }
        return !us.contains { f.fileExists(atPath: $0.path) }
    }
    static var libre: Int64? { (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage }
}

@MainActor final class EscaneoModelo: ObservableObject {
    enum Paso: Equatable { case inicio, preparar, camara, armando(Double), listo, falla(String) }
    @Published var paso: Paso = .inicio
    @Published var parte: EscaneoParte = .cuerpo
    @Published var fotos = 0
    @Published var vueltas = 0
    @Published var avisos: Set<EscaneoAviso> = []
    private var tareas: [Task<Void, Never>] = []

    /// Fotos a medias de un escaneo que se cortó (la app se cerró a la fuerza). Corre al arrancar Alma, cuando Alma vuelve al
    /// frente, al abrir esta pantalla y unos segundos después de soltar un escaneo; nunca mientras hay uno en curso.
    static func limpiaRestos() {
        guard !despierta else { return }
        EscaneoParte.allCases.forEach { EscaneoGuardado.borra($0, soloEnCurso: true) }
    }
    /// La cámara de Apple puede seguir escribiendo un momento después de cancelar: la limpieza se repite sola un poco más tarde.
    private static func repasa() {
        for s in EscaneoReglas.repasos {
            Task {
                try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
                EscaneoModelo.limpiaRestos()
            }
        }
    }
    func borrar() { paso = EscaneoGuardado.borra(parte) ? .inicio : .falla(EscaneoReglas.noSeBorro) }

    func elegir(_ p: EscaneoParte) { parte = p; paso = EscaneoGuardado.modelo(p) == nil ? .preparar : .listo }
    /// Desde el avatar de Health se entra directo a repetir una parte. Solo vale al abrir: después manda la persona.
    func entra(_ e: EscaneoEntrada) {
        guard !entro else { return }
        entro = true
        guard paso == .inicio, let p = e.parte else { return }
        parte = p; paso = .preparar
    }
    private var entro = false
    /// Mientras escanea o arma, la pantalla no se apaga. Al soltarla queda como estaba (una llamada o la guía pueden pedirla).
    static private(set) var despierta = false
    private var antes = false, mia = false
    private func despierto(_ v: Bool) {
        guard v != mia else { return }
        mia = v
        if v { antes = UIApplication.shared.isIdleTimerDisabled }
        Self.despierta = v
        UIApplication.shared.isIdleTimerDisabled = v || antes
        if !v { Self.repasa() }
    }
    private func suelta() { tareas.forEach { $0.cancel() }; tareas = [] }
    private func falla(_ t: String) { suelta(); if mia { EscaneoGuardado.borra(parte, soloEnCurso: true) }; despierto(false); paso = .falla(t) }

#if targetEnvironment(simulator)
    static var conLidar: Bool { false }
    func empezar() { falla(EscaneoReglas.freno(conLidar: false, camaraNegada: false, libre: nil) ?? "") }
    func salir() { suelta(); despierto(false) }
#else
    static var conLidar: Bool { ObjectCaptureSession.isSupported && PhotogrammetrySession.isSupported }
    @Published private(set) var sesion: ObjectCaptureSession?
    @Published private(set) var estado: ObjectCaptureSession.CaptureState = .initializing
    private var armado: PhotogrammetrySession?

    func empezar() {
        guard !Self.despierta else { paso = .falla("Ya hay un escaneo abierto en otra ventana."); return }
        despierto(true)
        Task {
            var permiso = AVCaptureDevice.authorizationStatus(for: .video)
            if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
            guard mia else { return }   // cerró la pantalla mientras iOS preguntaba
            if let f = EscaneoReglas.freno(conLidar: Self.conLidar, camaraNegada: permiso != .authorized, libre: EscaneoGuardado.libre) { return falla(f) }
            do {
                let u = try EscaneoGuardado.nueva(parte), s = ObjectCaptureSession()
                var c = ObjectCaptureSession.Configuration()
                c.checkpointDirectory = u.appendingPathComponent("Puntos", isDirectory: true)
                fotos = 0; vueltas = 0; avisos = []; estado = .initializing
                s.start(imagesDirectory: u.appendingPathComponent("Fotos", isDirectory: true), configuration: c)
                sesion = s; paso = .camara; escucha(s)
            } catch { falla("No se pudo preparar el escaneo. Prueba otra vez.") }
        }
    }

    private func escucha(_ s: ObjectCaptureSession) {
        tareas = [
            Task { [weak self] in for await e in s.stateUpdates { self?.cambia(e) } },
            Task { [weak self] in for await n in s.numberOfShotsTakenUpdates { self?.fotos = n } },
            Task { [weak self] in for await v in s.userCompletedScanPassUpdates where v { self?.vueltas += 1 } },
            Task { [weak self] in for await f in s.feedbackUpdates { self?.avisos = Set(f.compactMap(Self.aviso)) } },
            // La cámara de Apple no siempre avisa cuando cambia de estado, y la pantalla se quedaba en «Preparando la cámara…»
            // (Juan, 29-dic-2026). Cada medio segundo se mira el estado de verdad; si la cámara no arranca en
            // EscaneoReglas.esperaCamara, se dice y se ofrece probar otra vez: nunca una espera sin fin.
            Task { [weak self] in
                var t = 0.0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(EscaneoReglas.pasoVigia * 1_000_000_000))
                    guard let self, !Task.isCancelled, self.sesion === s else { return }
                    if s.state != self.estado { self.cambia(s.state) }
                    guard self.sesion === s else { return }
                    t += EscaneoReglas.pasoVigia
                    if EscaneoReglas.camaraSePego(lista: self.estado != .initializing, segundos: t) {
                        s.cancel(); self.sesion = nil; self.falla(EscaneoReglas.camaraPegada); return
                    }
                }
            }
        ]
    }

    nonisolated private static func aviso(_ f: ObjectCaptureSession.Feedback) -> EscaneoAviso? {
        switch f {
        case .environmentTooDark: return .muyOscuro
        case .environmentLowLight: return .pocaLuz
        case .movingTooFast: return .muyRapido
        case .outOfFieldOfView: return .fueraDeCuadro
        case .objectTooClose: return .muyCerca
        case .objectTooFar: return .muyLejos
        case .objectNotDetected: return .sinCaja
        default: return nil
        }
    }

    private func cambia(_ e: ObjectCaptureSession.CaptureState) {
        estado = e
        switch e {
        case .completed: sesion = nil; suelta(); arma()
        case .failed: sesion = nil; falla("La cámara se detuvo antes de terminar. Prueba otra vez.")
        default: break
        }
    }

    /// El botón de abajo: marca a la persona, empieza, otra vuelta.
    func sigue() {
        guard let s = sesion else { return }
        switch s.state {
        case .ready: _ = s.startDetecting()
        case .detecting: s.startCapturing()
        case .capturing: if s.userCompletedScanPass { s.beginNewScanPass() }
        default: break
        }
    }
    func termina() { sesion?.finish() }

    /// Arma el modelo en el propio teléfono. En iPhone Apple solo ofrece el detalle «reduced».
    private func arma() {
        paso = .armando(0)
        let p = parte, u = EscaneoGuardado.carpeta(p, enCurso: true)
        tareas = [Task { [weak self] in
            do {
                var c = PhotogrammetrySession.Configuration()
                c.checkpointDirectory = u.appendingPathComponent("Puntos", isDirectory: true)
                let s = try PhotogrammetrySession(input: u.appendingPathComponent("Fotos", isDirectory: true), configuration: c)
                self?.armado = s
                try s.process(requests: [.modelFile(url: u.appendingPathComponent(EscaneoReglas.archivo), detail: .reduced)])
                var bien = false
                salida: for try await o in s.outputs {
                    switch o {
                    case .requestProgress(_, let f): self?.paso = .armando(f)
                    case .requestComplete: bien = true
                    case .requestError(_, let e): throw e
                    case .processingComplete, .processingCancelled: break salida
                    default: break
                    }
                }
                guard let self, !Task.isCancelled else { return }
                self.armado = nil
                guard bien else { return self.falla("No alcanzó para armar el modelo. Da una vuelta más y prueba otra vez.") }
                try EscaneoGuardado.acepta(p)
                self.despierto(false); self.paso = .listo
            } catch {
                guard !Task.isCancelled else { return }
                self?.armado = nil
                self?.falla("No se pudo armar el modelo. Con más luz y más despacio suele salir.")
            }
        }]
    }

    func salir() {
        suelta(); sesion?.cancel(); sesion = nil; armado?.cancel(); armado = nil
        if mia { EscaneoGuardado.borra(parte, soloEnCurso: true) }
        despierto(false)
    }
#endif
}

/// Tu cuerpo en 3D: elegir la parte, prepararse, escanear, armar y girarlo con el dedo.
struct EscaneoVista: View {
    let entrada: EscaneoEntrada
    @StateObject private var m = EscaneoModelo()
    @Environment(\.dismiss) private var cerrar
    @State private var borrar = false
    @State private var tapada = UIScreen.main.isCaptured
    @State private var solo = false

    init(entrada: EscaneoEntrada = .inicio) { self.entrada = entrada }

    var body: some View {
        ZStack {
            Tinta.papel.ignoresSafeArea()
            switch m.paso {
            case .inicio: inicio
            case .preparar: preparar
            case .camara: camara
            case .armando(let f): armando(f)
            case .listo: listo
            case .falla(let t): falla(t)
            }
            // La tapa cubre el escaneo y no quita la cámara: así el cuerpo no queda en la vista previa de apps ni en una grabación.
            if tapada {
                VStack(spacing: 22) {
                    RocaAlma(diametro: RocaTokens.Tam.salud)
                    Text("Tu escaneo se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(16)).multilineTextAlignment(.center)
                }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
            }
            // La X va después de la tapa, o sea encima: con la pantalla grabándose también se puede salir.
            VStack {
                HStack {
                    Button { m.salir(); Portal.shared.pasar(tono: .claro) { cerrar() } } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).background(Circle().fill(.ultraThinMaterial)).foregroundStyle(Tinta.tinta)
                    }.accessibilityLabel("Cerrar")
                    Spacer()
                }
                Spacer()
            }.padding(18)
        }
        .onAppear { EscaneoModelo.limpiaRestos(); m.entra(entrada) }
        .onDisappear { m.salir() }
        .modifier(EscaneoVigia(tapada: $tapada))
        .foregroundStyle(Tinta.tinta)
        .preferredColorScheme(.light)
        .confirmationDialog("¿Borrar este escaneo?", isPresented: $borrar, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) { m.borrar() }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func hoja<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) { Spacer(minLength: 70); c() }
            .padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 560, maxHeight: .infinity, alignment: .bottomLeading)
    }

    private var inicio: some View {
        hoja {
            Text("Tu cuerpo\nen 3D").font(Tipo.serif(48))
            Text("Escanéate para que tu avatar se parezca más a ti. Se queda solo en este teléfono. Al armarlo, las fotos se borran.").font(Tipo.sans(16))
            ForEach(EscaneoParte.allCases) { p in
                Fila(p.nombre, EscaneoGuardado.modelo(p) == nil ? "Toca para empezar" : "Listo. Toca para verlo") { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }
                    .boton { m.elegir(p) }
            }
            Text("Solo adultos, y con su permiso.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
        }
    }

    @ViewBuilder private var preparar: some View {
        if solo { modoSolo } else { preparo }
    }
    private var preparo: some View {
        hoja {
            Text(m.parte.nombre).font(Tipo.serif(44))
            ForEach(m.parte.antes.dropLast(), id: \.self) { t in
                HStack(alignment: .firstTextBaseline, spacing: 12) { Circle().fill(Tinta.peach).frame(width: 7, height: 7); Text(t).font(Tipo.sans(16)) }
            }
            caminos
        }
    }

    @ViewBuilder private var camara: some View {
#if !targetEnvironment(simulator)
        if let s = m.sesion {
            ZStack(alignment: .bottom) {
                ObjectCaptureView(session: s).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text(guia).font(Tipo.sans(16, .semibold)).multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 12).background(Capsule().fill(.ultraThinMaterial))
                    if let b = botonCamara { Pildora(b) { m.sigue() } }
                    if m.estado == .capturing, EscaneoReglas.puedeTerminar(vueltas: m.vueltas, fotos: m.fotos) { BotonClaro("Terminar") { m.termina() }.frame(maxWidth: 260) }
                }.padding(.horizontal, 24).padding(.bottom, 30)
            }
        }
#endif
    }

#if !targetEnvironment(simulator)
    private var guia: String {
        if let a = EscaneoReglas.aviso(m.avisos) { return a.texto }
        switch m.estado {
        case .ready: return "Apunta al centro de la persona."
        case .detecting: return "Mueve la caja hasta cubrirla completa."
        case .capturing: return m.vueltas == 0 ? "Camina despacio a su alrededor." : "Vuelta \(m.vueltas) de \(m.parte.vueltas). Cambia de altura."
        case .finishing: return "Guardando las fotos…"
        default: return "Preparando la cámara…"
        }
    }
    private var botonCamara: String? {
        switch m.estado {
        case .ready: return "Marcar a la persona"
        case .detecting: return "Empezar"
        case .capturing: return m.vueltas > 0 && m.vueltas < m.parte.vueltas ? "Otra vuelta" : nil
        default: return nil
        }
    }
#endif

    private func armando(_ f: Double) -> some View {
        VStack(spacing: 22) {
            RocaAlma(diametro: RocaTokens.Tam.salud)
            Text("Armando tu 3D").font(Tipo.serif(40))
            Text(EscaneoReglas.progreso(f)).font(Tipo.sans(20, .semibold)).monospacedDigit()
            Text("Tarda unos minutos. Deja Alma abierta.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave)
        }.padding(24).multilineTextAlignment(.center)
    }

    private var listo: some View {
        ZStack(alignment: .bottom) {
            if let u = EscaneoGuardado.modelo(m.parte) { Modelo3D(archivo: u).ignoresSafeArea().accessibilityLabel("Tu escaneo en 3D. Arrástralo para girarlo") }
            HStack(spacing: 10) {
                BotonClaro("Repetir") { m.paso = .preparar }
                BotonClaro("Borrar", rojo: true) { borrar = true }
            }.padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 520)
        }
    }

    private func falla(_ t: String) -> some View {
        hoja {
            Text("Casi").font(Tipo.serif(48))
            Text(t).font(Tipo.sans(17))
            Pildora("Probar otra vez") { m.paso = .preparar }.padding(.top, 8)
        }
    }
}

/// Cuándo se tapa el cuerpo, en la pantalla del escaneo y en el avatar de Health: esta ventana no está al frente, o la
/// pantalla se graba o se duplica. Mira la ventana (scenePhase), no solo la app: en el iPad, una ventana de Alma que quedó
/// atrás sigue tapada aunque otra esté al frente. Una sola cuenta (EscaneoReglas.tapada) para todos los avisos.
private struct EscaneoVigia: ViewModifier {
    @Binding var tapada: Bool
    @Environment(\.scenePhase) private var fase

    init(tapada: Binding<Bool>) { _tapada = tapada }

    private func cuenta(_ f: ScenePhase) -> Bool {
        EscaneoReglas.tapada(ventanaAlFrente: f == .active, appAlFrente: UIApplication.shared.applicationState == .active,
                             ventanas: UIApplication.shared.connectedScenes.count, grabando: UIScreen.main.isCaptured)
    }

    func body(content: Content) -> some View {
        content
            .onAppear { tapada = cuenta(fase) }
            .onChange(of: fase) { _, f in tapada = f != .active || cuenta(f) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = cuenta(fase) }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = cuenta(fase) }
    }
}

/// El modelo guardado, para girarlo y acercarlo con los dedos.
private struct Modelo3D: UIViewRepresentable {
    let archivo: URL
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = try? SCNScene(url: archivo)
        v.backgroundColor = .clear
        v.allowsCameraControl = true
        v.autoenablesDefaultLighting = true
        v.antialiasingMode = .multisampling4X
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {}
}

/// Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md): en Health el cuerpo se ve solo como silueta, en un solo lugar.
/// Tu avatar, la portada de Health (Juan, 28-dic-2026: «la persona debería poder verse a ellos mismos», «Siempre como
/// neblina»; 29-dic-2026: «la página principal de Health… va a ser el 3D»): el cubo llena lo que le den (en la portada, la
/// pantalla entera). Si ya hay un escaneo guardado, se ve su silueta dentro del cubo (el cuerpo en sombra, sin piel ni
/// textura, sobre fondo claro), saliendo de la neblina y respirando con el ritmo de Alma; si no, el mismo cubo con su neblina
/// invita a escanearse. Vive en este archivo a propósito: es el único que puede leer el modelo, y de aquí no sale a ningún
/// lado. Las cuentas: AvatarReglas (prueba: Pruebas/Escaneo).
struct EscaneoAvatar: View {
    @State private var parte = EscaneoAvatar.guardada
    @State private var entrada: EscaneoEntrada?
    @State private var tapada = UIScreen.main.isCaptured
    @State private var aLaVista = false
    @State private var listo = false
    @State private var roto = false
    @State private var borrar = false
    @State private var aviso: String?
    @Environment(\.accessibilityReduceMotion) private var quieto
    /// Lo que la portada ocupa en cada orilla con lo suyo (la firma, los datos, «Ver más datos»): los botones del cubo y la
    /// invitación se quedan dentro de lo que sobra. La silueta y la neblina sí llenan todo.
    private var orillas = EdgeInsets()
    /// La portada quedó tapada por otra pantalla (Más datos): el modelo deja de dibujarse y de respirar hasta que vuelva.
    private var detenido = false

    /// Solo mira si el archivo está: no lo abre.
    nonisolated private static var guardada: EscaneoParte? {
        AvatarReglas.parte(hayCuerpo: EscaneoGuardado.modelo(.cuerpo) != nil, hayCara: EscaneoGuardado.modelo(.cara) != nil)
    }

    /// El mismo cubo, dejando libres esas orillas para lo que la portada pone encima.
    func aire(_ e: EdgeInsets) -> EscaneoAvatar { var c = self; c.orillas = e; return c }
    /// El mismo cubo, detenido mientras otra pantalla lo tapa. Se puede poner varias veces (Más datos, Mi cuerpo): basta una.
    func pausa(_ si: Bool) -> EscaneoAvatar { var c = self; c.detenido = c.detenido || si; return c }

    var body: some View {
        // Un contenedor fijo: la pantalla del escaneo y la pregunta de borrar no se caen cuando la silueta aparece o se va.
        cubo
            .onAppear { busca() }
            .modifier(EscaneoVigia(tapada: $tapada))
            .fullScreenCover(item: $entrada, onDismiss: { busca() }) { e in EscaneoVista(entrada: e) }
            .confirmationDialog(parte.map(EscaneoReglas.preguntaBorrar) ?? "¿Borrar este escaneo?", isPresented: $borrar, titleVisibility: .visible) {
                Button("Borrar", role: .destructive) { borra() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borra de este teléfono y no se puede recuperar.")
            }
    }

    /// Lo que hay guardado ahora: al entrar y al volver de la pantalla del escaneo.
    private func busca() { parte = EscaneoAvatar.guardada; roto = false; aviso = nil }

    /// Borra siempre lo guardado, y solo lo guardado: un escaneo que otra ventana tenga a medias se queda quieto. Lo que
    /// haya quedado a medias sin nadie escaneando lo recoge la limpieza de siempre.
    private func borra() {
        guard let p = parte else { return }
        let bien = EscaneoGuardado.borra(p, soloGuardado: true)
        EscaneoModelo.limpiaRestos()
        busca()
        if !bien { aviso = EscaneoReglas.noSeBorro }
    }

    /// Sin escaneo: el mismo cubo con su neblina, y la invitación a hacerlo.
    private var invita: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tu cuerpo en 3D").font(Tipo.serif(40)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text("Escanéate con tu iPhone y aquí verás tu silueta. Se queda solo en este teléfono.").font(Tipo.sans(15)).fixedSize(horizontal: false, vertical: true)
            Pildora("Hazte tu escaneo") { Portal.shared.pasar(tono: .claro) { entrada = .inicio } }
                .padding(.top, 4).accessibilityHint("Abre el escaneo de tu cara o tu cuerpo")
        }
        .frame(maxWidth: 420, alignment: .leading)
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var cubo: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color.white, Tinta.papel], startPoint: .top, endPoint: .bottom)
                if let p = parte {
                    if roto {
                        Text("No se pudo abrir tu escaneo. Sal de Health y vuelve a entrar; si sigue igual, repítelo.").font(Tipo.sans(15)).multilineTextAlignment(.center)
                            .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if entrada == nil, let u = EscaneoGuardado.modelo(p) {
                        if !listo { Text("Abriendo tu avatar…").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity, maxHeight: .infinity) }
                        // Mientras la pantalla del escaneo está abierta el modelo se suelta: armar uno nuevo necesita toda la memoria.
                        Avatar3D(archivo: u, parte: p, forma: AvatarReglas.forma(ancho: Double(g.size.width), alto: Double(g.size.height)), quieto: quieto,
                                 activo: AvatarReglas.corre(tapada: tapada, aLaVista: aLaVista && !detenido)) { bien in
                            listo = bien; roto = !bien
                        }
                        .id(p)
                        .onDisappear { listo = false }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Tu silueta en 3D. Arrástrala de lado para girarla; con dos dedos se acerca y se aleja")
                        .accessibilityAddTraits(.isImage)
                    }
                }
                // Neblina clara: la silueta se va aclarando y se pierde hacia abajo, no se para sobre un piso.
                LinearGradient(stops: AvatarReglas.neblinaParadas.map { Gradient.Stop(color: Tinta.papel.opacity($0.alfa), location: CGFloat($0.en)) },
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: g.size.height * CGFloat(AvatarReglas.neblina)).allowsHitTesting(false).accessibilityHidden(true)
                // La tapa cubre el cuerpo si Alma no está al frente o la pantalla se graba; los botones quedan encima.
                if tapada {
                    if parte != nil {
                        Text("Tu avatar se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(14)).multilineTextAlignment(.center)
                            .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel)
                    }
                }
                Group {
                    if let p = parte {
                        VStack(alignment: .leading, spacing: 8) {
                            if let aviso { Text(aviso).font(Tipo.sans(13)).fixedSize(horizontal: false, vertical: true) }
                            HStack(spacing: 8) {
                                chico("Repetir escaneo") { Portal.shared.pasar(tono: .claro) { entrada = .repetir(p) } }
                                chico("Borrar", rojo: true) { borrar = true }
                                Spacer(minLength: 0)
                            }
                        }.padding(12)
                    } else {
                        invita
                    }
                }
                .padding(orillas)
                // El cubo no baja: con letra muy grande, sus botones y su invitación no crecen hasta cortarse.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(maxWidth: .infinity, idealHeight: CGFloat(AvatarReglas.alto), maxHeight: .infinity)
        .foregroundStyle(Tinta.tinta)
        .environment(\.colorScheme, .light)
        .background(GeometryReader { g in
            let marco = g.frame(in: .global)
            let seVe = AvatarReglas.aLaVista(arriba: Double(marco.minY), abajo: Double(marco.maxY), pantalla: Double(UIScreen.main.bounds.height))
            Color.clear.onAppear { aLaVista = seVe }.onChange(of: seVe) { _, v in aLaVista = v }
        })
    }

    /// Botón chico del cubo: blanco sobre la neblina, con 44 pt de alto para el dedo.
    private func chico(_ t: String, rojo: Bool = false, _ accion: @escaping () -> Void) -> some View {
        Text(t.uppercased()).tracking(1.5).font(Tipo.sans(11, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(Color.white)).foregroundStyle(rojo ? Color(hex: 0xB5624E) : Tinta.tinta)
            .boton(accion)
    }
}

/// El modelo del avatar en su cubo: a altura 1 y en silueta, gira solo de lado con un dedo (con inercia), se acerca con dos
/// dedos y respira. La cámara se acomoda a la forma del cubo (de pie, acostado, iPad) para que la silueta no se corte. Se lee desde su lugar (cifrado, fuera de iCloud), fuera del hilo principal, y se suelta al salir de la
/// pantalla. La silueta se pone solo en memoria: el archivo guardado no se toca y su textura ni se dibuja.
private struct Avatar3D: UIViewRepresentable {
    let archivo: URL, parte: EscaneoParte, forma: Double, quieto: Bool, activo: Bool
    /// Avisa cuando el modelo ya se ve (true) o no se pudo abrir (false).
    let llego: (Bool) -> Void

    func makeCoordinator() -> Motor { Motor(parte, forma: forma) }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.autoenablesDefaultLighting = false   // la escena trae sus luces: una pareja y dos de contra
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = Motor.calmado
        context.coordinator.monta(v, archivo: archivo, quieto: quieto, activo: activo, llego: llego)
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) { context.coordinator.ajusta(forma: forma, quieto: quieto, activo: activo) }
    static func dismantleUIView(_ v: SCNView, coordinator: Motor) { coordinator.suelta() }

    /// Lo armado fuera del hilo principal: la escena con el modelo ya centrado, a altura 1 y en silueta, los nodos que se
    /// mueven y el giro con que abre.
    struct Armado { let escena: SCNScene, giro: SCNNode, aire: SCNNode, ojo: SCNNode, angulo: Double }

    @MainActor final class Motor: NSObject, UIGestureRecognizerDelegate {
        /// Cuadros por segundo: mientras solo respira, 30; con el dedo encima o en la inercia, 60.
        static let calmado = 30, conDedo = 60
        private let parte: EscaneoParte
        private weak var vista: SCNView?
        private var giro: SCNNode?, aire: SCNNode?, ojo: SCNNode?
        private var angulo = 0.0, alArrastrar = 0.0, alPellizcar = 0.0, distancia: Double
        private var suelto: (angulo: Double, velocidad: Double, cuando: Double)?
        private var quieto = false, activo = true, vivo = true, ultimoToque = 0.0
        /// La forma del cubo (ancho entre alto) y si la persona ya lo acercó o lo alejó con los dedos.
        private var forma: Double, movida = false
        private var llego: ((Bool) -> Void)?

        init(_ p: EscaneoParte, forma f: Double) {
            parte = p
            forma = f
            distancia = AvatarReglas.distanciaInicial(p, forma: f)
            super.init()
        }

        func monta(_ v: SCNView, archivo: URL, quieto q: Bool, activo a: Bool, llego: @escaping (Bool) -> Void) {
            vista = v; quieto = q; activo = a; self.llego = llego
            let pan = UIPanGestureRecognizer(target: self, action: #selector(arrastra(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            v.addGestureRecognizer(pan)
            v.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pellizca(_:))))
            Task.detached(priority: .userInitiated) { [weak self] in
                let armado = Motor.arma(archivo)
                await self?.llega(armado)
            }
        }

        /// Lee el modelo desde su carpeta, sin copiarlo a ningún lado, y lo acomoda: en silueta, centrado, con los pies en 0,
        /// altura 1 y de perfil.
        nonisolated private static func arma(_ u: URL) -> Armado? {
            guard let e = try? SCNScene(url: u, options: nil) else { return nil }
            let caja = e.rootNode.boundingBox
            let alto = Double(caja.max.y - caja.min.y)
            guard alto.isFinite, alto > 0.001 else { return nil }
            // En Health solo la silueta: el cuerpo en sombra, sin piel ni textura. Se cambia en memoria, nunca en el archivo.
            // Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md).
            let sombra = SCNMaterial()
            sombra.lightingModel = .lambert
            sombra.diffuse.contents = UIColor(white: CGFloat(AvatarReglas.silueta), alpha: 1)
            e.rootNode.enumerateHierarchy { n, _ in
                if let g = n.geometry { g.materials = [sombra] }
            }
            let angulo = AvatarReglas.giroInicial(ancho: Double(caja.max.x - caja.min.x), fondo: Double(caja.max.z - caja.min.z))
            let k = Float(1 / alto), cuerpo = SCNNode(), aire = SCNNode(), giro = SCNNode(), ojo = SCNNode()
            for n in e.rootNode.childNodes { cuerpo.addChildNode(n) }
            let x: Float = -(caja.min.x + caja.max.x) / 2 * k, y: Float = -caja.min.y * k, z: Float = -(caja.min.z + caja.max.z) / 2 * k
            cuerpo.scale = SCNVector3(k, k, k)
            cuerpo.position = SCNVector3(x, y, z)
            aire.addChildNode(cuerpo)
            giro.addChildNode(aire)
            giro.eulerAngles.y = Float(angulo)
            e.rootNode.addChildNode(giro)
            // La luz: una pareja, que deja el cuerpo en su gris, y dos de contra (de atrás y de cada lado, hacia la cámara)
            // que apenas aclaran el borde. No giran con el modelo.
            let pareja = SCNLight()
            pareja.type = .ambient
            pareja.intensity = 1000
            let nodoPareja = SCNNode()
            nodoPareja.light = pareja
            e.rootNode.addChildNode(nodoPareja)
            for lado in [Float(-2), Float(2)] {
                let luz = SCNLight()
                luz.type = .directional
                luz.intensity = CGFloat(1000 * AvatarReglas.contra)
                let nodo = SCNNode()
                nodo.light = luz
                nodo.position = SCNVector3(lado, Float(1.2), Float(-2))
                e.rootNode.addChildNode(nodo)
                nodo.look(at: SCNVector3(Float(0), Float(0.6), Float(0)))
            }
            let c = SCNCamera()
            c.fieldOfView = CGFloat(AvatarReglas.lente)
            c.zNear = 0.05
            c.zFar = 30
            ojo.camera = c
            e.rootNode.addChildNode(ojo)
            return Armado(escena: e, giro: giro, aire: aire, ojo: ojo, angulo: angulo)
        }

        private func llega(_ a: Armado?) {
            guard vivo, let v = vista else { return }
            guard let a else { llego?(false); return }
            giro = a.giro; aire = a.aire; ojo = a.ojo; angulo = a.angulo
            encuadra()
            v.scene = a.escena
            v.pointOfView = a.ojo
            respira()
            corre()
            llego?(true)
        }

        func ajusta(forma f: Double, quieto q: Bool, activo a: Bool) {
            activo = a
            if f != forma {
                forma = f
                distancia = AvatarReglas.distancia(parte, desde: distancia, movida: movida, forma: f)
                encuadra()
            }
            if q != quieto { quieto = q; respira() }
            corre()
        }

        /// Al salir de la pantalla se suelta todo: la escena, el modelo y los gestos.
        func suelta() {
            vivo = false
            giro?.removeAllActions()
            aire?.removeAllActions()
            if let v = vista {
                v.gestureRecognizers?.forEach { v.removeGestureRecognizer($0) }
                v.isPlaying = false
                v.pointOfView = nil
                v.scene = nil
            }
            giro = nil; aire = nil; ojo = nil; vista = nil; llego = nil
        }

        /// Solo corre cuando se ve; con Reducir movimiento no hay nada que animar y se dibuja solo al tocarlo.
        private func corre() {
            guard let v = vista else { return }
            v.scene?.isPaused = !activo
            v.isPlaying = activo && !quieto
        }

        private func encuadra() {
            let y = Float(AvatarReglas.altura(parte, distancia: distancia, forma: forma)), z = Float(distancia)
            ojo?.position = SCNVector3(Float(0), y, z)
        }

        private func respira() {
            guard let aire else { return }
            aire.removeAction(forKey: "respira")
            aire.scale = SCNVector3(1, 1, 1)
            if !quieto { aire.runAction(Motor.respiro(), forKey: "respira") }
        }

        /// El pulso, con el mismo reloj de la roca: las dos respiran a la vez. Corre en el hilo de SceneKit: solo toca su nodo.
        nonisolated private static func respiro() -> SCNAction {
            SCNAction.repeatForever(SCNAction.customAction(duration: AvatarReglas.ciclo) { n, _ in
                let s = Float(AvatarReglas.respira(Date.timeIntervalSinceReferenceDate, quieto: false))
                n.scale = SCNVector3(s, s, s)
            })
        }

        /// La inercia al soltar: sigue la cuenta de AvatarReglas desde el momento en que se soltó.
        nonisolated private static func inercia(desde a: Double, velocidad v: Double, cuando t0: Double) -> SCNAction {
            SCNAction.customAction(duration: AvatarReglas.inercia) { n, _ in
                n.eulerAngles.y = Float(AvatarReglas.giro(desde: a, velocidad: v, t: CACurrentMediaTime() - t0))
            }
        }

        private func anguloAhora() -> Double {
            guard let s = suelto else { return angulo }
            return AvatarReglas.giro(desde: s.angulo, velocidad: s.velocidad, t: CACurrentMediaTime() - s.cuando)
        }

        private func toca() {
            ultimoToque = CACurrentMediaTime()
            if let v = vista, v.preferredFramesPerSecond != Motor.conDedo { v.preferredFramesPerSecond = Motor.conDedo }
        }

        /// Cuando ya nadie lo toca y la inercia terminó, vuelve al ritmo calmado.
        private func luegoCalma() {
            ultimoToque = CACurrentMediaTime()
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64((AvatarReglas.inercia + 0.2) * 1_000_000_000))
                guard let self, CACurrentMediaTime() - self.ultimoToque >= AvatarReglas.inercia else { return }
                self.vista?.preferredFramesPerSecond = Motor.calmado
            }
        }

        @objc private func arrastra(_ g: UIPanGestureRecognizer) {
            guard let v = g.view, let giro else { return }
            let ancho = Double(v.bounds.width)
            switch g.state {
            case .began:
                angulo = anguloAhora()
                alArrastrar = angulo
                suelto = nil
                giro.removeAction(forKey: "inercia")
                toca()
            case .changed:
                angulo = AvatarReglas.giro(desde: alArrastrar, arrastre: Double(g.translation(in: v).x), ancho: ancho)
                giro.eulerAngles.y = Float(angulo)
                toca()
            case .ended, .cancelled, .failed:
                let vel = g.state == .ended ? AvatarReglas.velocidad(Double(g.velocity(in: v).x), ancho: ancho, quieto: quieto) : 0
                if vel != 0 {
                    let t0 = CACurrentMediaTime()
                    suelto = (angulo: angulo, velocidad: vel, cuando: t0)
                    giro.runAction(Motor.inercia(desde: angulo, velocidad: vel, cuando: t0), forKey: "inercia")
                }
                luegoCalma()
            default: break
            }
        }

        @objc private func pellizca(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                alPellizcar = distancia
                toca()
            case .changed:
                distancia = AvatarReglas.distancia(parte, desde: alPellizcar, pellizco: Double(g.scale), forma: forma)
                movida = true
                encuadra()
                toca()
            case .ended, .cancelled, .failed: luegoCalma()
            default: break
            }
        }

        /// Un dedo de lado gira el modelo; de arriba abajo no empieza, y la página sigue bajando.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return AvatarReglas.esGiro(dx: Double(v.x), dy: Double(v.y))
        }

        /// La página espera a saber si el dedo va de lado antes de moverse: así girar nunca la arrastra.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy otro: UIGestureRecognizer) -> Bool {
            g is UIPanGestureRecognizer && otro is UIPanGestureRecognizer && otro.view is UIScrollView
        }
    }
}

// MARK: Lo hago solo (Juan, 29-dic-2026)

/// «Lo hago solo»: el escaneo con la cámara de enfrente, guiado por voz (EscaneoSoloVista, EscaneoSoloReglas). Esta pantalla
/// sigue siendo la única que conoce la carpeta: le presta a la cámara de enfrente dónde dejar las fotos y, cuando están
/// todas, las arma con el mismo armado y el mismo guardado de siempre.
extension EscaneoVista {
    /// Los dos caminos: solo, con la cámara de enfrente; o con alguien que dé la vuelta con el teléfono (el de siempre).
    @ViewBuilder var caminos: some View {
        Fila("Lo hago solo", "Con la cámara de enfrente. Alma te guía con la voz.") { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }
            .boton { solo = true }
        Fila("Me ayuda alguien", m.parte.antes.last) { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }
            .boton { m.empezar() }
    }

    var modoSolo: some View {
        EscaneoSoloVista(parte: m.parte,
                         carpeta: {
                             let u = await m.soloEmpieza()
                             if u == nil { solo = false }
                             return u
                         },
                         alTerminar: { solo = false; m.soloArma() },
                         alCancelar: { solo = false; m.soloCancela() })
    }
}

extension EscaneoModelo {
    /// Prepara el modo solo: el permiso, el espacio y la carpeta nueva. Devuelve dónde van las fotos; nil = no se pudo, y
    /// el paso ya dice por qué.
    func soloEmpieza() async -> URL? {
        guard !Self.despierta else { paso = .falla("Ya hay un escaneo abierto en otra ventana."); return nil }
        despierto(true)
        var permiso = AVCaptureDevice.authorizationStatus(for: .video)
        if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
        guard mia else { return nil }   // cerró la pantalla mientras iOS preguntaba
        if let f = EscaneoReglas.freno(conLidar: Self.conLidar, camaraNegada: permiso != .authorized, libre: EscaneoGuardado.libre) { falla(f); return nil }
        do {
            let u = try EscaneoGuardado.nueva(parte)
            fotos = 0; vueltas = 0; avisos = []
            return u.appendingPathComponent("Fotos", isDirectory: true)
        } catch {
            falla("No se pudo preparar el escaneo. Prueba otra vez.")
            return nil
        }
    }

    /// Las fotos del modo solo ya están en su carpeta: se arma igual que siempre (al aceptar, las fotos se borran).
    func soloArma() {
#if targetEnvironment(simulator)
        falla(EscaneoReglas.freno(conLidar: false, camaraNegada: false, libre: nil) ?? "")
#else
        arma()
#endif
    }

    /// «Cancelar» en el modo solo: se borra lo que quedó a medias y se vuelve a elegir el camino.
    func soloCancela() { salir(); paso = .preparar }
}
