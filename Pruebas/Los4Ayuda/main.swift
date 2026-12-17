// Pruebas de la Tarjeta de ayuda de Los 4 (Alma/Los4AyudaReglas.swift; Hub Decisión 079): la opción que mejor cabe primero,
// como mucho 2 usos de la página, «Déjalos trabajando» siempre, y nada de claves ni tarjetas en lo que va al Hub.
//   swiftc Alma/Los4AyudaReglas.swift Pruebas/Los4Ayuda/main.swift -o /tmp/los4ayuda && /tmp/los4ayuda
// Las corre el robot en cada PR (testflight.yml, «Probar la Tarjeta de ayuda de Los 4»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = Los4AyudaReglas

// 1 · las opciones
let llenar = A.opciones(A.Senales(campos: 3))
revisa(llenar.map { $0.modo } == ["rellenar", "trabajar"], "con campos: rellenar primero y «Déjalos trabajando»")
revisa(llenar[0].recomendada && !llenar[1].recomendada, "solo la primera va marcada")
revisa(A.opciones(A.Senales(campos: 1))[0].modo == "navegar", "un solo cuadro (la búsqueda) no es para llenar: navegar")
let tramite = A.opciones(A.Senales(campos: 0, secretos: 0, pasos: true, palabras: 500))
revisa(tramite.map { $0.modo } == ["navegar", "falta", "explicar", "trabajar"], "un trámite largo: qué falta y explícame, como mucho 2")
revisa(tramite.filter { $0.recomendada }.count == 1, "una sola recomendada")
revisa(A.opciones(A.Senales()).last?.modo == "trabajar", "«Déjalos trabajando» siempre está")

// 2 · dónde sale el botón
revisa(A.disponible(url: "https://www.sat.gob.mx/tramites"), "una página https de afuera: sí")
revisa(!A.disponible(url: "http://ejemplo.com"), "sin https: no")
revisa(!A.disponible(url: "https://hub.spacioam.com/alma/") && !A.disponible(url: "https://spacioam.com"), "en Spacio AM ya está Alma: no")
revisa(!A.disponible(url: "nada"), "sin dirección: no")

// 3 · lo que va al Hub
revisa(A.pedido(A.navegar, url: "https://a.com/x", titulo: "A", texto: "ab") == nil, "navegar pide qué buscas")
let p = A.pedido(A.navegar, url: "https://a.com/x#arriba", titulo: "A", texto: "  dónde se emiten las facturas ")
revisa(p?["modo"] as? String == "navegar" && p?["url"] as? String == "https://a.com/x" && p?["que"] as? String == "dónde se emiten las facturas", "el pedido limpio, sin el ancla")
revisa(A.pedido(A.rellenar, url: "https://a.com", titulo: "A", texto: "") != nil, "rellenar no exige texto")
revisa(A.pedido(A.trabajar, url: "https://a.com", titulo: "A", texto: "mi contraseña es hola123") == nil, "una contraseña no sale")
revisa(A.pedido(A.rellenar, url: "https://a.com", titulo: "A", texto: "4111 1111 1111 1111") == nil, "un número de tarjeta no sale")
revisa((A.pedido(A.rellenar, url: "https://a.com", titulo: String(repeating: "t", count: 300), texto: "")?["titulo"] as? String)?.count == 120, "el título se corta")

// 4 · el sondeo solo cuenta
revisa(!A.sondeo.contains(".value") && !A.sondeo.contains("innerHTML"), "el sondeo nunca lee lo escrito en los campos")
revisa(A.senales("{\"campos\":2,\"secretos\":1,\"pasos\":true,\"palabras\":40}") == A.Senales(campos: 2, secretos: 1, pasos: true, palabras: 40), "lee las señales")
revisa(A.senales(nil) == A.Senales() && A.senales("x") == A.Senales(), "sin respuesta: señales vacías")

print(fallos == 0 ? "OK: Tarjeta de ayuda de Los 4" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
