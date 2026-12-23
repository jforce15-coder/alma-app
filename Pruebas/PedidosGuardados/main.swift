// Pruebas de los pedidos guardados sin internet (Alma/PedidosGuardadosReglas.swift).
//   swiftc Alma/PedidosGuardadosReglas.swift Pruebas/PedidosGuardados/main.swift -o /tmp/pedidos-guardados && /tmp/pedidos-guardados
// Las corre el robot en cada PR (testflight.yml, «Probar los pedidos guardados sin internet»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PedidosGuardadosReglas
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Guatemala")!
let t0 = cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 14, minute: 5))!
func hace(_ s: TimeInterval) -> Date { t0.addingTimeInterval(-s) }
func ped(_ id: String, _ texto: String = "Anota jabón", _ cuando: Date = t0, de: String = "") -> P.Pedido { P.Pedido(id: id, texto: texto, cuando: cuando, de: de) }
func lista(_ g: P.Guardado) -> [P.Pedido] { if case .si(let l) = g { return l }; return [] }

// Guardar
var l: [P.Pedido] = []
for i in 0..<P.maximo { l = lista(P.agregar(l, ped("p\(i)", "pedido \(i)", hace(86400 * 3)))) }
revisa(l.count == 20, "caben 20 pedidos, aunque sean de hace 3 días: nada vence callado")
revisa(P.agregar(l, ped("otro")) == .lleno && l.count == 20, "el 21 no cabe, se dice, y no saca a ninguno")
revisa(P.agregar(l, ped("p3", "pedido 3")) == .si(l), "el mismo id no entra dos veces")
revisa(P.agregar([], ped("a", "  ")) == .vacio, "lo vacío no se guarda")
revisa(Set((0..<500).map { _ in P.idNuevo() }).count == 500, "cada pedido lleva un id distinto")

// Mudanza de lo que guardaba la app de antes
let viejos = [P.Viejo(texto: "Uno", cuando: hace(7200)), P.Viejo(texto: "Dos", cuando: hace(7200)), P.Viejo(texto: " ", cuando: t0)]
let m1 = P.migrar(viejos, a: [ped("ya")], de: "ana@ejemplo.com")
revisa(m1.map { $0.texto } == ["Anota jabón", "Uno", "Dos"] && m1[1].cuando == hace(7200), "lo ya guardado pasa entero, aunque tenga más de 30 min")
revisa(P.migrar(viejos, a: m1, de: "ana@ejemplo.com") == m1, "si la mudanza se repite, no quedan dos")

// De quién es
let dos = [ped("a", de: "ana@ejemplo.com"), ped("b", de: "beto@ejemplo.com"), ped("c")]
revisa(P.mios(dos, yo: "ana@ejemplo.com").map { $0.id } == ["a", "c"], "otra cuenta en el mismo teléfono no ve lo de Ana")
revisa(P.proximo(P.aprobar(dos, ids: ["a", "b"], ahora: t0), yo: "beto@ejemplo.com", ahora: t0)?.id == "b", "ni lo manda")

// Nada sale sin el sí
revisa(P.proximo(dos, yo: "", ahora: t0) == nil, "sin el sí no sale ninguno, aunque haya señal")
let si = P.aprobar(dos, ids: ["b"], ahora: t0)
revisa(P.proximo(si, yo: "", ahora: t0)?.id == "b" && P.proximo(si, yo: "", ahora: t0.addingTimeInterval(1700))?.id == "b", "con el sí sale ese, también si la señal se cayó un rato")
revisa(P.proximo(si, yo: "", ahora: t0.addingTimeInterval(1801)) == nil, "un sí de hace más de 30 min ya no vale: se pregunta otra vez")
revisa(P.proximo(P.soltar(si, id: "b"), yo: "", ahora: t0) == nil && P.soltar(si, id: "b").count == 3, "si falló, pierde el sí pero sigue guardado")
revisa(P.quitar(dos, ids: ["b"]).map { $0.id } == ["a", "c"], "se quita ese y solo ese")

// Cuándo pregunta
func toca(hay: Int = 1, red: Bool = true, desde: TimeInterval = 25, ya: Bool = false, mandando: Bool = false) -> Bool {
    P.tocaPreguntar(hay: hay, hayRed: red, buenaDesde: hace(desde), preguntado: ya, mandando: mandando, ahora: t0)
}
revisa(toca(), "con la señal estable, pregunta")
revisa(!toca(desde: 10) && !toca(red: false) && !toca(hay: 0), "con 10 s de señal, sin señal o sin nada guardado, no")
revisa(!toca(ya: true) && !toca(mandando: true), "una sola vez, y no mientras manda")
revisa(!P.tocaPreguntar(hay: 1, hayRed: true, buenaDesde: nil, preguntado: false, mandando: false, ahora: t0), "sin saber desde cuándo hay señal, espera")

