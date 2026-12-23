import AVFoundation
import CoreImage
import Speech
import UIKit

/// LA CÁMARA CON VOZ DE CLUBS (T3; reglas en ClubsGrabarReglas.swift y ClubsTranscribirReglas.swift). Aquí vive la única sesión
/// de cámara de Clubs (AVCaptureSession, con video y voz; lo revisa «Probar Clubs»). La Cámara de Alma no se usa ni se toca:
/// esa no graba audio y Clubs es un Módulo aparte.
///   · Con cámara: video vertical de 720 × 1280 en HEVC (H.264 si el teléfono no tiene HEVC), unos 3 MB por 30 s, con la voz.
///   · Solo audio: la misma sesión sin la cámara (no se enciende su luz), la voz en AAC.
///   · La envolvente sale de AVCaptureAudioDataOutput (20 niveles por segundo); cada nivel nuevo llega a `alNivel` para que el
///     centro reaccione a tu voz mientras grabas.
///   · El texto se escribe en el teléfono mientras hablas (requiresOnDeviceRecognition = true): la voz nunca sale del teléfono.
///   · Foto: la misma sesión sin micrófono; toma el siguiente cuadro de la cámara.
///   · El audio de la app no se toca aquí (automaticallyConfiguresApplicationAudioSession = false): ClubsGrabarControl lo pide
///     por la Ventanilla (dentro de Alma, al administrador del audio de la app) antes de grabar y lo suelta al terminar.
/// Todo lo de la sesión, la escritura y el texto pasa en una sola cola (`cola`); lo que se publica, en el hilo principal.
final class ClubsGrabador: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate,
    AVCaptureAudioDataOutputSampleBufferDelegate {
    typealias G = ClubsGrabarReglas
    typealias T = ClubsTranscribirReglas

    /// Lo que quedó al parar.
    struct Toma {
        let archivo: URL
        let modo: G.Modo
        let envolvente: [Float]
        /// Lo que dijiste, con el tiempo de cada palabra.
        let dicho: T.Dicho
    }

    /// La sesión de cámara y micrófono de Clubs (la única).
    let sesion = AVCaptureSession()
    /// Qué cámara: de fábrica la frontal.
    @Published private(set) var lado: G.Lado = G.ladoDeFabrica
    /// Cada nivel nuevo de tu voz (0 a 1), en el hilo principal.
    var alNivel: ((Float) -> Void)?
    /// iOS cortó la cámara o el micrófono (una llamada, otra app), en el hilo principal.
    var alCortar: (() -> Void)?

    private let cola = DispatchQueue(label: "clubs.grabador")
    private let salidaVideo = AVCaptureVideoDataOutput()
    private let salidaAudio = AVCaptureAudioDataOutput()
    private let contexto = CIContext()

    // Solo en `cola`.
    private var armada = false
    private var entradaVideo: AVCaptureDeviceInput?
    private var entradaAudio: AVCaptureDeviceInput?
    private var conVideo = false
    private var conAudio = false
    private var grabando = false
    private var modo: G.Modo = .camara
    private var destino: URL?
    private var escritor: AVAssetWriter?
    private var pistaVideo: AVAssetWriterInput?
    private var pistaAudio: AVAssetWriterInput?
    private var envolvente: G.Envolvente?
    private var pideFoto: ((CGImage?) -> Void)?
    /// Cada grabación es una ronda: lo que llega tarde de una ronda vieja no toca la nueva.
    private var ronda = 0
    private var reconocedor: SFSpeechRecognizer?
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var parcial = T.Dicho()
    private var definitivo: T.Dicho?
    private var textoListo = false
    private var alTexto: (() -> Void)?

    override init() {
        super.init()
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(cortada), name: AVCaptureSession.wasInterruptedNotification, object: sesion)
        n.addObserver(self, selector: #selector(cortada), name: AVCaptureSession.runtimeErrorNotification, object: sesion)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func cortada(_ n: Notification) {
        DispatchQueue.main.async { [weak self] in self?.alCortar?() }
    }

    // MARK: - Permisos

    /// Lo que dijo la persona del permiso de la cámara (.video) o del micrófono (.audio).
    static func permiso(_ tipo: AVMediaType) -> G.Permiso {
        switch AVCaptureDevice.authorizationStatus(for: tipo) {
        case .authorized: return .si
        case .notDetermined: return .preguntar
        default: return .no
        }
    }

    /// Pide los permisos que faltan para este modo (y el de escribir la voz) y avisa en el hilo principal.
    static func pedirPermisos(_ m: G.Modo, listo: @escaping () -> Void) {
        func pedir(_ tipo: AVMediaType, si usa: Bool, _ luego: @escaping () -> Void) {
            guard usa, AVCaptureDevice.authorizationStatus(for: tipo) == .notDetermined else { luego(); return }
            AVCaptureDevice.requestAccess(for: tipo) { _ in luego() }
        }
        pedir(.video, si: m.usaCamara) {
            pedir(.audio, si: m.usaMicrofono) {
                pedirTexto { DispatchQueue.main.async { listo() } }
            }
        }
    }

    /// Pide el permiso de escribir la voz en el teléfono, si nadie lo ha pedido.
    static func pedirTexto(_ listo: @escaping () -> Void = {}) {
        guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else { listo(); return }
        SFSpeechRecognizer.requestAuthorization { _ in listo() }
    }

    // MARK: - Grabar

    /// Enciende la cámara (o solo el micrófono) y graba en `archivo`. `listo(false)` si no se pudo.
    func empezar(_ m: G.Modo, en archivo: URL, listo: @escaping (Bool) -> Void) {
        let lado = self.lado
        cola.async { [self] in
            ronda += 1
            cerrarEscritor()
            guard armar(video: m == .camara, audio: true, lado: lado) else {
                DispatchQueue.main.async { listo(false) }
                return
            }
            try? FileManager.default.removeItem(at: archivo)
            destino = archivo
            modo = m
            envolvente = nil
            empezarTexto()
            grabando = true
            if !sesion.isRunning { sesion.startRunning() }
            let ok = sesion.isRunning
            if !ok { grabando = false; terminarTexto() }
            DispatchQueue.main.async { listo(ok) }
        }
    }

    /// Para y entrega lo grabado en el hilo principal (nil si no quedó nada). Apaga la cámara y el micrófono.
    func terminar(_ listo: @escaping (Toma?) -> Void) {
        cola.async { [self] in
            grabando = false
            let w = escritor, m = modo, url = destino
            let niveles = envolvente?.niveles ?? []
            if w?.status == .writing {
                pistaVideo?.markAsFinished()
                pistaAudio?.markAsFinished()
            }
            escritor = nil; pistaVideo = nil; pistaAudio = nil; destino = nil
            apagar()
            pedido?.endAudio()
            let entregar: (Bool) -> Void = { [self] ok in
                esperarTexto { dicho in
                    var toma: Toma?
                    if ok, let u = url { toma = Toma(archivo: u, modo: m, envolvente: niveles, dicho: dicho) }
                    if toma == nil, let u = url { try? FileManager.default.removeItem(at: u) }
                    DispatchQueue.main.async { listo(toma) }
                }
            }
            guard let w, w.status == .writing else { entregar(false); return }
            w.finishWriting { [weak self] in
                guard let self else { return }
                self.cola.async { entregar(w.status == .completed) }
            }
        }
    }

    /// Para sin guardar nada (cancelada, muy corta, se cerró la pantalla) y avisa en el hilo principal.
    func descartar(_ listo: (() -> Void)? = nil) {
        cola.async { [self] in
            ronda += 1
            grabando = false
            cerrarEscritor()
            if let u = destino { try? FileManager.default.removeItem(at: u) }
            destino = nil
            terminarTexto()
            pideFoto = nil
            apagar()
            if let listo { DispatchQueue.main.async { listo() } }
        }
    }

    /// Cambia de cámara (frontal o trasera). Si la cámara está encendida, cambia en vivo.
    func girar() {
        lado = lado.otro
        let nuevo = lado
        cola.async { [self] in
            guard conVideo else { return }
            _ = armar(video: true, audio: conAudio, lado: nuevo)
        }
    }

    // MARK: - Foto

    /// Enciende la cámara sin micrófono para tomar una foto.
    func encenderParaFoto(_ listo: @escaping (Bool) -> Void) {
        let lado = self.lado
        cola.async { [self] in
            guard !grabando, armar(video: true, audio: false, lado: lado) else {
                DispatchQueue.main.async { listo(false) }
                return
            }
            if !sesion.isRunning { sesion.startRunning() }
            let ok = sesion.isRunning
            DispatchQueue.main.async { listo(ok) }
        }
    }

    /// Toma el siguiente cuadro de la cámara encendida y lo entrega en el hilo principal (nil si no llegó).
    func tomarFoto(_ listo: @escaping (CGImage?) -> Void) {
        cola.async { [self] in
            guard sesion.isRunning, conVideo else {
                DispatchQueue.main.async { listo(nil) }
                return
            }
            pideFoto = listo
        }
    }

    /// Apaga la cámara de la foto.
    func apagarFoto() {
        cola.async { [self] in
            pideFoto = nil
            if !grabando { apagar() }
        }
    }

    // MARK: - La sesión (en `cola`)

    private func armar(video: Bool, audio: Bool, lado: G.Lado) -> Bool {
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        if !armada {
            sesion.automaticallyConfiguresApplicationAudioSession = false
            salidaVideo.alwaysDiscardsLateVideoFrames = true
            salidaVideo.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
            salidaVideo.setSampleBufferDelegate(self, queue: cola)
            salidaAudio.setSampleBufferDelegate(self, queue: cola)
            if sesion.canAddOutput(salidaVideo) { sesion.addOutput(salidaVideo) }
            if sesion.canAddOutput(salidaAudio) { sesion.addOutput(salidaAudio) }
            armada = true
        }
        let posicion: AVCaptureDevice.Position = lado == .frontal ? .front : .back
        if video {
            if entradaVideo?.device.position != posicion {
                if let e = entradaVideo { sesion.removeInput(e); entradaVideo = nil }
                guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: posicion),
                      let e = try? AVCaptureDeviceInput(device: d), sesion.canAddInput(e) else { conVideo = false; return false }
                sesion.addInput(e)
                entradaVideo = e
            }
            if sesion.canSetSessionPreset(.hd1280x720) { sesion.sessionPreset = .hd1280x720 }
            if let c = salidaVideo.connection(with: .video) {
                if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
                if c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring = false
                    c.isVideoMirrored = posicion == .front
                }
            }
        } else if let e = entradaVideo {
            sesion.removeInput(e)
            entradaVideo = nil
        }
        conVideo = video
        if audio {
            if entradaAudio == nil {
                guard let d = AVCaptureDevice.default(for: .audio), let e = try? AVCaptureDeviceInput(device: d),
                      sesion.canAddInput(e) else { conAudio = false; return false }
                sesion.addInput(e)
                entradaAudio = e
            }
        } else if let e = entradaAudio {
            sesion.removeInput(e)
            entradaAudio = nil
        }
        conAudio = audio
        return true
    }

    private func apagar() {
        if sesion.isRunning { sesion.stopRunning() }
    }

    private func cerrarEscritor() {
        if let w = escritor, w.status == .writing { w.cancelWriting() }
        escritor = nil
        pistaVideo = nil
        pistaAudio = nil
    }

    /// Abre el archivo al llegar el primer cuadro (con cámara) o el primer audio (solo audio).
    private func abrir(en t: CMTime, cuadro: CVPixelBuffer?) {
        guard let url = destino, let w = try? AVAssetWriter(outputURL: url, fileType: modo == .camara ? .mp4 : .m4a) else {
            grabando = false
            return
        }
        w.shouldOptimizeForNetworkUse = true
        if modo == .camara, let px = cuadro {
            let codec: AVVideoCodecType = salidaVideo.availableVideoCodecTypesForAssetWriter(writingTo: .mp4).contains(.hevc) ? .hevc : .h264
            let (ancho, alto) = Self.medida(ancho: CVPixelBufferGetWidth(px), alto: CVPixelBufferGetHeight(px))
            let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: codec,
                AVVideoWidthKey: ancho,
                AVVideoHeightKey: alto,
                AVVideoScalingModeKey: AVVideoScalingModeResizeAspectFill,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 720_000],
            ])
            v.expectsMediaDataInRealTime = true
            if w.canAdd(v) { w.add(v); pistaVideo = v }
        }
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 44_100,
            AVEncoderBitRateKey: 64_000,
        ])
        a.expectsMediaDataInRealTime = true
        if w.canAdd(a) { w.add(a); pistaAudio = a }
        guard w.startWriting() else {
            grabando = false
            return
        }
        w.startSession(atSourceTime: t)
        escritor = w
    }

    /// La medida del video: lo que da la cámara, sin pasar de 720 × 1280 (o 1280 × 720), en números pares.
    private static func medida(ancho: Int, alto: Int) -> (Int, Int) {
        let largo = Double(max(ancho, alto)), corto = Double(min(ancho, alto))
        let f = min(1, 1280 / max(1, largo), 720 / max(1, corto))
        let par: (Double) -> Int = { max(2, Int(($0 * f / 2).rounded()) * 2) }
        return (par(Double(ancho)), par(Double(alto)))
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === salidaVideo {
            let px = CMSampleBufferGetImageBuffer(sb)
            if let pide = pideFoto, let px {
                pideFoto = nil
                let imagen = CIImage(cvPixelBuffer: px)
                let foto = contexto.createCGImage(imagen, from: imagen.extent)
                DispatchQueue.main.async { pide(foto) }
            }
            guard grabando, modo == .camara else { return }
            if escritor == nil { abrir(en: CMSampleBufferGetPresentationTimeStamp(sb), cuadro: px) }
            if let v = pistaVideo, v.isReadyForMoreMediaData { _ = v.append(sb) }
        } else if output === salidaAudio {
            guard grabando else { return }
            if modo == .audio, escritor == nil { abrir(en: CMSampleBufferGetPresentationTimeStamp(sb), cuadro: nil) }
            // Con cámara, el archivo empieza en el primer cuadro: la voz de antes no entra (ni a la envolvente ni al texto).
            guard escritor != nil else { return }
            if let a = pistaAudio, a.isReadyForMoreMediaData { _ = a.append(sb) }
            pedido?.appendAudioSampleBuffer(sb)
            if let audio = Self.muestras(sb) {
                if envolvente == nil { envolvente = G.Envolvente(frecuencia: audio.frecuencia) }
                if let n = envolvente?.agregar(audio.valores) {
                    DispatchQueue.main.async { [weak self] in self?.alNivel?(n) }
                }
            }
        }
    }

    /// Las muestras del micrófono entre -1 y 1 (el primer canal) y cuántas van por segundo.
    private static func muestras(_ sb: CMSampleBuffer) -> (valores: [Float], frecuencia: Double)? {
        guard let formato = CMSampleBufferGetFormatDescription(sb),
              let d = CMAudioFormatDescriptionGetStreamBasicDescription(formato)?.pointee,
              d.mFormatID == kAudioFormatLinearPCM, let bloque = CMSampleBufferGetDataBuffer(sb) else { return nil }
        var largo = 0
        var puntero: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(bloque, atOffset: 0, lengthAtOffsetOut: &largo, totalLengthOut: nil,
                                          dataPointerOut: &puntero) == kCMBlockBufferNoErr, let p = puntero, largo > 0 else { return nil }
        let separados = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let canales = separados ? 1 : max(1, Int(d.mChannelsPerFrame))
        var r: [Float] = []
        if d.mFormatFlags & kAudioFormatFlagIsFloat != 0, d.mBitsPerChannel == 32 {
            let n = largo / 4
            p.withMemoryRebound(to: Float.self, capacity: n) { f in
                r = stride(from: 0, to: n, by: canales).map { f[$0] }
            }
        } else if d.mBitsPerChannel == 16 {
            let n = largo / 2
            p.withMemoryRebound(to: Int16.self, capacity: n) { f in
                r = stride(from: 0, to: n, by: canales).map { Float(f[$0]) / 32_768 }
            }
        } else {
            return nil
        }
        return (valores: r, frecuencia: d.mSampleRate)
    }

    // MARK: - El texto, en el teléfono (en `cola`)

    private func empezarTexto() {
        terminarTexto()
        guard let rec = SFSpeechRecognizer(locale: Locale(identifier: T.idioma)),
              T.transcribe(permiso: SFSpeechRecognizer.authorizationStatus() == .authorized, enElTelefono: rec.supportsOnDeviceRecognition),
              rec.isAvailable else { return }
        let q = OperationQueue()
        q.underlyingQueue = cola
        q.maxConcurrentOperationCount = 1
        rec.queue = q
        let p = SFSpeechAudioBufferRecognitionRequest()
        p.requiresOnDeviceRecognition = true
        p.shouldReportPartialResults = true
        p.addsPunctuation = true
        let r = ronda
        reconocedor = rec
        pedido = p
        textoListo = false
        tarea = rec.recognitionTask(with: p) { [weak self] res, err in
            guard let self, self.ronda == r else { return }
            if let res {
                let t = res.bestTranscription
                self.parcial = T.Dicho(texto: t.formattedString,
                                       palabras: t.segments.map { ClubsPalabra(texto: $0.substring, inicio: $0.timestamp, duracion: $0.duration) })
                if res.isFinal {
                    self.definitivo = self.parcial
                    self.cerrarTexto()
                }
            } else if err != nil {
                self.cerrarTexto()
            }
        }
    }

    /// Espera el texto final un momento (ClubsTranscribirReglas.esperaFinal) y entrega el que vale.
    private func esperarTexto(_ listo: @escaping (T.Dicho) -> Void) {
        let entregar: () -> Void = { [self] in
            let t = T.elegir(definitivo: definitivo, parcial: parcial)
            terminarTexto()
            listo(t)
        }
        guard tarea != nil, !textoListo else { entregar(); return }
        alTexto = entregar
        let r = ronda
        cola.asyncAfter(deadline: .now() + T.esperaFinal) { [weak self] in
            guard let self, self.ronda == r else { return }
            self.cerrarTexto()
        }
    }

    private func cerrarTexto() {
        textoListo = true
        if let f = alTexto {
            alTexto = nil
            f()
        }
    }

    private func terminarTexto() {
        tarea?.cancel()
        tarea = nil
        pedido = nil
        reconocedor = nil
        alTexto = nil
        parcial = T.Dicho()
        definitivo = nil
        textoListo = false
    }
}
