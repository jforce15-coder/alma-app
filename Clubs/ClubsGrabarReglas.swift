import Foundation

/// GRABAR UNA NOTA DEL GRUPO (Juan, 16-dic-2026: «el mensaje dura lo que la persona grabe, con tope de 10 s»; banco v2).
/// Cascarón de T1: los números que ya son tinta. T3 le pone las fases del botón (mantener y soltar manda; un toque deja
/// grabando y otro manda; deslizar hacia arriba cancela). Clubs no copia el Obturador de goma de Moments: su toque y su tope
/// son distintos. El tope vive solo aquí (lo revisa «Probar Clubs»). Lógica pura: Pruebas/ClubsGrabar.
enum ClubsGrabarReglas {
    /// Lo más que dura una nota, en segundos: al llegar corta sola.
    static let tope: Double = 10
    /// Menos que esto (segundos) es un toque: deja grabando y otro toque manda.
    static let mantener: Double = 0.3
    /// Una nota más corta que esto (segundos) no se manda («Muy corta»).
    static let corta: Double = 0.6
    /// Deslizar hacia arriba esta distancia (puntos) muestra «Suelta para cancelar».
    static let cancelarArriba: Double = 56

    /// El tiempo junto al botón: «0:03 / 10 s» (nunca más que el tope ni menos que cero).
    static func etiqueta(_ segundos: Double) -> String {
        let s = segundos.isFinite ? Int(min(tope, max(0, segundos)).rounded(.down)) : 0
        return "\(s / 60):" + String(format: "%02d", s % 60) + " / \(Int(tope)) s"
    }
}
