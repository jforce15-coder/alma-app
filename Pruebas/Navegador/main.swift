// Pruebas de la lógica pura del Navegador de Alma en sus modos (Alma/NavegadorReglas.swift) y del bloqueo de rastreadores
// y anuncios (Alma/BloqueoReglas.swift). Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Pruebas/Navegador/main.swift -o /tmp/navegador && /tmp/navegador
// Las corre el robot en cada PR (testflight.yml, «Probar el Navegador de Alma»). El JS de la página se prueba aparte en un
// navegador de verdad: node Pruebas/Navegador/pagina.mjs (ver ese archivo).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = NavegadorReglas

// Rutas del Hub: la misma página con o sin «.html» (2-dic-2026: la app no reconocía su inicio)
do {
    revisa(R.mismaRuta("/alma/inicio.html", "/alma/inicio"), "«/alma/inicio» es el inicio, igual que «/alma/inicio.html»")
    revisa(R.mismaRuta("/alma/inicio.html", "/alma/inicio.html"), "«/alma/inicio.html» sigue siendo el inicio")
    revisa(R.mismaRuta("/health/", "/health") && R.mismaRuta("/health/index.html", "/health"), "Health con o sin «index.html» y con o sin «/»")
    revisa(!R.mismaRuta("/alma/inicio.html", "/alma/index.html") && !R.mismaRuta("/alma/inicio.html", "/alma/inicio2"), "otra página no es el inicio")
    revisa(R.ruta("/") == "/" && R.ruta("") == "/" && R.ruta("/index.html") == "/", "la raíz queda «/»")
    if let u = URL(string: "https://hub.spacioam.com/alma/inicio?x=1") { revisa(R.mismaRuta("/alma/inicio.html", u.path), "con parámetros, la ruta de la dirección es el inicio") }
}

