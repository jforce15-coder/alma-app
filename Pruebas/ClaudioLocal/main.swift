// Pruebas de Claudio local (Alma/ClaudioLocalReglas.swift; Hub #629).
//   swiftc Alma/AgenteVoz.swift Alma/ClaudioLocalReglas.swift Pruebas/ClaudioLocal/main.swift -o /tmp/claudio-local && /tmp/claudio-local
// Las corre el robot en cada PR (testflight.yml, «Probar Claudio local»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = ClaudioLocalReglas

// Cuándo terminó de hablar Juan
let t0 = Date(timeIntervalSince1970: 1_000)
revisa(!R.termino(texto: "", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(30)), "sin nada dicho no hay frase (aunque pase el tiempo)")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(0.8)), "una pausa cortita no corta a Juan")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(1.8)), "paciente (3-dic): 1,8 s tampoco la corta")
revisa(R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(2.2)), "a la pausa (2,1 s) la frase va")
revisa(!R.termino(texto: "cambia el botón de pagos y", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(3.4)), "si la frase queda colgando («… y») espera más")
revisa(R.termino(texto: "cambia el botón de pagos y", ultimoCambio: t0, empezo: t0, ahora: t0.addingTimeInterval(3.9)), "… pero no para siempre (3,8 s)")
revisa(R.termino(texto: "y esto y lo otro y", ultimoCambio: t0.addingTimeInterval(60), empezo: t0, ahora: t0.addingTimeInterval(60.1)), "con el tope (60 s hablando) la frase va igual")

// Cuándo terminó, por el sonido (Juan, 19-nov-2026: la transcripción tardaba)
let v0 = t0.addingTimeInterval(3)   // Juan calló a los 3 s; el dictado escribió lo último a los 3,5 s
let c0 = t0.addingTimeInterval(3.5)
revisa(R.termino(texto: "cambia el botón de pagos", ultimoCambio: c0, empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(5.1)), "callado 2 s y el texto quieto: la frase va")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: c0, empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(4.8)), "callado 1,8 s todavía no: Juan piensa y Alma no lo corta (antes cortaba a los 0,7 s)")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0.addingTimeInterval(4.4), empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(4.6)), "si el dictado sigue escribiendo, espera")
revisa(!R.termino(texto: "cambia el botón de pagos y", ultimoCambio: c0, empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(6.3)), "frase colgando («… y»): con el sonido también espera más")
revisa(R.termino(texto: "cambia el botón de pagos y", ultimoCambio: c0, empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(6.6)), "… 3,5 s callado y va")
revisa(!R.termino(texto: "cambia el botón", ultimoCambio: c0, empezo: t0.addingTimeInterval(3), ultimaVoz: t0, ahora: t0.addingTimeInterval(3.9)), "un ruido de antes de la frase no cuenta como su voz")
revisa(!R.termino(texto: "cambia el botón", ultimoCambio: c0, empezo: t0, ultimaVoz: nil, ahora: t0.addingTimeInterval(5.4)), "sin voz oída (micrófono bajito) manda la regla del texto")
revisa(R.termino(texto: "cambia el botón", ultimoCambio: c0, empezo: t0, ultimaVoz: nil, ahora: t0.addingTimeInterval(5.7)), "… y con ella la frase va igual")
revisa(!R.termino(texto: "", ultimoCambio: c0, empezo: t0, ultimaVoz: v0, ahora: t0.addingTimeInterval(9)), "sin texto no hay frase, aunque haya sonado algo")

