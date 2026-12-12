// Pruebas del Joule (Alma/JouleReglas.swift): los bytes de cada mensaje, leer lo que manda el Joule, su dirección en el
// anuncio, el paso que se muestra y el registro sin la llave.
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

print(fallos == 0 ? "Joule: todo bien" : "Joule: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