// Pausa de privacidad
do {
    revisa(R.motivo(R.Senales()) == nil, "sin nada sensible, Alma ve")
    revisa(R.motivo(R.Senales(clave: true)) == .clave, "una contraseña a la vista pausa")
    revisa(R.motivo(R.Senales(codigo: true)) == .codigo, "un código de verificación pausa")
    revisa(R.motivo(R.Senales(tarjeta: true)) == .tarjeta, "un dato de tarjeta pausa")
    revisa(R.motivo(R.Senales(clave: true, captcha: true)) == .captcha, "el captcha manda: siempre lo hace Juan")
    revisa(R.pausar(R.Senales(clave: true), liberada: true) == nil, "con «Listo» Alma vuelve a ver la página aunque el campo siga")
    revisa(R.pausar(R.Senales(clave: true, enfocado: true), liberada: true) == .clave, "si Juan vuelve al campo, se pausa otra vez")
    revisa(R.pausar(R.Senales(captcha: true), liberada: true) == .captcha, "«Listo» no salta un captcha a la vista")
    revisa(R.motivo(R.Senales(llave: true)) == .llave, "una llave nueva a la vista pausa")
    revisa(R.pausar(R.Senales(llave: true), liberada: true) == .llave, "«Listo» no libera una llave a la vista")
    revisa(R.motivo(R.Senales(clave: true, captcha: true, llave: true)) == .captcha && R.motivo(R.Senales(clave: true, llave: true)) == .llave, "el captcha va antes que la llave, y la llave antes que la contraseña")
    // La pausa de llaves: quién puede cambiar de página, cuándo se ve y qué pasa si el detector no contesta.
    let llave = R.Senales(llave: true), clave = R.Senales(clave: true)
    for a in ["abrir", "atras"] {
        revisa(!R.corre(a, llave, pausa: .llave, listo: false), "con una llave a la vista, «\(a)» no corre")
        revisa(!R.corre(a, R.Senales(captcha: true, llave: true), pausa: .captcha, listo: false), "ni aunque el motivo de la pausa sea otro")
        revisa(R.corre(a, llave, pausa: .llave, listo: true), "Juan ya la copió («Listo»): «\(a)» corre")
        revisa(R.corre(a, clave, pausa: .clave, listo: false) && R.corre(a, R.Senales(), pausa: nil, listo: false), "con una contraseña o sin pausa, «\(a)» corre como siempre")
    }
    for a in ["leer", "tocar", "escribir", "esperar", "bajar"] {
        revisa(!R.corre(a, llave, pausa: .llave, listo: true) && !R.corre(a, clave, pausa: .clave, listo: false) && R.corre(a, R.Senales(), pausa: nil, listo: false), "«\(a)» corre solo sin pausa")
    }
    revisa(R.corre("bandeja", llave, pausa: .llave, listo: false), "la bandeja es del aparato: corre")
    revisa(!R.sigueListo(antes: R.Senales(), ahora: llave) && R.sigueListo(antes: llave, ahora: llave) && R.sigueListo(antes: llave, ahora: R.Senales())
        && !R.sigueListo(antes: clave, ahora: R.Senales(clave: true, enfocado: true)), "una llave nueva o volver al campo quita el «Listo»")
    let todo: [String: Any] = ["clave": false, "codigo": false, "tarjeta": false, "captcha": false, "llave": true, "enfocado": false, "motivo": "llave"]
    revisa(R.senales(todo) == llave && R.senales(nil) == nil && R.senales([String: Any]()) == nil && R.senales("llave") == nil, "una respuesta rota del detector no es «nada privado»")
    revisa(!R.seVe(nil, liberada: true) && !R.seVe(llave, liberada: true) && !R.seVe(clave, liberada: false) && R.seVe(clave, liberada: true) && R.seVe(R.Senales(), liberada: false), "sin respuesta no hay foto; con una llave, nunca")
    revisa(R.reintentaDetector(["sin_detector": "falta"], intento: 0) && !R.reintentaDetector(["sin_detector": "falta"], intento: R.reintentosDetector)
        && !R.reintentaDetector(["sin_detector": "fallo"], intento: 0) && !R.reintentaDetector(["ok": true], intento: 0) && !R.reintentaDetector(nil, intento: 0), "todavía no cargó: reintenta un momento; falló: lo dice")
    for (que, r) in [("no contestó", nil), ("falló", ["ok": false, "sin_detector": "fallo", "error": "x"]), ("no cargó", ["sin_detector": "falta"])] as [(String, [String: Any]?)] {
        let d = R.donde(r, titulo: "Mi cuenta", url: "https://sitio.example/cuenta")
        revisa(!R.comprobada(r) && d.titulo.isEmpty && d.url.isEmpty, "el detector \(que): el título y la dirección salen vacíos")
    }
    let bien = R.donde(["ok": true], titulo: "Mi cuenta", url: "https://sitio.example/cuenta")
    revisa(bien.titulo == "Mi cuenta" && bien.url == "https://sitio.example/cuenta", "con el detector, el título y la dirección salen como siempre")
    revisa(R.motivo(de: ["te_toca": true, "motivo": "llave"]) == .llave && R.motivo(de: ["te_toca": true]) == .clave && R.motivo(de: ["ok": true]) == nil, "el motivo que cuentan las manos")
    for m in [R.Motivo.clave, .codigo, .tarjeta, .captcha, .llave] {
        revisa(m.aviso.hasPrefix("Te toca a ti"), "el aviso de \(m.rawValue) dice «Te toca a ti»")
        revisa(m.paraAlma.contains("No la ves") && m.paraAlma.contains("nunca le pidas"), "a Alma: no ve y no pide que se lo digan (\(m.rawValue))")
    }
}

