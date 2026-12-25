import Foundation

/// El **encabezado de Moments** se esconde (Juan, 16-dic-2026: «en la parte de arriba… el encabezado debe de minimizarse para
/// que se pueda ocultar, o… como un navigation bar invisible, para que… la imagen todavía se mire más hasta arriba»).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/EncabezadoMoments (testflight.yml, «Probar el encabezado de Moments»).
/// La usa CamaraEnVivo.swift (la vista).
///   · En Moments el encabezado (la X, Foto · Video · Moments · Creador y la última toma; de lado y en el iPad, la placa de
///     arriba) no ocupa lugar: flota sobre la imagen, y la imagen sube hasta el borde de arriba de la pantalla (también bajo la
///     isla o el notch). Los controles sí respetan el área segura.
///   · Al entrar se ve un momento (para que se sepa que existe) y se esconde solo a los `seVe` segundos.
///   · Se trae con un toque o deslizando hacia abajo desde el borde de arriba (la franja de `franja` puntos debajo de la isla);
///     usarlo lo deja otro rato; vuelve a esconderse solo.
///   · Al grabar se esconde al instante.
///   · En Foto y Video sigue como siempre, en su lugar.
enum EncabezadoMomentsReglas {
    typealias Tipo = MomentsReglas.Tipo

    /// ¿Se esconde en este tipo? Solo en Moments.
    static func seEsconde(_ t: Tipo) -> Bool { t == .moments }

    /// Cuánto se ve al traerlo (o al entrar) antes de esconderse solo.
    static let seVe = 3.0
    /// Lo que tarda en entrar o salir.
    static let anima = 0.25
    /// La franja de arriba que lo trae: este alto, debajo del área segura (la isla o el notch).
    static let franja = 28.0
    /// Deslizar hacia abajo al menos esto (puntos) desde la franja lo trae.
    static let deslizar = 14.0
    /// Moverse menos que esto es un toque.
    static let toque = 10.0

    /// Al levantar el dedo en la franja de arriba: ¿lo trae? Un toque (casi sin moverse) o deslizar hacia abajo.
    static func trae(dx: Double, dy: Double) -> Bool {
        let quieto = (dx * dx + dy * dy).squareRoot() < toque
        let baja = dy >= deslizar && dy > abs(dx)
        return quieto || baja
    }

    /// Lo que la imagen sube por encima del área segura (hasta el borde de la pantalla), y lo que sus avisos de arriba bajan para
    /// quedar debajo de la isla y de la franja.
    static func imagenSube(_ t: Tipo, arriba: Double) -> Double { seEsconde(t) ? max(0, arriba) : 0 }
    static func avisosBajan(_ t: Tipo) -> Double { seEsconde(t) ? franja : 0 }

    /// Si se ve o no. Cada vez que se trae empieza otra vuelta; al vencer los `seVe` segundos de su vuelta se esconde (si nadie
    /// lo volvió a traer). Al grabar se esconde al instante.
    struct Estado: Equatable {
        private(set) var visible = false
        private(set) var vuelta = 0

        init() {}

        /// Traerlo (al entrar, con un toque o deslizando, o al usarlo): se ve. Devuelve la vuelta que hay que vencer.
        mutating func traer(grabando: Bool) -> Int? {
            guard !grabando else { return nil }
            visible = true
            vuelta += 1
            return vuelta
        }

        /// Pasaron `seVe` segundos de la vuelta `v`.
        mutating func vencio(_ v: Int) { if v == vuelta { visible = false } }

        /// Empezó a grabar: se esconde ya.
        mutating func esconder() {
            visible = false
            vuelta += 1
        }

        /// ¿Se ve en este tipo? En Foto y Video siempre (en su lugar); en Moments, según su vuelta y nunca grabando.
        func seVe(_ t: Tipo, grabando: Bool) -> Bool {
            guard EncabezadoMomentsReglas.seEsconde(t) else { return true }
            return visible && !grabando
        }
    }
}
