// Pruebas de las llaves de acceso en las páginas (Alma/LlaveAccesoReglas.swift; Juan, 31-dic-2026: no podía entrar a Facebook).
// Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/LlaveAccesoReglas.swift Pruebas/LlaveAcceso/main.swift -o /tmp/llave-acceso && /tmp/llave-acceso
// Las corre el robot en cada PR (testflight.yml, «Probar entrar sin la llave de acceso»). En un navegador de verdad: pagina.mjs.
import Foundation
import JavaScriptCore

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = LlaveAccesoReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)
func a(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// Quién decide
revisa(!R.disponibles(esquemas: ["alma"]) && !R.disponibles(esquemas: []), "hoy la app solo abre alma://: las llaves de acceso se esconden")
revisa(R.disponibles(esquemas: ["alma", "http", "https"]), "con el permiso de navegador (http y https), dejan de esconderse solas")
revisa(!R.disponibles(esquemas: ["http", "httpsx"]), "un esquema parecido no cuenta")

// Cuándo se avisa: cuenta el dedo medido por la app, nunca lo que diga la página
let s = "ejemplo.com"
revisa(R.avisa(principal: true, sitio: s, toque: nil, antes: nil, ahora: t0), "la página principal la pide sola: se avisa una vez")
revisa(!R.avisa(principal: false, sitio: s, toque: nil, antes: nil, ahora: t0), "un marco ajeno sin un toque de Juan no saca el aviso")
revisa(!R.avisa(principal: false, sitio: s, toque: t0, antes: nil, ahora: a(R.valeToque)), "un toque de hace rato tampoco le sirve al marco")
revisa(R.avisa(principal: false, sitio: s, toque: t0, antes: nil, ahora: a(1)), "un marco recién tocado, sí")
let cerro = R.Visto(sitio: s, hora: a(10))   // la ✕, después del toque que lo sacó
for p in [true, false] {
    revisa(!R.avisa(principal: p, sitio: s, toque: a(9), antes: cerro, ahora: a(11)), "tras la ✕ no se repite con el toque de antes (principal: \(p))")
    revisa(!R.avisa(principal: p, sitio: s, toque: nil, antes: cerro, ahora: a(60)), "ni sola más tarde (principal: \(p))")
    revisa(R.avisa(principal: p, sitio: s, toque: a(12), antes: cerro, ahora: a(13)), "con un toque nuevo, sí (principal: \(p))")
}
revisa(R.avisa(principal: true, sitio: "otro.com", toque: nil, antes: cerro, ahora: a(11)), "en otro sitio cuenta de nuevo")
do {   // seis mensajes seguidos, con un solo toque y sin ninguno
    for toque in [t0, nil] as [Date?] {
        var antes: R.Visto?, veces = 0
        for i in 1...6 where R.avisa(principal: true, sitio: s, toque: toque, antes: antes, ahora: a(Double(i) / 10)) { veces += 1; antes = R.Visto(sitio: s, hora: a(Double(i) / 10)) }
        revisa(veces == 1, "seis mensajes seguidos sacan un aviso (toque: \(toque != nil))")
    }
}
revisa(R.pide("ejemplo.com") == "Lo pide ejemplo.com", "el aviso dice quién la pide")

// Después de «Ir a la contraseña»
for r in ["clave", "camino", "usuario"] { revisa(R.despues(r) == nil, "encontró \(r): el aviso se va") }
revisa(R.despues("") == R.sinCampo && R.despues(nil) == R.sinCampo, "si no encontró nada, dice qué buscar")
revisa(R.frase.contains("contraseña") && !R.frase.contains("passkey") && R.boton.split(separator: " ").count <= 4, "el aviso habla simple")

// El script, en JavaScriptCore con una página de mentira (lo completo, en pagina.mjs)
func pagina(_ sitio: String, _ mira: String) -> String {
    let c = JSContext()!
    var error = ""
    c.exceptionHandler = { _, e in error = e?.toString() ?? "?" }
    c.evaluateScript("""
    var window = this, avisos = 0, salio = '', location = { hostname: '\(sitio)' };
    function DOMException(m, n) { this.message = m; this.name = n; }
    function CredentialsContainer() {}
    CredentialsContainer.prototype.get = function () { return 'la de siempre'; };
    CredentialsContainer.prototype.create = function () { return 'la de siempre'; };
    window.PublicKeyCredential = function () {};
    var navigator = { credentials: new CredentialsContainer() };
    var webkit = { messageHandlers: { almaLlaveAcceso: { postMessage: function (o) { if (o === true) avisos++; } } } };
    """)
    c.evaluateScript(R.js)
    c.evaluateScript(mira)
    let v = c.evaluateScript("String(salio)")?.toString() ?? ""
    return error.isEmpty ? v : "error: " + error
}
revisa(pagina("ejemplo.com", "salio = typeof PublicKeyCredential + ('PublicKeyCredential' in window)") == "undefinedfalse", "la página no ve que haya llaves de acceso")
revisa(pagina("ejemplo.com", "salio = navigator.credentials.get({ password: true }) + navigator.credentials.create()") == "la de siemprela de siempre", "lo demás de navigator.credentials sigue igual")
revisa(pagina("ejemplo.com", "navigator.credentials.get({ publicKey: {} }).then(null, function (e) { salio = e.name + avisos; })") == "NotAllowedError1", "si insiste, contesta como cuando la persona cancela, y avisa")
revisa(pagina("hub.spacioam.com", "salio = typeof PublicKeyCredential + navigator.credentials.get({ publicKey: {} })") == "functionla de siempre", "en Spacio AM no cambia nada")
revisa(pagina("spacioam.com.ejemplo.com", "salio = typeof PublicKeyCredential") == "undefined", "un sitio que se hace pasar por Spacio AM no cuenta")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
