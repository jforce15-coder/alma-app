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
    static func enLlamada(alma: Bool, telefono: Bool) -> Bool { alma || telefono }
    /// ¿Puede sonar un aviso ahora (voz, sonido o Siri)? Nunca en una llamada.
    static func puedeSonar(enLlamada: Bool) -> Bool { !enLlamada }
    /// Mientras algo sigue por detrás de un turno de la conversación (el Hub contestó seguira), la app pregunta por avisos
    /// cada `prontoCada` s durante `prontoDura` s, no cada 45 s: la respuesta vuelve a la conversación en cuanto existe.
    static let prontoCada: TimeInterval = 8, prontoDura: TimeInterval = 300
    /// ¿Se pregunta por avisos? Con la voz libre, como siempre; con la conversación abierta, solo si es la voz local (puede
    /// decirlo ahí; con ElevenLabs el aviso se perdería de la cola sin poder decirse).
    static func buscaAvisos(vozLibre: Bool, hablando: Bool, conversacionLocal: Bool) -> Bool {
        vozLibre || (hablando && conversacionLocal)
    }

    /// El tiempo que mandó el Hub: entre 5 y 300 s; otra cosa, de fábrica.
    static func delHub(_ v: Any?) -> TimeInterval? {
        guard let n = (v as? NSNumber)?.doubleValue, n >= 5, n <= 300 else { return nil }
        return n
    }
}
