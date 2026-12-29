import AVFoundation
import SwiftUI
import Vision

private typealias R = EscaneoSoloReglas

/// La cámara de enfrente del modo «Lo hago solo» (Juan, 29-dic-2026): mira si la persona cabe en el cuadro (Vision, en el
/// teléfono), se lo dice en voz alta y en grande, cuenta 3 y toma las fotos sola mientras la persona gira. Las fotos van
/// a la carpeta que le da la pantalla del escaneo (cifrada, fuera de iCloud) y de aquí no salen a ningún lado: ni red,
/// ni Fotos, ni registros. Las cuentas: EscaneoSoloReglas (prueba: Pruebas/EscaneoSolo). Todo cambio de fase pasa por el
/// reloj y cada fase tiene su límite: nada espera para siempre. Es privada a este archivo a propósito: ninguna otra parte
/// de la app puede abrir esta cámara ni tocar su sesión.
private final class EscaneoSoloCamara: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    enum Fase: Equatable { case abriendo, encuadre, cuenta(Int), girando, listo, pausa(String) }

    @Published private(set) var fase: Fase = .abriendo
    @Published private(set) var aviso: EscaneoSoloAviso = .sinPersona
    @Published private(set) var fotos = 0
    fileprivate let sesion = AVCaptureSession()
    /// Ya están todas las fotos (y la cámara apagada).
    var alTerminar: (() -> Void)?
    /// Nadie contestó en la pantalla de reintentar: se cancela sola.
    var alRendirse: (() -> Void)?

    private let cola = DispatchQueue(label: "alma.escaneo.solo")
    private let salidaFotos = AVCapturePhotoOutput()
    private let salidaCuadros = AVCaptureVideoDataOutput()
    private let voz = AVSpeechSynthesizer()
    private let sena = UUID()
    private var avisos: [NSObjectProtocol] = []
    // Solo en el hilo principal.
    private var parte = EscaneoParte.cuerpo
    private var carpeta: URL?
    private var abierta = false, lista = false, enVuelo = false
    private var reloj: Timer?
    private var entro = Date(), vistoEn = Date(), calladoHasta = Date(), dichoEn = Date.distantPast
    private var bienDesde: Date?, incompletoDesde: Date?, ultimoDicho: String?
    private var tramoDicho = -1, cuentaDicha = 0
    // Solo en la cola de la cámara.
    private var configurada = false, ultimaMirada = 0.0
    private var parteCola = EscaneoParte.cuerpo

    override init() {
        super.init()
        // La voz usa su propia sesión de audio: no toca la de Alma (llamadas, música, la guía).
        voz.usesApplicationAudioSession = false
        avisos.append(NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: sesion, queue: .main) { [weak self] _ in
            self?.interrumpe()
        })
    }

    deinit {
        avisos.forEach { NotificationCenter.default.removeObserver($0) }
        reloj?.invalidate()
        let s = sesion, mia = sena
        if s.isRunning { DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() } }
        DispatchQueue.main.async { TurnoCamara.shared.soltar(mia) }
    }

    // MARK: Abrir y cerrar (hilo principal)

    func abrir(_ p: EscaneoParte, en u: URL) {
        guard !abierta else { return }
        abierta = true; parte = p; carpeta = u; fotos = 0; enVuelo = false
        pasa(.abriendo)
        reloj = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tic() }
        // Primero la sueltan las demás funciones de Alma (TurnoCamara); si mientras tanto se cerró, no se prende.
        TurnoCamara.shared.tomar(sena) { [weak self] in
            guard let self, self.abierta else { return }
            self.prende()
        }
    }

    func cerrar() {
        guard abierta else { return }
        abierta = false
        reloj?.invalidate(); reloj = nil
        voz.stopSpeaking(at: .immediate)
        cola.async { [self] in
            if sesion.isRunning { sesion.stopRunning() }
            // Con la cámara ya apagada, el turno queda libre (si no se volvió a abrir).
            DispatchQueue.main.async { if !self.abierta { TurnoCamara.shared.soltar(self.sena) } }
        }
    }

    /// «Probar otra vez»: las fotos de la vuelta cortada se borran y se vuelve a encuadrar.
    func reintenta() {
        guard abierta else { return }
        vacia(); fotos = 0; enVuelo = false
        if lista { encuadra(dice: true) } else { pasa(.abriendo); prende() }
    }

    /// Alma se fue atrás, entró una llamada u otra app tomó la cámara: la vuelta no sigue a ciegas.
    func interrumpe() {
        guard abierta else { return }
        switch fase {
        case .pausa, .listo: break
        default: pausa(R.seInterrumpio, callada: true)   // puede haber una llamada: solo se escribe
        }
    }

    private func prende() {
        let p = parte
        cola.async { [weak self] in
            guard let self else { return }
            self.parteCola = p
            if !self.configurada { self.configurada = self.configura() }
            let bien = self.configurada
            if bien, !self.sesion.isRunning { self.sesion.startRunning() }
            DispatchQueue.main.async {
                guard self.abierta else { return }
                if bien { self.lista = true; self.encuadra(dice: true) } else { self.pausa(R.sinCamara) }
            }
        }
    }

    /// La cámara de enfrente; si el aparato tiene TrueDepth, las fotos llevan profundidad (el modelo sale a escala).
    private func configura() -> Bool {
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        sesion.sessionPreset = .photo
        sesion.automaticallyConfiguresApplicationAudioSession = false   // sin micrófono: la sesión de audio de Alma no se toca
        let camara = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        guard let camara, let entrada = try? AVCaptureDeviceInput(device: camara), sesion.canAddInput(entrada) else { return false }
        sesion.addInput(entrada)
        guard sesion.canAddOutput(salidaFotos) else { return false }
        sesion.addOutput(salidaFotos)
        guard sesion.canAddOutput(salidaCuadros) else { return false }
        sesion.addOutput(salidaCuadros)
        salidaFotos.maxPhotoQualityPrioritization = .quality
        if salidaFotos.isDepthDataDeliverySupported { salidaFotos.isDepthDataDeliveryEnabled = true }
        salidaCuadros.alwaysDiscardsLateVideoFrames = true
        salidaCuadros.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        salidaCuadros.setSampleBufferDelegate(self, queue: cola)
        // El teléfono va derecho: las fotos y los cuadros que mira Vision salen derechos.
        for salida in [salidaFotos, salidaCuadros] as [AVCaptureOutput] {
            if let c = salida.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        }
        return true
    }

    private func vacia() {
        guard let u = carpeta else { return }
        let f = FileManager.default
        for a in (try? f.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? [] { try? f.removeItem(at: a) }
    }

    // MARK: Las fases (hilo principal)

    private func pasa(_ f: Fase) { fase = f; entro = Date() }

    /// La vuelta se cortó: sus fotos se borran en el acto, no esperan a «Probar otra vez».
    private func pausa(_ t: String, callada: Bool = false) {
        vacia()
        fotos = 0
        pasa(.pausa(t))
        if !callada { di(t, siempre: true) }
    }

    private func encuadra(dice: Bool) {
        bienDesde = nil; incompletoDesde = nil
        pasa(.encuadre)
        calladoHasta = dice ? Date().addingTimeInterval(R.gracia) : Date()
        if dice { di(R.apoya(parte), siempre: true) }
    }

    /// Diez veces por segundo: aquí se cumplen los límites de tiempo de cada fase y el ritmo de las fotos.
    private func tic() {
        guard abierta else { return }
        let ahora = Date(), t = ahora.timeIntervalSince(entro)
        switch fase {
        case .abriendo:
            if t >= R.topeAbrir { pausa(R.sinCamara) }
        case .encuadre:
            if R.seRindeEncuadre(incompletoHace: incompletoDesde.map { ahora.timeIntervalSince($0) }, pasaron: t) { pausa(R.noTeVi(parte, aviso)) }
        case .cuenta:
            guard R.sigueCuenta(aviso) else { return encuadra(dice: false) }
            guard t >= R.antesDeContar else { return }
            if let n = R.cuentaAtras(pasaron: t - R.antesDeContar) {
                if n != cuentaDicha { cuentaDicha = n; fase = .cuenta(n); di(String(n), siempre: true) }
            } else {
                vistoEn = ahora; tramoDicho = -1
                pasa(.girando)
            }
        case .girando:
            if R.seRindeVuelta(parte, sinVerHace: ahora.timeIntervalSince(vistoEn), pasaron: t) {
                return pausa(ahora.timeIntervalSince(vistoEn) >= R.perdido(parte) ? R.tePerdi : R.seDetuvo)
            }
            let tramo = R.tramo(parte, fotos: fotos)
            if tramo != tramoDicho { tramoDicho = tramo; di(R.tramos(parte)[tramo].texto, siempre: true) }
            if R.tocaFoto(parte, fotos: fotos, enVuelo: enVuelo, pasaron: t) { toma() }
        case .listo:
            if t >= R.despedida {
                let sigue = alTerminar
                cerrar()
                sigue?()
            }
        case .pausa:
            if t >= R.topePausa {
                let sigue = alRendirse
                cerrar()
                sigue?()
            }
        }
    }

    /// Lo que Vision vio en un cuadro: qué decir y, si ya se ve completo un rato, la cuenta atrás.
    private func llega(_ v: EscaneoSoloVisto) {
        guard abierta else { return }
        let a = R.aviso(parte, v), ahora = Date()
        if a != aviso { aviso = a }
        if R.sigueCuenta(a) { vistoEn = ahora }
        guard fase == .encuadre else { return }
        if a == .completo {
            incompletoDesde = nil
            if bienDesde == nil { bienDesde = ahora }
            if R.empiezaCuenta(bienHace: ahora.timeIntervalSince(bienDesde ?? ahora)) {
                cuentaDicha = 0
                pasa(.cuenta(R.cuenta))
                di(R.texto(.completo, parte), siempre: true)
            }
        } else {
            bienDesde = nil
            if a == .sinPersona { incompletoDesde = nil } else if incompletoDesde == nil { incompletoDesde = ahora }
            if ahora >= calladoHasta { di(R.texto(a, parte)) }
        }
    }

    /// En voz alta, con la voz del teléfono. Frases cortas; la misma no se repite enseguida. Con una llamada abierta (de
    /// Alma o de teléfono) calla: lo que hay que hacer queda escrito en grande.
    private func di(_ t: String, siempre: Bool = false) {
        let ahora = Date()
        guard siempre || R.debeDecir(t, ultimo: ultimoDicho, hace: ahora.timeIntervalSince(dichoEn)) else { return }
        ultimoDicho = t; dichoEn = ahora
        guard !VozNativa.enLlamadaAhora else { return }
        if voz.isSpeaking { voz.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: t)
        u.voice = VozIphone.elegida ?? AVSpeechSynthesisVoice(language: "es-MX")
        voz.speak(u)
    }

    // MARK: Las fotos

    private func toma() {
        enVuelo = true
        cola.async { [weak self] in
            guard let self else { return }
            guard self.sesion.isRunning, let c = self.salidaFotos.connection(with: .video), c.isActive, c.isEnabled else {
                DispatchQueue.main.async { self.enVuelo = false }
                return
            }
            let heic = self.salidaFotos.availablePhotoCodecTypes.contains(.hevc)
            let ajustes = heic ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
            ajustes.flashMode = .off
            ajustes.photoQualityPrioritization = .balanced
            if self.salidaFotos.isDepthDataDeliveryEnabled {
                ajustes.isDepthDataDeliveryEnabled = true
                ajustes.embedsDepthDataInPhoto = true
            }
            self.salidaFotos.capturePhoto(with: ajustes, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let datos = error == nil ? photo.fileDataRepresentation() : nil
        let heic = output.availablePhotoCodecTypes.contains(.hevc)
        DispatchQueue.main.async { [weak self] in self?.llegoFoto(datos, heic: heic) }
    }

    /// La foto se guarda cifrada en su carpeta, fuera del hilo principal, y solo entonces cuenta.
    private func llegoFoto(_ datos: Data?, heic: Bool) {
        guard abierta, fase == .girando, let datos, let u = carpeta else { enVuelo = false; return }
        let n = fotos + 1, destino = u.appendingPathComponent(R.foto(n, heic: heic))
        cola.async { [weak self] in
            let cifrado: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
            let bien = FileManager.default.createFile(atPath: destino.path, contents: datos, attributes: cifrado)
            DispatchQueue.main.async {
                guard let self else { return }
                self.enVuelo = false
                // Si la vuelta se cortó mientras se guardaba, esa foto tampoco se queda.
                guard bien, self.abierta, self.fase == .girando else { try? FileManager.default.removeItem(at: destino); return }
                self.fotos = n
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                if R.completa(self.parte, fotos: n) {
                    self.pasa(.listo)
                    self.di(R.fin(self.parte), siempre: true)
                }
            }
        }
    }

    // MARK: Lo que se ve (cola de la cámara)

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let ahora = CACurrentMediaTime()
        guard ahora - ultimaMirada >= 0.2, let cuadro = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        ultimaMirada = ahora
        let v = Self.mira(cuadro, parteCola)
        DispatchQueue.main.async { [weak self] in self?.llega(v) }
    }

    /// Vision, en el teléfono: del cuerpo, dónde quedan la cabeza y los tobillos; de la cara, su recuadro. Nada se guarda.
    private static func mira(_ cuadro: CVPixelBuffer, _ p: EscaneoParte) -> EscaneoSoloVisto {
        var v = EscaneoSoloVisto(luz: luz(cuadro), arriba: nil, abajo: nil, centro: nil)
        let h = VNImageRequestHandler(cvPixelBuffer: cuadro, orientation: .up, options: [:])
        if p == .cuerpo {
            let pedido = VNDetectHumanBodyPoseRequest()
            guard (try? h.perform([pedido])) != nil, let o = pedido.results?.first, let puntos = try? o.recognizedPoints(.all) else { return v }
            let claros = puntos.filter { $0.value.confidence > 0.3 }
            guard claros.count >= 3 else { return v }
            let cabeza: [VNHumanBodyPoseObservation.JointName] = [.nose, .leftEye, .rightEye, .leftEar, .rightEar]
            let tobillos: [VNHumanBodyPoseObservation.JointName] = [.leftAnkle, .rightAnkle]
            let nariz = cabeza.compactMap { claros[$0].map { Double($0.location.y) } }.max()
            let tobillo = tobillos.compactMap { claros[$0].map { Double($0.location.y) } }.min()
            v.centro = claros.values.reduce(0.0) { $0 + Double($1.location.x) } / Double(claros.count)
            v.arriba = nariz.map { R.coronilla(nariz: $0, tobillo: tobillo) }
            v.abajo = tobillo
        } else {
            let pedido = VNDetectFaceRectanglesRequest()
            guard (try? h.perform([pedido])) != nil, let o = pedido.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) else { return v }
            let caja = o.boundingBox
            v.arriba = Double(caja.maxY); v.abajo = Double(caja.minY); v.centro = Double(caja.midX)
        }
        return v
    }

    /// Qué tan claro está el cuadro (0 a 1): un punto de cada 16, del plano de brillo.
    private static func luz(_ cuadro: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(cuadro, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(cuadro, .readOnly) }
        guard CVPixelBufferGetPlaneCount(cuadro) > 0, let base = CVPixelBufferGetBaseAddressOfPlane(cuadro, 0) else { return 1 }
        let ancho = CVPixelBufferGetWidthOfPlane(cuadro, 0), alto = CVPixelBufferGetHeightOfPlane(cuadro, 0), fila = CVPixelBufferGetBytesPerRowOfPlane(cuadro, 0)
        guard ancho > 0, alto > 0 else { return 1 }
        let brillo = base.assumingMemoryBound(to: UInt8.self)
        var suma = 0, n = 0
        for y in stride(from: 0, to: alto, by: 16) {
            for x in stride(from: 0, to: ancho, by: 16) { suma += Int(brillo[y * fila + x]); n += 1 }
        }
        return n > 0 ? Double(suma) / Double(n) / 255 : 1
    }
}

