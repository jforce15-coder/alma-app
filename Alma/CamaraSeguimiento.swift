import AVFoundation
import SwiftUI
import UIKit
import Vision

/// La cámara de «Alma te sigue» (Juan, 11-dic-2026; Hub specs/2026-12-11-alma-te-sigue). Modo mínimo, para no gastar batería:
///   · La cámara frontal en su formato más chico (352 x 288; si no, 640 x 480) a `Seguimiento.fps` cuadros por segundo, en
///     YUV sin convertir, descartando los cuadros que llegan tarde. Sin vista previa, sin grabar, sin fotos: solo la salida de
///     cuadros, que se miran y se sueltan. No toca la sesión de audio (la llamada sigue igual).
///   · Vision en el teléfono, sin red: la parte de arriba de una persona cada `Seguimiento.detectarCada` cuadros (si no hay,
///     una cara) y entre medio el rastreador rápido. A quién sigue lo decide Seguimiento.elegir.
///   · Sale un recuadro (números en memoria) hacia el motor (AlmaTeSigue.swift). Ningún cuadro se guarda ni sale del teléfono.
///   · La vista con el recuadro (CamaraSeguimientoVista) solo existe mientras la hoja está abierta.
/// iOS apaga la cámara con la app al fondo (videoDeviceNotAvailableInBackground); el motor la apaga antes.
final class CamaraSeguimiento: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = CamaraSeguimiento()

    @Published private(set) var activa = false
    @Published private(set) var conPersona = false
    @Published private(set) var permiso: Bool? = CamaraSeguimiento.leerPermiso()

    /// El último recuadro (para la hoja: se lee en el hilo principal).
    private(set) var recuadroAhora: Seguimiento.Recuadro?
    /// Proporción de la imagen derecha (ancho / alto), para dibujar el recuadro.
    private(set) var proporcion = 0.75
    /// Cada recuadro nuevo (en el hilo principal): el recuadro o nil, los grados que ve la imagen y la hora.
    var alNuevo: ((Seguimiento.Recuadro?, (ancho: Double, alto: Double), Double) -> Void)?
    /// La medida de cuánto gasta (cada 30 s, para «Lo último»).
    var alMedir: ((String) -> Void)?

    let sesion = AVCaptureSession()
    private let cola = DispatchQueue(label: "alma.seguimiento.camara", qos: .userInitiated)
    private let salida = AVCaptureVideoDataOutput()
    private var configurada = false
    private var lado: Seguimiento.Lado = .vertical
    private var fov = 60.0, largo = 352.0, corto = 288.0
    private var campo = Seguimiento.campo(fovSensor: 60, largo: 352, corto: 288, vertical: true)
    private let secuencia = VNSequenceRequestHandler()
    private var rastreo: VNTrackObjectRequest?
    private var anterior: Seguimiento.Recuadro?
    private var perdidaDesde: Double?
    private var cuadro = 0
    private var medida = Seguimiento.Medida()
    private let personas: VNDetectHumanRectanglesRequest = {
        let r = VNDetectHumanRectanglesRequest()
        r.upperBodyOnly = true
        return r
    }()
    private let caras = VNDetectFaceRectanglesRequest()

    private override init() {
        super.init()
        sesion.automaticallyConfiguresApplicationAudioSession = false   // la llamada manda en el audio
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: sesion, queue: .main) { [weak self] n in
            let r = (n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).flatMap { AVCaptureSession.InterruptionReason(rawValue: $0) }
            if r == .videoDeviceNotAvailableInBackground { EstabilizadorServicio.shared.nota("Seguimiento: iOS pausó la cámara (Alma al fondo).") }
            self?.marcar(nil)
        }
    }

    static func leerPermiso() -> Bool? {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return nil
        default: return false
        }
    }

    // MARK: - Encender y apagar (desde el motor, en el hilo principal)

    func encender() {
        guard !activa else { return }
        permiso = Self.leerPermiso()
        if permiso == nil {
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { self.permiso = ok; AlmaTeSigue.shared.evaluar() }
            }
            return
        }
        guard permiso == true else { return }
        activa = true
        cola.async { [weak self] in
            guard let self else { return }
            if !self.configurada { self.configurada = self.configurar() }
            guard self.configurada else { DispatchQueue.main.async { self.activa = false }; return }
            self.reiniciar()
            if !self.sesion.isRunning { self.sesion.startRunning() }
        }
    }

    func apagar() {
        guard activa else { return }
        activa = false
        marcar(nil)
        cola.async { [weak self] in
            guard let self else { return }
            if self.sesion.isRunning { self.sesion.stopRunning() }
            self.reiniciar()
        }
    }

    /// Cómo está el teléfono (UIDeviceOrientation): Vision ve la imagen derecha y los grados del campo cambian.
    func ponerLado(_ l: Seguimiento.Lado) {
        cola.async { [weak self] in
            guard let self, self.lado != l else { return }
            self.lado = l
            self.recalcular()
            self.rastreo = nil
            self.anterior = nil
        }
    }

    // MARK: - En la cola de la cámara

    private func configurar() -> Bool {
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        // El formato más chico: menos pixeles que mover, menos batería. Vision no necesita más para ver a una persona.
        if sesion.canSetSessionPreset(.cif352x288) { sesion.sessionPreset = .cif352x288 }
        else if sesion.canSetSessionPreset(.vga640x480) { sesion.sessionPreset = .vga640x480 }
        else { sesion.sessionPreset = .low }
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let entrada = try? AVCaptureDeviceInput(device: dev), sesion.canAddInput(entrada) else { return false }
        sesion.addInput(entrada)
        salida.alwaysDiscardsLateVideoFrames = true
        salida.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        salida.setSampleBufferDelegate(self, queue: cola)
        guard sesion.canAddOutput(salida) else { return false }
        sesion.addOutput(salida)
        // 12 cuadros por segundo si el formato lo deja.
        if (try? dev.lockForConfiguration()) != nil {
            let f = Seguimiento.fps
            if dev.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= f && $0.maxFrameRate >= f }) {
                let d = CMTime(value: 1, timescale: CMTimeScale(f))
                dev.activeVideoMinFrameDuration = d
                dev.activeVideoMaxFrameDuration = d
            }
            dev.unlockForConfiguration()
        }
        fov = Double(dev.activeFormat.videoFieldOfView)
        let dims = CMVideoFormatDescriptionGetDimensions(dev.activeFormat.formatDescription)
        largo = Double(max(dims.width, dims.height)); corto = Double(min(dims.width, dims.height))
        recalcular()
        return true
    }

    private func recalcular() {
        let vertical = lado == .vertical || lado == .verticalAlReves
        campo = Seguimiento.campo(fovSensor: fov, largo: largo, corto: corto, vertical: vertical)
        let p = largo > 0 ? corto / largo : 0.75
        let prop = vertical ? p : (p > 0 ? 1 / p : 1.33)
        DispatchQueue.main.async { self.proporcion = prop }
    }

    private func reiniciar() {
        rastreo = nil; anterior = nil; perdidaDesde = nil; cuadro = 0
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let t0 = ProcessInfo.processInfo.systemUptime
        let ori = CGImagePropertyOrientation(rawValue: Seguimiento.orientacion(lado)) ?? .leftMirrored
        cuadro += 1
        var r: Seguimiento.Recuadro?
        if rastreo == nil || cuadro % Seguimiento.detectarCada == 0 {
            r = detectar(pb, ori)
            if let r {
                // El rastreador arranca (o se corrige) desde lo que se detectó: no se va corriendo de a poco.
                let req = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: Self.cg(r)))
                req.trackingLevel = .fast
                rastreo = req
            }
        }
        if r == nil, let req = rastreo {
            try? secuencia.perform([req], on: pb, orientation: ori)
            if let o = req.results?.first as? VNDetectedObjectObservation, Double(o.confidence) >= Seguimiento.confianzaMin {
                req.inputObservation = o
                r = Self.recuadro(o.boundingBox)
            } else { rastreo = nil }
        }
        let t = ProcessInfo.processInfo.systemUptime
        if let r { anterior = r; perdidaDesde = nil }
        else {
            if perdidaDesde == nil { perdidaDesde = t }
            if let p = perdidaDesde, t - p > 1.5 { anterior = nil }   // perdida un rato: la próxima vez elige de nuevo
        }
        let nota = medida.cuadro(t: t, ms: (t - t0) * 1000)
        let c = campo
        DispatchQueue.main.async { [weak self] in
            guard let self, self.activa else { return }
            self.marcar(r)
            self.alNuevo?(r, c, t)
            if let nota { self.alMedir?(nota) }
        }
    }

    private func detectar(_ pb: CVPixelBuffer, _ ori: CGImagePropertyOrientation) -> Seguimiento.Recuadro? {
        let h = VNImageRequestHandler(cvPixelBuffer: pb, orientation: ori, options: [:])
        try? h.perform([personas])
        var cand = (personas.results ?? []).map { Self.recuadro($0.boundingBox) }
        if cand.isEmpty {
            try? h.perform([caras])
            cand = (caras.results ?? []).map { Self.recuadro($0.boundingBox) }
        }
        return Seguimiento.elegir(cand, anterior: anterior)
    }

    private func marcar(_ r: Seguimiento.Recuadro?) {
        recuadroAhora = r
        if conPersona != (r != nil) { conPersona = r != nil }
    }

    static func recuadro(_ b: CGRect) -> Seguimiento.Recuadro {
        Seguimiento.Recuadro(x: Double(b.origin.x), y: Double(b.origin.y), ancho: Double(b.width), alto: Double(b.height))
    }

    static func cg(_ r: Seguimiento.Recuadro) -> CGRect {
        CGRect(x: r.x, y: r.y, width: r.ancho, height: r.alto)
    }
}

