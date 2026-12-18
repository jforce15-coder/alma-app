import Foundation

/// El mapa de la Guía de camino 3D (Juan, 23-nov-2026: «el 3D de navegación y sus diferentes pantallas están bien»): las
/// vías reales de OpenStreetMap alrededor de la ruta (Overpass, sin llave) con su forma: highway, lanes, lanes:forward,
/// oneway, sidewalk, cycleway, maxspeed, name. De aquí salen la escena 3D (Guia3D.swift), el minimapa y la simulación de
/// lo gris (FuenteSimulada). Lógica pura, sin pantalla ni red, para probarla sola (Pruebas/GuiaCamino).
///   · Coordenadas locales en metros: x al este, y al norte, desde un origen fijo del viaje.
///   · Si no hay datos (sin red, Overpass ocupado), `generico` arma una calle de dos carriles sobre la ruta con cruces cada
///     110 m: la escena nunca queda vacía.
///   · Overpass se pide por zonas de 0,01° (~1,1 km), se guarda en el teléfono y tiene un tope de pedidos (LimiteOSM).

struct P2: Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    static func + (a: P2, b: P2) -> P2 { P2(a.x + b.x, a.y + b.y) }
    static func - (a: P2, b: P2) -> P2 { P2(a.x - b.x, a.y - b.y) }
    static func * (a: P2, k: Double) -> P2 { P2(a.x * k, a.y * k) }
    var largo: Double { (x * x + y * y).squareRoot() }
    func dist(_ b: P2) -> Double { (self - b).largo }
}

/// lat/lng ⇄ metros locales (equirectangular: sobra para unos kilómetros).
struct Proyeccion: Equatable {
    var origen: GuiaPunto
    private var kx: Double { 111_320 * cos(origen.lat * .pi / 180) }
    private let ky = 110_540.0

    init(origen: GuiaPunto) { self.origen = origen }

    func metros(_ p: GuiaPunto) -> P2 { P2((p.lng - origen.lng) * kx, (p.lat - origen.lat) * ky) }
    func metros(lat: Double, lng: Double) -> P2 { metros(GuiaPunto(lat: lat, lng: lng)) }
    func punto(_ m: P2) -> GuiaPunto { GuiaPunto(lat: origen.lat + m.y / ky, lng: origen.lng + m.x / kx) }
}

/// Una vía de OpenStreetMap ya en metros: sus nodos (para encontrar los cruces) y sus etiquetas.
struct OSMVia: Equatable {
    var id: Int64
    var nodos: [Int64]
    var puntos: [P2]
    var tags: [String: String]
}

/// Un edificio: su planta (en metros) y su alto.
struct OSMEdificio: Equatable {
    var puntos: [P2]
    var alto: Double
}

/// Lo que se ve y por dónde se circula. Medidas del prototipo aprobado: carril 3,3 m, acera 3,5 m, ciclovía 1,8 m.
enum MedidaCalle {
    static let carril = 3.3
    static let acera = 3.5
    static let ciclovia = 1.8
}

/// Una calle por donde van carros (o una peatonal o ciclovía), con su sección.
struct Calle: Equatable {
    enum Clase: Equatable { case autos, peatonal, ciclovia }
    var via: Int64
    var nombre: String
    var clase: Clase
    var nodos: [Int64]
    var puntos: [P2]
    /// Carriles en el sentido de la vía (ida) y al revés (vuelta). Una de un solo sentido tiene vuelta = 0.
    var ida: Int
    var vuelta: Int
    var bici: Bool
    var aceraDerecha: Bool
    var aceraIzquierda: Bool
    var maxKmh: Double
    var principal: Bool

    /// Medio ancho de los carriles de autos y medio ancho total (con la ciclovía).
    var medioAuto: Double { Double(ida + vuelta) * MedidaCalle.carril / 2 }
    var medio: Double {
        switch clase {
        case .autos: return medioAuto + (bici ? MedidaCalle.ciclovia : 0)
        case .peatonal: return 1.6
        case .ciclovia: return 1.3
        }
    }

    /// Centro (desplazamiento a la derecha del eje, en el sentido de la vía) del carril `i` de ida (0 = el de más a la
    /// izquierda de la ida) o de vuelta (`i` contado igual, desde el centro).
    func carril(ida esIda: Bool, _ i: Int) -> Double {
        let izq = -medioAuto
        if esIda { return izq + (Double(vuelta + i) + 0.5) * MedidaCalle.carril }
        return izq + (Double(vuelta - i) - 0.5) * MedidaCalle.carril
    }

