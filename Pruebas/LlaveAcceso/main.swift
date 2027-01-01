// Pruebas de las llaves de acceso en las páginas (Alma/LlaveAccesoReglas.swift; Juan, 31-dic-2026: no podía entrar a Facebook).
// Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/LlaveAccesoReglas.swift Pruebas/LlaveAcceso/main.swift -o /tmp/llave-acceso && /tmp/llave-acceso
// Las corre el robot en cada PR (testflight.yml, «Probar entrar sin la llave de acceso»). En un navegador de verdad: pagina.mjs.
import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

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
revisa(R.avisa(principal: true, sitio: s, toque: nil, vistos: [:], ahora: t0), "la página principal la pide sola: se avisa una vez")
revisa(!R.avisa(principal: false, sitio: s, toque: nil, vistos: [:], ahora: t0), "un marco sin un toque de Juan no saca el aviso")
revisa(!R.avisa(principal: false, sitio: s, toque: t0, vistos: [:], ahora: a(R.valeToque)), "un toque de hace rato tampoco le sirve al marco")
revisa(R.avisa(principal: false, sitio: s, toque: t0, vistos: [:], ahora: a(1)), "un marco recién tocado, sí")
let cerro: R.Vistos = [s: a(10)]   // la ✕, después del toque que lo sacó
for p in [true, false] {
    revisa(!R.avisa(principal: p, sitio: s, toque: a(9), vistos: cerro, ahora: a(11)), "tras la ✕ no se repite con el toque de antes (principal: \(p))")
    revisa(!R.avisa(principal: p, sitio: s, toque: nil, vistos: cerro, ahora: a(60)), "ni sola más tarde (principal: \(p))")
    revisa(R.avisa(principal: p, sitio: s, toque: a(12), vistos: cerro, ahora: a(13)), "con un toque nuevo, sí (principal: \(p))")
}
/// Los avisos que salen si esos sitios la piden uno tras otro, cada décima de segundo.
func salen(_ sitios: [String], toque: Date?) -> Int {
    var v: R.Vistos = [:], veces = 0
    for (i, x) in sitios.enumerated() where R.avisa(principal: true, sitio: x, toque: toque, vistos: v, ahora: a(Double(i + 1) / 10)) { veces += 1; v = R.anotar(x, a(Double(i + 1) / 10), en: v) }
    return veces
}
for toque in [t0, nil] as [Date?] {
    revisa(salen(Array(repeating: s, count: 6), toque: toque) == 1, "seis mensajes seguidos sacan un aviso (toque: \(toque != nil))")
    revisa(salen([s, "otro.com", s, "otro.com", s], toque: toque) == 2, "ir y volver entre dos sitios saca uno de cada uno (toque: \(toque != nil))")
    revisa(salen((0..<60).map { "s\($0).com" }, toque: toque) == R.topeVistos, "la lista tiene tope: llena, ya no avisa sola (toque: \(toque != nil))")
}
do {
    let llena = (0..<R.topeVistos).reduce(R.Vistos()) { v, i in R.anotar("s\(i).com", a(Double(i)), en: v) }
    revisa(R.avisa(principal: true, sitio: s, toque: a(50), vistos: llena, ahora: a(51)), "con la lista llena, un toque nuevo sí")
    let v = R.anotar(s, a(51), en: llena)
    revisa(v.count == R.topeVistos && v[s] == a(51) && v["s0.com"] == nil && v["s1.com"] != nil, "y sale el más viejo")
    revisa(R.anotar("s3.com", a(60), en: llena).count == R.topeVistos && R.anotar("s3.com", a(60), en: llena)["s0.com"] != nil, "poner al día uno no saca a otro")
}

