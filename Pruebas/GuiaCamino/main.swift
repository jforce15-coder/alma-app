// Pruebas de la lógica pura de la Guía de camino (Alma/GuiaCaminoReglas.swift). Corren solas, sin iOS:
//   swiftc Alma/GuiaCaminoReglas.swift Alma/GuiaPantallaReglas.swift Alma/Guia3DReglas.swift Alma/MapaOSM.swift Alma/FuenteObjetos.swift \
//     Pruebas/GuiaCamino/main.swift -o /tmp/guia-camino && /tmp/guia-camino
// Las corre el robot en cada PR (testflight.yml, «Probar la Guía de camino»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

// Una calle recta hacia el norte: un paso cada ~111 m (0,001° de latitud).
let p0 = GuiaPunto(lat: 14.000, lng: -90.5), p1 = GuiaPunto(lat: 14.001, lng: -90.5), p2 = GuiaPunto(lat: 14.002, lng: -90.5)
let fin = GuiaPunto(lat: 14.003, lng: -90.5)
let pasos = [GuiaPaso(texto: "Camina al norte.", punto: p0), GuiaPaso(texto: "Sigue recto.", punto: p1), GuiaPaso(texto: "Gira a la derecha.", punto: p2)]
func en(_ lat: Double, _ lng: Double = -90.5) -> GuiaPunto { GuiaPunto(lat: lat, lng: lng) }

do {
    let d = GuiaCaminoReglas.distancia(p0, p1)
    revisa(abs(d - 111) < 2, "0,001° de latitud son unos 111 m (\(Int(d)))")
    revisa(GuiaCaminoReglas.aLaLinea(en(14.0005, -90.4995), [p0, fin]) < 60, "a unos 54 m de la línea")
    let l = GuiaCaminoReglas.decodificar("_p~iF~ps|U_ulLnnqC_mqNvxq`@")
    revisa(l.count == 3 && abs(l[0].lat - 38.5) < 1e-6 && abs(l[0].lng + 120.2) < 1e-6 && abs(l[2].lat - 43.252) < 1e-6, "decodifica la línea de Google (ejemplo oficial)")
    revisa(GuiaCaminoReglas.textoDistancia(124) == "120 m" && GuiaCaminoReglas.textoDistancia(1430) == "1,4 km", "la distancia en la pantalla")
}

do {
    var r = GuiaCaminoReglas(pasos: pasos, fin: fin, modo: "caminando", linea: [])
    revisa(r.ubicacion(en(14.0003), precision: 5) == nil && r.siguiente == 1, "a medio camino no dice nada")
    var r2 = GuiaCaminoReglas(pasos: pasos, fin: fin, modo: "caminando", linea: [])
    revisa(r2.ubicacion(en(14.00095), precision: 5) == .decir(1, "Sigue recto."), "al llegar al punto dice ese paso, justo a tiempo")
    revisa(r2.ubicacion(en(14.00098), precision: 5) == nil, "no lo repite")
    revisa(r2.ubicacion(en(14.0021), precision: 5) == .decir(2, "Gira a la derecha."), "el siguiente en su punto")
    revisa(r2.ubicacion(en(14.00295), precision: 5) == .llegaste, "al final: llegaste")
    revisa(r2.ubicacion(en(14.003), precision: 5) == nil, "llegaste se dice una vez")
}

do {
    var r = GuiaCaminoReglas(pasos: pasos, fin: fin, modo: "caminando", linea: [])
    revisa(r.ubicacion(en(14.002), precision: 5) == .decir(2, "Gira a la derecha."), "si se saltó un punto, dice el último que alcanzó")
    revisa(r.ubicacion(en(14.001), precision: 200) == nil, "un GPS muy malo no cuenta")
}

do {
    var r = GuiaCaminoReglas(pasos: pasos, fin: fin, modo: "caminando", linea: [])
    let fuera = en(14.0005, -90.502)   // ~215 m al oeste
    revisa(r.ubicacion(fuera, precision: 5) == nil && r.ubicacion(fuera, precision: 5) == nil, "dos veces lejos: espera")
    revisa(r.ubicacion(fuera, precision: 5) == .recalcular, "la tercera: otra ruta")
    var c2 = GuiaCaminoReglas(pasos: pasos, fin: GuiaPunto(lat: 14.01, lng: -90.5), modo: "carro", linea: [])
    revisa(c2.ubicacion(en(14.0000), precision: 5) == .decir(1, "Sigue recto."), "en carro el paso sale a ~110 m (umbral 150)")
    let bus = [GuiaPaso(texto: "Toma el bus.", punto: p0), GuiaPaso(texto: "Prepárate para bajarte.", punto: GuiaPunto(lat: 14.01, lng: -90.5), antes: 350)]
    var b = GuiaCaminoReglas(pasos: bus, fin: GuiaPunto(lat: 14.011, lng: -90.5), modo: "bus", linea: [])
    revisa(b.ubicacion(en(14.0072), precision: 5) == .decir(1, "Prepárate para bajarte."), "bajarse del bus se avisa unos 300 m antes")
}

