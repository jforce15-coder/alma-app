// Pruebas del modo enfoque (Alma/EnfoqueReglas.swift; Juan, 13-dic-2026): qué le toca a Juan en una frase con verbo, que
// el JavaScript único diga lo mismo que Swift (se corre en JavaScriptCore) y que no tenga con qué escribir, enviar ni pagar.
// Corren solas, sin iOS, desde la raíz del repo (en una Mac):
//   swiftc Alma/EnfoqueReglas.swift Alma/TeTocaReglas.swift Alma/RocaTokens.swift Pruebas/Enfoque/main.swift -o /tmp/enfoque && /tmp/enfoque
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

// Señalar lo que se pide por su nombre: el nombre va como dato, nunca como código
do {
    let j = E.senalar("App \"ID\"); alert(1); (\\")
    revisa(j.contains(#"[""# + #"App \"ID\"); alert(1); (\\"#) && j.contains("soloVer: true, soloMarca: true"), "un nombre con comillas no se sale de su texto, y solo se marca: \(j)")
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
    revisa(api == "detectar,encuadre,estilos,frase,fraseBoton,frases,pedir,preparar,soltar,teToca,vigilar,zona,zoom", "lo que expone: \(api)")
    for m in E.Motivo.allCases {
        let f = js.evaluateScript("window.__almaEnfoque.frase('\(m.rawValue)', 'airbnb.com')")?.toString()
        let t = js.evaluateScript("window.__almaEnfoque.teToca('\(m.rawValue)', '')")?.toString()
        revisa(f == E.frase(m, sitio: "airbnb.com") && t == E.teToca(m, sitio: ""), "la frase de «\(m.rawValue)» es la misma en el JS y en Swift")
    }
    let n = js.evaluateScript("Object.keys(window.__almaEnfoque.frases).length")?.toInt32() ?? 0
    revisa(Int(n) == E.Motivo.allCases.count, "el JS no tiene motivos que Swift no conoce")
    let estilo = js.evaluateScript("window.__almaEnfoque.estilos.indexOf('\(E.estiloFabrica)') >= 0")?.toBool() ?? false
    revisa(estilo, "el estilo de fábrica existe en el JS")

    // El zoom al área: los mismos números y el mismo encuadre en el JS y en Swift
    func num(_ x: String) -> Double { js.evaluateScript(x)?.toDouble() ?? .nan }
    revisa(num("window.__almaEnfoque.zoom.aire") == E.aire && num("window.__almaEnfoque.zoom.aireMin") == E.aireMin
        && num("window.__almaEnfoque.zoom.escalaMax") == E.escalaMax && num("window.__almaEnfoque.zoom.escalaMin") == E.escalaMin
        && num("window.__almaEnfoque.zoom.letraMax") == E.letraMax, "cuánto zoom: los mismos números en el JS y en Swift")
    let lev = [num("window.__almaEnfoque.zoom.levantar[0]"), num("window.__almaEnfoque.zoom.levantar[1]")]
    let sol = [num("window.__almaEnfoque.zoom.soltar[0]"), num("window.__almaEnfoque.zoom.soltar[1]")]
    revisa(lev == RocaTokens.Resortes.levantar && sol == RocaTokens.Resortes.soltar, "el zoom entra con «levantar» y vuelve con «soltar» (los resortes de la roca)")
    // [x, y, ancho, alto, pantalla ancho, pantalla alto, arriba, letra]
    let casos: [[Double]] = [
        [780, 40, 360, 300, 1180, 820, 0, 16],      // el formulario de entrar en el iPad
        [20, 260, 350, 380, 390, 844, 0, 16],       // en el iPhone ya llena el ancho: quieto
        [880, 300, 160, 44, 1180, 820, 64, 15],     // un botón, con la píldora arriba
        [400, 300, 380, 280, 1180, 820, 0, 0],      // sin letra: el tope de 2,4
        [0, 0, 0, 10, 1180, 820, 0, 16],            // datos raros: quieto
        [100, 100, 300, 200, 560, 380, 0, 13],      // la tarjeta del mosaico
    ]
    for c in casos {
        let j = js.evaluateScript("JSON.stringify(window.__almaEnfoque.encuadre({x:\(c[0]),y:\(c[1]),ancho:\(c[2]),alto:\(c[3])},{ancho:\(c[4]),alto:\(c[5]),arriba:\(c[6])},\(c[7])))")?.toString() ?? ""
        let o = (try? JSONSerialization.jsonObject(with: Data(j.utf8))) as? [String: Double] ?? [:]
        let sw = E.encuadre(x: c[0], y: c[1], ancho: c[2], alto: c[3], pantallaAncho: c[4], pantallaAlto: c[5], arriba: c[6], letra: c[7])
        revisa(o["escala"] == sw.escala && o["x"] == sw.x && o["y"] == sw.y, "encuadre \(c): JS \(j) = Swift \(sw.escala), \(sw.x), \(sw.y)")
    }
    for m in E.Motivo.allCases.map(\.rawValue) + ["boton"] {
        revisa(js.evaluateScript("window.__almaEnfoque.zona('\(m)')")?.toString() == E.zona(m), "la zona de «\(m)» es la misma en el JS y en Swift (\(E.zona(m)))")
    }
    revisa(js.evaluateScript("window.__almaEnfoque.fraseBoton('Publicar cambios', 'airbnb.com')")?.toString() == E.fraseBoton("Publicar cambios", sitio: "airbnb.com"), "«Toca «Publicar cambios» en airbnb.com» igual en el JS y en Swift")
}

// El zoom: cuánto y cuándo (Juan, 13-dic-2026: zoom al área de la acción y zoom de vuelta al terminar)
do {
    let ipad = E.encuadre(x: 780, y: 40, ancho: 360, alto: 300, pantallaAncho: 1180, pantallaAlto: 820, letra: 16)
    revisa(ipad.escala == 1.75, "el formulario de entrar en el iPad crece hasta lo legible (letra de 16 → 28 px): \(ipad.escala)")
    let centro = (ipad.escala * (780 + 180) + ipad.x, ipad.escala * (40 + 150) + ipad.y)
    revisa(abs(centro.0 - 590) <= 1 && abs(centro.1 - 410) <= 1, "el centro del área queda en el centro de la pantalla")
    let tel = E.encuadre(x: 20, y: 260, ancho: 350, alto: 380, pantallaAncho: 390, pantallaAlto: 844, letra: 16)
    revisa(tel == E.Encuadre(), "en el iPhone, si el área ya llena el ancho, no se mueve")
    let grande = E.encuadre(x: 400, y: 300, ancho: 100, alto: 60, pantallaAncho: 1180, pantallaAlto: 820)
    revisa(grande.escala == E.escalaMax, "nunca más de 2,4 veces")
    let pil = E.encuadre(x: 880, y: 300, ancho: 160, alto: 44, pantallaAncho: 1180, pantallaAlto: 820, arriba: 64, letra: 15)
    let arribaDelArea = pil.escala * 300 + pil.y
    revisa(arribaDelArea >= 64, "el área no se mete debajo de la píldora «Te toca»")
    let entrar = E.Visto(motivo: "clave", paso: "entrar"), nada = E.Visto()
    revisa(E.modo(aLaVista: true, enTarjeta: false, privada: false, visto: entrar) == .preparar, "a la vista de Juan: zoom, velo y cursor listo")
    revisa(E.modo(aLaVista: false, enTarjeta: true, privada: true, visto: nada) == .verDeLejos, "en el mosaico, la tarjeta que necesita a Juan hace zoom (sin cursor)")
    revisa(E.modo(aLaVista: false, enTarjeta: true, privada: false, visto: nada) == .soltar, "las demás tarjetas siguen como están")
    revisa(E.modo(aLaVista: false, enTarjeta: false, privada: true, visto: entrar) == .soltar, "en el garaje, nunca")
    revisa(E.js(.verDeLejos).contains("soloVer: true") && E.js(.soltar) == E.soltar && E.js(.preparar) == E.preparar, "lo que corre la app en cada modo")
    revisa(E.zona("clave") == "entrar" && E.zona("pago") == "pago" && E.zona("acceso") == "permiso" && E.zona("") == "boton", "las cuatro áreas: entrar, pago, permiso y botón")
}

// Nunca escribe, envía ni paga (pirámide: que el JS no tenga con qué)
do {
    let s = E.script
    let prohibido = [".value =", ".value=", "submit(", "requestSubmit", "execCommand", "insertText", "setRangeText", "KeyboardEvent", "dispatchEvent", "fetch(", "XMLHttpRequest", "sendBeacon"]
    for p in prohibido { revisa(!s.contains(p), "el JS no tiene «\(p)»") }
    revisa(s.components(separatedBy: ".click()").count - 1 == 1, "un solo toque en todo el JS (el botón «Iniciar sesión» que lleva al formulario)")
    revisa(s.contains("if (f && campos(f).length) continue;"), "nunca toca el botón final de un formulario con campos")
    revisa(s.contains("if (!op.soloVer && d.motivo === 'clave'"), "en la tarjeta del mosaico (soloVer) no toca ni el botón «Iniciar sesión»")
    revisa(!s.contains("style.transform") && !s.contains("'transform'"), "el zoom usa scale/translate: nunca pisa el transform de la página")
}

print(fallos == 0 ? "OK: modo enfoque" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