// De quién se hace caso
revisa(R.mismo("ejemplo.com", "Ejemplo.com") && !R.mismo("ejemplo.com", "otro.com") && !R.mismo("", ""), "la página principal: el mismo sitio que la dirección")
revisa(R.conPermiso([s, "entrar.com"], sitio: s, dominio: "entrar.com"), "un marco con permiso, sí")
revisa(R.conPermiso([s], sitio: s, dominio: s), "un marco del mismo sitio, sí")
revisa(!R.conPermiso([s, "entrar.com"], sitio: s, dominio: "anuncio.com") && !R.conPermiso([s, "entrar.com"], sitio: s, dominio: "x.entrar.com"), "uno sin permiso, no")
revisa(!R.conPermiso(["otra.com", "entrar.com"], sitio: s, dominio: "entrar.com") && !R.conPermiso(nil, sitio: s, dominio: s) && !R.conPermiso([String](), sitio: s, dominio: s) && !R.conPermiso([s, ""], sitio: s, dominio: ""), "si ya es otra página, no contestó o no hay dominio, no")
revisa(R.quien(s, dentroDe: s) == ["Lo pide ejemplo.com"] && R.quien("entrar.com", dentroDe: s) == ["Lo pide entrar.com,", "dentro de ejemplo.com"], "el aviso dice quién la pide y, si es otro dominio, dentro de cuál")

// La decisión completa, como llega de iOS
let casa = URL(string: "https://ejemplo.com/entrar")!, otra = URL(string: "https://otro.com/")!
let pagina0 = R.Marco(principal: true, dominio: s), dentro = R.Marco(principal: false, dominio: "entrar.com")
let si = R.Permiso(sitio: s, lista: [s, "entrar.com"])
/// Una pestaña tocada en ese momento.
func tocada(_ t: Date?) -> R.Pestana { var p = R.Pestana(); if let t { p.toco(ahora: t) }; return p }
do {
    var p = tocada(nil)
    revisa(p.pide(pagina0, en: casa, ahora: t0) == .avisa && p.aviso == R.Aviso(numero: 1, principal: true, url: casa.absoluteString, sitio: s, dominio: s, texto: R.frase), "la página la pide: aviso con su sitio")
    revisa(p.texto(en: casa.absoluteString) == R.frase && p.texto(en: otra.absoluteString) == nil && p.texto(en: "https://ejemplo.com/otra") == nil, "se lee solo en la página que la pidió")
    revisa(p.vistos == [s: t0] && p.pide(pagina0, en: casa, ahora: a(1)) == .nada, "al mostrarlo queda anotado: no se repite")
    revisa(p.quien == ["Lo pide ejemplo.com"], "y dice quién")
    p.deja(nil, de: p.aviso!, ahora: a(5))
    revisa(p.texto(en: casa.absoluteString) == nil && p.vistos == [s: a(5)], "la ✕ lo quita y pone la hora")
    p.toco(ahora: a(4))
    revisa(p.pide(pagina0, en: casa, ahora: a(6)) == .nada, "un toque de antes de la ✕ no lo repite")
    p.toco(ahora: a(7))
    revisa(p.pide(pagina0, en: casa, ahora: a(8)) == .avisa, "uno nuevo, sí")
    p.deja(R.sinCampo, de: p.aviso!, ahora: a(9))
    revisa(p.texto(en: casa.absoluteString) == R.sinCampo && p.vistos[s] == a(9), "si no encontró el campo, el aviso lo dice")
}
do {
    var p = tocada(nil)
    revisa(p.pide(R.Marco(principal: true, dominio: "otro.com"), en: casa, ahora: t0) == .nada && p.pide(R.Marco(principal: true, dominio: ""), en: casa, ahora: t0) == .nada && p.pide(pagina0, en: nil, ahora: t0) == .nada && p.aviso == nil && p.vistos.isEmpty, "si el documento no es el de la dirección, o no hay dirección, nada")
}
do {
    var p = tocada(t0)
    revisa(p.pide(dentro, en: casa, ahora: a(1)) == .pregunta(s) && p.aviso == nil && p.vistos.isEmpty, "un marco: primero se pregunta por su permiso, sin decir nada")
    revisa(p.pide(dentro, en: casa, permiso: R.Permiso(sitio: s, lista: [s]), ahora: a(1)) == .nada && p.pide(dentro, en: casa, permiso: R.Permiso(sitio: s, lista: nil), ahora: a(1)) == .nada && p.aviso == nil, "sin permiso o sin respuesta, nada (y no vuelve a preguntar)")
    revisa(p.pide(dentro, en: otra, permiso: si, ahora: a(1)) == .nada && p.pide(dentro, en: otra, permiso: R.Permiso(sitio: s, lista: ["otro.com", "entrar.com"]), ahora: a(1)) == .nada && p.pide(dentro, en: casa, permiso: R.Permiso(sitio: s, lista: ["otro.com", "entrar.com"]), ahora: a(1)) == .nada, "si la página cambió mientras contestaba, nada")
    revisa(p.pide(dentro, en: casa, permiso: si, ahora: a(R.valeToque)) == .nada, "si el toque ya es viejo cuando contesta, nada")
    revisa(p.pide(dentro, en: casa, permiso: si, ahora: a(2)) == .avisa && p.quien == ["Lo pide entrar.com,", "dentro de ejemplo.com"], "con permiso y recién tocada, avisa y nombra los dos")
    revisa(p.pide(dentro, en: casa, permiso: si, ahora: a(3)) == .nada && p.pide(dentro, en: casa, ahora: a(3)) == .nada, "otro mensaje con el mismo toque no lo repite ni pregunta")
}
do {
    var p = tocada(nil)
    revisa(p.pide(dentro, en: casa, ahora: t0) == .nada && p.pide(dentro, en: casa, permiso: si, ahora: t0) == .nada, "un marco sin un toque, ni con permiso")
    var r = tocada(nil), veces = 0
    for i in 0..<60 where r.pide(R.Marco(principal: true, dominio: "s\(i).com"), en: URL(string: "https://s\(i).com/"), ahora: a(Double(i))) == .avisa { veces += 1 }
    revisa(veces == R.topeVistos, "la pestaña recuerda todos los sitios que ya avisaron, con tope")
}

