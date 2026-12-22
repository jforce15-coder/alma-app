import Foundation

/// Cuándo puede Alma decir un aviso en voz alta (Juan, 25-nov-2026: «Alma solo puede notificar cuando está en modo
/// conferencia o modo calle, y debe notificar después de una interacción o de un periodo de silencio. En modo conferencia
/// debe esperar respuesta; en modo calle solo da las notificaciones, sin esperar respuesta.»).
/// Lógica pura (sin iOS), con sus pruebas en Pruebas/MomentoAviso. ModoCalle.procesarAvisos la usa:
///   · Dónde: solo en el Modo calle o en conferencia. Con la app abierta (sin esos modos) o en segundo plano, nunca voz:
///     queda la notificación del teléfono y su tarjeta en Pendientes (el Hub lo guarda «por decir» para cuando sí).
///   · Cuándo: nunca encima de alguien. Justo al terminar una interacción con Alma (si nadie volvió a hablar), o tras
///     `silencio` segundos sin voz. El tiempo lo manda el Hub (`aviso_silencio_s`, propiedad AVISO_SILENCIO_S); sin él, 30 s.
///   · Cómo: en conferencia lo dice y espera respuesta; en el Modo calle lo dice y sigue (sin escuchar ni recordarlo).
enum MomentoAviso {
    /// De fábrica (Juan, 25-nov-2026): 30 s de silencio. El Hub lo puede cambiar (entre 5 y 300 s).
    static let silencioDeFabrica: TimeInterval = 30
    /// Lo que mandó el Hub en vozAvisos (aviso_silencio_s); nil = de fábrica.
    static var silencioHub: TimeInterval?
    static var silencio: TimeInterval { silencioHub ?? silencioDeFabrica }
    /// «Justo al terminar» una interacción: hasta estos segundos después.
    static let ventanaFin: TimeInterval = 8
    /// La voz que se oye apenas termina Alma (su eco, la señal de salida) no cuenta como alguien hablando.
    static let eco: TimeInterval = 1.5

    enum Donde: Equatable { case calle, conferencia, ninguno }

    static func donde(calle: Bool, conferencia: Bool) -> Donde { calle ? .calle : conferencia ? .conferencia : .ninguno }

    /// ¿Se puede hablar aquí? Solo en el Modo calle o en conferencia.
    static func puedeHablar(calle: Bool, conferencia: Bool) -> Bool { donde(calle: calle, conferencia: conferencia) != .ninguno }

    /// Segundos que faltan para poder decirlo (0 = ya). `ultimaVoz`: la última vez que se oyó a alguien; `finInteraccion`:
    /// cuándo terminó la última interacción con Alma.
    static func falta(ahora: Date, ultimaVoz: Date?, finInteraccion: Date?, silencio s: TimeInterval = silencio) -> TimeInterval {
        if let f = finInteraccion, ahora.timeIntervalSince(f) >= 0, ahora.timeIntervalSince(f) <= ventanaFin,
           (ultimaVoz ?? .distantPast) <= f.addingTimeInterval(eco) { return 0 }
        guard let v = ultimaVoz, v <= ahora else { return 0 }
        return max(0, s - ahora.timeIntervalSince(v))
    }

    /// ¿Espera la respuesta de Juan después de decirlo? Solo en conferencia.
    static func esperaRespuesta(_ d: Donde) -> Bool { d == .conferencia }

    // MARK: - Revisando un aviso (Juan, 22-dic-2026; Hub Decisión 150)
    /// «Deberíamos ponerle mute a las notificaciones de voz mientras la persona está revisando esa notificación». Al tocarla,
    /// los avisos hablados esperan en su fila (no se pierden) hasta que la página diga que terminó. La página avisa cada 8 s
    /// que sigue ahí (SADestino.revisar); si deja de avisar (se cerró, cambió de página) o Alma se va atrás, vuelven solos.
    static let alTocar: TimeInterval = 60   // mientras el inicio abre y dice algo
    static let latido: TimeInterval = 25
    static func revisando(hasta: Date?, ahora: Date, alFrente: Bool) -> Bool {
        guard alFrente, let h = hasta else { return false }
        return ahora < h
    }

