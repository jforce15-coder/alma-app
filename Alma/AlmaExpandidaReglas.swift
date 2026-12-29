import Foundation

/// ALMA EXPANDIDA (Juan, 28-dic-2026; Decisión 227 del Hub): Alma absorbe la pantalla y quedan solo sus ojos. Las reglas del
/// gesto de dos dedos, el lugar de los ojos y el Cuadrito: las mismas de AlmaExpandida.reglas (js/alma-expandida.js del Hub),
/// con los números de RocaTokens.Expandida. Sin pantalla: se prueban en Pruebas/AlmaExpandida/main.swift.
enum AlmaExpandidaReglas {
    typealias T = RocaTokens.Expandida
    static let accionPuente = "expandida"
    static let funcionCuadrito = "AlmaExpandida.cuadrito"
    static let llaveBrillo = "almaExpandidaBrillo"

    static func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, x)) }
    static func goma(_ x: Double, _ lim: Double) -> Double { lim * (1 - exp(-x / lim)) }
    static func suave(_ x: Double) -> Double { let t = clamp(x, 0, 1); return t * t * (3 - 2 * t) }

    // MARK: - El gesto

    struct Gesto {
        var llena: Bool, s0: Double, q0: Double, L: Double, e0: Double
        var e = 0.0, v = 0.0, t: Double? = nil, arm = false, q: Double, golpe = false
    }

    /// Cuánto se abrieron los dedos desde s0, con un colchón para que dé igual empezar juntos o separados.
    static func abren(_ s0: Double, _ s: Double) -> Double { (s + T.cojin) / (s0 + T.cojin) - 1 }

    /// ve: cuántas veces su tamaño mide la piedra en ese momento; L: ln(llena / chica).
    static func empieza(s0: Double, ve: Double, L: Double) -> Gesto {
        let tope = 1 + goma(T.umbral, T.goma), llena = ve > tope + 0.02, x = clamp(ve - 1, 0, T.goma * 0.98), q = log(max(0.01, ve)) / L
        return Gesto(llena: llena, s0: s0, q0: q, L: L, e0: llena ? 0 : min(T.umbral * 0.98, -T.goma * log(1 - x / T.goma)), q: q)
    }

    /// Los dedos van en s (t en segundos). g.q: a dónde va la piedra (0 chica, 1 llena); g.golpe: cruzó la raya.
    static func mueve(_ g: inout Gesto, s: Double, t: Double) {
        let r = abren(g.s0, s) + 1, e = g.llena ? r : (1 + g.e0) * r - 1, a = g.arm
        if let u = g.t, t > u { g.v += ((e - g.e) / max(0.004, t - u) - g.v) * 0.5 }
        g.e = e; g.t = t
        if g.llena {
            g.arm = a ? r < T.cierra + T.vuelve : r < T.cierra
            g.q = clamp(r < 1 ? g.q0 + log(max(0.01, r)) / g.L * 1.25 : g.q0 + goma(r - 1, 0.3) * 0.06, 0, 1.03)
        } else {
            g.arm = a ? e > T.umbral - T.vuelve : e >= T.umbral
            g.q = g.arm ? clamp(0.86 + (e - T.umbral) * 0.3, 0.8, 1) : log(e >= 0 ? 1 + goma(e, T.goma) : 1 - goma(-e, 0.3) * 0.5) / g.L
        }
        g.golpe = g.arm != a
    }

    /// Al soltar: true queda llena, false vuelve. Un tirón corto cuenta por su velocidad; un roce, no.
    static func suelta(_ g: Gesto, t: Double? = nil) -> Bool {
        let va = g.e + tiron(g.v, g.t, t) * T.proyecta
        if g.llena { return !(g.arm ? va < T.cierra + T.vuelve : g.e < 1 - T.vuelve && va < T.cierra) }
        return g.arm ? va > T.umbral - T.vuelve : g.e >= T.minimo && va >= T.umbral
    }

    /// La velocidad que cuenta al soltar en t: si el dedo se paró antes, ya no es un tirón.
    private static func tiron(_ v: Double, _ ultimo: Double?, _ t: Double?) -> Double {
        guard let ultimo, let t else { return v }
        return t - ultimo > T.quietoDedo ? 0 : v
    }

    // MARK: - Lanzar a Alma con un dedo (rocaLanzaDe, rocaLanzaMueve y rocaLanzaSuelta de js/sa-nav.js)

    enum Eje { case sinDecidir, vertical, deLado }
    struct Lanza {
        var arriba: Double, abajo: Double
        var eje = Eje.sinDecidir, e = 0.0, v = 0.0, t: Double? = nil, arm = 0, y = 0.0, golpe = false, recto = true, puede = false
    }
    /// Empieza con el dedo en y: el recorrido es una parte del alto, sin pasar del sitio que hay hasta el borde.
    static func lanza(H: Double, y: Double) -> Lanza {
        let base = clamp(H * T.lanzaRecorrido, T.lanzaMin, T.lanzaMax)
        func r(_ sitio: Double) -> Double { max(T.lanzaPiso, min(base, sitio * T.lanzaSitio)) }
        return Lanza(arriba: r(y), abajo: r(H - y))
    }
    /// g.y: cuánto se corre la piedra. g.arm: -1 (arriba), 1 (abajo) o 0. siArriba y siAbajo: lo que se puede ahora.
    static func lanzaMueve(_ g: inout Lanza, dx: Double, dy: Double, t: Double, siArriba: Bool, siAbajo: Bool) {
        let ax = abs(dx), ay = abs(dy), a = g.arm
        g.golpe = false
        if g.eje == .sinDecidir {
            if (dx * dx + dy * dy).squareRoot() <= T.lanzaToma { return }
            if ay > ax * T.lanzaEje { g.eje = .vertical } else if ax > ay * T.lanzaEje { g.eje = .deLado }
        }
        guard g.eje == .vertical else { return }
        let e = dy / (dy < 0 ? g.arriba : g.abajo), s = dy < 0 ? -1 : 1, m = abs(e)
        if let u = g.t, t > u { g.v += ((e - g.e) / max(0.004, t - u) - g.v) * 0.5 }
        g.e = e; g.t = t; g.recto = ay > ax; g.puede = s < 0 ? siArriba : siAbajo
        g.arm = !g.recto || !g.puede ? 0 : a == s ? (m > T.umbral - T.vuelve ? s : 0) : m >= T.umbral ? s : 0
        g.golpe = g.arm != 0 && g.arm != a
        g.y = Double(s) * (g.puede ? (ay <= T.lanzaLibre ? ay : T.lanzaLibre + goma(ay - T.lanzaLibre, T.lanzaGoma)) : goma(ay, 22))
    }
    /// Al soltar: -1 arriba, 1 abajo, 0 rebota y no pasa nada.
    static func lanzaSuelta(_ g: Lanza, t: Double? = nil) -> Int {
        guard g.eje == .vertical, g.recto, g.puede else { return 0 }
        let s = g.e < 0 ? -1 : 1, va = (g.e + tiron(g.v, g.t, t) * T.proyecta) * Double(s)
        if g.arm != 0 { return va > T.umbral - T.vuelve ? g.arm : 0 }
        return abs(g.e) >= T.minimo && va >= T.umbral ? s : 0
    }

    // MARK: - La piedra y sus ojos

    struct Chica: Equatable { var d: Double, x: Double, y: Double }
    /// ojos: cuánto miden los ojos frente a su tamaño en la piedra; sube: su corrimiento en diámetros de la piedra;
    /// od y oy: el diámetro y el centro de los ojos en la pantalla.
    struct Pose: Equatable { var d: Double, x: Double, y: Double, k: Double, ojos: Double, sube: Double, od: Double, oy: Double }

    static func llena(_ W: Double, _ H: Double) -> Double { T.lleno * (W * W + H * H).squareRoot() }

    static func pose(_ b: Chica, W: Double, H: Double, q: Double, con: Double, ojoR: Double, ojoY: Double) -> Pose {
        let bajo = H < T.bajo, D1 = llena(W, H), L = log(D1 / b.d), d = b.d * exp(q * L), k = clamp((d - b.d) / (D1 - b.d), 0, 1.02)
        let od = min(W * T.ojosAncho, H * T.ojosAlto, T.ojosMax), y0 = bajo ? T.ojosYBajo : T.ojosY, y1 = bajo ? T.ojosYConBajo : T.ojosYCon
        let oy = H * (y0 + (y1 - y0) * con), x = b.x + (W / 2 - b.x) * k, y = b.y + (H / 2 - b.y) * k
        let chico = ojoR * b.d, oj = chico * exp(clamp(q, 0, 1.02) * log(od / chico)), ke = oj / (ojoR * d)
        var ye = b.y + ojoY * b.d / 2; ye += (oy - ye) * k
        return Pose(d: d, x: x, y: y, k: k, ojos: ke, sube: (ye - y - ke * ojoY * d / 2) / d, od: oj, oy: ye)
    }

    /// Cuánto se ve el brillo del borde: nace cuando la piedra ya casi llena la pantalla (antes manda el halo: nunca los dos).
    static func borde(_ k: Double) -> Double { suave((k - 0.5) / 0.42) }
    static func halo(_ k: Double) -> Double { 1 - suave(k / 0.5) }

    // MARK: - El resorte (respuesta en segundos y amortiguación), interrumpible en cualquier momento

    struct Resorte: Equatable {
        var x = 0.0, v = 0.0, a = 0.0, r = 0.5, z = 0.86
        mutating func ve(a t: Double, _ p: [Double]) { a = t; r = p[0]; z = p[1] }
        mutating func pon(_ t: Double) { x = t; a = t; v = 0 }
        mutating func paso(_ dt: Double) {
            let w = 2 * Double.pi / max(0.05, r), n = max(1, Int((min(0.05, max(0, dt)) / 0.002).rounded(.up))), h = min(0.05, max(0, dt)) / Double(n)
            for _ in 0..<n { v += (w * w * (a - x) - 2 * z * w * v) * h; x += v * h }
        }
        var quieto: Bool { abs(x - a) < 0.004 && abs(v) < 0.04 }
    }

    // MARK: - En la llamada se queda llena (Juan, 28-dic-2026)

    /// Quién quiere sacarla de la pantalla llena. persona: Volver, dos dedos, Terminar · ver: pidió ver más · fin: se acabó la
    /// llamada y no volvió en `margen` · llega: algo que nadie pidió (una tarjeta, un aviso, el chat que abre Alma).
    enum Motivo: CaseIterable { case persona, ver, fin, llega }
    /// La única que lo decide (R.sale de js/alma-expandida.js del Hub).
    static func sale(_ m: Motivo, llamada: Bool) -> Bool { m == .persona || m == .ver || (m == .fin && !llamada) }
    /// Lo que se espera a que vuelva una llamada que se cortó, y cuánto se queda el botón Ver (segundos).
    static let margen = 3.0, verDura = 10.0

    enum Pide { case no, algo, ya }
    /// ¿Pidió ver algo? ya: más de lo que hay («muéstrame más», «enséñamelo»); algo: lo que Alma todavía trae («enséñame las
    /// fotos»). Los mismos casos que R.pideVer del Hub.
    static func pideVer(_ texto: String) -> Pide {
        let llano = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        let t = " " + llano.lowercased().split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).joined(separator: " ") + " "
        func hay(_ r: String) -> Bool { t.range(of: r, options: .regularExpression) != nil }
        if hay(" no (me |lo |la |los |las )*(muestres|ensenes|quiero ver|quiero mas)") { return .no }
        if hay(" (muestra|ensena)(me|nos)?(lo|la|los|las) | (quiero|dejame|puedo|quisiera) ver(lo|la|los|las) | ver mas | mas (informacion|detalles?) | en (la )?pantalla | (muestra|ensena)(me|nos) (mas|todo|eso|esto|la tarjeta|el tablero) ") { return .ya }
        return hay(" (muestra|ensena)(me|nos) | (quiero|dejame|puedo|quisiera) ver (?!si |que |a )") ? .algo : .no
    }

    // MARK: - El Cuadrito: un dato a la vez, se va solo

    enum Clase: String { case giro, traduccion, mensaje, dato }
    struct Cuadro: Equatable { var clase: Clase, giro: String, grande: String, chico: String }

    static func cuadro(clase: Clase, giro: String = "", grande: String, chico: String = "", calle: Bool) -> Cuadro? {
        func c(_ t: String, _ n: Int) -> String {
            let u = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            return u.count > n ? String(u.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…" : u
        }
        var o = Cuadro(clase: clase, giro: c(giro, 12), grande: c(grande, 64), chico: c(chico, 44))
        if clase == .mensaje && calle { o.grande = o.chico.isEmpty ? "Tienes un mensaje" : "Te escribió " + o.chico; o.chico = "" }
        return o.grande.isEmpty ? nil : o
    }
    static func dura(_ o: Cuadro) -> Double {
        let n = (o.grande + " " + o.chico).split(separator: " ").count
        return clamp(Double(n) * T.cuadritoPalabra + 1.6, T.cuadritoMin, T.cuadritoMax)
    }
    static func peso(_ o: Cuadro?) -> Int { guard let o else { return 0 }; return o.clase == .giro ? 3 : o.clase == .traduccion ? 2 : 1 }

    /// El giro para la página ({ clase, giro, grande, chico }): la distancia en grande y qué hacer en chico.
    static func giroPagina(giro: String, faltan: String, que: String) -> [String: Any] {
        ["clase": "giro", "giro": giro, "grande": faltan.isEmpty ? que : faltan, "chico": faltan.isEmpty ? "" : que]
    }
}
