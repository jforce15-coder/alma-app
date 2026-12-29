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

// La misma frase oída dos veces es un solo pedido; una hora después, son dos
revisa(lista(P.agregar([ped("a")], ped("b"))).count == 1 && lista(P.agregar([ped("a", "Anota jabón", hace(3600))], ped("b"))).count == 2, "la misma frase oída dos veces no ocupa dos lugares")

// De quién es
let dos = [ped("a", de: "ana@ejemplo.com"), ped("b", de: "beto@ejemplo.com"), ped("c")]
revisa(P.mios(dos, yo: "ana@ejemplo.com").map { $0.id } == ["a"] && P.mios(dos, yo: "").map { $0.id } == ["c"], "cada cuenta ve solo lo suyo; sin sesión, solo lo que no tiene dueño")
revisa(P.proximo(P.aprobar(dos, ids: ["a", "b", "c"], ahora: t0), yo: "beto@ejemplo.com", ahora: t0)?.id == "b" && P.proximo(P.aprobar(dos, ids: ["a", "b"], ahora: t0), yo: "", ahora: t0) == nil, "ni se manda lo de otra cuenta, tampoco sin sesión")
revisa(P.sinDueno(dos, yo: "ana@ejemplo.com").map { $0.id } == ["c"] && P.sinDueno(dos, yo: "").isEmpty, "al entrar una cuenta, lo que no tiene dueño se pregunta aparte")
revisa(P.mios(P.adoptar(dos, ids: ["b", "c"], yo: "ana@ejemplo.com"), yo: "ana@ejemplo.com").map { $0.id } == ["a", "c"], "con su sí pasa a ser suyo, y nunca lo que ya era de otra cuenta")
revisa(P.deQuien([ped("c", "Secreto")], ahora: t0, cal) == "Hay un pedido guardado antes de entrar con tu cuenta, de hoy a las 14:05." && !P.deQuien([ped("c", "Secreto"), ped("d", "Secreto")], ahora: t0, cal).contains("Secreto"), "«¿Es tuyo?» no dice qué se pidió")

// Nada sale sin el sí
let sueltos = [ped("a"), ped("b"), ped("c")]
revisa(P.proximo(sueltos, yo: "", ahora: t0) == nil, "sin el sí no sale ninguno, aunque haya señal")
let si = P.aprobar(sueltos, ids: ["b"], ahora: t0)
revisa(P.proximo(si, yo: "", ahora: t0)?.id == "b" && P.proximo(si, yo: "", ahora: t0.addingTimeInterval(110))?.id == "b", "con el sí sale ese, también si la señal parpadeó")
revisa(P.proximo(si, yo: "", ahora: t0.addingTimeInterval(121)) == nil && P.vencidos(si, ahora: t0.addingTimeInterval(121)) == ["b"] && P.vencidos(si, ahora: t0).isEmpty, "un sí de hace más de 2 min ya no vale: se pregunta otra vez")
let sigue = P.renovar(P.aprobar(sueltos, ids: ["a", "b"], ahora: t0), ids: ["a", "b", "c"], ahora: t0.addingTimeInterval(100))
revisa(P.proximo(sigue, yo: "", ahora: t0.addingTimeInterval(200))?.id == "a" && sigue[2].aprobado == nil, "mientras la tanda sale sin cortes el sí sigue valiendo, y no se le pega a otro")
revisa(P.proximo(P.soltar(si, id: "b"), yo: "", ahora: t0) == nil && P.soltar(si, id: "b").count == 3, "si falló, pierde el sí pero sigue guardado")
revisa(P.quitar(sueltos, ids: ["b"]).map { $0.id } == ["a", "c"], "se quita ese y solo ese")