// La pantalla estilo carro (Juan, 20-nov-2026): sin «En media cuadra» (la distancia va en grande), la flecha y lo que falta.
do {
    revisa(GuiaCaminoReglas.textoPantalla("En media cuadra, en la tienda Polo, cruza a la izquierda.") == "En la tienda Polo, cruza a la izquierda.", "la pantalla quita «en media cuadra»")
    revisa(GuiaCaminoReglas.textoPantalla("En una cuadra, gira a la derecha.") == "Gira a la derecha." && GuiaCaminoReglas.textoPantalla("Sigue recto.") == "Sigue recto.", "y «en una cuadra»; lo demás igual")
    revisa(GuiaCaminoReglas.simbolo("izquierda") == "arrow.turn.up.left" && GuiaCaminoReglas.simbolo("") == "arrow.up", "la flecha de cada giro")
    let l = [p0, p1, p2, fin]
    let r = GuiaCaminoReglas.restante(en(14.0015), l)
    revisa(abs(r - 167) < 3, "faltan unos 167 m por el camino (\(Int(r)))")
    revisa(GuiaCaminoReglas.restante(en(14.003), l) < 1, "al final no falta nada")
    let gp = [GuiaPaso(texto: "Camina.", punto: p0, giro: "recto"), GuiaPaso(texto: "En media cuadra, cruza a la izquierda.", punto: p1, antes: 50, giro: "izquierda"), GuiaPaso(texto: "Cruza a la derecha.", punto: p2, giro: "derecha")]
    var g = GuiaCaminoReglas(pasos: gp, fin: fin, modo: "caminando", linea: [])
    revisa(g.proximoGiro == "izquierda" && g.luegoGiro == "derecha", "el próximo giro y el de luego")
    revisa(g.ubicacion(en(14.0006), precision: 5) == .decir(1, "En media cuadra, cruza a la izquierda."), "con anticipación del Hub: se dice a ~50 m del cruce")
    revisa(g.proximoGiro == "derecha" && g.luegoGiro == "llegar", "después: el siguiente y luego llegar")
}

// La pantalla de dos paneles (Juan, 20-nov-2026: «A teléfono, A iPad y B teléfono girado»; luz de rumbo más ancha).
do {
    typealias P = GuiaPantalla
    revisa(P.distribucion(ancho: 390, alto: 844) == .dividido, "teléfono en vertical: A (dividido)")
    revisa(P.distribucion(ancho: 820, alto: 1180) == .dividido, "iPad en vertical: A")
    revisa(P.distribucion(ancho: 844, alto: 390) == .ladoALado, "teléfono girado: B (lado a lado)")
    revisa(P.distribucion(ancho: 1180, alto: 820) == .ladoALado, "iPad acostado: B")
    revisa(P.distribucion(ancho: 500, alto: 320) == .dividido, "una ventana angosta acostada se queda en A")

    revisa(P.apertura >= 80, "la luz de rumbo abre \(Int(P.apertura))° (Juan la pidió más ancha; ≥ 80°)")
    revisa(P.rumbo(verdadero: 12, magnetico: 15) == 12, "usa el rumbo verdadero si lo hay")
    revisa(P.rumbo(verdadero: -1, magnetico: 15) == 15 && P.rumbo(verdadero: -1, magnetico: -1) == nil, "si no, el magnético; sin ninguno, nada")
    revisa(P.diferencia(de: 359, a: 1) == 2 && P.diferencia(de: 1, a: 359) == -2, "de 359° a 1° son 2° (el camino corto)")
    let s = P.suavizar(359, hacia: 1, k: 0.5)
    revisa(abs(s - 360) < 1e-9, "suavizado de 359° hacia 1°: pasa por 360°, no da la vuelta (\(s))")
    var a = 350.0
    for _ in 0..<60 { a = P.suavizar(a, hacia: 10, k: 0.2) }
    revisa(abs(P.normal(a) - 10) < 0.01 && a > 359, "llega a 10° avanzando por el norte (\(a))")
    revisa(P.suavizar(.nan, hacia: 370, k: 0.2) == 10, "sin rumbo anterior, toma el nuevo")
    revisa(P.luzEnPantalla(rumbo: 10, mapa: 350) == 20, "con el mapa girado, la luz se corrige")

    let t = P.tarjeta(faltan: "80 m", proximo: "En la farmacia, gira a la derecha.", luego: "En la iglesia, cruza a la izquierda.", llego: false)
    revisa(t == P.Tarjeta(titulo: "En 80 m", frase: "gira a la derecha en la farmacia", luego: "Luego, a la izquierda en la iglesia"), "la tarjeta del giro con su punto de referencia: \(t)")
    revisa(P.frase("En media cuadra, en la tienda Polo, cruza a la izquierda hacia 6a Calle.") == "cruza a la izquierda en la tienda Polo hacia 6a Calle", "la referencia va pegada al giro, la calle al final")
    revisa(P.frase("Sigue recto hasta la farmacia; ahí cruzas a la izquierda. Yo te aviso.") == "sigue recto hasta la farmacia; ahí cruzas a la izquierda", "el aviso sin «Yo te aviso»")
    revisa(P.frase("Gira a la derecha en 5a Av.") == "gira a la derecha en 5a Av", "sin referencia, como viene")
    revisa(P.tarjeta(faltan: "", proximo: "Toma el bus 101 hacia Centro.", luego: "", llego: false) == P.Tarjeta(titulo: "Ahora", frase: "toma el bus 101 hacia Centro", luego: ""), "sin distancia: «Ahora»; sin luego, nada")
    revisa(P.tarjeta(faltan: "", proximo: "Llegaste a Plaza Berlín", luego: "x", llego: true).titulo == "Llegaste", "al llegar: «Llegaste»")

    revisa(P.velocidad(4.8 / 3.6) == "4,8" && P.velocidad(38 / 3.6) == "38" && P.velocidad(-1) == "0", "la velocidad en km/h")
    revisa(P.ritmo(1000.0 / 750) == "12:30" && P.ritmo(0.1) == nil, "a pie, el ritmo por km")
    revisa(P.medioVisto(hub: "bus", elegido: "metro") == "metro" && P.medioVisto(hub: "bus", elegido: "") == "bus" && P.medioVisto(hub: "x", elegido: "") == "caminando", "el medio del selector (metro va como transporte público)")
}

