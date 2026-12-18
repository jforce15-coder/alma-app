// Pruebas del inicio vivo (Alma/InicioVivoReglas.swift): salir del inicio lo estaciona vivo, volver lo destapa sin
// cargar. Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Alma/InicioVivoReglas.swift Pruebas/InicioVivo/main.swift -o /tmp/iniciovivo && /tmp/iniciovivo
// Las corre el robot en cada PR (testflight.yml, «Probar el inicio vivo»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = InicioVivoReglas
func u(_ s: String) -> URL { URL(string: s)! }
let inicio = u("https://hub.spacioam.com/alma/inicio.html")
let progreso = u("https://hub.spacioam.com/alma/progreso.html#p123")
func decide(_ desde: String?, _ hacia: String, vivo: Bool = false, alma: Bool = true, principal: Bool = true,
            metodo: String? = "GET", atras: Bool = false) -> R.Que {
    R.decidir(desde: desde.map(u), hacia: u(hacia), inicio: inicio, hayVivo: vivo, pestanaAlma: alma, marcoPrincipal: principal,
              metodo: metodo, atrasAdelante: atras)
}

do {   // ¿es el inicio?
    revisa(R.esInicio(inicio, inicio: inicio), "el inicio es el inicio")
    revisa(R.esInicio(u("https://HUB.spacioam.com/alma/inicio"), inicio: inicio), "sin «.html» y con mayúsculas también")
    revisa(R.esInicio(u("https://hub.spacioam.com/alma/inicio.html#sa_portal=bc"), inicio: inicio), "el #fragmento no cuenta")
    revisa(!R.esInicio(u("https://hub.spacioam.com/alma/progreso.html"), inicio: inicio), "Progreso no es el inicio")
    revisa(!R.esInicio(u("https://otro.com/alma/inicio.html"), inicio: inicio), "otro sitio no es el inicio")
    revisa(!R.esInicio(nil, inicio: inicio), "sin página no es el inicio")
}

do {   // salir del inicio: se estaciona
    revisa(decide(inicio.absoluteString, progreso.absoluteString) == .estacionar, "inicio → Progreso estaciona el inicio (el caso de Juan)")
    revisa(decide(inicio.absoluteString, "https://hub.spacioam.com/alma/proyectos.html") == .estacionar, "inicio → Pendientes también")
    revisa(decide(inicio.absoluteString, "https://epi.spacioam.com/#sa_portal=bc") == .estacionar, "inicio → otra app (portal de sa-nav) también")
    revisa(decide(inicio.absoluteString, "https://hub.spacioam.com/alma/progreso.html", metodo: nil) == .estacionar, "sin método es GET")
    revisa(decide(inicio.absoluteString, "https://hub.spacioam.com/alma/inicio.html#chat") == .nada, "un #fragmento del inicio no sale del inicio")
    revisa(decide(inicio.absoluteString, "https://hub.spacioam.com/alma/inicio.html?conv=1") == .nada, "recargar el inicio con encargo se queda en su vista")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, metodo: "POST") == .nada, "un formulario (POST) no se mueve de vista")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, atras: true) == .nada, "atrás/adelante de la misma vista se respeta")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, alma: false) == .nada, "una pestaña de navegar no estaciona")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, principal: false) == .nada, "un iframe no estaciona")
    revisa(decide(inicio.absoluteString, "tel:123") == .nada && decide(inicio.absoluteString, "about:blank") == .nada, "tel: y about: no")
    revisa(decide("https://hub.spacioam.com/alma/proyectos.html", progreso.absoluteString) == .nada, "desde otra página no hay inicio que estacionar")
}

do {   // volver con un inicio estacionado
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true) == .revelar, "Progreso → «Volver al inicio» destapa el vivo (sin cargar)")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio#sa_portal=bc", vivo: true) == .revelar, "con #portal también")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio.html?prueba=pv:9", vivo: true) == .soltar, "un inicio con encargo se carga y suelta el estacionado")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/proyectos.html", vivo: true) == .nada, "entre páginas de encima, sigue normal")
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true, alma: false) == .nada, "una pestaña de navegar nunca destapa")
}

do {   // «‹»
    revisa(R.atrasEsInicio(puedeAtras: false, hayVivo: true), "sin historial propio, atrás es el inicio vivo")
    revisa(!R.atrasEsInicio(puedeAtras: true, hayVivo: true), "con historial, atrás va a la página anterior")
    revisa(!R.atrasEsInicio(puedeAtras: false, hayVivo: false), "sin inicio estacionado no hay a dónde")
}

do {   // lo que recibe el inicio al volver
    let js = R.jsVolvio(desde: progreso, roca: (x: 120, y: 640))
    revisa(js.contains("\"pageshow\"") && js.contains("persisted:true"), "el inicio recibe pageshow con persisted (como el bfcache)")
    revisa(js.contains("\"alma:volver-inicio\"") && js.contains("progreso.html#p123"), "el gancho del morph dice de dónde vuelve")
    revisa(js.contains("\"roca\":{\"x\":120,\"y\":640}"), "y dónde estaba la roca")
    revisa(js.contains("\"ms\":220") && R.fundido <= 0.25, "el fundido neutro dura 250 ms o menos")
    let raro = R.jsVolvio(desde: u("https://hub.spacioam.com/a.html?q=%22%3C/script%3E"), roca: nil)
    revisa(!raro.contains("\"roca\"") && !raro.contains("</script>"), "sin roca no se inventa una, y la dirección va escapada")
    revisa(!js.contains("reload") && !js.contains("location"), "volver nunca recarga")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
