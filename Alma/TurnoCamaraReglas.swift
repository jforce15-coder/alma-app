import Foundation

/// **Turno de la cámara** (Juan, 26-dic-2026: «Al abrir Moments debería cerrarse automáticamente cualquier otra aplicación o
/// función que esté utilizándola»). La Cámara de Alma (Moments, Foto y Video) manda: mientras está abierta, «Alma te sigue»,
/// los Gestos con la mano y las páginas (la Sala) sueltan la cámara, y al cerrarla vuelven solas. Lógica pura, sin iOS: se
/// prueba sola en Pruebas/TurnoCamara (testflight.yml, «Probar el turno de la cámara»). La usa TurnoCamara.swift.
enum TurnoCamaraReglas {

    /// Por qué iOS pausó la cámara (AVCaptureSession.InterruptionReason, por su número).
    enum Motivo: Int {
        case otro = 0, fondo, sonido, ocupada, dosApps, calor

        init(_ n: Int?) { self = n.flatMap { Motivo(rawValue: $0) } ?? .otro }
    }

    /// Los segundos que espera cada intento de recuperar la cámara. Después, la persona toca el aviso.
    static let esperas = [0.4, 1.0, 2.0]

    /// Cuánto falta para volver a intentar (nil: ya no se intenta sola). Al fondo, con dos apps a la vista o con el teléfono
    /// caliente, iOS la devuelve cuando se puede: insistir no sirve.
    static func reintentar(_ m: Motivo, intento: Int) -> Double? {
        switch m {
        case .ocupada, .sonido, .otro: return esperas.indices.contains(intento) ? esperas[intento] : nil
        case .fondo, .dosApps, .calor: return nil
        }
    }

    /// Tocar el aviso sirve en los mismos casos en que sirve insistir.
    static func sePuedeTocar(_ m: Motivo) -> Bool { reintentar(m, intento: 0) != nil }

    /// Lo que se le dice a la persona (nil: nada, porque la app no está a la vista o se está arreglando sola).
    static func aviso(_ m: Motivo, intento: Int) -> String? {
        if reintentar(m, intento: intento) != nil { return "Recuperando la cámara…" }
        switch m {
        case .fondo: return nil
        case .calor: return "El teléfono está caliente. La cámara vuelve sola al enfriarse."
        case .dosApps: return "La cámara no funciona con dos apps a la vista. Abre Alma sola."
        case .ocupada, .sonido, .otro: return "No pude recuperar la cámara (motivo \(m.rawValue)). Toca aquí para intentar de nuevo."
        }
    }

    /// Quién tiene el turno. Cada Cámara abierta lo toma con su propia seña: si una se cierra tarde, no le quita el turno a
    /// la que acaba de abrir.
    struct Turno {
        private(set) var dueños: Set<UUID> = []
        var tomado: Bool { !dueños.isEmpty }
        /// true si cambió de libre a tomado.
        mutating func tomar(_ d: UUID) -> Bool { let antes = tomado; dueños.insert(d); return !antes }
        /// true si quedó libre.
        mutating func soltar(_ d: UUID) -> Bool { dueños.remove(d) != nil && !tomado }
    }
}