// A sin hueco, la escena animada y el mapa con la roca al centro (Juan, 21-nov-2026, build 379).
do {
    typealias P = GuiaPantalla
    // iPhone 15 Pro Max vertical: 932 de alto, área segura arriba 59, tarjeta del giro ~100.
    let c = P.cortesA(alto: 932, arriba: 59, tarjeta: 100)
    revisa(c.tarjetaY <= 59 + 8, "A: la tarjeta del giro va pegada al área segura (y = \(Int(c.tarjetaY)))")
    revisa(c.panelY - (c.tarjetaY + 100) <= 12, "A: el panel del medio empieza justo debajo de la tarjeta, sin hueco")
    revisa(abs(c.mapaY - (c.panelY + c.panelAlto)) < 0.5 && abs(c.mapaY + c.mapaAlto - 932) < 0.5, "A: el mapa sigue al panel y llega hasta abajo")
    revisa(c.mapaAlto >= c.panelAlto * 1.4 && c.mapaAlto >= 932 * 0.45, "A: el mapa es la parte grande (\(Int(c.mapaAlto)) contra \(Int(c.panelAlto)))")
    let chico = P.cortesA(alto: 667, arriba: 20, tarjeta: 96)
    revisa(chico.panelY < 140 && chico.panelAlto > 180 && chico.mapaAlto > 270, "A en un iPhone SE: sin hueco y los dos paneles caben")

    revisa(P.paso(medio: "caminando", kmh: 0) == .quieto && P.cadencia(medio: "caminando", kmh: 0) == 0, "a 0 km/h la figura está quieta")
    revisa(P.paso(medio: "caminando", kmh: 5) == .camina && P.paso(medio: "caminando", kmh: 9) == .corre, "a pie: camina por debajo de 7 km/h, corre más rápido")
    revisa(P.cadencia(medio: "caminando", kmh: 9) > P.cadencia(medio: "caminando", kmh: 5), "correr mueve las piernas más rápido que caminar")
    revisa(P.paso(medio: "bici", kmh: 15) == .pedalea && P.cadencia(medio: "bici", kmh: 25) > P.cadencia(medio: "bici", kmh: 10), "en bici pedalea, más rápido con la velocidad")
    revisa(P.paso(medio: "carro", kmh: 40) == .rueda && P.paso(medio: "metro", kmh: 30) == .rueda && P.paso(medio: "bus", kmh: 0.3) == .quieto, "carro, bus y metro: el camino avanza; parados, quietos")
    var an = P.Andar()
    for _ in 0..<30 { an.avanzar(dt: 1.0 / 30, medio: "carro", kmh: 36, suave: false) }
    revisa(abs(an.recorrido - 10) < 0.01 && an.fase == 0, "en carro a 36 km/h el camino avanza 10 m por segundo, sin piernas")
    var pie = P.Andar()
    for _ in 0..<15 { pie.avanzar(dt: 1.0 / 30, medio: "caminando", kmh: 5, suave: false) }
    revisa(pie.fase > 0.4 && pie.fase < 0.6, "caminando, las piernas van a medio ciclo en medio segundo (\(pie.fase))")
    var suave = P.Andar()
    for _ in 0..<30 { suave.avanzar(dt: 1.0 / 30, medio: "caminando", kmh: 5, suave: true) }
    revisa(suave.fase == 0 && suave.recorrido > 0 && suave.recorrido < 0.5, "con Reducir movimiento: sin piernas, solo un avance suave")
    var parado = P.Andar()
    parado.avanzar(dt: 1, medio: "bici", kmh: 0, suave: false)
    revisa(parado.recorrido == 0 && parado.fase == 0, "parado no se mueve nada")
    var salto = P.Andar()
    salto.avanzar(dt: 30, medio: "carro", kmh: 36, suave: false)
    revisa(salto.recorrido <= 2.6, "si la pantalla estuvo pausada, el camino no salta de golpe")
    revisa(P.escenaPausada(activa: false, kmh: 30) && P.escenaPausada(activa: true, kmh: 0) && !P.escenaPausada(activa: true, kmh: 5), "la escena se pausa si no se ve o si todo está quieto (batería)")
    revisa(P.vuelta(-1, 30) == 29 && P.vuelta(31, 30) == 1, "lo que pasa de largo vuelve a aparecer adelante")

    // El mapa de A en ese iPhone: 932 − mapaY de alto; abajo lo tapa la llegada (~140 con el área segura).
    let mw = 430.0, mh = c.mapaAlto
    let b = P.margenMapa(ancho: mw, alto: mh, tapaArriba: 0, tapaAbajo: 140)
    let roca = P.centroCamara(ancho: mw, alto: mh, b)
    revisa(abs(roca.x - mw / 2) < 0.5, "la roca cae en el centro horizontal del mapa (\(roca.x) de \(mw))")
    revisa(roca.y > (mh - 140) / 2 && roca.y < mh - 140 - 40, "la roca va un poco abajo del centro de lo visible, encima de la llegada (\(Int(roca.y)) de \(Int(mh)))")
    revisa(b.arriba >= 0 && b.abajo >= 140, "el margen nunca es negativo y respeta la llegada")
    let bB = P.margenMapa(ancho: 500, alto: 390, tapaArriba: 110, tapaAbajo: 96, derecha: 44)
    let rB = P.centroCamara(ancho: 500, alto: 390, bB)
    revisa(abs(rB.x - 250) < 0.5 && rB.y > 110 && rB.y < 390 - 96, "con muesca a un lado, la roca sigue en el centro del mapa")

    let ruta = [en(14.0), en(14.002, -90.503), en(14.004, -90.499), en(14.001, -90.51)]
    if let k = P.cajaRuta(ruta) {
        revisa(ruta.allSatisfy { $0.lat > k.sur && $0.lat < k.norte && $0.lng > k.oeste && $0.lng < k.este }, "Ver ruta: la caja contiene todos los puntos de la ruta, con margen")
    } else { revisa(false, "Ver ruta: hay caja") }
    revisa(P.cajaRuta([]) == nil, "sin ruta no hay caja")
    revisa(P.volverASeguir >= 5 && P.volverASeguir <= 20, "tras unos segundos sin tocar, vuelve a seguir a la roca")
}

