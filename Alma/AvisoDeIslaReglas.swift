import Foundation
import CoreGraphics

/// EL AVISO DE LA ISLA (Juan, 24-dic-2026, en el Xbox: «que salga de la isla y que pueda esconderse después de 2 minutos como
/// una notificación normal»). La forma de un aviso de Alma en una pantalla propia sin barra de estado: nace de la isla del
/// aparato (AlmaEnIslaReglas, los mismos números), crece hacia abajo con el texto entero y vuelve a ella. Lógica pura, sin
/// iOS: Pruebas/AvisoDeIsla. Lo pinta AvisoDeIsla.swift.
enum AvisoDeIslaReglas {
    /// Lo que se queda si nadie lo quita (segundos).
    static let dura: TimeInterval = 120
    static let anchoTope: CGFloat = 380, orilla: CGFloat = 18, aire: CGFloat = 12, radio: CGFloat = 26
    /// Subir el dedo esto lo esconde, como una notificación.
    static let subir: CGFloat = -12

    /// Escondido: la isla misma.
    static func escondido(_ ap: AlmaEnIslaReglas.Aparato) -> AlmaEnIslaReglas.Forma { AlmaEnIslaReglas.barrita(ap) }
    static func ancho(_ ap: AlmaEnIslaReglas.Aparato) -> CGFloat { max(0, min(ap.ancho - 2 * AlmaEnIslaReglas.margen, anchoTope)) }
    /// Lo que mide de ancho el texto adentro.
    static func anchoTexto(_ ap: AlmaEnIslaReglas.Aparato) -> CGFloat { max(0, ancho(ap) - 2 * orilla) }
    /// Dónde empieza el texto: debajo de la cámara, nunca tapado por ella.
    static func arribaTexto(_ ap: AlmaEnIslaReglas.Aparato) -> CGFloat { max(ap.isla.maxY, ap.muesca ? ap.arriba : 0) + 4 }
    /// Abierto: centrado con la isla, desde su borde de arriba hasta donde acaba el texto.
    static func abierto(_ ap: AlmaEnIslaReglas.Aparato, texto alto: CGFloat) -> AlmaEnIslaReglas.Forma {
        let y = ap.isla.minY, abajo = arribaTexto(ap) + max(0, alto) + aire
        return .init(rect: CGRect(x: ap.isla.midX - ancho(ap) / 2, y: y, width: ancho(ap), height: abajo - y), radio: radio)
    }
}
