import CoreGraphics
import Foundation

/// Los 4 viven en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md; Juan, 15-dic-2026: «Siempre que
/// tengamos alguna pantalla donde intervienen los 4 fantásticos, salen siempre del Island Bar. Ya cuando descansan van y se
/// posicionan en el Island Bar, disponibles. De ahí salen y ahí se esconden cuando terminan las tareas, o cuando se les llama
/// tienen que salir de ahí y ponerse a trabajar»).
///
/// La ÚNICA regla de por dónde salen y a dónde vuelven Los 4 en cualquier pantalla de la app (Ordenar, Sesiones, lo que
/// venga). Los mismos números que la isla del Hub (js/alma-isla-reglas.js: AlmaIslaReglas.LOS4, casa, salir y volver).
///   · casa: donde descansan, visibles y disponibles. iPhone con isla: en la oreja, entre la hora de iOS y la isla de la
///     cámara (los mismos asientos de la isla del inicio). iPad: dos a cada lado de la isla propia de Alma. Sin isla (un
///     iPhone con muesca o acostado): arriba al centro, por encima del borde (salen de arriba, nunca de en medio).
///   · salir: de su casa a su punto de trabajo, uno tras otro (escalon), con una curva (nada va en línea recta) y creciendo
///     de su tamaño de reposo al de trabajo.
///   · volver: de donde están a su casa, al revés: se encogen al llegar.
/// Todo en puntos de la pantalla (arriba a la izquierda, sin zona segura): la vista que los dibuja va con
/// ignoresSafeArea. Con «reducir movimiento» la vista no los hace viajar: los pone en su lugar (u = 1). Lógica pura: la
/// prueba Pruebas/LosCuatroIsla. Los dibuja LosCuatroIsla.punto (Alma/LosCuatroIsla.swift).
enum LosCuatroIslaReglas {
    struct P: Equatable {
        var x: Double
        var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    }

    /// Dónde viven: la isla (la de la cámara del iPhone o la propia del iPad) o, sin isla, arriba al centro.
    enum Lugar: Equatable {
        case isla(AlmaEnIslaReglas.Aparato)
        case arriba(ancho: Double)
    }

    /// Lo que devuelve un cuadro del viaje: dónde va, su escala (reposo → 1) y cuánto lleva (0…1).
    struct Pose: Equatable {
        var pos: P
        var escala: Double
        var u: Double
    }

    /// Los mismos números del Hub (AlmaIslaReglas.LOS4). Lo revisa .github/los4-isla.js del Hub.
    enum Num {
        /// iPhone: del borde izquierdo de la isla de la cámara al primero, y de uno al otro (la oreja).
        static let orejaDesde = 39.5
        static let orejaPaso = 10.5
        /// iPad: del borde de su isla al primero de cada lado, y de uno al otro.
        static let ipadAire = 15.0
        static let ipadPaso = 19.0
        /// Sin isla: cuánto arriba del borde de la pantalla esperan y de uno al otro.
        static let arribaFuera = 12.0
        static let arribaPaso = 14.0
        /// Segundos del viaje (al Ritmo de Alma de la base) y entre uno y otro.
        static let sale = 1.1
        static let vuelve = 0.9
        static let escalon = 0.15
        /// Cuánto se abre la curva (pt).
        static let arco = 40.0
        /// Su tamaño en casa, descansando (se ven: están disponibles).
        static let reposo = 0.55
    }
    static let cuantos = 4

    /// Dónde viven en este aparato (la misma regla de la isla: AlmaEnIslaReglas.aparato).
    static func lugar(ancho: Double, alto: Double, arriba: Double) -> Lugar {
        if let ap = AlmaEnIslaReglas.aparato(ancho: CGFloat(ancho), alto: CGFloat(alto), arriba: CGFloat(arriba)) { return .isla(ap) }
        return .arriba(ancho: ancho)
    }

    private static func indice(_ i: Int) -> Int { max(0, min(cuantos - 1, i)) }

    /// Su casa (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor): donde descansa, visible y disponible.
    static func casa(_ i: Int, _ l: Lugar) -> P {
        let k = indice(i)
        switch l {
        case .isla(let ap):
            let I = ap.isla
            if !ap.ipad { return P(Double(I.minX) - Num.orejaDesde + Double(k) * Num.orejaPaso, Double(I.midY)) }
            let lado: Double = k < 2 ? -1 : 1
            let j = Double(k < 2 ? 1 - k : k - 2)
            return P(Double(ap.ancho) / 2 + lado * (Double(I.width) / 2 + Num.ipadAire + Num.ipadPaso * j), Double(I.midY))
        case .arriba(let ancho):
            return P(ancho / 2 + (Double(k) - 1.5) * Num.arribaPaso, -Num.arribaFuera)
        }
    }

    /// Cuánto lleva del viaje (0…1, suave) a los t segundos de empezar, esperando su turno (escalon).
    static func avance(_ i: Int, t: Double, dur: Double) -> Double {
        guard dur > 0, t.isFinite else { return 1 }
        let u = max(0, min(1, (t - Double(indice(i)) * Num.escalon) / dur))
        return u * u * (3 - 2 * u)
    }

    /// El camino de a a b (una curva, nunca línea recta): cada uno se abre hacia su lado.
    static func curva(_ i: Int, de a: P, a b: P, u: Double) -> P {
        let k = Double(indice(i) * 2 - 3)   // −3, −1, 1, 3
        let c = P((a.x + b.x) / 2 + k * Num.arco * 0.6, min(a.y, b.y) + Num.arco)
        let v = max(0, min(1, u)), w = 1 - v
        return P(w * w * a.x + 2 * w * v * c.x + v * v * b.x, w * w * a.y + 2 * w * v * c.y + v * v * b.y)
    }

    /// Salir a trabajar: de su casa a su punto de trabajo, t segundos después de que se les llamó.
    static func salir(_ i: Int, _ l: Lugar, a trabajo: P, t: Double) -> Pose {
        let u = avance(i, t: t, dur: Num.sale)
        return Pose(pos: curva(i, de: casa(i, l), a: trabajo, u: u), escala: Num.reposo + (1 - Num.reposo) * u, u: u)
    }

    /// Volver a descansar: de donde está a su casa, t segundos después de terminar.
    static func volver(_ i: Int, _ l: Lugar, desde: P, t: Double) -> Pose {
        let u = avance(i, t: t, dur: Num.vuelve)
        return Pose(pos: curva(i, de: desde, a: casa(i, l), u: u), escala: 1 - (1 - Num.reposo) * u, u: u)
    }

    /// Cuánto dura todo el viaje de los 4 (el último sale escalon × 3 después).
    static func total(_ dur: Double) -> Double { dur + Double(cuantos - 1) * Num.escalon }
}
