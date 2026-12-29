// Pruebas del Obturador de goma de Moments (Alma/ObturadorReglas.swift; Moments v3, T2, Juan 16-dic-2026): los dos modos (un
// toque graba 5 s solo con su conteo; dejar presionado graba hasta soltar, con 1 s mínimo), el Marcador del Moment al apretar
// más fuerte (el dedo que se aplasta: Juan eligió A) y los botones de volumen.
//   swiftc Moments/MomentsReglas.swift Alma/ObturadorReglas.swift Pruebas/Obturador/main.swift -o /tmp/obturador && /tmp/obturador
// Las corre el robot en cada PR (testflight.yml, «Probar el obturador de Moments»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias O = ObturadorReglas

// MARK: - Los dos modos (Juan, 16-dic-2026: «tenemos dos modos… con un tap, y la presión dejar presionado»)

revisa(O.maximo == 5, "un Moment dura hasta 5 s")
// Toque: arranca solo y graba sus 5 s completos con el conteo 1, 2, 3, 4, 5.
revisa(O.umbralToque == 0.25 && O.esToque(0.2) && !O.esToque(0.25), "soltar antes de 0,25 s es un toque; después, es dejar presionado")
revisa(O.alLevantar(0.1) == .toque && O.alLevantar(0) == .toque && cerca(O.grabado(apretadoDurante: 0.2), 5), "un toque graba sus 5 s completos")
// Dejar presionado: corta al soltar; la presión mínima (1 s) vale solo aquí.
revisa(O.minimo == 1.0 && O.minimo < O.maximo && O.minimo > O.umbralToque, "la presión mínima es 1 s y solo vale al dejar presionado")
revisa(O.alLevantar(0.6) == .completar && cerca(O.grabado(apretadoDurante: 0.6), 1) && cerca(O.grabado(apretadoDurante: 0.99), 1), "dejar presionado 0,6 s: sigue hasta cumplir 1 s")
revisa(O.alLevantar(2) == .cortar && cerca(O.grabado(apretadoDurante: 2), 2), "dejar presionado 2 s: corta al soltar, aunque sea antes de 5 s")
revisa(O.alLevantar(1.0) == .cortar && cerca(O.grabado(apretadoDurante: 1.0), 1), "justo 1 s ya corta")
revisa(cerca(O.grabado(apretadoDurante: 7), 5), "dejar presionado 7 s para en 5")
revisa(O.alLevantar(0.1, por: .cancelado) == .cortar && O.alLevantar(0.6, por: .perdido) == .cortar, "cancelar o perder el dedo no es un toque: corta")
revisa(O.alSoltar(0.6) == .tirar && O.alSoltar(1.0) == .revisar, "cortado por fuerza antes de 1 s, no deja Moment")
// El conteo del toque.
revisa((0 ..< 6).map { O.conteo(Double($0) + 0.5) } == [1, 2, 3, 4, 5, 5] && O.conteo(0) == 1 && O.conteo(0.99) == 1 && O.conteo(1.0) == 2 && O.conteo(-1) == 1,
       "el conteo va 1, 2, 3, 4, 5 y se queda en 5")
revisa(O.fase(apretado: false, segundos: 3) == .suelto, "suelto, nada")
revisa(O.fase(apretado: true, segundos: 0) == .grabando && O.fase(apretado: true, segundos: 4.9) == .grabando, "apretado graba desde el primer instante")
revisa(O.fase(apretado: true, segundos: 5) == .lleno && O.fase(apretado: true, segundos: 6) == .lleno, "a los 5 s para solo aunque el dedo siga")

// MARK: - Toda salida del dedo corta (Juan, 16-dic-2026: «Al momento que solté, siguió contando»)

