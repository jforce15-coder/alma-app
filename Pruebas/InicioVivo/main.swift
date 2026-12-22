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
            metodo: String? = "GET", atras: Bool = false, cargando: Bool = false, gb: Double = 6, hace: Double = 60) -> R.Que {
    R.decidir(desde: desde.map(u), hacia: u(hacia), inicio: inicio, hayVivo: vivo, pestanaAlma: alma, marcoPrincipal: principal,
              metodo: metodo, atrasAdelante: atras, cargando: cargando, memoriaGB: gb, estacionadoHace: hace)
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
    revisa(decide(inicio.absoluteString, progreso.absoluteString, cargando: true) == .nada, "un inicio que todavía carga no se estaciona")
    revisa(decide("https://hub.spacioam.com/alma/inicio.html?prueba=pv:9", progreso.absoluteString) == .nada, "un inicio con ?prueba= no se estaciona")
    revisa(decide("https://hub.spacioam.com/alma/inicio.html?conv=abc", progreso.absoluteString) == .nada, "un inicio con ?conv= no se estaciona")
    revisa(decide("https://hub.spacioam.com/alma/inicio.html?app=1", progreso.absoluteString) == .estacionar, "otra dirección del inicio sí")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, gb: 2.8) == .nada, "con menos de 3 GB no se estaciona")
    revisa(decide(inicio.absoluteString, progreso.absoluteString, gb: 3.7) == .estacionar, "con 4 GB sí")
}

do {   // volver con un inicio estacionado
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true) == .revelar, "Progreso → «Volver al inicio» destapa el vivo (sin cargar)")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio#sa_portal=bc", vivo: true) == .revelar, "con #portal también")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio.html?prueba=pv:9", vivo: true) == .soltar, "un inicio con encargo se carga y suelta el estacionado")
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/proyectos.html", vivo: true) == .nada, "entre páginas de encima, sigue normal")
    for f in ["reportes", "ajustes", "ajustes-llaves", "tablero-musica", "cocina-demo", "reportes&sa_portal=bc"] {
        revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio.html#" + f, vivo: true) == .soltar, "#\(f) abre algo del inicio: se carga y suelta el estacionado")
    }
    revisa(decide(progreso.absoluteString, "https://hub.spacioam.com/alma/inicio.html#", vivo: true) == .revelar, "un # vacío destapa")
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true, hace: 21 * 60) == .soltar, "un estacionado de más de 20 min se suelta y se carga")
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true, hace: 19 * 60) == .revelar, "uno de 19 min todavía se destapa")
    revisa(R.volverDestapa(estacionadoHace: 60) && !R.volverDestapa(estacionadoHace: 21 * 60), "«‹» y deslizar también respetan los 20 min")
    revisa(decide(progreso.absoluteString, inicio.absoluteString, vivo: true, alma: false) == .nada, "una pestaña de navegar nunca destapa")
}

