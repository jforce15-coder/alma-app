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

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien: la rueda abre directo lo que eliges y la roca sabe cuándo la llamada es con Claudio.")
