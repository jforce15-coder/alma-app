import Foundation

/// La Guía de camino 3D (prototipo aprobado por Juan el 23-nov-2026): la lógica pura, sin pantalla ni GPS, para probarla
/// sola (Pruebas/GuiaCamino). La usan Guia3D.swift (la escena) y MapaCamino.swift (las vistas).
///   · Vistas: «3D + minimapa» (la 3D a pantalla completa y un minimapa redondo abajo a la izquierda), «Dividida»
///     (vertical: 3D arriba 55 % y mapa abajo 45 %; horizontal e iPad: lado a lado, mapa 42 % y 3D 58 %), «Mapa» y «3D».
///   · Por defecto: teléfono vertical → 3D + minimapa; teléfono horizontal e iPad → Dividida. Lo que eliges se respeta.
///   · Tú en la 3D: la ruta real en metros, corrida a tu carril (carro), a la ciclovía (bici) o a la acera (a pie). Entre
///     una ubicación del GPS y la siguiente avanzas suave a tu velocidad y te acercas sin brincos a lo que dice el GPS.
extension GuiaPantalla {
    enum Vista: String, CaseIterable, Equatable {
        case mini, dividida, mapa, tres

        var nombre: String {
            switch self {
            case .mini: return "3D + minimapa"
            case .dividida: return "Dividida"
            case .mapa: return "Mapa"
            case .tres: return "3D"
            }
        }
        var conTres: Bool { self != .mapa }
        var conMapa: Bool { self == .dividida || self == .mapa }
    }

    /// La forma de la pantalla: teléfono vertical, teléfono acostado (bajo) o grande (iPad, ventana amplia).
    enum Forma: Equatable { case vertical, horizontal, grande }

    static func forma(ancho: Double, alto: Double) -> Forma {
        if ancho < alto && ancho < 700 { return .vertical }
        return alto < 520 ? .horizontal : .grande
    }

    static func vistaPorDefecto(_ f: Forma) -> Vista { f == .vertical ? .mini : .dividida }

    /// La que elegiste (si elegiste) o la de por defecto.
    static func vista(elegida: Vista?, forma f: Forma) -> Vista { elegida ?? vistaPorDefecto(f) }

    /// El orden del selector (vertical: en columna; acostado: Mapa · Dividida · 3D y el minimapa).
    static func vistasDelSelector(_ f: Forma) -> [Vista] { f == .vertical ? [.mini, .dividida, .mapa, .tres] : [.mapa, .dividida, .tres, .mini] }

    /// Un rectángulo de la pantalla (puntos).
    struct Recuadro: Equatable {
        var x, y, ancho, alto: Double
        static let nada = Recuadro(x: 0, y: 0, ancho: 0, alto: 0)
    }

    /// Qué parte lleva la 3D en «Dividida» vertical y el mapa en «Dividida» lado a lado (el prototipo).
    static let parteTresVertical = 0.55
    static let parteMapaLado = 0.42

    /// Dónde va cada panel (la 3D y el mapa) en la pantalla; `.nada` si esa vista no lo lleva.
    static func paneles(_ v: Vista, _ f: Forma, ancho: Double, alto: Double) -> (tres: Recuadro, mapa: Recuadro) {
        let todo = Recuadro(x: 0, y: 0, ancho: ancho, alto: alto)
        switch v {
        case .mini, .tres: return (todo, .nada)
        case .mapa: return (.nada, todo)
        case .dividida:
            if f == .vertical {
                let a = (alto * parteTresVertical).rounded()
                return (Recuadro(x: 0, y: 0, ancho: ancho, alto: a), Recuadro(x: 0, y: a, ancho: ancho, alto: alto - a))
            }
            let m = (ancho * parteMapaLado).rounded()
            return (Recuadro(x: m, y: 0, ancho: ancho - m, alto: alto), Recuadro(x: 0, y: 0, ancho: m, alto: alto))
        }
    }

    // MARK: - El medio en la 3D

    /// Cómo se dibuja tu medio: bus y metro van como un vehículo grande por el carril.
    enum Medio3D: Equatable { case carro, bus, bici, pie }

