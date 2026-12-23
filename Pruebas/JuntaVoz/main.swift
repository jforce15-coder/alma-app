import Foundation

// Lo dicho en varios pedazos es un solo pedido (Alma/JuntaVozReglas.swift). Con las pausas de los dos oídos que la usan.
//   swiftc Alma/JuntaVozReglas.swift Alma/ClaudioLocalReglas.swift Alma/AgenteVoz.swift Alma/OidoCalle.swift Alma/PedidosGuardadosReglas.swift Alma/AccionesLocalesReglas.swift Pruebas/JuntaVoz/main.swift -o /tmp/junta && /tmp/junta
var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias J = JuntaVozReglas
guard let json = FileManager.default.contents(atPath: "Alma/acciones-locales.json"), let locales = AccionesLocalesReglas(json: json) else {
    print("✗ falta Alma/acciones-locales.json (corre desde la raíz del repo)"); exit(1)
}
func armar(_ e: J.Envio, _ t: String) -> J.Paso { J.armar(e, nuevo: t, suelta: locales.esSuelta(t), conMarca: true) }   // como la app

// Un oído de mentira: pedazos con su pausa antes. Devuelve los pedidos que salen (cada uno, sus pedazos). El Hub tarda `hub` s.
struct Sale: Equatable { let texto: String, sigue: Bool }
func oir(_ pedazos: [(pausa: Double, texto: String)], cierra: (String) -> Double, hub: Double = 6, suerte: J.Suerte = .contesto("Hecho")) -> [Sale] {
    var salen: [Sale] = [], lleva = "", antes: J.Envio?
    func mandar() {
        if let a = antes {
            switch armar(a, lleva) {
            case .junto(let t): salen.removeLast(); salen.append(.init(texto: t, sigue: false)); antes = .init(id: "x", texto: t, suerte: suerte)
            case .sigue: salen.append(.init(texto: lleva, sigue: true)); antes = .init(id: "x", texto: lleva, suerte: suerte)
            case .cancelado: salen.removeLast(); antes = nil
            default: break
            }
        } else { salen.append(.init(texto: lleva, sigue: false)); antes = .init(id: "x", texto: lleva, suerte: suerte) }
        lleva = ""
    }
    for (i, p) in pedazos.enumerated() {
        if i > 0, p.pausa > cierra(lleva) { let c = p.pausa - cierra(lleva); mandar(); if c > hub { antes = nil } }
        lleva = J.unir(lleva, p.texto)
    }
    mandar()
    return salen
}
let llamada: (String) -> Double = { ClaudioLocalReglas.pausaVoz(para: $0) + J.calma($0) }
let calle: (String) -> Double = { PedidoCalle.pausa(para: $0) + J.calma($0) }

// Frases partidas en 2 y 3, pausas de 0,3 a 3 s: cada pedazo llega una vez, en orden, y nada se pierde ni se repite.
let partidas: [[String]] = [
    ["Mándale un mensaje a la recepción", "que la llave está en la caja"],
    ["Mándale a la recepción", "que ya voy", "y que me esperen"],
    ["Abre WhatsApp", "y escríbele a mi hermana"],
    ["Anota", "comprar pan", "y leche"],
    ["Recuérdame mañana a las tres,", "llamar al banco"],
    ["Dile a Marta", "que llegue a las cuatro"],
    ["Revisa las reservas de diciembre para", "ver cuáles no pagaron"],
]
for (oido, cierra) in [("llamada", llamada), ("calle", calle)] {
    var juntas = 0, total = 0
    for f in partidas {
        for s in stride(from: 0.3, through: 3.0, by: 0.3) {
            for suerte in [J.Suerte.contesto("Hecho"), .noHecho, .perdido] {
                let r = oir(f.map { (s, $0) }, cierra: cierra, suerte: suerte)
                let dicho = J.palabras(f.joined(separator: " ")), salio = J.palabras(r.map { $0.texto }.joined(separator: " "))
                total += 1; if r.count == 1 { juntas += 1 }
                if dicho != salio { revisa(false, "\(oido): \(f) con pausas de \(s) s llegó como \(r)") }
                if r.dropFirst().contains(where: { !$0.sigue }) { revisa(false, "\(oido): \(f), \(s) s: un pedazo suelto sin lo de antes") }
                if suerte == .noHecho, r.count != 1 { revisa(false, "\(oido): lo que no se hizo va todo junto") }
            }
        }
        revisa(oir(f.map { (1.5, $0) }, cierra: cierra).count == 1, "\(oido): «\(f.joined(separator: " … "))» con pausas de 1,5 s es un solo pedido")
    }
    print("  \(oido): \(juntas) de \(total) salen como un solo pedido; el resto, como continuación")
    revisa(Double(juntas) / Double(total) > 0.85, "\(oido): casi todo se junta antes de salir")
}
revisa(oir([(0, "Anota"), (3, "comprar pan")], cierra: llamada).count == 1, "«Anota» y 3 s de pausa: se espera lo que falta")
revisa(oir([(0, "Abre Mapas"), (9, "pon música")], cierra: llamada, hub: 2) == [.init(texto: "Abre Mapas", sigue: false), .init(texto: "pon música", sigue: false)], "ya contestado lo primero, lo otro es un pedido nuevo")

