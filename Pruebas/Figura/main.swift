// Tu figura en Health (Alma/Health/FiguraReglas.swift): qué abre la portada, qué archivo se acepta, la lectura de un OBJ y si es
// un cuerpo entero y de pie. Las figuras de aquí son inventadas (elipses) o los avatares estándar de la app: nunca una persona.
// Las corre el robot en cada PR (testflight.yml, «Probar tu figura»), desde la raíz del repo.
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }
let F = FiguraReglas.self
func lee(_ s: String) -> Result<FiguraMalla, FiguraFallo> {
    do { return .success(try Array(s.utf8).withUnsafeBytes { try F.malla($0) }) } catch { return .failure(error as? FiguraFallo ?? .noSeGuardo) }
}
func falla(_ s: String) -> FiguraFallo? { if case .failure(let f) = lee(s) { return f }; return nil }

// Qué abre la portada
vale(F.candidatas(hayFigura: true, hayEscaneo: true, hayEstandar: true) == [.figura, .escaneo, .estandar], "primero la figura que trajo o mejoró; después su escaneo; al final, el avatar estándar")
vale(F.candidatas(hayFigura: false, hayEscaneo: true, hayEstandar: true) == [.escaneo, .estandar] && F.candidatas(hayFigura: false, hayEscaneo: false, hayEstandar: true) == [.estandar], "sin nada suyo se ve el estándar que eligió")
var vacias = 0, preguntas = 0
for bits in 0..<16 {
    let c = F.candidatas(hayFigura: bits & 1 != 0, hayEscaneo: bits & 2 != 0, hayEstandar: bits & 4 != 0), roto = bits & 8 != 0
    let elige = F.elige(candidatas: c, ningunaAbre: roto)
    if c.isEmpty && !elige { vacias += 1 }
    if elige && (bits & 4 != 0 || (!c.isEmpty && !roto)) { preguntas += 1 }
}
vale(vacias == 0, "la portada nunca queda vacía: sin nada que abrir, enseña los dos avatares")
vale(preguntas == 0, "solo pregunta si no eligió y no hay otra cosa que ver: con su figura o su escaneo no pregunta nada")
vale(F.elige(candidatas: [.figura], ningunaAbre: true), "si su figura no abre y nunca eligió, también puede elegir")

// El avatar estándar
vale(FiguraEstandar.allCases.map(\.nombre) == ["Hombre", "Mujer"] && FiguraEstandar.allCases.allSatisfy { FiguraEstandar.lee($0.guardado) == $0 }, "hombre o mujer: lo que se elige es lo que se lee después")
vale(FiguraEstandar.lee(nil) == nil && FiguraEstandar.lee(Data()) == nil && FiguraEstandar.lee(Data([0xFF, 0x00])) == nil && FiguraEstandar.lee(Data("otro".utf8)) == nil, "sin elegir o con el archivo roto no adivina: vuelve a preguntar")
vale(F.aviso(hayFigura: true, seVe: .estandar) != nil && F.aviso(hayFigura: true, seVe: nil) != nil && F.aviso(hayFigura: true, seVe: .figura) == nil && F.aviso(hayFigura: false, seVe: .estandar) == nil, "solo se avisa si su figura no abrió")
vale(F.recuperar(hayFigura: false, hayAnterior: false) == nil && F.recuperar(hayFigura: true, hayAnterior: false) != nil && F.recuperar(hayFigura: false, hayAnterior: true) == "Recuperar mi figura", "se puede volver atrás, y volver de vuelta")
vale(Set([F.carpeta, F.carpetaNueva, F.carpetaAnterior, F.carpetaCambio, F.elegido, "cara", "cuerpo", "cara-nuevo", "cuerpo-nuevo"]).count == 9, "la figura no comparte carpeta con los escaneos")
vale(Set(FiguraFallo.allCases.map(\.texto)).count == FiguraFallo.allCases.count && FiguraFallo.allCases.allSatisfy { $0.texto.count > 30 }, "cada fallo dice qué pasó y qué hacer")

// Qué archivo se acepta
let esZip: [UInt8] = [0x50, 0x4B, 3, 4, 0, 0]
vale(F.tipo(nombre: "yo.USDZ", cabeza: esZip) == .usdz && F.tipo(nombre: "yo.obj", cabeza: Array("v 0 0 0".utf8)) == .obj, "USDZ y OBJ, sin importar mayúsculas")
vale(F.tipo(nombre: "yo.obj", cabeza: esZip) == nil && F.tipo(nombre: "yo.usdz", cabeza: Array("hola".utf8)) == nil && F.tipo(nombre: "yo.zip", cabeza: esZip) == nil && F.tipo(nombre: "yo", cabeza: esZip) == nil && F.tipo(nombre: "yo.obj", cabeza: []) == nil && F.tipo(nombre: "yo.obj", cabeza: [118, 0, 1]) == nil, "si el nombre y el contenido no dicen lo mismo, no entra")