// Tarjeta de datos (modo guiado)
do {
    revisa(R.rechazoDato(etiqueta: "Número de reserva", valor: "HM4K2Q") == nil, "un número de reserva va en la tarjeta")
    revisa(R.rechazoDato(etiqueta: "Correo", valor: "reservas@ejemplo.com") == nil, "un correo va en la tarjeta")
    revisa(R.rechazoDato(etiqueta: "Contraseña", valor: "hola123") != nil, "una contraseña nunca")
    revisa(R.rechazoDato(etiqueta: "PIN", valor: "4321") != nil, "un PIN nunca")
    revisa(R.rechazoDato(etiqueta: "Código de verificación", valor: "883201") != nil, "un código de verificación nunca")
    revisa(R.rechazoDato(etiqueta: "Pintura", valor: "Blanco hueso") == nil, "«pin» dentro de otra palabra no cuenta")
    revisa(R.rechazoDato(etiqueta: "Número", valor: "4111 1111 1111 1111") != nil, "un número de tarjeta (Luhn) nunca, aunque la etiqueta no lo diga")
    revisa(R.rechazoDato(etiqueta: "Teléfono", valor: "5555 1234") == nil, "un teléfono corto no parece tarjeta")
    revisa(R.rechazoDato(etiqueta: "Nota", valor: "   ") != nil, "vacío no")
    revisa(R.rechazoDato(etiqueta: "Nota", valor: String(repeating: "a", count: 301)) != nil, "muy largo no")
    var l: [R.Dato] = []
    for i in 1...8 { l = R.agregar(R.Dato(etiqueta: "Dato \(i)", valor: "\(i)"), a: l) }
    revisa(l.count == R.maxDatos && l.first?.etiqueta == "Dato 3" && l.last?.etiqueta == "Dato 8", "como mucho 6 datos: salen los más viejos")
    l = R.agregar(R.Dato(etiqueta: "dato 5", valor: "nuevo"), a: l)
    revisa(l.count == R.maxDatos && l.last?.valor == "nuevo" && l.filter { $0.id == "dato 5" }.count == 1, "la misma etiqueta se reemplaza")
}

// Ritmo humano y tope por sitio (modo control)
do {
    revisa(R.pausa("tocar", azar: 0) == 0.6 && abs(R.pausa("tocar", azar: 1) - 1.5) < 0.001, "tocar espera de 0,6 a 1,5 s")
    revisa(R.pausa("escribir", azar: 0.5) > 0.4 && R.pausa("escribir", azar: 0.5) < 1.1, "escribir espera un poco")
    revisa(R.pausa("leer_pagina", azar: 1) == 0 && R.pausa("senalar", azar: 1) == 0, "leer y señalar no esperan")
    revisa(R.pausa("tocar", azar: 7) == R.pausa("tocar", azar: 1), "el azar fuera de rango se recorta")
    var t = R.Tope(porMinuto: 3, porDia: 5)
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    revisa(t.pedir("www.ejemplo.com", ahora: t0) == nil && t.pedir("ejemplo.com", ahora: t0 + 1) == nil && t.pedir("m.ejemplo.com", ahora: t0 + 2) == nil,
           "tres acciones en el mismo sitio (www y m. cuentan juntos)")
    let espera = t.pedir("ejemplo.com", ahora: t0 + 3)
    revisa(espera != nil && abs((espera ?? 0) - 57) < 0.01, "la cuarta en el mismo minuto espera (57 s)")
    revisa(t.pedir("otro.com", ahora: t0 + 3) == nil, "otro sitio tiene su propio tope")
    revisa(t.pedir("ejemplo.com", ahora: t0 + 61) == nil && t.pedir("ejemplo.com", ahora: t0 + 62) == nil, "pasado el minuto sigue")
    revisa(t.pedir("ejemplo.com", ahora: t0 + 200) != nil, "el tope del día también cuenta (5)")
    revisa(R.actuan == ["tocar", "escribir", "bajar"], "solo tocar, escribir y bajar actúan sobre la página")
}

