// Pruebas del filtro de la voz (Alma/FiltroVoz.swift; Hub pc1795362470439, 22-nov-2026).
//   swiftc Alma/ComandoInterno.swift Alma/FiltroVoz.swift Pruebas/FiltroVoz/main.swift -o /tmp/filtro-voz && /tmp/filtro-voz
// Las corre el robot en cada PR (testflight.yml, «Probar el filtro de la voz»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
/// Letras de un texto: cada una dura 50 ms, una tras otra desde `desde`.
func letras(_ t: String, desde: Int = 0) -> [FiltroVoz.Letra] {
    t.enumerated().map { FiltroVoz.Letra(c: String($0.element), inicio: desde + $0.offset * 50, dura: 50) }
}
let t0 = Date()

// MARK: - 1. Callada por su número: nada de lo de alrededor la vuelve a encender
do {
    var f = FiltroVoz()
    revisa(f.respuesta("skip_turn", evento: 7, ahora: t0) == .comando, "«skip_turn» se calla")
    revisa(f.callado(7), "su audio (evento 7) no suena, llegue cuando llegue")
    revisa(!f.callado(8), "la respuesta siguiente (evento 8) sí suena")
    revisa(!f.callado(nil), "sin número no se calla nada por aquí")
    f.corte()
    revisa(f.callado(7), "un corte no la vuelve a encender")
    revisa(f.respuesta("Claro, Juan, lo reviso ahora.", evento: 9, ahora: t0) == nil, "una respuesta de verdad suena")
}

// MARK: - 2. Respuesta entera repetida
do {
    var f = FiltroVoz()
    let a = "Te dejo, Juan. Si me necesitas, aquí estoy."
    revisa(f.respuesta(a, evento: 1, ahora: t0) == nil, "la primera vez suena")
    revisa(f.respuesta(a, evento: 2, ahora: t0.addingTimeInterval(8)) == .repetida, "la misma respuesta a los 8 s se calla")
    revisa(f.callado(2), "y su audio no suena")
    revisa(f.respuesta(a, evento: 3, ahora: t0.addingTimeInterval(80)) == .repetida, "a los 80 s, con 8 palabras, sigue callada (regla 5: 5 min)")
    revisa(f.respuesta(a, evento: 30, ahora: t0.addingTimeInterval(400)) == nil, "pasados los 5 min vuelve a sonar")
    revisa(f.respuesta("Sí.", evento: 4, ahora: t0.addingTimeInterval(81)) == nil && f.respuesta("Sí.", evento: 5, ahora: t0.addingTimeInterval(85)) == nil,
           "«Sí.» a dos preguntas suena las dos veces")
    f.corte()
    _ = f.respuesta("Te pido el itinerario ahora.", evento: 6, ahora: t0.addingTimeInterval(90))
    f.corte()
    revisa(f.respuesta("Te pido el itinerario ahora.", evento: 7, ahora: t0.addingTimeInterval(92)) == nil, "tras un corte de ElevenLabs, lo repetido sí suena (puede que no se oyó)")
}

// MARK: - 3. Trozos de audio con su texto
do {
    var f = FiltroVoz()
    revisa(f.trozo(evento: 1, letras: letras("skip_turn"), ahora: t0) == nil, "un trozo que es solo «skip_turn» no suena")
    revisa(f.trozo(evento: 2, letras: letras("Claro. skip turn"), ahora: t0) == nil, "«Claro. skip turn» no suena")
    revisa(f.trozo(evento: 3, letras: letras("Listo, ya quedó la reserva."), ahora: t0) == [], "una oración normal suena entera")

    let tl = "Te leo. Te leo."   // «Te leo.» = letras 0–6; la segunda, con su espacio, 7–14
    revisa(f.trozo(evento: 4, letras: letras(tl), ahora: t0) == [350..<750], "«Te leo. Te leo.»: se quita solo la segunda (350–750 ms)")

    let ti = "Te pido el itinerario. Te pido el itinerario. ¿Me lo mandas?"
    let c = f.trozo(evento: 5, letras: letras(ti), ahora: t0)
    revisa(c?.count == 1 && c?.first?.lowerBound == 22 * 50 && c?.first?.upperBound == 45 * 50, "la oración repetida se quita y lo nuevo sigue")

    revisa(f.trozo(evento: 6, letras: letras("Listo, ya quedó la reserva del viernes. skip_turn"), ahora: t0) == [(39 * 50)..<(49 * 50)],
           "el comando al final de una respuesta de verdad se quita solo")
    revisa(f.trozo(evento: 7, letras: letras("Te leo."), ahora: t0) == [], "otra respuesta que empieza igual a la anterior suena")
}

