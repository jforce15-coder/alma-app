// Pruebas del Obturador de goma de Moments (Alma/ObturadorReglas.swift; Moments v3, T2, Juan 16-dic-2026): mantener para
// grabar (máximo 5 s, soltar para), el toque corto que no graba, el Marcador del Moment al apretar más fuerte (el dedo que se
// aplasta: Juan eligió A) y los botones de volumen.
//   swiftc Alma/MomentsReglas.swift Alma/ObturadorReglas.swift Pruebas/Obturador/main.swift -o /tmp/obturador && /tmp/obturador
// Las corre el robot en cada PR (testflight.yml, «Probar el obturador de Moments»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias O = ObturadorReglas

// MARK: - Mantener para grabar

revisa(O.maximo == 5, "un Moment dura hasta 5 s")
revisa(O.esToqueCorto(0.2) && O.grabado(apretadoDurante: 0.2) == 0 && O.alSoltar(0.2) == .tirar, "un toque de 0,2 s no graba: la toma se tira")
revisa(O.pulsaYManten == "Pulsa y mantén presionado", "tras el toque corto se ve «Pulsa y mantén presionado»")
revisa(cerca(O.grabado(apretadoDurante: 2), 2) && O.alSoltar(2) == .revisar, "mantener 2 s graba 2 s y abre la revisión")
revisa(cerca(O.grabado(apretadoDurante: 7), 5), "mantener 7 s para en 5")
revisa(!O.esToqueCorto(0.35) && O.esToqueCorto(0.349), "el toque corto es de menos de 0,35 s")
revisa(O.fase(apretado: false, segundos: 3) == .suelto, "suelto, nada")
revisa(O.fase(apretado: true, segundos: 0) == .grabando && O.fase(apretado: true, segundos: 4.9) == .grabando, "apretado graba desde el primer instante")
revisa(O.fase(apretado: true, segundos: 5) == .lleno && O.fase(apretado: true, segundos: 6) == .lleno, "a los 5 s para solo aunque el dedo siga")

// MARK: - El marcador: el dedo que se aplasta

revisa(O.esFuerte(radioInicial: 20, radio: 28, tolerancia: 4), "el ancho sube 40 %: fuerte")
revisa(!O.esFuerte(radioInicial: 20, radio: 22, tolerancia: 4), "un temblor de 10 % no es fuerte")
revisa(!O.esFuerte(radioInicial: 8, radio: 11, tolerancia: 4), "subir menos que la tolerancia del sensor no cuenta, aunque sea 37 %")
revisa(!O.esFuerte(radioInicial: 0, radio: 30, tolerancia: 4), "sin ancho inicial no hay marcador")
revisa(O.esPresionFuerte(radioInicial: 20, radio: 28, tolerancia: 4, sostenido: 0.1), "40 % por 100 ms: marcador")
revisa(!O.esPresionFuerte(radioInicial: 20, radio: 28, tolerancia: 4, sostenido: 0.05), "40 % por 50 ms todavía no")
revisa(O.esFuerte(radioInicial: 20, radio: 20, tolerancia: 4, fuerza: 3.5, fuerzaMax: 6.67), "con 3D Touch manda la fuerza real")
revisa(!O.esFuerte(radioInicial: 20, radio: 30, tolerancia: 4, fuerza: 1, fuerzaMax: 6.67), "con 3D Touch, un dedo ancho sin fuerza no marca")

// Un apretón entero, muestra por muestra (cada 10 ms).
func apreton(_ radio: (Double) -> Double, hasta: Double = 2, fuerzaMax: Double = 0, fuerza: (Double) -> Double = { _ in 0 }) -> [Double] {
    var p = O.Presion(fuerzaMax: fuerzaMax)
    var marcas: [Double] = []
    var t = 0.0
    while t <= hasta + 1e-9 {
        if p.muestra(t: t, radio: radio(t), tolerancia: 4, fuerza: fuerza(t)) { marcas.append(t) }
        t += 0.01
    }
    return marcas
}
// El dedo cae (14 → 20 en los primeros 0,2 s), se queda, y aprieta a 28 entre 1,0 s y 1,1 s.
let cae: (Double) -> Double = { t in t < 0.2 ? 14 + 30 * t : 20 }
let m1 = apreton { t in t >= 1.0 && t < 1.1 ? 28 : cae(t) }
revisa(m1.count == 1 && cerca(m1[0], 1.08, 0.011), "el ancho sube 40 % por 100 ms: un marcador, a los 80 ms de apretar")
revisa(apreton(cae).isEmpty, "el dedo que se asienta al caer no marca")
revisa(apreton { t in t >= 1.0 && t < 1.1 ? 22 : cae(t) }.isEmpty, "un temblor de 10 % no marca")
revisa(apreton { t in t >= 1.0 && t < 1.05 ? 28 : cae(t) }.isEmpty, "un pico de 50 ms no marca")
revisa(apreton { t in t >= 1.0 ? 28 : cae(t) }.count == 1, "sostener fuerte deja un solo marcador")
let m2 = apreton { t in (t >= 0.8 && t < 1.0) || (t >= 1.5 && t < 1.7) ? 28 : cae(t) }
revisa(m2.count == 2, "aflojar y volver a apretar deja otro marcador (vale el último)")
revisa(apreton({ _ in 20 }, fuerzaMax: 6.67, fuerza: { t in t >= 1 && t < 1.2 ? 4 : 1 }).count == 1, "con 3D Touch, la fuerza sostenida marca")

