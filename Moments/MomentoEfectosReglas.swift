import Foundation

/// Moments v3, T3: los **efectos al grabar un Moment** (Juan, 16-dic-2026: un sonido «que simule ese momento que se está
/// quedando parado en el tiempo»; «una onda expansiva… que emane del botón de Moments… y se expanda por toda la pantalla»;
/// «partículas de polvo doradas… algunas un poco más brillantes otras un poco menos, moviéndose en cámara lenta… de forma
/// radial: el centro es el momento que intentamos capturar… Este efecto solo se ve mientras se graba y no en la grabación»).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/MomentoEfectos (testflight.yml, «Probar los efectos del Moment»). La usan
/// MomentoEfectos.swift (la capa encima de la cámara), MomentoSonido.swift (el sonido) y HapticaObturador (el golpe en la mano).
///   · Todo cuenta desde que se aprieta el obturador. Primero la subida en reversa (el sonido); a los `golpe` segundos, el golpe
///     grave (en el oído y en la mano), nace la onda en el centro del obturador y llega a la esquina más lejana en `ondaDura`;
///     detrás de ella la imagen queda un poco más cálida y tenue, y entra el polvo dorado. Al soltar, el barrido de vuelta y
///     el polvo se va en `sale`. Un toque (ObturadorReglas.umbralToque) graba sus 5 s solo, con su capa entera.
///   · Solo en la vista: nada de esto toca los cuadros que se graban (la salida de archivo de la cámara graba sin las capas de
///     SwiftUI; hay un check). Con «Reducir movimiento»: sin onda y el polvo quieto (solo aparece y se va).
///   · El sonido es propio, sintetizado aquí (sin muestras de nadie): `Sonido`. Se mezcla ENCIMA de la música (iOS no deja
///     bajar ni filtrar la música de otra app) y calla en una llamada o con el Modo calle o la conferencia escuchando.
enum MomentoEfectosReglas {

    // MARK: - El tiempo

    /// Cuándo llega el golpe grave (y nace la onda), desde que se aprieta. Pasa el toque corto: un toque no la dispara.
    static let golpe = 0.5
    /// Lo que tarda la onda en salir de la pantalla.
    static let ondaDura = 0.7
    /// Lo que tarda el polvo en aparecer tras el golpe.
    static let polvoEntra = 0.6
    /// Lo que tarda todo en irse al soltar.
    static let sale = 0.35
    /// Con «Reducir movimiento», el fundido del tinte y del polvo (sin viaje).
    static let fundidoQuieto = 0.3

    static func suave(_ a: Double, _ b: Double, _ x: Double) -> Double {
        guard b > a else { return x >= b ? 1 : 0 }
        let u = max(0, min(1, (x - a) / (b - a)))
        return u * u * (3 - 2 * u)
    }

    // MARK: - La onda

    struct Punto: Equatable {
        var x: Double
        var y: Double
    }

    /// La onda en un instante: el radio de su anillo (al centro del borde), lo ancho del anillo, su opacidad y la separación
    /// de color del borde de luz (en puntos).
    struct Onda: Equatable {
        var radio: Double
        var ancho: Double
        var opacidad: Double
        var separacion: Double
    }

    /// Lo ancho del anillo al nacer y al salir.
    static let anchoInicial = 18.0
    static let anchoFinal = 64.0