// MARK: - 4. Una oración partida en dos trozos no se quita a medias
do {
    var f = FiltroVoz()
    revisa(f.trozo(evento: 1, letras: letras("Te leo. Te "), ahora: t0) == [], "primer trozo: suena")
    revisa(f.trozo(evento: 1, letras: letras("leo. Bien."), ahora: t0) == [], "la oración que empezó en otro trozo no se corta")
    revisa(f.trozo(evento: 1, letras: letras("Bien."), ahora: t0) == [0..<250], "«Bien.» otra vez, entera en su trozo: se quita")
}

// MARK: - 5. El texto por letra de ElevenLabs y el recorte del audio
do {
    let a: [String: Any] = ["chars": ["H", "o", "l", "a"], "char_start_times_ms": [0, 50, 100, 150], "char_durations_ms": [50, 50, 50, 50]]
    revisa(FiltroVoz.letras(a).count == 4, "lee el alignment con claves de guion bajo")
    let b: [String: Any] = ["chars": ["H"], "charStartTimesMs": [0], "charDurationsMs": [50]]
    revisa(FiltroVoz.letras(b).count == 1, "y con las otras claves")
    revisa(FiltroVoz.letras(["chars": ["H", "o"], "char_start_times_ms": [0]] as [String: Any]).isEmpty, "si no cuadra, no se usa")
    revisa(FiltroVoz.letras(nil).isEmpty, "sin alignment, nada")

    var pcm = Data(); for i in 0..<1000 { var v = Int16(i).littleEndian; pcm.append(Data(bytes: &v, count: 2)) }   // 1 s a 1000 Hz
    let r = FiltroVoz.recortar(pcm, hz: 1000, quitar: [100..<300, 900..<2000])
    revisa(r.count == (1000 - 200 - 100) * 2, "quita 200 ms y los últimos 100 ms")
    let primero = r.withUnsafeBytes { $0.bindMemory(to: Int16.self)[100] }
    revisa(Int16(littleEndian: primero) == 300, "lo que sigue al corte empieza en el lugar correcto")
    revisa(FiltroVoz.recortar(pcm, hz: 1000, quitar: []) == pcm, "sin cortes, igual")
}

// MARK: - 6. Tras un silencio no repite (Juan, 10-dic-2026: llamada real, la misma frase 4 veces en silencios de 7 s)
do {
    var f = FiltroVoz()
    let g = "[friendly] Gracias por la paciencia; apenas tenga el nombre te lo digo."
    revisa(f.respuesta(g, evento: 1, ahora: t0) == nil, "la primera vez suena")
    f.silencio()
    revisa(f.trozo(evento: 2, letras: letras("Gracias por la paciencia; "), ahora: t0.addingTimeInterval(11)) == nil, "tras un silencio, el primer trozo igual no suena")
    revisa(f.callado(2), "y toda esa respuesta queda callada (el texto llega después del audio)")
    revisa(f.respuesta(g, evento: 2, ahora: t0.addingTimeInterval(12)) == .repetida, "su texto también cuenta como repetido")
    revisa(f.respuesta(g, evento: 3, ahora: t0.addingTimeInterval(45)) == .repetida, "a los 45 s (fuera de los 30 s de antes) tampoco")
    revisa(f.respuesta("¿Sigues ahí?", evento: 4, ahora: t0.addingTimeInterval(50)) == nil, "algo nuevo sí suena")
    revisa(f.respuesta("¿Sigues ahí?", evento: 5, ahora: t0.addingTimeInterval(60)) == .repetida, "tras otro silencio, la misma pregunta corta no se repite")
    revisa(f.trozo(evento: 6, letras: letras("Listo, ya tengo el nombre: es Ana."), ahora: t0.addingTimeInterval(70)) == [], "una respuesta nueva tras el silencio suena")
    f.juanHablo("¿Qué dijiste? No te oí.")
    revisa(f.respuesta(g, evento: 7, ahora: t0.addingTimeInterval(80)) == nil, "si Juan pide que lo repita, puede volver a decirlo")
    f.silencio()
    revisa(f.respuesta(g, evento: 8, ahora: t0.addingTimeInterval(80 + 301)) == nil, "pasados 5 minutos, sí suena")
}

