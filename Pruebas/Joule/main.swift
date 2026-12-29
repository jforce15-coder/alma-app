// Pruebas del Joule (Alma/JouleReglas.swift): los bytes de cada mensaje, leer lo que manda el Joule, su dirección en el
// anuncio, el paso que se muestra, el registro sin la llave y el paro forzado (cuándo se pregunta, el paro pendiente).
//   swiftc Alma/JouleReglas.swift Pruebas/Joule/main.swift -o /tmp/joule && /tmp/joule
// Las corre el robot en cada PR (testflight.yml, «Probar el Joule»).
// Los vectores salen del protobuf de joule-ble (joule.proto, el mismo descriptor que usan tests/test_proto.py y
// tests/test_client.py): se armó cada mensaje con los mismos campos que pone client.py y se copiaron sus bytes.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias J = JouleReglas
let h = J.hex
let manija: UInt32 = 0x1234_5678

// MARK: - Mensajes de servicio (manija 2389, «ABCDABCD», destinatario "0")

revisa(h(J.keepAlive(destino: J.destinoFijo)) == "0d550900002a084142434441424344320130c20400", "KeepAlive igual que joule-ble")
revisa(h(J.identificar(destino: J.destinoFijo)) == "0d550900002a084142434441424344320130c20900", "identificar igual que joule-ble")
revisa(h(J.describirFeed(destino: J.destinoFijo)) == "0d550900002a084142434441424344320130fa05020801", "describeFeedRequest COOK_DATA")
revisa(h(J.empezarFeed(destino: J.destinoFijo)) == "0d550900002a084142434441424344320130b204020801", "beginLiveFeed COOK_DATA")
revisa(h(J.empezarLlave(destino: J.destinoFijo)) == "0d550900002a084142434441424344320130c20700", "StartKeyExchangeRequest")
revisa(h(J.mandarLlave([1, 2, 3, 4, 5, 6, 7, 8], destino: J.destinoFijo)) == "0d550900002a08414243444142434432013092080a0a080102030405060708", "SubmitKeyRequest con la llave")
revisa(h(J.keepAlive(destino: [])).hasSuffix("3200c20400"), "con destinatario vacío, el campo 6 va vacío")

// MARK: - Órdenes de cocina (manija al azar, remitente y destinatario vacíos)

revisa(h(J.iniciar(tempC: 56, feed: 7, secuencia: 42, manija: manija)) == "0d785634122a00320092030d0a070d0000604228001007182a", "iniciar a 56 °C con feed y secuencia")
revisa(h(J.iniciar(tempC: 56, feed: 0, secuencia: 0, manija: manija)) == "0d785634122a00320092030b0a070d0000604228001001", "sin feed todavía: feedId = COOK_DATA y sin secuencia")
revisa(h(J.cambiarTemperatura(tempC: 58, manija: manija)) == "0d785634122a003200a2030715000068422001", "cambiar a 58 °C mientras cocina")
revisa(h(J.ponerTiempo(segundos: 3600, tempC: 56, manija: manija)) == "0d785634122a003200a2030a08901c15000060422001", "la comida entró: 1 h a 56 °C")
revisa(h(J.parar(feed: 7, secuencia: 42, manija: manija)) == "0d785634122a003200e203041007182a", "parar con feed y secuencia")
revisa(h(J.parar(feed: 0, secuencia: 0, manija: manija)) == "0d785634122a003200e20300", "parar sin feed: mensaje vacío")
revisa(h(J.borrarError(manija: manija)) == "0d785634122a003200c20600", "borrar el error")
revisa(h(J.soltarComida(manija: manija)) == "0d785634122a003200b20600", "DropFoodRequest vacío")
let m1 = J.manijaAlAzar(), m2 = J.manijaAlAzar()
revisa(m1 >= 1 && m1 <= 0x7FFF_FFFF && m2 >= 1 && m2 <= 0x7FFF_FFFF, "la manija al azar va de 1 a 2^31-1")

// MARK: - Leer lo que manda el Joule

let dp = J.lectura(J.bytes("2a084a4f554c45313233d2051a0807102a200055cdcc5d42580360b009950333336742b003fe08"))
revisa(dp?.remitente == Array("JOULE123".utf8), "el remitente del Joule se lee (pasa a ser el destinatario)")
revisa(dp?.punto?.aguaC == 55.45 && dp?.punto?.calentadorC == 57.8, "la temperatura del agua y del calentador")
revisa(dp?.punto?.paso == 3 && dp?.punto?.restante == 1200 && dp?.punto?.error == 0, "paso COOK, 1200 s y sin error")
revisa(dp?.punto?.feed == 7 && dp?.punto?.secuencia == 42 && dp?.punto?.motorRPM == 1150, "feed, secuencia y motor")
let neg = J.lectura(J.bytes("d20513550000ac415801b003fbffffffffffffffff01"))
revisa(neg?.punto?.motorRPM == -5 && neg?.punto?.aguaC == 21.5 && neg?.punto?.paso == 1, "int32 negativo (10 bytes) y precalentando")
revisa(J.lectura(J.bytes("9a03020800"))?.respuestas[J.Campo.iniciarR] == 0, "StartProgramReply bien")
revisa(J.lectura(J.bytes("9a03020808"))?.respuestas[J.Campo.iniciarR] == J.estadoInvalido, "StartProgramReply con estado inválido (8)")
revisa(J.lectura(J.bytes("ea03020800"))?.respuestas[J.Campo.pararR] == 0, "StopCirculatorReply")
revisa(J.lectura(J.bytes("aa03020800"))?.respuestas[J.Campo.cambiarR] == 0, "UpdateProgramReply")
revisa(J.lectura(J.bytes("9a08020800"))?.respuestas[J.Campo.mandarLlaveR] == 0, "SubmitKeyReply")
let kx = J.lectura(J.bytes("ca070c0a0801020304050607081000"))
revisa(kx?.llave == [1, 2, 3, 4, 5, 6, 7, 8] && kx?.respuestas[J.Campo.empezarLlaveR] == 0, "StartKeyExchangeReply trae la llave")
let idr = J.lectura(J.bytes("2a0c63646636653062346637356432084142434441424344ca09130a06436f63696e611205372e3130301a024a37"))
revisa(idr?.identidad == J.Identidad(nombre: "Cocina", firmware: "7.100", hardware: "J7", modelo: ""), "identificación: nombre, firmware y hardware")
revisa(idr?.remitente == Array("cdf6e0b4f75d".utf8) && idr?.respuestas[J.Campo.identificarR] == 0, "la identificación cuenta como respuesta")
revisa(J.lectura([0x01, 0x00, 0x00, 0x00]) == nil, "un aviso de 4 bytes no se toma por mensaje")
revisa(J.lectura(Array(J.bytes("9a03020800").prefix(3))) == nil, "un mensaje cortado no se toma por bueno")
revisa(J.lectura([]) == nil, "vacío no es mensaje")
// Ida y vuelta: lo que se arma se vuelve a leer.
let ida = J.campos(J.iniciar(tempC: 60, feed: 9, secuencia: 3, manija: manija)) ?? []
revisa(ida.map { $0.0 } == [1, 5, 6, 50], "el sobre va en orden: manija, remitente, destinatario, mensaje")

