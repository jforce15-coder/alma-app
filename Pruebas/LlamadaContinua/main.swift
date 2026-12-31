// Pruebas de la conversación continua (Alma/LlamadaContinua.swift; Juan, 16-nov-2026: «se corta en automático»).
//   swiftc Alma/LlamadaContinua.swift Alma/SuenoCalle.swift Pruebas/LlamadaContinua/main.swift -o /tmp/llamada-continua && /tmp/llamada-continua
// Las corre el robot en cada PR (testflight.yml, «Probar la conversación continua»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = LlamadaContinua

// MARK: - Lo que la ficha le dice a Alma: no se despide y NO cuelga

revisa(C.regla.hasPrefix("CONVERSACIÓN CONTINUA:"), "la ficha lo nombra como el Hub: «CONVERSACIÓN CONTINUA»")
revisa(C.regla.contains("nunca uses end_call por un silencio ni después de responder"), "Alma no cuelga por un silencio ni tras responder en el Modo calle ni en conferencia")
revisa(C.regla.contains("Solo si Juan se despide o dice que es todo, despídete UNA sola vez, corto, y usa end_call en ese mismo turno"),
       "despedida única también aquí (Juan, 23-nov-2026): si Juan cierra, una despedida con end_call y nada más")
revisa(!C.regla.contains("cuelga con end_call") && !C.regla.lowercased().contains("y cuelga"), "nada le pide colgar (así se cortaba: «cuelga con end_call en ese mismo turno»)")
revisa(C.regla.contains("sin volver a decir «Alma»"), "Juan sigue sin volver a decir «Alma»")
revisa(C.regla.contains("skip_turn"), "lo que no es para ella (o el silencio): skip_turn, sin contestar")
revisa(C.regla.contains("una frase corta y nueva cada vez") && C.regla.contains("nunca la misma seguida) y sigue escuchando"), "segundo plano: una frase corta que no se repite y sigue en la llamada")
revisa(!C.regla.contains("«Entendido, lo hago y te aviso cuando esté listo»"), "sin una frase fija que suene igual en cada pedido (Juan, 16-nov-2026: «vale, lo hago»)")
revisa(!C.regla.contains("te despid") || C.regla.contains("no te despidas"), "sin despedidas")

// MARK: - Cuándo cierra sola la app

let calle = C.Tiempos(silencio: 6, tope: 45), conf = C.Tiempos(silencio: C.silencioConferencia, tope: C.topeConferencia, ruido: C.ruidoConferencia, pausa: C.pausaConferencia)
revisa(C.tiempos(calle: false, conferencia: false, porAviso: false, juanHablo: false, deCalle: calle, deConferencia: conf) == nil, "una llamada normal (la roca, el anillo) no la cierra el silencio")
revisa(C.tiempos(calle: false, conferencia: true, porAviso: false, juanHablo: false, deCalle: calle, deConferencia: conf) == conf, "conferencia: 45 s de silencio de verdad o 60 s sin que Alma hable (en una pausa de 8 s)")
revisa(conf.silencio == 45 && conf.tope == 60 && conf.ruido == 180 && conf.pausa == 8, "de fábrica en conferencia: 45 s, 60 s, ruido a los 3 min, pausa de 8 s")
revisa(C.tiempos(calle: false, conferencia: true, porAviso: false, juanHablo: true, claudio: true, deCalle: calle, deConferencia: conf) == nil, "con Claudio nunca se cierra por silencio (23:43: lo cortaba explicándole un pedido)")
revisa(C.tiempos(calle: true, conferencia: false, porAviso: false, juanHablo: true, claudio: true, deCalle: calle, deConferencia: conf) == nil, "con Claudio desde el Modo calle tampoco")
revisa(C.tiempos(calle: true, conferencia: false, porAviso: false, juanHablo: true, deCalle: calle, deConferencia: conf) == calle, "Modo calle: los segundos del sueño de siempre")
revisa(C.tiempos(calle: false, conferencia: true, porAviso: true, juanHablo: false, deCalle: calle, deConferencia: conf) == calle, "Alma abre en conferencia y nadie contesta: cierra rápido")
revisa(C.tiempos(calle: false, conferencia: true, porAviso: true, juanHablo: true, deCalle: calle, deConferencia: conf) == conf, "Alma abre en conferencia y Juan contesta: ya es una conversación continua")
revisa(C.segundos(nil, fabrica: 30, desde: 10, hasta: 120) == 30, "un Hub de antes (sin el dato): el de fábrica")
revisa(C.segundos(40, fabrica: 30, desde: 10, hasta: 120) == 40, "el Hub lo ajusta sin otra versión de la app")
revisa(C.segundos(2, fabrica: 30, desde: 10, hasta: 120) == 10 && C.segundos(9999, fabrica: 30, desde: 10, hasta: 120) == 120, "siempre entre sus límites")
revisa(C.segundos(30, fabrica: C.silencioConferencia, desde: C.silencioConferenciaMinimo, hasta: 120) == 45, "el Hub manda 30 en conferencia: la app usa 45 como mínimo")
revisa(C.segundos(0, fabrica: 45, desde: 20, hasta: 300) == 45, "un cero no apaga el cierre: cada minuto abierto gasta créditos")

