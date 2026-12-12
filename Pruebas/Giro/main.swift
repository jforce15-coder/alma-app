// Pruebas del Giro sin cortes (Alma/GiroReglas.swift; Hub, Decisión 037).
//   swiftc Alma/GiroReglas.swift Pruebas/Giro/main.swift -o /tmp/giro && /tmp/giro
// Las corre el robot en cada PR (testflight.yml, «Probar el giro sin cortes»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

// MARK: - La vuelta (de la transformación del giro de iOS: a = cos, b = sen)

revisa(GiroReglas.vuelta(a: 1, b: 0) == 0, "sin giro: 0")
revisa(GiroReglas.vuelta(a: 0, b: 1) == 90, "un cuarto con el reloj: 90")
revisa(GiroReglas.vuelta(a: 0, b: -1) == 270, "un cuarto contra el reloj: 270")
revisa(GiroReglas.vuelta(a: -1, b: 0) == 180, "media vuelta: 180")
revisa(GiroReglas.vuelta(a: 0.0001, b: 0.9999) == 90, "con ruido de coma flotante: 90")
revisa(GiroReglas.vuelta(a: 0, b: 0) == 0 && GiroReglas.vuelta(a: .nan, b: 1) == 0, "una transformación rara: 0 (iOS de siempre)")

// MARK: - Quién gira

revisa(GiroReglas.quien(paginaSabe: true, vuelta: 90) == .pagina && GiroReglas.quien(paginaSabe: true, vuelta: 270) == .pagina, "de pie ↔ acostado en el inicio o el Tablero: lo hace la página")
revisa(GiroReglas.quien(paginaSabe: false, vuelta: 90) == .ios, "una página que no sabe girar (Google, otra app del Hub): iOS de siempre")
revisa(GiroReglas.quien(paginaSabe: true, vuelta: 180) == .ios, "media vuelta (el iPad de cabeza): iOS (no cambia la forma)")
revisa(GiroReglas.quien(paginaSabe: true, vuelta: 0) == .ios, "el iPad en multitarea (cambia el tamaño sin girar): iOS")

// MARK: - La cubierta quieta en el vidrio (la misma cuenta que girarFoto de la página)

revisa(cerca(GiroReglas.giroCubierta(90), -.pi / 2) && cerca(GiroReglas.giroCubierta(270), -3 * .pi / 2), "la cubierta gira al revés de la vuelta")
let c90 = GiroReglas.centroCubierta(x: 195, y: 422, antes: (390, 844), despues: (844, 390), vuelta: 90)
revisa(cerca(c90.x, 422) && cerca(c90.y, 195), "el centro de la pantalla se queda en el centro (de pie → acostado)")
let arriba = GiroReglas.centroCubierta(x: 195, y: 0, antes: (390, 844), despues: (844, 390), vuelta: 90)
revisa(cerca(arriba.x, 0) && cerca(arriba.y, 195), "vuelta 90: lo de arriba queda a la izquierda (como girarFoto con dir −1)")
let arriba270 = GiroReglas.centroCubierta(x: 195, y: 0, antes: (390, 844), despues: (844, 390), vuelta: 270)
revisa(cerca(arriba270.x, 844) && cerca(arriba270.y, 195), "vuelta 270: lo de arriba queda a la derecha (dir +1)")

// MARK: - El aviso y los mensajes de la página

let js = GiroReglas.jsAviso(vuelta: 90, ancho: 843.6, alto: 390.2)
revisa(js == "window.SAGiro && SAGiro.app({ vuelta: 90, W: 844, H: 390 })", "el aviso a la página: " + js)
revisa(GiroReglas.mensaje(["que": "listo"]) == .listo, "«listo»: la cubierta se va")
revisa(GiroReglas.mensaje(["que": "sabe", "cielo": "#151D3B"]) == .sabe(cielo: "#151D3B"), "«sabe» con el cielo de la noche")
revisa(GiroReglas.mensaje(["que": "sabe", "cielo": "lila"]) == .sabe(cielo: nil), "«sabe» con un color que no es: sin cielo")
revisa(GiroReglas.mensaje(["que": "cielo", "color": "#B9ABAE"]) == .cielo("#B9ABAE") && GiroReglas.mensaje(["que": "cielo", "color": "rojo"]) == .nada, "el cielo: solo #RRGGBB")
revisa(GiroReglas.mensaje(["que": "otra"]) == .nada, "lo demás no hace nada")
if let n = GiroReglas.rgb("#151D3B") { revisa(cerca(n.r, 21.0 / 255) && cerca(n.g, 29.0 / 255) && cerca(n.b, 59.0 / 255), "#151D3B → 21, 29, 59") } else { revisa(false, "#151D3B se lee") }
revisa(GiroReglas.rgb("#12345") == nil && GiroReglas.rgb("123456") == nil, "lo que no es #RRGGBB no se lee")

// MARK: - La página que sabe

revisa(GiroReglas.misma("https://hub.spacioam.com/alma/inicio.html", "https://hub.spacioam.com/alma/inicio.html#tablero"), "la misma página con otro # sigue sabiendo")
revisa(!GiroReglas.misma("https://hub.spacioam.com/alma/inicio.html", "https://www.google.com/"), "otra página no")
revisa(!GiroReglas.misma(nil, "https://hub.spacioam.com/alma/inicio.html"), "sin aviso no")

// MARK: - Los números

revisa(GiroReglas.esperaPagina > 0 && GiroReglas.esperaPagina <= 1, "la cubierta nunca se queda: a lo más 1 s")
revisa(GiroReglas.fundido > 0 && GiroReglas.fundido <= 0.25, "su fundido es corto (≤ 0,25 s)")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien.")