// MARK: - El anuncio y la dirección

revisa(J.pareceJoule(nombre: "", servicios: ["700b4321-9836-4383-a2b2-31a9098d1473"], fabricante: nil), "se reconoce por el servicio")
revisa(J.pareceJoule(nombre: "", servicios: [], fabricante: [0x59, 0x01, 0x00]), "se reconoce por ChefSteps (345) en el anuncio")
revisa(J.pareceJoule(nombre: "Joule CS100", servicios: [], fabricante: nil), "se reconoce por el nombre")
revisa(!J.pareceJoule(nombre: "R02_AB12", servicios: [], fabricante: [0x4C, 0x00, 0x01]), "un anillo no es un Joule")
revisa(J.destinoDelAnuncio([0x59, 0x01, 0x07, 0xAA, 0xBB, 0xCC]) == [0xAA, 0xBB, 0xCC], "la dirección = mfg[1:] sin el código de empresa")
revisa(J.destinoDelAnuncio([0x59, 0x01, 0x07]) == nil && J.destinoDelAnuncio([0x4C, 0x00, 1, 2, 3]) == nil, "sin dirección en el anuncio")
revisa(J.candidatos(delAnuncio: [0xAA, 0xBB]) == [[0xAA, 0xBB], J.destinoFijo, []], "candidatos: el del anuncio, \"0\" y vacío")
revisa(J.candidatos(delAnuncio: nil) == [J.destinoFijo, []], "sin anuncio: \"0\" y vacío")

// MARK: - Lo que se muestra

revisa(J.paso(nil) == .reposo && J.paso(0) == .reposo, "sin programa: en reposo")
revisa(J.paso(1) == .precalentando && J.paso(2) == .esperandoComida && J.paso(3) == .cocinando && J.paso(4) == .listo, "los cuatro pasos de la cocción")
revisa(J.paso(5) == .error && J.paso(99) == .desconocido, "error y lo que no se conoce")
revisa(J.Paso.esperandoComida.rawValue == "esperando_comida" && J.Paso.precalentando.texto == "Precalentando", "nombres para la página")
revisa(J.Paso.cocinando.activo && J.Paso.listo.activo && !J.Paso.reposo.activo && !J.Paso.error.activo, "activo = calienta o cocina")
revisa(J.pasoVisible(.cocinando, tiempoPendiente: true, temporizadorEmpezo: false) == .esperandoComida, "llegó a la temperatura con tiempo pendiente: espera la comida")
revisa(J.pasoVisible(.cocinando, tiempoPendiente: true, temporizadorEmpezo: true) == .cocinando, "con el tiempo corriendo: cocinando")
revisa(J.pasoVisible(.cocinando, tiempoPendiente: false, temporizadorEmpezo: false) == .cocinando, "sin tiempo: cocinando")
revisa(J.acotarTemp(56) == 56 && J.acotarTemp(56.3) == 56.5 && J.acotarTemp(10) == 20 && J.acotarTemp(120) == 99, "la temperatura de medio en medio grado, de 20 a 99")
revisa(J.acotarMinutos(60) == 60 && J.acotarMinutos(-5) == 0 && J.acotarMinutos(10_000) == 4320, "los minutos de 0 a 72 h")
revisa(J.tiempo(segundos: 3600) == "1 h" && J.tiempo(segundos: 3900) == "1 h 05 min" && J.tiempo(segundos: 2700) == "45 min", "el tiempo en palabras")
revisa(J.grados(56) == "56" && J.grados(56.5) == "56,5" && J.grados(52.2) == "52", "los grados con coma, de medio en medio")
revisa(J.tiempo(segundos: 30) == "menos de 1 min" && J.tiempo(segundos: 0) == "0 min", "lo que queda al final")

// MARK: - El registro crudo no lleva la llave ni el número de serie

revisa(J.paraRegistro(J.bytes("ca070c0a0801020304050607081000")) == "(mensaje con la llave: oculto)", "la respuesta con la llave no se anota")
revisa(J.paraRegistro(J.mandarLlave([1, 2, 3], destino: J.destinoFijo)) == "(mensaje con la llave: oculto)", "mandar la llave no se anota")
revisa(!J.paraRegistro(J.bytes("2a0c63646636653062346637356432084142434441424344ca09130a06436f63696e611205372e3130301a024a37")).contains("ca09"), "la identificación va sin sus bytes")
revisa(J.paraRegistro(J.bytes("9a03020800")) == "9a03020800", "lo demás va en hexadecimal")
revisa(J.paraRegistro([0x01, 0x00, 0x00, 0x00]) == "01000000", "un aviso se anota tal cual")

// MARK: - Cuando el Joule solo contesta «¿quién eres?» (H1, H2, H3; prueba con el aparato real, 12-dic-2026)

let anuncio: [UInt8] = J.bytes("c0000058216a1058")
let remJoule = Array("JOULE123".utf8)
revisa(J.candidatosFeed(delAnuncio: anuncio, remitenteIdentidad: remJoule) == [anuncio, J.destinoFijo, [], remJoule],
       "H1: el feed se pide al del anuncio, \"0\", vacío y al final al remitente de la identificación")