// MARK: - 7. Tras un sí o una frase larga ya dicha (Juan, 10-dic-2026, conv de las 11:27 UTC: la misma oferta 5 veces, s175-256)
do {
    let o = "Déjame revisar la pantalla de navegación para ver qué está pasando con el diseño. ¿Quieres que te muestre lo que veo en la app?"
    func s(_ x: TimeInterval) -> Date { t0.addingTimeInterval(x) }
    var f = FiltroVoz()
    revisa(FiltroVoz.normalizar(o).split(separator: " ").count >= 15, "la oferta de la llamada tiene 15 palabras o más")
    revisa(f.respuesta(o, evento: 1, ahora: s(175)) == nil, "(a) s175: la primera vez suena")
    f.silencio()
    revisa(f.respuesta(o, evento: 2, ahora: s(185)) == .repetida, "(a) s185: tras «...» la misma, callada")
    f.juanHablo("Eh, sí")
    revisa(f.trasSilencio, "(a) «Eh, sí» cuenta como silencio: no pide nada nuevo")
    revisa(f.respuesta(o, evento: 3, ahora: s(227)) == .repetida, "(a) s227: tras «Eh, sí» la misma, callada (antes sonaba)")
    f.juanHablo("Sí, muéstrame la pantalla")
    revisa(!f.trasSilencio, "(b) «Sí, muéstrame la pantalla» sí es hablar")
    revisa(f.respuesta(o, evento: 4, ahora: s(240)) == .repetida, "(b) s240: la misma oferta de 8+ palabras, callada aunque Juan habló")
    f.juanHablo("¿Qué dijiste? No te oí.")
    revisa(f.respuesta(o, evento: 5, ahora: s(250)) == nil, "(c) si Juan pide que repita, suena")

    var d = FiltroVoz()
    revisa(d.respuesta("Sí.", evento: 1, ahora: s(0)) == nil, "(d) «Sí.» a una pregunta suena")
    d.juanHablo("¿Y el candado de la puerta ya lo cambiaron?")
    revisa(d.respuesta("Sí.", evento: 2, ahora: s(40)) == nil, "(d) «Sí.» a otra pregunta también (menos de 8 palabras)")
    d.juanHablo("Claro, ahora dime cuántas llegadas hay hoy en total")
    revisa(d.respuesta("Claro, ahora te digo cuántas llegadas hay hoy en todo el edificio.", evento: 3, ahora: s(50)) == nil, "(d) una frase larga nueva suena")

    revisa(FiltroVoz.soloAsiente("Eh, sí") && FiltroVoz.soloAsiente("Está bien.") && !FiltroVoz.soloAsiente("Sí, ponme la ruta") && !FiltroVoz.soloAsiente("..."), "(e) qué es solo asentir")
    revisa(FiltroVoz.pideRepetir("¿Qué dijiste?") && FiltroVoz.pideRepetir("repítelo") && !FiltroVoz.pideRepetir("Sí, muéstrame la pantalla"), "(e) qué es pedir que repita")

    var t = FiltroVoz()
    revisa(t.respuesta(o, evento: 1, ahora: s(175)) == nil, "(f) la oferta suena")
    t.juanHablo("Eh, sí")
    revisa(t.trozo(evento: 2, letras: letras("Déjame revisar la pantalla de navegación para ver qué "), ahora: s(227)) == nil, "(f) tras «Eh, sí» el primer trozo igual no suena")
    revisa(t.callado(2), "(f) y toda esa respuesta queda callada")
    t.juanHablo("Sí, muéstrame la pantalla")
    revisa(t.trozo(evento: 3, letras: letras("Déjame revisar la pantalla de navegación para ver qué "), ahora: s(240)) == nil, "(f) tras hablar, un primer trozo de 8+ palabras igual tampoco")
    revisa(t.trozo(evento: 4, letras: letras("Déjame revisar. "), ahora: s(250)) == [], "(f) un trozo corto que empieza igual sí suena (Juan habló)")
    var c = FiltroVoz()
    _ = c.respuesta("Claro.", evento: 1, ahora: s(0))
    c.juanHablo("Muéstrame la pantalla de navegación")
    revisa(c.trozo(evento: 2, letras: letras("Claro, ahora te muestro la pantalla de navegación con el diseño nuevo. "), ahora: s(10)) == [], "(f) «Claro.» de antes no calla una frase larga nueva que empieza con «Claro»")
}

