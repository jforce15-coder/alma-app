// Pruebas de la voz local fluida y Duplex A (Alma/VozFluidaReglas.swift; Juan, 24-nov-2026).
//   swiftc Alma/VozFluidaReglas.swift Pruebas/VozFluida/main.swift -o /tmp/voz-fluida && /tmp/voz-fluida
// Las corre el robot en cada PR (testflight.yml, «Probar la voz local fluida»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = VozFluidaReglas
let t0 = Date(timeIntervalSince1970: 50_000)
func en(_ s: Double) -> Date { t0.addingTimeInterval(s) }

// La frase de espera (espaciada, con el tecleo)
revisa(!F.tocaEspera(desde: t0, ahora: en(3.5), dichas: 0), "antes de 4 s, ninguna frase (suena el tecleo)")
revisa(F.tocaEspera(desde: t0, ahora: en(4), dichas: 0), "a los 4 s, una frase de espera")
revisa(!F.tocaEspera(desde: t0, ahora: en(7.5), dichas: 1) && F.tocaEspera(desde: t0, ahora: en(8), dichas: 1), "la segunda, a los 8 s")
revisa(!F.tocaEspera(desde: t0, ahora: en(11.5), dichas: 2) && F.tocaEspera(desde: t0, ahora: en(12), dichas: 2), "la tercera (el aviso honesto), a los 12 s: antes de que Juan cuelgue (4-dic-2026)")
revisa(!F.tocaEspera(desde: t0, ahora: en(9), dichas: 2, ultima: en(7)) && !F.tocaEspera(desde: t0, ahora: en(10), dichas: 1, ultima: en(7)) && F.tocaEspera(desde: t0, ahora: en(10.5), dichas: 1, ultima: en(7)), "ninguna a menos de 3,5 s de la anterior (el puente del Hub cuenta)")
revisa(F.tocaEspera(desde: t0, ahora: en(12), dichas: 2, ultima: en(7)), "4-dic: «Ahorita te digo» (4 s) y el puente (7 s): el aviso suena a los 12 s, no a los 18")
revisa(F.frasesAviso.contains(F.fraseEspera(dichas: 2, anterior: nil, semilla: 3)), "la tercera avisa que sigue en eso")
revisa(!F.tocaEspera(desde: t0, ahora: en(60), dichas: 3), "como mucho tres por turno")
revisa(F.esperaRapida >= 7 && F.esperaRapida <= 9 && F.esperaCompleto >= 60, "la rápida espera ~8 s y pasa a la secretaria (guardia 25-nov-2026); la secretaria hasta 90 s")

// El tecleo vuelve (Juan, 24-nov-2026: «el tap tap sí me gustaba»)
revisa(!F.tocaTecleo(encendido: true, pensando: true, desde: t0, ahora: en(0.5), almaHablaHasta: nil), "el tecleo no empieza enseguida")
revisa(F.tocaTecleo(encendido: true, pensando: true, trabajando: true, desde: t0, ahora: en(0.85), almaHablaHasta: nil), "trabajando (la secretaria), empieza ~0,8 s después de que Juan calla")
revisa(!F.tocaTecleo(encendido: true, pensando: true, desde: t0, ahora: en(2.5), almaHablaHasta: nil), "10-dic: en la plática normal (respuesta rápida) no hay tecleo")
revisa(F.tocaTecleo(encendido: true, pensando: true, desde: t0, ahora: en(3.1), almaHablaHasta: nil), "si no se sabe y tarda más de 3 s, suena")
revisa(F.tecleoSinSaber >= 2.5 && F.tecleoSinSaber <= 4, "el umbral sin saber queda entre 2,5 y 4 s")
revisa(!F.tocaTecleo(encendido: false, pensando: true, desde: t0, ahora: en(3), almaHablaHasta: nil), "con el interruptor apagado, nunca")
revisa(!F.tocaTecleo(encendido: true, pensando: false, desde: t0, ahora: en(3), almaHablaHasta: nil), "al llegar la respuesta (ya no piensa), para")
revisa(!F.tocaTecleo(encendido: true, pensando: true, desde: t0, ahora: en(5), almaHablaHasta: en(6)) && F.tocaTecleo(encendido: true, pensando: true, desde: t0, ahora: en(6.1), almaHablaHasta: en(6)),
       "calla mientras suena una frase de espera y sigue después")