revisa(J.candidatosFeed(delAnuncio: anuncio, remitenteIdentidad: anuncio) == [anuncio, J.destinoFijo, []], "el remitente igual a otro candidato no se repite")
revisa(J.candidatosFeed(delAnuncio: nil, remitenteIdentidad: nil) == [J.destinoFijo, []], "sin anuncio ni remitente: \"0\" y vacío")
let lf = J.candidatosFeed(delAnuncio: anuncio, remitenteIdentidad: nil)
revisa(J.siguienteCandidato(lf, probados: []) == anuncio && J.siguienteCandidato(lf, probados: [anuncio]) == J.destinoFijo, "el siguiente que falta probar")
revisa(J.siguienteCandidato(lf, probados: [anuncio, J.destinoFijo]) == [UInt8]() && J.siguienteCandidato(lf, probados: lf) == nil, "vacío es un candidato; sin más, nil")
revisa(J.seguirLeyendo([1, 2], anterior: nil, seguidas: 1), "H2: tras un aviso, si 4323 trae algo se vuelve a leer")
revisa(!J.seguirLeyendo([], anterior: [1, 2], seguidas: 2), "vacío: se deja de leer")
revisa(!J.seguirLeyendo([1, 2], anterior: [1, 2], seguidas: 2), "repetido: se deja de leer")
revisa(J.seguirLeyendo([3], anterior: [1, 2], seguidas: 7) && !J.seguirLeyendo([4], anterior: [3], seguidas: 8), "como mucho 8 lecturas seguidas")
revisa(J.esNuevo([1], ultimo: nil, huboAviso: false) && !J.esNuevo([1], ultimo: [1], huboAviso: false), "una lectura igual sin aviso nuevo es la de antes")
revisa(J.esNuevo([1], ultimo: [1], huboAviso: true) && !J.esNuevo([], ultimo: nil, huboAviso: true), "con aviso nuevo, igual se procesa; vacío nunca")
revisa(Int((J.sondeoDura / J.sondeoCada).rounded()) == 6 && J.esperaDatosFeed == 4 && J.esperaFeedParaIniciar == 6, "sondeo 6 veces en 3 s; feed 4 s; iniciar espera 6 s")
revisa(!J.anotarKeepAlive(0) && !J.anotarKeepAlive(4) && J.anotarKeepAlive(5) && J.anotarKeepAlive(10), "los KeepAlive se anotan cada 5")
revisa(J.juntarRepetido("vacío", "vacío") == "vacío ×2" && J.juntarRepetido("vacío ×2", "vacío") == "vacío ×3", "las lecturas vacías seguidas se juntan")
revisa(J.juntarRepetido("vacío", "repetido") == nil && J.juntarRepetido("vacío ×x", "vacío") == nil, "lo distinto no se junta")

// Las respuestas del canal, por su nombre (joule.proto: 15, 16, 17) y las del feed (71, 96).
let sinManejar = J.lectura(J.bytes("7a00"))
revisa(sinManejar?.campos == [15] && J.resumen(sinManejar!).contains("unhandledMessageReply (15)"), "unhandledMessageReply se reconoce por nombre")
revisa(J.resumen(J.lectura(J.bytes("820100"))!).hasPrefix("connectionReadyReply (16)"), "connectionReadyReply se reconoce por nombre")
let noDisp = J.lectura(J.bytes("8a01050a01301001"))
revisa(noDisp?.noDisponible == J.destinoFijo && noDisp?.motivoNoDisponible == 1, "recipientUnavailableReply: a quién y por qué")
revisa(J.resumen(noDisp!) == "recipientUnavailableReply (17): destinatario \"0\" no disponible (sin permiso)", "y lo dice en palabras")
revisa(J.lectura(J.bytes("8206021800"))?.respuestas[J.Campo.describirFeedR] == 0, "describeFeedReply cuenta como respuesta al feed")
revisa(J.resumen(J.lectura(J.bytes("ba04020800"))!) == "beginLiveFeedReply (71) = 0 (bien)", "beginLiveFeedReply con su resultado")
revisa(J.resumen(J.lectura(J.bytes("9a03020808"))!) == "startProgramReply (51) = 8", "startProgramReply con el código")
revisa(J.resumen(J.lectura(J.bytes("c20c00"))!) == "desconocido (200)", "lo que no se conoce, por su número de campo")
revisa(J.resumen(J.lectura(J.bytes("2a084a4f554c45313233"))!) == "remitente \"JOULE123\"", "el remitente va en el resumen")
revisa(J.nombreDestino([]) == "vacío" && J.nombreDestino(J.destinoFijo) == "\"0\"" && J.nombreDestino(anuncio) == "c0000058216a1058", "los destinatarios en el registro")

// El diagnóstico: la última línea del registro, en español simple.
var dg = J.Diagnostico(identificado: true, probados: [anuncio, J.destinoFijo, []], quedan: 0, avisos: 2, lecturasVacias: 0)
revisa(J.diagnostico(dg) == "El Joule solo contesta a “¿quién eres?”: probé 3 destinatarios (c0000058216a1058, \"0\", vacío) y ninguno dio datos.",
       "diagnóstico: solo contesta «¿quién eres?»")
dg.lecturasVacias = 12
revisa(J.diagnostico(dg).hasSuffix("Las lecturas de 4323 vinieron vacías 12 veces."), "y cuenta las lecturas vacías")
dg.vistos = [J.Campo.sinManejar]
revisa(J.diagnostico(dg).contains("no acepta lo demás (unhandledMessageReply)"), "si el Joule dice que no acepta, lo nombra")
dg.vistos = [J.Campo.noDisponible]
revisa(J.diagnostico(dg).contains("recipientUnavailableReply"), "si dice que el destinatario no está, lo nombra")
revisa(J.diagnostico(J.Diagnostico(identificado: true, probados: [anuncio], quedan: 2)).hasPrefix("Probando destinatarios"), "mientras prueba, lo dice")
revisa(J.diagnostico(J.Diagnostico(identificado: true, probados: [anuncio], conDatos: J.destinoFijo, datos: true)) == "El Joule da datos del feed con el destinatario \"0\".", "con datos: cuál sirvió")
revisa(J.diagnostico(J.Diagnostico(identificado: true, probados: [anuncio], conDatos: anuncio, datos: false)).contains("todavía no manda datos"), "contestó al feed sin datos")
revisa(J.diagnostico(J.Diagnostico()) == "El Joule no contestó a «¿quién eres?» con ningún destinatario y no mandó ningún aviso.", "sin identificación")
let mot = J.motivoDesconexion(error: nil, codigo: nil, segundos: 31.2, desdeUltimaEntrada: 30.6, conDatos: false)
revisa(mot == "Se desconectó a los 31 s de conectar sin motivo de iOS; lo último que mandó el Joule fue hace 31 s. Parece el corte de 30 s: el Joule no aceptó los KeepAlive.",
       "el motivo de la desconexión, con la pista de los 30 s")
revisa(J.motivoDesconexion(error: "Se agotó el tiempo", codigo: 6, segundos: 120, desdeUltimaEntrada: nil, conDatos: true)
       == "Se desconectó a los 120 s de conectar: Se agotó el tiempo (código 6); el Joule no mandó nada en esta conexión.", "con el error de iOS y su código")