// Cuándo pregunta
func toca(hay: Int = 1, red: Bool = true, desde: TimeInterval = 25, ya: Bool = false, mandando: Bool = false) -> Bool {
    P.tocaPreguntar(hay: hay, hayRed: red, buenaDesde: hace(desde), preguntado: ya, mandando: mandando, ahora: t0)
}
revisa(toca(), "con la señal estable, pregunta")
revisa(!toca(desde: 10) && !toca(red: false) && !toca(hay: 0), "con 10 s de señal, sin señal o sin nada guardado, no")
revisa(!toca(ya: true) && !toca(mandando: true), "una sola vez, y no mientras manda")
revisa(!P.tocaPreguntar(hay: 1, hayRed: true, buenaDesde: nil, preguntado: false, mandando: false, ahora: t0), "sin saber desde cuándo hay señal, espera")

revisa(!P.tocaPreguntar(hay: 1, hayRed: true, buenaDesde: hace(60), preguntado: false, mandando: false, noAntes: t0.addingTimeInterval(5), ahora: t0), "tras un fallo se espera un rato para volver a preguntar")

// La respuesta: nada que suene a sí o a no sigue al Hub mientras se espera
func resp(_ dijo: String, oida: TimeInterval? = 5, dicha: TimeInterval = 10, borrar: Bool = false, repetida: Bool = false) -> P.Que {
    P.responde(P.Pregunta(ids: ["a"], borrar: borrar, repetida: repetida, dicha: hace(dicha), oida: oida.map { hace($0) }), dijo: dijo, ahora: t0)
}
revisa(resp("mandar") == .mandar && resp("dejar") == .dejar && resp("borrar") == .borrar && resp("otra") == .nada, "sí, no, bórralos, u otra cosa")
revisa(resp("dudosa") == .repetir && resp("dudosa", repetida: true) == .rendirse, "si no se entiende, repite una vez y después siguen guardados")
revisa(resp("mandar", oida: nil) == .releer && resp("borrar", oida: nil) == .releer, "un sí antes de terminar de leerlos no vale: los lee otra vez")
revisa(resp("mandar", oida: 21, dicha: 30) == .releer && resp("dudosa", oida: 100, dicha: 110) == .releer && resp("mandar", oida: 121, dicha: 130) == .nada, "pasados 20 s tampoco vale, y hasta los 2 min no va al Hub")
revisa(resp("mandar", borrar: true) == .paraBorrar, "a «di: bórralos», un sí no borra ni manda")
let q = P.Pregunta(ids: ["a"], dicha: hace(30))
revisa(P.esperando(q, ahora: t0) && !P.esperando(nil, ahora: t0) && !P.esperando(P.Pregunta(ids: ["a"], dicha: hace(30), oida: hace(21)), ahora: t0), "mientras la dice y 20 s más, espera")