/// Un zip sin comprimir, como un USDZ. Cada archivo: nombre, bytes, método, llave.
func arma(_ a: [(String, Int, Int, Int)], nombreLocal: String? = nil) -> [UInt8] {
    func b(_ v: Int, _ k: Int) -> [UInt8] { (0..<k).map { UInt8(v >> (8 * $0) & 255) } }
    var s: [UInt8] = [], i: [UInt8] = []
    for (n, k, m, l) in a {
        let lugar = s.count, nl = nombreLocal ?? n
        s += b(0x04034B50, 4) + b(20, 2) + b(l, 2) + b(m, 2) + b(0, 8) + b(k, 4) + b(k, 4) + b(nl.utf8.count, 2) + b(0, 2) + Array(nl.utf8) + [UInt8](repeating: 7, count: k)
        i += b(0x02014B50, 4) + b(20, 2) + b(20, 2) + b(l, 2) + b(m, 2) + b(0, 8) + b(k, 4) + b(k, 4) + b(n.utf8.count, 2) + b(0, 12) + b(lugar, 4) + Array(n.utf8)
    }
    return s + i + b(0x06054B50, 4) + b(0, 4) + b(a.count, 2) + b(a.count, 2) + b(i.count, 4) + b(s.count, 4) + b(0, 2)
}
func sano(_ z: [UInt8]) -> Bool { F.usdzSano(tamano: z.count) { d, k in d >= 0 && k >= 0 && d + k <= z.count ? Array(z[d..<(d + k)]) : nil } }
let bueno = arma([("yo.usdc", 900, 0, 0), ("textures/piel.png", 300, 0, 0)])
vale(sano(bueno), "un USDZ normal pasa: la escena primero y su textura")
vale(!sano(Array(bueno.prefix(bueno.count - 40))) && !sano(Array(bueno.prefix(600))) && !sano([]) && !sano(esZip), "uno cortado a la mitad no pasa")
vale(!sano(arma([("yo.usdc", 900, 8, 0)])) && !sano(arma([("yo.usdc", 900, 0, 1)])), "comprimido o con llave, no")
vale(!sano(arma([("foto.png", 9, 0, 0), ("yo.usdc", 900, 0, 0)])) && !sano(arma([("yo.usdc", 9, 0, 0), ("corre.js", 9, 0, 0)])), "sin la escena primero, o con algo que no es 3D, no")
vale(!sano(arma([("yo.usdc", 9, 0, 0), ("../../fuera.png", 9, 0, 0)])) && !sano(arma([("/yo.usdc", 9, 0, 0)])) && !sano(arma([("a\\b.usdc", 9, 0, 0)])), "con rutas hacia afuera, no")
vale(!sano(arma([("yo.usdc", 9, 0, 0)], nombreLocal: "otro.js")), "si el índice dice una cosa y el archivo otra, no")
var sinCaerse = true
for i in stride(from: 0, to: bueno.count, by: 1) where i < 60 || i > 1_250 { var z = bueno; z[i] ^= 0xFF; _ = sano(z) }
for i in stride(from: 0, to: bueno.count, by: 7) { if sano(Array(bueno.prefix(i))) { sinCaerse = false } }
vale(sinCaerse, "con cualquier byte cambiado o cortado en cualquier parte, contesta y no se cae")