// Lo que sabe Alma en la llamada (Hub #946): «ya llegaste» solo con el GPS, y el próximo paso real.
do {
    let R = GuiaCaminoReglas.self
    let no = R.estadoParaAlma(activa: false, llego: false, destino: "", medio: "", proximo: "", faltan: "", restante: "", minutosFaltan: 0, aviso: "")
    revisa(no["en_curso"] as? Bool == false && no["llego"] == nil, "sin guía: no hay paso ni llegada que decir")
    let va = R.estadoParaAlma(activa: true, llego: false, destino: "Casa", medio: "en bici", proximo: "En la iglesia, cruza a la derecha.", faltan: "80 m", restante: "1,2 km", minutosFaltan: 6, aviso: "")
    revisa(va["llego"] as? Bool == false && va["proximo_paso"] as? String == "En la iglesia, cruza a la derecha." && va["proximo_paso_a"] as? String == "80 m" && va["falta_para_llegar"] as? String == "1,2 km", "en camino: el próximo paso, a cuánto y lo que falta")
    revisa((va["instruccion"] as? String ?? "").contains("NO llegó"), "en camino le dice a Alma que todavía no llegó")
    let ya = R.estadoParaAlma(activa: true, llego: true, destino: "Casa", medio: "", proximo: "", faltan: "", restante: "", minutosFaltan: 0, aviso: "")
    revisa(ya["llego"] as? Bool == true, "llegó solo cuando la app lo marcó")
    revisa(R.avisoEnLlamada("En media cuadra, cruza a la izquierda.", llego: false).contains("«En media cuadra, cruza a la izquierda.»"), "el paso del GPS le llega a Alma tal cual")
    revisa(R.avisoEnLlamada("", llego: true).contains("CONFIRMÓ QUE JUAN LLEGÓ"), "la llegada le llega a Alma confirmada")
    revisa(R.reglasLlamada.contains("skip_turn") && R.reglasLlamada.contains("donde: true"), "las reglas: «...» = skip_turn y «¿voy bien?» = donde")
}

// MARK: - Guía de camino 3D (Juan, 23-nov-2026)

do {
    let G = GuiaPantalla.self
    revisa(G.forma(ancho: 390, alto: 844) == .vertical && G.vistaPorDefecto(.vertical) == .mini, "teléfono vertical: 3D + minimapa por defecto")
    revisa(G.forma(ancho: 844, alto: 390) == .horizontal && G.vistaPorDefecto(.horizontal) == .dividida, "teléfono acostado: Dividida por defecto")
    revisa(G.forma(ancho: 820, alto: 1180) == .grande && G.forma(ancho: 1180, alto: 820) == .grande && G.vistaPorDefecto(.grande) == .dividida, "iPad (de pie o acostado): Dividida por defecto")
    revisa(G.vista(elegida: .mapa, forma: .vertical) == .mapa && G.vista(elegida: nil, forma: .vertical) == .mini, "lo que eliges se respeta; sin elegir, el de por defecto")
    revisa(Set(G.vistasDelSelector(.vertical)) == Set(G.Vista.allCases) && Set(G.vistasDelSelector(.horizontal)).count == 4, "el selector tiene las 4 vistas")
    let dv = G.paneles(.dividida, .vertical, ancho: 400, alto: 800)
    revisa(dv.tres.alto == 440 && dv.mapa.y == 440 && dv.mapa.alto == 360, "Dividida vertical: 3D arriba 55 % y mapa abajo 45 %")
    let dh = G.paneles(.dividida, .horizontal, ancho: 1000, alto: 400)
    revisa(dh.mapa.x == 0 && dh.mapa.ancho == 420 && dh.tres.x == 420 && dh.tres.ancho == 580, "Dividida acostada: mapa a la izquierda 42 % y 3D 58 %")
    let mi = G.paneles(.mini, .vertical, ancho: 400, alto: 800)
    revisa(mi.tres.alto == 800 && mi.mapa == .nada && G.paneles(.mapa, .vertical, ancho: 400, alto: 800).tres == .nada, "3D + minimapa: la 3D entera; Mapa: sin 3D")
    revisa(G.medio3D("metro") == .bus && G.medio3D("caminando") == .pie && G.medio3D("bici") == .bici, "bus y metro van como vehículo grande; a pie, persona")
    revisa(abs(G.desplazamiento(.carro, calle: nil) - 1.65) < 1e-9, "en carro vas al centro de tu carril (1,65 m del eje)")
    revisa(abs(G.desplazamiento(.pie, calle: nil) - (3.3 + 1.75 + 0.55)) < 1e-9, "a pie vas por la acera")
}

