// Pruebas de la imagen del Moment sin parpadeo (Moments/MomentoImagenReglas.swift; Moments v3, T1; Juan, 16-dic-2026: «Debemos
// corregir el flickering del slomotion»): la luz que late con la red eléctrica (100 y 120 veces por segundo) grabada a 240
// cuadros queda pareja, la luz pareja no se toca y un cambio de luz de verdad no se aplana. Y la imagen propia (T7; Juan,
// 16-dic-2026: «nuestro propio picture enhancement para zoom… luz Fuji… de noche adaptarse inmediatamente»): con poca luz
// baja a 120 y a 60 cuadros (y vuelve), la nitidez sube con el zoom, los vecinos quitan ruido sin fantasmas, la curva es
// cálida y suave, y el giro de la toma se respeta.
//   swiftc Moments/MomentoImagenReglas.swift Moments/MomentsReglas.swift Pruebas/MomentoImagen/main.swift -o /tmp/momentoimagen && /tmp/momentoimagen
// Las corre el robot en cada PR (testflight.yml, «Probar la imagen del Moment»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias I = MomentoImagenReglas
typealias M = MomentsReglas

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

// MARK: - T7 · Noche al instante: 240 → 120 → 60 cuadros

let isoMax = 3200.0, expMax = 0.5
func luzCon(iso: Double, exp: Double) -> I.Luz { I.Luz(iso: iso, isoMax: isoMax, exposicion: exp, exposicionMax: expMax) }
revisa(I.divisoresPosibles(tope: 240, minimo: 1) == [1, 2, 4], "a 240 caben 240, 120 y 60")
revisa(I.divisoresPosibles(tope: 120, minimo: 1) == [1, 2] && I.divisoresPosibles(tope: 240, minimo: 100) == [1, 2], "a 120 solo 120 y 60; si el formato no baja de 100, solo 240 y 120")
revisa(I.divisoresPosibles(tope: 30, minimo: 1) == [1], "a 30 no hay a dónde bajar")
revisa(cerca(I.capacidad(fps: 240, isoMax: 3200, exposicionMax: 0.5), 3200.0 / 240) && cerca(I.capacidad(fps: 120, isoMax: 3200, exposicionMax: 0.005), 3200 * 0.005), "lo que da la cámara: ISO máximo × la exposición más larga que cabe")
// Las velas: ISO al tope y la exposición al tope de 1/240.
let velas = luzCon(iso: 3200, exp: 1.0 / 240)
revisa(I.divisorParaLuz(1, luz: velas, tope: 240, minimo: 1, desdeCambio: 5, grabando: false) == 2, "las velas: ISO y exposición al tope a 240 → baja a 120")
revisa(I.divisorParaLuz(1, luz: velas, tope: 240, minimo: 1, desdeCambio: I.esperaBajar, grabando: false) == 2, "y baja al instante (0,3 s)")
let velas120 = luzCon(iso: 3200, exp: 1.0 / 120)
revisa(I.divisorParaLuz(2, luz: velas120, tope: 240, minimo: 1, desdeCambio: 0.4, grabando: false) == 4, "si sigue oscuro a 120 → baja a 60")
revisa(I.divisorParaLuz(4, luz: luzCon(iso: 3200, exp: 1.0 / 60), tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 4, "a 60 ya no baja más")
revisa(I.divisorParaLuz(1, luz: velas, tope: 240, minimo: 1, desdeCambio: 5, grabando: true) == 1, "mientras graba no cambia (el Moment va entero a la misma velocidad)")
revisa(I.divisorParaLuz(1, luz: velas, tope: 240, minimo: 1, desdeCambio: 0.1, grabando: false) == 1, "recién cambió: espera un instante antes de volver a cambiar")
// De día: ISO bajo y exposición corta.
let dia = luzCon(iso: 50, exp: 1.0 / 2000)
revisa(I.divisorParaLuz(1, luz: dia, tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 1, "luz de día → se queda en 240")
revisa(I.divisorParaLuz(4, luz: dia, tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "vuelve la luz a 60 → sube a 120")
revisa(I.divisorParaLuz(2, luz: dia, tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 1, "y a 120 → vuelve a 240")
revisa(I.divisorParaLuz(2, luz: dia, tope: 240, minimo: 1, desdeCambio: 1, grabando: false) == 2, "subir espera 2 s de luz de sobra")
// Sin ir y volver: justo después de bajar, la misma escena a 120 (la cámara baja el ISO a la mitad) no sube.
let mismaA120 = luzCon(iso: 3200 * 0.92 / 2, exp: 1.0 / 120)
revisa(I.divisorParaLuz(1, luz: luzCon(iso: 3200 * 0.92, exp: 1.0 / 240), tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "al 92 % de lo que da a 240 → baja (desde el 90 %)")
revisa(I.divisorParaLuz(2, luz: mismaA120, tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "y la misma luz a 120 no lo hace subir otra vez (no va y vuelve)")
revisa(I.divisorParaLuz(2, luz: luzCon(iso: 2000, exp: 1.0 / 120), tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "con algo más de luz pero sin sobrar, se queda en 120")
revisa(I.divisorParaLuz(1, luz: velas, tope: 240, minimo: 200, desdeCambio: 9, grabando: false) == 1, "si el formato no baja de 200, se queda en 240")
revisa(I.divisorParaLuz(3, luz: luzCon(iso: 2000, exp: 1.0 / 120), tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "un divisor raro se acomoda al posible de abajo (3 → 2)")
revisa(I.divisorParaLuz(2, luz: I.Luz(iso: 0, isoMax: 0, exposicion: 0, exposicionMax: 0), tope: 240, minimo: 1, desdeCambio: 9, grabando: false) == 2, "sin medida de la cámara, no cambia")
// El lento sigue a 30 cuadros, un cuadro grabado por cuadro (MomentsReglas.factorLento).
revisa(M.factorLento(fps: 240 / 1) == 8 && M.factorLento(fps: 240 / 2) == 4 && M.factorLento(fps: 240 / 4) == 2, "240 → lento ×8, 120 → ×4, 60 → ×2")
revisa(I.divisores.allSatisfy { cerca(240 / Double($0) / M.factorLento(fps: 240 / Double($0)), M.cuadrosSalida) }, "cada paso de luz sale justo a 30 cuadros")
revisa(M.factorLento(fps: 239.9 / 4) == 2, "aunque la cámara diga 239,9")
revisa(I.leyendaLuz(fps: 240, divisor: 1) == "240 CUADROS/S · 5 S" && I.leyendaLuz(fps: 120, divisor: 2) == "120 CUADROS/S · POCA LUZ", "la leyenda del visor dice cuando hay poca luz")

// MARK: - T7 · Nitidez en zoom

revisa(I.nitidez(zoom: 1).cantidad == 0 && I.nitidez(zoom: 0.5).cantidad == 0 && I.nitidez(zoom: 1.2).cantidad == 0, "sin zoom (×0,5, ×1, ×1,2): no se afila")
let zs = stride(from: 1.2, through: 3.0, by: 0.1).map { I.nitidez(zoom: $0).cantidad }
revisa(zip(zs, zs.dropFirst()).allSatisfy { $1 > $0 }, "la nitidez sube parejo con el zoom")
revisa(cerca(I.nitidez(zoom: 3).cantidad, I.nitidezMaxima) && cerca(I.nitidez(zoom: 3).radio, I.radioMaximo), "en ×3 (el tope de Moments), la máxima")
revisa(cerca(I.nitidez(zoom: 8).cantidad, I.nitidezMaxima), "más allá de ×3 no pasa de la máxima")
revisa(I.nitidez(zoom: 2).cantidad > 0.2 && I.nitidez(zoom: 2).cantidad < I.nitidezMaxima, "en ×2, a medias")
revisa(I.nitidez(zoom: 3, isoRelativo: 0.9).cantidad < I.nitidez(zoom: 3).cantidad, "de noche (ISO alto) se afila menos: no se agranda el grano")

// MARK: - T7 · Menos ruido con los cuadros vecinos

revisa(I.pesos(zoom: 1, fps: 240, isoRelativo: 0.1) == [1], "×1 con buena luz: no se junta nada")
revisa(I.pesos(zoom: 3, fps: 240, isoRelativo: 0.1) == [1], "×3 con buena luz: tampoco (con la mano en movimiento dejaba estela; Juan, 24-dic-2026)")
revisa(I.pesos(zoom: 1, fps: 240, isoRelativo: 0.4) == [1], "la luz normal de una casa: tampoco")
revisa(I.pesos(zoom: 1, fps: 240, isoRelativo: 0.8).count == 2 && I.pesos(zoom: 3, fps: 120, isoRelativo: 0.8).count == 2, "noche cerrada a 240 o a 120: solo el de justo antes")
revisa(I.pesos(zoom: 1, fps: 60, isoRelativo: 0.9) == [1], "de noche a 60: ninguno (1/60 s ya se ve corrido)")
revisa(I.pesos(zoom: 3, fps: 30, isoRelativo: 0.9) == [1], "a 30 cuadros no hay vecinos tan cerca")
for (z, f, iso) in [(3.0, 240.0, 0.1), (1.0, 60.0, 0.9), (2.0, 120.0, 0.3)] {
    let p = I.pesos(zoom: z, fps: f, isoRelativo: iso)
    revisa(cerca(p.reduce(0, +), 1) && p[0] == p.max(), "los pesos suman 1 y el cuadro mismo pesa más (×\(z), \(Int(f)) cuadros)")
}
revisa(I.mascara(diferencia: 0) == 1 && I.mascara(diferencia: I.umbralMovimiento * 0.5) == 1, "quieto (o solo ruido): entra el vecino entero")
revisa(I.mascara(diferencia: I.umbralMovimiento * 1.5 + 1e-9) == 0 && I.mascara(diferencia: 0.9) == 0, "algo se movió: el vecino no entra (sin fantasmas)")
let ms = stride(from: 0.0, through: 0.2, by: 0.01).map { I.mascara(diferencia: $0) }
revisa(zip(ms, ms.dropFirst()).allSatisfy { $1 <= $0 } && ms.allSatisfy { $0 >= 0 && $0 <= 1 }, "la máscara baja pareja de 1 a 0")
let cm = I.coeficientesMascara()
revisa(cerca(cm.sesgo + cm.peso * 3 * 0.1, 1.5 - 0.1 / I.umbralMovimiento), "Core Image usa la misma máscara (sesgo + peso × (r + g + b))")
let paso = 1.0 / 30
revisa(I.esVecino(guardado: 2 - paso, ahora: 2, j: 1, paso: paso) && I.esVecino(guardado: 2 - 2 * paso, ahora: 2, j: 2, paso: paso), "el de justo antes es el vecino 1 y el anterior el 2")
revisa(!I.esVecino(guardado: 9.5, ahora: 0, j: 1, paso: paso) && !I.esVecino(guardado: 2 - 3 * paso, ahora: 2, j: 1, paso: paso), "al volver el bucle o saltar, no es vecino")
revisa(!I.esVecino(guardado: 2, ahora: 2, j: 1, paso: paso) && !I.esVecino(guardado: 1, ahora: 2, j: 0, paso: paso), "el mismo cuadro no es su vecino")
// Simulación: un punto quieto con ruido queda más parejo y un punto que cambia de golpe no deja fantasma.
var semilla: UInt64 = 7
func azar() -> Double { semilla = semilla &* 6364136223846793005 &+ 1442695040888963407; return Double(semilla >> 11) / Double(1 << 53) }
let ruido = (0 ..< 240).map { _ in 0.4 + (azar() - 0.5) * 0.03 }
let pw = I.pesos(zoom: 3, fps: 240, isoRelativo: 0.9)
func junto(_ xs: [Double], _ k: Int) -> Double {
    var s = pw[0] * xs[k]
    for j in 1 ..< pw.count {
        let m = I.mascara(diferencia: abs(xs[k - j] - xs[k]))
        s += pw[j] * (m * xs[k - j] + (1 - m) * xs[k])
    }
    return s
}
func desviacion(_ xs: [Double]) -> Double { let m = xs.reduce(0, +) / Double(xs.count); return (xs.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(xs.count)).squareRoot() }
let limpio = (2 ..< 240).map { junto(ruido, $0) }
revisa(desviacion(limpio) < desviacion(Array(ruido[2...])) * 0.8, "un punto quieto con grano: menos ruido (más de 20 % menos)")
let golpe2 = [Double](repeating: 0.2, count: 10) + [Double](repeating: 0.8, count: 10)
revisa(abs(junto(golpe2, 10) - 0.8) < 0.001, "algo que pasa de oscuro a claro de golpe: sin fantasma del cuadro de antes")

// MARK: - T7 · Luz cálida y suave («luz Fuji, soft shadow»)

let kR = I.coeficientes(I.curvaRojo), kG = I.coeficientes(I.curvaVerde), kB = I.coeficientes(I.curvaAzul)
for (nombre, k, p) in [("rojo", kR, I.curvaRojo), ("verde", kG, I.curvaVerde), ("azul", kB, I.curvaAzul)] {
    revisa(cerca(I.curva(0, k), p.negro) && cerca(I.curva(0.5, k), p.medio) && cerca(I.curva(1, k), p.blanco), "la curva del \(nombre) pasa por sus puntos")
    let h = 1e-5
    revisa(cerca((I.curva(0.5 + h, k) - I.curva(0.5 - h, k)) / (2 * h), p.pendiente, 0.001), "y con su pendiente en el medio (\(nombre))")
    let xs = stride(from: 0.0, through: 1.0, by: 0.005).map { I.curva($0, k) }
    revisa(zip(xs, xs.dropFirst()).allSatisfy { $1 > $0 } && xs.allSatisfy { $0 >= 0 && $0 <= 1 }, "siempre sube y se queda entre 0 y 1 (\(nombre)): no hay bandas ni colores quemados")
}
revisa(abs(I.curva(0.5, kG) - 0.5) < 0.01 && abs(I.curva(0.5, kR) - 0.5) < 0.01 && abs(I.curva(0.5, kB) - 0.5) < 0.015, "el gris medio queda casi igual")
revisa(I.curva(0, kG) > 0.02 && I.curva(0.1, kG) > 0.1, "las sombras se levantan (soft shadow)")
revisa(I.curvaVerde.pendiente < 1 && I.curva(1, kG) < 1, "contraste suave: pendiente menor que 1 y las altas luces no se queman")
revisa(I.curva(0.85, kR) > I.curva(0.85, kG) && I.curva(0.85, kG) > I.curva(0.85, kB) && I.curva(0.85, kR) - I.curva(0.85, kB) < 0.05, "las altas luces, tibias (y sutiles: el Look del rollo pone lo demás)")
revisa(abs(I.curva(0.1, kR) - I.curva(0.1, kB)) < 0.02, "las sombras casi neutras")

// MARK: - T7 · El giro de la toma

let vertical = I.Giro(a: 0, b: 1, c: -1, d: 0, ancho: 1920, alto: 1080)
revisa(I.orientacion(vertical) == 6, "la toma vertical del iPhone (90° a la derecha) es la orientación 6")
revisa(I.orientacion(I.Giro(a: 1, b: 0, c: 0, d: 1, ancho: 1920, alto: 1080)) == 1, "derecha (horizontal): 1")
revisa(I.orientacion(I.Giro(a: -1, b: 0, c: 0, d: -1, ancho: 1920, alto: 1080)) == 3, "de cabeza: 3")
revisa(I.orientacion(I.Giro(a: 0, b: -1, c: 1, d: 0, ancho: 1920, alto: 1080)) == 8, "a la izquierda: 8")
revisa(I.orientacion(I.Giro(a: 6.1e-17, b: 1, c: -1, d: 6.1e-17, ancho: 1920, alto: 1080)) == 6, "con los decimales que trae el teléfono, igual")
revisa(I.orientacion(I.Giro(a: 0.7, b: 0.7, c: -0.7, d: 0.7, ancho: 1, alto: 1)) == 1, "un giro raro: se deja derecho")
let tg = I.tamanoGirado(vertical)
revisa(tg.ancho == 1080 && tg.alto == 1920, "vertical: 1080 × 1920 ya girado")
revisa(I.tamanoGirado(I.Giro(a: -1, b: 0, c: 0, d: -1, ancho: 1920, alto: 1080)).ancho == 1920, "de cabeza no cambia el tamaño")
revisa(I.hayQueGirar(ancho: 1920, alto: 1080, vertical), "vertical y el cuadro llega sin girar (1920 × 1080): se gira")
revisa(!I.hayQueGirar(ancho: 1080, alto: 1920, vertical), "vertical y el cuadro ya llega girado: no se toca (girarlo otra vez lo dejaría de lado)")
revisa(!I.hayQueGirar(ancho: 1920, alto: 1080, I.Giro(a: 1, b: 0, c: 0, d: 1, ancho: 1920, alto: 1080)), "horizontal: nunca se gira")
revisa(!I.hayQueGirar(ancho: 1080, alto: 1080, I.Giro(a: 0, b: 1, c: -1, d: 0, ancho: 1080, alto: 1080)), "un cuadro cuadrado no se puede saber: no se toca")

// MARK: - Luces de noche que laten (Juan, 18-dic-2026: «el flickering en las luces en la noche»)

let lateNoche = tramo(fps: 240, segundos: 0.5) { 0.3 * (1 + 0.1 * sin(2 * .pi * 120 * $0 + .pi / 4)) }
revisa(I.hayParpadeo(luces: lateNoche, fps: 240), "una lámpara que late 10 % a 120 Hz, grabada a 240: hay parpadeo")
revisa(!I.hayParpadeo(luces: tramo(fps: 240, segundos: 0.5) { _ in 0.3 }, fps: 240), "luz pareja: no hay parpadeo")
revisa(!I.hayParpadeo(luces: tramo(fps: 240, segundos: 0.5) { 0.2 + 0.2 * $0 }, fps: 240), "una luz que sube despacio no es parpadeo")
revisa(!I.hayParpadeo(luces: tramo(fps: 30, segundos: 1) { 0.3 * (1 + 0.1 * sin(2 * .pi * 120 * $0 + .pi / 4)) }, fps: 30), "a 30 cuadros no se mide")
revisa(!I.hayParpadeo(luces: Array(lateNoche.prefix(20)), fps: 240), "con menos de 0,25 s no se decide")

let mucha = luzCon(iso: 50, exp: 1.0 / 2000)
revisa(I.divisorParaLuz(1, luz: mucha, tope: 240, minimo: 1, desdeCambio: 5, grabando: false, parpadeo: true) == 2, "con parpadeo y tope 240 → 120 cuadros")
revisa(I.divisorParaLuz(1, luz: mucha, tope: 240, minimo: 1, desdeCambio: 5, grabando: true, parpadeo: true) == 1, "mientras graba no cambia, aunque haya parpadeo")
revisa(I.divisorParaLuz(2, luz: mucha, tope: 240, minimo: 1, desdeCambio: 5, grabando: false, parpadeo: true) == 2, "con parpadeo no vuelve a 240 aunque sobre luz")
revisa(I.divisorParaLuz(2, luz: mucha, tope: 240, minimo: 1, desdeCambio: 2.1, grabando: false, parpadeo: false) == 1, "sin parpadeo, pasados 2 s con luz, vuelve a 240")
revisa(I.divisorParaLuz(1, luz: mucha, tope: 120, minimo: 1, desdeCambio: 5, grabando: false, parpadeo: true) == 1, "un formato de 120 ya expone 1/120: no baja")
revisa(I.leyendaLuz(fps: 120, divisor: 2, antiparpadeo: true) == "120 CUADROS/S · SIN PARPADEO" && I.leyendaLuz(fps: 240, divisor: 1) == "240 CUADROS/S · 5 S", "la leyenda dice SIN PARPADEO")

revisa(I.isoCorregido(iso: 400, desfaseEV: -1, minimo: 50, maximo: 3200) > 400, "oscuro (desfase negativo): el ISO sube")
revisa(cerca(I.isoCorregido(iso: 400, desfaseEV: -3, minimo: 50, maximo: 3200), 400 * pow(2, 1.0 / 3), 0.01), "pero nunca más de 1/3 de paso por vez")
revisa(I.isoCorregido(iso: 3000, desfaseEV: -2, minimo: 50, maximo: 3200) == 3200, "y nunca pasa del máximo")
revisa(I.isoCorregido(iso: 400, desfaseEV: 1, minimo: 50, maximo: 3200) < 400 && I.isoCorregido(iso: 60, desfaseEV: 3, minimo: 50, maximo: 3200) == 50, "claro: baja, sin pasar del mínimo")
revisa(cerca(I.isoInicial(iso: 800, exposicion: 1.0 / 240, minimo: 50, maximo: 3200), 400), "al fijar 1/120 desde 1/240, el ISO baja a la mitad (mismo brillo)")

var ap = I.Antiparpadeo()
revisa(!ap.revisar(parpadeo: false, luz: 0.3, t: 0, grabando: false), "sin parpadeo no se pone")
revisa(ap.revisar(parpadeo: true, luz: 0.3, t: 0.25, grabando: false), "con parpadeo se pone")
revisa(ap.revisar(parpadeo: false, luz: 0.32, t: 1, grabando: false), "a 1/120 ya no se ve el latido: con la misma luz sigue puesto")
revisa(ap.revisar(parpadeo: false, luz: 0.9, t: 2, grabando: false) && ap.revisar(parpadeo: false, luz: 0.9, t: 3.5, grabando: false), "otra luz: espera 2 s")
revisa(!ap.revisar(parpadeo: false, luz: 0.9, t: 4.1, grabando: false), "y pasados 2 s con otra luz, se quita")
var ap2 = I.Antiparpadeo()
_ = ap2.revisar(parpadeo: true, luz: 0.3, t: 0, grabando: false)
revisa(ap2.revisar(parpadeo: false, luz: 0.9, t: 1, grabando: true) && ap2.revisar(parpadeo: false, luz: 0.9, t: 9, grabando: true), "mientras graba no se quita")

// La ganancia por zonas: franjas que suben (cada fila con otra fase) quedan parejas en cada zona.
let nz = I.filas * I.columnas
let franjas: [[Double]] = (0 ..< 288).map { k in
    let t = Double(k) / 240
    return (0 ..< nz).map { z in
        let f = Double(z / I.columnas)
        return 0.3 * (1 + 0.1 * sin(2 * .pi * 120 * t + .pi / 4 + f * .pi / 32))
    }
}
let gz = I.gananciasZonas(franjas, fps: 240)
revisa(gz.count == franjas.count && gz.allSatisfy { $0.count == nz }, "una ganancia por cuadro y zona")
let peor = (0 ..< nz).map { z in I.variacion((24 ..< 264).map { franjas[$0][z] * gz[$0][z] }) }.max() ?? 1
revisa(peor < 0.02, "las franjas quedan parejas en cada zona (\(String(format: "%.4f", peor)))")
let parejaZ = I.gananciasZonas([[Double]](repeating: [Double](repeating: 0.4, count: nz), count: 120), fps: 240)
revisa(parejaZ.allSatisfy { $0.allSatisfy { cerca($0, 1) } }, "luz pareja: todo 1")
revisa(I.gananciasZonas(franjas, fps: 240).joined().allSatisfy { $0 >= I.gananciaMinima && $0 <= I.gananciaMaxima }, "siempre dentro de los topes")
let planoZ: [UInt8] = (0 ..< 64 * 64).map { i in i / 64 < 32 ? 50 : 200 }
let lz = planoZ.withUnsafeBytes { I.lucesZonas($0, ancho: 64, alto: 64, fila: 64) }
revisa(lz.count == nz && cerca(lz[0], 50.0 / 255) && cerca(lz[nz - 1], 200.0 / 255), "la luz de cada zona: arriba oscura, abajo clara")

// La toma en 4K: el mismo zoom recorta menos (se afila menos).
revisa(I.Toma(zoom: 3, escala: 2).zoomEfectivo == 1.5 && I.Toma(zoom: 3).zoomEfectivo == 3 && I.Toma(zoom: 0.5, escala: 0.5).zoomEfectivo == 0.5, "zoom efectivo = zoom ÷ escala (nunca se agranda)")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
// MARK: - Solo se corrige la luz que late (Juan, 24-dic-2026: el lento del iPhone sale casi perfecto y el de Moments no)

revisa(I.lateConLaRed(red50, fps: 240) && I.lateConLaRed(red60, fps: 240) && I.lateConLaRed(a120, fps: 120), "la luz de 50 Hz y la de 60 Hz laten, a 240 y a 120")
revisa(I.lateConLaRed(bombilla, fps: 240) && I.lateConLaRed(led, fps: 240) && I.lateConLaRed(lampara, fps: 240), "una bombilla, un LED y una lámpara que se prende también")
revisa(!I.lateConLaRed(pareja, fps: 240) && !I.lateConLaRed(paneo, fps: 240), "luz pareja o un paneo: no late")
// Alguien cruza una zona a pleno sol: su luz baja y sube de golpe, sin latido.
let cruza = tramo(fps: 240) { t in t > 0.4 && t < 0.55 ? 0.35 : 0.6 }
revisa(!I.lateConLaRed(cruza, fps: 240), "alguien que cruza la zona no es una luz que late")
let camina = tramo(fps: 240) { 0.5 + 0.12 * sin(2 * Double.pi * 7 * $0) + 0.05 * sin(2 * Double.pi * 23 * $0) }
revisa(!I.lateConLaRed(camina, fps: 240), "hojas o agua que se mueven (7 y 23 veces por segundo) tampoco")
let halo = I.gananciasZonas(cruza.map { [Double](repeating: $0, count: nz) }, fps: 240)
revisa(halo.allSatisfy { $0.allSatisfy { $0 == 1 } }, "y esa zona queda como se grabó: sin halo que sube y baja")
let haloAntes = I.ganancias(luces: cruza, fps: 240)
print("  antes, al cruzar, la ganancia iba de \(haloAntes.min()!) a \(haloAntes.max()!)")
revisa(haloAntes.max()! > 1.1, "(antes la ganancia de esa zona subía más de 10 %)")

// La estela: un borde que cruza el cuadro, 240 cuadros por segundo. Lo que queda del cuadro de antes.
func estela(_ p: [Double], umbral: Double) -> Double {
    // El borde pasa de 0,40 a 0,40 + salto: cuánto se queda atrás el cuadro nuevo, el peor caso.
    stride(from: 0.0, through: 0.5, by: 0.002).map { d -> Double in
        let m = max(0, min(1, 1.5 - d / umbral))
        return p.dropFirst().reduce(0, +) * m * d
    }.max()!
}
let eAntes = estela([0.5, 0.3, 0.2], umbral: 0.08), eDia = estela(I.pesos(zoom: 3, fps: 240, isoRelativo: 0.1), umbral: I.umbralMovimiento)
let eNoche = estela(I.pesos(zoom: 1, fps: 240, isoRelativo: 0.9), umbral: I.umbralMovimiento)
print("  estela del borde: antes \(eAntes), de día \(eDia), noche cerrada \(eNoche)")
revisa(eDia == 0 && eNoche < eAntes / 3, "de día no hay estela; de noche cerrada, menos de un tercio que antes")

print("Todo bien")
