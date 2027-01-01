// Pruebas de la instrucción completa de Los 4 (Alma/InstruccionReglas.swift; Juan, 31-dic-2026): la frase corta siempre cabe y
// lo que no cabe se lee entero al abrirla. Nunca se pierde una palabra.
// Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/InstruccionReglas.swift Alma/GuiaPaginaReglas.swift Alma/EntrarReglas.swift Pruebas/Instruccion/main.swift -o /tmp/instruccion && /tmp/instruccion
// Las corre el robot en cada PR (testflight.yml, «Probar la instrucción completa de Los 4»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias I = InstruccionReglas

do {
    let t = I.de("Copia «App ID»")
    revisa(t.corta == "Copia «App ID»" && !t.seAbre && t.dicho == t.corta, "corta y sin más que decir: se ve toda y no se abre")
    let d = I.de("Copia «App ID»", detalle: "Está en Settings › API keys and IDs. No es la Organization ID.")
    revisa(d.corta == "Copia «App ID»" && d.seAbre && d.completa.contains("No es la Organization ID"), "con detalle: se abre y dice dónde está y qué no tocar")
    revisa(d.dicho.contains("Copia «App ID»") && d.dicho.contains("Organization ID"), "VoiceOver lo dice todo sin abrirla")
}

// (d) un texto de 300 letras
do {
    let palabra = "palabra ", largo = String(String(repeating: palabra, count: 40).prefix(299)) + "."
    let t = I.de(largo)
    revisa(largo.count == 300 && t.corta.count < 60 && t.corta.hasSuffix("…") && !t.corta.contains("palabr…"), "300 letras: la frase corta cabe y no parte una palabra")
    revisa(t.seAbre && t.completa == largo, "300 letras: al abrirla están todas")
    let c = I.de(largo, detalle: "Y esto también.")
    revisa(c.completa.hasPrefix(largo) && c.completa.hasSuffix("Y esto también."), "con detalle, primero la frase entera y después el detalle")
}

do {
    let t = I.de("Entra en tu cuenta de Ejemplo. Después abre la pestaña de ajustes y copia el identificador de la aplicación.")
    revisa(t.corta == "Entra en tu cuenta de Ejemplo" && t.completa.contains("identificador"), "si cabe una idea completa, corta ahí")
    revisa(I.de(String(repeating: "x", count: 90)).corta.count < 60, "una sola palabra larguísima también cabe")
    revisa(I.de("  Copia\n el   dato ").corta == "Copia el dato", "los renglones y espacios de más no cuentan")
    revisa(I.de(String(repeating: "a", count: 59)).seAbre == false && I.de(String(repeating: "a", count: 60)).seAbre, "menos de 60 letras se ve entera")
    revisa(I.de("").corta.isEmpty && !I.de("").seAbre, "vacía, nada")
}

// La guía de la página que se abre desde Ajustes › Llaves
do {
    typealias G = GuiaPaginaReglas
    let t = Date(), d: [String: Any] = ["accion": "guia", "url": "https://dashboard.ejemplo.com/apps", "que": "Copia «App ID»", "nombre": "App ID", "detalle": "No es la Organization ID."]
    let g = G.guia(d, ahora: t)
    revisa(g?.que == "Copia «App ID»" && g?.nombre == "App ID", "la guía trae qué hacer y su nombre en la página")
    revisa(G.seVe(g, en: "https://www.ejemplo.com/login", ahora: t) && !G.seVe(g, en: "https://otra.com/", ahora: t) && !G.seVe(nil, en: "https://ejemplo.com", ahora: t), "solo se ve en ese sitio")
    revisa(!G.seVe(g, en: "https://ejemplo.com", ahora: t.addingTimeInterval(G.dura)), "si se olvida, se quita sola")
    for (k, v) in [("url", "javascript:alert(1)"), ("url", "http://ejemplo.com"), ("que", ""), ("nombre", " ")] {
        var x = d; x[k] = v
        revisa(G.guia(x, ahora: t) == nil, "sin \(k) buena no hay guía")
    }
}

// Después de entrar: llega una vez y no se le devuelve
do {
    typealias G = GuiaPaginaReglas
    let guia = "https://dashboard.ejemplo.com/apps"
    let en = { (u: String, q: TimeInterval) in EntrarReglas.Ahora(url: u, quieta: q) }
    var r = G.tras(pidio: true, en(guia, 30), meta: guia, guia: guia)
    revisa(!r.pidio && r.lleva == nil, "entró y cayó en la página de la guía: llegó")
    r = G.tras(pidio: r.pidio, en("https://dashboard.ejemplo.com/apps/1/settings", 30), meta: guia, guia: guia)
    revisa(!r.pidio && r.lleva == nil, "y al avanzar no se le devuelve")
    r = G.tras(pidio: true, EntrarReglas.Ahora(url: guia + "/", cargando: true), meta: nil, guia: guia)
    revisa(!r.pidio, "llegó aunque la página todavía cargue: seguir enseguida tampoco lo devuelve")
    r = G.tras(pidio: true, en("https://dashboard.ejemplo.com/home", 30), meta: guia, guia: guia)
    revisa(!r.pidio && r.lleva == guia, "si cayó en otra parte, se le lleva una vez")
    r = G.tras(pidio: true, en("https://dashboard.ejemplo.com/home", 30), meta: nil, guia: guia)
    revisa(!r.pidio && r.lleva == nil, "sin página a dónde llevarlo, se suelta y queda apagado")
    r = G.tras(pidio: true, en("https://dashboard.ejemplo.com/login/2fa", 30), meta: guia, guia: guia)
    revisa(r.pidio && r.lleva == nil, "con la segunda verificación pendiente, espera")
    r = G.tras(pidio: true, en("https://dashboard.ejemplo.com/home", 0), meta: guia, guia: guia)
    revisa(r.pidio && r.lleva == nil, "recién cambió la página: espera")
    var d = en(guia, 30); d.delicada = true
    revisa(G.tras(pidio: true, d, meta: guia, guia: guia).pidio, "si la misma página todavía pide entrar, espera")
    revisa(!G.tras(pidio: false, en("https://dashboard.ejemplo.com/home", 30), meta: guia, guia: guia).pidio, "sin entrada de por medio, nada")
}

// Solo el inicio de Alma pone una guía
do {
    let de = { (e: String, s: String, p: Int, f: Bool, i: Bool) in GuiaPaginaReglas.deAlma(esquema: e, sitio: s, puerto: p, principal: f, enInicio: i) }
    revisa(de("https", "hub.spacioam.com", 0, true, true) && de("https", "hub.spacioam.com", 443, true, true), "el inicio de Alma, sí")
    revisa(!de("http", "hub.spacioam.com", 0, true, true) && !de("https", "hub.spacioam.com", 8443, true, true), "sin candado o por otro puerto, no")
    revisa(["spacioam.com", "otra.hub.spacioam.com", "hub.spacioam.com.ejemplo.com", ""].allSatisfy { !de("https", $0, 0, true, true) }, "otro sitio, no")
    revisa(!de("https", "hub.spacioam.com", 0, false, true), "un marco adentro, no")
    revisa(!de("https", "hub.spacioam.com", 0, true, false), "otra página del Hub, no")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
