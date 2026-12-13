import AVFoundation
import Speech
import UIKit

/// Prueba guiada (Hub #1063, Juan 26-nov-2026): la pantalla de la prueba (hub.spacioam.com · js/sa-prueba.js) le pide a la
/// app que la voz LOCAL de Alma diga cada paso y que escuche «funcionó», «no» o «algo raro». Nada de ElevenLabs: lo que se
/// dice es el texto que manda el Hub (el guion es un dato) y lo dice la voz local (la voz gratis o Kokoro); solo si no está
/// lista, la del iPhone, y queda anotado. Lo que se oye se reconoce en el teléfono y vuelve como texto: el Hub lo entiende
/// (pruebaOido_), así hay una sola regla para la pantalla y el Modo calle.
///   { accion: "prueba", que: "hola", eventos? }             → AlmaPruebaGuiada.evento({ tipo: "hola", version })
///   { accion: "prueba", que: "decir", texto, id, voz? }     → … ({ tipo: "dicho", id }) al terminar de decirlo
///     y antes, si la página los pidió en «hola» (eventos: ["empieza", "va"]; Hub Decisión 019, la roca y el texto con la
///     voz que suena): ({ tipo: "empieza", id, duracion? }) cuando el audio EMPIEZA a sonar y ({ tipo: "va", id, i }) con
///     la palabra que suena (la voz del iPhone)
///     voz: alma (si no viene) · claudio · maricarmen: las conversaciones de ejemplo del banco de prueba (Hub #1213)
///   { accion: "prueba", que: "escuchar", id, segundos, parciales? } → … ({ tipo: "oido", id, texto }) ("" si no oyó nada)
///     con parciales: true, también ({ tipo: "oyendo", id, texto }) con cada cambio mientras habla (la esfera de encargo del
///     Hub, js/sa-esfera.js; PruebaGuiadaReglas.oyendo)
///   { accion: "prueba", que: "soltar", id }                 → cierra ese escuchar YA con lo que oyó (Juan levantó el dedo)
///   { accion: "prueba", que: "callar" }
/// Escuchar no le quita el sonido a las otras apps (la sesión se mezcla) y, al terminar, el audio se suelta.
final class PruebaGuiada: NSObject, AVAudioPlayerDelegate {
    static let shared = PruebaGuiada()
    var alEvento: (([String: Any]) -> Void)?

    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private let motor = AVAudioEngine()
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var reloj: Timer?
    private var reproductor: AVAudioPlayer?
    private let sintetizador = AVSpeechSynthesizer()
    private var idDicho: String?
    private var pedidos: Set<String> = []   // los eventos que la página entiende (PruebaGuiadaReglas.eventosPedidos)
    private var idOido: String?
    private var oido = ""
    private var desde = Date(), ultimoCambio = Date(), tope: TimeInterval = 8
    private var parciales = false   // el escuchar pidió los pedazos mientras habla («oyendo»)

    func manejar(_ d: [String: Any]) {
        switch d["que"] as? String ?? "" {
        case "hola":
            pedidos = PruebaGuiadaReglas.eventosPedidos(d["eventos"])
            alEvento?(["tipo": "hola", "version": 2])
        case "decir": decir(d["texto"] as? String ?? "", id: d["id"] as? String ?? "", voz: PruebaGuiadaReglas.voz(d["voz"]))
        case "escuchar":
            parciales = (d["parciales"] as? Bool) ?? false
            escuchar(id: d["id"] as? String ?? "", segundos: (d["segundos"] as? NSNumber)?.doubleValue ?? 8)
        case "soltar": if PruebaGuiadaReglas.soltar(id: d["id"] as? String ?? "", abierto: idOido) { cerrar(oido) }
        case "callar": callar()
        default: break
        }
    }

    // MARK: - Decir (la voz local de Alma)

    private func decir(_ texto: String, id: String, voz: String = "alma") {
        callar()
        let t = PruebaGuiadaReglas.paraDecir(texto)
        guard !t.isEmpty else { avisar(["tipo": "dicho", "id": id]); return }
        idDicho = id
        VozNativa.sesionEscucha()   // se mezcla: las otras apps siguen sonando
        VocesLocales.shared.decirEntera(t, VozKokoroReglas.Personaje(rawValue: voz) ?? .alma, espera: PruebaGuiadaReglas.espera(t)) { [weak self] wav in
            DispatchQueue.main.async {
                guard let self, self.idDicho == id else { return }
                if let wav, let p = try? AVAudioPlayer(data: wav) {
                    self.reproductor = p; p.delegate = self; p.volume = 1; p.isMeteringEnabled = true
                    if p.play() { if voz == "alma" { self.seguirNivel(p) }; self.empezo(id, duracion: p.duration); return }
                }
                // La voz local no estaba lista: la del iPhone, de mujer y anotada (nunca la frase).
                VocesLocales.shared.anotarIphone("prueba guiada: la voz local no estaba lista", modo: "prueba")
                let u = AVSpeechUtterance(string: t); u.voice = VozIphone.elegida
                self.sintetizador.delegate = self
                self.sintetizador.speak(u)
            }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { termino() }

    /// El audio empezó a sonar: la página enciende ahí la roca y el texto, nunca antes (Hub Decisión 019).
    private func empezo(_ id: String, duracion: Double?) {
        if let e = PruebaGuiadaReglas.empieza(id: id, duracion: duracion, pedidos: pedidos) { avisar(e) }
    }

    private func termino() {
        soltarNivel()
        reproductor = nil
        guard let id = idDicho else { return }
        idDicho = nil
        avisar(["tipo": "dicho", "id": id])
    }

    // MARK: - Escuchar («funcionó», «no», «algo raro» y lo que pasó)

    private func escuchar(id: String, segundos: Double, otraVez: Bool = false) {
        detener()
        idOido = id; oido = ""; tope = PruebaGuiadaReglas.tope(segundos)
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                DispatchQueue.main.async {
                    guard self.idOido == id else { return }
                    guard st == .authorized, mic, self.reconocedor?.isAvailable == true else {
                        self.avisar(["tipo": "oido", "id": id, "texto": "", "error": "Activa el micrófono y el reconocimiento de voz para Alma en Ajustes."])
                        self.idOido = nil; return
                    }
                    self.abrirMicrofono(id: id, otraVez: otraVez)
                }
            }
        }
    }

