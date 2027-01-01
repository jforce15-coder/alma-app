import Foundation

/// Tu cara en 3D se perfecciona, no se cambia (Juan, 31-dic-2026: «estos son solo mejoras, entonces van a ir mejorando el molde de
/// la cara de la persona, las proporciones… podemos hacer 2, 3, 4 3D y no se chocan uno con otro, sino que solo se van sumando y
/// perfeccionando. Si encuentra uno que es completamente ajeno, no lo toma en cuenta»).
/// Hay un molde (la cabeza del avatar estándar, que no es de nadie) y tomas. Cada toma se acomoda encima (lugar, giro y tamaño)
/// y mueve el molde solo donde vio bien; lo que no vio queda como estaba y el paso de una zona a otra es suave. El resultado se
/// calcula siempre desde el molde con todas las tomas a la vez: por eso el orden da igual y deshacer es quitar la última.
/// Una toma ajena o rota se deja fuera comparando su forma con la que ya hay, dentro del teléfono: no dice de quién es la cara,
/// ni guarda ninguna medida para reconocer a nadie. Sin cámara, pantalla ni archivos. Prueba: Pruebas/EscaneoCara.

/// Una cara con color por punto: el resultado que se ve.
struct CaraMalla { var forma = FiguraMalla(), colores: [SIMD4<UInt8>] = [] }

/// Una toma aceptada, como se guarda. Sin triángulos ni color también vale: es una nube de puntos en metros, de la cámara que
/// sea (así entra el escaneo de antes, y así puede entrar uno hecho con el LiDAR de la cámara de atrás).
struct CaraToma {
    var forma = FiguraMalla()
    /// Qué tan bien se vio cada punto (0 a 255); el borde de lo visto vale 0.
    var confianza: [UInt8] = []
    /// El color, en los puntos de la malla partida dos veces (la más fina). Su cuarto número dice cuánto vale.
    var finos: [SIMD4<UInt8>] = []
    /// La toma entera, de 0 a 1: luz, distancia y nitidez.
    var calidad: Float = 1
    static func fina(_ m: FiguraMalla) -> FiguraMalla { CaraMallaReglas.parte(CaraMallaReglas.parte(m)) }

    /// Ni vacía, ni cortada, ni con números rotos o enormes.
    var sana: Bool {
        guard forma.puntos.count >= 1_500, forma.puntos.count <= 400_000, confianza.count == forma.puntos.count, calidad.isFinite, forma.puntos.allSatisfy({ CaraCuenta.cabe($0) }) else { return false }
        return forma.indices.count % 3 == 0 && forma.indices.allSatisfy { Int($0) < forma.puntos.count }
    }
}

/// Dónde cae una toma sobre el molde.
struct CaraLugar: Equatable {
    var pose = CaraPose(), escala: Float = 1
    func lleva(_ p: SIMD3<Float>) -> SIMD3<Float> { pose.gira(p) * escala + pose.t }
    func regresa(_ q: SIMD3<Float>) -> SIMD3<Float> { pose.desgira(q - pose.t) / escala }
}

enum CaraZona: Int, CaseIterable {
    case centro, frente, izquierda, derecha, mandibula
    var nombre: String {
        switch self {
        case .centro: return "el centro de tu cara"
        case .frente: return "tu frente"
        case .izquierda: return "tu lado izquierdo"
        case .derecha: return "tu lado derecho"
        case .mandibula: return "tu mandíbula"
        }
    }
}

/// Por qué una toma no se suma, dicho para la persona.
enum CaraFuera: Error, Equatable, CaseIterable {
    case rota, noEsCara, noCalza
    var texto: String {
        switch self {
        case .rota: return "Esa toma salió incompleta y no se sumó. Tu 3D sigue igual."
        case .noEsCara: return "Ahí no se ve bien una cara, así que no se sumó. Tu 3D sigue igual."
        case .noCalza: return "Esa toma no calza con tu 3D, así que no se sumó. Tu 3D sigue igual."
        }
    }
}

/// Buscar el punto más cercano sin mirarlos todos: los puntos repartidos en cajitas.
struct CaraVecinos {
    let puntos: [SIMD3<Float>], normales: [SIMD3<Float>]
    private var a = CaraCuenta.cero, celda: Float = 1, n = SIMD3<Int>(1, 1, 1), inicio: [Int32] = [0, 0], orden: [Int32] = []

