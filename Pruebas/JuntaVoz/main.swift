import Foundation

// Lo dicho en varios pedazos es un solo pedido (Alma/JuntaVozReglas.swift). Con las pausas de los dos oídos que la usan.
//   swiftc Alma/JuntaVozReglas.swift Alma/ClaudioLocalReglas.swift Alma/AgenteVoz.swift Alma/OidoCalle.swift Alma/PedidosGuardadosReglas.swift Pruebas/JuntaVoz/main.swift -o /tmp/junta && /tmp/junta
var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias J = JuntaVozReglas

// Un oído de mentira: pedazos con su pausa antes. Devuelve los pedidos que salen (cada uno, sus pedazos). El Hub tarda `hub` s.
struct Sale: Equatable { let texto: String, sigue: Bool }
func oir(_ pedazos: [(pausa: Double, texto: String)], cierra: (String) -> Double, hub: Double = 6, suerte: J.Suerte = .contesto("Hecho")) -> [Sale] {
    var salen: [Sale] = [], lleva = "", antes: J.Envio?
    func mandar() {
        if let a = antes {
            switch J.armar(a, nuevo: lleva) {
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
revisa(J.armar(e, nuevo: "y que me espere") == .espera, "sin saber cómo quedó, no se manda nada")
e.suerte = .noHecho
revisa(J.armar(e, nuevo: "y que me espere") == .junto("Mándale a Marta que ya voy y que me espere") && J.armar(e, nuevo: "cancela") == .cancelado, "no se hizo: va todo junto, o nada si lo frenó")
revisa(J.armar(e, nuevo: "") == .junto("Mándale a Marta que ya voy"), "no se hizo y no agregó nada: va lo de antes")
e.suerte = .contesto("Ya le escribí")
if case .sigue(let n, let a) = J.armar(e, nuevo: "cancela") {
    revisa(n.contains("«Mándale a Marta que ya voy»") && n.contains("no lo repitas") && a == "Lo primero ya iba en camino. Ya le escribí.", "ya se hizo: lo nuevo va con su contexto y Alma lo dice; nunca «no lo hago»")
} else { revisa(false, "ya se hizo: lo nuevo va como continuación") }
revisa(J.armar(e, nuevo: "") == .soloAntes("Ya le escribí"), "al final no dijo nada: se cuenta lo de antes")
e.suerte = .perdido
if case .sigue(let n, let a) = J.armar(e, nuevo: "y que me espere") { revisa(n.contains("No se sabe") && a == J.noSe, "no se sabe cómo quedó: no se repite y se dice") } else { revisa(false, "perdido: continuación") }
revisa(J.armar(e, nuevo: "") == .soloAntes(J.noSe), "perdido y sin nada nuevo: se dice")
let sucia = J.nota("Dile (ya) que «no»\n" + String(repeating: "a", count: 400), seSabe: true)
revisa(!sucia.contains("(") && !sucia.contains(")") && !sucia.contains("\n") && sucia.count < 400, "la nota no se corta con paréntesis ni crece")
revisa(J.unir("Compra pan.", "y leche") == "Compra pan y leche" && J.unir("", "hola") == "hola" && J.unir("hola", " ") == "hola", "unir")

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