    /// Lee las etiquetas de una vía; nil si no es para andar (ni carros, ni gente, ni bicis).
    static func desde(_ v: OSMVia) -> Calle? {
        let hw = v.tags["highway"] ?? ""
        let autos = ["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street",
                     "service", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"]
        let gente = ["pedestrian", "footway", "path", "steps"]
        guard v.puntos.count >= 2 else { return nil }
        var puntos = v.puntos, nodos = v.nodos
        let clase: Clase
        if autos.contains(hw) { clase = .autos } else if gente.contains(hw) { clase = .peatonal } else if hw == "cycleway" { clase = .ciclovia } else { return nil }
        let principal = ["motorway", "trunk", "primary", "secondary"].contains(hw.replacingOccurrences(of: "_link", with: ""))
        let nombre = v.tags["name"] ?? ""
        guard clase == .autos else {
            return Calle(via: v.id, nombre: nombre, clase: clase, nodos: nodos, puntos: puntos, ida: 0, vuelta: 0, bici: clase == .ciclovia,
                         aceraDerecha: false, aceraIzquierda: false, maxKmh: clase == .ciclovia ? 18 : 5, principal: false)
        }
        // Sentido: oneway=-1 es al revés del dibujo.
        let ow = v.tags["oneway"] ?? (hw.hasPrefix("motorway") ? "yes" : "no")
        if ow == "-1" { puntos.reverse(); nodos.reverse() }
        let unSentido = ow == "yes" || ow == "1" || ow == "true" || ow == "-1"
        let porDefecto: Int
        switch hw {
        case "motorway", "trunk": porDefecto = 4
        case "primary": porDefecto = 4
        case "service": porDefecto = unSentido ? 1 : 2
        default: porDefecto = 2
        }
        var total = max(1, numero(v.tags["lanes"]).map { Int($0) } ?? (unSentido ? max(1, porDefecto / 2) : porDefecto))
        var ida: Int, vuelta: Int
        if unSentido {
            ida = total; vuelta = 0
        } else {
            total = max(2, total)
            ida = numero(v.tags["lanes:forward"]).map { Int($0) } ?? (total + 1) / 2
            ida = min(max(1, ida), total - 1)
            vuelta = numero(v.tags["lanes:backward"]).map { Int($0) } ?? (total - ida)
            vuelta = max(1, vuelta)
        }
        let cw = [v.tags["cycleway"], v.tags["cycleway:both"], v.tags["cycleway:right"], v.tags["cycleway:left"]].compactMap { $0 }
        let bici = cw.contains { $0 == "lane" || $0 == "track" || $0 == "opposite_lane" }
        let sw = v.tags["sidewalk"] ?? v.tags["sidewalk:both"] ?? ""
        let sinAcera = ["motorway", "trunk", "motorway_link", "trunk_link", "service"].contains(hw)
        var der = !sinAcera, izq = !sinAcera
        switch sw {
        case "both", "yes": der = true; izq = true
        case "right": der = true; izq = false
        case "left": der = false; izq = true
        case "no", "none", "separate": der = false; izq = false
        default: break
        }
        if ow == "-1" { swap(&der, &izq) }
        let maxKmh = numero(v.tags["maxspeed"]) ?? (principal ? 50 : (hw == "living_street" ? 20 : 30))
        return Calle(via: v.id, nombre: nombre, clase: .autos, nodos: nodos, puntos: puntos, ida: ida, vuelta: vuelta, bici: bici,
                     aceraDerecha: der, aceraIzquierda: izq, maxKmh: maxKmh, principal: principal)
    }

    /// «50», «50 mph», «4;2» → el primer número.
    static func numero(_ s: String?) -> Double? {
        guard let s else { return nil }
        let n = s.prefix { $0.isNumber || $0 == "." }
        guard let d = Double(n), d > 0 else { return nil }
        return s.contains("mph") ? d * 1.609 : d
    }
}

/// Un cruce: un nodo que comparten dos o más calles de autos. Tiene semáforo (ciclo de 26 s, como el prototipo) y un eje
/// para repartir el verde: las calles que llegan cerca del eje van en el grupo 0; las de través, en el 1.
struct Cruce: Equatable {
    var nodo: Int64
    var punto: P2
    var eje: Double
    var desfase: Double
    /// El medio ancho de la calle más ancha que cruza (para saber dónde parar antes).
    var medio: Double
}

enum Semaforo: Equatable {
    case verde, ambar, rojo
    static let ciclo = 26.0

