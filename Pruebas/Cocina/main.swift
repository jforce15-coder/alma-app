// Pruebas de Alma en la Cocina (Alma/CocinaReglas.swift): leer tema_cocina, limpiar el contexto de la página y el evento
// que va a la página.
//   swiftc Alma/CocinaReglas.swift Pruebas/Cocina/main.swift -o /tmp/cocina && /tmp/cocina
// Las corre el robot en cada PR (testflight.yml, «Probar Alma en la Cocina»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CocinaReglas

revisa(C.herramienta == "tema_cocina", "la herramienta es tema_cocina (la misma del Hub, apps-script/voz.js)")
revisa(C.tema(["cocina": true]) == true && C.tema(["cocina": false]) == false, "sí y no, como booleano")
revisa(C.tema(["cocina": NSNumber(value: true)]) == true && C.tema(["cocina": NSNumber(value: 0)]) == false, "como número de JSON")
revisa(C.tema(["cocina": " Sí "]) == true && C.tema(["cocina": "false"]) == false, "como texto")
revisa(C.tema([:]) == nil && C.tema(["cocina": "quizá"]) == nil && C.tema(["cocina": NSNumber(value: 7)]) == nil, "lo que no se entiende no mueve nada")

revisa(C.contexto(nil) == nil && C.contexto(3) == nil && C.contexto("   \n ") == nil, "sin texto no hay contexto")
revisa(C.contexto("  COCINA (lo que Juan ve): paso 6  ") == "COCINA (lo que Juan ve): paso 6", "el contexto va sin espacios de más")
let largo = C.contexto(String(repeating: "a", count: 5000)) ?? ""
revisa(largo.count == C.tope && largo.hasSuffix("…"), "el contexto largo se corta en el tope")

let e = C.evento(cocina: false)
revisa(e["tipo"] as? String == "tema_cocina" && e["cocina"] as? Bool == false, "el evento para la página: tipo tema_cocina y cocina")
revisa(C.paso(cocina: true) != C.paso(cocina: false), "el registro dice si volvió o salió de la cocina")

print(fallos == 0 ? "Cocina: todo bien" : "Cocina: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
