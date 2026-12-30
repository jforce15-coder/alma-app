// Pruebas de la Tarjeta de Alma en la app (Alma/TarjetaReglas.swift; Hub Decisión 071): qué tarjeta sirve, qué campo es
// cuál, qué va en cada uno, que se llena entera o nada, que solo vuelve sí o no al Hub y el aviso «Aprobar compra».
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/TarjetaReglas.swift Alma/TarjetaCampos.swift Alma/SesionesReglas.swift Alma/TeTocaReglas.swift Alma/EnfoqueReglas.swift \
//     Pruebas/Tarjeta/main.swift -o /tmp/tarjeta && /tmp/tarjeta
// El JavaScript que escribe en la página se prueba corriéndolo en Pruebas/Tarjeta/pagina.mjs, con la misma nombres.json.
// Las corre el robot en cada PR (testflight.yml, «Probar la Tarjeta de Alma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TarjetaReglas
typealias P = TarjetaReglas.Pista

let hoy = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 16).date!
let buena: [String: Any] = ["numero": "4111111111111111", "mes": 7, "anio": 2029, "cvc": "123"]   // número de prueba de Visa

// Qué tarjeta sirve
do {
    let t = R.tarjeta(["tarjeta": buena], ahora: hoy)
    revisa(t.tarjeta == R.Tarjeta(numero: "4111111111111111", mes: 7, anio: 2029, cvc: "123") && t.no == nil, "la tarjeta del Hub sirve")
    revisa(R.tarjeta(["no": "Modo seco: falta MERCURY_TOKEN."], ahora: hoy).no == "Modo seco: falta MERCURY_TOKEN.", "con el motivo del Hub (seco) no se llena y vuelve ese motivo")
    revisa(R.tarjeta([:], ahora: hoy).no == R.sinTarjeta, "sin tarjeta en el paso: no se llena")
    var mala = buena; mala["numero"] = "4111111111111112"
    revisa(R.tarjeta(["tarjeta": mala], ahora: hoy).tarjeta == nil, "un número que no pasa Luhn no sirve")
    var vieja = buena; vieja["anio"] = 2026; vieja["mes"] = 11
    revisa(R.tarjeta(["tarjeta": vieja], ahora: hoy).tarjeta == nil, "una tarjeta vencida no sirve")
    var cvc = buena; cvc["cvc"] = "12"
    revisa(R.tarjeta(["tarjeta": cvc], ahora: hoy).tarjeta == nil, "un CVC de 2 cifras no sirve")
}

// Qué campo es cuál
do {
    revisa(R.campo(P(i: 0, ac: "cc-number")) == .numero && R.campo(P(i: 0, ac: "billing cc-csc")) == .cvc && R.campo(P(i: 0, ac: "cc-exp")) == .vence, "el autocomplete manda")
    revisa(R.campo(P(i: 0, ac: "cc-exp-month")) == .mes && R.campo(P(i: 0, ac: "cc-exp-year")) == .anio, "mes y año por autocomplete")
    revisa(R.campo(P(i: 0, nombre: "cardnumber", etiqueta: "Número de tarjeta")) == .numero, "el número por nombre y etiqueta (con tildes)")
    revisa(R.campo(P(i: 0, nombre: "cvv")) == .cvc && R.campo(P(i: 0, etiqueta: "Código de seguridad")) == .cvc, "el CVC por nombre o etiqueta")
    revisa(R.campo(P(i: 0, etiqueta: "MM / AA")) == .vence && R.campo(P(i: 0, etiqueta: "Fecha de vencimiento")) == .vence, "el vencimiento en un campo")
    revisa(R.campo(P(i: 0, nombre: "exp_month")) == .mes && R.campo(P(i: 0, nombre: "exp_year")) == .anio, "mes y año por nombre")
    revisa(R.campo(P(i: 0, nombre: "email", etiqueta: "Correo")) == nil && R.campo(P(i: 0, etiqueta: "Nombre en la tarjeta")) == nil, "lo que no es de tarjeta no se toca")
    // Los mismos nombres que se detectan en la página (pagina.mjs): lo que se llena y lo que se tapa no pueden ser distintos.
    let l = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "Pruebas/Tarjeta/nombres.json")))) as? [String: [String]] ?? [:]
    revisa(l.count == 6, "se leyó nombres.json")
    let espera: [String: R.Campo] = ["numero": .numero, "cvc": .cvc, "vence": .vence]
    for (g, c) in espera { for n in l[g] ?? [] { revisa(R.campo(P(i: 0, nombre: n)) == c && R.campo(P(i: 0, etiqueta: n)) == c, "sin autocomplete también se reconoce: " + n) } }
    for n in l["ninguno"] ?? [] { revisa(R.campo(P(i: 0, nombre: n)) == nil, "no es de tarjeta: " + n) }
    for n in l["fuera"] ?? [] { revisa([P(i: 0, nombre: n), P(i: 0, etiqueta: n), P(i: 0, ac: "cc-number", nombre: n), P(i: 0, ac: "cc-csc", etiqueta: n)].allSatisfy { R.campo($0) == nil }, "de regalo, de socio, de identidad o un cupón: ahí no se llena, aunque diga cc-…: " + n) }
    revisa(R.campo(P(i: 0, ac: "one-time-code", etiqueta: "Código de seguridad")) == nil && R.campo(P(i: 0, ac: "cc-name", etiqueta: "Número de tarjeta")) == nil, "si autocomplete dice que es otra cosa, no es de la tarjeta")
    revisa(R.campo(P(i: 0, ac: "section-pago billing cc-number webauthn")) == .numero, "autocomplete con más palabras")
}