// MARK: - La cocción en curso (Juan, 12-dic-2026: el tiempo, volver al inicio y la alarma)

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
var co = J.empezarCoccion(receta: "  Hamburguesa\nsous vide ", objetivo: 56.3, minutos: 120, ahora: t0)
revisa(co.receta == "Hamburguesa sous vide" && co.objetivo == 56.5 && co.minutos == 120 && co.fin == nil && co.termino == nil, "Iniciar: la cocción empieza sin fin previsto, receta limpia")
revisa(J.recetaLimpia(String(repeating: "a", count: 90)).count == 60 && J.recetaLimpia(nil) == "", "la receta hasta 60 letras; sin receta, cocción libre")
revisa(J.fase(co, pasoJoule: .precalentando, conSenal: true, ahora: t0) == .calentando, "calentando mientras el Joule precalienta")
revisa(J.fase(co, pasoJoule: .esperandoComida, conSenal: true, ahora: t0) == .aguaLista && J.fase(co, pasoJoule: .cocinando, conSenal: true, ahora: t0) == .aguaLista,
       "llegó a la temperatura y el tiempo no corre: agua lista (falta la comida)")
revisa(J.faltan(co, ahora: t0) == nil && !J.termino(co, pasoJoule: .listo, ahora: t0.addingTimeInterval(9999)), "sin el tiempo corriendo no hay fin ni termina")
co = J.ponerFin(co, segundos: 7200, ahora: t0.addingTimeInterval(600))
revisa(co.fin == t0.addingTimeInterval(7800) && J.faltan(co, ahora: t0.addingTimeInterval(600)) == 7200, "la comida entró: fin previsto = ahora + tiempo")
revisa(J.fase(co, pasoJoule: .cocinando, conSenal: true, ahora: t0.addingTimeInterval(700)) == .cocinando, "con el tiempo corriendo: cocinando")
let corr = J.corregirFin(co, restante: 7000, ahora: t0.addingTimeInterval(700))
revisa(corr.fin == t0.addingTimeInterval(7700), "el feed corrige el fin previsto: manda el Joule")
revisa(J.corregirFin(co, restante: nil, ahora: t0.addingTimeInterval(700)) == co && J.corregirFin(co, restante: 0, ahora: t0.addingTimeInterval(700)) == co, "sin dato (o en 0) queda el fin de antes")
revisa(J.reprogramar(antes: co.fin, despues: corr.fin) && !J.reprogramar(antes: co.fin, despues: co.fin?.addingTimeInterval(3)), "se reprograma con 5 s o más de diferencia, no con menos")
revisa(J.reprogramar(antes: nil, despues: co.fin) && J.reprogramar(antes: co.fin, despues: nil) && !J.reprogramar(antes: nil, despues: nil), "aparece o se va el fin: se reprograma")
revisa(J.fase(co, pasoJoule: .cocinando, conSenal: false, ahora: t0.addingTimeInterval(700)) == .sinSenal && J.faltan(co, ahora: t0.addingTimeInterval(800)) == 7000,
       "sin señal: lo dice y sigue contando con el último fin previsto")
revisa(J.termino(co, pasoJoule: .cocinando, ahora: t0.addingTimeInterval(7800)) && J.fase(co, pasoJoule: .cocinando, conSenal: false, ahora: t0.addingTimeInterval(7801)) == .termino,
       "se cumplió el fin previsto: terminó, aunque no haya señal")
revisa(J.termino(co, pasoJoule: .listo, ahora: t0.addingTimeInterval(1000)), "el Joule dice «listo» con el tiempo corriendo: terminó antes del fin previsto")
var term = co; term.termino = t0.addingTimeInterval(7800)
revisa(J.corregirFin(term, restante: 50, ahora: t0.addingTimeInterval(7850)) == term, "una cocción terminada ya no se corrige")
revisa(!J.olvidarTerminada(term, ahora: t0.addingTimeInterval(7800 + 3599)) && J.olvidarTerminada(term, ahora: t0.addingTimeInterval(7800 + 3600)) && !J.olvidarTerminada(co, ahora: t0.addingTimeInterval(99999)),
       "la terminada se olvida a la hora; la que sigue, nunca")
var libre = J.empezarCoccion(receta: nil, objetivo: 60, minutos: 0, ahora: t0)
revisa(J.fase(libre, pasoJoule: .cocinando, conSenal: true, ahora: t0) == .cocinando && J.faltan(libre, ahora: t0) == nil, "sin tiempo: cocinando sin fin, hasta que Juan lo pare")
libre = J.ponerFin(libre, segundos: 0, ahora: t0)
revisa(libre.fin == nil, "0 segundos no pone fin")
revisa(J.conSenal(conectado: true, ultimoDato: nil, ahora: t0) && J.conSenal(conectado: true, ultimoDato: t0.addingTimeInterval(-30), ahora: t0), "conectado y con dato en 30 s: con señal")
revisa(!J.conSenal(conectado: true, ultimoDato: t0.addingTimeInterval(-31), ahora: t0) && !J.conSenal(conectado: false, ultimoDato: t0, ahora: t0), "dato viejo o desconectado: sin señal")
revisa(J.alarmaSigue(desde: t0, ahora: t0.addingTimeInterval(599)) && !J.alarmaSigue(desde: t0, ahora: t0.addingTimeInterval(600)), "la alarma suena como mucho 10 min")
revisa(J.pitidoConSonido(enLlamada: false) && !J.pitidoConSonido(enLlamada: true), "en una llamada la alarma solo vibra: no pisa la voz de Alma")
revisa(J.textoAlarma(receta: "Hamburguesa sous vide").cuerpo == "Hamburguesa sous vide: lista. Sácala del agua." && J.textoAlarma(receta: "").cuerpo == "Lista: saca la comida del agua.",
       "el texto de la alarma, con receta y libre")
revisa(J.textoAguaLista(objetivo: 56.5).cuerpo.hasPrefix("Llegó a 56,5 °C."), "el aviso del agua lista dice los grados con coma")
let est = J.estadoCoccion(co, fase: .cocinando, agua: 55.9, sonando: false, ahora: t0.addingTimeInterval(4200))
revisa(est["activa"] as? Bool == true && est["fase"] as? String == "cocinando" && est["restante"] as? Int == 3600 && est["restanteTexto"] as? String == "1 h", "el estado para las páginas: fase y lo que falta")
revisa(est["fin"] as? Double == t0.addingTimeInterval(7800).timeIntervalSince1970 && est["agua"] as? Double == 55.9 && est["senal"] as? Bool == true && est["receta"] as? String == "Hamburguesa sous vide",
       "con el fin previsto, el agua, la señal y la receta")
