// Pruebas de «Compartir» a Notas (Alma/CompartirReglas.swift; Hub Decisión 148).
//   swiftc Alma/CompartirReglas.swift Pruebas/Compartir/main.swift -o /tmp/compartir && /tmp/compartir
// Las corre el robot en cada PR (testflight.yml, «Probar Compartir a Notas»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

revisa(CompartirReglas.texto(["  Una idea \n"], enlace: nil) == "Una idea", "el texto va sin espacios de sobra")
revisa(CompartirReglas.texto(["Mira esto"], enlace: "https://x.co/a") == "Mira esto\nhttps://x.co/a", "el enlace va con su texto")
revisa(CompartirReglas.texto(["Mira https://x.co/a"], enlace: "https://x.co/a") == "Mira https://x.co/a", "un enlace que ya está no se repite")
revisa(CompartirReglas.texto(["Igual", "Igual"], enlace: nil) == "Igual", "el mismo texto dos veces va una")
revisa(CompartirReglas.texto(["", " \n"], enlace: " ") == nil, "sin texto no hay nota")

let nube = "https://www.icloud.com/notes/0abc"
revisa(CompartirReglas.faltaLaNota([], enlace: nube) && CompartirReglas.faltaLaNota([nube], enlace: nil), "en «Colaborar» solo llega el enlace: se dice, no se guarda")
revisa(!CompartirReglas.faltaLaNota(["Mi idea"], enlace: nube) && !CompartirReglas.faltaLaNota([], enlace: "https://x.co/a") && !CompartirReglas.faltaLaNota([], enlace: nil), "con el texto, u otro enlace, sí se guarda")

let id = CompartirReglas.nuevoId()
revisa(CompartirReglas.esId(id) && id.count == 21 && id != CompartirReglas.nuevoId(), "cada nota lleva su id, como los del Hub")
revisa(!CompartirReglas.esId("url") && !CompartirReglas.esId("n123"), "otra cosa del llavero no es una nota")

let feo = "Dijo \"hola\"); alert(1)\u{2028}</script> ñ 🙂"
if let js = CompartirReglas.js(id: id, texto: feo) {
    revisa(!js.contains("\u{2028}") && js.contains("\\\"hola\\\"") && js.contains(id), "el texto viaja como dato, nunca como código")
    revisa(js.hasPrefix("!!(window.AlmaNotas && AlmaNotas.recibir.apply(null, ["), "la página contesta si ya la tiene")
} else { revisa(false, "una nota se puede entregar") }
revisa(CompartirReglas.js(id: "x", texto: "a") == nil, "sin id válido no se entrega")

exit(fallos == 0 ? 0 : 1)