// Un cruce: una calle norte-sur (nodos 1-2-3) y otra este-oeste (4-2-5) que se tocan en el nodo 2, en (0, 0).
func via(_ id: Int64, _ nodos: [Int64], _ pts: [P2], _ tags: [String: String]) -> OSMVia { OSMVia(id: id, nodos: nodos, puntos: pts, tags: tags) }
let ns = via(10, [1, 2, 3], [P2(0, -100), P2(0, 0), P2(0, 100)], ["highway": "residential", "name": "Calle Luna"])
let eo = via(11, [4, 2, 5], [P2(-100, 0), P2(0, 0), P2(100, 0)], ["highway": "primary", "lanes": "4", "maxspeed": "50", "cycleway": "lane"])

do {
    let c = Calle.desde(ns)!
    revisa(c.ida == 1 && c.vuelta == 1 && c.aceraDerecha && c.aceraIzquierda && c.maxKmh == 30 && c.nombre == "Calle Luna", "residencial: un carril por sentido, aceras y 30 km/h")
    revisa(abs(c.carril(ida: true, 0) - 1.65) < 1e-9 && abs(c.carril(ida: false, 0) + 1.65) < 1e-9, "la ida va a la derecha del eje y la vuelta a la izquierda")
    let u = Calle.desde(via(1, [1, 2], [P2(0, 0), P2(0, 50)], ["highway": "tertiary", "oneway": "yes", "lanes": "3"]))!
    revisa(u.ida == 3 && u.vuelta == 0, "un solo sentido con 3 carriles: los 3 de ida")
    let r = Calle.desde(via(1, [1, 2], [P2(0, 0), P2(0, 50)], ["highway": "residential", "oneway": "-1", "sidewalk": "right"]))!
    revisa(r.puntos.first == P2(0, 50) && r.nodos == [2, 1] && r.aceraIzquierda && !r.aceraDerecha, "oneway=-1: la vía va al revés del dibujo (y la acera cambia de lado)")
    let a = Calle.desde(eo)!
    revisa(a.ida == 2 && a.vuelta == 2 && a.bici && a.principal && a.maxKmh == 50, "avenida: 4 carriles, ciclovía, 50 km/h")
    let f = Calle.desde(via(1, [1, 2], [P2(0, 0), P2(0, 50)], ["highway": "residential", "lanes": "4", "lanes:forward": "3"]))!
    revisa(f.ida == 3 && f.vuelta == 1, "lanes:forward manda")
    revisa(Calle.numero("50 mph").map { abs($0 - 80.45) < 0.1 } == true && Calle.numero("none") == nil, "maxspeed en mph se pasa a km/h")
    revisa(Calle.desde(via(1, [1, 2], [P2(0, 0), P2(0, 9)], ["highway": "footway"]))?.clase == .peatonal, "una acera suelta es peatonal")
    revisa(Calle.desde(via(1, [1, 2], [P2(0, 0), P2(0, 9)], ["waterway": "river"])) == nil, "lo que no es para andar no entra")
}

do {
    let m = MapaLocal(vias: [ns, eo], edificios: [], real: true)
    revisa(m.cruces.count == 1 && m.cruces[0].punto == P2(0, 0), "dos calles que se cruzan: un cruce")
    let seguidas = MapaLocal(vias: [via(1, [1, 2], [P2(0, 0), P2(0, 50)], ["highway": "residential"]), via(2, [2, 3], [P2(0, 50), P2(0, 90)], ["highway": "residential"])], edificios: [], real: true)
    revisa(seguidas.cruces.isEmpty, "una calle partida en dos vías no es un cruce")
    revisa(seguidas.pistas.contains { $0.tipo == .auto && !$0.siguientes.isEmpty }, "un carril sigue en la vía que continúa")
    let autos = m.pistas.filter { $0.tipo == .auto }, gente = m.pistas.filter { $0.tipo == .peaton }, bicis = m.pistas.filter { $0.tipo == .bici }
    revisa(autos.count == 6 && gente.count == 8 && bicis.count == 2, "pistas: 6 carriles, 8 de acera (dos sentidos por acera) y 2 de ciclovía")
    let idaNS = m.pistas.first { $0.tipo == .auto && $0.calle == 0 && ($0.puntos.last!.y > $0.puntos.first!.y) }!
    revisa(abs(idaNS.puntos[0].x - 1.65) < 1e-6, "yendo al norte, tu carril va a la derecha (al este) del eje")
    let vueltaNS = m.pistas.first { $0.tipo == .auto && $0.calle == 0 && ($0.puntos.last!.y < $0.puntos.first!.y) }!
    revisa(abs(vueltaNS.puntos[0].x + 1.65) < 1e-6, "el carril que baja va del otro lado")
    let alto = 100 - (m.cruces[0].medio + MedidaCalle.acera + 1.2)
    revisa(idaNS.paradas.count == 1 && abs(idaNS.paradas[0].u - alto) < 0.01, "el carro para antes del paso de cebra del cruce")
    let idaEO = m.pistas.first { $0.tipo == .auto && $0.calle == 1 }!
    revisa(idaNS.paradas[0].grupo != idaEO.paradas[0].grupo, "las dos calles del cruce tienen el verde en turnos distintos")
    let c = m.cruces[0]
    var verdes = 0
    for k in 0..<260 { let t = Double(k) * 0.1; if Semaforo.luz(c, grupo: 0, t: t) == .verde && Semaforo.luz(c, grupo: 1, t: t) == .verde { verdes += 1 } }
    revisa(verdes == 0, "nunca hay verde para las dos calles a la vez")
    revisa(m.pistaCercana(P2(1.6, -40), rumbo: .pi / 2, tipo: .auto)?.pista == m.pistas.firstIndex(of: idaNS), "encuentra tu carril por dónde estás y hacia dónde vas")
    revisa(m.pistaCercana(P2(1.6, -40), rumbo: -.pi / 2, tipo: .auto) == nil, "en contra del carril no es tu carril")
    revisa(m.calleCercana(P2(3, 40)) == 0, "la calle más cerca")
}

