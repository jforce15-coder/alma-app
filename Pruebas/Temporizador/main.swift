import Foundation

// Prueba de los Temporizadores con Alma (Juan, 12-dic-2026): en casa (el celular ve las bocinas de Google Home en su Wi-Fi)
// la bocina cuenta y suena; afuera, el celular. Lo que pide la herramienta, la lista, la notificación y la cola de la
// bocina (TemporizadorReglas.swift).
var fallos = 0
func revisa(_ c: Bool, _ m: String) { print((c ? "✓ " : "✗ ") + m); if !c { fallos += 1 } }
typealias R = TemporizadorReglas
let ahora = Date(timeIntervalSince1970: 1_800_000_000)
func t(_ id: String, _ en: Double, nombre: String = "", dueno: String = "iPhone", donde: String = "casa", suena: String = "", seg: Int = 600) -> R.Temporizador {
    R.Temporizador(id: id, nombre: nombre, fin: ahora.addingTimeInterval(en), seg: seg, dueno: dueno, donde: donde, suena: suena)
}

// Dónde se pidió
revisa(R.donde(veBocina: true) == .casa && R.donde(veBocina: false) == .afuera, "ve las bocinas de casa = en casa; si no, afuera")

// Lo que pide la herramienta
revisa(R.segundos(["minutos": 10]) == 600, "10 minutos son 600 s")
revisa(R.segundos(["horas": 1, "minutos": "5"]) == 3900, "horas y minutos se suman (también como texto)")
revisa(R.segundos(["minutos": "1,5"]) == 90, "1,5 minutos con coma")
revisa(R.segundos(["segundos": NSNumber(value: 45)]) == 45, "un número de JSON se lee")
revisa(R.segundos([:]) == nil && R.segundos(["minutos": -3]) == nil, "sin tiempo (o negativo) no hay temporizador")
revisa(R.motivo(segundos: 3, corriendo: 0) != nil && R.motivo(segundos: 13 * 3600, corriendo: 0) != nil, "de 5 s a 12 h")
revisa(R.motivo(segundos: 60, corriendo: R.cuantos) != nil && R.motivo(segundos: 60, corriendo: 4) == nil, "hasta 5 a la vez")
revisa(R.nombre("pasta <b>\n al dente|") == "pasta b al dente", "el nombre se limpia")
revisa(R.nombre(String(repeating: "a", count: 80)).count == 40, "el nombre se corta a 40")
revisa(R.accion(["accion": "Cancelar"]) == "cancelar" && R.accion(["minutos": 3]) == "poner" && R.accion([:]) == "ver", "la acción (o se deduce)")
revisa(R.texto(45) == "45 s" && R.texto(600) == "10 min" && R.texto(61) == "2 min" && R.texto(3900) == "1 h 5 min" && R.texto(7200) == "2 h", "el tiempo en simple, hacia arriba")

// La lista
let deHub: [[String: Any]] = [["id": "a", "nombre": "pasta", "fin": 1_800_000_600_000.0, "seg": 600, "dueno": "iPhone", "donde": "casa", "suena": ""],
                              ["id": "b", "fin": 1_800_000_060_000.0, "seg": 60, "dueno": "iPad", "donde": "afuera"], ["id": "", "fin": 1.0], ["nombre": "sin id"]]
let hub = R.desdeHub(deHub)
revisa(hub.map(\.id) == ["b", "a"], "la lista del Hub se lee y se ordena por fin (lo roto se salta)")
revisa(hub.last?.fin == ahora.addingTimeInterval(600), "el fin viene en milisegundos")
let l1 = R.local(segundos: 90, nombre: "té", donde: .afuera, aparato: "iPhone", ahora: ahora)
revisa(l1.id.hasPrefix("l") && l1.fin == ahora.addingTimeInterval(90) && l1.dueno == "iPhone", "sin internet vive en el aparato (id «l…»)")
revisa(R.mios(hub, aparato: "iPhone").map(\.id) == ["a"], "los míos son los que pidió este aparato")
let antes = [t("a", 600, suena: "bocina"), l1, t("lviejo", -500)]
let u = R.unir(hub: hub, antes: antes, aparato: "iPhone", ahora: ahora)
revisa(u.first(where: { $0.id == "a" })?.suena == "bocina", "lo que este aparato sabe de dónde suena no se pierde")
revisa(u.contains(where: { $0.id == l1.id }) && !u.contains(where: { $0.id == "lviejo" }), "los locales siguen; los que terminaron hace más de 2 min se van")
revisa(R.podar([t("x", -130), t("y", -60)], ahora: ahora).map(\.id) == ["y"], "uno que terminó se guarda 2 min")