    /// La luz que ve quien llega por el grupo `grupo` (0 o 1) al cruce, en el segundo `t`.
    static func luz(_ c: Cruce, grupo: Int, t: Double) -> Semaforo {
        let p = GuiaPantalla.vuelta(t + c.desfase, ciclo)
        if grupo == 0 { return p < 10 ? .verde : (p < 12.5 ? .ambar : .rojo) }
        return p >= 13 && p < 23 ? .verde : (p >= 23 && p < 25.5 ? .ambar : .rojo)
    }

    /// El grupo de quien llega con rumbo `rumbo` (rad) a un cruce con eje `eje`.
    static func grupo(rumbo: Double, eje: Double) -> Int {
        var d = (rumbo - eje).truncatingRemainder(dividingBy: .pi)
        if d < 0 { d += .pi }
        return d < .pi / 4 || d > 3 * .pi / 4 ? 0 : 1
    }
}

/// Por dónde circula cada cosa: un carril (en su sentido), una ciclovía o una acera. Una polilínea en el sentido de la
/// marcha, medida por `u` (metros desde el inicio).
struct Pista: Equatable {
    enum Tipo: Equatable { case auto, bici, peaton }
    struct Parada: Equatable {
        var u: Double
        var cruce: Int
        var grupo: Int
    }
    var tipo: Tipo
    var calle: Int
    var puntos: [P2]
    var acum: [Double]
    var maxMs: Double
    var paradas: [Parada] = []
    /// Las pistas que siguen al final de esta (mismo tipo, empiezan donde esta termina).
    var siguientes: [Int] = []

    var largo: Double { acum.last ?? 0 }

    init(tipo: Tipo, calle: Int, puntos: [P2], maxMs: Double) {
        self.tipo = tipo; self.calle = calle; self.puntos = puntos; self.maxMs = maxMs
        var a: [Double] = [0]
        for i in 1..<max(1, puntos.count) { a.append(a[i - 1] + puntos[i].dist(puntos[i - 1])) }
        acum = a
    }

    /// Dónde y hacia dónde (rad, 0 = este, contra reloj) en `u`.
    func pose(_ u: Double) -> (p: P2, rumbo: Double) {
        guard puntos.count >= 2 else { return (puntos.first ?? P2(0, 0), 0) }
        let s = min(max(u, 0), largo)
        var lo = 0, hi = acum.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if acum[m] <= s { lo = m } else { hi = m } }
        let a = puntos[lo], b = puntos[lo + 1], l = max(1e-6, acum[lo + 1] - acum[lo])
        let t = (s - acum[lo]) / l
        return (a + (b - a) * t, atan2(b.y - a.y, b.x - a.x))
    }

    /// El `u` del punto de la pista más cerca de `p` y a qué distancia.
    func proyectar(_ p: P2) -> (u: Double, d: Double) {
        var mejor = (u: 0.0, d: Double.infinity)
        for i in 0..<(puntos.count - 1) {
            let a = puntos[i], b = puntos[i + 1], ab = b - a, l2 = ab.x * ab.x + ab.y * ab.y
            let t = l2 > 0 ? min(1, max(0, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / l2)) : 0
            let q = a + ab * t, d = q.dist(p)
            if d < mejor.d { mejor = (acum[i] + (acum[i + 1] - acum[i]) * t, d) }
        }
        return mejor
    }
}

/// Una polilínea corrida a la derecha (`l` > 0) o a la izquierda, con una esquina sin picos (inglete limitado).
enum Polilinea {
    static func desplazar(_ p: [P2], _ l: [Double]) -> [P2] {
        guard p.count >= 2 else { return p }
        var out: [P2] = []
        for i in 0..<p.count {
            let a = p[max(0, i - 1)], b = p[i], c = p[min(p.count - 1, i + 1)]
            let d1 = unidad(b - a, o: c - b), d2 = unidad(c - b, o: b - a)
            let n1 = P2(d1.y, -d1.x), n2 = P2(d2.y, -d2.x)
            var n = unidad(n1 + n2, o: n1)
            let cosMedio = n.x * n1.x + n.y * n1.y
            let k = cosMedio > 0.35 ? 1 / cosMedio : 1 / 0.35
            n = n * k
            out.append(b + n * l[min(i, l.count - 1)])
        }
        return out
    }

    static func desplazar(_ p: [P2], _ l: Double) -> [P2] { desplazar(p, [l]) }

    static func unidad(_ v: P2, o otra: P2) -> P2 {
        let l = v.largo
        if l > 1e-9 { return v * (1 / l) }
        let m = otra.largo
        return m > 1e-9 ? otra * (1 / m) : P2(1, 0)
    }

