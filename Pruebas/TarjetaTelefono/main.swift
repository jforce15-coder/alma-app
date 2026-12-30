// Pruebas de «Tu tarjeta en este iPhone» (Alma/TarjetaTelefonoReglas.swift; Hub Decisión 071, enmienda del 22-dic-2026): qué
// se lee con la cámara (y qué no), qué sirve al escribirla, qué se enseña y qué dice Face ID. Solo números de prueba.
//   swiftc Alma/TarjetaTelefonoReglas.swift Alma/TarjetaReglas.swift Alma/TarjetaCampos.swift Alma/SesionesReglas.swift Pruebas/TarjetaTelefono/main.swift -o /tmp/tt && /tmp/tt
// Las corre el robot en cada PR (testflight.yml, «Probar tu tarjeta en este iPhone»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TarjetaTelefonoReglas
let hoy = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 22).date!
let visa = "4242424242424242", amex = "378282246310005", master = "5555555555554444"

// La cámara
do {
    revisa(R.leer(["BANCO DE PRUEBA", "4242 4242 4242 4242", "VALID THRU 07/29", "PERSONA DE PRUEBA"], ahora: hoy) == R.Lectura(numero: visa, vence: "07/29"), "número y vencimiento de una tarjeta")
    revisa(R.leer(["4242 4242 4242 4242 07/29"], ahora: hoy) == R.Lectura(numero: visa, vence: "07/29"), "todo en un renglón")
    revisa(R.leer(["4242\n4242\n4242\n4242", "07/29"], ahora: hoy).numero == visa && R.leer(["4242 4242", "4242 4242"], ahora: hoy).numero == visa, "vertical: el número en varios renglones")
    revisa(R.leer(["3782 822463 10005"], ahora: hoy).numero == amex, "American Express (4 · 6 · 5)")
    revisa(R.leer(["VALID FROM 01/24 THRU 07/29"], ahora: hoy).vence == "07/29" && R.leer(["01/27", "07/2029"], ahora: hoy).vence == "07/29", "con dos fechas, la más lejana")
    for l in ["4242 4242 4242 4243", "Tel. 1800 4242 4242", "0000 0000 0000 0000", "4242 4242 4242", "Cuenta 42424242424242424242"] {
        revisa(R.leer([l], ahora: hoy).numero == nil, "no es una tarjeta: " + l)
    }
    for l in ["11/26", "13/29", "22/12/2028", "07/99", "123"] { revisa(R.leer([l], ahora: hoy).vence == nil, "no es un vencimiento que sirva: " + l) }
    let a = R.Lectura(numero: visa, vence: nil).con(R.Lectura(numero: master, vence: "07/29"))
    revisa(a == R.Lectura(numero: visa, vence: "07/29") && a.completa, "otra mirada completa lo que falta sin cambiar lo que ya se vio")
}

// Escribirla
do {
    revisa(R.agrupar("4242424242424242") == "4242 4242 4242 4242" && R.agrupar("42424") == "4242 4" && R.agrupar("4242") == "4242", "el número en grupos de 4")
    revisa(R.agrupar(amex) == "3782 822463 10005", "American Express en 4 · 6 · 5")
    revisa(R.conBarra("07") == "07" && R.conBarra("072") == "07/2" && R.conBarra("0729") == "07/29" && R.conBarra("7/29") == "07/29" && R.conBarra("07/2029") == "07/29" && R.conBarra("7/") == "7/" && R.conBarra("7/2") == "7/2", "el vencimiento mientras se escribe")
    let t = R.armar(numero: "4242 4242 4242 4242", vence: "07/29", codigo: "123", ahora: hoy)
    revisa(t.tarjeta == TarjetaReglas.Tarjeta(numero: visa, mes: 7, anio: 2029, cvc: "123") && t.no == nil, "bien escrita: lista para guardar")
    revisa(R.armar(numero: "4242 4242 4242 4241", vence: "07/29", codigo: "123", ahora: hoy).no?.contains("número") == true, "número mal: lo dice")
    revisa(R.armar(numero: visa, vence: "", codigo: "123", ahora: hoy).no?.contains("vencimiento") == true && R.armar(numero: visa, vence: "11/26", codigo: "123", ahora: hoy).no?.contains("venció") == true, "sin vencimiento o vencida: lo dice")
    revisa(R.armar(numero: visa, vence: "12/26", codigo: "123", ahora: hoy).tarjeta != nil, "la que vence este mes todavía sirve")
    revisa(R.armar(numero: visa, vence: "07/29", codigo: "1234", ahora: hoy).no?.contains("3 cifras") == true && R.armar(numero: amex, vence: "07/29", codigo: "123", ahora: hoy).no?.contains("4 cifras") == true && R.armar(numero: amex, vence: "07/29", codigo: "1234", ahora: hoy).tarjeta != nil, "el código: 3 cifras, 4 en American Express")
}