// MARK: - El iconito (el interruptor «Seguirme»)

/// Arriba, chiquito y tenue, mientras el estabilizador está conectado (Juan, 11-dic-2026): un toque apaga el seguimiento y la
/// cámara (queda solo el micrófono) y otro lo prende; mantener presionado abre la cámara con el recuadro. El punto es coral si
/// sigue a alguien y gris si busca. El punto verde de iOS sale aparte, siempre que la cámara está encendida.
struct IconitoCamara: View {
    @ObservedObject private var motor = AlmaTeSigue.shared
    @ObservedObject private var camara = CamaraSeguimiento.shared
    @ObservedObject private var estab = EstabilizadorServicio.shared
    @State private var ver = false

    var body: some View {
        if estab.conectado {
            ZStack(alignment: .topTrailing) {
                Image(systemName: camara.activa ? "camera.fill" : "camera.slash.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.black.opacity(0.28)))
                if camara.activa {
                    Circle().fill(camara.conPersona ? Color.almaCoral : Color.gray).frame(width: 5, height: 5).offset(x: -1, y: 1)
                }
            }
            .opacity(camara.activa ? 0.55 : 0.35)
            .frame(width: 34, height: 34)
            .contentShape(Rectangle())
            .onTapGesture {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                motor.ponerSeguirme(!motor.seguirme)
            }
            .onLongPressGesture(minimumDuration: 0.45) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                ver = true
            }
            .accessibilityLabel(camara.activa ? "Alma te sigue con la cámara. Toca para apagar; mantén presionado para verla."
                                              : "Seguirme apagado. Toca para prender la cámara.")
            .sheet(isPresented: $ver) { CamaraSeguimientoVista().presentationDragIndicator(.visible).presentationCornerRadius(28) }
        }
    }
}