    /// El pedazo de la polilínea entre `a` y `b` metros desde su inicio.
    static func tramo(_ p: [P2], desde a: Double, hasta b: Double) -> [P2] {
        guard p.count >= 2, b > a else { return p }
        var out: [P2] = [], s = 0.0
        for i in 1..<p.count {
            let x = p[i - 1], y = p[i], l = x.dist(y)
            let s1 = s + l
            if l > 0, s1 >= a, s <= b {
                if out.isEmpty { out.append(x + (y - x) * (max(0, a - s) / l)) }
                out.append(s1 <= b ? y : x + (y - x) * ((b - s) / l))
            }
            s = s1
            if s >= b { break }
        }
        return out.count >= 2 ? out : p
    }

    /// La distancia de `q` a la polilínea.
    static func distancia(_ q: P2, _ p: [P2]) -> Double {
        guard p.count >= 2 else { return p.first.map { $0.dist(q) } ?? .infinity }
        var mejor = Double.infinity
        for i in 0..<(p.count - 1) {
            let a = p[i], ab = p[i + 1] - a, l2 = ab.x * ab.x + ab.y * ab.y
            let t = l2 > 0 ? min(1, max(0, ((q.x - a.x) * ab.x + (q.y - a.y) * ab.y) / l2)) : 0
            mejor = min(mejor, (a + ab * t).dist(q))
        }
        return mejor
    }

    static func largo(_ p: [P2]) -> Double {
        guard p.count >= 2 else { return 0 }
        var s = 0.0
        for i in 1..<p.count { s += p[i].dist(p[i - 1]) }
        return s
    }
}

/// El mapa listo para la escena y la simulación: calles, cruces y pistas.
struct MapaLocal {
    var calles: [Calle] = []
    var cruces: [Cruce] = []
    var pistas: [Pista] = []
    var edificios: [OSMEdificio] = []
    /// true si salió de OpenStreetMap; false si es la calle genérica.
    var real = false
    /// La caja de cada calle (oeste, sur, este, norte), para buscar rápido.
    private(set) var cajas: [(Double, Double, Double, Double)] = []

    init() {}

    init(vias: [OSMVia], edificios: [OSMEdificio], real: Bool) {
        self.real = real
        self.edificios = edificios
        calles = vias.compactMap(Calle.desde)
        cajas = calles.map { c in
            c.puntos.reduce((Double.infinity, Double.infinity, -Double.infinity, -Double.infinity)) { r, q in (min(r.0, q.x), min(r.1, q.y), max(r.2, q.x), max(r.3, q.y)) }
        }
        armarCruces()
        armarPistas()
    }

    private mutating func armarCruces() {
        // Ramas que salen de cada nodo: un nodo del medio de una vía cuenta 2, una punta cuenta 1. Con 3 o más es un
        // cruce (dos vías que solo se continúan, sin cruzar nada, suman 2: no es cruce).
        var ramas: [Int64: Int] = [:], donde: [Int64: (P2, Int, Int)] = [:], ancho: [Int64: Double] = [:]
        for (ci, c) in calles.enumerated() where c.clase == .autos {
            for (k, n) in c.nodos.enumerated() {
                ramas[n, default: 0] += (k == 0 || k == c.nodos.count - 1) ? 1 : 2
                ancho[n] = max(ancho[n] ?? 0, c.medio)
                if donde[n] == nil { donde[n] = (c.puntos[k], ci, k) }
            }
        }
        var lista: [Cruce] = []
        for (n, v) in ramas where v >= 3 {
            guard let d = donde[n] else { continue }
            let (p, ci, k) = d
            let c = calles[ci]
            let a = c.puntos[max(0, k - 1)], b = c.puntos[min(c.puntos.count - 1, k + 1)]
            let eje = atan2(b.y - a.y, b.x - a.x)
            lista.append(Cruce(nodo: n, punto: p, eje: eje, desfase: 0, medio: ancho[n] ?? 0))
        }
        // Orden fijo (el diccionario no tiene orden) y un desfase distinto por cruce.
        lista.sort { $0.nodo < $1.nodo }
        for i in lista.indices { lista[i].desfase = Double((i * 7) % 26) }
        cruces = lista
    }