let tq = F.tecleo(semilla: 7, hz: 24000)
var mq = [Int16](repeating: 0, count: tq.count / 2); _ = mq.withUnsafeMutableBytes { tq.copyBytes(to: $0) }
revisa(tq.count == Int(F.tecleoTrozo * 24000) * 2 && mq.contains { $0 != 0 } && mq.allSatisfy { abs(Int($0)) <= 3300 }, "un trozo de tecleo: clics suaves (≤ 10 % del volumen)")
revisa(F.tecleo(semilla: 7, hz: 24000) == tq && F.tecleo(semilla: 8, hz: 24000) != tq, "misma semilla, mismo trozo; otra, otro ritmo")
revisa(F.tecleoTrozo <= F.tecleoCada, "los trozos no se amontonan (la cola no crece)")

// En pantalla
revisa(F.pantalla(pensando: true, desde: t0, ahora: en(1)) == .pensando && F.pantalla(pensando: true, desde: t0, ahora: en(8)) == .sigue && F.pantalla(pensando: false, desde: t0, ahora: en(9)) == nil,
       "«Pensando…» y, pasados 8 s, «Sigo en eso…»; al contestar, nada")
var anterior: String? = nil, seguidas = 0
for i in 0..<60 {
    let f = F.fraseEspera(dichas: i % 2, anterior: anterior, semilla: i / 3)
    if f == anterior { seguidas += 1 }
    anterior = f
}
revisa(seguidas == 0, "nunca la misma frase de espera dos veces seguidas")
revisa(F.fraseEspera(dichas: 0, anterior: nil, semilla: -7).count > 0, "una semilla negativa no rompe nada")
let todas = F.frasesEspera + F.frasesSigue

// Variedad y una sola voz (Juan, 2-dic-2026: «no suenan con la misma voz… agregar más variedad»)
revisa(F.frasesEspera.count >= 5 && F.frasesSigue.count >= 5 && F.frasesAviso.count >= 5, "al menos cinco por intención (espera, sigue, aviso)")
revisa(Set(F.todasLasEsperas).count == F.todasLasEsperas.count, "ninguna repetida entre listas")
revisa(F.todasLasEsperas.count + 8 <= 25, "caben con los puentes en un solo pedido de frases de la voz híbrida (24 como mucho, contando la repetida)")
revisa(F.frasesAviso.allSatisfy { f in let x = f.lowercased(); return x.contains("te aviso") || x.contains("te cuento") || x.contains("te digo") },
       "cada aviso dice que avisará en cuanto lo tenga")
