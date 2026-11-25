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
    /// La frase dentro de la conversación: la que armó el Hub (hablar) o, si no vino, el aviso con «Ya tengo lo que me pediste».
    static func fraseEnConversacion(hablar: String, texto: String) -> String {
        let h = hablar.trimmingCharacters(in: .whitespacesAndNewlines)
        if !h.isEmpty { return h }
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Ya tengo lo que me pediste." : "Ya tengo lo que me pediste: " + t
    }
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