    private mutating func armarPistas() {
        var indice: [Int64: Int] = [:]
        for (i, c) in cruces.enumerated() { indice[c.nodo] = i }
        // Las calles de autos que tocan cada nodo, y hacia dónde salen de él. Una acera que termina donde su calle se
        // acaba contra otra (una esquina en L, la punta de una T) se corta en la orilla de esa otra, no en medio de ella;
        // si la calle sigue derecho (otra vía que la continúa), la acera llega al nodo y cruza por el paso de cebra.
        var salen: [Int64: [(calle: Int, medio: Double, rumbo: Double)]] = [:]
        for (ci, c) in calles.enumerated() where c.clase == .autos {
            for (k, n) in c.nodos.enumerated() {
                let p = c.puntos[k]
                if k + 1 < c.puntos.count { let q = c.puntos[k + 1]; salen[n, default: []].append((ci, c.medio, atan2(q.y - p.y, q.x - p.x))) }
                if k > 0 { let q = c.puntos[k - 1]; salen[n, default: []].append((ci, c.medio, atan2(q.y - p.y, q.x - p.x))) }
            }
        }
        func recorte(_ c: Calle, _ ci: Int, alFinal: Bool) -> Double {
            guard c.puntos.count >= 2, let n = alFinal ? c.nodos.last : c.nodos.first, let l = salen[n] else { return 0 }
            let otros = l.filter { $0.calle != ci }
            guard !otros.isEmpty else { return 0 }
            let a = alFinal ? c.puntos[c.puntos.count - 2] : c.puntos[1], b = alFinal ? c.puntos[c.puntos.count - 1] : c.puntos[0]
            let sigue = atan2(b.y - a.y, b.x - a.x)
            if otros.contains(where: { abs(GuiaPantalla.diferencia(de: $0.rumbo * 180 / .pi, a: sigue * 180 / .pi)) < 30 }) { return 0 }
            return (otros.map { $0.medio }.max() ?? 0) + 0.3
        }
        var ps: [Pista] = []
        for (ci, c) in calles.enumerated() {
            let ms = c.maxKmh / 3.6
            switch c.clase {
            case .autos:
                for i in 0..<c.ida { ps.append(pista(.auto, ci, c, l: c.carril(ida: true, i), ida: true, ms: ms, indice)) }
                for i in 0..<c.vuelta { ps.append(pista(.auto, ci, c, l: c.carril(ida: false, i), ida: false, ms: ms, indice)) }
                if c.bici {
                    ps.append(pista(.bici, ci, c, l: c.medioAuto + 0.9, ida: true, ms: 5, indice))
                    if c.vuelta > 0 { ps.append(pista(.bici, ci, c, l: -(c.medioAuto + 0.9), ida: false, ms: 5, indice)) }
                }
                let a = c.medio + MedidaCalle.acera / 2
                let r0 = recorte(c, ci, alFinal: false), r1 = recorte(c, ci, alFinal: true)
                for (lado, hay) in [(1.0, c.aceraDerecha), (-1.0, c.aceraIzquierda)] where hay {
                    ps.append(pista(.peaton, ci, c, l: lado * a + 0.55, ida: true, ms: 1.4, indice, recorte: (r0, r1)))
                    ps.append(pista(.peaton, ci, c, l: lado * a - 0.55, ida: false, ms: 1.4, indice, recorte: (r1, r0)))
                }
            case .peatonal:
                ps.append(pista(.peaton, ci, c, l: 0.55, ida: true, ms: 1.4, indice))
                ps.append(pista(.peaton, ci, c, l: -0.55, ida: false, ms: 1.4, indice))
            case .ciclovia:
                ps.append(pista(.bici, ci, c, l: 0.6, ida: true, ms: 5, indice))
                ps.append(pista(.bici, ci, c, l: -0.6, ida: false, ms: 5, indice))
            }
        }
        // Qué pista sigue al final de cada una (mismo tipo, empieza a menos de 4 m del final y no da media vuelta). Los
        // inicios van en una cuadrícula de 4 m para no comparar todas con todas.
        func celda(_ p: P2) -> Int64 { Int64((p.x / 4).rounded(.down)) &* 1_000_003 &+ Int64((p.y / 4).rounded(.down)) }
        var inicios: [Int64: [Int]] = [:]
        for j in ps.indices { if let a = ps[j].puntos.first { inicios[celda(a), default: []].append(j) } }
        for i in ps.indices {
            guard let fin = ps[i].puntos.last else { continue }
            let r = ps[i].pose(ps[i].largo).rumbo
            var sig: [Int] = []
            let cx = Int64((fin.x / 4).rounded(.down)), cy = Int64((fin.y / 4).rounded(.down))
            var cerca: [Int] = []
            for dx in -1...1 { for dy in -1...1 { cerca += inicios[(cx + Int64(dx)) &* 1_000_003 &+ (cy + Int64(dy))] ?? [] } }
            for j in cerca.sorted() where j != i && ps[j].tipo == ps[i].tipo && ps[j].calle != ps[i].calle {
                guard let ini = ps[j].puntos.first, ini.dist(fin) < 4 else { continue }
                let r2 = ps[j].pose(0).rumbo
                if abs(GuiaPantalla.diferencia(de: r * 180 / .pi, a: r2 * 180 / .pi)) < 110 { sig.append(j) }
            }
            ps[i].siguientes = sig
        }
        pistas = ps
    }