do {
    // Overpass (out geom): una calle y un edificio de 4 niveles.
    let json = """
    {"elements":[
     {"type":"way","id":7,"nodes":[1,2],"geometry":[{"lat":14.6,"lon":-90.5},{"lat":14.601,"lon":-90.5}],"tags":{"highway":"residential","name":"6a Calle"}},
     {"type":"way","id":8,"nodes":[3,4,5,3],"geometry":[{"lat":14.6,"lon":-90.4999},{"lat":14.6,"lon":-90.4998},{"lat":14.6001,"lon":-90.4998},{"lat":14.6,"lon":-90.4999}],"tags":{"building":"yes","building:levels":"4"}},
     {"type":"node","id":9,"lat":14.6,"lon":-90.5}
    ]}
    """
    let pr = Proyeccion(origen: GuiaPunto(lat: 14.6, lng: -90.5))
    let r = MapaLocal.leer(Data(json.utf8), pr)
    revisa(r?.vias.count == 1 && r?.vias[0].tags["name"] == "6a Calle" && r?.vias[0].nodos == [1, 2], "lee las vías de Overpass con sus nodos y etiquetas")
    revisa(r.map { abs($0.vias[0].puntos[1].y - 110.5) < 1 } == true, "y las pasa a metros")
    revisa(r?.edificios.count == 1 && r?.edificios[0].puntos.count == 3 && abs((r?.edificios[0].alto ?? 0) - 12.8) < 0.01, "los edificios con su planta y su alto (4 niveles)")
    revisa(MapaLocal.leer(Data("no".utf8), pr) == nil, "una respuesta rota no rompe nada")
    // Sin altura ni niveles (Decisión 113 del Hub, versión E): de 12 a 30 m, siempre el mismo; planta chica, hasta 15 m.
    let a1 = Planta.altoSinDato(lat: 14.6, lon: -90.4999, area: 400), a2 = Planta.altoSinDato(lat: 14.6, lon: -90.4999, area: 400)
    revisa(a1 == a2, "el mismo edificio sin dato siempre mide lo mismo (\(a1) m)")
    var altos: [Double] = []
    for i in 0..<300 { altos.append(Planta.altoSinDato(lat: 14.6 + Double(i) * 0.0003, lon: -90.5 - Double(i) * 0.0002, area: 300)) }
    revisa(altos.allSatisfy { $0 >= 12 && $0 <= 30 }, "sin dato, siempre entre 12 y 30 m")
    revisa(Set(altos).count > 20, "y variados (\(Set(altos).count) altos distintos)")
    revisa((0..<300).allSatisfy { Planta.altoSinDato(lat: 14.6 + Double($0) * 0.0003, lon: -90.5, area: 40) <= 15 }, "una planta chica no pasa de 15 m")
    revisa(abs(Planta.area([P2(0, 0), P2(10, 0), P2(10, 5)]) - 25) < 1e-9, "el área de la planta")
    let g = GuiaPunto(lat: 14.61, lng: -90.52), m = pr.metros(g), v = pr.punto(m)
    revisa(abs(v.lat - g.lat) < 1e-9 && abs(v.lng - g.lng) < 1e-9, "metros y lat/lng van y vuelven")
}

do {
    // Sin datos: una calle genérica sobre la ruta, con cruces cada 110 m.
    let m = MapaLocal.generico(ruta: [P2(0, 0), P2(0, 300)])
    revisa(!m.real && m.cruces.count == 3 && m.calles.count == 4, "sin datos: la calle de la ruta y 3 que la cruzan")
    revisa(m.pistas.contains { $0.tipo == .auto } && m.pistas.contains { $0.tipo == .peaton }, "la genérica también tiene carriles y aceras")
}

