// Pruebas de tocar Los 4 en cualquier lado (Alma/Los4ToqueReglas.swift; Hub glosario «Pregunta de Los 4»): quietos abren la
// Pregunta de Los 4; trabajando, trabados o esperando a Juan, sus pestañas; lo pedido se reparte entre navegar y tarea, y
// nada con claves ni tarjetas va al Hub.
//   swiftc Alma/Los4AyudaReglas.swift Alma/Los4ToqueReglas.swift Pruebas/Los4Toque/main.swift -o /tmp/los4toque && /tmp/los4toque
// Las corre el robot en cada PR (testflight.yml, «Probar tocar Los 4»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = Los4ToqueReglas
let secreto = Los4AyudaReglas.pareceSecreto

// 1 · adónde lleva el toque
func ag(_ estado: String, _ extra: [String: Any] = [:]) -> [String: Any] { var d: [String: Any] = ["rol": "buscador", "estado": estado]; for (k, v) in extra { d[k] = v }; return d }
revisa(T.destino([:], teToca: false) == .pregunta, "sin datos del Hub: la Pregunta de Los 4")
revisa(T.destino(["agentes": [ag("libre"), ag("apagado")]], teToca: false) == .pregunta, "libres o apagados: la Pregunta")
// compra: null llega como NSNull (Juan, 17-dic-2026): no es una compra, ni abre sus pestañas ni deja «Parar» a la vista.
revisa(T.destino(["agentes": [["rol": "coordinador", "estado": "libre", "compra": NSNull(), "pide": NSNull(), "pausa": NSNull()]]], teToca: false) == .pregunta
       && !T.puedeParar(["agentes": [["rol": "coordinador", "estado": "libre", "compra": NSNull()]]]), "compra: null (NSNull) no es una compra")
revisa(T.destino(["agentes": [ag("libre"), ag("trabajando")]], teToca: false) == .sesiones, "uno trabajando: sus pestañas")
revisa(T.destino(["agentes": [ag("trabado")]], teToca: false) == .sesiones, "uno trabado: sus pestañas")
revisa(T.destino(["agentes": [ag("durmiendo")]], teToca: false) == .sesiones, "uno dormido a medio paso: sus pestañas")
revisa(T.destino(["agentes": [ag("libre", ["corriendo": true])]], teToca: false) == .sesiones, "corriendo un paso: sus pestañas")
revisa(T.destino(["agentes": [ag("libre", ["pide": ["que": "borrar"]])]], teToca: false) == .sesiones, "pide permiso: sus pestañas")
revisa(T.destino(["agentes": [ag("libre", ["espera": "pago"])]], teToca: false) == .sesiones, "espera un pago: sus pestañas")
revisa(T.destino(["agentes": [ag("libre")]], teToca: true) == .sesiones, "«Te toca a ti»: sus pestañas")
revisa(T.destino(["mapa": ["partes": [["estado": "libre"]]]], teToca: false) == .sesiones, "un plan a medias: sus pestañas")
revisa(T.destino(["mapa": ["partes": [["estado": "hecha"], ["estado": "cerrada"]]]], teToca: false) == .pregunta, "el plan terminado: la Pregunta")

// 1b · el ejemplo del banner llega escrito
revisa(T.ejemplo("  Mesa para dos\nmañana ", pareceSecreto: secreto) == "Mesa para dos mañana", "el ejemplo del banner: una línea")
revisa(T.ejemplo(nil, pareceSecreto: secreto) == nil && T.ejemplo("  ", pareceSecreto: secreto) == nil && T.ejemplo(7, pareceSecreto: secreto) == nil, "sin ejemplo: el toque de siempre")
revisa(T.ejemplo("mi contraseña es hola123", pareceSecreto: secreto) == nil, "un ejemplo con una clave no entra")
revisa(T.ejemplo(String(repeating: "a", count: 400), pareceSecreto: secreto)?.count == 280, "el ejemplo: como mucho 280 letras")

// 2 · navegar o tarea
revisa(T.clasificar("quiero hacer el trámite de la nacionalidad", pareceSecreto: secreto) == .tarea("quiero hacer el trámite de la nacionalidad"), "el trámite de la nacionalidad: tarea")
revisa(T.clasificar("Renovar el pasaporte", pareceSecreto: secreto) == .tarea("Renovar el pasaporte"), "renovar: tarea")
revisa(T.clasificar("sacar cita en el consulado", pareceSecreto: secreto) == .tarea("sacar cita en el consulado"), "sacar cita: tarea")
revisa(T.clasificar("necesito un vuelo a Madrid en enero", pareceSecreto: secreto) == .tarea("necesito un vuelo a Madrid en enero"), "necesito algo (no ver): tarea")
revisa(T.clasificar("quiero ver las noticias de hoy", pareceSecreto: secreto) == .navegar("quiero ver las noticias de hoy"), "quiero ver…: navegar")
revisa(T.clasificar("el clima de hoy", pareceSecreto: secreto) == .navegar("el clima de hoy"), "una búsqueda: navegar")
revisa(T.clasificar("netflix.com", pareceSecreto: secreto) == .navegar("netflix.com"), "una dirección: navegar")
revisa(T.clasificar("https://www.ejemplo.org/a b", pareceSecreto: secreto) == .navegar("https://www.ejemplo.org/a b"), "con https: navegar")
revisa(T.clasificar("   ", pareceSecreto: secreto) == .nada, "vacío: nada")
revisa(T.clasificar("mi contraseña es hola123", pareceSecreto: secreto) == .secreto, "una contraseña: no se manda")
revisa(T.clasificar("pagar con 4111 1111 1111 1111", pareceSecreto: secreto) == .secreto, "una tarjeta: no se manda")
revisa(T.esDireccion("sat.gob.mx/tramites") && !T.esDireccion("hola mundo.com") && !T.esDireccion("hola"), "qué es una dirección")