// Con las reglas del sueño (SuenoCalle.decidir) y los segundos de conferencia.
let t0 = Date(timeIntervalSince1970: 1_000_000)
func momentos(alma: TimeInterval, juan: TimeInterval? = nil, sonido: TimeInterval? = nil, herramienta: TimeInterval? = nil) -> SuenoCalle.Momentos {
    SuenoCalle.Momentos(conectada: t0, finVozAlma: t0.addingTimeInterval(alma), vozJuan: juan.map { t0.addingTimeInterval($0) } ?? .distantPast,
                        sonido: sonido.map { t0.addingTimeInterval($0) } ?? .distantPast, herramientaDesde: herramienta.map { t0.addingTimeInterval($0) }, finHerramienta: .distantPast)
}
func decide(_ m: SuenoCalle.Momentos, a s: TimeInterval) -> SuenoCalle.Motivo? {
    SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(s), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa)
}
revisa(decide(momentos(alma: 5), a: 6) == nil, "Alma acaba de responder: la llamada sigue (antes colgaba en ese mismo turno)")
revisa(decide(momentos(alma: 5), a: 40) == nil, "35 s pensando: sigue ahí")
revisa(decide(momentos(alma: 5, juan: 20), a: 40) == nil, "Juan siguió hablando sin decir «Alma»: sigue")
revisa(decide(momentos(alma: 5), a: 51) == .silencio, "46 s sin que nadie suene: cierra sola")
// Lo que vivió Juan (16-nov-2026, 23:43): 50 s explicando un pedido, sin que llegara su texto, y la app cerró «por silencio».
var juanHablando: [SuenoCalle.Motivo?] = []
for s in stride(from: 6.0, through: 56.0, by: 0.5) { juanHablando.append(decide(momentos(alma: 5, sonido: s - 0.3), a: s)) }
revisa(juanHablando.allSatisfy { $0 == nil }, "50 s de Juan hablando sin que llegue nada escrito: no se cierra")
revisa(decide(momentos(alma: 5, sonido: 70), a: 75) == nil, "una pausa de 5 s pensando a media idea (a los 70 s): no se cierra, ni por el tope")
revisa(decide(momentos(alma: 5, juan: 50, sonido: 65), a: 66) == nil, "60 s sin que Alma hable pero alguien habla ahora: no se corta a media frase")
revisa(decide(momentos(alma: 5, juan: 64, sonido: 65), a: 74) == .tope, "60 s sin que Alma hable: cierra en una pausa de verdad (8 s)")
revisa(decide(momentos(alma: 5, juan: 40, sonido: 59), a: 59.5) == nil, "Juan habla una frase larga (lo escrito aún no llega): sigue abierta")
revisa(decide(momentos(alma: 5, juan: 20, sonido: 60), a: 61) == nil, "41 s de voz sin nada escrito: todavía es alguien hablando (antes cerraba)")
revisa(decide(momentos(alma: 5, sonido: 199.5), a: 200) == .tope, "3 min de sonido sin una palabra escrita: es ruido de fondo, cierra")
revisa(decide(momentos(alma: 5, juan: 45, sonido: 69.5), a: 70) == nil, "Juan sigue hablando pasado el tope: no se corta")
revisa(decide(momentos(alma: 20, juan: 25), a: 71) == .silencio, "Juan dejó de hablar hace 46 s: cierra")
// Lo que vivió Juan (17-nov-2026): en una reunión siguen hablando entre ellos y la llamada con Alma no se cerraba nunca.
let duro = C.topeConferencia + C.margenDuro
func decideDuro(_ m: SuenoCalle.Momentos, a s: TimeInterval) -> SuenoCalle.Motivo? {
    SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(s), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa, duro: duro)
}
revisa(duro == 90, "tope duro de fábrica en conferencia: 90 s sin que Alma hable")
var reunion: [SuenoCalle.Motivo?] = [], antes: [SuenoCalle.Motivo?] = []   // hablan sin parar, con pausas de 4 s cada 6 s (nunca 8 s), y sus palabras siguen llegando
for s in stride(from: 6.0, through: 300.0, by: 0.5) {
    let resto = s.truncatingRemainder(dividingBy: 6)
    let ultimoSonido = resto < 4 ? s - resto : s - 0.3
    reunion.append(decideDuro(momentos(alma: 5, juan: s - 1, sonido: ultimoSonido), a: s))
    antes.append(decide(momentos(alma: 5, juan: s - 1, sonido: ultimoSonido), a: s))
}
revisa(antes.allSatisfy { $0 == nil }, "antes: la reunión sigue y la llamada no se cerraba nunca")
revisa(reunion.contains(SuenoCalle.Motivo.tope), "ahora: con la reunión hablando, la llamada se cierra sola")
let cuando = 6.0 + Double(reunion.firstIndex(of: SuenoCalle.Motivo.tope) ?? 0) * 0.5
revisa(cuando >= 95 && cuando <= 110, "se cierra al pasar el tope duro (90 s tras la última palabra de Alma), en una pausa corta")
revisa(decideDuro(momentos(alma: 5, juan: 99, sonido: 99.5), a: 100) == nil, "pasado el tope duro, nunca a media frase (se espera una pausa de 3 s)")
revisa(decideDuro(momentos(alma: 5, juan: 99, sonido: 99), a: 102.5) == .tope, "pasado el tope duro, en una pausa de 3 s: cierra")
revisa(decideDuro(momentos(alma: 80, juan: 99, sonido: 99), a: 102.5) == nil, "Alma habló hace poco: el tope duro no corre")
revisa(decideDuro(momentos(alma: 5, sonido: 70), a: 75) == nil, "la pausa de 5 s pensando (a los 70 s) sigue sin cerrarla")
revisa(decideDuro(momentos(alma: 5, herramienta: 10), a: 95) == nil, "mientras Alma trabaja, el tope duro tampoco corta")
revisa(C.tiempos(calle: true, conferencia: false, porAviso: false, juanHablo: true, deCalle: calle, deConferencia: C.Tiempos(silencio: 45, tope: 60, duro: 90))?.duro == nil, "el Modo calle no cambia: sin tope duro")
let callePrueba = { (m: SuenoCalle.Momentos, s: TimeInterval) in SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(s), silencio: calle.silencio, tope: calle.tope, ruido: calle.ruido, pausa: calle.pausa) }
revisa(callePrueba(momentos(alma: 5, sonido: 23.5), 24) == nil, "Modo calle: Juan empezó una frase larga tras el silencio: no se corta (antes, a los 8 s de gracia)")
revisa(callePrueba(momentos(alma: 5), 12) == .silencio, "Modo calle: 6 s callado: cuelga como siempre")
revisa(callePrueba(momentos(alma: 5, sonido: 10), 17) == .silencio, "Modo calle: habló un momento y calló 7 s: cuelga")
revisa(callePrueba(momentos(alma: 5, juan: 49, sonido: 50), 51) == nil && callePrueba(momentos(alma: 5, juan: 49, sonido: 50), 52) == .tope, "Modo calle: el tope de 45 s espera a que Juan termine")
revisa(decide(momentos(alma: 5, juan: 50, sonido: 55), a: 56) == nil, "a los 50 s todavía no")
revisa(decide(momentos(alma: 5, herramienta: 10), a: 80) == nil, "mientras Alma trabaja (la secretaria tarda) no se cierra")

revisa(C.pasoCierre("silencio", calle: false, conferencia: true).contains("Conferencia") && C.pasoCierre("silencio", calle: false, conferencia: true).contains("(silencio)"), "el paso dice el modo y el porqué")
revisa(C.pasoCierre("tope", calle: true, conferencia: false).hasPrefix("Modo calle: cuelga (tope)"), "en el Modo calle, el paso de siempre")
revisa(!C.pasoCierre("silencio", calle: false, conferencia: true).lowercased().contains("error"), "cerrar por silencio no es un error")

// MARK: - Al nombrarla otra vez, sabe de qué iban

let ctx = C.contexto(["[10:01] Hay que revisar la factura"], charla: ["Juan: Alma, ¿cuánto debe Flor?", "Alma: Debe 300 quetzales."])
revisa(ctx.count == 3 && ctx[1] == "[con Alma] Juan: Alma, ¿cuánto debe Flor?" && ctx[2] == "[con Alma] Alma: Debe 300 quetzales.", "lo que se habló con Alma queda en lo último que se dijo")
revisa(C.contexto(ctx, charla: ["Alma: Debe 300 quetzales."]).count == 3, "sin repetir lo que ya estaba")
revisa(C.contexto((1...10).map { "l\($0)" }, charla: ["Juan: hola"]).count == 8, "solo lo último (8 líneas)")

// MARK: - Si la conexión se cae

revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: 40, reabiertas: 0, sinCreditos: false) == .reabrir, "llamada normal que se cae: se vuelve a abrir sola")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: 40, reabiertas: 2, sinCreditos: false) == .fallar, "dos veces como mucho; después se dice por qué")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: 1, reabiertas: 0, sinCreditos: false) == .fallar, "si se cae al segundo de conectar, algo la rechaza: no se entra en un bucle")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: nil, reabiertas: 0, sinCreditos: false) == .fallar, "Alma nunca contestó: se dice por qué")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: 40, reabiertas: 0, sinCreditos: true) == .fallar, "sin créditos de voz: se dice claro, no se reintenta")
revisa(C.trasCorte(claudio: true, calle: false, conferencia: false, conectada: nil, reabiertas: 0, sinCreditos: false) == .volverConAlma, "Claudio no conectó: vuelve Alma (la llamada no se cuelga)")
revisa(C.trasCorte(claudio: true, calle: false, conferencia: false, conectada: 20, reabiertas: 0, sinCreditos: false) == .volverConAlma, "se cayó hablando con Claudio: vuelve Alma")
revisa(C.trasCorte(claudio: true, calle: true, conferencia: false, conectada: nil, reabiertas: 0, sinCreditos: false) == .volverConAlma, "también si a Claudio lo abrió el Modo calle")
revisa(C.trasCorte(claudio: true, calle: false, conferencia: false, conectada: nil, reabiertas: 2, sinCreditos: false) == .fallar, "sin dar vueltas entre Claudio y Alma")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 12, reabiertas: 0, sinCreditos: false) == .colgar, "Modo calle: se cierra sin error y vuelve a esperar «Alma»")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 90, reabiertas: 0, sinCreditos: false) == .colgar, "conferencia sin nada pendiente: se cierra sin error")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 90, reabiertas: 0, sinCreditos: false, encargo: true) == .reabrir, "guardia 30-dic (Hub #2402): conferencia con un encargo en espera: se reabre, no cuelga con Juan esperando")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 90, reabiertas: 0, sinCreditos: false, encargo: true) == .reabrir, "lo mismo en el Modo calle")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 90, reabiertas: 2, sinCreditos: false, encargo: true) == .fallar, "con el encargo también, dos veces como mucho")
// Guardia 5-dic-2026 (en el carro): la salida pasó al Bluetooth del carro y 46 s después se cayó el socket (POSIX 57).
revisa(C.corteDeCambio(desdeRuta: 46, desdeRed: nil), "corte 46 s después de pasar al Bluetooth del carro: es del cambio, no de Juan")
revisa(C.corteDeCambio(desdeRuta: nil, desdeRed: 5), "corte 5 s después de soltar el Wi-Fi de la casa: también")
revisa(!C.corteDeCambio(desdeRuta: 600, desdeRed: 300), "un cambio de hace minutos ya no cuenta")
revisa(!C.corteDeCambio(desdeRuta: nil, desdeRed: nil), "sin cambios, es un corte como siempre")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 60, reabiertas: 0, sinCreditos: false, cambio: true) == .reabrir, "Modo calle: si se cayó por el cambio (carro, Wi-Fi), se reabre la misma conversación en vez de colgar")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 60, reabiertas: 0, sinCreditos: false, cambio: true) == .reabrir, "conferencia: igual")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 60, reabiertas: 2, sinCreditos: false, cambio: true) == .fallar, "dos veces como mucho, también por cambios: sin bucle")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 1, reabiertas: 0, sinCreditos: false, cambio: true) == .fallar, "si se cae al segundo de conectar, no se entra en un bucle")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 12, reabiertas: 0, sinCreditos: false) == .colgar, "conferencia: se cierra sin error y vuelve a escuchar «Alma»")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: nil, reabiertas: 0, sinCreditos: false) == .fallar, "conferencia y Alma nunca contestó: se dice por qué")

