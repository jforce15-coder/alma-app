import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// La Cámara de Alma, rebanada 2: la cámara en vivo con Moments (Juan, 13-dic-2026; lógica pura en MomentsReglas.swift). Es
/// lo primero que se ve al tocar Cámara (Juan, 14-dic-2026; CamaraVista.swift), con un rollo nuevo; el chip de arriba deja
/// seguir un rollo anterior. Cada foto, video o Moment entra como toma al rollo abierto, igual que las importadas
/// (RollosCamara.agregar): carpeta privada de la app, fuera del respaldo de iCloud, sin red.
///   · Girar el teléfono no la cierra (Juan, 14-dic-2026; CamaraGiroReglas.swift): la imagen en vivo es UNA sola vista mientras
///     la cámara vive (`previa`); al cambiar de acomodo solo cambia de lugar, y el coordinador de giro se rehace solo si
///     cambia el lente. Lo de UIKit se suelta en el hilo principal.
///   · Acomodo (tinta, banco «Cámara de Alma»): en vertical, B · Perillas al pulgar (las perillas abajo, junto al botón); en
///     horizontal, A · Placa clásica (las perillas arriba en las esquinas, el botón a la derecha). En los dos, Foto · Video ·
///     Moments en palabras arriba, el botón grande al centro y la perilla del Look. Cara de cámara clásica: negro mate, ámbar y
///     diales (EstiloCamara).
///   · Zoom: deslizar el dedo arriba y abajo sobre la imagen acerca y aleja, también mientras graba; marcas ×0,5 · ×1 · ×2
///     (×0,5 con el gran angular, si el teléfono lo tiene). Un toquecito en la mano al pasar por una marca.
///   · Moment: 5 s a la mayor velocidad de cuadros que dé la cámara (hasta 240). Después se revisa: se repite normal → lento →
///     normal, con el tramo lento en una barrita que se arrastra (MomentArmado: AVMutableComposition + scaleTimeRange), y
///     «Guardar Moment» lo deja en el rollo.
///   · Sin micrófono: el video de la Cámara va sin sonido salvo la voz encima (CamaraReglas), así que la cámara no graba audio y
///     no toca la sesión de audio. Su sesión de cámara es propia (la de CamaraSeguimiento es la frontal mínima de «Alma te
///     sigue», que no graba y no se toca): si iOS le da la cámara a otra, aquí se avisa.
///   · El Look de la perilla es el del rollo (el mismo que se elige al cerrarlo); en vivo se ve aproximado y se pone de verdad
///     al armar el video.
final class CamaraEnVivo: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    typealias M = MomentsReglas
    typealias G = CamaraGiroReglas

    /// Lo que la cámara acaba de hacer (archivos en la carpeta temporal; la vista los pasa al rollo).
    enum Hecho {
        case foto(URL)
        case video(URL)
        case moment(URL, fps: Double)
    }

    @Published private(set) var permiso: Bool? = CamaraEnVivo.leerPermiso()
    @Published private(set) var lista = false
    @Published private(set) var tipo: M.Tipo = M.tipoDeFabrica
    /// El tipo con que abre la cámara la próxima vez (alma://camara?tipo=moments, el control «Moment» del Centro de control,
    /// ControlesReglas): la vista lo toma una vez al aparecer (o al volver a pedirse con la cámara ya abierta).
    static var tipoAlAbrir: M.Tipo?
    @Published private(set) var grabando = false
    @Published private(set) var desde: Date?
    @Published private(set) var zoomVisible: Double = 1
    @Published private(set) var marcas: [Double] = [1, 2]
    /// Los cuadros por segundo con los que graba un Moment en este teléfono (0 mientras no se sabe).
    @Published private(set) var fpsMoment: Double = 0
    @Published var aviso: String?
    var alTerminar: ((Hecho) -> Void)?

    let sesion = AVCaptureSession()
    private let cola = DispatchQueue(label: "alma.camara.envivo", qos: .userInitiated)
    private let salidaFoto = AVCapturePhotoOutput()
    private let salidaVideo = AVCaptureMovieFileOutput()

    // En la cola.
    private var configurada = false
    private var entrada: AVCaptureDeviceInput?
    private var trasera: AVCaptureDevice?
    private var granAngular: AVCaptureDevice?
    private var tipoGrabando: M.Tipo = .video
    private var fpsGrabando = 30.0

    // En el hilo principal: el zoom (factor del dispositivo), la imagen en vivo y su giro.
    private(set) var zoomDispositivo = 1.0
    private var base = 1.0, zMin = 1.0, zMax = 1.0
    private var dispositivo: AVCaptureDevice?
    private var vistaPrevia: VistaPreviaCamara?
    private var giro: AVCaptureDevice.RotationCoordinator?
    private var observaGiro: NSKeyValueObservation?
    private var avisos: [NSObjectProtocol] = []
    private let tic = UISelectionFeedbackGenerator()

    override init() {
        super.init()
        sesion.automaticallyConfiguresApplicationAudioSession = false   // sin micrófono: la sesión de audio no se toca
        let nc = NotificationCenter.default
        avisos.append(nc.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: sesion, queue: .main) { [weak self] _ in
            self?.aviso = "La cámara se pausó: otra parte del teléfono la está usando."
        })
        avisos.append(nc.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: sesion, queue: .main) { [weak self] _ in
            self?.aviso = nil
        })
        avisos.append(nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: sesion, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.cola.async { if !self.sesion.isRunning { self.sesion.startRunning() } }
        })
    }

    deinit {
        avisos.forEach { NotificationCenter.default.removeObserver($0) }
        let s = sesion
        if s.isRunning { DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() } }
        // La cámara puede irse desde su cola (el último que la sostenía era un bloque de la cola): la vista previa, el
        // coordinador de giro y su observación son de UIKit y se sueltan en el hilo principal.
        let o = observaGiro, g = giro, v = vistaPrevia
        DispatchQueue.main.async {
            o?.invalidate()
            v?.capa.session = nil
            withExtendedLifetime(g) {}
        }
    }

    static func leerPermiso() -> Bool? {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return nil
        default: return false
        }
    }

    // MARK: - Abrir y cerrar (hilo principal)

    func abrir() {
        permiso = Self.leerPermiso()
        if permiso == nil {
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    self.permiso = ok
                    if ok { self.abrir() }
                }
            }
            return
        }
        guard permiso == true else { return }
        let t = tipo, z = zoomVisible
        cola.async { [weak self] in
            guard let self else { return }
            if !self.configurada { self.configurada = self.configurar() }
            guard self.configurada else {
                DispatchQueue.main.async { self.aviso = "Este teléfono no deja usar su cámara trasera." }
                return
            }
            self.aplicar(t, zoom: z)
            if !self.sesion.isRunning { self.sesion.startRunning() }
            DispatchQueue.main.async { self.lista = true }
        }
    }

    func cerrar() {
        cola.async { [weak self] in
            guard let self else { return }
            if self.salidaVideo.isRecording { self.salidaVideo.stopRecording() }
            if self.sesion.isRunning { self.sesion.stopRunning() }
        }
    }

    /// Foto · Video · Moments (no mientras graba).
    func poner(_ t: M.Tipo) {
        guard !grabando, t != tipo else { return }
        tipo = t
        tic.selectionChanged()
        let z = zoomVisible
        cola.async { [weak self] in
            guard let self, self.configurada else { return }
            self.aplicar(t, zoom: z)
        }
    }

    // MARK: - Zoom (hilo principal)

    /// Deslizar sobre la imagen: `inicial` es el zoom (del dispositivo) al tocar y `dy` lo que se movió el dedo.
    func zoomArrastre(desde inicial: Double, dy: Double) {
        let antes = zoomVisible
        let z = M.zoomArrastre(inicial: inicial, dy: dy, minimo: zMin, maximo: zMax)
        ponerZoom(z, rampa: false)
        if M.marcaCruzada(antes: antes, despues: zoomVisible, marcas: marcas) != nil { tic.selectionChanged() }
    }

    /// Ir a una marca (×0,5 · ×1 · ×2), suave.
    func irAMarca(_ visible: Double) {
        ponerZoom(max(zMin, min(zMax, M.dispositivo(visible, base: base))), rampa: true)
        tic.selectionChanged()
    }

    /// La marca que sigue (o la anterior), en vuelta.
    func otraMarca(_ paso: Int) {
        guard !marcas.isEmpty else { return }
        let ahora = M.marcaCercana(zoomVisible, marcas: marcas).flatMap { marcas.firstIndex(of: $0) }
            ?? (marcas.lastIndex(where: { $0 <= zoomVisible }) ?? 0)
        irAMarca(marcas[(ahora + paso + marcas.count) % marcas.count])
    }

    private func ponerZoom(_ z: Double, rampa: Bool) {
        zoomDispositivo = z
        zoomVisible = M.visible(z, base: base)
        cola.async { [weak self] in
            guard let dev = self?.entrada?.device, (try? dev.lockForConfiguration()) != nil else { return }
            let f = CGFloat(max(Double(dev.minAvailableVideoZoomFactor), min(Double(dev.maxAvailableVideoZoomFactor), z)))
            if rampa { dev.ramp(toVideoZoomFactor: f, withRate: 6) } else { dev.videoZoomFactor = f }
            dev.unlockForConfiguration()
        }
    }

    // MARK: - Tomar, grabar (hilo principal)

    private var anguloCaptura: CGFloat { CGFloat(G.anguloCaptura(giro.map { Double($0.videoRotationAngleForHorizonLevelCapture) })) }

    func tomarFoto() {
        let a = anguloCaptura
        cola.async { [weak self] in
            guard let self, self.sesion.outputs.contains(self.salidaFoto) else { return }
            if let c = self.salidaFoto.connection(with: .video), c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }   // en la cola
            let ajustes = self.salidaFoto.availablePhotoCodecTypes.contains(.jpeg)
                ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]) : AVCapturePhotoSettings()
            self.salidaFoto.capturePhoto(with: ajustes, delegate: self)
        }
    }

    func grabar() {
        guard !grabando else { return }
        let a = anguloCaptura, t = tipo, fps = fpsMoment
        grabando = true
        desde = Date()
        cola.async { [weak self] in
            guard let self, self.sesion.outputs.contains(self.salidaVideo), !self.salidaVideo.isRecording else {
                DispatchQueue.main.async { self?.grabando = false; self?.desde = nil }
                return
            }
            if let c = self.salidaVideo.connection(with: .video) {
                if c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
                if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .auto }
            }
            self.tipoGrabando = t
            self.fpsGrabando = fps
            self.salidaVideo.maxRecordedDuration = t == .moments ? CMTime(seconds: M.segundos, preferredTimescale: 600) : .invalid
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString).mov")
            self.salidaVideo.startRecording(to: u, recordingDelegate: self)
        }
    }

    func parar() {
        cola.async { [weak self] in
            guard let self, self.salidaVideo.isRecording else { return }
            self.salidaVideo.stopRecording()
        }
    }

    // MARK: - La vista previa y el giro (hilo principal)

    /// La imagen en vivo: UNA sola vista (y una sola capa con la sesión) mientras la cámara vive. Al girar el teléfono el
    /// acomodo cambia (B ↔ A) y SwiftUI rehace el visor; la caja nueva (PreviaCamara) se lleva esta misma vista. Antes cada
    /// visor hacía su capa: dos capas colgadas de la misma sesión, un coordinador de giro nuevo sobre una capa que aún no
    /// estaba en pantalla y la vieja soltando la sesión después. Esa era la causa del cierre al girar (Juan, 14-dic-2026).
    var previa: VistaPreviaCamara {
        if let v = vistaPrevia { return v }
        let v = VistaPreviaCamara()
        v.backgroundColor = .black
        v.capa.videoGravity = .resizeAspectFill
        v.capa.session = sesion
        vistaPrevia = v
        return v
    }

    /// La caja del visor ya tiene la vista previa: si falta el coordinador de giro, se arma (CamaraGiroReglas.rehacerGiro).
    func previaPuesta() { rehacerGiroSiHaceFalta() }

    private func rehacerGiroSiHaceFalta() {
        guard let dev = dispositivo, let v = vistaPrevia,
              G.rehacerGiro(lenteAntes: giroDe, lenteAhora: dev.uniqueID, hayCoordinador: giro != nil, capaConectada: v.capa.connection != nil)
        else { return }
        observaGiro?.invalidate()
        observaGiro = nil
        let g = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: v.capa)
        giro = g
        giroDe = dev.uniqueID
        observaGiro = g.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] g, _ in
            let a = Double(g.videoRotationAngleForHorizonLevelPreview)
            DispatchQueue.main.async { self?.girarPrevia(a) }
        }
    }

    /// El lente con el que se armó el coordinador de giro.
    private var giroDe: String?

    private func girarPrevia(_ a: Double) {
        guard let x = G.angulo(a), let con = vistaPrevia?.capa.connection, con.isVideoRotationAngleSupported(CGFloat(x)) else { return }
        con.videoRotationAngle = CGFloat(x)
    }

    // MARK: - En la cola de la cámara

    private func configurar() -> Bool {
        let tipos: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        guard let dev = AVCaptureDevice.DiscoverySession(deviceTypes: tipos, mediaType: .video, position: .back).devices.first,
              let e = try? AVCaptureDeviceInput(device: dev) else { return false }
        trasera = dev
        granAngular = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        guard sesion.canAddInput(e) else { return false }
        sesion.addInput(e)
        entrada = e
        if sesion.canSetSessionPreset(.photo) { sesion.sessionPreset = .photo }
        return true
    }

    /// Pone el tipo: la salida que le toca (foto, o video para Video y Moments), el formato y la cámara. Un Moment usa el
    /// formato más rápido (MomentsReglas.mejorFormato) de la cámara trasera o, si es más rápido, del lente normal solo.
    private func aplicar(_ t: M.Tipo, zoom visible: Double) {
        guard let trasera else { return }
        var elegido: (dev: AVCaptureDevice, formato: AVCaptureDevice.Format, fps: Double)?
        if t == .moments {
            for dev in [trasera, granAngular].compactMap({ $0 }) where elegido == nil || dev.uniqueID != elegido!.dev.uniqueID {
                let fs = dev.formats
                let infos = fs.map(Self.info)
                guard let k = M.mejorFormato(infos) else { continue }
                let fps = M.fpsMoment(infos[k])
                if elegido == nil || fps > elegido!.fps + 0.5 { elegido = (dev, fs[k], fps) }
            }
        }
        let quiero = elegido?.dev ?? trasera

        sesion.beginConfiguration()
        if t == .foto {
            if sesion.outputs.contains(salidaVideo) { sesion.removeOutput(salidaVideo) }
            if !sesion.outputs.contains(salidaFoto), sesion.canAddOutput(salidaFoto) { sesion.addOutput(salidaFoto) }
        } else {
            if sesion.outputs.contains(salidaFoto) { sesion.removeOutput(salidaFoto) }
            if !sesion.outputs.contains(salidaVideo), sesion.canAddOutput(salidaVideo) { sesion.addOutput(salidaVideo) }
        }
        if entrada?.device.uniqueID != quiero.uniqueID, let nueva = try? AVCaptureDeviceInput(device: quiero) {
            if let vieja = entrada { sesion.removeInput(vieja) }
            if sesion.canAddInput(nueva) { sesion.addInput(nueva); entrada = nueva }
            else if let vieja = entrada, sesion.canAddInput(vieja) { sesion.addInput(vieja) }
        }
        switch t {
        case .foto: if sesion.canSetSessionPreset(.photo) { sesion.sessionPreset = .photo }
        case .video: if sesion.canSetSessionPreset(.high) { sesion.sessionPreset = .high }
        case .moments: break
        }
        sesion.commitConfiguration()

        guard let dev = entrada?.device else { return }
        if (try? dev.lockForConfiguration()) != nil {
            if let e = elegido, e.dev.uniqueID == dev.uniqueID {
                dev.activeFormat = e.formato
                let rango = e.formato.videoSupportedFrameRateRanges.max { $0.maxFrameRate < $1.maxFrameRate }
                let d = rango.map { e.fps >= $0.maxFrameRate - 0.01 ? $0.minFrameDuration : CMTime(value: 1, timescale: CMTimeScale(e.fps.rounded())) }
                    ?? CMTime(value: 1, timescale: CMTimeScale(e.fps.rounded()))
                dev.activeVideoMinFrameDuration = d
                dev.activeVideoMaxFrameDuration = d
            } else {
                dev.activeVideoMinFrameDuration = .invalid
                dev.activeVideoMaxFrameDuration = .invalid
            }
            // La luz (Juan, 15-dic-2026: «si tomamos de noche con poca luz, que se adapte inmediatamente», como un trompetista
            // a la luz de las candelas): exposición y balance de blancos siempre automáticos y, donde el teléfono lo dé, el
            // refuerzo de poca luz. Lo cálido lo pone el Look del rollo.
            if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
            if dev.isLowLightBoostSupported { dev.automaticallyEnablesLowLightBoostWhenAvailable = true }
            dev.unlockForConfiguration()
        }

        // El zoom: el mismo que se veía (×1 sigue siendo ×1 aunque cambie de cámara), dentro de lo que da este formato.
        let b = Self.factorNormal(dev)
        let mn = Double(dev.minAvailableVideoZoomFactor)
        let mx = max(mn, M.maximoDispositivo(maximo: Double(dev.maxAvailableVideoZoomFactor), base: b, tope: M.topeVisible(t)))
        let z = max(mn, min(mx, M.dispositivo(visible, base: b)))
        if (try? dev.lockForConfiguration()) != nil {
            dev.videoZoomFactor = CGFloat(z)
            dev.unlockForConfiguration()
        }
        let fps = elegido?.fps ?? 0
        DispatchQueue.main.async {
            self.base = b; self.zMin = mn; self.zMax = mx
            self.zoomDispositivo = z
            self.zoomVisible = M.visible(z, base: b)
            self.marcas = M.marcas(base: b, maximoVisible: M.visible(mx, base: b), tipo: t)
            if t == .moments { self.fpsMoment = fps }
            // El coordinador de giro: solo si falta o cambió el lente (girar el teléfono no lo rehace).
            self.dispositivo = dev
            self.rehacerGiroSiHaceFalta()
        }
    }

    /// El factor del dispositivo que equivale a ×1: con gran angular, donde entra el lente normal (2); sin él, 1.
    private static func factorNormal(_ dev: AVCaptureDevice) -> Double {
        guard dev.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }) else { return 1 }
        return dev.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1
    }

    private static func info(_ f: AVCaptureDevice.Format) -> M.Formato {
        let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let fps = f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
        return M.Formato(ancho: Int(d.width), alto: Int(d.height), fps: fps)
    }

    // MARK: - Lo que entrega la cámara

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else {
            DispatchQueue.main.async { self.aviso = "No salió la foto. Prueba otra vez." }
            return
        }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString).jpg")
        do { try data.write(to: u, options: .atomic) } catch {
            DispatchQueue.main.async { self.aviso = "No se pudo guardar la foto." }
            return
        }
        DispatchQueue.main.async { self.alTerminar?(.foto(u)) }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo u: URL, from connections: [AVCaptureConnection], error: Error?) {
        // Un Moment termina «con error» al llegar a sus 5 s: si el archivo quedó bien, sirve.
        let bien = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        let t = tipoGrabando, fps = fpsGrabando
        DispatchQueue.main.async {
            self.grabando = false
            self.desde = nil
            guard bien else {
                try? FileManager.default.removeItem(at: u)
                self.aviso = "Se cortó la grabación. Prueba otra vez."
                return
            }
            self.alTerminar?(t == .moments ? .moment(u, fps: fps) : .video(u))
        }
    }
}

