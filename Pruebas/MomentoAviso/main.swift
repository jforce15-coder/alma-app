// Pruebas de cuándo Alma dice un aviso en voz alta (Alma/MomentoAviso.swift, Juan 25-nov-2026).
//   swiftc Alma/MomentoAviso.swift Pruebas/MomentoAviso/main.swift -o /tmp/momento-aviso && /tmp/momento-aviso
// Las corre el robot en cada PR (testflight.yml, «Probar el momento de los avisos»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func en(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// Dónde
revisa(MomentoAviso.puedeHablar(calle: true, conferencia: false), "en el Modo calle sí")
revisa(MomentoAviso.puedeHablar(calle: false, conferencia: true), "en conferencia sí")
revisa(!MomentoAviso.puedeHablar(calle: false, conferencia: false), "fuera de esos modos (la app abierta o dormida), nunca voz")
revisa(MomentoAviso.esperaRespuesta(.conferencia) && !MomentoAviso.esperaRespuesta(.calle), "conferencia espera respuesta; el Modo calle no")

// Cuándo
revisa(MomentoAviso.silencioDeFabrica == 30 && MomentoAviso.silencio == 30, "de fábrica, 30 s de silencio")
revisa(MomentoAviso.falta(ahora: en(100), ultimaVoz: nil, finInteraccion: nil) == 0, "sin voz reciente: ya")
revisa(MomentoAviso.falta(ahora: en(10), ultimaVoz: en(0), finInteraccion: nil) == 20, "alguien habló hace 10 s: faltan 20")
revisa(MomentoAviso.falta(ahora: en(30), ultimaVoz: en(0), finInteraccion: nil) == 0, "a los 30 s de silencio: ya")
revisa(MomentoAviso.falta(ahora: en(3), ultimaVoz: en(1), finInteraccion: en(0)) == 0, "justo al terminar una interacción (con su eco): ya")
revisa(MomentoAviso.falta(ahora: en(6), ultimaVoz: en(4), finInteraccion: en(0)) == 28, "si alguien volvió a hablar después de la interacción, espera el silencio")
revisa(MomentoAviso.falta(ahora: en(20), ultimaVoz: en(0), finInteraccion: en(0)) == 10, "pasada la ventana de fin, cuenta el silencio")

// El Hub manda el tiempo
revisa(MomentoAviso.delHub(NSNumber(value: 45)) == 45, "el Hub lo cambia (45 s)")
revisa(MomentoAviso.delHub(NSNumber(value: 2)) == nil && MomentoAviso.delHub(nil) == nil && MomentoAviso.delHub("x") == nil, "fuera de 5 a 300 s o sin dato: de fábrica")
MomentoAviso.silencioHub = 45
revisa(MomentoAviso.falta(ahora: en(30), ultimaVoz: en(0), finInteraccion: nil) == 15, "con 45 s del Hub, a los 30 s faltan 15")
MomentoAviso.silencioHub = nil

// Dentro de la conversación con la voz local (25-nov-2026: la respuesta de segundo plano nunca se oyó con la llamada abierta)
revisa(MomentoAviso.enConversacion(resultado: true, donde: .conferencia, conversacionLocal: true, quieta: true), "conferencia con la voz local, en silencio: el resultado se dice ahí")
revisa(MomentoAviso.enConversacion(resultado: true, donde: .calle, conversacionLocal: true, quieta: true), "Modo calle con la voz local: también")
revisa(!MomentoAviso.enConversacion(resultado: true, donde: .conferencia, conversacionLocal: true, quieta: false), "si Juan habla o Alma habla o piensa: espera su silencio")
revisa(!MomentoAviso.enConversacion(resultado: false, donde: .conferencia, conversacionLocal: true, quieta: true), "lo que no es resultado de un pedido espera como siempre")
revisa(!MomentoAviso.enConversacion(resultado: true, donde: .ninguno, conversacionLocal: true, quieta: true), "fuera de calle o conferencia, no")
revisa(!MomentoAviso.enConversacion(resultado: true, donde: .conferencia, conversacionLocal: false, quieta: true), "con ElevenLabs no (no se le puede meter una frase)")
revisa(MomentoAviso.fraseEnConversacion(hablar: " Borrador listo. ¿Lo envío? ", texto: "x") == "Borrador listo. ¿Lo envío?", "la frase del Hub, tal cual")
revisa(MomentoAviso.fraseEnConversacion(hablar: "", texto: "El mensaje no ha salido") == "Listo: El mensaje no ha salido", "sin frase del Hub: la respuesta lista con el aviso")
revisa(MomentoAviso.prontoCada <= 10 && MomentoAviso.prontoDura >= 120, "con algo por detrás, pregunta por avisos seguido (no cada 45 s)")
revisa(MomentoAviso.buscaAvisos(vozLibre: true, hablando: false, conversacionLocal: false), "voz libre: pregunta como siempre")
revisa(MomentoAviso.buscaAvisos(vozLibre: false, hablando: true, conversacionLocal: true), "conversación con la voz local: también pregunta")
revisa(!MomentoAviso.buscaAvisos(vozLibre: false, hablando: true, conversacionLocal: false), "llamada de ElevenLabs: no se lleva avisos que no puede decir")