    // MARK: - Dentro de la conversación (Juan, 25-nov-2026: «me decía que estaba en eso, pero jamás me dio una respuesta»)
    /// El 25-nov la conferencia con la voz local siguió abierta 9 min: lo que terminó en segundo plano llegó como aviso, pero
    /// la app no preguntaba por avisos con la llamada abierta y, si llegaban, esperaba a que la voz quedara libre (al colgar).
    /// Ahora, con la conversación de la voz local abierta (ClaudioLocal), lo que terminó en segundo plano se dice ahí mismo,
    /// en el primer silencio de los dos (ni Juan a media frase ni Alma hablando o pensando): sin colgar ni esperar 30 s.
    /// Lo que no es resultado de un pedido sigue esperando como siempre.
    static func enConversacion(resultado: Bool, donde: Donde, conversacionLocal: Bool, quieta: Bool) -> Bool {
        resultado && donde != .ninguno && conversacionLocal && quieta
    }
    /// La frase dentro de la conversación: la que armó el Hub (hablar) o, si no vino, la respuesta lista (fraseResultado).
    static func fraseEnConversacion(hablar: String, texto: String) -> String {
        let h = hablar.trimmingCharacters(in: .whitespacesAndNewlines)
        return h.isEmpty ? fraseResultado(texto) : h
    }

    // MARK: - La respuesta lista (Juan, 27-nov-2026: «cuando esté listo… Alma simplemente dice la respuesta. No pregunta si
    // quieres que lo revisemos»)
    /// Lo que terminó en segundo plano se dice como respuesta, empezando por el resultado: «Listo: …», nunca «¿Quieres que te
    /// cuente?». La frase completa la arma el Hub (calle.js, avisoRespuestaDe_); esta es la de la app cuando el Hub no la mandó.
    static func fraseResultado(_ texto: String) -> String {
        var t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        while let r = t.range(of: "¿Quieres que te cuente?", options: [.caseInsensitive, .diacriticInsensitive]) { t.removeSubrange(r) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "Listo, ya terminé lo que me pediste." }
        if t.lowercased().hasPrefix("listo") { return t }
        if t.lowercased().hasPrefix("no pude") || t.lowercased().hasPrefix("no se pudo") { return t }   // si no se pudo, tal cual
        return "Listo: " + t
    }

    // MARK: - Nunca en una llamada (Juan, 27-nov-2026: «cuando estamos en una llamada activa, cualquier notificación de voz
    // debería posponerse hasta que se finalice la llamada y empiece el primer momento de silencio… Las notificaciones no
    // deben cortar la llamada»)
    /// La única puerta: ¿hay una llamada abierta? La de Alma (ElevenLabs, voz local, Claudio; conectando o hablando) o una de
    /// teléfono o WhatsApp (CallKit). Mientras tanto ningún aviso hace ruido: ni la voz de Alma, ni sonido, ni Siri (Siri le
    /// quita el audio a la llamada y iOS la corta), y la app no le dice al Hub que se duerme (así el Hub no manda push).
    /// Lo que llega espera: al colgar sale en el primer silencio (falta) o queda la notificación callada y Pendientes.
    /// Salvo en la llamada de ElevenLabs con Alma (3-dic-2026): ahí Alma lo dice dentro, en un silencio (dentroDeLaLlamada).
    static func enLlamada(alma: Bool, telefono: Bool) -> Bool { alma || telefono }
    /// ¿Puede sonar un aviso ahora (voz, sonido o Siri)? Nunca en una llamada.
    static func puedeSonar(enLlamada: Bool) -> Bool { !enLlamada }
    /// Mientras algo sigue por detrás de un turno de la conversación (el Hub contestó seguira), la app pregunta por avisos
    /// cada `prontoCada` s durante `prontoDura` s, no cada 45 s: la respuesta vuelve a la conversación en cuanto existe.
    static let prontoCada: TimeInterval = 8, prontoDura: TimeInterval = 300
    /// ¿Se pregunta por avisos? Con la voz libre, como siempre; con la conversación abierta, solo si es la voz local (puede
    /// decirlo ahí; con ElevenLabs el aviso se perdería de la cola sin poder decirse).
    /// `llamadaAlma`: la llamada de ElevenLabs con Alma donde el aviso se dice dentro (dentroDeLaLlamada, 3-dic-2026).
    static func buscaAvisos(vozLibre: Bool, hablando: Bool, conversacionLocal: Bool, llamadaAlma: Bool = false) -> Bool {
        vozLibre || (hablando && (conversacionLocal || llamadaAlma))
    }