// MARK: - La hoja con la cámara y el recuadro

/// Solo mientras está abierta se dibuja la cámara (esa vista sí gasta más). El recuadro es el que ve Vision.
struct CamaraSeguimientoVista: View {
    @ObservedObject private var motor = AlmaTeSigue.shared
    @ObservedObject private var camara = CamaraSeguimiento.shared

    var body: some View {
        VStack(spacing: 14) {
            Text("Alma te sigue").font(.custom("Cormorant Garamond", size: 28).italic()).padding(.top, 22)
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black)
                if camara.activa {
                    VistaPrevia(sesion: camara.sesion).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    TimelineView(.periodic(from: .now, by: 1 / Seguimiento.fps)) { _ in
                        GeometryReader { g in
                            if let r = camara.recuadroAhora {
                                let caja = Self.encajar(proporcion: camara.proporcion, en: g.size)
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.almaCoral, lineWidth: 2)
                                    .frame(width: r.ancho * caja.width, height: r.alto * caja.height)
                                    .position(x: caja.minX + r.centroX * caja.width, y: caja.minY + (1 - r.centroY) * caja.height)
                            }
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "camera.slash").font(.system(size: 28))
                        Text(motor.porQueNo.map { "Cámara apagada: " + $0 + "." } ?? "Cámara apagada.")
                            .font(.custom("Montserrat", size: 13)).multilineTextAlignment(.center).padding(.horizontal, 24)
                    }
                    .foregroundStyle(.white.opacity(0.8))
                }
            }
            .aspectRatio(camara.proporcion, contentMode: .fit)
            .frame(maxHeight: 460)
            .padding(.horizontal, 20)
            Toggle("Seguirme", isOn: Binding(get: { motor.seguirme }, set: { motor.ponerSeguirme($0) }))
                .font(.custom("Montserrat", size: 15)).tint(Color.almaCoral).padding(.horizontal, 28)
            Text("Solo ve dónde estás, aquí en tu teléfono: no graba, no guarda fotos y no envía imágenes.")
                .font(.custom("Montserrat", size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 28)
            Spacer(minLength: 10)
        }
    }

    /// El rectángulo donde cabe la imagen (como la vista previa con resizeAspect).
    static func encajar(proporcion p: Double, en s: CGSize) -> CGRect {
        guard p > 0, s.width > 0, s.height > 0 else { return CGRect(origin: .zero, size: s) }
        let w = min(s.width, s.height * p), h = w / p
        return CGRect(x: (s.width - w) / 2, y: (s.height - h) / 2, width: w, height: h)
    }
}

/// La vista previa de la cámara (solo en la hoja). En espejo, como te ves en la cámara frontal.
private struct VistaPrevia: UIViewRepresentable {
    let sesion: AVCaptureSession

    final class Vista: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.capa.session = sesion
        v.capa.videoGravity = .resizeAspect
        if let c = v.capa.connection, c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {}

    static func dismantleUIView(_ v: Vista, coordinator: ()) { v.capa.session = nil }
}
