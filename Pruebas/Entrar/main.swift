// Pruebas de la pestaña de Los 4 mientras Juan entra (Alma/EntrarReglas.swift; Juan, 26-dic-2026: la página se le reinició dos
// veces con la contraseña a medio escribir). Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/EntrarReglas.swift Pruebas/Entrar/main.swift -o /tmp/entrar && /tmp/entrar
// Las corre el robot en cada PR (testflight.yml, «Probar entrar sin interrupciones»).
import Foundation
import JavaScriptCore

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias E = EntrarReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)
func a(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// El caso de Juan: la página grande abierta, el formulario en un marco (la página no se ve privada) y él escribiendo
do {
    var t = E.Turno(); t.aLaVista = true; t.suya = true; t.abierta = t0
    revisa(E.porque(t, ahora: a(1)) == .escribe, "la página grande es suya desde que se abre, aunque no se vea privada")
    t.toque = a(30); t.teclado = true
    for s in [31.0, 90, 300, 600] { revisa(!E.navega(.agente, E.porque(t, ahora: a(s))), "a los \(Int(s)) s, un «abrir» del agente no la cambia") }
    revisa(E.navega(.juan, E.porque(t, ahora: a(60))), "Juan sí puede ir a otra página")
    t.teclado = false
    revisa(E.porque(t, ahora: a(200)) == .escribe, "el teclado se fue un momento (Contraseñas, símbolos): sigue siendo suya")
    revisa(E.porque(t, ahora: a(30 + E.tope + 1)) == nil, "10 min sin un toque: se suelta sola")
    t.soltar()
    revisa(E.porque(t, ahora: a(61)) == nil && E.navega(.agente, nil), "«Listo, sigue» o cerrar: el agente sigue en el acto")
}

// Una página de entrar que nadie ha abierto todavía
do {
    var t = E.Turno(); t.privadaDesde = t0
    revisa(E.porque(t, ahora: a(60)) == .entra, "recién apareció: el agente no se la lleva antes de que Juan llegue")
    revisa(E.porque(t, ahora: a(E.topeSinAbrir + 1)) == nil, "nadie llegó: el agente puede seguir con otra página")
    t.aLaVista = true; t.abierta = a(500)
    revisa(E.porque(t, ahora: a(510)) == .entra, "Juan la abrió después: cuenta desde que la abrió")
    revisa(E.porque(t, ahora: a(500 + E.tope + 1)) == nil, "también tiene tope")
}

// Mirar no es quedarse con ella
do {
    var t = E.Turno()
    revisa(E.porque(t, ahora: t0) == nil, "sin nada de Juan, trabaja el agente")
    t.aLaVista = true; t.abierta = t0
    revisa(E.porque(t, ahora: a(1)) == nil, "abrir la pestaña para mirar no detiene al agente")
    t.toque = a(5)
    revisa(E.porque(t, ahora: a(10)) == .toca && E.porque(t, ahora: a(5 + E.trasToque)) == nil, "un toque la guarda 20 s")
}

// Qué se le contesta al Hub
do {
    let r = { (x: String, p: E.Porque?, v: Bool, pr: Bool) in E.respuesta(x, p, aLaVista: v, prestada: pr, privada: true) }
    let todos = ["abrir", "atras", "leer", "tocar", "escribir", "bajar", "esperar", "enlaces", "descargar", "adjuntar"]
    revisa((todos + ["tarjeta", "bandeja"]).allSatisfy { r($0, nil, true, false) == .corre }, "sin Juan en la página, todo corre")
    revisa(todos.allSatisfy { r($0, .escribe, true, false) == .leToca }, "mientras escribe, ningún paso corre: «Te toca a ti»")
    revisa(todos.allSatisfy { E.respuesta($0, .escribe, aLaVista: true, prestada: false, privada: false) == .espera }, "en la página grande sin nada privado: espera, y al cerrarla sigue solo")
    revisa(todos.allSatisfy { r($0, .escribe, true, true) == .espera && r($0, .toca, true, false) == .espera }, "en su propia pestaña o tras un toque: el paso espera y vuelve")
    revisa(["abrir", "atras"].allSatisfy { r($0, .entra, true, false) == .leToca && r($0, .entra, false, false) == .espera }, "en una página de entrar no se navega")
    revisa(r("leer", .entra, true, false) == .corre && r("tarjeta", .entra, true, false) == .corre, "lo demás lo decide la pausa de privacidad, y la tarjeta su regla")
    revisa(E.Porque.escribe != .toca && r("bandeja", .escribe, true, false) == .corre, "la bandeja es del aparato, no de la página")
}

// Avisarle al Hub, y a tiempo
do {
    revisa(E.avisa(.escribe, aLaVista: true, prestada: false) && E.avisa(.entra, aLaVista: true, prestada: false), "entrando: el Hub lo sabe")
    revisa(E.avisa(.toca, aLaVista: true, prestada: false), "si la toca, también")
    revisa(!E.avisa(.entra, aLaVista: false, prestada: false) && !E.avisa(nil, aLaVista: true, prestada: false), "una página sin abrir o sin nadie, no")
    revisa(!E.avisa(.escribe, aLaVista: true, prestada: true), "la pestaña de Juan no se le cuenta")
    revisa(E.recordar + 20 < 60, "se le recuerda antes de cada minuto, aun con el latido más lento")
    var t = E.Turno(); t.aLaVista = true; t.toque = t0; t.escribio = true
    revisa(E.porque(t, ahora: a(120)) == .escribe, "cerró el teclado para mirar un código: no la suelta (el Hub lo tomaría como «Listo»)")
}

// No recargar lo que ya está
do {
    let u = "https://ejemplo.com/apps", login = "https://ejemplo.com/login?a=1"
    var x = E.Abierta()
    revisa(E.yaEsta(u + "/", actual: u, x, fallo: false, privada: false), "la misma página: se lee, no se recarga")
    revisa(!E.yaEsta(u, actual: "https://ejemplo.com/otra", x, fallo: false, privada: false) && !E.yaEsta(u + "?p=2", actual: u, x, fallo: false, privada: false), "otra página sí se abre")
    x.pedida = u; x.quedo = login
    revisa(E.yaEsta(u, actual: login, x, fallo: false, privada: true), "el sitio lo mandó a entrar: pedir la misma otra vez no la recarga")
    revisa(!E.yaEsta(u, actual: "https://ejemplo.com/inicio", x, fallo: false, privada: false), "Juan ya entró y quedó en otra: sí se abre")
    x.dicho = true
    revisa(!E.yaEsta(u, actual: u, x, fallo: false, privada: false) && E.yaEsta(u, actual: login, x, fallo: false, privada: true), "la segunda vez sí recarga, nunca una página privada")
    revisa(!E.yaEsta(u, actual: u, E.Abierta(), fallo: true, privada: true) && !E.mismaPagina("", ""), "la que no cargó se abre otra vez")
    revisa(E.contestaIgual("abrir") && E.contestaIgual("tocar") && !E.contestaIgual("leer"), "un paso ya hecho que el Hub repite no se hace dos veces")
}

// El tope, lo que sale de un paso a medias y los avisos al Hub
do {
    var t = E.Turno(); t.aLaVista = true; t.toque = t0; t.teclado = true; t.escribio = true
    revisa(E.porque(t, ahora: a(E.tope * 3), alFrente: true) == .escribe, "con el teclado abierto y la app en la pantalla no hay tope")
    revisa(E.porque(t, ahora: a(E.tope * 3), alFrente: false) == nil, "con la app al fondo, sí")
    let o = E.sinLoSuyo(["ok": true, "cambio": "Se abrió el menú", "texto": "x", "elementos": ["x"], "titulo": "x", "enlaces": ["x"], "fila": "x"])
    revisa(o["ok"] as? Bool == true && o["cambio"] as? String == "Se abrió el menú" && ["texto", "elementos", "titulo", "enlaces", "fila"].allSatisfy { o[$0] == nil } && o["que"] != nil, "con Juan en la página sale si se hizo, no lo que hay en ella")
    revisa(E.sinLoSuyo(["ok": true, "que": "Listo"])["que"] as? String == "Listo", "lo que no trae nada de la página sale igual")
}
do {
    var m = E.Mano()
    revisa(m.sigue(quiere: false, renueva: false, ahora: t0) == nil, "sin nada de Juan no se manda nada")
    revisa(m.sigue(quiere: true, renueva: true, ahora: t0) == true, "la toma: se avisa")
    revisa(m.sigue(quiere: false, renueva: false, ahora: a(1)) == nil, "hasta que el Hub conteste no sale otro: siempre en orden")
    m.contesto(true)
    revisa(m.sigue(quiere: true, renueva: true, ahora: a(20)) == nil && m.sigue(quiere: true, renueva: false, ahora: a(300)) == nil, "ya lo sabe: no se repite antes de tiempo")
    revisa(m.sigue(quiere: true, renueva: true, ahora: a(E.recordar)) == true, "se le recuerda")
    m.contesto(false)
    revisa(m.sigue(quiere: false, renueva: false, ahora: a(50)) == false, "la suelta: se avisa, aunque el último aviso no tuviera respuesta")
    m.contesto(false)
    revisa(m.sigue(quiere: false, renueva: false, ahora: a(60)) == false, "sin respuesta, se repite")
    m.contesto(true)
    revisa(m.sigue(quiere: false, renueva: false, ahora: a(70)) == nil, "contestó: ya no")
    m.suelta()
    revisa(m.sigue(quiere: false, renueva: false, ahora: a(80)) == false, "«Que siga» siempre se manda")
}

// La pestaña prestada, la página que cambia y la lectura vaciada
do {
    var t = E.Turno(); t.aLaVista = true; t.corto = true
    t.yaEscribia(teclado: true, ahora: t0)
    revisa(E.porque(t, ahora: a(900), alFrente: true) == .escribe && E.quieta(t), "prestada con Juan escribiendo: sigue siendo suya")
    t.teclado(false, ahora: a(900))
    revisa(E.porque(t, ahora: a(950), alFrente: true) == .escribe, "cerró el teclado: un minuto más")
    revisa(E.porque(t, ahora: a(900 + E.topePrestada), alFrente: true) == nil, "sin nada privado, se suelta al minuto")
    t.corto = false
    revisa(E.porque(t, ahora: a(900 + E.topePrestada), alFrente: true) == .escribe && E.porque(t, ahora: a(900 + E.tope), alFrente: true) == nil, "con algo privado a la vista, 10 min")
    var f = E.Turno(); f.aLaVista = true; f.corto = true; f.yaEscribia(teclado: false, ahora: t0)
    revisa(E.porque(f, ahora: a(30), alFrente: true) == .escribe && E.porque(f, ahora: a(61), alFrente: true) == nil, "el cursor sin teclado en pantalla no la guarda para siempre")
    revisa(E.faltaPrestada("abrir", t0, ahora: t0) == 4 && E.faltaPrestada("leer", t0, ahora: a(3)) == 1, "recién prestada, el paso espera lo que falta de los 4 s")
    revisa(E.faltaPrestada("abrir", t0, ahora: a(4)) == nil && E.faltaPrestada("abrir", nil, ahora: t0) == nil, "cumplidos los 4 s, o en su propia pestaña, no espera")
    revisa(E.faltaPrestada("bandeja", t0, ahora: t0) == nil, "la bandeja no espera")
    revisa(E.faltaPrestada("tarjeta", t0, ahora: t0) == nil, "la tarjeta tampoco: nunca va en la prestada")
    revisa(E.faltaPrestada("abrir", t0, ahora: a(-60)) == 4, "si cambia la hora del teléfono, nunca espera más de 4 s")
    revisa(E.siguePrestada(true, prestamo: "p1", pedido: "p1"), "tras la espera, el paso del mismo pedido corre")
    revisa(!E.siguePrestada(false, prestamo: "p1", pedido: "p1") && !E.siguePrestada(true, prestamo: nil, pedido: "p1"), "si el préstamo terminó mientras esperaba, no corre")
    revisa(!E.siguePrestada(true, prestamo: "p2", pedido: "p1") && !E.siguePrestada(true, prestamo: nil, pedido: nil) && !E.siguePrestada(true, prestamo: "p1", pedido: nil), "si es de otro pedido, o no dice de cuál, tampoco")
    revisa(E.respuesta("abrir", .toca, aLaVista: true, prestada: true, privada: false) == .espera && E.respuesta("abrir", .escribe, aLaVista: true, prestada: false, privada: false) == .espera, "si Juan la usa, prestada o no, el paso espera")
    revisa(E.usaJuan["juan"] as? Bool == true && E.usaJuan["no_disponible"] as? Bool == true && E.usaJuan["ok"] as? Bool == false && E.usaJuan.count == 3, "y al Hub solo le llega que la usa Juan: nada de la página")
}
do {
    var t = E.Turno(); t.aLaVista = true
    t.teclado(true, ahora: t0); t.otraPagina(); t.teclado(false, ahora: a(1))
    revisa(!t.tocoEsta && E.porque(t, ahora: a(2)) == .escribe, "la página nueva se puede preparar, y sigue siendo suya hasta saber qué es")
    var privada = t; privada.yaSeVio(privada: true)
    revisa(E.porque(privada, ahora: a(300)) == .escribe, "la nueva también es privada (el código tras la clave): sigue siendo suya")
    t.yaSeVio(privada: false)
    revisa(E.porque(t, ahora: a(10)) == .toca && E.porque(t, ahora: a(30)) == nil, "la nueva no es privada: se suelta")
    var u = E.Turno(); u.aLaVista = true
    u.teclado(true, ahora: t0); u.otraPagina(); u.teclado(false, ahora: a(1)); u.teclado(true, ahora: a(2)); u.teclado(false, ahora: a(3)); u.yaSeVio(privada: false)
    revisa(E.porque(u, ahora: a(300)) == .escribe, "si ya escribió en la nueva, es suya")
}
revisa(E.sinLoSuyo(["ok": true, "texto": "x"])[E.quitado] as? Bool == true && E.sinLoSuyo(["ok": true, "cambio": "x"])[E.quitado] == nil, "la lectura vaciada queda marcada; la que no perdió nada, no")

// El cursor y el zoom
do {
    var t = E.Turno()
    revisa(!E.quieta(t), "recién abierta: se prepara")
    t.tocoEsta = true; revisa(E.quieta(t), "ya la tocó: no se le mueve nada")
    t.tocoEsta = false; t.teclado = true; revisa(E.quieta(t), "con el teclado abierto, tampoco")
}

revisa(E.devuelveCompleta(puesto: "usuario", ahora: "clave") && !E.devuelveCompleta(puesto: "clave", ahora: "clave") && !E.devuelveCompleta(puesto: nil, ahora: "clave"), "si el sitio pasa al paso siguiente, la página vuelve completa; con el mismo paso, nada se mueve")

// iOS cerró la página
do {
    revisa(E.alMorir(deJuan: true, aLaVista: false, antes: nil, ahora: t0) == .avisar && E.alMorir(deJuan: false, aLaVista: true, antes: nil, ahora: t0) == .avisar, "con Juan en ella: se le dice, nunca se recarga en silencio")
    revisa(E.alMorir(deJuan: false, aLaVista: false, antes: nil, ahora: t0) == .recargar, "si solo trabaja el agente, se abre otra vez")
    revisa(E.alMorir(deJuan: false, aLaVista: false, antes: a(-30), ahora: t0) == .avisar && E.alMorir(deJuan: false, aLaVista: false, antes: a(-200), ahora: t0) == .recargar, "dos veces seguidas: no se insiste")
}

// Ya entró: lo llevan a la página del encargo (Juan, 31-dic-2026)
do {
    let meta = "https://dashboard.ejemplo.com/apps/7/settings/keys"
    let inicio = E.Ahora(url: "https://dashboard.ejemplo.com/apps", quieta: 5)
    func con(_ f: (inout E.Ahora) -> Void) -> E.Ahora { var x = inicio; f(&x); return x }
    revisa(E.trasEntrar(pidio: true, inicio, meta: meta) == .lleva(meta), "tras entrar cae en el inicio del sitio: se le lleva a la página del encargo")
    revisa(E.trasEntrar(pidio: true, con { $0.url = meta + "/" }, meta: meta) == .suelta, "si el sitio ya lo dejó ahí, no se recarga: el agente sigue")
    revisa(E.trasEntrar(pidio: true, inicio, meta: nil) == .suelta, "sin una página pedida, el agente sigue desde donde quedó")
    revisa(E.trasEntrar(pidio: false, inicio, meta: meta) == .espera, "si nunca hubo una entrada, no se mueve nada")
    for u in ["https://dashboard.ejemplo.com/login", "https://ejemplo.com/two_step_verification/", "https://ejemplo.com/es/verificación", "https://ejemplo.com/checkpoint/1", "https://accounts.ejemplo.com/v3", "https://ejemplo.com/#/login", "https://ejemplo.com/v3/signin/challenge/dp", "https://ejemplo.com/approve", "https://ejemplo.com/device", "https://ejemplo.com/device/code", "https://ejemplo.com/authorize", "https://ejemplo.com/oauth2/authorize"] {
        revisa(E.trasEntrar(pidio: true, con { $0.url = u }, meta: meta) == .espera, "con la verificación pendiente se espera: \(u)")
    }
    revisa(E.trasEntrar(pidio: true, con { $0.delicada = true }, meta: meta, dijo: true) == .espera, "si la página todavía pide algo privado, no se mueve ni con «Listo»")
    revisa(E.trasEntrar(pidio: true, con { $0.teclado = true }, meta: meta, dijo: true) == .espera, "con Juan escribiendo, nunca")
    revisa(E.trasEntrar(pidio: true, con { $0.ocupada = true }, meta: meta) == .espera, "con un paso o una tarjeta de por medio, tampoco")
    revisa(E.trasEntrar(pidio: true, con { $0.quieta = 2 }, meta: meta) == .espera && E.trasEntrar(pidio: true, con { $0.cargando = true }, meta: meta) == .espera, "la página nueva tiene un momento para pedir el código")
    revisa(E.trasEntrar(pidio: true, con { $0.toco = 3 }, meta: meta) == .espera && E.trasEntrar(pidio: true, con { $0.toco = 9 }, meta: meta) == .lleva(meta), "si acaba de tocarla, se le espera")
    revisa(E.trasEntrar(pidio: true, con { $0.quieta = 0; $0.toco = 0 }, meta: meta, dijo: true) == .lleva(meta), "con «Listo, sigue» no se espera más")
    revisa(E.trasEntrar(pidio: true, inicio, meta: "https://otra.com/x") == .suelta && E.trasEntrar(pidio: true, inicio, meta: "https://ejemplo.com/login") == .suelta, "a otro sitio o de vuelta a la entrada, no se le lleva")
    revisa(E.familia(meta) == "ejemplo.com" && E.familia("https://app.ejemplo.com.gt/x") == "ejemplo.com.gt" && E.familia("http://ejemplo.com") == "" && E.familia("https://ejemplo.com") == "ejemplo.com", "el sitio, sin su subdominio")
    revisa(["devices", "device-list", "approved", "authorized-apps", "authors"].allSatisfy { !E.pareceEntrada("https://ejemplo.com/" + $0) }, "la lista de aparatos o de apps no es la entrada")
    revisa(!E.pareceEntrada("https://ejemplo.com/author/ana") && !E.pareceEntrada("https://ejemplo.com/inicio?next=/login") && E.pareceEntrada("x"), "parecida no es: «author» o lo de después de «?»")
}

// El formulario en un marco de otro dominio
do {
    revisa(E.deMarco(["id": "123", "entrar": true])?.entrar == true && E.deMarco(["id": "", "entrar": true]) == nil && E.deMarco(["entrar": true]) == nil && E.deMarco("x") == nil, "el aviso de un marco: su número y un sí o no")
    revisa(E.hayMarco(["1": t0], ahora: a(5)) && !E.hayMarco(["1": t0], ahora: a(E.venceMarco)) && !E.hayMarco([:], ahora: t0), "un marco que se fue deja de contar")
    let vuelta = E.renovar(["1": t0], ahora: a(300))
    revisa(E.hayMarco(vuelta, ahora: a(300)) && E.hayMarco(vuelta, ahora: a(304)), "al volver a la app, el marco que ya avisó sigue contando hasta que repita")
    revisa(!E.hayMarco(vuelta, ahora: a(300 + E.venceMarco)) && E.renovar([:], ahora: t0).isEmpty, "si ya no está, vence solo; sin marcos no inventa ninguno")
    revisa(!E.jsMarco.contains(".value") && !E.jsMarco.contains("keydown") && !E.jsMarco.contains("addEventListener('input"), "nunca lee un valor ni escucha las teclas")

    /// Corre el script en una página de mentira y devuelve lo que avisó: "" si nada.
    func avisa(marco: Bool = true, host: String = "ejemplo.com", ruta: String = "/", ancho: Int = 400, campo: String) -> String {
        let js = JSContext()!
        js.evaluateScript("""
        var dichos = [], window = this; window.top = \(marco ? "{}" : "window");
        var innerWidth = \(ancho), innerHeight = 400, location = { hostname: '\(host)', pathname: '\(ruta)' };
        var webkit = { messageHandlers: { almaMarco: { postMessage: function (m) { dichos.push(m); } } } };
        function setInterval() {} function setTimeout() {} function addEventListener() {}
        function getComputedStyle(e) { return { visibility: e.oculto ? 'hidden' : 'visible', display: 'block', opacity: '1' }; }
        function C(o) { o.getBoundingClientRect = function () { return { width: 200, height: 40 }; }; o.getAttribute = function () { return o.ac || ''; };
          Object.defineProperty(o, 'value', { get: function () { dichos.push('LEYO'); return ''; } }); return o; }
        var campos = [\(campo)], document = { querySelectorAll: function () { return campos; } };
        """)
        js.evaluateScript(E.jsMarco)
        return js.evaluateScript("dichos.map(function (m) { return m === 'LEYO' ? m : String(m.entrar); }).join(',')")?.toString() ?? "?"
    }
    revisa(avisa(campo: "C({ type: 'password' })") == "true", "una contraseña a la vista en un marco: avisa")
    revisa(avisa(host: "cuentas.ejemplo.com", ruta: "/auth/signin", campo: "C({ type: 'text' })") == "true", "el paso del usuario en una página de entrar: avisa")
    revisa(avisa(campo: "C({ type: 'email' })") == "", "un boletín en un marco cualquiera no es entrar")
    revisa(avisa(ancho: 1, campo: "C({ type: 'password' })") == "" && avisa(campo: "C({ type: 'password', oculto: true })") == "", "un marco o un campo escondido no cuenta")
    revisa(avisa(marco: false, campo: "C({ type: 'password' })") == "", "en la página principal no corre: ahí está el detector")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
