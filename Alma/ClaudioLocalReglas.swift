import Foundation

/// Claudio local (Hub #629; Juan, 16-nov-2026: «que la voz de Claudio sea local para no consumir créditos en sesiones
/// extensas de trabajo»). Lógica pura, con sus pruebas en Pruebas/ClaudioLocal. Lo que toca iOS está en ClaudioLocal.swift.
/// · Cuándo terminó de hablar Juan (el dictado no avisa): tras una pausa corta sin cambios en lo que oyó; más larga si la
///   frase quedó colgando («… y», «… que»), y con un tope para no esperar para siempre.
/// · Lo que se manda al Hub (acción claudioLocal): lo último que se dijo, corto.
/// · La voz: LA MISMA de Claudio en ElevenLabs (Hub #636; Juan, 17-nov-2026: «mantener la voz igual a la que usábamos antes
///   con ElevenLabs, sin bajar el nivel»). El Hub manda cada frase ya dicha con su voz (audio PCM 16 kHz, como la llamada).
/// · Si no llega audio (ElevenLabs falló o el Hub dice motor «iphone»), la voz del iPhone que más se parece: de hombre, en el
///   primer idioma que haya, la de mejor calidad; los ajustes vienen del Hub (voz_local) y se cambian sin otra versión.
/// · Que suene natural (Hub #687; Juan, 17-nov-2026: «que la voz suene natural otra vez»): la voz del iPhone ya no se
///   aplana a 16 kHz como la de una llamada de ElevenLabs (sonaba de teléfono, sin las eses); sale a 24 kHz. Y una voz
///   mejorada o premium va antes que una normal («compacta», la más robótica) aunque sea de otro país.
enum ClaudioLocalReglas {
    /// El cierre de la conversación con Claudio local para la traza de voz del Hub (evento «claudio_fin», Hub #1543).
    /// Sin textos de la plática: solo segundos, turnos y el motivo corto.
    static func registroFin(token: String, sesion: String, segundos: TimeInterval, turnos: Int, motivo: String) -> [String: Any] {
        ["hub": 1, "action": "vozLocal", "app": "alma", "token": token, "session": sesion, "evento": "claudio_fin",
         "seg": Int(max(0, min(14400, segundos)).rounded()), "turnos": max(0, min(500, turnos)), "motivo": String(motivo.prefix(60))]
    }


    // MARK: - Solo voz local (Juan, 19-nov-2026: «Claudio y Maricarmen solo deben trabajar con voz local»)

    /// Qué falta para hablar con Claudio local, en una frase para que Alma se la diga a Juan; nil si está listo.
    /// Sin Claudio local la app ya NO abre el agente de Claudio en ElevenLabs: sigue Alma.
    static func falta(local: Bool, conv: String?, permiso: Bool, disponible: Bool) -> String? {
        if !local || !(conv ?? "").hasPrefix("conv_local_") { return "Claudio local está apagado en el Hub (CLAUDIO_LOCAL), y Claudio solo habla con voz local." }
        if !permiso { return "Para hablar con Claudio falta el permiso del dictado: Ajustes del iPhone, Alma, Reconocimiento de voz." }
        if !disponible { return "El dictado del iPhone no está disponible ahora, así que Claudio no puede hablar. Probemos en un rato." }
        return nil
    }

    // MARK: - Fin de la frase

    /// Segundos de silencio (sin cambios en lo que oye el dictado) que cierran la frase; si la frase queda colgando, más.
    /// Paciente (Juan, 26-nov-2026: «interrumpe constantemente y no deja terminar la idea… dice estoy en eso o comienza a
    /// trabajar sin que el usuario haya terminado»): 1,1 → 1,6 s; colgando 2 → 3 s; el tope de una frase, 25 → 60 s.
    /// Más paciente (Juan, 3-dic-2026: «a veces no me deja terminar, el tiempo de las pausas aún es demasiado corto»):
    /// 1,6 → 2,1 s; colgando 3 → 3,8 s.
    static let pausa = 2.1, pausaColgando = 3.8, tope = 60.0
    static let colgantes: Set<String> = ["y", "o", "que", "pero", "de", "del", "con", "para", "por", "en", "a", "al", "el", "la", "los", "las", "un", "una", "como", "porque", "si", "cuando", "mmm", "este", "entonces", "eh", "ehh", "em", "pues", "bueno", "mi", "tu", "su", "sus", "mis", "tambien", "ademas"]