// Lo que dice: lee cada pedido antes del sí, de a 3
let cinco = (1...5).map { ped("p\($0)", "Pedido \($0)", hace(TimeInterval(100 - $0))) }
let t1 = P.proximaTanda(cinco.reversed()), t2 = P.proximaTanda(cinco, leidos: Set(t1.map { $0.id }))
revisa(t1.map { $0.id } == ["p1", "p2", "p3"] && t2.map { $0.id } == ["p4", "p5"], "de a 3, los más viejos primero, sin repetir")
revisa(P.pregunta(t1, quedan: 5, ahora: t0, cal) == "Guardé 5. Los primeros 3: «Pedido 1»; «Pedido 2»; «Pedido 3». ¿Los mando?", "con más de 3 lee los primeros 3")
revisa(P.pregunta(t2, quedan: 2, mas: true, ahora: t0, cal) == "Quedan 2. «Pedido 4»; «Pedido 5». ¿Los mando?" && P.pregunta([ped("a")], quedan: 1, mas: true, ahora: t0, cal) == "Queda uno. «Anota jabón». ¿Lo mando?", "y después los que quedan")
revisa(P.pregunta([ped("a")], quedan: 1, ahora: t0, cal) == "Guardé un pedido: «Anota jabón». ¿Lo mando?", "con uno solo, dice cuál")
revisa(P.pregunta([ped("a", "Anota jabón", hace(86400))], quedan: 1, ahora: t0, cal) == "Guardé un pedido de ayer a las 14:05: «Anota jabón». ¿Lo mando?", "si pasó de 30 min, dice de cuándo es")
revisa(P.pregunta([ped("b", "x", hace(3600)), ped("a")], quedan: 2, ahora: t0, cal) == "Guardé 2. «x», de hoy a las 13:05; «Anota jabón». ¿Los mando?", "con dos, los dos")
revisa(P.preguntaBorrar([ped("a")], ahora: t0, cal) == "Este es el pedido: «Anota jabón». Para borrarlos di: bórralos.", "antes de borrar también los lee")
revisa(!P.esViejo(ped("a", "x", hace(1799)), ahora: t0) && P.esViejo(ped("a", "x", hace(1801)), ahora: t0), "viejo es más de 30 min")
revisa(P.cuando(hace(86400 * 3), ahora: t0, cal) == "el 20 de diciembre a las 14:05" && P.cuando(hace(3600), ahora: t0, cal) == "hoy a las 13:05", "hoy, ayer o la fecha")
revisa(P.lineas([ped("a"), ped("b", "Dos", hace(7200))], ahora: t0, cal) == "• Anota jabón\n• Dos (hoy a las 12:05)", "la tarjeta dice cada uno y de cuándo es")
revisa(P.lineas((0..<20).map { ped("p\($0)", String(repeating: "x", count: 200)) }, ahora: t0, cal).components(separatedBy: "\n").filter { $0.count == 202 }.count == 20, "la tarjeta los muestra todos y completos")
revisa(P.queGuarde([], ahora: t0, cal) == "No tengo nada guardado." && P.queGuarde([ped("a")], ahora: t0, cal) == "Tengo un pedido guardado: «Anota jabón».", "«¿qué guardaste?»")
revisa(!P.guardado.contains("lo mando en cuanto"), "ya no promete mandarlo solo")

// Lo que va al Hub
let gt = cal.timeZone
revisa(P.texto(ped("a", "Anota jabón", hace(59)), ahora: t0, gt) == "Anota jabón", "uno de ahora va tal cual")
let en10 = P.texto(ped("a", "Recuérdame en 10 minutos", hace(1500)), ahora: t0, gt)
revisa(en10.hasPrefix("Recuérdame en 10 minutos\n(Nota de la app: lo pidió sin internet el 2026-12-23T13:40:00-06:00, hace 25 min.") && en10.contains("si ya pasó, dilo") && en10.filter { $0 == "(" }.count == 1, "pasado 1 minuto dice la hora exacta: «en 10 minutos» se cuenta desde ahí")
var ya = ped("a", "Anota jabón", hace(1500)); ya.intentado = hace(1500)
let c0 = P.campos(ped("a"), ahora: t0, gt), c1 = P.campos(ya, ahora: t0, gt)
revisa(c0["guardado"] as? Bool == true && c0["intentado"] == nil && c0["pedido_en"] as? String == "2026-12-23T14:05:00-06:00", "dice que viene de lo guardado y cuándo se pidió")
revisa(c1["intentado"] as? Int == Int(hace(1500).timeIntervalSince1970) * 1000, "y si ya había salido, desde cuándo")