// Cancelar
let tres = [t("1", 60, nombre: "Pasta"), t("2", 120, nombre: "huevos"), t("3", 300, nombre: "Café")]
revisa(R.cuales(tres, cual: "todos", ahora: ahora).count == 3, "«todos» quita todos")
revisa(R.cuales(tres, cual: "cafe", ahora: ahora).map(\.id) == ["3"], "por nombre, sin acentos")
revisa(R.cuales(tres, cual: "los huevos", ahora: ahora).map(\.id) == ["2"], "por parte del nombre")
revisa(R.cuales(tres, cual: "", ahora: ahora).isEmpty && R.cuales([tres[0]], cual: "", ahora: ahora).count == 1, "sin decir cuál, solo si hay uno")
revisa(R.marcas([t("a", 60, suena: "bocina"), t("lx", 60, suena: "celular"), t("b", 60)]) == [["id": "a", "suena": "bocina"]], "al Hub solo dónde suenan los suyos")

// Lo que dice Alma
revisa(R.respuestaPoner(t("a", 600, nombre: "pasta"), enCasa: true) == "Listo: temporizador de 10 min para pasta. Al terminar suena en las bocinas de casa.", "en casa dice que suena en las bocinas")
revisa(R.respuestaPoner(t("a", 600), enCasa: false).hasSuffix("suena en tu celular."), "afuera dice que suena en el celular")
revisa(R.respuestaVer([t("a", 125, nombre: "pasta")], ahora: ahora) == "pasta: faltan 3 min.", "cuánto falta")
revisa(R.respuestaVer([], ahora: ahora) == "No hay temporizadores corriendo.", "sin temporizadores")
revisa(R.respuestaCancelar([], quedan: 2).contains("cuál"), "si no sabe cuál, pregunta")

// La notificación
let enBocina = R.aviso(t("a", 600, suena: "bocina"), ahora: ahora)!
let enCelular = R.aviso(t("b", 60, donde: "afuera", suena: "celular"), ahora: ahora)!
revisa(enBocina.sonido == R.celularSuenaEnCasa && enCelular.sonido, "afuera la notificación suena; con la bocina, en silencio")
revisa(R.aviso(t("c", 60), ahora: ahora)!.sonido, "mientras la bocina no confirma, el celular suena (por si acaso)")
revisa(enBocina.id == R.prefijoAviso + "a" && enBocina.espera == 600, "su id y cuándo suena")
revisa(R.aviso(t("d", -1), ahora: ahora) == nil, "uno que ya terminó no se programa")
let pl = R.plan(programadas: ["a": R.huellaAviso(t("a", 600)), "z": "z|\(Int(ahora.timeIntervalSince1970) + 100)|", "y": "y|\(Int(ahora.timeIntervalSince1970) - 5)|"],
                mios: [t("a", 600, suena: "bocina"), t("b", 60)], ahora: ahora)
revisa(pl.poner.map(\.id).sorted() == ["a", "b"], "se programa lo nuevo y lo que cambió de lugar")
revisa(pl.quitar == ["z"] && pl.olvidar == ["y"], "el cancelado se quita; el que ya sonó se olvida")

// La bocina cuenta
revisa(R.paraBocina([t("a", 600), t("b", 600, donde: "afuera"), t("c", 600, suena: "celular"), t("d", 4 * 3600), t("e", -30), t("f", -50)], ahora: ahora).map(\.id) == ["a", "e"],
       "la bocina cuenta los de casa, hasta 3 h, y mientras suena su alarma")
