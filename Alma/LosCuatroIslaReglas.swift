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
///   · el vuelo Weebo (Juan, 16-dic-2026: «cuando se mueven por la pantalla, todos los 4 fantásticos se deben mover con el
///     movimiento weebo»): salir y volver van con weebo: arrancan con ganas, se pasan un poquito y vuelven con resorte, se
///     mecen de lado (cada uno con su desfase), el naranja da un saltito y el azul una vueltita, y su punto se estira hacia
///     donde va y se aplasta al frenar (Pose.estira, Pose.rumbo). La misma cuenta que AlmaIslaReglas.weebo del Hub, con las
///     mismas muestras en las dos pruebas. Con suave (Reducir movimiento): directo y suave, sin piruetas ni estirarse.
///   · su punto y su halo (Juan, 16-dic-2026: «el glow de cada uno fuera un poco más intenso. Los círculos de cada uno
///     fueran un poco más pequeños»): Num.tamano y Num.halo, los mismos de AlmaIslaReglas.LOS4 (Hub Decisión 062).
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

    /// Lo que devuelve un cuadro del viaje: dónde va, su escala (reposo → 1), cuánto lleva (0…1) y su deformación: estira
    /// (más de 1, estirado hacia rumbo en radianes; menos de 1, aplastado al frenar; 1, redondo).
    struct Pose: Equatable {
        var pos: P
        var escala: Double
        var u: Double
        var estira: Double = 1
        var rumbo: Double = 0
    }

    /// Un cuadro del vuelo Weebo: dónde va, cuánto lleva del tiempo (u, suave y sin pasos atrás), cuánto del camino (llega:
    /// con el resorte se pasa un poquito de 1 y vuelve) y su deformación.
    struct Vuelo: Equatable {
        var pos: P
        var u: Double
        var llega: Double
        var estira: Double
        var rumbo: Double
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
        /// Su punto, 20 % más chico, y la fuerza de su mismo halo (no es otro brillo): Hub LOS4.tamano y LOS4.halo.
        static let tamano = 0.8
        static let halo = 1.6
        /// El vuelo Weebo (Hub LOS4): el resorte (amortiguado, rapidez; lo más que se pasa, pt), el vaivén de lado (pt, vaivenes, desfase entre uno y
        /// otro), el saltito del naranja y la vueltita del azul (pt), la distancia desde la que todo lo de lado va completo
        /// (pt), cuánto se estira por pt/s y se aplasta por pt/s² al frenar, y sus topes.
        static let resorteZ = 0.66
        static let resorteW = 7.5
        static let pasa = 16.0
        static let mece = 9.0
        static let meceVueltas = 1.5
        static let desfase = 0.9
        static let salto = 10.0
        static let vuelta = 7.0
        static let corto = 160.0
        static let estira = 0.0005
        static let aplasta = 0.00015
        static let estiraMin = 0.78
        static let estiraMax = 1.4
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
    static func curva(_ i: Int, de a: P, a b: P, u: Double) -> P { curvaLibre(i, de: a, a: b, v: max(0, min(1, u))) }

    /// La curva; con v más de 1 (el resorte del vuelo Weebo) sigue por donde venía, un poquito: lo que se pasa crece suave y
    /// nunca más de Num.pasa pt (sin frenazo: a la misma velocidad con que llegó).
    private static func curvaLibre(_ i: Int, de a: P, a b: P, v: Double) -> P {
        let k = Double(indice(i) * 2 - 3)   // −3, −1, 1, 3
        let c = P((a.x + b.x) / 2 + k * Num.arco * 0.6, min(a.y, b.y) + Num.arco)
        if v > 1 {
            let tx = b.x - c.x, ty = b.y - c.y, m = (tx * tx + ty * ty).squareRoot(), largo = (v - 1) * 2 * m, pasa = largo / (1 + largo / Num.pasa)
            return m > 0.001 ? P(b.x + tx / m * pasa, b.y + ty / m * pasa) : b
        }
        let w = 1 - v
        return P(w * w * a.x + 2 * w * v * c.x + v * v * b.x, w * w * a.y + 2 * w * v * c.y + v * v * b.y)
    }

    /// El resorte del vuelo Weebo (0…1 → 0…1): sale del reposo con ganas, se pasa un poquito y llega justo a 1.
    static func resorte(_ t: Double) -> Double {
        let z = Num.resorteZ, w = Num.resorteW, wd = w * (1 - z * z).squareRoot()
        func x(_ s: Double) -> Double { 1 - exp(-z * w * s) * (cos(wd * s) + z * w / wd * sin(wd * s)) }
        let v = t.isFinite ? max(0, min(1, t)) : 1
        return v >= 1 ? 1 : x(v) + (1 - x(1)) * v * v * v * v
    }

    /// Dónde va en la fracción t (0…1) del vuelo de a a b (suave: directo).
    private static func weeboEn(_ i: Int, de a: P, a b: P, t tt: Double, suave: Bool) -> P {
        let k = indice(i), dx = b.x - a.x, dy = b.y - a.y, dist = (dx * dx + dy * dy).squareRoot()
        let t = max(0, min(1, tt))
        if t <= 0 { return a }
        if t >= 1 { return b }
        let u = t * t * (3 - 2 * t)
        if suave { return P(a.x + dx * u, a.y + dy * u) }
        let q = resorte(t), p = curvaLibre(k, de: a, a: b, v: q), f = min(1, dist / Num.corto)
        let nx = dist > 0.5 ? -dy / dist : 0, ny = dist > 0.5 ? dx / dist : 1, haciaX: Double = dx >= 0 ? 1 : -1
        let mece = Num.mece * f * (k == 3 ? 0.6 : 1) * sin(2 * Double.pi * Num.meceVueltas * t + Double(k) * Num.desfase) * sin(Double.pi * t)
        var x = p.x + nx * mece, y = p.y + ny * mece
        func ventana(_ de: Double, _ a2: Double) -> Double { let s = max(0, min(1, (t - de) / (a2 - de))); return s * s * (3 - 2 * s) }
        if k == 0 { let sb = sin(Double.pi * ventana(0.55, 0.75)); y -= Num.salto * f * sb * sb }   // el naranja: un saltito
        if k == 2 { let sv = 2 * Double.pi * ventana(0.25, 0.55); x += haciaX * Num.vuelta * f * sin(sv); y -= Num.vuelta * f * (1 - cos(sv)) }   // el azul: una vueltita
        return P(x, y)
    }

    /// Un cuadro del vuelo Weebo de a a b, t segundos después de empezar (uno tras otro: escalon), en un viaje de dur
    /// segundos. La misma cuenta que AlmaIslaReglas.weebo del Hub (allá en ms del reloj de la roca: dur / 0,6).
    static func weebo(_ i: Int, de a: P, a b: P, t: Double, dur: Double, suave: Bool = false) -> Vuelo {
        let t0 = dur > 0 && t.isFinite ? max(0, min(1, (t - Double(indice(i)) * Num.escalon) / dur)) : 1
        let u = avance(i, t: t, dur: dur), p = weeboEn(i, de: a, a: b, t: t0, suave: suave)
        var estira = 1.0, rumbo = 0.0
        if !suave && t0 > 0 && t0 < 1 && dur > 0 {
            let e = 0.01, p1 = weeboEn(i, de: a, a: b, t: t0 - e, suave: false), p2 = weeboEn(i, de: a, a: b, t: t0 + e, suave: false)
            let vx = (p2.x - p1.x) / (2 * e * dur), vy = (p2.y - p1.y) / (2 * e * dur), v = (vx * vx + vy * vy).squareRoot()
            let ax = (p2.x - 2 * p.x + p1.x) / (e * e * dur * dur), ay = (p2.y - 2 * p.y + p1.y) / (e * e * dur * dur)
            let frena = v > 1 ? max(0, -(ax * vx + ay * vy) / v) : 0
            estira = max(Num.estiraMin, min(Num.estiraMax, 1 + Num.estira * v - Num.aplasta * frena))
            rumbo = v > 1 ? atan2(vy, vx) : 0
        }
        return Vuelo(pos: p, u: u, llega: suave ? u : resorte(t0), estira: estira, rumbo: rumbo)
    }

    /// Salir a trabajar: de su casa a su punto de trabajo, t segundos después de que se les llamó (con el vuelo Weebo).
    static func salir(_ i: Int, _ l: Lugar, a trabajo: P, t: Double, suave: Bool = false) -> Pose {
        let w = weebo(i, de: casa(i, l), a: trabajo, t: t, dur: Num.sale, suave: suave)
        return Pose(pos: w.pos, escala: Num.reposo + (1 - Num.reposo) * w.llega, u: w.u, estira: w.estira, rumbo: w.rumbo)
    }

    /// Volver a descansar: de donde está a su casa, t segundos después de terminar (con el vuelo Weebo).
    static func volver(_ i: Int, _ l: Lugar, desde: P, t: Double, suave: Bool = false) -> Pose {
        let w = weebo(i, de: desde, a: casa(i, l), t: t, dur: Num.vuelve, suave: suave)
        return Pose(pos: w.pos, escala: 1 - (1 - Num.reposo) * w.llega, u: w.u, estira: w.estira, rumbo: w.rumbo)
    }

    /// Cuánto dura todo el viaje de los 4 (el último sale escalon × 3 después).
    static func total(_ dur: Double) -> Double { dur + Double(cuantos - 1) * Num.escalon }
}