    /// Una pista de la calle corrida `l` metros a la derecha; en vuelta, al revés. Sus paradas: antes de cada cruce (los
    /// carros y las bicis antes del paso de cebra; la gente antes de bajar a la calle que cruza).
    /// `recorte`: cuánto quitarle al inicio y al final (en el sentido de la pista).
    private func pista(_ t: Pista.Tipo, _ ci: Int, _ c: Calle, l: Double, ida: Bool, ms: Double, _ indice: [Int64: Int],
                       recorte: (Double, Double) = (0, 0)) -> Pista {
        var pts = Polilinea.desplazar(c.puntos, l)
        var nodos = c.nodos
        if !ida { pts.reverse(); nodos.reverse() }
        let entera = Pista(tipo: t, calle: ci, puntos: pts, maxMs: ms)
        let ini = recorte.0, fin = entera.largo - recorte.1
        var p = fin - ini > 2 && (ini > 0 || recorte.1 > 0) ? Pista(tipo: t, calle: ci, puntos: Polilinea.tramo(pts, desde: ini, hasta: fin), maxMs: ms) : entera
        let corrido = p.largo == entera.largo ? 0 : ini
        for (k, n) in nodos.enumerated() {
            guard let x = indice[n], k > 0 else { continue }
            let cr = cruces[x]
            let antes: Double
            switch t {
            case .auto: antes = cr.medio + MedidaCalle.acera + 1.2
            case .bici: antes = cr.medio + MedidaCalle.acera + 0.8
            case .peaton: antes = cr.medio + 0.35
            }
            let u = entera.acum[k] - antes - corrido
            guard u > 0.5, u < p.largo else { continue }
            let r = entera.pose(entera.acum[k] - 0.1).rumbo
            p.paradas.append(Pista.Parada(u: u, cruce: x, grupo: Semaforo.grupo(rumbo: r, eje: cr.eje)))
        }
        return p
    }

    /// La pista de `tipo` más cerca de `p` que va hacia `rumbo` (±35°), a menos de `max` metros.
    func pistaCercana(_ p: P2, rumbo: Double, tipo: Pista.Tipo, radio: Double = 2.2) -> (pista: Int, u: Double)? {
        var mejor: (Int, Double, Double)?
        for (i, q) in pistas.enumerated() where q.tipo == tipo {
            let r = q.proyectar(p)
            guard r.d < radio, r.d < (mejor?.2 ?? .infinity) else { continue }
            let h = q.pose(r.u).rumbo
            guard abs(GuiaPantalla.diferencia(de: h * 180 / .pi, a: rumbo * 180 / .pi)) < 35 else { continue }
            mejor = (i, r.u, r.d)
        }
        return mejor.map { ($0.0, $0.1) }
    }

    /// La calle de autos más cerca de `p` (a menos de `radio` metros del eje).
    func calleCercana(_ p: P2, radio: Double = 14) -> Int? {
        var mejor: (Int, Double)?
        for (i, c) in calles.enumerated() where c.clase == .autos {
            if i < cajas.count {
                let k = cajas[i]
                guard p.x > k.0 - radio, p.x < k.2 + radio, p.y > k.1 - radio, p.y < k.3 + radio else { continue }
            }
            let d = Polilinea.distancia(p, c.puntos)
            if d < radio, d < (mejor?.1 ?? .infinity) { mejor = (i, d) }
        }
        return mejor?.0
    }

    // MARK: - Leer Overpass