// La causa, reproducida: la cámara dice «grabando» (isRecording) en cuanto se le pide, antes de grabar de verdad. Mirar eso al
// soltar mandaba el stop a una grabación que no había empezado y la cámara seguía hasta los 5 s. Con la Parada, el stop se
// guarda y sale apenas la cámara avisa que empezó.
var pa = O.Parada()
revisa(!pa.parar(), "sin pedir grabar, soltar no para nada")
pa.grabar()
revisa(!pa.parar(), "soltar mientras la cámara arranca: todavía no hay a quién parar…")
revisa(pa.empezoDeVerdad(), "…y apenas la cámara avisa que empezó, se para (el stop no se pierde)")
pa.termino()
pa.grabar()
revisa(!pa.empezoDeVerdad(), "la cámara empieza y nadie ha soltado: sigue grabando")
revisa(pa.parar(), "soltar con la cámara grabando de verdad: para ya")
pa.termino()
revisa(!pa.parar() && !pa.empezoDeVerdad(), "con el archivo cerrado, ni soltar ni un aviso tardío hacen nada")

// El Moment sostenido: una sola puerta de salida y la pantalla cuenta con el dedo.
var so = O.Sostener()
revisa(so.apretar(.dedo, t: 100) == .grabar && so.mano == .dedo, "apretar graba")
revisa(cerca(so.cuenta(t: 102)!, 2) && cerca(so.cuenta(t: 109)!, 5), "la pantalla cuenta lo que lleva el dedo, hasta 5 s")
revisa(so.apretar(.volumen, t: 101) == .nada, "un segundo apretón mientras graba no hace otro Moment")
revisa(so.salir(.volumen, por: .soltar, t: 101) == .nada && so.mano == .dedo, "soltar el volumen no para lo que sostiene el dedo")
revisa(so.salir(.dedo, por: .soltar, t: 102.5) == .parar(tirar: false), "soltar el dedo corta al instante")
revisa(so.cuenta(t: 103) == nil && so.mano == nil, "y la pantalla deja de contar en ese mismo instante, aunque la cámara tarde")
revisa(so.apretar(.dedo, t: 102.6) == .nada, "mientras la cámara cierra el archivo, otro apretón espera")
revisa(so.salir(.dedo, por: .soltar, t: 102.7) == .nada, "un segundo aviso de soltar no hace nada (una sola vez)")
// La cámara empezó de verdad 0,2 s tarde y paró 1 s tarde: el Moment se corta donde se soltó (2,3 s de toma).
let f1 = so.termino(empezoEn: 100.2)
revisa(!f1.tirar && cerca(f1.corte ?? -1, 2.3) && !f1.lleno, "el Moment se corta donde se soltó, aunque la cámara parara tarde")
revisa(so.estado == .libre, "y todo vuelve a suelto")
for s in [O.Salida.soltar, .cancelado, .perdido] {
    var x = O.Sostener()
    _ = x.apretar(.dedo, t: 0)
    revisa(x.salir(.dedo, por: s, t: 2) == .parar(tirar: false), "salida «\(s)» del dedo: corta")
}
for s in [O.Salida.vistaSeFue, .appSeFue] {
    var x = O.Sostener()
    _ = x.apretar(.volumen, t: 0)
    revisa(x.salir(nil, por: s, t: 2) == .parar(tirar: false), "«\(s)»: corta lo que sostenga quien sea")
}
var vc = O.Sostener()
_ = vc.apretar(.volumen, t: 0)
revisa(vc.salir(.volumen, por: .cancelado, t: 1.5) == .parar(tirar: false), "iOS cancela el volumen: también corta (antes se quedaba grabando)")
// Dejar presionado y soltar antes de 1 s: sigue grabando hasta cumplir 1 s y corta ahí (no se tira).
var co = O.Sostener()
_ = co.apretar(.dedo, t: 0)
let esp = co.salir(.dedo, por: .soltar, t: 0.6)
if case .esperar(let falta) = esp { revisa(cerca(falta, 0.4), "soltar a los 0,6 s: espera 0,4 s más") } else { revisa(false, "soltar a los 0,6 s: espera (dio \(esp))") }
revisa(co.enCurso && co.mano == nil && cerca(co.cuenta(t: 0.8)!, 0.8), "mientras completa, la pantalla sigue contando y el dedo ya no sostiene")
revisa(co.salir(.dedo, por: .soltar, t: 0.7) == .nada && co.apretar(.dedo, t: 0.7) == .nada, "otro toque mientras completa no hace nada")
if case .esperar = co.cumplio(t: 0.9) { revisa(true, "a los 0,9 s todavía falta") } else { revisa(false, "a los 0,9 s todavía falta") }
revisa(co.cumplio(t: 1.0) == .parar(tirar: false), "a 1 s corta")
let fc = co.termino(empezoEn: 0.1)
revisa(!fc.tirar && cerca(fc.corte ?? -1, 0.9) && !fc.lleno, "y queda el Moment, cortado en el segundo")
var cv = O.Sostener()
_ = cv.apretar(.dedo, t: 0)
_ = cv.salir(.dedo, por: .soltar, t: 0.5)
revisa(cv.salir(nil, por: .appSeFue, t: 0.7) == .parar(tirar: true), "si la app se va mientras completa, corta (y sin 1 s, se tira)")
var cc = O.Sostener()
_ = cc.apretar(.dedo, t: 0)
revisa(cc.salir(.dedo, por: .cancelado, t: 0.6) == .parar(tirar: true) && cc.termino(empezoEn: 0.1).tirar, "iOS cancela antes de 1 s: corta y se tira")

