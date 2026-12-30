import Foundation

// Prueba de ImagenCineReglas (la imagen de cine del 3D de Body y de Health; Juan, 30-dic-2026). Sin pantalla: el nivel de cada
// aparato, lo que lleva cada lugar en cada nivel y las imágenes que se dibujan por código.
var fallas = 0
func vale(_ si: Bool, _ que: String) { print(si ? "✓ \(que)" : "✗ \(que)"); if !si { fallas += 1 } }
typealias R = ImagenCineReglas

// El nivel de fábrica.
vale(R.deFabrica(memoria: 7.5, nucleos: 6) == .alto, "8 GB y 6 núcleos: alto")
vale(R.deFabrica(memoria: 5.6, nucleos: 6) == .alto, "un teléfono de 6 GB (dice 5,6): alto")
vale(R.deFabrica(memoria: 5.6, nucleos: 4) == .medio, "6 GB con pocos núcleos: medio")
vale(R.deFabrica(memoria: 3.7, nucleos: 6) == .medio, "un teléfono de 4 GB (dice 3,7): medio")
vale(R.deFabrica(memoria: 2.8, nucleos: 6) == .bajo, "un teléfono de 3 GB: bajo")
vale(R.deFabrica(memoria: .nan, nucleos: 6) == .bajo && R.deFabrica(memoria: -1, nucleos: 6) == .bajo && R.deFabrica(memoria: 8, nucleos: 0) == .bajo, "con datos rotos, bajo")

// Baja sola con ahorro de batería o con calor, y nunca sube.
func nivel(_ m: Double, ahorro: Bool = false, calor: Int = 0) -> ImagenCineNivel { R.nivel(ImagenCineAparato(memoria: m, nucleos: 6, ahorro: ahorro, calor: calor)) }
vale(nivel(8) == .alto && nivel(8, calor: 1) == .alto, "normal o tibio: el de fábrica")
vale(nivel(8, ahorro: true) == .medio, "con ahorro de batería baja un escalón")
vale(nivel(8, calor: 2) == .medio, "caliente (serio) baja un escalón")
vale(nivel(8, ahorro: true, calor: 2) == .bajo, "ahorro y caliente: dos escalones")
vale(nivel(8, calor: 3) == .bajo && nivel(8, calor: 9) == .bajo, "calor crítico: al más bajo")
vale(nivel(3.7, ahorro: true) == .bajo && nivel(2.8, ahorro: true, calor: 2) == .bajo, "nunca baja de bajo")
vale(ImagenCineNivel.allCases.allSatisfy { n in [false, true].allSatisfy { a in (0...3).allSatisfy { c in R.nivel(ImagenCineAparato(memoria: n == .alto ? 8 : n == .medio ? 4 : 2, nucleos: 6, ahorro: a, calor: c)) <= n } } },
     "ningún estado sube por encima del nivel de fábrica")

