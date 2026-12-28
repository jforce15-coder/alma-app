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
    /// Borra lo guardado y lo que haya quedado a medias, y dice si de verdad ya no está.
    @discardableResult static func borra(_ p: EscaneoParte, soloEnCurso: Bool = false) -> Bool {
        let f = FileManager.default, us = soloEnCurso ? [carpeta(p, enCurso: true)] : [carpeta(p), carpeta(p, enCurso: true)]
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

    /// Fotos a medias de un escaneo que se cortó (la app se cerró a la fuerza). Corre al arrancar Alma y al abrir esta pantalla,
    /// nunca mientras otra ventana escanea.
    static func limpiaRestos() {
        guard !despierta else { return }
        EscaneoParte.allCases.forEach { EscaneoGuardado.borra($0, soloEnCurso: true) }
    }
    func borrar() { paso = EscaneoGuardado.borra(parte) ? .inicio : .falla("No se pudo borrar todo. Reinicia el teléfono y vuelve a borrarlo.") }

    func elegir(_ p: EscaneoParte) { parte = p; paso = EscaneoGuardado.modelo(p) == nil ? .preparar : .listo }
    /// Mientras escanea o arma, la pantalla no se apaga. Al soltarla queda como estaba (una llamada o la guía pueden pedirla).
    static private(set) var despierta = false
    private var antes = false, mia = false
    private func despierto(_ v: Bool) {
        guard v != mia else { return }
        mia = v
        if v { antes = UIApplication.shared.isIdleTimerDisabled }
        Self.despierta = v
        UIApplication.shared.isIdleTimerDisabled = v || antes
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
            Task { [weak self] in for await f in s.feedbackUpdates { self?.avisos = Set(f.compactMap(Self.aviso)) } }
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
    @StateObject private var m = EscaneoModelo()
    @Environment(\.dismiss) private var cerrar
    @State private var borrar = false
    @State private var tapada = UIScreen.main.isCaptured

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
            VStack {
                HStack {
                    Button { m.salir(); Portal.shared.pasar(tono: .claro) { cerrar() } } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).background(Circle().fill(.ultraThinMaterial)).foregroundStyle(Tinta.tinta)
                    }.accessibilityLabel("Cerrar")
                    Spacer()
                }
                Spacer()
            }.padding(18)
            // La tapa va encima de todo y no quita la cámara: así el cuerpo no queda en la vista previa de apps ni en una grabación.
            if tapada {
                VStack(spacing: 22) {
                    RocaAlma(diametro: RocaTokens.Tam.salud)
                    Text("Tu escaneo se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(16)).multilineTextAlignment(.center)
                }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
            }
        }
        .onAppear { EscaneoModelo.limpiaRestos() }
        .onDisappear { m.salir() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = UIScreen.main.isCaptured }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = UIScreen.main.isCaptured || UIApplication.shared.applicationState != .active }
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

    private var preparar: some View {
        hoja {
            Text(m.parte.nombre).font(Tipo.serif(44))
            ForEach(m.parte.antes, id: \.self) { t in
                HStack(alignment: .firstTextBaseline, spacing: 12) { Circle().fill(Tinta.peach).frame(width: 7, height: 7); Text(t).font(Tipo.sans(16)) }
            }
            Pildora("Abrir la cámara") { m.empezar() }.padding(.top, 10)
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