// Paciente (Juan, 26-nov-2026: «interrumpe constantemente y no deja terminar la idea»)
revisa(R.termino(texto: "¿Qué hora es?", ultimoCambio: t0.addingTimeInterval(1.2), empezo: t0, ultimaVoz: t0.addingTimeInterval(1), ahora: t0.addingTimeInterval(2.4)), "una orden corta va rápido (1,3 s callado)")
let larga = "necesito que revises las reservas de Mónaco de diciembre y me digas cuáles"
revisa(R.pausaVoz(para: larga) == R.pausaVozLarga && R.pausaVoz(para: "cambia el botón", hablando: 5) == R.pausaVozLarga, "instrucción larga (10 palabras o 4 s hablando): espera 2,6 s")
revisa(!R.termino(texto: larga, ultimoCambio: t0.addingTimeInterval(6.2), empezo: t0, ultimaVoz: t0.addingTimeInterval(6), ahora: t0.addingTimeInterval(8.4)), "instrucción larga: callado 2,4 s Juan sigue pensando y no lo corta")
revisa(R.termino(texto: larga, ultimoCambio: t0.addingTimeInterval(6.2), empezo: t0, ultimaVoz: t0.addingTimeInterval(6), ahora: t0.addingTimeInterval(8.7)), "… callado 2,7 s sí va")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0.addingTimeInterval(1), empezo: t0, ultimaVoz: t0.addingTimeInterval(3.4), ahora: t0.addingTimeInterval(3.5)), "Juan sigue sonando («eeeh») y el texto quieto ya no la cierra")
revisa(R.termino(texto: "cambia el botón de pagos", ultimoCambio: t0.addingTimeInterval(1), empezo: t0, ultimaVoz: t0.addingTimeInterval(7), ahora: t0.addingTimeInterval(7.1)), "… pero un ruido que no se va (6 s de texto quieto) no la deja abierta para siempre")
revisa(R.colgando("Y luego, este") && R.colgando("Mándale a Pilar, pues") && R.colgando("Revisa también"), "«este», «pues», «también» también dejan la frase abierta")

// Guardia 24-nov-2026: «Necesito que me prepares un borrador para» salió 0,1 s después de que Juan calló
let fa = "Necesito que me prepares un borrador para."
let va = t0.addingTimeInterval(4.9)   // Juan sigue sonando; el dictado no escribe nada nuevo desde los 2,5 s
let ca = t0.addingTimeInterval(2.5)
revisa(R.colgando(fa) && !R.colgando("Necesito que me prepares un borrador para el socio."), "«… para» deja la frase abierta (aunque el dictado le ponga punto)")
revisa(!R.termino(texto: fa, ultimoCambio: ca, empezo: t0, ultimaVoz: va, ahora: t0.addingTimeInterval(5.0)), "frase colgando y Juan sonando: el texto quieto (2,5 s) ya no la cierra")
revisa(R.termino(texto: fa, ultimoCambio: ca, empezo: t0, ultimaVoz: va, ahora: t0.addingTimeInterval(8.45)), "… callado 3,55 s sí va")
revisa(R.termino(texto: fa, ultimoCambio: ca, empezo: t0, ultimaVoz: t0.addingTimeInterval(8.4), ahora: t0.addingTimeInterval(8.5)), "… y con un ruido que no se va, a los 6 s de texto quieto va igual")
revisa(!R.termino(texto: "cambia el botón de pagos", ultimoCambio: ca, empezo: t0, ultimaVoz: va, ahora: t0.addingTimeInterval(5.0)), "una frase completa con Juan sonando tampoco se cierra por el texto quieto")
revisa(R.termino(texto: "cambia el botón de pagos", ultimoCambio: ca, empezo: t0, ultimaVoz: va, ahora: t0.addingTimeInterval(7.6)), "… callado 2,7 s (habló más de 4 s) sí va")
revisa(R.termino(texto: fa, ultimoCambio: t0.addingTimeInterval(59), empezo: t0, ultimaVoz: t0.addingTimeInterval(61), ahora: t0.addingTimeInterval(61.1)), "con el tope (60 s) la frase colgando va igual")
revisa(R.seguir(texto: fa, empezo: t0, ultimaVoz: t0.addingTimeInterval(4.9), ahora: t0.addingTimeInterval(5.0)), "el dictado la cerró solo 0,1 s después de callar: sigue escuchando la misma frase")
revisa(!R.seguir(texto: fa, empezo: t0, ultimaVoz: t0.addingTimeInterval(1.4), ahora: t0.addingTimeInterval(5.0)), "… pero si ya calló 3,6 s, va")
revisa(R.seguir(texto: "cambia el botón de pagos.", empezo: t0, ultimaVoz: t0.addingTimeInterval(4.9), ahora: t0.addingTimeInterval(5.0)), "paciente (26-nov): el dictado cerró solo una frase completa con Juan sonando: también sigue escuchando")
revisa(!R.seguir(texto: "cambia el botón de pagos.", empezo: t0, ultimaVoz: t0.addingTimeInterval(2.9), ahora: t0.addingTimeInterval(5.0)), "… y si calló de verdad (2,1 s), va")
revisa(!R.seguir(texto: "cambia el botón de pagos.", empezo: t0, ultimaVoz: nil, ahora: t0.addingTimeInterval(5.0)) && R.seguir(texto: fa, empezo: t0, ultimaVoz: nil, ahora: t0.addingTimeInterval(5.0)), "sin voz oída, solo sigue la frase colgando")
revisa(!R.seguir(texto: fa, empezo: t0, ultimaVoz: t0.addingTimeInterval(59.9), ahora: t0.addingTimeInterval(60)), "pasado el tope, no se sigue")
revisa(R.maxSeguidas >= 6, "el dictado puede cerrar solo varias veces la misma frase larga sin cortarla")
revisa(R.unir(fa, "Mi socio del 1102") == "Necesito que me prepares un borrador para Mi socio del 1102", "lo nuevo se suma a lo dicho, sin el punto de en medio")
revisa(R.unir("", "hola") == "hola" && R.unir("hola", "") == "hola", "sin nada antes o sin nada nuevo, queda lo que hay")

