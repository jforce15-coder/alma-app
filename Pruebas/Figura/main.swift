// Tu figura en Health (Alma/Health/FiguraReglas.swift): qué abre la portada, qué archivo se acepta, la lectura de un OBJ y si es
// un cuerpo entero y de pie. Las figuras de aquí son inventadas (elipses) o la silueta neutra de la app: nunca una persona.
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
vale(F.candidatas(hayFigura: true, hayEscaneo: true) == [.figura, .escaneo, .neutra], "primero la figura que trajo o mejoró; después su escaneo; al final, la neutra")
vale(F.candidatas(hayFigura: false, hayEscaneo: true) == [.escaneo, .neutra] && F.candidatas(hayFigura: false, hayEscaneo: false) == [.neutra], "sin nada guardado también hay un cuerpo: la portada nunca queda vacía")
vale(F.aviso(hayFigura: true, seVe: .neutra) != nil && F.aviso(hayFigura: true, seVe: .figura) == nil && F.aviso(hayFigura: false, seVe: .neutra) == nil, "solo se avisa si su figura no abrió")
vale(F.recuperar(hayFigura: false, hayAnterior: false) == nil && F.recuperar(hayFigura: true, hayAnterior: false) != nil && F.recuperar(hayFigura: false, hayAnterior: true) == "Recuperar mi figura", "se puede volver atrás, y volver de vuelta")
vale(Set([F.carpeta, F.carpetaNueva, F.carpetaAnterior, F.carpetaCambio, "cara", "cuerpo", "cara-nuevo", "cuerpo-nuevo"]).count == 8, "la figura no comparte carpeta con los escaneos")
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
vale(F.triangulosMaximos >= 500_000 && F.tope(.usdz) <= 250_000_000 && F.tope(.obj) <= 150_000_000, "hay tope de peso y de triángulos")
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
vale(F.postura(ancho: 0.5, alto: 1.7, fondo: 0.3) == .dePie && F.postura(ancho: 0.5, alto: 0.3, fondo: 1.7) == .zArriba && F.postura(ancho: 1.7, alto: 0.3, fondo: 0.5) == .acostada && F.postura(ancho: 1.75, alto: 1.7, fondo: 0.3) == .dePie && F.postura(ancho: .nan, alto: 1, fondo: 1) == .acostada, "si viene con Z hacia arriba se para; acostada se dice")

// La silueta neutra de la app
if let d = FileManager.default.contents(atPath: "Alma/Recursos/Salud/cuerpo-neutro.malla"), let m = try? d.withUnsafeBytes({ try F.malla($0) }) {
    let alto = m.puntos.map(\.y).max() ?? 0
    vale(F.cuerpoEntero(m.puntos, enMetros: true) && alto > 1.6 && alto < 1.8, "la silueta neutra abre, es un cuerpo entero y mide como una persona cualquiera")
    vale(m.indices.count / 3 <= 20_000 && d.count < 600_000, "y es liviana")
    vale(String(decoding: d.prefix(300), as: UTF8.self).contains("CC0"), "dice de dónde sale y su licencia")
} else { vale(false, "la silueta neutra está en la app y abre") }

print(fallas == 0 ? "Figura: todo bien" : "Figura: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