    /// La respuesta de Overpass (`out geom`): vías con highway y edificios con su planta. Las vías sin geometría se saltan.
    static func leer(_ data: Data, _ pr: Proyeccion) -> (vias: [OSMVia], edificios: [OSMEdificio])? {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let els = j["elements"] as? [[String: Any]] else { return nil }
        var vias: [OSMVia] = [], eds: [OSMEdificio] = []
        for e in els where (e["type"] as? String) == "way" {
            let tags = (e["tags"] as? [String: Any] ?? [:]).reduce(into: [String: String]()) { r, kv in r[kv.key] = "\(kv.value)" }
            guard let geo = e["geometry"] as? [[String: Any]] else { continue }
            let pts = geo.compactMap { g -> P2? in
                guard let la = g["lat"] as? Double, let lo = g["lon"] as? Double else { return nil }
                return pr.metros(lat: la, lng: lo)
            }
            guard pts.count >= 2, pts.count == geo.count else { continue }
            if tags["building"] != nil {
                var planta = pts
                if planta.count > 3, planta.first == planta.last { planta.removeLast() }
                guard planta.count >= 3 else { continue }
                let niveles = Calle.numero(tags["building:levels"])
                let alto = Calle.numero(tags["height"]) ?? niveles.map { $0 * 3.2 }
                    ?? Planta.altoSinDato(lat: geo[0]["lat"] as? Double ?? 0, lon: geo[0]["lon"] as? Double ?? 0, area: Planta.area(planta))
                eds.append(OSMEdificio(puntos: planta, alto: min(max(alto, 3), 120)))
            } else if tags["highway"] != nil {
                let id = (e["id"] as? NSNumber)?.int64Value ?? 0
                let nodos = (e["nodes"] as? [NSNumber])?.map { $0.int64Value } ?? []
                guard nodos.count == pts.count else { continue }
                vias.append(OSMVia(id: id, nodos: nodos, puntos: pts, tags: tags))
            }
        }
        return (vias, eds)
    }

    // MARK: - La calle genérica (sin datos)

    /// Una calle residencial de dos carriles sobre la ruta y calles que la cruzan cada `cada` metros: la escena de
    /// respaldo cuando OpenStreetMap no responde.
    static func generico(ruta: [P2], cada: Double = 110) -> MapaLocal {
        guard ruta.count >= 2 else { return MapaLocal(vias: [], edificios: [], real: false) }
        var sig: Int64 = -1
        func nuevo() -> Int64 { sig -= 1; return sig }
        var pts: [P2] = [], nodos: [Int64] = [], cruzan: [OSMVia] = []
        var s = 0.0, proximo = cada / 2
        pts.append(ruta[0]); nodos.append(nuevo())
        for i in 1..<ruta.count {
            let a = ruta[i - 1], b = ruta[i], l = a.dist(b)
            guard l > 0.01 else { continue }
            let d = (b - a) * (1 / l)
            while proximo < s + l {
                let p = a + d * (proximo - s), n = nuevo(), nrm = P2(d.y, -d.x)
                pts.append(p); nodos.append(n)
                cruzan.append(OSMVia(id: nuevo(), nodos: [nuevo(), n, nuevo()], puntos: [p - nrm * 80, p, p + nrm * 80],
                                     tags: ["highway": "residential", "sidewalk": "both"]))
                proximo += cada
            }
            s += l
            pts.append(b); nodos.append(nuevo())
        }
        let principal = OSMVia(id: nuevo(), nodos: nodos, puntos: pts, tags: ["highway": "residential", "sidewalk": "both"])
        return MapaLocal(vias: [principal] + cruzan, edificios: [], real: false)
    }
}

// MARK: - Overpass: zonas, consulta y tope de pedidos

/// Zonas de 0,01° (~1,1 km): se pide la zona donde vas y la siguiente si estás cerca del borde. Cada zona se guarda en el
/// teléfono (Guia3D.swift) y no se vuelve a pedir en 14 días.
enum ZonaOSM {
    static let paso = 0.01
    static let vigencia: Double = 14 * 24 * 3600
    static let servidor = "https://overpass-api.de/api/interpreter"

    struct Caja: Equatable { var sur, oeste, norte, este: Double }

    static func clave(_ p: GuiaPunto) -> String {
        let a = Int((p.lat / paso).rounded(.down)), b = Int((p.lng / paso).rounded(.down))
        return "\(a)_\(b)"
    }

    static func caja(_ clave: String) -> Caja? {
        let partes = clave.split(separator: "_")
        guard partes.count == 2, let a = Int(partes[0]), let b = Int(partes[1]) else { return nil }
        return Caja(sur: Double(a) * paso, oeste: Double(b) * paso, norte: Double(a + 1) * paso, este: Double(b + 1) * paso)
    }

    /// La zona de `p` y las vecinas a menos de `borde` grados (≈ 250 m).
    static func cerca(_ p: GuiaPunto, borde: Double = 0.0025) -> [String] {
        var r: [String] = [clave(p)]
        for dl in [-borde, 0, borde] {
            for dn in [-borde, 0, borde] {
                let k = clave(GuiaPunto(lat: p.lat + dl, lng: p.lng + dn))
                if !r.contains(k) { r.append(k) }
            }
        }
        return r
    }

    /// La consulta: calles, aceras y ciclovías con su geometría, y hasta 1500 edificios.
    static func consulta(_ c: Caja) -> String {
        let b = String(format: "%.5f,%.5f,%.5f,%.5f", c.sur, c.oeste, c.norte, c.este)
        return "[out:json][timeout:25];(way[\"highway\"~\"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|service|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link|pedestrian|footway|path|steps|cycleway)$\"](\(b)););out geom;(way[\"building\"](\(b)););out geom 1500;"
    }