// Lo que se enseña y lo que dice Face ID
do {
    let r = R.resumen(TarjetaReglas.Tarjeta(numero: visa, mes: 7, anio: 2029, cvc: "987"), dueno: "ana@prueba.test")
    revisa(r.nombre == "Visa •••• 4242" && r.vence == "07/29" && R.marca(master) == "Mastercard" && R.marca("9999") == nil, "marca, últimos 4 y vencimiento")
    let p = R.paraPagina(r, ahora: hoy), texto = String(describing: p)
    revisa(Set(p.keys) == ["tipo", "hay", "ultimos4", "vencida"] && !texto.contains(visa) && !texto.contains("987") && !texto.contains("Visa") && !texto.contains("07/29") && (p["vencida"] as? Bool) == false, "a la página, solo los últimos 4 y si venció: ni número, ni código, ni marca, ni vencimiento")
    revisa((R.paraPagina(nil)["hay"] as? Bool) == false && R.paraPagina(nil).count == 2, "sin tarjeta: solo que no hay")
    revisa((R.paraPagina(nil, ajena: true)["ajena"] as? Bool) == true && !String(describing: R.paraPagina(nil, ajena: true)).contains("4242") && !texto.contains("ana@"), "de otra cuenta: que es ajena, y nada de ella; el correo tampoco sale")
    let motivo = R.motivo(TarjetaReglas.Permiso(aut: "tja1", sitio: "campero.com", monto: 14, moneda: "USD", hasta: hoy, host: "pagos.campero.com"))
    revisa(motivo == "Llenar tu tarjeta en pagos.campero.com para pagar USD 14.00", "Face ID dice la dirección real, el monto y la moneda, y que solo llena")
    revisa(R.topeHoja + R.topeFaceID + SesionesReglas.topeJS * 3 <= SesionesReglas.topePaso("tarjeta"), "la hoja, Face ID y las tres respuestas de la página caben en el paso")
}

// La hoja «Llenar»: qué enseña y cuándo se puede leer la tarjeta
do {
    let p = { (monto: Double, moneda: String) in TarjetaReglas.Permiso(aut: "tja1", sitio: "campero.com", monto: monto, moneda: moneda, hasta: hoy, host: "pagos.campero.com") }
    let h = R.hoja(p(1240.5, "USD"))
    revisa(h.titulo == "Llenar tu tarjeta" && h.si == "Llenar" && h.no == "No", "el título y los dos botones")
    revisa(h.antes + h.sitio == "pagos.campero.com" && h.sitio == "campero.com" && h.monto == "US$1,240.50", "la dirección real entera, con el sitio que autorizó el Hub resaltado, y su monto")
    let en = { (host: String) in R.hoja(TarjetaReglas.Permiso(aut: "tja1", sitio: "campero.com", monto: 1, moneda: "USD", hasta: hoy, host: host)) }
    revisa(en("campero.com").antes == "" && en("campero.com").sitio == "campero.com" && en("campero.com.pagos.campero.com").antes == "campero.com.pagos." && en("evil.test").sitio == "evil.test", "se resalta el final, donde está el sitio de verdad, y nunca se inventa uno")
    revisa(R.hoja(p(14, "GTQ")).monto == "GTQ 14.00" && h.nota.contains("tocas Pagar"), "otra moneda se nombra; y dice que Pagar lo toca Juan")
    revisa(R.Toque.allCases.filter { R.noLee($0) == nil } == [.llenar], "solo el toque en «Llenar» deja leer la tarjeta: ni «No», ni el tiempo, ni la app fuera de la pantalla")
    revisa(R.marca(.llenar).isEmpty && (R.marca(.no)["juan_no"] as? Bool) == true && R.marca(.no).count == 1, "el «No» se dice como un no de Juan")
    revisa(R.Toque.allCases.filter { (R.marca($0)["no_contesto"] as? Bool) == true && R.marca($0).count == 1 } == [.sinRespuesta, .sinPantalla, .descansa], "lo que nadie contestó, aparte")
    revisa(R.toqueFaceID(status: -128, seCerro: false) == .no && R.toqueFaceID(status: -128, seCerro: true) == .sinRespuesta && R.toqueFaceID(status: -25293, seCerro: false) == .sinRespuesta, "«No llenar» en Face ID también es un no; si se cerró sola o no lo reconoció, nadie contestó")
}

