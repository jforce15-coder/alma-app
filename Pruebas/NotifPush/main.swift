// Pruebas de las notificaciones push (Alma/NotifPush.swift y AjustesNotif.planPush, Hub Ticket #28).
//   swiftc Alma/AjustesNotif.swift Alma/NotifPush.swift Pruebas/NotifPush/main.swift -o /tmp/notif-push && /tmp/notif-push
// Las corre el robot en cada PR (testflight.yml, «Probar las notificaciones push»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

// MARK: - Lo que trae el push (data.alma del Hub, pushapp.js)

let aj: [String: Any] = ["siri": true, "sonido": false, "vista": "siempre", "agrupar": "tipo"]
let lineasHub: [Any] = ["Socio: Brunelo", 3, "Mes: octubre"]
let alma: [String: Any] = ["id": "av1", "tipo": "socios", "aj": aj, "titulo": "Estado de cuenta", "lineas": lineasHub]
let viejo: [AnyHashable: Any] = ["aps": ["alert": ["title": "Alma", "body": "x"]], "custom": ["i": "os1", "a": ["alma": alma]]]
let nuevo: [AnyHashable: Any] = ["aps": ["alert": ["title": "Alma", "body": "x"]], "os_data": ["i": "os1"], "alma": alma]
let d1 = NotifPush.datos(viejo), d2 = NotifPush.datos(nuevo)
revisa(d1 != nil && d1 == d2, "lee data.alma en los dos formatos de OneSignal (custom.a y arriba)")
revisa(d1?.id == "av1" && d1?.tipo == .socios && d1?.titulo == "Estado de cuenta" && d1?.lineas == ["Socio: Brunelo", "Mes: octubre"],
       "el id del aviso, su tipo, el título y las líneas (lo que no es texto se descarta)")
revisa(d1?.ajuste.siri == true && d1?.ajuste.sonido == false && d1?.ajuste.agrupar == .tipo && d1?.ajuste.banner == true,
       "el ajuste del tipo viaja con el push; lo que falta, de fábrica")
revisa(NotifPush.datos(["aps": ["alert": "hola"]]) == nil, "un push sin datos de Alma se deja tal cual")
revisa(NotifPush.datos(["alma": ["id": "", "tipo": "socios"]]) == nil && NotifPush.datos(["alma": ["id": "a", "tipo": "clima"]]) == nil,
       "sin id o con un tipo que no existe, tampoco se toca")

// MARK: - El plan del push (la app dormida; la extensión no sabe si está bloqueado)