// MARK: - El Moment: movimiento, lento y archivo

/// Arma el Moment: mide dónde se mueve más la imagen (para el tramo por defecto), arma normal → lento → normal con
/// AVMutableComposition y scaleTimeRange, y lo guarda en un archivo para el rollo. Sin sonido (la cámara no lo graba).
enum MomentArmado {
    typealias M = MomentsReglas
    /// Cada cuánto se mira la imagen para medir el movimiento.
    static let paso = 0.1

    enum Falla: Error { case sinVideo, exportar(String) }

    /// Cuánto cambia la imagen cada 0,1 s (de 0 a 1) y lo que dura la toma.
    static func movimiento(_ u: URL) async -> (valores: [Double], duracion: Double) {
        let a = AVURLAsset(url: u)
        let dur = (try? await a.load(.duration).seconds) ?? 0
        guard dur.isFinite, dur > paso * 2 else { return ([], max(0, dur.isFinite ? dur : 0)) }
        let g = AVAssetImageGenerator(asset: a)
        g.maximumSize = CGSize(width: 48, height: 48)
        g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 60)
        g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 60)
        let n = Int((dur / paso).rounded(.down))
        var anterior: [UInt8]?
        var valores: [Double] = []
        for k in 0 ... n {
            let t = CMTime(seconds: min(dur - 0.01, Double(k) * paso), preferredTimescale: 600)
            let gris = (try? await g.image(at: t).image).map(Self.gris)
            if k > 0 { valores.append(anterior.flatMap { x in gris.map { M.diferencia(x, $0) } } ?? 0) }
            anterior = gris
        }
        return (valores, dur)
    }

    /// Un cuadro de 32 × 32 en gris (solo para comparar; no se guarda).
    static func gris(_ img: CGImage) -> [UInt8] {
        let w = 32, h = 32
        var px = [UInt8](repeating: 0, count: w * h)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.interpolationQuality = .low
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return px
    }

    /// Normal → lento en el tramo → normal. Los cuadros por segundo salen de la toma (si no, los que dijo la cámara).
    @MainActor
    static func armar(_ u: URL, tramo: M.Tramo, fps: Double) async throws -> (AVMutableComposition, M.Plan) {
        let a = AVURLAsset(url: u)
        guard let fuente = try await a.loadTracks(withMediaType: .video).first else { throw Falla.sinVideo }
        let (tf, rango, cuadros) = try await fuente.load(.preferredTransform, .timeRange, .nominalFrameRate)
        let comp = AVMutableComposition()
        guard let pista = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Falla.sinVideo }
        try pista.insertTimeRange(rango, of: fuente, at: .zero)
        pista.preferredTransform = tf
        let p = M.plan(duracion: rango.duration.seconds, tramo: tramo, fps: cuadros > 1 ? Double(cuadros) : fps)
        let escala: CMTimeScale = 600
        if p.factor > 1, p.tramo.largo > 0.05 {
            let lento = CMTimeRange(start: CMTime(seconds: p.tramo.inicio, preferredTimescale: escala),
                                    duration: CMTime(seconds: p.tramo.largo, preferredTimescale: escala))
            pista.scaleTimeRange(lento, toDuration: CMTime(seconds: p.lentoFinal, preferredTimescale: escala))
        }
        return (comp, p)
    }

    /// El Moment armado en un archivo (.mov) de la carpeta temporal; RollosCamara.agregar lo mueve al rollo.
    @MainActor
    static func exportar(_ comp: AVComposition) async throws -> URL {
        guard let s = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { throw Falla.exportar("el teléfono no deja exportar") }
        let salida = FileManager.default.temporaryDirectory.appendingPathComponent("camara-moment-\(UUID().uuidString).mov")
        if #available(iOS 18.0, *) {
            try await s.export(to: salida, as: .mov)
        } else {
            s.outputURL = salida
            s.outputFileType = .mov
            await s.export()
            if s.status != .completed { throw Falla.exportar(s.error?.localizedDescription ?? "se detuvo") }
        }
        return salida
    }
}