// La hoja en la pantalla: qué toque cuenta, el sí de una sola vez y el descanso después de un «No»
do {
    let permiso = { (sitio: String) in TarjetaReglas.Permiso(aut: "tjaprueba9", sitio: sitio, monto: 14, moneda: "USD", hasta: hoy.addingTimeInterval(600), host: sitio) }
    let campos = [TarjetaReglas.Pista(i: 1, ac: "cc-number"), TarjetaReglas.Pista(i: 2, ac: "cc-exp"), TarjetaReglas.Pista(i: 3, ac: "cc-csc")]
    let caja = "alma.pruebas.hoja"; UserDefaults(suiteName: caja)?.removePersistentDomain(forName: caja)
    let usadas = TarjetaReglas.Usadas(guardado: UserDefaults(suiteName: caja)!)
    let lista = { (sitio: String) in TarjetaReglas.lista(permiso(sitio), campos, usadas: usadas, sirve: true).ficha! }
    let a = { (s: TimeInterval) in hoy.addingTimeInterval(s) }
    let esSi = { (r: R.Pregunta.Respuesta?) -> R.SiLlenar? in if case .si(let s)? = r { return s }; return nil }
    let esNo = { (r: R.Pregunta.Respuesta?) -> R.Toque? in if case .no(let t)? = r { return t }; return nil }
    revisa(R.respiro >= 1 && R.respiro <= 1.2 && R.respiro < R.topeHoja, "el respiro dura de 1 a 1.2 segundos")
    var p = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!
    revisa(p.toca(.llenar, ahora: a(0.3)) == nil && p.toca(.llenar, ahora: a(1.3)) == nil && esSi(p.toca(.llenar, ahora: a(2.5))) != nil, "un toque antes de tiempo no cuenta y empieza el respiro otra vez")
    p = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!
    p.dedo(ahora: a(0.9))
    revisa(p.toca(.llenar, ahora: a(1.5)) == nil, "también si el dedo cayó en otra parte de la hoja")
    p = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!
    p.dedo(ahora: a(1.2))
    revisa(esSi(p.toca(.llenar, ahora: a(1.25))) != nil, "un dedo que baja a tiempo no lo reinicia")
    p = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!
    revisa(p.toca(.no, ahora: a(0.2)) == nil && esNo(p.toca(.no, ahora: a(1.4))) == .no, "el «No» espera lo mismo: tampoco se dice sin querer")
    p = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!
    revisa(esNo(p.toca(.sinRespuesta, ahora: a(0.1))) == .sinRespuesta, "si la app sale, termina en el acto")

    let si = { (en: TimeInterval) -> R.SiLlenar in var q = R.Pregunta(lista("campero.com"), R.Descanso(), ahora: hoy)!; return esSi(q.toca(.llenar, ahora: a(en)))! }
    let uno = si(2)
    revisa(uno.gastar(ahora: a(2.1)) == permiso("campero.com") && uno.gastar(ahora: a(2.2)) == nil, "un sí es para una lectura")
    let tarde = si(2)
    revisa(tarde.gastar(ahora: a(2 + R.SiLlenar.dura)) == nil && tarde.gastar(ahora: a(2.1)) == nil, "y vence en segundos; vencido, no revive")

    var d = R.Descanso()
    d.dijoNo("campero.com", ahora: hoy)
    revisa(R.Pregunta(lista("campero.com"), d, ahora: a(60)) == nil && R.Pregunta(lista("pagos.campero.com"), d, ahora: a(60)) == nil, "después de un «No», la hoja no vuelve a salir para ese sitio ni lo que cuelga de él")
    revisa(R.Pregunta(lista("micampero.com"), d, ahora: a(60)) != nil && R.Pregunta(lista("campero.com"), d, ahora: a(R.Descanso.dura + 1)) != nil, "otro sitio sí; y ese, cuando pasan unos minutos")
    d = R.Descanso(); d.dijoNo("pagos.campero.com", ahora: hoy)
    revisa(R.Pregunta(lista("campero.com"), d, ahora: a(60)) == nil && R.Descanso.dura >= 180 && R.Descanso.dura <= 900, "tampoco con el sitio que lo contiene; son minutos, no el día entero")
}