// Cuándo se borra: solo con la confirmación de ESE pedido
revisa(P.veredicto(["ok": true, "pedido_id": "a", "hablar": " Anotado. "], id: "a") == .hecho("Anotado.", .hecho), "el Hub confirmó este: se quita")
revisa(P.veredicto(["ok": true, "hablar": "Anotado."], id: "a") == .hecho("Anotado.", .hecho), "un Hub sin la mejora: su ok es de este mismo pedido")
revisa(P.veredicto(["ok": true, "pedido_id": "b"], id: "a") == .falla("otro pedido"), "la confirmación de otro pedido no lo borra")
revisa(P.veredicto(["ok": false, "error": "session"], id: "a") == .falla("session"), "«session» no lo borra")
revisa(P.veredicto(["ok": false, "error": "en_curso"], id: "a") == .enCurso && P.veredicto(nil, id: "a") == .nada && P.veredicto([:], id: "a") == .falla(""), "en curso, sin respuesta o una respuesta rara: tampoco")
func clase(_ j: [String: Any]) -> P.Veredicto { var x = j; x["ok"] = true; x["hablar"] = x["hablar"] ?? "x"; return P.veredicto(x, id: "a") }
let casos: [([String: Any], P.Veredicto)] = [
    (["incierto": true], .hecho("x", .duda)), (["borrador": true], .hecho("x", .espera)), (["conversar": true], .hecho("x", .espera)),
    (["hablar": "¿Lo envío?"], .hecho("¿Lo envío?", .espera)), (["seguira": true], .hecho("x", .sigue)),
]
revisa(casos.allSatisfy { clase($0.0) == $0.1 }, "hecho, en duda, esperando respuesta o en camino")

// Después del sí
func tras(_ dijo: String, claro: Bool = false, dudoso: Bool = false, saliendo: Bool = true, lleva: TimeInterval = 5) -> P.TrasElSi {
    P.trasElSi(dijo: dijo, claro: claro, dudoso: dudoso, saliendo: saliendo, lleva: lleva)
}
revisa(tras("mandar") == .deAcuerdo, "solo un sí repetido es «De acuerdo»")
revisa(tras("dejar", claro: true) == .parar && tras("dudosa", claro: true, lleva: 60) == .parar && tras("otra", claro: true) == .parar, "un no, un espera o un para los para, mientras sigan saliendo")
revisa(tras("dudosa", dudoso: true) == .parar && tras("dudosa", dudoso: true, lleva: 13) == .nada, "un no dudoso, solo recién dicho el sí")
revisa(tras("dudosa") == .van && tras("otra") == .nada && tras("mandar", lleva: 13) == .nada, "un gracias no los para, y otra cosa se atiende normal")
revisa(tras("dejar", claro: true, saliendo: false) == .nada, "si ya no sale ninguno, el no es para otra cosa")
revisa(P.frenaElGrupo(frena: true, preguntando: true, saliendo: true), "«espera» mientras pregunta por el grupo siguiente para también el primero")
revisa(!P.frenaElGrupo(frena: false, preguntando: true, saliendo: true) && resp("dejar") == .dejar, "un «no» solo contesta por el grupo siguiente")
revisa(!P.frenaElGrupo(frena: true, preguntando: true, saliendo: false) && !P.frenaElGrupo(frena: true, preguntando: false, saliendo: true), "si ya no sale ninguno, o no hay pregunta, sigue como siempre")
let vanTres = P.aprobar(sueltos, ids: ["a", "b", "c"], ahora: t0), quieto = P.parar(vanTres, yo: "", enCamino: "a")
revisa(quieto.faltaban == 2 && quieto.lista.count == 3 && P.proximo(quieto.lista, yo: "", ahora: t0) == nil, "parar les quita el sí a todos y no borra ninguno")
revisa(P.parar(P.aprobar(dos, ids: ["a", "b"], ahora: t0), yo: "ana@ejemplo.com", enCamino: nil).lista[1].aprobado == t0, "y no toca los de otra cuenta")
revisa(P.pare(faltaban: 2, salieron: 1) == "Paré los que faltaban; uno ya había salido." && P.pare(faltaban: 1, salieron: 2) == "Paré el que faltaba; 2 ya habían salido.", "dice cuántos ya habían salido")
revisa(P.pare(faltaban: 0, salieron: 1).hasPrefix("Ya había salido") && P.pare(faltaban: 2, salieron: 0) == "Los paré. No salió ninguno y siguen guardados.", "y si no quedaba nada, o no salió ninguno, también")

