// Pruebas de lo de hoy en el teléfono (Alma/LoDeHoyReglas.swift; Hub Decisión 173 y docs/specs/hojita-sin-internet.md).
//   swiftc Alma/LoDeHoyReglas.swift Pruebas/LoDeHoy/main.swift -o /tmp/lo-de-hoy && /tmp/lo-de-hoy
// Las corre el robot en cada PR (testflight.yml, «Probar lo de hoy en el teléfono»). Todos los datos son inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = LoDeHoyReglas

let iso = ISO8601DateFormatter()
func t(_ s: String) -> Date { iso.date(from: s)! }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Guatemala")!
let ahora = t("2026-12-23T16:00:00Z")   // 10:00 en Guatemala
let yo = "juan@ejemplo.com"

func respuesta(_ partes: [String: Any], hash: String = "h1", hecho: String = "2026-12-23T15:50:00Z") -> [String: Any] {
    ["ok": true, "v": 1, "hash": hash, "hecho_a": hecho, "hoy": "2026-12-23", "zona_reservas": "America/Guatemala", "zona": "Europe/Madrid", "borrar_h": 72, "partes": partes]
}
func parte(_ items: [[String: Any]], vale: Double = 24, total: Int? = nil, hecho: String = "2026-12-23T15:50:00Z") -> [String: Any] {
    ["hecho_a": hecho, "vale_h": vale, "total": total ?? items.count, "items": items]
}
func copiaDe(_ r: R.Resultado) -> R.Copia? { if case .guardar(let c, _) = r { return c }; return nil }
func soloDe(_ r: R.Resultado) -> [String] { if case .guardar(_, let s) = r { return s }; return [] }

let base = respuesta([
    "agenda": parte([
        ["titulo": "Reunión con el contador", "inicio": "2026-12-23T15:30:00.000Z", "fin": "2026-12-23T16:30:00.000Z", "todo_dia": false, "lugar": "Oficina"],
        ["titulo": "Cumpleaños de Ana", "inicio": "2026-12-22T23:00:00.000Z", "fin": "2026-12-23T23:00:00.000Z", "todo_dia": true],   // medianoche en Madrid
        ["titulo": "Revisar el código del PR 2110", "inicio": "2026-12-24T20:00:00.000Z", "fin": "2026-12-24T21:00:00.000Z", "todo_dia": false],
    ]),
    "reservas": parte([
        ["casa": "Z10 - Torre Ejemplo - 101", "huesped": "Ana", "llegada": "2026-12-23", "salida": "2026-12-26", "personas": 2, "canal": "airbnb"],
        ["casa": "Z10 - Torre Ejemplo - 102", "huesped": "Beto", "llegada": "2026-12-20", "salida": "2026-12-23", "personas": 1, "canal": "booking"],
        ["casa": "Z14 - Casa Ejemplo", "huesped": "Carla", "llegada": "2026-12-21", "salida": "2026-12-28", "personas": 4, "canal": "airbnb"],
        ["casa": "Z1 - Centro Ejemplo", "huesped": "Dani", "llegada": "2026-12-24", "salida": "2026-12-27", "personas": 3, "canal": "directo"],
    ]),
    "salidas": parte([["casa": "Z10 - Torre Ejemplo - 103", "huesped": "Eva", "llegada": "2026-12-18", "salida": "2026-12-22", "personas": 2]]),
    "conversaciones": parte([["nombre": "Ana", "tipo": "huesped", "casa": "Z10 - Torre Ejemplo - 101", "canal": "airbnb", "tema": "Llegada o salida",
                              "necesita": true, "estado": "esperando", "fecha": "2026-12-23T14:00:00.000Z", "resumen": "Quiere llegar temprano"]], vale: 12),
    "decisiones": parte([["proyecto": "Ejemplo", "pregunta": "¿Cuál color?", "opciones": ["Verde", "Azul"], "recomendada": "Azul", "fecha": "2026-12-23T10:00:00.000Z"]], vale: 12),
    "notas": parte([], vale: 72),
    "otra_parte": parte([["x": "no se guarda"]]),
])

// MARK: - Recibir

