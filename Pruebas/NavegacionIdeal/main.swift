// Pruebas de Find by ALMA, la navegación ideal (Hub specs/2026-12-17-navegacion-ideal): el Sitio seguro, las cuatro
// intenciones y el Plan del trámite. Corren solas, sin iOS, desde la raíz:
//   swiftc Alma/SitioSeguroReglas.swift Alma/NavegadorVozReglas.swift Alma/Los4AyudaReglas.swift Alma/Los4ToqueReglas.swift \
//     Alma/IntencionReglas.swift Alma/TramitePlanReglas.swift Pruebas/NavegacionIdeal/main.swift -o /tmp/nav-ideal && /tmp/nav-ideal
// Las corre el robot en cada PR (testflight.yml, «Probar la navegación ideal (Find by ALMA)»). Los casos del sitio son los
// mismos del Hub (.github/navegacion-ideal.js): si cambias uno, cambia el otro.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = SitioSeguroReglas
typealias I = IntencionReglas
typealias P = TramitePlanReglas
typealias E = NavegadorVozReglas.Elemento
let secreto = Los4AyudaReglas.pareceSecreto

// 1 · Sitio seguro: los mismos casos que el Hub
do {
    let casos: [(String, S.Nivel)] = [
        ("https://sede.mjusticia.gob.es/es/tramites/nacionalidad", .oficial),
        ("https://www.agenciatributaria.gob.es/AEAT.sede/", .oficial),
        ("https://sede.agenciatributaria.es/", .oficial),
        ("https://www.irs.gov/", .oficial),
        ("https://www.gov.uk/apply-citizenship", .oficial),
        ("https://portal.sat.gob.gt/portal/", .oficial),
        ("https://examenes.cervantes.es/es/ccse", .oficial),
        ("https://www.google.com/search?q=hola", .confiable),
        ("https://es.wikipedia.org/wiki/Nacionalidad", .confiable),
        ("http://www.ejemplo.com/", .noSeguro),
        ("https://192.168.1.10/login", .noSeguro),
        ("https://xn--agenciatributaria-q2b.com/", .noSeguro),
        ("https://tramites-gob-es.com/nacionalidad", .noSeguro),
        ("https://nacionalidad-espanola.online/", .noSeguro),
        ("https://citas-extranjeria.xyz/", .noSeguro),
        ("https://www.seguridadsocial-ayuda.com/", .noSeguro),
        ("https://sede.gob.es@estafa.com/", .noSeguro),
        ("notadirección", .noSeguro),
    ]
    for (u, n) in casos {
        let j = S.juzgar(u)
        revisa(j.nivel == n, "sitio: \(u) → \(n.rawValue)" + (j.nivel == n ? "" : " (salió \(j.nivel.rawValue): \(j.riesgos.joined(separator: " ")))"))
    }
    let cerv = S.juzgar("https://examenes.cervantes.es/")
    revisa(cerv.oficial == "autorizado" && cerv.para.contains("nacionalidad"), "el Cervantes es autorizado para el examen de la nacionalidad")
    revisa(S.juzgar("http://sede.mjusticia.gob.es/").nivel == .noSeguro, "oficial pero sin https: no seguro (el candado manda)")
    revisa(S.juzgar("http://x.com/").riesgos.contains { $0.contains("candado") }, "el riesgo se dice en simple («no tiene candado»)")
    revisa(S.host("https://sede.gob.es@estafa.com/x") == "estafa.com" && S.host("https://www.Ejemplo.com:8443/a") == "ejemplo.com", "el sitio de verdad, sin www ni puerto")
    let aviso = S.aviso(S.juzgar("https://tramites-gob-es.com/"))
    revisa(aviso.contains("no es un sitio seguro") && aviso.contains("contraseñas, tarjetas"), "el aviso dice el sitio, sus riesgos y qué no escribir")
    // Cuándo pregunta el Navegador
    revisa(S.preguntar("https://tramites-gob-es.com/", permitidos: []) != nil, "un sitio no seguro: pregunta")
    revisa(S.preguntar("https://tramites-gob-es.com/otra", permitidos: ["tramites-gob-es.com"]) == nil, "con el sí de Juan para ese sitio: ya no pregunta")
    revisa(S.preguntar("https://sede.mjusticia.gob.es/", permitidos: []) == nil && S.preguntar("https://es.wikipedia.org/", permitidos: []) == nil, "oficial o confiable: no pregunta")
    revisa(S.preguntar("https://hub.spacioam.com/alma/inicio.html", permitidos: []) == nil, "las páginas de Spacio AM nunca preguntan")
    revisa(S.preguntar("about:blank", permitidos: []) == nil && S.preguntar("mailto:x@y.com", permitidos: []) == nil, "lo que no es web no pregunta")
}