do {   // la sesión de pestaña que hereda la vista nueva (sin ella, sa-nav pone la roca en «bc» y pisa sa_nav_pos)
    let l = R.leer(#"{"voz":false,"ses":{"sa_nav_app":"alma","sa_nav_state":"{\"a\":\"br\"}","otra":"x"}}"#)
    revisa(!l.voz && l.ses["sa_nav_app"] == "alma" && l.ses["sa_nav_state"] == #"{"a":"br"}"#, "lee sa_nav_app y sa_nav_state del inicio")
    revisa(l.ses["otra"] == nil, "solo las claves conocidas")
    revisa(R.leer(#"{"voz":true,"ses":{}}"#).voz, "con una llamada en la página se sabe (y no se estaciona)")
    revisa(R.leer(nil).ses.isEmpty && !R.leer("basura").voz, "sin respuesta, nada")
    let js = R.jsSesion(["sa_nav_app": "alma", "sa_relogin": "1", "otra": "x"]) ?? ""
    revisa(js.contains("\"hub.spacioam.com\"") && js.contains("location.hostname"), "solo en hub.spacioam.com")
    revisa(js.contains("sa_nav_app") && js.contains("sa_relogin") && !js.contains("otra"), "lleva solo las claves conocidas")
    revisa(js.contains("getItem(k)===null"), "no pisa lo que la página ya tenga")
    revisa(R.jsSesion([:])?.contains("\"sa_nav_desde_inicio\":\"1\"") == true, "sin sesión igual deja la marca de llegada desde el inicio (por si no llega el Referer)")
    revisa(js.contains("sa_nav_desde_inicio"), "con sesión también")
    revisa(R.jsLeer.contains("AlmaVozAqui") && R.jsLeer.contains("sa_nav_state"), "antes de estacionar pregunta por la llamada y la sesión")
    revisa(R.jsEstacionado.contains("alma:estacionado"), "el inicio se entera de que se estaciona")
}

do {   // «‹»
    revisa(R.atrasEsInicio(puedeAtras: false, hayVivo: true), "sin historial propio, atrás es el inicio vivo")
    revisa(!R.atrasEsInicio(puedeAtras: true, hayVivo: true), "con historial, atrás va a la página anterior")
    revisa(!R.atrasEsInicio(puedeAtras: false, hayVivo: false), "sin inicio estacionado no hay a dónde")
    revisa(R.bordeVuelve(dx: 80, velocidad: 0) && R.bordeVuelve(dx: 24, velocidad: 900) && !R.bordeVuelve(dx: 24, velocidad: 100), "deslizar largo, o corto y rápido")
}

do {   // lo que recibe el inicio al volver
    let js = R.jsVolvio(desde: progreso, roca: (x: 120, y: 640))
    revisa(!js.contains("pageshow"), "nunca un pageshow falso (SAVersion bajaría el inicio entero en cada vuelta)")
    revisa(js.contains("\"alma:volver-inicio\"") && js.contains("progreso.html#p123"), "el gancho del morph dice de dónde vuelve")
    revisa(js.contains("\"roca\":{\"x\":120,\"y\":640}"), "y dónde estaba la roca")
    revisa(js.contains("\"ms\":220") && R.fundido <= 0.25, "el fundido neutro dura 250 ms o menos")
    let raro = R.jsVolvio(desde: u("https://hub.spacioam.com/a.html?q=%22%3C/script%3E"), roca: nil)
    revisa(!raro.contains("\"roca\"") && !raro.contains("</script>"), "sin roca no se inventa una, y la dirección va escapada")
    revisa(!js.contains("reload") && !js.contains("location"), "volver nunca recarga")
}

do {   // B «Quietas, cae» (Hub Decisión 156): la roca del inicio cae solo si la app tapó la de encima
    let cae = R.jsVolvio(desde: progreso, roca: nil, cae: true), quieta = R.jsVolvio(desde: progreso, roca: nil)
    revisa(cae.contains("\"cae\":true") && !quieta.contains("\"cae\""), "cae: true solo cuando la app lo pide")
    if let h = R.hueco("{\"x\":100,\"y\":300,\"w\":180,\"h\":180}") {
        revisa(abs(h.x - 42.4) < 0.01 && abs(h.y - 242.4) < 0.01 && abs(h.w - 295.2) < 0.01 && abs(h.h - 316.8) < 0.01, "el hueco de la roca de encima, con su halo y su sombra")
    } else { revisa(false, "el hueco de la roca de encima se lee") }
    revisa(R.hueco(nil) == nil && R.hueco("basura") == nil && R.hueco(NSNull()) == nil && R.hueco("{\"x\":1,\"y\":1,\"w\":0,\"h\":5}") == nil,
           "sin roca, o sin tamaño, no hay hueco")
    revisa(R.jsRocaRect.contains("san-rock") && R.jsRocaRect.contains("visualViewport") && R.esperaRoca <= 0.1, "se pregunta por la roca (con zoom) y se espera poco")
    revisa(R.roca("no") == .sinRoca && R.roca(nil) == .sinRespuesta && R.roca("{\"x\":1,\"y\":1,\"w\":9,\"h\":9}", error: true) == .sinRespuesta,
           "sin roca arriba, sin respuesta y con error se distinguen")
    if case .en(let h) = R.roca("{\"x\":10,\"y\":20,\"w\":60,\"h\":60}") { revisa(abs(h.x + 9.2) < 0.01 && abs(h.w - 98.4) < 0.01, "la roca de encima trae su hueco") } else { revisa(false, "la roca de encima trae su hueco") }
    revisa(R.cae(.sinRoca, conFoto: false) && R.cae(.en(R.Hueco(x: 0, y: 0, w: 9, h: 9)), conFoto: true), "cae si la de encima no se va a ver")
    revisa(!R.cae(.sinRespuesta, conFoto: true) && !R.cae(.en(R.Hueco(x: 0, y: 0, w: 9, h: 9)), conFoto: false), "sin respuesta, o sin foto con hueco, quieta (nunca dos rocas)")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
