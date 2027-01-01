import Foundation

/// Una toma de tu cara en 3D, la cuenta (Juan, 31-dic-2026). ARKit dice en cada cuadro dónde está la cabeza respecto a la
/// cámara; con eso la profundidad de la cámara de enfrente se junta en el espacio de la cara y no en el del cuarto. Da igual si
/// se mueve el teléfono, la cabeza o los dos: cada punto cae en su lugar, y lo que no va con la cabeza (los hombros, el fondo)
/// queda fuera de la caja. Aquí va lo que se calcula sin cámara ni pantalla: juntar, alinear, sacar la malla y ponerle color.
/// Nada se guarda ni sale de aquí. Lo que sigue (sumar la toma a las anteriores) es de EscaneoCaraSumaReglas.
///   · El volumen: la distancia con signo a la superficie, promediada cuadro a cuadro (Curless y Levoy, 1996).
///   · La malla: un punto por celda que cruza la superficie («surface nets»), sin tablas.
///   · Medidas en metros. Los ejes son los que ARKit le da a una cara: x a la izquierda de la persona, y arriba, z hacia afuera.
/// Prueba: Pruebas/EscaneoCara.

/// Un lugar y un giro: las columnas de la matriz de ARKit, sin su nombre (así se prueba sin iPhone).
struct CaraPose: Equatable {
    var x = SIMD3<Float>(1, 0, 0), y = SIMD3<Float>(0, 1, 0), z = SIMD3<Float>(0, 0, 1), t = SIMD3<Float>(0, 0, 0)
    func gira(_ v: SIMD3<Float>) -> SIMD3<Float> { x * v.x + y * v.y + z * v.z }
    func lleva(_ p: SIMD3<Float>) -> SIMD3<Float> { gira(p) + t }
    /// Los mismos ejes, de regreso (vale porque es solo giro).
    func desgira(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3<Float>(CaraCuenta.punto(x, v), CaraCuenta.punto(y, v), CaraCuenta.punto(z, v)) }
    var alReves: CaraPose {
        CaraPose(x: SIMD3<Float>(x.x, y.x, z.x), y: SIMD3<Float>(x.y, y.y, z.y), z: SIMD3<Float>(x.z, y.z, z.z), t: desgira(t) * -1)
    }
    /// Primero `b`, luego esta.
    func despues(de b: CaraPose) -> CaraPose { CaraPose(x: gira(b.x), y: gira(b.y), z: gira(b.z), t: lleva(b.t)) }
    /// Un giro alrededor de `w` (radianes) y un paso `v`.
    static func paso(giro w: SIMD3<Float>, mueve v: SIMD3<Float> = SIMD3<Float>(0, 0, 0)) -> CaraPose {
        let a = CaraCuenta.largo(w)
        guard a > 1e-9 else { return CaraPose(t: v) }
        let e = w / a, s = Float(sin(Double(a))), c = Float(cos(Double(a)))
        func r(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let lado = CaraCuenta.cruz(e, p) * s, eje = e * (CaraCuenta.punto(e, p) * (1 - c))
            return p * c + lado + eje
        }
        return CaraPose(x: r(SIMD3<Float>(1, 0, 0)), y: r(SIMD3<Float>(0, 1, 0)), z: r(SIMD3<Float>(0, 0, 1)), t: v)
    }
    var sana: Bool { [x, y, z, t].allSatisfy { CaraCuenta.sano($0) } }
}