let r1 = R.recibir(base, bytes: 4000, vieja: nil, quien: yo, ahora: ahora)
let c1 = copiaDe(r1)
revisa(c1 != nil, "una respuesta completa se guarda")
revisa(c1?.partes["otra_parte"] == nil && c1?.partes["agenda"] != nil, "solo se guardan las partes que la app conoce")
revisa(c1?.hash == "h1" && c1?.quien == yo && c1?.borrarH == 72 && c1?.zonaReservas == "America/Guatemala", "guarda la huella, de quién es y cuánto dura")
revisa(c1?.partes["decisiones"]?.items.first?["opciones"] == .lista(["Verde", "Azul"]), "una lista de textos se guarda")
let conObjeto = respuesta(["casas": parte([["casa": "Z10 - Torre Ejemplo - 101", "raro": ["a": 1]]])])
revisa(copiaDe(R.recibir(conObjeto, bytes: 100, vieja: nil, quien: yo, ahora: ahora))?.partes["casas"]?.items.first?["raro"] == nil, "un objeto dentro de un renglón no se guarda")
revisa(R.recibir(base, bytes: R.maxBytes + 1, vieja: nil, quien: yo, ahora: ahora) == .conservar(esperaMin: nil), "una respuesta demasiado grande no se guarda")
var v2 = base; v2["v"] = 2
revisa(R.recibir(v2, bytes: 100, vieja: c1, quien: yo, ahora: ahora) == .conservar(esperaMin: nil), "una versión que la app no conoce: conserva lo que tenía")

// Sin cambios
let mas = ahora.addingTimeInterval(3600)
let sc = R.recibir(["ok": true, "sin_cambios": true, "hash": "h1", "hecho_a": "2026-12-23T16:55:00Z"], bytes: 80, vieja: c1, quien: yo, ahora: mas)
revisa(copiaDe(sc)?.partes["agenda"]?.hechoA == t("2026-12-23T16:55:00Z") && copiaDe(sc)?.refrescada == mas, "sin cambios: conserva todo y pone la hora nueva a todas las partes")
revisa(copiaDe(sc)?.partes["reservas"]?.items.count == 4, "sin cambios: no pierde nada")
revisa(R.recibir(["ok": true, "sin_cambios": true, "hash": "h1"], bytes: 80, vieja: nil, quien: yo, ahora: ahora) == .conservar(esperaMin: nil), "sin cambios y sin copia: nada que guardar")

// Una parte con error: se queda la de antes con su hora vieja, y se pide sola después
let conError = respuesta(["agenda": parte([]), "notas": ["error": "no se pudo leer"]], hash: "")
let r3 = R.recibir(conError, bytes: 300, vieja: c1, quien: yo, ahora: mas)
revisa(soloDe(r3) == ["notas"], "la parte que falló se pide después, sola")
revisa(copiaDe(r3)?.partes["notas"] == c1?.partes["notas"] && copiaDe(r3)?.partes["agenda"]?.items.isEmpty == true, "conserva la parte vieja y reemplaza las demás")
revisa(copiaDe(r3)?.partes["reservas"] == c1?.partes["reservas"], "lo que no vino se queda")
revisa(copiaDe(r3)?.hash == "", "con una parte fallida no se manda huella la próxima vez")
revisa(copiaDe(R.recibir(respuesta(["notas": ["error": "x"]], hash: "h9"), bytes: 100, vieja: c1, quien: yo, ahora: mas))?.hash == "", "aunque el Hub mande huella, con una parte fallida queda vacía")

// Otro usuario: nada de lo suyo se mezcla
let r4 = R.recibir(conError, bytes: 300, vieja: c1, quien: "otra@ejemplo.com", ahora: mas)
revisa(copiaDe(r4)?.partes["reservas"] == nil && copiaDe(r4)?.partes["notas"] == nil && copiaDe(r4)?.quien == "otra@ejemplo.com", "con otro usuario no queda nada del anterior")