/// «Lo hago solo»: la cámara de enfrente a pantalla completa y en espejo, la silueta guía, lo que hay que hacer en letra
/// grande (se lee a 2 metros) y en voz alta, la cuenta atrás, el anillo de avance y siempre «Cancelar». La pantalla del
/// escaneo (EscaneoVista) la pone debajo de su tapa de privacidad y de su X, y es la única que conoce la carpeta.
struct EscaneoSoloVista: View {
    let parte: EscaneoParte
    /// Pide el permiso y abre la carpeta de las fotos. nil = no se pudo, y la pantalla del escaneo ya dice por qué.
    let carpeta: @MainActor () async -> URL?
    let alTerminar: () -> Void
    let alCancelar: () -> Void
    @StateObject private var c = EscaneoSoloCamara()
    @Environment(\.scenePhase) private var ventana

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            EscaneoSoloPrevia(sesion: c.sesion, lista: c.fase != .abriendo).ignoresSafeArea().accessibilityHidden(true)
            if guiaALaVista { silueta }
            VStack(spacing: 18) {
                Text(titulo).font(Tipo.sans(38, .bold)).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.6)
                    .padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.black.opacity(0.62)))
                    .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 0)
                centro
                Spacer(minLength: 0)
                botones
            }.padding(.horizontal, 22).padding(.top, 76).padding(.bottom, 26).frame(maxWidth: 620)
        }
        .foregroundStyle(Color.white)
        .task {
            guard let u = await carpeta(), !Task.isCancelled else { return }
            c.alTerminar = alTerminar
            c.alRendirse = alCancelar
            c.abrir(parte, en: u)
        }
        .onChange(of: ventana) { _, f in if f != .active { c.interrumpe() } }
        .onDisappear { c.cerrar() }
    }

    private var titulo: String {
        switch c.fase {
        case .abriendo: return "Abriendo la cámara…"
        case .encuadre: return R.texto(c.aviso, parte)
        case .cuenta: return R.texto(.completo, parte)
        case .girando: return R.tramos(parte)[R.tramo(parte, fotos: c.fotos)].texto
        case .listo: return R.fin(parte)
        case .pausa(let t): return t
        }
    }

    private var guiaALaVista: Bool {
        switch c.fase {
        case .encuadre, .cuenta: return true
        default: return false
        }
    }

    @ViewBuilder private var centro: some View {
        switch c.fase {
        case .encuadre:
            Text(R.apoya(parte)).font(Tipo.sans(22, .semibold)).multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.5)))
        case .cuenta(let n):
            Text(String(n)).font(Tipo.sans(190, .bold)).monospacedDigit().shadow(color: Color.black.opacity(0.6), radius: 14)
        case .girando:
            anillo
        default:
            EmptyView()
        }
    }

    /// El anillo de avance: grande, para leerlo desde lejos. Adentro, las fotos que faltan.
    private var anillo: some View {
        let faltan = max(0, R.total(parte) - c.fotos)
        return ZStack {
            Circle().fill(Color.black.opacity(0.45))
            Circle().stroke(Color.white.opacity(0.3), lineWidth: 26)
            Circle().trim(from: 0, to: CGFloat(R.avance(parte, fotos: c.fotos)))
                .stroke(Tinta.peach, style: StrokeStyle(lineWidth: 26, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.3), value: c.fotos)
            VStack(spacing: 0) {
                Text(String(faltan)).font(Tipo.sans(96, .bold)).monospacedDigit()
                Text(faltan == 1 ? "foto falta" : "fotos faltan").font(Tipo.sans(20, .semibold))
            }
        }
        .frame(width: 270, height: 270)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(faltan == 1 ? "Falta 1 foto" : "Faltan \(faltan) fotos")
    }

    @ViewBuilder private var botones: some View {
        if case .pausa = c.fase { grande("Probar otra vez", lleno: true) { c.reintenta() } }
        if c.fase != .listo { grande("Cancelar", lleno: false) { c.cerrar(); alCancelar() } }
    }

    private func grande(_ t: String, lleno: Bool, _ accion: @escaping () -> Void) -> some View {
        Text(t).font(Tipo.sans(20, .bold)).frame(maxWidth: .infinity).frame(height: 64)
            .background(Capsule().fill(lleno ? Color.white : Color.black.opacity(0.6)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(lleno ? 0 : 0.7), lineWidth: 1.5))
            .foregroundStyle(lleno ? Tinta.tinta : Color.white)
            .boton(accion)
    }

    /// La silueta guía: dónde tiene que caber la persona. Se pone verde cuando ya se ve completa.
    private var silueta: some View {
        GeometryReader { g in
            let alto = g.size.height * (parte == .cuerpo ? 0.8 : 0.42), ancho = alto * (parte == .cuerpo ? 0.34 : 0.76)
            EscaneoSoloSilueta(parte: parte)
                .stroke(c.aviso == .completo ? Color(hex: 0x8BE0A0) : Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [16, 12]))
                .frame(width: ancho, height: alto)
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// El contorno de la guía: cabeza y cuerpo, o un óvalo para la cara.
private struct EscaneoSoloSilueta: Shape {
    let parte: EscaneoParte
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard parte == .cuerpo else { p.addEllipse(in: r); return p }
        let cabeza = r.height * 0.14, radio = r.width * 0.35
        p.addEllipse(in: CGRect(x: r.midX - cabeza * 0.42, y: r.minY, width: cabeza * 0.84, height: cabeza))
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + cabeza * 1.1, width: r.width, height: r.height - cabeza * 1.1), cornerSize: CGSize(width: radio, height: radio))
        return p
    }
}

/// Lo que ve la cámara de enfrente, en espejo (como un espejo de verdad) y llenando la pantalla.
private struct EscaneoSoloPrevia: UIViewRepresentable {
    let sesion: AVCaptureSession
    let lista: Bool

    final class Lienzo: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var capa: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
        func derecha() {
            if let c = capa?.connection, c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            derecha()
        }
    }

    func makeUIView(context: Context) -> Lienzo {
        let v = Lienzo()
        v.backgroundColor = .black
        v.capa?.videoGravity = .resizeAspectFill
        v.capa?.session = sesion
        return v
    }
    func updateUIView(_ v: Lienzo, context: Context) { v.derecha() }
    static func dismantleUIView(_ v: Lienzo, coordinator: ()) { v.capa?.session = nil }
}