// El Hub no contestó
func otra(_ lleva: TimeInterval?, ids: Bool = true, enEso: Bool = false, n: Int = 1) -> TimeInterval? {
    P.reintento(conoceIds: ids, sigueEnEso: enEso, aprobado: lleva.map { hace($0) }, intentos: n, ahora: t0)
}
revisa(otra(90) == 10, "tras 90 s sin respuesta reintenta a los 10 s, con el sí todavía vigente")
revisa(P.vigente(P.aprobar([ped("a")], ids: ["a"], ahora: hace(100))[0], ahora: t0), "a los 100 s el sí todavía vale: ese reintento sale")
revisa(otra(110) == nil && otra(nil) == nil, "si el sí no alcanza, o dijo que no, no se repite: se dice")
revisa(otra(5, ids: false) == nil && otra(5, n: 4) == nil, "ni con un Hub que no conoce los ids, ni más de 3 veces")
revisa(otra(0, enEso: true) == 30, "si el Hub sigue en eso, espera 30 s")

// Cuándo terminó de decir la pregunta
let sinOir = P.Pregunta(ids: ["a"], dicha: hace(30)), yaOida = P.oida(sinOir, ahora: hace(5))
revisa(yaOida?.oida == hace(5) && P.oida(yaOida, ahora: t0)?.oida == hace(5) && P.oida(nil, ahora: t0) == nil, "la espera corre desde que la terminó de decir, una sola vez")

// Lo que cuenta al terminar
func rs(_ t: String, _ c: P.Clase, _ h: String = "x") -> P.Respuesta { P.Respuesta(texto: t, hablar: h, clase: c) }
revisa(P.resumen([rs("Anota jabón", .hecho, "Anotado.")], fallaron: 0, sesion: false) == "Le pasé tu pedido a Alma. Anotado." && P.resumen([], fallaron: 0, sesion: false).isEmpty, "con uno, dice lo que contestó Alma")
revisa(P.resumen([rs("Uno", .hecho), rs("Dos", .hecho)], fallaron: 0, sesion: false) == "Le pasé tus 2 pedidos a Alma. Quedaron hechos.", "con varios, si todos quedaron, lo dice")
revisa(P.resumen([rs("Uno", .hecho), rs("Escríbele a Rosa", .espera), rs("Tres", .duda)], fallaron: 1, sesion: true) == "Le pasé tus 3 pedidos a Alma. Uno quedó hecho. Esperan tu respuesta en el chat: «Escríbele a Rosa». No sé si quedaron: «Tres». Uno no salió y sigue guardado. Abre Alma con tu cuenta para mandarlos.", "separa los hechos, los que esperan y los que están en duda, y los nombra")
revisa(P.resumen([], fallaron: 0, sinRespuesta: 1, sesion: false).contains("puede que ya se haya hecho"), "y si no llegó la respuesta, lo dice")

