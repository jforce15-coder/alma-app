import Foundation

// Prueba de la Tarjeta de cada turno (Hub tarjetaturno.js; Juan, 24-nov-2026: «mostrar información SIEMPRE»):
// cuándo la app pide vozTurno (TarjetaTurno.swift) y el tablero que va al iPad por la red de cerca (RetransmisionReglas.swift).
var fallos = 0
func revisa(_ c: Bool, _ m: String) { print((c ? "✓ " : "✗ ") + m); if !c { fallos += 1 } }

var t = TurnoTarjeta()
t.juan("  ¿Cómo vamos   de gastos? ")
let b = t.alma("Este mes los gastos van en US$ 1,250.", conClaudio: false)
revisa(b?["alma"] == "Este mes los gastos van en US$ 1,250." && b?["yo"] == "¿Cómo vamos de gastos?", "cada respuesta de Alma pide su tarjeta, con lo último que dijiste")
revisa(t.alma("Este mes los gastos van en US$ 1,250.", conClaudio: false) == nil, "la misma respuesta dos veces no se vuelve a pedir")
revisa(t.alma("Listo.", conClaudio: false) == nil && t.alma("¿Algo más?", conClaudio: false) == nil, "una respuesta de una o dos palabras no pide nada")
revisa(t.alma("Marcela llega mañana al 1104 de Ignacio.", conClaudio: true) == nil, "con Claudio no se pide (se ve su panel)")
revisa(t.alma("Marcela llega mañana al 1104 de Ignacio.", conClaudio: false) != nil, "un turno nuevo sí")
let largo = String(repeating: "palabra ", count: 600)
revisa((t.alma(largo, conClaudio: false)?["alma"] ?? "").count <= TurnoTarjeta.largoAlma, "lo que se manda se corta a 2000 letras")
t.empezar()
revisa(t.yo.isEmpty && t.alma("Marcela llega mañana al 1104 de Ignacio.", conClaudio: false) != nil, "otra llamada empieza limpia (puede volver a pedir lo mismo)")

// El tablero por la red de cerca
let crudo: [String: Any] = ["tipo": "datos", "clave": "tema:dinero:abc", "id": "tt1", "titulo": "Dinero", "cuadros": [["id": "imagen", "tipo": "foto"]]]
let d = try! JSONSerialization.data(withJSONObject: crudo)
if case let .tarjeta(j)? = PaqueteVivo.leer(PaqueteVivo.tarjeta(d).datos()), let o = (try? JSONSerialization.jsonObject(with: j)) as? [String: Any] {
    revisa(o["id"] as? String == "tt1" && o["clave"] as? String == "tema:dinero:abc", "el tablero llega al iPad igual (JSON con clave e id)")
} else { revisa(false, "el tablero llega al iPad igual (JSON con clave e id)") }
revisa(PaqueteVivo.leer(Data([6]) + Data("[1,2]".utf8)) == nil && PaqueteVivo.leer(Data([6]) + Data("{\"a\":1}".utf8)) == nil, "lo que no es un tablero (sin clave ni id) se ignora")
revisa(PaqueteVivo.leer(Data([6]) + Data(repeating: 0x20, count: PaqueteVivo.largoTarjeta + 10)) == nil, "un tablero gigante se ignora")

// El iPad muestra solo la llamada del iPhone, callado
var r = ReglasRetransmision(); r.ipad = true
revisa(r.busca && r.recibe && !r.suena, "el iPad busca y muestra la llamada del iPhone sin encender el Modo compañero, callado")
r.sonidoAqui = true
revisa(!r.suena, "sin el Modo compañero, el sonido del iPad sigue apagado (una sola voz)")
r.llamadaAqui = true
revisa(!r.busca && !r.recibe, "si la llamada es en el iPad, no muestra otra")
let tel = ReglasRetransmision()
revisa(!tel.busca && !tel.recibe, "el iPhone (sin el modo) no busca a nadie")

print(fallos == 0 ? "OK" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