enum CaraCuenta {
    static let cero = SIMD3<Float>(0, 0, 0)
    static func punto(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
    static func cruz(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        let x: Float = a.y * b.z - a.z * b.y, y: Float = a.z * b.x - a.x * b.z, z: Float = a.x * b.y - a.y * b.x
        return SIMD3<Float>(x, y, z)
    }
    static func largo(_ a: SIMD3<Float>) -> Float { punto(a, a).squareRoot() }
    static func unidad(_ a: SIMD3<Float>) -> SIMD3<Float> { let l = largo(a); return l > 1e-12 ? a / l : cero }
    static func sano(_ p: SIMD3<Float>) -> Bool { p.x.isFinite && p.y.isFinite && p.z.isFinite }
    /// A menos de `m` metros en cada eje. Una cara, y hasta un cuerpo, caben de sobra; más lejos es un archivo dañado.
    static func cabe(_ p: SIMD3<Float>, _ m: Float = 2) -> Bool { sano(p) && abs(p.x) < m && abs(p.y) < m && abs(p.z) < m }
    static func mediana(_ v: [Float]) -> Float? { v.isEmpty ? nil : v.sorted()[v.count / 2] }

    /// Resuelve un sistema de n por eliminación. nil = no se puede (no hay de dónde agarrarse en alguna dirección).
    static func resuelve(_ m: [Double], _ b: [Double]) -> [Double]? {
        let n = b.count
        var a = m, r = b
        for i in 0..<n {
            guard let p = (i..<n).max(by: { abs(a[$0 * n + i]) < abs(a[$1 * n + i]) }), abs(a[p * n + i]) > 1e-12 else { return nil }
            if p != i { for k in 0..<n { a.swapAt(p * n + k, i * n + k) }; r.swapAt(p, i) }
            for j in (i + 1)..<max(n, i + 1) {
                let f = a[j * n + i] / a[i * n + i]
                for k in i..<n { a[j * n + k] -= f * a[i * n + k] }
                r[j] -= f * r[i]
            }
        }
        for i in stride(from: n - 1, through: 0, by: -1) {
            for k in (i + 1)..<max(n, i + 1) { r[i] -= a[i * n + k] * r[k] }
            r[i] /= a[i * n + i]
        }
        return r.allSatisfy { $0.isFinite } ? r : nil
    }
}

/// El lente de una foto. En los ejes de ARKit la cámara mira hacia −z, con y hacia arriba; en la foto, v crece hacia abajo.
struct CaraLente: Equatable {
    var fx: Float, fy: Float, cx: Float, cy: Float, ancho: Int, alto: Int
    /// El mismo lente visto en otra resolución. Si la otra es más alta o más baja, se recorta por el centro.
    func en(ancho a: Int, alto h: Int) -> CaraLente {
        let k = Float(a) / Float(max(1, ancho)), sobra = (Float(h) - Float(alto) * k) / 2
        return CaraLente(fx: fx * k, fy: fy * k, cx: (cx + 0.5) * k - 0.5, cy: (cy + 0.5) * k - 0.5 + sobra, ancho: a, alto: h)
    }
    func pixel(_ p: SIMD3<Float>) -> (u: Float, v: Float, d: Float)? {
        let d = -p.z
        guard d > 0.05 else { return nil }
        return (u: cx + fx * p.x / d, v: cy - fy * p.y / d, d: d)
    }
    func lugar(_ u: Float, _ v: Float, _ d: Float) -> SIMD3<Float> { SIMD3<Float>((u - cx) / fx * d, (cy - v) / fy * d, -d) }
}

/// Un mapa de profundidad: metros a lo largo de la mirada; 0 = ahí no se midió nada.
struct CaraProfundidad {
    var lente: CaraLente
    var d: [Float]
    /// Los puntos que no midió la cámara y se tomaron de la malla de ARKit (ojos, cejas, brillos): pesan mucho menos.
    var prestado: [Bool]

    init(lente: CaraLente, d: [Float]) {
        self.lente = lente
        self.d = d.map { $0.isFinite && $0 > 0.1 && $0 < 1.5 ? $0 : 0 }
        prestado = [Bool](repeating: false, count: d.count)
    }

    /// Los bordes: donde la profundidad salta de golpe entre un punto y el de al lado, la cámara inventa puntos en el aire.
    static let salto: Float = 0.010
    mutating func limpiaBordes() {
        let a = lente.ancho, h = lente.alto, o = d
        guard o.count == a * h, a > 2, h > 2 else { return }
        for v in 0..<h {
            for u in 0..<a {
                let i = v * a + u, c = o[i]
                guard c > 0 else { continue }
                func salta(_ j: Int) -> Bool { o[j] > 0 && abs(o[j] - c) > Self.salto }
                if (u > 0 && salta(i - 1)) || (u + 1 < a && salta(i + 1)) || (v > 0 && salta(i - a)) || (v + 1 < h && salta(i + a)) { d[i] = 0 }
            }
        }
    }

    /// La profundidad de una malla vista desde una cámara (0 = no la ve).
    static func de(malla puntos: [SIMD3<Float>], triangulos: [Int], lente: CaraLente, caraACamara: CaraPose) -> [Float] {
        let a = lente.ancho, h = lente.alto
        var r = [Float](repeating: 0, count: a * h)
        let vistos = puntos.map { lente.pixel(caraACamara.lleva($0)) }
        for t in stride(from: 0, to: triangulos.count - 2, by: 3) {
            let i = triangulos[t], j = triangulos[t + 1], k = triangulos[t + 2]
            guard i >= 0, j >= 0, k >= 0, i < vistos.count, j < vistos.count, k < vistos.count, let p = vistos[i], let q = vistos[j], let s = vistos[k] else { continue }
            let area = (q.u - p.u) * (s.v - p.v) - (q.v - p.v) * (s.u - p.u)
            let izq = max(0, min(p.u, q.u, s.u).rounded(.up)), der = min(Float(a - 1), max(p.u, q.u, s.u).rounded(.down))
            let sube = max(0, min(p.v, q.v, s.v).rounded(.up)), baja = min(Float(h - 1), max(p.v, q.v, s.v).rounded(.down))
            guard area.isFinite, abs(area) > 1e-6, izq <= der, sube <= baja else { continue }
            for v in Int(sube)...Int(baja) {
                for u in Int(izq)...Int(der) {
                    let x = Float(u) - p.u, y = Float(v) - p.v
                    let wq = (x * (s.v - p.v) - y * (s.u - p.u)) / area, ws = ((q.u - p.u) * y - (q.v - p.v) * x) / area, wp = 1 - wq - ws
                    guard wp >= -1e-4, wq >= -1e-4, ws >= -1e-4 else { continue }
                    let z = 1 / (wp / p.d + wq / q.d + ws / s.d), n = v * a + u
                    if r[n] == 0 || z < r[n] { r[n] = z }
                }
            }
        }
        return r
    }

