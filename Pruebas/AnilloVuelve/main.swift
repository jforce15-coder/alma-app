// Pruebas de la lógica pura del anillo que vuelve y de los pasos que van al Hub (Alma/AnilloVuelve.swift).
//   swiftc Alma/AnilloVuelve.swift Pruebas/AnilloVuelve/main.swift -o /tmp/anillo-vuelve && /tmp/anillo-vuelve
// Las corre el robot en cada PR (testflight.yml, «Probar el anillo que vuelve»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias V = AnilloVuelve

// MARK: - ¿Vuelve a quedar lista?

revisa(V.decidir(.interrupcionTermino, modoAnillo: true, enLlamada: false, microfono: false, silencio: false) == .quedarLista, "terminó la interrupción (Spotify, una llamada): vuelve a quedar lista")
revisa(V.decidir(.interrupcionTermino, modoAnillo: false, enLlamada: false, microfono: false, silencio: false) == .nada, "sin el modo anillo, nada")
revisa(V.decidir(.interrupcionTermino, modoAnillo: true, enLlamada: true, microfono: true, silencio: true) == .nada, "en una llamada de Alma, la maneja la llamada")
revisa(V.decidir(.interrupcionSinFin, modoAnillo: true, enLlamada: false, microfono: false, silencio: false) == .quedarLista, "iOS no avisó que terminó (30 s): se intenta igual")
revisa(V.decidir(.interrupcionSinFin, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, telefono: true) == .esperar, "en una llamada de teléfono se espera: nada a media llamada")
revisa(V.decidir(.interrupcionSinFin, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, otraSuena: true) == .esperar, "Spotify sigue sonando a los 30 s: el anillo espera, no pausa la música")
revisa(V.decidir(.interrupcionTermino, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, otraSuena: false) == .quedarLista, "la música paró: el anillo vuelve")
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: false, silencio: true, otraSuena: true) == .nada, "cambia la salida con música sonando: no se le quita el audio")
revisa(!V.alAbrir(modoAnillo: true, otraSuena: true), "abrir Alma con música sonando no la pausa")
revisa(V.alAbrir(modoAnillo: true, otraSuena: false), "abrir Alma sin música: el anillo queda listo como siempre")
revisa(V.alQuedarLista(otraSuena: false, microfonoOcupado: false) == .tomar, "sin música: el anillo toma el audio como siempre")
revisa(V.alQuedarLista(otraSuena: true, microfonoOcupado: false) == .dejarSonar, "colgar o abrir con Spotify sonando: Alma suelta su audio y la música sigue")
revisa(V.alQuedarLista(otraSuena: true, microfonoOcupado: true) == .esperar, "música sonando y la conferencia con el micrófono: solo se espera, no se toca")
revisa(V.alQuedarLista(otraSuena: false, microfonoOcupado: true) == .tomar, "sin música, aunque otro modo escuche: como siempre")
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: false, silencio: true) == .quedarLista, "se fueron los audífonos y se apagó el micrófono: vuelve")
revisa(V.decidir(.ruta(motivo: 1), modoAnillo: true, enLlamada: false, microfono: true, silencio: false) == .quedarLista, "audífonos nuevos y el audio en silencio se detuvo: vuelve")
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: true, silencio: true) == .nada, "cambió la salida pero todo sigue: nada")
// Guardia 2-dic-2026: bucle cada 5 s en segundo plano («Cambió la salida de audio: el anillo vuelve» + «Esperando a que abras Alma»).
revisa(V.decidir(.ruta(motivo: 8), modoAnillo: true, enLlamada: false, microfono: false, silencio: true, appActiva: false) == .nada, "en segundo plano con el silencio sonando, un cambio de ruta no toca el audio (no hay bucle)")
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: false, silencio: false, appActiva: false) == .quedarLista, "en segundo plano con el silencio detenido, sí vuelve")
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: false, silencio: true, appActiva: true) == .quedarLista, "con la app a la vista, como siempre")
revisa(V.decidir(.ruta(motivo: 5), modoAnillo: true, enLlamada: false, microfono: false, silencio: false) == .nada, "un motivo que no rompe nada (5): nada")

// MARK: - ¿Abre Alma?