// Un toque: sigue solo hasta sus 5 s; nadie para a la cámara (así tampoco se pierde si la cámara a 240 cuadros arranca).
var tq = O.Sostener()
_ = tq.apretar(.dedo, t: 10)
revisa(tq.salir(.dedo, por: .soltar, t: 10.12) == .toque, "un toque de 0,12 s: corre solo")
revisa(tq.esToque && tq.enCurso && tq.mano == nil && tq.quienMarca == .dedo, "es un toque en curso; el dedo ya no sostiene; un volumen marca")
revisa(cerca(tq.cuenta(t: 12.5)!, 2.5) && O.conteo(tq.cuenta(t: 12.5)!) == 3 && O.conteo(tq.cuenta(t: 20)!) == 5, "la pantalla cuenta 1, 2, 3, 4, 5")
revisa(tq.salir(.dedo, por: .soltar, t: 11) == .nada && tq.salir(.dedo, por: .cancelado, t: 11) == .nada && tq.salir(.volumen, por: .soltar, t: 11) == .nada,
       "soltar o cancelar otra vez no corta el toque")
revisa(tq.apretar(.dedo, t: 11) == .nada, "otro toque mientras corre no empieza otro Moment")
let ft = tq.termino(empezoEn: 10.3)
revisa(ft.lleno && !ft.tirar && ft.corte == nil && tq.estado == .libre, "la cámara para sola a los 5 s: la toma entera, golpe firme")
var tv = O.Sostener()
_ = tv.apretar(.volumen, t: 0)
revisa(tv.salir(.volumen, por: .soltar, t: 0.1) == .toque, "un toque de volumen también graba 5 s")
revisa(O.volumen(.moments, apretado: true, grabandoCon: tv.quienMarca) == .marcar && O.volumen(.moments, apretado: false, grabandoCon: tv.quienMarca) == .nada,
       "con el toque corriendo, otro volumen marca y soltarlo no corta")
revisa(tv.salir(nil, por: .vistaSeFue, t: 3) == .parar(tirar: false), "si la Cámara se va, el toque corta (con 3 s, queda)")
var tc = O.Sostener()
_ = tc.apretar(.dedo, t: 0)
_ = tc.salir(.dedo, por: .soltar, t: 0.1)
revisa(tc.salir(nil, por: .appSeFue, t: 0.5) == .parar(tirar: true), "si la app se va a los 0,5 s del toque, se tira")

