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
    revisa(f.respuesta(a, evento: 3, ahora: t0.addingTimeInterval(80)) == nil, "pasado el rato vuelve a sonar")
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
    f.juanHablo()
    revisa(f.respuesta(g, evento: 7, ahora: t0.addingTimeInterval(80)) == nil, "si Juan habló, puede volver a decirlo")
    f.silencio()
    revisa(f.respuesta(g, evento: 8, ahora: t0.addingTimeInterval(80 + 301)) == nil, "pasados 5 minutos, sí suena")
}

// MARK: - Normalizar
revisa(FiltroVoz.normalizar("¡Te LEO, Juan!") == "te leo juan", "normaliza sin acentos ni signos")
revisa(FiltroVoz.normalizar("[friendly] Hola, Juan.") == "hola juan", "sin las marcas de tono")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