revisa(F.frasesAviso.allSatisfy { f in let x = f.lowercased(); return !x.contains("listo") && !x.contains("aquí sigo") && f.split(separator: " ").count <= 10 }, "los avisos: cortos, sin «listo» ni «aquí sigo»")
var rec: [String] = [], avisos: [String] = []
for i in 0..<10 {
    if let f = F.elegirEspera(dichas: 2, recientes: rec, semilla: i * 7) { avisos.append(f); rec = F.recordar(rec, f) }
}
revisa(avisos.count == 10 && zip(avisos, avisos.dropFirst()).allSatisfy { $0 != $1 }, "el aviso nunca sale igual dos veces seguidas")
revisa(Set(avisos.prefix(4)).count == 4, "ni una de las últimas cuatro: van rotando")
revisa(F.recordar(["a", "b", "c", "d"], "e") == ["b", "c", "d", "e"] && F.recordar(["a", "b"], "a") == ["b", "a"], "se recuerdan las últimas cuatro, sin repetir")
revisa(F.elegirEspera(dichas: 1, recientes: F.frasesSigue, semilla: 0) != F.frasesSigue.last, "si todas son recientes, al menos no la última")
let soloUna = F.elegirEspera(dichas: 0, recientes: [], semilla: 5, vale: { $0 == "Un momento." })
revisa(soloUna == "Un momento.", "en la híbrida, solo las que ya tienen la voz de Alma guardada")
revisa(F.elegirEspera(dichas: 2, recientes: [], semilla: 1, vale: { _ in false }) == nil, "si ninguna está guardada con su voz, ninguna (sigue el tecleo)")
revisa(F.vozEspera(hibrida: true, guardada: true) == .guardada, "híbrida con su audio guardado: la voz de Alma")
revisa(F.vozEspera(hibrida: true, guardada: false) == .nada, "híbrida sin audio: no la dice otra voz («Sigo en eso, te aviso» con la voz local sonaba extraño)")
revisa(F.vozEspera(hibrida: false, guardada: false) == .local && F.vozEspera(hibrida: false, guardada: true) == .local, "sin la híbrida, la voz local: la misma de sus respuestas")
revisa(todas.allSatisfy { $0.split(separator: " ").count <= 4 }, "frases de espera cortas")
revisa(todas.allSatisfy { f in let x = f.lowercased(); return !x.contains("listo") && !x.contains("voz local") && !x.contains("crédito") && !x.contains("elevenlabs") }, "sin «listo» (no está hecho) y sin hablar de la voz ni de créditos")

// La respuesta rápida del Hub
let p = F.pedidoRapido(token: "t", sesion: "s", texto: "  ¿Quién llega hoy? ")
revisa(p["action"] as? String == "calleRapida" && p["texto"] as? String == "¿Quién llega hoy?" && p["especulativo"] == nil, "pide calleRapida con la frase")
revisa(p["guardar_aparte"] as? Bool == true, "pide que el Hub no escriba antes de contestar (la app guarda después)")
let pe = F.pedidoRapido(token: "t", sesion: "s", texto: "x", especulativo: true)
revisa(pe["especulativo"] as? Bool == true && pe["guardar_aparte"] == nil, "en especulativo lo dice (y no hay nada que guardar)")
revisa(F.rapida(["ok": true, "hablar": "Bien.", "por_guardar": true])?.porGuardar == true && F.rapida(["ok": true, "hablar": "Bien."])?.porGuardar == false, "si el Hub no la guardó, la app la manda guardar")
let g = F.pedidoGuardar(token: "t", sesion: "s", texto: "a", hablar: "b")
revisa((g["guardar"] as? [String: String])?["hablar"] == "b", "lo pensado antes que se usó se guarda en el chat")
revisa(F.rapida(["ok": true, "hablar": "Llegan dos.", "ms": ["via": "rapida"]]) == F.Rapida(hablar: "Llegan dos.", pasar: false, puente: "", via: "rapida"), "contesta: se dice")
let pcmH = Data([1, 0, 2, 0]).base64EncodedString()
revisa(F.rapida(["ok": true, "hablar": "Llegan dos.", "audio": pcmH, "hz": 24000])?.audio == Data([1, 0, 2, 0]) && F.rapida(["ok": true, "hablar": "Llegan dos.", "audio": pcmH, "hz": 16000])?.audio == nil, "voz híbrida: la respuesta trae la voz de Alma (24 kHz); otro formato, sin audio")
revisa(F.rapida(["ok": true, "pasar": true, "puente": "Claro, ya lo hago."])?.pasar == true, "pasa: con su puente")
revisa(F.rapida(["ok": false, "error": "accion"]) == nil && F.rapida(nil) == nil && F.rapida(["ok": true, "hablar": " "]) == nil, "un Hub viejo, un error o sin frase: la acción calle de siempre")