// Leer un OBJ
/// Un cuerpo de elipses: por cada alto (0 a 1), medio ancho y medio fondo. Con 24 puntos por vuelta.
func cuerpo(_ perfil: [(Float, Float, Float)], alto: Float, filas: Int = 80, z: Bool = false) -> [SIMD3<Float>] {
    var p: [SIMD3<Float>] = []
    for f in 0...filas {
        let y = Float(f) / Float(filas), i = max(1, perfil.firstIndex { $0.0 >= y } ?? perfil.count - 1), a = perfil[i - 1], b = perfil[i]
        let t = (y - a.0) / max(b.0 - a.0, 1e-6), rx = a.1 + (b.1 - a.1) * t, rz = a.2 + (b.2 - a.2) * t
        for g in 0..<24 {
            let w: Float = Float(g) / 12 * Float.pi
            let x: Float = rx * cos(w), h = rz * sin(w)
            p.append(z ? SIMD3(x, -h, y) * alto : SIMD3(x, y, h) * alto)
        }
    }
    return p
}
func lejos(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { let d: SIMD3<Float> = a - b; return (d * d).sum().squareRoot() }
func obj(_ p: [SIMD3<Float>], extra: String = "") -> String {
    var s = "# prueba\nmtllib ../../otro.mtl\no yo\n"
    for q in p { s += "v \(q.x) \(q.y) \(q.z)\n" }
    s += "vt 0 0\nvn 0 1 0\nusemtl piel\n"
    for i in 0..<(p.count - 25) { s += "f \(i + 1)/1/1 \(i + 2)//1 \(i + 26)/1 \(i + 25)\n" }
    return s + extra
}
let persona: [(Float, Float, Float)] = [(0, 0.10, 0.07), (0.05, 0.09, 0.04), (0.47, 0.11, 0.06), (0.6, 0.15, 0.06), (0.8, 0.14, 0.07), (0.83, 0.10, 0.05), (0.86, 0.035, 0.035), (0.9, 0.045, 0.055), (0.96, 0.045, 0.057), (1, 0.01, 0.01)]
let entera = cuerpo(persona, alto: 1.7)
if case .success(let m) = lee(obj(entera)) {
    vale(m.puntos.count == entera.count && m.indices.count == (entera.count - 25) * 6, "lee los puntos y parte en triángulos las caras de cuatro lados")
    vale(zip(m.puntos, entera).allSatisfy { (a, b) -> Bool in lejos(a, b) < 1e-5 }, "los números salen iguales, también con exponente")
    let n = m.normales()
    vale(n.count == m.puntos.count && n.allSatisfy { (v) -> Bool in abs(lejos(v, .zero) - 1) < 1e-3 }, "cada punto sabe hacia dónde mira")
} else { vale(false, "un OBJ normal abre") }
vale(falla(obj(entera, extra: "f -1 -2 -3\r\n")) == nil && falla(obj(entera).replacingOccurrences(of: "\n", with: "\r\n")) == nil, "acepta contar desde el final y los saltos de línea de Windows")
vale(falla(obj(entera, extra: "f 1 2 999999\n")) == .roto && falla(obj(entera, extra: "f 0 1 2\n")) == .roto && falla(obj(entera, extra: "f 1 2\n")) == .roto && falla(obj(entera, extra: "f -999999 1 2\n")) == .roto && falla(obj(entera, extra: "f 1 2 99999999999999999999999\n")) == .roto, "una cara que apunta a la nada es un archivo roto, no una caída")
vale(falla("v 1 2 nan\n") == .roto && falla("v 1 2\n") == .roto && falla("v 1 2 1e999\n") == .roto && falla("v 1 2 3") == .roto && falla("") == .roto && falla("hola\nf\n") == .roto && falla("v ") == .roto && falla("f ") == .roto, "números rotos, cortado o vacío: se dice")
vale(F.triangulosMaximos >= 500_000 && F.tope(.usdz) >= 60_000_000 && F.tope(.usdz) <= 80_000_000 && F.tope(.obj) <= 100_000_000, "hay tope de peso y de triángulos: cabe un escaneo de teléfono, no un archivo inflado")
do {   // una sola cara con miles de puntos se corta leyéndola, no después de guardarla entera
    let gorda = "f" + String(repeating: " 1 2 3", count: 1_000) + "\n", justa = "f" + String(repeating: " 1", count: 1_000) + "\n"
    vale(falla(obj(entera, extra: gorda)) == .muyPesado && falla(obj(entera, extra: justa)) == nil, "una cara de más de 1.000 puntos no entra")
    // El fallo sale antes de llegar al final de la cara: lo roto que viene después ni se lee.
    vale(falla(obj(entera, extra: "f" + String(repeating: " 1 2 3", count: 1_000) + " x\n")) == .muyPesado, "la cara se corta dentro de la lectura")
}
let texto = Array(obj(cuerpo(persona, alto: 1.7, filas: 14)).utf8)
for i in stride(from: 0, to: texto.count, by: 3) { var t = texto; t[i] = UInt8((i * 37) % 256); _ = try? t.withUnsafeBytes { try F.malla($0) } }
vale(true, "con cualquier letra cambiada, contesta y no se cae")

// ¿Cuerpo entero y de pie?
vale(F.cuerpoEntero(entera, enMetros: true) && F.cuerpoEntero(entera.map { $0 * 100 }, enMetros: false), "una persona de pie, en metros o en centímetros")
vale(!F.cuerpoEntero(entera.map { $0 * 100 }, enMetros: true) && !F.cuerpoEntero(entera.map { $0 * 0.4 }, enMetros: true), "un escaneo de este aparato además tiene la altura de una persona")
func recorta(_ y: Float) -> [SIMD3<Float>] { cuerpo(persona, alto: 1.7, filas: 200).filter { $0.y >= y * 1.7 } }
vale(!F.cuerpoEntero(recorta(0.8), enMetros: false), "solo la cara no es un cuerpo")
vale(!F.cuerpoEntero(recorta(0.55), enMetros: false) && !F.cuerpoEntero(recorta(0.55), enMetros: true), "de la cintura para arriba no es un cuerpo")
vale(!F.cuerpoEntero(entera.filter { $0.y < 0.6 || $0.y > 0.95 }, enMetros: false), "con un hueco en medio no es un cuerpo entero")
var piso: [SIMD3<Float>] = []
for i in 0..<400 { let x = Float(i % 20) * 0.1 - 1, z = Float(i / 20) * 0.1 - 1; piso.append(SIMD3<Float>(x, 0, z)) }
vale(!F.cuerpoEntero(entera + piso, enMetros: true), "con el piso alrededor, tampoco")
var brazos: [SIMD3<Float>] = []
for i in 0..<200 { let x = Float(i) / 200 * 1.7 - 0.85; brazos.append(SIMD3<Float>(x, 1.38, 0)) }
vale(F.cuerpoEntero(entera + brazos, enMetros: true), "con los brazos abiertos sí")
var pelo = persona; for i in 5...8 { pelo[i].1 = 0.09; pelo[i].2 = 0.09 }
vale(F.cuerpoEntero(cuerpo(pelo, alto: 1.7), enMetros: true), "con mucho pelo suelto sí")
vale(!F.cuerpoEntero([], enMetros: false) && !F.cuerpoEntero([SIMD3<Float>](repeating: SIMD3(1, 1, 1), count: 500), enMetros: false) && !F.cuerpoEntero(entera + [SIMD3(.nan, .infinity, 0)], enMetros: false), "vacío, un solo punto o números rotos: no")
// Un punto con un solo eje roto (y = NaN) se colaba en las cuentas de altura y cerraba la app.
vale([SIMD3<Float>(0, .nan, 0), SIMD3(.nan, 0, 0), SIMD3(0, 0, .nan), SIMD3(0, .infinity, 0), SIMD3(0, -.infinity, 0)].allSatisfy { r in
    !F.cuerpoEntero(entera + [r], enMetros: false) && !F.cuerpoEntero([r] + entera, enMetros: true) }, "un punto con un eje roto: no es un cuerpo, y no se cierra")
vale(F.postura(ancho: 0.5, alto: 1.7, fondo: 0.3) == .dePie && F.postura(ancho: 0.5, alto: 0.3, fondo: 1.7) == .zArriba && F.postura(ancho: 1.7, alto: 0.3, fondo: 0.5) == .acostada && F.postura(ancho: 1.75, alto: 1.7, fondo: 0.3) == .dePie && F.postura(ancho: .nan, alto: 1, fondo: 1) == .acostada, "si viene con Z hacia arriba se para; acostada se dice")

// Los dos avatares estándar de la app
var altos: [Float] = [], peso = 0
for e in FiguraEstandar.allCases {
    guard let d = FileManager.default.contents(atPath: "Alma/Recursos/Salud/\(e.recurso).malla"), let m = try? d.withUnsafeBytes({ try F.malla($0) }) else { vale(false, "\(e.nombre): está en la app y abre"); continue }
    let ys = m.puntos.map(\.y), alto = (ys.max() ?? 0) - (ys.min() ?? 0)
    altos.append(alto); peso += d.count
    vale(F.cuerpoEntero(m.puntos, enMetros: true) && alto > 1.55 && alto < 1.85, "\(e.nombre): abre, es un cuerpo entero y mide como un adulto cualquiera")
    vale(m.indices.count / 3 <= 20_000, "\(e.nombre): es liviano de dibujar")
    vale(String(decoding: d.prefix(500), as: UTF8.self).contains("CC0"), "\(e.nombre): dice de dónde sale y su licencia")
}
vale(altos.count == 2 && altos[0] != altos[1] && peso < 1_200_000, "son dos figuras distintas y juntas pesan poco")

print(fallas == 0 ? "Figura: todo bien" : "Figura: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
