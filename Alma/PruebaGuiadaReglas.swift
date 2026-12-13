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

    /// Narrar con la voz que suena (Juan, 8-dic-2026: «siempre tiene que estar sincronizado con la voz, no con la lectura del
    /// texto»; Hub Decisión 019, docs/decisiones/019-narrar-con-la-voz.md). La página pide en su «hola» los eventos que
    /// entiende (`eventos: ["empieza", "va"]`, js/sa-prueba.js); solo a esa se le avisa cuándo EMPIEZA a sonar la voz (y con
    /// eso enciende la roca y el texto) y qué palabra suena. Una página vieja tomaría cualquier evento con su id como el fin.
    static func eventosPedidos(_ x: Any?) -> Set<String> {
        guard let l = x as? [Any] else { return [] }
        return Set(l.compactMap { $0 as? String }.filter { ["empieza", "va"].contains($0) })
    }

    /// «empieza»: el audio empezó a sonar (nil si la página no lo pidió), con lo que dura en segundos si se sabe.
    static func empieza(id: String, duracion: Double?, pedidos: Set<String>) -> [String: Any]? {
        guard pedidos.contains("empieza"), !id.isEmpty else { return nil }
        var e: [String: Any] = ["tipo": "empieza", "id": id]
        if let d = duracion, d.isFinite, d > 0 { e["duracion"] = (d * 1000).rounded() / 1000 }
        return e
    }

    /// «va»: la palabra que suena (la voz del iPhone), como índice en lo que se dice (nil si la página no lo pidió).
    static func va(id: String, indice: Int, pedidos: Set<String>) -> [String: Any]? {
        guard pedidos.contains("va"), !id.isEmpty, indice >= 0 else { return nil }
        return ["tipo": "va", "id": id, "i": indice]
    }

    /// Cuánto se espera a que la voz local arme la frase entera antes de pasar a la del iPhone (s).
    static func espera(_ t: String) -> Double { min(20, max(5, 4 + Double(t.count) / 25)) }

    /// Cuánto se escucha como mucho (s), dentro de lo razonable.
    static func tope(_ segundos: Double) -> Double { min(20, max(3, segundos.isFinite ? segundos : 8)) }

    /// La esfera de encargo del inicio (Hub, js/sa-esfera.js; Juan, 13-dic-2026): mientras Juan la sostiene y habla, la página
    /// escribe lo que va diciendo. Si el escuchar pidió `parciales: true`, cada cambio va como «oyendo» (nil si no lo pidió,
    /// si no hay texto o si es lo mismo de antes). Una página que no lo pide sigue recibiendo solo el «oido» del final.
    static func oyendo(id: String, texto: String, antes: String, pedido: Bool) -> [String: Any]? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pedido, !id.isEmpty, !t.isEmpty, t != antes.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return ["tipo": "oyendo", "id": id, "texto": String(t.prefix(500))]
    }

    /// «soltar»: Juan levantó el dedo. Se cierra YA con lo que se oyó (sin esperar el silencio de 1,6 s), solo si es el mismo
    /// escuchar que sigue abierto; un soltar viejo o de otro id no corta nada.
    static func soltar(id: String, abierto: String?) -> Bool { !id.isEmpty && id == abierto }

    enum Cierre: Equatable { case sigue, listo, nada }
    /// Ya dijo algo y lleva 1,6 s callado → listo; sin decir nada hasta el tope → nada.
    static func cierre(oido: String, desdeInicio: Double, desdeCambio: Double, tope: Double) -> Cierre {
        let hay = !oido.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hay { return desdeCambio > 1.6 || desdeInicio > tope + 6 ? .listo : .sigue }
        return desdeInicio > tope ? .nada : .sigue
    }
}