// Duplex A · pensar antes
revisa(!F.especular(texto: "quién llega", ultimoCambio: t0, ahora: en(1), yaPedido: nil), "con menos de 3 palabras no se piensa antes")
revisa(!F.especular(texto: "quién llega hoy", ultimoCambio: t0, ahora: en(0.2), yaPedido: nil), "con el texto todavía cambiando, no")
revisa(F.especular(texto: "quién llega hoy", ultimoCambio: t0, ahora: en(0.45), yaPedido: nil), "con el texto quieto 0,4 s, sí")
revisa(!F.especular(texto: "Quién llega hoy", ultimoCambio: t0, ahora: en(2), yaPedido: "¿quién llega hoy?"), "una vez por texto")
revisa(F.coincide("quien llega hoy", "¿Quién llega hoy?"), "el final con signos y acentos coincide: se usa lo pensado")
revisa(!F.coincide("quien llega hoy", "¿Quién llega hoy a la 301?"), "si el final cambió, lo pensado se tira")
revisa(!F.coincide(nil, "hola") && !F.coincide("", ""), "sin nada pensado, nada")

// Duplex A · interrumpir (eco vs voz real)
let diciendo = "Hoy llegan dos huéspedes al 301 y uno al 1104."
revisa(F.interrumpe(vozSeguida: 0.4, parcial: "espera espera", diciendo: diciendo), "Juan dice «espera, espera» encima: se calla")
revisa(!F.interrumpe(vozSeguida: 0.4, parcial: "llegan dos huéspedes", diciendo: diciendo), "el dictado oyó su propio eco: no se calla")
revisa(!F.interrumpe(vozSeguida: 0.1, parcial: "espera espera", diciendo: diciendo), "un ruido corto no la corta")
revisa(!F.interrumpe(vozSeguida: 0.6, parcial: "eh", diciendo: diciendo), "una sola palabra (tos, «eh») no la corta")
revisa(F.interrumpe(vozSeguida: 0.3, parcial: "no no al 301 no", diciendo: diciendo), "palabras suyas mezcladas con una de ella: es Juan")
revisa(abs(F.vozSeguida(0.2, esVoz: true, dt: 0.1, silencio: 0) - 0.3) < 1e-9 && F.vozSeguida(0.3, esVoz: false, dt: 0.1, silencio: 0.1) == 0.3 && F.vozSeguida(0.3, esVoz: false, dt: 0.1, silencio: 0.3) == 0,
       "la voz seguida aguanta un silencio corto y se reinicia con uno largo")

// Paciente (Juan, 4-dic-2026: «Alma empieza el tapping o la voz mientras yo estoy a media instrucción»)
revisa(F.retoma(vozSeguida: 0.4, parcial: "si pidieron early check-in", diciendo: "Dame un segundo.", desdeQueCallo: 3), "Alma piensa y Juan sigue hablando: deja de trabajar y lo escucha")
revisa(!F.retoma(vozSeguida: 0.4, parcial: "dame un segundo", diciendo: "Dame un segundo.", desdeQueCallo: 4), "el eco de su propia frase de espera no cuenta")
revisa(!F.retoma(vozSeguida: 0.1, parcial: "si pidieron early", diciendo: "", desdeQueCallo: 3) && !F.retoma(vozSeguida: 0.5, parcial: "eh", diciendo: "", desdeQueCallo: 3), "un ruido corto o una sola palabra (tos, «eh») no la detienen")
revisa(!F.retoma(vozSeguida: 0.5, parcial: "y la otra reunión es mañana", diciendo: "", desdeQueCallo: 15), "pasada la ventana (otros hablan en la reunión), sigue con lo que pensaba")
revisa(!F.tocaTecleo(encendido: true, pensando: true, trabajando: true, desde: t0, ahora: en(3), almaHablaHasta: nil, juanVoz: en(2.7)), "el tecleo no suena mientras se oye a Juan")
revisa(F.tocaTecleo(encendido: true, pensando: true, trabajando: true, desde: t0, ahora: en(3), almaHablaHasta: nil, juanVoz: en(2.3)), "… y vuelve cuando calla")
revisa(!F.tocaEspera(desde: t0, ahora: en(4.2), dichas: 0, juanVoz: en(4)) && F.tocaEspera(desde: t0, ahora: en(4.2), dichas: 0, juanVoz: en(3)), "la frase de espera tampoco empieza encima de su voz")