    static func pausa(para texto: String) -> Double {
        let ultima = AgenteVoz.normal(texto).split(separator: " ").last.map(String.init) ?? ""
        return colgantes.contains(ultima) ? pausaColgando : pausa
    }
    /// ¿Ya terminó? Solo con algo dicho: a la pausa sin cambios, o al tope desde que empezó a hablar.
    static func termino(texto: String, ultimoCambio: Date, empezo: Date, ahora: Date) -> Bool {
        guard !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if ahora.timeIntervalSince(empezo) >= tope { return true }
        return ahora.timeIntervalSince(ultimoCambio) >= pausa(para: texto)
    }

    // MARK: - Fin de la frase por el sonido (Juan, 19-nov-2026: «estamos tardando mucho en la transcripción»)

    /// El dictado escribe con atraso (medio segundo o más): la pausa se cuenta desde la última vez que el micrófono oyó voz.
    /// Paciente (26-nov-2026): la pausa que cierra la frase depende de lo que lleva dicho. Una orden corta («¿qué hora es?»)
    /// va rápido; una instrucción larga (Juan piensa entre ideas) espera más; colgando («… y», «… para»), más todavía.
    /// Antes era 0,7 s para todo y cortaba a Juan a media idea. 3-dic-2026 («aún es demasiado corto»): corta 1,1 → 1,3 s,
    /// normal 1,5 → 2 s, larga 2 → 2,6 s, colgando 2,6 → 3,5 s.
    static let pausaVozCorta = 1.3, pausaVoz = 2.0, pausaVozLarga = 2.6, pausaVozColgando = 3.5, textoQuieto = 0.3
    /// Corta: hasta `palabrasCorta` palabras. Larga: desde `palabrasLarga` palabras o `hablandoLarga` s hablando.
    static let palabrasCorta = 3, palabrasLarga = 10, hablandoLarga: TimeInterval = 4
    /// Al cerrar, el dictado termina de escribir lo último que oyó (endAudio); se espera su texto final como mucho esto.
    /// Voz local fluida (24-nov-2026): de 0,6 a 0,35 s; el texto parcial ya está escrito y el final solo pone los signos.
    static let esperaFinal = 0.35
    /// Un ruido que no se va (el micrófono «oye voz» sin parar) no deja la frase abierta para siempre: con el texto quieto
    /// este tiempo, va igual.
    static let pausaColgandoMax = 6.0   // por encima de pausaVozColgando
    /// Cuántas veces por frase se sigue escuchando la misma frase cuando el dictado la cierra solo (antes 2, solo colgando).
    static let maxSeguidas = 6

    /// La pausa que cierra esta frase. hablando: segundos desde que empezó la frase hasta la última voz oída.
    static func pausaVoz(para texto: String, hablando: TimeInterval = 0) -> Double {
        if colgando(texto) { return pausaVozColgando }
        let n = AgenteVoz.normal(texto).split(separator: " ").count
        if n >= palabrasLarga || hablando >= hablandoLarga { return pausaVozLarga }
        return n <= palabrasCorta ? pausaVozCorta : pausaVoz
    }

    /// ¿Ya terminó? Con voz oída en esta frase manda el sonido: callado la pausa de esta frase (`pausaVoz(para:hablando:)`)
    /// y el texto quieto `textoQuieto`. El texto quieto solo ya NO la cierra mientras Juan siga sonando (un «eeeh», una
    /// palabra que el dictado aún no escribe): solo con un ruido que no se va (`pausaColgandoMax`) o al tope.
    /// Sin voz oída (micrófono muy bajito), manda la regla del texto (`termino` de 4 datos).
    static func termino(texto: String, ultimoCambio: Date, empezo: Date, ultimaVoz: Date?, ahora: Date) -> Bool {
        guard !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        // La voz tiene que ser de esta frase (de cuando empezó a escribirse, con su atraso), no un ruido de antes.
        guard let v = ultimaVoz.flatMap({ $0 >= empezo.addingTimeInterval(-1) ? $0 : nil }) else {
            return termino(texto: texto, ultimoCambio: ultimoCambio, empezo: empezo, ahora: ahora)
        }
        if ahora.timeIntervalSince(empezo) >= tope { return true }
        if ahora.timeIntervalSince(ultimoCambio) >= pausaColgandoMax { return true }
        let p = pausaVoz(para: texto, hablando: v.timeIntervalSince(empezo))
        return ahora.timeIntervalSince(v) >= p && ahora.timeIntervalSince(ultimoCambio) >= textoQuieto
    }

