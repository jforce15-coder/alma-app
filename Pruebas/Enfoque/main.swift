// Pruebas del modo enfoque (Alma/EnfoqueReglas.swift; Juan, 13-dic-2026): qué le toca a Juan en una frase con verbo, que
// el JavaScript único diga lo mismo que Swift (se corre en JavaScriptCore) y que no tenga con qué escribir, enviar ni pagar.
// Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/EnfoqueReglas.swift Alma/TeTocaReglas.swift Pruebas/Enfoque/main.swift -o /tmp/enfoque && /tmp/enfoque
// Las corre el robot en cada PR (testflight.yml, «Probar el modo enfoque»).
import Foundation
import JavaScriptCore

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias E = EnfoqueReglas

// Las frases (una frase con verbo, las mismas del Hub)
do {
    revisa(E.frase(.clave, sitio: "airbnb.com") == "Inicia sesión en airbnb.com", "«Inicia sesión en airbnb.com»")
    revisa(E.teToca(.clave, sitio: "airbnb.com") == "Te toca: inicia sesión en airbnb.com", "la píldora: «Te toca: inicia sesión en airbnb.com»")
    revisa(E.frase(.pago, sitio: "") == "Aprueba el pago en la página", "sin sitio dice «la página»")
    revisa(E.Motivo.allCases.allSatisfy { E.frases[$0] != nil }, "cada motivo tiene su frase")
    revisa(E.Motivo.allCases.allSatisfy { m in TeTocaReglas.Que(rawValue: m.rawValue)?.dePagina == true }, "cada motivo es un aviso de «Te toca a ti»")
    let a = TeTocaReglas.Aviso(rol: "navegador", nombre: "Navegador", que: .tarjeta, sitio: "sitio.example")
    revisa(a.accion == E.frase(.tarjeta, sitio: "sitio.example"), "«Te toca a ti» usa la misma frase")
}

// Cuándo se prepara la pantalla
do {
    let entrar = E.Visto(motivo: "clave", paso: "entrar"), pago = E.Visto(motivo: "pago"), nada = E.Visto()
    revisa(entrar.entrar && !E.Visto(motivo: "clave").entrar, "la página de entrar sin contraseña cuenta como pantalla privada")
    revisa(pago.deJuan == "pago" && E.Visto(motivo: "acceso").deJuan == "acceso" && entrar.deJuan == nil, "el pago y dar acceso son de Juan sin ser privados")
    revisa(E.enfocar(aLaVista: true, privada: false, visto: entrar) && E.enfocar(aLaVista: true, privada: true, visto: nada), "a la vista de Juan y con algo que le toca: se enfoca")
    revisa(!E.enfocar(aLaVista: false, privada: true, visto: entrar), "en la tarjeta chica o en el garaje, nunca")
    revisa(!E.enfocar(aLaVista: true, privada: false, visto: nada), "sin nada que le toque, se suelta")
    revisa(E.preparar.contains("'" + E.estiloFabrica + "'") && E.estiloFabrica == "atenuar", "de fábrica, «atenuar» (hasta que Juan elija en el banco)")
}

// El JavaScript único: lo mismo que Swift, en JavaScriptCore (sin página: lo de arriba no toca el DOM)
do {
    let js = JSContext()!
    var error: String?
    js.exceptionHandler = { _, e in error = e?.toString() }
    js.evaluateScript("var window = this;")
    js.evaluateScript(E.script)
    revisa(error == nil, "el script carga sin página (\(error ?? "sin error"))")
    let api = js.evaluateScript("Object.keys(window.__almaEnfoque).sort().join(',')")?.toString() ?? ""
    revisa(api == "detectar,estilos,frase,frases,preparar,soltar,teToca,vigilar", "lo que expone: \(api)")
    for m in E.Motivo.allCases {
        let f = js.evaluateScript("window.__almaEnfoque.frase('\(m.rawValue)', 'airbnb.com')")?.toString()
        let t = js.evaluateScript("window.__almaEnfoque.teToca('\(m.rawValue)', '')")?.toString()
        revisa(f == E.frase(m, sitio: "airbnb.com") && t == E.teToca(m, sitio: ""), "la frase de «\(m.rawValue)» es la misma en el JS y en Swift")
    }
    let n = js.evaluateScript("Object.keys(window.__almaEnfoque.frases).length")?.toInt32() ?? 0
    revisa(Int(n) == E.Motivo.allCases.count, "el JS no tiene motivos que Swift no conoce")
    let estilo = js.evaluateScript("window.__almaEnfoque.estilos.indexOf('\(E.estiloFabrica)') >= 0")?.toBool() ?? false
    revisa(estilo, "el estilo de fábrica existe en el JS")
}

// Nunca escribe, envía ni paga (pirámide: que el JS no tenga con qué)
do {
    let s = E.script
    let prohibido = [".value =", ".value=", "submit(", "requestSubmit", "execCommand", "insertText", "setRangeText", "KeyboardEvent", "dispatchEvent", "fetch(", "XMLHttpRequest", "sendBeacon"]
    for p in prohibido { revisa(!s.contains(p), "el JS no tiene «\(p)»") }
    revisa(s.components(separatedBy: ".click()").count - 1 == 1, "un solo toque en todo el JS (el botón «Iniciar sesión» que lleva al formulario)")
    revisa(s.contains("if (f && campos(f).length) continue;"), "nunca toca el botón final de un formulario con campos")
}

print(fallos == 0 ? "OK: modo enfoque" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
