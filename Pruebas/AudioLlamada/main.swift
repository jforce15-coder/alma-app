import Foundation

// Prueba del audio de la llamada (Juan, 17-nov-2026): con el Modo compañero, el micrófono del teléfono de fábrica; lo que
// Juan elige manda; si lo elegido no está, lo automático (AudioLlamadaReglas.swift).
var fallos = 0
func revisa(_ c: Bool, _ m: String) { print((c ? "✓ " : "✗ ") + m); if !c { fallos += 1 } }
typealias R = AudioLlamadaReglas
let propio = R.Puerto(tipo: "MicrophoneBuiltIn", nombre: "Micrófono del iPhone")
let airpods = R.Puerto(tipo: "BluetoothHFP", nombre: "AirPods de Juan")
let lentes = R.Puerto(tipo: "BluetoothHFP", nombre: "AURA 2")
let hay = [propio, airpods, lentes]
let hoy = Date()

revisa(R.entrada(preferencia: nil, companero: false, disponibles: hay) == nil, "sin compañero y en automático, iOS decide como antes")
revisa(R.entrada(preferencia: nil, companero: true, disponibles: hay) == propio, "con el Modo compañero, el micrófono del teléfono aunque haya audífonos")
revisa(R.entrada(preferencia: "auto", companero: true, disponibles: [airpods]) == nil, "si el teléfono no da su micrófono, no se pide nada")
revisa(R.entrada(preferencia: R.guardar(lentes), companero: true, disponibles: hay) == lentes, "lo que elige Juan manda, también con compañero")
revisa(R.entrada(preferencia: R.guardar(airpods), companero: false, disponibles: hay) == airpods, "y sin compañero")
revisa(R.entrada(preferencia: R.guardar(airpods), companero: true, disponibles: [propio, lentes]) == propio, "si lo elegido no está conectado, lo automático (con compañero, el teléfono)")
revisa(R.entrada(preferencia: R.guardar(airpods), companero: false, disponibles: [propio]) == nil, "y sin compañero, iOS decide")
revisa(R.entrada(preferencia: "telefono", companero: false, disponibles: hay) == propio, "«Este iPhone» siempre usa el micrófono del teléfono")
revisa(R.guardar(propio) == "telefono" && R.guardar(lentes) == "BluetoothHFP|AURA 2", "se guarda por tipo y nombre")
let otroPerfil = R.Puerto(tipo: "BluetoothLEOutput", nombre: "AURA 2")
revisa(R.entrada(preferencia: R.guardar(lentes), companero: false, disponibles: [propio, otroPerfil]) == otroPerfil, "el mismo aparato con otro perfil se reconoce por el nombre")
revisa(R.elegida(nil, preferencia: nil) && !R.elegida(propio, preferencia: nil), "de fábrica, «Automático» lleva la palomita")
revisa(R.elegida(lentes, preferencia: "BluetoothHFP|AURA 2") && !R.elegida(airpods, preferencia: "BluetoothHFP|AURA 2"), "la palomita va en lo elegido")

revisa(R.companeroActivo(ahora: true, ultimoVisto: nil, hoy: hoy), "el Hub dice que mira: activo")
revisa(!R.companeroActivo(ahora: false, ultimoVisto: hoy, hoy: hoy), "el Hub dice que no mira: no, aunque lo hiciera hace poco")
revisa(R.companeroActivo(ahora: nil, ultimoVisto: hoy.addingTimeInterval(-120), hoy: hoy), "antes del primer aviso, si miró hace 2 min: activo")
revisa(!R.companeroActivo(ahora: nil, ultimoVisto: hoy.addingTimeInterval(-3600), hoy: hoy), "si miró hace una hora: no")
revisa(!R.companeroActivo(ahora: nil, ultimoVisto: nil, hoy: hoy), "nunca miró: no")

revisa(R.clase(lentes, lentes: true) == .lentes, "los lentes se ven como lentes")
revisa(R.clase(airpods, lentes: false) == .audifonos, "los AirPods, como audífonos")
revisa(R.clase(R.Puerto(tipo: "BluetoothA2DPOutput", nombre: "JBL Flip 6"), lentes: false) == .bocina, "una salida Bluetooth sin nombre de audífonos, como bocina")
revisa(R.clase(R.Puerto(tipo: "CarAudio", nombre: "CarPlay"), lentes: false) == .carro, "el carro, como carro")
revisa(R.clase(propio, lentes: false) == .dispositivo, "el micrófono del teléfono, como el dispositivo")
revisa(R.bocinaFija("telefono") && !R.bocinaFija(nil) && !R.bocinaFija("auto"), "la bocina fija solo si Juan la eligió")
revisa(R.explicaAutomatico(companero: true, dispositivo: "iPhone").contains("este iPhone"), "en automático con compañero se dice que usa el teléfono")