do {
    // La simulación sobre un barrio de cuadrícula (3 x 3 calles cada 110 m).
    var vias: [OSMVia] = [], id: Int64 = 100
    func n(_ i: Int, _ j: Int) -> Int64 { Int64(i * 10 + j + 1) }
    for i in 0..<3 {
        id += 1; vias.append(via(id, (0..<3).map { n(i, $0) }, (0..<3).map { P2(Double(i) * 110, Double($0) * 110) }, ["highway": i == 1 ? "primary" : "residential", "lanes": i == 1 ? "4" : "2"]))
        id += 1; vias.append(via(id, (0..<3).map { n($0, i) }, (0..<3).map { P2(Double($0) * 110, Double(i) * 110) }, ["highway": "residential"]))
    }
    let m = MapaLocal(vias: vias, edificios: [], real: true)
    revisa(m.cruces.count == 5, "la cuadrícula tiene 5 cruces (las 4 esquinas de afuera son curvas, no cruces)")
    let sim = FuenteSimulada(mapa: m)
    revisa(sim.agentes.contains { $0.tipo == .carro } && sim.agentes.contains { $0.tipo == .persona }, "hay carros y personas")
    let antes = sim.agentes
    sim.avanzar(dt: 0.1, t: 0.1, yo: nil)
    var enSentido = true
    for (a, b) in zip(antes, sim.agentes) where a.tipo == .carro && a.pista == b.pista { if b.u < a.u - 1e-9 { enSentido = false } }
    revisa(enSentido, "los carros avanzan en el sentido de su carril (nunca para atrás)")
    sim.calentar(segundos: 90)
    var enCarril = true, gentePorAcera = true, carrosPorCalle = true
    for a in sim.agentes {
        let p = m.pistas[a.pista], lugar = sim.lugar(a)
        if p.proyectar(lugar).d > 0.01 { enCarril = false }
        switch a.tipo {
        case .carro, .camion: if p.tipo != .auto { carrosPorCalle = false }
        case .persona:
            if p.tipo != .peaton { gentePorAcera = false }
            // En la calzada solo si está cruzando (cerca de un cruce).
            for c in m.calles where c.clase == .autos {
                let d = Pista(tipo: .auto, calle: 0, puntos: c.puntos, maxMs: 0).proyectar(lugar).d
                if d < c.medio - 0.05, !m.cruces.contains(where: { $0.punto.dist(lugar) < $0.medio + MedidaCalle.acera + 2.5 }) { gentePorAcera = false }
            }
        case .bici: break
        }
    }
    revisa(enCarril, "después de 90 s todos siguen sobre su pista")
    revisa(carrosPorCalle, "los carros y camiones solo van por carriles")
    revisa(gentePorAcera, "las personas solo van por las aceras y los pasos de cebra")
    let f: FuenteObjetos = sim
    let yo = YoEnMapa(x: 110, y: 55, rumbo: .pi / 2, v: 0, pista: nil, u: 0, largo: 4.6)
    let vistos = f.objetos(yo: yo, t: 90, radio: 120)
    revisa(f.lista && f.nombre == "Simulación" && !vistos.isEmpty && vistos.allSatisfy { $0.x * $0.x + $0.y * $0.y < 120 * 120 }, "la fuente da lo que hay alrededor, relativo a ti")
    let cam: FuenteObjetos = FuenteCamara()
    revisa(!cam.lista && cam.objetos(yo: yo, t: 0, radio: 100).isEmpty, "la cámara todavía no da nada (pronto)")
    let r = FuenteSimulada.relativo(P2(5, 10), rumbo: .pi / 2)
    revisa(abs(r.x - 5) < 1e-9 && abs(r.y - 10) < 1e-9, "yendo al norte: lo que está al este queda a tu derecha")
    let r2 = FuenteSimulada.relativo(P2(0, 10), rumbo: 0)
    revisa(abs(r2.x + 10) < 1e-9 && abs(r2.y) < 1e-9, "yendo al este: lo que está al norte queda a tu izquierda")
    let ida = FuenteSimulada.absoluto(FuenteSimulada.relativo(P2(3, -7), rumbo: 0.7), rumbo: 0.7)
    revisa(abs(ida.x - 3) < 1e-9 && abs(ida.y + 7) < 1e-9, "relativo y absoluto van y vuelven")
}

do {
    // Frenar en el rojo: un carro a 40 m de la línea, a 10 m/s, con el rojo fijo.
    let c = Cruce(nodo: 1, punto: P2(0, 0), eje: 0, desfase: 0, medio: 5)
    let rojo = 15.0
    revisa(Semaforo.luz(c, grupo: 0, t: rojo) == .rojo, "en el segundo 15 el grupo 0 tiene rojo")
    let parada = Pista.Parada(u: 50, cruce: 0, grupo: 0)
    var a = FuenteSimulada.Agente(id: 0, pista: 0, u: 10, v: 10, v0: 12, tipo: .carro, largo: 4.6, fase: 0)
    for _ in 0..<600 { a.v = FuenteSimulada.idm(a, lider: nil, paradas: [parada], cruces: [c], t: rojo, dt: 0.05); a.u += a.v * 0.05 }
    revisa(a.v < 0.05 && a.u + a.largo / 2 <= parada.u + 0.5, "con el rojo, el carro frena y se queda antes de la línea")
    var b = FuenteSimulada.Agente(id: 1, pista: 0, u: 10, v: 10, v0: 12, tipo: .carro, largo: 4.6, fase: 0)
    for _ in 0..<200 { b.v = FuenteSimulada.idm(b, lider: nil, paradas: [parada], cruces: [c], t: 2, dt: 0.05); b.u += b.v * 0.05 }
    revisa(b.u > parada.u, "con el verde, pasa")
    var d = FuenteSimulada.Agente(id: 2, pista: 0, u: 0, v: 10, v0: 12, tipo: .carro, largo: 4.6, fase: 0)
    for _ in 0..<400 { d.v = FuenteSimulada.idm(d, lider: (u: 40, v: 0, largo: 4.6), paradas: [], cruces: [], t: 0, dt: 0.05); d.u += d.v * 0.05 }
    revisa(d.u < 40 - 4.6 && d.v < 0.05, "no choca con el carro parado de adelante")
}