// Página lista (idea de Obscura): red quieta 500 ms, DOM quieto, sin ruedas; con tope
do {
    let quieta = R.Medida(cargando: false, estado: "complete", red: 800, dom: 900, ruedas: 0)
    revisa(R.lista(quieta, pasado: 0.2, tope: 6) == .lista, "red y DOM quietos, sin ruedas: lista")
    var m = quieta; m.red = 120
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar, "una petición hace 120 ms: espera")
    m = quieta; m.dom = 50
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar, "el DOM acaba de cambiar: espera")
    m = quieta; m.ruedas = 1
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar, "una rueda de «cargando» a la vista: espera")
    m = quieta; m.cargando = true
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar, "WebKit sigue cargando: espera")
    m = quieta; m.estado = "loading"
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar, "el documento todavía se arma: espera")
    m = quieta; m.estado = "interactive"
    revisa(R.lista(m, pasado: 1, tope: 6) == .lista, "armado (interactive) y quieto: lista, sin esperar a las fotos")
    m = quieta; m.ruedas = 2; m.red = 10
    if case .tope(let porque) = R.lista(m, pasado: 6, tope: 6) {
        revisa(porque.contains("rueda") && porque.contains("bajando"), "al tope se actúa igual y se dice por qué no estaba lista")
    } else { revisa(false, "al tope se actúa igual") }
    m = quieta; m.red = 499
    revisa(R.lista(m, pasado: 1, tope: 6) == .esperar && R.redQuieta == 500, "la red quieta son 500 ms justos")
    revisa(R.topeActuar <= 6 && R.topeAbrir <= 10, "los topes no dejan a Alma esperando de más")
}

// Leer en vez de capturar: cuándo basta el texto
do {
    revisa(R.bastaTexto(R.Lectura(caracteres: 1500, elementos: 20, medios: 0, pantalla: 0)), "un artículo: basta el texto")
    revisa(R.bastaTexto(R.Lectura(caracteres: 150, elementos: 8, medios: 1, pantalla: 0.1)), "un formulario con poco texto pero con campos: basta")
    revisa(!R.bastaTexto(R.Lectura(caracteres: 40, elementos: 2, medios: 0, pantalla: 0)), "casi nada de texto: va la captura")
    revisa(!R.bastaTexto(R.Lectura(caracteres: 2000, elementos: 30, medios: 1, pantalla: 0.6)), "una foto o un mapa llenando la pantalla: va la captura")
    revisa(!R.bastaTexto(R.Lectura(caracteres: 600, elementos: 10, medios: 4, pantalla: 0.3)), "una galería de fotos: va la captura")
    revisa(R.bastaTexto(R.Lectura(caracteres: 600, elementos: 10, medios: 1, pantalla: 0.2)), "una foto chica con mucho texto: basta el texto")
}