// El dictado que vuelve a empezar tras una pausa (Juan, 4-dic-2026: de ~25 s hablados llegaron 13 palabras, solo el final)
let largo = "Necesito que revises la limpieza de hoy en el edificio de la zona diez"
revisa(R.esReinicio(anterior: largo, nuevo: "Pieza o si"), "tras la pausa el dictado empezó de cero con algo mucho más corto: es un reinicio")
var conf = R.acumular(confirmado: "", anterior: largo, nuevo: "Pieza o si")
let juntoReinicio = R.unir(conf, "Pieza o si hay alguien que la tenía programada y no la hizo")
revisa(juntoReinicio.hasPrefix("Necesito que revises") && juntoReinicio.hasSuffix("y no la hizo"), "lo de antes se queda y se le suma lo nuevo (no llega solo el final)")
conf = R.acumular(confirmado: conf, anterior: "Pieza o si", nuevo: "Pieza o si hay alguien")
revisa(conf == largo, "lo que sigue creciendo en el mismo tramo no se vuelve a sumar")
revisa(!R.esReinicio(anterior: "necesito que revises la", nuevo: "Necesito que revises la limpieza"), "el texto que crece no es reinicio")
revisa(!R.esReinicio(anterior: "ola alma revisa", nuevo: "Hola, Alma, revisa"), "una corrección del dictado (del mismo largo) no es reinicio")
revisa(!R.esReinicio(anterior: "cambia el botón de pagos por favor", nuevo: "cambia"), "si empieza igual, no es reinicio aunque sea corto")
revisa(R.esReinicio(anterior: "revisa la reserva de hoy", nuevo: "y si pidió early", tramoCerrado: true), "iOS marcó el fin del tramo y lo nuevo empieza distinto: reinicio aunque no sea más corto")
revisa(!R.esReinicio(anterior: "", nuevo: "hola") && !R.esReinicio(anterior: "hola", nuevo: ""), "sin texto antes o después, nada")