// La receta: lo mismo en todos los lugares, con lo que cada lugar no puede llevar.
for l in ImagenCineLugar.allCases {
    for n in ImagenCineNivel.allCases {
        for quieto in [false, true] {
            let r = R.receta(l, n, quieto: quieto), donde = "\(l) \(n)\(quieto ? " quieto" : "")"
            // Decisión 247 del Hub: en Health la luz principal y su plantilla nunca caen en el cuerpo.
            if l.silueta && r.alCuerpo { vale(false, "\(donde): en Health la luz principal no toca el cuerpo") }
            if l.silueta && r.exposicion > 0 { vale(false, "\(donde): en Health no se aclara la silueta") }
            if quieto && (r.movimiento != 0 || r.brisa) { vale(false, "\(donde): con «Reducir movimiento» no hay desenfoque por movimiento ni brisa") }
            // Sobre la página o la cámara (cubos chicos y coach) nada de lo que SceneKit dibuja sobre negro: se vio en el simulador.
            if !l.escenario && (r.hdr || r.brillo != 0 || r.neblina || r.vineta != 0 || r.oclusion != 0 || r.movimiento != 0 || r.temporal) { vale(false, "\(donde): sin escenario no hay HDR, brillo, neblina, viñeta, oclusión, desenfoque ni suavizado en el tiempo") }
            if n == .bajo && (r.sombra || r.plantilla != nil || r.brillo != 0 || r.oclusion != 0 || r.temporal || r.movimiento != 0) { vale(false, "\(donde): el nivel bajo va sin lo caro") }
            if !(r.hdr == l.escenario && r.ambiente > 0 && r.contacto > 0) { vale(false, "\(donde): cielo y sombra de contacto van en todos los niveles; HDR, donde hay fondo propio") }
            if r.plantilla == nil && (r.brisa || r.plantillaFuerza != 0) { vale(false, "\(donde): sin plantilla no hay brisa") }
            if r.principal == 0 && (r.sombra || r.plantilla != nil) { vale(false, "\(donde): sin luz principal no hay sombra ni plantilla") }
            // Juan: «nada oscuro». El papel del escenario va claro, y sobre un cuerpo la luz principal no quema: llena el cielo.
            if r.papel < 0.85 || r.piso < 0.7 || r.papel * r.piso > 1 || r.fondo < 0 || r.fondo > 0.3 { vale(false, "\(donde): el piso y la pared van claros") }
            if r.alCuerpo && (r.principal > 0.1 || r.ambiente < 1) { vale(false, "\(donde): sobre un cuerpo llena el cielo y la principal solo da la forma") }
            if r.vineta > 0.2 { vale(false, "\(donde): la viñeta apenas se nota") }
            if r.plantillaFuerza > 0.85 || (r.alCuerpo && r.plantillaFuerza > 0.25) { vale(false, "\(donde): la plantilla va suave, y más suave sobre un cuerpo") }
        }
    }
}
vale(fallas == 0, "las 24 recetas respetan a Health, a «Reducir movimiento», al fondo transparente y al nivel bajo")
let alto = R.receta(.health, .alto, quieto: false), medio = R.receta(.health, .medio, quieto: false), bajo = R.receta(.health, .bajo, quieto: false)
vale(alto.plantilla == .ventana && alto.sombra && alto.brisa && alto.brillo > 0 && alto.neblina && alto.oclusion > 0 && alto.temporal && alto.movimiento > 0 && alto.relieve > 0,
     "la portada de Health en alto lleva todo: plantilla, sombra, brisa, brillo, neblina, oclusión, suavizado en el tiempo, movimiento y relieve")
vale(medio.plantilla == .ventana && medio.sombra && !medio.brisa && medio.brillo > 0 && medio.oclusion == 0 && !medio.temporal && medio.movimiento == 0, "en medio queda lo que más se nota")
vale(bajo.plantilla == nil && !bajo.sombra && bajo.neblina && bajo.muestras == 2, "en bajo se apaga la plantilla y queda la neblina")
vale(alto.exposicion == bajo.exposicion && alto.puntoBlanco == bajo.puntoBlanco && alto.ambiente == bajo.ambiente && alto.papel == bajo.papel && alto.principal == bajo.principal && alto.calidez == bajo.calidez,
     "al bajar de nivel no cambian la exposición ni las luces: los colores quedan iguales")
vale(alto.sombraMapa > medio.sombraMapa && alto.cielo > medio.cielo && medio.cielo > bajo.cielo, "cada nivel pide menos trabajo que el de arriba")
vale(R.receta(.healthChico, .alto, quieto: false).principal == 0 && R.receta(.healthChico, .alto, quieto: false).plantilla == nil, "los cubos chicos de Health van sin luz principal")
vale(R.receta(.body, .alto, quieto: false).alCuerpo && R.receta(.body, .alto, quieto: false).plantilla == .persiana && R.receta(.coach, .alto, quieto: false).plantilla == .hojas, "en Body y en el coach la plantilla sí cae en el cuerpo")
vale(R.receta(.body, .alto, quieto: true).brisa == false && R.receta(.body, .alto, quieto: true).plantilla == .persiana, "con «Reducir movimiento» la plantilla se queda, quieta")
vale(ImagenCineLugar.health.escenario && ImagenCineLugar.body.escenario && !ImagenCineLugar.coach.escenario && !ImagenCineLugar.healthChico.escenario, "solo la portada de Health y Body pintan su fondo")

