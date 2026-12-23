import AVFoundation
import Speech

/// Claudio local (Hub #629; Juan, 16-nov-2026: «configurar la voz de Claudio para que sea local, imitando la voz, patrones y
/// system prompt de ElevenLabs, para no consumir créditos en sesiones extensas de trabajo»).
/// La conversación con Claudio sin ElevenLabs:
///   · oído: el dictado del iPhone, en el teléfono cuando se puede (lo mismo que el modo conferencia);
///   · cabeza: el Hub (acción claudioLocal), con el mismo prompt, la misma ficha y las mismas herramientas de Claudio;
///   · voz: la misma de Claudio en ElevenLabs (Hub #636): el Hub manda cada frase ya dicha con su voz y aquí solo suena.
///     Si no llega (ElevenLabs falló), una voz de hombre del iPhone afinada como la de Claudio (voz_local del Hub).
/// VozNativa no cambia su manera de llevar la llamada: esta clase habla el mismo idioma que el socket de ElevenLabs
/// (recibe user_audio_chunk y devuelve conversation_initiation_metadata, audio, user_transcript, agent_response,
/// agent_tool_request/response y client_tool_call de volver_con_alma). Así el halo naranja, el Panel de Claudio, la vuelta
/// con Alma, el sueño del Modo calle y la conferencia siguen igual.
/// Turnos: Juan habla → pausa → el Hub contesta → Claudio habla → vuelve a escuchar. Mientras Claudio piensa o habla, lo del
/// micrófono no cuenta (así no se oye a sí mismo); para cortarlo, se espera a que termine su frase (son cortas).
/// Si el dictado no tiene permiso o no está disponible, no se crea (init devuelve nil) y la llamada sigue con ElevenLabs.
/// La voz de respaldo de Alma (Hub #657, RespaldoReglas.swift) usa esta misma clase con el modo .respaldo: la misma oreja y
/// la misma forma de hablar con VozNativa, pero contesta el Hub por la acción calle (el Chat con Alma) y habla la voz de
/// mujer del iPhone (VozIphone). Sin internet, lo que Juan pide se guarda (Senal) y se manda al volver la señal.
/// La voz local (Juan, 17-nov-2026; VozKokoro.swift): Claudio local y Maricarmen hablan con Kokoro, en el teléfono, si lo
/// tienen elegido en Ajustes → Voz y modos → Voces locales y ya se bajó; si no, falla o tarda, con la voz del iPhone.
final class ClaudioLocal: NSObject {
    enum Modo { case claudio, respaldo, maricarmen }   // maricarmen: el alter ego de Alma (Hub #666, MaricarmenReglas.swift)
    let modo: Modo
    /// Los eventos para VozNativa, siempre en el hilo principal.
    var alEvento: (([String: Any]) -> Void)?
    var paso: ((String) -> Void)?
    /// Sube los pasos al Hub al momento (VozNativa.mandarPasosYa) tras cada turno de Claudio (Hub #1543).
    var pasosYa: (() -> Void)?
    /// Lo que Juan dijo mientras la app cambiaba a Claudio (AgenteVoz.dichoAlCambiar): su primer turno, tras el saludo.
    var turnoPendiente: String?
    private var turnosClaudio = 0

    private let conv: String, saludo: String
    private let saludoAudio: Data?
    private let ajustes: ClaudioLocalReglas.Ajustes
    private let reconocedor: SFSpeechRecognizer
    private let voz: AVSpeechSynthesisVoice?
    /// La voz que habla: Kokoro del personaje (si está listo) y, de respaldo, la del iPhone.
    private let habla: HablaPorFrases
    private let vozLocal: String
    private let formatoOido = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    /// A cuántos hz sale su voz (Hub #687): 24 kHz con la voz del iPhone; 16 kHz solo con la de ElevenLabs del Hub.
    private let hz: Int

    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var vuelta = 0
    private var texto = "", ultimoCambio = Date(), empezo = Date(), desdePedido = Date()
    /// La última vez que el micrófono oyó voz en esta frase, el ruido de fondo y si ya se cerró (esperando el texto final).
    private var ultimaVoz: Date?, piso: Float = 0.01, cerrando = false
    /// La frase que quedó colgando cuando el dictado la cerró solo (guardia 24-nov-2026): sigue en el dictado nuevo.
    private var previo = "", seguidas = 0
    private var historial: [ClaudioLocalReglas.Turno] = []
    private var notas: [String] = []
    private var ocupadoHasta = Date.distantFuture   // piensa o habla: el micrófono no cuenta (hasta que termine el saludo)
    private var pensando = false
    private var trabajando = false   // la secretaria va en camino: el tecleo puede sonar (VozFluidaReglas.tocaTecleo)
    private var reloj: Timer?
    /// Voz local fluida (Juan, 24-nov-2026; VozFluidaReglas.swift): el tecleo suave y la frase de espera con su misma voz, la
    /// respuesta rápida del Hub primero, el tiempo de cada tramo y Duplex A (interrumpir y pensar antes; el «ajá» ya no existe:
    /// Juan, 4-dic-2026, «empieza la voz mientras yo estoy a media instrucción»).
    private var relojEspera: Timer?, esperaDesde = Date(), esperasDichas = 0, esperaUltimaEn: Date?, ultimaEspera: String?, ultimoPuente = ""
    /// Las últimas frases de espera de la llamada: ninguna se repite (VozFluidaReglas.elegirEspera).
    private var recientesEspera: [String] = []
    /// El tecleo mientras piensa (vuelve: Juan, 24-nov-2026, «el tap tap sí me gustaba»): suave, calla mientras suena una
    /// frase de espera (`almaHablaHasta`) y para al contestar. Y lo que se ve en pantalla («Pensando…», «Sigo en eso…»).
    private var relojTecleo: Timer?, teclas: UInt64 = 0, almaHablaHasta: Date?, pantallaFase: VozFluidaReglas.Pantalla?
    /// La música de espera (Juan, 10-dic-2026; CoroReglas.trabajoLocal): el trabajo en curso (la secretaria) y cuántos van.
    private var trabajoId: String?, trabajos = 0
    private var tramos = VozFluidaReglas.Tramos(), finHabla: Date?, midiendo = false, tFrase = Date()
    /// El modo para el registro de tiempos (llamada · calle · conferencia · claudio · maricarmen); VozNativa lo pone.
    var modoRegistro = "llamada" { didSet { habla.modo = modoRegistro } }
    private var especTexto: String?, especRes: VozFluidaReglas.Rapida?, especEnVuelo = false, especVuelta = 0
    private var especEspera: ((VozFluidaReglas.Rapida?) -> Void)?
    /// Duplex A: el dictado sigue mientras habla (`encima`); `dicho` cuenta las frases (una interrumpida ya no sigue).
    private var encima = false, dicho = 0, vozSeguida: TimeInterval = 0, interrumpida = false
    /// Paciente (Juan, 4-dic-2026: «Alma tiene que esperar a que yo termine… a veces empieza el tapping o la voz mientras yo
    /// estoy a media instrucción»). `turnoJuan`: lo que Juan dijo y Alma está pensando; mientras tanto el micrófono sigue y,
    /// si Juan sigue hablando, Alma deja de trabajar y lo junta con lo nuevo (VozFluidaReglas.retoma, `retomar`). nil si el
    /// turno lo armó la app (un aviso, un recordatorio): eso no se junta. `turnosJuan` cuenta los turnos: una respuesta de
    /// un turno ya retomado no se dice.
    private var turnoJuan: String?, turnosJuan = 0
    /// Varios pedazos, un solo pedido (JuntaVozReglas; Juan, 23-dic-2026). `envio`: lo que ya salió hacia quien lo hace (la
    /// secretaria o Claudio) y cómo quedó. `sigueA`: lo de antes, si Juan siguió hablando después de que salió: no se manda otra
    /// vez; `alSaber` corre cuando el Hub dice cómo quedó. `delante`: lo que contestó, para decirlo con la respuesta de ahora.
    private var envio: JuntaVozReglas.Envio?, sigueA: JuntaVozReglas.Envio?, alSaber: (() -> Void)?, delante = ""
    /// Lo que contestó el pedido de antes, entero: se dice tal cual si al final no había nada nuevo.
    private var respuestaAntes: (() -> Void)?
    /// Va directo a la secretaria (la rápida no sabe lo de antes), lo último que Alma dijo es una pregunta, y el último guardado.
    /// `conMarca`: ese pedido va con guardado (JuntaVozReglas.armar): el Hub no confirma ni envía nada con él.
    private var directo = false, conMarca = false, pregunto = false, guardadoUltimo: String?
    /// El dictado que vuelve a empezar tras una pausa (ClaudioLocalReglas.acumular): lo confirmado de este pedido, el último
    /// texto crudo que escribió y si iOS marcó el fin de su tramo.
    private var confirmado = "", crudo = "", tramoCerrado = false
    private var vivo = true
    private var llamadas = 0
    /// La secretaria en paralelo (VozFluidaReglas; Hub vozparalelo.js): el turno, si la rápida ya decidió y la respuesta de la
    /// secretaria que llegó antes que la rápida (se usa solo si la rápida pasa).
    private var parTurno = "", parRapidaLista = false, parCompletoGuardado: (() -> Void)?
    /// La última frase que dijo, cuándo empezó y cuándo terminó de sonar (para repetirla si iOS tomó el audio a media frase).
    private var ultimaFrase: (texto: String, audio: Data?, luego: (() -> Void)?)?
    /// El texto de la frase que espera su voz: sale con el primer trozo que suena (ClaudioLocalReglas.textoAlMomento).
    private var textoFrase = ClaudioLocalReglas.TextoPendiente()
    /// ¿La llamada suena? En solo texto no: ahí el texto sale al momento. Lo pone VozNativa.
    var conVoz: () -> Bool = { true }
    private var empezoDecir: Date?, finVoz: Date?
    /// poner_voz (Hub #779; PonerVoz.swift): las voces o el audio del enlace, por el mismo camino que su voz.
    private let poner = PonerVoz()
    /// Voz híbrida (Hub #1012; VozHibridaReglas.swift): la misma conversación local, pero Alma habla con su voz de ElevenLabs
    /// (el Hub la manda con cada respuesta). `hibridaSigue` en falso: el Hub dijo que pare y el resto va en voz local.
    private(set) var hibrida = false
    private var hibridaSigue = true, fijas: [String: Data] = [:], despedidas = 0, desdeLlamada = Date(), llamadaReportada = false

    /// Qué falta para Claudio local con esta ficha (ClaudioLocalReglas.falta); nil si está listo.
    static func falta(_ ficha: [String: Any]) -> String? {
        let r = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
        return ClaudioLocalReglas.falta(local: (ficha["local"] as? Bool) == true, conv: ficha["conv_id"] as? String,
                                        permiso: SFSpeechRecognizer.authorizationStatus() == .authorized, disponible: r?.isAvailable == true)
    }