// Lo que manda la app no se junta con lo que Juan siga diciendo
revisa(R.deJuan("revisa por favor si los huéspedes de hoy"), "lo que dijo Juan (el pedido del «Alma, …») es suyo")
revisa(!R.deJuan("(Terminé de hablar. Responde ahora, breve)") && !R.deJuan("(Aviso de la app, no lo dije yo: …)") && !R.deJuan("  "), "lo que arma la app, no")
revisa(R.esVoz(rms: 0.08, piso: 0.01) && !R.esVoz(rms: 0.015, piso: 0.002), "la voz limpia (0,08) es voz; un susurro de ruido no")
revisa(!R.esVoz(rms: 0.05, piso: 0.02), "en un lugar ruidoso hace falta más que el ruido de fondo")
var pz: Float = 0.01
for _ in 0..<100 { pz = R.piso(pz, rms: 0.08) }
revisa(pz < 0.03, "una voz larga no se vuelve ruido de fondo (el piso sube despacio)")
for _ in 0..<40 { pz = R.piso(pz, rms: 0.001) }
revisa(pz < 0.002, "en el silencio el piso baja rápido")

// Lo que se manda al Hub
var h: [R.Turno] = []
for i in 0..<20 { h = R.sumar(h, .init(deClaudio: i % 2 == 1, texto: "frase \(i)")) }
revisa(h.count == R.maxTurnos && h.last?.texto == "frase 19", "la conversación que va al Hub es corta (las últimas 14)")
revisa(R.sumar(h, .init(deClaudio: false, texto: "   ")).count == h.count, "lo vacío no se suma")
revisa(R.sumar([], .init(deClaudio: false, texto: String(repeating: "a", count: 2000))).first?.texto.count == R.maxLetras, "cada frase va corta (600 letras)")
let p = R.pedido(token: "t", sesion: "s", conv: "conv_local_ab12", texto: "  hola  ", historial: [.init(deClaudio: true, texto: "Hola, Juan")])
let hist = p["historial"] as? [[String: String]] ?? []
revisa(p["action"] as? String == "claudioLocal" && p["session"] as? String == "s" && p["conv_id"] as? String == "conv_local_ab12" && p["texto"] as? String == "hola", "se pide con claudioLocal, la sesión y la conversación local")
revisa(hist.count == 1 && hist[0]["de"] == "claudio" && hist[0]["texto"] == "Hola, Juan", "lo dicho va con quién lo dijo")

// La respuesta del Hub
let r1 = R.respuesta(["ok": true, "hablar": "Listo, te paso con Alma.", "volver": true, "herramientas": ["claudio_pedido", "otra"]])
revisa(r1.hablar == "Listo, te paso con Alma." && r1.volver && r1.herramientas == ["claudio_pedido"], "dice la frase, vuelve con Alma y avisa las herramientas de Claudio (para su panel)")
revisa(R.respuesta(nil).hablar == R.repite && !R.respuesta(nil).volver, "sin respuesta del Hub: una frase, nunca en silencio")
revisa(R.respuesta(["ok": true, "hablar": "  "]).hablar == R.repite, "con la frase vacía, también")

// La misma voz de ElevenLabs (Hub #636)
let pcm = Data((0..<40001).map { UInt8($0 % 256) })   // 1,25 s a 16 kHz y un byte suelto
let ra = R.respuesta(["ok": true, "hablar": "Ya quedó.", "audio": pcm.base64EncodedString(), "hz": 16000])
revisa(ra.audio?.count == 40000, "la frase llega con su voz de ElevenLabs (sin el byte suelto)")
revisa(R.respuesta(["ok": true, "hablar": "Ya quedó.", "audio": pcm.base64EncodedString(), "hz": 22050]).audio == nil, "otro formato: con la voz del iPhone")
revisa(R.respuesta(["ok": true, "hablar": "Ya quedó.", "audio": "%%%", "hz": 16000]).audio == nil && R.respuesta(["ok": true, "hablar": "Ya quedó."]).audio == nil, "audio roto o sin audio: con la voz del iPhone")
revisa(R.respuesta(["ok": true, "hablar": " ", "audio": pcm.base64EncodedString(), "hz": 16000]).audio == nil, "sin frase, «¿me lo repites?» no lleva un audio que no es suyo")
let tz = R.trozos(ra.audio!)
revisa(tz.count == 5 && tz.allSatisfy { $0.count == 8000 } && tz.reduce(into: Data(), { $0.append($1) }) == ra.audio!, "suena en trozos de un cuarto de segundo, completo y en orden")
revisa(abs(R.duracion(ra.audio!) - 1.25) < 0.001, "y sabe cuánto suena (para volver a escuchar al terminar)")
revisa(R.audio(["audio": pcm.base64EncodedString(), "hz": 16000, "genero": "hombre"])?.count == 40000, "el saludo (voz_local.audio) también con su voz")

