// Pruebas de «Alma marca lo que ve en Moments» (Moments/MomentsMarcasReglas.swift; Moments te dice qué grabar, rebanada 2, Juan
// 17-dic-2026: «también debería reconocer objetos visualmente y marcarlos en pantalla»): de lo que encuentra Vision se marcan
// hasta 3 cosas (personas, animales, lo que resalta), con su nombre en español; las marcas siguen a sus cajas sin temblar y caen
// en la pantalla donde está la cosa, con el mismo acomodo de la vista previa.
//   swiftc Moments/MomentsConsejoReglas.swift Moments/MomentsMarcasReglas.swift Pruebas/MomentsMarcas/main.swift -o /tmp/momentsmarcas && /tmp/momentsmarcas
// Las corre el robot en cada PR (testflight.yml, «Probar Alma marca lo que ve en Moments»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias K = MomentsMarcasReglas
func caja(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ t: K.Tipo, _ c: Double = 0.9, _ n: String? = nil) -> K.Caja {
    K.Caja(x: x, y: y, ancho: w, alto: h, tipo: t, confianza: c, nombre: n)
}

// MARK: - 1 · De Vision a la caja (origen arriba a la izquierda)

let v = K.deVision(x: 0.1, y: 0.2, ancho: 0.3, alto: 0.4, tipo: .persona)
revisa(cerca(v.x, 0.1) && cerca(v.y, 0.4) && cerca(v.ancho, 0.3) && cerca(v.alto, 0.4), "una caja de Vision (abajo a la izquierda) pasa a arriba a la izquierda")
let fuera = K.deVision(x: -0.2, y: 0.9, ancho: 0.5, alto: 0.3, tipo: .objeto)
revisa(cerca(fuera.x, 0) && cerca(fuera.y, 0) && cerca(fuera.ancho, 0.3) && cerca(fuera.alto, 0.1), "lo que sale de la imagen se recorta")
revisa(cerca(K.iou(v, v), 1) && K.iou(v, caja(0.6, 0, 0.2, 0.2, .objeto)) == 0, "la misma caja se parece 1; dos lejanas, 0")
revisa(cerca(K.iou(caja(0, 0, 0.2, 0.2, .objeto), caja(0.1, 0, 0.2, 0.2, .objeto)), 1.0 / 3), "dos cajas corridas a la mitad se parecen 1/3")

// MARK: - 2 · Los nombres en español

revisa(K.nombre("candle") == "Vela" && K.nombre("Dog") == "Perro" && K.nombre("Cat") == "Gato", "vela, perro y gato (también con mayúscula, como VNRecognizeAnimalsRequest)")
revisa(K.nombre("sky") == nil && K.nombre("beach") == nil && K.nombre("indoor") == nil, "la escena (cielo, playa, interior) no se nombra")
revisa(K.nombres.values.allSatisfy { !$0.isEmpty && $0.count <= K.maxLetras && $0.first!.isUppercase }, "cada nombre es corto y empieza con mayúscula")
revisa(K.nombreDeLoQueResalta(["candle": 0.8, "flower": 0.6, "sky": 0.95]) == "Vela", "lo que resalta lleva el nombre de más confianza que Alma sabe (el cielo no cuenta)")
revisa(K.nombreDeLoQueResalta(["candle": 0.2]) == nil && K.nombreDeLoQueResalta([:]) == nil, "con poca confianza o sin etiquetas, sin nombre")

// MARK: - 3 · Qué se marca

let escena = [
    caja(0.05, 0.05, 0.3, 0.6, .persona),                // una persona
    caja(0.06, 0.06, 0.29, 0.58, .objeto, 0.8),         // lo que resalta es la misma persona: no se marca dos veces
    caja(0.6, 0.5, 0.2, 0.2, .objeto, 0.7),              // una cosa
    caja(0.5, 0.1, 0.15, 0.15, .animal, 0.8, "Gato"),    // un gato
    caja(0.9, 0.9, 0.05, 0.05, .objeto),                 // muy chica
    caja(0, 0, 0.98, 0.98, .objeto),                     // toda la imagen
    caja(0.3, 0.7, 0.2, 0.2, .objeto, 0.1),              // dudosa
]
let elegidas = K.elegir(escena, nombreResalta: "Vela")
revisa(elegidas.count == 3, "de 7 cajas se marcan 3: sin la repetida, la muy chica, la que llena todo ni la dudosa")
revisa(elegidas.map { $0.tipo } == [.persona, .animal, .objeto], "primero la persona, luego el animal, luego lo que resalta")
revisa(elegidas.map { $0.nombre } == ["Persona", "Gato", "Vela"], "con su nombre: «Persona», el del animal y el de lo que resalta")
let cuatro = (0 ..< 5).map { caja(Double($0) * 0.19, 0.1, 0.15, 0.3, .persona) }
revisa(K.elegir(cuatro).count == K.maximo && K.maximo == 3, "nunca más de 3 marcas")
let dos = K.elegir([caja(0.1, 0.1, 0.2, 0.2, .objeto), caja(0.5, 0.5, 0.35, 0.35, .objeto)], nombreResalta: "Flor")
revisa(dos.first { $0.nombre == "Flor" }?.ancho == 0.35 && dos.filter { $0.nombre != nil }.count == 1, "el nombre de lo que resalta va solo en la caja más grande")
revisa(K.elegir([caja(0.1, 0.1, 0.2, 0.2, .animal)]).first?.nombre == "Animal", "un animal sin nombre dice «Animal»")
revisa(K.elegir([]).isEmpty, "sin cajas, sin marcas")