    static func vigente(guardado: Double, ahora: Double) -> Bool { ahora - guardado < vigencia }
}

/// El tope de pedidos a Overpass (es un servicio gratis y compartido): uno a la vez, al menos 15 s entre uno y otro,
/// máximo 20 por hora y, si responde «ocupado» (429/504) o falla, 2 minutos de pausa.
struct LimiteOSM: Equatable {
    var entre: Double = 15
    var porHora = 20
    var pausa: Double = 120
    private(set) var hechos: [Double] = []
    private(set) var hasta: Double = 0
    private(set) var enCurso = false

    func puede(_ ahora: Double) -> Bool {
        guard !enCurso, ahora >= hasta else { return false }
        if let u = hechos.last, ahora - u < entre { return false }
        return hechos.filter { ahora - $0 < 3600 }.count < porHora
    }

    mutating func pedido(_ ahora: Double) {
        hechos = hechos.filter { ahora - $0 < 3600 } + [ahora]
        enCurso = true
    }

    mutating func listo(_ ahora: Double, codigo: Int) {
        enCurso = false
        if codigo != 200 { hasta = ahora + pausa }
    }
}

/// El techo de un edificio: su planta partida en triángulos (orejas). Sirve para plantas con entrantes (en L, en U); si
/// la planta viene rota (se cruza), cae a un abanico.
enum Planta {
    /// El alto de un edificio sin dato en OpenStreetMap (Decisión 116 del Hub, versión E: la ciudad con edificios altos):
    /// de 12 a 30 m, siempre el mismo para el mismo edificio (sale de su primer punto en lat/lon redondeado), y si la planta
    /// es chica (< 60 m²) no pasa de 15 m.
    static func altoSinDato(lat: Double, lon: Double, area: Double) -> Double {
        var h: UInt64 = 1469598103934665603
        for v in [Int64((lat * 1e5).rounded()), Int64((lon * 1e5).rounded())] {
            var x = UInt64(bitPattern: v)
            for _ in 0..<8 { h = (h ^ (x & 0xFF)) &* 1099511628211; x >>= 8 }
        }
        let t = Double(h % 1000) / 999
        let alto = ((12 + t * 18) * 10).rounded() / 10
        return area < 60 ? min(alto, 15) : alto
    }

    /// El área de una planta (m², sin signo).
    static func area(_ p: [P2]) -> Double {
        guard p.count >= 3 else { return 0 }
        var a = 0.0
        for i in 0..<p.count { let u = p[i], v = p[(i + 1) % p.count]; a += u.x * v.y - v.x * u.y }
        return abs(a) / 2
    }

    /// Índices de los triángulos (de 3 en 3), en el sentido contrario al reloj.
    static func triangulos(_ p: [P2]) -> [Int] {
        let n = p.count
        guard n >= 3 else { return [] }
        var area = 0.0
        for i in 0..<n { let a = p[i], b = p[(i + 1) % n]; area += a.x * b.y - b.x * a.y }
        var idx = Array(0..<n)
        if area < 0 { idx.reverse() }
        var out: [Int] = []
        var guardia = 0
        while idx.count > 3 && guardia < n * n {
            guardia += 1
            var corto = false
            for k in 0..<idx.count {
                let i0 = idx[(k + idx.count - 1) % idx.count], i1 = idx[k], i2 = idx[(k + 1) % idx.count]
                let a = p[i0], b = p[i1], c = p[i2]
                let cruz = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                guard cruz > 1e-9 else { continue }
                var adentro = false
                for j in idx where j != i0 && j != i1 && j != i2 {
                    if dentro(p[j], a, b, c) { adentro = true; break }
                }
                if adentro { continue }
                out += [i0, i1, i2]
                idx.remove(at: k)
                corto = true
                break
            }
            if !corto { break }
        }
        if idx.count == 3 { out += idx } else if idx.count > 3 {
            for k in 1..<(idx.count - 1) { out += [idx[0], idx[k], idx[k + 1]] }
        }
        return out
    }

    private static func dentro(_ q: P2, _ a: P2, _ b: P2, _ c: P2) -> Bool {
        func lado(_ p1: P2, _ p2: P2, _ p3: P2) -> Double { (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y) }
        let d1 = lado(q, a, b), d2 = lado(q, b, c), d3 = lado(q, c, a)
        let neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0
        return !(neg && pos)
    }
}
