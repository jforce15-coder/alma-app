import Foundation

/// La instrucción completa de Los 4 (Juan, 31-dic-2026: «arriba los 4 fantásticos me daban una instrucción que no se lograba
/// terminar de leer porque aparecía cortada. No podía hacer tap en eso… tenía que regresar al homepage para ver qué era lo que
/// me estaban pidiendo»): la frase principal es corta y el resto se abre de un toque ahí mismo, sobre la página, sin salir de
/// ella ni perder el ingreso; otro toque la cierra. Ningún aviso de Los 4 corta un texto sin esa salida.
/// Lógica pura: Pruebas/Instruccion. La vista: Alma/InstruccionLos4.swift.
enum InstruccionReglas {
    /// Lo más larga que es la frase principal (menos de 60 letras).
    static let tope = 59

    struct Texto: Equatable {
        /// Lo que se ve siempre.
        var corta: String
        /// Lo que se lee al abrirla: completo, con la frase entera adelante si no cupo. Vacío: ya se ve todo.
        var completa: String
        var seAbre: Bool { !completa.isEmpty }
        /// Lo que dice VoiceOver: todo, sin tener que abrirla.
        var dicho: String { completa.isEmpty ? corta : completa.hasPrefix(corta) ? completa : corta + ". " + completa }
    }

    /// `frase`: qué hacer. `detalle`: dónde está, cómo es y qué no tocar.
    static func de(_ frase: String, detalle: String = "") -> Texto {
        let f = limpio(frase), d = limpio(detalle)
        guard f.count > tope else { return Texto(corta: f, completa: d) }
        return Texto(corta: corta(f), completa: d.isEmpty ? f : punto(f) + " " + d)
    }

    /// Hasta donde termina una idea; si no cabe ninguna, hasta la última palabra entera, con «…».
    private static func corta(_ f: String) -> String {
        let a = Array(f)
        for i in stride(from: tope - 1, through: 24, by: -1) where ".;:,".contains(a[i]) && a[i + 1] == " " {
            return String(a[0 ..< i])
        }
        let hasta = (0 ..< tope).last { a[$0] == " " } ?? tope - 1
        return String(a[0 ..< hasta]) + "…"
    }
    private static func limpio(_ t: String) -> String { t.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    private static func punto(_ t: String) -> String { t.last.map { ".!?…".contains($0) } == true ? t : t + "." }
}
