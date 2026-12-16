import Foundation

/// Archivar en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md; Juan, 15-dic-2026: «Las tareas que
/// están orbitando cuando se resuelven… deberían de pasar al Island Bar con los 4 fantásticos. Entonces, pum, se va para
/// allá, como que se convierte en un destello y Alma se lo manda a los 4 fantásticos para que lo archiven»).
///
/// El vuelo y la isla los dibuja el inicio (Hub: AlmaIslaReglas.archivar y js/alma-isla.js, la isla de Los 4 dentro de la
/// app: una sola isla). Cuando el primer destello llega a la isla, la página avisa por el puente
///   { accion: "archivar", tareas: [{ nombre, tinte }], resto }
/// y el iPhone lo siente: un toque suave por cada destello (como mucho 3, en fila, y nunca más de 3 en un segundo: los
/// mismos números del Hub, ARCHIVAR.max, fila_ms y cada_ms). Lógica pura: la prueba Pruebas/Archivar.
enum ArchivarReglas {
    /// Como mucho cuántos destellos (y toques) por tanda.
    static let max = 3
    /// Segundos entre un destello y el siguiente (Hub ARCHIVAR.fila_ms = 90 ms del reloj de la roca, a la base de 0,6).
    static let fila = 0.15
    /// Nunca más de max toques en este tiempo (s).
    static let cada = 1.0
    /// La fuerza del primer toque (el «pum») y la de los que siguen.
    static let fuerte = 0.8
    static let suave = 0.5

    struct Tarea: Equatable {
        let nombre: String
        let tinte: String
    }
    struct Toque: Equatable {
        /// Segundos desde que llegó el aviso.
        let en: Double
        let fuerza: Double
    }

    /// Las tareas del mensaje: con nombre (una línea, con tope), como mucho max; el tinte solo si es un color #rgb o #rrggbb.
    static func tareas(_ d: [String: Any]) -> [Tarea] {
        guard let l = d["tareas"] as? [[String: Any]] else { return [] }
        return l.compactMap { t -> Tarea? in
            let n = String((t["nombre"] as? String ?? "").split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ").prefix(60))
            guard !n.isEmpty else { return nil }
            let c = t["tinte"] as? String ?? ""
            let ok = c.range(of: "^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$", options: .regularExpression) != nil
            return Tarea(nombre: n, tinte: ok ? c : "")
        }.prefix(max).map { $0 }
    }

    /// Los toques de una tanda de n destellos: uno por destello, en fila; si la tanda anterior fue hace menos de cada
    /// segundos, espera lo que falta (nunca más de max en un segundo).
    static func toques(_ n: Int, desdeUltima: Double) -> [Toque] {
        let k = Swift.max(0, Swift.min(max, n))
        guard k > 0 else { return [] }
        let espera = desdeUltima.isFinite ? Swift.max(0, cada - desdeUltima) : 0
        return (0..<k).map { Toque(en: espera + Double($0) * fila, fuerza: $0 == 0 ? fuerte : suave) }
    }
}