// La respuesta lista (Juan, 27-nov-2026): empieza con el resultado, nunca con una pregunta ni con «¿Quieres que te cuente?»
let lista = MomentoAviso.fraseResultado("los ingresos de anoche: 4 reservas, $1,240 en total. ¿Quieres que te cuente?")
revisa(lista.hasPrefix("Listo: ") && !lista.contains("?") && lista.contains("$1,240"), "respuesta lista en conferencia: «Listo: …» con los números y sin pregunta (\(lista))")
revisa(!MomentoAviso.fraseResultado("¿Quieres que te cuente?").hasPrefix("¿"), "la respuesta lista nunca empieza con una pregunta")
revisa(MomentoAviso.fraseResultado("Listo, ya quedó.") == "Listo, ya quedó." && MomentoAviso.fraseResultado("No pude entrar.") == "No pude entrar.", "sin «Listo» doble; si no se pudo, tal cual")
revisa(MomentoAviso.fraseEnConversacion(hablar: "", texto: "ya llegaron las toallas") == "Listo: ya llegaron las toallas", "dentro de la conversación, sin frase del Hub: la respuesta lista")

// Nunca en una llamada (Juan, 27-nov-2026: «las notificaciones no deben cortar la llamada»)
revisa(MomentoAviso.enLlamada(alma: true, telefono: false) && MomentoAviso.enLlamada(alma: false, telefono: true) && !MomentoAviso.enLlamada(alma: false, telefono: false),
       "la llamada de Alma o una de teléfono/WhatsApp cuentan como llamada")
revisa(!MomentoAviso.puedeSonar(enLlamada: true) && MomentoAviso.puedeSonar(enLlamada: false), "en una llamada ningún aviso suena (voz, sonido ni Siri)")
revisa(MomentoAviso.falta(ahora: en(1), ultimaVoz: nil, finInteraccion: en(0)) == 0, "al colgar (fin de la interacción, nadie habló después): sale en ese primer silencio")

// Dentro de la llamada de Alma (Juan, 3-dic-2026: «si hay una llamada activa, espera a un silencio para dar la notificación
// en la llamada y no como un audio independiente»)
revisa(MomentoAviso.dentroDeLaLlamada(donde: .calle, alma: true, eleven: true, telefono: false), "llamada de ElevenLabs con Alma en el Modo calle: el aviso va dentro")
revisa(MomentoAviso.dentroDeLaLlamada(donde: .conferencia, alma: true, eleven: true, telefono: false), "en conferencia: también")
revisa(!MomentoAviso.dentroDeLaLlamada(donde: .calle, alma: false, eleven: true, telefono: false), "con Claudio: espera a colgar")
revisa(!MomentoAviso.dentroDeLaLlamada(donde: .calle, alma: true, eleven: false, telefono: false), "con la voz local o de respaldo: espera a colgar")
revisa(!MomentoAviso.dentroDeLaLlamada(donde: .calle, alma: true, eleven: true, telefono: true), "con una llamada de teléfono o WhatsApp: espera a colgar")
revisa(!MomentoAviso.dentroDeLaLlamada(donde: .ninguno, alma: true, eleven: true, telefono: false), "fuera del Modo calle y de conferencia: nunca voz")
revisa(MomentoAviso.buscaAvisos(vozLibre: false, hablando: true, conversacionLocal: false, llamadaAlma: true), "llamada con Alma: pregunta por avisos (para decirlos dentro)")
revisa(!MomentoAviso.buscaAvisos(vozLibre: false, hablando: false, conversacionLocal: false, llamadaAlma: true), "conectando todavía: no pregunta")