var a = AjusteNotif.deFabrica(.socios); a.siri = true
var p = AjustesNotif.planPush(tipo: .socios, ajuste: a, id: "av1")
revisa(p.siri && p.mostrar && p.contenido == .completo && p.nivel == .activa && p.sonido, "con Siri en el tipo: la anuncia Siri (app dormida), completa y con sonido")
a = AjusteNotif.deFabrica(.huespedes)
p = AjustesNotif.planPush(tipo: .huespedes, ajuste: a, id: "av1")
revisa(!p.siri && p.nivel == .activa, "sin Siri en el tipo: notificación normal, sin anuncio")
p = AjustesNotif.planPush(tipo: .urgentes, ajuste: .deFabrica(.urgentes), id: "u1")
revisa(p.siri && p.nivel == .urgente, "lo urgente de fábrica: con Siri y time-sensitive")
a = AjusteNotif.deFabrica(.equipo); a.vista = .desbloqueado
p = AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1")
revisa(p.contenido == .completo, "«solo desbloqueado» va completa: la tapa iOS con el teléfono bloqueado (Hub Decisión 150)")
a.vista = .nunca
revisa(AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1").contenido == .generico, "«nunca»: genérica")
a = AjusteNotif.deFabrica(.equipo); a.bloqueada = false
p = AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1")
revisa(!p.esperarDesbloqueo && p.nivel == .pasiva && !p.sonido && p.mostrar, "sin «Bloqueada»: llega pasiva, al centro, sin sonido (no puede esperar al desbloqueo)")
a = AjusteNotif.deFabrica(.equipo); a.centro = false
revisa(!AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1").quitarDelCentro, "sin «Centro»: la extensión no la puede quitar después")
a = AjusteNotif.deFabrica(.equipo); a.agrupar = .tipo
revisa(AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1").hilo == "alma.equipo", "agrupar por tipo: el hilo de su tipo, como las locales")
a = AjusteNotif(); a.bloqueada = false; a.centro = false; a.banner = false
revisa(!AjustesNotif.planPush(tipo: .equipo, ajuste: a, id: "e1").mostrar, "los tres apagados: no se muestra (el Hub tampoco la manda)")
var dp = d1!; dp.prueba = true; dp.ajuste.siri = false
revisa(NotifPush.plan(dp) == AjustesNotif.planPrueba(), "«Probar con Siri» por push: el plan de la prueba (con Siri aunque el tipo no lo tenga)")
revisa(NotifPush.plan(d1!) == AjustesNotif.planPush(tipo: .socios, ajuste: d1!.ajuste, id: "av1"), "lo demás, el plan de su tipo")
// El Resumen de la isla (Hub Decisión 154): llega como «resumen» y sale callado, sin Siri, aunque su tipo tenga sonido
let dr = NotifPush.datos(["alma": ["id": "resumen-20261222_manana", "tipo": "pendientes", "isla": "resumen", "aj": ["sonido": true, "siri": true, "banner": true, "bloqueada": true, "centro": true]]])
revisa(dr?.isla == "resumen", "el push del Resumen de la isla dice «resumen»")
let pr = NotifPush.plan(dr!)
revisa(pr.nivel == .pasiva && !pr.sonido && !pr.siri && pr.mostrar, "el Resumen de la isla sale callado (pasiva, sin sonido ni Siri) pero se ve")
revisa(NotifPush.datos(["alma": ["id": "x", "tipo": "pendientes", "isla": "otra"]])?.isla == "", "una isla desconocida se queda en \"\"")

// MARK: - Cómo se ve (igual con push y local)

var c = NotifPush.contenido(texto: "Ya está el cambio.", titulo: "Facturas", lineas: ["Pedido: botón", " ", "Qué falta: unir"])
revisa(c.titulo == "Alma · Facturas" && c.subtitulo == "Ya está el cambio." && c.cuerpo == "· Pedido: botón\n· Qué falta: unir", "con líneas: título, el aviso arriba y las líneas con viñetas")
c = NotifPush.contenido(texto: "Corto.")
revisa(c.titulo == "Alma" && c.subtitulo == "" && c.cuerpo == "Corto.", "sin líneas y corto: solo el texto")
let largo = "Juan, revisé lo que pediste. " + String(repeating: "Hay más detalle aquí y allá. ", count: 6)
c = NotifPush.contenido(texto: largo)
revisa(c.subtitulo == "Juan, revisé lo que pediste" && c.cuerpo.hasPrefix("Juan, revisé"), "largo: la primera frase arriba y el texto entero abajo")

// MARK: - Quién escribe y de qué tema (Hub Decisión 226)

let deClaudio = NotifPush.datos(["alma": ["id": "q1", "tipo": "pendientes", "titulo": "Necesito tu respuesta", "quien": "claudio", "tema": "Cámara del iPad", "orbita": "mpcam1"]])
revisa(deClaudio?.quien == "claudio" && deClaudio?.tema == "Cámara del iPad", "el push dice quién escribe y de qué tema")
c = NotifPush.contenido(texto: "¿Derecha o abajo?", titulo: "Necesito tu respuesta", lineas: ["Pedido: x"], quien: "claudio", tema: "Cámara del iPad")
revisa(c.titulo == "Claudio" && c.subtitulo == "Cámara del iPad" && c.cuerpo == "¿Derecha o abajo?", "como un mensaje: quién, de qué tema y qué dijo")
revisa(NotifPush.datos(["alma": ["id": "q1", "tipo": "pendientes", "quien": "otro"]])?.quien == "" && NotifPush.nombre("otro") == "Alma", "un nombre que no conoce la app nunca firma: escribe Alma")
var ph = PlanNotif()
revisa(NotifPush.hilo(ph, orbita: "mpcam1") == "alma.tema.mpcam1" && NotifPush.hilo(ph, orbita: "") == AjustesNotif.hiloDeSiempre, "los avisos de un tema van juntos; sin tema, el hilo de siempre")
ph.hilo = "alma.equipo"
revisa(NotifPush.hilo(ph, orbita: "mpcam1") == "alma.equipo", "si Juan eligió agrupar de otra forma, manda su ajuste")
let pc = NotifPush.previo(["previo": NotifPush.paraVer(titulo: "Necesito tu respuesta", texto: "¿Derecha o abajo?", lineas: [], quien: "claudio", tema: "Cámara del iPad")])
revisa(pc?.quien == "claudio" && pc?.titulo == "Cámara del iPad" && NotifPush.destinoJS(.pendiente("mp:mpcam1"), texto: "", previo: pc).contains("\"quien\":\"claudio\""), "al tocarla, su chat sale ya con quién y qué decía")

// MARK: - Sin duplicados

revisa(!NotifPush.mostrarLocal(["id": "a1", "push": true], enCentro: []), "lo que ya salió por push no se arma otra vez en la app")
revisa(!NotifPush.mostrarLocal(["id": "a1"], enCentro: ["a1"]), "si una con su id ya está en el centro, tampoco")
revisa(NotifPush.mostrarLocal(["id": "a2"], enCentro: ["a1"]) && NotifPush.mostrarLocal(["texto": "x"], enCentro: []), "lo demás, como siempre")

// MARK: - Registro (lo que manda el Hub y lo que la app le dice)

let cf = NotifPush.config(["app_id": "app1", "externo": "alma_x"])
revisa(cf?.app == "app1" && cf?.externo == "alma_x", "con qué registrarse: el App ID y el external_id que manda el Hub")
revisa(NotifPush.config(nil) == nil && NotifPush.config(["app_id": "app1"]) == nil && NotifPush.config(["app_id": " ", "externo": "alma_x"]) == nil,
       "sin las dos (no hay llaves en el Hub), nada: avisos locales como hoy")
revisa(NotifPush.listo(permiso: true, suscripcion: "s1", optedIn: true, externoApp: "alma_x", externoHub: "alma_x"), "listo: permiso, suscripción y el mismo external_id")
revisa(!NotifPush.listo(permiso: false, suscripcion: "s1", optedIn: true, externoApp: "alma_x", externoHub: "alma_x")
       && !NotifPush.listo(permiso: true, suscripcion: nil, optedIn: true, externoApp: "alma_x", externoHub: "alma_x")
       && !NotifPush.listo(permiso: true, suscripcion: "s1", optedIn: false, externoApp: "alma_x", externoHub: "alma_x")
       && !NotifPush.listo(permiso: true, suscripcion: "s1", optedIn: true, externoApp: "alma_y", externoHub: "alma_x"),
       "sin permiso, sin suscripción, pausada o con otro usuario: no está lista (el Hub no manda push)")
revisa(NotifPush.avisaQueDuerme(calle: false, conferencia: false, anillo: false, llamada: false), "al dormirse sin nada encendido, avisa al Hub")
revisa(!NotifPush.avisaQueDuerme(calle: true, conferencia: false, anillo: false, llamada: false) && !NotifPush.avisaQueDuerme(calle: false, conferencia: true, anillo: false, llamada: false)
       && !NotifPush.avisaQueDuerme(calle: false, conferencia: false, anillo: true, llamada: false), "con Modo calle, conferencia o el anillo sigue despierta: no avisa")
revisa(!NotifPush.avisaQueDuerme(calle: false, conferencia: false, anillo: false, llamada: true), "en una llamada no se da por dormida: el Hub no manda push que la corte (Juan, 27-nov-2026)")

// MARK: - Al tocarla: el chat con el id del anillo o del tema (Hub #583 T1.3)

let conId: [String: Any] = ["id": "av9", "tipo": "socios", "aj": aj, "titulo": "Cupos Google", "orbita": "mpmpcupos1"]
let pushViejo: [AnyHashable: Any] = ["custom": ["a": ["alma": conId]]], pushNuevo: [AnyHashable: Any] = ["alma": conId]
revisa(NotifPush.datos(pushViejo)?.orbita == "mpmpcupos1" && NotifPush.orbita(pushViejo) == "mpmpcupos1" && NotifPush.orbita(pushNuevo) == "mpmpcupos1",
       "el push trae el id del anillo en data.alma (en los dos formatos de OneSignal)")
revisa(NotifPush.orbita(["id": "av1", "orbita": "tm123abc"]) == "tm123abc", "la local lo lleva en userInfo")
revisa(NotifPush.orbita(viejo) == nil && NotifPush.datos(viejo)?.orbita == "" && NotifPush.orbita(["orbita": ""]) == nil, "sin id (un aviso suelto), nada: se abre la app como siempre")
revisa(NotifPush.idOrbita("xx123") == nil && NotifPush.idOrbita("mp\"><script>") == nil && NotifPush.idOrbita("mp") == nil && NotifPush.idOrbita("es-1") == nil
       && NotifPush.idOrbita("ob" + String(repeating: "a", count: 90)) == nil && NotifPush.idOrbita("esesc1") == "esesc1" && NotifPush.idOrbita("obk2x91") == "obk2x91",
       "solo ids del Hub («mp», «es», «ob», «tm» y letras o números): lo demás nunca llega a la página")
revisa(NotifPush.pregunta(titulo: "Cupos Google") == "¿Qué pasó con «Cupos Google»? Cuéntame qué se hizo y en qué estado quedó."
       && NotifPush.pregunta(titulo: " ").hasPrefix("¿Qué pasó con esto?"), "la pregunta, como la del anillo (con su nombre si lo trae)")
revisa(NotifPush.pregunta(titulo: "No se pudo").hasPrefix("¿Qué pasó con esto?")
       && NotifPush.pregunta(titulo: "Cambio listo").hasPrefix("¿Qué pasó con esto?")
       && NotifPush.pregunta(titulo: "x").hasPrefix("¿Qué pasó con esto?")
       && NotifPush.pregunta(titulo: "Llamada fallida navegador").hasPrefix("¿Qué pasó con «Llamada fallida navegador»?"),
       "un título genérico («No se pudo», una letra) no va entre «» (Decisión 127)")
let js = NotifPush.abrirChatJS(orbita: "mpmpcupos1", texto: "¿Qué pasó con «Cupos \"Google\"»?")
revisa(js.contains("SANav.chat(o)") && js.contains("\"orbita\":\"mpmpcupos1\"") && js.contains("\\\"Google\\\"") && js.hasSuffix(",30)"),
       "el JavaScript llama a SANav.chat con texto y orbita (en JSON, las comillas escapadas) y reintenta mientras carga")
revisa(NotifPush.abrirChatJS(orbita: "malo", texto: "x") == "", "con un id raro no arma nada")

// MARK: - Al tocarla: la conversación o el ítem exacto (Juan, 27-nov-2026)
let pushConv: [AnyHashable: Any] = ["custom": ["a": ["alma": ["id": "h1", "tipo": "urgentes", "abrir": ["t": "conv", "id": "HM4X2B9"]]]]]
revisa(NotifPush.destino(pushConv) == .conversacion("HM4X2B9"), "el push de un huésped que espera lleva a su conversación")
revisa(NotifPush.destino(["alma": ["id": "a", "tipo": "pendientes", "abrir": ["t": "pend", "id": "p9"], "orbita": "mpabc1"]]) == .pendiente("p9"),
       "lo que necesita su sí abre su tarjeta (manda «abrir», no el anillo)")
revisa(NotifPush.destino(["id": "a", "abrir": ["t": "noti", "id": "av:av7:123"]]) == .notificacion("av:av7:123"), "la local lleva lo mismo en userInfo: su renglón en Notificaciones")
revisa(NotifPush.destino(["id": "a", "abrir": ["t": "orbita", "id": "mpmpcupos1"]]) == .orbita("mpmpcupos1"), "el resultado de un pedido: el chat de ese pedido")
revisa(NotifPush.teToca(["custom": ["a": ["alma": ["id": "a", "tipo": "pendientes", "abrir": ["t": "tetoca", "id": "navegador"]]]]]) == "navegador" && NotifPush.teToca(["abrir": ["t": "tetoca", "id": "revisor"]]) == "revisor", "«Te toca a ti»: la pestaña de ese agente, por push o local")
revisa(NotifPush.teToca(["abrir": ["t": "tetoca", "id": "otro"]]) == nil && NotifPush.teToca(["abrir": ["t": "pend", "id": "navegador"]]) == nil && NotifPush.teToca(pushConv) == nil, "solo los cuatro, y solo con ese destino")
revisa(NotifPush.destino(pushViejo) == .orbita("mpmpcupos1"), "un Hub viejo (sin «abrir»): el anillo, como antes")
revisa(NotifPush.destino(viejo) == nil && NotifPush.destino(["abrir": ["t": "conv", "id": "a\"><script>"]]) == nil && NotifPush.destino(["abrir": ["t": "otra", "id": "x"]]) == nil,
       "sin destino o con un id raro, nada: se abre la app como siempre")
revisa(NotifPush.urlConversacion("HM4X2B9")?.absoluteString == "https://hub.spacioam.com/?conv=HM4X2B9" && NotifPush.urlConversacion("a b") == nil,
       "la conversación del huésped en el Hub (?conv=)")
let conv = NotifPush.abrirConvJS("HM4X2B9")
revisa(conv.contains("AlmaConv.abrir(\"/alma/bandeja.html?p=\"+encodeURIComponent(i))") && conv.contains("\"HM4X2B9\",\"https://hub.spacioam.com/?conv=HM4X2B9\",30)")
       && NotifPush.abrirConvJS("x'y") == "" && NotifPush.abrirConvJS("") == "",
       "la conversación se abre dentro del inicio (capa de Conversaciones, Hub #1394); con una página vieja, como antes; un id raro no arma nada")
let ver = NotifPush.verJS(pendiente: true, id: "p9")
revisa(ver.contains("SANav.ver(t,i)") && ver.contains("\"pend\",\"p9\"") && ver.hasSuffix(",200,null)") && NotifPush.verJS(pendiente: false, id: "x'y") == "",
       "el JavaScript abre la tarjeta en su hoja (SANav.ver) y reintenta mientras carga; con un id raro, nada")
// Decisión 089 (Hub): con SADestino la abre la misma pieza que la push del Hub web (si ya se resolvió, dice por quién).
let iSD = ver.range(of: "SADestino.abrir(t,i,p)"), iSN = ver.range(of: "SANav.ver(t,i)")
revisa(iSD != nil && iSN != nil && iSD!.lowerBound < iSN!.lowerBound && ver.contains("window.SADestino&&SADestino.abrir"),
       "el JavaScript usa SADestino primero (tarjeta resuelta: «Ya está resuelto» y por quién) y SANav.ver con un Hub viejo")

// Decisión 090 (Hub): toda notificación vuelve primero al inicio completo (SADestino.inicio) y después abre su destino.
let destinos: [NotifPush.Destino] = [.conversacion("HM4X2B9"), .pendiente("p9"), .notificacion("av:m1:1"), .orbita("mp12")]
let jsDest = destinos.map { NotifPush.destinoJS($0, texto: "¿Qué pasó?") }
revisa(jsDest.allSatisfy { $0.hasPrefix(NotifPush.inicioJS) } && NotifPush.inicioJS.contains("SADestino.inicio()") && NotifPush.inicioJS.hasPrefix("try{"),
       "cada destino empieza con SADestino.inicio() (cierra las pruebas y quita la tapa: nunca la pantalla con solo la roca)")
revisa(jsDest[0].hasSuffix(NotifPush.abrirConvJS("HM4X2B9")) && jsDest[1].hasSuffix(NotifPush.verJS(pendiente: true, id: "p9"))
       && jsDest[2].hasSuffix(NotifPush.verJS(pendiente: false, id: "av:m1:1")) && jsDest[2].contains("\"noti\",\"av:m1:1\""),
       "después del inicio va su destino; «Alma te dejó un mensaje» lleva el id del mensaje (SADestino lo abre con su contexto)")
revisa(NotifPush.destinoJS(.pendiente("x'y"), texto: "") == "" && NotifPush.destinoJS(.conversacion(""), texto: "") == "",
       "con un id raro no se arma nada (ni siquiera la vuelta al inicio)")

// Hub Decisión 150: el toque lleva lo que decía la notificación, para verlo ya.
let entero = "El técnico terminó. " + String(repeating: "Dejó todo en orden y ", count: 20)
revisa(NotifPush.previo(["previo": NotifPush.paraVer(titulo: "Facturas", texto: entero, lineas: ["Pedido: botón"])])
       == NotifPush.Previo(titulo: "Facturas", texto: entero.trimmingCharacters(in: .whitespacesAndNewlines), lineas: ["Pedido: botón"]),
       "el título, el texto entero y las líneas son los del aviso")
revisa(NotifPush.previo([:]) == nil && NotifPush.previo(["previo": NotifPush.paraVer(titulo: "", texto: "  ", lineas: [])]) == nil,
       "sin vista previa no va nada: lo trae el Hub")
revisa(AjustesNotif.tapar(soloDesbloqueado: true, muestraSiempre: true) && !AjustesNotif.tapar(soloDesbloqueado: true, muestraSiempre: false)
       && !AjustesNotif.tapar(soloDesbloqueado: false, muestraSiempre: true), "«solo desbloqueado» con previsualizaciones «Siempre»: la tapa la app")
revisa(NotifPush.entraTemprano(.notificacion("av:m1:1")) && NotifPush.entraTemprano(.pendiente("pd1")) && !NotifPush.entraTemprano(.conversacion("h1")) && !NotifPush.entraTemprano(.orbita("m1")),
       "solo la ventanita entra antes de que la página termine de cargar")
let raro = NotifPush.previoJS(NotifPush.Previo(titulo: "a\"b", texto: "</script>\u{2028}x"))
revisa(!raro.contains("</script>") && !raro.contains("\u{2028}") && raro.contains("a\\\"b"), "el texto va escapado a la página")
revisa(NotifPush.destinoJS(.notificacion("av:m1:1"), texto: "", previo: NotifPush.Previo(titulo: "T", texto: "Hola")).contains("\"texto\":\"Hola\""), "va con el toque")
revisa(NotifPush.idAviso(["id": "av1"]) == "av1" && NotifPush.idAviso(pushConv) == "h1" && NotifPush.idAviso([:]) == nil, "el id del aviso tocado: local o push")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