    /// La malla de ARKit sirve para dos cosas: comprobar que la profundidad y la cara de verdad caen en el mismo lugar (si no,
    /// la profundidad de ese cuadro no se usa) y prestar los puntos que faltan. Devuelve cuánto se separan, en metros (la
    /// mediana), o nil si no hubo con qué comparar.
    static let desvioMaximo: Float = 0.015
    @discardableResult mutating func completa(malla puntos: [SIMD3<Float>], triangulos: [Int], caraACamara: CaraPose) -> Float? {
        guard d.count == lente.ancho * lente.alto else { return nil }
        let suya = Self.de(malla: puntos, triangulos: triangulos, lente: lente, caraACamara: caraACamara)
        var dif: [Float] = []
        for i in stride(from: 0, to: d.count, by: 7) where suya[i] > 0 && d[i] > 0 { dif.append(abs(suya[i] - d[i])) }
        let mediana = dif.count >= 50 ? CaraCuenta.mediana(dif) : nil
        if (mediana ?? .infinity) > Self.desvioMaximo { for i in d.indices { d[i] = 0 } }
        for i in d.indices where d[i] == 0 && suya[i] > 0 { d[i] = suya[i]; prestado[i] = true }
        return mediana
    }
}

/// Hasta dónde llega una cabeza: sale de la propia cara que ve ARKit (que va de la barbilla a la frente) y le suma lo que le
/// falta: las orejas a los lados y atrás, y un poco de pelo arriba. El cuello se corta con un plano que sube hacia la nuca.
struct CaraCaja: Equatable {
    let desde: SIMD3<Float>, hasta: SIMD3<Float>, menton: SIMD3<Float>
    static let lado: Float = 0.030, atras: Float = 0.095, arriba: Float = 0.055, abajo: Float = 0.010, adelante: Float = 0.015, cuello: Float = 0.35

    init?(cara puntos: [SIMD3<Float>]) {
        guard puntos.count >= 100, var a = puntos.first else { return nil }
        var b = a, m = a
        for p in puntos {
            guard CaraCuenta.sano(p) else { return nil }
            a = pointwiseMin(a, p); b = pointwiseMax(b, p)
            if p.y < m.y { m = p }
        }
        let t = b - a
        guard t.x > 0.08, t.x < 0.25, t.y > 0.10, t.y < 0.30, t.z > 0.03, t.z < 0.25 else { return nil }
        desde = a - SIMD3<Float>(Self.lado, Self.abajo, Self.atras)
        hasta = b + SIMD3<Float>(Self.lado, Self.arriba, Self.adelante)
        menton = m
    }
    func cabeza(_ p: SIMD3<Float>) -> Bool {
        p.x >= desde.x && p.x <= hasta.x && p.y <= hasta.y && p.z >= desde.z && p.z <= hasta.z && p.y >= piso(p.z)
    }
    /// Hasta dónde baja la cabeza a esa profundidad: en la barbilla, casi hasta su borde; hacia atrás sube, como la mandíbula.
    func piso(_ z: Float) -> Float { menton.y - Self.abajo + max(0, menton.z - z) * Self.cuello }
}

/// El volumen donde se juntan los cuadros de una toma.
struct CaraVolumen {
    let caja: CaraCaja, paso: Float, nx: Int, ny: Int, nz: Int
    /// A cuánto de la superficie se deja de medir (metros).
    let corte: Float
    private var sdf: [Float], peso: [Float]
    static let fino: Float = 0.002, pesoTope: Float = 40

    init(_ c: CaraCaja, paso p: Float = CaraVolumen.fino) {
        caja = c; paso = p; corte = p * 4
        let t = (c.hasta - c.desde) / p
        nx = max(2, Int(t.x.rounded(.up)) + 1); ny = max(2, Int(t.y.rounded(.up)) + 1); nz = max(2, Int(t.z.rounded(.up)) + 1)
        sdf = [Float](repeating: 1, count: nx * ny * nz)
        peso = [Float](repeating: 0, count: nx * ny * nz)
    }

