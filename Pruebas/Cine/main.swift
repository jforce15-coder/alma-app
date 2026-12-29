// Pruebas del Look Cine (Alma/CineReglas.swift; Juan, 24-dic-2026: «este debería ser el preset por default… adaptarnos a la
// luz… la persona no tuviera que hacer ningún setting»): el color antes y después contra lo medido en el video que mandó, la
// piel casi intacta, la adaptación a la noche y a la luz de casa, sin saltos ni colores fuera de rango, y el retoque a mano.
//   swiftc Moments/CamaraReglas.swift Alma/CineReglas.swift Pruebas/Cine/main.swift -o /tmp/cine && /tmp/cine
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias K = CineReglas
typealias C = CamaraReglas
typealias RGB = (Double, Double, Double)

func ver(_ r: Int, _ g: Int, _ b: Int, _ k: K.Receta) -> RGB {
    let c = K.revelar(Double(r) / 255, Double(g) / 255, Double(b) / 255, k)
    return (c.0 * 255, c.1 * 255, c.2 * 255)
}
func brillo(_ c: RGB) -> Double { K.brillo(c.0, c.1, c.2) }
func tono(_ c: RGB) -> Double {
    let mx = max(c.0, c.1, c.2), mn = min(c.0, c.1, c.2), d = mx - mn
    guard d > 0 else { return 0 }
    let h = mx == c.0 ? (c.1 - c.2) / d : (mx == c.1 ? 2 + (c.2 - c.0) / d : 4 + (c.0 - c.1) / d)
    return (h * 60 + 360).truncatingRemainder(dividingBy: 360)
}
let dia = K.receta(.neutra)

// MARK: - Contra lo medido en el video

// El mismo cuadro sin y con el look, promediado por brillo (de 0,1 a 0,8). La luz de esa toma tiraba a azul (0,41).
let bruma = K.receta(C.MedidaLuz(luz: 0.51, tinte: 0.41))
let pares: [(RGB, RGB)] = [((40, 44, 57), (29, 37, 39)), ((58, 64, 78), (46, 56, 55)), ((83, 90, 106), (72, 81, 82)), ((104, 114, 139), (90, 105, 113)),
                           ((126, 140, 171), (106, 132, 145)), ((150, 172, 207), (119, 163, 175)), ((173, 193, 220), (145, 183, 188)), ((190, 208, 229), (164, 197, 197))]
var antes = 0.0, ahora = 0.0
for (a, d) in pares {
    let x = ver(Int(a.0), Int(a.1), Int(a.2), bruma)
    antes += (abs(a.0 - d.0) + abs(a.1 - d.1) + abs(a.2 - d.2)) / 3 / Double(pares.count)
    ahora += (abs(x.0 - d.0) + abs(x.1 - d.1) + abs(x.2 - d.2)) / 3 / Double(pares.count)
}
print("  distancia al «después» del video: sin look \(antes) de 255, con Cine \(ahora)")
revisa(ahora < 8 && ahora < antes / 2.5, "Cine llega cerca del «después» del video (menos de 8 de 255)")

// MARK: - Dos tonos

let cielo = ver(110, 160, 220, dia), mar = ver(40, 90, 130, dia)
revisa(tono(cielo) < tono((110, 160, 220)) - 5 && cielo.1 > cielo.0 * 1.5, "el cielo azul gira hacia el teal")
revisa(tono(mar) < tono((40, 90, 130)) && mar.0 >= 0, "y el mar también, sin aplastar el rojo a menos de cero")
let sombra = ver(30, 30, 30, dia), luz = ver(225, 225, 225, dia)
revisa(sombra.2 > sombra.0 && sombra.1 > sombra.0, "la sombra gris queda apenas teal")
revisa(luz.0 > luz.2, "la luz gris queda tibia")
let negro = ver(0, 0, 0, dia), blanco = ver(255, 255, 255, dia)
revisa(brillo(negro) > 3 && brillo(negro) < 12, "el negro queda un poco levantado")
revisa(brillo(blanco) > 235 && blanco.0 <= 255, "el blanco sigue blanco")
let pasto = ver(80, 130, 60, dia)
revisa(pasto.1 - max(pasto.0, pasto.2) < 130 - 80 && pasto.1 > pasto.0, "el pasto se apaga un poco y sigue verde")

// MARK: - La piel

for (n, p) in [("clara", (232, 190, 165)), ("media", (224, 172, 140)), ("morena", (170, 118, 88)), ("oscura", (112, 76, 56))] as [(String, (Int, Int, Int))] {
    let x = ver(p.0, p.1, p.2, dia), o = (Double(p.0), Double(p.1), Double(p.2))
    revisa(abs(tono(x) - tono(o)) < 4 && abs(brillo(x) - brillo(o)) < 16 && x.0 > x.1 && x.1 > x.2, "la piel \(n) conserva su tono")
}

// MARK: - Se adapta a la luz