let cola = R.colaBocina([t("a", 1500)], ahora: ahora)
revisa(cola.count == 4 && cola.last?.alarma == true && cola.last?.url == R.alarmaUrl, "25 min = 3 trozos de silencio y la alarma")
revisa(cola.filter { !$0.alarma }.reduce(0.0) { $0 + (R.trozo - $1.inicio) } == 1500, "el silencio dura justo lo que falta")
let dos = R.colaBocina([t("a", 60), t("b", 60.4), t("c", 300)], ahora: ahora)
revisa(dos.filter(\.alarma).count == 2, "dos que terminan en el mismo segundo suenan una vez")
revisa(R.colaBocina([t("a", 4 * 3600)], ahora: ahora).isEmpty, "más de 3 h no se le da a la bocina")
let q = R.cargarCola(cola, pedido: 7)
revisa(q["type"] as? String == "QUEUE_LOAD" && (q["items"] as? [Any])?.count == 4 && q["requestId"] as? Int == 7, "el pedido QUEUE_LOAD")
revisa(R.huellaCola([t("b", 60), t("a", 30)]) == R.huellaCola([t("a", 30), t("b", 60)]) && R.huellaCola([]) == "", "la huella de la cola no depende del orden")

// El receptor
let app = BocinasGoogleReglas.appReceptor
func estado(_ apps: [[String: Any]]) -> [String: Any] { ["type": "RECEIVER_STATUS", "status": ["applications": apps] as [String: Any]] }
revisa(R.receptor(estado([["appId": "E8C28D3C", "isIdleScreen": true]]), app: app) == .libre, "la pantalla de reposo es libre")
revisa(R.receptor(estado([["appId": "CC32E753", "displayName": "Spotify"]]), app: app) == .ocupado("Spotify"), "Spotify sonando: no se le quita")
revisa(R.receptor(estado([["appId": app, "transportId": "t1", "sessionId": "s1"]]), app: app) == .nuestro("t1", "s1"), "el receptor de audio ya abierto se usa")
revisa(R.receptor(estado([]), app: app) == .libre, "sin apps, libre")
revisa(R.receptor(["type": "MEDIA_STATUS"], app: app) == nil, "otro mensaje no es el estado")
let sala = BocinasGoogleReglas.bocina(servicio: "s", txt: ["id": "s1", "fn": "Sala", "md": "Google Home Mini"])!
let grupo = BocinasGoogleReglas.bocina(servicio: "g", txt: ["id": "g1", "fn": "Toda la casa", "md": "Google Cast Group"])!
revisa(R.elegirBocina([sala, grupo], preferida: "s1")?.id == "s1", "la bocina que elegiste para la llamada")
revisa(R.elegirBocina([sala, grupo], preferida: nil)?.id == "g1" && R.elegirBocina([], preferida: nil) == nil, "si no, el primer grupo")

// Para las páginas
let ep = R.estadoPagina([t("a", 60, nombre: "pasta")], sonando: ["a"])
revisa((ep["lista"] as? [[String: Any]])?.first?["fin"] as? Double == (ahora.timeIntervalSince1970 + 60) * 1000 && (ep["sonando"] as? [String]) == ["a"], "a la página, con fin en ms")
revisa(R.reclamar(pagina: true, aparato: "iPad") == "nuevos" && R.reclamar(pagina: false, aparato: "iPhone") == "viejos" && R.reclamar(pagina: false, aparato: "iPad") == nil,
       "reclama los nuevos quien los pidió; el iPhone, los viejos de la computadora")

// Quitado sin internet (23-dic-2026): al volver la señal no regresa a la lista, y se le pide al Hub que lo quite
let sq = R.sinQuitados(tres, quitados: ["2", "ya-no-existe"])
revisa(sq.quedan.map(\.id) == ["1", "3"] && sq.avisar == ["2"], "lo quitado sin internet no vuelve, y el Hub se entera")
revisa(R.sinQuitados(tres, quitados: []).quedan == tres, "sin nada quitado, la lista del Hub tal cual")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Temporizadores: todo bien")
