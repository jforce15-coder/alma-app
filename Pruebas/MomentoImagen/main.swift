// Pruebas de la imagen del Moment sin parpadeo (Alma/MomentoImagenReglas.swift; Moments v3, T1; Juan, 16-dic-2026: «Debemos
// corregir el flickering del slomotion»): la luz que late con la red eléctrica (100 y 120 veces por segundo) grabada a 240
// cuadros queda pareja, la luz pareja no se toca y un cambio de luz de verdad no se aplana.
//   swiftc Alma/MomentoImagenReglas.swift Pruebas/MomentoImagen/main.swift -o /tmp/momentoimagen && /tmp/momentoimagen
// Las corre el robot en cada PR (testflight.yml, «Probar la imagen del Moment»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias I = MomentoImagenReglas

/// La luz corregida: cada cuadro por su ganancia.
func corregida(_ luces: [Double], fps: Double) -> [Double] {
    let g = I.ganancias(luces: luces, fps: fps)
    return zip(luces, g).map { $0 * $1 }
}
/// Un tramo de 1,2 s a esos cuadros por segundo, con la luz que da `luz(segundo)`.
func tramo(fps: Double, segundos: Double = 1.2, _ luz: (Double) -> Double) -> [Double] {
    (0 ..< Int((segundos * fps).rounded())).map { luz(Double($0) / fps) }
}

// MARK: - La ventana

revisa(I.cuadrosVentana(fps: 240) == 12 && I.cuadrosVentana(fps: 120) == 6 && I.cuadrosVentana(fps: 60) == 3, "la ventana de 1/20 s: 12 cuadros a 240, 6 a 120, 3 a 60")
revisa(cerca(I.ventana * 100, 5) && cerca(I.ventana * 120, 6), "1/20 s son 5 latidos de 100 Hz y 6 de 120 Hz")

// MARK: - La luz de la red eléctrica

let red50 = tramo(fps: 240) { 0.5 * (1 + 0.2 * sin(2 * Double.pi * 100 * $0 + 0.3)) }
revisa(I.variacion(red50) > 0.3, "sin corregir, la luz de 50 Hz (latido de 100) a 240 cuadros varía más de 30 %")
revisa(I.variacion(corregida(red50, fps: 240)) < 0.02, "corregida, varía menos de 2 % (España, 50 Hz)")
let red60 = tramo(fps: 240) { 0.5 * (1 + 0.2 * sin(2 * Double.pi * 120 * $0 + 0.7)) }
revisa(I.variacion(red60) > 0.1 && I.variacion(corregida(red60, fps: 240)) < 0.02, "y la de 60 Hz (latido de 120, Guatemala)")
// Una bombilla de verdad no late como un seno: brilla con la corriente sin signo (|sen|), con armónicos.
let bombilla = tramo(fps: 240) { 0.3 + 0.2 * abs(sin(2 * Double.pi * 50 * $0 + 0.2)) }
revisa(I.variacion(corregida(bombilla, fps: 240)) < 0.02, "una bombilla de 50 Hz (|sen|, con armónicos) también queda pareja")
let bombilla60 = tramo(fps: 240) { 0.3 + 0.2 * abs(sin(2 * Double.pi * 60 * $0 + 0.5)) }
revisa(I.variacion(corregida(bombilla60, fps: 240)) < 0.02, "y una de 60 Hz")
let led = tramo(fps: 240) { 0.4 * (1 + 0.45 * sin(2 * Double.pi * 100 * $0)) }
revisa(I.variacion(corregida(led, fps: 240)) < 0.02, "un LED que casi se apaga en cada latido (±45 %) también")
let a120 = tramo(fps: 120) { 0.5 * (1 + 0.2 * sin(2 * Double.pi * 100 * $0 + 0.3)) }
revisa(I.variacion(a120) > 0.1 && I.variacion(corregida(a120, fps: 120)) < 0.02, "a 120 cuadros por segundo también")

// MARK: - Lo que no se toca