// El apretón con la cámara todavía abriendo no se pierde.
var pe = O.Pendiente()
revisa(pe.lista(t: 1) == nil, "sin apretón guardado, nada")
pe.apretar(.dedo, t: 0)
pe.salir(.dedo, por: .soltar)
let pl = pe.lista(t: 0.8)
revisa(pl?.mano == .dedo && pl?.toque == true, "tocó mientras abría: al quedar lista, graba sus 5 s")
revisa(pe.lista(t: 0.9) == nil, "y se cumple una sola vez")
pe.apretar(.volumen, t: 0)
let ps = pe.lista(t: 0.5)
revisa(ps?.mano == .volumen && ps?.toque == false, "sigue apretando al quedar lista: empieza a sostener")
pe.apretar(.dedo, t: 0)
revisa(pe.lista(t: O.esperaLista + 0.1) == nil, "si la cámara tardó demasiado, el apretón viejo no graba solo")
pe.apretar(.dedo, t: 0)
pe.salir(.dedo, por: .cancelado)
revisa(pe.lista(t: 0.5) == nil, "cancelado mientras abría: nada")
pe.apretar(.dedo, t: 0)
pe.salir(nil, por: .vistaSeFue)
revisa(pe.lista(t: 0.5) == nil, "la Cámara se fue mientras abría: nada")
pe.apretar(.dedo, t: 0)
pe.salir(.volumen, por: .soltar)
revisa(pe.lista(t: 0.5)?.toque == false, "soltar el volumen no suelta lo que aprieta el dedo")
var ll = O.Sostener()
_ = ll.apretar(.dedo, t: 0)
let fl = ll.termino(empezoEn: 0.1)
revisa(fl.lleno && !fl.tirar && fl.corte == nil, "a los 5 s la cámara para sola con el dedo encima: golpe firme, la toma entera")
revisa(ll.salir(.dedo, por: .soltar, t: 6) == .nada, "soltar después del tope no hace nada")
revisa(O.esperaParada > 0 && O.esperaParada < 2 && O.reintentosParada >= 1, "si la cámara no cierra, se le vuelve a pedir pronto y la pantalla nunca queda tomada")
revisa(cerca(O.largoUtil(archivo: 4.8, corte: 2.3), 2.3) && cerca(O.largoUtil(archivo: 1.9, corte: 2.3), 1.9) && cerca(O.largoUtil(archivo: 3, corte: nil), 3) && cerca(O.largoUtil(archivo: 3, corte: 0), 3), "lo que sirve: hasta donde se soltó, nunca más que el archivo")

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

// MARK: - Dónde va el obturador y el Momento mágico (Juan, 16-dic-2026)

// Las áreas útiles (ancho × alto en puntos, sin la isla ni la barra de inicio) de los aparatos de hoy.
let iphonesV: [(String, Double, Double)] = [("iPhone SE", 375, 647), ("iPhone 13 mini", 375, 728), ("iPhone 15", 393, 759),
                                             ("iPhone 15 Pro Max", 430, 839)]
let iphonesH: [(String, Double, Double)] = iphonesV.map { ($0.0 + " de lado", $0.2, $0.1 - 21) }
let ipads: [(String, Double, Double)] = [("iPad mini vertical", 744, 1113), ("iPad vertical", 820, 1160), ("iPad Pro 13 vertical", 1032, 1356),
                                         ("iPad mini de lado", 1133, 724), ("iPad de lado", 1180, 800), ("iPad Pro 13 de lado", 1376, 1012)]
