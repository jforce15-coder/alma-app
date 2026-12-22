// Pruebas de la Tarjeta de Alma en la app (Alma/TarjetaReglas.swift; Hub Decisión 071): qué tarjeta sirve, qué campo es
// cuál, qué va en cada uno, que se llena entera o nada, que solo vuelve sí o no al Hub y el aviso «Aprobar compra».
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/TarjetaReglas.swift Alma/SesionesReglas.swift Alma/TeTocaReglas.swift Alma/EnfoqueReglas.swift \
//     Pruebas/Tarjeta/main.swift -o /tmp/tarjeta && /tmp/tarjeta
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
    revisa(R.plan([P(i: 1, nombre: "email")], t) == nil, "sin campos de tarjeta (un marco de otro sitio) no se llena nada")
}

// Lo que vuelve al Hub y la privacidad
do {
    let s = R.salida(["ok": true, "llenados": 3, "pago_tocado": true, "texto": "Total US$ 14", "elementos": ["Pagar"], "valor": "4111111111111111"])
    revisa(Set(s.keys) == ["ok", "llenados", "pago_tocado"], "al Hub vuelve solo sí, cuántos y si tocó pagar: nada de la página ni valores")
    revisa((R.salida(["error": "4111 1111 1111 1111"])["error"] as? String) == "No se pudo llenar la tarjeta.", "un número de tarjeta nunca vuelve, ni dentro de un error")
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
    let ok: [String: Any] = ["local": true, "sitio": "campero.com", "usd": 14, "segundos": 600]
    revisa(R.origen(ok, ahora: hoy) == .telefono && R.origen(["local": true, "no": "No hay compra."], ahora: hoy) == .ninguna("No hay compra."), "la del aparato solo si el Hub no dijo que no")
    revisa(R.origen(["tarjeta": buena], ahora: hoy) == .hub(R.Tarjeta(numero: "4111111111111111", mes: 7, anio: 2029, cvc: "123")) && R.origen([:], ahora: hoy) == .ninguna(R.sinTarjeta), "la del Hub, o ninguna")
    let p = R.permiso(ok, ahora: hoy)
    revisa(p == R.Permiso(sitio: "campero.com", usd: 14, hasta: hoy.addingTimeInterval(600)), "la compra: sitio, monto y hasta cuándo")
    for (k, v) in [("sitio", ""), ("sitio", "com.gt"), ("sitio", "co.uk"), ("sitio", "campero"), ("usd", 0), ("segundos", 0), ("segundos", 99999)] as [(String, Any)] {
        var malo = ok; malo[k] = v
        revisa(R.permiso(malo, ahora: hoy) == nil, "sin compra completa no se llena (\(k): «\(v)»)")
    }
    if let p {
        let u = { (s: String) in URL(string: s) }
        revisa(R.noPuede(p, url: u("https://www.campero.com/pago"), ahora: hoy) == nil && R.noPuede(p, url: u("https://campero.com"), ahora: hoy) == nil, "en su sitio, sí")
        for s in ["http://www.campero.com/pago", "https://campero.com.evil.test/", "https://micampero.com/", "https://evil.test/?campero.com", "https://campero.com@evil.test/", "about:blank"] {
            revisa(R.noPuede(p, url: u(s), ahora: hoy) == R.otroSitio, "fuera de su sitio o sin https, no: " + s)
        }
        revisa(R.noPuede(p, url: nil, ahora: hoy) == R.otroSitio && R.noPuede(p, url: u("https://campero.com"), ahora: hoy.addingTimeInterval(601)) == R.venceCompra, "sin dirección o vencida, no")
    }
    revisa(R.hayCampos([P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp"), P(i: 3, ac: "cc-csc")]) && !R.hayCampos([P(i: 1, ac: "cc-number"), P(i: 2, ac: "cc-exp")]), "sin todos los campos no se pide Face ID")
}

// «Aprobar compra»
do {
    let c = TeTocaReglas.compra(["que": "Comida de Pollo Campero", "sitio": "campero.com", "monto": 14, "moneda": "USD", "tarjeta": true])
    revisa(c.linea == "Comida de Pollo Campero · US$ 14 · en campero.com" && c.tarjeta, "la compra en una línea, con la Tarjeta de Alma")
    var a = TeTocaReglas.Agente(rol: "navegador", nombre: "Navegador", estado: "durmiendo", espera: "pago", sitio: "campero.com")
    a.compra = c.linea; a.conTarjeta = true
    let av = TeTocaReglas.aviso(a)
    revisa(av?.que == .pago && av?.tarjeta == true && av?.accion == "Aprobar compra: Comida de Pollo Campero · US$ 14 · en campero.com", "el aviso dice «Aprobar compra» con qué, cuánto y dónde")
    revisa(av?.ayuda.contains("Tarjeta de Alma") == true, "la ayuda dice que con el sí la paga la Tarjeta de Alma")
    a.conTarjeta = false
    revisa(TeTocaReglas.aviso(a)?.tarjeta == false && TeTocaReglas.aviso(a)?.ayuda.contains("págalo tú") == true, "sin la tarjeta sigue «Aprobar pago»: paga Juan")
}

print(fallos == 0 ? "Tarjeta de Alma: todo bien" : "Tarjeta de Alma: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