// El tiempo de cada tramo
var tr = F.Tramos(); tr.dictado = 0.4; tr.rapida = 1.2; tr.sintesis = 0.3; tr.total = 1.9; tr.via = "rapida"
revisa(F.enMeta(tr) && F.linea(tr).contains("primera palabra 1.9 s") && !F.linea(tr).contains("sobre la meta"), "pregunta simple: primera palabra en 1,9 s, en la meta")
var tc = tr; tc.completo = 9; tc.total = 10.6
revisa(!F.enMeta(tc) && F.linea(tc).contains("sobre la meta"), "con la secretaria en 10,6 s: sobre la meta (4 s)")
let rg = F.registro(token: "t", sesion: "s", modo: "llamada", tr)
let trg = rg["tramos"] as? [String: Any] ?? [:]
revisa(rg["action"] as? String == "vozLocal" && rg["evento"] as? String == "turno" && trg["total"] as? Double == 1.9 && trg["via"] as? String == "rapida" && rg["texto"] == nil,
       "al Hub van solo los números de cada tramo, sin la plática")

// La secretaria en paralelo y la llegada al Hub (Hub vozparalelo.js; guardia 26-nov-2026)
revisa(F.paraleloDe(["paralelo": 1]) == true && F.paraleloDe(["paralelo": 0]) == false && F.paraleloDe(["ok": true]) == nil && F.paraleloDe(nil) == nil, "el Hub dice si se pide en paralelo (sin decirlo, queda lo que había)")
revisa(F.usaParalelo(hubDijo: true, yaPensada: false) && !F.usaParalelo(hubDijo: nil, yaPensada: false) && !F.usaParalelo(hubDijo: false, yaPensada: false) && !F.usaParalelo(hubDijo: true, yaPensada: true),
       "en paralelo solo si el Hub lo dijo y no hay ya una respuesta pensada antes (un Hub viejo: en serie)")
let tn = F.turnoNuevo(), tn2 = F.turnoNuevo()
revisa(tn.count == 16 && tn != tn2 && tn.allSatisfy { $0.isLetter || $0.isNumber }, "cada turno tiene su id al azar (16 letras y números)")
revisa(F.pedidoRapido(token: "t", sesion: "s", texto: "x", turno: tn)["turno"] as? String == tn && F.pedidoRapido(token: "t", sesion: "s", texto: "x", especulativo: true, turno: tn)["turno"] == nil,
       "la rápida lleva el turno (lo especulativo no)")