// Guardia 19-nov-2026: se cortó (1006) justo cuando Alma decía «Déjame revisar…» y Juan tuvo que volver a llamar.
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 29, reabiertas: 0, sinCreditos: false, buscando: true) == .reabrir, "conferencia y Alma buscaba algo: se reabre sola y lo busca otra vez")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 29, reabiertas: 0, sinCreditos: false, buscando: true) == .reabrir, "Modo calle y Alma buscaba algo: también se reabre")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: false, conectada: 29, reabiertas: 0, sinCreditos: false, buscando: true) == .reabrir, "llamada normal buscando: se reabre como siempre")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 29, reabiertas: 2, sinCreditos: false, buscando: true) == .fallar, "buscando, pero ya se reabrió dos veces: sin bucle")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 1, reabiertas: 0, sinCreditos: false, buscando: true) == .fallar, "buscando y se cayó al segundo de conectar: algo la rechaza, no se reabre")
revisa(C.pedidoTrasCorteBuscando.contains("búscalo otra vez") && C.pedidoTrasCorteBuscando.contains("sin preguntarme"), "al reabrir buscando, Alma lo busca otra vez sin que Juan lo repita")
revisa(C.ficha("FICHA", frase: "", charla: [], porClaudio: false).contains("te llega como un turno de Juan") && !C.ficha("FICHA", frase: "", charla: [], porClaudio: false).contains("«»"), "sin frase fija, la ficha no dice «ya le dijiste «»»")
let ahora = Date()
let nc = C.notaCorte(herramienta: "secretaria", desde: ahora.addingTimeInterval(-12), ahora: ahora, salida: "Speaker", enFondo: true, telefono: true)
revisa(nc.contains("herramienta secretaria en curso hace 12 s") && nc.contains("salida Speaker") && nc.contains("segundo plano") && nc.contains("llamada de teléfono"), "el corte dice qué herramienta corría, la salida, si estaba en segundo plano y si había llamada")
let nc2 = C.notaCorte(herramienta: nil, desde: nil, ahora: ahora, salida: "", enFondo: false, telefono: false)
revisa(!nc2.contains("herramienta") && nc2.contains("salida ?") && nc2.contains("a la vista") && !nc2.contains("teléfono"), "sin herramienta ni llamada, no las inventa")
revisa(!C.anotaVozEnviada(10) && !C.anotaVozEnviada(9.2), "«Voz enviada» normal ya no llena el registro")
revisa(C.anotaVozEnviada(0) && C.anotaVozEnviada(4.5), "«Voz enviada» rara (el micrófono mandó poco) sí se anota")
let pc = C.pasoAppCerrada(ultimoPaso: "Alma usa secretaria", latido: "10:40:30 · 29 s conectada · herramienta secretaria en curso hace 3 s")
revisa(pc.hasPrefix("La app se cerró a media llamada") && pc.contains("última señal: 10:40:30") && pc.contains("último paso: Alma usa secretaria"), "si la app se cerró a media llamada, al abrir queda dónde iba")
revisa(C.pasoAppCerrada(ultimoPaso: nil, latido: nil) == "La app se cerró a media llamada (iOS la terminó o falló), sin que tocaras Terminar", "sin señal guardada, solo lo que pasó")

revisa(C.cierreAlEmpezar(claudio: true, conectada: 3, juanHablo: false), "Claudio «colgó» a los 3 s sin que Juan dijera nada: algo lo cerró al empezar; vuelve Alma")
revisa(!C.cierreAlEmpezar(claudio: true, conectada: 3, juanHablo: true) && !C.cierreAlEmpezar(claudio: true, conectada: 40, juanHablo: false), "si Juan ya le habló o llevaban rato, Claudio colgó de verdad")
revisa(!C.cierreAlEmpezar(claudio: false, conectada: 3, juanHablo: false), "con Alma no aplica: ella sí puede colgar pronto")
revisa(!C.cerroPorDuracion(conectada: 300) && C.cerroPorDuracion(conectada: 899), "un cierre a los 15 min no es que Alma colgó: es el tope de ElevenLabs")
revisa(C.cierreVistoAlEscuchar(codigo: 1000), "Alma colgó (end_call) y la escucha falló antes del aviso de cierre: el socket trae 1000, es un cierre (colgó), no un corte que reabre")
revisa(!C.cierreVistoAlEscuchar(codigo: 0), "la escucha falló sin código de cierre: es un corte de verdad y se reabre")

let llamadaA = Date(timeIntervalSince1970: 1000), llamadaB = Date(timeIntervalSince1970: 1003)
revisa(C.vencio(intentoDelReloj: 3, intentoActual: 3, llamadaDelReloj: llamadaA, llamadaActual: llamadaA, conectando: true), "12 s sin contestar en este intento: no contestó")
revisa(!C.vencio(intentoDelReloj: 2, intentoActual: 3, llamadaDelReloj: llamadaA, llamadaActual: llamadaA, conectando: true), "el reloj de un intento anterior no corta la conexión de ahora")
revisa(!C.vencio(intentoDelReloj: 3, intentoActual: 3, llamadaDelReloj: llamadaA, llamadaActual: llamadaA, conectando: false), "ya conectó: nada")
// Hub #907: colgó mientras conectaba y volvió a llamar antes de 4 s (la ficha nueva aún no llega, el intento no cambió):
// el reloj de la llamada anterior no corta la llamada nueva.
revisa(!C.vencio(intentoDelReloj: 3, intentoActual: 3, llamadaDelReloj: llamadaA, llamadaActual: llamadaB, conectando: true), "el reloj de una llamada anterior no vence tras empezar otra llamada")

revisa(C.fraseSinClaudio(conectado: false).contains("No pude pasarte con Claudio") && C.fraseSinClaudio(conectado: true).contains("Se cortó"), "Alma lo dice en una frase")
let f = C.ficha("FICHA", frase: C.fraseTrasCorte, charla: ["Juan: mándale el código a Flor", "Alma: ¿El del D7?"], porClaudio: false)
revisa(f.hasPrefix("FICHA\n\nSE CORTÓ LA CONEXIÓN") && f.contains("No saludes") && f.hasSuffix("Alma: ¿El del D7?"), "la conversación reabierta lleva lo último que se dijo y no saluda otra vez")
revisa(C.ficha("FICHA", frase: C.fraseSinClaudio(conectado: false), charla: [], porClaudio: true).contains("NO SE PUDO SEGUIR CON CLAUDIO") , "si fue por Claudio, lo sabe")
revisa(!C.ficha("FICHA", frase: "x", charla: [], porClaudio: false).contains("LO ÚLTIMO QUE SE DIJO"), "sin nada dicho, no inventa contexto")