// Cuánto se agrega a una frase completa.
for t in ["¿Qué hora es?", "Mándale a Marta que ya voy", "Pon un temporizador de diez minutos", "Abre Mapas"] {
    revisa(!J.abierta(t) && J.calma(t) <= 0.5, "«\(t)» está completa: medio segundo más, no más")
}
revisa(ClaudioLocalReglas.pausaVoz(para: "¿Qué hora es?") == 1.3 && ClaudioLocalReglas.pausaVoz(para: "Pon música de los ochenta") == 2.0 && PedidoCalle.pausa(para: "Abre Mapas") == 1.8, "las pausas de una frase completa no cambiaron")
revisa(PedidoCalle.pausa(para: "") == 0.7, "solo «Alma»: igual de rápido que antes")
revisa(PedidoCalle.pausa(para: "necesito ver las reservas de diciembre que siguen sin pago completo") == 3.0 && ClaudioLocalReglas.pausaVoz(para: "cambia el botón rojo ya", hablando: 4) == 2.6, "una explicación larga espera más")

// Abierta.
for t in ["Mándale un mensaje a Marta y", "Quiero cambiar la cita pero", "Escríbele para.", "Compra pan,", "Mándale", "Alma, anota", "Dile a Marta", "Pregúntale a Pilar Gómez", "Y luego, este"] {
    revisa(J.abierta(t) && J.calma(t) == 0 && PedidoCalle.pausa(para: t) == 4 && ClaudioLocalReglas.pausaVoz(para: t) == 3.5, "«\(t)» quedó abierta: espera más, y al cerrar ya no agrega nada")
}
for t in ["Dile a Marta que ya voy", "Llama a Marta", "Avísale a Marta que voy", "Mándalo", ""] { revisa(!J.abierta(t), "«\(t)» no está abierta") }