    /// ¿La frase quedó colgando? Termina en una palabra que la deja abierta («… para», «… que», «… y»).
    static func colgando(_ texto: String) -> Bool { pausa(para: texto) == pausaColgando }

    /// El dictado cerró la frase por su cuenta (resultado final o se cansó) y no fue la app: si Juan no ha callado lo que
    /// pide esta frase y no pasó el tope, se sigue escuchando la MISMA frase (lo dicho queda y se le suma lo nuevo).
    /// Paciente (26-nov-2026): ya no solo colgando; el dictado de Apple cierra solo en pausas cortas de frases completas.
    static func seguir(texto: String, empezo: Date, ultimaVoz: Date?, ahora: Date) -> Bool {
        guard ahora.timeIntervalSince(empezo) < tope else { return false }
        guard let v = ultimaVoz else { return colgando(texto) }   // sin voz oída (micrófono bajito): solo si quedó colgando
        return ahora.timeIntervalSince(v) < pausaVoz(para: texto, hablando: v.timeIntervalSince(empezo))
    }

    /// Lo que ya se dijo más lo que escribe el dictado nuevo de la misma frase.
    static func unir(_ previo: String, _ nuevo: String) -> String {
        let a = previo.trimmingCharacters(in: .whitespacesAndNewlines), b = nuevo.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        // El dictado anterior pudo cerrar con punto: la frase sigue.
        var x = a
        while let u = x.last, ".…".contains(u) { x.removeLast() }
        return x + " " + b
    }

    // MARK: - El dictado que vuelve a empezar tras una pausa (Juan, 4-dic-2026: «no se sabe dónde se quedó, si escuchó»)

    /// En la llamada del 4-dic Juan habló ~25 s y a Alma le llegaron 13 palabras, solo el final («Pieza o si hay alguien que
    /// la tenía programada…»): el dictado de iOS, tras una pausa, a veces vuelve a empezar su texto en el mismo pedido y lo de
    /// antes desaparecía. ¿Este texto nuevo es un reinicio y no una corrección? Lo es si empieza distinto que el anterior y,
    /// además, el anterior cerró su tramo (iOS lo marca) o el nuevo es mucho más corto (la mitad o menos de 3 palabras o más).
    static func esReinicio(anterior: String, nuevo: String, tramoCerrado: Bool = false) -> Bool {
        let a = AgenteVoz.normal(anterior).split(separator: " "), n = AgenteVoz.normal(nuevo).split(separator: " ")
        guard let pa = a.first, let pn = n.first, pa != pn else { return false }
        return tramoCerrado || (a.count >= 3 && n.count * 2 <= a.count)
    }

    /// Lo ya confirmado de este pedido: si el dictado volvió a empezar, lo que tenía escrito se queda.
    static func acumular(confirmado: String, anterior: String, nuevo: String, tramoCerrado: Bool = false) -> String {
        esReinicio(anterior: anterior, nuevo: nuevo, tramoCerrado: tramoCerrado) ? unir(confirmado, anterior) : confirmado
    }

    /// ¿Este mensaje lo dijo o escribió Juan? Los que arma la app para Alma («(Terminé de hablar…)», el recordatorio, un
    /// aviso) van entre paréntesis: esos no se juntan con lo que Juan siga diciendo.
    static func deJuan(_ t: String) -> Bool {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return !x.isEmpty && !x.hasPrefix("(")
    }

    /// ¿Este trozo del micrófono es voz? Más fuerte que 3 veces el ruido de fondo (y nunca por debajo de 0,02; la limpieza
    /// de voz lleva la voz a 0,08).
    static let vozMinima: Float = 0.02, margenVoz: Float = 3
    static func esVoz(rms: Float, piso: Float) -> Bool { rms > max(vozMinima, piso * margenVoz) }
    /// El ruido de fondo: baja rápido a lo más callado y sube despacio (una voz larga no lo vuelve ruido).
    static func piso(_ p: Float, rms: Float) -> Float { rms < p ? p * 0.9 + rms * 0.1 : p * 0.998 + rms * 0.002 }

    // MARK: - Lo que se manda al Hub

    struct Turno: Equatable { let deClaudio: Bool; let texto: String }
    static let maxTurnos = 14, maxLetras = 600