// El dedo se queda quieto: iOS no manda más muestras y la vista revisa a los 80 ms.
var quieto = O.Presion()
_ = quieto.muestra(t: 0.1, radio: 20, tolerancia: 4)
revisa(!quieto.muestra(t: 1.0, radio: 28, tolerancia: 4), "al empezar a apretar todavía no marca")
revisa(!quieto.revisar(t: 1.05) && quieto.revisar(t: 1.08) && !quieto.revisar(t: 1.2), "a los 80 ms marca una sola vez, aunque no lleguen muestras")
revisa(cerca(O.marcaEnToma(2.4), 2.4) && O.marcaEnToma(-0.1) == 0 && O.marcaEnToma(9) == 5, "la marca queda dentro de la toma")

// MARK: - Los botones de volumen

revisa(O.volumen(.foto, apretado: true, grabandoCon: nil) == .disparar && O.volumen(.foto, apretado: false, grabandoCon: nil) == .nada, "en Foto el volumen dispara al apretar, no al soltar")
revisa(O.volumen(.video, apretado: true, grabandoCon: nil) == .disparar, "en Video el volumen empieza o para")
revisa(O.volumen(.moments, apretado: true, grabandoCon: nil) == .apretar, "en Moments, apretar el volumen graba")
revisa(O.volumen(.moments, apretado: false, grabandoCon: .volumen) == .soltar, "y soltarlo para")
revisa(O.volumen(.moments, apretado: true, grabandoCon: .dedo) == .marcar, "volumen durante la grabación con el dedo: marca")
revisa(O.volumen(.moments, apretado: false, grabandoCon: .dedo) == .nada, "soltar ese volumen no para lo que sostiene el dedo")
revisa(O.volumen(.moments, apretado: true, grabandoCon: .volumen) == .nada, "el otro volumen mientras graba con uno: nada")
revisa(O.volumen(.moments, apretado: false, grabandoCon: nil) == .nada, "soltar sin grabar: nada")

// MARK: - La goma y la háptica

revisa(O.escala(apretado: false, marcando: false) == 1 && O.escala(apretado: true, marcando: false) == 0.92, "al apretar se aplasta 8 %")
revisa(O.escala(apretado: true, marcando: true) < O.escala(apretado: true, marcando: false), "al marcar se aplasta un poco más")
revisa(O.resorteAmortiguacion < 0.7, "el resorte rebota (amortiguación baja, se siente de goma)")
let ls = O.latidos()
revisa(!ls.isEmpty && ls.first!.t == 0 && ls.last!.t < 5, "el latido va de 0 a 5 s")
revisa(zip(ls, ls.dropFirst()).allSatisfy { $1.intensidad >= $0.intensidad }, "el latido sube")
let pasos = zip(ls, ls.dropFirst()).map { $1.t - $0.t }
revisa(pasos.first! > pasos.last! && pasos.allSatisfy { $0 > 0.15 }, "y va cada vez más seguido")
revisa(O.zumbido(0) < O.zumbido(5) && O.zumbido(9) == O.zumbido(5), "el zumbido sube y se queda en los 5 s")
revisa(O.brilloPunto(0) >= 0.55 && O.brilloPunto(0.25) <= 1.0001, "el punto late entre 0,55 y 1")
revisa(O.palabra(grabando: false) == "MANTÉN" && O.palabra(grabando: true) == "SUELTA", "la cara dice qué hacer")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