revisa(F.enParalelo(["action": "calle"], turno: tn)["en_paralelo"] as? String == tn && F.enParalelo(["action": "calle"], turno: "")["en_paralelo"] == nil, "la secretaria en paralelo lleva el mismo turno")
let sn = F.pedidoSenal(token: "t", sesion: "s", turno: tn, contesto: false, yaRapida: "chico: no supo"), snS = sn["senal"] as? [String: Any]
revisa(sn["action"] as? String == "calleRapida" && snS?["turno"] as? String == tn && snS?["que"] as? String == "pasa" && snS?["ya_rapida"] as? String == "chico: no supo", "la señal dice el turno, el veredicto y lo que ya probó el Hub chico")
revisa((F.pedidoSenal(token: "t", sesion: "s", turno: tn, contesto: true)["senal"] as? [String: Any])?["que"] as? String == "contesto", "la señal de «ya contestó»")
revisa(F.pedidoGuardar(token: "t", sesion: "s", texto: "a", hablar: "b", turno: tn)["turno"] as? String == tn && F.pedidoGuardar(token: "t", sesion: "s", texto: "a", hablar: "b")["turno"] == nil, "guardar con turno también avisa que contestó")
revisa(F.omitido(["ok": true, "omitido": true]) && !F.omitido(["ok": true, "hablar": "Listo."]) && !F.omitido(nil), "la secretaria que se fue sin hacer nada se reconoce")
let ce = F.conEnvio(["action": "calle"], ahora: Date(timeIntervalSince1970: 1_800_000_000.25))
revisa((ce["t_envio"] as? Int64) == 1_800_000_000_250, "cada pedido lleva la hora en que sale (t_envio, ms)")
let hm = F.hubMs(["ms": ["llega": 3100, "total": 3400]])
revisa(hm.llega == 3.1 && hm.hub == 3.4 && F.hubMs(nil).llega == nil, "del Hub: lo que tardó en llegar y lo de dentro, en segundos")
revisa(F.rapida(["ok": true, "hablar": "Bien.", "ms": ["llega": 2900, "total": 1200]])?.llega == 2.9 && F.rapida(["ok": true, "pasar": true, "puente": "Ya.", "ms": ["total": 3400]])?.hub == 3.4, "la rápida trae su llegada y lo de dentro del Hub")
var tp = F.Tramos(); tp.rapida = 10.2; tp.rapidaLlega = 3.1; tp.rapidaHub = 3.4; tp.completo = 10.5; tp.completoLlega = 2.9; tp.completoHub = 7.5; tp.paralelo = true; tp.total = 12
let lp = F.linea(tp)
revisa(lp.contains("Hub rápido 10.2 s (llega 3.1 · Hub 3.4)") && lp.contains("Hub completo 10.5 s (llega 2.9 · Hub 7.5) en paralelo"), "la línea del turno dice la llegada y lo de dentro del Hub")
let rp = (F.registro(token: "t", sesion: "s", modo: "conferencia", tp)["tramos"] as? [String: Any]) ?? [:]
revisa(rp["rapida_llega"] as? Double == 3.1 && rp["completo_hub"] as? Double == 7.5 && rp["paralelo"] as? Bool == true, "y van al Hub en el turno (vozLocal)")