    static func sumar(_ h: [Turno], _ t: Turno) -> [Turno] {
        let x = t.texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !x.isEmpty else { return h }
        return Array((h + [Turno(deClaudio: t.deClaudio, texto: String(x.prefix(maxLetras)))]).suffix(maxTurnos))
    }
    static func pedido(token: String, sesion: String, conv: String, texto: String, historial: [Turno]) -> [String: Any] {
        ["hub": 1, "action": "claudioLocal", "token": token, "session": sesion, "conv_id": conv,
         "texto": String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1500)),
         "historial": historial.map { ["de": $0.deClaudio ? "claudio" : "juan", "texto": $0.texto] }]
    }

    /// Lo que se hace con la respuesta del Hub. Sin respuesta (o sin frase), una frase para no quedarse en silencio.
    static let repite = "Perdón, no me llegó la respuesta. ¿Me lo repites?"
    /// poner: lo que pidió poner_voz (Hub #779: voz, enlace, frase); suena después de su frase (PonerVoz.swift).
    struct Respuesta: Equatable { let hablar: String; let volver: Bool; let herramientas: [String]; var audio: Data? = nil; var poner: [String: String]? = nil }
    static func respuesta(_ j: [String: Any]?) -> Respuesta {
        let h = (j?["hablar"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Respuesta(hablar: h.isEmpty ? repite : h, volver: (j?["volver"] as? Bool) == true,
                         herramientas: (j?["herramientas"] as? [String] ?? []).filter { $0.hasPrefix("claudio_") },
                         audio: h.isEmpty ? nil : audio(j),   // sin frase, «¿me lo repites?» va con la voz del iPhone
                         poner: poner(j?["poner"]))
    }
    static func poner(_ x: Any?) -> [String: String]? {
        guard let d = x as? [String: Any] else { return nil }
        var o: [String: String] = [:]
        for k in ["voz", "enlace", "frase"] { if let v = d[k] as? String { o[k] = String(v.prefix(400)) } }
        return o
    }

    // MARK: - La voz de ElevenLabs (del Hub)

    static let hz = 16000
    /// A cuántos hz suena la conversación local. La voz del iPhone, a 24 kHz (Hub #687: a 16 kHz perdía claridad y sonaba
    /// de teléfono). Solo si el Hub manda su voz de ElevenLabs (motor «elevenlabs», siempre a 16 kHz) se queda en 16 kHz.
    static let hzIphone = 24000
    static func hzSalida(_ vozLocal: [String: Any]?) -> Int { (vozLocal?["motor"] as? String) == "elevenlabs" ? hz : hzIphone }
    /// El audio que manda el Hub con la voz de Claudio: PCM 16 bits a 16 kHz en base64 (audio + hz). Otro formato, roto o
    /// vacío: nada (se dice con la voz del iPhone).
    static func audio(_ d: [String: Any]?) -> Data? {
        guard let b = d?["audio"] as? String, !b.isEmpty, (d?["hz"] as? NSNumber)?.intValue == hz,
              let a = Data(base64Encoded: b), a.count >= 2 else { return nil }
        return a.count % 2 == 0 ? a : a.dropLast()
    }
    /// En trozos de un cuarto de segundo (como llegan del socket de ElevenLabs), para que el halo lata con la voz.
    static func trozos(_ a: Data, bytes: Int = 8000) -> [Data] {
        stride(from: 0, to: a.count, by: bytes).map { a.subdata(in: a.index(a.startIndex, offsetBy: $0)..<a.index(a.startIndex, offsetBy: min(a.count, $0 + bytes))) }
    }
    /// Cuánto suena (segundos).
    static func duracion(_ a: Data, hz: Int = hz) -> Double { Double(a.count / 2) / Double(max(1, hz)) }

    // El tecleo mientras piensa (Hub #651) vive en VozFluidaReglas (Juan, 24-nov-2026: se quitó por la mañana y volvió por
    // la tarde, «el tap tap sí me gustaba»): suave, espaciado con las frases de espera y con su interruptor.

    /// Lo que se anota de cada turno: el total y, si el Hub lo manda, cuánto fue de la IA y cuánto de la voz.
    static func tiempos(total: Double, _ j: [String: Any]?) -> String {
        var t = String(format: "Claudio local contestó en %.1f s", total)
        if let ia = (j?["ms_ia"] as? NSNumber)?.doubleValue, let voz = (j?["ms_voz"] as? NSNumber)?.doubleValue {
            t += String(format: " (IA %.1f s · voz %.1f s · lo demás %.1f s)", ia / 1000, voz / 1000, max(0, total - (ia + voz) / 1000))
        }
        return t
    }

    // MARK: - Lo que dice la voz del iPhone

    /// Lo que la voz del iPhone leería raro: etiquetas de emoción ([warm]), markdown, enlaces y viñetas.
    static func paraDecir(_ t: String) -> String {
        var s = t
        for (patron, por) in [(#"\[[^\]\n]{1,40}\]"#, ""), (#"https?://\S+"#, ""), (#"[*_`#>|~]"#, ""), (#"(?m)^\s*(?:[-•·]|\d+[.)])\s+"#, ""), (#"\s{2,}"#, " ")] {
            s = s.replacingOccurrences(of: patron, with: por, options: .regularExpression)
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Los ajustes de la voz (voz_local del Hub), con límites. Sin ellos, los de fábrica (los mismos que el Hub).
    struct Ajustes: Equatable {
        var idiomas = ["es-MX", "es-US", "es-419", "es-ES"]
        var hombre = true
        var velocidad: Float = 0.5   // la de fábrica del iPhone (AVSpeechUtteranceDefaultSpeechRate)
        var tono: Float = 1          // el natural de la voz: cambiarlo la hace sonar procesada (Hub #687; antes 0.92)
        var volumen: Float = 1
        init() {}
        init(_ d: [String: Any]?) {
            guard let d else { return }
            let n = { (k: String, a: Float, b: Float, x: Float) -> Float in ((d[k] as? NSNumber)?.floatValue).map { min(b, max(a, $0)) } ?? x }
            velocidad = n("velocidad", 0.3, 0.65, velocidad); tono = n("tono", 0.6, 1.4, tono); volumen = n("volumen", 0.2, 1, volumen)
            if let l = d["idiomas"] as? [String] { let ok = l.filter { $0.hasPrefix("es") }; if !ok.isEmpty { idiomas = Array(ok.prefix(5)) } }
            if let g = d["genero"] as? String { hombre = g != "mujer" }
        }
    }

    /// Una voz instalada en el iPhone, sin iOS (para elegir con pruebas).
    struct Voz: Equatable {
        let id: String, idioma: String, hombre: Bool
        let calidad: Int   // 0 premium · 1 mejorada · 2 normal
        let rara: Bool     // de novedad (robot, burbujas) o la Voz personal de alguien: nunca
    }
    /// La que más se parece a Claudio: del género pedido y en el primer idioma que haya; dentro del idioma, la mejor calidad.
    /// Una normal («compacta», la más robótica) solo si no hay ninguna mejorada o premium en español (Hub #687: suena más
    /// natural una mejorada de España que una compacta de México).
    /// Si no hay del género pedido, la mejor en español (mejor una voz que ninguna).
    static func elegir(_ voces: [Voz], _ a: Ajustes) -> Voz? {
        func puntos(_ v: Voz, genero: Bool) -> Int? {
            guard !v.rara, let i = a.idiomas.firstIndex(of: v.idioma) else { return nil }
            if genero && v.hombre != a.hombre { return nil }
            return (v.calidad >= 2 ? 1000 : 0) + i * 10 + v.calidad
        }
        let mejor = { (g: Bool) in voces.compactMap { v in puntos(v, genero: g).map { (v, $0) } }.min(by: { $0.1 < $1.1 })?.0 }
        return mejor(true) ?? mejor(false)
    }

    // MARK: - El texto sale con la voz (Juan, 4-dic-2026)

    /// Juan, 4-dic-2026, con audífonos: «Los primeros segundos de cuando Alma habla no se escuchan. Empieza, sí se mira el
    /// texto que ella pone, pero no se puede escuchar». Con la voz local o híbrida, el texto de la frase salía al empezar a
    /// armar la voz y Kokoro entrega la oración entera al terminarla: ese día el primer sonido llegó 5 a 10 s después del
    /// texto (registro de tiempos del Hub, «sintesis»). Ahora el texto sale con el primer trozo de su voz; si la frase ya
    /// trae su audio (la voz de Alma del Hub) o la llamada va en solo texto (Juan lee, no escucha), sale al momento.
    static func textoAlMomento(conVoz: Bool, audioListo: Bool) -> Bool { !conVoz || audioListo }

    /// El texto de la frase que espera su voz. Sale una sola vez: con el primer trozo de voz o, si la frase no tuvo voz
    /// (solo signos), al terminar. Una frase nueva reemplaza a la que no llegó a sonar: lo que no sonó no se ve.
    struct TextoPendiente {
        private(set) var texto: String?
        mutating func guardar(_ t: String) { texto = t }
        mutating func soltar() -> String? { defer { texto = nil }; return texto }
    }
}