func silencio(_ ahora: TimeInterval, finVoz: TimeInterval = 0, resp: TimeInterval? = nil, juan: TimeInterval? = nil, herr: Bool = false, saludo: Bool = false,
              turno: TimeInterval? = nil, respondio: TimeInterval? = nil, largo: TimeInterval = 30) -> Bool {
    MomentoAviso.silencioEnLlamada(ahora: en(ahora), finVozAlma: en(finVoz), respuestaAlma: resp.map(en), vozJuan: juan.map(en), herramienta: herr, saludando: saludo,
                                   turnoJuan: turno.map(en), respondio: respondio.map(en), silencio: largo)
}
revisa(silencio(10, finVoz: 5, resp: 2, juan: 4), "Alma terminó, Juan calló 6 s, nadie espera: es el silencio")
revisa(!silencio(5.2, finVoz: 5, resp: 2, juan: 1), "Alma acaba de terminar (menos de 0,35 s): espera")
revisa(!silencio(4, finVoz: 8, juan: 0), "Alma habla todavía: espera")
revisa(!silencio(10, finVoz: 0, resp: 9.5), "el texto de Alma acaba de llegar (su audio puede venir): espera")
revisa(!silencio(10, finVoz: 0, juan: 8), "Juan habló hace 2 s: espera")
revisa(!silencio(10, finVoz: 0, juan: 7), "Juan habló después de Alma y calló 3 s: la plática sigue abierta, espera")
revisa(silencio(38, finVoz: 0, juan: 7), "Juan habló después de Alma y calló 30 s (el silencio del Hub): ya")

// Un solo canal de voz (Juan, 4-dic-2026: «Alma lo debe meter orgánicamente en la llamada cuando se finalice lo que se
// está hablando»): el 4-dic el aviso se metió en una pausa de 3 s de un dictado largo y se pegó al pedido de Juan.
revisa(!silencio(7, finVoz: 5, resp: 2), "Alma terminó hace 2 s: Juan todavía puede seguir, espera")
revisa(silencio(9.5, finVoz: 5, resp: 2), "Alma terminó hace 4,5 s y nadie siguió: se cerró lo que se hablaba, ya")
revisa(!silencio(24, finVoz: 5, resp: 2, juan: 20), "dictado con pausas (Juan habló de 10 a 20 s, sin respuesta aún): 4 s de pausa no bastan")
revisa(!silencio(45, finVoz: 5, resp: 2, juan: 20), "el mismo dictado a los 25 s de pausa: espera")
revisa(silencio(51, finVoz: 5, resp: 2, juan: 20), "el mismo dictado tras 30 s de silencio: ya")
revisa(silencio(31, finVoz: 5, resp: 2, juan: 20, largo: 10), "con el silencio que mandó el Hub (10 s): a los 11 s, ya")
revisa(silencio(12, finVoz: 5, resp: 2, juan: 6), "la voz de Juan pegada al final de Alma (su eco, menos de 1,5 s) no abre la plática")
revisa(!silencio(30, finVoz: 5, turno: 25, respondio: 6), "Juan terminó su turno y Alma no le ha respondido: espera")

// Juan, 10-dic-2026 (conv de las 11:27 UTC): a los 128 s Juan empezaba «Eh, ponme-» justo después de que respondió
// guiar_camino y a los 133 s entró el aviso de promesa vencida; Alma nunca dijo la ruta.
func silencioH(_ ahora: TimeInterval, finVoz: TimeInterval, resp: TimeInterval?, juan: TimeInterval? = nil, fin: TimeInterval?) -> Bool {
    MomentoAviso.silencioEnLlamada(ahora: en(ahora), finVozAlma: en(finVoz), respuestaAlma: resp.map(en), vozJuan: juan.map(en), herramienta: false, saludando: false,
                                   turnoJuan: nil, respondio: nil, herramientaFin: fin.map(en))
}
revisa(MomentoAviso.juanCalla == 6, "Juan lleva 6 s callado (antes 3): su frase puede seguir aunque se corte")
revisa(!silencioH(133, finVoz: 121, resp: 120, fin: 127), "la herramienta contestó a los 127 s y Alma aún no dijo su resultado: a los 133 s espera")
revisa(silencioH(153, finVoz: 121, resp: 120, fin: 127), "a los 153 s (26 s sin decirlo) ya no espera más")
revisa(silencioH(140, finVoz: 132, resp: 130, fin: 127), "Alma ya dijo el resultado (130 s) y lleva callada: ya")
revisa(!silencioH(134, finVoz: 121, resp: 120, juan: 129, fin: nil) , "Juan empezó a hablar a los 129 s: a los 134 s todavía no (6 s)")
revisa(!MomentoAviso.yaHuboEnLlamada(tipo: "promesa_vencida", dichos: []), "la primera promesa vencida de la llamada sí se dice")
revisa(MomentoAviso.yaHuboEnLlamada(tipo: "promesa_vencida", dichos: ["promesa_vencida"]), "la segunda promesa vencida en la misma llamada no (queda en la notificación)")
revisa(!MomentoAviso.yaHuboEnLlamada(tipo: "otro", dichos: ["otro"]) && !MomentoAviso.yaHuboEnLlamada(tipo: nil, dichos: ["promesa_vencida"]), "otros tipos, o sin tipo (Hub viejo), como siempre")