// MARK: - La pantalla de la cámara en vivo

/// Un Moment recién grabado, por revisar.
struct MomentPorRevisar: Identifiable {
    let id = UUID()
    let url: URL
    let fps: Double
}

struct CamaraEnVivoVista: View {
    typealias M = MomentsReglas
    typealias R = CamaraReglas
    typealias G = CamaraGiroReglas
    /// El rollo abierto (CamaraVista lo cambia con el chip sin cerrar la cámara).
    let rolloId: UUID
    /// La X: cierra la Cámara.
    let cerrarCamara: () -> Void
    /// La última toma: abre el rollo (la tira, el recorte y «Cerrar rollo»).
    let verRollo: () -> Void
    /// El chip «Rollo nuevo ▾»: nil = un rollo nuevo; si no, el rollo anterior que se sigue.
    let cambiarRollo: (UUID?) -> Void
    @StateObject private var camara = CamaraEnVivo()
    @ObservedObject private var rollos = RollosCamara.shared
    @State private var zoomAlTocar: Double?
    @State private var moment: MomentPorRevisar?
    @State private var destello = false
    @State private var guardando: String?
    @State private var creador = false
    @State private var elegirRollo = false
    /// El acomodo de ahora: con una medida de paso a medio giro (0 × 0), se queda el de antes (CamaraGiroReglas.horizontal).
    @State private var horizontal = false

