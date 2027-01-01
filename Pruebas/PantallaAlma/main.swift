// Pruebas de abrir una pantalla de Alma en una llamada (Alma/PantallaAlmaReglas.swift): la lista, el evento para la
// página y lo que contesta la herramienta.
//   swiftc Alma/PantallaAlmaReglas.swift Pruebas/PantallaAlma/main.swift -o /tmp/pantalla && /tmp/pantalla
// Las corre el robot en cada PR (testflight.yml, «Probar abrir una pantalla de Alma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PantallaAlmaReglas

revisa(P.herramienta == "abrir_pantalla", "la herramienta es abrir_pantalla (la misma del Hub, apps-script/manos.js)")
revisa(P.pantallas.map { $0.clave } == ["entretenimiento", "musica", "lectura", "notas", "casa", "cocina", "tablero"], "la misma lista que VOZ_PANTALLAS_ del Hub")
revisa(P.clave(["pantalla": "entretenimiento"]) == "entretenimiento", "Entretenimiento se entiende")
revisa(P.clave(["pantalla": " Música "]) == "musica", "con mayúscula, acento y espacios")
revisa(P.clave(["pantalla": "ajustes"]) == nil && P.clave(["pantalla": "../inicio"]) == nil && P.clave([:]) == nil && P.clave(["pantalla": 3]) == nil, "lo que no es de la lista no abre nada")

let e = P.evento("entretenimiento")
revisa(e["tipo"] as? String == "abrir_pantalla" && e["pantalla"] as? String == "entretenimiento", "el evento para la página: tipo abrir_pantalla y la pantalla")

let si = P.respuesta(clave: "entretenimiento", aLaVista: true)
revisa(si.abierta && si.texto.contains("\"abierta\":true") && si.texto.contains("Entretenimiento"), "a la vista: se abre y lo dice")
let bloq = P.respuesta(clave: "entretenimiento", aLaVista: false)
revisa(!bloq.abierta && bloq.texto.contains("\"abierta\":false") && !bloq.texto.contains("Listo"), "con el teléfono bloqueado no dice que la abrió")
let no = P.respuesta(clave: nil, aLaVista: true)
revisa(!no.abierta && no.texto.contains("no digas que la abriste"), "una pantalla que no existe: no se abre")
revisa(P.paso(clave: "musica", abierta: true) != P.paso(clave: "musica", abierta: false), "el registro dice si se abrió")

print(fallos == 0 ? "Pantalla de Alma: todo bien" : "Pantalla de Alma: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
