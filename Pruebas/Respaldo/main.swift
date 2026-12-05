// Pruebas de la voz de respaldo de Alma (Alma/RespaldoReglas.swift; Hub #657).
//   swiftc Alma/RespaldoReglas.swift Pruebas/Respaldo/main.swift -o /tmp/respaldo && /tmp/respaldo
// Las corre el robot en cada PR (testflight.yml, «Probar la voz de respaldo»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = RespaldoReglas
let t0 = Date(timeIntervalSince1970: 10_000)

// Cuándo entra
revisa(R.trasCorte(hayRed: false, conectada: 60, cortes: [], ahora: t0), "sin internet, un corte pasa a la voz de respaldo")
revisa(R.trasCorte(hayRed: true, conectada: nil, cortes: [], ahora: t0), "si ElevenLabs nunca conectó, también")
revisa(!R.trasCorte(hayRed: true, conectada: 60, cortes: [], ahora: t0), "un solo corte con internet se vuelve a abrir como siempre")
revisa(R.trasCorte(hayRed: true, conectada: 60, cortes: [t0.addingTimeInterval(-100)], ahora: t0), "el segundo corte en 3 min ya es señal mala: respaldo")
revisa(!R.trasCorte(hayRed: true, conectada: 60, cortes: [t0.addingTimeInterval(-200)], ahora: t0), "un corte de hace más de 3 min ya no cuenta")
revisa(!R.trasCorte(hayRed: true, conectada: 60, cortes: [t0.addingTimeInterval(-100)], ahora: t0, cambio: true), "guardia 5-dic-2026: con internet, un corte pegado al cambio (carro, Wi-Fi) se reabre aunque haya otro corte reciente")
revisa(R.trasCorte(hayRed: false, conectada: 60, cortes: [], ahora: t0, cambio: true), "sin internet sigue la voz de respaldo, aunque venga de un cambio")
let c = R.sumarCorte([t0.addingTimeInterval(-500), t0.addingTimeInterval(-10)], ahora: t0)
revisa(c.count == 2 && c.last == t0, "los cortes viejos se olvidan y el de ahora se suma")
revisa(R.esDeRed(NSURLErrorNotConnectedToInternet) && R.esDeRed(NSURLErrorTimedOut) && R.esDeRed(NSURLErrorNetworkConnectionLost), "sin internet, red caída o red lenta son de la red")
revisa(!R.esDeRed(NSURLErrorBadServerResponse) && !R.esDeRed(NSURLErrorCancelled), "un error del Hub o una cancelación no son de la red")
revisa(!R.sinInternet(codigo: NSURLErrorTimedOut, hayRed: true), "guardia 24-nov: un tiempo agotado con internet es el Hub que tardó, no «sin internet»")
revisa(R.sinInternet(codigo: NSURLErrorTimedOut, hayRed: false) && R.sinInternet(codigo: NSURLErrorNotConnectedToInternet, hayRed: false), "sin señal (NWPathMonitor), sí es sin internet")
revisa(!R.sinInternet(codigo: NSURLErrorNotConnectedToInternet, hayRed: true) && !R.sinInternet(codigo: NSURLErrorNetworkConnectionLost, hayRed: true) && !R.sinInternet(codigo: NSURLErrorCannotConnectToHost, hayRed: true),
       "guardia 24-nov (build 443): con red nunca es «sin internet», sea cual sea el error")
revisa(!R.sinInternet(codigo: nil, hayRed: false) && !R.sinInternet(codigo: NSURLErrorBadServerResponse, hayRed: false), "sin error de red no es sin internet")