    private var rollo: R.Rollo? { rollos.rollo(rolloId) }
    private var look: R.Look { rollo?.look ?? .calida }

    var body: some View {
        GeometryReader { g in
            let valida = G.medidaValida(ancho: g.size.width, alto: g.size.height)
            let placa = valida ? M.acomodo(ancho: g.size.width, alto: g.size.height) == .placaClasica : horizontal
            Group {
                if placa { placaClasica } else { perillasAlPulgar }
            }
            .frame(width: CGFloat(G.medida(Double(g.size.width))), height: CGFloat(G.medida(Double(g.size.height))))
            .onAppear { horizontal = G.horizontal(ancho: g.size.width, alto: g.size.height, antes: horizontal) }
            .onChange(of: g.size) { _, t in horizontal = G.horizontal(ancho: t.width, alto: t.height, antes: horizontal) }
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onAppear {
            camara.alTerminar = { recibir($0) }
            tomarTipoPedido()
            camara.abrir()
        }
        // Con la cámara ya abierta, otro pedido (el control «Moment»): pone su tipo.
        .onReceive(NotificationCenter.default.publisher(for: .abrirCamara)) { _ in tomarTipoPedido() }
        .onDisappear { camara.cerrar() }
        // Otro rollo (el chip): lo que se grabe desde ahora entra a ese.
        .onChange(of: rolloId) { _, _ in camara.alTerminar = { recibir($0) } }
        .sheet(isPresented: $elegirRollo) {
            ElegirRolloCamara(abierto: rolloId) { cambiarRollo($0) }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
        }
        .onChange(of: moment == nil) { _, sinMoment in
            // Mientras se revisa un Moment la cámara descansa (a 240 cuadros gasta).
            if sinMoment { camara.abrir() } else { camara.cerrar() }
        }
        .fullScreenCover(item: $moment) { m in
            RevisarMomentVista(rolloId: rolloId, moment: m) { moment = nil }
        }
        .fullScreenCover(isPresented: $creador) { CreadorCamaraVista(rolloId: rolloId) }
        .onChange(of: creador) { _, abierto in
            // Mientras se crea, la cámara descansa.
            if abierto { camara.cerrar() } else { camara.abrir() }
        }
    }

    // MARK: Vertical, B · Perillas al pulgar

    private var perillasAlPulgar: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                botonCerrar
                Spacer(minLength: 8)
                tipos
                Spacer(minLength: 8)
                ultimaToma
            }
            .padding(.horizontal, 16).padding(.top, 6)
            visor
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 10)
            HStack(alignment: .center) {
                perillaLook(64)
                Spacer(minLength: 6)
                disparador
                Spacer(minLength: 6)
                perillaZoom(64)
            }
            .padding(.horizontal, 22)
            leyenda.padding(.bottom, 8)
        }
    }

    // MARK: Horizontal, A · Placa clásica

    private var placaClasica: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                perillaLook(46)
                Spacer(minLength: 8)
                VStack(spacing: 4) { tipos; leyenda }
                Spacer(minLength: 8)
                perillaZoom(46)
            }
            .padding(.horizontal, 20).padding(.vertical, 6)
            .background(
                LinearGradient(colors: [EstiloCamara.boton, EstiloCamara.cuerpo], startPoint: .top, endPoint: .bottom)
                    .overlay(Rectangle().fill(EstiloCamara.raya).frame(height: 1), alignment: .bottom)
                    .ignoresSafeArea(edges: .top)
            )
            HStack(spacing: 12) {
                visor.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(spacing: 10) {
                    botonCerrar
                    Spacer(minLength: 4)
                    disparador
                    Spacer(minLength: 4)
                    ultimaToma
                }
                .frame(width: 104)
                .padding(.vertical, 10)
            }
            .padding(.leading, 12).padding(.trailing, 8).padding(.top, 8).padding(.bottom, 6)
        }
    }

    // MARK: Piezas

    private var botonCerrar: some View {
        Button { cerrarCamara() } label: {
            Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).frame(width: 44, height: 44)
                .background(Circle().fill(EstiloCamara.boton))
        }
        .buttonStyle(.plain)
        .foregroundStyle(EstiloCamara.tinta)
        .disabled(camara.grabando)
        .opacity(camara.grabando ? 0.4 : 1)
        .accessibilityLabel("Cerrar la Cámara")
    }

    /// Foto · Video · Moments, en palabras.
    private var tipos: some View {
        HStack(spacing: 6) {
            ForEach(Array(M.Tipo.allCases.enumerated()), id: \.offset) { k, t in
                if k > 0 { Text("·").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.gris.opacity(0.6)) }
                Button { camara.poner(t) } label: {
                    Text(t.nombre.uppercased())
                        .font(EstiloCamara.mono(13))
                        .foregroundStyle(camara.tipo == t ? EstiloCamara.ambar : EstiloCamara.gris)
                        .padding(.vertical, 8).padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
                .disabled(camara.grabando)
                .accessibilityAddTraits(camara.tipo == t ? .isSelected : [])
            }
            // El cuarto tipo: el Modo creador (CreadorCamaraReglas), con las tomas de este rollo como Tu material.
            Text("·").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.gris.opacity(0.6))
            Button { creador = true } label: {
                Text(CreadorCamaraReglas.nombre.uppercased())
                    .font(EstiloCamara.mono(13))
                    .foregroundStyle(EstiloCamara.ambar)
                    .padding(.vertical, 8).padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .disabled(camara.grabando)
            .accessibilityLabel("Modo creador")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// La última toma del rollo (un toque abre el rollo) y cuántas lleva.
    private var ultimaToma: some View {
        Button { verRollo() } label: {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let r = rollo, let t = r.tomas.last { MiniaturaToma(rollo: r, toma: t) }
                    else { Image(systemName: "film").foregroundStyle(EstiloCamara.gris) }
                }
                .frame(width: 44, height: 56)
                .background(EstiloCamara.cuerpo)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(EstiloCamara.raya))
                Text(R.dos(rollo?.tomas.count ?? 0)).font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.negro)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(EstiloCamara.ambar)).offset(x: 6, y: 6)
            }
        }
        .buttonStyle(.plain)
        .disabled(camara.grabando)
        .accessibilityLabel(R.cuantas(rollo?.tomas.count ?? 0) + " en el rollo. Ver el rollo")
    }

    private var leyenda: some View {
        var partes: [String] = ["LOOK " + look.nombre.uppercased(), M.etiqueta(camara.zoomVisible)]
        if camara.tipo == .moments && camara.fpsMoment > 0 { partes.append("\(Int(camara.fpsMoment.rounded())) CUADROS/S · 5 S") }
        return VStack(spacing: 3) {
            Text(partes.joined(separator: " · ")).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris).lineLimit(1)
            // Cómo se usa un Moment, en pequeño (MomentsReglas.comoSeUsa).
            if let ayuda = M.comoSeUsa(camara.tipo, grabando: camara.grabando) {
                Text(ayuda).font(EstiloCamara.texto(11)).foregroundStyle(EstiloCamara.gris.opacity(0.85)).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private func perillaLook(_ t: CGFloat) -> some View {
        let todos = R.Look.allCases
        let i = todos.firstIndex(of: look) ?? 0
        return PerillaCamara(titulo: "LOOK", valor: look.nombre, indice: i, cuenta: todos.count, tamano: t,
                             siguiente: { ponerLook(todos[(i + 1) % todos.count]) },
                             anterior: { ponerLook(todos[(i - 1 + todos.count) % todos.count]) })
    }

    private func perillaZoom(_ t: CGFloat) -> some View {
        let ms = camara.marcas
        let i = M.marcaCercana(camara.zoomVisible, marcas: ms).flatMap { ms.firstIndex(of: $0) }
            ?? (ms.lastIndex(where: { $0 <= camara.zoomVisible }) ?? 0)
        return PerillaCamara(titulo: "ZOOM", valor: M.etiqueta(camara.zoomVisible), indice: i, cuenta: ms.count, tamano: t,
                             siguiente: { camara.otraMarca(1) }, anterior: { camara.otraMarca(-1) })
    }

    private func ponerLook(_ l: R.Look) {
        rollos.cambiar(rolloId) { $0.look = l }
    }

    private var disparador: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !camara.grabando)) { ctx in
            let s = camara.desde.map { ctx.date.timeIntervalSince($0) } ?? 0
            DisparadorCamara(tipo: camara.tipo, grabando: camara.grabando, avance: M.avance(s), activo: camara.lista && guardando == nil) {
                disparar()
            }
        }
    }

    /// La imagen en vivo con el look aproximado, las marcas del zoom, el reloj de la grabación y los avisos.
    private var visor: some View {
        let a = look.ajuste
        return ZStack {
            EstiloCamara.cuerpo
            if camara.permiso == false {
                sinPermiso
            } else {
                PreviaCamara(camara: camara)
                    .saturation(a.saturacion)
                    .contrast(a.contraste)
                    .brightness(a.brillo)
                    .overlay(Color(red: 1, green: 0.6, blue: 0.25).opacity(a.calidez * 0.14).allowsHitTesting(false))
                    .overlay(Color.white.opacity(a.desvanecido * 0.08).allowsHitTesting(false))
                    // La viñeta del look, a lo ancho y alto del visor (no es una esfera: la roca solo la dibuja RocaAlma).
                    .overlay(EllipticalGradient(colors: [.clear, .black.opacity(a.vineta * 0.5)], center: .center, startRadiusFraction: 0.45, endRadiusFraction: 0.8)
                        .allowsHitTesting(false))
                    .contentShape(Rectangle())
                    // Los botones de volumen disparan, como la cámara del iPhone (MomentsReglas.volumenDispara).
                    .background(BotonesVolumenCamara { apretado in
                        guard camara.lista, guardando == nil,
                              M.volumenDispara(camara.tipo, apretado: apretado, grabando: camara.grabando) else { return }
                        disparar()
                    })
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { v in
                                let ini = zoomAlTocar ?? camara.zoomDispositivo
                                if zoomAlTocar == nil { zoomAlTocar = ini }
                                camara.zoomArrastre(desde: ini, dy: v.translation.height)
                            }
                            .onEnded { _ in zoomAlTocar = nil }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("La imagen de la cámara. Desliza hacia arriba para acercar y hacia abajo para alejar.")
                    .accessibilityValue("Zoom " + M.etiqueta(camara.zoomVisible))
                    .accessibilityAdjustableAction { d in
                        switch d {
                        case .increment: camara.otraMarca(1)
                        case .decrement: camara.otraMarca(-1)
                        default: break
                        }
                    }
                VStack {
                    if camara.grabando { reloj } else { chipRollo }
                    Spacer()
                    if let t = guardando ?? camara.aviso {
                        Text(t).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.tinta)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(.black.opacity(0.7)))
                    }
                    marcasZoom
                }
                .padding(12)
                if destello { Color.white.opacity(0.85).allowsHitTesting(false) }
            }
        }
    }

    private var sinPermiso: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill").font(.system(size: 34)).foregroundStyle(EstiloCamara.gris)
            Text("Para tomar fotos, videos y Moments, la Cámara de Alma necesita tu permiso de cámara.")
                .font(EstiloCamara.texto(15)).multilineTextAlignment(.center).foregroundStyle(EstiloCamara.tinta)
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } label: {
                Text("Abrir Ajustes").font(EstiloCamara.texto(15, .bold)).foregroundStyle(EstiloCamara.negro)
                    .padding(.horizontal, 24).padding(.vertical, 12).background(Capsule().fill(EstiloCamara.ambar))
            }
            .buttonStyle(.plain)
        }
        .padding(28)
    }

    /// ×0,5 · ×1 · ×2 sobre la imagen; la de ahora en ámbar.
    private var marcasZoom: some View {
        let ahora = M.marcaCercana(camara.zoomVisible, marcas: camara.marcas)
        return HStack(spacing: 8) {
            ForEach(camara.marcas, id: \.self) { m in
                // Entre marcas, la de abajo muestra el zoom de ahora (×1,4), como la cámara del iPhone.
                let entre = ahora == nil && m == camara.marcas.last(where: { $0 <= camara.zoomVisible })
                let elegida = ahora == m || entre
                Button { camara.irAMarca(m) } label: {
                    Text(entre ? M.etiqueta(camara.zoomVisible) : M.etiqueta(m))
                        .font(EstiloCamara.mono(12))
                        .foregroundStyle(elegida ? EstiloCamara.negro : EstiloCamara.tinta)
                        .frame(minWidth: 44, minHeight: 36)
                        .background(Circle().fill(elegida ? EstiloCamara.ambar : Color.black.opacity(0.55)).frame(width: 40, height: 40))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom " + M.etiqueta(m))
            }
        }
    }

    /// El chip de arriba: «Rollo nuevo ▾» (o el nombre del rollo que se sigue). Abre «Tus rollos» para seguir uno anterior o
    /// empezar otro, sin cerrar la cámara (Juan, 14-dic-2026). Mientras graba se ve el reloj en su lugar.
    private var chipRollo: some View {
        Button { elegirRollo = true } label: {
            HStack(spacing: 6) {
                Text(R.chip(rollo, nuevo: rollos.esNuevo(rolloId)).uppercased()).font(EstiloCamara.mono(12))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(EstiloCamara.tinta)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.6)))
            .overlay(Capsule().stroke(EstiloCamara.raya))
        }
        .buttonStyle(.plain)
        .disabled(guardando != nil)
        .accessibilityLabel(R.chip(rollo, nuevo: rollos.esNuevo(rolloId)) + ". Seguir un rollo anterior o empezar otro")
    }

    /// Grabando: el punto rojo y el reloj (en un Moment, lo que falta de sus 5 s).
    @ViewBuilder private var reloj: some View {
        if camara.grabando {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                let s = camara.desde.map { ctx.date.timeIntervalSince($0) } ?? 0
                HStack(spacing: 8) {
                    Circle().fill(EstiloCamara.rojo).frame(width: 9, height: 9)
                    Text(textoReloj(s))
                        .font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.tinta)
                }
                .padding(.horizontal, 12).padding(.vertical, 6).background(Capsule().fill(.black.opacity(0.65)))
            }
        }
    }

    private func textoReloj(_ s: Double) -> String {
        guard camara.tipo == .moments else { return M.reloj(s) }
        let falta: String = R.segundos(max(0, M.segundos - s))
        return "MOMENT · " + falta.uppercased()
    }

    // MARK: Acciones

    private func disparar() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        switch camara.tipo {
        case .foto:
            camara.tomarFoto()
            destello = true
            withAnimation(.easeOut(duration: 0.25)) { destello = false }
        case .video:
            camara.grabando ? camara.parar() : camara.grabar()
        case .moments:
            if !camara.grabando { camara.grabar() }
        }
    }

    /// El tipo que pidió el control «Moment» (CamaraEnVivo.tipoAlAbrir), una sola vez; sin pedido, queda como estaba.
    private func tomarTipoPedido() {
        guard let t = CamaraEnVivo.tipoAlAbrir else { return }
        CamaraEnVivo.tipoAlAbrir = nil
        camara.poner(t)
    }

    private func recibir(_ h: CamaraEnVivo.Hecho) {
        switch h {
        case .foto(let u):
            Task { if await rollos.agregar(u, tipo: .foto, a: rolloId) == nil { camara.aviso = "No se pudo guardar la foto en el rollo." } }
        case .video(let u):
            guardando = "Guardando el video en el rollo…"
            Task {
                if await rollos.agregar(u, tipo: .video, a: rolloId) == nil { camara.aviso = "No se pudo guardar el video en el rollo." }
                guardando = nil
            }
        case .moment(let u, let fps):
            moment = MomentPorRevisar(url: u, fps: fps)
        }
    }
}