// Errores
revisa(R.recibir(nil, bytes: 0, vieja: c1, quien: yo, ahora: ahora) == .conservar(esperaMin: nil), "sin red: conserva")
revisa(R.recibir(["ok": false, "error": "session"], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .borrar, "session: borra")
revisa(R.recibir(["ok": false, "error": "rol"], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .borrar, "rol: borra")
revisa(R.recibir(["ok": false, "apagado": true, "error": "Está apagado."], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .apagado, "apagado: borra y no pide más")
revisa(R.recibir(["ok": false, "error": "tope", "espera_min": 25], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .conservar(esperaMin: 25), "tope: conserva y espera lo que dice")
revisa(R.recibir(["ok": false, "error": "reintenta"], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .conservar(esperaMin: 0.5), "reintenta: conserva y prueba en 30 s")
revisa(R.recibir(["ok": false, "error": "otro"], bytes: 30, vieja: c1, quien: yo, ahora: ahora) == .conservar(esperaMin: nil), "otro error: conserva")

// El resumen de una conversación
let sinResumenMisma = respuesta(["conversaciones": parte([["nombre": "Ana", "tipo": "huesped", "casa": "Z10 - Torre Ejemplo - 101", "canal": "airbnb", "tema": "Llegada o salida", "estado": "esperando", "fecha": "2026-12-23T14:00:00.000Z"]])])
revisa(copiaDe(R.recibir(sinResumenMisma, bytes: 200, vieja: c1, quien: yo, ahora: mas))?.partes["conversaciones"]?.items.first?["resumen"] == .texto("Quiere llegar temprano"),
       "sin resumen y con la misma fecha: conserva el de antes")
let sinResumenOtra = respuesta(["conversaciones": parte([["nombre": "Ana", "tipo": "huesped", "casa": "Z10 - Torre Ejemplo - 101", "canal": "airbnb", "tema": "Llegada o salida", "estado": "esperando", "fecha": "2026-12-23T15:00:00.000Z"]])])
revisa(copiaDe(R.recibir(sinResumenOtra, bytes: 200, vieja: c1, quien: yo, ahora: mas))?.partes["conversaciones"]?.items.first?["resumen"] == nil,
       "sin resumen y con otra fecha: lo borra, nunca lo inventa")

// MARK: - Cuándo se borra y cuándo se pide

let c = c1!
revisa(!R.vencida(c, ahora: ahora.addingTimeInterval(71 * 3600)), "a las 71 h sigue")
revisa(R.vencida(c, ahora: ahora.addingTimeInterval(73 * 3600)), "a las 73 h sin refrescarse se borra")
revisa(R.vencida(c, ahora: ahora.addingTimeInterval(-3600)), "si el reloj quedó antes de la última vez, se borra")
revisa(R.contestar(.agenda(manana: false), copia: c, ahora: ahora.addingTimeInterval(73 * 3600), cal: cal) == R.sinCopia, "vencida no se lee")

revisa(R.tocaPedir(ultimo: nil, ahora: ahora, aMano: false, esperarHasta: nil, apagado: false), "la primera vez pide")
revisa(!R.tocaPedir(ultimo: ahora.addingTimeInterval(-600), ahora: ahora, aMano: false, esperarHasta: nil, apagado: false), "a los 10 min no vuelve a pedir")
revisa(R.tocaPedir(ultimo: ahora.addingTimeInterval(-1900), ahora: ahora, aMano: false, esperarHasta: nil, apagado: false), "pasados 30 min pide")
revisa(R.tocaPedir(ultimo: ahora.addingTimeInterval(-60), ahora: ahora, aMano: true, esperarHasta: nil, apagado: false), "a mano pide ya")
revisa(!R.tocaPedir(ultimo: nil, ahora: ahora, aMano: true, esperarHasta: ahora.addingTimeInterval(60), apagado: false), "con un tope que no vence, ni a mano")
revisa(!R.tocaPedir(ultimo: nil, ahora: ahora, aMano: true, esperarHasta: nil, apagado: true), "apagado, no pide hasta abrir la app otra vez")

let p1 = R.pedido(token: "tk", sesion: "ses", copia: c, solo: [])
revisa(p1["action"] as? String == "hojita" && p1["hash"] as? String == "h1" && p1["session"] as? String == "ses" && p1["solo"] == nil, "el pedido lleva la huella")
let p2 = R.pedido(token: "tk", sesion: "ses", copia: c, solo: ["notas", "inventada"])
revisa(p2["hash"] == nil && (p2["solo"] as? [String]) == ["notas"], "con solo: sin huella y solo partes conocidas")
revisa(R.pedido(token: "tk", sesion: "ses", copia: copiaDe(r3), solo: [])["hash"] == nil, "huella vacía: no se manda")

// MARK: - Lo que dice

let agenda = R.contestar(.agenda(manana: false), copia: c, ahora: ahora, cal: cal)
revisa(agenda.hasPrefix("Hoy tienes 2 cosas: todo el día, Cumpleaños de Ana; a las 9 y media, Reunión con el contador."), "agenda de hoy: «\(agenda)»")
revisa(!agenda.contains("Revisar"), "lo de mañana no sale hoy")
let agendaM = R.contestar(.agenda(manana: true), copia: c, ahora: ahora, cal: cal)
revisa(agendaM == "Mañana tienes una cosa: a las 2, Revisar el código del PR 2110.", "agenda de mañana: «\(agendaM)»")
let vieja = R.contestar(.agenda(manana: false), copia: c, ahora: t("2026-12-24T17:00:00Z"), cal: cal)
revisa(vieja.hasPrefix("Esto es de ayer a las 9 y 50. "), "pasado su vale_h, dice de cuándo es: «\(vieja)»")

let lleg = R.contestar(.llegadas(manana: false), copia: c, ahora: ahora, cal: cal)
revisa(lleg == "Hoy llega uno: Ana en Z10, Torre Ejemplo, 101, 2 personas.", "llegadas de hoy: «\(lleg)»")
let sal = R.contestar(.salidas(manana: false), copia: c, ahora: ahora, cal: cal)
revisa(sal == "Hoy sale uno: Beto en Z10, Torre Ejemplo, 102.", "salidas de hoy: «\(sal)»")
let llegM = R.contestar(.llegadas(manana: true), copia: c, ahora: ahora, cal: cal)
revisa(llegM.contains("Dani") && llegM.hasPrefix("Mañana llega uno"), "llegadas de mañana: «\(llegM)»")
// A las 23:30 de Guatemala ya es 24 en UTC: «hoy» de las reservas sigue siendo el 23
let noche = t("2026-12-24T05:30:00Z")
revisa(R.contestar(.llegadas(manana: false), copia: c, ahora: noche, cal: cal).contains("Ana"), "«hoy» de las reservas es el de zona_reservas, no el UTC")
// Las salidas de ayer salen de `salidas`
let ayer = t("2026-12-22T16:00:00Z")
let c22 = copiaDe(R.recibir(base, bytes: 4000, vieja: nil, quien: yo, ahora: ayer))
revisa(R.contestar(.salidas(manana: false), copia: c22, ahora: ayer, cal: cal).contains("Eva"), "las salidas se buscan en reservas y salidas juntas")
let hosp = R.contestar(.hospedados, copia: c, ahora: ahora, cal: cal)
revisa(hosp.hasPrefix("Hay 2 estadías: ") && hosp.contains("Ana") && hosp.contains("Carla") && !hosp.contains("Beto") && !hosp.contains("Dani"), "hospedados hoy: «\(hosp)»")
let dec = R.contestar(.decisiones, copia: c, ahora: ahora, cal: cal)
revisa(dec == "Tienes una decisión esperando: ¿Cuál color? (recomiendo Azul).", "decisiones: «\(dec)»")

revisa(R.contestar(.agenda(manana: false), copia: nil, ahora: ahora, cal: cal) == R.sinCopia, "sin copia lo dice, no inventa")
let sinAgenda = copiaDe(R.recibir(respuesta(["reservas": parte([])]), bytes: 100, vieja: nil, quien: yo, ahora: ahora))
revisa(R.contestar(.agenda(manana: false), copia: sinAgenda, ahora: ahora, cal: cal) == R.sinCopia, "sin esa parte lo dice")
revisa(R.contestar(.llegadas(manana: false), copia: sinAgenda, ahora: ahora, cal: cal) == "No tengo llegadas para hoy.", "sin llegadas lo dice")

// Muchas, largas y con más de lo que cupo
let muchas = (1...8).map { i -> [String: Any] in
    ["casa": "Casa \(i)", "huesped": i == 1 ? String(repeating: "Nombre larguísimo ", count: 10) : "Huésped \(i)", "llegada": "2026-12-23", "salida": "2026-12-25"]
}
let cm = copiaDe(R.recibir(respuesta(["reservas": parte(muchas, total: 12)]), bytes: 900, vieja: nil, quien: yo, ahora: ahora))
let dm = R.contestar(.llegadas(manana: false), copia: cm, ahora: ahora, cal: cal)
revisa(dm.contains("y 3 más.") && dm.contains("Te digo 8 de 12"), "dice cuántas faltan y que hay más de lo que cupo: «\(dm)»")
revisa(dm.contains("…") && !dm.contains(String(repeating: "Nombre larguísimo ", count: 4)), "un nombre larguísimo se corta")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
