import CoreGraphics
import Foundation

/// Los 4 viven en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md; Juan, 15-dic-2026: «Siempre que
/// tengamos alguna pantalla donde intervienen los 4 fantásticos, salen siempre del Island Bar. Ya cuando descansan van y se
/// posicionan en el Island Bar, disponibles. De ahí salen y ahí se esconden cuando terminan las tareas, o cuando se les llama
/// tienen que salir de ahí y ponerse a trabajar»).
///
/// La ÚNICA regla de por dónde salen y a dónde vuelven Los 4 en cualquier pantalla de la app (Ordenar, Sesiones, lo que
/// venga). Los mismos números que la isla del Hub (js/alma-isla-reglas.js: AlmaIslaReglas.LOS4, casa, salir y volver).
///   · casa: donde descansan, visibles y disponibles, SIEMPRE los 4 juntos de un solo lado de la isla (Lado: izquierda, la
///     oreja entre la hora de iOS y la isla; derecha, su espejo entre la isla y la batería; debajo, en fila bajo la isla;
///     también en el iPad: nunca 2 y 2). Sin isla (un iPhone con muesca o acostado): arriba al centro, por encima del borde.
///   · Adentro y afuera (Hub Decisión 062; Juan, 16-dic-2026: «estén en un lado o estén en el otro o estén abajo… no me gusta
///     que estén 2 de un lado y 2 del otro»): estado dice adentro (recién terminaron: la isla crece, islaAdentro, y los 4
///     descansan adentro juntos a un lado de la cámara, casaAdentro) los primeros Num.adentro segundos y luego afuera;
///     ladoAfuera elige el lado de afuera (el contexto manda; sin él, cada Num.ladoBloque cambia a otro lado, con calma).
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
///   · la Espera viva (espera, plan, pieza): cómo esperan en su casa cuando nadie trabaja, cada uno a su manera y nunca dos
///     a la vez; la misma cuenta que AlmaIslaReglas.espera del Hub.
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
        /// Adentro y afuera (Hub LOS4: debajo_aire, adentro_ms, lado_ms, cerca_ms, adentro_crece, adentro_ipad): del borde de
        /// abajo de la isla a la fila de debajo (pt); segundos adentro al terminar; cada cuánto cambian de lado sin contexto;
        /// cuánto cuenta lo último que se tocó; lo que crece la isla a cada lado (iPhone, iPad).
        static let debajoAire = 9.0
        static let adentro = 30.0
        static let ladoBloque = 60.0
        static let cercaDura = 20.0
        static let adentroCrece = 54.0
        static let adentroIpad = 24.0
        /// Nunca por encima de la isla (Hub LOS4.techo y techo_suave; 16-dic-2026: en la isla del iPad, de 18 pt de alto, el
        /// resorte se pasaba hasta 16 pt y Los 4 se salían por arriba): del borde de arriba de la isla al centro de cada uno,
        /// lo más arriba que llega (pt), y los pt en que el vuelo se va frenando contra ese techo (sin tope duro).
        static let techo = 5.0
        static let techoSuave = 6.0
    }

    /// De qué lado de la isla esperan afuera (siempre los 4 juntos).
    enum Lado: String, CaseIterable { case izquierda, derecha, debajo }
    /// Los dos estados de reposo.
    enum Estado: String { case adentro, afuera }
    static let cuantos = 4

    /// Dónde viven en este aparato (la misma regla de la isla: AlmaEnIslaReglas.aparato).
    static func lugar(ancho: Double, alto: Double, arriba: Double) -> Lugar {
        if let ap = AlmaEnIslaReglas.aparato(ancho: CGFloat(ancho), alto: CGFloat(alto), arriba: CGFloat(arriba)) { return .isla(ap) }
        return .arriba(ancho: ancho)
    }

    private static func indice(_ i: Int) -> Int { max(0, min(cuantos - 1, i)) }

    /// Su casa (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor): donde descansa, visible y disponible, en fila con los
    /// otros 3 del lado que toca (sin lado, la oreja de siempre). La misma cuenta que AlmaIslaReglas.casa del Hub.
    static func casa(_ i: Int, _ l: Lugar, lado: Lado = .izquierda) -> P {
        let k = Double(indice(i))
        switch l {
        case .isla(let ap):
            let I = ap.isla, cy = Double(I.midY)
            let paso = ap.ipad ? Num.ipadPaso : Num.orejaPaso, junto = ap.ipad ? Num.ipadAire : Num.orejaDesde - 3 * Num.orejaPaso
            switch lado {
            case .debajo: return P(Double(I.midX) + (k - 1.5) * paso, Double(I.maxY) + Num.debajoAire)
            case .derecha: return P(Double(I.maxX) + junto + k * paso, cy)
            case .izquierda: return P(Double(I.minX) - junto - (3 - k) * paso, cy)
            }
        case .arriba(let ancho):
            return P(ancho / 2 + (k - 1.5) * Num.arribaPaso, -Num.arribaFuera)
        }
    }

    /// El lado de afuera: cerca (lo que el usuario toca o la pantalla que trabaja) manda; sin él, el bloque b = piso(t /
    /// bloque) elige con la semilla: piso(b · φ + β) sube 1 o 2 de un bloque al siguiente, así que su resto entre 3 nunca
    /// repite el lado anterior (la misma cuenta y las mismas muestras que AlmaIslaReglas.ladoAfuera del Hub).
    static let phi = 1.618033988749895
    static func ladoAfuera(semilla: UInt32, t: Double, cerca: Lado? = nil, bloque: Double = Num.ladoBloque) -> Lado {
        if let c = cerca { return c }
        let s = Double(UInt64(semilla) % 2147483647), bl = bloque > 0 ? bloque : Num.ladoBloque
        let b = t.isFinite ? max(0, (t / bl).rounded(.down)) : 0
        let beta = (s * 0.7548776662466927).truncatingRemainder(dividingBy: 1)
        let k = (b * phi + beta).rounded(.down) + s
        return Lado.allCases[Int(k.truncatingRemainder(dividingBy: 3))]
    }

    /// El tercio de la pantalla que se toca: izquierda, derecha o en medio (debajo).
    static func ladoCerca(ancho: Double, x: Double) -> Lado? {
        guard ancho > 0, x.isFinite else { return nil }
        return x < ancho / 3 ? .izquierda : x > 2 * ancho / 3 ? .derecha : .debajo
    }

    /// El estado de reposo: adentro los primeros dura segundos desde que terminaron (desde: nil si no han trabajado).
    static func estado(desde: Double?, dura: Double = Num.adentro) -> Estado {
        guard let d = desde, d.isFinite, d >= 0 else { return .afuera }
        return d < (dura > 0 ? dura : Num.adentro) ? .adentro : .afuera
    }

    /// La hora de iOS mientras dura adentro (16-dic-2026: en Ordenar la isla grande se pintaba sobre la barra de estado y,
    /// en claro, la hora negra quedaba sobre negro): en el iPhone con isla, adentro la esconde; afuera vuelve (con
    /// animación, la pone la vista). En el iPad la isla vive entre la hora y la batería y no la tapa. Como el Hub (sentar:
    /// hora(!grande) solo en el iPhone).
    static func escondeHora(_ estado: Estado, _ l: Lugar) -> Bool {
        guard estado == .adentro, case .isla(let ap) = l else { return false }
        return !ap.ipad
    }

    /// La isla grande del estado adentro: crece Num.adentroCrece a cada lado en el iPhone (Num.adentroIpad en el iPad).
    static func islaAdentro(_ l: Lugar, crece: Double = 1) -> CGRect? {
        guard case .isla(let ap) = l else { return nil }
        let c = CGFloat((ap.ipad ? Num.adentroIpad : Num.adentroCrece) * max(0, crece))
        return ap.isla.insetBy(dx: -c, dy: 0)
    }

    /// Cuánto creció la isla (0…1, con el resorte del vuelo Weebo: se pasa un poquito y vuelve) a los desde segundos de
    /// terminar: crece al entrar (Num.sale) y se recoge al pasar a afuera (Num.vuelve); nil o fuera de eso, 0.
    static func creceIsla(desde: Double?, dura: Double = Num.adentro) -> Double {
        guard let d = desde, d.isFinite, d >= 0 else { return 0 }
        let D = dura > 0 ? dura : Num.adentro
        if d < D { return resorte(min(1, d / Num.sale)) }
        return max(0, 1 - resorte(min(1, (d - D) / Num.vuelve)))
    }

    // ── LA FILA DE LOS 4 AL LADO DE LA ISLA (Hub Decisión 087, docs/decisiones/087-los-4-del-tamano-de-los-semaforos.md;
    // Juan, 17-dic-2026: «el tamaño de los 4 fantásticos tiene que ser el mismo tamaño que usa Apple para sus botones cuando
    // están minimizados en las ventanas… El mismo» y «deberían de estar justo al lado del island bar… no deberían estar
    // abajo»). La misma regla que AlmaIslaReglas.fila del Hub, con los mismos números:
    //   · Semaforo: la medida de los botones de ventana de Apple en reposo, 12 pt con 8 pt entre uno y otro (20 pt de centro
    //     a centro), iguales en el iPhone y en el iPad. Es la ÚNICA medida de Los 4 descansando en la isla.
    //   · Al LADO de la isla, nunca dentro ni debajo: pegados a su derecha, afuera de lo negro, con Semaforo.hueco de aire y
    //     su mismo centro vertical. Solo las 4 esferas, sin texto (el estado se lee en el aro: Aro).
    //   · Lo que se toca no se achica: toque mide Semaforo.toque (44 pt) o más de alto, de la isla a la fila.
    //   · Si en este ancho no cabe, fila da nil y Los 4 descansan en su casa de siempre (casa).

    /// La medida de los semáforos de Apple (Hub AlmaIslaReglas.SEMAFORO y FILA4.toque). Se toma su tamaño, no su forma: cada
    /// uno sigue siendo su mini universo con la chispa (LosCuatroIsla.enFila; Juan, 17-dic-2026: el aspecto de Los 4 solo lo
    /// cambia él). chispa: la escala de LosCuatroIsla.punto con la que su nube (Chispa.R) mide punto de lado a lado, como
    /// --i4-uni en el Hub.
    enum Semaforo {
        static let punto = 12.0
        static let hueco = 8.0
        static let toque = 44.0
        static var chispa: Double { (punto / 2 / Chispa.R) / (5.5 * Num.tamano * Chispa.porRadio) }
    }

    struct Fila: Equatable {
        /// La isla misma (la forma de reposo no crece para llevarlos).
        var forma: CGRect
        /// El centro de cada uno (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor), de izquierda a derecha.
        var puntos: [P]
        var cara: Double
        var paso: Double
        /// La zona del toque: de la isla a la última esfera, de 44 pt o más de alto. Abre las Sesiones de los 4.
        var toque: CGRect
    }

    /// La fila al lado de la isla (AlmaIslaReglas.fila del Hub); nil si no cabe en este ancho.
    static func fila(_ ap: AlmaEnIslaReglas.Aparato) -> Fila? {
        let I = ap.isla, c = Semaforo.punto, paso = c + Semaforo.hueco
        let cy = Double(I.midY), x0 = Double(I.maxX) + Semaforo.hueco + c / 2
        let puntos = (0..<cuantos).map { P(x0 + Double($0) * paso, cy) }
        let fin = puntos[cuantos - 1].x + c / 2
        if fin > Double(ap.ancho - AlmaEnIslaReglas.margen) { return nil }
        let th = max(Double(I.height), Semaforo.toque)
        let toque = CGRect(x: Double(I.minX), y: max(0, cy - th / 2), width: fin + Semaforo.hueco / 2 - Double(I.minX), height: th)
        return Fila(forma: I, puntos: puntos, cara: c, paso: paso, toque: toque)
    }

    /// ¿Se ven Los 4 en la fila cuando nadie trabaja ni te pide nada? Siempre (Juan, 17-dic-2026, registro pjmxrq3noq215:
    /// «Los 4 siempre están disponibles»; Hub Decisión 087), en el iPad y en el iPhone, como en el Hub. Tocarlos quietos abre
    /// la Pregunta de Los 4 (Los4ToqueReglas). No la vuelvas a atar a trabajando o te toca: el check lo revisa.
    static func mostrarEnReposo(trabajando: Bool, teToca: Bool) -> Bool { true }

    /// Dónde descansa cada uno afuera: en la fila al lado de la isla si cabe (Decisión 087); si no, su casa de siempre.
    static func casaReposo(_ i: Int, _ l: Lugar, lado: Lado = .izquierda) -> P {
        if case .isla(let ap) = l, let f = fila(ap) { return f.puntos[indice(i)] }
        return casa(i, l, lado: lado)
    }

    /// La hora de iOS con la fila a la vista: en el iPhone la fila pasa por donde iOS pone la señal y la batería, así que
    /// mientras se ve la app esconde la barra de estado (como el Hub: hora(false) con la fila, también colgada de la muesca).
    /// En el iPad, nunca.
    static func escondeHoraFila(_ l: Lugar, visible: Bool) -> Bool {
        guard visible, case .isla(let ap) = l, !ap.ipad, fila(ap) != nil else { return false }
        return !ap.simulada || ap.muesca
    }

    /// El aro que dice el estado de uno en la fila (Hub js/alma-isla.js, .isla4.fila .aro): alrededor de su mini universo
    /// lleva un aro fino a Aro.aire pt de su borde; trabajando, de su color; trabado, ámbar y quieto; «te toca a ti», durazno
    /// y late (crece a Aro.crece y se apaga en Aro.late s); apagado, sin aro y su dibujo entero (Juan, 17-dic-2026: «como apagados… no debería ser así»): tenue ya no se usa en la fila.
    enum Aro: Equatable {
        case ninguno, trabajando, trabado, teToca

        static let aire = 5.0
        static let ancho = 2.4
        static let ambar: UInt32 = 0xE3A008
        static let durazno: UInt32 = 0xE9826A
        static let late = 1.4
        static let crece = 1.25
        static let tenue = 0.45
        /// El filo fino y oscuro de los botones de Apple (para leerse también sobre claro).
        static let filo = 0.16

        /// pide manda sobre lo demás (le toca a Juan); luego trabado y trabajando.
        static func de(estado: String?, encendido: Bool, pide: Bool) -> Aro {
            guard encendido else { return .ninguno }
            if pide { return .teToca }
            switch estado ?? "" {
            case "trabado": return .trabado
            case "trabajando": return .trabajando
            default: return .ninguno
            }
        }

        /// Cuánto creció y cuánto se ve el aro que late a los t s (quieto: Reducir movimiento, fijo).
        static func latido(t: Double, quieto: Bool) -> (escala: Double, opacidad: Double) {
            guard !quieto, t.isFinite else { return (1, 1) }
            let u = (t / late).truncatingRemainder(dividingBy: 1)
            let v = u < 0 ? u + 1 : u
            return (1 + (crece - 1) * v, 1 - v)
        }
    }

    /// Dónde descansa cada uno adentro de la isla grande: los 4 juntos en fila (cada orejaPaso), en la parte que creció del
    /// lado que toca (derecha; si no, izquierda) en el iPhone, nunca encima de la cámara; en el iPad, al centro.
    static func casaAdentro(_ i: Int, _ l: Lugar, lado: Lado = .izquierda) -> P? {
        guard case .isla(let ap) = l else { return nil }
        let I = ap.isla, k = Double(indice(i))
        let cx = ap.ipad ? Double(I.midX) : lado == .derecha ? Double(I.maxX) + Num.adentroCrece / 2 : Double(I.minX) - Num.adentroCrece / 2
        return P(cx + (k - 1.5) * Num.orejaPaso, Double(I.midY))
    }

    /// El techo del vuelo en este lugar: lo más arriba que puede ir el centro de cada uno (pt de la pantalla), el borde de
    /// arriba de la isla más Num.techo. Sin isla (arriba al centro, donde esperan por encima del borde a propósito): nil.
    /// La misma regla que AlmaIslaReglas.techo del Hub.
    static func techo(_ l: Lugar) -> Double? {
        guard case .isla(let ap) = l else { return nil }
        return Double(ap.isla.minY) + Num.techo
    }

    /// Frena y contra el techo sin tope duro: igual hasta Num.techoSuave pt por encima del techo y, de ahí para arriba, se
    /// acerca sin llegar nunca (la misma velocidad en el empalme). Si a o b quedan más cerca del techo, el frenado empieza
    /// en el más alto de los dos (sale y llega justo donde iba). La misma cuenta que bajoTecho del Hub.
    static func bajoTecho(_ y: Double, de a: P, a b: P, techo: Double?) -> Double {
        guard let te = techo, te.isFinite else { return y }
        let m = min(Num.techoSuave, a.y - te, b.y - te)
        guard m > 0 else { return y }
        let e = te + m
        return y >= e ? y : te + m * exp((y - e) / m)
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
    private static func weeboEn(_ i: Int, de a: P, a b: P, t tt: Double, suave: Bool, techo: Double? = nil) -> P {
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
        return P(x, bajoTecho(y, de: a, a: b, techo: techo))   // nunca por encima de la isla (techo)
    }

    /// Un cuadro del vuelo Weebo de a a b, t segundos después de empezar (uno tras otro: escalon), en un viaje de dur
    /// segundos. La misma cuenta que AlmaIslaReglas.weebo del Hub (allá en ms del reloj de la roca: dur / 0,6). techo
    /// (techo(lugar)): lo más arriba que va, frenado suave contra él (bajoTecho).
    static func weebo(_ i: Int, de a: P, a b: P, t: Double, dur: Double, suave: Bool = false, techo: Double? = nil) -> Vuelo {
        let t0 = dur > 0 && t.isFinite ? max(0, min(1, (t - Double(indice(i)) * Num.escalon) / dur)) : 1
        let u = avance(i, t: t, dur: dur), p = weeboEn(i, de: a, a: b, t: t0, suave: suave, techo: techo)
        var estira = 1.0, rumbo = 0.0
        if !suave && t0 > 0 && t0 < 1 && dur > 0 {
            let e = 0.01, p1 = weeboEn(i, de: a, a: b, t: t0 - e, suave: false, techo: techo), p2 = weeboEn(i, de: a, a: b, t: t0 + e, suave: false, techo: techo)
            let vx = (p2.x - p1.x) / (2 * e * dur), vy = (p2.y - p1.y) / (2 * e * dur), v = (vx * vx + vy * vy).squareRoot()
            let ax = (p2.x - 2 * p.x + p1.x) / (e * e * dur * dur), ay = (p2.y - 2 * p.y + p1.y) / (e * e * dur * dur)
            let frena = v > 1 ? max(0, -(ax * vx + ay * vy) / v) : 0
            estira = max(Num.estiraMin, min(Num.estiraMax, 1 + Num.estira * v - Num.aplasta * frena))
            rumbo = v > 1 ? atan2(vy, vx) : 0
        }
        return Vuelo(pos: p, u: u, llega: suave ? u : resorte(t0), estira: estira, rumbo: rumbo)
    }

    /// Salir a trabajar: de su casa a su punto de trabajo, t segundos después de que se les llamó (con el vuelo Weebo).
    static func salir(_ i: Int, _ l: Lugar, a trabajo: P, t: Double, suave: Bool = false, lado: Lado = .izquierda) -> Pose {
        let w = weebo(i, de: casa(i, l, lado: lado), a: trabajo, t: t, dur: Num.sale, suave: suave, techo: techo(l))
        return Pose(pos: w.pos, escala: Num.reposo + (1 - Num.reposo) * w.llega, u: w.u, estira: w.estira, rumbo: w.rumbo)
    }

    /// Volver a descansar: de donde está a su casa, t segundos después de terminar (con el vuelo Weebo).
    static func volver(_ i: Int, _ l: Lugar, desde: P, t: Double, suave: Bool = false, lado: Lado = .izquierda) -> Pose {
        volverA(i, desde: desde, a: casa(i, l, lado: lado), t: t, suave: suave, techo: techo(l))
    }

    /// Volver a un lugar de descanso cualquiera (su casa de otro lado, o adentro de la isla grande), desde su tamaño de
    /// entonces (desdeEscala) hasta el de reposo, con el vuelo Weebo: así cambian de lado sin saltar. techo: el de su lugar
    /// (techo(lugar)), para no salirse nunca por encima de la isla.
    static func volverA(_ i: Int, desde: P, a destino: P, t: Double, suave: Bool = false, desdeEscala: Double = 1, techo: Double? = nil) -> Pose {
        let w = weebo(i, de: desde, a: destino, t: t, dur: Num.vuelve, suave: suave, techo: techo)
        return Pose(pos: w.pos, escala: desdeEscala + (Num.reposo - desdeEscala) * w.llega, u: w.u, estira: w.estira, rumbo: w.rumbo)
    }

    /// Cuánto dura todo el viaje de los 4 (el último sale escalon × 3 después).
    static func total(_ dur: Double) -> Double { dur + Double(cuantos - 1) * Num.escalon }

    // MARK: - La Espera viva

    /// La Espera viva (Juan, 16-dic-2026: «Estado pasivo: no deberían estar rebotando. Tal vez rebotar un par de veces, pero
    /// nunca al mismo tiempo. Moverse aleatoriamente, en el mismo sitio, con movimientos que ya tenemos preestablecidos, cada
    /// uno distinto. A veces interactúan entre ellos… nunca se quedan quietos del todo. Pero en pasivo, medio tranquilos»).
    /// Cómo esperan Los 4 en su casa cuando nadie trabaja. La misma cuenta que AlmaIslaReglas.espera del Hub (allá en ms del
    /// reloj de la roca; aquí en segundos ya estirados: ms / 600), con las mismas muestras en las dos pruebas:
    ///   · respiran siempre, cada uno a su ritmo (Espera.respira) y con su fase al azar: nunca respiran a la vez;
    ///   · ciclos de 4 turnos barajados con su semilla: en su turno, cada uno hace una pieza que ya existía (Espera.piezas:
    ///     el rebote de la barra, pasitos, carrito, picada, péndulo, la vueltita y el vaivén del vuelo Weebo, el desgano y el
    ///     dormitar de la siesta, el desperezo de su deformación), con su gusto (Espera.suya); en un ciclo nunca se repite una
    ///     pieza y los turnos no se pisan: nunca dos a la vez, menos lo mismo; como mucho descansa uno por ciclo;
    ///   · cada 3 a 5 ciclos, una charla entre dos vecinos en los turnos del medio (Espera.charlas), cada uno con su parte;
    ///   · con suave (Reducir movimiento): casi quietos, solo una respiración lenta.
    /// Hub Decisión 062 (docs/decisiones/062-los-4-viven-en-la-isla.md).
    enum Espera {
        static let turno = 2.0
        static let turnos = 4
        static let gestoMin = 0.6
        static let gestoMax = 0.9
        static let descansa = 0.3
        static let descansanMax = 1
        static let carino = 3.0
        static let charlaRacha = 4
        /// Segundos de cada respiración (Hub respira_ms / 600), cuánto crece y sube, y cuánto más lenta y chica con suave.
        static let respira: [Double] = [1900.0, 2240.0, 2560.0, 2080.0].map { $0 / 600 }
        static let respiraK = 0.04
        static let respiraY = 0.35
        static let suaveLento = 1.6
        static let suaveK = 0.6
        /// Lo más alto (rebote) y lo más de lado (pasitos, carrito), en pt.
        static let alto = 3.4
        static let lado = 2.6
        static let piezas = ["rebote", "pasitos", "carrito", "picada", "pendulo", "vueltita", "mece", "desgano", "dormita", "despereza"]
        static let suya: [[String]] = [["pasitos"], ["carrito"], ["picada", "vueltita"], ["pendulo", "mece"]]
        static let charlas: [(String, String)] = [("mira", "responde"), ("empuja", "empujado"), ("guia", "sigue")]
        static var ciclo: Double { turno * Double(turnos) }
    }

    /// Uno de Los 4 esperando: dónde va alrededor de su casa (pt), su tamaño, su deformación y qué pieza hace ("" si solo respira).
    struct Espero: Equatable {
        var x = 0.0
        var y = 0.0
        var escala = 1.0
        var estira = 1.0
        var rumbo = 0.0
        var pieza = ""
    }

    /// Un gesto del ciclo: quién, qué pieza, desde y cuánto (s dentro del ciclo), su variante y para dónde está su vecino.
    struct Gesto: Equatable {
        var i: Int
        var pieza: String
        var desde: Double
        var dura: Double
        var v: Double
        var d: Double
    }

    /// El azar con semilla (mulberry32, el mismo del Hub con las mismas cuentas en 32 bits).
    struct Azar {
        var a: UInt32
        mutating func siguiente() -> Double {
            a = a &+ 0x6D2B79F5
            var t = a
            t = (t ^ (t >> 15)) &* (t | 1)
            t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
            return Double(t ^ (t >> 14)) / 4294967296
        }
    }
    static func sembrar(_ semilla: UInt32, _ n: Int, _ sal: UInt32) -> Azar {
        Azar(a: semilla ^ (UInt32(truncatingIfNeeded: n + 1) &* 0x9E3779B1) ^ (sal &* 0x85EBCA77))
    }

    private static func suaveU(_ x: Double) -> Double { let v = max(0, min(1, x)); return v * v * (3 - 2 * v) }
    private static func ven(_ u: Double, _ a: Double, _ b: Double) -> Double { suaveU((u - a) / (b - a)) }
    private static func campana(_ u: Double, _ a: Double, _ b: Double) -> Double { let w = (u - a) / (b - a); return w <= 0 || w >= 1 ? 0 : sin(Double.pi * w) }
    private static func parab(_ u: Double, _ a: Double, _ b: Double) -> Double { let w = (u - a) / (b - a); return w <= 0 || w >= 1 ? 0 : 4 * w * (1 - w) }
    private static func meseta(_ u: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { ven(u, a, b) * (1 - ven(u, c, d)) }

    /// Una pieza en u (0…1): empieza y termina en su casa, redonda y de su tamaño (la misma de AlmaIslaReglas.esperaPieza).
    static func pieza(_ nombre: String, u uu: Double, v: Double, d dd: Double, g gg: Double) -> Espero {
        let E = Espera.self, V = Double.pi / 2, dir: Double = v < 0.5 ? -1 : 1
        let u = max(0, min(1, uu.isFinite ? uu : 0)), d: Double = dd < 0 ? -1 : 1, g = gg > 0 ? gg : Num.orejaPaso
        var P = Espero()
        switch nombre {
        case "rebote":
            let dos = v >= 0.5
            P.y = -E.alto * parab(u, 0.1, 0.56) - (dos ? 0.4 * E.alto * parab(u, 0.56, 0.82) : 0)
            P.estira = 1 + 0.1 * parab(u, 0.12, 0.54) - 0.14 * campana(u, 0, 0.1) - 0.2 * campana(u, 0.52, 0.64) - (dos ? 0.1 * campana(u, 0.8, 0.9) : 0)
            P.rumbo = V
        case "pasitos":
            var ida = 0.0
            for k in 0 ..< 3 { let a = 0.18 * Double(k); ida += ven(u, a, a + 0.18); P.y -= 1.1 * parab(u, a, a + 0.18) }
            P.x = dir * 0.9 * E.lado * ida / 3 * (1 - ven(u, 0.68, 1))
        case "carrito":
            P.x = dir * E.lado * ven(u, 0, 0.34) * (1 - ven(u, 0.58, 0.95)); P.y = -1.5 * parab(u, 0.37, 0.55)
            if u > 0.34 && u < 0.58 { P.estira = 1 + 0.1 * parab(u, 0.37, 0.55) - 0.12 * campana(u, 0.34, 0.39) - 0.12 * campana(u, 0.53, 0.58); P.rumbo = V }
            else { P.estira = 1 + 0.06 * campana(u, 0, 0.34) + 0.06 * campana(u, 0.58, 0.95) }
        case "picada":
            let w = ven(u, 0.42, 0.66)
            P.x = dir * 2.4 * w * (1 - ven(u, 0.7, 1)); P.y = (-1.4 * ven(u, 0, 0.4) + 1.8 * w) * (1 - ven(u, 0.7, 1))
            P.estira = 1 + 0.16 * campana(u, 0.42, 0.66); P.rumbo = atan2(1.8, dir * 2.4)
        case "pendulo":
            let a = sin(2 * Double.pi * u); P.x = dir * 1.1 * E.lado * a * sin(Double.pi * u); P.y = -1.1 * a * a
        case "vueltita":
            let a = 2 * Double.pi * suaveU(u); P.x = dir * 1.7 * sin(a); P.y = -1.7 * (1 - cos(a))
            P.estira = 1 + 0.08 * sin(Double.pi * u); P.rumbo = dir > 0 ? a : Double.pi - a
        case "mece":
            P.x = dir * 1.9 * sin(4 * Double.pi * u) * sin(Double.pi * u); P.y = -0.5 * pow(sin(Double.pi * u), 2)
        case "desgano":
            P.x = 0.9 * sin(4 * Double.pi * ven(u, 0, 0.55)) * campana(u, 0, 0.55)
            let w = meseta(u, 0.55, 0.68, 0.86, 1); P.escala = 1 - 0.09 * w; P.y = 0.7 * w
        case "dormita":
            let w = meseta(u, 0.05, 0.35, 0.68, 0.8); P.escala = 1 - 0.12 * w; P.y = 0.9 * w - 1.1 * campana(u, 0.72, 0.94)
            P.estira = 1 + 0.14 * campana(u, 0.72, 0.94); P.rumbo = V
        case "despereza":
            P.estira = 1 + 0.25 * campana(u, 0.1, 0.5) - 0.14 * campana(u, 0.5, 0.75); P.rumbo = V
            P.y = -0.8 * campana(u, 0.1, 0.5) + 0.3 * campana(u, 0.5, 0.75); P.escala = 1 + 0.06 * campana(u, 0.1, 0.5)
        case "mira":
            let w = meseta(u, 0.05, 0.25, 0.75, 0.95); P.x = d * 0.16 * g * w; P.estira = 1 + 0.1 * w
        case "responde":
            P.x = d * 0.12 * g * meseta(u, 0.3, 0.45, 0.75, 0.95); P.y = -1.6 * parab(u, 0.5, 0.66)
            P.estira = 1 + 0.12 * parab(u, 0.5, 0.66) - 0.12 * campana(u, 0.64, 0.7); P.rumbo = V
        case "empuja":
            P.x = d * 0.36 * g * ven(u, 0.05, 0.35) * (1 - ven(u, 0.5, 0.95))
            P.estira = 1 + 0.12 * campana(u, 0.05, 0.35) - 0.12 * campana(u, 0.33, 0.45)
        case "empujado":
            let w = max(0, (u - 0.36) / 0.64)
            P.x = u <= 0.36 ? 0 : -d * 0.3 * g * 2 * sin(2.5 * Double.pi * w) * exp(-3 * w) * (1 - w)
            P.estira = 1 - 0.15 * campana(u, 0.34, 0.46)
        case "guia":
            let w = ven(u, 0.05, 0.3) * (1 - ven(u, 0.5, 0.78)); P.x = -d * 0.25 * g * w; P.y = -1.4 * campana(u, 0.05, 0.78)
        case "sigue":
            let u2 = u - 0.14, w = ven(u2, 0.05, 0.3) * (1 - ven(u2, 0.5, 0.78)); P.x = d * 0.24 * g * w; P.y = -1.3 * campana(u2, 0.05, 0.78)
        default: break
        }
        return P
    }

    /// El ciclo c: la charla (si toca) y los gestos (la misma cuenta que AlmaIslaReglas.esperaPlan). pares: los vecinos que
    /// pueden charlar (sin él, los vecinos de la fila: siempre los 4 juntos, Hub Decisión 062).
    static func plan(_ semilla: UInt32, ciclo cc: Int, pares pp: [[Int]]? = nil) -> (charla: (a: Int, b: Int, tipo: String)?, gestos: [Gesto]) {
        let E = Espera.self, T = E.turno, c = max(0, cc), pares = (pp?.isEmpty == false) ? pp! : [[0, 1], [1, 2], [2, 3]]
        let racha = c / E.charlaRacha
        var rr = sembrar(semilla, racha, 7)
        let enRacha = 1 + Int(floor(rr.siguiente() * 2))
        var z = sembrar(semilla, c, 1)
        var orden = [0, 1, 2, 3], gestos: [Gesto] = [], usadas = Set<String>()
        var charla: (a: Int, b: Int, tipo: String)? = nil
        for k in stride(from: 3, to: 0, by: -1) { let j = Int(floor(z.siguiente() * Double(k + 1))); orden.swapAt(k, j) }
        var turnos: [(Int, Int)] = [(orden[0], 0), (orden[1], 1), (orden[2], 2), (orden[3], 3)]
        if c % E.charlaRacha == enRacha {
            let par = pares[Int(floor(z.siguiente() * Double(pares.count)))]
            let tipo = E.charlas[Int(floor(z.siguiente() * Double(E.charlas.count)))]
            let lider = z.siguiente() < 0.5 ? 0 : 1
            let a = par[lider], b = par[1 - lider]
            charla = (a, b, tipo.0)
            gestos.append(Gesto(i: a, pieza: tipo.0, desde: T, dura: 2 * T, v: 0, d: b > a ? 1 : -1))
            gestos.append(Gesto(i: b, pieza: tipo.1, desde: T, dura: 2 * T, v: 0, d: a > b ? 1 : -1))
            let libres = orden.filter { $0 != a && $0 != b }
            turnos = [(libres[0], 0), (libres[1], 3)]
        }
        var descansan = 0
        for (i, turno) in turnos {
            let r = z.siguiente()
            if descansan < E.descansanMax && r < E.descansa { descansan += 1; continue }
            let suya = E.suya[i]
            var peso = 0.0
            let pesos = E.piezas.map { p -> Double in let q = usadas.contains(p) ? 0 : (suya.contains(p) ? E.carino : 1); peso += q; return q }
            var t = z.siguiente() * peso, pieza = ""
            for m in 0 ..< pesos.count where pesos[m] > 0 { pieza = E.piezas[m]; t -= pesos[m]; if t < 0 { break } }
            usadas.insert(pieza)
            let dura = T * (E.gestoMin + z.siguiente() * (E.gestoMax - E.gestoMin)), desde = Double(turno) * T + z.siguiente() * (T - dura)
            gestos.append(Gesto(i: i, pieza: pieza, desde: desde, dura: dura, v: z.siguiente(), d: 1))
        }
        return (charla, gestos)
    }

    /// Uno de Los 4 esperando, t segundos después de empezar (ya estirados al Ritmo de Alma), alrededor de su casa. paso: pt
    /// entre vecinos (la oreja o los lados del iPad). La misma cuenta que AlmaIslaReglas.espera del Hub.
    static func espera(_ i: Int, t tt: Double, semilla: UInt32, suave: Bool = false, paso: Double = Num.orejaPaso, pares: [[Int]]? = nil) -> Espero {
        let E = Espera.self, k = indice(i), t = max(0, tt.isFinite ? tt : 0), amp = suave ? E.suaveK : 1
        var fz = sembrar(semilla, k, 3)
        let fase = fz.siguiente(), P = E.respira[k] * (suave ? E.suaveLento : 1), b = sin(2 * Double.pi * (t / P + fase))
        var out = Espero(x: 0, y: -E.respiraY * amp * b, escala: 1 + E.respiraK * amp * b)
        if suave { return out }
        let c = Int(floor(t / E.ciclo)), dentro = t - Double(c) * E.ciclo
        for g in plan(semilla, ciclo: c, pares: pares).gestos where g.i == k && dentro >= g.desde && dentro < g.desde + g.dura {
            let p = pieza(g.pieza, u: (dentro - g.desde) / g.dura, v: g.v, d: g.d, g: paso)
            out.x = p.x; out.y += p.y; out.escala *= p.escala; out.estira = p.estira; out.rumbo = p.rumbo; out.pieza = g.pieza
            break
        }
        return out
    }
}

// MARK: - El mini universo (el único dibujo de Los 4)

extension LosCuatroIslaReglas {
    /// El dibujo de cada uno de Los 4: el MINI UNIVERSO CON LA CHISPA (B; Juan, 16-dic-2026: «Se miran como que si fueran mini
    /// universos», y eligió B en el banco). El mismo de AlmaCuatroColores.chispa del Hub, con sus mismos números y sus mismas
    /// partículas (el mismo azar con semilla), en unidades de su caja (de -lado a lado): su resplandor, una nube de 32
    /// partículas en tres órbitas inclinadas que giran y titilan despacio, su núcleo brillante y la estrella de 4 puntas de la
    /// chispa en el centro; grande (trabajando) enciende su borde de 14 partículas; en claro, núcleo, partículas y aro en su
    /// tono hondo (Rol.claroHex). Antes eran dos dibujos (Juan: «Tienes 2 versiones. Tenemos que usar la versión de la
    /// chispa»): el punto redondo con aro se fue. Hub Decisión 062.
    enum Chispa {
        static let lado = 4.4
        /// El radio de su nube y cuántas partículas tiene.
        static let R = 2.1
        static let nube = 32
        static let semilla: UInt32 = 20261216
        /// Las tres órbitas: cuánto se aplasta (k), hacia dónde se inclina (phi, grados), segundos por vuelta y sentido.
        static let grupos: [(k: Double, phi: Double, s: Double, dir: Double)] = [(0.45, 28, 11, 1), (0.8, -52, 8, 1), (0.3, 109, 15, -1)]
        /// Los segundos de ida de cada titileo (de 1 a 0,35 y vuelta: menos de 1 vez por segundo).
        static let titila: [Double] = [1.6, 2.2, 2.9, 1.9, 2.5, 3.3]
        /// Su borde (grande): cuántas partículas y segundos por vuelta.
        static let borde = (n: 14, s: 50.0)
        /// El núcleo (en R), la estrella (punta en R; valle en la punta) y el aro en claro (en la punta).
        static let nucleo = 0.9
        static let puntas = 4
        static let punta = 0.42
        static let valle = 0.2
        static let aro = 0.78
        static let aroAncho = 0.44
        /// Las paradas del resplandor: dónde (0…1 del lado), de qué color (0 núcleo · 1 luz · 2 borde) y cuánto se ve (0,95 × k).
        static let paradas: [(donde: Double, color: Int, opacidad: Double)] = [(0, 0, 0.95), (0.14, 1, 0.95 * 0.92), (0.34, 1, 0.95 * 0.55), (0.66, 2, 0.95 * 0.18), (1, 2, 0)]
        /// Cuántos pt mide una unidad por cada pt del radio de su punto (5,5 × tamano × escala): descansando en casa, el mismo
        /// tamaño de la oreja del Hub (≈ 0,95 pt por unidad).
        static let porRadio = 0.4
        /// Descansando sobre oscuro se ve a descansa × Num.halo (la oreja del Hub: opacidad .55 × LOS4.halo); trabajando o sobre
        /// lo claro, entera.
        static let descansa = 0.55

        /// Una partícula: su órbita (g; -1 en el borde), radio, ángulo de partida, tamaño y su titileo.
        struct Particula: Equatable {
            var g: Int
            var r: Double
            var th: Double
            var rad: Double
            var ti: Int
        }

        /// Las partículas de uno (k: 0 Coordinador … 3 Revisor), en el mismo orden y con el mismo azar que el Hub.
        static func particulas(_ k: Int) -> (nube: [Particula], borde: [Particula]) {
            var z = Azar(a: semilla &+ UInt32(97 * max(0, k)))
            var n: [Particula] = [], b: [Particula] = []
            for i in 0 ..< nube {
                let r = (0.15 + 0.85 * pow(z.siguiente(), 0.7)) * R, th = z.siguiente() * 2 * Double.pi, rad = (0.1 + 0.1 * z.siguiente()) * R
                n.append(Particula(g: i % 3, r: r, th: th, rad: rad, ti: i % 6))
            }
            for i in 0 ..< borde.n {
                let r = (0.9 + 0.1 * z.siguiente()) * R, th = Double(i) / Double(borde.n) * 2 * Double.pi + (z.siguiente() - 0.5) * 0.3, rad = (0.07 + 0.05 * z.siguiente()) * R * 0.6
                b.append(Particula(g: -1, r: r, th: th, rad: rad, ti: i % 2))
            }
            return (n, b)
        }
        /// Las de los cuatro, una sola vez.
        static let todas: [(nube: [Particula], borde: [Particula])] = (0 ..< 4).map { particulas($0) }

        /// Dónde está una partícula a los t segundos y cuánto se ve (gira con su órbita y titila; quieto: en su sitio, entera).
        static func donde(_ q: Particula, t: Double, quieto: Bool) -> (x: Double, y: Double, alfa: Double) {
            let tt = quieto || !t.isFinite ? 0 : t
            var x: Double, y: Double
            if q.g >= 0 {
                let G = grupos[q.g % grupos.count], th = q.th + G.dir * 2 * Double.pi * tt / G.s
                let x0 = q.r * cos(th), y0 = q.r * sin(th) * G.k, ph = G.phi * Double.pi / 180
                x = x0 * cos(ph) - y0 * sin(ph); y = x0 * sin(ph) + y0 * cos(ph)
            } else {
                let th = q.th + 2 * Double.pi * tt / borde.s
                x = q.r * cos(th); y = q.r * sin(th)
            }
            if quieto { return (x, y, 1) }
            let T = titila[q.ti % titila.count], u = tt.truncatingRemainder(dividingBy: 2 * T), f = u < T ? u / T : 2 - u / T
            return (x, y, 1 - 0.65 * f * f * (3 - 2 * f))
        }

        /// Los vértices de la estrella con la punta en 1, la primera hacia arriba (y negativa, como en la pantalla).
        static func estrella() -> [P] {
            (0 ..< 2 * puntas).map { i in
                let an = Double(i) * Double.pi / Double(puntas), r = i % 2 == 1 ? valle : 1
                return P(r * sin(an), -r * cos(an))
            }
        }
    }
}