    /// La distancia del centro del obturador a la esquina más lejana de la pantalla (`ancho` × `alto`).
    static func radioFinal(desde c: Punto, ancho: Double, alto: Double) -> Double {
        let dx = max(abs(c.x), abs(ancho - c.x)), dy = max(abs(c.y), abs(alto - c.y))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// La onda a los `t` segundos de apretar (nil: todavía no nace, ya salió o «Reducir movimiento»). Sale rápido y frena
    /// (como una onda de choque) y a su tiempo el anillo entero ya pasó la esquina más lejana.
    static func onda(_ t: Double, desde c: Punto, ancho: Double, alto: Double, reducir: Bool = false) -> Onda? {
        guard !reducir else { return nil }
        let crudo = (t - golpe) / ondaDura
        guard crudo >= 0, crudo <= 1 + 1e-9 else { return nil }
        let u = min(1, crudo)
        let e = 1 - pow(1 - u, 2.4)
        let grueso = anchoInicial + (anchoFinal - anchoInicial) * u
        let lejos = radioFinal(desde: c, ancho: ancho, alto: alto) + anchoFinal / 2
        let opacidad = min(1, u / 0.08) * pow(1 - u, 0.8)
        return Onda(radio: lejos * e, ancho: grueso, opacidad: opacidad, separacion: 3 * (1 - u))
    }

    /// ¿La onda ya pasó por este punto? (la imagen detrás de ella queda tibia). Con «Reducir movimiento», nunca: el tinte entra
    /// parejo.
    static func pasoLaOnda(_ t: Double, por p: Punto, desde c: Punto, ancho: Double, alto: Double, reducir: Bool = false) -> Bool {
        guard !reducir, t >= golpe else { return false }
        guard let o = onda(t, desde: c, ancho: ancho, alto: alto) else { return true }
        let dx = p.x - c.x, dy = p.y - c.y
        return (dx * dx + dy * dy).squareRoot() <= o.radio
    }

    // MARK: - Lo cálido y tenue detrás de la onda

    /// Cuánto tinte (0 a 1) a los `t` segundos de apretar; `soltadoHace`: segundos desde que se soltó (nil: sigue apretado).
    /// Con la onda, el tinte llega con ella (la capa lo recorta al radio de la onda); con «Reducir movimiento», un fundido.
    static func tinte(_ t: Double, soltadoHace: Double? = nil, reducir: Bool = false) -> Double {
        let entra = reducir ? suave(golpe, golpe + fundidoQuieto, t) : (t >= golpe ? 1 : 0)
        let va = soltadoHace.map { 1 - suave(0, sale, $0) } ?? 1
        return entra * va
    }

    /// El tinte cálido y el velo tenue con tinte 1 (alfa de cada capa sobre la imagen).
    static let tinteCalido = 0.10
    static let tinteTenue = 0.10

    // MARK: - El polvo dorado

    enum Intensidad: String, CaseIterable {
        case sutil, medio, visible

        /// Lo visible de cada partícula.
        var alfa: Double {
            switch self {
            case .sutil: return 0.5
            case .medio: return 0.75
            case .visible: return 1
            }
        }

        /// Lo oscuro de las orillas (la viñeta que deja el centro claro).
        var vineta: Double {
            switch self {
            case .sutil: return 0.22
            case .medio: return 0.3
            case .visible: return 0.38
            }
        }
    }

    /// Sutil: Juan lo eligió mirándolo (16-dic-2026, prueba «Moments: tiempo detenido, onda y polvo dorado», polvo A · Sutil;
    /// antes: «sutilmente visibles»). Medio y Más visible quedan solo para comparar en el banco; no se cambia sin Juan.
    static let intensidad: Intensidad = .sutil

    /// Cuántas partículas y su semilla fija (las mismas en cada Moment y en el banco).
    static let cuantas = 120
    static let semilla: UInt32 = 0x5EED_A1A5

    /// Dónde viven: del 8 % al 115 % de la media diagonal de la imagen (más allá de la orilla nacen; cerca del centro se van).
    static let radioMin = 0.08
    static let radioMax = 1.15
    /// El centro claro: dentro de este radio una partícula se apaga (el centro es el momento que se captura).
    static let centroClaro = 0.30
    /// Las orillas: desde aquí se apagan al alejarse.
    static let orilla = 0.85

    struct Particula: Equatable {
        /// Ángulo inicial (radianes) y radio inicial (fracción de la media diagonal).
        var angulo: Double
        var radio: Double
        /// Unas más brillantes, otras menos (0,3 a 1).
        var brillo: Double
        /// Tamaño del punto (puntos).
        var tamano: Double
        /// Giro lento (radianes por segundo, todas al mismo lado) y caída hacia el centro (fracción por segundo).
        var giro: Double
        var caida: Double
        /// El titileo: su fase y su periodo (segundos, siempre más de 2: nada de destellos).
        var fase: Double
        var titileo: Double
    }

    /// Un azar con semilla (xorshift de 32 bits), igual en el banco (Math.imul y >>> 0).
    struct Azar {
        var x: UInt32
        init(_ s: UInt32) { x = s == 0 ? 0x9E37_79B9 : s }
        mutating func siguiente() -> Double {
            x ^= x << 13
            x ^= x >> 17
            x ^= x << 5
            return Double(x) / 4_294_967_296
        }
    }

    static func particulas(_ n: Int = MomentoEfectosReglas.cuantas, semilla s: UInt32 = MomentoEfectosReglas.semilla) -> [Particula] {
        var a = Azar(s)
        return (0 ..< max(0, n)).map { _ -> Particula in
            let angulo = a.siguiente() * 2 * Double.pi
            let radio = radioMin + (radioMax - radioMin) * a.siguiente()
            let b = a.siguiente()
            let brillo = 0.3 + 0.7 * b * b   // casi todas tenues, unas pocas brillan
            let tamano = 0.8 + 1.6 * a.siguiente()
            let giro = (2 * Double.pi / 40) * (0.7 + 0.6 * a.siguiente())
            let caida = 0.02 + 0.025 * a.siguiente()
            let fase = a.siguiente() * 2 * Double.pi
            let titileo = 2.5 + 2.5 * a.siguiente()
            return Particula(angulo: angulo, radio: radio, brillo: brillo, tamano: tamano, giro: giro, caida: caida, fase: fase, titileo: titileo)
        }
    }

    /// Una partícula puesta: dónde (fracción de la media diagonal, desde el centro), su alfa y su tamaño.
    struct Puesta: Equatable {
        var x: Double
        var y: Double
        var radio: Double
        var alfa: Double
        var tamano: Double
    }

    /// Cuánto se ve una partícula según su distancia al centro: se apaga al llegar al centro claro y en la orilla.
    static func alfaRadial(_ r: Double) -> Double {
        suave(radioMin, centroClaro, r) * (1 - suave(orilla, radioMax, r))
    }

    /// La partícula a los `t` segundos de polvo: gira despacio y cae en espiral hacia el centro; al llegar al centro vuelve a
    /// nacer en la orilla (las dos apagadas: no se ve el salto). Con «Reducir movimiento», quieta en su lugar.
    static func poner(_ p: Particula, t: Double, intensidad: Intensidad = MomentoEfectosReglas.intensidad, reducir: Bool = false) -> Puesta {
        let s = reducir ? 0 : max(0, t)
        let rango = radioMax - radioMin
        var r = p.radio - p.caida * s - radioMin
        r = r - rango * (r / rango).rounded(.down)
        r += radioMin
        // Más cerca del centro gira un poco más rápido (como un remolino lento).
        let a = p.angulo + p.giro * s * (1 + 0.6 * max(0, 1 - r))
        let tit = reducir ? 1 : 0.75 + 0.25 * sin(2 * Double.pi * s / p.titileo + p.fase)
        return Puesta(x: cos(a) * r, y: sin(a) * r, radio: r, alfa: p.brillo * intensidad.alfa * alfaRadial(r) * tit, tamano: p.tamano)
    }

    /// Cuánto polvo se ve (0 a 1): entra tras el golpe y se va al soltar. Con «Reducir movimiento», el mismo fundido (sin viaje).
    static func polvo(_ t: Double, soltadoHace: Double? = nil) -> Double {
        let entra = suave(golpe, golpe + polvoEntra, t)
        let va = soltadoHace.map { 1 - suave(0, sale, $0) } ?? 1
        return entra * va
    }

    /// Lo oscuro de la viñeta a una distancia `r` del centro (fracción de la media diagonal): 0 en el centro, más hacia la orilla.
    static func vineta(_ r: Double, intensidad: Intensidad = MomentoEfectosReglas.intensidad) -> Double {
        intensidad.vineta * suave(0.35, 1, r)
    }

    // MARK: - El polvo quieto (escoger el Moment)

    // Moments v3, T4 (Juan, 16-dic-2026: «Se tiene que sentir como que el tiempo se va deteniendo con el dedo del usuario»):
    // al escoger el Moment en la revisión, el mismo polvo aparece **quieto** sobre el cuadro detenido mientras el dedo tiene
    // el tiempo (sin reloj: la capa está en pausa); al soltar, el tiempo vuelve: el polvo gira hacia el centro, cada vez más
    // rápido, y se va. Con «Reducir movimiento» no gira: solo se va.

    /// Lo que tarda en aparecer al tomar el tramo y en irse al soltarlo.
    static let quietoEntra = 0.25
    static let quietoSale = 0.9
    /// Al soltar, el polvo corre esta cantidad de veces más rápido que al grabar; arranca suave (`quietoArranca` segundos).
    static let quietoPrisa = 4.0
    static let quietoArranca = 0.15

    /// El polvo quieto en un instante: el tiempo de polvo que se le pasa a `poner` (0: en su lugar) y cuánto se ve.
    struct Quieto: Equatable {
        var t: Double
        var cuanto: Double
    }

    /// `soltadoHace`: segundos desde que el dedo soltó el tramo (nil: lo sigue teniendo → quieto y entero).
    static func polvoQuieto(soltadoHace: Double?, reducir: Bool = false) -> Quieto {
        guard let s0 = soltadoHace, s0.isFinite else { return Quieto(t: 0, cuanto: 1) }
        let s = max(0, s0)
        if reducir { return Quieto(t: 0, cuanto: 1 - suave(0, fundidoQuieto, s)) }
        return Quieto(t: quietoPrisa * s * s / (s + quietoArranca), cuanto: 1 - suave(quietoArranca, quietoSale, s))
    }

    /// Cuánto vive la capa después de soltar (luego la vista la quita y no queda ningún reloj).
    static func quietoDura(reducir: Bool) -> Double { reducir ? fundidoQuieto : quietoSale }

    /// ¿Está vivo algún efecto? (la capa solo existe y anima mientras tanto; quieta, no hay bucle).
    static func vivo(_ t: Double, soltadoHace: Double?) -> Bool {
        guard t >= 0 else { return false }
        guard let s = soltadoHace else { return true }
        return s < sale
    }

    // MARK: - La ola de partículas (A + H)

    // Juan, 16-dic-2026 (banco Moments › la onda, eligió una mezcla de A y H): «las partículas lo más pequeño que podamos… y
    // que hayan muchísimas partículas y que se haga el efecto ola» y, de H, «los destellos» (el polvo dorado de arriba). La
    // imagen de la cámara se parte en partículas cuadradas con su propio color (una por celda de `celda` puntos); la ola nace
    // abajo al centro de la imagen (junto al obturador) con el golpe, las levanta con un resorte (`periodo`, `caida`) y cada
    // una vuelve a su lugar; donde se levanta queda un hueco oscuro. Todo pasa SOLO dentro del recuadro de la imagen. Mientras
    // se graba, la orilla de la imagen queda suelta y respira despacio. La dibuja un shader de Metal (MomentoOla.metal) con
    // estos mismos números (se los pasa `tokens`): una sola fuente.

    enum Ola {
        /// La celda (lado de una partícula, en puntos): lo más chica que se ve como partícula, unas `columnas` a lo ancho.
        static let celdaMin = 2.5
        static let celdaMax = 3.5
        static let columnas = 140.0
        /// Lo que tarda la ola en cruzar la imagen, el resorte (periodo y caída), lo que dura suelta y cuánto empuja (celdas).
        static let cruza = 0.9
        static let periodo = 0.5
        static let caida = 0.32
        static let rompe = 0.3
        static let empuje = 1.9
        /// Lo suelta que queda la orilla mientras se graba (0 a 1).
        static let orilla = 0.5
        /// Cuántas veces por segundo se toma el cuadro de la cámara para los colores (solo mientras hay efecto).
        static let cuadrosPorSegundo = 20.0

        static func celda(ancho: Double) -> Double {
            guard ancho.isFinite, ancho > 0 else { return celdaMin }
            return max(celdaMin, min(celdaMax, ancho / columnas))
        }

        /// ¿Toca tomar otro cuadro? Solo con el efecto encendido y como mucho `cuadrosPorSegundo` veces por segundo.
        static func tocaCuadro(ahora: Double, ultimo: Double?, activo: Bool) -> Bool {
            guard activo else { return false }
            guard let u = ultimo else { return true }
            return ahora - u >= 1 / cuadrosPorSegundo - 1e-9 || ahora < u
        }

        /// El azar de cada celda (el mismo en el shader): tres números de 0 a 1 por columna y fila.
        static func azar(_ q: Int, _ f: Int) -> (Double, Double, Double) {
            var x = (UInt32(truncatingIfNeeded: q) &* 73_856_093) ^ (UInt32(truncatingIfNeeded: f) &* 19_349_663) ^ 0x9E37_79B9
            func sig() -> Double {
                x ^= x << 13
                x ^= x >> 17
                x ^= x << 5
                return Double(x) / 4_294_967_296
            }
            return (sig(), sig(), sig())
        }

        /// Una partícula en un instante: cuánto se movió (puntos), lo suelta que está (0: quieta en su celda, se ve la imagen
        /// en vivo; 1: suelta), lo que se levanta (brilla un poco) y lo dorada (Momento mágico).
        struct Estado: Equatable {
            var dx = 0.0
            var dy = 0.0
            var suelta = 0.0
            var alza = 0.0
            var oro = 0.0
        }

        /// La partícula de la columna `q` y la fila `f` en una imagen de `ancho` × `alto` puntos, a los `t` segundos de apretar;
        /// `va`: lo que queda al soltar (1 a 0); `m`: segundos desde el Momento mágico (nil: no hubo).
        static func particula(_ q: Int, _ f: Int, celda c: Double, ancho w: Double, alto h: Double, t: Double, va: Double = 1,
                              m: Double? = nil) -> Estado {
            var e = Estado()
            let (h1, h2, h3) = azar(q, f)
            let jit = 0.75 + 0.5 * h1, giro = (h2 - 0.5) * 0.7, fase = h3 * 2 * Double.pi
            let px = (Double(q) + 0.5) * c, py = (Double(f) + 0.5) * c
            // La ola: nace abajo al centro y cruza la imagen en `cruza`.
            let ox = w / 2, oy = h, lejos = ((w / 2) * (w / 2) + h * h).squareRoot(), v = lejos / cruza
            let rx = px - ox, ry = py - oy, r = max(1e-6, (rx * rx + ry * ry).squareRoot())
            let tau = t - golpe - r / v
            if tau > -0.04 {
                let env = tau > 0 ? exp(-tau / caida) : 0
                let amp = c * empuje * (0.6 + 0.4 * (1 - r / lejos)) * jit * va
                let desp = amp * env * sin(2 * Double.pi / periodo * max(0, tau)), an = atan2(ry, rx) + giro
                e.dx += cos(an) * desp
                e.dy += sin(an) * desp
                e.alza = max(e.alza, env * suave(0, 0.06, tau) * va)
                e.suelta = max(e.suelta, suave(-0.03, 0.04, tau) * exp(-max(0, tau) / rompe) * va)
            }
            // La orilla suelta mientras se graba, respirando despacio.
            let borde = min(px, w - px, py, h - py) / c
            let bo = suave(golpe + 0.6, golpe + 1.2, t) * va * orilla * exp(-max(0, borde) / 1.4)
            if bo > e.suelta {
                e.suelta = bo
                let ss = sin(t * 1.3 + fase) * c * 0.35 * bo
                e.dx += ss * cos(fase)
                e.dy += ss * sin(fase)
            }
            // El Momento mágico: desde el centro se doran y se levantan.
            if let m, m.isFinite {
                let cx = w / 2, cy = h / 2, dc = max(1e-6, (cx * cx + cy * cy).squareRoot())
                let mx = px - cx, my = py - cy, rm = max(1e-6, (mx * mx + my * my).squareRoot())
                let tm = m - rm / (dc / Magia.cruza)
                if tm > -0.03 {
                    let gm = suave(-0.02, 0.05, tm) * exp(-max(0, tm) / Magia.oro) * va
                    e.oro = gm
                    e.suelta = max(e.suelta, gm * 0.75)
                    let em = exp(-max(0, tm) / 0.4)
                    let dm = c * Magia.empuje * em * sin(2 * Double.pi / Magia.periodo * max(0, tm)) * jit * va
                    let am = atan2(my, mx) + giro * 0.6
                    e.dx += cos(am) * dm
                    e.dy += sin(am) * dm
                    e.alza = max(e.alza, em * suave(0, 0.05, tm) * va)
                }
            }
            return e
        }

        /// El lado de la partícula dibujada: quieta llena su celda (la imagen se ve entera); suelta se encoge y deja ver el
        /// hueco; lo que se levanta crece un poco.
        static func lado(_ e: Estado, celda c: Double) -> Double {
            c * (1.02 - 0.34 * min(1, e.suelta * 1.4) + 0.3 * e.alza)
        }

        /// Los números que el shader recibe, en el orden en que los lee (MomentoOla.metal): una sola fuente.
        static var tokens: [[Double]] {
            [[cruza, periodo, caida, rompe], [empuje, orilla, golpe, Magia.cruza], [Magia.oro, Magia.empuje, Magia.periodo, 0]]
        }
    }

    // MARK: - El Momento mágico en pantalla

    // Juan, 16-dic-2026: «cuando se hace el press más fuerte o se presiona el botón del momento mágico, debe haber un efecto en
    // pantalla… algo que tenga que ver con las ondas… el sonido o las partículas de polvo dorado… que demuestre que es un
    // momento distinto». Desde el centro de la imagen las partículas se doran y se levantan, laten dos anillos dorados, sube
    // polvo dorado de donde pasa el oro y suena una campanita de dos notas (`Sonido.campana`). Con «Reducir movimiento»: solo
    // el oro, un fundido sin viaje.
    enum Magia {
        /// Lo que tarda el oro en llegar del centro a las esquinas, lo que dura dorado y el salto de las partículas.
        static let cruza = 0.55
        static let oro = 0.7
        static let empuje = 2.4
        static let periodo = 0.55
        /// Los dos anillos: cuándo nace cada uno (desde el mágico) y cuánto dura.
        static let latidos = [0.0, 0.14]
        static let latidoDura = 0.8
        /// El polvo que sube: cuántas motas y cuánto vive todo.
        static let cuantasMotas = 150
        static let cola = 2.2
        /// Entre un mágico y otro (nunca más de un destello por segundo).
        static let espera = 0.9

        /// ¿Puede haber otro mágico? (`ultima`: segundos del reloj del anterior).
        static func puede(ultima: Double?, ahora: Double) -> Bool {
            guard let u = ultima else { return true }
            return ahora - u >= espera - 1e-9
        }

        /// Cuándo empieza a verse (segundos desde que se apretó): nunca antes de que se vea la capa (pasado el golpe).
        static func inicio(ahora t: Double) -> Double { max(t, golpe + 0.1) }

        /// ¿Sigue vivo? (`m`: segundos desde el mágico).
        static func vivo(_ m: Double) -> Bool { m >= 0 && m < cola }

        /// Un anillo: su radio (fracción de la media diagonal) y su alfa; nil si no está.
        static func latido(_ m: Double, _ k: Int, va: Double = 1) -> (radio: Double, alfa: Double)? {
            guard latidos.indices.contains(k) else { return nil }
            let u = (m - latidos[k]) / latidoDura
            guard u >= 0, u <= 1 else { return nil }
            return (1.1 * (1 - pow(1 - u, 2.4)), 0.55 * pow(1 - u, 1.5) * va)
        }

        /// El brillo del centro (alfa).
        static func brillo(_ m: Double, va: Double = 1) -> Double { 0.16 * exp(-max(0, m) / 0.35) * va }

        /// Cuánto oro a una distancia `r` del centro (fracción de la media diagonal), para «Reducir movimiento» (sin viaje: parejo).
        static func dorado(_ m: Double, r: Double, reducir: Bool, va: Double = 1) -> Double {
            let tm = reducir ? m : m - r * cruza
            return suave(-0.02, 0.05, tm) * exp(-max(0, tm) / oro) * va
        }

        /// Una mota de polvo: dónde nace (fracción de la imagen), cuándo sale (la alcanza el oro), cuánto vive, sube y se mece.
        struct Mota: Equatable {
            var x: Double
            var y: Double
            var sale: Double
            var vida: Double
            var sube: Double
            var lado: Double
            var tamano: Double
            var fase: Double
        }

        static func motas(semilla s: UInt32) -> [Mota] {
            var a = Azar(s)
            return (0 ..< cuantasMotas).map { _ -> Mota in
                let x = a.siguiente(), y = a.siguiente()
                let r = min(1, (((x - 0.5) * (x - 0.5) + (y - 0.5) * (y - 0.5)).squareRoot()) / 0.7071)
                return Mota(x: x, y: y, sale: r * cruza, vida: 1.1 + 1.1 * a.siguiente(), sube: 14 + 30 * a.siguiente(),
                            lado: (a.siguiente() - 0.5) * 16, tamano: 0.7 + 1.6 * a.siguiente() * a.siguiente(), fase: a.siguiente() * 6.28)
            }
        }

        /// La mota a los `m` segundos del mágico: cuánto se movió (puntos) y su alfa; nil si no se ve.
        static func ponerMota(_ p: Mota, m: Double, va: Double = 1) -> (dx: Double, dy: Double, alfa: Double)? {
            let tt = m - p.sale
            guard tt >= 0, tt <= p.vida else { return nil }
            let u = tt / p.vida
            let a = sin(Double.pi * u) * (0.75 + 0.25 * sin(tt * 3 + p.fase)) * va
            return (p.lado * u + 3 * sin(tt * 1.7 + p.fase), -p.sube * tt, a)
        }
    }

    // MARK: - El sonido (propio, sintetizado)

    /// ¿Puede sonar? Nunca en una llamada (la de Alma o una de teléfono) ni con el Modo calle o la conferencia escuchando:
    /// ahí no se toca la sesión de audio (la onda y el polvo sí se ven).
    static func puedeSonar(enLlamada: Bool, escuchando: Bool) -> Bool { !enLlamada && !escuchando }

    /// El sonido de tiempo detenido, en muestras (mono, de -1 a 1). Tres partes:
    ///   · `entrada`: la subida en reversa (ruido que se abre y un tono que sube) que termina en el golpe grave y apagado a los
    ///     `golpe` segundos, y la cinta que se frena (un acorde que baja de tono hasta pararse).
    ///   · `bucle`: mientras graba, un latido lento (dos golpecitos, cada 1,2 s) y un brillo suave arriba; se repite sin costura.
    ///   · `salida`: al soltar, el barrido de vuelta.
    enum Sonido {
        static let tasa = 44_100.0
        /// Lo más fuerte que llega (encima de la música, sin taparla).
        static let tope: Float = 0.7
        static let entradaDura = 1.8
        static let bucleDura = 2.4
        static let latido = 1.2
        static let salidaDura = 0.55

        /// Un filtro de un polo (pasa-bajos) que se puede mover muestra a muestra.
        struct Filtro {
            var y = 0.0
            mutating func paso(_ x: Double, corte: Double, tasa: Double) -> Double {
                let a = 1 - exp(-2 * Double.pi * corte / tasa)
                y += a * (x - y)
                return y
            }
        }

        static func ruido(_ a: inout MomentoEfectosReglas.Azar) -> Double { a.siguiente() * 2 - 1 }

        /// La subida en reversa, el golpe y la cinta que se frena.
        static func entrada(tasa sr: Double = tasa) -> [Float] {
            let n = Int(entradaDura * sr)
            let golpe = MomentoEfectosReglas.golpe
            var r = [Float](repeating: 0, count: n)
            var az = MomentoEfectosReglas.Azar(0xA11A_0001)
            var f1 = Filtro(), f2 = Filtro(), f3 = Filtro(), f4 = Filtro()
            var fase = 0.0, faseG = 0.0
            var fases = [0.0, 0.0, 0.0]
            let acorde = [220.0, 277.18, 329.63]
            var cinta = 0.0
            for i in 0 ..< n {
                let t = Double(i) / sr
                var x = 0.0
                if t < golpe {
                    // La subida en reversa: crece cada vez más rápido y se corta en seco en el golpe (5 ms de borde).
                    let u = t / golpe
                    let env = pow(u, 3) * min(1, (golpe - t) / 0.005)
                    let corte = 300 * pow(20, u)
                    x += 0.24 * env * f1.paso(ruido(&az), corte: corte, tasa: sr) * 2.2
                    let tono = 180 * pow(2, u)
                    fase += 2 * Double.pi * tono / sr
                    let voz: Double = sin(fase) + 0.35 * sin(2 * fase)
                    x += 0.12 * pow(u, 2.5) * voz * min(1, (golpe - t) / 0.005)
                } else {
                    let d = t - golpe
                    // El golpe grave y apagado: un seno que cae de tono (con su armónico, para que se oiga en la bocina del teléfono), con
                    // un roce de ruido opaco.
                    let fg = 42 + 70 * exp(-d / 0.03)
                    faseG += 2 * Double.pi * fg / sr
                    let grave: Double = sin(faseG) + 0.3 * sin(2 * faseG)
                    let golpeX = 0.55 * exp(-d / 0.28) * grave * min(1, d / 0.002)
                    let roce = 0.15 * exp(-d / 0.012) * f2.paso(ruido(&az), corte: 900, tasa: sr)
                    x += tanh(1.8 * (golpeX + roce)) / tanh(1.8)
                    // La cinta que se frena: el acorde sigue sonando cada vez más lento (baja de tono) hasta pararse.
                    let v = exp(-d / 0.35)
                    cinta = min(1, d / 0.02) * pow(v, 0.6)
                    var acordeX = 0.0
                    for k in 0 ..< 3 {
                        fases[k] += 2 * Double.pi * acorde[k] * v / sr
                        let nota: Double = sin(fases[k]) + 0.3 * sin(2 * fases[k])
                        acordeX += nota
                    }
                    x += 0.12 / 3 * cinta * f3.paso(acordeX, corte: 150 + 2000 * v, tasa: sr)
                }
                // El final, sin chasquido.
                let fin = min(1, (entradaDura - t) / 0.05)
                r[i] = Float(f4.paso(x, corte: 9000, tasa: sr) * fin)
            }
            return ajustar(r)
        }

        /// El latido lento y el brillo suave: dura justo `bucleDura` y cada frecuencia cabe entera, así se repite sin costura.
        static func bucle(tasa sr: Double = tasa) -> [Float] {
            let n = Int(bucleDura * sr)
            var r = [Float](repeating: 0, count: n)
            var f = Filtro()
            // Los golpecitos del latido (lub-dub): a los 0,05 s y a los 0,05 + 1,2 s; cada uno se apaga antes del siguiente.
            let golpes: [(t: Double, nivel: Double)] = [(0.05, 0.30), (0.23, 0.18), (0.05 + latido, 0.30), (0.23 + latido, 0.18)]
            // El brillo: tres senos agudos que caben enteros en el bucle, con un vaivén lento que también cabe entero.
            let brillos: [(f: Double, vaiven: Double, fase: Double)] = [(1760, 1, 0), (2637, 2, 2.1), (3520, 3, 4.2)]
            for i in 0 ..< n {
                let t = Double(i) / sr
                var x = 0.0
                for g in golpes where t >= g.t {
                    let d = t - g.t
                    let tono = 48 + 14 * exp(-d / 0.04)
                    let fi = 2 * Double.pi * tono * d
                    let lub: Double = sin(fi) + 0.45 * sin(2 * fi) + 0.2 * sin(3 * fi)
                    x += g.nivel * exp(-d / 0.09) * lub * min(1, d / 0.003)
                }
                x = f.paso(x, corte: 700, tasa: sr) * 1.6
                for b in brillos {
                    let fr = (b.f * bucleDura).rounded() / bucleDura
                    let am: Double = 0.5 + 0.5 * sin(2 * Double.pi * b.vaiven * t / bucleDura + b.fase)
                    let brillo: Double = sin(2 * Double.pi * fr * t)
                    x += 0.012 * am * brillo
                }
                r[i] = Float(x)
            }
            return ajustar(r)
        }

        /// El barrido de vuelta: el ruido se cierra y el tono baja.
        static func salida(tasa sr: Double = tasa) -> [Float] {
            let n = Int(salidaDura * sr)
            var r = [Float](repeating: 0, count: n)
            var az = MomentoEfectosReglas.Azar(0xA11A_0002)
            var f = Filtro()
            var fase = 0.0
            for i in 0 ..< n {
                let t = Double(i) / sr
                let u = t / salidaDura
                let env = min(1, t / 0.02) * pow(1 - u, 2)
                let corte = 5000 * pow(300.0 / 5000, u)
                var x = 0.16 * env * f.paso(ruido(&az), corte: corte, tasa: sr) * 2.2
                let tono = 360 * pow(0.5, u)
                fase += 2 * Double.pi * tono / sr
                x += 0.08 * env * sin(fase)
                r[i] = Float(x)
            }
            return ajustar(r)
        }

        /// La campanita del Momento mágico: dos notas de campana, suaves y cortas (la segunda a los `campanaSegunda` s), con sus
        /// parciales de campana; empieza y termina sin chasquido.
        static let campanaDura = 1.3
        static let campanaSegunda = 0.12
        static let campanaNotas = [1318.51, 1975.53]

        static func campana(tasa sr: Double = tasa) -> [Float] {
            let n = Int(campanaDura * sr)
            var r = [Float](repeating: 0, count: n)
            let parciales: [(k: Double, nivel: Double, cae: Double)] = [(1, 1, 0.45), (2.76, 0.35, 0.22), (5.4, 0.12, 0.1)]
            for i in 0 ..< n {
                let t = Double(i) / sr
                var x = 0.0
                for (j, f) in campanaNotas.enumerated() {
                    let d = t - Double(j) * campanaSegunda
                    guard d >= 0 else { continue }
                    let ataque = min(1, d / 0.004)
                    for p in parciales { x += 0.16 * p.nivel * ataque * exp(-d / p.cae) * sin(2 * Double.pi * f * p.k * d) }
                }
                r[i] = Float(x * min(1, (campanaDura - t) / 0.05))
            }
            return ajustar(r)
        }

        /// Nunca pasa del tope (encima de la música, sin taparla ni saturar).
        static func ajustar(_ r: [Float]) -> [Float] {
            let pico = r.reduce(Float(0)) { max($0, abs($1)) }
            guard pico > tope else { return r }
            let k = tope / pico
            return r.map { $0 * k }
        }

        /// El momento más fuerte (segundos), para las pruebas: el golpe tiene que caer donde cae el golpe en la mano.
        static func picoEn(_ r: [Float], tasa sr: Double = tasa) -> Double {
            var mejor = 0, pico: Float = 0
            for (i, v) in r.enumerated() where abs(v) > pico { pico = abs(v); mejor = i }
            return Double(mejor) / sr
        }
    }
}