// MARK: - Revisar un Moment: el tramo lento en la barrita

struct RevisarMomentVista: View {
    typealias M = MomentsReglas
    typealias G = CamaraGiroReglas
    let rolloId: UUID
    let moment: MomentPorRevisar
    let listo: () -> Void
    @StateObject private var rep = ReproductorCamara()
    @State private var movimiento: [Double] = []
    @State private var duracion: Double = M.segundos
    @State private var tramo = M.tramoCentral(duracion: M.segundos)
    @State private var plan: M.Plan?
    @State private var comp: AVMutableComposition?
    @State private var guardando = false
    @State private var falla: String?
    @State private var tramoAlTocar: Double?
    /// El tiempo detenido bajo el dedo (MomentsReglas.cuadroQuieto): la toma queda quieta y Los 4 salen de la isla a sostener
    /// el tramo; al soltar vuelven a su casa y el Moment arranca en lento (Juan, 15-dic-2026: «que se sienta mágico»).
    @State private var detenido = false
    @State private var los4Salen: Date?
    @State private var los4Vuelven: Date?
    @State private var los4Desde: [LosCuatroIslaReglas.P] = []
    /// Dónde está la barrita y dónde empieza lo que no tapa iOS (puntos de la pantalla), para el viaje de Los 4.
    @State private var barritaEnPantalla: CGRect = .zero
    @State private var arriba: Double = 0
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button { descartar() } label: {
                    Text("Otra vez").font(EstiloCamara.texto(15, .semibold)).foregroundStyle(EstiloCamara.tinta)
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Capsule().fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain)
                .disabled(guardando)
                Spacer()
                Text("MOMENT").font(EstiloCamara.mono(14)).foregroundStyle(EstiloCamara.tinta)
                Spacer()
                Color.clear.frame(width: 90, height: 1)
            }
            .padding(.horizontal, 16).padding(.top, 8)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EstiloCamara.cuerpo)
                CapaVideo(player: rep.player, llenar: false).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(6)
                    .saturation(detenido ? M.colorDetenido : 1)
                    .scaleEffect(detenido && !sinMovimiento ? 0.97 : 1)
                    .animation(.easeOut(duration: M.vuelveElTiempo), value: detenido)
                if plan == nil { ProgressView().tint(EstiloCamara.ambar) }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 12)

            VStack(alignment: .leading, spacing: 8) {
                Text(detalle).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
                barrita.frame(height: 56)
                    .background(GeometryReader { g in
                        Color.clear
                            .onAppear { barritaEnPantalla = g.frame(in: .global) }
                            .onChange(of: g.frame(in: .global)) { _, r in barritaEnPantalla = r }
                    })
                Text(detenido ? "El tiempo se detiene… suelta y se ve en lento." : "Arrastra el tramo ámbar: ahí va lento.")
                    .font(EstiloCamara.texto(13)).foregroundStyle(detenido ? EstiloCamara.ambar : EstiloCamara.gris)
                if let falla { Text(falla).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.rojo) }
            }
            .padding(.horizontal, 18)

            BotonPrincipalCamara(titulo: guardando ? "Guardando…" : "Guardar Moment", icono: "film", activo: plan != nil && !guardando) { guardar() }
                .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .background(GeometryReader { g in
            Color.clear
                .onAppear { arriba = Double(g.frame(in: .global).minY) }
                .onChange(of: g.frame(in: .global).minY) { _, y in arriba = Double(y) }
        })
        .overlay { los4.ignoresSafeArea().allowsHitTesting(false) }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(true)
        .task {
            let m = await MomentArmado.movimiento(moment.url)
            movimiento = m.valores
            if m.duracion > 0 { duracion = m.duracion }
            tramo = M.tramoPorDefecto(movimiento: m.valores, paso: MomentArmado.paso, duracion: duracion)
            await rearmar()
        }
        .onDisappear { rep.pause() }
    }

    private var detalle: String {
        guard let p = plan else { return "MIDIENDO EL MOVIMIENTO…" }
        let fps = Int(moment.fps.rounded())
        var t: String = fps > 0 ? "\(fps) CUADROS/S · " : ""
        t += "LENTO ×\(Int(p.factor)) · DURA "
        t += CamaraReglas.segundos(p.duracionFinal).uppercased()
        return t
    }

    /// Los 5 s grabados: el movimiento en rayitas, el tramo lento en ámbar (se arrastra entero) y la marca que corre.
    private var barrita: some View {
        GeometryReader { g in
            let w = max(1, g.size.width), h = CGFloat(G.medida(Double(g.size.height)))
            let d = max(0.01, duracion)
            let x0 = CGFloat(tramo.inicio / d) * w, x1 = CGFloat(tramo.fin / d) * w
            let tope = max(0.02, movimiento.max() ?? 0.02)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10).fill(EstiloCamara.boton)
                HStack(alignment: .bottom, spacing: 1) {
                    ForEach(Array(movimiento.enumerated()), id: \.offset) { _, v in
                        Capsule().fill(EstiloCamara.gris.opacity(0.45)).frame(height: max(2, CGFloat(v / tope) * (h - 16)))
                    }
                }
                .frame(width: max(1, w - 4), height: max(0, h - 8), alignment: .bottom)
                .padding(.horizontal, 2)
                RoundedRectangle(cornerRadius: 8).fill(EstiloCamara.ambar.opacity(0.3))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(EstiloCamara.ambar, lineWidth: 2.5))
                    .overlay(Text("LENTO").font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.ambar))
                    .frame(width: max(18, x1 - x0), height: h)
                    .offset(x: x0)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let ini = tramoAlTocar ?? tramo.inicio
                                if tramoAlTocar == nil { tramoAlTocar = ini; detener() }
                                tramo = M.moverTramo(inicio: ini + Double(v.translation.width / w) * d, largo: tramo.largo, duracion: d)
                                // La toma, quieta en el cuadro que el dedo tiene.
                                rep.player.seek(to: CMTime(seconds: M.cuadroQuieto(tramo), preferredTimescale: 600),
                                                toleranceBefore: .zero, toleranceAfter: .zero)
                            }
                            .onEnded { _ in
                                tramoAlTocar = nil
                                soltar()
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("Tramo lento")
                    .accessibilityValue("de " + CamaraReglas.segundos(tramo.inicio) + " a " + CamaraReglas.segundos(tramo.fin))
                    .accessibilityAdjustableAction { dir in
                        switch dir {
                        case .increment: tramo = M.moverTramo(inicio: tramo.inicio + 0.25, largo: tramo.largo, duracion: d)
                        case .decrement: tramo = M.moverTramo(inicio: tramo.inicio - 0.25, largo: tramo.largo, duracion: d)
                        default: break
                        }
                        Task { await rearmar() }
                    }
                if let p = plan {
                    let x = CGFloat(M.tiempoGrabado(enFinal: rep.tiempo, p) / d) * w
                    Rectangle().fill(EstiloCamara.crema).frame(width: 2, height: h + 6).offset(x: min(w - 2, max(0, x)))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    // MARK: El tiempo detenido y Los 4

    /// El dedo toma el tramo: el tiempo se detiene (la toma grabada, quieta) y Los 4 salen de la isla.
    private func detener() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        rep.poner(AVPlayerItem(url: moment.url), desde: M.cuadroQuieto(tramo), mudo: true)
        rep.pause()
        detenido = true
        los4Vuelven = nil
        los4Salen = Date()
    }

    /// El dedo suelta: el Moment se arma con el tramo nuevo y arranca justo en el lento; Los 4 vuelven a la isla.
    private func soltar() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        los4Desde = (0 ..< LosCuatroIslaReglas.cuantos).map { puestoLos4($0) }
        los4Salen = nil
        los4Vuelven = Date()
        detenido = false
        Task { await rearmar(enElLento: true) }
    }


    /// Su puesto de trabajo: las cuatro esquinas del tramo ámbar (en puntos de la pantalla), un poco por fuera.
    private func puestoLos4(_ i: Int) -> LosCuatroIslaReglas.P {
        let r = barritaEnPantalla, d = max(0.01, duracion)
        let x0 = Double(r.minX) + tramo.inicio / d * Double(r.width), x1 = Double(r.minX) + tramo.fin / d * Double(r.width)
        let y0 = Double(r.minY) - 6, y1 = Double(r.maxY) + 6
        switch i {
        case 0: return .init(x0, y0)
        case 1: return .init(x1, y0)
        case 2: return .init(x0, y1)
        default: return .init(x1, y1)
        }
    }

    /// Los 4 sostienen el tramo mientras el dedo lo mueve (salen de la isla y lo siguen) y vuelven a casa al soltar. Con
    /// «reducir movimiento» llegan sin viajar.
    private var los4: some View {
        let activo = los4Salen != nil || los4Vuelven != nil
        return TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !activo)) { ctx in
            Canvas { gc, size in
                let l = LosCuatroIslaReglas.lugar(ancho: Double(size.width), alto: Double(size.height), arriba: arriba)
                if let s = los4Salen {
                    let t = sinMovimiento ? 99 : ctx.date.timeIntervalSince(s)
                    for i in 0 ..< LosCuatroIslaReglas.cuantos {
                        let pose = LosCuatroIslaReglas.salir(i, l, a: puestoLos4(i), t: t)
                        // Ya en su puesto, laten despacio: están sosteniendo el tiempo.
                        let lat = pose.u >= 1 && !sinMovimiento ? 0.18 * (1 + sin(t * 4 + Double(i))) / 2 : 0
                        LosCuatroIsla.punto(&gc, i, pose, latido: lat)
                    }
                } else if let v = los4Vuelven, los4Desde.count == LosCuatroIslaReglas.cuantos {
                    let t = sinMovimiento ? 99 : ctx.date.timeIntervalSince(v)
                    if t < LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.vuelve) {
                        for i in 0 ..< LosCuatroIslaReglas.cuantos {
                            LosCuatroIsla.punto(&gc, i, LosCuatroIslaReglas.volver(i, l, desde: los4Desde[i], t: t))
                        }
                    }
                }
            }
        }
        .onChange(of: los4Vuelven) { _, v in
            // Ya en casa: el reloj de la animación se apaga.
            guard v != nil else { return }
            let espera = sinMovimiento ? 0.05 : LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.vuelve) + 0.05
            DispatchQueue.main.asyncAfter(deadline: .now() + espera) { if los4Vuelven == v { los4Vuelven = nil } }
        }
    }

    @MainActor
    private func rearmar(enElLento: Bool = false) async {
        do {
            let (c, p) = try await MomentArmado.armar(moment.url, tramo: tramo, fps: moment.fps)
            // El dedo volvió a tomar el tramo mientras se armaba: al soltar se arma otra vez con el nuevo.
            guard !detenido else { return }
            comp = c
            plan = p
            tramo = p.tramo
            rep.poner(AVPlayerItem(asset: c), desde: enElLento ? M.arranqueAlSoltar(p) : 0, mudo: true)
            rep.play()
            falla = nil
        } catch {
            falla = "No se pudo armar el Moment."
        }
    }

    private func guardar() {
        guard let c = comp, !guardando else { return }
        guardando = true
        rep.pause()
        Task { @MainActor in
            do {
                let u = try await MomentArmado.exportar(c)
                if await RollosCamara.shared.agregar(u, tipo: .video, momento: true, a: rolloId) == nil { throw MomentArmado.Falla.exportar("rollo") }
                try? FileManager.default.removeItem(at: moment.url)
                listo()
            } catch {
                guardando = false
                falla = "No se pudo guardar el Moment. Prueba otra vez."
            }
        }
    }

    private func descartar() {
        rep.pause()
        try? FileManager.default.removeItem(at: moment.url)
        listo()
    }
}

