// Pruebas del Morph de la Cámara (Moments/MorphCamaraReglas.swift; Moments v3, T8, Juan 16-dic-2026): lo que manda la página al
// mantener la Cámara de la Barra del inicio (y lo que no se le cree), el viaje A · «Crece y sube» que Juan eligió en el banco
// (el botón del menú se convierte en el Obturador de goma), que se puede interrumpir, y el fundido con «Reducir movimiento».
//   swiftc Moments/MorphCamaraReglas.swift Pruebas/MorphCamara/main.swift -o /tmp/morph-camara && /tmp/morph-camara
// Las corre el robot en cada PR (testflight.yml, «Probar el Morph de la Cámara»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias R = MorphCamaraReglas
/// El cuadro está justo sobre ese marco (mismo centro y mismo tamaño).
func sobre(_ c: R.Cuadro, _ m: R.Marco) -> Bool { c.x == m.x && c.y == m.y && c.w == m.w && c.h == m.h }
/// Cuánto se ve el icono, la cara del obturador y el círculo entero.
func pinta(_ c: R.Cuadro) -> [Double] { [c.icono, c.cara, c.circulo] }

// El botón de la Cámara en un iPhone de 390 × 844 (lo que manda el Hub) y el Obturador de goma de la Cámara (92 pt).
let boton = R.Marco(x: 195, y: 798, w: 105, h: 44, r: 22)
let obturador = R.Marco(x: 195, y: 700, w: 92, h: 92, r: 46)
func mensaje(_ desde: Any?, tipo: Any? = "moments") -> [String: Any] {
    var d: [String: Any] = ["accion": "camara"]
    if let tipo { d["tipo"] = tipo }
    if let desde { d["desde"] = desde }
    return d
}
let bueno: [String: Any] = ["x": 195, "y": 798.0, "r": 22, "w": 105, "h": 44]
func con(_ k: String, _ v: Any?) -> [String: Any] {
    var d = bueno
    d[k] = v
    return d
}

// MARK: - Lo que manda la página

revisa(R.pedido(["accion": "camara"], principal: true) == .comoSiempre, "un toque ({ accion: camara }) abre la Cámara como siempre")
revisa(R.pedido(mensaje(bueno), principal: true) == .moments(desde: boton), "mantener o deslizar hacia arriba: Moments, con el botón de dónde sale el Morph")
revisa(R.pedido(mensaje(bueno), principal: false) == .comoSiempre, "un marco de adentro (un banco de prueba) no pide Moments ni el Morph")
revisa(R.pedido(mensaje(bueno, tipo: "video"), principal: true) == .comoSiempre && R.pedido(mensaje(bueno, tipo: 5), principal: true) == .comoSiempre,
       "otro tipo, o un tipo que no es texto: como siempre")
revisa(R.pedido(mensaje(nil), principal: true) == .moments(desde: nil), "Moments sin «desde»: abre en Moments, sin Morph")
revisa(R.pedido(mensaje("195,798"), principal: true) == .moments(desde: nil), "un «desde» que no es un objeto: sin Morph")
revisa(R.desde(bueno) == boton, "el botón: su centro, su tamaño y su radio")
revisa(R.desde(con("x", nil)) == nil && R.desde(con("r", nil)) == nil, "si falta un número, no hay Morph")
revisa(R.desde(con("x", "195")) == nil, "un texto no es un número")
revisa(R.desde(con("y", Double.nan)) == nil && R.desde(con("x", Double.infinity)) == nil && R.desde(con("w", -Double.infinity)) == nil,
       "ni «no es un número» ni infinito")
revisa(R.desde(con("w", 0)) == nil && R.desde(con("h", -44)) == nil && R.desde(con("w", 19.9)) == nil, "un botón sin tamaño (o al revés) no es un botón")
revisa(R.desde(con("w", 2000)) == nil && R.desde(con("h", 401)) == nil, "media pantalla no es un botón")
revisa(R.desde(con("r", -1)) == nil, "un radio negativo, tampoco")
revisa(R.desde(con("r", 500))?.r == 22, "el radio nunca pasa de la mitad del botón")
revisa(R.desde(con("w", 20)) != nil && R.desde(con("w", 400)) != nil, "de 20 a 400 pt sí es un botón")
let leidos: [Double?] = [R.numero(3), R.numero(2.5), R.numero(NSNumber(value: 7)), R.numero(nil), R.numero([1]), R.numero("3")]
let esperados: [Double?] = [3, 2.5, 7, nil, nil, nil]
revisa(leidos == esperados, "los números de la página: enteros y con decimales sí; nada, una lista o un texto, no")