let nada = J.estadoCoccion(nil, fase: nil, agua: 50, sonando: false, ahora: t0)
revisa(nada["activa"] as? Bool == false && nada["fase"] == nil && nada["agua"] == nil, "sin cocción: activa false y nada más")
revisa(J.huella(fase: .cocinando, fin: co.fin, agua: 55.9, sonando: false) == J.huella(fase: .cocinando, fin: co.fin?.addingTimeInterval(1), agua: 56.1, sonando: false),
       "un segundo o una décima no avisan a la página")
revisa(J.huella(fase: .cocinando, fin: co.fin, agua: 56, sonando: false) != J.huella(fase: .termino, fin: co.fin, agua: 56, sonando: false)
       && J.huella(fase: .termino, fin: co.fin, agua: 56, sonando: false) != J.huella(fase: .termino, fin: co.fin, agua: 56, sonando: true)
       && J.huella(fase: nil, fin: nil, agua: 50, sonando: false) == "nada", "la fase o la alarma sí avisan; sin cocción, «nada»")

// MARK: - El registro al Hub

let lineas = [J.LineaRegistro(t: 1, que: "identificación", texto: "(identificación: Joule de Ana · firmware 123 · hardware J7; sin número de serie)"),
              J.LineaRegistro(t: 2, que: "anuncio", texto: "Joule · señal -60"),
              J.LineaRegistro(t: 3, que: "entra", texto: String(repeating: "ab", count: 400))]
let hub = J.registroParaHub(lineas, nombres: ["Joule de Ana", "Joule", " ", "J"])
revisa(hub[0].texto == "(identificación: (nombre) · firmware 123 · hardware J7; sin número de serie)", "el nombre del Joule no va al Hub (puede llevar el de una persona)")
revisa(hub[1].texto == "Joule · señal -60" && hub[2].texto.count == 300, "«Joule» a secas se queda; cada texto hasta 300 letras")
revisa(J.registroParaHub((0..<450).map { J.LineaRegistro(t: Double($0), que: "lee", texto: "vacío") }, nombres: []).first?.t == 50, "van las últimas 400 líneas")
revisa(J.mandarAlCortar(conError: true, ultimoEnvio: nil, ahora: t0) && !J.mandarAlCortar(conError: false, ultimoEnvio: nil, ahora: t0), "solo se manda solo si se cortó con error")
revisa(!J.mandarAlCortar(conError: true, ultimoEnvio: t0.addingTimeInterval(-599), ahora: t0) && J.mandarAlCortar(conError: true, ultimoEnvio: t0.addingTimeInterval(-600), ahora: t0), "como mucho uno cada 10 min")

// MARK: - Un Joule, dos aparatos (el dueño, el relevo y las órdenes remotas)

let ipad = J.Dueno(id: "ipad-1", aparato: "ipad", hace: 4)
revisa(J.esDeOtro(miId: "iphone-1", dueno: ipad) && !J.puedoConectar(miId: "iphone-1", dueno: ipad, solte: false), "el iPad latió hace 4 s: el iPhone no intenta conectar")
revisa(!J.esDeOtro(miId: "ipad-1", dueno: ipad) && J.puedoConectar(miId: "ipad-1", dueno: ipad, solte: false), "el dueño soy yo: conecto")
revisa(J.puedoConectar(miId: "iphone-1", dueno: J.Dueno(id: "ipad-1", aparato: "ipad", hace: 20), solte: false), "relevo: el dueño dejó de latir 20 s, el otro lo toma")
revisa(J.puedoConectar(miId: "iphone-1", dueno: nil, solte: false) && !J.puedoConectar(miId: "iphone-1", dueno: nil, solte: true), "sin dueño se conecta; si lo solté a propósito, no solo")
revisa(J.textoDueno("ipad") == "Conectado por el iPad" && J.textoDueno("iphone") == "Conectado por el iPhone", "dice quién tiene el Joule")
revisa(J.cadaLatido(cocinaAbierta: false, coccion: false, otroMira: false) == 15 && J.cadaLatido(cocinaAbierta: false, coccion: true, otroMira: false) == 5
       && J.cadaLatido(cocinaAbierta: true, coccion: false, otroMira: false) == 2 && J.cadaLatido(cocinaAbierta: false, coccion: false, otroMira: true) == 2,
       "late cada 15 s quieto, 5 s con una cocción y 2 s con la cocina abierta o el otro mirando")
revisa(J.latidoQuieto < J.latidoVence, "el latido quieto sigue bajo los 20 s: el otro no toma el Joule por error")
revisa(J.cadaConsulta(cocinaAbierta: true, esperando: false, coccion: false, hayDueno: false) == 2 && J.cadaConsulta(cocinaAbierta: false, esperando: true, coccion: false, hayDueno: true) == 2
       && J.cadaConsulta(cocinaAbierta: false, esperando: false, coccion: true, hayDueno: true) == 10 && J.cadaConsulta(cocinaAbierta: false, esperando: false, coccion: false, hayDueno: true) == 30
       && J.cadaConsulta(cocinaAbierta: false, esperando: false, coccion: false, hayDueno: false) == nil,
       "el otro aparato pregunta cada 2 s con la cocina o una orden, 10 s con una cocción, 30 s si sabe del dueño y si no, nada")
revisa(J.duenoDelHub(["id": "ipad-1", "aparato": "ipad", "hace_s": 3]) == J.Dueno(id: "ipad-1", aparato: "ipad", hace: 3) && J.duenoDelHub(["aparato": "ipad"]) == nil && J.duenoDelHub(nil) == nil,
       "el dueño del Hub se lee; sin id, no hay")
revisa(J.ordenValida(["id": "o1", "que": "iniciar", "temp_c": 56, "minutos": 120, "receta": "Hamburguesa", "edad_s": 3])
       == J.OrdenRemota(id: "o1", que: "iniciar", tempC: 56, minutos: 120, receta: "Hamburguesa"), "una orden de iniciar buena")