// MARK: - 8. Guardia #1594 (12-dic-2026): primer trozo corto o cortado a media palabra
do {
    let a = "Te entiendo, la frustración es real. Déjame revisar el estado de tu anillo."
    var f = FiltroVoz()
    revisa(f.respuesta(a, evento: 1, ahora: t0) == nil, "(1594) la primera vez suena")
    f.silencio()
    revisa(f.trozo(evento: 2, letras: letras("Te entie"), ahora: t0.addingTimeInterval(30)) == [], "(1594) un primer trozo de dos palabras suena (todavía no se puede decidir)")
    revisa(f.trozo(evento: 2, letras: letras("ndo, la frustración es"), ahora: t0.addingTimeInterval(30)) == nil, "(1594) con el segundo trozo ya se sabe que es repetida: no suena")
    revisa(f.callado(2), "(1594) y toda la respuesta queda callada")
    var g = FiltroVoz(); _ = g.respuesta(a, evento: 1, ahora: t0); g.silencio()
    revisa(g.trozo(evento: 2, letras: letras("Te entiendo, la frustra"), ahora: t0.addingTimeInterval(30)) == nil, "(1594) un trozo cortado a media palabra también se reconoce")
    var h = FiltroVoz(); _ = h.respuesta(a, evento: 1, ahora: t0); h.silencio()
    revisa(h.respuesta(a + " Y el Joule se empareja en Ajustes.", evento: 3, ahora: t0.addingTimeInterval(40)) == .repetida, "(1594) tras un silencio, «lo ya dicho + algo» también se calla")
    var k = FiltroVoz(); _ = k.respuesta("Claro.", evento: 1, ahora: t0); k.silencio()
    revisa(k.trozo(evento: 2, letras: letras("Claro, ahora te cuento cómo "), ahora: t0.addingTimeInterval(5)) == [], "(1594) un «Claro.» corto de antes no calla una frase nueva")
}

// MARK: - 9. Guardia 14-dic-2026 (conv de las 15:21 UTC): Juan contestó y no se entendió; la pregunta repetida suena una vez
do {
    let p = "Claro, ¿cuál es la dirección de la escuela?"
    func s(_ x: TimeInterval) -> Date { t0.addingTimeInterval(x) }
    revisa(FiltroVoz.normalizar(p).split(separator: " ").count >= FiltroVoz.palabrasBucle, "(14-dic) la pregunta tiene 8+ palabras (entraba en la regla 5)")
    revisa(FiltroVoz.contesto("Es para desahogar eso de escuela") && !FiltroVoz.contesto("Sí, muéstrame la pantalla") && !FiltroVoz.contesto("Eh, sí") && !FiltroVoz.contesto("...") && !FiltroVoz.contesto("¿Qué dijiste?"), "(14-dic) qué es contestar algo")
    var f = FiltroVoz()
    revisa(f.respuesta(p, evento: 1, ahora: s(20)) == nil, "(14-dic) s20: la pregunta suena")
    f.juanHablo("Es para desahogar eso de escuela")
    revisa(f.trozo(evento: 2, letras: letras(p + " "), ahora: s(29)) == [], "(14-dic) s29: Juan contestó; el audio de la misma pregunta suena")
    revisa(f.respuesta(p, evento: 2, ahora: s(29)) == nil && !f.callado(2), "(14-dic) y su texto no la calla (una vez)")
    f.silencio()
    revisa(f.respuesta(p, evento: 3, ahora: s(40)) == .repetida, "(14-dic) s40: tras «...» la tercera vez sí se calla")
    revisa(f.ultimaCalladaPregunta, "(14-dic) lo callado era una pregunta")
    revisa(FiltroVoz.nota(pregunta: true).contains("otras palabras") && !FiltroVoz.nota(pregunta: true).contains("quédate callada"), "(14-dic) la nota de una pregunta le da salida")
    f.juanHablo("La escuela queda en la zona diez")
    revisa(f.respuesta(p, evento: 4, ahora: s(60)) == nil, "(14-dic) Juan volvió a contestar: puede preguntarlo una vez más")
    var g = FiltroVoz()
    _ = g.respuesta(p, evento: 1, ahora: s(20)); g.juanHablo("Es para desahogar eso de escuela")
    revisa(g.respuesta(p, evento: 2, ahora: s(29)) == nil, "(14-dic) el texto antes que el audio: suena")
    revisa(g.trozo(evento: 2, letras: letras(p + " "), ahora: s(29)) == [] && !g.callado(2), "(14-dic) y su audio también")
    var h = FiltroVoz()
    let a = "Te dejo, Juan. Si me necesitas, aquí estoy cuando quieras."
    _ = h.respuesta(a, evento: 1, ahora: s(0)); h.juanHablo("Es para desahogar eso de escuela")
    revisa(h.respuesta(a, evento: 2, ahora: s(40)) == .repetida && !h.ultimaCalladaPregunta, "(14-dic) una frase larga que no es pregunta sigue callada")
}