// Bloqueo de rastreadores y anuncios (BloqueoReglas)
do {
    typealias B = BloqueoReglas
    let l = B.leer("""
    # comentario
    hotjar.com
    google-analytics.com raw,script
    tracker.example
    connect.facebook.net/signals/
    @ tracker.example/sdk.js tienda.com|otra.es
    @ tracker.example/libre/*
    """)
    revisa(l.bloqueos.count == 4 && l.permisos.count == 2 && l.bloqueos[1].tipos == ["raw", "script"], "lee la lista (dominios, tipos y excepciones)")
    revisa(B.bloquea(url: "https://static.hotjar.com/c/hotjar.js", pagina: "www.elpais.com", lista: l), "un rastreador de terceros en un periódico: se bloquea (subdominio incluido)")
    revisa(!B.bloquea(url: "https://www.hotjar.com/precios", tipo: "document", pagina: "www.hotjar.com", lista: l), "en su propio sitio no se bloquea (solo terceros)")
    revisa(!B.bloquea(url: "https://static.hotjar.com/c/hotjar.js", pagina: "www.airbnb.com", lista: l), "sitio de trabajo (Airbnb): nada se bloquea")
    for s in ["www.booking.com", "admin.booking.com", "my.hospitable.com", "www.google.com", "business.facebook.com", "web.whatsapp.com", "www.bbva.es", "www.bi.com.gt", "hub.spacioam.com"] {
        revisa(!B.bloquea(url: "https://static.hotjar.com/c/hotjar.js", pagina: s, lista: l), "sitio de trabajo (\(s)): nada se bloquea")
    }
    revisa(B.bloquea(url: "https://www.google-analytics.com/g/collect?v=2", tipo: "raw", pagina: "tienda.com", lista: l), "con tipos: el XHR se bloquea")
    revisa(!B.bloquea(url: "https://www.google-analytics.com/g/collect?v=2", tipo: "image", pagina: "tienda.com", lista: l), "con tipos: lo de otro tipo no")
    revisa(!B.bloquea(url: "https://cdn.tracker.example/sdk.js", pagina: "www.tienda.com", lista: l), "la excepción de la lista vale en su sitio…")
    revisa(B.bloquea(url: "https://cdn.tracker.example/sdk.js", pagina: "www.periodico.com", lista: l), "…y no en otros")
    revisa(!B.bloquea(url: "https://tracker.example/libre/a/b.js", pagina: "periodico.com", lista: l), "una excepción sin sitios vale en todos")
    revisa(!B.bloquea(url: "https://accounts.google.com/gsi/client", pagina: "tienda.com", lista: B.leer("accounts.google.com\ngoogle.com")), "entrar con Google nunca se bloquea")
    revisa(!B.bloquea(url: "https://js.stripe.com/v3/", pagina: "tienda.com", lista: B.leer("stripe.com")), "pagar con Stripe nunca se bloquea")
    revisa(!B.bloquea(url: "https://www.google.com/recaptcha/api.js", pagina: "tienda.com", lista: B.leer("google.com")), "el «no soy un robot» nunca se bloquea")
    revisa(!B.bloquea(url: "https://nothotjar.com/x.js", pagina: "tienda.com", lista: l), "otro dominio que solo se parece no se bloquea")
    revisa(B.bloquea(url: "https://connect.facebook.net/signals/config/123", pagina: "tienda.com", lista: l), "con ruta: el píxel de Meta se bloquea…")
    revisa(!B.bloquea(url: "https://connect.facebook.net/es_LA/sdk.js", pagina: "tienda.com", lista: l), "…y el resto de ese host no (entrar con Facebook sigue)")
    revisa(B.base("www.prensalibre.com.gt") == "prensalibre.com.gt" && B.base("cdn.elpais.com") == "elpais.com", "el sitio base (com.gt cuenta)")

    // Las reglas de WebKit: bloqueos primero, excepciones al final (ignore-previous-rules deshace lo de arriba)
    let r = B.reglas(l)
    let tipo = { (x: [String: Any]) in (x["action"] as? [String: Any])?["type"] as? String ?? "" }
    let trig = { (x: [String: Any]) in x["trigger"] as? [String: Any] ?? [:] }
    revisa(r.prefix(4).allSatisfy { tipo($0) == "block" && (trig($0)["load-type"] as? [String]) == ["third-party"] }, "los bloqueos van primero y solo para terceros")
    revisa(tipo(r.last!) == "ignore-previous-rules" && (trig(r.last!)["if-domain"] as? [String])?.contains("*airbnb.com") == true, "la última regla deja en paz los sitios de trabajo")
    revisa(r.dropFirst(4).allSatisfy { tipo($0) == "ignore-previous-rules" }, "todo lo que va después de los bloqueos son excepciones")
    revisa((trig(r[1])["resource-type"] as? [String]) == ["raw", "script"], "los tipos pasan a la regla")
    revisa((trig(r[4])["if-domain"] as? [String]) == ["*tienda.com", "*otra.es"], "la excepción por sitio usa if-domain (con subdominios)")
    let f = B.filtro("hotjar.com")
    revisa(f == "^[^:]+:(//)?([^/]+\\.)?hotjar\\.com[/:?]", "el filtro de WebKit: el host y sus subdominios, sin «|»")
    revisa(!f.contains("|") && !f.contains("{"), "WebKit no acepta «|» ni llaves en url-filter")
    revisa(B.filtro("tracker.example/libre/*") == "^[^:]+:(//)?([^/]+\\.)?tracker\\.example\\/libre\\/.*", "con ruta y comodín")
    revisa((try? JSONSerialization.data(withJSONObject: r)) != nil, "las reglas se pueden mandar a WebKit como JSON")

    // Las listas de verdad (Alma/Recursos/Bloqueo): caben en WebKit y hacen lo que dicen
    for n in ["bloqueo-rastreadores", "bloqueo-anuncios"] {
        guard let t = try? String(contentsOfFile: "Alma/Recursos/Bloqueo/" + n + ".txt", encoding: .utf8) else { revisa(false, "falta Alma/Recursos/Bloqueo/\(n).txt"); continue }
        revisa(t.contains("CC BY-SA 3.0") && t.contains("EasyList"), "\(n): dice su licencia y de dónde viene")
        let lista = B.leer(t), reglas = B.reglas(lista)
        revisa(reglas.count > 1000 && reglas.count < B.maxReglas, "\(n): \(reglas.count) reglas (WebKit acepta hasta 150 000)")
        revisa(!lista.bloqueos.contains { ["google.com", "facebook.com", "airbnb.com", "booking.com", "spacioam.com"].contains($0.prefijo) }, "\(n): no bloquea de raíz a Google, Meta, Airbnb, Booking ni Spacio AM")
    }
    if let t = try? String(contentsOfFile: "Alma/Recursos/Bloqueo/bloqueo-rastreadores.txt", encoding: .utf8) {
        let lista = B.leer(t)
        revisa(B.bloquea(url: "https://static.hotjar.com/c/hotjar-123.js", pagina: "www.prensalibre.com", lista: lista), "EasyPrivacy: Hotjar en un periódico se bloquea")
        revisa(B.bloquea(url: "https://www.googletagmanager.com/gtm.js?id=GTM-X", pagina: "www.prensalibre.com", lista: lista), "EasyPrivacy: Google Tag Manager en un periódico se bloquea")
        revisa(!B.bloquea(url: "https://www.googletagmanager.com/gtm.js?id=GTM-X", pagina: "www.aena.es", lista: lista), "…pero no donde EasyPrivacy sabe que rompe la página (aena.es)")
        revisa(!B.bloquea(url: "https://www.googletagmanager.com/gtm.js?id=GTM-X", pagina: "www.airbnb.es", lista: lista), "…ni en Airbnb")
    }

    // Cuánto baja la carga («Medir» en Ajustes)
    let sin = [B.Carga(peticiones: 100, kb: 2000, segundos: 4), B.Carga(peticiones: 60, kb: 1000, segundos: 2)]
    let con = [B.Carga(peticiones: 60, kb: 1500, segundos: 3), B.Carga(peticiones: 36, kb: 750, segundos: 1.4)]
    let a = B.ahorro(sin: sin, con: con)
    revisa(a?.peticiones == 40 && a?.kb == 25 && a.map { abs($0.segundos - 0.8) < 0.01 } == true, "el ahorro: % de peticiones y de datos, y segundos de promedio")
    revisa(B.ahorro(sin: [], con: []) == nil && B.ahorro(sin: sin, con: [con[0]]) == nil, "sin datos comparables no se inventa nada")
    let fr = B.frase(a, paginas: 2)
    revisa(fr == "Con el bloqueo: 40 % menos peticiones, 25 % menos datos y 0,8 s más rápido (promedio de 2 páginas, sin y con bloqueo).", "la frase de Ajustes: \(fr)")
    revisa(B.frase(nil, paginas: 0).hasPrefix("No pude medir"), "si no cargó nada, lo dice")
}