    /// `vale` deja fuera los puntos que no se usan (sin color, en el borde).
    init(_ p: [SIMD3<Float>], normales m: [SIMD3<Float>], celda c: Float, vale: (Int) -> Bool) {
        puntos = p; normales = m
        let quien = p.indices.filter(vale)
        guard let q = quien.first else { return }
        var b = p[q]
        a = p[q]
        for i in quien { a = pointwiseMin(a, p[i]); b = pointwiseMax(b, p[i]) }
        let t = b - a
        celda = max(c, max(t.x, max(t.y, t.z)) / 200)
        n = SIMD3<Int>(Int(t.x / celda) + 1, Int(t.y / celda) + 1, Int(t.z / celda) + 1)
        inicio = [Int32](repeating: 0, count: n.x * n.y * n.z + 1)
        orden = [Int32](repeating: 0, count: quien.count)
        for i in quien { inicio[caja(p[i]) + 1] += 1 }
        for i in 1..<inicio.count { inicio[i] += inicio[i - 1] }
        var va = inicio
        for i in quien { let k = caja(p[i]); orden[Int(va[k])] = Int32(i); va[k] += 1 }
    }
    private func caja(_ p: SIMD3<Float>) -> Int {
        let q = (p - a) / celda
        return (min(n.z - 1, max(0, Int(q.z))) * n.y + min(n.y - 1, max(0, Int(q.y)))) * n.x + min(n.x - 1, max(0, Int(q.x)))
    }
    /// El más cercano que mire para el mismo lado (`giro` = el coseno mínimo entre las dos normales).
    func cerca(_ p: SIMD3<Float>, normal d: SIMD3<Float>, radio: Float, giro: Float) -> Int? {
        guard !orden.isEmpty, CaraCuenta.sano(p) else { return nil }
        let q = (p - a) / celda
        guard abs(q.x) < 1e6, abs(q.y) < 1e6, abs(q.z) < 1e6 else { return nil }
        let i = Int(q.x.rounded(.down)), j = Int(q.y.rounded(.down)), k = Int(q.z.rounded(.down)), tope = Int((radio / celda).rounded(.up))
        var mejor = radio * radio, quien: Int?
        for s in 0...tope {
            for z in (k - s)...(k + s) where z >= 0 && z < n.z {
                for y in (j - s)...(j + s) where y >= 0 && y < n.y {
                    // En las tapas de la cáscara van todas; en lo demás, solo las dos puntas.
                    let punta = abs(z - k) == s || abs(y - j) == s
                    for x in stride(from: i - s, through: i + s, by: punta || s == 0 ? 1 : 2 * s) where x >= 0 && x < n.x {
                        let c = (z * n.y + y) * n.x + x
                        for o in Int(inicio[c])..<Int(inicio[c + 1]) {
                            let e = Int(orden[o]), v = puntos[e] - p, l = CaraCuenta.punto(v, v)
                            if l < mejor, normales.isEmpty || CaraCuenta.punto(normales[e], d) > giro { mejor = l; quien = e }
                        }
                    }
                }
            }
            if quien != nil, mejor <= Float(s * s) * celda * celda { break }
        }
        return quien
    }
}

