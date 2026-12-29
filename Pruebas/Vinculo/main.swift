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

// Guardia 29-dic-2026 (Hub #2357): cada reintento dice por qué no llegó el anterior.
revisa(V.causa(codigoRed: -1001, status: nil, data: nil) == "plazo agotado (20 s)", "se acabó el plazo: «plazo agotado»")
revisa(V.causa(codigoRed: -1009, status: nil, data: nil).hasPrefix("sin red"), "sin internet: «sin red»")
revisa(V.causa(codigoRed: -1005, status: nil, data: nil).hasPrefix("sin red"), "se cayó la conexión (wifi a datos): «sin red»")
revisa(V.causa(codigoRed: -1200, status: nil, data: nil) == "error de red (-1200)", "otro error de red: con su código")
revisa(V.causa(codigoRed: nil, status: 500, data: html) == "HTTP 500", "HTTP 500: «HTTP 500»")
revisa(V.causa(codigoRed: nil, status: 200, data: html) == "respuesta que no era JSON", "HTML con 200: «no era JSON»")
revisa(V.causa(codigoRed: nil, status: 200, data: nil) == "respuesta vacía", "sin cuerpo: «respuesta vacía»")
revisa(V.causa(codigoRed: nil, status: 200, data: "{}".data(using: .utf8)!) == "JSON sin ok", "JSON sin ok: «JSON sin ok»")
let base = try! JSONSerialization.data(withJSONObject: ["action": "vozWebVincular", "conv_id": "c1"])
if let d = V.cuerpo(base, intento: 0, causaAnterior: "plazo agotado (20 s)"), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
    revisa((j["intento"] as? Int) == 1 && (j["causa_antes"] as? String) == "plazo agotado (20 s)" && (j["conv_id"] as? String) == "c1", "el reintento lleva su número, la causa anterior y lo de antes")
} else { revisa(false, "el cuerpo del reintento se arma") }
revisa(V.cuerpo(html, intento: 0, causaAnterior: "x") == nil, "un cuerpo que no es JSON no se toca")
revisa(V.notaLlego(intento: 0, segundos: 1.2) == nil, "llegó al primero y rápido: no se anota")
revisa(V.notaLlego(intento: 2, segundos: 3.4) == "El vínculo llegó al Hub en el intento 3 (3.4 s)", "llegó tras reintentos: se anota con el intento y los segundos")
revisa(V.notaLlego(intento: 0, segundos: 12) != nil, "llegó al primero pero lento: se anota")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Todo bien")