// Lo web se queda en Alma: una página no saca a Juan a otra app por su cuenta
revisa(NavegadorReglas.abreApp(esquema: "tel", tocado: false) && NavegadorReglas.abreApp(esquema: "MAILTO", tocado: false) && NavegadorReglas.abreApp(esquema: "whatsapp", tocado: false), "llamar, escribir y WhatsApp siempre abren su app")
revisa(!NavegadorReglas.abreApp(esquema: "tiendaprueba", tocado: false), "el esquema de otra app, disparado por la página, no saca de Alma")
revisa(NavegadorReglas.abreApp(esquema: "tiendaprueba", tocado: true), "si Juan tocó ese enlace, sí")
revisa(!NavegadorReglas.abreApp(esquema: "https", tocado: true) && NavegadorReglas.esWeb("HTTPS") && !NavegadorReglas.esWeb("tel"), "lo web nunca se manda a otra app")

// Pestañas como las de Chrome
revisa(NavegadorReglas.alCerrar(2, cuantas: 4) == 3 && NavegadorReglas.alCerrar(3, cuantas: 4) == 2, "al cerrar una pestaña se pasa a la de la derecha; si era la última, a la de la izquierda")
revisa(NavegadorReglas.alCerrar(1, cuantas: 2) == 0, "al cerrar la única de navegar, queda la de Alma")
revisa(NavegadorReglas.nombrePestana(titulo: " Mis pedidos ", url: "https://www.sitio.example/a") == "Mis pedidos", "la pestaña se llama como su página")
revisa(NavegadorReglas.nombrePestana(titulo: "", url: "https://www.sitio.example/a") == "sitio.example" && NavegadorReglas.nombrePestana(titulo: "", url: "") == "Pestaña nueva", "sin título, el sitio; sin nada, «Pestaña nueva»")
revisa(NavegadorReglas.sitioPestana("https://www.sitio.example/a?b=1") == "sitio.example" && NavegadorReglas.sitioPestana("") == "", "el sitio de la pestaña, sin www")
revisa(NavegadorReglas.seGuarda("https://sitio.example/a") && !NavegadorReglas.seGuarda("about:blank") && !NavegadorReglas.seGuarda(""), "solo se guardan páginas web de verdad")
revisa(NavegadorReglas.esDeSpacio("hub.spacioam.com") && NavegadorReglas.esDeSpacio("SPACIOAM.com") && !NavegadorReglas.esDeSpacio("spacioam.com.example") && !NavegadorReglas.esDeSpacio(nil), "las páginas de Spacio AM viven en la pestaña de Alma")
// Un video de Entretenimiento (Miffy en YouTube) va a su pestaña: ahí sí hay pantalla completa. Lo de Spacio AM y lo que no es web, no.
revisa(["https://www.youtube.com/watch?v=HLnyg2OX31E", "http://pluto.tv/", "https://spacioam.com.example/"].allSatisfy { NavegadorReglas.abreAparte(URL(string: $0)!) }, "lo de fuera que abre la pestaña de Alma va a su propia pestaña")
revisa(["https://hub.spacioam.com/alma/los4.html", "https://spacioam.com/", "blob:https://hub.spacioam.com/x", "about:blank", "youtube://watch"].allSatisfy { !NavegadorReglas.abreAparte(URL(string: $0)!) }, "lo de Spacio AM y lo que no es web sigue en la pestaña de Alma")
revisa(NavegadorReglas.pestanasTope == 8, "hasta ocho pestañas de navegar")
revisa(NavegadorReglas.fraseFrenada(esquema: "PedidosYa").contains("pedidosya://") && NavegadorReglas.fraseFrenada(esquema: "pedidosya").contains("la frené"), "si la página quiso abrir su app, Alma lo dice")
revisa(NavegadorReglas.fraseFrenada(esquema: " ").contains("otra app"), "sin esquema, dice «otra app»")