do {
    // Tú sobre la ruta.
    let r = RutaLocal([P2(0, 0), P2(0, 100)], desplazamiento: [1.65])
    revisa(abs(r.total - 100) < 1e-6 && abs(r.puntos[0].x - 1.65) < 1e-9, "la ruta corrida a tu carril")
    let p = r.pose(50)
    revisa(abs(p.p.y - 50) < 1e-6 && abs(p.rumbo - .pi / 2) < 1e-9, "a mitad de la ruta, mirando al norte")
    revisa(abs(r.proyectar(P2(4, 30)).s - 30) < 1e-6, "tu ubicación cae en su lugar de la ruta")
    revisa(r.desde(40).count < r.puntos.count && abs(r.desde(40)[0].y - 40) < 1e-6, "el camino azul empieza donde vas")
    var sg = SeguidorRuta()
    sg.gps(s: 0, v: 10, t: 0)
    var t = 0.0
    for _ in 0..<30 { t += 1.0 / 30; sg.avanzar(dt: 1.0 / 30, t: t, total: 100) }
    revisa(abs(sg.s - 10) < 1.5, "entre dos ubicaciones avanzas a tu velocidad (\(String(format: "%.1f", sg.s)) m)")
    let antes = sg.s
    sg.gps(s: 8, v: 10, t: t)
    t += 1.0 / 30; sg.avanzar(dt: 1.0 / 30, t: t, total: 100)
    revisa(abs(sg.s - antes) < 1, "si el GPS dice un poco menos, no brinca para atrás")
    sg.gps(s: 90, v: 0, t: t)
    t += 1.0 / 30; sg.avanzar(dt: 1.0 / 30, t: t, total: 100)
    revisa(abs(sg.s - 90) < 1e-6, "si la ruta cambió (más de 60 m), va directo")
    for _ in 0..<300 { t += 1.0 / 30; sg.avanzar(dt: 1.0 / 30, t: t, total: 100) }
    revisa(sg.v < 0.1 && sg.s <= 100, "quieto, se queda quieto")
}

do {
    // Los techos de los edificios.
    let cuadro = Planta.triangulos([P2(0, 0), P2(10, 0), P2(10, 10), P2(0, 10)])
    revisa(cuadro.count == 6, "un techo cuadrado son 2 triángulos")
    let ele = [P2(0, 0), P2(20, 0), P2(20, 10), P2(10, 10), P2(10, 20), P2(0, 20)]
    let t = Planta.triangulos(ele)
    var area = 0.0
    for k in stride(from: 0, to: t.count, by: 3) {
        let a = ele[t[k]], b = ele[t[k + 1]], c = ele[t[k + 2]]
        area += ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / 2
    }
    revisa(t.count == 12 && abs(area - 300) < 1e-6, "un techo en L: 4 triángulos que cubren sus 300 m² (sin salirse)")
    revisa(Planta.triangulos(ele.reversed()).count == 12, "aunque la planta venga al revés")
}

do {
    // Overpass: zonas, consulta y tope.
    let k = ZonaOSM.clave(GuiaPunto(lat: 14.6049, lng: -90.5151))
    let c = ZonaOSM.caja(k)!
    revisa(c.sur <= 14.6049 && 14.6049 < c.norte && c.oeste <= -90.5151 && -90.5151 < c.este, "la zona contiene el punto")
    revisa(ZonaOSM.cerca(GuiaPunto(lat: 14.6001, lng: -90.5151)).count == 2, "cerca del borde también pide la zona de al lado")
    revisa(ZonaOSM.cerca(GuiaPunto(lat: 14.6049, lng: -90.5151)).count == 1, "en medio de la zona, solo esa")
    revisa(ZonaOSM.consulta(c).contains("out geom") && ZonaOSM.consulta(c).contains("highway") && ZonaOSM.consulta(c).contains("building"), "la consulta pide calles y edificios con su forma")
    revisa(ZonaOSM.vigente(guardado: 0, ahora: 13 * 86400) && !ZonaOSM.vigente(guardado: 0, ahora: 15 * 86400), "lo guardado sirve 14 días")
    var l = LimiteOSM()
    revisa(l.puede(0), "el primer pedido sale")
    l.pedido(0)
    revisa(!l.puede(30), "uno a la vez")
    l.listo(1, codigo: 200)
    revisa(!l.puede(10) && l.puede(16), "al menos 15 s entre pedidos")
    l.pedido(16); l.listo(17, codigo: 429)
    revisa(!l.puede(100) && l.puede(140), "si Overpass está ocupado, 2 minutos de pausa")
    var h = LimiteOSM()
    for i in 0..<20 { h.pedido(Double(i) * 20); h.listo(Double(i) * 20 + 1, codigo: 200) }
    revisa(!h.puede(420) && h.puede(3700), "máximo 20 por hora")
}

do {
    // Guardia Hub #1667: una guía vieja vence y no le manda pasos a una llamada nueva.
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    revisa(!GuiaCaminoReglas.vencida(empezo: t0, ultimoAvance: t0, minutos: 10, ahora: t0.addingTimeInterval(60)), "una guía recién empezada no vence")
    revisa(GuiaCaminoReglas.vencida(empezo: t0, ultimoAvance: t0, minutos: 10, ahora: t0.addingTimeInterval(25 * 60)), "25 min sin avanzar en una guía de 10 min vence")
    revisa(!GuiaCaminoReglas.vencida(empezo: t0, ultimoAvance: t0, minutos: 10, ahora: t0.addingTimeInterval(15 * 60)), "15 min sin avanzar en una de 10 no vence")
    revisa(!GuiaCaminoReglas.vencida(empezo: t0, ultimoAvance: t0, minutos: 40, ahora: t0.addingTimeInterval(35 * 60)), "una de 40 min con 35 min sin avanzar no vence")
    let tarde = t0.addingTimeInterval(130 * 60)
    revisa(GuiaCaminoReglas.vencida(empezo: t0, ultimoAvance: tarde.addingTimeInterval(-60), minutos: 20, ahora: tarde), "2 h 10 min en total en una de 20 min vence aunque avance")
}

print(fallos == 0 ? "Todo bien." : "\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
