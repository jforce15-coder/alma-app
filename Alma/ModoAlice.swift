import AVFoundation
import MediaPlayer
import NaturalLanguage
import Speech
import UIKit

/// Modo Alice (Hub #988; Juan, 23-nov-2026): la traducción en vivo al oído, dentro de la app. Las reglas puras (cortador,
/// filtro de eco, voz, ruta) en AliceReglas.swift; la pantalla en ModoAliceVista.swift.
///   · Oído: el micrófono del iPhone (setPreferredInput) con la sesión que no usa manos libres: los audífonos Bluetooth
///     quedan como salida en alta calidad. Si «Alma con el anillo» ya tiene el micrófono abierto, se oye por el suyo (dos
///     micrófonos a la vez dejan sordo a uno), como en la conferencia.
///   · Transcribir: el dictado del iPhone en el teléfono (gratis) en el idioma que Juan eligió; con «Detectar solo», Scribe v2
///     Realtime de ElevenLabs por WebSocket con un token de un uso que da el Hub (aliceToken; nunca la llave en la app).
///   · Cortar: AliceReglas.Cortador mientras hablan; traducir: Apple en el teléfono (iOS 18+, TraduccionApple) y, si no está
///     o no contesta en 2,5 s, el Hub (aliceTraducir: Google gratis).
///   · Decir: en orden, frase por frase. «Voz de Alma» (encendida de fábrica): ElevenLabs por el Hub (aliceVoz); apagada o si
///     falla, la voz gratis (Pocket en español, la del iPhone en los demás). Con frases esperando, más rápido (hasta 1,4×).
///   · Un modo a la vez: encenderlo apaga el Modo calle, la conferencia y el Modo Inicio, y cuelga una llamada; encender el
///     Modo calle o la conferencia lo apaga.
///   · Sigue con el teléfono bloqueado (audio de fondo). Pausa: el botón, la pantalla de solo oído o reproducir/pausar de los
///     audífonos y la pantalla de bloqueo. En pausa el micrófono sigue abierto (así iOS deja seguir con el teléfono
///     bloqueado) pero no se oye ni se manda nada.
///   · Privado: nada se guarda; lo que va al Hub (frases para traducir o decir) no se anota ahí.
final class ModoAlice: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = ModoAlice()

    enum Estado: Equatable { case apagado, escuchando, pausado }

    /// Una línea de la conversación (la lista A): lo que oyó y lo que Alma le dijo.
    struct Linea: Identifiable, Equatable {
        let id: Int
        var original: String
        var de: String
        var traducida: String?     // nil: traduciendo
        var propia = false         // ya en el idioma de Juan: en gris, no se dice
        var sinTraduccion = false  // no se pudo traducir (se ve el original)
        var t: Date
    }

    @Published private(set) var estado: Estado = .apagado
    @Published private(set) var lineas: [Linea] = []
    /// Lo que va oyendo ahora (todavía sin cortar).
    @Published private(set) var oyendo = ""
    @Published private(set) var hablando = false
    /// El nivel de la voz de Alma (0…1) para la roca.
    @Published private(set) var nivel: CGFloat = 0
    @Published private(set) var oye = "—"
    @Published private(set) var habla = "—"
    @Published private(set) var calidadLlamada = false
    /// Una línea de estado: un error o lo que conviene saber (sin internet, Detectar solo caído…).
    @Published private(set) var aviso: String?
    @Published private(set) var inicio: Date?
    @Published private(set) var dichas = 0
    /// El último idioma que se oyó (con Detectar solo, el detectado).
    @Published private(set) var oido = "en"

    @Published var destino: String {
        didSet { guard destino != oldValue else { return }; UserDefaults.standard.set(destino, forKey: AliceReglas.claveDestino); ajustarOigo(); apple.destino = destino }
    }
    @Published var oigo: String {
        didSet { guard oigo != oldValue else { return }; UserDefaults.standard.set(oigo, forKey: AliceReglas.claveOigo); oido = oigo; if estado == .escuchando, !detectar { reiniciarOido() } }
    }
    @Published var detectar: Bool {
        didSet { guard detectar != oldValue else { return }; UserDefaults.standard.set(detectar, forKey: AliceReglas.claveDetectar); scribeCaido = false; if estado == .escuchando { reiniciarOido() } }
    }
    @Published var vozAlma: Bool {
        didSet { guard vozAlma != oldValue else { return }; UserDefaults.standard.set(vozAlma, forKey: AliceReglas.claveVozAlma) }
    }

    var activo: Bool { estado != .apagado }
    let apple = TraduccionApple()
    let dispositivo = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"

    // Oír
    private var motor = AVAudioEngine()
    private var compartido = false
    private var reconocedor: SFSpeechRecognizer?
    private var pedido: SFSpeechAudioBufferRecognitionRequest?   // con `candado`: también lo usa el hilo del micrófono
    private var tarea: SFSpeechRecognitionTask?
    private let candado = NSLock()
    private var vuelta = 0
    private var actual = ""
    private var ultimoCambio = Date(), inicioTramo = Date()
    private var reloj: Timer?
    private var interrumpida = false
    private var cortador = AliceReglas.Cortador()
    private var eco = AliceReglas.FiltroEco()
    private var siguienteId = 1
    // Scribe (Detectar solo)
    private var ws: URLSessionWebSocketTask?
    private var scribeVivo = false            // con `candado`
    private var scribeCaido = false
    private var conversor: AVAudioConverter?  // solo en el hilo del micrófono
    private var pcm = Data()                  // solo en el hilo del micrófono
    private let formato16 = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)
    // Decir
    private struct Item { let id: Int; var texto: String?; var idioma: String; var audio: Data?; var saltar = false; var pidiendo = false }
    private var cola: [Item] = []
    private var reproductor: AVAudioPlayer?
    private var sonandoId: Int?
    private var medidor: Timer?
    private var almaPausadaHasta: Date?
    private var pidiendoAlma = 0
    private var localOcupado = false
    private var ultimoDicho = ""
    private var motorPocket: MotorPocket?
    private var motoresIphone: [String: MotorIphone] = [:]
    private static let hz = 24000

    private override init() {
        let d = UserDefaults.standard
        let dest = AliceReglas.destino(d.string(forKey: AliceReglas.claveDestino))
        destino = dest
        oigo = AliceReglas.oigo(d.string(forKey: AliceReglas.claveOigo), destino: dest)
        detectar = AliceReglas.detectar(d.object(forKey: AliceReglas.claveDetectar) as? Bool)
        vozAlma = AliceReglas.vozAlma(d.object(forKey: AliceReglas.claveVozAlma) as? Bool)
        super.init()
        oido = oigo
        apple.destino = dest
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.activo else { return }
            if !self.compartido { self.ponerMicrofono() }
            self.mirarRuta()
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, self.activo, let t = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            if t == AVAudioSession.InterruptionType.began.rawValue {
                self.interrumpida = true; self.cerrarOido(); self.callar()
                self.aviso = "Otra app o una llamada tomó el audio; sigo cuando lo suelte."
            } else { self.volver(tras: 0.6) }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.activo, self.interrumpida else { return }
            self.volver(tras: 0.4)
        }
        nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.cerrarOido(); self.motor = AVAudioEngine()
            if self.activo { self.volver(tras: 1) }
        }
    }

    // MARK: - Encender, pausar, apagar

    func encender() {
        guard estado == .apagado else { return }
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                DispatchQueue.main.async {
                    guard mic else { self.aviso = "Activa el micrófono para Alma en Ajustes del iPhone."; return }
                    if st != .authorized && !self.detectar { self.aviso = "Activa el reconocimiento de voz para Alma en Ajustes del iPhone (o enciende «Detectar solo»)."; return }
                    self.arrancar()
                }
            }
        }
    }

    private func arrancar(otraVez: Bool = false) {
        // Un modo a la vez: el Modo calle, la conferencia y el Modo Inicio se apagan; una llamada con Alma se cuelga.
        if ModoCalle.shared.encendido { ModoCalle.shared.poner(false, por: .conferencia) }
        if Conferencia.shared.activa { Conferencia.shared.poner(false) }
        EscuchaInicio.shared.detener()
        let v = VozNativa.shared
        if v.estado == .hablando || v.estado == .conectando { v.colgar() }
        estado = .escuchando; inicio = Date(); dichas = 0; aviso = nil; lineas = []; oyendo = ""; cola = []
        eco = AliceReglas.FiltroEco(); cortador = AliceReglas.Cortador(Date()); scribeCaido = false; interrumpida = false
        almaPausadaHasta = nil; ultimoDicho = ""; oido = oigo
        guard abrirMicrofono() else {
            estado = .apagado; inicio = nil
            // iOS pudo estar cambiando la ruta del audio (otra app lo tomó): un intento más en un momento antes de avisar.
            if !otraVez {
                DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in
                    guard let self, self.estado == .apagado else { return }
                    self.arrancar(otraVez: true)
                }
                return
            }
            aviso = "No pude abrir el micrófono. Cierra otras apps que lo usen e intenta otra vez."
            return
        }
        empezarOido()
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.revisar() }
        infoBloqueo()
        VozNativa.shared.anotar("Modo Alice encendido (" + (detectar ? "Detectar solo" : "oigo " + oigo) + " → " + destino + ", voz " + (vozAlma ? "de Alma" : "gratis") + ")")
    }

    func pausar() {
        guard estado == .escuchando else { return }
        estado = .pausado
        cerrarOido(soloReconocimiento: true); callar(); cola = []
        infoBloqueo()
    }

    func seguir() {
        guard estado == .pausado else { return }
        estado = .escuchando; aviso = nil
        if !compartido && !motor.isRunning { _ = abrirMicrofono() }
        empezarOido(); infoBloqueo()
    }

    func alternarPausa() { if estado == .escuchando { pausar() } else if estado == .pausado { seguir() } }

    func apagar() {
        guard activo else { return }
        estado = .apagado; inicio = nil; oyendo = ""
        reloj?.invalidate(); reloj = nil
        cerrarOido(); callar(); cola = []
        motorPocket?.cancelar(); motorPocket = nil; motoresIphone = [:]
        apple.cerrar()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        VozNativa.shared.anotar("Modo Alice apagado")
        // Se suelta el audio (si nadie más lo usa) y las otras apps siguen con lo suyo.
        if VozNativa.shared.anilloListo { VozNativa.shared.listaTrasConferencia() } else { VozNativa.soltarAudio() }
    }

    // MARK: - El micrófono

    private func abrirMicrofono() -> Bool {
        let v = VozNativa.shared
        if v.microfonoListo, v.formatoOyente != nil {
            // «Alma con el anillo» ya tiene el micrófono abierto: se oye por el suyo.
            compartido = true
            v.ponerOyente("alice") { [weak self] b in self?.oir(b) }
            mirarRuta()
            return true
        }
        compartido = false
        do {
            try SesionAudio.poner(.alice, opciones: AudioCalle.ios(AliceReglas.opciones))
            try SesionAudio.activar(.alice)
        } catch {
            VozNativa.shared.anotar("Modo Alice: no pude abrir el audio (\((error as NSError).code))"); return false
        }
        ponerMicrofono()
        if motor.isRunning { motor.stop() }
        let entrada = motor.inputNode, f = entrada.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { return false }
        guard TapSeguro.instalar(en: entrada, buffer: 1024, formato: f, bloque: { [weak self] b, _ in self?.oir(b) }) else {
            VozNativa.shared.anotar("Modo Alice: " + TapSeguro.motivo); return false
        }
        motor.prepare()
        do { try motor.start() } catch {
            VozNativa.shared.anotar("Modo Alice: no pude encender el micrófono (\((error as NSError).code))"); return false
        }
        mirarRuta()
        return true
    }

    /// El micrófono del iPhone, aunque haya audífonos (sus micrófonos bajarían el sonido a calidad de llamada).
    private func ponerMicrofono() {
        let s = AVAudioSession.sharedInstance()
        guard let m = s.availableInputs?.first(where: { $0.portType.rawValue == AliceReglas.microfono }) else { return }
        if s.preferredInput?.portType.rawValue != AliceReglas.microfono { try? s.setPreferredInput(m) }
    }

    private func soltarMicrofono() {
        if compartido { VozNativa.shared.quitarOyente("alice"); compartido = false }
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setPreferredInput(nil)
    }

    /// Lo que se ve abajo: «Oye: iPhone → Habla: AirPods».
    func mirarRuta() {
        let r = AVAudioSession.sharedInstance().currentRoute
        let e = r.inputs.first.map { AliceReglas.Puerto(tipo: $0.portType.rawValue, nombre: $0.portName) }
        let o = r.outputs.first.map { AliceReglas.Puerto(tipo: $0.portType.rawValue, nombre: $0.portName) }
        oye = AliceReglas.corto(e, dispositivo: dispositivo)
        habla = AliceReglas.corto(o, dispositivo: dispositivo)
        calidadLlamada = AliceReglas.calidadLlamada(salida: o)
    }

    /// Lo que oye el micrófono (hilo del micrófono): al dictado o a Scribe. En pausa no va a ningún lado.
    private func oir(_ b: AVAudioPCMBuffer) {
        candado.lock(); let p = pedido, s = scribeVivo; candado.unlock()
        p?.append(b)
        if s { mandarScribe(b) }
    }

    // MARK: - Transcribir

    private func empezarOido() {
        guard estado == .escuchando, !interrumpida else { return }
        inicioTramo = Date(); ultimoCambio = Date()
        if usaScribe { abrirScribe() } else { nuevoPedido() }
    }

    /// Con «Detectar solo» oye Scribe, salvo que se haya caído (entonces sigue el dictado).
    private var usaScribe: Bool { detectar && !scribeCaido }

    private func reiniciarOido() {
        cerrarOido(soloReconocimiento: true)
        empezarOido()
    }

    /// Cierra el reconocimiento (y Scribe). Sin `soloReconocimiento`, también suelta el micrófono.
    private func cerrarOido(soloReconocimiento: Bool = false) {
        vuelta += 1
        if !actual.isEmpty { alCerrar(actual, de: nil) }
        actual = ""; oyendo = ""
        tarea?.cancel(); tarea = nil
        candado.lock(); let viejo = pedido; pedido = nil; scribeVivo = false; candado.unlock()
        viejo?.endAudio()
        ws?.cancel(with: .normalClosure, reason: nil); ws = nil
        if !soloReconocimiento { soltarMicrofono() }
    }

    private func volver(tras t: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
            guard let self, self.activo, self.interrumpida else { return }
            self.interrumpida = false; self.aviso = nil
            guard self.abrirMicrofono() else { self.interrumpida = true; self.aviso = "No pude volver a abrir el micrófono; toca Seguir."; return }
            if self.estado == .escuchando { self.empezarOido() }
        }
    }

    /// Un reconocimiento nuevo del dictado del iPhone, en el idioma que Juan eligió.
    private func nuevoPedido() {
        guard estado == .escuchando else { return }
        let idioma = AliceReglas.idioma(oigo) ?? AliceReglas.idiomas[1]
        if reconocedor?.locale.identifier != idioma.local { reconocedor = SFSpeechRecognizer(locale: Locale(identifier: idioma.local)) }
        guard let rec = reconocedor, rec.isAvailable else {
            aviso = "El dictado del iPhone no está listo en " + idioma.nombre + "."
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.nuevoPedido() }
            return
        }
        tarea?.cancel(); tarea = nil
        let p = SFSpeechAudioBufferRecognitionRequest(); p.shouldReportPartialResults = true
        if rec.supportsOnDeviceRecognition { p.requiresOnDeviceRecognition = true }
        p.addsPunctuation = true
        candado.lock(); let viejo = pedido; pedido = p; candado.unlock()
        viejo?.endAudio()
        vuelta += 1; let mia = vuelta
        actual = ""; inicioTramo = Date(); ultimoCambio = Date(); cortador.reiniciar(Date())
        tarea = rec.recognitionTask(with: p) { [weak self] r, e in
            DispatchQueue.main.async {
                guard let self, self.vuelta == mia, self.estado == .escuchando else { return }
                if let r {
                    let t = r.bestTranscription.formattedString
                    if t != self.actual { self.actual = t; self.ultimoCambio = Date(); self.alParcial(t) }
                    if r.isFinal { self.alCerrar(t, de: nil); self.actual = ""; self.otroPedido(tras: 0) }
                } else if e != nil {
                    self.alCerrar(self.actual, de: nil); self.actual = ""; self.otroPedido(tras: 0.4)
                }
            }
        }
    }

    private func otroPedido(tras t: TimeInterval) {
        vuelta += 1; let mia = vuelta
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
            guard let self, self.vuelta == mia, self.estado == .escuchando, !self.detectar || self.scribeCaido else { return }
            self.nuevoPedido()
        }
    }

    /// Cada cuarto de segundo: con el dictado, una pausa de 1,2 s cierra la frase; un tramo de más de 50 s empieza otro.
    private func revisar() {
        guard estado == .escuchando, !interrumpida, !usaScribe else { return }
        let quieto = Date().timeIntervalSince(ultimoCambio)
        if !actual.isEmpty && quieto > 1.2 { alCerrar(actual, de: nil); actual = ""; nuevoPedido(); return }
        if Date().timeIntervalSince(inicioTramo) > 50 { if !actual.isEmpty { alCerrar(actual, de: nil) }; actual = ""; nuevoPedido(); return }
        if !compartido && !motor.isRunning { _ = abrirMicrofono() }
        // El cortador también corta por tiempo (~2,4 s) aunque el texto no cambie.
        if !actual.isEmpty { for f in cortador.parcial(actual, ahora: Date()) { frase(f, de: nil) } }
    }

    private func alParcial(_ t: String) {
        oyendo = t
        for f in cortador.parcial(t, ahora: Date()) { frase(f, de: nil) }
    }

    private func alCerrar(_ t: String, de: String?) {
        if let r = cortador.cerrar(t, ahora: Date()) { frase(r, de: de) }
        oyendo = ""
    }

    // MARK: - Scribe (Detectar solo)

    private func abrirScribe() {
        let mia = vuelta
        aviso = nil
        ModoCalle.shared.llamarHub([:], accion: "aliceToken", timeout: 12) { [weak self] j in
            guard let self, self.vuelta == mia, self.estado == .escuchando, self.detectar else { return }
            guard let tok = j?["token"] as? String, !tok.isEmpty, var c = URLComponents(string: "wss://api.elevenlabs.io/v1/speech-to-text/realtime") else {
                self.scribeCayo((j?["error"] as? String) ?? "el Hub no dio el permiso"); return
            }
            c.queryItems = [URLQueryItem(name: "model_id", value: "scribe_v2_realtime"), URLQueryItem(name: "token", value: tok),
                            URLQueryItem(name: "audio_format", value: "pcm_16000"), URLQueryItem(name: "commit_strategy", value: "vad"),
                            URLQueryItem(name: "vad_silence_threshold_secs", value: "0.7")]
            guard let u = c.url else { self.scribeCayo("dirección mala"); return }
            let t = URLSession.shared.webSocketTask(with: u)
            self.ws = t; t.resume()
            self.cortador.reiniciar(Date())
            self.candado.lock(); self.scribeVivo = true; self.candado.unlock()
            self.recibir(t)
        }
    }

    private func recibir(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            DispatchQueue.main.async {
                guard let self, self.ws === t else { return }
                switch r {
                case .success(let m):
                    switch m {
                    case .string(let s): self.mensajeScribe(s)
                    case .data(let d): if let s = String(data: d, encoding: .utf8) { self.mensajeScribe(s) }
                    @unknown default: break
                    }
                    self.recibir(t)
                case .failure(let e):
                    self.scribeCayo("se cortó (" + String((e as NSError).code) + ")")
                }
            }
        }
    }

    private func mensajeScribe(_ s: String) {
        guard estado == .escuchando, let d = s.data(using: .utf8), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return }
        let tipo = j["message_type"] as? String ?? ""
        let texto = (j["text"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        switch tipo {
        case "partial_transcript":
            if !texto.isEmpty { alParcial(texto) }
        case "committed_transcript", "committed_transcript_with_timestamps":
            alCerrar(texto, de: AliceReglas.codigo(j["language_code"] as? String))
        case "session_started": break
        default:
            if tipo.contains("error") || tipo.contains("exceeded") || tipo.contains("limit") {
                scribeCayo((j["error"] as? String) ?? (j["message"] as? String) ?? tipo)
            }
        }
    }

    /// Scribe no pudo: sigue el dictado del iPhone en el idioma elegido (gratis), sin cortar.
    private func scribeCayo(_ porque: String) {
        candado.lock(); scribeVivo = false; candado.unlock()
        ws?.cancel(with: .goingAway, reason: nil); ws = nil
        guard estado == .escuchando, detectar else { return }
        scribeCaido = true
        let n = AliceReglas.idioma(oigo)?.nombre ?? oigo
        aviso = "Detectar solo no pudo (" + porque + "): sigo oyendo " + n + " con el dictado del iPhone."
        VozNativa.shared.anotar("Modo Alice: Scribe no pudo (" + porque + ")")
        nuevoPedido()
    }

    /// El audio a Scribe (hilo del micrófono): 16 kHz, 16 bits, en trozos de ~100 ms.
    private func mandarScribe(_ b: AVAudioPCMBuffer) {
        guard let f16 = formato16 else { return }
        if conversor == nil || conversor?.inputFormat != b.format { conversor = AVAudioConverter(from: b.format, to: f16) }
        guard let c = conversor else { return }
        let cap = AVAudioFrameCount(Double(b.frameLength) * f16.sampleRate / b.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: f16, frameCapacity: cap) else { return }
        var dado = false
        c.convert(to: out, error: nil) { _, st in
            if dado { st.pointee = .noDataNow; return nil }
            dado = true; st.pointee = .haveData; return b
        }
        guard out.frameLength > 0, let p = out.int16ChannelData else { return }
        pcm.append(Data(bytes: p[0], count: Int(out.frameLength) * 2))
        guard pcm.count >= 3200 else { return }
        let trozo = pcm; pcm = Data()
        let m: [String: Any] = ["message_type": "input_audio_chunk", "audio_base_64": trozo.base64EncodedString(), "commit": false, "sample_rate": 16000]
        guard let d = try? JSONSerialization.data(withJSONObject: m), let s = String(data: d, encoding: .utf8) else { return }
        DispatchQueue.main.async { [weak self] in self?.ws?.send(.string(s)) { _ in } }
    }

    // MARK: - Una frase: filtrar, traducir y decir

    private func frase(_ texto: String, de detectado: String?) {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard estado == .escuchando, !t.isEmpty else { return }
        let ahora = Date()
        if eco.descartarOido(t, ahora: ahora) { return }
        // El idioma: el que eligió Juan; con Detectar solo, el que dijo Scribe o el que se lee en el texto.
        var de = oigo
        if usaScribe { de = detectado ?? ModoAlice.idiomaDe(t, minimo: 0.5) ?? oido }
        else if let d = ModoAlice.idiomaDe(t, minimo: 0.85), d == destino, AliceReglas.palabras(t).count >= 4 { de = d }   // Juan hablando en su idioma
        oido = de
        let id = siguienteId; siguienteId += 1
        let propia = AliceReglas.esPropio(detectado: de, destino: destino)
        lineas.append(Linea(id: id, original: t, de: de, traducida: propia ? t : nil, propia: propia, t: ahora))
        if lineas.count > 300 { lineas.removeFirst(lineas.count - 300) }
        if propia { return }
        let a = destino
        cola.append(Item(id: id, texto: nil, idioma: a))
        traducir(t, de: de, a: a) { [weak self] r in
            guard let self else { return }
            guard let r, !r.isEmpty else {
                self.cambiar(id) { $0.sinTraduccion = true; $0.traducida = "" }
                self.marcar(id) { $0.saltar = true }; self.avanzar(); return
            }
            if self.eco.descartarTraducido(r, ahora: Date()) {
                self.cambiar(id) { $0.traducida = r }
                self.marcar(id) { $0.saltar = true }; self.avanzar(); return
            }
            self.cambiar(id) { $0.traducida = r }
            self.marcar(id) { $0.texto = r }
            self.pedirVoz()
        }
    }

    /// El idioma del texto (NaturalLanguage, en el teléfono), solo entre los seis y con confianza ≥ `minimo`.
    static func idiomaDe(_ t: String, minimo: Double) -> String? {
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.spanish, .english, .french, .portuguese, .italian, .german]
        r.processString(t)
        guard let h = r.languageHypotheses(withMaximum: 2).max(by: { $0.value < $1.value }), h.value >= minimo else { return nil }
        return AliceReglas.codigo(h.key.rawValue)
    }

    private func cambiar(_ id: Int, _ f: (inout Linea) -> Void) {
        guard let i = lineas.lastIndex(where: { $0.id == id }) else { return }
        f(&lineas[i])
    }
    private func marcar(_ id: Int, _ f: (inout Item) -> Void) {
        guard let i = cola.firstIndex(where: { $0.id == id }) else { return }
        f(&cola[i])
    }

    /// Apple en el teléfono primero (iOS 18+); si no está, si falla o si no contesta en 2,5 s, el Hub (Google gratis).
    private func traducir(_ t: String, de: String, a: String, listo: @escaping (String?) -> Void) {
        if de == a { listo(t); return }
        var hecho = false
        let fin: (String?) -> Void = { r in
            DispatchQueue.main.async { guard !hecho else { return }; hecho = true; listo(r) }
        }
        var alHub = false
        let hub = { [weak self] in
            guard let self, !hecho, !alHub else { return }
            alHub = true
            ModoCalle.shared.llamarHub(["texto": t, "de": de, "a": a], accion: "aliceTraducir", timeout: 8) { j in
                let r = (j?["texto"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if r == nil, !Senal.shared.hayRed { self.aviso = "Sin internet: traduzco solo con lo que está en el teléfono." }
                fin(r)
            }
        }
        if apple.pedir(t, de: de, a: a, listo: { r in
            DispatchQueue.main.async { if let r, !r.isEmpty { fin(r) } else { hub() } }
        }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { hub() }
        } else { hub() }
    }

    // MARK: - Decir al oído

    private var almaPausada: Bool { almaPausadaHasta.map { Date() < $0 } ?? false }

    /// Pide la voz de las frases ya traducidas: con ElevenLabs hasta 3 a la vez; la voz gratis, una a la vez.
    private func pedirVoz() {
        guard estado == .escuchando else { return }
        for i in cola.indices where cola[i].texto != nil && cola[i].audio == nil && !cola[i].saltar && !cola[i].pidiendo {
            let it = cola[i]
            let v = AliceReglas.voz(idioma: it.idioma, vozAlma: vozAlma, sinRed: !Senal.shared.hayRed, almaPausada: almaPausada,
                                    pocketListo: VocesLocales.shared.gratisLista, almaLocalLista: false)
            if v == .alma {
                guard pidiendoAlma < 3 else { continue }
                cola[i].pidiendo = true; pidiendoAlma += 1
                vozDeAlma(it)
            } else {
                guard !localOcupado else { continue }
                cola[i].pidiendo = true; localOcupado = true
                vozGratis(it, v)
            }
        }
    }

    private func vozDeAlma(_ it: Item) {
        let previo = textoAntes(it.id)
        ModoCalle.shared.llamarHub(["texto": it.texto ?? "", "idioma": it.idioma, "previo": previo], accion: "aliceVoz", timeout: 12) { [weak self] j in
            guard let self else { return }
            self.pidiendoAlma = max(0, self.pidiendoAlma - 1)
            guard self.cola.contains(where: { $0.id == it.id }) else { self.pedirVoz(); return }
            if let b = j?["audio"] as? String, let d = Data(base64Encoded: b), !d.isEmpty {
                self.marcar(it.id) { $0.audio = d; $0.pidiendo = false }
                self.avanzar(); self.pedirVoz(); return
            }
            if (j?["pausa"] as? Bool) == true {
                self.almaPausadaHasta = Date().addingTimeInterval(AliceReglas.pausaAlma)
                self.aviso = "La voz de Alma no está disponible (" + ((j?["motivo"] as? String) ?? "ElevenLabs") + "): sigo con la voz gratis."
            }
            // Esta frase con la voz gratis, sin cortar.
            let r = AliceReglas.respaldo(de: .alma, idioma: it.idioma, pocketListo: VocesLocales.shared.gratisLista, almaLocalLista: false)
            self.marcar(it.id) { $0.pidiendo = false }
            if self.localOcupado { self.pedirVozLuego(it.id, r) } else {
                self.marcar(it.id) { $0.pidiendo = true }; self.localOcupado = true; self.vozGratis(it, r)
            }
        }
    }

    /// La frase espera a que la voz gratis termine la anterior.
    private func pedirVozLuego(_ id: Int, _ v: AliceReglas.Voz) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, let it = self.cola.first(where: { $0.id == id }), it.audio == nil, !it.pidiendo else { return }
            if self.localOcupado { self.pedirVozLuego(id, v); return }
            self.marcar(id) { $0.pidiendo = true }; self.localOcupado = true; self.vozGratis(it, v)
        }
    }

    private func vozGratis(_ it: Item, _ v: AliceReglas.Voz) {
        let m = motor(v, idioma: it.idioma)
        var datos = Data()
        m.sintetizar(it.texto ?? "", hz: ModoAlice.hz, trozo: { datos.append($0) }, fin: { [weak self] ok in
            guard let self else { return }
            self.localOcupado = false
            if ok, !datos.isEmpty {
                self.marcar(it.id) { $0.audio = VozKokoroReglas.wav(datos, hz: ModoAlice.hz); $0.pidiendo = false }
            } else if v != .iphone {
                self.marcar(it.id) { $0.pidiendo = true }; self.localOcupado = true
                self.vozGratis(it, .iphone); return
            } else {
                self.marcar(it.id) { $0.saltar = true; $0.pidiendo = false }
            }
            self.avanzar(); self.pedirVoz()
        })
    }

    /// El motor de la voz gratis. `.almaLocal` (la voz oficial local de Alma, cuando exista) se enchufa aquí.
    private func motor(_ v: AliceReglas.Voz, idioma: String) -> MotorVoz {
        if v == .pocket {
            if motorPocket == nil { motorPocket = VocesLocales.shared.motorGratis(.maricarmen, respaldo: nil) }
            if let p = motorPocket { return p }
        }
        if let m = motoresIphone[idioma] { return m }
        var a = ClaudioLocalReglas.Ajustes(); a.velocidad = 0.52
        let m = MotorIphone(voz: ModoAlice.vozIphone(idioma), ajustes: a)
        motoresIphone[idioma] = m
        return m
    }

    /// La mejor voz de mujer del iPhone en ese idioma (premium, luego mejorada, luego la normal).
    static func vozIphone(_ idioma: String) -> AVSpeechSynthesisVoice? {
        let local = AliceReglas.idioma(idioma)?.local ?? "es-MX"
        let todas = AVSpeechSynthesisVoice.speechVoices()
        let mismas = todas.filter { $0.language == local }
        let delIdioma = mismas.isEmpty ? todas.filter { $0.language.hasPrefix(idioma + "-") } : mismas
        let orden = delIdioma.sorted { a, b in
            let qa = a.quality.rawValue + (a.gender == .female ? 10 : 0), qb = b.quality.rawValue + (b.gender == .female ? 10 : 0)
            return qa > qb
        }
        return orden.first ?? AVSpeechSynthesisVoice(language: local)
    }

    private func textoAntes(_ id: Int) -> String {
        if let i = cola.firstIndex(where: { $0.id == id }), i > 0, let t = cola[i - 1].texto { return t }
        return ultimoDicho
    }

    /// En orden: la primera de la cola suena cuando su audio está listo; las que no se dicen se saltan.
    private func avanzar() {
        while let f = cola.first, f.saltar, f.id != sonandoId { cola.removeFirst() }
        guard estado == .escuchando, sonandoId == nil, let f = cola.first, let d = f.audio else { return }
        guard let p = try? AVAudioPlayer(data: d) else { cola.removeFirst(); avanzar(); return }
        p.delegate = self; p.enableRate = true; p.isMeteringEnabled = true
        let esperando = cola.dropFirst().filter { !$0.saltar }.count
        p.rate = AliceReglas.ritmo(enCola: esperando)
        p.prepareToPlay()
        guard p.play() else { cola.removeFirst(); avanzar(); return }
        reproductor = p; sonandoId = f.id; hablando = true
        if let t = f.texto { eco.dijo(t, ahora: Date()); ultimoDicho = t }
        dichas += 1
        medidor?.invalidate()
        medidor = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            guard let self, let p = self.reproductor else { return }
            p.updateMeters()
            let db = p.averagePower(forChannel: 0)
            self.nivel = CGFloat(max(0, min(1, (db + 45) / 45)))
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.termino(player) }
    }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async { self.termino(player) }
    }

    private func termino(_ p: AVAudioPlayer) {
        guard p === reproductor else { return }
        // Lo que acaba de decir cuenta para el eco desde que termina (el micrófono lo pudo oír hasta el final).
        if let t = cola.first(where: { $0.id == sonandoId })?.texto { eco.dijo(t, ahora: Date()) }
        if let id = sonandoId, let i = cola.firstIndex(where: { $0.id == id }) { cola.remove(at: i) }
        reproductor = nil; sonandoId = nil; hablando = false; nivel = 0
        medidor?.invalidate(); medidor = nil
        avanzar(); pedirVoz()
    }

    /// Calla lo que está sonando (pausa, interrupción, apagar).
    private func callar() {
        reproductor?.stop(); reproductor = nil; sonandoId = nil; hablando = false; nivel = 0
        medidor?.invalidate(); medidor = nil
        motorPocket?.cancelar(); motoresIphone.values.forEach { $0.cancelar() }
        localOcupado = false; pidiendoAlma = 0
    }

    // MARK: - La pantalla de bloqueo

    private func infoBloqueo() {
        let n = detectar ? "Detecto el idioma" : "Oigo " + (AliceReglas.idioma(oigo)?.nombre ?? oigo)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = PortadaAlma.con([
            MPMediaItemPropertyTitle: "Modo Alice",
            MPMediaItemPropertyArtist: estado == .pausado ? "En pausa · toca reproducir para seguir" : "Te estoy traduciendo · " + n,
            MPNowPlayingInfoPropertyPlaybackRate: estado == .escuchando ? 1.0 : 0.0
        ])
    }

    // MARK: - Idiomas

    /// «Oigo» nunca es el mismo que «Te lo digo en».
    private func ajustarOigo() {
        let o = AliceReglas.oigo(oigo, destino: destino)
        if o != oigo { oigo = o }
    }

    var resumen: [String: Any] { ["tipo": "alice", "activo": activo, "pausado": estado == .pausado] }
}

