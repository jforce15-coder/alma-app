import AVFoundation
import SwiftUI
import Vision

/// La cámara de enfrente del coach (CoachVista). Cada cuadro se mira en el teléfono con Vision, salen de él las 19 uniones del
/// cuerpo y el cuadro se suelta: no se guarda ninguna foto ni video, no hay red, ni registros, ni reconocimiento de caras. Lo
/// cuida «Probar el coach» (testflight.yml).
///   · El video en pantalla va en espejo; a Vision le llega SIN espejo: así la derecha es siempre la de la persona.
///   · Los palitos usan el marco que da la propia vista previa (`marco`), recorte incluido: por eso caen sobre el cuerpo.
///   · Unas 15 lecturas por segundo; si el teléfono se calienta, menos. Un cuadro que llega tarde se descarta.
/// Se abre y se cierra en el hilo principal; la sesión y Vision corren en su cola.
final class CoachCamara: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Lectura { var cuerpos: [CoachPose], luz: Double, t: Double }

    /// Cada lectura, en el hilo principal.
    var alLeer: ((Lectura) -> Void)?
    /// La cámara abrió (true) o no se pudo (false).
    var alAbrir: ((Bool) -> Void)?
    /// iOS la quitó: una llamada, otra app o el teléfono al fondo.
    var alCortarse: (() -> Void)?

    fileprivate let sesion = AVCaptureSession()
    private let salida = AVCaptureVideoDataOutput()
    private let cola = DispatchQueue(label: "alma.coach.camara", qos: .userInitiated)
    private let sena = UUID()
    private var avisos: [NSObjectProtocol] = []
    // Hilo principal
    private var abierta = false
    private weak var capa: AVCaptureVideoPreviewLayer?
    private var aparato: AVCaptureDevice?
    private var giros: AVCaptureDevice.RotationCoordinator?, mirando: NSKeyValueObservation?
    // Cola de la cámara
    private var lista = false, mira = true, ultima = 0.0
    private let pedido = VNDetectHumanBodyPoseRequest()

    override init() {
        super.init()
        let c = NotificationCenter.default
        for n in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.runtimeErrorNotification] {
            avisos.append(c.addObserver(forName: n, object: sesion, queue: .main) { [weak self] _ in
                guard let self, self.abierta else { return }
                self.alCortarse?()
            })
        }
    }

    deinit {
        avisos.forEach { NotificationCenter.default.removeObserver($0) }
        let s = sesion, mia = sena
        cola.async { if s.isRunning { s.stopRunning() } }
        DispatchQueue.main.async { TurnoCamara.shared.soltar(mia) }
    }

    // MARK: Abrir y cerrar

    func abrir() {
        guard !abierta else { return }
        abierta = true
        // Primero la sueltan las demás funciones de Alma; si mientras tanto se cerró, no se prende.
        TurnoCamara.shared.tomar(sena) { [weak self] in
            guard let self, self.abierta else { return }
            self.cola.async {
                if !self.lista { self.lista = self.configura() }
                let bien = self.lista
                self.mira = true
                if bien, !self.sesion.isRunning { self.sesion.startRunning() }
                let d = (self.sesion.inputs.first as? AVCaptureDeviceInput)?.device
                DispatchQueue.main.async {
                    guard self.abierta else { return self.apaga() }
                    self.aparato = d
                    self.endereza()
                    self.alAbrir?(bien)
                }
            }
        }
    }

    func cerrar() {
        guard abierta else { return }
        abierta = false
        apaga()
    }

    private func apaga() {
        mirando = nil; giros = nil
        cola.async { [self] in
            if sesion.isRunning { sesion.stopRunning() }
            // Con la cámara ya apagada, el turno queda libre (si no se volvió a abrir).
            DispatchQueue.main.async { if !self.abierta { TurnoCamara.shared.soltar(self.sena) } }
        }
    }

    /// Mientras se ve la demostración no hace falta mirar el cuerpo.
    func atiende(_ si: Bool) { cola.async { self.mira = si } }

    private func configura() -> Bool {
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        sesion.automaticallyConfiguresApplicationAudioSession = false   // sin micrófono: el audio de Alma no se toca
        // La más abierta primero: la persona cabe completa sin irse tan lejos.
        let hay = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInUltraWideCamera, .builtInTrueDepthCamera, .builtInWideAngleCamera], mediaType: .video, position: .front).devices
        guard let d = hay.first, let e = try? AVCaptureDeviceInput(device: d), sesion.canAddInput(e) else { return false }
        sesion.addInput(e)
        guard sesion.canSetSessionPreset(.photo), sesion.canAddOutput(salida) else { sesion.removeInput(e); return false }
        sesion.sessionPreset = .photo   // toda la altura del sensor (4:3); a Vision le llegan cuadros del tamaño de la pantalla
        sesion.addOutput(salida)
        salida.alwaysDiscardsLateVideoFrames = true
        salida.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        salida.setSampleBufferDelegate(self, queue: cola)
        if let c = salida.connection(with: .video) {
            if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = false }
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }   // estabilizado, el cuadro no coincide con lo que se ve
        }
        return true
    }

    // MARK: Derecho en el iPhone y en el iPad, y el mismo marco que el video

    fileprivate func pon(_ c: AVCaptureVideoPreviewLayer) { capa = c; if abierta { endereza() } }

    /// El video y lo que mira Vision giran juntos: el horizonte sale del propio aparato.
    private func endereza() {
        guard let capa, let aparato else { return }
        if let c = capa.connection, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true }
        let g = AVCaptureDevice.RotationCoordinator(device: aparato, previewLayer: capa)
        giros = g
        mirando = g.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] r, _ in
            let a = r.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async { self?.gira(a) }
        }
    }
    private func gira(_ a: CGFloat) {
        if let c = capa?.connection, c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
        cola.async { [salida] in
            if let c = salida.connection(with: .video), c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
        }
    }

    /// Dónde cae la imagen entera en la vista previa (en sus puntos). nil mientras no se sabe.
    var marco: CoachReglas.Marco? {
        guard abierta, let capa, capa.connection != nil else { return nil }
        let r = capa.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard r.width > 1, r.height > 1, r.width.isFinite, r.height.isFinite else { return nil }
        return .init(x: r.minX, y: r.minY, ancho: r.width, alto: r.height)
    }

    // MARK: Mirar (cola de la cámara)

    private var espera: Double {
        switch ProcessInfo.processInfo.thermalState {
        case .serious: return 1.0 / 8
        case .critical: return 1.0 / 5
        default: return 1.0 / 16
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let t = CACurrentMediaTime()
        guard mira, t - ultima >= espera, let cuadro = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        ultima = t
        let ancho = Double(CVPixelBufferGetWidth(cuadro)), alto = Double(CVPixelBufferGetHeight(cuadro))
        guard ancho > 0, alto > 0 else { return }
        var cuerpos: [CoachPose] = []
        if (try? VNImageRequestHandler(cvPixelBuffer: cuadro, orientation: .up, options: [:]).perform([pedido])) != nil {
            cuerpos = (pedido.results ?? []).prefix(6).compactMap { Self.pose($0, ancho / alto) }
        }
        let l = Lectura(cuerpos: cuerpos, luz: Self.luz(cuadro), t: t)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.abierta else { return }
            self.alLeer?(l)
        }
    }

    private static let nombres: [(VNHumanBodyPoseObservation.JointName, CoachUnion)] = [
        (.nose, .nariz), (.leftEye, .ojoIzquierdo), (.rightEye, .ojoDerecho), (.leftEar, .orejaIzquierda), (.rightEar, .orejaDerecha), (.neck, .cuello),
        (.leftShoulder, .hombroIzquierdo), (.rightShoulder, .hombroDerecho), (.leftElbow, .codoIzquierdo), (.rightElbow, .codoDerecho),
        (.leftWrist, .munecaIzquierda), (.rightWrist, .munecaDerecha), (.root, .raiz), (.leftHip, .caderaIzquierda), (.rightHip, .caderaDerecha),
        (.leftKnee, .rodillaIzquierda), (.rightKnee, .rodillaDerecha), (.leftAnkle, .tobilloIzquierdo), (.rightAnkle, .tobilloDerecho)]

    /// Vision cuenta desde abajo; aquí se cuenta desde arriba, como la pantalla.
    private static func pose(_ o: VNHumanBodyPoseObservation, _ proporcion: Double) -> CoachPose? {
        guard let p = try? o.recognizedPoints(.all) else { return nil }
        var r: [CoachUnion: CoachPunto] = [:]
        for (n, u) in nombres { if let q = p[n], q.confidence > 0 { r[u] = CoachPunto(Double(q.location.x), 1 - Double(q.location.y), Double(q.confidence)) } }
        return r.isEmpty ? nil : CoachPose(puntos: r, proporcion: proporcion)
    }

    /// Qué tan claro está (0 a 1): un punto de cada 32, del plano de brillo.
    private static func luz(_ cuadro: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(cuadro, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(cuadro, .readOnly) }
        guard let b = CVPixelBufferGetBaseAddressOfPlane(cuadro, 0) else { return 1 }
        let w = CVPixelBufferGetWidthOfPlane(cuadro, 0), h = CVPixelBufferGetHeightOfPlane(cuadro, 0), fila = CVPixelBufferGetBytesPerRowOfPlane(cuadro, 0)
        let p = b.assumingMemoryBound(to: UInt8.self)
        var suma = 0, n = 0
        for y in stride(from: 0, to: h, by: 32) { for x in stride(from: 0, to: w, by: 32) { suma += Int(p[y * fila + x]); n += 1 } }
        return n > 0 ? Double(suma) / Double(n) / 255 : 1
    }
}

/// Lo que la persona ve de sí misma, en espejo y llenando la vista.
struct CoachPrevia: UIViewRepresentable {
    let camara: CoachCamara

    final class Lienzo: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Lienzo {
        let v = Lienzo()
        v.backgroundColor = .black
        v.isAccessibilityElement = false
        v.capa.videoGravity = .resizeAspectFill
        v.capa.session = camara.sesion
        camara.pon(v.capa)
        return v
    }
    func updateUIView(_ v: Lienzo, context: Context) {}
    static func dismantleUIView(_ v: Lienzo, coordinator: ()) { v.capa.session = nil }
}