// MARK: - El saludo se oye entero

let s0 = Date(timeIntervalSince1970: 2_000_000)
revisa(C.protegeSaludo(primero: "Hola, cuéntame.") && !C.protegeSaludo(primero: "  "), "se protege el saludo; si Juan ya hablaba (primer mensaje vacío), no")
revisa(C.saludoSigue(desde: s0, ahora: s0.addingTimeInterval(1), sono: false, finVoz: .distantPast), "antes de que llegue la voz: protegido (lo del micrófono no la corta)")
revisa(C.saludoSigue(desde: s0, ahora: s0.addingTimeInterval(2), sono: true, finVoz: s0.addingTimeInterval(3)), "mientras suena el saludo: protegido")
revisa(!C.saludoSigue(desde: s0, ahora: s0.addingTimeInterval(3.5), sono: true, finVoz: s0.addingTimeInterval(3)), "terminó de sonar: Juan ya puede hablar")
revisa(!C.saludoSigue(desde: s0, ahora: s0.addingTimeInterval(8), sono: false, finVoz: .distantPast), "si la voz nunca llega, a los 8 s se suelta")

// MARK: - La voz de Alma se oye (16-nov-2026: «todo el audio previo estaba en mute»)

revisa(C.volumenVoz == 1, "la voz de Alma suena entera: el micrófono en pausa y el modo chat ya no la bajan a 0")
revisa(C.aParlante(salida: "Receiver"), "si la voz sale por el auricular de oreja, se pasa al parlante")
revisa(!C.aParlante(salida: "Speaker") && !C.aParlante(salida: "BluetoothA2DPOutput") && !C.aParlante(salida: "BluetoothHFP") && !C.aParlante(salida: "Headphones") && !C.aParlante(salida: "CarAudio"), "parlante, audífonos, Bluetooth y el carro no se tocan")
revisa(C.volumenBajo(0) && C.volumenBajo(0.05) && !C.volumenBajo(0.1) && !C.volumenBajo(0.6), "volumen del teléfono casi en cero: se avisa")
revisa(C.avisoVolumen(volumen: 0.05, enLlamada: true) && !C.avisoVolumen(volumen: 0.05, enLlamada: false) && !C.avisoVolumen(volumen: 0.5, enLlamada: true), "aviso en pantalla: solo en llamada y con el volumen casi en cero")
revisa(C.vibrarVolumen(aviso: true, yaVibro: false) && !C.vibrarVolumen(aviso: true, yaVibro: true) && !C.vibrarVolumen(aviso: false, yaVibro: false), "vibra una sola vez por llamada")
revisa(C.pasoAppCerrada(ultimoPaso: nil, latido: nil, cerroJuan: true).hasPrefix("Cerraste la app a media llamada"), "si Juan la quitó de las apps abiertas, el paso lo dice (no es un fallo)")

// MARK: - El registro de pasos

var lista: [String] = []
for i in 0..<70 { lista = C.guardar(lista, "10:00:\(i) paso \(i)") }
revisa(lista.count == C.pasosGuardados && lista.last == "10:00:69 paso 69" && lista.first == "10:00:10 paso 10", "se guardan los últimos 60 pasos, también los de la llamada anterior")

// Guardia 18-nov-2026: los pasos del anillo no sacan a los de la voz.
var mix: [String] = []
for i in 0..<5 { mix = C.guardar(mix, "16:16:0\(i) Turno de Juan: \(i + 3) palabras") }
for i in 0..<100 { mix = C.guardar(mix, "16:17:\(i) Hay música sonando: no la pauso; el anillo vuelve cuando pare") }
revisa(mix.filter { C.esPasoAnillo($0) }.count == C.anilloGuardados, "del anillo quedan solo los últimos \(C.anilloGuardados)")
revisa(mix.filter { $0.contains("Turno de Juan") }.count == 5 && mix.first == "16:16:00 Turno de Juan: 3 palabras", "los pasos de la voz siguen ahí aunque el anillo mande 100")
revisa(mix.last == "16:17:99 Hay música sonando: no la pauso; el anillo vuelve cuando pare", "el último paso del anillo se guarda")
revisa(C.esPasoAnillo("10:00 Toque repetido ignorado: la llamada acaba de empezar") && !C.esPasoAnillo("10:00 Alma conectada · te escucha") && !C.esPasoAnillo("10:00 ElevenLabs cerró la voz (1006)") && !C.esPasoAnillo("10:00 Abriendo el micrófono (la música baja, no se pausa)") && C.esPasoAnillo("10:00 La música de otra app paró (fin): vuelve cuando Alma termine"), "se reconoce qué paso es del anillo")
let tj = Date()
revisa(C.esperaSinRespuesta(juan: tj, voz: nil, ahora: tj.addingTimeInterval(48)) == 48, "Juan habló y la voz nunca contestó: 48 s esperando")
revisa(C.esperaSinRespuesta(juan: tj, voz: tj.addingTimeInterval(2), ahora: tj.addingTimeInterval(48)) == nil, "si la voz contestó después, no hay espera")
revisa(C.esperaSinRespuesta(juan: nil, voz: nil, ahora: tj) == nil, "si Juan no habló, no hay espera")
revisa(C.notaCierre(juan: tj, voz: nil, ahora: tj.addingTimeInterval(48), palabras: 90).contains("90 palabras") && C.notaCierre(juan: nil, voz: nil, ahora: tj, palabras: 0).isEmpty, "la nota del cierre dice las palabras y la espera, o nada")

// MARK: - Sin «¿sigues ahí?» en calle ni conferencia (Juan, 17-nov-2026)

for f in ["¿Sigues ahí?", "¿Juan, sigues ahí?", "¿Estás ahí?", "¿Me escuchas?", "¿Hola?", "¿Juan?", "¿Sigues conmigo, Juan?",
          "¿Todavía estás ahí?", "Hola, ¿sigues ahí? Aquí estoy cuando quieras.", "¿Se cortó?", "¿SIGUES AHI?",
          "¿Me escuchas?", "¿Todo bien por ahí?", "¿Te perdí?", "¿Me oyes bien?", "¿Estás conmigo?", "¿Andas por ahí?",
          "¿Sigues por ahí?", "¿Hola, me oyes?"] {
    revisa(C.esPreguntaDeSilencio(f), "se calla: «\(f)»")
}
for f in ["Listo, ya agendé la limpieza del 1104 para mañana a las nueve.", "Hola, cuéntame.", "Entendido, te aviso.",
          "La reserva del 301 entra el viernes; el huésped dijo que sigue ahí hasta el domingo y pidió toallas extra para la noche.",
          "Juan, el pago ya entró.", ""] {
    revisa(!C.esPreguntaDeSilencio(f), "no se calla una respuesta de verdad: «\(f)»")
}