// MARK: - Perilla, botón y vista previa

/// Una perilla de cámara clásica: moleteada, con su raya ámbar que gira a cada paso. Un toque pasa a lo que sigue.
struct PerillaCamara: View {
    let titulo: String
    let valor: String
    let indice: Int
    let cuenta: Int
    var tamano: CGFloat = 64
    let siguiente: () -> Void
    let anterior: () -> Void
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    private var angulo: Double { cuenta > 1 ? -120 + 240 * Double(indice) / Double(cuenta - 1) : 0 }

    var body: some View {
        VStack(spacing: 4) {
            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                siguiente()
            } label: {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(white: 0.27), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                    ForEach(0 ..< 40, id: \.self) { k in
                        Capsule().fill(Color.white.opacity(0.14)).frame(width: 1.5, height: tamano * 0.1)
                            .offset(y: -tamano * 0.42).rotationEffect(.degrees(Double(k) * 9))
                    }
                    Circle().fill(EstiloCamara.cuerpo).padding(tamano * 0.17)
                        .overlay(Circle().stroke(Color.white.opacity(0.06)).padding(tamano * 0.17))
                    Capsule().fill(EstiloCamara.ambar).frame(width: 3, height: tamano * 0.2)
                        .offset(y: -tamano * 0.2)
                        .rotationEffect(.degrees(angulo))
                        .animation(sinMovimiento ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: indice)
                }
                .frame(width: tamano, height: tamano)
                .overlay(Circle().stroke(EstiloCamara.raya))
                .shadow(color: .black.opacity(0.5), radius: 0, y: 3)
            }
            .buttonStyle(.plain)
            Text(titulo).font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.gris)
            Text(valor).font(EstiloCamara.texto(12, .semibold)).foregroundStyle(EstiloCamara.ambar)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: max(tamano, 80))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(titulo.capitalized)
        .accessibilityValue(valor)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { siguiente() }
        .accessibilityAdjustableAction { d in
            switch d {
            case .increment: siguiente()
            case .decrement: anterior()
            default: break
            }
        }
    }
}