// Sin espera: frenos y el sí a una pregunta.
for t in ["Para", "¡Para!", "Cancela", "Alma, cancela eso", "No.", "Ya no", "Olvídalo", "para, Alma"] {
    revisa(J.frena(t) && J.alInstante(t, pregunta: false) && J.calma(t) == 0 && ClaudioLocalReglas.pausaVoz(para: t) == 0.6 && PedidoCalle.pausa(para: t) == 0.8, "«\(t)» se atiende ya")
}
for t in ["Para mañana", "No me llegó el correo", "Cancela la reserva de mañana", "Para qué sirve", "", "eh"] { revisa(!J.frena(t), "«\(t)» no es un freno") }
for t in ["Sí", "Sí, mándalos", "Dale", "Claro que sí", "OK"] {
    revisa(J.alInstante(t, pregunta: true) && !J.alInstante(t, pregunta: false) && J.calma(t, pregunta: true) == 0
           && ClaudioLocalReglas.pausaVoz(para: t, pregunta: true) == 0.6 && PedidoCalle.pausa(para: t, pregunta: true) == 0.8, "«\(t)» a una pregunta: ya; sin pregunta, no")
}
revisa(!J.alInstante("Sí, pero mañana", pregunta: true), "«sí, pero mañana» no es un sí suelto")
revisa(J.pregunta("Guardé dos. ¿Los mando? ") && !J.pregunta("¿Los mando? Dime luego."), "pregunta solo si termina preguntando")
let t0 = Date()
revisa(ClaudioLocalReglas.termino(texto: "Sí", ultimoCambio: t0, empezo: t0, ultimaVoz: t0, ahora: t0.addingTimeInterval(0.7), pregunta: true)
       && !ClaudioLocalReglas.termino(texto: "Sí", ultimoCambio: t0, empezo: t0, ultimaVoz: t0, ahora: t0.addingTimeInterval(0.7)), "en la llamada, el sí a «¿Los mando?» cierra a los 0,6 s")
revisa(!ClaudioLocalReglas.seguir(texto: "Sí", empezo: t0, ultimaVoz: t0, ahora: t0.addingTimeInterval(0.7), pregunta: true), "… y si el dictado lo cerró solo, tampoco espera más")
revisa(J.frenaYa("cancela", quieto: 0.6, desdeQueCallo: 60) && !J.frenaYa("para", quieto: 0.3, desdeQueCallo: 1), "mientras piensa: «cancela» frena; «para…» recién dicho todavía puede seguir («para mañana»)")
revisa(J.frenaYa("no", quieto: 1, desdeQueCallo: 3) && !J.frenaYa("no", quieto: 1, desdeQueCallo: 30), "un «no» suelto mucho después es de otra plática")

// Antes de hacer algo (abrir otra app, guardar): se sigue oyendo.
revisa(!J.yaTermino(lleva: 0.3, sinVoz: nil, palabras: false, calma: 0.5) && J.yaTermino(lleva: 0.5, sinVoz: 2, palabras: false, calma: 0.5), "a los 0,5 s callado, lo hace")
revisa(!J.yaTermino(lleva: 1, sinVoz: 0.2, palabras: false, calma: 0.5) && !J.yaTermino(lleva: 2, sinVoz: 2, palabras: true, calma: 0.5), "si suena o ya hay palabras nuevas, espera")
revisa(J.yaTermino(lleva: 4, sinVoz: 0, palabras: true, calma: 0.5) && J.yaTermino(lleva: 0, sinVoz: 0, palabras: false, calma: 0), "con ruido no espera para siempre; sin calma, ya")
revisa(J.sigueHablando(sinVoz: 0.1, lleva: 1) && !J.sigueHablando(sinVoz: 0.1, lleva: 2) && !J.sigueHablando(sinVoz: 0.5, lleva: 0) && !J.sigueHablando(sinVoz: nil, lleva: 0), "la herramienta de la llamada espera solo si habla, 2 s como mucho")

// El Modo calle.
typealias P = PedidoCalle
revisa(P.paso(pide: "abre Mapas", quieto: 2.2, lleva: 5, cerro: false, aviso: false) == .sigue && P.paso(pide: "abre Mapas", quieto: 2.35, lleva: 5, cerro: false, aviso: false) == .mandar, "calle: manda a su pausa más medio segundo")
revisa(P.paso(pide: "abre Mapas", quieto: 0.4, lleva: 3, cerro: true, aviso: false) == .otroDictado && P.paso(pide: "abre Mapas", quieto: 0.4, lleva: 3, cerro: true, aviso: false, dictados: P.maxDictados) == .mandar, "calle: el dictado cerró a media frase: sigue el mismo pedido, sin dar vueltas para siempre")
revisa(P.paso(pide: "sí", quieto: 0.9, lleva: 2, cerro: false, aviso: true, pregunta: true) == .mandar && P.paso(pide: "sí", quieto: 0.9, lleva: 2, cerro: false, aviso: true) == .sigue, "calle: el sí a un aviso va ya")
revisa(P.paso(pide: "", quieto: 9, lleva: 6.1, cerro: false, aviso: false) == .rendirse && P.paso(pide: "", quieto: 9, lleva: 6.1, cerro: false, aviso: true) == .sigue && P.paso(pide: "", quieto: 0, lleva: 1, cerro: true, aviso: false) == .rendirse, "calle: sin pedido, se rinde como antes")
revisa(P.paso(pide: "abre Mapas", quieto: 0, lleva: 61, cerro: false, aviso: false) == .mandar, "calle: el tope de 60 s sigue")
revisa(J.hayMas("y dile hola") && J.hayMas("cancela") && !J.hayMas("eh") && !J.hayMas(""), "ruido o una sílaba no cuentan como más")