revisa(V.avisar(activo: false, silencio: false, microfono: false, appActiva: false, yaAvisado: false), "no pudo tomar el audio con la app cerrada: se avisa")
revisa(V.avisar(activo: true, silencio: true, microfono: false, appActiva: false, yaAvisado: false), "el micrófono no volvió con el teléfono bloqueado: se avisa")
revisa(!V.avisar(activo: true, silencio: true, microfono: true, appActiva: false, yaAvisado: false), "volvió todo: no se avisa")
revisa(!V.avisar(activo: false, silencio: false, microfono: false, appActiva: true, yaAvisado: false), "con la app a la vista no hace falta avisar")
revisa(!V.avisar(activo: false, silencio: false, microfono: false, appActiva: false, yaAvisado: true), "una sola vez hasta que vuelva a funcionar")
revisa(V.texto == "Abre Alma para que el anillo vuelva a funcionar.", "el texto que pidió Juan")

// MARK: - El audio para escuchar con el anillo (Hub #793: Spotify se pausaba al abrir la app)

revisa(V.sesionEscucha(enLlamada: false, anilloListo: true, otraSuena: true) == .mezclar, "anillo con Spotify sonando: se mezcla, Spotify no se pausa")
revisa(V.sesionEscucha(enLlamada: false, anilloListo: true, otraSuena: false) == .anillo, "anillo sin música: el audio del anillo, como antes")
revisa(V.sesionEscucha(enLlamada: false, anilloListo: false, otraSuena: true) == .mezclar, "sin anillo: se mezcla")
revisa(V.sesionEscucha(enLlamada: true, anilloListo: true, otraSuena: true) == .llamada, "en plena llamada no se cambian las opciones (la música baja, no se pausa)")
revisa(V.sesionEscucha(enLlamada: true, anilloListo: false, otraSuena: false) == .llamada, "en llamada sin anillo, igual")

// MARK: - Los pasos que van al Hub

let pasos = ["10:00:01 Micrófono listo para el anillo", "10:00:05 El anillo encendió el modo conferencia", "10:01:00 Aviso: Flor pagó el depósito de 1104"]
revisa(PasosAnillo.nuevos(pasos, ultimoEnviado: nil) == pasos, "la primera vez van todos")
revisa(PasosAnillo.nuevos(pasos, ultimoEnviado: pasos[1]) == [pasos[2]], "después, solo lo nuevo")
revisa(PasosAnillo.nuevos(pasos, ultimoEnviado: pasos[2]).isEmpty, "sin nada nuevo, nada")
revisa(PasosAnillo.nuevos(pasos, ultimoEnviado: "09:00:00 otra llamada") == pasos, "si la lista se reinició (otra llamada), van todos")
let l = PasosAnillo.limpiar(pasos + ["10:02:00 Alma lo puso en el chat: Itinerario de Lucky",
                                     "10:03:00 Ya hablabas al conectar (0.4 s): Alma no saluda y te escucha",
                                     "10:04:00 Error: No pude pedir tu ficha: juan@spacioam.com «algo»",
                                     "10:05:00 Error: ElevenLabs cerró la voz (1006) https://api.elevenlabs.io/x"])
revisa(l[2] == "10:01:00 Aviso: …", "el texto de un aviso no sale del teléfono")
revisa(l[3] == "10:02:00 Alma lo puso en el chat: …", "lo que Alma puso en el chat, tampoco")
revisa(l[4].hasPrefix("10:03:00 Ya hablabas al conectar (0.4 s)"), "lo técnico queda igual")
revisa(!l[5].contains("@") && l[5].contains("(correo)") && l[5].contains("«…»"), "sin correos ni lo que va entre «»")
revisa(!l[6].contains("http") && l[6].contains("(1006)"), "sin enlaces; el código del error se queda")
revisa(PasosAnillo.limpiar([String](repeating: "x", count: 40)).count == PasosAnillo.maximo, "como mucho 30 por vez")
let muchos = (0..<70).map { "10:00:\($0) paso \($0)" }
revisa(PasosAnillo.nuevos(muchos, ultimoEnviado: nil) == Array(muchos.prefix(30)), "una llamada larga va por tandas, empezando por lo más viejo (ahí está el porqué de un corte)")
revisa(PasosAnillo.nuevos(muchos, ultimoEnviado: muchos[29]) == Array(muchos[30..<60]) && PasosAnillo.nuevos(muchos, ultimoEnviado: muchos[59]) == Array(muchos[60...]), "la siguiente vuelta sigue donde quedó, sin perder ninguno")
revisa(PasosAnillo.limpiar([String(repeating: "a", count: 400)])[0].count == PasosAnillo.largo, "cada paso, corto")