    init?(ficha: [String: Any]) {
        guard (ficha["local"] as? Bool) == true, let c = ficha["conv_id"] as? String, c.hasPrefix("conv_local_"),
              SFSpeechRecognizer.authorizationStatus() == .authorized,
              let r = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), r.isAvailable else { return nil }
        conv = c; reconocedor = r; modo = .claudio
        saludo = ficha["first_message"] as? String ?? AgenteVoz.saludoClaudio
        ajustes = ClaudioLocalReglas.Ajustes(ficha["voz_local"] as? [String: Any])
        saludoAudio = ClaudioLocalReglas.audio(ficha["voz_local"] as? [String: Any])
        hz = ClaudioLocalReglas.hzSalida(ficha["voz_local"] as? [String: Any])
        voz = ClaudioLocal.elegirVoz(ajustes)
        let vl = ClaudioLocal.voces(.claudio, voz: voz, ajustes: ajustes, hz: hz)
        habla = vl.0; vozLocal = vl.1
        super.init()
        modoRegistro = "claudio"
    }

    /// La voz de respaldo de Alma (Hub #657): sin ficha (con poca señal no hace falta pedirla); abre con `frase`. También el
    /// Respaldo de voz local (sin créditos de ElevenLabs): la misma conversación; `frase` vacía no saluda.
    init?(respaldo frase: String, hibrida: Bool = false) {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let r = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), r.isAvailable else { return nil }
        conv = (hibrida ? VozHibridaReglas.prefijoConv : "conv_respaldo_") + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20).lowercased()
        reconocedor = r; modo = .respaldo
        saludo = frase; saludoAudio = nil; hz = ClaudioLocalReglas.hzIphone
        var a = ClaudioLocalReglas.Ajustes(); a.hombre = false; a.tono = 1
        ajustes = a
        voz = VozIphone.elegida ?? ClaudioLocal.elegirVoz(a)
        let vl = ClaudioLocal.voces(.alma, voz: voz, ajustes: a, hz: hz)   // Ajustes → Voces locales → Alma (Hub #966); de fábrica, la del iPhone
        habla = vl.0; vozLocal = vl.1
        super.init()
        self.hibrida = hibrida
    }

    /// Maricarmen, el alter ego de Alma (Hub #666, MaricarmenReglas.swift): como la voz de respaldo (el Chat con Alma, sin
    /// ElevenLabs), con una voz de mujer de España si el iPhone la tiene y el alter «maricarmen» en cada pedido (Weebo 3).
    init?(maricarmen saludo: String) {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let r = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), r.isAvailable else { return nil }
        conv = "conv_maricarmen_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20).lowercased()
        reconocedor = r; modo = .maricarmen
        self.saludo = saludo; saludoAudio = nil; hz = ClaudioLocalReglas.hzIphone
        var a = ClaudioLocalReglas.Ajustes(); a.hombre = false; a.idiomas = MaricarmenReglas.idiomas
        a.tono = MaricarmenReglas.tono; a.velocidad = MaricarmenReglas.velocidad
        ajustes = a
        let e = ClaudioLocal.elegirVoz(a)
        voz = e?.gender == .female ? e : (VozIphone.elegida ?? e)   // nunca una voz de hombre: si no hay de mujer en español, la elegida de Alma
        let vl = ClaudioLocal.voces(.maricarmen, voz: voz, ajustes: a, hz: hz)
        habla = vl.0; vozLocal = vl.1
        super.init()
        modoRegistro = "maricarmen"
    }

    /// La voz neural del personaje (Voz local conversacional, VozNeuralReglas): la voz gratis y Kokoro; la del iPhone solo de
    /// último recurso, por frase y anotada. TODO lo que dice (saludo, frases de espera, respuestas) va por aquí.
    private static func voces(_ p: VozKokoroReglas.Personaje?, voz: AVSpeechSynthesisVoice?, ajustes: ClaudioLocalReglas.Ajustes, hz: Int) -> (HablaPorFrases, String) {
        let iphone = MotorIphone(voz: voz, ajustes: ajustes)
        guard let p else { return (HablaPorFrases(principal: nil, respaldo: iphone, hz: hz), "") }
        let v = VocesLocales.shared, c = v.cadena(para: p)
        v.precalentar(p)
        return (HablaPorFrases(cadena: c, ultimo: iphone, hz: hz), v.descripcion(c, p))
    }

    /// Callado: ni piensa, ni habla, ni Juan está a media frase (la voz de respaldo solo cambia en un silencio así).
    var quieto: Bool { vivo && !pensando && Date() >= ocupadoHasta && texto.isEmpty }

    /// Una frase que llega de fuera (cómo salió lo guardado sin internet): se dice solo si está callado. false: no se dijo.
    func avisar(_ t: String) -> Bool { guard quieto else { return false }; decir(t); return true }

    /// Volvió la señal: «Guardé N. ¿Los mando?» (PedidosGuardados, que lleva la pregunta). false: ahora no se puede (piensa,
    /// habla o le están hablando).
    func preguntarGuardados(_ f: String) -> Bool {
        guard quieto else { return false }
        decir(f) { PedidosGuardados.shared.oida() }
        return true
    }
    private func contestoGuardados(_ t: String) -> Bool {
        guard let r = PedidosGuardados.shared.atiende(t) else { return false }
        olvidarEspec()
        decir(r.frase) { if r.sigue { PedidosGuardados.shared.oida() } }
        return true
    }

    /// Para el registro: «Juan · es-MX · hombre · mejorada · dictado en el teléfono».
    var descripcion: String {
        let v = voz.map { v -> String in
            let calidad: String
            switch v.quality { case .premium: calidad = "premium"; case .enhanced: calidad = "mejorada"; default: calidad = "normal" }
            return v.name + " · " + v.language + " · " + (v.gender == .male ? "hombre" : v.gender == .female ? "mujer" : "sin género") + " · " + calidad
        } ?? "la de por defecto"
        let lv = vozLocal.isEmpty || vozLocal == "voz del iPhone" ? v : vozLocal + " (respaldo: " + v + ")"
        if modo == .maricarmen { return "Maricarmen · " + (vozES ? "voz de ElevenLabs " + MaricarmenReglas.vozElevenLabs + " (respaldo: " + lv + ")" : lv) + (reconocedor.supportsOnDeviceRecognition ? " · dictado en el teléfono" : " · dictado de Apple") }
        if modo == .respaldo, hibrida { return "voz híbrida de Alma · su voz de ElevenLabs (respaldo: " + lv + ")" + (reconocedor.supportsOnDeviceRecognition ? " · dictado en el teléfono" : " · dictado de Apple") }
        if modo == .respaldo { return "voz local de Alma · " + lv + (reconocedor.supportsOnDeviceRecognition ? " · dictado en el teléfono" : " · dictado de Apple") }
        return (saludoAudio != nil ? "voz de ElevenLabs (respaldo: " + lv + ")" : lv) + (reconocedor.supportsOnDeviceRecognition ? " · dictado en el teléfono" : " · dictado de Apple")
    }

    private static func elegirVoz(_ a: ClaudioLocalReglas.Ajustes) -> AVSpeechSynthesisVoice? {
        let todas = AVSpeechSynthesisVoice.speechVoices()
        let lista = todas.map { v -> ClaudioLocalReglas.Voz in
            let calidad: Int
            switch v.quality { case .premium: calidad = 0; case .enhanced: calidad = 1; default: calidad = 2 }
            return ClaudioLocalReglas.Voz(id: v.identifier, idioma: v.language, hombre: v.gender == .male, calidad: calidad,
                                          rara: v.voiceTraits.contains(.isNoveltyVoice) || v.voiceTraits.contains(.isPersonalVoice))
        }
        guard let e = ClaudioLocalReglas.elegir(lista, a) else { return AVSpeechSynthesisVoice(language: a.idiomas.first ?? "es-MX") }
        return AVSpeechSynthesisVoice(identifier: e.id)
    }

    // MARK: - Lo que pide VozNativa

    /// Como si ElevenLabs hubiera conectado: la conversación (para el Panel de Claudio) y la voz en `hz`. Después, el saludo.
    func empezar() {
        emitir(["type": "conversation_initiation_metadata",
                "conversation_initiation_metadata_event": ["conversation_id": conv, "agent_output_audio_format": "pcm_\(hz)"]])
        desdeLlamada = Date()
        if hibrida { cargarFijas() }
        paso?(modo == .respaldo ? (hibrida ? "Alma híbrida · " : "Alma con la voz de respaldo · ") + descripcion : modo == .maricarmen ? "Con " + descripcion : "Claudio local · " + descripcion)
        historial = ClaudioLocalReglas.sumar(historial, .init(deClaudio: true, texto: saludo))
        habla.paso = { [weak self] t in self?.paso?(t) }
        habla.modo = modoRegistro
        // Respaldo de voz local (23-nov-2026): con el pedido ya dicho (Modo calle, conferencia) no hay saludo: escucha y contesta.
        if saludo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { if ocupadoHasta == .distantFuture { ocupadoHasta = Date() } }
        else if vozES { conVozES(saludo) { [weak self] a in self?.decir(self?.saludo ?? "", audio: a) } }
        else if hibrida { ocupadoHasta = .distantFuture; decirHibrida(saludo, audio: nil, guardar: true) }
        else { decir(saludo, audio: saludoAudio) }
        reloj = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.revisar() }
    }

    /// Lo que VozNativa le mandaría al socket: el micrófono, un texto de Juan o una nota de la app. Lo demás no aplica.
    func recibir(_ o: [String: Any]) {
        guard vivo else { return }
        if let b = o["user_audio_chunk"] as? String { if let d = Data(base64Encoded: b) { oir(d) }; return }
        switch o["type"] as? String ?? "" {
        case "user_message": if let t = o["text"] as? String { finHabla = Date(); tramos = .init(); midiendo = true; turnoJuan = ClaudioLocalReglas.deJuan(t) ? t : nil; turno(t) }
        case "contextual_update": if let t = o["text"] as? String { notas = Array((notas + [String(t.prefix(400))]).suffix(3)) }
        default: break
        }
    }

    /// iOS devolvió el audio tras una interrupción (VozNativa.volverTrasInterrupcion; guardia 20-nov-2026, Maricarmen).
    /// Si todavía espera al Hub, su respuesta sonará al llegar. Si dijo algo mientras no había audio (o la cortó a media
    /// frase), lo repite; si no, vuelve a escuchar con un dictado nuevo (el de antes se quedó sin audio).
    func trasInterrupcion(desde: Date) {
        guard vivo, !pensando else { return }
        if let f = ultimaFrase, LlamadaContinua.repetirTrasInterrupcion(empezoDecir: empezoDecir, finVoz: finVoz, interrumpida: desde) {
            paso?("Volvió el audio: repito lo que no sonó")
            habla.cancelar()
            decir(f.texto, audio: f.audio, luego: f.luego)
            return
        }
        ocupadoHasta = Date()
        nuevoPedido()
    }

    /// Gestos con la mano (GestosReglas.swift): la mano abierta o el «hablo yo» la callan ya, como cuando Juan le habla encima
    /// (revisarHablando), y se queda escuchando. true: estaba hablando.
    func callarPorGesto() -> Bool {
        guard vivo, hablandoAhora else { return false }
        encima = false; dicho += 1; interrumpida = true
        habla.cancelar()
        emitir(["type": "interruption", "interruption_event": ["event_id": 0]])   // VozNativa tira lo que faltaba por sonar
        paso?("Gesto: Alma se calla y te escucha")
        ultimaFrase = nil; ocupadoHasta = Date(); finVoz = Date()
        return true
    }

    func parar() {
        if hibrida, !llamadaReportada, let h = hubDatos() {
            llamadaReportada = true
            post(VozHibridaReglas.registroLlamada(token: h.1, sesion: h.2, segundos: Date().timeIntervalSince(desdeLlamada), despedidas: despedidas), a: h.0, timeout: 20) { _, _ in }
        }
        // Guardia 11-dic-2026 (Hub #1543): tras hablar con Claudio no quedaba ni el cierre. Va a la traza de voz, sin textos.
        if modo == .claudio, !llamadaReportada, let h = hubDatos() {
            llamadaReportada = true
            post(ClaudioLocalReglas.registroFin(token: h.1, sesion: h.2, segundos: Date().timeIntervalSince(desdeLlamada), turnos: turnosClaudio, motivo: ""), a: h.0, timeout: 20) { _, _ in }
        }
        vivo = false
        reloj?.invalidate(); reloj = nil
        pararEspera()
        soltarPedido()
        habla.cancelar()
        poner.cancelar()
    }

    // MARK: - Oír

    /// Lo dicho al conectar (RespaldoReglas.hayDicho; Juan, 3-dic-2026): lo que Juan dijo mientras la llamada conectaba. El
    /// primer dictado lo oye antes que el micrófono en vivo y lo atiende como su primer turno; así ese pedido no se pierde.
    private var dichoAntes: [Data] = []
    func oirAntes(_ cola: [Data]) { dichoAntes = cola }

    /// Un pedazo del micrófono (PCM 16 bits a 16 kHz) como búfer del dictado, con su volumen (rms).
    private func bufer(_ d: Data) -> (AVAudioPCMBuffer, Float)? {
        let n = d.count / 2
        guard n > 0, let buf = AVAudioPCMBuffer(pcmFormat: formatoOido, frameCapacity: AVAudioFrameCount(n)), let ch = buf.floatChannelData else { return nil }
        buf.frameLength = AVAudioFrameCount(n)
        var e: Float = 0
        d.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
            let s = r.bindMemory(to: Int16.self)
            for i in 0..<n { let x = Float(Int16(littleEndian: s[i])) / 32768; ch[0][i] = x; e += x * x }
        }
        return (buf, sqrt(e / Float(n)))
    }

    private func oir(_ d: Data) {
        // Duplex A: mientras habla también oye (si hay dictado encima); el resto del tiempo, como siempre.
        // Paciente: mientras piensa lo que Juan dijo, también oye (por si sigue hablando: revisarPensando).
        guard !pensando || turnoJuan != nil, !cerrando, let p = pedido, Date() >= ocupadoHasta || encima else { return }
        let hablando = Date() < ocupadoHasta
        guard let b = bufer(d) else { return }
        let buf = b.0, rms = b.1
        let n = Int(buf.frameLength)
        p.append(buf)
        // ¿Juan está hablando? Así la pausa se cuenta desde que calla, no desde que el dictado termina de escribir.
        let voz = ClaudioLocalReglas.esVoz(rms: rms, piso: piso), silencio = ultimaVoz.map { Date().timeIntervalSince($0) } ?? 1
        vozSeguida = VozFluidaReglas.vozSeguida(vozSeguida, esVoz: voz, dt: Double(n) / 16000, silencio: silencio)
        if voz { ultimaVoz = Date() }
        if !hablando { piso = ClaudioLocalReglas.piso(piso, rms: rms) }   // su eco no es ruido de fondo
    }

    /// Un dictado nuevo para la próxima frase de Juan. sigue: la misma frase, que quedó colgando («… para»): lo dicho queda,
    /// se le suma lo nuevo y no se reinician ni su inicio (el tope), ni su voz, ni su último cambio (la pausa la sigue contando).
    private func nuevoPedido(sigue: Bool = false) {
        soltarPedido()
        let p = SFSpeechAudioBufferRecognitionRequest(); p.shouldReportPartialResults = true
        if reconocedor.supportsOnDeviceRecognition { p.requiresOnDeviceRecognition = true }
        if #available(iOS 16, *) { p.addsPunctuation = true }
        p.contextualStrings = ["Claudio", "Alma", "une", "únelo", "súbelo", "Opus", "Sonnet", "Hub", "órbita", "Pendientes", "Centro de mando"]   // el lugar se llama Centro de mando (Hub #1412); «pendientes» se sigue entendiendo
        pedido = p
        vuelta += 1; let mia = vuelta
        if sigue { previo = texto; seguidas += 1 } else { previo = ""; seguidas = 0; texto = ""; ultimoCambio = Date(); empezo = Date(); ultimaVoz = nil }
        desdePedido = Date(); cerrando = false; vozSeguida = 0
        confirmado = ""; crudo = ""; tramoCerrado = false
        // Lo dicho al conectar: va primero en este dictado (una sola vez); la pausa se cuenta desde ahora.
        if !dichoAntes.isEmpty {
            let antes = dichoAntes; dichoAntes = []
            for d in antes { if let b = bufer(d) { p.append(b.0); if ClaudioLocalReglas.esVoz(rms: b.1, piso: piso) { ultimaVoz = Date() } } }
            paso?(String(format: "Oigo lo que dijiste mientras conectaba (%.1f s)", RespaldoReglas.segundosDeVoz(antes)))
        }
        tarea = reconocedor.recognitionTask(with: p) { [weak self] r, e in
            DispatchQueue.main.async {
                guard let self, self.vivo, self.vuelta == mia, !self.pensando || self.turnoJuan != nil else { return }
                if let r {
                    // iOS a veces vuelve a empezar el texto tras una pausa: lo de antes se queda (ClaudioLocalReglas.acumular).
                    let nuevo = r.bestTranscription.formattedString, antes = self.confirmado
                    self.confirmado = ClaudioLocalReglas.acumular(confirmado: self.confirmado, anterior: self.crudo, nuevo: nuevo, tramoCerrado: self.tramoCerrado)
                    if self.confirmado != antes { self.paso?("Dictado: volvió a empezar tras una pausa; lo de antes se queda") }
                    self.crudo = nuevo; self.tramoCerrado = r.speechRecognitionMetadata != nil
                    let t = ClaudioLocalReglas.unir(self.previo, ClaudioLocalReglas.unir(self.confirmado, nuevo))
                    if self.texto.isEmpty && !t.isEmpty { self.empezo = Date() }
                    if t != self.texto { self.texto = t; self.ultimoCambio = Date() }
                    if self.pensando { if r.isFinal { self.nuevoPedido(sigue: true) }; return }   // mientras piensa solo oye (revisarPensando)
                    if r.isFinal && !self.hablandoAhora {   // mientras habla, lo decide revisarHablando
                        if self.sigueColgando() { return }
                        self.cerrarFrase()
                    }
                } else if e != nil {
                    if self.hablandoAhora || self.pensando { self.soltarPedido(); return }   // el de encima (o el de mientras piensa) se cansó: revisar abre otro
                    // Sin voz por un rato (o el dictado se cansó): si ya dijo algo, eso va; si no, se vuelve a escuchar (con un
                    // respiro, para no dar vueltas si el dictado falla al instante).
                    if !self.texto.isEmpty { if self.sigueColgando() { return }; self.cerrarFrase(); return }
                    self.soltarPedido()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                        guard let self, self.vivo, !self.pensando, self.pedido == nil, Date() >= self.ocupadoHasta else { return }
                        self.nuevoPedido()
                    }
                }
            }
        }
    }

    private var hablandoAhora: Bool { Date() < ocupadoHasta }

    /// El dictado cerró la frase solo (no la app) y quedó colgando con Juan sonando todavía: sigue escuchando la misma frase
    /// (ClaudioLocalReglas.seguir). `maxSeguidas` veces por frase como mucho; después cierra la pausa de siempre (revisar).
    private func sigueColgando() -> Bool {
        guard !cerrando, seguidas < ClaudioLocalReglas.maxSeguidas, ClaudioLocalReglas.seguir(texto: texto, empezo: empezo, ultimaVoz: ultimaVoz, ahora: Date(), pregunta: pregunto) else { return false }
        paso?("Dictado: tu frase quedó abierta («… " + (AgenteVoz.normal(texto).split(separator: " ").last.map(String.init) ?? "") + "»); sigo escuchando")
        nuevoPedido(sigue: true)
        return true
    }

    private func revisar() {
        guard vivo else { return }
        if pensando { revisarPensando(); return }
        if hablandoAhora { revisarHablando(); return }
        // Lo que Juan dijo mientras cambiaba a Claudio (Hub #1543): terminado el saludo, es su primer turno (sin abrir el dictado).
        if modo == .claudio, pedido == nil, let t = turnoPendiente {
            turnoPendiente = nil
            if !t.isEmpty { paso?("Claudio toma lo que dijiste al cambiar"); recibir(["type": "user_message", "text": t]); return }
        }
        if pedido == nil { nuevoPedido(); return }
        guard !cerrando else { return }
        // Pareció que seguía hablando y el dictado se corrigió a nada: lo de antes no se queda sin decir.
        if sigueA != nil, texto.isEmpty, Date().timeIntervalSince(ultimoCambio) > ClaudioLocalReglas.pausaVoz { cerrarFrase(); return }
        if ClaudioLocalReglas.termino(texto: texto, ultimoCambio: ultimoCambio, empezo: empezo, ultimaVoz: ultimaVoz, ahora: Date(), pregunta: pregunto) { terminar(); return }
        // El dictado de Apple escucha como un minuto por pedido: callado, se renueva antes.
        if texto.isEmpty && Date().timeIntervalSince(desdePedido) > 50 { nuevoPedido(); return }
        // Duplex A · pensar antes: con el texto parcial quieto, la respuesta rápida en especulativo (solo Alma; solo lee).
        // Con «¿Los mando?» en el aire no: un sí o un no de esos nunca va al Hub (PedidosGuardados.atiende).
        if modo == .respaldo, sigueA == nil, !PedidosGuardados.shared.esperaSiONo, VozFluidaReglas.especular(texto: texto, ultimoCambio: ultimoCambio, ahora: Date(), yaPedido: especTexto) { especular(texto) }
    }

    /// Paciente: Alma piensa lo que Juan dijo y el micrófono sigue. Si es Juan de verdad (VozFluidaReglas.retoma: la misma
    /// regla que para interrumpirla, y poco después de que calló), no había terminado su idea: `retomar`.
    private func revisarPensando() {
        guard turnoJuan != nil, !cerrando else { return }
        if pedido == nil { nuevoPedido(); return }
        let diciendo = (ultimaEspera ?? "") + " " + ultimoPuente
        let callo = finHabla.map { Date().timeIntervalSince($0) } ?? 0
        // «Para», «cancela», «no»: se frena ya, sin esperar una frase completa (si sigue hablando, se junta como siempre).
        if JuntaVozReglas.frena(texto) {
            let eco = VozFluidaReglas.esEco(JuntaVozReglas.palabras(texto), diciendo: diciendo)
            if !eco, JuntaVozReglas.frenaYa(texto, quieto: Date().timeIntervalSince(ultimoCambio), desdeQueCallo: callo) { frenar() }
            return
        }
        guard !texto.isEmpty, VozFluidaReglas.retoma(vozSeguida: vozSeguida, parcial: texto, diciendo: diciendo, desdeQueCallo: callo) else { return }
        retomar()
    }

    /// Juan siguió hablando mientras Alma pensaba: el tecleo y la frase de espera callan ya, lo que estaba pensando se tira
    /// (su respuesta ya no se dice) y lo que Juan dijo antes queda al principio de esta misma frase. Cuando termine, va todo
    /// junto como un solo pedido. Antes lo que seguía diciendo se perdía (el micrófono no contaba mientras pensaba).
    /// Si lo de antes ya salió hacia quien lo hace, no se manda otra vez (podría hacerse dos veces): queda en `sigueA` y, al
    /// terminar Juan, `seguirCon` decide según cómo quedó (JuntaVozReglas.armar). `solo`: lo que faltaba por mandar se deja (un freno).
    private func retomar(solo: Bool = false) {
        guard var antes = turnoJuan else { return }
        paso?("Sigues hablando: Alma deja de trabajar y te escucha (lo de antes y lo nuevo van juntos)")
        if let e = envio {
            sigueA = e; envio = nil; antes = ""
            // La secretaria en paralelo que todavía espera a la rápida se va sin hacer nada; si ya empezó, su respuesta lo dirá.
            if !parTurno.isEmpty, !parRapidaLista, let h = hubDatos() {
                post(VozFluidaReglas.pedidoSenal(token: h.1, sesion: h.2, turno: parTurno, contesto: true, yaRapida: ""), a: h.0, timeout: 20) { _, _ in }
            }
        }
        if solo { antes = "" }
        alSaber = nil
        turnosJuan += 1; llamadas += 1; parTurno = ""; parCompletoGuardado = nil
        olvidarEspec(); pararEspera(); habla.cancelar(); almaHablaHasta = nil; trabajoId = nil
        emitir(["type": "interruption", "interruption_event": ["event_id": 0]])   // VozNativa tira el tecleo o la frase que faltaba por sonar (y corta la música)
        pensando = false; turnoJuan = nil
        emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_name": modo == .claudio ? "claudio_local" : "respaldo"]])
        if modo == .claudio, sigueA == nil, let u = historial.last, !u.deClaudio { historial.removeLast() }   // va otra vez, completo
        previo = ClaudioLocalReglas.unir(antes, previo); texto = ClaudioLocalReglas.unir(antes, texto)
        ultimoCambio = Date(); seguidas = 0; midiendo = false; interrumpida = false
    }

    /// Dijo «para» o «cancela» mientras Alma pensaba. Si nada había salido, se deja y lo dice; si ya había salido, el freno va
    /// como continuación en cuanto se sepa cómo quedó (nunca «listo, no lo hago» de algo que ya se hizo).
    private func frenar() {
        let yaSalio = envio != nil || sigueA != nil
        retomar(solo: true)
        if yaSalio { decirAntes("Eso ya iba en camino; veo cómo quedó."); cerrarFrase(); return }
        paso?("Lo frenaste antes de que saliera: no se hizo")
        midiendo = false; decir(JuntaVozReglas.cancele)
    }

    /// Terminó el pedazo que sigue a algo que ya había salido: se espera cómo quedó eso y se hace según JuntaVozReglas.armar.
    private func seguirCon(_ t: String) {
        let herramienta = modo == .claudio ? "claudio_local" : "respaldo"
        if !t.isEmpty { emitir(["type": "user_transcript", "user_transcription_event": ["user_transcript": t]]) }
        pensando = true; trabajando = true
        turnosJuan += 1; let este = turnosJuan
        empezarEspera()
        emitir(["type": "agent_tool_request", "agent_tool_request": ["tool_name": herramienta]])   // trabaja: no se cuelga por silencio
        let ver = { [weak self] in
            guard let self, self.vivo, self.pensando, self.turnosJuan == este, let e = self.sigueA else { return }
            let suelta = AccionesLocales.shared.reglas?.esSuelta(t) ?? false
            let que = JuntaVozReglas.armar(e, nuevo: t, suelta: suelta, conMarca: self.modo != .claudio)   // Claudio (claudioLocal) no la conoce
            if que == .espera { return }
            let entera = self.respuestaAntes
            self.sigueA = nil; self.alSaber = nil; self.respuestaAntes = nil
            self.pararEspera(); self.pensando = false
            self.emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_name": herramienta]])
            switch que {
            case .espera: break
            case .junto(let todo):
                self.paso?("Lo de antes no alcanzó a hacerse: va todo junto, una sola vez")
                if self.modo == .claudio, let u = self.historial.last, !u.deClaudio { self.historial.removeLast() }
                self.turnoJuan = todo; self.turno(todo, escrito: true)
                if self.pensando, self.pedido == nil { self.nuevoPedido() }
            case .cancelado: self.turnoJuan = nil; self.decir(JuntaVozReglas.cancele)
            case .soloAntes(let f):
                self.turnoJuan = nil
                let repite = JuntaVozReglas.repetir(e, nuevo: t, suelta: suelta)
                if !repite.isEmpty { self.delante = self.delante.isEmpty ? repite : self.delante + " " + repite }
                if let entera, e.suerte != .perdido || !Senal.shared.hayRed { entera() } else { self.decir(f) }
            case .sigue(let nota, let antes, let guardado):
                self.paso?("Lo de antes ya había salido: lo nuevo va como continuación, sin repetirlo")
                if e.suerte == .perdido, !Senal.shared.hayRed, self.modo != .claudio { _ = AccionesLocales.shared.guardarCallado(e.texto, id: e.id) }
                self.delante = self.delante.isEmpty ? antes : self.delante + " " + antes
                if self.modo == .claudio, case .contesto(let h, _) = e.suerte { self.historial = ClaudioLocalReglas.sumar(self.historial, .init(deClaudio: true, texto: h)) }
                self.notas.append(nota); self.directo = true; self.conMarca = guardado
                self.turnoJuan = t; self.turno(t, escrito: true)
                self.directo = false; self.conMarca = false
                if self.notas.last == nota { self.notas.removeLast() }   // lo atendió el teléfono: esa nota no es del próximo turno
                if self.pensando, self.pedido == nil { self.nuevoPedido() }
            }
        }
        alSaber = ver
        ver()
    }

    /// Llegó cómo quedó algo que salió (aunque Juan ya esté diciendo otra cosa).
    /// `entera`: decir esa respuesta como siempre.
    private func supe(_ id: String, _ s: JuntaVozReglas.Suerte, _ entera: @escaping () -> Void) {
        if envio?.id == id { envio?.suerte = s; respuestaAntes = entera }
        guard sigueA?.id == id else { return }
        sigueA?.suerte = s; respuestaAntes = entera
        alSaber?()
    }

    /// Una frase corta mientras sigue pensando (el freno que llegó tarde): por el mismo camino que las de espera.
    private func decirAntes(_ f: String) { DispatchQueue.main.async { [weak self] in if let self, self.vivo, self.pensando { self.decirEspera(f) } } }

    /// Duplex A · interrumpir: mientras habla, el dictado de encima oye; si es Juan de verdad (voz seguida y palabras que no
    /// son su eco), se calla al instante y lo escucha (lo que ya dijo Juan sigue en esta misma frase).
    private func revisarHablando() {
        guard encima else { return }
        if pedido == nil { nuevoPedido(); return }
        guard !texto.isEmpty, VozFluidaReglas.interrumpe(vozSeguida: vozSeguida, parcial: texto, diciendo: ultimaFrase?.texto ?? "") else { return }
        encima = false; dicho += 1; interrumpida = true
        habla.cancelar()
        emitir(["type": "interruption", "interruption_event": ["event_id": 0]])   // VozNativa tira lo que faltaba por sonar
        paso?("Duplex: hablaste encima; Alma se calla y te escucha")
        ultimaFrase = nil; ocupadoHasta = Date(); finVoz = Date()
    }

    /// Juan ya calló: el dictado deja de oír y termina de escribir lo último (su texto final llega en un momento); si
    /// tarda más de `esperaFinal`, va lo que ya escribió.
    private func terminar() {
        cerrando = true
        pedido?.endAudio()
        let mia = vuelta
        DispatchQueue.main.asyncAfter(deadline: .now() + ClaudioLocalReglas.esperaFinal) { [weak self] in
            guard let self, self.vivo, self.vuelta == mia, self.cerrando else { return }
            self.cerrarFrase()
        }
    }

    private func cerrarFrase() {
        let ahora = Date()
        if let v = ultimaVoz { paso?(String(format: "Dictado: tu frase salió %.1f s después de que callaste", ahora.timeIntervalSince(v))) }
        finHabla = ultimaVoz ?? ahora
        tramos = .init(); tramos.dictado = ultimaVoz.map { ahora.timeIntervalSince($0) }; tramos.interrumpida = interrumpida; interrumpida = false
        cerrando = false
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        texto = ""; soltarPedido()
        if t.isEmpty, sigueA == nil { nuevoPedido(); return }
        midiendo = true
        turnoJuan = t
        turno(t)
        if pensando { nuevoPedido() }   // Paciente: mientras piensa, el micrófono sigue por si Juan no había terminado
    }

    // MARK: - Pensar (el Hub)

    /// escrito: lo que dijo ya salió en la conversación (seguirCon).
    private func turno(_ t: String, escrito: Bool = false) {
        guard vivo, !pensando else { return }
        if sigueA != nil { seguirCon(t); return }
        if modo != .claudio { turnoRespaldo(t, escrito: escrito); return }   // la voz de respaldo y Maricarmen: el Chat con Alma
        pensando = true
        empezarEspera()
        tramos.via = "claudio"
        if !escrito { emitir(["type": "user_transcript", "user_transcription_event": ["user_transcript": t]]) }
        emitir(["type": "agent_tool_request", "agent_tool_request": ["tool_name": "claudio_local"]])   // trabaja: no se cuelga por silencio
        let conNotas = notas.isEmpty ? t : t + "\n(Nota de la app: " + notas.joined(separator: " · ") + ")"
        notas = []
        let previos = historial
        historial = ClaudioLocalReglas.sumar(historial, .init(deClaudio: false, texto: t))
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            contestar(nil, error: "sin sesión del Hub"); return
        }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = VozFluidaReglas.esperaCompleto
        r.httpBody = try? JSONSerialization.data(withJSONObject: ClaudioLocalReglas.pedido(token: token, sesion: sesion, conv: conv, texto: conNotas, historial: previos))
        llamadas += 1; let mia = llamadas, t0 = Date(), id = PedidosGuardadosReglas.idNuevo()
        envio = .init(id: id, texto: t)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self, self.vivo else { return }
                let error = j == nil ? (err?.localizedDescription ?? "sin respuesta del Hub") : (j?["ok"] as? Bool) == false ? (j?["error"] as? String) : nil
                self.supe(id, JuntaVozReglas.suerte(j)) { [weak self] in self?.contestar(j, error: error) }
                guard self.llamadas == mia else { return }
                self.tramos.completo = Date().timeIntervalSince(t0)
                self.paso?(ClaudioLocalReglas.tiempos(total: Date().timeIntervalSince(t0), j))
                self.turnosClaudio += 1; self.pasosYa?()   // Hub #1543: cada turno de Claudio sube al momento
                self.contestar(j, error: error)
            }
        }.resume()
    }

    private func contestar(_ j: [String: Any]?, error: String?) {
        pararEspera()
        if let e = error { paso?("Claudio local: " + e) }
        let r = ClaudioLocalReglas.respuesta(j)
        for h in r.herramientas { emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_name": h]]) }   // el Panel de Claudio
        emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_name": "claudio_local"]])
        historial = ClaudioLocalReglas.sumar(historial, .init(deClaudio: true, texto: r.hablar))
        pensando = false; turnoJuan = nil; envio = nil
        responder(r.hablar, audio: r.audio, busqueda: !r.herramientas.isEmpty) { [weak self] in   // pausa natural (VozFluidaReglas)
            guard let self else { return }
            if let pv = r.poner, !r.volver { self.ponerVoz(pv); return }
            guard r.volver else { return }
            // Ya dijo «Listo, te paso con Alma.»: la app vuelve con Alma, como con la herramienta de ElevenLabs.
            self.emitir(["type": "client_tool_call", "client_tool_call": ["tool_call_id": "local_volver", "tool_name": "volver_con_alma", "parameters": [String: Any]()]])
        }
    }

    /// Después de su frase suenan las voces (o el audio del enlace) que pidió poner_voz; mientras suenan, el micrófono no
    /// cuenta. Lo que sonó va como nota de la app en el próximo turno, así Claudio sabe qué escuchó Juan.
    private func ponerVoz(_ p: [String: String]) {
        ocupadoHasta = .distantFuture; encima = false
        texto = ""; soltarPedido()
        var finCola = Date()
        poner.correr(p, hz: hz, trozo: { [weak self] d in
            guard let self, self.vivo else { return }
            finCola = VozKokoroReglas.finCola(finCola, ahora: Date(), dura: Double(d.count / 2) / Double(self.hz))
            self.emitir(["type": "audio", "audio_event": ["audio_base_64": d.base64EncodedString()]])
        }, fin: { [weak self] res, error in
            guard let self, self.vivo else { return }
            self.paso?("Claudio puso una voz" + (error ? " (no sonó)" : ""))
            self.notas = Array((self.notas + [String(res.prefix(400))]).suffix(3))
            let dice = self.poner.paraJuan
            if !dice.isEmpty {   // no sonó nada (o pidió la lista): lo dice él, en simple
                self.historial = ClaudioLocalReglas.sumar(self.historial, .init(deClaudio: true, texto: dice))
                self.decir(dice); return
            }
            let fin = max(finCola, Date()).addingTimeInterval(0.45)
            self.ocupadoHasta = fin
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, fin.timeIntervalSinceNow)) { [weak self] in
                guard let self, self.vivo, !self.pensando else { return }
                self.soltarPedido(); self.nuevoPedido()
            }
        })
    }

    // MARK: - Pensar con la voz de respaldo de Alma (el Chat con Alma, acción calle)

    /// Lo que Juan dijo va al Hub como en el Modo calle, sin audio. Sin internet, `sinRed`: lo básico se hace en el teléfono y lo demás se guarda.
    /// Voz local fluida (VozFluidaReglas): con Alma, primero la respuesta rápida (calleRapida, o lo ya pensado antes con el
    /// texto parcial); si hace falta la secretaria, el puente suena ya y se pide la acción calle de siempre. Maricarmen va
    /// directo a la acción calle (su Weebo 3 y su nombre los pone la secretaria).
    private func turnoRespaldo(_ t: String, escrito: Bool = false) {
        if !escrito { emitir(["type": "user_transcript", "user_transcription_event": ["user_transcript": t]]) }
        // Maricarmen (Hub #666): «pásame con Alma» vuelve a la voz de siempre; «pásame con Maricarmen» desde la voz de respaldo
        // la llama. Lo decide la app (VozNativa, evento «maricarmen»), sin ir al Hub.
        if modo == .maricarmen, MaricarmenReglas.pideVolver(t) {
            let volver: (Data?) -> Void = { [weak self] a in self?.decir(MaricarmenReglas.despedida, audio: a) { [weak self] in self?.emitir(["type": "maricarmen", "hacer": "volver"]) } }
            if vozES { ocupadoHasta = .distantFuture; soltarPedido(); conVozES(MaricarmenReglas.despedida, volver) } else { volver(nil) }
            return
        }
        if modo == .respaldo, MaricarmenReglas.pideIr(t) { emitir(["type": "maricarmen", "hacer": "ir"]); return }
        if contestoGuardados(t) { return }
        // «Abre Mapas», «corre mi atajo X»: lo hace el teléfono también con señal (AbrirApp); sin señal, lo mismo en AccionesLocales.
        let conRed = Senal.shared.hayRed
        // «Quiero llamar a Gabriel», «sube el brillo» (Telefono): igual, con señal y sin ella; nunca llama ni manda solo.
        if let e = Telefono.shared.entiende(t) {
            olvidarEspec()
            cuandoTermine(t) { [weak self] in
                guard let self else { return }
                self.paso?("Voz de respaldo: maneja el teléfono, lo hace el teléfono")
                self.enElTelefono { Telefono.shared.hacer(e, $0) }
            }
            return
        }
        if let e = AbrirApp.shared.entiende(t, sinSenal: !conRed) {
            olvidarEspec()
            cuandoTermine(t) { [weak self] in
                guard let self else { return }
                if !conRed { self.sinRed(t, id: PedidosGuardadosReglas.idNuevo(), intentado: false); return }
                self.paso?("Voz de respaldo: abrir una app o un atajo, lo hace el teléfono")
                self.enElTelefono { AbrirApp.shared.hacer(e, $0) }
            }
            return
        }
        let id = PedidosGuardadosReglas.idNuevo()   // el mismo si se guarda y sale después: el Hub no lo hace dos veces
        let sinNotas = notas.isEmpty
        let conNotas = sinNotas ? t : t + "\n(Nota de la app: " + notas.joined(separator: " · ") + ")"
        notas = []
        guard Senal.shared.hayRed else {
            olvidarEspec()
            // Siguió hablando encima de «Lo guardé»: es el mismo pedido y queda guardado como uno solo.
            let guardar = AccionesLocales.shared.reglas.map { $0.entender(t) == .guardar } ?? true
            if guardar, tramos.interrumpida, let g = guardadoUltimo, let f = PedidosGuardados.shared.juntar(g, con: t) { turnoJuan = nil; decir(f); return }
            guardadoUltimo = guardar ? id : nil
            cuandoTermine(t) { [weak self] in self?.sinRed(t, id: id, intentado: false) }
            return
        }
        guardadoUltimo = nil
        guard let h = hubDatos() else { paso?("Voz de respaldo: sin sesión del Hub"); decir(RespaldoReglas.fraseSinRespuesta); return }
        pensando = true
        turnosJuan += 1; let esteTurno = turnosJuan
        empezarEspera()
        emitir(["type": "agent_tool_request", "agent_tool_request": ["tool_name": "respaldo"]])   // trabaja: no se cuelga por silencio
        let t0 = Date(), guardado = conMarca
        guard modo == .respaldo, !directo else { trasCalma(t, desde: t0) { [weak self] in self?.pedirCompleto(t, id: id, conNotas: conNotas, h, guardado: guardado) }; return }
        // La secretaria en paralelo (guardia 26-nov-2026): si el Hub lo dijo, se pide ya, junto con la rápida; espera su veredicto en el Hub.
        let yaPensada = sinNotas && VozFluidaReglas.coincide(especTexto, t) && especRes != nil
        let par = VozFluidaReglas.usaParalelo(hubDijo: UserDefaults.standard.object(forKey: VozFluidaReglas.claveParalelo) as? Bool, yaPensada: yaPensada)
        let turno = par ? VozFluidaReglas.turnoNuevo() : ""
        parTurno = turno; parRapidaLista = false; parCompletoGuardado = nil
        if par { tramos.paralelo = true; pedirCompleto(t, id: id, conNotas: conNotas, h, enParalelo: turno) }
        let senal = { [weak self] (contesto: Bool, ya: String) in
            guard let self, par else { return }
            self.post(VozFluidaReglas.pedidoSenal(token: h.1, sesion: h.2, turno: turno, contesto: contesto, yaRapida: ya), a: h.0, timeout: 20) { [weak self] j, _ in self?.aprenderChico(j) }
        }
        rapidaPara(t, texto: conNotas, usarEspec: sinNotas, h, turno: turno) { [weak self] r, deRed, esp, delHub in
            guard let self, self.vivo, self.pensando, self.parTurno == turno, self.turnosJuan == esteTurno else { return }   // Juan siguió hablando: ya no
            self.parRapidaLista = true
            self.tramos.rapida = Date().timeIntervalSince(t0); self.tramos.especulativo = esp && r != nil
            self.tramos.rapidaLlega = r?.llega; self.tramos.rapidaHub = r?.hub
            if deRed { if par { self.llamadas += 1; self.parCompletoGuardado = nil }; self.dejarDePensar(); self.sinRed(t, id: id, intentado: par); return }   // la secretaria en paralelo ya no cuenta, pero pudo llegar al Hub
            if let r, !r.pasar {
                self.tramos.via = r.via
                if esp || r.porGuardar { self.post(VozFluidaReglas.pedidoGuardar(token: h.1, sesion: h.2, texto: t, hablar: r.hablar, turno: turno), a: h.0, timeout: 30) { [weak self] j, _ in self?.aprenderChico(j) } }   // al Chat con Alma (siempre el Hub grande), sin hacer esperar la respuesta; con turno, la secretaria en paralelo se va
                else if !delHub { senal(true, "") }
                if par { self.llamadas += 1; self.parCompletoGuardado = nil }   // lo de la secretaria en paralelo ya no se espera
                self.paso?(String(format: "Respuesta rápida del Hub en %.1f s", Date().timeIntervalSince(t0)) + VozFluidaReglas.desglose(llega: r.llega, hub: r.hub) + (esp ? " (pensada antes)" : ""))
                self.dejarDePensar()
                self.gif(r.gif)   // el GIF de la emoción, mientras lo dice (Hub gif.js)
                self.responder(r.hablar, audio: r.audio, busqueda: false, hibrida: true)   // con la voz híbrida, ya trae la voz de Alma; pausa natural
                return
            }
            self.trabajando = true   // la rápida pasó: la secretaria trabaja (el tecleo ya puede sonar)
            if let r, !r.puente.isEmpty { self.ultimoPuente = r.puente; self.decirEspera(r.puente) }   // «Claro, ya lo hago.»
            self.empezarTrabajo()   // va la secretaria: la música de espera, como con ElevenLabs
            self.tramos.via = "secretaria" + (r.map { $0.via.isEmpty ? "" : " (" + $0.via + ")" } ?? "")
            if par {   // la secretaria ya va en camino: solo falta que el Hub sepa que la rápida pasó
                if !delHub { senal(false, r?.yaRapida ?? "") }
                if let g = self.parCompletoGuardado { self.parCompletoGuardado = nil; g() }
                return
            }
            self.trasCalma(t, desde: t0) { [weak self] in self?.pedirCompleto(t, id: id, conNotas: conNotas, h, yaRapida: r?.yaRapida ?? "") }
        }
    }

    /// La secretaria hace cosas: sale cuando ya pasó la calma de la frase (JuntaVozReglas.calma) y Juan no siguió hablando. La
    /// respuesta rápida tarda más que eso, así que casi nunca se nota.
    private func trasCalma(_ t: String, desde: Date, _ seguir: @escaping () -> Void) {
        let falta = JuntaVozReglas.calma(t, pregunta: pregunto) - Date().timeIntervalSince(desde), este = turnosJuan
        guard falta > 0 else { seguir(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + falta) { [weak self] in
            guard let self, self.vivo, self.pensando, self.turnosJuan == este else { return }
            seguir()
        }
    }

    /// La acción calle de siempre (la secretaria completa, con su plazo de 15 s). enParalelo: el turno de la secretaria en
    /// paralelo (sale junto con la rápida; su respuesta se usa solo si la rápida pasa).
    private func pedirCompleto(_ t: String, id: String, conNotas: String, _ h: (URL, String, String), yaRapida: String = "", enParalelo: String = "", guardado: Bool = false) {
        if enParalelo.isEmpty { trabajando = true }   // la secretaria de siempre (Maricarmen, o la rápida ya pasó); en paralelo todavía no se sabe
        llamadas += 1; let mia = llamadas, t0 = Date()
        envio = .init(id: id, texto: t, guardado: guardado)
        let pc = VozFluidaReglas.enParalelo(RespaldoReglas.pedido(token: h.1, sesion: h.2, texto: conNotas, alter: modo == .maricarmen ? MaricarmenReglas.alter : nil, vozMaricarmen: vozES, yaRapida: yaRapida, pedidoId: id, guardado: guardado), turno: enParalelo)
        post(hibrida && hibridaSigue ? VozHibridaReglas.conVoz(pc) : pc, a: h.0, timeout: VozFluidaReglas.esperaCompleto) { [weak self] j, err in   // la respuesta llega aunque tarde (con el tecleo y «Sigo en eso, te aviso.»)
            guard let self, self.vivo else { return }
            let j = guardado ? JuntaVozReglas.sinGuardar(j) : j
            self.supe(id, JuntaVozReglas.suerte(j)) { [weak self] in self?.completoListo(t, id: id, j, err, t0: t0) }
            guard self.llamadas == mia else { return }
            if !enParalelo.isEmpty {
                guard self.parTurno == enParalelo else { return }   // Juan ya dijo otra cosa
                if VozFluidaReglas.omitido(j) {   // el Hub ya tenía la rápida, pero aquí no se usó (llegó tarde): la secretaria de siempre
                    let otra = { [weak self] in self?.paso?("Secretaria en paralelo: la rápida contestó tarde; se pide otra vez"); self?.pedirCompleto(t, id: id, conNotas: conNotas, h) }
                    if self.parRapidaLista { otra() } else { self.parCompletoGuardado = otra }
                    return
                }
                if !self.parRapidaLista {   // llegó antes que la rápida: se usa solo si la rápida pasa
                    self.parCompletoGuardado = { [weak self] in self?.completoListo(t, id: id, j, err, t0: t0) }
                    return
                }
            }
            self.completoListo(t, id: id, j, err, t0: t0)
        }
    }

    /// Lo que contestó la secretaria: se dice (o «sin internet», o «no me llegó»).
    private func completoListo(_ t: String, id: String, _ j: [String: Any]?, _ err: Error?, t0: Date) {
        if self.hibrida, j != nil, !VozHibridaReglas.sigue(j) { self.hibridaSigue = false; self.paso?("Voz híbrida: el Hub dijo que pare (" + String((j?["vozMotivo"] as? String ?? "").prefix(80)) + "); sigue la voz local") }
        let deRed = j == nil && RespaldoReglas.sinInternet(codigo: err.map { ($0 as NSError).code }, hayRed: Senal.shared.hayRed)
        self.tramos.completo = Date().timeIntervalSince(t0)
        let m = VozFluidaReglas.hubMs(j); self.tramos.completoLlega = m.llega; self.tramos.completoHub = m.hub   // la llegada y lo de dentro del Hub (guardia 26-nov-2026)
        if (j?["seguira"] as? Bool) == true { VozNativa.shared.avisosPronto() }   // sigue por detrás: la respuesta vuelve a esta conversación (MomentoAviso.enConversacion)
        self.dejarDePensar()
        self.paso?(String(format: "Voz de respaldo: el Hub contestó en %.1f s", Date().timeIntervalSince(t0)) + VozFluidaReglas.desglose(llega: m.llega, hub: m.hub))
        if deRed { self.sinRed(t, id: id, intentado: true); return }
        guard let res = RespaldoReglas.respuesta(j) else {
            let tardo = err.map { ($0 as NSError).code } == NSURLErrorTimedOut
            self.paso?("Voz de respaldo: " + (tardo ? String(format: "el Hub no contestó a tiempo (%.0f s; había internet)", Date().timeIntervalSince(t0)) : (err?.localizedDescription ?? "sin respuesta del Hub"))); self.decir(RespaldoReglas.fraseSinRespuesta); return
        }
        if self.vozES { self.paso?(res.audio != nil ? "Maricarmen: con su voz de ElevenLabs" : "Maricarmen: sin su voz de ElevenLabs, sigue la local") }
        self.gif(VozFluidaReglas.gif(j))   // el GIF de la emoción, mientras lo dice (Hub gif.js)
        self.responder(res.hablar, audio: res.audio, busqueda: true) { [weak self] in   // la secretaria buscó: pausa natural
            guard let self, res.claudio else { return }
            // «Quiero hablar con Claudio»: como la herramienta de Alma (Claudio local tampoco usa ElevenLabs).
            self.emitir(["type": "client_tool_call", "client_tool_call": ["tool_call_id": "respaldo_claudio", "tool_name": "hablar_con_claudio", "parameters": ["motivo": t]]])
        }
    }

    /// Ya contestó el Hub (o no hay a quién preguntar): sin frase de espera, y el micrófono vuelve a contar al terminar de hablar.
    private func dejarDePensar() {
        terminarTrabajo()
        pararEspera()
        pensando = false; trabajando = false; turnoJuan = nil; envio = nil
        emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_name": "respaldo"]])
    }

    // MARK: - Duplex A · pensar antes

    /// La respuesta rápida para esta frase: lo ya pensado antes si el texto final es el mismo (o esperarlo si todavía viene);
    /// si no, la pide ahora. listo(respuesta, deRed, pensadaAntes, delHub): delHub = la contestó el Hub grande con este turno
    /// (él ya dejó su veredicto para la secretaria en paralelo; si no, la app se lo avisa).
    private func rapidaPara(_ t: String, texto: String, usarEspec: Bool, _ h: (URL, String, String), turno: String = "", _ listo: @escaping (VozFluidaReglas.Rapida?, Bool, Bool, Bool) -> Void) {
        if usarEspec, VozFluidaReglas.coincide(especTexto, t) {
            if let r = especRes { olvidarEspec(); listo(r, false, true, false); return }
            if especEnVuelo { especEspera = { [weak self] r in self?.olvidarEspec(); listo(r, false, true, false) }; return }
        }
        olvidarEspec()   // lo pensado antes era otra frase: se tira
        let pr = VozFluidaReglas.pedidoRapido(token: h.1, sesion: h.2, texto: texto, puenteAnterior: ultimoPuente, turno: turno)
        postRapida(pr, hub: h.0, timeout: VozFluidaReglas.esperaRapida) { [weak self] j, err, delHub in
            if let self, self.hibrida, j != nil, !VozHibridaReglas.sigue(j) { self.hibridaSigue = false }
            let codigo = err.map { ($0 as NSError).code }
            let deRed = j == nil && RespaldoReglas.sinInternet(codigo: codigo, hayRed: Senal.shared.hayRed)
            if j == nil, !deRed, let c = codigo {
                let que = c == NSURLErrorTimedOut ? "en \(Int(VozFluidaReglas.esperaRapida)) s" : "(error \(c))"
                self?.paso?("Respuesta rápida: el Hub no contestó " + que + " y había internet; sigue la secretaria")
            }
            listo(VozFluidaReglas.rapida(j), deRed, false, delHub && j != nil)
        }
    }

    /// Pide la respuesta rápida con el texto parcial (especulativo: el Hub solo lee y no guarda nada).
    private func especular(_ t: String) {
        guard Senal.shared.hayRed, let h = hubDatos() else { return }
        especVuelta += 1; let mia = especVuelta
        especTexto = t; especRes = nil; especEnVuelo = true; especEspera = nil
        postRapida(VozFluidaReglas.pedidoRapido(token: h.1, sesion: h.2, texto: t, especulativo: true), hub: h.0, timeout: 8, conVoz: false) { [weak self] j, _, _ in
            guard let self, self.vivo, self.especVuelta == mia else { return }
            self.especEnVuelo = false
            let r = VozFluidaReglas.rapida(j)
            self.especRes = r
            if let w = self.especEspera { self.especEspera = nil; w(r) }
        }
    }

    private func olvidarEspec() { especVuelta += 1; especTexto = nil; especRes = nil; especEnVuelo = false; especEspera = nil }

    // MARK: - El Hub chico de la voz (VozChicoReglas; Hub voz A)

    /// La respuesta rápida: primero el Hub chico (arranca en < 1 s) si el Hub dio su URL; si no contesta en
    /// VozChicoReglas.espera, falla o lo pasa al Hub, al Hub grande como siempre (con la voz híbrida si toca).
    /// listo(respuesta, error, delHub): delHub = la contestó el Hub grande (no el chico).
    private func postRapida(_ cuerpo: [String: Any], hub: URL, timeout: TimeInterval, conVoz: Bool? = nil, _ listo: @escaping ([String: Any]?, Error?, Bool) -> Void) {
        let voz = conVoz ?? (hibrida && hibridaSigue)
        let alHub: () -> Void = { [weak self] in
            guard let self else { return }
            self.post(voz ? VozHibridaReglas.conVoz(cuerpo) : cuerpo, a: hub, timeout: timeout) { [weak self] j, err in self?.aprenderChico(j); listo(j, err, true) }
        }
        guard let chico = VozChicoReglas.primero(guardada: UserDefaults.standard.string(forKey: VozChicoReglas.clave), hibrida: voz, hub: hub) else { alHub(); return }
        let t0 = Date()
        post(cuerpo, a: chico, timeout: VozChicoReglas.espera) { [weak self] j, err in
            guard let self else { return }
            if VozChicoReglas.sirve(j) {
                self.paso?(String(format: "Hub chico en %.1f s", Date().timeIntervalSince(t0)))
                listo(j, nil, false); return
            }
            self.paso?("Hub chico: " + VozChicoReglas.porQue(j, tardo: err.map { ($0 as NSError).code } == NSURLErrorTimedOut) + "; sigue el Hub")
            alHub()
        }
    }

    /// El Hub manda la URL del chico en sus respuestas: se guarda, o se borra con "" (VOZ_CHICO_ON = 0).
    private func aprenderChico(_ j: [String: Any]?) {
        let d = UserDefaults.standard
        if let p = VozFluidaReglas.paraleloDe(j), (d.object(forKey: VozFluidaReglas.claveParalelo) as? Bool) != p { d.set(p, forKey: VozFluidaReglas.claveParalelo); paso?(p ? "Secretaria en paralelo: lista" : "Secretaria en paralelo: apagada, en serie") }   // el Hub dice si se pide a la vez (VOZ_PARALELO_ON)
        guard let u = VozChicoReglas.urlDe(j) else { return }
        if u.isEmpty { if d.string(forKey: VozChicoReglas.clave) != nil { d.removeObject(forKey: VozChicoReglas.clave); paso?("Hub chico: apagado, todo al Hub") } }
        else if d.string(forKey: VozChicoReglas.clave) != u { d.set(u, forKey: VozChicoReglas.clave); paso?("Hub chico: listo") }
    }

    // MARK: - El Hub

    private func hubDatos() -> (URL, String, String)? {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return nil }
        return (u, token, sesion)
    }

    /// Un pedido al Hub; la respuesta (o el error) en el hilo principal.
    private func post(_ cuerpo: [String: Any], a u: URL, timeout: TimeInterval, _ listo: @escaping ([String: Any]?, Error?) -> Void) {
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = timeout
        r.httpBody = try? JSONSerialization.data(withJSONObject: VozFluidaReglas.conEnvio(cuerpo))   // t_envio: el Hub mide la llegada (guardia 26-nov-2026)
        URLSession.shared.dataTask(with: r) { data, _, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { listo(j, err) }
        }.resume()
    }

    /// El tiempo de cada tramo de este turno: en los pasos y al Hub (vozLocal, evento turno; sin nada de la plática).
    private func reportarTurno() {
        paso?(VozFluidaReglas.linea(tramos))
        guard Senal.shared.hayRed, let h = hubDatos() else { return }
        let rg = VozFluidaReglas.registro(token: h.1, sesion: h.2, modo: modoRegistro, tramos)
        post(hibrida ? VozHibridaReglas.marcarTurno(rg) : rg, a: h.0, timeout: 20) { [weak self] j, _ in self?.aprenderChico(j) }   // el Hub dice la URL del Hub chico ("" = no usarlo)
    }

    /// Maricarmen con su voz de ElevenLabs (a prueba; MaricarmenReglas.vozElevenLabs): el interruptor de Voces locales.
    private var vozES: Bool { modo == .maricarmen && VocesLocales.shared.maricarmenElevenLabs }

    /// Una frase fija (el saludo, la despedida) con su voz de ElevenLabs, por calleVoz del Hub. Sin red, sin sesión, si tarda
    /// más de MaricarmenReglas.esperaVoz o no llega: nil (la dice su voz local).
    private func conVozES(_ t: String, _ listo: @escaping (Data?) -> Void) {
        ocupadoHasta = .distantFuture
        guard Senal.shared.hayRed, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
              let u = URL(string: url) else { listo(nil); return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.timeoutInterval = MaricarmenReglas.esperaVoz
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "calleVoz", "app": "alma", "token": token, "session": sesion,
                                                                  "texto": t, "alter": MaricarmenReglas.alter, "voz_maricarmen": MaricarmenReglas.pedirVozElevenLabs])
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self, self.vivo else { return }
                let a = RespaldoReglas.audio(j, hz: MaricarmenReglas.hzVoz)
                if a == nil { self.paso?("Maricarmen: su voz de ElevenLabs no llegó (" + String(j?["motivo"] as? String ?? "sin respuesta del Hub") + "); sigue la local") }
                listo(a)
            }
        }.resume()
    }

    /// Sin internet (AccionesLocales): lo básico lo hace el teléfono y dice cómo quedó; lo demás queda guardado con su id.
    /// intentado: ya había salido hacia el Hub y la respuesta no volvió.
    private func sinRed(_ t: String, id: String, intentado: Bool) {
        paso?("Voz de respaldo: sin internet, lo atiende el teléfono")
        enElTelefono { AccionesLocales.shared.atender(t, id: id, intentado: intentado, $0) }
    }

    /// «Abre WhatsApp… y escríbele a Flor»: antes de abrir (o de guardar) se espera a que de verdad haya terminado (JuntaVozReglas).
    /// Si sigue hablando, `retomar` lo junta (cambia turnosJuan) y esto ya no corre: la frase completa va por su camino.
    private func cuandoTermine(_ t: String, _ seguir: @escaping () -> Void) {
        let calma = JuntaVozReglas.calma(t, pregunta: pregunto)
        pensando = true   // con turnoJuan puesto, el micrófono sigue oyendo (revisarPensando)
        turnosJuan += 1; let este = turnosJuan, desde = Date()
        empezarEspera()
        func mirar() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                guard let self, self.vivo, self.pensando, self.turnosJuan == este else { return }
                let sinVoz = self.ultimaVoz.map { Date().timeIntervalSince($0) }
                if JuntaVozReglas.yaTermino(lleva: Date().timeIntervalSince(desde), sinVoz: sinVoz, palabras: !self.texto.isEmpty, calma: calma) { seguir() } else { mirar() }
            }
        }
        mirar()
    }

    /// Lo hace el teléfono, sin el Hub, y se dice la frase con la que quedó.
    private func enElTelefono(_ hacer: (@escaping (String) -> Void) -> Void) {
        pensando = true; turnoJuan = nil   // lo que ya se está haciendo no se junta con lo que diga después
        turnosJuan += 1; let este = turnosJuan
        empezarEspera()
        emitir(["type": "agent_tool_request", "agent_tool_request": ["tool_name": "respaldo"]])   // trabaja: no se cuelga por silencio
        hacer { [weak self] f in
            guard let self, self.vivo, self.pensando, self.turnosJuan == este else { return }
            self.dejarDePensar()
            self.decir(f)
        }
    }

    // MARK: - Mientras piensa: el tecleo, la frase de espera y la pantalla (VozFluidaReglas)

    /// Mientras el Hub piensa: el tecleo suave solo si trabaja de verdad (la secretaria) o si la respuesta pasa de 3 s (Juan, 10-dic-2026: la plática normal sin tecleo) (si está encendido en Ajustes → Voces
    /// locales); una frase corta con su misma voz a los 4 s y otra a los 8 s; a los 12 s «Sigo en eso, te aviso.» (nunca a menos de 3,5 s de la anterior), y la
    /// respuesta cuando llegue. En pantalla «Pensando…» y, pasados 8 s, «Sigo en eso…». Juan, 24-nov-2026: «el tap tap sí me
    /// gustaba… lo que me preocupa es no saber si Alma está trabajando o se quedó frenada».
    private func empezarEspera() {
        pararEspera()
        esperaDesde = finHabla ?? Date(); trabajando = false; esperasDichas = 0; esperaUltimaEn = nil; almaHablaHasta = nil
        ponerPantalla(.pensando)
        relojEspera = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.vivo, self.pensando else { return }
            self.ponerPantalla(VozFluidaReglas.pantalla(pensando: true, desde: self.esperaDesde, ahora: Date()))
            guard VozFluidaReglas.tocaEspera(desde: self.esperaDesde, ahora: Date(), dichas: self.esperasDichas, ultima: self.esperaUltimaEn, juanVoz: self.ultimaVoz) else { return }
            // Una sola voz: en la híbrida, solo las frases que ya están guardadas con la voz de Alma (si no hay, el tecleo sigue).
            let hib = self.hibrida && self.hibridaSigue, guardadas = self.fijas
            let vale: (String) -> Bool = { f in !hib || guardadas[VozHibridaReglas.clave(f)] != nil }
            if let f = VozFluidaReglas.elegirEspera(dichas: self.esperasDichas, recientes: self.recientesEspera, semilla: Int(Date().timeIntervalSince1970 * 10), vale: vale) {
                self.decirEspera(f)
            } else {
                self.esperasDichas += 1
                self.paso?("Frase de espera: ninguna guardada con la voz de Alma todavía; no suena otra voz")
            }
        }
        relojTecleo = Timer.scheduledTimer(withTimeInterval: VozFluidaReglas.tecleoCada, repeats: true) { [weak self] _ in
            guard let self, self.vivo, self.trabajoId == nil,   // con la música de espera, sin tecleo
                  VozFluidaReglas.tocaTecleo(encendido: VocesLocales.shared.tecleo, pensando: self.pensando, trabajando: self.trabajando, desde: self.esperaDesde, ahora: Date(), almaHablaHasta: self.almaHablaHasta,
                                             juanVoz: self.ultimaVoz) else { return }   // nunca encima de Juan (Paciente)
            self.teclas &+= 1
            self.emitir(["type": "audio", "audio_event": ["audio_base_64": VozFluidaReglas.tecleo(semilla: self.teclas, hz: self.hz).base64EncodedString()]])
        }
    }

    /// Alma se pone a trabajar (la secretaria): VozNativa lo cuenta como una herramienta y la música de espera entra a los
    /// 2,5 s (CoroReglas.trabajoLocal). Solo una a la vez.
    private func empezarTrabajo() {
        guard trabajoId == nil else { return }
        trabajos += 1; let id = CoroReglas.idTrabajoLocal(trabajos); trabajoId = id
        paso?("Música de espera: Alma se puso a trabajar")
        emitir(["type": "agent_tool_request", "agent_tool_request": ["tool_call_id": id, "tool_name": CoroReglas.trabajoLocal]])
    }

    /// Llegó la respuesta: la música sale suave.
    private func terminarTrabajo() {
        guard let id = trabajoId else { return }
        trabajoId = nil
        emitir(["type": "agent_tool_response", "agent_tool_response": ["tool_call_id": id, "tool_name": CoroReglas.trabajoLocal]])
    }

    private func pararEspera() {
        relojEspera?.invalidate(); relojEspera = nil
        relojTecleo?.invalidate(); relojTecleo = nil
        ponerPantalla(nil)
    }

    /// Lo que se ve en la pantalla de la llamada (VozNativa, evento «pensando»): solo cuando cambia.
    private func ponerPantalla(_ p: VozFluidaReglas.Pantalla?) {
        guard p != pantallaFase else { return }
        pantallaFase = p
        emitir(["type": "pensando", "fase": p?.rawValue ?? ""])
    }

    /// Una frase de espera (o el puente del Hub) mientras piensa: suena por la misma voz; la respuesta la corta si llega antes.
    /// Mientras suena, el tecleo calla.
    private func decirEspera(_ f: String) {
        esperasDichas += 1; esperaUltimaEn = Date(); ultimaEspera = f; recientesEspera = VozFluidaReglas.recordar(recientesEspera, f)
        let guardada = fijas[VozHibridaReglas.clave(f)]
        switch VozFluidaReglas.vozEspera(hibrida: hibrida && hibridaSigue, guardada: guardada != nil) {
        case .nada:   // Una sola voz (Juan, 2-dic-2026): sin su audio guardado, en la híbrida no la dice la voz local
            paso?("Frase de espera sin la voz de Alma guardada: no suena (una sola voz) · " + f)
            return
        case .guardada:
            if tramos.espera == nil, let h = finHabla { tramos.espera = Date().timeIntervalSince(h) }
            paso?("Frase de espera: " + f)
            let a = guardada ?? Data()   // la voz de Alma, guardada en el teléfono
            almaHablaHasta = Date().addingTimeInterval(ClaudioLocalReglas.duracion(a, hz: hz) + 0.3)
            for d in ClaudioLocalReglas.trozos(a) { emitir(["type": "audio", "audio_event": ["audio_base_64": d.base64EncodedString()]]) }
            return
        case .local:
            if tramos.espera == nil, let h = finHabla { tramos.espera = Date().timeIntervalSince(h) }
            paso?("Frase de espera: " + f)
        }
        almaHablaHasta = .distantFuture
        habla.decir(ClaudioLocalReglas.paraDecir(f), trozo: { [weak self] d in
            guard let self, self.vivo else { return }
            self.emitir(["type": "audio", "audio_event": ["audio_base_64": d.base64EncodedString()]])
        }, fin: { [weak self] in
            guard let self else { return }
            self.almaHablaHasta = max(self.habla.finCola ?? Date(), Date()).addingTimeInterval(0.3)
        })
    }

    /// La primera voz de la respuesta: cierra la medición del turno.
    private func primerAudio() {
        guard midiendo else { return }
        midiendo = false
        let ahora = Date()
        tramos.sintesis = ahora.timeIntervalSince(tFrase)
        tramos.total = finHabla.map { ahora.timeIntervalSince($0) }
        reportarTurno()
    }

    // MARK: - Pausa natural (VozFluidaReglas; lecciones de PersonaPlex, Juan 5-dic-2026)

    /// La respuesta de Alma, Claudio o Maricarmen: nunca antes del piso humano desde que Juan calló (hoy el turno ya tarda
    /// más, así que casi nunca espera) y, si es larga o una búsqueda, abre con una reacción corta («Mmm…», «A ver…») que la
    /// voz local dice primero. Nunca mientras Juan habla ni después de una frase de espera en este turno. Lo demás, como
    /// `decir` (o `decirHibrida`, que pone la voz de Alma).
    private func responder(_ loDeAhora: String, audio deHub: Data?, busqueda: Bool, hibrida usarHibrida: Bool = false, luego: (() -> Void)? = nil) {
        // Lo que contestó el pedido de antes va primero, en la misma frase (el audio del Hub no lo trae: se dice de nuevo).
        let t = conLoDeAntes(loDeAhora), audio = t == loDeAhora ? deHub : nil, usarHibrida = usarHibrida || (hibrida && t != loDeAhora)
        let on = VocesLocales.shared.pausaNatural, semilla = Int(Date().timeIntervalSince1970 * 10), ahora = Date()
        let reaccion = VozFluidaReglas.abreCon(respuesta: t, busqueda: busqueda, audioListo: audio != nil, esperasDichas: esperasDichas, juanVoz: ultimaVoz,
                                               ahora: ahora, recientes: recientesEspera, semilla: semilla, encendida: on)
        if let r = reaccion { recientesEspera = VozFluidaReglas.recordar(recientesEspera, r); paso?("Pausa natural: abre con «" + r + "»") }
        let frase = VozFluidaReglas.conReaccion(reaccion, t)
        let hablar = { [weak self] in
            guard let self else { return }
            if usarHibrida { self.decirHibrida(frase, audio: audio, luego: luego) } else { self.decir(frase, audio: audio, luego: luego) }
        }
        let espera = VozFluidaReglas.esperaNatural(desdeQueCallo: finHabla.map { ahora.timeIntervalSince($0) }, semilla: semilla, encendida: on)
        guard espera > 0 else { hablar(); return }
        paso?(String(format: "Pausa natural: espera %.2f s (piso humano)", espera))
        ocupadoHasta = .distantFuture
        let antes = dicho
        DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
            guard let self, self.vivo, !self.pensando, self.dicho == antes else { return }   // empezó otro turno: esta ya no
            hablar()
        }
    }

    // MARK: - Voz híbrida (Hub #1012, VozHibridaReglas)

    /// Dice la frase con la voz de Alma: la que trajo el Hub; si no vino (lo pensado antes, el saludo), la pide (2,5 s; 6 s si
    /// la voz neural aún no está en el teléfono, VozHibridaReglas.esperaFrase); si no llega o el Hub dijo que pare, con la voz
    /// local. `guardar` (el saludo): queda en el teléfono y la próxima llamada suena al instante (guardia 5-dic-2026).
    private func decirHibrida(_ t: String, audio: Data?, guardar: Bool = false, luego: (() -> Void)? = nil) {
        guard hibrida, audio == nil, hibridaSigue else { decir(t, audio: audio, luego: luego); return }
        let clave = VozHibridaReglas.clave(t), archivo = ClaudioLocal.carpetaHibrida.appendingPathComponent(VozHibridaReglas.archivo(t))
        if let a = fijas[clave] { decir(t, audio: a, luego: luego); return }
        if guardar, let a = try? Data(contentsOf: archivo), a.count >= 2 { fijas[clave] = a; decir(t, audio: a, luego: luego); return }
        ocupadoHasta = .distantFuture
        let espera = VozHibridaReglas.esperaFrase(conNeural: habla.conNeural)
        frasesHibridas([t], espera: espera) { [weak self] m in
            guard let self, self.vivo else { return }
            let a = m[clave]
            if a == nil { self.paso?(String(format: "Voz híbrida: la frase no llegó a tiempo (%.1f s); la dice la voz local", espera)) }
            if guardar, let a { self.fijas[clave] = a; try? a.write(to: archivo) }
            self.decir(t, audio: a, luego: luego)
        }
    }

    /// Donde quedan en el teléfono las frases con la voz de Alma (las fijas y el saludo).
    private static var carpetaHibrida: URL {
        let c = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("voz-hibrida", isDirectory: true)
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        return c
    }

    /// Pide frases con la voz de Alma (acción vozHibrida). listo(clave → PCM), en el hilo principal; vacío si no llegaron.
    private func frasesHibridas(_ l: [String], espera: TimeInterval, _ listo: @escaping ([String: Data]) -> Void) {
        guard hibridaSigue, Senal.shared.hayRed, let h = hubDatos() else { listo([:]); return }
        post(VozHibridaReglas.pedidoFrases(token: h.1, sesion: h.2, frases: l), a: h.0, timeout: espera) { [weak self] j, _ in
            if let self, j != nil, !VozHibridaReglas.sigue(j) { self.hibridaSigue = false }
            listo(VozHibridaReglas.frases(j))
        }
    }

    /// Las frases fijas (de espera y puentes) con la voz de Alma: las guardadas en el teléfono y, las que falten, una vez al Hub.
    private func cargarFijas(ronda: Int = 1) {
        let carpeta = ClaudioLocal.carpetaHibrida
        var faltan: [String] = []
        for f in VozHibridaReglas.fijas(espera: VozFluidaReglas.todasLasEsperas) {   // las tres listas: también el aviso (antes lo decía la voz local)
            if let d = try? Data(contentsOf: carpeta.appendingPathComponent(VozHibridaReglas.archivo(f))), d.count >= 2 { fijas[VozHibridaReglas.clave(f)] = d }
            else { faltan.append(f) }
        }
        guard !faltan.isEmpty else { return }
        frasesHibridas(faltan, espera: 25) { [weak self] m in
            guard let self else { return }
            for f in faltan { if let d = m[VozHibridaReglas.clave(f)] { self.fijas[VozHibridaReglas.clave(f)] = d; try? d.write(to: carpeta.appendingPathComponent(VozHibridaReglas.archivo(f))) } }
            self.paso?("Voz híbrida: \(m.count) de \(faltan.count) frases de espera con la voz de Alma, guardadas")
            // Las que no llegaron (el Hub corta a los 12 s o la respuesta tardó), otra ronda mientras sigue la llamada.
            if self.vivo, VozHibridaReglas.otraRonda(ronda: ronda, faltan: faltan.count - m.count, sigue: self.hibridaSigue) { self.cargarFijas(ronda: ronda + 1) }
        }
    }

    // MARK: - Hablar (su voz de ElevenLabs del Hub; si no llegó, Kokoro o la del iPhone)

    /// Dice la frase. Con el audio del Hub (su voz de ElevenLabs, PCM 16 kHz) lo suena tal cual; si no, con la voz del iPhone.
    /// El audio sale en trozos de `hz` (24 kHz con la voz del iPhone), como el del socket de ElevenLabs, y VozNativa lo suena en su reproductor (el
    /// halo late con la voz). Al terminar de sonar, vuelve a escuchar.
    private func decir(_ loDeAhora: String, audio deHub: Data? = nil, luego dado: (() -> Void)? = nil) {
        let t = conLoDeAntes(loDeAhora), audio = t == loDeAhora ? deHub : nil
        pregunto = JuntaVozReglas.pregunta(t)
        relojTecleo?.invalidate(); relojTecleo = nil   // Alma habla: el tecleo para
        ocupadoHasta = .distantFuture
        texto = ""; soltarPedido()
        dicho += 1; let mio = dicho
        // Lo de después corre una sola vez, aunque la frase se repita tras una interrupción (trasInterrupcion).
        let una = UnaVez(dado), luego: (() -> Void)? = dado == nil ? nil : { una.correr() }
        ultimaFrase = (t, audio, luego); empezoDecir = Date(); finVoz = nil; tFrase = Date()
        if hibrida, DespedidaUnica.esDespedida(t) { despedidas += 1 }   // Despedida única: se mide por llamada (Hub vozhibrida.js)
        // El texto sale con su voz (Juan, 4-dic-2026: «sí se mira el texto que ella pone, pero no se puede escuchar»): Kokoro
        // arma la oración entera antes del primer sonido; con el audio del Hub o en solo texto, sale ya.
        textoFrase.guardar(t)
        if ClaudioLocalReglas.textoAlMomento(conVoz: conVoz(), audioListo: audio != nil) { mostrarTexto() }
        // Duplex A: mientras habla, un dictado encima por si Juan la interrumpe (revisarHablando).
        encima = true; nuevoPedido()
        if let a = audio {
            habla.cancelar()   // una frase de espera que seguía armándose ya no suena
            primerAudio()
            for d in ClaudioLocalReglas.trozos(a) { emitir(["type": "audio", "audio_event": ["audio_base_64": d.base64EncodedString()]]) }
            let fin = Date().addingTimeInterval(ClaudioLocalReglas.duracion(a, hz: hz) + 0.45)
            ocupadoHasta = fin; finVoz = fin
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, fin.timeIntervalSinceNow)) { [weak self] in
                guard let self, self.vivo, self.dicho == mio else { return }
                luego?()
                self.trasHablar()
            }
            return
        }
        // Kokoro o la voz del iPhone, por frases (HablaPorFrases): sale en trozos de `hz` y VozNativa los pone en cola (la
        // primera frase suena mientras se arma la siguiente). Al terminar de entregar, suena hasta el fin de la cola; un
        // respiro y vuelve a escuchar.
        habla.decir(ClaudioLocalReglas.paraDecir(t), trozo: { [weak self] d in
            guard let self, self.vivo, self.dicho == mio else { return }
            self.primerAudio()
            self.mostrarTexto()   // el primer trozo: su texto sale ahora, junto con la voz
            self.emitir(["type": "audio", "audio_event": ["audio_base_64": d.base64EncodedString()]])
        }, fin: { [weak self] in
            guard let self, self.vivo, self.dicho == mio else { return }
            self.mostrarTexto()   // una frase sin voz (solo signos): su texto igual sale
            let fin = max(self.habla.finCola ?? Date(), Date()).addingTimeInterval(0.45)
            self.ocupadoHasta = fin; self.finVoz = fin
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, fin.timeIntervalSinceNow)) { [weak self] in
                guard let self, self.vivo, self.dicho == mio else { return }
                luego?()
                self.trasHablar()
            }
        })
    }

    private func conLoDeAntes(_ t: String) -> String {
        guard !delante.isEmpty else { return t }
        let d = delante; delante = ""
        return d + " " + t
    }

    /// Terminó de sonar (y no la interrumpieron): escucha con un dictado nuevo (el de encima pudo oír su eco). Si lo de
    /// después ocupó la voz (poner_voz) o ya piensa otra cosa, no.
    private func trasHablar() {
        encima = false
        guard !pensando, ocupadoHasta != .distantFuture else { return }
        soltarPedido(); nuevoPedido()
    }

    /// Suelta el dictado de ahora; lo que llegue tarde de él ya no cuenta (otra vuelta).
    private func soltarPedido() {
        vuelta += 1
        tarea?.cancel(); tarea = nil; pedido?.endAudio(); pedido = nil
    }

    private func emitir(_ e: [String: Any]) { alEvento?(e) }
    /// El GIF de la emoción (Hub gif.js; Juan, 5-dic-2026): la respuesta rápida y la secretaria lo traen a veces. Un solo
    /// lugar que lo emite; VozNativa lo pasa por mostrarGif, la misma función que el mostrar_gif de ElevenLabs.
    private func gif(_ g: VozFluidaReglas.Gif?) {
        guard let g, modo == .respaldo else { return }   // con Alma (no Claudio ni Maricarmen)
        emitir(["type": "gif", "idea": g.idea, "emocion": g.emocion])
    }

    /// El texto de la frase, una sola vez (ClaudioLocalReglas.TextoPendiente).
    private func mostrarTexto() {
        if let x = textoFrase.soltar() { emitir(["type": "agent_response", "agent_response_event": ["agent_response": x]]) }
    }
}

/// Un «después de hablar» que corre una sola vez (la frase repetida tras una interrupción comparte el mismo).
private final class UnaVez {
    private var accion: (() -> Void)?
    init(_ a: (() -> Void)?) { accion = a }
    func correr() { let a = accion; accion = nil; a?() }
}