// La ficha que tarda (Hub #976)
revisa(R.reintentarFicha(codigo: NSURLErrorTimedOut, hubRaro: false, intento: 1, hayRed: true, hayRespaldo: false), "la llamada de un aviso: si el Hub tarda más de 20 s, pide la ficha otra vez")
revisa(!R.reintentarFicha(codigo: NSURLErrorTimedOut, hubRaro: false, intento: 2, hayRed: true, hayRespaldo: false), "solo una vez: al segundo tiempo agotado, termina")
revisa(!R.reintentarFicha(codigo: NSURLErrorTimedOut, hubRaro: false, intento: 1, hayRed: false, hayRespaldo: false), "sin internet no se reintenta")
revisa(!R.reintentarFicha(codigo: NSURLErrorTimedOut, hubRaro: false, intento: 1, hayRed: true, hayRespaldo: true), "con voz de respaldo, el tiempo agotado va a ella como siempre")
revisa(R.reintentarFicha(codigo: nil, hubRaro: true, intento: 1, hayRed: true, hayRespaldo: true), "si el Hub contestó algo que no es la ficha, se pide otra vez")
revisa(!R.reintentarFicha(codigo: nil, hubRaro: false, intento: 1, hayRed: true, hayRespaldo: false), "un error claro del Hub (sesión vencida) no se reintenta")
revisa(!R.reintentarFicha(codigo: NSURLErrorNotConnectedToInternet, hubRaro: false, intento: 1, hayRed: true, hayRespaldo: false), "sin conexión no es lentitud del Hub")
revisa(R.esperaReintentoFicha > R.esperaFicha, "la segunda vez se espera más")

// Cuándo sale
revisa(!R.volver(hayRed: true, buenaDesde: t0.addingTimeInterval(-10), quieto: true, ultimoIntento: nil, ahora: t0), "con 10 s de señal todavía no vuelve")
revisa(R.volver(hayRed: true, buenaDesde: t0.addingTimeInterval(-21), quieto: true, ultimoIntento: nil, ahora: t0), "con 20 s de señal estable y en silencio, vuelve a su voz")
revisa(!R.volver(hayRed: true, buenaDesde: t0.addingTimeInterval(-60), quieto: false, ultimoIntento: nil, ahora: t0), "mientras habla, piensa o Juan habla, no cambia")
revisa(!R.volver(hayRed: false, buenaDesde: nil, quieto: true, ultimoIntento: nil, ahora: t0), "sin internet no vuelve")
revisa(!R.volver(hayRed: true, buenaDesde: t0.addingTimeInterval(-60), quieto: true, ultimoIntento: t0.addingTimeInterval(-60), ahora: t0), "si el último intento fue hace 1 min, espera")
revisa(R.volver(hayRed: true, buenaDesde: t0.addingTimeInterval(-60), quieto: true, ultimoIntento: t0.addingTimeInterval(-130), ahora: t0), "a los 2 min lo intenta otra vez")

// Lo que se manda al Hub
let p = R.pedido(token: "t", sesion: "s", texto: "  ¿quién llega hoy?  ")
revisa(p["action"] as? String == "calle" && p["sin_audio"] as? Bool == true && p["session"] as? String == "s" && p["texto"] as? String == "¿quién llega hoy?", "va por la acción calle, sin audio y con la sesión")
revisa(R.respuesta(nil) == nil, "sin respuesta del Hub no hay frase (la dice la app)")
revisa(R.respuesta(["ok": true, "hablar": "Llegan dos."]) == R.Respuesta(hablar: "Llegan dos.", claudio: false), "la frase del Hub se dice tal cual")
revisa(R.respuesta(["ok": false, "hablar": " "])?.hablar == R.fraseSinRespuesta, "sin frase, pide repetir (nunca en silencio)")
revisa(R.respuesta(["ok": true, "hablar": "Te paso.", "claudio": true])?.claudio == true, "«quiero hablar con Claudio» lo pasa con Claudio")

// Lo guardado sin internet
var l: [R.Pendiente] = []
for i in 0..<R.maxPendientes { l = R.guardar(l, texto: "pedido \(i)", ahora: t0) ?? [] }
revisa(l.count == R.maxPendientes, "se guardan hasta 5 pedidos")
revisa(R.guardar(l, texto: "uno más", ahora: t0) == nil, "el sexto ya no cabe (Alma lo dice)")
revisa(R.guardar(l, texto: "uno más", ahora: t0.addingTimeInterval(31 * 60))?.count == 1, "los de hace más de 30 min ya no se mandan y dejan lugar")
revisa(R.guardar([], texto: "   ", ahora: t0)?.isEmpty == true, "lo vacío no se guarda")
revisa(R.vigentes([.init(texto: "a", cuando: t0.addingTimeInterval(-60)), .init(texto: "b", cuando: t0.addingTimeInterval(-3600))], ahora: t0).map { $0.texto } == ["a"], "solo se mandan los vigentes")