// Guardia 20-nov-2026: bucle «No pude volver a abrir el micrófono (2003329396)» cada 3 s con otra app dueña del audio.
let fallo0 = Date()
revisa(!V.revivirAlReacomodar(enLlamada: false, ultimoFallo: fallo0.addingTimeInterval(-3), ahora: fallo0, otraSuena: false), "sin llamada, 3 s después de un fallo no se vuelve a intentar")
revisa(V.revivirAlReacomodar(enLlamada: false, ultimoFallo: fallo0.addingTimeInterval(-31), ahora: fallo0, otraSuena: false), "pasados 30 s, sí")
revisa(V.revivirAlReacomodar(enLlamada: false, ultimoFallo: .distantPast, ahora: fallo0, otraSuena: false), "sin fallos antes, sí")
revisa(V.revivirAlReacomodar(enLlamada: true, ultimoFallo: fallo0, ahora: fallo0, otraSuena: false), "en una llamada siempre se intenta")
revisa(!V.revivirAlReacomodar(enLlamada: false, ultimoFallo: .distantPast, ahora: fallo0, otraSuena: true), "sin llamada y con música sonando no se reabre el micrófono (cerraba la app)")
revisa(V.revivirAlReacomodar(enLlamada: true, ultimoFallo: .distantPast, ahora: fallo0, otraSuena: true), "en una llamada con música sí se intenta")

// Guardia 23-nov-2026: en llamada, el Bluetooth del carro pasó a manos libres (16 kHz) y la escucha se ponía con el formato viejo.
revisa(V.escuchaSegura(frecuencia: 48000, canales: 1, frecuenciaMicrofono: 48000), "el formato coincide con el micrófono: se pone la escucha")
revisa(V.escuchaSegura(frecuencia: 16000, canales: 1, frecuenciaMicrofono: 16000), "manos libres del carro (16 kHz) leído de nuevo: se pone la escucha")
revisa(!V.escuchaSegura(frecuencia: 48000, canales: 1, frecuenciaMicrofono: 16000), "formato viejo (48 kHz) con el carro ya en 16 kHz: no se pone (cerraba la app)")
revisa(!V.escuchaSegura(frecuencia: 0, canales: 1, frecuenciaMicrofono: 48000), "formato de 0 Hz: no se pone")
revisa(!V.escuchaSegura(frecuencia: 48000, canales: 0, frecuenciaMicrofono: 48000), "sin canales: no se pone")
revisa(!V.escuchaSegura(frecuencia: 48000, canales: 1, frecuenciaMicrofono: 0), "el micrófono todavía sin formato (en pleno cambio): no se pone")

// MARK: - Spotify se corta con el anillo (Juan, 24-nov-2026)
// El registro: «La interrupción no avisó que terminó: el anillo intenta volver» → «Esperando a que abras Alma para dejar el
// micrófono listo» → «El anillo no pudo volver solo». En segundo plano tomar el audio no servía y podía pausar la música.

revisa(V.decidir(.interrupcionSinFin, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, appActiva: false) == .esperar,
       "interrupción sin fin con Alma en segundo plano: no toma el audio (no pausa la música); espera")
revisa(V.decidir(.interrupcionSinFin, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, appActiva: true) == .quedarLista,
       "con la app a la vista y sin música: el anillo vuelve como siempre")
revisa(V.decidir(.interrupcionTermino, modoAnillo: true, enLlamada: false, microfono: false, silencio: false, appActiva: false) == .quedarLista,
       "iOS avisó que la otra app terminó: el anillo vuelve aunque esté en segundo plano")
// Guardia 2-dic-2026: este caso (segundo plano, micrófono apagado, silencio sonando) era el bucle de cada 5 s: iOS no deja abrir
// el micrófono en segundo plano y re-armar la sesión provocaba otro cambio de ruta. Ahora no se toca; vuelve al abrir la app.
revisa(V.decidir(.ruta(motivo: 2), modoAnillo: true, enLlamada: false, microfono: false, silencio: true, appActiva: false) == .nada,
       "cambio de audífonos en segundo plano con el silencio sonando: no se re-arma (era el bucle); vuelve al abrir Alma")