/// La traducción de Apple en el teléfono (iOS 18+, framework Translation). Cada par de idiomas tiene su sesión, que abre
/// una vista invisible (TraductorAppleVista: en la pantalla del Modo Alice o, en línea, en ContentView con TraductoresAlice)
/// y atiende aquí sus pedidos en orden. Un par que todavía no tiene sesión la pide (`pares`) y esa frase va al Hub mientras tanto.
final class TraduccionApple: ObservableObject {
    struct Pedido { let texto: String; let listo: (String?) -> Void }
    /// Los pares «de|a» que la pantalla debe abrir.
    @Published private(set) var pares: [String] = []
    var destino = "es"
    private var colas: [String: AsyncStream<Pedido>.Continuation] = [:]
    /// De quién es la cola de cada par: al pasar de la vista de ContentView a la de la pantalla (o al revés), la que se va
    /// no borra la cola de la que llega.
    private var duenos: [String: UUID] = [:]
    private let candado = NSLock()

    static var disponible: Bool { if #available(iOS 18.0, *) { return true } else { return false } }

    /// false: no hay sesión para este par (la frase va al Hub).
    func pedir(_ t: String, de: String, a: String, listo: @escaping (String?) -> Void) -> Bool {
        guard TraduccionApple.disponible else { return false }
        let k = de + "|" + a
        candado.lock(); let c = colas[k]; candado.unlock()
        if let c { c.yield(Pedido(texto: t, listo: listo)); return true }
        DispatchQueue.main.async { if !self.pares.contains(k) { self.pares.append(k) } }
        return false
    }

    /// La vista abre el flujo de su par cuando su sesión está lista.
    func flujo(_ k: String) -> AsyncStream<Pedido> {
        let mio = UUID()
        return AsyncStream { c in
            self.candado.lock(); self.colas[k] = c; self.duenos[k] = mio; self.candado.unlock()
            c.onTermination = { [weak self] _ in
                guard let self else { return }
                self.candado.lock()
                if self.duenos[k] == mio { self.colas[k] = nil; self.duenos[k] = nil }
                self.candado.unlock()
            }
        }
    }

    /// Al apagar: se cierran las sesiones.
    func cerrar() {
        candado.lock(); let cs = Array(colas.values); colas = [:]; duenos = [:]; candado.unlock()
        cs.forEach { $0.finish() }
        pares = []
    }
}