// MARK: - Se cortó con Juan esperando respuesta (Juan, 19-nov-2026: conferencia por Bluetooth, pidió algo y se cayó a los 11 s)
let tJ = Date(timeIntervalSince1970: 2_000_000)
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 23, reabiertas: 0, sinCreditos: false, esperando: true) == .reabrir, "conferencia y Juan esperaba respuesta: se reabre sola y Alma lo atiende")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 23, reabiertas: 0, sinCreditos: false, esperando: true) == .reabrir, "Modo calle y Juan esperaba: también se reabre")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 23, reabiertas: 0, sinCreditos: false, esperando: false) == .colgar, "conferencia sin nada pendiente: se cierra como siempre")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 23, reabiertas: 2, sinCreditos: false, esperando: true) == .fallar, "esperando, pero ya se reabrió dos veces: sin bucle")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 1, reabiertas: 0, sinCreditos: false, esperando: true) == .fallar, "esperando y se cayó al segundo de conectar: no se reabre")
revisa(C.juanEspera(juan: tJ, voz: nil, palabras: 8, ahora: tJ.addingTimeInterval(11)), "Juan pidió algo hace 11 s y Alma no respondió: espera")
revisa(!C.juanEspera(juan: tJ, voz: tJ.addingTimeInterval(3), palabras: 8, ahora: tJ.addingTimeInterval(11)), "Alma ya le respondió: no espera")
revisa(!C.juanEspera(juan: tJ, voz: nil, palabras: 1, ahora: tJ.addingTimeInterval(5)), "una sola palabra (un «mm») no cuenta como pedido")
revisa(!C.juanEspera(juan: tJ, voz: nil, palabras: 8, ahora: tJ.addingTimeInterval(C.esperaMaxima + 1)), "lo dijo hace mucho: ya no es lo que acaba de pedir")
revisa(!C.juanEspera(juan: nil, voz: nil, palabras: 0, ahora: tJ), "Juan no habló: no espera")
revisa(C.pedidoTrasCorteEsperando.contains("sin preguntarme de nuevo") && C.pedidoTrasCorteEsperando.contains("no digas nada"), "al reabrir lo atiende sin que Juan repita; si no era para ella, calla")
revisa(C.notaRuta(cambio: tJ, motivo: 4, salida: "Speaker", ahora: tJ.addingTimeInterval(11)).contains("cambió de ruta hace 11 s (motivo 4 → Speaker)"), "el corte dice si el audio cambió de ruta en los 15 s antes")
revisa(C.notaRuta(cambio: tJ, motivo: 4, salida: "Speaker", ahora: tJ.addingTimeInterval(40)).isEmpty, "un cambio de ruta viejo no se anota")
revisa(C.notaRuta(cambio: nil, motivo: 0, salida: "", ahora: tJ).isEmpty, "sin cambio de ruta: nada")

// MARK: - Juan dictando en conferencia (guardia 20-nov-2026: colgó a Juan a media instrucción de 3 min, «tope» a los 180 s)
// conv_4601…: Alma terminó de hablar a los 88 s (lo último escrito, 00:19:13); Juan dictó sin parar y ElevenLabs no cerró su
// turno. A los 268 s (00:22:13, 180 s después) la app tomó su voz como ruido y colgó.
func dictado(sonido: TimeInterval, desde: TimeInterval = 86, juan: TimeInterval? = 87) -> SuenoCalle.Momentos {
    var m = momentos(alma: 88, juan: juan, sonido: sonido); m.sonidoDesde = t0.addingTimeInterval(desde); return m
}
func decideConf(_ m: SuenoCalle.Momentos, a s: TimeInterval, conDictado: Bool = true) -> SuenoCalle.Motivo? {
    SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(s), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa,
                       duro: duro, dictado: conDictado ? C.ruidoDictado : nil)
}
revisa(decideConf(dictado(sonido: 267.7), a: 268, conDictado: false) == .tope, "antes: a los 180 s sin nada escrito la voz de Juan era «ruido» y colgaba (00:22:13)")
var dicta: [SuenoCalle.Motivo?] = []
for s in stride(from: 89.0, through: 300.0, by: 0.5) { dicta.append(decideConf(dictado(sonido: s - 0.3), a: s)) }
revisa(dicta.allSatisfy { $0 == nil }, "ahora: Juan dicta sin parar de 00:19:13 a 00:22:13 y más: la llamada NO se cierra")
revisa(SuenoCalle.dictando(dictado(sonido: 267.7), ahora: t0.addingTimeInterval(268)), "lo reconoce como Juan dictando")
revisa(decideConf(dictado(sonido: 150), a: 154) == nil, "se detiene 4 s a pensar a media instrucción: el tope duro no lo corta")
revisa(decideConf(dictado(sonido: 150), a: 158) == .tope, "se calló 8 s pasado el tope: ya terminó, cierra como siempre")
revisa(decideConf(dictado(sonido: 88 + C.ruidoDictado + 0.7), a: 88 + C.ruidoDictado + 1) == .tope, "6 min de sonido sin nada escrito: cierra igual (créditos)")
revisa(C.ruidoDictado == 360, "el dictado cuenta como Juan hasta 6 min")
revisa(!SuenoCalle.dictando(dictado(sonido: 200, desde: 150), ahora: t0.addingTimeInterval(201)), "un sonido que empezó 1 min después de lo último escrito no es dictado (es ruido)")
revisa(!SuenoCalle.dictando(dictado(sonido: 200, juan: 180), ahora: t0.addingTimeInterval(201)), "si siguen llegando palabras mientras suena (una reunión) no es dictado")
revisa(!SuenoCalle.dictando(momentos(alma: 88, sonido: 200), ahora: t0.addingTimeInterval(201)), "sin saber desde cuándo suena: no es dictado")
var reunion2: [SuenoCalle.Motivo?] = []   // la reunión de antes, ahora sabiendo desde cuándo suena: el tope duro sigue cerrando
for s in stride(from: 6.0, through: 300.0, by: 0.5) {
    let resto = s.truncatingRemainder(dividingBy: 6)
    var m = momentos(alma: 5, juan: s - 1, sonido: resto < 4 ? s - resto : s - 0.3); m.sonidoDesde = t0.addingTimeInterval(6)
    reunion2.append(decideConf(m, a: s))
}
revisa(reunion2.contains(SuenoCalle.Motivo.tope), "una reunión (llegan sus palabras) se sigue cerrando con el tope duro")
revisa(SuenoCalle.decidir(dictado(sonido: 267.7), ahora: t0.addingTimeInterval(268), silencio: 6, tope: 45, ruido: SuenoCalle.soloRuido) == .tope, "el Modo calle no cambia (sin dictado)")
revisa(C.pasoCierre("tope", calle: false, conferencia: true, hablando: true).contains("(tope, cerró con Juan hablando)"), "si cierra con Juan sonando, el paso lo dice para la guardia")
revisa(C.pasoCierre("tope", calle: false, conferencia: true) == "Conferencia: la llamada se cierra sola (tope) y vuelve a escuchar «Alma»", "sin nadie hablando, el paso de siempre")

