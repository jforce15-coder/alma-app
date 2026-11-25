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

    /// El tiempo que mandó el Hub: entre 5 y 300 s; otra cosa, de fábrica.
    static func delHub(_ v: Any?) -> TimeInterval? {
        guard let n = (v as? NSNumber)?.doubleValue, n >= 5, n <= 300 else { return nil }
        return n
    }
}
