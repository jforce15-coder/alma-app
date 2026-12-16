import Foundation

/// LAS TRES ÓRBITAS (Juan, 16-dic-2026; banco v2): las personas alrededor del centro, con círculos más chicos hacia afuera.
/// La 1ª son las últimas 5 que hablaron; la 2ª, 6 más; la 3ª, el resto; una persona nueva entra a la 1ª por un tiempo
/// (supuesto S3 del spec: 48 horas o hasta que hablen 5 personas más, lo que pase primero). La 2ª y la 3ª se ordenan por
/// cuántas notas mandó cada quien en los últimos 14 días (los empates, por la más reciente).
/// Aquí también va dónde se para cada uno (la geometría del banco: medir, radios, punto), el reparto de lugares que hace los
/// viajes más cortos (método húngaro: nadie cruza de más) y el resorte con que viaja (RocaTokens.Resortes.seguir, el de la
/// roca). Lo mueve un solo bucle (ClubsMovimiento, en ClubsOrbitasVista.swift). Lógica pura: Pruebas/ClubsOrbitas.
enum ClubsOrbitasReglas {
    /// Cuántas caben en la 1ª y en la 2ª órbita; el resto va a la 3ª.
    static let capacidad = [5, 6]
    /// Cuántas órbitas hay.
    static let orbitas = 3
    /// Una persona nueva se queda en la 1ª este tiempo (horas)…
    static let nuevoHoras: Double = 48
    /// …o hasta que hablen tantas personas más, lo que pase primero.
    static let nuevoTrasPersonas = 5
    /// La 2ª y la 3ª se ordenan por las notas de estos últimos días.
    static let diasActividad: Double = 14

    /// En qué órbita (1, 2 o 3) cae el lugar `i` (0 = quien habló más recién), sin contar a los nuevos.
    static func orbita(lugar i: Int) -> Int {
        if i < capacidad[0] { return 1 }
        if i < capacidad[0] + capacidad[1] { return 2 }
        return 3
    }

    // MARK: - El orden

    /// Lo que cuenta de una persona para su órbita.
    struct Actividad: Equatable {
        var id: String
        /// Su última nota (cualquiera: video, voz, foto, texto o Moment); nil si nunca dejó nada.
        var ultima: Date?
        /// Cuántas notas dejó en los últimos `diasActividad` días.
        var notas: Int
        var entro: Date
        var nuevo: Bool
        /// Su lugar en el grupo (el desempate final, para que el orden no baile).
        var indice: Int
    }

    /// ¿Sigue siendo nueva? Entró hace menos de 48 h y desde que entró hablaron menos de 5 personas (sin contarla).
    static func esNuevo(_ p: ClubsPersona, notas: [ClubsNota], ahora: Date) -> Bool {
        guard ahora.timeIntervalSince(p.entro) < nuevoHoras * 3600 else { return false }
        let otros = Set(notas.filter { $0.de != p.id && $0.creada > p.entro }.map(\.de))
        return otros.count < nuevoTrasPersonas
    }

    static func actividad(personas: [ClubsPersona], notas: [ClubsNota], ahora: Date) -> [Actividad] {
        let desde = ahora.addingTimeInterval(-diasActividad * 86400)
        var ultima: [String: Date] = [:], cuenta: [String: Int] = [:]
        for n in notas {
            if let u = ultima[n.de] { if n.creada > u { ultima[n.de] = n.creada } } else { ultima[n.de] = n.creada }
            if n.creada >= desde { cuenta[n.de, default: 0] += 1 }
        }
        return personas.enumerated().map { i, p in
            Actividad(id: p.id, ultima: ultima[p.id], notas: cuenta[p.id] ?? 0, entro: p.entro,
                      nuevo: esNuevo(p, notas: notas, ahora: ahora), indice: i)
        }
    }

    /// Quien habló más recién va antes (los que nunca hablaron, al final); luego, el orden del grupo.
    static func masReciente(_ a: Actividad, _ b: Actividad) -> Bool {
        switch (a.ultima, b.ultima) {
        case let (x?, y?) where x != y: return x > y
        case (.some, nil): return true
        case (nil, .some): return false
        default: return a.indice < b.indice
        }
    }

