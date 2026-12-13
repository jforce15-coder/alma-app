// Pruebas del micrófono de las páginas (Alma/MicrofonoReglas.swift, Juan 12-dic-2026).
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Alma/MicrofonoReglas.swift Pruebas/Microfono/main.swift -o /tmp/microfono && /tmp/microfono
// Las corre el robot en cada PR (testflight.yml, «Probar el micrófono de las páginas»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let d = MicrofonoReglas.decidir

// MARK: - Spacio AM: sin preguntar
revisa(d("hub.spacioam.com", "hub.spacioam.com") == .dar, "Música y la prueba (página de arriba del Hub) oyen sin preguntar")
revisa(d("spacioam.com", "spacioam.com") == .dar, "spacioam.com también")
revisa(d("HUB.Spacioam.com", "hub.spacioam.com") == .dar, "en mayúsculas también")
revisa(d("hub.spacioam.com", "www.spacioam.com") == .dar, "un iframe de otro subdominio de Spacio AM, sí")

// MARK: - Un marco de afuera dentro de Spacio AM: no
revisa(d("hub.spacioam.com", "") == .negar, "un banco de prueba (iframe aislado, origen opaco) no abre el micrófono: oye por el puente")
revisa(d("hub.spacioam.com", nil) == .negar, "un marco sin origen, no")
revisa(d("hub.spacioam.com", "evil.com") == .negar, "un iframe de afuera dentro del Hub, nunca sin preguntar")
revisa(d("hub.spacioam.com", "hub.spacioam.com.evil.com") == .negar, "un dominio que solo empieza igual, no")
revisa(d("hub.spacioam.com", "evilspacioam.com") == .negar, "un dominio que solo termina igual, no")

// MARK: - Otros sitios: se pregunta
revisa(d("evil.com", "evil.com") == .preguntar, "un sitio de afuera pregunta, como en Safari")
revisa(d("evil.com", "hub.spacioam.com") == .preguntar, "el Hub dentro de un sitio de afuera también pregunta")
revisa(d("spacioam.com.evil.com", "spacioam.com.evil.com") == .preguntar, "un dominio que imita, pregunta")
revisa(d(nil, nil) == .preguntar, "sin origen, pregunta")

print(fallos == 0 ? "Micrófono de las páginas: OK" : "Micrófono de las páginas: \(fallos) fallas")
exit(fallos == 0 ? 0 : 1)