revisa(R.cabe(boton, ancho: 390, alto: 844), "el botón del menú cabe en la pantalla")
revisa(!R.cabe(R.Marco(x: 20, y: 798, w: 105, h: 44, r: 22), ancho: 390, alto: 844), "asomado por la izquierda: sin Morph")
revisa(!R.cabe(R.Marco(x: 195, y: 840, w: 105, h: 44, r: 22), ancho: 390, alto: 844), "asomado por abajo: sin Morph")
revisa(!R.cabe(R.Marco(x: 195, y: 5000, w: 105, h: 44, r: 22), ancho: 390, alto: 844) && !R.cabe(R.Marco(x: -300, y: -300, w: 105, h: 44, r: 22), ancho: 390, alto: 844),
       "fuera de la pantalla: sin Morph")
revisa(R.cabe(R.Marco(x: 52, y: 822.5, w: 105, h: 44, r: 22), ancho: 390, alto: 844) && !R.cabe(R.Marco(x: 50, y: 822, w: 105, h: 44, r: 22), ancho: 390, alto: 844),
       "con 1 pt de holgura en la orilla, no más")
revisa(!R.cabe(boton, ancho: 0, alto: 0) && !R.cabe(boton, ancho: Double.nan, alto: 844), "sin pantalla que medir, sin Morph")
revisa(R.sinZoom(1) && R.sinZoom(1.004) && !R.sinZoom(1.3) && !R.sinZoom(0.5) && !R.sinZoom(Double.nan), "solo con la página a su tamaño (sin acercar)")
revisa(R.obturador(x: 149, y: 654, ancho: 92, alto: 92) == obturador, "el marco del obturador: su centro y su radio")
revisa(R.obturador(x: 0, y: 0, ancho: 0, alto: 0) == nil && R.obturador(x: Double.nan, y: 0, ancho: 92, alto: 92) == nil, "un obturador sin medir todavía no es meta")

// MARK: - Los tiempos del banco (A · «Crece y sube»)

let delViaje: [Double] = [R.duracion, R.crece, R.sube, R.hastaCrecer, R.hastaLlegar, R.rebote]
let delBanco: [Double] = [0.62, 1.35, 6, 0.32, 0.86, 1.06]
revisa(delViaje == delBanco, "los números del viaje A del banco: 0,62 s, crece 35 %, sube 6 pt, llega 6 % pasado")
let delFundido: [Double] = [R.iconoSeVa, R.caraDesde, R.camaraEntra]
let delBancoFundido: [Double] = [0.30, 0.5, 0.42]
revisa(delFundido == delBancoFundido, "el icono se va en 0,3 s, la cara llega en la segunda mitad y la Cámara entra en 0,42 s")
let orillas: [Double] = [R.curva.en(0), R.curva.en(1), R.curva.en(-3), R.curva.en(7), R.curva.en(Double.nan)]
let deOrillas: [Double] = [0, 1, 0, 1, 1]
revisa(orillas == deOrillas, "la curva va de 0 a 1 y no se sale")
revisa(cerca(R.curvaCamara.en(0.5), 0.8024, 0.001), "la curva «ease» de la página: a la mitad del tiempo va en 80 %")
revisa(cerca(R.curva.en(0.0615 / 0.62), R.hastaCrecer, 0.01) && cerca(R.curva.en(0.231 / 0.62), R.hastaLlegar, 0.01), "crece en los primeros 0,06 s y llega a los 0,23 s")
var sube = true
var antes = 0.0
for i in 1 ... 200 {
    let v = R.curva.en(Double(i) / 200)
    if v < antes { sube = false }
    antes = v
}
revisa(sube, "la curva nunca retrocede")

// MARK: - El viaje: del botón del menú al obturador

func viaje(_ t: Double, hasta: R.Marco? = obturador) -> R.Cuadro { R.cuadro(t: t, desde: boton, hasta: hasta) }
let sale = viaje(0)
revisa(sobre(sale, boton) && sale.radio == boton.r, "sale siendo el botón del menú: mismo lugar, mismo tamaño, mismo radio")
let blancoConIcono: [Double] = [1, 0, 1]
revisa(pinta(sale) == blancoConIcono && !sale.llego, "sale blanco, con el icono de la Cámara")
revisa(viaje(-2) == sale, "un tiempo negativo es el principio")