let pareja = [Double](repeating: 0.42, count: 288)
revisa(I.ganancias(luces: pareja, fps: 240).allSatisfy { cerca($0, 1) }, "luz pareja: ganancia 1 en todos los cuadros")
revisa(I.ganancias(luces: red50, fps: 30).allSatisfy { $0 == 1 }, "a 30 cuadros no hay lento que corregir: todo 1")
revisa(I.ganancias(luces: [], fps: 240).isEmpty && I.ganancias(luces: [0.5, 0.5], fps: 240) == [1, 1], "sin cuadros (o casi), nada que hacer")
let oscura = [Double](repeating: 0.01, count: 48) + [0.5]
revisa(I.ganancias(luces: oscura, fps: 240).prefix(48).allSatisfy { $0 == 1 }, "un cuadro casi negro no se toca")
let golpe = [0.5, 0.5, 0.5, 0.5, 0.5, 0.05, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5]
revisa(I.ganancias(luces: golpe, fps: 240).allSatisfy { $0 >= I.gananciaMinima && $0 <= I.gananciaMaxima }, "ninguna ganancia pasa de ×0,5 a ×2")

// MARK: - Un cambio de luz de verdad (se prende una lámpara) no se aplana

let lampara = tramo(fps: 240) { ($0 < 0.6 ? 0.3 : 0.6) * (1 + 0.15 * sin(2 * Double.pi * 100 * $0)) }
let cl = corregida(lampara, fps: 240)
let antes = Array(cl[60 ..< 130]), despues = Array(cl[160 ..< 288])
let mAntes = antes.reduce(0, +) / Double(antes.count), mDespues = despues.reduce(0, +) / Double(despues.count)
revisa(cerca(mAntes, 0.3, 0.005) && cerca(mDespues, 0.6, 0.005), "la lámpara se prende: la luz pasa de 0,3 a 0,6 y se queda (no se aplana)")
revisa(I.variacion(antes) < 0.02 && I.variacion(despues) < 0.02, "y antes y después, sin parpadeo")
let subida = Array(cl[140 ..< 160])
revisa(zip(subida, subida.dropFirst()).allSatisfy { $1 >= $0 - 0.0001 }, "el cambio sube parejo, sin ir y volver")
let paneo = tramo(fps: 240) { 0.3 + 0.25 * $0 }
revisa(cerca(corregida(paneo, fps: 240)[200], paneo[200], 0.001), "la toma pasa despacio a una zona clara: se queda como está")

// MARK: - Luz lineal

revisa(cerca(I.gananciaLineal(1), 1) && I.gananciaLineal(1.1) > 1.1 && I.gananciaLineal(0.9) < 0.9 && I.gananciaLineal(-1) == 0, "el brillo ×g es la luz lineal ×g^2,2")

// MARK: - Qué cuadro se ve en cada segundo

let ts = (0 ..< 1200).map { Double($0) / 240 }
revisa(I.indice(en: 0, tiempos: ts, fps: 240) == 0 && I.indice(en: 1, tiempos: ts, fps: 240) == 240, "el cuadro del segundo justo")
revisa(I.indice(en: 1 - 0.1 / 240, tiempos: ts, fps: 240) == 240, "un tiempo que cae un pelo antes: el mismo cuadro")
revisa(I.indice(en: 1 + 0.6 / 240, tiempos: ts, fps: 240) == 240, "entre dos cuadros: el que ya empezó")
revisa(I.indice(en: -1, tiempos: ts, fps: 240) == 0 && I.indice(en: 99, tiempos: ts, fps: 240) == 1199, "fuera de la toma: el primero o el último")
revisa(I.indice(en: 1, tiempos: [], fps: 240) == nil, "sin cuadros, ninguno")
let gs = (0 ..< 1200).map { 1 + Double($0) / 10000 }
revisa(cerca(I.ganancia(en: 2, tiempos: ts, ganancias: gs, fps: 240), gs[480]), "la ganancia del segundo 2 es la del cuadro 480")
revisa(I.ganancia(en: 2, tiempos: ts, ganancias: [1, 2], fps: 240) == 1, "si la medida no cuadra con los cuadros, 1")

// MARK: - La luz media de un cuadro

let plano: [UInt8] = (0 ..< 64 * 32).map { $0 % 64 < 32 ? 0 : 255 }
let mitad = plano.withUnsafeBytes { I.luzMedia($0, ancho: 64, alto: 32, fila: 64, paso: 2) }
revisa(cerca(mitad, 0.5, 0.01), "medio negro y medio blanco: luz 0,5")
let gris = [UInt8](repeating: 51, count: 40 * 10)
revisa(cerca(gris.withUnsafeBytes { I.luzMedia($0, ancho: 32, alto: 10, fila: 40) }, 0.2, 0.001), "con relleno al final de cada línea: solo cuenta la imagen")
revisa([UInt8]().withUnsafeBytes { I.luzMedia($0, ancho: 10, alto: 10, fila: 10) } == 0, "sin bytes, 0")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