// Lo de antes ya había salido.
var e = J.Envio(id: "p1", texto: "Mándale a Marta que ya voy")
revisa(armar(e, "y que me espere") == .espera, "sin saber cómo quedó, no se manda nada")
e.suerte = .noHecho
revisa(armar(e, "y que me espere") == .junto("Mándale a Marta que ya voy y que me espere") && armar(e, "cancela") == .cancelado, "no se hizo: va todo junto, o nada si lo frenó")
revisa(armar(e, "") == .junto("Mándale a Marta que ya voy"), "no se hizo y no agregó nada: va lo de antes")
e.suerte = .contesto("Ya le escribí")
if case .sigue(let n, let a, let g) = armar(e, "cancela") {
    revisa(n.contains("«Mándale a Marta que ya voy»") && n.contains("no lo repitas") && !g && a == "Lo primero ya iba en camino. Ya le escribí.", "ya se hizo: lo nuevo va con su contexto y Alma lo dice; nunca «no lo hago»")
} else { revisa(false, "ya se hizo: lo nuevo va como continuación") }
revisa(armar(e, "") == .soloAntes("Ya le escribí"), "al final no dijo nada: se cuenta lo de antes")
e.suerte = .perdido
if case .sigue(let n, let a, let g) = armar(e, "y que me espere") { revisa(n.contains("No se sabe") && g && a == J.noSe, "no se sabe cómo quedó: no se repite y se dice") } else { revisa(false, "perdido: continuación") }
revisa(armar(e, "") == .soloAntes(J.noSe), "perdido y sin nada nuevo: se dice")
let sucia = J.nota("Dile (ya) que «no»\n" + String(repeating: "a", count: 400), seSabe: true)
revisa(!sucia.contains("(") && !sucia.contains(")") && !sucia.contains("\n") && sucia.count < 400, "la nota no se corta con paréntesis ni crece")
revisa(J.unir("Compra pan.", "y leche") == "Compra pan y leche" && J.unir("", "hola") == "hola" && J.unir("hola", " ") == "hola", "unir")