    static func medio3D(_ medio: String) -> Medio3D {
        switch medio {
        case "carro": return .carro
        case "bus", "metro": return .bus
        case "bici": return .bici
        default: return .pie
        }
    }

    /// Cuánto se corre la ruta a la derecha del eje de la calle: al centro del carril de más a la derecha (carro, bus), a
    /// la ciclovía (o a la orilla del carril si no hay) o a la acera. Sin calle conocida, una de dos carriles.
    static func desplazamiento(_ m: Medio3D, calle: Calle?) -> Double {
        let c = calle ?? Calle(via: 0, nombre: "", clase: .autos, nodos: [], puntos: [], ida: 1, vuelta: 1, bici: false,
                               aceraDerecha: true, aceraIzquierda: true, maxKmh: 30, principal: false)
        switch m {
        case .carro, .bus: return c.clase == .autos ? c.medioAuto - MedidaCalle.carril / 2 : 0
        case .bici: return c.clase == .autos ? (c.bici ? c.medioAuto + 0.9 : c.medioAuto - 0.9) : 0.6
        case .pie: return c.clase == .autos ? c.medio + MedidaCalle.acera / 2 + 0.55 : 0.55
        }
    }

    /// La cámara de persecución de cada medio: atrás, alto, a dónde mira (m adelante) y su apertura (°). En vertical,
    /// más abierta y más alta (como el prototipo).
    struct Toma: Equatable { var atras, alto, mira, apertura: Double }

    static func toma(_ m: Medio3D, vertical: Bool) -> Toma {
        switch (m, vertical) {
        case (.carro, false): return Toma(atras: 22, alto: 14, mira: 14, apertura: 42)
        case (.carro, true): return Toma(atras: 19.5, alto: 15, mira: 30, apertura: 62)
        case (.bus, false): return Toma(atras: 28, alto: 17, mira: 16, apertura: 44)
        case (.bus, true): return Toma(atras: 25, alto: 18, mira: 32, apertura: 62)
        case (.bici, false): return Toma(atras: 9, alto: 5.5, mira: 8, apertura: 48)
        case (.bici, true): return Toma(atras: 7, alto: 5.5, mira: 13, apertura: 66)
        case (.pie, false): return Toma(atras: 6.5, alto: 3.8, mira: 6, apertura: 52)
        case (.pie, true): return Toma(atras: 5.5, alto: 3.6, mira: 9, apertura: 66)
        }
    }

    /// Metros de mapa por punto del minimapa (más de cerca a pie).
    static func escalaMini(_ m: Medio3D) -> Double {
        switch m {
        case .carro, .bus: return 1.6
        case .bici: return 1.0
        case .pie: return 0.7
        }
    }
}

/// La ruta en metros locales, muestreada cada ~2 m: dónde estás (`s`, metros desde el inicio) y hacia dónde va.
struct RutaLocal: Equatable {
    private(set) var puntos: [P2] = []
    private(set) var acum: [Double] = []
    var total: Double { acum.last ?? 0 }
    var vacia: Bool { puntos.count < 2 }

    init() {}

    /// `l`: cuánto correr cada punto a la derecha (uno por punto, o uno para todos).
    init(_ base: [P2], desplazamiento l: [Double] = [0], paso: Double = 2) {
        let corrida = base.count >= 2 ? Polilinea.desplazar(base, l.isEmpty ? [0] : l) : base
        var pts: [P2] = []
        for i in 0..<corrida.count {
            if i == 0 { pts.append(corrida[0]); continue }
            let a = corrida[i - 1], b = corrida[i], d = a.dist(b)
            guard d > 0.01 else { continue }
            let n = max(1, Int((d / paso).rounded(.up)))
            for k in 1...n { pts.append(a + (b - a) * (Double(k) / Double(n))) }
        }
        puntos = pts
        var ac: [Double] = pts.isEmpty ? [] : [0]
        if pts.count > 1 { for i in 1..<pts.count { ac.append(ac[i - 1] + pts[i].dist(pts[i - 1])) } }
        acum = ac
    }