// Crece en su lugar: se vuelve círculo y sube 6 pt, sin moverse de lado.
var enSuLugar = true
let holgura: Double = 0.0001
let lado: Double = boton.h * R.crece
for i in 0 ... 12 {
    let c = viaje(Double(i) * 0.005)
    if c.x != boton.x { enSuLugar = false }
    if c.y > boton.y + holgura { enSuLugar = false }
    if c.y < boton.y - R.sube - holgura { enSuLugar = false }
    if c.h < boton.h - holgura { enSuLugar = false }
    if c.h > lado + holgura { enSuLugar = false }
    if c.w > boton.w + holgura { enSuLugar = false }
    if c.w < lado - holgura { enSuLugar = false }
    if c.radio > min(c.w, c.h) / 2 + holgura { enSuLugar = false }
}
revisa(enSuLugar, "primero crece en su lugar: de píldora a círculo, sube hasta 6 pt y no se mueve de lado")
let crecido = viaje(0.0615)
revisa(cerca(crecido.w, lado, 0.5) && cerca(crecido.h, lado, 0.5) && cerca(crecido.y, boton.y - R.sube, 0.2), "a los 0,06 s ya es un círculo de 1,35 veces su alto, 6 pt más arriba")

// Después es un círculo que sube derecho hasta el obturador (la Cámara del menú queda justo debajo de él).
var redondo = true
var derecho = true
var haciaArriba = true
var masAncho: Double = 0
var saltoLugar: Double = 0
var saltoTamano: Double = 0
var previo = sale
for i in 1 ... 1240 {
    let t = Double(i) * 0.0005
    let c = viaje(t)
    if t >= 0.07 {
        if !cerca(c.w, c.h) { redondo = false }
        if !cerca(c.radio, c.w / 2) { redondo = false }
    }
    if c.x != boton.x { derecho = false }
    if c.y > previo.y + holgura { haciaArriba = false }
    if c.y < obturador.y - holgura { haciaArriba = false }
    masAncho = max(masAncho, c.w)
    saltoLugar = max(saltoLugar, abs(c.y - previo.y))
    saltoTamano = max(saltoTamano, abs(c.w - previo.w))
    saltoTamano = max(saltoTamano, abs(c.h - previo.h))
    previo = c
}
revisa(redondo, "desde que despega es un círculo")
revisa(derecho, "con la Cámara justo debajo del obturador, sube derecho (no se mueve de lado)")
revisa(haciaArriba, "siempre hacia arriba, sin pasarse del obturador ni devolverse")
let alLlegar: Double = viaje(0.2).w
let pasadoMinimo: Double = obturador.w * 1.03
let pasadoMaximo: Double = obturador.w * R.rebote + holgura
revisa(masAncho <= boton.w && alLlegar > pasadoMinimo && alLlegar <= pasadoMaximo, "llega un poco pasado de tamaño (hasta 6 %) y se asienta: el rebote")
revisa(saltoLugar < 1.5 && saltoTamano < 0.6, "cada medio milisegundo se mueve menos de 1,5 pt: no hay saltos (ni de lugar ni de tamaño)")
let llegando = viaje(0.25)
revisa(cerca(llegando.x, obturador.x, 1) && cerca(llegando.y, obturador.y, 1) && !llegando.llego, "a los 0,25 s ya está sobre el obturador (a menos de 1 pt), asentándose")

// El icono se va y la cara del obturador aparece en la segunda mitad.
let iconos: [Double] = [viaje(0.30).icono, viaje(0.5).icono]
revisa(cerca(viaje(0.15).icono, 0.5) && iconos == [0, 0], "el icono de la Cámara se va en 0,3 s")
let caraAlFinal: Double = viaje(0.61).cara
revisa(viaje(0.30).cara == 0 && cerca(viaje(0.465).cara, 0.5) && caraAlFinal > 0.96, "la cara del obturador aparece de la mitad al final")
var siempreEntero = true
for i in 0 ... 62 where viaje(Double(i) * 0.01).circulo != 1 { siempreEntero = false }
revisa(siempreEntero, "el círculo que viaja nunca se desvanece")