// Guardia 20-nov-2026: en la calle con la Guía de camino otra app tomó el audio (motivo 0) y la conferencia colgó en el acto (1006).
revisa(C.esperaTrasInterrupcion(continua: true, motivo: 0, telefono: false), "conferencia o calle y otra app toma el audio: espera a que vuelva, no cuelga en el acto")
revisa(C.esperaTrasInterrupcion(continua: true, motivo: nil, telefono: false), "sin motivo de iOS también espera")
revisa(!C.esperaTrasInterrupcion(continua: true, motivo: 0, telefono: true), "con una llamada de teléfono cuelga como antes")
revisa(!C.esperaTrasInterrupcion(continua: true, motivo: 1, telefono: false), "si iOS suspendió la app (motivo 1) no espera")
revisa(!C.esperaTrasInterrupcion(continua: false, motivo: 0, telefono: false), "llamada normal en segundo plano y sin cambio de ruta: cuelga como antes")
// Guardia 18-dic-2026 (Hub #1877 parte 2): llamada normal, app a la vista, motivo 0, pegada a un cambio de salida: colgó en el acto.
revisa(C.esperaTrasInterrupcion(continua: false, motivo: 0, telefono: false, aLaVista: true), "llamada normal con la app a la vista: espera a que vuelva el audio")
revisa(C.esperaTrasInterrupcion(continua: false, motivo: 0, telefono: false, pegadaARuta: true), "llamada normal pegada a un cambio de salida (en segundo plano): también espera")
revisa(!C.esperaTrasInterrupcion(continua: false, motivo: 0, telefono: true, aLaVista: true), "llamada normal con una llamada de teléfono: cuelga como antes")
revisa(!C.esperaTrasInterrupcion(continua: false, motivo: 1, telefono: false, aLaVista: true), "motivo 1 (iOS suspendió la app): no espera")
revisa(C.intentaVolverAlVencer(continua: false, aLaVista: true, pegadaARuta: false, telefono: false), "al vencer la espera, la llamada normal a la vista intenta tomar el audio una vez")
revisa(C.intentaVolverAlVencer(continua: true, aLaVista: false, pegadaARuta: true, telefono: false), "conferencia con cambio de ruta: igual que antes")
revisa(!C.intentaVolverAlVencer(continua: true, aLaVista: true, pegadaARuta: false, telefono: false), "conferencia sin cambio de ruta: no cambia (cuelga como antes)")
revisa(!C.intentaVolverAlVencer(continua: false, aLaVista: true, pegadaARuta: true, telefono: true), "con llamada de teléfono nunca")
revisa(C.porQueNoEspera(hablando: true, continua: false, motivo: 0, telefono: false).contains("segundo plano"), "llamada normal que no espera: el registro dice por qué")
revisa(C.porQueNoEspera(hablando: true, continua: false, motivo: 0, telefono: false, aLaVista: true).isEmpty, "llamada normal a la vista: espera")
let notaA = C.notaAudio(ultimo: "el Modo calle (no se mezcla)", hace: 3, otraSuena: true, callarOtras: true)
revisa(notaA.count <= 120 && notaA.contains("lo pidió el Modo calle") && notaA.contains("hace 3 s") && notaA.contains("otra app suena"), "el paso aparte dice quién pidió el audio y cabe en el registro")
revisa(!C.esPasoAnillo(notaA) && !C.esPasoAnillo(C.notaAudio(ultimo: nil, hace: nil, otraSuena: false, callarOtras: false)), "el paso del audio no cuenta como paso del anillo")
revisa(C.notaAudio(ultimo: nil, hace: nil, otraSuena: false, callarOtras: false).contains("lo pidió ?"), "sin dato: lo dice con «?»")
revisa(C.esperaInterrupcion >= 5 && C.esperaInterrupcion <= 20, "la espera es de unos segundos (de fábrica 10)")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 400, reabiertas: 0, sinCreditos: false, interrumpida: true) == .reabrir, "conferencia: si la conexión se cayó durante la interrupción y el audio volvió, se reabre")
revisa(C.trasCorte(claudio: false, calle: true, conferencia: false, conectada: 400, reabiertas: 0, sinCreditos: false, interrumpida: true) == .reabrir, "Modo calle: igual")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 400, reabiertas: 2, sinCreditos: false, interrumpida: true) == .fallar, "tras la interrupción, como mucho dos veces")
revisa(C.trasCorte(claudio: false, calle: false, conferencia: true, conectada: 400, reabiertas: 0, sinCreditos: false) == .colgar, "sin interrupción ni pedido, la conferencia cuelga como antes")
revisa(C.pedidoTrasInterrupcion.contains("no digas nada y sigue escuchando"), "al reabrir tras la interrupción, si Juan estaba en pausa Alma se queda callada")

// MARK: - Juan le contestó a Alma y ella no responde (guardia 20-nov-2026, conv_1601…: «tope» a los 60 s y el pedido se perdió)
// Alma terminó de preguntar «¿qué le digo?» a los 5 s; el turno de Juan llegó a los 13 s y ElevenLabs nunca le respondió.
let tS = Date(timeIntervalSince1970: 3_000_000)
func sinResp(a s: TimeInterval, juan: TimeInterval? = 13, respondio: TimeInterval? = nil, alma: TimeInterval = 5, palabras: Int = 4,
             recordado: Bool = false, puede: Bool = true) -> C.SinRespuesta? {
    C.sinRespuesta(juan: juan.map { tS.addingTimeInterval($0) }, respondio: respondio.map { tS.addingTimeInterval($0) }, alma: tS.addingTimeInterval(alma),
                   palabras: palabras, ahora: tS.addingTimeInterval(s), recordado: recordado, puedeReabrir: puede)
}
revisa(sinResp(a: 15) == .esperar, "Juan le contestó a Alma hace 2 s: se espera su respuesta")
revisa(sinResp(a: 23) == .recordar, "10 s sin respuesta: la app le recuerda a Alma")
revisa(sinResp(a: 25, recordado: true) == .esperar, "el recordatorio va una sola vez")
revisa(sinResp(a: 33, recordado: true) == .reabrir, "20 s sin respuesta: se reabre la conversación con lo último dicho")
revisa(sinResp(a: 33, recordado: true, puede: false) == .esperar, "si ya no se puede reabrir (o Alma usó skip_turn), solo se espera")
revisa(sinResp(a: 13 + C.esperaMaxima) == nil, "pasados 45 s del turno vuelven las reglas de siempre (sin bucle ni créditos de más)")
revisa(sinResp(a: 23, respondio: 18) == nil, "Alma respondió (o usó una herramienta): nada que hacer")
revisa(sinResp(a: 23, alma: -30) == nil, "charla que no sigue a lo que dijo Alma (una reunión): no es una respuesta para ella")
revisa(sinResp(a: 23, juan: nil) == nil, "sin turno de Juan: nada")
revisa(sinResp(a: 23, palabras: 1) == .recordar, "una respuesta de una palabra («sí», «Flor») también cuenta")
revisa(sinResp(a: 23, palabras: 0) == nil, "un turno vacío no cuenta")
// Guardia 27-nov-2026 (conv_6601…): frase larga de Juan; respuesta de Alma (s=37) y herramienta (s=39) llegaron ANTES del turno
// escrito (s=39). Antes: a los 10 s recordaba y a los 20 s reabría con la secretaria trabajando.
func sinResp2(a s: TimeInterval, respondio: TimeInterval?, palabras: Int = 61, herramienta: Bool = false, recordado: Bool = false) -> C.SinRespuesta? {
    C.sinRespuesta(juan: tS.addingTimeInterval(39), respondio: respondio.map { tS.addingTimeInterval($0) }, alma: tS.addingTimeInterval(30),
                   palabras: palabras, ahora: tS.addingTimeInterval(s), recordado: recordado, puedeReabrir: true, herramienta: herramienta)
}
revisa(sinResp2(a: 49, respondio: 38.9, herramienta: true) == nil, "respuesta → herramienta → turno: con la herramienta corriendo no se recuerda")
revisa(sinResp2(a: 59, respondio: 38.9, herramienta: true, recordado: true) == nil, "ni se reabre a los 20 s mientras la secretaria trabaja")
revisa(sinResp2(a: 49, respondio: 37) == nil, "turno largo: la respuesta que llegó 2 s antes del turno escrito cuenta como respuesta")
revisa(sinResp2(a: 49, respondio: 35) == .recordar, "pero una de 4 s antes es de antes: sigue la guardia")
revisa(sinResp2(a: 49, respondio: 37, palabras: 2) == .recordar, "turno corto («sí»): una respuesta de antes no cuenta, sigue la guardia")
revisa(sinResp(a: 23, respondio: 18) == nil && sinResp(a: 23) == .recordar, "sin herramienta y sin respuesta cerca: igual que antes")
// Con Alma debiéndole la respuesta, ni el tope (60 s) ni el silencio cuelgan; sin eso, colgaba a los 60 s (lo de 9:18).
let callado13 = momentos(alma: 5, juan: 13, sonido: 13)
revisa(decideConf(callado13, a: 66, conDictado: false) == .tope, "antes: a los 60 s sin que Alma hable cerraba por tope aunque Juan esperaba")
revisa(SuenoCalle.decidir(callado13, ahora: t0.addingTimeInterval(66), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa,
                          duro: duro, dictado: C.ruidoDictado, juanEspera: true) == nil, "ahora: con Juan esperando respuesta no cierra")
revisa(SuenoCalle.decidir(callado13, ahora: t0.addingTimeInterval(200), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa,
                          duro: duro, dictado: C.ruidoDictado, juanEspera: true) == nil, "tampoco el tope duro")