// MARK: - 4 · Las marcas siguen a sus cajas (sin temblar)

var e = K.Estado()
e = K.seguir(e, nuevas: [caja(0.1, 0.1, 0.2, 0.2, .persona, 0.9, "Persona")], ahora: 10)
revisa(e.marcas.count == 1 && e.marcas[0].id == 1, "la primera marca nace")
e = K.seguir(e, nuevas: [caja(0.2, 0.1, 0.2, 0.2, .persona, 0.9, "Persona")], ahora: 10.5)
revisa(e.marcas.count == 1 && e.marcas[0].id == 1 && cerca(e.marcas[0].caja.x, 0.1 + 0.1 * K.suave), "si la persona se corre, la misma marca se acerca un paso (no salta)")
e = K.seguir(e, nuevas: [caja(0.7, 0.7, 0.2, 0.2, .persona, 0.9, "Persona")], ahora: 11)
revisa(e.marcas.count == 2 && Set(e.marcas.map { $0.id }) == [1, 2], "una caja lejos es otra marca; la vieja se queda un ratito")
e = K.seguir(e, nuevas: [], ahora: 11.4)
revisa(e.marcas.count == 2, "sin verse, la marca vive \(K.vida) s")
e = K.seguir(e, nuevas: [], ahora: 12.3)
revisa(e.marcas.isEmpty, "pasado ese tiempo, se va")
var g = K.seguir(K.Estado(), nuevas: [caja(0.1, 0.1, 0.3, 0.3, .objeto, 0.9, "Vela")], ahora: 1)
g = K.seguir(g, nuevas: [caja(0.11, 0.1, 0.3, 0.3, .objeto)], ahora: 1.5)
revisa(g.marcas.first?.caja.nombre == "Vela", "si Vision no la vuelve a nombrar, la marca guarda su nombre")
g = K.seguir(g, nuevas: [caja(0.11, 0.1, 0.3, 0.3, .persona, 0.9, "Persona")], ahora: 2)
revisa(g.marcas.count == 2 && g.marcas[0].caja.tipo == .persona, "otro tipo en el mismo lugar es otra marca (y la persona va primero)")
var h = K.Estado()
for k in 0 ..< 6 { h = K.seguir(h, nuevas: [caja(Double(k) * 0.16, 0.5, 0.12, 0.12, .objeto)], ahora: 20 + Double(k) * 0.1) }
revisa(h.marcas.count <= K.maximo, "aunque se acumulen, nunca hay más de 3")

// MARK: - 5 · En la pantalla, donde está la cosa

let deCuadro = K.imagenGirada(ancho: 1920, alto: 1080, angulo: 90)
revisa(deCuadro.ancho == 1080 && deCuadro.alto == 1920, "con el teléfono de pie el cuadro acostado se para")
let acostado = K.imagenGirada(ancho: 1920, alto: 1080, angulo: 0)
revisa(acostado.ancho == 1920 && acostado.alto == 1080, "acostado queda igual")
// Vista de 390 × 844 pt con imagen 1080 × 1920: llena por lo alto (844 / 1920) y recorta a los lados.
let enteraP = K.aPantalla(caja(0, 0, 1, 1, .objeto), imagen: (1080, 1920), vista: (390, 844))
let s = 844.0 / 1920
revisa(cerca(enteraP.alto, 844) && cerca(enteraP.ancho, 1080 * s) && cerca(enteraP.x, (390 - 1080 * s) / 2) && cerca(enteraP.y, 0), "la imagen llena la vista y se recorta a los lados (como resizeAspectFill)")
let centro = K.aPantalla(caja(0.4, 0.4, 0.2, 0.2, .objeto), imagen: (1080, 1920), vista: (390, 844))
revisa(cerca(centro.x + centro.ancho / 2, 195) && cerca(centro.y + centro.alto / 2, 422), "lo del centro de la imagen cae en el centro de la pantalla")
revisa(K.aPantalla(caja(0, 0, 1, 1, .objeto), imagen: (0, 0), vista: (390, 844)) == (0, 0, 0, 0), "una imagen sin tamaño no rompe nada")
revisa(K.esquina(ancho: 20, alto: 20) == 10 && K.esquina(ancho: 400, alto: 400) == 28 && cerca(K.esquina(ancho: 100, alto: 200), 20), "las esquinas: un quinto del lado corto, entre 10 y 28 pt")

// MARK: - 6 · Para VoiceOver

let tres = K.seguir(K.Estado(), nuevas: elegidas, ahora: 1).marcas
revisa(K.etiqueta(tres) == "Alma marca: Persona, Gato, Vela", "VoiceOver dice lo que Alma marca")
revisa(K.etiqueta([]) == "" && K.etiqueta(K.seguir(K.Estado(), nuevas: [caja(0.1, 0.1, 0.3, 0.3, .objeto)], ahora: 1).marcas) == "Alma marca algo en la imagen", "sin nombres, lo dice igual")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