// PedidosYa en el iPhone va como en una computadora (Juan, 7-dic-2026): solo ese sitio, con todas sus páginas.
revisa(R.escritorio("www.pedidosya.com.gt") && R.escritorio("PedidosYa.com.gt") && R.escritorio("pagos.pedidosya.com.gt"), "PedidosYa de Guatemala y sus subpáginas van en modo escritorio")
revisa(!R.escritorio("www.pedidosya.com") && !R.escritorio("otropedidosya.com.gt") && !R.escritorio("www.google.com") && !R.escritorio(""), "los demás sitios no (tampoco uno que solo se le parece)")
let agenteMac = R.agenteEscritorio(mayor: 26, menor: 1)
revisa(agenteMac.contains("Macintosh") && agenteMac.contains("Version/26.1 Safari/") && !agenteMac.contains("Mobile"), "se presenta como Safari de Mac, sin «Mobile»")
revisa(R.cambioDeAgente(host: "www.pedidosya.com.gt", actual: nil, telefono: true, metodo: "GET", atrasAdelante: false, escritorio: agenteMac) == agenteMac, "al entrar a PedidosYa en el iPhone, cambia al agente de escritorio")
revisa(R.cambioDeAgente(host: "www.pedidosya.com.gt", actual: agenteMac, telefono: true, metodo: "GET", atrasAdelante: false, escritorio: agenteMac) == nil, "ya cambiado, no vuelve a pedir la página (no hay bucle)")
revisa(R.cambioDeAgente(host: "www.google.com", actual: agenteMac, telefono: true, metodo: nil, atrasAdelante: false, escritorio: agenteMac) == "", "al salir a otro sitio, vuelve al agente de siempre")
revisa(R.cambioDeAgente(host: "www.google.com", actual: "", telefono: true, metodo: "GET", atrasAdelante: false, escritorio: agenteMac) == nil, "en los demás sitios no toca nada")
revisa(R.cambioDeAgente(host: "www.pedidosya.com.gt", actual: nil, telefono: false, metodo: "GET", atrasAdelante: false, escritorio: agenteMac) == nil, "en el iPad no hace falta (ya es de escritorio)")
revisa(R.cambioDeAgente(host: "www.pedidosya.com.gt", actual: nil, telefono: true, metodo: "POST", atrasAdelante: false, escritorio: agenteMac) == nil && R.cambioDeAgente(host: "www.pedidosya.com.gt", actual: nil, telefono: true, metodo: "GET", atrasAdelante: true, escritorio: agenteMac) == nil, "un envío de formulario o ir atrás no se repiten")