// Respaldo de voz local (sin créditos de ElevenLabs; Juan, 23-nov-2026)
revisa(R.esDeCreditos(codigo: 3000, motivo: "") && R.esDeCreditos(codigo: 1008, motivo: "The AI agent you are trying to reach is not available"),
       "el error 3000 («agent not available») es de créditos")
revisa(R.esDeCreditos(codigo: 1002, motivo: "quota_exceeded") && R.esDeCreditos(codigo: 0, motivo: "call_initialization_error") && R.esDeCreditos(codigo: 402, motivo: "") && R.esDeCreditos(codigo: 429, motivo: ""),
       "cuota, call_initialization_error, 402 y 429 también")
revisa(!R.esDeCreditos(codigo: 1006, motivo: "") && !R.esDeCreditos(codigo: 1000, motivo: "end_call"), "un corte o un cierre normal no son de créditos")
revisa(!R.esDeCreditos(codigo: 1000, motivo: "Maximum duration limit reached"), "el tope de 15 min de la conversación no es de créditos")
revisa(R.causa(hayRed: false, codigo: 3000, motivo: "quota") == .red, "sin internet manda la red (la voz de respaldo de siempre)")
revisa(R.causa(hayRed: true, codigo: 3000, motivo: "") == .creditos && R.causa(hayRed: true, codigo: 1006, motivo: "") == .otra, "con internet: créditos u otra")
revisa(R.esperaLocal <= 4, "si ElevenLabs no contesta en 4 s, voz local")

// Con qué empieza
revisa(R.motorAlEmpezar(disponible: false, probar: false, falloLocal: nil, ahora: t0) == .local, "el Hub dice que no hay créditos: empieza directo en local")
revisa(R.motorAlEmpezar(disponible: true, probar: false, falloLocal: nil, ahora: t0) == .elevenlabs, "con créditos: ElevenLabs")
revisa(R.motorAlEmpezar(disponible: nil, probar: false, falloLocal: nil, ahora: t0) == .elevenlabs, "un Hub viejo (sin el dato): ElevenLabs como siempre")
revisa(R.motorAlEmpezar(disponible: false, probar: true, falloLocal: t0.addingTimeInterval(-60), ahora: t0) == .elevenlabs, "la prueba ligera del Hub intenta ElevenLabs una vez")
revisa(R.motorAlEmpezar(disponible: nil, probar: false, falloLocal: t0.addingTimeInterval(-300), ahora: t0) == .local, "falló por créditos hace 5 min: la siguiente llamada no lo reintenta (sin bucle)")
revisa(R.motorAlEmpezar(disponible: true, probar: false, falloLocal: t0.addingTimeInterval(-60), ahora: t0) == .local, "la ficha pedida de antemano todavía dice que hay: un fallo de hace 1 min manda")
revisa(R.motorAlEmpezar(disponible: true, probar: false, falloLocal: t0.addingTimeInterval(-600), ahora: t0) == .elevenlabs, "si el Hub ya dice que hay (después del fallo), vuelve ElevenLabs")
revisa(R.motorAlEmpezar(disponible: nil, probar: false, falloLocal: t0.addingTimeInterval(-31 * 60), ahora: t0) == .elevenlabs, "a los 30 min el teléfono olvida el fallo")

// Cuándo sigue en local y si vuelve sola
revisa(R.aLocal(causa: .creditos, conectada: true) && R.aLocal(causa: .creditos, conectada: false), "por créditos, voz local siempre (también a media llamada)")
revisa(R.aLocal(causa: .otra, conectada: false), "no conectó al empezar con internet: voz local en ese mismo intento")
revisa(!R.aLocal(causa: .otra, conectada: true), "un corte a media llamada sigue la regla de siempre (se reabre)")
revisa(!R.llegoAConectar(nil) && !R.llegoAConectar(1.5) && R.llegoAConectar(10), "un cierre en los primeros 3 s cuenta como «no conectó» (error de inicio)")
revisa(!R.vuelveSola(.creditos) && R.vuelveSola(.otra) && R.vuelveSola(.red), "sin créditos no se reintenta ElevenLabs en la misma llamada (sin bucle)")