// MARK: - Normalizar
revisa(FiltroVoz.normalizar("¡Te LEO, Juan!") == "te leo juan", "normaliza sin acentos ni signos")
revisa(FiltroVoz.normalizar("[friendly] Hola, Juan.") == "hola juan", "sin las marcas de tono")

// MARK: - 7. La misma pregunta final con otra entrada (guardia 18-dic-2026, Hub #1951)
do {
    var f = FiltroVoz()
    let q = "¿Quieres que te avise en cuanto llegue la respuesta de Los Cuatro?"
    revisa(FiltroVoz.preguntaFinal("Gracias. " + q) == "quieres que te avise en cuanto llegue la respuesta de los cuatro", "(7) saca la pregunta final")
    revisa(FiltroVoz.preguntaFinal("¿Algo más?") == nil, "(7) una pregunta corta («¿Algo más?») no cuenta")
    revisa(FiltroVoz.preguntaFinal("Listo, quedó.") == nil, "(7) sin pregunta al final, nada")
    revisa(f.respuesta("Gracias por tu paciencia. " + q, evento: 1, ahora: t0) == nil, "(7) la primera vez suena")
    f.juanHablo("Vale, vale")
    revisa(f.respuesta("Gracias. " + q, evento: 2, ahora: t0.addingTimeInterval(6)) == .repetida, "(7) tras «Vale, vale», la misma pregunta con otra entrada se calla")
    revisa(f.callado(2) && f.ultimaCalladaPregunta, "(7) su audio no suena y la nota es la de pregunta")
    f.juanHablo("Está bien")
    revisa(f.respuesta("Perfecto. " + q, evento: 3, ahora: t0.addingTimeInterval(14)) == .repetida, "(7) tras «Está bien», tampoco")
    f.juanHablo("Vale")
    revisa(f.respuesta("Ya llegó lo de Los Cuatro: mañana hay dos reservas en el 1104. " + q, evento: 5, ahora: t0.addingTimeInterval(16)) == nil, "(7) si antes de la pregunta trae algo nuevo (el resultado), suena")
    f.juanHablo("No, mejor dime cuántas reservas hay mañana")
    revisa(f.respuesta("Mañana hay dos. " + q, evento: 4, ahora: t0.addingTimeInterval(20)) == nil, "(7) si Juan contestó algo de verdad, suena (regla 6)")
    var g = FiltroVoz()
    _ = g.respuesta("Gracias. " + q, evento: 1, ahora: t0); g.silencio()
    revisa(g.respuesta("Perfecto. ¿Quieres que le escriba a Recepción ahora?", evento: 2, ahora: t0.addingTimeInterval(8)) == nil, "(7) otra pregunta distinta suena")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