    /// Quien mandó más notas en 14 días va antes; los empates, por la más reciente.
    static func masActivo(_ a: Actividad, _ b: Actividad) -> Bool {
        if a.notas != b.notas { return a.notas > b.notas }
        return masReciente(a, b)
    }

    /// Las tres órbitas (ids), de adentro hacia afuera.
    ///   · 1ª: los nuevos (el que entró más recién primero) y luego quienes hablaron más recién, hasta 5. Con más de 5 nuevos,
    ///     todos los nuevos van a la 1ª (la única vez que pasa de 5). Si hablaron menos de 5, se completa con los más activos.
    ///   · 2ª: los 6 más activos de los demás (notas en 14 días; empates, la más reciente).
    ///   · 3ª: el resto, en ese mismo orden.
    static func orden(_ a: [Actividad]) -> [[String]] {
        let nuevos = a.filter(\.nuevo).sorted { $0.entro != $1.entro ? $0.entro > $1.entro : $0.indice < $1.indice }
        let hablaron = a.filter { !$0.nuevo && $0.ultima != nil }.sorted(by: masReciente)
        var primera = nuevos + hablaron.prefix(max(0, capacidad[0] - nuevos.count))
        let dentro = Set(primera.map(\.id))
        var resto = a.filter { !dentro.contains($0.id) }.sorted(by: masActivo)
        if primera.count < capacidad[0] {
            let faltan = Array(resto.prefix(capacidad[0] - primera.count))
            primera += faltan
            resto.removeFirst(faltan.count)
        }
        return [primera.map(\.id), resto.prefix(capacidad[1]).map(\.id), resto.dropFirst(capacidad[1]).map(\.id)]
    }

    /// La etiqueta de la persona recién llegada (la del banco: «Nueva» o «Nuevo»).
    static func etiquetaNuevo(_ nombre: String) -> String {
        let n = nombre.trimmingCharacters(in: .whitespaces)
        return n.hasSuffix("a") || n == "Inés" ? "Nueva" : "Nuevo"
    }

    /// «Simular › Habla alguien callado» (solo el ejemplo): alguien de la 3ª órbita (si no hay, de la 2ª) que no seas tú ni
    /// un nuevo; `vez` va rotando entre ellos.
    static func callado(_ orbitas: [[String]], excluir: Set<String>, vez: Int) -> String? {
        var L = orbitas.count > 2 ? orbitas[2].filter { !excluir.contains($0) } : []
        if L.isEmpty { L = orbitas.dropFirst().flatMap { $0 }.filter { !excluir.contains($0) } }
        guard !L.isEmpty else { return nil }
        return L[((vez % L.count) + L.count) % L.count]
    }

    // MARK: - Dónde se para cada uno (la geometría del banco v2: medir, radios, punto)

    /// Una órbita: sus radios, el tamaño de las caras en ella y su forma (e = 1, elipse; menos de 1, más cuadrada).
    struct Orbita: Equatable {
        var rx: Double, ry: Double, p: Double, e: Double
    }

    struct Punto: Equatable {
        var x: Double, y: Double
    }

    /// La escena: la escala, el diámetro del centro y las órbitas (1ª, 2ª, 3ª y una 4ª afuera, de donde llega un nuevo).
    struct Geometria: Equatable {
        var ancho: Double, alto: Double
        var u: Double
        /// El diámetro del círculo del centro.
        var centro: Double
        /// La 3ª órbita a los lados y en las esquinas (su medio ángulo); 0 = entera.
        var lados: Double
        /// El espacio es más alto que ancho.
        var vert: Bool
        var o: [Orbita]
    }

    /// Medidas a escala 1 (teléfono), las del banco: el radio del centro, el tamaño de las caras de cada órbita, los huecos y
    /// el margen.
    static let medidas = (centro: 54.0, p1: 42.0, p2: 30.0, p3: 24.0, g0: 5.0, g1: 4.0, g2: 3.0, margen: 5.0, nombres: 18.0)

