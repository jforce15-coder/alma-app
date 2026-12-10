// Pruebas del vínculo de la llamada con el Hub (Alma/VinculoReglas.swift; guardia 8-dic-2026, Hub #1485).
//   swiftc Alma/VinculoReglas.swift Pruebas/Vinculo/main.swift -o /tmp/vinculo && /tmp/vinculo
// Las corre el robot en cada PR (testflight.yml, «Probar el vínculo de la llamada»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias V = VinculoReglas
let bien = "{\"ok\":true}".data(using: .utf8)!
let mala = "{\"ok\":false,\"error\":\"sesion\"}".data(using: .utf8)!
let html = "<html>Error 500</html>".data(using: .utf8)!

revisa(V.llego(status: 200, data: bien), "ok true: llegó")
revisa(V.reintentar(status: 200, data: bien, intento: 0) == nil, "ok true: no reintenta")
revisa(V.reintentar(status: nil, data: nil, intento: 0) == 2, "sin respuesta: reintenta a los 2 s")
revisa(V.reintentar(status: nil, data: nil, intento: 1) == 5, "sin respuesta otra vez: reintenta a los 5 s")
revisa(V.reintentar(status: nil, data: nil, intento: 2) == nil, "el tercero no se reintenta")
revisa(!V.llego(status: 500, data: html) && V.reintentar(status: 500, data: html, intento: 0) == 2, "HTTP 500 con HTML: reintenta")
revisa(!V.llego(status: 200, data: mala) && V.reintentar(status: 200, data: mala, intento: 0) == nil, "ok false (sesión mala): no reintenta")
revisa(V.reintentar(status: 200, data: "{}".data(using: .utf8)!, intento: 0) == 2, "JSON sin ok: reintenta")
revisa(V.plazo > 0 && V.plazo <= 30, "cada intento tiene tope")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Todo bien")