// MARK: - Guardia 8-dic-2026: -3 al quedar lista con la app a la vista (bucle cada 5-6 s)
let f8 = Date(timeIntervalSince1970: 1_796_700_000)
revisa(V.intentarPorRuta(fallosSeguidos: 0, ultimoFallo: .distantPast, ahora: f8), "sin fallos: un cambio de ruta intenta como siempre")
revisa(!V.intentarPorRuta(fallosSeguidos: 1, ultimoFallo: f8, ahora: f8.addingTimeInterval(6)), "a los 6 s de un -3 el siguiente cambio de ruta no intenta (era el bucle)")
revisa(!V.intentarPorRuta(fallosSeguidos: 1, ultimoFallo: f8, ahora: f8.addingTimeInterval(29)), "a los 29 s todavía no")
revisa(V.intentarPorRuta(fallosSeguidos: 1, ultimoFallo: f8, ahora: f8.addingTimeInterval(30)), "pasados 30 s vuelve a intentar")
revisa(V.intentarPorRuta(fallosSeguidos: 2, ultimoFallo: f8, ahora: f8.addingTimeInterval(31)), "segundo fallo: otra vez tras 30 s")
revisa(!V.intentarPorRuta(fallosSeguidos: 3, ultimoFallo: f8, ahora: f8.addingTimeInterval(3600)), "tres fallos seguidos: ya no intenta por ruta (ni en una hora) hasta abrir Alma o que termine una interrupción")
revisa(V.anotaRendido(fallosSeguidos: 3) && !V.anotaRendido(fallosSeguidos: 2) && !V.anotaRendido(fallosSeguidos: 4), "el paso de rendirse se anota una sola vez")
// El caso del registro: 14 cambios de ruta cada 5.5 s durante 73 s → como mucho 3 intentos (antes 14).
do {
    var fallos3 = 0, ultimo = Date.distantPast, intentos = 0
    for i in 0..<14 { let t = f8.addingTimeInterval(Double(i) * 5.5); if V.intentarPorRuta(fallosSeguidos: fallos3, ultimoFallo: ultimo, ahora: t) { intentos += 1; fallos3 += 1; ultimo = t } }
    revisa(intentos <= 3, "14 cambios de ruta en 73 s con el micrófono fallando: \(intentos) intentos (antes 14)")
}
let nota = V.notaFallo(codigo: -3, salida: "BluetoothHFP", entrada: "BluetoothHFP", escucha: 48000, microfono: 16000, intentos: 3)
revisa(nota.contains("anillo") && nota.contains("-3") && nota.contains("48000") && nota.contains("16000") && nota.contains("BluetoothHFP"), "la nota del fallo dice la salida y las dos frecuencias")
revisa(("03:27:09 " + nota).count <= PasosAnillo.largo, "la nota cabe en un paso del Hub (140)")

// MARK: - Manos libres del carro (guardia 29-dic-2026, Hub #2357)

revisa(V.reintentoManosLibres(salida: "BluetoothHFP", entrada: "BluetoothHFP", hechos: 0) == 3, "manos libres del carro: el primer reintento a los 3 s")
revisa(V.reintentoManosLibres(salida: "BluetoothHFP", entrada: "BluetoothHFP", hechos: 1) == 8, "el segundo a los 8 s")
revisa(V.reintentoManosLibres(salida: "BluetoothHFP", entrada: "BluetoothHFP", hechos: 2) == 15, "el tercero a los 15 s")
revisa(V.reintentoManosLibres(salida: "BluetoothHFP", entrada: "BluetoothHFP", hechos: 3) == nil, "después de 3 reintentos se rinde (como antes)")
revisa(V.reintentoManosLibres(salida: "Speaker", entrada: "BluetoothHFP", hechos: 0) == 3, "solo la entrada por manos libres: también reintenta")
revisa(V.reintentoManosLibres(salida: "Speaker", entrada: "MicrophoneBuiltIn", hechos: 0) == nil, "sin manos libres: no hay reintento nuevo")
revisa(V.reintentoManosLibres(salida: "BluetoothA2DPOutput", entrada: "MicrophoneBuiltIn", hechos: 0) == nil, "audífonos solo para escuchar: no hay reintento nuevo")
revisa(V.esperasManosLibres.reduce(0, +) <= 30, "los reintentos caben en medio minuto")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