revisa(cerca(O.anguloReloj(hora: 4.5), 135) && cerca(O.anguloReloj(hora: 12), 0) && cerca(O.anguloReloj(hora: 3), 90), "las 4:30 de un reloj son 135° desde las 12")
let dm = O.desplazamientoMagico()
revisa(dm.x > 0 && dm.y > 0 && cerca(dm.x, dm.y, 1e-9), "el Momento mágico queda abajo a la derecha, en diagonal exacta (4:30)")
revisa(cerca((dm.x * dm.x + dm.y * dm.y).squareRoot(), O.lado / 2 + O.separacionMagico + O.ladoMagico / 2), "pegado al anillo, con su aire")
revisa(O.ladoMagico < O.lado && O.ladoMagico >= 44, "más chico que el obturador, pero se toca bien (44 puntos)")
for (n, w, h) in iphonesV {
    let l = O.lugar(ancho: w, alto: h, aparato: .iphone)
    let ob = O.cajaObturador(l), mg = O.cajaMagico(l)
    // La línea de cómo se usa va abajo de todo, a lo ancho; la perilla del zoom, a la derecha de la fila.
    let linea = O.Caja(x: w / 2, y: h - 8 - O.lineaAbajo / 2, ancho: w, alto: O.lineaAbajo)
    let zoom = O.Caja(x: w - 22 - 40, y: l.y, ancho: 80, alto: 101)
    revisa(l.lado == .abajoAlCentro && cerca(l.x, w / 2) && cerca(l.y / h, O.alturaVertical, 0.03) && l.y / h > 2.0 / 3 - 0.03,
           "\(n) vertical: al centro, en el tercio de abajo (\(Int(l.y)) de \(Int(h)))")
    revisa(ob.dentro(ancho: w, alto: h) && mg.dentro(ancho: w, alto: h) && ob.separadoRedondo(mg) && !mg.toca(linea) && !mg.toca(zoom) && !ob.toca(linea),
           "\(n) vertical: el obturador y el Momento mágico caben y no tapan nada")
    revisa(ob.minY - 12 > h * 0.6, "\(n) vertical: la imagen se queda con más de la mitad de arriba")
}
for (n, w, h) in iphonesH + ipads {
    let ap: O.Aparato = n.hasPrefix("iPad") ? .ipad : .iphone
    let l = O.lugar(ancho: w, alto: h, aparato: ap)
    let ob = O.cajaObturador(l), mg = O.cajaMagico(l)
    // La columna derecha: debajo de la placa de arriba (con la X) y encima de la última toma (56 + su número).
    let colIzq = w - O.margenDerecho - O.columnaDerecha
    let placa = O.Caja(x: w / 2, y: O.placaArriba / 2, ancho: w, alto: O.placaArriba + 8)
    let ultima = O.Caja(x: colIzq + O.columnaDerecha / 2, y: h - O.ultimaAbajo / 2, ancho: 56, alto: O.ultimaAbajo)
    revisa(l.lado == .derechaAlMedio && abs(l.y - h / 2) <= 0.06 * h && w - l.x < 100, "\(n): en el borde derecho, a media altura (\(Int(l.y)) de \(Int(h)))")
    revisa(ob.minX >= colIzq && mg.maxX <= w - O.margenDerecho && mg.dentro(ancho: w, alto: h), "\(n): el obturador y el Momento mágico caben en la columna")
    revisa(ob.separadoRedondo(mg) && !ob.toca(placa) && !mg.toca(placa) && !ob.toca(ultima) && !mg.toca(ultima), "\(n): no tapan la placa de arriba ni la última toma")
}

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
revisa(O.palabra(grabando: false) == "TOCA" && O.palabra(grabando: true) == "SUELTA", "la cara dice qué hacer")
revisa(O.palabra(grabando: true, toque: true, segundos: 2.4) == "3", "con un toque, la cara muestra el conteo")
revisa(O.instruccion.contains("5 segundos") && O.instruccion.contains("mantén"), "VoiceOver dice los dos modos")

// MARK: - El látex rojo (Juan, 18-dic-2026)

for (n, h) in [("luz", O.Latex.luz), ("medio", O.Latex.medio)] {
    let c = O.Latex.rgb(h)
    revisa(c.r > c.g * 2 && c.r > c.b * 2, "el tono \(n) del látex es rojo")
}
let sum: (UInt32) -> Int = { let c = O.Latex.rgb($0); return c.r + c.g + c.b }
revisa(sum(O.Latex.sombra) < sum(O.Latex.medio) && sum(O.Latex.medio) < sum(O.Latex.luz), "la sombra es más oscura que el medio, y el medio que la luz")
revisa(O.Latex.brillo > 0 && O.Latex.brillo < 0.6 && O.Latex.relieve > 100, "el reflejo es suave y la textura tiene relieve")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
