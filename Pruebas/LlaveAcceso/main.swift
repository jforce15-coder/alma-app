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

// Lo que dice la página
revisa(R.tocado(["tocado": true]) == true && R.tocado(["tocado": false]) == false, "dice si fue con un toque")
revisa(R.tocado("tocado") == nil && R.tocado(["otra": 1]) == nil && R.tocado(nil) == nil, "lo demás no cuenta")

// Cuándo se avisa
let u = "https://ejemplo.com/entrar"
revisa(R.avisa(tocado: false, principal: true, url: u, antes: nil, ahora: t0), "la página la pide sola: se avisa")
revisa(!R.avisa(tocado: false, principal: true, url: u, antes: (u, t0), ahora: a(60)), "en la misma página, sola no se repite")
revisa(R.avisa(tocado: true, principal: true, url: u, antes: (u, t0), ahora: a(4)), "si Juan toca otra vez, sí")
revisa(!R.avisa(tocado: true, principal: true, url: u, antes: (u, t0), ahora: a(1)), "un toque doble es uno")
revisa(R.avisa(tocado: false, principal: true, url: u + "2", antes: (u, t0), ahora: a(1)), "en otra página cuenta de nuevo")
revisa(!R.avisa(tocado: false, principal: false, url: u, antes: nil, ahora: t0), "un marco que la pide solo (un anuncio) no saca el aviso")
revisa(R.avisa(tocado: true, principal: false, url: u, antes: nil, ahora: t0), "un marco donde Juan tocó, sí")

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
    var navigator = { credentials: new CredentialsContainer(), userActivation: { isActive: true } };
    var webkit = { messageHandlers: { almaLlaveAcceso: { postMessage: function (o) { if (o.tocado === true) avisos++; } } } };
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