revisa(C.recordatorio.contains("si no era para ti, no digas nada"), "el recordatorio deja callada a Alma si no era para ella")
revisa(C.recordarTras < C.reabrirTras && C.reabrirTras < C.esperaMaxima, "recuerda, luego reabre, y todo antes de que venza la espera")
// Guardia 20-nov-2026 (Maricarmen): la espera también con la voz local, y lo que no sonó se repite al volver el audio.
revisa(C.porQueNoEspera(hablando: true, continua: true, motivo: 0, telefono: false).isEmpty, "conferencia con Maricarmen (voz local, hablando): espera")
revisa(C.porQueNoEspera(hablando: false, continua: true, motivo: 0, telefono: false).contains("no estaba conectada"), "si no espera, el registro dice por qué")
revisa(C.porQueNoEspera(hablando: true, continua: true, motivo: 1, telefono: false).contains("suspendió"), "motivo 1: lo dice")
let tI = Date(timeIntervalSince1970: 1_000_000)
revisa(C.repetirTrasInterrupcion(empezoDecir: tI.addingTimeInterval(3), finVoz: nil, interrumpida: tI), "Maricarmen contestó durante la interrupción: al volver el audio lo repite")
revisa(C.repetirTrasInterrupcion(empezoDecir: tI.addingTimeInterval(-2), finVoz: tI.addingTimeInterval(1), interrumpida: tI), "la cortó a media frase: la repite")
revisa(C.repetirTrasInterrupcion(empezoDecir: tI.addingTimeInterval(-2), finVoz: nil, interrumpida: tI), "todavía la estaba diciendo: la repite")
revisa(!C.repetirTrasInterrupcion(empezoDecir: tI.addingTimeInterval(-9), finVoz: tI.addingTimeInterval(-4), interrumpida: tI), "lo que ya había sonado entero no se repite")
revisa(!C.repetirTrasInterrupcion(empezoDecir: nil, finVoz: nil, interrumpida: tI), "si no había dicho nada, vuelve a escuchar")

// Guardia Hub #907 parte 2: si el socket se cae (1006), cuánto llevaba ElevenLabs sin mandar nada.
let tR = Date(timeIntervalSince1970: 2_000_000)
revisa(C.notaSilencioRed(ultimo: tR.addingTimeInterval(-2), ahora: tR).isEmpty, "la red estaba viva (mensaje hace 2 s): no se anota")
revisa(C.notaSilencioRed(ultimo: tR.addingTimeInterval(-28), ahora: tR).contains("28 s sin mandar nada"), "28 s callada antes del corte: lo dice")
revisa(C.notaSilencioRed(ultimo: .distantPast, ahora: tR).contains("no había mandado nada"), "sin ningún mensaje: lo dice")

// Guardia 2-dic-2026 (en el carro): iOS interrumpió 2 s después de pasar al Bluetooth y no avisó que terminó; a los 10 s colgó.
let tCarro = Date()
revisa(C.volverAlCambiarRuta(cambioRuta: tCarro, interrumpida: tCarro.addingTimeInterval(2), telefono: false), "interrupción 2 s después de cambiar al Bluetooth del carro: intenta volver una vez antes de colgar")
revisa(C.volverAlCambiarRuta(cambioRuta: tCarro.addingTimeInterval(1), interrumpida: tCarro, telefono: false), "el cambio de ruta llegó justo después de la interrupción: también")
revisa(!C.volverAlCambiarRuta(cambioRuta: tCarro, interrumpida: tCarro.addingTimeInterval(2), telefono: true), "con una llamada de teléfono no se intenta: cuelga como antes")
revisa(!C.volverAlCambiarRuta(cambioRuta: tCarro, interrumpida: tCarro.addingTimeInterval(8), telefono: false), "un cambio de ruta de hace 8 s no cuenta: otra app tomó el audio, cuelga como antes")
revisa(!C.volverAlCambiarRuta(cambioRuta: nil, interrumpida: tCarro, telefono: false), "sin cambio de ruta: cuelga como antes")

// Guardia 5-dic-2026 (Hub #1178 parte 3): conferencia, Alma abre para un aviso y calla en t=4; Juan le pregunta algo por el
// manos libres (Bluetooth HFP) de t=7 a t=11, bajito (0,012 en el micrófono del carro; el ruido aprendido, 0,003), y su texto
// llega en t=11. Antes la app solo contaba como voz lo que pasaba de 0,02: a los 6 s del aviso (t=10) cerraba con Juan hablando.
let calleAviso = C.tiempos(calle: false, conferencia: true, porAviso: true, juanHablo: false, deCalle: calle, deConferencia: conf)!
func simulaAviso(manosLibres: Bool) -> (cierre: TimeInterval?, juanHablo: Bool) {
    var sonido: TimeInterval?, juan: TimeInterval?
    let umbral = EcoManosLibres.umbralVoz(manosLibres: manosLibres, piso: 0.003)
    for paso in stride(from: 0.5, through: 40.0, by: 0.5) {
        let rms: Float = paso >= 7 && paso <= 11 ? 0.012 : 0.003   // Juan bajito por el carro; el resto, el ruido de fondo
        if paso > 4 && rms > umbral { sonido = paso }
        if paso == 11 { juan = paso }                                 // llega su texto (user_transcript)
        let tc = juan == nil ? calleAviso : conf                     // con el texto de Juan pasa a los segundos de conferencia
        let m = momentos(alma: 4, juan: juan, sonido: sonido)
        if let _ = SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(paso), silencio: tc.silencio, tope: tc.tope, ruido: tc.ruido, pausa: tc.pausa) {
            return (paso, juan != nil)
        }
    }
    return (nil, juan != nil)
}
let avisoAntes = simulaAviso(manosLibres: false)
revisa(avisoAntes.cierre == 10 && !avisoAntes.juanHablo, "lo que vivió Juan: con el umbral de siempre la voz bajita no cuenta y cierra a los 6 s (t=10), a media pregunta")
let avisoAhora = simulaAviso(manosLibres: true)
revisa(avisoAhora.cierre == nil && avisoAhora.juanHablo, "por el manos libres su voz bajita sí cuenta: no cierra mientras habla y llega su pregunta")
revisa(EcoManosLibres.umbralVoz(manosLibres: false, piso: 0.05) == 0.02, "sin manos libres el nivel de voz es el de siempre (0,02)")
revisa(EcoManosLibres.umbralVoz(manosLibres: true, piso: 0.003) == 0.008, "manos libres en silencio: cuenta como voz desde 0,008")
revisa(abs(EcoManosLibres.umbralVoz(manosLibres: true, piso: 0.007) - 0.014) < 0.0001, "manos libres con ruido: el doble del ruido aprendido")
revisa(EcoManosLibres.umbralVoz(manosLibres: true, piso: 0.06) == 0.02, "con mucho ruido nunca pasa del de siempre (0,02)")

// Guardia 7-dic-2026 (conv_8101…, conferencia): Juan dijo «eso es un 6», Alma respondió; luego ElevenLabs mandó «...» y la
// app calló el «¿Sigues ahí?». Antes: recordatorio a los 10 s y llamada reabierta a los 20 s sin nada pendiente.
revisa(C.esTurnoReal("eso es un 6") && C.esTurnoReal("sí") && C.esTurnoReal("6"), "un turno con palabras o números es real")
revisa(!C.esTurnoReal("...") && !C.esTurnoReal("…") && !C.esTurnoReal("  ") && !C.esTurnoReal(""), "el silencio «...» de ElevenLabs no es un turno real")
revisa(!C.esTurnoReal(C.recordatorio) && !C.esTurnoReal(C.pedidoTrasCorteEsperando), "las notas de la app (entre paréntesis) no son turnos de Juan")
var vg = C.VigiaRespuesta()
func vigiaDecide(_ v: C.VigiaRespuesta, a s: TimeInterval, recordado: Bool = false) -> C.SinRespuesta? {
    C.sinRespuesta(juan: v.turnoJuan, respondio: v.respondio, alma: tS.addingTimeInterval(10), palabras: v.palabras,
                   ahora: tS.addingTimeInterval(s), recordado: recordado, puedeReabrir: true)
}
revisa(vg.turno("eso es un 6", ahora: tS.addingTimeInterval(5)), "turno real de Juan (s5): arma el vigilante")
vg.respuesta(ahora: tS.addingTimeInterval(8))                                   // Alma respondió a los 3 s (s8), terminó de hablar s10
revisa(!vg.turno("...", ahora: tS.addingTimeInterval(15)), "turno «...» (s15): no arma el vigilante")
revisa(vg.turnoJuan == tS.addingTimeInterval(5) && vg.palabras == 4, "el último turno real sigue siendo «eso es un 6»")
vg.respuesta(ahora: tS.addingTimeInterval(16))                                  // «¿Sigues ahí?» callado por la app: igual cuenta
for s in [25.0, 26, 35, 37, 48] { revisa(vigiaDecide(vg, a: s) == nil, "s\(Int(s)): ni nota ni reabrir (el último turno real ya tuvo respuesta)") }
// Lo de antes, para ver la diferencia: «...» contaba como turno (s15) y la respuesta callada no contaba (última: s8).
revisa(C.sinRespuesta(juan: tS.addingTimeInterval(15), respondio: tS.addingTimeInterval(8), alma: tS.addingTimeInterval(10), palabras: 1,
                      ahora: tS.addingTimeInterval(26), recordado: false, puedeReabrir: true) == .recordar, "antes: a los 10 s del «...» salía la nota")