// Después de «Ir a la contraseña»
for r in ["clave", "camino", "usuario"] { revisa(R.despues(r) == nil, "encontró \(r): el aviso se va") }
revisa(R.despues("") == R.sinCampo && R.despues(nil) == R.sinCampo, "si no encontró nada, dice qué buscar")
revisa(R.frase.contains("contraseña") && !R.frase.contains("passkey") && R.boton.split(separator: " ").count <= 4, "el aviso habla simple")

do {   // el botón cambia solo el aviso que se tocó
    var p = tocada(nil)
    _ = p.pide(pagina0, en: casa, ahora: t0)
    let primero = p.aviso!
    _ = p.pide(R.Marco(principal: true, dominio: "otro.com"), en: otra, ahora: a(1))
    let antes = p.aviso, v = p.vistos
    p.deja(nil, de: primero, ahora: a(2)); p.deja(R.sinCampo, de: primero, ahora: a(2))
    revisa(p.aviso == antes && p.vistos == v && p.texto(en: otra.absoluteString) == R.frase && !p.sigue(primero), "lo que contesta un aviso viejo no toca el nuevo")
    p.toco(ahora: a(3))
    _ = p.pide(R.Marco(principal: true, dominio: "otro.com"), en: otra, ahora: a(4))
    p.deja(nil, de: antes!, ahora: a(5))
    revisa(p.texto(en: otra.absoluteString) == R.frase, "ni otro aviso de la misma página")
    let ultimo = p.aviso!
    p.deja(nil, de: ultimo, ahora: a(6)); p.deja(R.sinCampo, de: ultimo, ahora: a(7))
    revisa(p.texto(en: otra.absoluteString) == nil && p.vistos["otro.com"] == a(6), "uno ya cerrado no vuelve a salir")
}
do {   // dónde busca el botón
    var p = tocada(t0)
    _ = p.pide(dentro, en: casa, permiso: si, ahora: a(1))
    revisa(p.aviso?.donde == [R.Busca(enMarco: true, dominio: "entrar.com"), R.Busca(enMarco: false, dominio: s)], "la pidió un marco: primero ese marco, después la página")
    var q = tocada(nil)
    _ = q.pide(pagina0, en: casa, ahora: t0)
    revisa(q.aviso?.donde == [R.Busca(enMarco: false, dominio: s)], "la pidió la página: solo la página")
}