    /// La escala más grande que cabe en el espacio. Si la 3ª órbita no cabe entera arriba y abajo, va a los lados y en las
    /// esquinas (una forma más cuadrada). Igual que medir() del banco v2.
    static func geometria(ancho W: Double, alto H: Double, nombres: Bool = false) -> Geometria {
        let M = medidas
        let W = W.isFinite ? max(1, W) : 1, H = H.isFinite ? max(1, H) : 1
        let Ln = nombres ? M.nombres : 0
        let vert = H > W * 1.15
        let Lc = vert ? H / 2 : W / 2, Cc = vert ? W / 2 : H / 2   // el lado largo y el corto (la mitad)
        func r1(_ u: Double) -> Double { (M.centro + M.g0 + M.p1 / 2) * u }
        func r2(_ u: Double) -> Double { r1(u) + (M.p1 / 2 + M.g1 + M.p2 / 2) * u + Ln }
        func r3(_ u: Double) -> Double { r2(u) + (M.p2 / 2 + M.g2 + M.p3 / 2) * u }
        var u = 0.55, lados = 0.98, e3 = 0.55
        for i in stride(from: 230, through: 55, by: -1) {
            let k = Double(i) / 100, lejos = (M.p3 / 2 + M.margen) * k
            if r3(k) + lejos <= Cc && r3(k) * 1.06 + lejos <= Lc { u = k; lados = 0; e3 = 1; break }
            let r3min = r2(k) + (M.p2 / 2 + M.g2 + 3 + M.p3 / 2) * k
            if r2(k) + (M.p2 / 2 + M.margen) * k <= Cc && r3min + lejos <= Lc { u = k; lados = 0.98; e3 = 0.55; break }
        }
        let ry1 = r1(u), ry2 = r2(u)
        var rx3 = r3(u), ry3 = r3(u)
        // la 3ª órbita: hasta donde llega (sin irse lejos del grupo)
        let tope3 = ry2 + (M.p2 / 2 + M.p3 / 2) * u * 3.4
        let largo = min(Lc - (M.p3 / 2 + M.margen) * u, tope3)
        let corto = max(ry2 + (M.p2 / 2 + M.p3 / 2) * u * 0.6, min(Cc - (M.p3 / 2 + M.margen) * u, tope3 * 0.92))
        if lados > 0 {
            rx3 = vert ? corto : largo; ry3 = vert ? largo : corto
        } else {
            let r = r3(u)
            rx3 = vert ? r : min(r * 1.3, largo); ry3 = vert ? min(r * 1.3, largo) : r
        }
        let ax1 = lados > 0 ? 1 : min(1.12, max(1, (min(rx3, ry3 * 3) - (M.p3 / 2 + M.g2 + M.p2 / 2) * u) / ry2))
        let a1 = min(ax1, 1.05)
        let o = [
            Orbita(rx: ry1 * (vert ? 1 : a1), ry: ry1 * (vert ? a1 : 1), p: M.p1 * u, e: 1),
            Orbita(rx: ry2 * (vert ? 1 : ax1), ry: ry2 * (vert ? ax1 : 1), p: M.p2 * u, e: 1),
            Orbita(rx: rx3, ry: ry3, p: M.p3 * u, e: e3),
            Orbita(rx: rx3 + 60 * u, ry: ry3 + 50 * u, p: M.p3 * u, e: e3)
        ]
        return Geometria(ancho: W, alto: H, u: u, centro: 2 * M.centro * u, lados: lados, vert: vert, o: o)
    }

    /// La órbita continua (1, 2, 3 y 4 = afuera): entre dos órbitas, sus radios, tamaño y forma mezclados. Así quien viaja
    /// cambia de radio y de tamaño a la vez.
    static func radios(_ g: Geometria, _ ro: Double) -> Orbita {
        guard g.o.count >= 4 else { return Orbita(rx: 0, ry: 0, p: 40, e: 1) }
        let k = ro.isFinite ? min(4, max(1, ro)) : 3
        let i = min(2, Int(k.rounded(.down)) - 1), f = k - Double(i + 1)
        let A = g.o[i], B = g.o[i + 1]
        return Orbita(rx: A.rx + (B.rx - A.rx) * f, ry: A.ry + (B.ry - A.ry) * f, p: A.p + (B.p - A.p) * f, e: A.e + (B.e - A.e) * f)
    }

