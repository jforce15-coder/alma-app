// Pruebas de Xbox en Entretenimiento (Alma/XboxReglas.swift; Juan, 17-dic-2026: «ya debería de venir con el user script
// instalado y a la corrección de la nueva URL corregida»): la cabecera del user script, dónde corre (@match), la nueva URL
// (play.xbox.com vuelve al sitio de siempre, sin pelear sin fin) y qué se queda en la pantalla. Las corre el robot en cada PR
// (testflight.yml, «Probar Entretenimiento»). El script de aquí es uno de mentira con la forma de Better xCloud.
import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias X = XboxReglas

let script = """
// ==UserScript==
// @name         Better xCloud
// @namespace    https://github.com/redphx
// @version      6.7.13
// @description  Improve Xbox Cloud Gaming (xCloud) experience
// @author       redphx
// @license      MIT
// @match        https://www.xbox.com/*/play*
// @match        https://www.xbox.com/*/auth/msa?*loggedIn*
// @run-at       document-start
// @grant        none
// ==/UserScript==
console.log("hola");
"""

// La cabecera
let c = X.cabecera(script)
revisa(c?.nombre == "Better xCloud", "lee el nombre")
revisa(c?.version == "6.7.13", "lee la versión")
revisa(c?.licencia == "MIT", "lee la licencia")
revisa(c?.matches == ["https://www.xbox.com/*/play*", "https://www.xbox.com/*/auth/msa?*loggedIn*"], "lee los dos @match")
revisa(X.valida(c) && X.usable(script), "Better xCloud de verdad se usa")
revisa(X.cabecera("console.log(1)") == nil && !X.usable("console.log(1)"), "sin cabecera no se usa")
revisa(!X.usable(script.replacingOccurrences(of: "Better xCloud", with: "Otro script")), "otro script no se usa")
revisa(!X.usable(script.replacingOccurrences(of: "// @version      6.7.13\n", with: "")), "sin versión no se usa")
revisa(!X.usable(script.replacingOccurrences(of: "www.xbox.com", with: "ejemplo.com")), "sin @match en xbox.com no se usa")
revisa(!X.usable(script + String(repeating: " ", count: X.pesoTope)), "uno que pesa de más no se usa")
revisa(X.fuente.scheme == "https" && X.fuente.host == "github.com" && X.fuente.path.hasPrefix("/redphx/"), "se baja solo de su fuente oficial")

// Dónde corre
let m = c?.matches ?? []
revisa(X.coincide(URL(string: "https://www.xbox.com/es-ES/play")!, matches: m), "corre en el inicio de Xbox")
revisa(X.coincide(URL(string: "https://www.xbox.com/es-ES/play/games/overcooked-2/BVJLKDG2TX8H")!, matches: m), "corre en un juego")
revisa(!X.coincide(URL(string: "https://play.xbox.com/")!, matches: m), "no corre en el sitio nuevo")
revisa(!X.coincide(URL(string: "https://login.live.com/oauth20_authorize.srf")!, matches: m), "no corre en el inicio de sesión")
revisa(!X.coincide(URL(string: "https://evil.example/https://www.xbox.com/es-ES/play")!, matches: m), "no corre en otra página que la nombra")
let env = X.envolver("console.log(1)", matches: m)
revisa(env.hasPrefix("(function(){") && env.hasSuffix("\n})();") && env.contains("console.log(1)") && env.contains("location.href"), "el script va envuelto y mira la dirección primero")

// Un nombre por control: tres controles iguales, en el mismo motor de JavaScript del iPad (solo en la Mac)
#if canImport(JavaScriptCore)
func pagina(_ href: String, antes: String = "", veces: Int = 1) -> JSContext {
    let js = JSContext()!
    js.evaluateScript("""
    var window=globalThis,location={href:"\(href)"};
    class Gamepad{constructor(i){this.i=i} get index(){return this.i} get id(){return "Xbox Wireless Controller Extended Gamepad"}}
    var g=[0,1,2].map(function(i){return new Gamepad(i)}),virtual={id:"Better xCloud Virtual Controller",index:0};\(antes)
    """)
    for _ in 0..<veces { js.evaluateScript(X.envolver(X.nombrarControles, matches: m)) }
    return js
}
func nombres(_ js: JSContext) -> [String] { js.evaluateScript("g.map(function(x){return x.id})")?.toArray() as? [String] ?? [] }
let unoPorControl = [1, 2, 3].map { "Control \($0) · Xbox Wireless Controller Extended Gamepad" }
let iguales = Array(repeating: "Xbox Wireless Controller Extended Gamepad", count: 3)
let casa = "https://www.xbox.com/es-ES/play"
revisa(nombres(pagina(casa)) == unoPorControl, "tres controles iguales, tres nombres")
revisa(nombres(pagina(casa, veces: 2)) == unoPorControl, "dos veces no lo nombra doble")
revisa(pagina(casa).evaluateScript("virtual.id")?.toString() == "Better xCloud Virtual Controller", "el control virtual de Better xCloud conserva su nombre")
revisa(nombres(pagina("https://login.live.com/oauth20_authorize.srf")) == iguales, "fuera de sus @match no cambia nada")
revisa(nombres(pagina(casa, antes: "Object.freeze(Gamepad.prototype);")) == iguales, "si la página no deja, quedan como antes")
let sinControles = pagina(casa, antes: "Gamepad=undefined;")
revisa(sinControles.exception == nil && nombres(sinControles) == iguales, "sin Gamepad no rompe la página")
#endif