// Un sí nunca confirma una pregunta que Alma todavía no dijo.
for r in ["Tengo el mensaje para Marta. ¿Lo envío?", "Ya le escribí."] {
    e.suerte = .contesto(r)
    for t in ["sí, claro", "Sí, mándalo", "dale, envíalo", "ok", "la B", "la segunda", "sí", "perfecto", "eh", "mmm, este"] {
        revisa(armar(e, t) == .soloAntes(r), "«\(t)» cuando la respuesta guardada es «\(r)»: no se manda, se dice la respuesta")
    }
    for t in ["cancela", "no", "no, mejor no", "espera"] { if case .sigue = armar(e, t) {} else { revisa(false, "un freno («\(t)») sí va: lo de antes ya salió") } }
}
e.suerte = .contesto("Ya le escribí.")
revisa(J.armar(e, nuevo: "sí, claro", suelta: false, conMarca: true) == .soloAntes("Ya le escribí."), "sin las reglas de texto, un sí suelto tampoco se manda")
if case .sigue = armar(e, "sí, y que me espere abajo") {} else { revisa(false, "si Alma no iba a preguntar nada, «sí, y que me espere» sí va") }
e.suerte = .contesto("¿Lo envío?")
revisa(armar(e, "sí, y que me espere abajo") == .soloAntes("¿Lo envío?") && J.armar(e, nuevo: "sí, claro", suelta: false, conMarca: true) == .soloAntes("¿Lo envío?"), "un sí con algo más, o sin las reglas de texto, tampoco la confirma")
// Con una pregunta que Juan no oyó, nada de lo nuevo sale en vivo, diga lo que diga; solo un freno.
for r in ["¿Lo envío?", "Tengo el mensaje para Marta. ¿Lo envío?", "¿Lo envío? Dime sí o no.", "Le digo que ya vas, ¿lo mando? 😊", "Lo mando?"] {
    e.suerte = .contesto(r)
    for t in ["mándaselo", "envíaselo ya", "órale, mándalo", "mándaselos de una vez", "que sí, que se lo mandes", "y mándaselo ya", "va, que salga", "perfecto, envíaselo a Marta",
              "hágale", "ándale pues, mándalo", "así está bien, mándaselo", "tú dale nomás", "pero ya envíalo", "eso mismo", "y que me espere abajo", "anota pan", "no, a las cuatro", "¿qué hora es?"] {
        for s in [true, false] { revisa(J.armar(e, nuevo: t, suelta: s, conMarca: true) == .soloAntes(r), "«\(t)» con «\(r)» sin decir: no se manda") }
        revisa(J.repetir(e, nuevo: t, suelta: false) == J.repite, "«\(t)»: Alma avisa que se lo repita")
    }
    for t in ["cancela", "no", "espera"] { if case .sigue = armar(e, t) {} else { revisa(false, "el freno «\(t)» sí va") }; revisa(J.repetir(e, nuevo: t, suelta: false) == "", "un freno no se repite") }
    for t in ["", "eh", "sí, claro"] { revisa(J.repetir(e, nuevo: t, suelta: locales.esSuelta(t)) == "", "«\(t)»: nada que repetir") }
}
for s in [.contesto("Ya le escribí."), .perdido, .noHecho, .esperando] as [J.Suerte] { e.suerte = s; revisa(J.repetir(e, nuevo: "y que me espere", suelta: false) == "", "sin pregunta pendiente no se pide repetir") }
e.suerte = .contesto("Ya le escribí.")
if case .sigue = armar(e, "y que me espere abajo") {} else { revisa(false, "sin pregunta pendiente, lo que agrega sí va") }
e.suerte = .perdido
revisa(armar(e, "sí, claro") == .soloAntes(J.noSe), "sin saber cómo quedó, un sí suelto tampoco se manda")
// No llegó la respuesta: pudo ser «¿Lo envío?». Lo nuevo va, pero con la marca que en el Hub no confirma ni envía; un freno, en vivo.
for t in ["mándaselo", "envíaselo ya", "órale, mándalo", "que sí, mándaselo", "y mándaselo ya", "y que me espere abajo", "anota pan", "no, a las cuatro"] {
    if case .sigue(_, _, let g) = armar(e, t) { revisa(g, "«\(t)» sin saber cómo quedó: va con la marca") } else { revisa(false, "«\(t)» no se pierde") }
    revisa(J.armar(e, nuevo: t, suelta: false, conMarca: false) == .soloAntes(J.noSeRepite), "«\(t)» donde el Hub no conoce la marca: no se manda y se dice")
}
for t in ["cancela", "no", "espera"] { for c in [true, false] { if case .sigue(_, _, let g) = J.armar(e, nuevo: t, suelta: false, conMarca: c) { revisa(!g, "el freno «\(t)» va en vivo") } else { revisa(false, "el freno «\(t)» siempre va") } } }
let marcado = J.Envio(id: "p2", texto: "mándaselo", suerte: .noHecho, guardado: true)
if case .sigue(_, _, let g) = armar(marcado, "y que me espere") { revisa(g, "lo marcado que no se hizo no se vuelve a mandar en vivo") } else { revisa(false, "lo marcado no se junta en un pedido en vivo") }
revisa(armar(marcado, "") == .soloAntes(J.noSe), "… ni solo")
revisa((J.sinGuardar(["ok": false, "hablar": "Sigue guardado."])?["hablar"] as? String) == J.noSalio && (J.sinGuardar(["ok": true, "hablar": "Listo"])?["hablar"] as? String) == "Listo" && J.sinGuardar(nil) == nil, "si no salió, no dice que sigue guardado")
// El Hub avisa que espera una respuesta, aunque la frase no lleve signos.
for k in ["conversar", "borrador"] {
    e.suerte = J.suerte(["ok": true, "hablar": "Dime si lo mando", k: true])
    revisa(armar(e, "mándaselo") == .soloAntes("Dime si lo mando") && J.repetir(e, nuevo: "anota pan", suelta: false) == J.repite, "\(k): espera una respuesta, no se manda")
    if case .sigue = armar(e, "cancela") {} else { revisa(false, "\(k): el freno sí va") }
}
e.suerte = .noHecho
revisa(armar(e, "sí, claro") == .junto(e.texto), "si no se hizo, va lo de antes sin el sí")