// 3 · lo que va al Hub
revisa(T.pedido("quiero hacer el trámite de la nacionalidad", pareceSecreto: secreto) == ["modo": "tarea", "que": "quiero hacer el trámite de la nacionalidad"], "la tarea va con modo tarea y el texto")
revisa(T.pedido("  ", pareceSecreto: secreto) == nil && T.pedido("el cvv es 123", pareceSecreto: secreto) == nil, "vacío o con secreto: nada")
revisa((T.pedido(String(repeating: "a", count: 2000), pareceSecreto: secreto)?["que"]?.count ?? 0) == T.queMax, "como mucho \(T.queMax) letras")

// 4 · las sugerencias
let su = T.sugerencias(recientes: ["www.netflix.com", "netflix.com", "www.google.com", "hub.spacioam.com", "sat.gob.mx", "a.com", "b.com"])
revisa(su.first?.texto == "netflix.com" && su.filter { $0.texto == "netflix.com" }.count == 1, "lo reciente primero, sin repetir ni www")
revisa(!su.contains { $0.texto.contains("google") || $0.texto.contains("spacioam") }, "sin Google ni Spacio AM")
revisa(su.count == 6 && su.filter { !$0.tarea && $0.completa }.count >= 3, "como mucho 6, con 3 recientes")
revisa(T.sugerencias(recientes: []) == T.deSiempre, "sin recientes: las de siempre")
revisa(T.deSiempre.contains { $0.tarea && !$0.completa }, "una de siempre empieza una tarea para terminarla")
revisa(T.estilo == .centro, "Juan eligió B · Pregunta al centro (17-dic-2026)")

// 5 · Tareas anteriores (lo que llega del Hub, cuatrotareas.js)
let hub: [[String: Any]] = [
    ["id": "p1", "que": "el horario del museo", "creado": 100, "quedo": "terminada", "pasos": [["t": "Buscador: abre de 9 a 17", "ok": true]], "porque": "", "necesita": "", "accion": ""],
    ["id": "p2", "que": "renovar un documento", "creado": 200, "quedo": "parada", "pasos": [], "porque": "Llegó a su tope de gasto.", "necesita": "Sube el tope", "accion": "otra_vez"],
    ["id": "p3", "que": "quiero hacer el trámite de ejemplo", "creado": 300, "quedo": "espera",
     "pasos": [["t": "Plan: buscar y llenar", "ok": true], ["t": "Falta, Revisor: revisar", "ok": false, "falta": true]], "porque": "Navegador espera tu sí.", "necesita": "Tu respuesta", "accion": "responder"],
    ["id": "p4", "que": "otra terminada", "creado": 400, "quedo": "terminada", "pasos": [], "accion": ""],
    ["id": "", "que": "sin id", "quedo": "terminada"], ["id": "p9", "que": "rara", "quedo": "inventado"],
]
let ts = T.tareas(hub)
revisa(ts.map { $0.id } == ["p3", "p2", "p4", "p1"], "lo que te espera primero, luego lo parado y lo terminado (la más nueva primero)")
revisa(ts.count == 4, "sin id o con un estado que no existe: fuera")
revisa(ts[0].boton == "Responder en sus pestañas" && ts[1].boton == "Pedirla otra vez" && ts[2].boton == nil, "el botón según lo que necesita")
revisa(ts[0].pasos.count == 2 && ts[0].pasos[1].falta && !ts[0].pasos[1].ok && ts[0].quedo.texto == "Te espera", "paso a paso, con lo que falta")
revisa(T.resumen(ts) == "4 tareas · 1 te espera · 1 parada" && T.resumen([]) == "Todavía no hay tareas", "el resumen de la sección cerrada")
revisa(T.tareas(nil).isEmpty && T.tareas([]).isEmpty, "sin datos: nada")
revisa(T.otraVez(ts[1], pareceSecreto: secreto) == ["modo": "tarea", "que": "renovar un documento"], "pedirla otra vez manda la misma tarea")
revisa(T.tareasEstilo == .boton, "Juan eligió B · Botón arriba para las Tareas anteriores (17-dic-2026)")

print(fallos == 0 ? "Tocar Los 4: todo bien" : "Tocar Los 4: \(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