// 2 · Las cuatro intenciones
do {
    func de(_ t: String, voz: Bool = false) -> I.Intencion {
        I.intencion(t, pedido: Los4ToqueReglas.clasificar(t, pareceSecreto: secreto), voz: voz)
    }
    revisa(de("Tengo que hacer el trámite para la nacionalidad española") == .tramite("Tengo que hacer el trámite para la nacionalidad española"), "trámite: primero el plan")
    revisa(de("Quiero hacer el trámite de la nacionalidad", voz: true) == .tramite("Quiero hacer el trámite de la nacionalidad"), "trámite también en voz")
    revisa(de("Renovar el pasaporte guatemalteco") == .tramite("Renovar el pasaporte guatemalteco"), "renovar el pasaporte: trámite")
    revisa(de("llévame a la solicitud", voz: true) == .seccion("llévame a la solicitud"), "en voz, «la solicitud» de una página es navegar, no un trámite")
    revisa(de("muéstrame los trámites", voz: true) == .seccion("muéstrame los trámites"), "en voz, «los trámites» de una página es su sección")
    revisa(de("El pago de autónomos de la seguridad social") == .seccion("El pago de autónomos de la seguridad social"), "una sección de un sitio")
    revisa(de("Muéstrame las cinco mejores opciones de hoteles en Madrid") == .mejores("hoteles en madrid", 5), "las cinco mejores: la búsqueda y cuántas")
    revisa(de("top 3 de cafeterías en Antigua") == .mejores("cafeterias en antigua", 3), "top 3")
    revisa(de("muéstrame las mejores opciones", voz: true) == .mejores("", 5), "las mejores de la búsqueda abierta (5 por defecto)")
    revisa(de("las 5 mejores pizzerías en google") == .mejores("pizzerias", 5), "«en google» no se busca")
    revisa(de("el mejor restaurante de Madrid") == .seccion("el mejor restaurante de Madrid"), "«el mejor» solo es una búsqueda")
    revisa(de("boe.es") == .pagina("boe.es") && de("https://www.dgt.es/") == .pagina("https://www.dgt.es/"), "una dirección: la página tal cual")
    revisa(de("Comparar precios de vuelos a Madrid") == .tarea("Comparar precios de vuelos a Madrid"), "varios pasos que no son trámite: a Los 4 sin plan")
    revisa(de("Comparar precios de vuelos a Madrid", voz: true) == .seccion("Comparar precios de vuelos a Madrid"), "en voz, como antes: navegar")
    revisa(de("mi tarjeta es 4111 1111 1111 1111") == .secreto, "una tarjeta: no se manda")
    revisa(de("   ") == .nada, "nada")
    // Elegir entre las mejores
    revisa(I.elegida("abre la 3") == 3 && I.elegida("la tercera") == 3 && I.elegida("opción dos") == 2 && I.elegida("el número 1") == 1, "«abre la 3», «la tercera», «opción dos»")
    revisa(I.elegida("abre la página de precios") == nil && I.elegida("hola") == nil, "otra cosa no es un número")
    let res = [
        E(id: "1", rol: "enlace", nombre: "Hotel Uno - Sitio oficial", ruta: "/", dominio: "hoteluno.com"),
        E(id: "2", rol: "enlace", nombre: "Hotel Uno - Reservas", ruta: "/reservas", dominio: "hoteluno.com"),
        E(id: "3", rol: "enlace", nombre: "Imágenes", ruta: "/search", dominio: "google.com"),
        E(id: "4", rol: "enlace", nombre: "Los 10 mejores hoteles de Madrid", ruta: "/madrid", dominio: "guia.es"),
        E(id: "5", rol: "boton", nombre: "Reservar ya", riesgo: true, dominio: "ofertas.com"),
        E(id: "6", rol: "enlace", nombre: "Turismo de Madrid", ruta: "/hoteles", dominio: "esmadrid.com"),
    ]
    let m = I.mejores(res, 5)
    revisa(m.map(\.id) == ["1", "4", "6"], "las mejores: sitios distintos, en el orden del buscador, sin Google ni lo que paga")
    revisa(I.mejores(res, 2).map(\.id) == ["1", "4"], "como mucho las que pidió")
    revisa(I.direccion(res[3]) == "https://guia.es/madrid" && I.direccion(E(id: "x", rol: "enlace", nombre: "x", dominio: "a.com")) == "https://a.com/", "la dirección de un resultado")
    let f = I.fraseMejores(m)
    revisa(f.hasPrefix("Estas son las 3 mejores: 1, Hotel Uno") && f.contains("abre la 2"), "la frase las numera y dice cómo elegir")
    revisa(I.fraseMejores([E(id: "o", rol: "enlace", nombre: "Sede", dominio: "sede.seg-social.gob.es")]).contains("(oficial)"), "marca la oficial")
}