// Lo que se le manda a la página: el dominio va como dato
revisa(R.ir("ejemplo.com").hasSuffix("})([\"ejemplo.com\"])") && R.ir("Entrar.com").hasSuffix("})([\"entrar.com\"])") && R.ir("a\"b").hasSuffix("})([\"a\\\"b\"])"), "«Ir a la contraseña» lleva el dominio esperado del marco")

#if canImport(JavaScriptCore)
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

// Los marcos con permiso y «Ir a la contraseña», con elementos de mentira (en un navegador de verdad, pagina.mjs)
func mira(_ js: String, marco: Bool = false, _ arma: String) -> String {
    let c = JSContext()!
    var error = ""
    c.exceptionHandler = { _, e in error = e?.toString() ?? "?" }
    c.evaluateScript("""
    var window = this, top = \(marco ? "{}" : "this"), location = { hostname: 'ejemplo.com' }, tocados = [], marcados = [], campos = [], botones = [], marcos = [];
    function setTimeout() { return 1; }
    function clearTimeout() {}
    function getComputedStyle() { return { visibility: 'visible', display: 'block', opacity: '1' }; }
    function pon(id, o) {
      o.id = id; o.style = {};
      o.getAttribute = function (n) { return n in o ? o[n] : null; };
      o.getBoundingClientRect = function () { return { width: 100, height: 40 }; };
      o.addEventListener = o.removeEventListener = function () {};
      o.scrollIntoView = function () { marcados.push(id); };
      o.click = function () { tocados.push(id); };
      return o;
    }
    var document = { querySelectorAll: function (q) { return q === 'input' ? campos : q === 'iframe[allow]' ? marcos : botones; } };
    """)
    c.evaluateScript(arma)
    c.setObject(c.evaluateScript(js), forKeyedSubscript: "sale" as NSString)
    let v = c.evaluateScript("[].concat(sale).join() + '|' + tocados.join() + '|' + marcados.join()")?.toString() ?? ""
    return error.isEmpty ? v : "error: " + error
}
let usar = "botones = [pon('b', { innerText: 'Usar contraseña' }), pon('o', { innerText: 'Probar de otra forma' })];"
revisa(mira(R.ir("ejemplo.com"), usar) == "camino|b|", "en la página, sin campo, toca «Usar contraseña»")
revisa(mira(R.ir("ejemplo.com"), marco: true, usar) == "||", "dentro de un marco no toca nada")
revisa(mira(R.ir("ejemplo.com"), marco: true, usar + "campos = [pon('c', { type: 'password' })];") == "clave||c", "dentro de un marco marca la contraseña")
revisa(mira(R.ir("ejemplo.com"), marco: true, usar + "campos = [pon('u', { type: 'email' })];") == "usuario||u", "o el usuario")
for d in ["otro.com", ""] { revisa(mira(R.ir(d), marco: true, usar + "campos = [pon('c', { type: 'password' })];") == "||" && R.despues("") == R.sinCampo, "si el marco ya no es ese sitio («\(d)»), no hace nada") }
revisa(mira(R.ir("otro.com"), usar) == "||" && mira(R.ir("otro.com"), usar + "campos = [pon('c', { type: 'password' })];") == "||", "en la página, si ya es otro sitio, tampoco")
func conAllow(_ src: String, _ allow: String, _ mas: String = "") -> String { mira(R.jsMarcos, "marcos = [pon('m', { src: '\(src)', allow: \"\(allow)\"\(mas) })];") }
let pk = "publickey-credentials-get"
for x in [pk, "camera; \(pk) *; microphone", "\(pk) 'src'", "\(pk) https://entrar.com"] { revisa(conAllow("https://entrar.com/x", x) == "ejemplo.com,entrar.com||", "marco con permiso: \(x)") }
for x in ["camera *", "publickey-credentials-create *", "\(pk) 'none'", "\(pk) 'self'", "\(pk) https://otro.com", ""] { revisa(conAllow("https://entrar.com/x", x) == "ejemplo.com||", "marco sin permiso: \(x)") }
revisa(conAllow("about:blank", pk) == "ejemplo.com||" && conAllow("https://entrar.com@otro.com/", pk) == "ejemplo.com||" && conAllow("https://entrar.com/", pk, ", srcdoc: 'x'") == "ejemplo.com||", "un marco sin dirección clara no cuenta")
#endif

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