revisa(J.ordenValida(["id": "o2", "que": "abrir_puerta", "edad_s": 1]) == nil, "fuera de la lista cerrada: no")
revisa(J.ordenValida(["id": "o3", "que": "parar", "edad_s": 30]) == nil && J.ordenValida(["id": "o3", "que": "parar"]) == nil, "caducada a los 30 s (o sin edad): no")
revisa(J.ordenValida(["id": "o4", "que": "temperatura", "temp_c": 120, "edad_s": 1]) == nil && J.ordenValida(["id": "o4", "que": "temperatura", "temp_c": 10, "edad_s": 1]) == nil,
       "la temperatura fuera de 20 a 99 °C se rechaza, no se acota")
revisa(J.ordenValida(["id": "o5", "que": "tiempo", "minutos": 5000, "edad_s": 1]) == nil && J.ordenValida(["id": "o5", "que": "tiempo", "edad_s": 1]) == nil, "el tiempo fuera de 72 h, o sin tiempo: no")
revisa(J.ordenValida(["id": "o6", "que": "iniciar", "edad_s": 1]) == nil && J.ordenValida(["que": "parar", "edad_s": 1]) == nil, "iniciar sin temperatura, o sin id: no")
revisa(J.ordenValida(["id": "o7", "que": "temperatura", "temp_c": 56.3, "edad_s": 1])?.tempC == 56.5, "la temperatura buena va de medio en medio grado")
revisa(!J.dejarDeEsperar(desde: t0, ahora: t0.addingTimeInterval(9.9)) && J.dejarDeEsperar(desde: t0, ahora: t0.addingTimeInterval(10)), "la pantalla espera la respuesta 10 s")

// MARK: - El paro forzado (Juan, 29-dic-2026: «un force stop… Eso es algo que el usuario va a decidir»)

revisa(J.ofrecerCierre(coccionActiva: true, llego: false), "«Parar» no llegó al Joule y hay una cocción: se pregunta «¿Cerrar la cocción aquí?»")
revisa(!J.ofrecerCierre(coccionActiva: false, llego: false), "sin cocción en curso no hay nada que cerrar: no se pregunta")
revisa(!J.ofrecerCierre(coccionActiva: true, llego: true), "si el Joule contestó (aunque diga que no), no se pregunta: manda el Joule")
revisa(J.textoCierrePregunta == "El Joule no responde. ¿Cerrar la cocción aquí?" && J.textoCierreSi == "Cerrar de todos modos" && J.textoCierreNo == "Esperar",
       "la pregunta y sus dos respuestas, como las decidió Juan")
revisa(J.textoCierreHecho.hasSuffix("Si el Joule sigue encendido, apágalo en el aparato.") && J.textoParoHecho == "El Joule seguía encendido: ya lo paré.",
       "después de cerrar dice que lo apague en el aparato; al pararlo de verdad, lo dice")
let e0 = t0.timeIntervalSince1970.rounded()
let pp = J.ParoPendiente(desde: t0.addingTimeInterval(3600), empezo: e0, avisado: false)
let d1 = t0.addingTimeInterval(3600 + 600)   // 10 min después de decidir
revisa(J.paroPendienteDura == 12 * 3600, "el paro pendiente vence a las 12 h")
revisa(J.paroVigente(pp, ahora: d1) && J.paroVigente(pp, ahora: pp.desde.addingTimeInterval(12 * 3600 - 1)), "el paro pendiente sigue vigente hasta las 12 h")
revisa(!J.paroVigente(pp, ahora: pp.desde.addingTimeInterval(12 * 3600)) && !J.paroVigente(nil, ahora: d1) && !J.paroVigente(pp, ahora: pp.desde.addingTimeInterval(-60)),
       "a las 12 h vence solo; sin paro, o con la hora del aparato hacia atrás, no hay")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar
       && J.paroAlVolver(pp, pasoJoule: .precalentando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar
       && J.paroAlVolver(pp, pasoJoule: .listo, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar,
       "el Joule volvió y sigue calentando o cocinando: se le manda el «parar» de verdad")
revisa(J.paroAlVolver(pp, pasoJoule: .reposo, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .nada
       && J.paroAlVolver(pp, pasoJoule: .error, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .nada, "el Joule volvió quieto: no se le manda nada")
revisa(J.paroAlVolver(pp, pasoJoule: .reposo, coccionEmpezo: nil, quietoDesde: d1.addingTimeInterval(-14), ultimoIntento: nil, ahora: d1) == .nada
       && J.paroAlVolver(pp, pasoJoule: .reposo, coccionEmpezo: nil, quietoDesde: d1.addingTimeInterval(-15), ultimoIntento: nil, ahora: d1) == .quitar,
       "el Joule volvió y lleva 15 s quieto: el paro pendiente ya no hace falta y se quita (un solo dato no basta)")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: d1.addingTimeInterval(-60), ultimoIntento: nil, ahora: d1) == .mandar,
       "si calienta, se para aunque antes haya estado quieto")
revisa(J.esperaAvisoCierre(intentos: 0) == 30 && J.esperaAvisoCierre(intentos: 1) == 60 && J.esperaAvisoCierre(intentos: 3) == 240
       && J.esperaAvisoCierre(intentos: 6) == 1800 && J.esperaAvisoCierre(intentos: 99) == 1800 && J.esperaAvisoCierre(intentos: -1) == 30,
       "el aviso al Hub que no llegó se repite cada vez más espaciado: 30 s, 1 min… hasta cada 30 min (cuida el cupo)")
revisa(J.paroAlVolver(nil, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .nada, "sin paro pendiente, un Joule cocinando no se toca")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: pp.desde.addingTimeInterval(12 * 3600)) == .quitar,
       "vencido: se quita y el Joule no se toca")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: t0.addingTimeInterval(5000), quietoDesde: nil, ultimoIntento: nil, ahora: t0.addingTimeInterval(5400)) == .quitar,
       "la persona inició otra cocción: el paro pendiente se cancela y la nueva no se para")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: t0.addingTimeInterval(0.4), quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar, "la misma cocción (mismo inicio) no lo cancela")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: d1.addingTimeInterval(-29), ahora: d1) == .nada
       && J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: d1.addingTimeInterval(-30), ahora: d1) == .mandar,
       "si el «parar» pendiente no llegó, se intenta otra vez como mucho cada 30 s")
revisa(J.otraCoccionCancela(pp, empezo: e0 + 900) && !J.otraCoccionCancela(pp, empezo: e0) && !J.otraCoccionCancela(pp, empezo: nil) && !J.otraCoccionCancela(nil, empezo: e0),
       "el Hub sabe de otra cocción: cancela; la misma, sin dato o sin paro: no")