// Bordes al confirmar por voz tras una falla
let tres = P.aprobar(sueltos, ids: ["a", "b", "c"], ahora: t0)
let perdido = P.fallo(tres, id: "a", perdido: true, ahora: t0), negado = P.fallo(tres, id: "b", perdido: false, ahora: t0)
revisa(perdido[0].aprobado == nil && perdido[0].intentado == t0 && perdido[0].fallo == nil && perdido[1].aprobado == t0, "sin respuesta: pierde el sí, queda como intentado, y los demás siguen con el suyo")
revisa(negado[1].aprobado == nil && negado[1].fallo == t0 && negado[1].intentado == nil && negado.count == 3, "el Hub dijo que no: pierde el sí, queda como que no salió, y no se borra")
var antes = ped("a"); antes.intentado = hace(600)
revisa(P.fallo([antes], id: "a", perdido: true, ahora: t0)[0].intentado == hace(600), "un intentado guarda la primera vez que salió")
revisa(P.porPreguntar(perdido, ahora: t0).map { $0.id } == ["a"], "tras la falla de uno, no se pregunta otra vez por los que van saliendo con su sí")
revisa(P.porPreguntar(perdido, ahora: t0.addingTimeInterval(121)).map { $0.id } == ["a", "b", "c"], "si su sí ya venció, sí se preguntan")
revisa(P.porPreguntar(cinco, leidos: ["p1", "p2", "p3"], fuera: ["p4"], ahora: t0).map { $0.id } == ["p5"], "ni lo ya leído en esta vuelta ni lo que se acaba de contestar")
revisa(P.porPreguntar([], ahora: t0).isEmpty, "sin nada, nada")
var fa = ped("a"); fa.fallo = t0
var pe = ped("b", "Recuérdame llamar", hace(86400)); pe.intentado = t0
revisa(P.pregunta([fa], quedan: 1, ahora: t0, cal) == "No salió tu pedido: «Anota jabón». ¿Lo mando otra vez?", "si no salió, lo dice y pregunta si otra vez")
revisa(P.pregunta([pe], quedan: 1, ahora: t0, cal) == "No me llegó la respuesta de tu pedido de ayer a las 14:05: «Recuérdame llamar». Puede que ya se haya hecho; míralo en el chat. ¿Lo mando otra vez?", "si no llegó la respuesta, avisa que puede estar hecho antes del sí")
revisa(P.pregunta([fa, pe], quedan: 2, ahora: t0, cal) == "Guardé 2. «Anota jabón», que no salió; «Recuérdame llamar», de ayer a las 14:05, que puede que ya se haya hecho. ¿Los mando otra vez?", "con varios, cada uno dice cómo quedó")
revisa(P.pregunta([fa, ped("c", "Nuevo")], quedan: 2, ahora: t0, cal).hasSuffix("«Nuevo». ¿Los mando?"), "si se mezclan con uno nuevo, no dice «otra vez»")
revisa(P.pregunta([fa], quedan: 1, mas: true, ahora: t0, cal) == "Queda uno. «Anota jabón», que no salió. ¿Lo mando otra vez?", "en la tanda que sigue, también")
revisa(P.preguntaBorrar([pe], ahora: t0, cal).contains("que puede que ya se haya hecho"), "antes de borrar, también")
revisa(P.preguntarTrasFallo(sinSesion: false, primera: true) == 60, "tras una falla se vuelve a preguntar una vez, con calma")
revisa(P.preguntarTrasFallo(sinSesion: true, primera: true) == nil, "sin sesión no se pregunta por voz: un sí volvería a fallar; se espera a abrir Alma")
revisa(P.preguntarTrasFallo(sinSesion: false, primera: false) == nil, "si ya se volvió a preguntar por ese, no otra vez")
revisa(P.completar([fa], id: "a", texto: "Anota jabón y sal") == nil && P.completar([ped("a")], id: "a", texto: "Anota jabón y sal")?[0].texto == "Anota jabón y sal", "lo que ya falló no se completa con lo nuevo")
let copiaFallo = try? JSONDecoder().decode([P.Pedido].self, from: JSONEncoder().encode([fa]))
revisa(copiaFallo == [fa], "que no salió se guarda y se lee igual")
let deAntes = try? JSONDecoder().decode([P.Pedido].self, from: Data(#"[{"id":"a","texto":"x","cuando":0,"de":""}]"#.utf8))
revisa(deAntes?.first?.fallo == nil && deAntes?.count == 1, "lo guardado por la app de antes se sigue leyendo")

// Se guarda y se lee igual
let copia = try? JSONDecoder().decode([P.Pedido].self, from: JSONEncoder().encode([ya]))
revisa(copia == [ya], "guardar y leer da lo mismo")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