// Lo que dice y lo que se ve
revisa(R.aviso(.creditos).count < 25, "la marca del diagnóstico es chica")
revisa(!R.aviso(.creditos).lowercased().contains("señal") && !R.aviso(.otra).lowercased().contains("señal"), "nunca «poca señal» si la causa es otra")
revisa(R.frase(.creditos, conectada: false, conPedido: false) == R.saludo, "sin créditos Alma saluda normal")
// Juan, 24-nov-2026: «Eso de que diga "voz local, sin créditos de ElevenLabs", quiero eliminarlo»
let habladas = [R.fraseAlEmpezar, R.fraseSeFue, R.fraseSigue, R.fraseVuelve, R.fraseVolvio, R.saludo, R.fraseCorte] +
    [R.Causa.creditos, .otra, .red].flatMap { c in [true, false].map { R.frase(c, conectada: $0, conPedido: false) } }
revisa(habladas.allSatisfy { f in let x = f.lowercased(); return !x.contains("voz local") && !x.contains("crédito") && !x.contains("credito") && !x.contains("elevenlabs") && !x.contains("teléfono") },
       "nada de lo que dice en voz local menciona la voz local, créditos ni ElevenLabs")
revisa(R.frase(.creditos, conectada: false, conPedido: true).isEmpty, "con el pedido ya dicho (calle, conferencia) no saluda: lo contesta")
revisa(R.frase(.red, conectada: false, conPedido: true) == R.fraseAlEmpezar, "sin internet, la voz de respaldo de siempre")
let rg = R.registro(token: "t", sesion: "s", evento: "entra", causa: .creditos, modo: R.modo(calle: true, conferencia: false), voz: "voz gratis")
revisa(rg["action"] as? String == "vozLocal" && rg["evento"] as? String == "entra" && rg["causa"] as? String == "creditos" && rg["modo"] as? String == "calle" && rg["texto"] == nil,
       "el registro va al Hub (vozLocal) sin nada de la plática")
revisa(R.modo(calle: false, conferencia: true) == "conferencia" && R.modo(calle: false, conferencia: false) == "llamada", "el modo de la llamada")
revisa(R.notaConferencia("Hablábamos del precio de 301").contains("precio de 301") && R.notaConferencia("").hasPrefix("Modo conferencia"), "en conferencia la voz local sabe lo último que se dijo")

// Lo dicho al conectar (Juan, 3-dic-2026: «guardamos ese pedido… y si no, queda como una memoria temporal»)
func pcm(_ amp: Int16, segundos: Double) -> Data {
    var d = Data(); let n = Int(segundos * 16000)
    for i in 0..<n { let v = i % 2 == 0 ? amp : -amp; d.append(UInt8(truncatingIfNeeded: v)); d.append(UInt8(truncatingIfNeeded: v >> 8)) }
    return d
}
let voz = (0..<4).map { _ in pcm(6000, segundos: 0.128) }, silencio = (0..<10).map { _ in pcm(200, segundos: 0.128) }
revisa(abs(R.segundosDeVoz(voz) - 0.512) < 0.01, "cuenta los segundos de voz de la cola (4 pedazos de 0,128 s)")
revisa(R.hayDicho(silencio + voz), "con medio segundo de voz, Juan dijo algo mientras conectaba")
revisa(!R.hayDicho(silencio) && !R.hayDicho([]) && !R.hayDicho([pcm(6000, segundos: 0.128)]), "silencio, nada o un golpe corto no cuentan como pedido")
revisa(!R.hayDicho([Data([1])]), "un pedazo roto (un byte) no truena ni cuenta")
revisa(R.fraseConDicho(R.fraseSigue, dicho: true).isEmpty && R.fraseConDicho(R.fraseSigue, dicho: false) == R.fraseSigue, "si Juan ya dijo algo, la voz nueva no saluda encima: lo escucha")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
