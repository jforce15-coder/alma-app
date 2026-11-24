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

// La frase de espera (en vez del tecleo)
revisa(!F.tocaEspera(desde: t0, ahora: en(1.2), dichas: 0), "si contesta antes de 1,5 s, nada (ni tecleo ni frase)")
revisa(F.tocaEspera(desde: t0, ahora: en(1.5), dichas: 0), "a 1,5 s, una frase de espera")
revisa(!F.tocaEspera(desde: t0, ahora: en(5), dichas: 1) && F.tocaEspera(desde: t0, ahora: en(7), dichas: 1), "la segunda, a los 7 s")
revisa(!F.tocaEspera(desde: t0, ahora: en(30), dichas: 2), "como mucho dos por turno")
var anterior: String? = nil, seguidas = 0
for i in 0..<60 {
    let f = F.fraseEspera(dichas: i % 2, anterior: anterior, semilla: i / 3)
    if f == anterior { seguidas += 1 }
    anterior = f
}
revisa(seguidas == 0, "nunca la misma frase de espera dos veces seguidas")
revisa(F.fraseEspera(dichas: 0, anterior: nil, semilla: -7).count > 0, "una semilla negativa no rompe nada")
let todas = F.frasesEspera + F.frasesSigue
revisa(todas.allSatisfy { $0.split(separator: " ").count <= 4 }, "frases de espera cortas")
revisa(todas.allSatisfy { f in let x = f.lowercased(); return !x.contains("listo") && !x.contains("voz local") && !x.contains("crédito") && !x.contains("elevenlabs") }, "sin «listo» (no está hecho) y sin hablar de la voz ni de créditos")

// La respuesta rápida del Hub
let p = F.pedidoRapido(token: "t", sesion: "s", texto: "  ¿Quién llega hoy? ")
revisa(p["action"] as? String == "calleRapida" && p["texto"] as? String == "¿Quién llega hoy?" && p["especulativo"] == nil, "pide calleRapida con la frase")
revisa(F.pedidoRapido(token: "t", sesion: "s", texto: "x", especulativo: true)["especulativo"] as? Bool == true, "en especulativo lo dice")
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

// Duplex A · el «ajá»
revisa(F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(9), ultimoAja: nil, ahora: en(9.35)), "habla 9 s y hace una pausa: ajá")
revisa(!F.tocaAja(encendido: false, hablaDesde: t0, ultimaVoz: en(9), ultimoAja: nil, ahora: en(9.35)), "con el interruptor apagado, nunca")
revisa(!F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(5), ultimoAja: nil, ahora: en(5.35)), "si habló poco, no")
revisa(!F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(9), ultimoAja: nil, ahora: en(9.1)), "nunca encima de su voz (sin pausa todavía)")
revisa(!F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(9), ultimoAja: nil, ahora: en(9.8)), "ni cuando ya se cierra su turno")
revisa(!F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(12), ultimoAja: en(6), ahora: en(12.35)), "como mucho uno cada 8 s")
revisa(F.tocaAja(encendido: true, hablaDesde: t0, ultimaVoz: en(15), ultimoAja: en(6), ahora: en(15.35)), "pasados 8 s, otro")
var m = [Int16](repeating: 0, count: 4); m[0] = 10000; m[1] = -20000
let bajo = F.bajar(m.withUnsafeBufferPointer { Data(buffer: $0) }, a: F.ajaVolumen)
var b = [Int16](repeating: 0, count: 4); _ = b.withUnsafeMutableBytes { bajo.copyBytes(to: $0) }
revisa(b[0] == 3500 && b[1] == -7000 && bajo.count == 8, "el «ajá» suena bajito (35 %)")

// El tiempo de cada tramo
var tr = F.Tramos(); tr.dictado = 0.4; tr.rapida = 1.2; tr.sintesis = 0.3; tr.total = 1.9; tr.via = "rapida"
revisa(F.enMeta(tr) && F.linea(tr).contains("primera palabra 1.9 s") && !F.linea(tr).contains("sobre la meta"), "pregunta simple: primera palabra en 1,9 s, en la meta")
var tc = tr; tc.completo = 9; tc.total = 10.6
revisa(!F.enMeta(tc) && F.linea(tc).contains("sobre la meta"), "con la secretaria en 10,6 s: sobre la meta (4 s)")
let rg = F.registro(token: "t", sesion: "s", modo: "llamada", tr)
let trg = rg["tramos"] as? [String: Any] ?? [:]
revisa(rg["action"] as? String == "vozLocal" && rg["evento"] as? String == "turno" && trg["total"] as? Double == 1.9 && trg["via"] as? String == "rapida" && rg["texto"] == nil,
       "al Hub van solo los números de cada tramo, sin la plática")

// Texto
revisa(F.normal("¡Qué tal, Árbol 301!") == "que tal arbol 301", "normal: sin signos, acentos ni mayúsculas")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