let noche = K.receta(C.MedidaLuz(luz: 0.10, tinte: 0)), casa = K.receta(C.MedidaLuz(luz: 0.4, tinte: -0.8))
revisa(noche.teal < dia.teal * 0.8 && noche.gamma < dia.gamma, "de noche: menos teal y sin oscurecer")
revisa(brillo(ver(90, 90, 90, noche)) > brillo(ver(90, 90, 90, dia)), "de noche los medios quedan más claros que de día")
revisa(brillo(ver(0, 0, 0, noche)) < brillo(negro), "y el negro, más negro (no se levanta el grano)")
let pared = ver(200, 165, 120, casa)
revisa(pared.0 / pared.2 < 200.0 / 120 && pared.0 > pared.2, "con lámparas cálidas: una pared pierde parte del naranja y sigue tibia")
let azulada = ver(150, 160, 185, bruma)
revisa(azulada.2 - azulada.0 < 185 - 150, "con luz de sombra (azul): entibia")
var salto = 0.0
for i in 0 ... 100 {
    let a = K.receta(C.MedidaLuz(luz: Double(i) / 100, tinte: -1 + Double(i) / 50)), b = K.receta(C.MedidaLuz(luz: Double(i) / 100 + 0.01, tinte: -1 + Double(i) / 50 + 0.02))
    for c in [(90, 110, 140), (220, 170, 140), (70, 120, 60), (200, 200, 200)] {
        let x = ver(c.0, c.1, c.2, a), y = ver(c.0, c.1, c.2, b)
        salto = max(salto, abs(x.0 - y.0), abs(x.1 - y.1), abs(x.2 - y.2))
    }
}
revisa(salto < 3, "un poco más de luz cambia el color un poco: sin saltos (\(salto) de 255)")
revisa(K.receta(C.MedidaLuz(luz: .nan, tinte: .infinity)) == K.receta(.neutra), "una medida rota es la luz neutra")

// MARK: - Medir

func cuadro(_ c: (UInt8, UInt8, UInt8), _ n: Int = 100) -> [UInt8] { (0 ..< n).flatMap { _ in [c.0, c.1, c.2, 255] } }
let mg = K.medir(cuadro((128, 128, 128))), mc = K.medir(cuadro((150, 120, 100))), mf = K.medir(cuadro((100, 115, 135)))
revisa(abs(mg.luz - 128.0 / 255) < 0.001 && mg.tinte == 0, "un gris: su brillo y sin tinte")
revisa(mc.tinte < -0.4 && mf.tinte > 0.3, "luz cálida, tinte bajo cero; luz azul, sobre cero")
revisa(K.medir(cuadro((20, 60, 220))).tinte == 0, "un cielo muy azul no cuenta como luz azul")
revisa(K.medir([]) == .neutra, "sin cuadros, la luz neutra")

// MARK: - El cubo

let q0 = C.Retoque()
let cubo = K.cubo(dia, q0)
revisa(cubo.count == K.lado * K.lado * K.lado * 4, "el cubo tiene sus 4 números por punto")
revisa(cubo.allSatisfy { $0 >= 0 && $0 <= 1 && $0.isFinite }, "ningún color se sale de 0 a 1")
/// Lo que hace Core Image con el cubo: mezcla los 8 puntos vecinos.
func leer(_ c: [Float], _ r: Double, _ g: Double, _ b: Double) -> RGB {
    let n = K.lado, m = Double(n - 1)
    var o = [0.0, 0.0, 0.0]
    let p = [r * m, g * m, b * m], i = p.map { min(n - 2, Int($0)) }, f = zip(p, i).map { $0 - Double($1) }
    for e in 0 ..< 8 {
        let d = [e & 1, (e >> 1) & 1, (e >> 2) & 1]
        let w = (0 ..< 3).reduce(1.0) { $0 * (d[$1] == 1 ? f[$1] : 1 - f[$1]) }
        let k = ((i[2] + d[2]) * n * n + (i[1] + d[1]) * n + i[0] + d[0]) * 4
        for j in 0 ..< 3 { o[j] += w * Double(c[k + j]) }
    }
    return (o[0], o[1], o[2])
}
var error = 0.0, suma = 0.0, n = 0.0, desorden = 0
for r in stride(from: 0.02, through: 1, by: 0.07) {
    for g in stride(from: 0.02, through: 1, by: 0.07) {
        for b in stride(from: 0.02, through: 1, by: 0.07) {
            let x = K.revelar(r, g, b, dia), y = leer(cubo, r, g, b)
            let e = max(abs(x.0 - y.0), abs(x.1 - y.1), abs(x.2 - y.2)) * 255
            error = max(error, e); suma += e; n += 1
        }
    }
}
print("  error del cubo: \(suma / n) de 255 en promedio, \(error) lo peor")
revisa(suma / n < 1 && error < 12, "el cubo de 33 da casi el mismo color que la receta")
var ultimo = -1.0
for i in 0 ... 255 {
    let y = brillo(ver(i, i, i, dia))
    if y <= ultimo { desorden += 1 }
    ultimo = y
}
revisa(desorden == 0, "la escala de grises sube siempre (sin bandas que se inviertan)")

// MARK: - El retoque a mano

revisa(K.retocar((0.3, 0.5, 0.7), q0) == (0.3, 0.5, 0.7), "sin tocar nada, nada cambia")
let vivo = K.retocar((0.3, 0.5, 0.7), C.Retoque(color: 1)), apagado = K.retocar((0.3, 0.5, 0.7), C.Retoque(color: -1))
revisa(vivo.2 - vivo.0 > 0.4 && apagado.2 - apagado.0 < 0.4, "Color sube o baja la viveza")
let claro = K.retocar((0.3, 0.3, 0.3), C.Retoque(luces: 1)), oscuro = K.retocar((0.3, 0.3, 0.3), C.Retoque(luces: -1))
revisa(claro.0 > 0.4 && oscuro.0 < 0.2 && K.retocar((1, 1, 1), C.Retoque(luces: 1)).0 == 1, "Luces aclara u oscurece sin quemar lo blanco")
revisa(K.nitidez(C.Retoque(detalle: 1)) == 0.6 && K.suavidad(C.Retoque(detalle: 1)) == 0 && K.suavidad(C.Retoque(detalle: -0.5)) == 0.6, "Detalle afila hacia un lado y suaviza hacia el otro")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallaron")
exit(fallos == 0 ? 0 : 1)