// GIF de la emoción (Hub gif.js; Juan, 5-dic-2026): la respuesta rápida y la secretaria lo traen a veces
revisa(F.gif(["ok": true, "gif": ["emocion": "celebracion", "idea": "slow clap applause"]]) == F.Gif(idea: "slow clap applause", emocion: "celebracion"), "gif: la emoción y su idea")
revisa(F.rapida(["ok": true, "hablar": "¡Felicidades!", "gif": ["emocion": "celebracion", "idea": "celebration"]])?.gif == F.Gif(idea: "celebration", emocion: "celebracion"), "la respuesta rápida lleva su gif para decirlo junto")
revisa(F.rapida(["ok": true, "hablar": "Llegan dos."])?.gif == nil && F.gif(nil) == nil && F.gif(["ok": true]) == nil, "sin gif (un Hub viejo o sin emoción): nada")
revisa(F.gif(["gif": ["emocion": "<b>", "idea": "x y"]]) == nil && F.gif(["gif": ["emocion": "alegria", "idea": "x"]]) == nil && F.gif(["gif": "happy"]) == nil, "un gif raro no pasa")
revisa(F.rapida(["ok": true, "pasar": true, "puente": "Claro.", "gif": ["emocion": "alegria", "idea": "big smile"]])?.gif == nil, "si pasa a la secretaria, su gif no se dice con el puente")
// Pausa natural (lecciones de PersonaPlex; Juan, 5-dic-2026: «agregar pausas de forma natural… mejor que lo de NVIDIA»)
let pisos = (0..<14).map { F.piso(semilla: $0) }
revisa(pisos.allSatisfy { $0 >= 0.35 - 1e-9 && $0 <= 0.65 + 1e-9 } && Set(pisos.map { Int(($0 * 100).rounded()) }).count >= 5, "el piso humano: entre 0,35 y 0,65 s, no siempre igual")
revisa(zip(pisos, pisos.dropFirst()).allSatisfy { abs($0 - $1) > 1e-9 }, "semillas seguidas, pisos distintos (varía de un turno a otro)")
revisa(F.piso(semilla: -3) >= 0.35 && F.piso(semilla: -3) <= 0.65, "una semilla negativa no rompe el piso")
revisa(abs(F.esperaNatural(desdeQueCallo: 0.1, semilla: 3) - (F.piso(semilla: 3) - 0.1)) < 1e-9, "respuesta lista a los 0,1 s: espera hasta el piso (no contesta al instante, como la demo de NVIDIA)")
revisa(F.esperaNatural(desdeQueCallo: 5.1, semilla: 3) == 0, "lo medido el 4-dic (5,1 s o más): no se agrega nada")
revisa(F.esperaNatural(desdeQueCallo: 0.1, semilla: 3, encendida: false) == 0 && F.esperaNatural(desdeQueCallo: nil, semilla: 3) == 0, "apagada o sin saber cuándo calló Juan: no espera")
let larga = "Revisé las llegadas de mañana y hay tres reservas que entran temprano, dos con código de puerta listo y una que todavía no lo tiene."
revisa(F.palabras(F.normal(larga)).count >= F.palabrasReaccion, "la respuesta de prueba es larga")
let rx = F.abreCon(respuesta: larga, busqueda: false, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2)
revisa(rx != nil && F.reacciones.contains(rx!), "respuesta larga: abre con una reacción corta")
revisa(F.abreCon(respuesta: "Llegan dos.", busqueda: false, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) == nil, "respuesta corta y sin búsqueda: directo, sin reacción")
revisa(F.abreCon(respuesta: "Llegan dos.", busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) != nil, "una búsqueda (la secretaria): sí abre con reacción")
revisa(F.abreCon(respuesta: larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: en(9.8), ahora: en(10), recientes: [], semilla: 2) == nil, "nunca mientras Juan habla (4-dic-2026)")
revisa(F.abreCon(respuesta: larga, busqueda: true, audioListo: false, esperasDichas: 1, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) == nil, "si ya sonó una frase de espera o el puente en el turno: nada más delante")
revisa(F.abreCon(respuesta: larga, busqueda: true, audioListo: true, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) == nil, "con la voz de Alma ya armada (híbrida): no se le pone otra voz delante")
revisa(F.abreCon(respuesta: "Claro, " + larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) == nil
       && F.abreCon(respuesta: "Mmm, " + larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2) == nil, "si la respuesta ya reacciona sola («Claro», «Mmm»): no se dobla")
revisa(F.abreCon(respuesta: larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: [], semilla: 2, encendida: false) == nil, "apagada en Ajustes: nunca")
var recR: [String] = [], antR: String? = nil, repR = 0
for i in 0..<40 {
    if let r = F.abreCon(respuesta: larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: recR, semilla: i % 2) {
        if r == antR { repR += 1 }
        antR = r; recR = F.recordar(recR, r)
    }
}
revisa(repR == 0 && antR != nil, "nunca la misma reacción dos veces seguidas (aunque la semilla se repita)")
revisa(F.abreCon(respuesta: larga, busqueda: true, audioListo: false, esperasDichas: 0, juanVoz: nil, ahora: en(10), recientes: ["A ver."], semilla: 1) != "A ver…", "no repite la última frase de espera con otra puntuación («A ver.» → no «A ver…»)")
revisa(F.reacciones.count >= 5 && !F.reacciones.contains { F.normal($0).contains("aja") } && !F.reacciones.contains { F.normal($0).hasPrefix("claro") }, "cinco reacciones neutras, sin «ajá» ni «Claro»")
revisa(F.conReaccion("Mmm…", " Hay tres.") == "Mmm… Hay tres." && F.conReaccion(nil, "Hay tres.") == "Hay tres.", "la reacción va delante, como su propia oración")
revisa(F.conReaccion("Mmm…", "Hay tres.").hasPrefix("Mmm… "), "termina en «…» y espacio: la voz local la parte como oración aparte (sale primero)")

// Texto
revisa(F.normal("¡Qué tal, Árbol 301!") == "que tal arbol 301", "normal: sin signos, acentos ni mayúsculas")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