    private func abrirMicrofono(id: String, otraVez: Bool) {
        VozNativa.sesionEscucha()
        let p = SFSpeechAudioBufferRecognitionRequest(); p.shouldReportPartialResults = true
        if reconocedor?.supportsOnDeviceRecognition == true { p.requiresOnDeviceRecognition = true }
        pedido = p
        let entrada = motor.inputNode, formato = entrada.outputFormat(forBus: 0)
        guard formato.sampleRate > 0 else { cerrar(""); return }
        guard TapSeguro.instalar(en: entrada, buffer: 1024, formato: formato, bloque: { [weak p] b, _ in p?.append(b) }) else {
            // iOS cambiando la ruta del audio: un intento más en un momento, sin cerrar la app.
            if otraVez { cerrar("") } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in
                    guard let self, self.idOido == id else { return }
                    self.escuchar(id: id, segundos: self.tope, otraVez: true)
                }
            }
            return
        }
        motor.prepare()
        do { try motor.start() } catch { cerrar(""); return }
        tarea = reconocedor?.recognitionTask(with: p) { [weak self] r, _ in
            guard let self, let r else { return }
            DispatchQueue.main.async {
                let t = r.bestTranscription.formattedString
                if t != self.oido {
                    if let e = PruebaGuiadaReglas.oyendo(id: self.idOido ?? "", texto: t, antes: self.oido, pedido: self.parciales) { self.avisar(e) }
                    self.oido = t; self.ultimoCambio = Date()
                }
            }
        }
        desde = Date(); ultimoCambio = Date()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.revisar() }
    }

    /// Cada cuarto de segundo: ¿ya terminó de hablar? ¿lleva mucho sin decir nada?
    private func revisar() {
        let ahora = Date()
        switch PruebaGuiadaReglas.cierre(oido: oido, desdeInicio: ahora.timeIntervalSince(desde), desdeCambio: ahora.timeIntervalSince(ultimoCambio), tope: tope) {
        case .sigue: return
        case .listo: cerrar(oido)
        case .nada: cerrar("")
        }
    }

    private func cerrar(_ t: String) {
        detener()
        guard let id = idOido else { return }
        idOido = nil
        avisar(["tipo": "oido", "id": id, "texto": t.trimmingCharacters(in: .whitespacesAndNewlines)])
        VozNativa.soltarAudio()
    }

    private func detener() {
        reloj?.invalidate(); reloj = nil
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        pedido?.endAudio(); tarea?.cancel(); pedido = nil; tarea = nil
    }

    // MARK: - Callar (salir de la prueba o tocar un botón mientras habla)

    private func callar() {
        soltarNivel()
        reproductor?.stop(); reproductor = nil
        if sintetizador.isSpeaking { sintetizador.stopSpeaking(at: .immediate) }
        if let id = idDicho { idDicho = nil; avisar(["tipo": "dicho", "id": id]) }
        if idOido != nil { cerrar("") } else { detener() }
    }

    private func avisar(_ e: [String: Any]) { DispatchQueue.main.async { self.alEvento?(e) } }

    // MARK: - La voz de Alma mueve su roca (Juan, 7-dic-2026: «si Alma está leyendo algo, debería reaccionar»)

    /// Mientras Alma dice un paso, 20 veces por segundo su nivel va a la página (AlmaVozFuera, js/sa-nav.js), el mismo canal y
    /// las mismas unidades que los avisos del Modo calle (MomentoAviso.nivelDeVoz), y un 0 al terminar. El nivel real reemplaza
    /// al de sílabas que arma la prueba (js/sa-prueba.js). Solo la voz de Alma: Claudio y Maricarmen no mueven su roca.
    var alNivel: ((Double) -> Void)?
    private var relojNivel: Timer?
    private func seguirNivel(_ p: AVAudioPlayer) {
        relojNivel?.invalidate()
        relojNivel = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self, weak p] _ in
            guard let self else { return }
            guard let p, p === self.reproductor, p.isPlaying else { self.soltarNivel(); return }
            p.updateMeters()
            self.alNivel?(MomentoAviso.nivelDeVoz(db: Double(p.averagePower(forChannel: 0))))
        }
    }
    private func soltarNivel() {
        guard let r = relojNivel else { return }
        r.invalidate(); relojNivel = nil
        alNivel?(0)
    }
}

extension PruebaGuiada: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { if let id = idDicho { empezo(id, duracion: nil) } }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) {
        if let id = idDicho, let e = PruebaGuiadaReglas.va(id: id, indice: r.location, pedidos: pedidos) { avisar(e) }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { termino() }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { termino() }
}
