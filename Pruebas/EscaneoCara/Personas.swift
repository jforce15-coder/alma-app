import Foundation

// Personas inventadas para las dos pruebas de la cara (EscaneoCara y EscaneoCaraSuma).
var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }
func termina(_ q: String) -> Never { print(fallas == 0 ? q + ": todo bien" : q + ": \(fallas) fallas"); exit(fallas == 0 ? 0 : 1) }
typealias R = EscaneoCaraReglas
typealias V3 = SIMD3<Float>

// Todo lo de aquí es inventado: la única cabeza es la del avatar estándar de la app (CC0), deformada con números al azar.
struct Azar {
    var s: UInt64
    mutating func u() -> Float { s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Float(s >> 40) / Float(1 << 24) }
    mutating func n() -> Float { let a = Double(max(1e-7, u())), b = Double(u()); return Float((-2 * log(a)).squareRoot() * cos(2 * Double.pi * b)) }
    mutating func v(_ x: Float, _ y: Float, _ z: Float) -> V3 { let a = u() - 0.5, b = u() - 0.5, c = u() - 0.5; return V3(a * x, b * y, c * z) }
}
func bulto(_ p: V3, _ c: V3, _ r: Float) -> Float { let d = p - c; return Float(exp(Double(-CaraCuenta.punto(d, d) / (2 * r * r)))) }
func cuerpo(_ e: FiguraEstandar) -> FiguraMalla? {
    FileManager.default.contents(atPath: "Alma/Recursos/Salud/\(e.recurso).malla").flatMap { d in try? d.withUnsafeBytes { try FiguraReglas.malla($0) } }
}
let cuerpos: [FiguraMalla] = FiguraEstandar.allCases.compactMap { cuerpo($0) }
let moldes: [CaraMolde] = {
    let m = cuerpos.compactMap { CaraMolde(cuerpo: $0) }
    guard m.count == 2 else { print("✗ los moldes salen de los avatares de la app"); exit(1) }
    return m
}()
let molde = moldes[0], otroMolde = moldes[1]
let yo = persona(molde, 11, 0.007, escala: 0.95), tomas = (0..<5).map { toma(yo, UInt64(100 + $0)) }

/// Una persona inventada: el molde con proporciones distintas.
func persona(_ m: CaraMolde, _ semilla: UInt64, _ fuerza: Float, escala: Float) -> FiguraMalla {
    var a = Azar(s: semilla), p = m.forma.puntos
    let bs = (0..<14).map { _ in (c: a.v(0.15, 0.17, 0.07) + V3(0, 0, 0.035), h: (a.u() - 0.5) * 2 * fuerza, r: 0.018 + a.u() * 0.025) }
    for i in p.indices { var h: Float = 0; for b in bs { h += b.h * bulto(m.forma.puntos[i], b.c, b.r) }; p[i] = (p[i] + m.normales[i] * h) * escala }
    return FiguraMalla(puntos: p, indices: m.forma.indices)
}
/// Una toma directa de esa persona: otro lugar, otro giro, con grano y con el gesto un poco distinto.
func toma(_ q: FiguraMalla, _ semilla: UInt64, grano: Float = 0.001, solo: (V3) -> Bool = { _ in true }) -> CaraToma {
    var a = Azar(s: semilla)
    let lugar = CaraPose.paso(giro: a.v(0.2, 0.1, 0.1), mueve: a.v(0.01, 0.02, 0.02)), n = q.normales()
    var v = FiguraMalla(puntos: q.puntos, indices: [])
    for t in stride(from: 0, to: q.indices.count, by: 3) {
        let i = Int(q.indices[t]), p = q.puntos[i]
        if p.y > -0.115, p.y < 0.10, p.z > -0.06, n[i].z > 0.1 || abs(n[i].x) > 0.3, solo(p) { v.indices += q.indices[t..<(t + 3)] }
    }
    v = CaraMallaReglas.principal(v).malla
    let m = v.normales(), gestos = (0..<8).map { _ in (c: a.v(0.15, 0.17, 0.07) + V3(0, 0, 0.035), h: a.n() * grano) }
    var p = v.puntos
    for i in p.indices { var h = a.n() * grano; for g in gestos { h += g.h * bulto(v.puntos[i], g.c, 0.02) }; p[i] = lugar.lleva(p[i] + m[i] * h) }
    let q = FiguraMalla(puntos: p, indices: v.indices)
    return CaraToma(forma: q, confianza: CaraMallaReglas.confianza(q, [Float](repeating: 0.9, count: p.count)), finos: [], calidad: 0.8)
}
/// Cuánto se aparta el resultado de la persona de verdad (promedio, en mm), en las zonas que se pidan.
func error(_ j: CaraJunta, _ q: FiguraMalla, _ zonas: Set<CaraZona>) -> Float {
    let l = CaraSuma.Lista(CaraToma(forma: q, confianza: [UInt8](repeating: 255, count: q.puntos.count), finos: [], calidad: 1))
    let n = FiguraMalla(puntos: j.puntos, indices: molde.forma.indices).normales(), e = j.lugares.map(\.escala).sorted()[j.lugares.count / 2]
    guard let a = CaraSuma.acomoda(l, a: j.puntos, normales: n, molde: molde, desde: CaraLugar(pose: CaraPose(), escala: e), tamano: 0.8...1.25, radio: 0.02) else { return 99 }
    var s: Float = 0, k: Float = 0
    for i in molde.apoyo { if let z = molde.zona[i], zonas.contains(z), let v = l.vecinos.cerca(a.lugar.regresa(j.puntos[i]), normal: a.lugar.pose.desgira(n[i]), radio: 0.03, giro: 0.3) {
        s += abs(CaraCuenta.punto(a.lugar.lleva(q.puntos[v]) - j.puntos[i], a.lugar.pose.gira(l.vecinos.normales[v]))); k += 1 } }
    return s / max(1, k) * 1000
}
func sirve(_ r: Result<CaraSuma.Acomodo, CaraFuera>) -> CaraFuera? { if case .failure(let e) = r { return e }; return nil }
func separados(_ a: CaraJunta, _ b: CaraJunta) -> Float { zip(a.puntos, b.puntos).map { CaraCuenta.largo($0 - $1) }.max() ?? 9 }

