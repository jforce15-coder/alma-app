// Pruebas de qué carga la app cuando iOS mata el proceso de la página (Alma/ProcesoMuertoReglas.swift).
//   swiftc Alma/ProcesoMuertoReglas.swift Pruebas/ProcesoMuerto/main.swift -o /tmp/proceso-muerto && /tmp/proceso-muerto
// Las corre el robot en cada PR (testflight.yml, «Probar la página que muere»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = ProcesoMuertoReglas
func u(_ s: String) -> URL { URL(string: s)! }
func destino(_ q: R.Que) -> URL? { if case .cargar(let x) = q { return x }; return nil }
func param(_ url: URL?, _ n: String) -> String? {
    guard let url = url else { return nil }
    return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == n })?.value
}

// Un id inventado (nunca uno real: el repo es público).
let id = "00000000-1111-2222-3333-444444444444"
let raizConv = u("https://hub.spacioam.com/?conv=\(id)")

// MARK: - La raíz pesada nunca se recarga a ciegas

let a = R.decidir(murio: raizConv, antes: nil, ahora: 1000)
let la = destino(a.que)
revisa(la != nil, "la raíz del Hub con una conversación no se recarga: va a la vista liviana")
revisa(la?.path == "/alma/inicio.html", "la vista liviana es inicio.html")
revisa(param(la, "conv") == id, "con la misma conversación")
revisa(param(la, "muerto") == "1", "con la marca para la caja negra")
revisa(param(la, "desde") == "hub/", "y la ruta que murió, sin ids")
revisa(la.map { R.camino($0) } != "/", "nunca vuelve a la raíz")
revisa(a.guardar?.url == raizConv.absoluteString && a.guardar?.t == 1000, "guarda la muerte para compararla la próxima vez")

let raiz = R.decidir(murio: u("https://hub.spacioam.com/"), antes: nil, ahora: 1000)
revisa(destino(raiz.que).map { param($0, "conv") == nil && $0.path == "/alma/inicio.html" } == true, "la raíz sin conversación va al inicio limpio")
revisa(destino(R.decidir(murio: u("https://hub.spacioam.com/index.html"), antes: nil, ahora: 1).que) != nil, "index.html también es la raíz pesada")
revisa(destino(R.decidir(murio: u("https://hub.spacioam.com"), antes: nil, ahora: 1).que) != nil, "la raíz sin barra también")

// MARK: - Otra página: una vez se recarga; dos veces en 90 s, a la vista liviana

let bandeja = u("https://hub.spacioam.com/alma/bandeja.html?p=HM123")
let b1 = R.decidir(murio: bandeja, antes: nil, ahora: 2000)
revisa(b1.que == .recargar, "otra página que muere una vez se recarga")
let b2 = R.decidir(murio: bandeja, antes: b1.guardar, ahora: 2030)
revisa(destino(b2.que)?.path == "/alma/inicio.html", "la misma página que muere otra vez en 30 s ya no se recarga")
revisa(param(destino(b2.que), "desde") == "hub/alma/bandeja.html", "la ruta va sin ? (sin el código de la reserva)")
let b3 = R.decidir(murio: bandeja, antes: b1.guardar, ahora: 2000 + R.ventana + 1)
revisa(b3.que == .recargar, "pasados los 90 s se recarga de nuevo")
let otra = R.decidir(murio: u("https://hub.spacioam.com/health/"), antes: b1.guardar, ahora: 2010)
revisa(otra.que == .recargar, "una página distinta no cuenta como repetida")
revisa(R.decidir(murio: bandeja, antes: R.Muerte(url: bandeja.absoluteString, t: 5000), ahora: 2000).que == .recargar, "una hora del futuro (reloj cambiado) no cuenta")

// MARK: - La vista liviana que muere

let liv = la!
let l1 = R.decidir(murio: liv, antes: a.guardar, ahora: 1010)
revisa(l1.que == .recargar, "la vista liviana que muere una vez se recarga (no hay nada más liviano)")
let l2 = R.decidir(murio: u("https://hub.spacioam.com/alma/inicio.html?conv=\(id)"), antes: l1.guardar, ahora: 1020)
let dl2 = destino(l2.que)
revisa(dl2?.path == "/alma/inicio.html" && param(dl2, "conv") == nil, "si muere dos veces, al inicio limpio, sin la conversación")
revisa(R.clave(liv) == "https://hub.spacioam.com/alma/inicio.html?conv=\(id)", "las marcas no cambian qué página es")

// MARK: - Datos limpios

revisa(R.conv(u("https://hub.spacioam.com/?conv=abc%22%3Cscript")) == nil, "un conv raro no se copia")
revisa(param(destino(R.decidir(murio: u("https://hub.spacioam.com/?conv=a%20b"), antes: nil, ahora: 1).que), "conv") == nil, "un conv con espacios tampoco")
revisa(R.ruta(u("https://hub.spacioam.com/x/\(id)/y?huesped=Ana#z")) == "hub/x/:id/y", "la ruta sin ids, sin ? y sin #")
revisa(R.ruta(u("https://grow.spacioam.com/1234567/")) == "grow/:id/", "un número largo también es un id")
revisa(R.ruta(nil) == "", "sin dirección, sin ruta")
let nada = R.decidir(murio: nil, antes: nil, ahora: 1)
revisa(destino(nada.que)?.path == "/alma/inicio.html" && nada.guardar == nil, "sin dirección, al inicio")
revisa(!R.pesada(u("https://grow.spacioam.com/")), "solo la raíz del Hub es la pesada")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