// Lo que dice la voz del iPhone
let d = R.paraDecir("[warm] **Listo**, quedó pedido. https://github.com/x\n- uno")
revisa(d == "Listo, quedó pedido. uno", "sin etiquetas de emoción, markdown, enlaces ni viñetas: «\(d)»")

// Los ajustes de la voz (del Hub)
let a0 = R.Ajustes(nil)
revisa(a0.hombre && a0.idiomas.first == "es-MX" && a0.tono == 1 && a0.velocidad == 0.5, "de fábrica: hombre, México primero, con su tono natural (Hub #687)")
let a1 = R.Ajustes(["velocidad": 3, "tono": 0.85, "idiomas": ["es-ES", "en-US"], "genero": "mujer"])
revisa(a1.velocidad == 0.65 && a1.tono == 0.85 && a1.idiomas == ["es-ES"] && !a1.hombre, "los del Hub, con límites y solo español")

// La voz que más se parece a Claudio
let voces = [R.Voz(id: "paulina", idioma: "es-MX", hombre: false, calidad: 0, rara: false),
             R.Voz(id: "juan-normal", idioma: "es-MX", hombre: true, calidad: 2, rara: false),
             R.Voz(id: "juan-mejorada", idioma: "es-MX", hombre: true, calidad: 1, rara: false),
             R.Voz(id: "jorge-premium", idioma: "es-ES", hombre: true, calidad: 0, rara: false),
             R.Voz(id: "robot", idioma: "es-MX", hombre: true, calidad: 0, rara: true),
             R.Voz(id: "fred", idioma: "en-US", hombre: true, calidad: 0, rara: false)]
revisa(R.elegir(voces, a0)?.id == "juan-mejorada", "de hombre, de México y la mejor calidad (nunca una de novedad)")
revisa(R.elegir(voces.filter { $0.id != "juan-normal" && $0.id != "juan-mejorada" }, a0)?.id == "jorge-premium", "sin una de hombre de México, la de España")
revisa(R.elegir([voces[0]], a0)?.id == "paulina", "sin ninguna de hombre en español, la mejor en español (mejor una voz que ninguna)")
revisa(R.elegir([voces[5]], a0) == nil, "en inglés, ninguna")
revisa(R.elegir([voces[1], R.Voz(id: "jorge-mejorada", idioma: "es-ES", hombre: true, calidad: 1, rara: false)], a0)?.id == "jorge-mejorada",
       "una mejorada de España antes que una normal (compacta, robótica) de México (Hub #687)")
revisa(R.elegir([voces[1]], a0)?.id == "juan-normal", "si solo hay una normal, esa (mejor una voz que ninguna)")

// Que suene natural (Hub #687): la voz del iPhone a 24 kHz; la de ElevenLabs del Hub sigue a 16 kHz
revisa(R.hzSalida(nil) == 24000 && R.hzSalida(["motor": "iphone"]) == 24000, "la voz del iPhone sale a 24 kHz, no aplanada a 16 kHz")
revisa(R.hzSalida(["motor": "elevenlabs"]) == 16000, "con la voz de ElevenLabs del Hub, 16 kHz (su formato)")

// Voz local fluida (24-nov-2026): sin tecleo; el fin de la frase espera poco el texto final
revisa(R.esperaFinal <= 0.4 && R.pausaVozCorta <= 1.4 && R.pausaVoz >= 1.9 && R.pausaVozLarga >= 2.5 && R.pausaColgandoMax > R.pausaVozColgando, "Juan piensa entre ideas sin que Alma lo corte (2 s; 2,6 s en instrucciones largas) y una orden corta va en ~1,7 s")
revisa(R.tiempos(total: 4.2, ["ms_ia": 1500, "ms_voz": 900]) == "Claudio local contestó en 4.2 s (IA 1.5 s · voz 0.9 s · lo demás 1.8 s)", "el registro dice dónde se va el tiempo")
revisa(R.tiempos(total: 3, nil) == "Claudio local contestó en 3.0 s", "sin los tiempos del Hub, solo el total")