// Y la guardia sigue viva para un turno real sin respuesta.
var vg2 = C.VigiaRespuesta()
vg2.turno("eso es un 6", ahora: tS.addingTimeInterval(13))
revisa(vigiaDecide(vg2, a: 23) == .recordar && vigiaDecide(vg2, a: 33, recordado: true) == .reabrir, "turno real sin respuesta: recordatorio a los 10 s y reabrir a los 20 s, como siempre")
vg2.turno("...", ahora: tS.addingTimeInterval(20))
revisa(vg2.turnoJuan == tS.addingTimeInterval(13), "un «...» después no borra el turno real pendiente")

// Encargo en espera (guardia 13-dic-2026, Decisión 054): Alma calla (skip_turn) esperando el resultado y el tope colgaba antes.
func decideEncargo(_ m: SuenoCalle.Momentos, a s: TimeInterval, encargo: Bool) -> SuenoCalle.Motivo? {
    SuenoCalle.decidir(m, ahora: t0.addingTimeInterval(s), silencio: conf.silencio, tope: conf.tope, ruido: conf.ruido, pausa: conf.pausa, duro: duro, encargo: encargo)
}
let enEspera = SuenoCalle.Momentos(conectada: t0, finVozAlma: t0.addingTimeInterval(10), vozJuan: t0.addingTimeInterval(5),
                                   sonido: .distantPast, herramientaDesde: nil, finHerramienta: t0.addingTimeInterval(10))
revisa(decideEncargo(enEspera, a: 86, encargo: true) == nil, "conferencia + encargo en espera + 76 s sin voz de Alma: no cuelga")
revisa(decideEncargo(enEspera, a: 86, encargo: false) == .tope, "sin encargo, el tope cuelga como antes")
revisa(decideEncargo(enEspera, a: 130, encargo: true) == nil, "el tope duro tampoco cuelga con encargo")
let trabada = SuenoCalle.Momentos(conectada: t0, finVozAlma: t0.addingTimeInterval(10), vozJuan: t0.addingTimeInterval(5),
                                  sonido: .distantPast, herramientaDesde: t0.addingTimeInterval(10), finHerramienta: t0.addingTimeInterval(10))
revisa(decideEncargo(trabada, a: 110, encargo: true) == .tope, "una herramienta trabada sigue cerrando")

// Guardia 16-dic-2026 (Hub #1526, parte 4): se cortó a media frase de Juan y su voz se perdía.
revisa(C.turnoAlCorte(vozJuanSeg: 3, desdeVozJuan: 1, desdeVozAlma: nil) == .juan, "3 s de voz de Juan, la última hace 1 s: se cortó mientras Juan hablaba")
revisa(C.turnoAlCorte(vozJuanSeg: 3, desdeVozJuan: 1, desdeVozAlma: 8) == .juan, "Alma habló antes que él: sigue siendo el turno de Juan")
revisa(C.turnoAlCorte(vozJuanSeg: 0.1, desdeVozJuan: 1, desdeVozAlma: nil) == .nadie, "0,1 s de voz no es un turno")
revisa(C.turnoAlCorte(vozJuanSeg: 3, desdeVozJuan: 1, desdeVozAlma: 0) == .alma, "Alma sonaba: el turno era de ella")
revisa(C.turnoAlCorte(vozJuanSeg: 3, desdeVozJuan: 10, desdeVozAlma: nil) == .nadie, "la última voz de Juan fue hace 10 s: ya no hablaba")
revisa(C.minVozTurno == 0.25 && C.maxReenvio == 30, "umbral de 0,25 s (como RespaldoReglas.minDicho) y hasta 30 s de reenvío")
let fichaHablaba = C.ficha("Q", frase: "", charla: ["Juan: hola"], porClaudio: false, juanHablaba: true)
revisa(fichaHablaba.contains("SE CORTÓ MIENTRAS JUAN TE HABLABA"), "la ficha avisa que se cortó mientras Juan hablaba")
revisa(fichaHablaba.range(of: "sigue exactamente donde iban")!.lowerBound < fichaHablaba.range(of: "SE CORTÓ MIENTRAS JUAN")!.lowerBound
       && fichaHablaba.range(of: "SE CORTÓ MIENTRAS JUAN")!.lowerBound < fichaHablaba.range(of: "LO ÚLTIMO QUE SE DIJO")!.lowerBound, "la nota va entre «sigue exactamente donde iban» y lo último que se dijo")
revisa(!C.ficha("Q", frase: "", charla: [], porClaudio: false).contains("SE CORTÓ MIENTRAS JUAN TE HABLABA"), "sin juanHablaba la ficha no lo dice")
revisa(C.causaCambio(desdeRuta: nil, desdeRed: 5) == "red", "el corte vino de un cambio de red")
revisa(C.causaCambio(desdeRuta: 20, desdeRed: nil) == "salida", "el corte vino de un cambio de salida de audio")
revisa(C.causaCambio(desdeRuta: 20, desdeRed: 5) == "red" && C.causaCambio(desdeRuta: 2, desdeRed: 5) == "salida", "si fueron los dos, el más reciente")
revisa(C.causaCambio(desdeRuta: nil, desdeRed: nil) == nil && C.causaCambio(desdeRuta: 200, desdeRed: 60) == nil, "sin cambio reciente no nombra ninguno")
revisa(C.notaRed(cambio: nil, de: "wifi → datos", ahora: t0) == "", "sin cambio de red, sin nota")
revisa(C.notaRed(cambio: t0.addingTimeInterval(-4), de: "wifi → datos", ahora: t0) == " · la red cambió hace 4 s (wifi → datos)", "el cierre dice de qué a qué cambió la red")
revisa(C.notaRed(cambio: t0.addingTimeInterval(-120), de: "wifi → datos", ahora: t0) == "", "un cambio viejo no va en la nota")

// Los pasos salen a media llamada (guardia 16-dic-2026, Hub #1526 parte 4): si la app se cierra, el Hub ya tiene el rastro.
let p0 = Date(timeIntervalSince1970: 1_000_000)
revisa(!C.mandarPasosEnLlamada(hablando: false, ultimoEnvio: .distantPast, ahora: p0, forzar: true), "sin llamada no salen pasos a media llamada")
revisa(C.mandarPasosEnLlamada(hablando: true, ultimoEnvio: .distantPast, ahora: p0, forzar: true), "al conectar salen los pasos")
revisa(!C.mandarPasosEnLlamada(hablando: true, ultimoEnvio: p0, ahora: p0.addingTimeInterval(19), forzar: false), "a los 19 s todavía no")
revisa(C.mandarPasosEnLlamada(hablando: true, ultimoEnvio: p0, ahora: p0.addingTimeInterval(20), forzar: false), "a los 20 s salen")
revisa(!C.mandarPasosEnLlamada(hablando: true, ultimoEnvio: p0, ahora: p0.addingTimeInterval(2), forzar: true), "un aviso de la guía a los 2 s del último envío espera")
revisa(C.mandarPasosEnLlamada(hablando: true, ultimoEnvio: p0, ahora: p0.addingTimeInterval(4), forzar: true), "un aviso de la guía a los 4 s sale ya")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