// Qué va en cada campo
do {
    let t = R.Tarjeta(numero: "4111111111111111", mes: 7, anio: 2029, cvc: "123")
    revisa(R.valor(.vence, t, P(i: 0)) == "07/29" && R.valor(.vence, t, P(i: 0, max: 4)) == "0729" && R.valor(.vence, t, P(i: 0, max: 7)) == "07 / 29", "el vencimiento según el largo del campo")
    revisa(R.valor(.anio, t, P(i: 0, max: 2)) == "29" && R.valor(.anio, t, P(i: 0)) == "2029", "el año con 2 o 4 cifras")
    revisa(R.valor(.anio, t, P(i: 0, lista: ["Año", "2028", "2029"])) == "2029" && R.valor(.anio, t, P(i: 0, lista: ["AA", "28", "29"])) == "29", "en una lista, el año como lo escribe la lista")
    revisa(R.valor(.mes, t, P(i: 0)) == "07", "el mes con dos cifras")
}

// Entera o nada
do {
    let t = R.Tarjeta(numero: "4111111111111111", mes: 7, anio: 2029, cvc: "123")
    let campos = [P(i: 0, nombre: "email"), P(i: 3, ac: "cc-number"), P(i: 4, ac: "cc-exp"), P(i: 5, ac: "cc-csc")]
    let plan = R.plan(campos, t)
    revisa(plan?.map { $0.i } == [3, 4, 5] && plan?.map { $0.v } == ["4111111111111111", "07/29", "123"], "número, vencimiento y CVC en sus campos")
    let separados = R.plan([P(i: 1, ac: "cc-number"), P(i: 2, nombre: "exp_month"), P(i: 3, nombre: "exp_year", max: 2), P(i: 4, nombre: "cvc")], t)
    revisa(separados?.map { $0.v } == ["4111111111111111", "07", "29", "123"], "con mes y año separados")
    revisa(R.plan([P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp")], t) == nil, "sin CVC no se llena nada")
    // Con dos candidatos no se adivina; si uno se declara con autocomplete, manda; y los tres, en el mismo formulario
    let claros = [P(i: 5, ac: "cc-number", form: 1), P(i: 6, ac: "cc-exp", form: 1), P(i: 7, ac: "cc-csc", form: 1)]
    let sueltos = [P(i: 5, nombre: "card_number", form: 1), P(i: 6, nombre: "cc_exp", form: 1), P(i: 7, nombre: "cvv", form: 1)]
    revisa(R.plan([P(i: 1, nombre: "card_number", form: 0)] + claros, t)?.map { $0.i } == [5, 6, 7], "antes hay otro «número de tarjeta», pero el del pago se declara: va en ese")
    revisa(R.plan([P(i: 1, nombre: "gift_card_number", form: 0), P(i: 2, nombre: "gift_card_code", form: 0)] + sueltos, t)?.map { $0.i } == [5, 6, 7], "una tarjeta de regalo antes no estorba ni se llena")
    for otro in [P(i: 1, nombre: "cardnumber", form: 0), P(i: 9, nombre: "cardnumber", form: 1), P(i: 9, nombre: "cvc", form: 1), P(i: 9, etiqueta: "Fecha de vencimiento", form: 1)] {
        revisa(R.plan([otro] + sueltos, t) == nil && R.noLlena([otro] + sueltos) == R.dosCampos, "dos candidatos: no se llena y lo dice (" + otro.nombre + otro.etiqueta + ")")
    }
    revisa(R.noLlena([P(i: 1, ac: "cc-number", form: 0)] + claros) == R.dosCampos, "dos que se declaran número: tampoco")
    for k in 0..<3 { var l = sueltos; l[k].form = 0; revisa(R.plan(l, t) == nil && R.noLlena(l) == R.otroFormulario, "uno en otro formulario: no se llena (\(k))") }
    var fuera = sueltos; fuera[0].form = -1
    revisa(R.noLlena(fuera) == R.otroFormulario && R.noLlena(sueltos.map { var x = $0; x.form = -1; return x }) == nil && R.noLlena(sueltos) == nil, "el número fuera del formulario, no; los tres sin formulario, sí")
    revisa(R.noLlena([P(i: 1, nombre: "email")]) == R.sinCampos, "sin campos, el motivo de siempre")
    revisa(R.pista(["i": 3, "form": 2]).form == 2 && R.pista(["i": 3]).form == -1, "la página dice en qué formulario está")
    revisa(R.plan([P(i: 1, nombre: "email")], t) == nil, "sin campos de tarjeta (un marco de otro sitio) no se llena nada")
}

// Lo que vuelve al Hub y la privacidad
do {
    let s = R.salida(["ok": true, "no_escrito": true, "llenados": 3, "pago_tocado": true, "texto": "Total US$ 14", "elementos": ["Pagar"], "valor": "4111111111111111"])
    revisa(Set(s.keys) == ["ok", "llenados", "pago_tocado"], "al Hub vuelve solo sí, cuántos y si tocó pagar: nada de la página ni valores, y un sí nunca dice que no escribió")
    revisa((R.salida(["ok": false, "no_escrito": true])["no_escrito"] as? Bool) == true && R.salida(["ok": false])["no_escrito"] == nil, "«no se escribió nada» solo vuelve si la app lo sabe")
    let dijo = R.salida(["ok": false, "no_escrito": true, "juan_no": true]), callo = R.salida(["ok": false, "no_escrito": true, "no_contesto": true])
    revisa((dijo["juan_no"] as? Bool) == true && dijo["no_contesto"] == nil && (callo["no_contesto"] as? Bool) == true && callo["juan_no"] == nil, "el «no» de Juan y el «nadie contestó» llegan al Hub por separado")
    let ambos = R.salida(["ok": true, "juan_no": true, "no_contesto": true])
    revisa(ambos["juan_no"] == nil && ambos["no_contesto"] == nil, "si se llenó, ninguno de los dos")
    revisa((R.salida(["error": "no aceptó 4111 1111 1111 1111"])["error"] as? String) == "no aceptó [tarjeta]", "un número de tarjeta nunca vuelve, ni dentro de un error")
    revisa((R.salida([:])["ok"] as? Bool) == false, "sin respuesta es un no")
    revisa(R.puede(privada: nil) && R.puede(privada: "tarjeta") && !R.puede(privada: "clave") && !R.puede(privada: "captcha"), "con la tarjeta a la vista sí; con contraseña, código o captcha, no (es de Juan)")
    revisa(SesionesReglas.validar(rol: .navegador, accion: "tarjeta", datos: [:]) == nil, "el Navegador puede el paso tarjeta")
    revisa(SesionesReglas.validar(rol: .buscador, accion: "tarjeta", datos: [:]) == R.soloNavegador && SesionesReglas.validar(rol: .revisor, accion: "tarjeta", datos: [:]) != nil, "el Buscador y el Revisor no")
    revisa(SesionesReglas.validar(rol: .navegador, accion: "escribir", datos: ["numero": "3", "texto": "4111 1111 1111 1111"]) != nil, "escribir una tarjeta sigue prohibido (solo el paso tarjeta)")
    revisa(SesionesReglas.pasoCorto("tarjeta", datos: ["tarjeta": buena, "pagar": true]) == "tarjeta", "el nombre corto del paso no lleva la tarjeta")
    revisa(R.script.contains("__almaTarjeta") && R.script.contains("password") && !R.script.contains("console."), "el JavaScript salta las contraseñas y no escribe en la consola")
}

// La compra autorizada: de dónde sale la tarjeta, el sitio, https y el tiempo
do {
    let ok: [String: Any] = ["local": true, "aut": "tjaprueba1", "sitio": "campero.com", "usd": 14, "monto": 14, "moneda": "USD", "segundos": 600]
    let en = URL(string: "https://www.campero.com/pago")
    revisa(R.origen(ok, ahora: hoy) == .telefono && R.origen(["local": true, "no": "No hay compra."], ahora: hoy) == .ninguna("No hay compra."), "la del aparato solo si el Hub no dijo que no")
    revisa(R.origen(["tarjeta": buena], ahora: hoy) == .hub(R.Tarjeta(numero: "4111111111111111", mes: 7, anio: 2029, cvc: "123")) && R.origen([:], ahora: hoy) == .ninguna(R.sinTarjeta), "la del Hub, o ninguna")
    let p = R.permiso(ok, url: en, ahora: hoy)
    revisa(p == R.Permiso(aut: "tjaprueba1", sitio: "campero.com", monto: 14, moneda: "USD", hasta: hoy.addingTimeInterval(600), host: "www.campero.com"), "la compra: su id, sitio, monto y moneda, hasta cuándo y la dirección real")
    for (k, v) in [("aut", ""), ("aut", "a b"), ("monto", 0), ("moneda", ""), ("moneda", "dólares"), ("sitio", "myshopify.com"), ("sitio", "web.app"), ("sitio", "github.io"), ("sitio", ""), ("sitio", "com.gt"), ("sitio", "co.uk"), ("sitio", "campero"), ("segundos", 0), ("segundos", 99999)] as [(String, Any)] {
        var malo = ok; malo[k] = v
        revisa(R.permiso(malo, url: en, ahora: hoy) == nil, "sin compra completa no se llena (\(k): «\(v)»)")
    }
    if let p {
        let u = { (s: String) in URL(string: s) }
        revisa(R.noPuede(p, url: u("https://www.campero.com/pago"), grabando: false, ahora: hoy) == nil, "en la dirección que se vio, sí")
        for s in ["https://campero.com", "https://otra.campero.com/pago", "http://www.campero.com/pago", "https://campero.com.evil.test/", "https://micampero.com/", "https://evil.test/?campero.com", "https://campero.com@evil.test/", "https://www.campero.com:8443/pago", "about:blank"] {
            revisa(R.noPuede(p, url: u(s), grabando: false, ahora: hoy) == R.otroSitio, "fuera de su sitio o sin https, no: " + s)
        }
        revisa(R.noPuede(p, url: nil, grabando: false, ahora: hoy) == R.otroSitio && R.noPuede(p, url: u("https://www.campero.com/pago"), grabando: false, ahora: hoy.addingTimeInterval(601)) == R.venceCompra, "sin dirección o vencida, no")
    }
    if let p {
        let aqui = URL(string: "https://www.campero.com:443/pago")
        revisa(R.noPuede(p, url: aqui, grabando: false, ahora: hoy) == nil && R.noPuede(p, url: aqui, grabando: true, ahora: hoy) == R.grabando, "con la pantalla grabándose o compartida no se llena, y dice por qué")
    }
    // Los mismos casos que el Hub (.github/tarjeta-alma.js): si cambia uno, cambian los dos
    for s in ["or.jp", "ne.jp", "me.uk", "co.com", "in.th", "k12.ca.us", "tienda.ca.us", "com.gt", "co.uk", "uk.com", "us.com", "com.de", "asso.fr", "info.tr", "blogspot.com.gt", "t.co", "jp.net", "com", "gt", ".com", "a..com"] { revisa(!R.sitioSirve(s), "no es el sitio de un solo negocio: «\(s)»") }
    for s in ["campero.com", "ups.com", "hm.com", "tienda.com.gt", "amazon.co.uk", "ebay.de", "rappi.co", "rakuten.co.jp", "tienda.me.uk", "pagos.hbo.com", "tienda.myshopify.com", "target.us"] { revisa(R.sitioSirve(s), "sí es un sitio: " + s) }
    var tienda = ok; tienda["sitio"] = "mitienda.myshopify.com"
    revisa(R.permiso(tienda, url: en, ahora: hoy) != nil, "la tienda completa dentro de un alojamiento, sí")
    revisa(R.permiso(ok, url: URL(string: "https://evil.test/"), ahora: hoy).map { R.noPuede($0, url: URL(string: "https://evil.test/"), grabando: false, ahora: hoy) == R.otroSitio } == true, "una pestaña en otro sitio no se vuelve buena por ser la real")

    // Pagar: nunca con la del aparato, mande lo que mande el paso
    var pide = ok; pide["pagar"] = true
    revisa(!R.tocaPagar(pide), "con la del aparato, «pagar» no se obedece")
    revisa(R.tocaPagar(["tarjeta": buena, "pagar": true]) && !R.tocaPagar(["tarjeta": buena]) && !R.tocaPagar(["tarjeta": buena, "local": true, "pagar": true]), "con la de Mercury, solo si el Hub lo pide")
    if let p {
        let plan = [(i: 4, v: "x")], pagar = { (d: [String: Any]) in R.escribir(plan, p, d, ficha: "f")["pagar"] as? Bool }
        let e = R.escribir(plan, p, pide, ficha: "f")
        revisa(Set(e.keys) == ["valores", "pagar", "host", "ficha"] && (e["host"] as? String) == "www.campero.com" && (e["ficha"] as? String) == "f" && ((e["valores"] as? [[String: Any]])?.first?["i"] as? Int) == 4, "a la página va qué escribir, dónde y la ficha de lo contado")
        revisa(pagar(pide) == false && pagar(["tarjeta": buena]) == false && pagar(["tarjeta": buena, "pagar": true]) == true, "y si se toca Pagar sale solo de tocaPagar")
    }

    // Una autorización se usa una vez, también después de cerrar la app
    let caja = "alma.pruebas.tarjeta"
    UserDefaults(suiteName: caja)?.removePersistentDomain(forName: caja)
    let a1 = R.Usadas(guardado: UserDefaults(suiteName: caja)!)
    revisa((R.seguro(ok, a1)["no_escrito"] as? Bool) == true && (R.sinEscribir("x", ok, a1)["ok"] as? Bool) == false, "sin usar: un «no» devuelve la compra")
    // La compra mirada: usada, tarjeta que sirve y campos, en ese orden; solo con las tres sale la hoja
    let campos = [P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp"), P(i: 3, ac: "cc-csc")]
    if let p {
        revisa(R.lista(p, campos, usadas: a1, sirve: true).ficha?.permiso == p && R.lista(p, campos, usadas: a1, sirve: true).no == nil, "sin usar, con tarjeta y con campos: sale la hoja, de esa compra")
        let v = R.lista(p, campos, usadas: a1, sirve: false), c = R.lista(p, Array(campos.dropLast()), usadas: a1, sirve: true)
        revisa(v.ficha == nil && v.no == R.sinVigente && c.ficha == nil && c.no == R.sinCampos, "sin tarjeta que sirva o sin todos los campos, no sale")
        _ = a1.apartar("tjaprueba1")
        let u = R.lista(p, campos, usadas: a1, sirve: true)
        revisa(u.ficha == nil && u.no == R.yaUsada, "ya usada, tampoco")
        a1.devolver("tjaprueba1")
    }
    revisa(a1.apartar("tjaprueba1") && !a1.apartar("tjaprueba1"), "la segunda vez no se escribe")
    let a2 = R.Usadas(guardado: UserDefaults(suiteName: caja)!)
    revisa(!a2.apartar("tjaprueba1"), "tampoco después de abrir la app otra vez")
    revisa(R.seguro(ok, a2).isEmpty && R.sinEscribir("x", ok, a2)["no_escrito"] == nil, "ya usada: un «no» no la devuelve")
    revisa(R.seguro(["no": "Esa compra ya se entregó."], a2).isEmpty, "un paso entregado otra vez llega sin su compra y tampoco la devuelve")
    a2.devolver("tjaprueba1")
    revisa(a2.apartar("tjaprueba1"), "si la página dijo que no escribió nada, se puede otra vez")
    for i in 0..<250 { _ = a2.apartar("relleno\(i)") }
    revisa(!a2.apartar("relleno249") && (UserDefaults(suiteName: caja)?.stringArray(forKey: R.Usadas.llave)?.count ?? 0) == 200, "se recuerdan las últimas 200")
    UserDefaults(suiteName: caja)?.removePersistentDomain(forName: caja)

    revisa(R.noLlena([P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp"), P(i: 3, ac: "cc-csc")]) == nil && R.noLlena([P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp")]) == R.sinCampos, "sin todos los campos no sale la hoja ni se pide Face ID")
}

// Con la tarjeta puesta: ni leer ni tocar hasta que cambie el documento
do {
    for a in ["leer", "tocar", "escribir", "enlaces", "bajar", "esperar", "adjuntar", "tarjeta"] { revisa(!R.permite(a, conTarjeta: true) && R.permite(a, conTarjeta: false), "con la tarjeta puesta no se puede: " + a) }
    revisa(R.permite("abrir", conTarjeta: true), "irse a otra página, sí")
    // Cuándo se tapa la pestaña
    let tapa = { (f: Bool, g: Bool, p: Bool, v: Bool) in R.tapa(fuera: f, grabando: g, puesta: p, aLaVista: v) }
    revisa(tapa(true, false, true, false) && tapa(true, false, false, true) && !tapa(true, false, false, false), "al salir de la app se tapa si hay una tarjeta a la vista")
    revisa(tapa(false, true, true, false) && tapa(true, true, true, true), "si la pantalla empieza a grabarse con la tarjeta puesta, se tapa, también con la app delante")
    revisa(!tapa(false, false, true, true) && !tapa(false, true, false, true) && !tapa(false, true, false, false), "sin grabar se ve para tocar Pagar; y la que Juan escribe él no se le tapa")
    let u = "campero.com"
    revisa(!R.sigueMarcada(en: u, nueva: u, atras: false), "un documento nuevo quita la marca")
    revisa(R.sigueMarcada(en: u, nueva: u, atras: true) && !R.sigueMarcada(en: nil, nueva: u, atras: true), "«atrás» a la página con la tarjeta la conserva")
    revisa(R.sigueMarcada(en: u, nueva: "CAMPERO.com", atras: true) && !R.sigueMarcada(en: u, nueva: "otro.com", atras: true) && !R.sigueMarcada(en: u, nueva: nil, atras: true) && !R.sigueMarcada(en: nil, nueva: nil, atras: true) && !R.sigueMarcada(en: "", nueva: "", atras: true), "con «atrás», basta que sea el mismo sitio")
    // Después de escribir: con la del teléfono siempre sigue Juan
    let bien = R.trasLlenar(["ok": true, "llenados": 3], local: true)
    revisa((bien["te_toca"] as? Bool) == true && (bien["motivo"] as? String) == "pago" && bien["a_medias"] == nil, "puesta entera: le toca a Juan")
    for r in [nil, ["ok": false, "llenados": 2, "error": "x"], ["ok": false]] as [[String: Any]?] {
        let o = R.trasLlenar(r, local: true), q = SesionesReglas.salida(o, pausa: nil, sitio: "campero.com")["te_toca"] as? [String: Any]
        revisa((q?["motivo"] as? String) == "pago" && (q?["medias"] as? Bool) == true && o["no_escrito"] == nil && o["error"] == nil, "a medias o sin respuesta: también le toca a Juan, sin devolver la compra")
        revisa(R.trasLlenar(r, local: false)["te_toca"] == nil && (R.trasLlenar(r, local: false)["ok"] as? Bool) == false, "con la de Mercury, el agente recibe el «no»")
    }
    revisa((R.trasLlenar(["ok": false, "no_escrito": true], local: true)["no_escrito"] as? Bool) == true && R.trasLlenar(["ok": false, "no_escrito": true], local: true)["te_toca"] == nil, "si no se escribió nada, vuelve al agente")
}

// Lo que sale de cualquier paso: ningún número de tarjeta
do {
    let t = SesionesReglas.tapar
    for s in ["4242424242424242", "4242 4242 4242 4242", "4242-4242-4242-4242", "3782 822463 10005", "4242  4242\n4242 4242", "4242\u{00A0}4242\u{00A0}4242\u{00A0}4242"] {
        revisa(t("Tarjeta " + s + " vence") == "Tarjeta [tarjeta] vence", "se tapa: " + s.replacingOccurrences(of: "\n", with: "⏎"))
    }
    revisa(t("4242 4242 4242 4242 07 29 123") == "[tarjeta] 07 29 123" && t("12 4242 4242 4242 4242") == "12 [tarjeta]", "aunque tenga otras cifras pegadas")
    for s in ["4242 4242 4242 4243", "Tel. 2222 3333", "Pedido 123456789012", "1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18", "US$ 1,250.00", "2026-12-22 10:30"] { revisa(t(s) == s, "se queda igual: " + s) }
    let o = SesionesReglas.salida(["ok": true, "texto": "Pagaste con 4242 4242 4242 4242", "titulo": "4242-4242-4242-4242", "url": "https://a.com/rooms/4242424242424242?card=4242424242424242", "elementos": [["n": 1, "texto": "4242424242424242"]]], pausa: nil, sitio: "a.com")
    let d = String(describing: o["texto"] ?? "") + String(describing: o["titulo"] ?? "") + String(describing: o["elementos"] ?? "")
    revisa(!d.contains("4242") && d.contains("[tarjeta]"), "texto, título y elementos salen tapados")
    revisa((o["url"] as? String) == "https://a.com/rooms/4242424242424242?card=[tarjeta]", "de la dirección se tapa lo que va después de «?», no el número de un anuncio")
}

// «Aprobar compra»
do {
    let c = TeTocaReglas.compra(["que": "Comida de Pollo Campero", "sitio": "campero.com", "monto": 14, "moneda": "USD", "tarjeta": true])
    revisa(c.linea == "Comida de Pollo Campero · US$ 14 · en campero.com" && c.tarjeta, "la compra en una línea, con la Tarjeta de Alma")
    var a = TeTocaReglas.Agente(rol: "navegador", nombre: "Navegador", estado: "durmiendo", espera: "pago", sitio: "campero.com")
    a.compra = c.linea; a.conTarjeta = true
    let av = TeTocaReglas.aviso(a)
    revisa(av?.que == .pago && av?.tarjeta == true && av?.accion == "Aprobar compra: Comida de Pollo Campero · US$ 14 · en campero.com", "el aviso dice «Aprobar compra» con qué, cuánto y dónde")
    revisa(av?.ayuda.contains("Tarjeta de Alma") == true, "la ayuda dice que con el sí se usa la Tarjeta de Alma")
    a.conTarjeta = false
    revisa(TeTocaReglas.aviso(a)?.tarjeta == false && TeTocaReglas.aviso(a)?.ayuda.contains("págalo tú") == true, "sin la tarjeta sigue «Aprobar pago»: paga Juan")
    // La del teléfono ya puesta: le toca a Juan mirar el total y tocar Pagar; el aviso no dice que está pagada
    let sinMarca = TeTocaReglas.aviso(TeTocaReglas.Agente(rol: "navegador", nombre: "Navegador", estado: "te_toca", sitio: "campero.com", pausa: "pago"))
    revisa(sinMarca?.que == .pago && sinMarca?.puesta == false && sinMarca?.accion.contains("tarjeta") == false, "un «pago» sin la marca del Hub no dice que tu tarjeta está puesta")
    var con = TeTocaReglas.Agente(rol: "navegador", nombre: "Navegador", estado: "te_toca", sitio: "campero.com", pausa: "pago")
    con.puesta = true
    let puesta = TeTocaReglas.aviso(con)
    revisa(puesta?.que == .pago && puesta?.puesta == true && puesta?.accion == "Tu tarjeta ya está puesta: mira el total y toca Pagar en campero.com", "con la tarjeta puesta, el aviso pide mirar el total y tocar Pagar")
    var mitad = TeTocaReglas.Agente(rol: "navegador", nombre: "Navegador", estado: "te_toca", sitio: "campero.com", pausa: "pago")
    mitad.puesta = true; mitad.medias = true
    revisa(TeTocaReglas.aviso(mitad)?.accion == "Revisa tu tarjeta en campero.com: faltó algún dato", "a medias, el aviso pide revisarla")
    revisa(puesta?.ayuda.contains("Listo, sigue") == true && puesta?.ayuda.lowercased().contains("pagada") == false, "y seguir con «Listo, sigue», sin darla por pagada")
    revisa(puesta?.conListo == true && puesta?.abreGrande == true && av?.conListo == false && av?.abreGrande == false, "puesta: se abre grande y se cierra con «Listo, sigue»; «Aprobar compra» sigue con Sí · No")
}

print(fallos == 0 ? "Tarjeta de Alma: todo bien" : "Tarjeta de Alma: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