// Lo que dice
revisa(P.pregunta([ped("a"), ped("b")], ahora: t0, cal) == "Guardé 2. ¿Los mando?", "la pregunta: «Guardé 2. ¿Los mando?»")
revisa(P.pregunta([ped("a")], ahora: t0, cal) == "Guardé un pedido: «Anota jabón». ¿Lo mando?", "con uno solo, dice cuál")
revisa(P.pregunta([ped("a", "Anota jabón", hace(86400))], ahora: t0, cal) == "Guardé un pedido de ayer a las 14:05: «Anota jabón». ¿Lo mando?", "si pasó de 30 min, dice de cuándo es")
revisa(P.pregunta([ped("a"), ped("b", "x", hace(3600))], ahora: t0, cal) == "Guardé 2. El más viejo es de hoy a las 13:05. ¿Los mando?", "con varios, el más viejo")
revisa(!P.esViejo(ped("a", "x", hace(1799)), ahora: t0) && P.esViejo(ped("a", "x", hace(1801)), ahora: t0), "viejo es más de 30 min")
revisa(P.cuando(hace(86400 * 3), ahora: t0, cal) == "el 20 de diciembre a las 14:05" && P.cuando(hace(3600), ahora: t0, cal) == "hoy a las 13:05", "hoy, ayer o la fecha")
revisa(P.lineas([ped("a"), ped("b", "Dos", hace(7200))], ahora: t0, cal) == "• Anota jabón\n• Dos (hoy a las 12:05)", "la tarjeta dice cada uno y de cuándo es")
revisa(P.queGuarde([], ahora: t0, cal) == "No tengo nada guardado." && P.queGuarde([ped("a")], ahora: t0, cal) == "Tengo un pedido guardado: «Anota jabón».", "«¿qué guardaste?»")
revisa(!P.guardado.contains("lo mando en cuanto"), "ya no promete mandarlo solo")

// Lo que va al Hub
revisa(P.texto(ped("a"), ahora: t0, cal) == "Anota jabón", "uno reciente va tal cual")
revisa(P.texto(ped("a", "Anota jabón", hace(7200)), ahora: t0, cal).hasPrefix("Anota jabón\n(Nota de la app: lo pidió sin internet hoy a las 12:05"), "uno viejo dice de cuándo es, en la nota de la app")
var ya = ped("a", "Anota jabón", hace(7 * 3600)); ya.intentado = hace(7 * 3600)
revisa(P.texto(ya, ahora: t0, cal).contains("puede que ya se haya hecho"), "uno que ya había salido hace más de 6 h pide revisar antes de repetir")
ya.intentado = hace(3600); revisa(!P.texto(ya, ahora: t0, cal).contains("puede que ya"), "antes de 6 h no hace falta: el Hub recuerda el id")

// Cuándo se borra: solo con la confirmación de ESE pedido
revisa(P.veredicto(["ok": true, "pedido_id": "a", "hablar": " Anotado. "], id: "a") == .hecho("Anotado."), "el Hub confirmó este: se quita")
revisa(P.veredicto(["ok": true, "hablar": "Anotado."], id: "a") == .hecho("Anotado."), "un Hub sin la mejora: su ok es de este mismo pedido")
revisa(P.veredicto(["ok": true, "pedido_id": "b"], id: "a") == .falla("otro pedido"), "la confirmación de otro pedido no lo borra")
revisa(P.veredicto(["ok": false, "error": "session"], id: "a") == .falla("session"), "«session» no lo borra")
revisa(P.veredicto(["ok": false, "error": "en_curso"], id: "a") == .enCurso && P.veredicto(nil, id: "a") == .nada && P.veredicto([:], id: "a") == .falla(""), "en curso, sin respuesta o una respuesta rara: tampoco")
revisa(P.resumen(respuestas: ["Anotado."], fallaron: 0, sesion: false) == "Mandé tu pedido. Anotado." && P.resumen(respuestas: [], fallaron: 0, sesion: false).isEmpty, "al terminar cuenta lo que pasó")
revisa(P.resumen(respuestas: ["a", "b"], fallaron: 1, sesion: true) == "Mandé 2. Lo que pasó con cada uno está en el chat. Uno no salió y sigue guardado. Abre Alma con tu cuenta para mandarlos.", "y lo que no salió")

// Se guarda y se lee igual
let copia = try? JSONDecoder().decode([P.Pedido].self, from: JSONEncoder().encode([ya]))
revisa(copia == [ya], "guardar y leer da lo mismo")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