// Al terminar, el círculo ES el obturador: exactamente encima (la tarea pide ±1 pt).
let fin = viaje(R.duracion)
revisa(sobre(fin, obturador) && fin.radio == obturador.r, "al terminar queda exactamente sobre el obturador")
let obturadorEntero: [Double] = [0, 1, 1]
revisa(pinta(fin) == obturadorEntero && fin.llego, "al terminar ya es el obturador (toda su cara) y avisa que llegó")
let casi = viaje(R.duracion - 0.001)
let caraCasi: Double = casi.cara
revisa(cerca(casi.w, obturador.w, 0.01) && cerca(casi.y, obturador.y, 0.01) && caraCasi > 0.99 && !casi.llego, "un instante antes ya está igual: al quitar el círculo no hay salto")
revisa(viaje(5) == fin && viaje(Double.infinity) == fin && viaje(Double.nan) == fin, "si la app se fue al fondo (o el tiempo es raro), al volver ya llegó: nunca queda a medias")

// MARK: - Interrumpible: el obturador se mueve a medio viaje

let movido = R.Marco(x: 235, y: 670, w: 92, h: 92, r: 46)
let cuanto = hypot(movido.x - obturador.x, movido.y - obturador.y)
var sinSalto = true
for i in 0 ... 124 {
    let t = Double(i) * 0.005
    let uno = viaje(t)
    let otro = viaje(t, hasta: movido)
    let lejos: Double = hypot(uno.x - otro.x, uno.y - otro.y)
    if lejos > cuanto + holgura { sinSalto = false }
}
revisa(sinSalto, "si el obturador se mueve a medio viaje, el círculo nunca salta más de lo que se movió el obturador")
revisa(viaje(0.03, hasta: movido) == viaje(0.03), "mientras crece en su lugar, que el obturador se mueva no lo mueve")
let finMovido = viaje(R.duracion, hasta: movido)
revisa(sobre(finMovido, movido) && finMovido.llego, "y termina exactamente sobre el obturador donde quedó")
let girado = R.Marco(x: 780, y: 195, w: 92, h: 92, r: 46)
let finGirado = R.cuadro(t: R.duracion, desde: R.Marco(x: 48, y: 200, w: 44, h: 44, r: 22), hasta: girado)
revisa(sobre(finGirado, girado) && finGirado.llego, "acostado (el obturador a la derecha) también termina sobre él")
let obturadorChico = R.Marco(x: 195, y: 700, w: 60, h: 60, r: 30)
let chico = R.cuadro(t: R.duracion, desde: boton, hasta: obturadorChico)
revisa(sobre(chico, obturadorChico) && chico.radio == obturadorChico.r, "con otro tamaño de obturador, termina de ese tamaño")

// MARK: - «Reducir movimiento» (o sin obturador a la vista): un fundido sin viaje

revisa(R.viaja(hayObturador: true, reducir: false) && !R.viaja(hayObturador: true, reducir: true) && !R.viaja(hayObturador: false, reducir: false),
       "viaja solo con el obturador a la vista y sin «Reducir movimiento»")
let duraFundido: Double = R.dura(viaja: false)
revisa(R.dura(viaja: true) == R.duracion && duraFundido == R.fundido && duraFundido <= 0.3, "el fundido es corto (0,3 s)")
var quieto = true
for i in 0 ... 40 {
    let c = viaje(Double(i) * 0.01, hasta: nil)
    if !sobre(c, boton) { quieto = false }
    if c.radio != boton.r { quieto = false }
    if c.cara != 0 { quieto = false }
}
revisa(quieto, "sin viaje, el botón no se mueve ni cambia de tamaño")
let seFunde: [Double] = [viaje(0, hasta: nil).circulo, viaje(0.3, hasta: nil).circulo]
revisa(seFunde == [1, 0] && cerca(viaje(0.15, hasta: nil).circulo, 0.5), "se funde en su lugar en 0,3 s")
revisa(!viaje(0.29, hasta: nil).llego && viaje(0.3, hasta: nil).llego && viaje(Double.nan, hasta: nil).llego, "y al terminar el fundido, llegó")
revisa(viaje(0, hasta: nil) == sale, "esperando al obturador, el botón se ve igual que al salir (después puede viajar sin salto)")
revisa(R.esperaMaxima <= 0.3, "el botón espera al obturador un cuarto de segundo como mucho")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
