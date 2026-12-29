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

// 1b · la situación de la página (Juan, 20-dic-2026: «una tarjeta inteligente que se adapte a la búsqueda y al objetivo»)
let tienda = A.Senales(campos: 1, precios: 12, carrito: true)
revisa(A.situacion(tienda) == .compra && A.opciones(tienda).map { $0.modo } == ["comparar", "barato", "navegar", "trabajar"], "una tienda: compara y búscalo más barato")
revisa(A.situacion(A.Senales(precios: 8, resultados: true)) == .compra, "una búsqueda de productos (con precios) es compra")
revisa(A.opciones(A.Senales(campos: 3, precios: 2, carrito: true)).first?.modo == "rellenar", "pagar en la tienda (con campos): rellenar primero, comparar después")
revisa(A.situacion(A.Senales(campos: 5)) == .tramite && A.opciones(A.Senales(campos: 5)).map { $0.modo } == ["rellenar", "falta", "explicar", "trabajar"], "un formulario largo es trámite")
let busca = A.Senales(campos: 1, resultados: true)
revisa(A.situacion(busca) == .busqueda && A.opciones(busca).map { $0.modo } == ["mejores", "navegar", "trabajar"], "resultados de búsqueda: dame las 3 mejores")
let datos = A.Senales(palabras: 400, tablas: 2)
revisa(A.situacion(datos) == .analisis && A.opciones(datos).first?.modo == "resumir", "tablas o gráficas: resúmelo primero")
revisa(A.situacion(A.Senales(palabras: 100)) == .general, "nada claro: general, como antes")
revisa(A.opciones(A.Senales(), situacion: .compra).first?.modo == "comparar", "Juan cambia la situación y las opciones cambian con ella")
revisa(A.Situacion.allCases.allSatisfy { x in let o = A.opciones(A.Senales(campos: 3, palabras: 500), situacion: x); return o.count <= 4 && o.last?.modo == "trabajar" && o.filter { $0.recomendada }.count == 1 && o[0].recomendada && (x == .tramite || x == .general || x == .compra ? o.contains { $0.modo == "rellenar" } : true) }, "en toda situación: como mucho 4, una recomendada primero y «Déjalos trabajando» al final")
revisa(A.Situacion.allCases.allSatisfy { x in A.opciones(A.Senales(), situacion: x).allSatisfy { $0.pideTexto || A.pedido($0, url: "https://a.com", titulo: "A", texto: "") != nil } }, "los usos sin texto se pueden dar sin escribir nada")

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
revisa(A.senales("{\"precios\":7,\"carrito\":true,\"resultados\":true,\"tablas\":1}") == A.Senales(precios: 7, carrito: true, resultados: true, tablas: 1), "lee las señales de la situación")
revisa(A.senales(nil) == A.Senales() && A.senales("x") == A.Senales(), "sin respuesta: señales vacías")

print(fallos == 0 ? "OK: Tarjeta de ayuda de Los 4" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