revisa(J.mismaCoccion(e0, e0 + 1) && !J.mismaCoccion(e0, e0 + 2) && !J.mismaCoccion(nil, e0) && !J.mismaCoccion(nil, nil), "misma cocción = mismo inicio (el del Hub viene redondeado al segundo)")
if let datosParo = try? JSONEncoder().encode(pp), let vuelta = try? JSONDecoder().decode(J.ParoPendiente.self, from: datosParo) {
    revisa(vuelta == pp, "el paro pendiente se guarda y se lee igual (sobrevive a cerrar la app)")
} else { revisa(false, "el paro pendiente se guarda y se lee igual (sobrevive a cerrar la app)") }
let cie: [String: Any] = ["id": "c-1", "de": "ipad-1", "empezo": e0, "hace_s": 40]
revisa(J.cierreDelHub(cie, miId: "iphone-1", visto: nil) == J.CierreHub(id: "c-1", empezo: e0, hace: 40), "el cierre que cuenta el Hub (lo decidió la persona en el otro aparato) se lee")
revisa(J.cierreDelHub(cie, miId: "ipad-1", visto: nil) == nil, "el cierre que decidió este mismo aparato no se aplica otra vez")
revisa(J.cierreDelHub(cie, miId: "iphone-1", visto: "c-1") == nil, "un cierre ya aplicado no se aplica dos veces")
revisa(J.cierreDelHub(["id": "c-2", "de": "ipad-1", "empezo": e0, "hace_s": 12 * 3600], miId: "iphone-1", visto: nil) == nil
       && J.cierreDelHub(["id": "c-2", "de": "ipad-1", "empezo": e0], miId: "iphone-1", visto: nil) == nil
       && J.cierreDelHub(["de": "ipad-1", "hace_s": 3], miId: "iphone-1", visto: nil) == nil && J.cierreDelHub(nil, miId: "iphone-1", visto: nil) == nil,
       "un cierre vencido (12 h), sin edad o sin id: no")
let cieHub = J.CierreHub(id: "c-1", empezo: e0, hace: 40)
revisa(J.cierreAplica(cieHub, coccionEmpezo: t0) && J.cierreAplica(cieHub, coccionEmpezo: nil), "el cierre del Hub cierra la misma cocción; sin cocción aquí, deja el paro pendiente")
revisa(!J.cierreAplica(cieHub, coccionEmpezo: t0.addingTimeInterval(900)) && !J.cierreAplica(J.CierreHub(id: "c-3", empezo: nil, hace: 1), coccionEmpezo: t0),
       "si aquí hay otra cocción (más nueva), el cierre del Hub no la toca")

// La pregunta vale 2 min y solo para su cocción (revisión de seguridad, 29-dic-2026): un «cerrar» suelto no cierra nada
let of0 = J.OfertaCierre(desde: d1, empezo: e0)
revisa(J.cierreOfertaDura == 120, "la pregunta «¿Cerrar la cocción aquí?» vale 2 minutos")
revisa(J.ofertaVale(of0, coccionEmpezo: t0, ahora: d1) && J.ofertaVale(of0, coccionEmpezo: t0, ahora: d1.addingTimeInterval(119)),
       "con la pregunta recién hecha y la misma cocción, «Cerrar de todos modos» vale")
revisa(!J.ofertaVale(nil, coccionEmpezo: t0, ahora: d1), "sin pregunta (o tras «Esperar», que la apaga), «cerrar» no vale")
revisa(!J.ofertaVale(of0, coccionEmpezo: t0, ahora: d1.addingTimeInterval(120)) && !J.ofertaVale(of0, coccionEmpezo: t0, ahora: d1.addingTimeInterval(3600)),
       "a los 2 min la pregunta vence: un «cerrar» que llega después no vale")
revisa(!J.ofertaVale(of0, coccionEmpezo: t0, ahora: d1.addingTimeInterval(-5)), "una pregunta con hora del futuro (reloj movido) no vale")
revisa(!J.ofertaVale(of0, coccionEmpezo: t0.addingTimeInterval(900), ahora: d1.addingTimeInterval(10)),
       "la pregunta de una cocción no sirve para cerrar otra (la que la persona inició después)")
revisa(!J.ofertaVale(of0, coccionEmpezo: nil, ahora: d1), "sin cocción en curso no hay nada que cerrar")

// Quieto de verdad: solo con el paso que trajo un dato de esta conexión, y solo reposo o error
revisa(J.jouleQuieto(pasoVisto: .reposo) && J.jouleQuieto(pasoVisto: .error), "reposo o error, dicho por el feed de esta conexión: el Joule está quieto")
revisa(!J.jouleQuieto(pasoVisto: nil) && !J.jouleQuieto(pasoVisto: .desconocido) && !J.jouleQuieto(pasoVisto: .actualizando),
       "sin paso todavía, «desconocido» o «actualizando» no cuentan como quieto: el paro pendiente se conserva")
revisa(!J.jouleQuieto(pasoVisto: .precalentando) && !J.jouleQuieto(pasoVisto: .esperandoComida) && !J.jouleQuieto(pasoVisto: .cocinando) && !J.jouleQuieto(pasoVisto: .listo),
       "calentando o cocinando no es quieto")