// Solo voz local (Juan, 19-nov-2026): sin Claudio local no se abre su agente de ElevenLabs; Alma dice qué falta
revisa(R.falta(local: true, conv: "conv_local_x", permiso: true, disponible: true) == nil, "todo listo: Claudio local")
revisa(R.falta(local: false, conv: nil, permiso: true, disponible: true)?.contains("CLAUDIO_LOCAL") == true, "CLAUDIO_LOCAL = 0: no se abre ElevenLabs, dice qué falta")
revisa(R.falta(local: true, conv: "conv_otra", permiso: true, disponible: true) != nil, "una conversación que no es local tampoco")
revisa(R.falta(local: true, conv: "conv_local_x", permiso: false, disponible: true)?.contains("permiso del dictado") == true, "sin permiso del dictado: lo dice")
revisa(R.falta(local: true, conv: "conv_local_x", permiso: true, disponible: false)?.contains("no está disponible") == true, "dictado no disponible: lo dice")

// El texto sale con la voz (Juan, 4-dic-2026: «sí se mira el texto que ella pone, pero no se puede escuchar»)
revisa(!R.textoAlMomento(conVoz: true, audioListo: false), "voz local o híbrida armándose (Kokoro): el texto espera su primer sonido")
revisa(R.textoAlMomento(conVoz: true, audioListo: true), "la frase ya trae la voz de Alma del Hub: el texto sale ya (suena enseguida)")
revisa(R.textoAlMomento(conVoz: false, audioListo: false), "solo texto: Juan lee, el texto no espera a una voz que no se oye")
var tp = R.TextoPendiente()
revisa(tp.soltar() == nil, "sin frase pendiente no sale nada")
tp.guardar("Hola, Juan.")
revisa(tp.soltar() == "Hola, Juan." && tp.soltar() == nil, "sale con el primer trozo de voz y una sola vez (los demás trozos no la repiten)")
tp.guardar("Una frase que no sonó."); tp.guardar("La que sí suena.")
revisa(tp.soltar() == "La que sí suena.", "una frase nueva reemplaza a la que no llegó a sonar: lo que no sonó no se ve")

// Guardia 11-dic-2026 (Hub #1543): el cierre de Claudio local va a la traza, sin textos
let rf = R.registroFin(token: "t", sesion: "s", segundos: 99999, turnos: 7, motivo: "")
revisa(rf["evento"] as? String == "claudio_fin" && rf["action"] as? String == "vozLocal" && rf["seg"] as? Int == 14400 && rf["turnos"] as? Int == 7, "el cierre de Claudio va como claudio_fin, con los segundos acotados (99999 → 14400)")
revisa(R.registroFin(token: "t", sesion: "s", segundos: -3, turnos: 9000, motivo: "")["seg"] as? Int == 0 && R.registroFin(token: "t", sesion: "s", segundos: 1, turnos: 9000, motivo: "")["turnos"] as? Int == 500, "segundos negativos → 0 y turnos con tope (500)")
revisa(rf["texto"] == nil && rf["historial"] == nil, "el cierre no lleva textos de la plática")
// Lo dicho mientras cambia a Claudio: su primer turno
revisa(AgenteVoz.dichoAlCambiar(["", "…", "abre la navegación"]) == "abre la navegación", "lo dicho al cambiar: sin lo vacío ni lo que no tiene letras")
revisa(AgenteVoz.dichoAlCambiar([]) == nil && AgenteVoz.dichoAlCambiar([" ", "..."]) == nil, "sin nada dicho, no hay turno pendiente")
revisa(AgenteVoz.dichoAlCambiar(["abre la navegación", " al taller "]) == "abre la navegación al taller", "dos frases van unidas")
revisa(AgenteVoz.dichoAlCambiar([String(repeating: "a", count: 900)])?.count == 400, "con tope de 400 caracteres")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien: Claudio local.")
