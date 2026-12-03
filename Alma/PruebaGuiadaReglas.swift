import Foundation

/// Las reglas puras de la prueba guiada (PruebaGuiada.swift, Hub #1063): qué se dice, cuánto se espera a la voz local y
/// cuándo se terminó de escuchar. Sin audio ni red: las prueba el robot (Pruebas/PruebaGuiada).
enum PruebaGuiadaReglas {
    /// Lo que lee la voz: sin enlaces, markdown ni etiquetas; las comillas «» no se leen; 600 caracteres como mucho.
    static func paraDecir(_ t: String) -> String {
        var s = t
        for (patron, por) in [(#"\[[^\]\n]{1,40}\]"#, ""), (#"https?://\S+"#, ""), (#"[*_`#>|~«»"]"#, ""), (#"\s{2,}"#, " ")] {
            s = s.replacingOccurrences(of: patron, with: por, options: .regularExpression)
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count > 600 ? String(s.prefix(600)) : s
    }

    /// Con qué voz local se dice (Hub #1213, el banco de prueba): las conversaciones de ejemplo piden una voz por línea.
    /// Solo alma, claudio o maricarmen (las voces locales gratis); cualquier otra cosa, o nada, es Alma.
    static func voz(_ x: Any?) -> String {
        let v = (x as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return ["alma", "claudio", "maricarmen"].contains(v) ? v : "alma"
    }

    /// Cuánto se espera a que la voz local arme la frase entera antes de pasar a la del iPhone (s).
    static func espera(_ t: String) -> Double { min(20, max(5, 4 + Double(t.count) / 25)) }

    /// Cuánto se escucha como mucho (s), dentro de lo razonable.
    static func tope(_ segundos: Double) -> Double { min(20, max(3, segundos.isFinite ? segundos : 8)) }

    enum Cierre: Equatable { case sigue, listo, nada }
    /// Ya dijo algo y lleva 1,6 s callado → listo; sin decir nada hasta el tope → nada.
    static func cierre(oido: String, desdeInicio: Double, desdeCambio: Double, tope: Double) -> Cierre {
        let hay = !oido.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hay { return desdeCambio > 1.6 || desdeInicio > tope + 6 ? .listo : .sigue }
        return desdeInicio > tope ? .nada : .sigue
    }
}