// Borde a borde en horizontal (Juan, 12-dic-2026, en la Cocina): solo la página de Spacio AM que lo declara.
revisa(R.bordeCompleto(host: "hub.spacioam.com", meta: "completo") && R.bordeCompleto(host: "HUB.spacioam.com", meta: " Completo "), "la Cocina con <meta name=alma-borde content=completo> llega a los costados")
revisa(!R.bordeCompleto(host: "hub.spacioam.com", meta: "") && !R.bordeCompleto(host: "hub.spacioam.com", meta: nil) && !R.bordeCompleto(host: "hub.spacioam.com", meta: "parcial"), "una página del Hub que no lo declara se queda dentro de la zona segura")
revisa(!R.bordeCompleto(host: "www.google.com", meta: "completo") && !R.bordeCompleto(host: "spacioam.com.evil.io", meta: "completo") && !R.bordeCompleto(host: nil, meta: "completo"), "una página de fuera no puede pedirlo")
revisa(R.jsBorde.contains("meta[name=alma-borde]"), "la app lee la marca alma-borde de la página")

// Apagar el bloqueo en un sitio (Juan, 23-dic-2026)
revisa(BloqueoReglas.activo(host: "www.diario.example", encendido: true, apagados: []) && !BloqueoReglas.activo(host: "a.example", encendido: false, apagados: []), "prendido de fábrica en todos; apagado en Ajustes, en ninguno")
let apagadoAhi = BloqueoReglas.alternar("www.diario.example", apagar: true, ["otro.example"])
revisa(apagadoAhi == ["otro.example", "diario.example"] && !BloqueoReglas.activo(host: "m.diario.example", encendido: true, apagados: apagadoAhi), "apagado en un sitio vale para él y sus subdominios")
revisa(BloqueoReglas.activo(host: "midiario.example", encendido: true, apagados: apagadoAhi) && BloqueoReglas.activo(host: nil, encendido: true, apagados: apagadoAhi), "uno que solo se le parece sigue con bloqueo, y una página sin sitio también")
revisa(BloqueoReglas.alternar("m.diario.example", apagar: false, apagadoAhi) == ["otro.example"], "prenderlo desde un subdominio lo prende")
revisa(BloqueoReglas.alternar("diario.example", apagar: true, apagadoAhi).filter { $0 == "diario.example" }.count == 1, "no se repite")
revisa(BloqueoReglas.alternar("z.example", apagar: true, (0..<200).map { "s\($0).example" }).count == BloqueoReglas.apagadosTope, "con tope")

print(fallos == 0 ? "OK: Navegador de Alma" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