    /// Suma un cuadro. `caraACamara` lleva un punto de la cara a los ejes de la cámara; `calidad` (0 a 1) baja lo que pesa un
    /// cuadro lejano, oscuro o movido.
    mutating func suma(_ f: CaraProfundidad, caraACamara m: CaraPose, calidad: Float = 1) {
        let l = f.lente, a = l.ancho, h = l.alto, nx = nx, ny = ny, nz = nz, paso = paso, corte = corte, caja = caja
        guard f.d.count == a * h, f.prestado.count == a * h, m.sana, calidad > 0 else { return }
        let dx = m.gira(SIMD3<Float>(paso, 0, 0)), uMax = Float(a - 2), vMax = Float(h - 2)
        f.d.withUnsafeBufferPointer { d in
            f.prestado.withUnsafeBufferPointer { prestado in
                sdf.withUnsafeMutableBufferPointer { s in
                    peso.withUnsafeMutableBufferPointer { w in
                        for k in 0..<nz {
                            let z = caja.desde.z + Float(k) * paso, piso = caja.piso(z)
                            for j in 0..<ny {
                                let y = caja.desde.y + Float(j) * paso
                                guard y >= piso else { continue }
                                var p = m.lleva(SIMD3<Float>(caja.desde.x, y, z)) - dx
                                var n = (k * ny + j) * nx - 1
                                for _ in 0..<nx {
                                    p += dx; n += 1
                                    let hondo = -p.z
                                    guard hondo > 0.05 else { continue }
                                    let u = l.cx + l.fx * p.x / hondo, v = l.cy - l.fy * p.y / hondo
                                    guard u > 1, v > 1, u < uMax, v < vMax else { continue }
                                    let i = Int(v + 0.5) * a + Int(u + 0.5), medido = d[i]
                                    guard medido > 0 else { continue }
                                    let falta = medido - hondo
                                    guard falta > -corte else { continue }
                                    // De canto se mide peor: pesa menos.
                                    let de = d[i + 1], iz = d[i - 1], ar = d[i - a], ab = d[i + a]
                                    let gu = de > 0 && iz > 0 ? (de - iz) / 2 : corte / 4, gv = ar > 0 && ab > 0 ? (ar - ab) / 2 : corte / 4
                                    let ancho = medido / l.fx, inclinado = (gu * gu + gv * gv) / (ancho * ancho)
                                    let suyo = calidad * (prestado[i] ? 0.08 : 1) / (1 + inclinado)
                                    let valor = min(1, falta / corte), antes = w[n]
                                    s[n] = (s[n] * antes + valor * suyo) / (antes + suyo)
                                    w[n] = min(CaraVolumen.pesoTope, antes + suyo)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// La distancia en ese punto (en cortes) y hacia dónde crece. nil = ahí todavía no se sabe.
    private func lee(_ p: SIMD3<Float>) -> (valor: Float, cuesta: SIMD3<Float>)? {
        let q = (p - caja.desde) / paso
        guard q.x >= 0, q.y >= 0, q.z >= 0, q.x < Float(nx - 1), q.y < Float(ny - 1), q.z < Float(nz - 1) else { return nil }
        let i = Int(q.x), j = Int(q.y), k = Int(q.z), x = q.x - Float(i), y = q.y - Float(j), z = q.z - Float(k)
        let n = (k * ny + j) * nx + i, m = n + nx * ny
        guard peso[n] >= 0.05, peso[n + 1] >= 0.05, peso[n + nx] >= 0.05, peso[n + nx + 1] >= 0.05, peso[m] >= 0.05, peso[m + 1] >= 0.05, peso[m + nx] >= 0.05, peso[m + nx + 1] >= 0.05 else { return nil }
        // Dos capas, cada una con sus cuatro esquinas.
        func capa(_ o: Int) -> (v: Float, dx: Float, dy: Float) {
            let a = sdf[o], b = sdf[o + 1], c = sdf[o + nx], d = sdf[o + nx + 1]
            let ab = a + (b - a) * x, cd = c + (d - c) * x
            return (v: ab + (cd - ab) * y, dx: (b - a) + ((d - c) - (b - a)) * y, dy: cd - ab)
        }
        let c0 = capa(n), c1 = capa(m)
        return (valor: c0.v + (c1.v - c0.v) * z, cuesta: SIMD3<Float>(c0.dx + (c1.dx - c0.dx) * z, c0.dy + (c1.dy - c0.dy) * z, c1.v - c0.v))
    }

    /// Qué tan bien se vio ese punto en esta toma, de 0 a 1.
    static let pesoLleno: Float = 6
    func confianza(_ p: SIMD3<Float>) -> Float {
        let q = (p - caja.desde) / paso
        guard q.x >= 0, q.y >= 0, q.z >= 0, q.x < Float(nx - 1), q.y < Float(ny - 1), q.z < Float(nz - 1) else { return 0 }
        return min(1, peso[(Int(q.z + 0.5) * ny + Int(q.y + 0.5)) * nx + Int(q.x + 0.5)] / Self.pesoLleno)
    }

    /// Qué tanto se deja corregir a ARKit: más que esto es que se perdió, y vale lo que dijo ARKit.
    static let correMaximo: Float = 0.015, giraMaximo: Float = 0.12
    /// ARKit sigue la cabeza con unos milímetros de error, sobre todo de lado. Antes de sumar un cuadro se corre lo justo para que
    /// caiga encima de lo que ya hay (punto contra plano, contra el mismo volumen). Devuelve la pose corregida, o la misma.
    func alinea(_ f: CaraProfundidad, caraACamara m: CaraPose, vueltas: Int = 8) -> CaraPose {
        let l = f.lente, salto = max(1, l.ancho / 160)
        var pts: [(p: SIMD3<Float>, w: Double)] = []
        for v in stride(from: 0, to: l.alto, by: salto) {
            for u in stride(from: 0, to: l.ancho, by: salto) {
                let i = v * l.ancho + u, d = f.d[i]
                if d > 0 { pts.append((p: l.lugar(Float(u), Float(v), d), w: f.prestado[i] ? 0.05 : 1)) }
            }
        }
        var pose = m.alReves
        for _ in 0..<vueltas {
            var s = CaraAjuste(conEscala: false)
            for q in pts {
                let p = pose.lleva(q.p)
                guard caja.cabeza(p), let e = lee(p), abs(e.valor) < 0.95 else { continue }
                let g = CaraCuenta.largo(e.cuesta)
                guard g > 1e-4 else { continue }
                let r = e.valor * corte
                s.suma(p, normal: e.cuesta / g, falta: r, peso: q.w * Double(abs(r) < 0.003 ? 1 : 0.003 / abs(r)))   // los que se salen mucho no mandan
            }
            guard s.n >= 200, let x = s.resuelve() else { return m }
            pose = CaraPose.paso(giro: x.giro, mueve: x.mueve).despues(de: pose)
            if CaraCuenta.largo(x.giro) < 2e-4, CaraCuenta.largo(x.mueve) < 5e-5 { break }
        }
        guard pose.sana else { return m }
        let cambio = pose.despues(de: m), centro = SIMD3<Float>(0, 0, caja.hasta.z - 0.08), corre = CaraCuenta.largo(cambio.lleva(centro) - centro)
        let traza = Double(cambio.x.x + cambio.y.y + cambio.z.z), gira = Float(acos(min(1, max(-1, (traza - 1) / 2))))
        return corre <= Self.correMaximo && gira <= Self.giraMaximo ? pose.alReves : m
    }

    /// Lo que hace falta haber visto un punto para que cuente (un cuadro de frente pesa 1; uno prestado, casi nada).
    static let pesoMinimo: Float = 0.12

    /// La superficie: un punto por cada celda que la cruza, y un cuadrado por cada arista que cambia de lado.
    func malla() -> FiguraMalla {
        var m = FiguraMalla()
        let cx = nx - 1, cy = ny - 1, cz = nz - 1, fila = nx, capa = nx * ny, ny = ny, nx = nx
        var quien = [Int32](repeating: -1, count: cx * cy * cz)
        let esquina = [0, 1, fila, fila + 1, capa, capa + 1, capa + fila, capa + fila + 1]
        let donde = (0..<8).map { (e: Int) -> SIMD3<Float> in
            let x: Int = e & 1, y: Int = (e / 2) & 1, z: Int = e / 4
            return SIMD3<Float>(Float(x), Float(y), Float(z))
        }
        let aristas = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
        var v = [Float](repeating: 0, count: 8)
        for k in 0..<cz { for j in 0..<cy { for i in 0..<cx {
            let n = (k * ny + j) * nx + i
            var adentro = 0, visto = true
            for e in 0..<8 {
                let q = n + esquina[e]
                if peso[q] < Self.pesoMinimo { visto = false; break }
                v[e] = sdf[q]
                if v[e] < 0 { adentro += 1 }
            }
            guard visto, adentro > 0, adentro < 8 else { continue }
            var suma = CaraCuenta.cero, cuantas: Float = 0
            for (a, b) in aristas where (v[a] < 0) != (v[b] < 0) {
                suma += donde[a] + (donde[b] - donde[a]) * (v[a] / (v[a] - v[b]))
                cuantas += 1
            }
            quien[(k * cy + j) * cx + i] = Int32(m.puntos.count)
            let celda = SIMD3<Float>(Float(i), Float(j), Float(k)) + suma / cuantas
            m.puntos.append(caja.desde + celda * paso)
        } } }
        // Cada arista de la cuadrícula que cambia de signo une las cuatro celdas que la tocan, en orden para que la cara de
        // afuera mire hacia afuera.
        func celda(_ i: Int, _ j: Int, _ k: Int) -> Int32 { quien[(k * cy + j) * cx + i] }
        func une(_ a: Int32, _ b: Int32, _ c: Int32, _ d: Int32, _ afuera: Bool) {
            guard a >= 0, b >= 0, c >= 0, d >= 0 else { return }
            let q = afuera ? [a, b, c, a, c, d] : [a, d, c, a, c, b]
            m.indices += q.map { UInt32($0) }
        }
        for k in 0..<cz { for j in 0..<cy { for i in 0..<cx where celda(i, j, k) >= 0 {
            let n = (k * ny + j) * nx + i, aqui = sdf[n] < 0
            if j > 0, k > 0, (sdf[n + 1] < 0) != aqui { une(celda(i, j - 1, k - 1), celda(i, j, k - 1), celda(i, j, k), celda(i, j - 1, k), aqui) }
            if i > 0, k > 0, (sdf[n + fila] < 0) != aqui { une(celda(i - 1, j, k - 1), celda(i - 1, j, k), celda(i, j, k), celda(i, j, k - 1), aqui) }
            if i > 0, j > 0, (sdf[n + capa] < 0) != aqui { une(celda(i - 1, j - 1, k), celda(i, j - 1, k), celda(i, j, k), celda(i - 1, j, k), aqui) }
        } } }
        return m
    }
}

/// Las cuentas para acomodar una nube de puntos sobre una superficie (punto contra plano): giro, paso y, si se pide, tamaño.
struct CaraAjuste {
    private let k: Int
    private var a: [Double], b: [Double]
    private(set) var n = 0
    init(conEscala: Bool) { k = conEscala ? 7 : 6; a = [Double](repeating: 0, count: k * k); b = [Double](repeating: 0, count: k) }
    /// `falta`: cuánto está `p` por fuera de la superficie, a lo largo de su normal.
    mutating func suma(_ p: SIMD3<Float>, normal d: SIMD3<Float>, falta r: Float, peso w: Double) {
        let c = CaraCuenta.cruz(p, d)
        let fila = [Double(c.x), Double(c.y), Double(c.z), Double(d.x), Double(d.y), Double(d.z), Double(CaraCuenta.punto(p, d))]
        for i in 0..<k {
            let f = w * fila[i]
            for j in 0..<k { a[i * k + j] += f * fila[j] }
            b[i] -= f * Double(r)
        }
        n += 1
    }
    /// Sin de dónde agarrarse en alguna dirección, ahí se queda quieto.
    func resuelve() -> (giro: SIMD3<Float>, mueve: SIMD3<Float>, crece: Float)? {
        var m = a
        for i in 0..<k { m[i * k + i] += Double(n) * (i >= 3 && i < 6 ? 1e-4 : 1e-6) }
        guard n > 0, let x = CaraCuenta.resuelve(m, b) else { return nil }
        return (giro: SIMD3<Float>(Float(x[0]), Float(x[1]), Float(x[2])), mueve: SIMD3<Float>(Float(x[3]), Float(x[4]), Float(x[5])), crece: k == 7 ? Float(x[6]) : 0)
    }
}

/// Una foto a color de un tramo, con el lugar exacto desde donde se tomó. Vive solo en la memoria: nunca llega a un archivo.
struct CaraFoto {
    var lente: CaraLente, caraACamara: CaraPose, profundidad: CaraProfundidad
    /// Los dos planos de la cámara: brillo (uno por punto) y color (Cb y Cr, uno por cada cuatro), en rango completo.
    var brillo: [UInt8], tinte: [UInt8]

    /// El color en ese punto (0 a 1), con la matriz que Apple da para ARFrame.capturedImage.
    func color(_ u: Float, _ v: Float) -> SIMD3<Float>? {
        let a = lente.ancho, h = lente.alto, ac = a / 2, hc = h / 2
        guard brillo.count == a * h, tinte.count == ac * hc * 2, u >= 0, v >= 0, u < Float(a - 1), v < Float(h - 1) else { return nil }
        let i = Int(u), j = Int(v), x = u - Float(i), y = v - Float(j), n = j * a + i
        let arriba = Float(brillo[n]) * (1 - x) + Float(brillo[n + 1]) * x, abajo = Float(brillo[n + a]) * (1 - x) + Float(brillo[n + a + 1]) * x
        let luz = (arriba + (abajo - arriba) * y) / 255, c = (min(hc - 1, j / 2) * ac + min(ac - 1, i / 2)) * 2
        let cb = Float(tinte[c]) / 255 - 0.5, cr = Float(tinte[c + 1]) / 255 - 0.5
        let r = SIMD3<Float>(luz + 1.402 * cr, luz - 0.3441 * cb - 0.7141 * cr, luz + 1.772 * cb)
        return pointwiseMin(SIMD3<Float>(1, 1, 1), pointwiseMax(CaraCuenta.cero, r))
    }
    /// ¿Se ve ese punto de la cara desde aquí, y qué tan de frente? El color sale de la foto que mejor lo ve.
    func mira(_ p: SIMD3<Float>, normal n: SIMD3<Float>) -> (color: SIMD3<Float>, peso: Float)? {
        let c = caraACamara.lleva(p), frente = CaraCuenta.punto(caraACamara.gira(n), CaraCuenta.unidad(c * -1))
        guard frente > 0.2, let q = lente.pixel(c), let z = profundidad.lente.pixel(c) else { return nil }
        let u = Int(z.u.rounded()), v = Int(z.v.rounded())
        guard u >= 0, v >= 0, u < profundidad.lente.ancho, v < profundidad.lente.alto else { return nil }
        let hay = profundidad.d[v * profundidad.lente.ancho + u]
        guard hay > 0, z.d <= hay + 0.008, let k = color(q.u, q.v) else { return nil }
        let f2 = frente * frente, f4 = f2 * f2
        return (color: k, peso: f4 * f4)
    }
}

enum CaraMallaReglas {
    /// Separa los pedazos y deja el más grande. `suelto` = qué parte de los triángulos estaba en otro lado.
    static func principal(_ m: FiguraMalla) -> (malla: FiguraMalla, suelto: Double) {
        guard !m.indices.isEmpty else { return (malla: FiguraMalla(), suelto: 1) }
        var jefe = Array(0..<m.puntos.count)
        func raiz(_ i: Int) -> Int { var r = i; while jefe[r] != r { jefe[r] = jefe[jefe[r]]; r = jefe[r] }; return r }
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) {
            let a = raiz(Int(m.indices[t]))
            jefe[raiz(Int(m.indices[t + 1]))] = a
            jefe[raiz(Int(m.indices[t + 2]))] = a
        }
        var cuenta = [Int](repeating: 0, count: m.puntos.count)
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) { cuenta[raiz(Int(m.indices[t]))] += 1 }
        guard let gana = cuenta.indices.max(by: { cuenta[$0] < cuenta[$1] }) else { return (malla: FiguraMalla(), suelto: 1) }
        return (malla: solo(m) { raiz(Int($0)) == gana }, suelto: 1 - Double(cuenta[gana]) / Double(m.indices.count / 3))
    }
    /// Los triángulos cuyo primer punto pasa, con sus puntos numerados otra vez.
    static func solo(_ m: FiguraMalla, _ pasa: (UInt32) -> Bool) -> FiguraMalla {
        var nuevo = [Int](repeating: -1, count: m.puntos.count), r = FiguraMalla()
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) where pasa(m.indices[t]) {
            for e in 0..<3 {
                let i = Int(m.indices[t + e])
                if nuevo[i] < 0 { nuevo[i] = r.puntos.count; r.puntos.append(m.puntos[i]) }
                r.indices.append(UInt32(nuevo[i]))
            }
        }
        return r
    }

    /// Alisa el grano de la cámara sin encoger la cara (Taubin: un paso hacia adentro y otro hacia afuera).
    static func alisa(_ m: FiguraMalla, veces: Int = 4) -> FiguraMalla {
        var r = m
        for _ in 0..<veces {
            for f in [Float(0.5), Float(-0.53)] {
                var suma = [SIMD3<Float>](repeating: CaraCuenta.cero, count: r.puntos.count), n = [Float](repeating: 0, count: r.puntos.count)
                for t in stride(from: 0, to: r.indices.count - 2, by: 3) {
                    let a = Int(r.indices[t]), b = Int(r.indices[t + 1]), c = Int(r.indices[t + 2]), pa = r.puntos[a], pb = r.puntos[b], pc = r.puntos[c]
                    suma[a] += pb + pc; suma[b] += pa + pc; suma[c] += pa + pb
                    n[a] += 2; n[b] += 2; n[c] += 2
                }
                for i in r.puntos.indices where n[i] > 0 { r.puntos[i] += (suma[i] / n[i] - r.puntos[i]) * f }
            }
        }
        return r
    }

    /// Los puntos del borde: donde se acaba lo que se vio.
    static func borde(_ m: FiguraMalla) -> Set<UInt32> {
        var veces: [UInt64: Int] = [:]
        veces.reserveCapacity(m.indices.count / 2)
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) { for e in 0..<3 { veces[lado(m.indices[t + e], m.indices[t + (e + 1) % 3]), default: 0] += 1 } }
        var r = Set<UInt32>()
        for (k, n) in veces where n == 1 { r.insert(UInt32(k >> 32)); r.insert(UInt32(truncatingIfNeeded: k)) }
        return r
    }
    /// Hacia la orilla de lo visto se confía cada vez menos (nada en el borde, todo a 12 mm): así una toma se funde con lo que
    /// ya había sin dejar costura. `c`: la confianza de cada punto, de 0 a 1.
    static let orilla: Float = 0.012
    static func confianza(_ m: FiguraMalla, _ c: [Float]) -> [UInt8] {
        let b = borde(m)
        var lejos = m.puntos.indices.map { b.contains(UInt32($0)) ? Float(0) : orilla }
        for _ in 0..<12 {
            for t in stride(from: 0, to: m.indices.count - 2, by: 3) { for e in 0..<3 {
                let i = Int(m.indices[t + e]), k = Int(m.indices[t + (e + 1) % 3]), l = CaraCuenta.largo(m.puntos[i] - m.puntos[k])
                lejos[i] = min(lejos[i], lejos[k] + l); lejos[k] = min(lejos[k], lejos[i] + l)
            } }
        }
        return lejos.indices.map { (i: Int) -> UInt8 in
            let f: Float = lejos[i] / orilla, q: Float = min(1, max(0, c[i]))
            let v: Float = q * f * f * 255
            return UInt8(v)
        }
    }
    static func lado(_ a: UInt32, _ b: UInt32) -> UInt64 {
        let menor = UInt64(min(a, b)), mayor = UInt64(max(a, b))
        return (menor << 32) | mayor
    }

    /// Parte por la mitad los lados que se pidan. La forma no cambia, pero hay más puntos donde afinar y poner color. El
    /// vecino se parte igual: nunca quedan rendijas.
    static func parte(_ m: FiguraMalla, si: (UInt32, UInt32) -> Bool = { _, _ in true }) -> FiguraMalla {
        var r = FiguraMalla(), medio: [UInt64: UInt32] = [:]
        r.puntos = m.puntos
        medio.reserveCapacity(m.indices.count / 2)
        r.indices.reserveCapacity(m.indices.count * 4)
        func mitad(_ a: UInt32, _ b: UInt32) -> UInt32? {
            let k = lado(a, b)
            if let i = medio[k] { return i }
            guard si(min(a, b), max(a, b)) else { return nil }
            let i = UInt32(r.puntos.count)
            r.puntos.append((m.puntos[Int(a)] + m.puntos[Int(b)]) / 2)
            medio[k] = i
            return i
        }
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) {
            // Da la vuelta al triángulo juntando sus puntos y sus mitades, y lo cierra desde la primera mitad.
            let v = [m.indices[t], m.indices[t + 1], m.indices[t + 2]], h = [mitad(v[0], v[1]), mitad(v[1], v[2]), mitad(v[2], v[0])]
            if let a = h[0], let b = h[1], let c = h[2] {
                r.indices += [v[0], a, c, a, v[1], b, c, b, v[2], a, b, c]
            } else if let i = h.firstIndex(where: { $0 != nil }), let a = h[i] {
                let v1 = v[(i + 1) % 3], v2 = v[(i + 2) % 3], v0 = v[i], b = h[(i + 1) % 3], c = h[(i + 2) % 3]
                if let b { r.indices += [a, v1, b, a, b, v2, a, v2, v0] } else if let c { r.indices += [a, v1, v2, a, v2, c, a, c, v0] } else { r.indices += [a, v1, v2, a, v2, v0] }
            } else {
                r.indices += v
            }
        }
        return r
    }

    /// Le pone color a una toma con sus fotos. La primera es la de frente: las demás se igualan a su luz, porque la cámara
    /// cambia de exposición mientras el ángulo cambia. El cuarto número dice cuánto vale ese color (0 = ninguna foto lo vio).
    static func pinta(_ m: FiguraMalla, fotos: [CaraFoto]) -> [SIMD4<UInt8>] {
        let n = m.normales(), k = m.puntos.count, brillo = SIMD3<Float>(0.299, 0.587, 0.114), muestra = max(1, k / 20_000)
        var suma = [SIMD3<Float>](repeating: CaraCuenta.cero, count: k), peso = [Float](repeating: 0, count: k)
        for (i, f) in fotos.enumerated() {
            var iguala: Float = 1
            if i > 0, let primera = fotos.first {
                var a: Float = 0, b: Float = 0, w: Float = 0
                for q in stride(from: 0, to: k, by: muestra) {
                    guard let x = primera.mira(m.puntos[q], normal: n[q]), let y = f.mira(m.puntos[q], normal: n[q]) else { continue }
                    let c = min(x.peso, y.peso)
                    a += CaraCuenta.punto(x.color, brillo) * c; b += CaraCuenta.punto(y.color, brillo) * c; w += c
                }
                if w > 5, b > 0 { iguala = min(1.5, max(0.67, a / b)) }
            }
            for q in 0..<k {
                guard let y = f.mira(m.puntos[q], normal: n[q]) else { continue }
                let w = y.peso * (i == 0 ? 1.5 : 1)
                suma[q] += y.color * (iguala * w)
                peso[q] += w
            }
        }
        return (0..<k).map { q in peso[q] > 1e-4 ? ocho(suma[q] / peso[q], min(1, 0.02 + peso[q])) : SIMD4<UInt8>(0, 0, 0, 0) }
    }
    static func ocho(_ c: SIMD3<Float>, _ a: Float) -> SIMD4<UInt8> {
        func u(_ x: Float) -> UInt8 { UInt8(min(255, max(0, (x.isFinite ? x : 0) * 255 + 0.5))) }
        return SIMD4<UInt8>(u(c.x), u(c.y), u(c.z), u(a))
    }
}