// La nueva URL
revisa(X.inicio.absoluteString == "https://www.xbox.com/es-ES/play", "entra por el sitio de siempre")
revisa(X.corregida(URL(string: "https://play.xbox.com/products/BVJLKDG2TX8H/overcooked-2")!)?.absoluteString == "https://www.xbox.com/es-ES/play/games/overcooked-2/BVJLKDG2TX8H", "un juego del sitio nuevo va al mismo juego")
revisa(X.corregida(URL(string: "https://play.xbox.com/?xr=shellnav")!) == X.inicio, "el inicio del sitio nuevo va al inicio")
revisa(X.corregida(URL(string: "https://www.xbox.com/es-ES/play")!) == nil, "el sitio de siempre no se toca")

let t0 = Date(timeIntervalSince1970: 1_797_000_000)
let nuevo = URL(string: "https://play.xbox.com/es-ES/play")!
func hace(_ s: [TimeInterval]) -> [Date] { s.map { t0.addingTimeInterval(-$0) } }
let salida = X.salida(a: X.inicio)
revisa(salida.absoluteString == "https://play.xbox.com/migration/clear?returnUrl=https%3A%2F%2Fwww.xbox.com%2Fes-ES%2Fplay", "la salida es la puerta del mismo Xbox, de vuelta al sitio de siempre")
revisa(X.paso(nuevo, principal: true, vueltas: [], ahora: t0) == .ir(salida), "si cae en el sitio nuevo, sale por esa puerta")
let juegoNuevo = URL(string: "https://play.xbox.com/es-ES/play/games/overcooked-2/BVJLKDG2TX8H")!, juegoCasa = URL(string: "https://www.xbox.com/es-ES/play/games/overcooked-2/BVJLKDG2TX8H")!
revisa(X.corregida(juegoNuevo) == juegoCasa && X.paso(juegoNuevo, principal: true, vueltas: [], ahora: t0) == .ir(X.salida(a: juegoCasa)), "y vuelve al mismo juego")
revisa(X.vueltasTope == 8 && X.paso(nuevo, principal: true, vueltas: hace([1, 2, 3, 4, 5, 6, 7]), ahora: t0) == .ir(salida), "insiste: Xbox sortea en cada entrada")
let ocho = hace([1, 2, 3, 4, 5, 6, 7, 8])
revisa(X.paso(nuevo, principal: true, vueltas: ocho, ahora: t0) == .sigue, "pero no pelea sin fin")
revisa(X.insistio(nuevo, vueltas: ocho, ahora: t0) && !X.insistio(X.inicio, vueltas: ocho, ahora: t0), "y avisa solo en el sitio nuevo")
revisa(X.paso(nuevo, principal: true, vueltas: hace([60, 61, 62, 63, 64, 65, 66, 67]), ahora: t0) == .ir(salida), "las vueltas viejas no cuentan")
for v in [[], hace([2]), ocho] {
    revisa(X.paso(salida, principal: true, vueltas: v, ahora: t0) == .sigue && !X.insistio(salida, vueltas: v, ahora: t0), "la salida nunca se corta, la toque Alma o la toque Juan")
    revisa(X.paso(URL(string: "https://play.xbox.com/auth/msa?code=x")!, principal: true, vueltas: v, ahora: t0) == .sigue, "entrar a la cuenta en el sitio nuevo tampoco")
}
revisa(X.paso(URL(string: "https://play.xbox.com/migrationes")!, principal: true, vueltas: [], ahora: t0) == .ir(salida), "una que solo se parece sí se regresa")
revisa(X.enCasa(X.inicio) && X.enCasa(juegoCasa) && !X.enCasa(nuevo), "sabe cuándo ya está en el sitio de siempre")

// Qué se queda en la pantalla
revisa(X.paso(X.inicio, principal: true, vueltas: [], ahora: t0) == .sigue, "Xbox se queda")
revisa(X.paso(URL(string: "https://login.live.com/x")!, principal: true, vueltas: [], ahora: t0) == .sigue, "el inicio de sesión de Microsoft se queda")
revisa(X.paso(URL(string: "https://www.youtube.com/")!, principal: true, vueltas: [], ahora: t0) == .fuera, "otra página se abre en Safari")
revisa(X.paso(URL(string: "https://xbox.com.evil.example/")!, principal: true, vueltas: [], ahora: t0) == .fuera, "un dominio que solo se parece no se queda")
revisa(X.paso(URL(string: "http://www.xbox.com/")!, principal: true, vueltas: [], ahora: t0) == .nada, "sin https no se abre")
revisa(X.paso(URL(string: "https://cualquier.cosa/")!, principal: false, vueltas: [], ahora: t0) == .sigue, "los marcos de adentro siguen")
revisa(X.paso(nil, principal: true, vueltas: [], ahora: t0) == .nada, "sin dirección, nada")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Xbox: todo bien")