/// Un valor suave en el espacio: lo que se sabe en unos puntos se reparte a sus alrededores y se apaga donde nadie sabe.
struct CaraCampo {
    private let a: SIMD3<Float>, celda: Float, nx: Int, ny: Int, nz: Int
    private var v: [SIMD4<Float>]
    init(_ p: [SIMD3<Float>], celda c: Float) {
        var x = p.first ?? CaraCuenta.cero, y = x
        for q in p { x = pointwiseMin(x, q); y = pointwiseMax(y, q) }
        let borde = SIMD3<Float>(repeating: 5 * c), largo: SIMD3<Float> = y - x + borde + borde, t: SIMD3<Float> = largo / c
        a = x - borde; celda = c
        nx = Int(t.x) + 2; ny = Int(t.y) + 2; nz = Int(t.z) + 2
        v = [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, 0, 0), count: nx * ny * nz)
    }
    /// nil = fuera de donde alguien sabe algo.
    private func sitio(_ p: SIMD3<Float>) -> (n: Int, f: SIMD3<Float>)? {
        let q = (p - a) / celda
        guard q.x >= 0, q.y >= 0, q.z >= 0, q.x < Float(nx - 1), q.y < Float(ny - 1), q.z < Float(nz - 1) else { return nil }
        let i = Int(q.x), j = Int(q.y), k = Int(q.z)
        return (n: (k * ny + j) * nx + i, f: SIMD3<Float>(q.x - Float(i), q.y - Float(j), q.z - Float(k)))
    }
    mutating func pon(_ p: SIMD3<Float>, _ x: SIMD4<Float>) {
        guard let s = sitio(p) else { return }
        for e in 0..<8 {
            let i: Int = e & 1, j: Int = (e / 2) & 1, k: Int = e / 4
            let w = (i == 1 ? s.f.x : 1 - s.f.x) * (j == 1 ? s.f.y : 1 - s.f.y) * (k == 1 ? s.f.z : 1 - s.f.z)
            v[s.n + i + j * nx + k * nx * ny] += x * w
        }
    }
    func lee(_ p: SIMD3<Float>) -> SIMD4<Float> {
        guard let s = sitio(p) else { return SIMD4<Float>(0, 0, 0, 0) }
        func fila(_ n: Int) -> SIMD4<Float> { v[n] * (1 - s.f.x) + v[n + 1] * s.f.x }
        func capa(_ n: Int) -> SIMD4<Float> { fila(n) * (1 - s.f.y) + fila(n + nx) * s.f.y }
        return capa(s.n) * (1 - s.f.z) + capa(s.n + nx * ny) * s.f.z
    }
    /// Una campana de 1,5 cajitas, eje por eje; llega a 4 y ahí se acaba.
    static let campana: [Float] = [0.2675, 0.2142, 0.1100, 0.0362, 0.0076]
    mutating func reparte() {
        let todos = v.count
        for (paso, largo) in [(1, nx), (nx, ny), (nx * ny, nz)] {
            let antes = v
            antes.withUnsafeBufferPointer { o in
                v.withUnsafeMutableBufferPointer { d in
                    Self.campana.withUnsafeBufferPointer { c in
                        for bloque in stride(from: 0, to: todos, by: paso * largo) {
                            for i in 0..<largo {
                                let desde = bloque + i * paso
                                for n in desde..<(desde + paso) {
                                    var s = o[n] * c[0]
                                    for e in 1...4 {
                                        if i >= e { s += o[n - e * paso] * c[e] }
                                        if i + e < largo { s += o[n + e * paso] * c[e] }
                                    }
                                    d[n] = s
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// El molde: la cabeza del avatar estándar de la app (CC0, no es de nadie), con puntos cada 5 mm o menos y la nariz en su lugar.
struct CaraMolde {
    let forma: FiguraMalla, normales: [SIMD3<Float>]
    /// La punta de la nariz: de ahí salen las zonas y ahí se apoya una toma para empezar a acomodarse.
    let nariz: SIMD3<Float>
    let zona: [CaraZona?]
    /// Lo que se ve desde afuera. El avatar trae también lo de adentro (la boca, los ojos): eso solo acompaña.
    let afuera: [Bool]
    /// Los puntos con los que se acomoda una toma (la cara y sus lados) y los que dicen si es una cara (el centro).
    let apoyo: [Int], pocos: [Int], centro: [Int]
    static let lado: Float = 0.005

    /// Corta la cabeza de un cuerpo de pie que mira a +z, en metros.
    init?(cuerpo c: FiguraMalla) {
        guard let alto = c.puntos.map(\.y).max(), alto > 1, alto < 2.5 else { return nil }
        let corte = alto - alto * 0.148
        var m = CaraMallaReglas.solo(c) { _ in true }
        var v = FiguraMalla()
        v.puntos = m.puntos
        for t in stride(from: 0, to: m.indices.count - 2, by: 3) {
            let q = [m.indices[t], m.indices[t + 1], m.indices[t + 2]]
            if q.contains(where: { m.puntos[Int($0)].y > corte }) { v.indices += q }
        }
        m = CaraMallaReglas.solo(v) { _ in true }
        for _ in 0..<4 {
            let p = m.puntos
            m = CaraMallaReglas.parte(m) { CaraCuenta.largo(p[Int($0)] - p[Int($1)]) > Self.lado }
        }
        let arriba = m.puntos.indices.filter { m.puntos[$0].y > corte }
        guard let n = arriba.filter({ abs(m.puntos[$0].x) < 0.02 && m.puntos[$0].y > alto * 0.875 && m.puntos[$0].y < alto * 0.96 }).max(by: { m.puntos[$0].z < m.puntos[$1].z }) else { return nil }
        // Los ejes de una cara: x al centro, y la nariz un poco abajo del origen y adelante, como en ARKit.
        let punta = SIMD3<Float>(0, -0.02, 0.07), mueve = punta - SIMD3<Float>(0, m.puntos[n].y, m.puntos[n].z)
        for i in m.puntos.indices { m.puntos[i] = SIMD3<Float>(m.puntos[i].x, max(corte, m.puntos[i].y), m.puntos[i].z) + mueve }
        forma = m; normales = m.normales(); nariz = punta
        let ve = Self.seVe(m, normales)
        afuera = ve
        zona = m.puntos.indices.map { ve[$0] ? Self.zona(m.puntos[$0] - punta) : nil }
        let z = zona
        let caras = m.puntos.indices.filter { z[$0] != nil }
        let paso = max(1, caras.count / 5_000)
        apoyo = caras.enumerated().filter { $0.offset % paso == 0 }.map(\.element)
        pocos = apoyo.enumerated().filter { $0.offset % 4 == 0 }.map(\.element)
        centro = caras.filter { z[$0] == .centro }
        guard apoyo.count > 1_000, centro.count > 500 else { return nil }
    }
    /// Se mira la cabeza desde nueve lados: un punto cuenta si alguno lo ve sin nada delante.
    private static func seVe(_ m: FiguraMalla, _ n: [SIMD3<Float>]) -> [Bool] {
        let l = CaraLente(fx: 500, fy: 500, cx: 159.5, cy: 159.5, ancho: 320, alto: 320), t = m.indices.map { Int($0) }
        var r = [Bool](repeating: false, count: m.puntos.count)
        for (x, y) in [(Float(0), Float(0)), (0, 0.6), (0, -0.6), (0, 1.3), (0, -1.3), (0.5, 0), (-0.5, 0), (-0.4, 0.8), (-0.4, -0.8)] {
            var c = CaraPose.paso(giro: SIMD3<Float>(x, 0, 0)).despues(de: CaraPose.paso(giro: SIMD3<Float>(0, y, 0)))
            c.t = SIMD3<Float>(0, 0, -0.6)
            let d = CaraProfundidad.de(malla: m.puntos, triangulos: t, lente: l, caraACamara: c)
            for i in r.indices where !r[i] {
                let p = c.lleva(m.puntos[i])
                guard CaraCuenta.punto(c.gira(n[i]), CaraCuenta.unidad(p)) < -0.1, let q = l.pixel(p), q.u > 0, q.v > 0, q.u < 318, q.v < 318 else { continue }
                let hay = d[Int(q.v + 0.5) * l.ancho + Int(q.u + 0.5)]
                r[i] = hay == 0 || q.d <= hay + 0.0025
            }
        }
        return r
    }
    /// En qué parte de la cara cae un punto, medido desde la punta de la nariz.
    static func zona(_ d: SIMD3<Float>) -> CaraZona? {
        guard d.y > -0.085, d.y < 0.105, d.z > -0.14 else { return nil }
        if d.y < -0.048 { return d.z > -0.085 && abs(d.x) < 0.065 ? .mandibula : nil }
        if d.y > 0.062 { return d.z > -0.10 ? .frente : nil }
        if abs(d.x) < 0.048 { return d.z > -0.07 ? .centro : nil }
        return d.x > 0 ? .izquierda : .derecha
    }
}

/// El resultado de sumar las tomas al molde.
struct CaraJunta {
    /// Los puntos del molde ya movidos, y cuánto se vio cada uno (1 = una toma buena entera).
    var puntos: [SIMD3<Float>], visto: [Float]
    /// Las tomas que contaron y dónde cayó cada una.
    var tomas: [CaraToma], lugares: [CaraLugar]
}

enum CaraSuma {
    /// Cuántas tomas cuentan (las mejores) y cuántas se guardan. Con las que se guardan de más, deshacer la última deja
    /// exactamente lo de antes.
    static let usa = 6, guardaMax = 8

    // MARK: Acomodar una toma

    /// Una toma lista para buscar en ella.
    struct Lista {
        let toma: CaraToma, vecinos: CaraVecinos
        init(_ t: CaraToma) {
            toma = t
            vecinos = CaraVecinos(t.forma.puntos, normales: t.forma.indices.isEmpty ? [] : t.forma.normales(), celda: 0.005) { t.confianza[$0] > 0 }
        }
    }
    struct Acomodo { var lugar: CaraLugar, separa: Float, cubre: Double }

    /// Lleva la toma encima de la superficie `puntos` y dice qué tan bien quedó: cuánto se separa (la mediana, en metros) y qué
    /// parte del centro de la cara cubre.
    static func acomoda(_ l: Lista, a puntos: [SIMD3<Float>], normales: [SIMD3<Float>], molde: CaraMolde, desde: CaraLugar, tamano: ClosedRange<Float>, vueltas: Int = 26, radio: Float = 0.030) -> Acomodo? {
        var r = desde, alcance = radio
        for _ in 0..<vueltas {
            var s = CaraAjuste(conEscala: true)
            // Mientras se acerca bastan unos cuantos puntos; al final, todos.
            for i in alcance > 0.012 ? molde.pocos : molde.apoyo {
                guard let x = junto(l, puntos[i], normales[i], r, radio: alcance, giro: 0.5) else { continue }
                let f = CaraCuenta.punto(x.p - puntos[i], x.n)
                s.suma(x.p, normal: x.n, falta: f, peso: Double(x.w * (abs(f) < 0.003 ? 1 : 0.003 / abs(f))))
            }
            guard s.n >= 150, let x = s.resuelve() else { return nil }
            let antes = r.escala
            r.escala = min(tamano.upperBound, max(tamano.lowerBound, antes * (1 + x.crece)))
            var con = r.pose
            con.t *= r.escala / antes
            r.pose = CaraPose.paso(giro: x.giro, mueve: x.mueve).despues(de: con)
            guard r.pose.sana, r.escala.isFinite else { return nil }
            if alcance <= 0.010, CaraCuenta.largo(x.giro) < 1e-4, CaraCuenta.largo(x.mueve) < 2e-5, abs(x.crece) < 1e-4 { break }   // ya no se mueve
            alcance = max(0.010, alcance * 0.85)
        }
        var faltan: [Float] = []
        for i in molde.centro { if let x = junto(l, puntos[i], normales[i], r, radio: 0.012, giro: 0.5) { faltan.append(l.vecinos.normales.isEmpty ? CaraCuenta.largo(x.p - puntos[i]) : abs(CaraCuenta.punto(x.p - puntos[i], x.n))) } }
        guard let m = CaraCuenta.mediana(faltan) else { return nil }
        return Acomodo(lugar: r, separa: m, cubre: Double(faltan.count) / Double(max(1, molde.centro.count)))
    }
    /// El punto de la toma que le toca a uno del molde: dónde queda, hacia dónde mira y cuánto vale.
    private static func junto(_ l: Lista, _ p: SIMD3<Float>, _ n: SIMD3<Float>, _ r: CaraLugar, radio: Float, giro: Float) -> (p: SIMD3<Float>, n: SIMD3<Float>, w: Float)? {
        guard let i = l.vecinos.cerca(r.regresa(p), normal: r.pose.desgira(n), radio: radio / r.escala, giro: giro) else { return nil }
        return (p: r.lleva(l.vecinos.puntos[i]), n: l.vecinos.normales.isEmpty ? n : r.pose.gira(l.vecinos.normales[i]), w: Float(l.toma.confianza[i]) / 255)
    }
    /// Desde dónde se empieza: la punta de la nariz de la toma sobre la del molde, y tres inclinaciones.
    private static func primeras(_ t: CaraToma, _ m: CaraMolde) -> [CaraLugar] {
        let p = t.forma.puntos
        guard let y0 = p.map(\.y).min(), let y1 = p.map(\.y).max() else { return [] }
        let medio = p.filter { abs($0.x) < 0.02 && $0.y > y0 + (y1 - y0) * 0.2 && $0.y < y0 + (y1 - y0) * 0.75 }
        guard let punta = medio.max(by: { $0.z < $1.z }) else { return [] }
        return [Float(0), 0.2, -0.2].map { a in
            var q = CaraPose.paso(giro: SIMD3<Float>(a, 0, 0))
            q.t = m.nariz - q.gira(punta)
            return CaraLugar(pose: q)
        }
    }
    static let tamano: ClosedRange<Float> = 0.86...1.16
    /// Sobre el molde solo: la mejor de las tres.
    static func acomoda(_ l: Lista, molde m: CaraMolde) -> Acomodo? {
        primeras(l.toma, m).compactMap { acomoda(l, a: m.forma.puntos, normales: m.normales, molde: m, desde: $0, tamano: tamano) }.min { nota($0) < nota($1) }
    }
    private static func nota(_ a: Acomodo) -> Double { Double(a.separa) + (1 - a.cubre) * 0.02 }

    // MARK: ¿Se suma?

    /// Contra el molde (una cara cualquiera) y contra lo que ya se sumó (esta cara): cuánto se puede separar el centro, y
    /// cuánto de él tiene que verse. Una forma que se aparta más
    /// que un gesto o el grano de la cámara no calza. No dice de quién es la cara: una cabeza parecida puede calzar, y por eso cada
    /// toma tiene su tope y se puede deshacer.
    static let caraSepara: Float = 0.003, mismaSepara: Float = 0.0013, viejaSepara: Float = 0.0019, cubreMinimo = 0.75
    static func revisa(_ t: CaraToma, molde m: CaraMolde, base: CaraJunta?) -> Result<Acomodo, CaraFuera> {
        guard t.sana else { return .failure(.rota) }
        let l = Lista(t)
        guard let a = acomoda(l, molde: m), a.separa <= caraSepara, a.cubre >= cubreMinimo, a.lugar.escala > tamano.lowerBound, a.lugar.escala < tamano.upperBound else { return .failure(.noEsCara) }
        guard let b = base else { return .success(a) }
        let n = FiguraMalla(puntos: b.puntos, indices: m.forma.indices).normales(), e = escala(b)
        guard let c = acomoda(l, a: b.puntos, normales: n, molde: m, desde: a.lugar, tamano: (e * 0.95)...(e * 1.05), radio: 0.012), c.separa <= mismaSepara, c.cubre >= cubreMinimo else { return .failure(.noCalza) }
        return .success(c)
    }
    private static func escala(_ j: CaraJunta) -> Float { CaraCuenta.mediana(j.lugares.map(\.escala)) ?? 1 }

    /// Un 3D guardado de antes (solo sus puntos, en metros y con y hacia arriba): no dice para dónde mira ni trae solo la cara.
    /// Se prueba en doce direcciones; si de verdad hay una cabeza, entra como una toma más, que pesa poco. Si no, nil.
    static func antigua(_ p: [SIMD3<Float>], molde m: CaraMolde) -> CaraToma? {
        guard p.count >= 1_500, p.allSatisfy({ CaraCuenta.cabe($0, 50) }), let alto = p.map(\.y).max(), let tope = m.forma.puntos.map(\.y).max() else { return nil }
        let cabeza = p.filter { $0.y > alto - 0.30 }, cima = p.filter { $0.y > alto - 0.10 }
        guard cabeza.count >= 1_500, !cima.isEmpty else { return nil }
        let eje = cima.reduce(CaraCuenta.cero, +) / Float(cima.count)
        let suelta = CaraToma(forma: FiguraMalla(puntos: cabeza, indices: []), confianza: [UInt8](repeating: 90, count: cabeza.count), finos: [], calidad: 0.3), l = Lista(suelta)
        let medio = SIMD3<Float>(0, tope, m.nariz.z - 0.105)
        // Un vistazo a las doce, y se afinan las dos mejores.
        let vistazo = (0..<12).compactMap { k -> Acomodo? in
            var q = CaraPose.paso(giro: SIMD3<Float>(0, Float(k) * Float.pi / 6, 0))
            q.t = medio - q.gira(SIMD3<Float>(eje.x, alto, eje.z))
            return acomoda(l, a: m.forma.puntos, normales: m.normales, molde: m, desde: CaraLugar(pose: q), tamano: tamano, vueltas: 8)
        }.sorted { nota($0) < nota($1) }.prefix(2)
        let r = vistazo.compactMap { acomoda(l, a: m.forma.puntos, normales: m.normales, molde: m, desde: $0.lugar, tamano: tamano) }.min { nota($0) < nota($1) }
        guard let a = r, a.separa <= viejaSepara, a.cubre >= 0.9, a.lugar.escala > tamano.lowerBound, a.lugar.escala < tamano.upperBound else { return nil }
        // Se queda ya de frente, en metros, y sin los hombros.
        let giro = a.lugar.pose
        let puestos = cabeza.map { giro.gira($0) + giro.t / a.lugar.escala }.filter { let d = $0 * a.lugar.escala - m.nariz; return d.y > -0.09 && abs(d.x) < 0.12 && d.z > -0.22 }
        let t = CaraToma(forma: FiguraMalla(puntos: puestos, indices: []), confianza: [UInt8](repeating: 90, count: puestos.count), finos: [], calidad: 0.3)
        if case .success = revisa(t, molde: m, base: nil) { return t }
        return nil
    }

    // MARK: Sumar

    /// Lo que pesa el molde frente a una toma buena (1): una toma manda en lo que vio, y varias mandan más.
    static let pesoMolde: Float = 0.08
    /// Cuánto puede mover un punto una sola toma, y cuánto más cada otra que coincide (metros sobre el molde).
    static let tope: Float = 0.016, topeMas: Float = 0.005
    /// Lo que se aparta de las demás en un punto (un gesto, un mechón) pesa menos ahí.
    static let aparte: Float = 0.002

    /// Al pasar del tope, la que se deja de guardar: la peor de las de antes, que ya no contaba. Así deshacer sigue siendo exacto.
    static func sobra(_ t: [CaraToma]) -> Int? {
        guard t.count >= guardaMax else { return nil }
        func peso(_ i: Int) -> (Float, Int, Float) {
            let p = t[i].forma.puntos, x: Float = p.first?.x ?? 0
            return (t[i].calidad, p.count, x)
        }
        return t.indices.min { (a: Int, b: Int) -> Bool in peso(a) < peso(b) }
    }

    /// Las que cuentan, siempre en el mismo orden aunque lleguen en otro.
    static func cuentan(_ t: [CaraToma]) -> [CaraToma] {
        Array(t.filter(\.sana).sorted { ($0.calidad, $0.forma.puntos.count, $0.forma.puntos[0].x) > ($1.calidad, $1.forma.puntos.count, $1.forma.puntos[0].x) }.prefix(usa))
    }

    /// Todas las tomas sobre el molde. Primero se acomodan al molde; luego, a lo que salió entre todas, y se suma otra vez.
    static func junta(_ tomas: [CaraToma], molde m: CaraMolde) -> CaraJunta? {
        let ls = cuentan(tomas).map { Lista($0) }
        var pares: [(l: Lista, r: CaraLugar)] = []
        for l in ls { if let a = acomoda(l, molde: m) { pares.append((l: l, r: a.lugar)) } }
        guard !pares.isEmpty else { return nil }
        var j = mueve(pares, m, desde: nil)
        for _ in 0..<2 {
            let n = FiguraMalla(puntos: j.puntos, indices: m.forma.indices).normales(), e = escala(j)
            pares = pares.map { x in
                let a = acomoda(x.l, a: j.puntos, normales: n, molde: m, desde: CaraLugar(pose: x.r.pose, escala: x.r.escala), tamano: (e * 0.97)...(e * 1.03), vueltas: 10, radio: 0.010)
                return (l: x.l, r: a?.lugar ?? x.r)
            }
            j = mueve(pares, m, desde: j)
        }
        return j
    }

    /// El punto de la toma está delante o detrás del molde, no a un lado: así, donde se acaba lo visto, no se estira hasta ahí.
    private static func deFrente(_ v: SIMD3<Float>, _ n: SIMD3<Float>) -> Bool {
        let a = CaraCuenta.punto(v, n)
        return max(0, CaraCuenta.punto(v, v) - a * a).squareRoot() < 0.003 + abs(a) * 0.35
    }

    /// Mueve el molde hacia las tomas: primero lo grande (las proporciones) y luego lo fino. Lo que se mueve se reparte suave a
    /// los alrededores y se apaga; donde ninguna toma vio nada, el molde se queda como está.
    private static func mueve(_ pares: [(l: Lista, r: CaraLugar)], _ m: CaraMolde, desde: CaraJunta?) -> CaraJunta {
        let base = m.forma.puntos, k = base.count
        var p = desde?.puntos ?? base, visto = [Float](repeating: 0, count: k)
        let tapa = tope + topeMas * Float(min(2, pares.count - 1))
        // Lo grueso no necesita mirar todos los puntos; lo fino, sí. Al repetir ya solo queda lo fino.
        let pasos: [(celda: Float, radio: Float, vueltas: Int, cada: Int)] = [(0.006, 0.026, 4, 3), (0.004, 0.012, 3, 2), (0.003, 0.007, 4, 1)]
        for (celda, radio, vueltas, cada) in desde == nil ? pasos : [(celda: 0.004, radio: 0.008, vueltas: 1, cada: 2), (celda: 0.003, radio: 0.005, vueltas: 2, cada: 1)] {
            // Cuántos puntos del molde hay alrededor de cada uno, solo donde alguna toma vio algo.
            var cuantos: CaraCampo?
            for _ in 0..<vueltas {
                let n = FiguraMalla(puntos: p, indices: m.forma.indices).normales()
                var saben: [(i: Int, v: SIMD4<Float>)] = []
                for i in stride(from: 0, to: k, by: cada) {
                    guard m.afuera[i] else { continue }
                    var ts: [(t: Float, w: Float)] = []
                    for x in pares {
                        guard let q = junto(x.l, p[i], n[i], x.r, radio: radio, giro: 0.75), deFrente(q.p - p[i], n[i]) else { continue }
                        let c = CaraCuenta.punto(q.n, n[i])   // las dos superficies miran para el mismo lado: se cruza por la normal
                        ts.append((t: CaraCuenta.punto(q.p - p[i], q.n) / c, w: q.w * c * c * (0.4 + 0.6 * x.l.toma.calidad)))
                    }
                    var w: Float = 0, t: Float = 0
                    if !ts.isEmpty {
                        t = ts.count > 2 ? CaraCuenta.mediana(ts.map(\.t)) ?? 0 : ts.reduce(0) { $0 + $1.t * $1.w } / max(1e-6, ts.reduce(0) { $0 + $1.w })
                        for _ in 0..<2 {
                            var s: Float = 0
                            w = 0
                            for x in ts { let suyo = x.w * min(1, aparte / max(1e-6, abs(x.t - t))); s += x.t * suyo; w += suyo }
                            if w > 1e-6 { t = s / w }
                        }
                    }
                    visto[i] = w
                    guard w > 0.01 else { continue }
                    // A dónde debería ir desde el molde, con su tope, y lo que le falta para llegar.
                    var hasta = (p[i] - base[i] + n[i] * t) * (w / (w + pesoMolde))
                    let largo = CaraCuenta.largo(hasta), max = tope + topeMas * Float(min(2, ts.count - 1))
                    if largo > max { hasta *= max / largo }
                    let falta = hasta - (p[i] - base[i]), f = min(1, w)
                    saben.append((i: i, v: SIMD4<Float>(falta.x * f, falta.y * f, falta.z * f, f)))
                }
                var campo = CaraCampo(saben.map { base[$0.i] }, celda: celda)
                for x in saben { campo.pon(base[x.i], x.v) }
                campo.reparte()
                let hay = cuantos ?? {
                    var c = CaraCampo(saben.map { base[$0.i] }, celda: celda)
                    for i in stride(from: 0, to: k, by: cada) { c.pon(base[i], SIMD4<Float>(0, 0, 0, 1)) }
                    c.reparte()
                    return c
                }()
                cuantos = hay
                for i in 0..<k {
                    let c = campo.lee(base[i]), todos = hay.lee(base[i]).w
                    guard c.w > 1e-6 else { continue }
                    let v = p[i] + SIMD3<Float>(c.x, c.y, c.z) / (c.w + 0.06 * todos) - base[i], largo = CaraCuenta.largo(v)
                    p[i] = base[i] + (largo > tapa ? v * (tapa / largo) : v)
                }
            }
        }
        return CaraJunta(puntos: p, visto: visto, tomas: pares.map(\.l.toma), lugares: pares.map(\.r))
    }

    // MARK: Qué falta

    /// Qué tan bien se ha visto cada zona, de 0 a 1.
    static func zonas(_ j: CaraJunta, molde m: CaraMolde) -> [CaraZona: Double] {
        var s: [CaraZona: (v: Double, n: Double)] = [:]
        for i in j.visto.indices { if let z = m.zona[i] { let x = s[z] ?? (v: 0, n: 0); s[z] = (v: x.v + Double(min(1, j.visto[i] / 0.5)), n: x.n + 1) } }
        return s.mapValues { $0.v / max(1, $0.n) }
    }
    static let zonaBien = 0.6
    /// La que más falta mejorar, o nil si todas se vieron bien.
    static func falta(_ z: [CaraZona: Double]) -> CaraZona? {
        func van(_ c: CaraZona) -> Double { z[c] ?? 0 }
        let pocas = CaraZona.allCases.filter { van($0) < zonaBien }
        return pocas.min { van($0) < van($1) }
    }

    // MARK: Como se ve

    static let barro = SIMD3<Float>(0.80, 0.75, 0.71)
    /// La cara para enseñar: el molde movido, en su tamaño real, más fino donde hay color y con el color de las tomas. En cada
    /// punto manda la toma más nítida, para que los ojos y la boca no salgan movidos; las otras llenan lo que ella no vio.
    static func viste(_ j: CaraJunta, molde m: CaraMolde) -> CaraMalla {
        var forma = FiguraMalla(puntos: j.puntos, indices: m.forma.indices)
        let listas = zip(j.tomas, j.lugares).filter { !$0.0.finos.isEmpty }
        guard !listas.isEmpty else { return CaraMalla(forma: real(forma, j), colores: [SIMD4<UInt8>](repeating: CaraMallaReglas.ocho(barro, 1), count: forma.puntos.count)) }
        let ve = j.visto.map { $0 > 0.15 }
        for v in 0..<2 {
            let p = forma.puntos, largo: Float = v == 0 ? 0.0016 : 0.0009
            forma = CaraMallaReglas.parte(forma) { a, b in
                let i = Int(a), k = Int(b)
                guard (i >= ve.count || ve[i]) && (k >= ve.count || ve[k]) else { return false }
                return CaraCuenta.largo(p[i] - p[k]) > largo
            }
        }
        let n = forma.normales(), k = forma.puntos.count, brillo = SIMD3<Float>(0.299, 0.587, 0.114)
        var suma = [SIMD3<Float>](repeating: CaraCuenta.cero, count: k), peso = [Float](repeating: 0, count: k)
        // La luz de cada toma se iguala a la de todas.
        let luces = listas.map { x -> Float in
            let c = x.0.finos.filter { $0.w > 128 }
            return c.isEmpty ? 0.5 : c.reduce(Float(0)) { $0 + CaraCuenta.punto(SIMD3<Float>(Float($1.x), Float($1.y), Float($1.z)), brillo) / 255 } / Float(c.count)
        }
        let luz = luces.reduce(0, +) / Float(luces.count)
        for (i, x) in listas.enumerated() {
            let fina = CaraToma.fina(x.0.forma), colores = x.0.finos, r = x.1
            guard fina.puntos.count == colores.count else { continue }
            let v = CaraVecinos(fina.puntos, normales: fina.normales(), celda: 0.0015) { colores[$0].w > 0 }
            let iguala = min(1.4, max(0.7, luz / max(0.05, luces[i]))), manda: Float = i == 0 ? 12 : 1
            for q in 0..<k {
                guard let e = v.cerca(r.regresa(forma.puntos[q]), normal: r.pose.desgira(n[q]), radio: 0.005, giro: 0.3) else { continue }
                let c = colores[e], w = Float(c.w) / 255 * manda
                suma[q] += SIMD3<Float>(Float(c.x), Float(c.y), Float(c.z)) * (iguala * w / 255)
                peso[q] += w
            }
        }
        // Donde no hay foto sigue el color de al lado: el de la piel hacia el cuello, el del pelo hacia atrás.
        var llena = [SIMD3<Float>](repeating: barro, count: k)
        for celda in [Float(0.030), 0.012, 0.005] {
            var c = CaraCampo(forma.puntos, celda: celda)
            for q in stride(from: 0, to: k, by: 2) where peso[q] > 0 { let w = min(1, peso[q]), x = suma[q] / peso[q] * w; c.pon(forma.puntos[q], SIMD4<Float>(x.x, x.y, x.z, w)) }
            c.reparte()
            for q in 0..<k { let x = c.lee(forma.puntos[q]); if x.w > 1e-4 { let f = min(1, x.w / 0.05); llena[q] += (SIMD3<Float>(x.x, x.y, x.z) / x.w - llena[q]) * f } }
        }
        let colores = (0..<k).map { q -> SIMD4<UInt8> in
            guard peso[q] > 0 else { return CaraMallaReglas.ocho(llena[q], 1) }
            let f = min(1, peso[q] / 0.12)
            return CaraMallaReglas.ocho(llena[q] + (suma[q] / peso[q] - llena[q]) * f, 1)
        }
        return CaraMalla(forma: real(forma, j), colores: colores)
    }
    /// Del tamaño del molde al de la persona.
    private static func real(_ m: FiguraMalla, _ j: CaraJunta) -> FiguraMalla { let e = escala(j); return FiguraMalla(puntos: m.puntos.map { $0 / e }, indices: m.indices) }

    // MARK: El archivo

    /// Nuestro, y no un USDZ: solo Alma lo abre. Marca, versión, cuántos puntos, índices, confianzas y colores, y la calidad.
    static let archivo = "modelo.cara"
    /// Cada toma guardada, numerada: la última es la que se deshace.
    static func archivoToma(_ n: Int) -> String { "toma-" + String(repeating: "0", count: max(0, 4 - String(n).count)) + String(n) + ".cara" }
    static func numero(_ nombre: String) -> Int? { nombre.hasPrefix("toma-") && nombre.hasSuffix(".cara") ? Int(nombre.dropFirst(5).dropLast(5)) : nil }
    private static let marca: [UInt8] = Array("ALMACARA".utf8), version: UInt32 = 1, cabecera = 32

    static func guarda(_ m: CaraMalla) -> Data { escribe(m.forma, [], m.colores, 1) }
    static func guarda(_ t: CaraToma) -> Data { escribe(t.forma, t.confianza, t.finos, t.calidad) }
    static func leeCara(_ d: Data) -> CaraMalla? {
        guard let t = lee(d), t.confianza.isEmpty, t.finos.count == t.forma.puntos.count, !t.forma.indices.isEmpty else { return nil }
        return CaraMalla(forma: t.forma, colores: t.finos)
    }
    /// Las tomas guardadas, todas o ninguna: si falta leer una (nil = no se pudo abrir), no se suma ni se deshace nada, para no
    /// quitar una buena por error.
    static func leeTomas(_ a: [(n: Int, datos: Data?)]) throws -> [(n: Int, toma: CaraToma)] {
        try a.map { x in
            guard let d = x.datos, let t = leeToma(d) else { throw FiguraFallo.noSeLeyo }
            return (n: x.n, toma: t)
        }
    }
    static func leeToma(_ d: Data) -> CaraToma? { lee(d).flatMap { $0.sana ? $0 : nil } }

    private static func escribe(_ f: FiguraMalla, _ confianza: [UInt8], _ colores: [SIMD4<UInt8>], _ calidad: Float) -> Data {
        var d = Data(marca)
        d.reserveCapacity(cabecera + f.puntos.count * 12 + f.indices.count * 4 + confianza.count + colores.count * 4)
        func pon(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        for v in [version, UInt32(f.puntos.count), UInt32(f.indices.count), UInt32(confianza.count), UInt32(colores.count), calidad.bitPattern] { pon(v) }
        for p in f.puntos { pon(p.x.bitPattern); pon(p.y.bitPattern); pon(p.z.bitPattern) }
        for i in f.indices { pon(i) }
        for c in colores {
            let x = UInt32(c.x), y = UInt32(c.y) << 8, z = UInt32(c.z) << 16, w = UInt32(c.w) << 24
            let xy: UInt32 = x | y, zw: UInt32 = z | w
            pon(xy | zw)
        }
        d.append(contentsOf: confianza)
        return d
    }
    /// nil = cortado, de otra versión o con índices que apuntan a la nada: no se dibuja a medias.
    private static func lee(_ d: Data) -> CaraToma? {
        d.withUnsafeBytes { (b: UnsafeRawBufferPointer) -> CaraToma? in
            guard b.count >= cabecera, Array(b[0..<8]) == marca else { return nil }
            func n(_ i: Int) -> UInt32 { UInt32(littleEndian: b.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
            let puntos = Int(n(12)), indices = Int(n(16)), confianza = Int(n(20)), colores = Int(n(24)), tope = 20_000_000
            guard n(8) == version, puntos >= 3, puntos <= tope, indices <= tope, confianza <= tope, colores <= tope, indices % 3 == 0,
                  b.count == cabecera + puntos * 12 + indices * 4 + colores * 4 + confianza else { return nil }
            var t = CaraToma(), o = cabecera
            t.calidad = Float(bitPattern: n(28))
            t.forma.puntos.reserveCapacity(puntos); t.forma.indices.reserveCapacity(indices); t.finos.reserveCapacity(colores)
            for _ in 0..<puntos {
                let p = SIMD3<Float>(Float(bitPattern: n(o)), Float(bitPattern: n(o + 4)), Float(bitPattern: n(o + 8)))
                guard CaraCuenta.cabe(p) else { return nil }
                t.forma.puntos.append(p); o += 12
            }
            for _ in 0..<indices { let v = n(o); guard v < UInt32(puntos) else { return nil }; t.forma.indices.append(v); o += 4 }
            for _ in 0..<colores { 
                let v: UInt32 = n(o), x = UInt8(truncatingIfNeeded: v), y = UInt8(truncatingIfNeeded: v >> 8), z = UInt8(truncatingIfNeeded: v >> 16), w = UInt8(truncatingIfNeeded: v >> 24)
                t.finos.append(SIMD4<UInt8>(x, y, z, w))
                o += 4
            }
            t.confianza = Array(b[o..<b.count])
            return t
        }
    }
}