// La respuesta del Hub.
revisa(J.suerte(nil) == .perdido && J.suerte(["ok": false]) == .perdido && J.suerte(["ok": false, "hizo": true]) == .perdido && J.suerte(["ok": false, "error": "en_curso"]) == .perdido, "un error sin más: no se sabe, no se repite")
revisa(J.suerte(["ok": false, "hizo": false]) == .noHecho && J.suerte(["ok": false, "error": "accion"]) == .noHecho && J.suerte(["ok": true, "omitido": true]) == .noHecho && J.suerte(["ok": true, "claudio": true, "hablar": "Te paso"]) == .noHecho, "no hizo nada: puede ir todo junto")
revisa(J.suerte(["ok": true, "hablar": " Ya está "]) == .contesto("Ya está") && J.suerte(["ok": true]) == .contesto("Listo."), "contestó")

// Frenos nuevos.
for t in ["espera", "basta", "stop", "cállate", "no, mejor no", "cancela eso, por favor", "Alma, espera", "espera, por favor"] { revisa(J.frena(t) && P.pausa(para: t) == 0.8, "«\(t)» frena ya") }
for t in ["espera a que llegue Marta y avísame", "basta con dos toallas", "cancela eso por favor y avísame", "por favor"] { revisa(!J.frena(t), "«\(t)» no es un freno") }
revisa(J.alInstante("sí, por favor", pregunta: true) && J.alInstante("por favor", pregunta: true), "«sí, por favor» sigue siendo un sí")

// La calma, solo en lo que hace algo.
for t in ["¿Qué hora es?", "Cuánto falta para llegar", "qué reservas hay mañana"].map({ $0.replacingOccurrences(of: "Cuánto", with: "cuánto") }) {
    revisa(J.soloPregunta(t) && J.calma(t) == 0 && P.paso(pide: t, quieto: P.pausa(para: t) + 0.05, lleva: 5, cerro: false, aviso: false) == .mandar, "«\(t)» solo pregunta: sin medio segundo de más")
}
for t in ["¿Puedes escribirle a Marta que ya voy?", "¿Le mandas o abre Mapas?", "que la llave está en la caja", "Pon música de los ochenta"] { revisa(!J.soloPregunta(t) && J.calma(t) == 0.5, "«\(t)» pide algo: con su calma") }

// El oído después de mandar (OidoMas): solo lo que empieza enseguida y suena a continuación.
let completa = "Mándale a Marta que ya voy"
for t in ["y que me espere", "que me espere", "pero mañana", "también a Pilar", "mejor a las cuatro", "no, a las cuatro", "anota pan", "cancela", "espera"] { revisa(J.continua(t, de: completa), "«\(t)» sigue lo de antes") }
for t in ["qué bonito está el día", "¿Qué hora tienes?", "ayer fuimos al mercado", "sí claro", ""] { revisa(!J.continua(t, de: completa), "«\(t)» puede ser de alguien más") }
revisa(J.continua("comprar pan", de: "Recuérdame"), "si lo primero quedó abierto, lo que venga lo completa")