    private func indice(_ s: Double) -> Int {
        var lo = 0, hi = acum.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if acum[m] <= s { lo = m } else { hi = m } }
        return lo
    }

    /// El tramo (entre el punto i y el i+1) donde cae `s`.
    func segmento(_ s: Double) -> Int { puntos.count < 2 ? 0 : min(indice(min(max(s, 0), total)), puntos.count - 2) }

    func pose(_ s: Double) -> (p: P2, rumbo: Double) {
        guard puntos.count >= 2 else { return (puntos.first ?? P2(0, 0), .pi / 2) }
        let x = min(max(s, 0), total), i = min(indice(x), puntos.count - 2)
        let a = puntos[i], b = puntos[i + 1], l = max(1e-6, acum[i + 1] - acum[i])
        return (a + (b - a) * ((x - acum[i]) / l), atan2(b.y - a.y, b.x - a.x))
    }

    /// El `s` más cerca de `p`. Con `cerca`, busca solo ±`ventana` metros alrededor (para no saltar a otra parte de la
    /// ruta que pasa cerca).
    func proyectar(_ p: P2, cerca: Double? = nil, ventana: Double = 250) -> (s: Double, d: Double) {
        guard puntos.count >= 2 else { return (0, puntos.first.map { $0.dist(p) } ?? .infinity) }
        var i0 = 0, i1 = puntos.count - 2
        if let c = cerca { i0 = indice(max(0, c - ventana)); i1 = min(puntos.count - 2, indice(min(total, c + ventana)) + 1) }
        var mejor = (s: 0.0, d: Double.infinity)
        for i in i0...max(i0, i1) {
            let a = puntos[i], b = puntos[i + 1], ab = b - a, l2 = ab.x * ab.x + ab.y * ab.y
            let t = l2 > 0 ? min(1, max(0, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / l2)) : 0
            let d = (a + ab * t).dist(p)
            if d < mejor.d { mejor = (acum[i] + (acum[i + 1] - acum[i]) * t, d) }
        }
        return mejor
    }

    /// Solo lo que falta (desde `s`), para dibujar tu camino en azul.
    func desde(_ s: Double) -> [P2] {
        guard puntos.count >= 2 else { return puntos }
        let i = min(indice(max(0, s)), puntos.count - 2)
        return [pose(s).p] + puntos[(i + 1)...]
    }
}

/// Tú sobre la ruta, cuadro a cuadro: avanzas a tu velocidad y te acercas suave a lo que dice el GPS (nunca un brinco,
/// nunca para atrás más de lo necesario). Sin GPS nuevo, sigues a la última velocidad hasta 3 s y luego frenas.
struct SeguidorRuta: Equatable {
    var s: Double = 0
    var v: Double = 0
    private(set) var gpsS: Double?
    private(set) var gpsV: Double = 0
    private(set) var desde: Double = 0
    private(set) var listo = false

    /// Una ubicación nueva: `s` medido sobre la ruta, la velocidad del GPS y el segundo en que llegó.
    mutating func gps(s medido: Double, v vel: Double, t: Double) {
        gpsS = medido; gpsV = max(0, vel.isFinite ? vel : 0); desde = t
        if !listo { s = medido; v = gpsV; listo = true }
    }

    /// Avanza `dt` segundos (en el segundo `t`). Devuelve el nuevo `s`.
    @discardableResult
    mutating func avanzar(dt: Double, t: Double, total: Double) -> Double {
        guard listo, let g = gpsS, dt > 0, dt.isFinite else { return s }
        let edad = max(0, t - desde)
        // Lo que diría el GPS ahora (a su velocidad, hasta 3 s; después se va quedando).
        let objetivoV = edad < 3 ? gpsV : gpsV * max(0, 1 - (edad - 3) / 2)
        let objetivo = g + gpsV * min(edad, 3)
        v += (objetivoV - v) * min(1, dt * 2)
        var nuevo = s + v * dt
        let error = objetivo - nuevo
        if abs(error) > 60 { nuevo = objetivo }          // brincó la ruta (recalculó): sin animación
        else { nuevo += error * min(1, dt * 1.5) }
        s = min(max(0, nuevo), total)
        return s
    }
}