// El latido: lo único que sale de la tarjeta de este aparato
do {
    let l = { (t: Bool) in SesionesReglas.latido(aparato: "iphone", version: "1", seguro: true, bandeja: 0, vida: .activa, tarjeta: t) }
    let base: Set<String> = ["op", "aparato", "version", "seguro", "bandeja", "estado"]
    revisa(Set(l(false).keys) == base && Set(l(true).keys) == base.union(["tarjeta_local"]) && (l(true)["tarjeta_local"] as? Bool) == true, "el latido solo dice que hay una tarjeta, nunca cuál")
}

// Grabando o duplicando la pantalla
do {
    revisa(R.Paso.allCases.filter { R.tapaGrabando($0) } == [.foto, .confirma, .mano, .codigo], "con la pantalla grabándose se tapa también el paso del código")
    let n = "4242 4242 4242 4242"
    revisa(R.aLaVista(n, paso: .codigo, preguntando: true) == "•••• •••• •••• ••••" && R.aLaVista(n, paso: .codigo, preguntando: false) == n && R.aLaVista(n, paso: .confirma, preguntando: false) == n, "mientras Face ID pregunta, del número solo se ven puntos")
}

// De quién es: solo existe para la cuenta que la agregó
do {
    let firma = { (json: String) in Data(json.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") + ".firma" }
    let ana = R.cuenta(sesion: firma(#"{"p":{"email":"Ana@prueba.test"},"exp":1}"#)), beto = R.cuenta(sesion: firma(#"{"e":"beto@prueba.test"}"#))
    revisa(ana == "ana@prueba.test" && beto == "beto@prueba.test", "la cuenta sale de la sesión firmada")
    revisa(R.cuenta(sesion: nil) == nil && R.cuenta(sesion: "x") == nil && R.cuenta(sesion: "!!!.x") == nil && R.cuenta(sesion: firma("{}")) == nil, "sin sesión legible, no hay cuenta")
    let r = R.resumen(TarjetaReglas.Tarjeta(numero: visa, mes: 7, anio: 2029, cvc: "987"), dueno: "ana@prueba.test")
    revisa(R.deQuien(r, cuenta: ana) == r, "con la cuenta que la agregó, está")
    revisa(R.deQuien(r, cuenta: beto) == nil && R.deQuien(r, cuenta: nil) == nil && R.deQuien(r, cuenta: "") == nil && R.deQuien(nil, cuenta: ana) == nil, "con otra cuenta o sin sesión, no hay tarjeta")
}

// Face ID antes de la foto: cada caso con su frase
do {
    revisa(R.estado(error: nil, tiene: true) == .lista && R.estado(error: -7, tiene: true) == .noActivada && R.estado(error: -5, tiene: true) == .noActivada, "lista o sin activar")
    revisa(R.estado(error: -6, tiene: true) == .sinPermiso && R.estado(error: -6, tiene: false) == .noTiene && R.estado(error: -8, tiene: true) == .bloqueada, "sin permiso para Alma, bloqueada por intentos, o un aparato que no trae")
    let casos: [R.Estado] = [.noActivada, .sinPermiso, .bloqueada]
    revisa(R.falta(.lista, cara: true) == nil && Set(casos.compactMap { R.falta($0, cara: true) }).count == 3, "cada caso dice algo distinto")
    revisa(casos.allSatisfy { R.falta($0, cara: true)?.contains("Face ID") == true && R.falta($0, cara: false)?.contains("Touch ID") == true && R.falta($0, cara: false)?.contains("Face ID") == false }, "dice cara o huella según el aparato")
}

// Los montos: un guardado a la vez y la respuesta manda
do {
    typealias M = R.Montos
    var g = R.Guardado()
    revisa(g.mandar() == nil, "sin montos del Hub no se manda nada")
    g.llegaron(M(dia: 0, mes: 0))
    g.mover(.mes, mas: true)
    let uno = g.mandar()
    revisa(uno == M(dia: 0, mes: 50) && g.mandar() == nil, "un guardado a la vez")
    g.mover(.mes, mas: true)
    revisa(g.mandar() == nil && g.contesto(M(dia: 0, mes: 50), mandado: uno!) && g.delHub == M(dia: 0, mes: 50) && g.montos == M(dia: 0, mes: 100), "la respuesta siempre dice lo que tiene el Hub; si se movió mientras tanto, falta otro")
    let dos = g.mandar()
    revisa(dos == M(dia: 0, mes: 100) && !g.contesto(dos, mandado: dos!) && g.delHub == g.montos, "y se manda otra vez hasta quedar iguales")
    g.mover(.mes, mas: false); g.mover(.mes, mas: true)
    revisa(g.mandar() == nil, "si volvió a lo que tiene el Hub, no se manda")
    g.mover(.dia, mas: true)
    let tres = g.mandar()
    revisa(!g.contesto(nil, mandado: tres!) && g.fallo && g.montos == M(dia: 10, mes: 100) && g.delHub == nil, "si falló, se ve lo elegido y no se sabe qué tiene el Hub")
    g.mover(.dia, mas: false)
    revisa(g.montos == M(dia: 0, mes: 100) && g.mandar() == M(dia: 0, mes: 100), "tras un fallo, volver a lo de antes también se manda")
    _ = g.contesto(nil, mandado: M(dia: 0, mes: 100)); g.mover(.dia, mas: true)
    revisa(g.mandar() == M(dia: 10, mes: 100) && !g.fallo, "«Probar otra vez» lo manda")
    _ = g.contesto(M(dia: 5, mes: 100), mandado: M(dia: 10, mes: 100))
    revisa(g.montos == M(dia: 5, mes: 100), "si el Hub lo ajustó, se ve lo del Hub")
}

// Corregir una cifra sin que el cursor salte
do {
    let e = { (a: String, b: String) in R.trasEscribir(a, b, agrupa: R.agrupar) }
    revisa(e("4242 4242", "422 4242") == "422 4242" && e("422 4242", "4242 4242") == "4242 4242" && e("4242 4242 4", "4242 4242 ") == "4242 4242 ", "borrar o escribir en medio deja el texto como está")
    revisa(e("4242", "42424") == "4242 4" && e("", "4242424242424242") == "4242 4242 4242 4242" && e("42", "4242424242424242") == "4242 4242 4242 4242", "al final o con autollenado, agrupa")
}

// El paso de un campo al otro y los montos
do {
    revisa(R.numeroLleno("4242 4242 4242 4242") && !R.numeroLleno("4242 4242 4242 424") && R.numeroLleno("3782 822463 10005") && !R.numeroLleno("3782 822463 1000"), "el número completo pasa solo al vencimiento")
    revisa(R.venceAlEscribir("7") == "07" && R.venceAlEscribir("1") == "1" && R.venceAlEscribir("0") == "0" && R.venceAlEscribir("072") == "07/2", "el vencimiento con el teclado de números")
    revisa(R.noFrente(numero: visa, vence: "07/29", ahora: hoy) == nil && R.noFrente(numero: visa, vence: "11/26", ahora: hoy) != nil && R.noFrente(numero: "4242", vence: "07/29", ahora: hoy) != nil, "lo de adelante se revisa antes de darle la vuelta")
    typealias M = R.Montos
    revisa(R.mover(M(dia: 0, mes: 0), .dia, mas: true) == M(dia: 10, mes: 50) && R.mover(M(dia: 50, mes: 50), .dia, mas: true) == M(dia: 60, mes: 100), "al subir el día, el mes lo acompaña")
    revisa(R.mover(M(dia: 60, mes: 100), .mes, mas: false) == M(dia: 50, mes: 50) && R.mover(M(dia: 0, mes: 0), .mes, mas: false) == M(dia: 0, mes: 0), "el día nunca pasa del mes ni baja de nada")
    revisa(R.mover(M(dia: 25, mes: 200), .dia, mas: true).dia == 30 && R.mover(M(dia: 25, mes: 200), .dia, mas: false).dia == 20 && R.mover(M(dia: 0, mes: 5000), .mes, mas: true).mes == 5000, "desde un monto que no es redondo y hasta el tope")
    revisa(R.dolares(0) == "Nada" && R.dolares(50) == "US$50" && R.dolares(1000) == "US$1,000" && R.dolares(12.5) == "US$12.50", "cómo se escribe un monto")
    revisa(R.regla(M(dia: 0, mes: 0)).contains("todavía no la usa") && R.regla(M(dia: 0, mes: 200)).hasPrefix("Alma te pregunta antes de preparar cada compra.") && R.regla(M(dia: 60, mes: 200)).hasPrefix("Hasta US$60 al día") && R.regla(M(dia: 60, mes: 200), cara: false).hasSuffix("con tu huella y tú tocas Pagar. Por ahora, solo compras en dólares.") && !R.regla(M(dia: 60, mes: 200)).contains("Alma paga"), "la frase dice hasta cuánto prepara, cuándo pregunta y que paga Juan")
    revisa(R.montos(["dia": 60, "mes": 200.5]) == M(dia: 60, mes: 200.5) && R.montos(["dia": 60]) == nil && R.montos(nil) == nil, "los montos solo salen del Hub: sin ellos, ninguno inventado")
}

print(fallos == 0 ? "Tu tarjeta en este iPhone: todo bien" : "Tu tarjeta en este iPhone: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