// Un pedido mandado y lo que el dictado va escribiendo: [(segundo, texto)]. Devuelve qué dijo o mandó Alma y cuándo.
enum Fin: Equatable { case respuesta(Double), junto(String, Double), noMeLlego(Double), nuncaHablo }
func despues(_ dictado: [(Double, String)], hub: Double?, primera: String = completa, cierraDictado: Double? = nil) -> Fin {
    var m = OidoMas(primera: primera), x = J.Envio(id: "x", texto: primera), llego = false, oyendo = true, cambio = 0.0, antes = "", dictados = 1
    var paso = 1
    while paso <= 200 {
        let s = Double(paso) * 0.2; paso += 1
        let t = dictado.last { $0.0 <= s }?.1 ?? ""
        if t != antes { antes = t; cambio = s }
        if let h = hub, !llego, s >= h {
            if !m.guarda { return .respuesta(s) }
            llego = true; x.suerte = .contesto("Hecho")
        }
        if oyendo {
            switch m.oye(t, lleva: s, quieto: s - cambio, cerro: cierraDictado.map { abs($0 - s) < 0.1 } ?? false, dictados: dictados, llego: llego) {
            case .sigue: break
            case .otroDictado: dictados += 1
            case .cierra: oyendo = false; if llego { return .respuesta(s) }
            case .manda: oyendo = false
            }
        }
        if let p = m.pedazo, llego { if case .sigue = armar(x, p) { return .junto(p, s) } else { return .respuesta(s) } }
        if s >= 25 {
            switch m.vence(x, llego: llego, suelta: locales.esSuelta(m.pedazo ?? "")) {
            case .decirla: return .respuesta(s)
            case .sumar: return .junto(m.pedazo ?? "", s)
            case .noMeLlego: return .noMeLlego(s)
            }
        }
    }
    return .nuncaHablo
}
func es(_ f: Fin, _ q: String) -> Bool { switch f { case .respuesta: return q == "respuesta"; case .junto(let p, _): return q == p; case .noMeLlego: return q == "no"; default: return false } }
func cuando(_ f: Fin) -> Double { switch f { case .respuesta(let s), .junto(_, let s), .noMeLlego(let s): return s; default: return 999 } }
revisa(es(despues([(1, "y que"), (1.6, "y que me espere")], hub: 3), "y que me espere"), "siguió enseguida: va con lo nuevo")
revisa(es(despues([(3.2, "y que me espere")], hub: 8), "respuesta"), "empezó a los 3,2 s: ya no cuenta")
revisa(es(despues([(1, "ayer fuimos al mercado")], hub: 8), "respuesta") && es(despues([(1, "ayer fuimos al mercado")], hub: nil), "no"), "plática ajena: nunca se manda")
var corregida = despues([(1, "y que me"), (2, "ella")], hub: 1.4)
revisa(es(corregida, "respuesta") && cuando(corregida) <= 2.2, "el dictado lo corrigió a una palabra: la respuesta guardada se dice ya")
corregida = despues([(1, "y que me"), (2, "")], hub: 1.4)
revisa(es(corregida, "respuesta") && cuando(corregida) <= 2.2, "… o a nada")
revisa(es(despues([(1, "y que me"), (2, "")], hub: 6), "respuesta") && es(despues([(1, "y que me"), (2, "eh")], hub: nil), "no"), "corregido antes de la respuesta: se dice al llegar, o a los 25 s «No me llegó»")
revisa(es(despues([(1, "sí claro")], hub: 1.4), "respuesta") && es(despues([(1, "sí claro")], hub: 3, primera: "Anota"), "respuesta"), "«sí, claro» encima de la respuesta: se dice la respuesta")
let sinParar = (1...200).map { (Double($0) * 0.4 + 0.6, "y luego" + String(repeating: " la la", count: $0)) }
let tope = despues(sinParar, hub: 2)
revisa(cuando(tope) > 10 && cuando(tope) <= 12, "si nunca calla, a los 11 s se cierra")
revisa(es(despues([(1, "y que me espere")], hub: nil), "y que me espere") && cuando(despues([(1, "y que me espere")], hub: nil)) <= 25.2, "sin respuesta del Hub: a los 25 s habla y va con lo nuevo")
revisa(es(despues([(1, "y que"), (2.4, "y que me espere")], hub: 6, cierraDictado: 1.4), "y que me espere"), "Apple cierra a media frase: sigue el mismo pedazo")
revisa(es(despues([(1, "también")], hub: 2), "respuesta") && es(despues([(2.2, "y"), (2.8, "y que me espere")], hub: 9), "y que me espere"), "una palabra sola no detiene la respuesta, pero puede crecer")
revisa(cuando(despues([(1, "y")], hub: 1.4)) <= 1.6, "con una sola palabra, la respuesta que llega se dice ya")
revisa(es(despues([(1, "eh"), (2, ""), (3.4, "y que me espere")], hub: 9), "respuesta"), "un ruido que se borró no abre la puerta a lo que venga después")
var suelto = OidoMas(primera: completa)
revisa(suelto.oye("también", lleva: 1, quieto: 0, cerro: false, dictados: 1, llego: false) == .sigue && suelto.oye("también", lleva: 3, quieto: 2, cerro: false, dictados: 1, llego: false) == .cierra, "una palabra sola que no crece: deja de oír")
var tardio = OidoMas(primera: completa)
revisa(tardio.oye("y que me espere", lleva: 3, quieto: 0, cerro: false, dictados: 1, llego: false) == .cierra && !tardio.guarda, "lo que empieza después de 2,5 s no cuenta")
revisa(tardio.vence(e, llego: true, suelta: false) == .decirla && tardio.vence(e, llego: false, suelta: false) == .noMeLlego, "a los 25 s: la respuesta que tenga, o «No me llegó»")
// Con cualquier dictado, corrección y Hub: siempre termina hablando a tiempo y lo ajeno no se manda.
var mal = 0, casos = 0
let trozos = ["", "y", "eh", "y que me espere", "ayer fuimos al mercado", "cancela", "sí claro", "qué dijo ella", "anota pan", "pero"]
for a in trozos { for b in trozos { for c in trozos { for h in [nil, 1.2, 2.2, 4.0, 12.0, 24.0] as [Double?] { for ta in [0.4, 2.0, 3.0] {
    casos += 1
    let f = despues([(ta, a), (ta + 0.8, b), (ta + 2, c)], hub: h)
    if cuando(f) > 25.2 { mal += 1 }
    if case .junto(let p, _) = f, !["y que me espere", "cancela", "anota pan"].contains(p) { mal += 1 }
} } } } }
revisa(mal == 0, "\(casos) combinaciones: Alma siempre termina hablando antes de los 25 s y solo manda lo que sigue (\(mal) mal)")

// Sin señal: el pedido guardado sigue siendo uno.
typealias G = PedidosGuardadosReglas
let g = G.Pedido(id: "p1", texto: "Mándale a Marta", cuando: t0)
var salio = g; salio.intentado = t0; var conSi = g; conSi.aprobado = t0
let c = G.completar([g], id: "p1", texto: J.unir(g.texto, "que ya voy"))
revisa(c?.count == 1 && c?.first?.texto == "Mándale a Marta que ya voy" && c?.first?.id == "p1", "lo que siguió diciendo completa el mismo pedido guardado")
revisa(G.completar([salio], id: "p1", texto: "x") == nil && G.completar([conSi], id: "p1", texto: "x") == nil && G.completar([g], id: "p2", texto: "x") == nil
       && G.completar([g], id: "p1", texto: String(repeating: "a", count: G.maxTexto + 1)) == nil, "si ya salió, ya tiene el sí, no está o no cabe, no se toca")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