// La voz de los avisos mueve la roca (Juan, 4-dic-2026): las mismas unidades que la llamada (RMS × 6, entre 0 y 1)
revisa(MomentoAviso.nivelDeVoz(db: -160) == 0 && MomentoAviso.nivelDeVoz(db: -61) == 0, "sin voz: la roca quieta")
revisa(MomentoAviso.nivelDeVoz(db: .nan) == 0 && MomentoAviso.nivelDeVoz(db: -.infinity) == 0, "un valor inválido cuenta como silencio")
revisa(abs(MomentoAviso.nivelDeVoz(db: -20) - 0.6) < 0.001, "voz normal (−20 dB): 0,6, como Alma en la llamada")
revisa(MomentoAviso.nivelDeVoz(db: 0) == 1 && MomentoAviso.nivelDeVoz(db: 6) == 1, "voz fuerte: nunca más de 1")
revisa(MomentoAviso.nivelDeVoz(db: -30) < MomentoAviso.nivelDeVoz(db: -20), "más fuerte, más movimiento")
revisa(!silencio(30, herr: true), "corre una herramienta: espera")
revisa(!silencio(30, saludo: true), "el saludo sigue: espera")
revisa(!silencio(30, turno: 20, respondio: 10), "Juan dijo algo y Alma no le ha respondido: espera")
revisa(silencio(30, turno: 20, respondio: 22), "Alma ya le respondió a Juan: ya")
revisa(silencio(80, turno: 20), "un turno de hace más de 45 s ya no espera respuesta")
revisa(MomentoAviso.juanEsperaRespuesta(turno: en(0), respondio: nil, ahora: en(10)) && !MomentoAviso.juanEsperaRespuesta(turno: nil, respondio: nil, ahora: en(10)),
       "Juan espera solo si dijo algo y no hubo respuesta")

let m = MomentoAviso.mensajeEnLlamada("Listo: llegaron «las toallas» al 1104.")
revisa(MomentoAviso.esAvisoDeLaApp(m), "el turno del aviso lleva su marca (no es un pedido de Juan)")
revisa(m.contains("llegaron \"las toallas\" al 1104") && m.contains("sigue escuchando"), "lleva la frase (sin comillas anidadas) y pide seguir escuchando (\(m))")
revisa(!MomentoAviso.esAvisoDeLaApp("Alma, ¿qué dice el aviso de la app?"), "lo que Juan dice no se toma como aviso de la app")
revisa(MomentoAviso.esAvisoDeLaApp("  (aviso de la app, no lo dije yo: x)"), "la marca se reconoce aunque cambien mayúsculas o espacios")
revisa(MomentoAviso.contextoEnLlamada(String(repeating: "a", count: 900)).count < 800, "el contexto del aviso va corto (600 caracteres más su aviso de no mezclarlo)")

// Revisando un aviso tocado (Hub Decisión 150)
let t0 = Date(timeIntervalSince1970: 1000)
revisa(MomentoAviso.revisando(hasta: t0.addingTimeInterval(25), ahora: t0, alFrente: true), "la página dijo que sigue ahí: la voz espera")
revisa(!MomentoAviso.revisando(hasta: t0.addingTimeInterval(25), ahora: t0.addingTimeInterval(26), alFrente: true), "la página dejó de avisar: la voz vuelve sola")
revisa(!MomentoAviso.revisando(hasta: t0.addingTimeInterval(25), ahora: t0, alFrente: false), "Alma se fue atrás: la voz vuelve")
revisa(!MomentoAviso.revisando(hasta: nil, ahora: t0, alFrente: true), "sin tocar nada, como siempre")
revisa(MomentoAviso.latido > 8 * 2, "aguanta perder un aviso de la página")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("OK")