    // MARK: - Dentro de la llamada de Alma (Juan, 3-dic-2026: «Las notificaciones no deben ir encima de una llamada activa de
    // Alma. La voz sale del mismo canal: si hay una llamada activa, espera a un silencio para dar la notificación en la llamada
    // y no como un audio independiente»)
    /// Con una llamada de ElevenLabs con Alma abierta (en el Modo calle o en conferencia), el aviso no suena aparte ni espera a
    /// colgar: en el primer silencio de los dos, la app le pasa el aviso a Alma por la misma conversación y ella lo dice con su
    /// voz. Con Claudio, con la voz local o de respaldo y en una llamada de teléfono o WhatsApp (CallKit), espera a colgar.
    static func dentroDeLaLlamada(donde: Donde, alma: Bool, eleven: Bool, telefono: Bool) -> Bool {
        donde != .ninguno && alma && eleven && !telefono
    }
    /// Alma terminó de sonar hace al menos esto (su eco y la colita del parlante).
    static let margenVozAlma: TimeInterval = 0.35
    /// Juan (o alguien) lleva al menos esto sin sonar.
    static let juanCalla: TimeInterval = 6
    /// Una herramienta contestó y Alma aún no dijo su resultado: el aviso espera hasta esto (Juan, 10-dic-2026).
    static let herramientaSinDecir: TimeInterval = 25
    /// Los tipos de aviso que se dicen una sola vez por llamada (Juan, 10-dic-2026: dos promesas vencidas del mismo caso).
    static let unoPorLlamada: Set<String> = ["promesa_vencida"]
    /// ¿Ya se dijo en esta llamada un aviso de este tipo (de los de uno por llamada)?
    static func yaHuboEnLlamada(tipo: String?, dichos: Set<String>) -> Bool {
        guard let t = tipo, unoPorLlamada.contains(t) else { return false }
        return dichos.contains(t)
    }
    /// Alma mandó su texto hace al menos esto: su audio puede venir detrás.
    static let respiroRespuesta: TimeInterval = 1
    /// Un turno de Juan más viejo que esto ya no espera respuesta (como LlamadaContinua.esperaMaxima).
    static let esperaJuan: TimeInterval = 45
    /// ¿Juan espera una respuesta? Su último turno llegó y Alma todavía no respondió ni usó una herramienta después.
    static func juanEsperaRespuesta(turno: Date?, respondio: Date?, ahora: Date) -> Bool {
        guard let t = turno, ahora.timeIntervalSince(t) <= esperaJuan else { return false }
        if let r = respondio, r >= t { return false }
        return true
    }
    /// Lo que se estaba hablando se cerró: Alma contestó lo último y pasaron al menos estos segundos sin que Juan siguiera
    /// (Juan, 4-dic-2026: «Alma lo debe meter orgánicamente en la llamada cuando se finalice lo que se está hablando»).
    static let cierreTurno: TimeInterval = 4
    /// ¿Es un silencio para decir el aviso en la llamada? Un solo canal de voz (Juan, 4-dic-2026: «la notificación no se
    /// sobreponga en la llamada, porque crea interferencia y hace que la llamada no fluya»). Nunca encima de nadie: Alma no
    /// habla (fin de su voz + 0,35 s, y su texto llegó hace 1 s o más), no corre una herramienta, no hay saludo y Juan no
    /// espera una respuesta. Y solo con lo que se hablaba ya cerrado:
    ///   · Alma dijo lo último: pasaron 4 s desde su voz (Juan pudo seguir) y Juan lleva 6 s o más callado (Juan, 10-dic-2026:
    ///     a los 128 s empezaba «Eh, ponme-» y a los 133 s entró el aviso; su frase puede seguir aunque se corte).
    ///   · Una herramienta contestó y Alma aún no dijo su resultado (hasta 25 s): espera (ese día Alma nunca dijo la ruta).
    ///   · Juan habló después de Alma y ella no ha contestado (un dictado con pausas, «eh…», o le habla a otra persona): la
    ///     plática sigue abierta. Antes bastaban 3 s de pausa y el aviso se metía a media frase (el 4-dic se pegó al pedido de
    ///     Juan). Ahora espera el silencio largo del momento del aviso (`silencio`, el del Hub; de fábrica 30 s).
    static func silencioEnLlamada(ahora: Date, finVozAlma: Date, respuestaAlma: Date?, vozJuan: Date?, herramienta: Bool, saludando: Bool,
                                  turnoJuan: Date?, respondio: Date?, silencio largo: TimeInterval = silencio,
                                  herramientaFin: Date? = nil) -> Bool {
        if herramienta || saludando { return false }
        if let f = herramientaFin, f > (respuestaAlma ?? .distantPast), ahora.timeIntervalSince(f) < herramientaSinDecir { return false }
        if ahora < finVozAlma.addingTimeInterval(margenVozAlma) { return false }
        if let r = respuestaAlma, ahora.timeIntervalSince(r) < respiroRespuesta { return false }
        if juanEsperaRespuesta(turno: turnoJuan, respondio: respondio, ahora: ahora) { return false }
        if let v = vozJuan, v > finVozAlma.addingTimeInterval(eco) { return ahora.timeIntervalSince(v) >= largo }   // la plática sigue abierta
        if let v = vozJuan, ahora.timeIntervalSince(v) < juanCalla { return false }
        return finVozAlma == .distantPast || ahora.timeIntervalSince(finVozAlma) >= cierreTurno
    }
    /// La marca del turno que manda la app: no es un pedido de Juan (la tarjeta del turno y la transcripción lo saltan).
    static let marcaLlamada = "(Aviso de la app, no lo dije yo"
    /// El turno que la app le pasa a Alma en la llamada: ella lo dice con su voz, corto, y sigue escuchando.
    static func mensajeEnLlamada(_ frase: String) -> String {
        let f = limpiarComillas(frase)
        return marcaLlamada + ": dímelo ahora en una o dos frases, sin preguntarme si quiero oírlo: «" + f + "». Luego sigue escuchando.)"
    }
    /// El aviso completo, de contexto, por si Juan pregunta más (no lo dice: solo lo sabe).
    static func contextoEnLlamada(_ texto: String) -> String {
        "AVISO DE LA APP (llegó durante la llamada; no es un pedido de Juan: no lo mezcles con lo que él pida ni lo pases como sus palabras): " + String(limpiarComillas(texto).prefix(600))
    }
    /// ¿Este turno lo mandó la app (un aviso), no Juan?
    static func esAvisoDeLaApp(_ t: String) -> Bool {
        t.trimmingCharacters(in: .whitespacesAndNewlines).range(of: marcaLlamada, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil
    }
    private static func limpiarComillas(_ t: String) -> String {
        t.replacingOccurrences(of: "«", with: "\"").replacingOccurrences(of: "»", with: "\"")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// El nivel de la voz de un aviso para la roca (Juan, 4-dic-2026: la voz de los avisos mueve a Alma, en llamada o fuera):
    /// de los decibeles del reproductor (RMS, 0 dB = tope) a las unidades de VozNativa.nivel (RMS × 6, entre 0 y 1). Bajo
    /// −60 dB o un valor inválido es silencio: la roca nunca se queda trabada.
    static func nivelDeVoz(db: Double) -> Double {
        guard db.isFinite, db > -60 else { return 0 }
        return min(1, max(0, pow(10, min(0, db) / 20) * 6))
    }

    /// El tiempo que mandó el Hub: entre 5 y 300 s; otra cosa, de fábrica.
    static func delHub(_ v: Any?) -> TimeInterval? {
        guard let n = (v as? NSNumber)?.doubleValue, n >= 5, n <= 300 else { return nil }
        return n
    }
}