/// El botón grande: crema para la foto, rojo para el video (cuadrado mientras graba), ámbar para el Moment con su anillo de 5 s.
struct DisparadorCamara: View {
    typealias M = MomentsReglas
    let tipo: M.Tipo
    let grabando: Bool
    let avance: Double
    var activo = true
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            ZStack {
                Circle().stroke(EstiloCamara.crema, lineWidth: 5).frame(width: 84, height: 84)
                if tipo == .moments && grabando {
                    Circle().trim(from: 0, to: avance)
                        .stroke(EstiloCamara.ambar, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 84, height: 84)
                }
                switch tipo {
                case .foto:
                    Circle().fill(EstiloCamara.crema).frame(width: 68, height: 68)
                case .video:
                    RoundedRectangle(cornerRadius: grabando ? 8 : 34, style: .continuous).fill(EstiloCamara.rojo)
                        .frame(width: grabando ? 32 : 68, height: grabando ? 32 : 68)
                case .moments:
                    Circle().fill(EstiloCamara.ambar).frame(width: grabando ? 56 : 68, height: grabando ? 56 : 68)
                        .overlay(Text("5 S").font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.negro))
                }
            }
            .frame(width: 92, height: 92)
            .animation(.easeOut(duration: 0.18), value: grabando)
            .opacity(activo ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!activo || (tipo == .moments && grabando))
        .accessibilityLabel(M.etiquetaBoton(tipo, grabando: grabando))
    }
}