// MARK: - Sin cambiar el micrófono a media llamada con manos libres Bluetooth (Juan, 19-nov-2026)
revisa(!R.cambiaMicrofono(preferencia: "auto", salida: "BluetoothHFP", aMedia: true), "conferencia por Bluetooth HFP: el Modo compañero no cambia el micrófono a media llamada")
revisa(!R.cambiaMicrofono(preferencia: nil, salida: "BluetoothHFP", aMedia: true), "sin preferencia guardada cuenta como automático")
revisa(R.cambiaMicrofono(preferencia: "auto", salida: "BluetoothHFP", aMedia: false), "al abrir el micrófono sí se elige")
revisa(R.cambiaMicrofono(preferencia: "telefono", salida: "BluetoothHFP", aMedia: true), "si Juan eligió el micrófono, se respeta")
revisa(R.cambiaMicrofono(preferencia: "auto", salida: "BluetoothA2DPOutput", aMedia: true), "audífonos en alta calidad (A2DP): se cambia como antes")
revisa(R.cambiaMicrofono(preferencia: "auto", salida: "Speaker", aMedia: true), "con la bocina: se cambia como antes")

// MARK: - Los audífonos o lentes le ganan a la bocina fija (Juan, 4-dic-2026: los lentes se conectaban y la app los sacaba)
revisa(R.hayAudifonos(entradas: ["MicrophoneBuiltIn", "BluetoothHFP"], salidas: ["Speaker"]), "con la bocina puesta, el micrófono Bluetooth de los lentes cuenta como conectado")
revisa(!R.hayAudifonos(entradas: ["MicrophoneBuiltIn"], salidas: ["Speaker"]), "solo el teléfono: no hay audífonos")
revisa(R.hayAudifonos(entradas: [], salidas: ["CarAudio"]) && R.hayAudifonos(entradas: [], salidas: ["Headphones"]), "el carro y los de cable también cuentan")
revisa(!R.bocinaAhora(preferencia: "telefono", audifonos: true, elegidaConAudifonos: false), "bocina guardada y lentes conectados: suenan los lentes")
revisa(R.bocinaAhora(preferencia: "telefono", audifonos: false, elegidaConAudifonos: false), "bocina guardada sin audífonos: la bocina, como antes")
revisa(R.bocinaAhora(preferencia: "telefono", audifonos: true, elegidaConAudifonos: true), "si Juan la eligió con los lentes puestos, la bocina les gana")
revisa(!R.bocinaAhora(preferencia: "auto", audifonos: false, elegidaConAudifonos: true), "en automático nunca se fuerza la bocina")
revisa(R.aparatoNuevo == 1, "«aparato nuevo» es el motivo 1 de iOS (newDeviceAvailable): el que llegó con los lentes")

// MARK: - La voz llega con el motor apagado (guardia 4-dic-2026: la app se cerró justo después de que la salida brincó)
revisa(!R.tocarAhora(motorAndando: false, sonando: false), "motor apagado tras el cambio de ruta: el reproductor no se enciende (cerraba la app)")
revisa(R.tocarAhora(motorAndando: true, sonando: false), "motor andando y la voz callada: se enciende, como antes")
revisa(!R.tocarAhora(motorAndando: true, sonando: true), "ya está sonando: no se vuelve a encender")

// MARK: - El cambio de formato de la voz (guardia 16-dic-2026, Hub #1526 parte 4)
revisa(!R.cambiarFormatoSalida(salidaHz: 0, canales: 2), "salida en 0 Hz: no se reconecta el reproductor (cerraría la app)")
revisa(!R.cambiarFormatoSalida(salidaHz: 48000, canales: 0), "salida sin canales: tampoco")
revisa(R.cambiarFormatoSalida(salidaHz: 48000, canales: 2), "salida viva: se cambia al formato que pide ElevenLabs")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