    /// El punto de una órbita en el ángulo `th` (0 = a la derecha, −π/2 = arriba), desde el centro.
    static func punto(_ r: Orbita, _ th: Double) -> Punto {
        let c = cos(th), s = sin(th)
        return Punto(x: r.rx * (c < 0 ? -1 : 1) * pow(abs(c), r.e), y: r.ry * (s < 0 ? -1 : 1) * pow(abs(s), r.e))
    }

    /// Los lugares (ángulos) de la órbita `k` (0 = 1ª) para `n` personas: repartidos parejo, cada órbita un poco girada para
    /// que nadie quede detrás de otro; la 3ª a los lados si la geometría lo pide.
    static func huecos(_ g: Geometria, orbita k: Int, cuantos n: Int) -> [Double] {
        guard n > 0 else { return [] }
        if k == 2 && g.lados > 0 {
            let der = (n + 1) / 2, izq = n - der, A = g.lados
            let c1 = g.vert ? -Double.pi / 2 : 0, c2 = c1 + Double.pi
            let a = (0..<der).map { c1 - A + (Double($0) + 0.5) * 2 * A / Double(der) }
            let b = (0..<izq).map { c2 - A + (Double($0) + 0.5) * 2 * A / Double(izq) }
            return a + b
        }
        let N = Double(n)
        let base = -Double.pi / 2 + (k == 1 ? Double.pi / N : k == 2 ? Double.pi / (2 * N) + 0.12 : 0)
        return (0..<n).map { base + Double($0) * 2 * Double.pi / N }
    }

    /// Las líneas guía de la órbita `k` (0, 1, 2): la órbita entera, o los dos tramos de los lados en la 3ª.
    static func guia(_ g: Geometria, orbita k: Int, pasos: Int = 48) -> [[Punto]] {
        guard k >= 0, k < min(3, g.o.count), pasos > 0 else { return [] }
        let o = g.o[k]
        let tramos: [(Double, Double)]
        if k == 2 && g.lados > 0 {
            tramos = [0, Double.pi].map { (c0: Double) -> (Double, Double) in
                let c = c0 + (g.vert ? -Double.pi / 2 : 0)
                return (c - g.lados - 0.25, c + g.lados + 0.25)
            }
        } else {
            tramos = [(0, 2 * Double.pi)]
        }
        return tramos.map { t in (0...pasos).map { i in punto(o, t.0 + (t.1 - t.0) * Double(i) / Double(pasos)) } }
    }

    /// Un ángulo llevado a −π…π.
    static func envuelve(_ a: Double) -> Double {
        guard a.isFinite else { return 0 }
        var x = (a + Double.pi).truncatingRemainder(dividingBy: 2 * Double.pi)
        if x < 0 { x += 2 * Double.pi }
        return x - Double.pi
    }

    /// A dónde va cada uno: cada persona (su ángulo de ahora en `desde`; NaN = todavía no está) a un lugar de su órbita con el
    /// reparto que hace los viajes más cortos (la suma de los cuadrados: muchos pasitos antes que un viaje de lado a lado).
    /// Devuelve, para cada persona, su ángulo meta al lado del de ahora (nunca da la vuelta entera). Sin ángulo de ahora, la
    /// persona va a su lugar en orden.
    static func metas(huecos: [Double], desde: [Double]) -> [Double] {
        let n = min(huecos.count, desde.count)
        guard n > 0 else { return [] }
        let costo = (0..<n).map { i in
            (0..<n).map { j -> Double in
                guard desde[i].isFinite else { return i == j ? 0 : 1 }
                let d = envuelve(huecos[j] - desde[i]); return d * d
            }
        }
        let dado = hungaro(costo)
        return (0..<n).map { i in
            let h = huecos[dado[i]]
            return desde[i].isFinite ? desde[i] + envuelve(h - desde[i]) : h
        }
    }