// El escenario.
let f = R.foco(.health), g = R.foco(.body)
vale(abs(f.hacia.z + R.paredRadio) < 1e-9 && f.desde.y > 1.5 && f.desde.z > 0, "en Health la luz viene de arriba y de adelante, y apunta a la pared de atrás")
vale(g.hacia.x == 0 && g.hacia.z == 0 && g.hacia.y > 0.5 && g.hacia.y < 0.9, "en Body apunta al pecho")
let cerca = R.neblina(camara: 1.2), lejos = R.neblina(camara: 3.7)
vale(cerca.desde > 1.2 + 0.5 && lejos.desde > 3.7 + 0.5, "la neblina empieza detrás del cuerpo, esté donde esté la cámara")
vale(cerca.hasta - cerca.desde == lejos.hasta - lejos.desde && cerca.hasta > 1.2 + R.paredRadio, "y termina más allá de la pared: la pared queda velada, no borrada")
vale(R.neblina(camara: .nan).desde == 0.9 && R.neblina(camara: -5).desde == 0.9, "con una distancia rota, como si la cámara estuviera en el cuerpo")
let p = R.pared()
vale(p.puntos.count == (R.paredGajos + 1) * 2 * 3 && p.normales.count == p.puntos.count && p.textura.count == (R.paredGajos + 1) * 2 * 2 && p.indices.count == R.paredGajos * 6, "la pared trae sus puntos, normales, textura y triángulos")
func punto(_ i: UInt32) -> SIMD3<Float> { SIMD3(p.puntos[Int(i) * 3], p.puntos[Int(i) * 3 + 1], p.puntos[Int(i) * 3 + 2]) }
func normal(_ i: UInt32) -> SIMD3<Float> { SIMD3(p.normales[Int(i) * 3], p.normales[Int(i) * 3 + 1], p.normales[Int(i) * 3 + 2]) }
var deFrente = true, alCentro = true
for t in stride(from: 0, to: p.indices.count, by: 3) {
    let a = punto(p.indices[t]), b = punto(p.indices[t + 1]), c = punto(p.indices[t + 2]), u = b - a, v = c - a
    let cara = SIMD3<Float>(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x), n = normal(p.indices[t])
    if (cara * n).sum() <= 0 { deFrente = false }
    if (n * a).sum() >= 0 || abs((n * n).sum() - 1) > 1e-4 { alCentro = false }
}
vale(deFrente && alCentro, "la pared se ve por dentro: cada triángulo y cada normal miran al centro")
vale(p.indices.allSatisfy { Int($0) < p.puntos.count / 3 }, "ningún triángulo apunta fuera de la lista")

// El cielo.
let cielo = R.cielo(ancho: 64)
func gris(_ b: [UInt8], _ w: Int, _ i: Int, _ j: Int) -> Int { Int(b[(j * w + i) * 4]) }
vale(cielo.count == 64 * 32 * 4, "el cielo mide 2 de ancho por 1 de alto, en RGBA")
vale(stride(from: 3, to: cielo.count, by: 4).allSatisfy { cielo[$0] == 255 }, "el cielo no tiene huecos")
vale(gris(cielo, 64, 50, 0) > gris(cielo, 64, 50, 15) && gris(cielo, 64, 50, 15) > gris(cielo, 64, 50, 31), "arriba es más claro que el horizonte, y el horizonte más que el piso")
vale(gris(cielo, 64, 19, 10) > gris(cielo, 64, 50, 10) + 30, "a un lado se ve el resplandor de la ventana")
vale((0..<32).allSatisfy { j in (0..<64).allSatisfy { i in let o = (j * 64 + i) * 4; return cielo[o] >= cielo[o + 1] && cielo[o + 1] >= cielo[o + 2] } }, "la luz del cielo es blanca o tibia, nunca azulada ni verdosa")
vale(R.cielo(ancho: 0).count == 8 * 4 * 4 && R.cielo(ancho: 65).count == 64 * 32 * 4, "con un ancho roto o impar sale un cielo entero")