// 3 · El Plan del trámite
do {
    let delHub: [String: Any] = [
        "que": "trámite de la nacionalidad española",
        "oficial": "sede.mjusticia.gob.es",
        "que_sigue": "Revisa los pasos.",
        "pasos": [
            ["t": "Abrir la sede electrónica del Ministerio de Justicia", "sitio": "sede.mjusticia.gob.es", "toca": "", "nivel": "oficial"],
            ["t": "Entrar con Cl@ve", "sitio": "sede.mjusticia.gob.es", "toca": "login", "nivel": "oficial"],
            ["t": "Pagar la tasa 790", "sitio": "sede.agenciatributaria.gob.es", "toca": "pago", "nivel": "oficial"],
            ["t": "Ver una guía", "sitio": "tramites-gob-es.com", "toca": "", "nivel": "no_seguro", "riesgo": "Se parece a un sitio del gobierno, pero no lo es."],
            ["t": "no"],
        ],
    ]
    guard let plan = P.leer(delHub) else { revisa(false, "el plan del Hub se lee"); exit(1) }
    revisa(plan.pasos.count == 4 && plan.oficial == "sede.mjusticia.gob.es", "el plan del Hub se lee (sin los pasos vacíos)")
    revisa(plan.pasos[1].toca == .login && plan.pasos[2].toca == .pago && plan.pasos[2].toca.texto.contains("tú pagas"), "marca lo que te toca: entrar y pagar (tú pagas)")
    revisa(P.marca(plan.pasos[0]) == "Oficial" && P.marca(plan.pasos[3]).hasPrefix("No seguro"), "marca oficial y no seguro")
    revisa(P.leer(nil) == nil && P.leer(["pasos": [[String: Any]]()]) == nil, "sin pasos: no hay plan")
    // Juan lo cambia
    var p2 = P.cambiar(plan, id: 0, texto: "Abrir la sede del Ministerio")
    revisa(p2.pasos[0].texto == "Abrir la sede del Ministerio", "reescribir un paso")
    p2 = P.cambiar(p2, id: 1, texto: "  ")
    revisa(p2.pasos.count == 3 && !p2.pasos.contains { $0.id == 1 }, "un paso vacío se quita")
    p2 = P.quitar(p2, id: 3)
    let (p3, nuevo) = P.agregar(p2, texto: "Pedir cita para la jura")
    revisa(p3.pasos.count == 3 && nuevo == 4 && p3.pasos.last?.texto == "Pedir cita para la jura", "agregar al final con un id nuevo")
    var lleno = plan
    for _ in 0..<20 { lleno = P.agregar(lleno, texto: "Otro paso").plan }
    revisa(lleno.pasos.count == P.pasosMax && P.agregar(lleno).id == nil, "como mucho \(P.pasosMax) pasos")
    // Empezar
    let pg = P.pagina(p3, pareceSecreto: secreto)
    let pasos = pg?["pasos"] as? [[String: String]]
    revisa(pg?["modo"] as? String == "tarea" && pg?["que"] as? String == "trámite de la nacionalidad española" && pasos?.count == 3, "Empezar manda modo tarea con sus pasos")
    revisa(pasos?[1]["toca"] == "pago" && pasos?[0]["sitio"] == "sede.mjusticia.gob.es", "cada paso lleva su sitio y lo que te toca")
    let conTarjeta = P.agregar(p3, texto: "Pagar con la tarjeta 4111 1111 1111 1111").plan
    revisa(P.pagina(conTarjeta, pareceSecreto: secreto) == nil && P.pasoConSecreto(conTarjeta, pareceSecreto: secreto) == 4, "un paso con tarjeta: no sale nada y se dice cuál")
    revisa(!P.listo(P.Plan(que: "x", pasos: [P.Paso(id: 0, texto: "ab")])) && P.pagina(P.Plan(que: "x", pasos: []), pareceSecreto: secreto) == nil, "sin pasos de verdad no se empieza")
}

// 4 · Parar y cancelar
do {
    revisa(Los4ToqueReglas.puedeParar(["agentes": [["rol": "coordinador", "estado": "trabajando"]]]), "trabajando: se ve «Parar»")
    revisa(Los4ToqueReglas.puedeParar(["agentes": [["rol": "investigador", "estado": "libre", "espera": "pago"]]]), "esperando un pago: también")
    revisa(!Los4ToqueReglas.puedeParar(["agentes": [["rol": "coordinador", "estado": "libre"]]]) && !Los4ToqueReglas.puedeParar([:]), "quietos: no hay nada que parar")
    let L = Los4ToqueReglas.tareas([["id": "p1", "que": "La nacionalidad", "quedo": "trabajando", "cancelable": true], ["id": "p2", "que": "Otra", "quedo": "terminada"]])
    revisa(L.first { $0.id == "p1" }?.cancelable == true && L.first { $0.id == "p2" }?.cancelable == false, "Tareas anteriores: solo la que sigue en curso se puede cancelar")
}

print(fallos == 0 ? "Find by ALMA: todo bien" : "Find by ALMA: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
