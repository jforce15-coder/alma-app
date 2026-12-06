// Pruebas de la rueda de la roca (Alma/RuedaReglas.swift, Hub #1209 T6): qué abre la app con cada opción y cuándo.
//   swiftc Alma/RuedaReglas.swift Pruebas/Rueda/main.swift -o /tmp/rueda && /tmp/rueda
// Las corre el robot en cada PR (testflight.yml, «Probar la rueda de la roca»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = RuedaReglas

revisa(R.destino("alma") == .alma && R.destino("claudio") == .claudio && R.destino("maricarmen") == .maricarmen && R.destino("creator") == .creator, "las cuatro opciones que abre la app")
revisa(R.destino(" Claudio ") == .claudio && R.destino("CREATOR") == .creator, "sin importar espacios ni mayúsculas")
revisa(R.destino("mover") == nil, "Mover no llega a la app: lo hace la roca en la página")
revisa(R.destino("") == nil && R.destino(nil) == nil && R.destino(7) == nil && R.destino("otra") == nil, "algo vacío o desconocido no hace nada")
revisa(R.Destino.allCases.map(\.rawValue) == ["alma", "claudio", "maricarmen", "creator"], "en el orden de la rueda")

revisa(R.accion(.alma, estado: "lista") == .llamada(.alma) && R.accion(.alma, estado: "apagada") == .llamada(.alma), "sin llamada: Alma abre la llamada")
revisa(R.accion(.claudio, estado: "lista") == .llamada(.claudio), "Claudio: directo, sin pasar por Alma")
revisa(R.accion(.maricarmen, estado: "apagada") == .llamada(.maricarmen), "Maricarmen: directo, sin pasar por Alma")
for e in ["conectando", "hablando"] {
    for d in [R.Destino.alma, .claudio, .maricarmen] {
        if case .nada = R.accion(d, estado: e) { revisa(true, "con una llamada \(e): \(d.rawValue) no abre otra") }
        else { revisa(false, "con una llamada \(e): \(d.rawValue) no abre otra") }
    }
}
revisa(R.accion(.creator, estado: "lista") == .creator && R.accion(.creator, estado: "hablando") == .creator, "el Modo Creator se abre siempre")
revisa(R.Destino.allCases.allSatisfy { !R.paso($0).isEmpty && R.paso($0).hasPrefix("Rueda de la roca") }, "cada opción deja su paso en el registro")

revisa(R.jsAgente(claudio: true) == "window.SANav && SANav.rocaAgente && SANav.rocaAgente(\"claudio\")", "con Claudio: la roca de la página lo sabe (data-voz-agente)")
revisa(R.jsAgente(claudio: false) == "window.SANav && SANav.rocaAgente && SANav.rocaAgente(\"alma\")", "de vuelta con Alma: se quita")
revisa(R.jsAgente(claudio: true).hasPrefix("window.SANav && SANav.rocaAgente &&"), "sin la roca en la página no falla")

revisa(R.esHub(URL(string: "https://hub.spacioam.com/alma/inicio.html")), "una página del Hub recibe lo de la llamada")
revisa(!R.esHub(URL(string: "https://ejemplo.com/")), "una página de afuera no recibe nada")
revisa(!R.esHub(URL(string: "https://hub.spacioam.com.ejemplo.com/")), "un dominio que se parece tampoco")
revisa(!R.esHub(URL(string: "http://hub.spacioam.com/")), "sin https tampoco")
revisa(!R.esHub(nil), "sin página, nada")

// Guardia 6-dic-2026 (Hub #1400): la llamada con Claudio local sí se abrió y la app dijo «ya hay otra llamada».
revisa(R.abrio(estado: "conectando") && R.abrio(estado: "hablando"), "Claudio local pasa directo a «hablando»: también cuenta como abierta")
revisa(!R.abrio(estado: "lista") && !R.abrio(estado: "apagada"), "sin llamada, no se abrió")
revisa(R.alLlegar(estado: "lista", conClaudio: false) == .abrir && R.alLlegar(estado: "apagada", conClaudio: false) == .abrir, "sin llamada: se abre con Claudio")
revisa(R.alLlegar(estado: "hablando", conClaudio: true) == .yaConClaudio && R.alLlegar(estado: "conectando", conClaudio: true) == .yaConClaudio, "pedido doble con Claudio ya en la llamada: solo se anota, sin error en pantalla")
revisa(R.alLlegar(estado: "hablando", conClaudio: false) == .otraLlamada, "con una llamada con Alma: sí se dice que ya hay otra")
let t0 = Date(timeIntervalSince1970: 1_000_000)
revisa(!R.pedidoEnCamino(desde: nil, ahora: t0), "sin pedido en camino, el toque pide")
revisa(R.pedidoEnCamino(desde: t0, ahora: t0.addingTimeInterval(0.3)) && R.pedidoEnCamino(desde: t0, ahora: t0.addingTimeInterval(15)), "otro toque con el pedido en camino: no pide otro")
revisa(!R.pedidoEnCamino(desde: t0, ahora: t0.addingTimeInterval(R.esperaPedido)), "si la respuesta nunca llegó, a los 20 s se puede pedir de nuevo")
revisa(!R.pedidoEnCamino(desde: t0, ahora: t0.addingTimeInterval(-5)), "un reloj que va para atrás no traba la rueda")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien: la rueda abre directo lo que eliges y la roca sabe cuándo la llamada es con Claudio.")