// Las plantillas.
vale(R.pasa(.ventana, x: 0.3, y: 0.2) > 0.99 && R.pasa(.ventana, x: 0.5, y: 0.405) > 0.99, "ventana: por el centro de un cuadro pasa toda la luz")
vale(R.pasa(.ventana, x: 0.4, y: 0.2) < 0.01 && R.pasa(.ventana, x: 0.3, y: 0.31) < 0.01, "ventana: los palillos tapan, a lo alto y a lo ancho")
vale(R.pasa(.ventana, x: 0.05, y: 0.5) == 0 && R.pasa(.ventana, x: 0.5, y: 0.97) == 0, "ventana: afuera de la ventana no pasa luz")
vale(R.pasa(.persiana, x: 0.5, y: 5.5 / 11) > 0.99 && R.pasa(.persiana, x: 0.5, y: 5.0 / 11) < 0.01, "persiana: una tira de luz y una de sombra")
vale(R.pasa(.persiana, x: 0.2, y: 5.5 / 11) == R.pasa(.persiana, x: 0.7, y: 5.5 / 11), "persiana: las tiras van parejas de lado a lado")
let hojas = R.plantilla(.hojas, lado: 96, fuerza: 1), tapado = Double(hojas.filter { $0 < 128 }.count) / Double(hojas.count)
vale(tapado > 0.12 && tapado < 0.6, "hojas: tapan una parte y dejan pasar el resto (\(Int(tapado * 100)) %)")
vale(hojas.contains { $0 > 20 && $0 < 235 }, "hojas: el borde es suave, no recortado")
for q in ImagenCinePlantilla.allCases {
    let nada = R.plantilla(q, lado: 32, fuerza: 0), suave = R.plantilla(q, lado: 32, fuerza: 0.3), toda = R.plantilla(q, lado: 32, fuerza: 1)
    vale(nada.count == 32 * 32 && nada.allSatisfy { $0 == 255 }, "\(q): con fuerza 0 no tapa nada")
    vale(suave.allSatisfy { $0 >= 178 } && suave.contains { $0 < 200 } && suave.contains { $0 == 255 }, "\(q): con fuerza 0,3 su sombra es suave (nunca baja de 70 % de luz)")
    vale(toda.contains { $0 == 0 } && toda.contains { $0 == 255 }, "\(q): con fuerza 1 va de negro a blanco")
    vale(R.plantilla(q, lado: 32, fuerza: .nan).allSatisfy { $0 == 255 } && R.plantilla(q, lado: 32, fuerza: 7) == toda, "\(q): una fuerza rota no la rompe")
    vale((0..<50).allSatisfy { k in let v = R.pasa(q, x: Double(k) / 49, y: Double((k * 7) % 50) / 49); return v >= 0 && v <= 1 } && R.pasa(q, x: .nan, y: 0.5) == 0, "\(q): siempre deja pasar entre nada y todo")
}

// El relieve y la sombra de contacto.
let lado = 32, relieve = R.relieve(lado: lado)
var unidad = true, haciaFuera = true, plano = 0
for o in stride(from: 0, to: relieve.count, by: 4) {
    let x = Double(relieve[o]) / 127.5 - 1, y = Double(relieve[o + 1]) / 127.5 - 1, z = Double(relieve[o + 2]) / 127.5 - 1
    if abs((x * x + y * y + z * z).squareRoot() - 1) > 0.05 { unidad = false }
    if z < 0.5 { haciaFuera = false }
    if abs(x) < 0.02 && abs(y) < 0.02 { plano += 1 }
}
vale(relieve.count == lado * lado * 4 && unidad && haciaFuera, "el relieve es un mapa de normales: cada punto mide 1 y mira hacia afuera")
vale(plano < lado * lado / 2, "el relieve no es liso")
let ancho = R.relieve(lado: 128)
var costura = 0, vecinos = 0
for j in 0..<128 {
    for c in 0..<2 {
        costura = max(costura, abs(Int(ancho[(j * 128) * 4 + c]) - Int(ancho[(j * 128 + 127) * 4 + c])), abs(Int(ancho[j * 4 + c]) - Int(ancho[(127 * 128 + j) * 4 + c])))
        for i in 0..<127 { vecinos = max(vecinos, abs(Int(ancho[(j * 128 + i) * 4 + c]) - Int(ancho[(j * 128 + i + 1) * 4 + c]))) }
    }
}
vale(costura <= vecinos, "el relieve se repite sin costura: de una orilla a la otra cambia como entre dos puntos vecinos")
let mancha = R.mancha(lado: 33)
func alfa(_ i: Int, _ j: Int) -> Int { Int(mancha[(j * 33 + i) * 4 + 3]) }
vale(alfa(16, 16) > 240 && alfa(0, 16) == 0 && alfa(16, 0) == 0 && alfa(0, 0) == 0, "la sombra de contacto es oscura al centro y se deshace en la orilla")
vale(alfa(16, 16) > alfa(8, 16) && alfa(8, 16) > alfa(2, 16), "y se aclara de adentro hacia afuera")
vale(stride(from: 0, to: mancha.count, by: 4).allSatisfy { mancha[$0] == 0 && mancha[$0 + 1] == 0 && mancha[$0 + 2] == 0 }, "es solo sombra: negro con su alfa")

print(fallas == 0 ? "ImagenCine: todo bien" : "ImagenCine: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