/// La vista de la imagen en vivo (AVCaptureVideoPreviewLayer). Una sola mientras la cámara vive: la hace CamaraEnVivo.previa.
final class VistaPreviaCamara: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

/// La caja del visor: lleva dentro la única vista previa de la cámara, llenándolo. Al girar el teléfono SwiftUI hace otra caja
/// (el otro acomodo) y la nueva se lleva la misma vista: la capa, su sesión y el giro no se rehacen (CamaraGiroReglas).
struct PreviaCamara: UIViewRepresentable {
    let camara: CamaraEnVivo

    func makeUIView(context: Context) -> UIView {
        let caja = UIView()
        caja.backgroundColor = .black
        caja.clipsToBounds = true
        poner(en: caja)
        return caja
    }

    func updateUIView(_ caja: UIView, context: Context) {
        if camara.previa.superview == nil { poner(en: caja) }
    }

    private func poner(en caja: UIView) {
        let v = camara.previa
        if v.superview !== caja {
            v.removeFromSuperview()
            v.frame = caja.bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            caja.addSubview(v)
        }
        camara.previaPuesta()
    }

    /// Solo suelta la vista si sigue en esta caja (si ya se la llevó la caja del otro acomodo, no se toca). La sesión no se
    /// suelta aquí: la capa es una sola y la cámara la suelta al irse.
    static func dismantleUIView(_ caja: UIView, coordinator: ()) {
        caja.subviews.forEach { $0.removeFromSuperview() }
    }
}

// MARK: - Los botones de volumen como obturador

/// Los botones de volumen (y el de Acción o el Control de cámara, donde los haya) disparan mientras la cámara está abierta,
/// como en la cámara del iPhone (Juan, 15-dic-2026). Usa AVCaptureEventInteraction (iOS 17.2): solo actúa con la sesión de
/// cámara corriendo, así que con la cámara en pausa (revisando un Moment, el Creador) el volumen vuelve a ser volumen.
struct BotonesVolumenCamara: UIViewRepresentable {
    /// true al apretar, false al soltar.
    let evento: (Bool) -> Void

    final class Coordinador { var evento: (Bool) -> Void = { _ in } }

    func makeCoordinator() -> Coordinador { Coordinador() }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = true
        context.coordinator.evento = evento
        if #available(iOS 17.2, *) {
            let c = context.coordinator
            v.addInteraction(AVCaptureEventInteraction { e in
                switch e.phase {
                case .began: c.evento(true)
                case .ended: c.evento(false)
                default: break
                }
            })
        }
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { context.coordinator.evento = evento }
}