    /// El reparto exacto de n personas en n lugares (método húngaro, O(n³)): para cada fila, su columna.
    static func hungaro(_ C: [[Double]]) -> [Int] {
        let n = C.count
        guard n > 0, C.allSatisfy({ $0.count == n }) else { return Array(0..<n) }
        var u = [Double](repeating: 0, count: n + 1), v = [Double](repeating: 0, count: n + 1)
        var p = [Int](repeating: 0, count: n + 1), way = [Int](repeating: 0, count: n + 1)
        for i in 1...n {
            p[0] = i
            var j0 = 0
            var minv = [Double](repeating: .infinity, count: n + 1)
            var used = [Bool](repeating: false, count: n + 1)
            repeat {
                used[j0] = true
                let i0 = p[j0]
                var delta = Double.infinity, j1 = 0
                for j in 1...n where !used[j] {
                    let c = C[i0 - 1][j - 1].isFinite ? C[i0 - 1][j - 1] : 1e12
                    let cur = c - u[i0] - v[j]
                    if cur < minv[j] { minv[j] = cur; way[j] = j0 }
                    if minv[j] < delta { delta = minv[j]; j1 = j }
                }
                for j in 0...n {
                    if used[j] { u[p[j]] += delta; v[j] -= delta } else { minv[j] -= delta }
                }
                j0 = j1
            } while p[j0] != 0
            repeat { let j2 = way[j0]; p[j0] = p[j2]; j0 = j2 } while j0 != 0
        }
        var r = [Int](repeating: 0, count: n)
        for j in 1...n { r[p[j] - 1] = j - 1 }
        return r
    }

    // MARK: - El viaje: un resorte

    /// Un resorte (el Res del banco): parte de su valor de ese instante y guarda su velocidad, así se puede interrumpir y
    /// cambiar de destino sin saltos. `respuesta` (s) y `amortiguacion` como los resortes con nombre de la roca.
    struct Resorte: Equatable {
        private(set) var x: Double
        private(set) var v: Double = 0
        private(set) var meta: Double
        private(set) var k: Double = 0
        private(set) var c: Double = 0
        var eps: Double

        init(_ x: Double, respuesta: Double, amortiguacion: Double, eps: Double = 0.004) {
            self.x = x; self.meta = x; self.eps = eps
            cfg(respuesta: respuesta, amortiguacion: amortiguacion)
        }

        /// El de las personas: RocaTokens.Resortes.seguir (0,5 s · 0,8).
        static func seguir(_ x: Double, eps: Double) -> Resorte {
            let s = RocaTokens.Resortes.seguir
            return Resorte(x, respuesta: s[0], amortiguacion: s[1], eps: eps)
        }

        var enReposo: Bool { x == meta && v == 0 }

        mutating func cfg(respuesta: Double, amortiguacion: Double) {
            let r = respuesta.isFinite && respuesta > 0 ? respuesta : 0.36
            k = pow(2 * Double.pi / r, 2)
            c = 2 * (amortiguacion.isFinite ? max(0, amortiguacion) : 1) * k.squareRoot()
        }

        /// Un destino nuevo (sigue desde donde está, con su velocidad).
        mutating func a(_ m: Double) { if m.isFinite { meta = m } }

        /// Ya está ahí (sin viaje: al abrir y con «Reducir movimiento»).
        mutating func pon(_ m: Double) { if m.isFinite { x = m; meta = m; v = 0 } }

        /// Avanza `dt` segundos (dos medios pasos). Devuelve si sigue moviéndose; al llegar se queda justo en la meta.
        @discardableResult
        mutating func paso(_ dt: Double) -> Bool {
            if enReposo { return false }
            let d = dt.isFinite ? min(0.05, max(0, dt)) : 0
            let h = d / 2
            for _ in 0..<2 { v += (-k * (x - meta) - c * v) * h; x += v * h }
            if !x.isFinite || !v.isFinite || (abs(x - meta) < eps && abs(v) < eps * 20) { x = meta; v = 0; return false }
            return true
        }
    }
}