revisa(J.paroAlVolver(pp, pasoJoule: .desconocido, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .nada
       && J.paroAlVolver(pp, pasoJoule: .actualizando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .nada,
       "sin paso de esta conexión («desconocido») o actualizándose: ni se para ni se quita el paro")

// Un paro pendiente que no nació en esta conexión: primero se le pregunta al Hub si hay otra cocción (antes del primer latido)
revisa(J.paroConElHub(verificado: false, preguntado: nil, hayHub: true, ahora: d1) == .preguntar,
       "el Joule volvió con un paro pendiente de antes: antes de pararlo se le pregunta al Hub")
revisa(J.paroConElHub(verificado: false, preguntado: d1, hayHub: true, ahora: d1.addingTimeInterval(1)) == .esperar
       && J.paroConElHub(verificado: false, preguntado: d1, hayHub: true, ahora: d1.addingTimeInterval(3.9)) == .esperar,
       "mientras el Hub contesta (hasta 4 s) no se para ni se late")
revisa(J.paroHubEspera == 4 && J.paroConElHub(verificado: false, preguntado: d1, hayHub: true, ahora: d1.addingTimeInterval(4)) == .seguir,
       "si el Hub no contesta en 4 s, se para igual (el lado seguro)")
revisa(J.paroConElHub(verificado: true, preguntado: nil, hayHub: true, ahora: d1) == .seguir && J.paroConElHub(verificado: true, preguntado: d1, hayHub: true, ahora: d1) == .seguir,
       "si el paro nació en esta conexión, o el Hub ya contestó, no se pregunta")
revisa(J.paroConElHub(verificado: false, preguntado: nil, hayHub: false, ahora: d1) == .seguir, "sin sesión para preguntarle al Hub, se para igual")
// El caso de la revisión: cierras X en el iPhone, inicias Y desde el iPad, el iPhone se reconecta solo con el Joule cocinando Y
let yEmpezo = pp.desde.addingTimeInterval(300).timeIntervalSince1970.rounded()
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: nil, quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar
       && J.paroConElHub(verificado: false, preguntado: nil, hayHub: true, ahora: d1) == .preguntar
       && J.otraCoccionCancela(pp, empezo: yEmpezo),
       "cerraste X aquí e iniciaste Y en el otro aparato: este no sabe de Y, le pregunta al Hub y Y cancela el paro (no se para)")
revisa(!J.otraCoccionCancela(pp, empezo: e0) && !J.otraCoccionCancela(pp, empezo: nil),
       "si el Hub solo sabe de la misma cocción cerrada, o de ninguna, el paro sigue y el Joule se para")

// Solo una cocción POSTERIOR cancela el paro pendiente (como el Hub con su cierre); una anterior es un estado viejo
revisa(J.otraCoccionCancela(pp, empezo: e0 + 2) && !J.otraCoccionCancela(pp, empezo: e0 + 1) && !J.otraCoccionCancela(pp, empezo: e0 - 900),
       "una cocción que empezó antes que la cerrada (un estado viejo del Hub) no cancela el paro; solo una posterior")
let ppSin = J.ParoPendiente(desde: pp.desde, empezo: nil, avisado: true)
revisa(J.otraCoccionCancela(ppSin, empezo: pp.desde.timeIntervalSince1970 + 60) && !J.otraCoccionCancela(ppSin, empezo: pp.desde.timeIntervalSince1970 - 60),
       "si no se sabe el inicio de la cerrada, cancela solo una cocción que empezó después de decidir el cierre")
revisa(J.paroAlVolver(pp, pasoJoule: .cocinando, coccionEmpezo: t0.addingTimeInterval(-900), quietoDesde: nil, ultimoIntento: nil, ahora: d1) == .mandar,
       "con una cocción anterior a la cerrada, el paro sigue y el Joule se para")

// «Soltar el Joule» borra al dueño en el Hub: la cocción que latía queda en «ultima» y también cancela el paro
let hubLate: [String: Any] = ["ok": true, "dueno": ["id": "ipad", "estado": ["activa": true, "empezo": yEmpezo]]]
let hubSolto: [String: Any] = ["ok": true, "dueno": NSNull(), "ultima": ["empezo": yEmpezo, "hace_s": 40]]
revisa(J.coccionDelHub(hubLate) == yEmpezo, "el Hub cuenta la cocción que late el dueño")
revisa(J.coccionDelHub(hubSolto) == yEmpezo && J.otraCoccionCancela(pp, empezo: J.coccionDelHub(hubSolto)),
       "soltaron el Joule con la cocción Y en curso: el Hub conserva su inicio (ultima) y el paro pendiente de X no la para")
revisa(J.coccionDelHub(["ok": true, "dueno": ["id": "ipad", "estado": ["activa": false, "empezo": yEmpezo]]]) == nil
       && J.coccionDelHub(["ok": true]) == nil && J.coccionDelHub(nil) == nil && J.coccionDelHub(["ultima": ["empezo": "ayer"]]) == nil,
       "una cocción que ya no está activa, o ningún dato, no cuenta")
revisa(J.coccionDelHub(["dueno": ["estado": ["activa": true, "empezo": e0]], "ultima": ["empezo": yEmpezo]]) == yEmpezo,
       "entre la que late y la que latía al soltar, cuenta la más nueva")
revisa(!J.otraCoccionCancela(pp, empezo: J.coccionDelHub(["dueno": ["estado": ["activa": true, "empezo": e0]]])),
       "si el Hub solo sabe de la misma cocción cerrada, el paro sigue")

// Lo que contesta el Hub a jouleCierre
revisa(J.avisoCierre(["ok": true]) == .avisado && J.avisoCierre(["ok": true, "repetido": true]) == .avisado, "el Hub guardó el cierre: no se le avisa más")
revisa(J.avisoCierre(["ok": true, "otra": true]) == .otra, "el Hub ya sabe de una cocción más nueva (otra: true): el paro pendiente se quita")
revisa(J.avisoCierre(nil) == .reintentar && J.avisoCierre(["ok": false, "error": "ocupado"]) == .reintentar && J.avisoCierre(["otra": true]) == .reintentar,
       "sin respuesta o con error, se reintenta (y un «otra» sin ok no quita nada)")

// El dueño late OTRA cocción: el aparato que no tiene el Joule cambia la suya por esa (con su inicio)
revisa(J.hubLateOtra(local: t0, hub: e0 + 900) && J.hubLateOtra(local: t0, hub: e0 + 2),
       "el Hub late una cocción que empezó después de la que aquí se seguía: se cambia por esa, con su inicio")
revisa(!J.hubLateOtra(local: t0, hub: e0) && !J.hubLateOtra(local: t0, hub: e0 + 1) && !J.hubLateOtra(local: t0.addingTimeInterval(0.4), hub: e0),
       "la misma cocción (el inicio del Hub viene redondeado al segundo) no se cambia")
revisa(!J.hubLateOtra(local: t0, hub: e0 - 900), "una cocción anterior (un estado viejo del Hub) no reemplaza a la de aquí")
revisa(!J.hubLateOtra(local: nil, hub: e0) && !J.hubLateOtra(local: t0, hub: nil), "sin cocción aquí, o sin inicio del Hub, no hay nada que cambiar")
revisa(J.hubLateOtra(local: t0, hub: yEmpezo) && J.mismaCoccion(yEmpezo, Date(timeIntervalSince1970: yEmpezo).timeIntervalSince1970),
       "con el inicio ya cambiado, un cierre forzado nombra la cocción nueva (la misma que late el Hub)")
revisa(J.textoParoOtra == "Hay otra cocción en curso: no la paré." && J.textoParoOtra != J.textoParoHecho,
       "si el paro pendiente se quita por otra cocción, se dice: «Hay otra cocción en curso: no la paré»")

print(fallos == 0 ? "Joule: todo bien" : "Joule: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
