// Pruebas de la despedida única (Alma/DespedidaUnica.swift; Juan, 19-nov-2026).
//   swiftc Alma/DespedidaUnica.swift Pruebas/DespedidaUnica/main.swift -o /tmp/despedida-unica && /tmp/despedida-unica
// Las corre el robot en cada PR (testflight.yml, «Probar la despedida única»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let D = DespedidaUnica.self
/// Los saludos de la app (VozNativa.saludosBase): ninguno puede parecer despedida, o la llamada se cortaría al abrir.
enum VozDeAlmaSaludos {
    static let lista = ["Hola, cuéntame.", "Aquí estoy, ¿qué necesitas?", "Dime, ¿en qué te ayudo?", "Hola, ¿cómo vamos?",
                        "Te escucho.", "Hola, aquí contigo. ¿Qué se te ofrece?", "¿Qué tal? Cuéntame.", "Aquí estoy. ¿Por dónde empezamos?"]
}

// Qué es una despedida
revisa(D.esDespedida("Listo, queda así. Que descanses."), "«Listo, queda así. Que descanses.» es despedida")
revisa(D.esDespedida("Te dejo; si me necesitas, aquí estoy."), "«Te dejo; si me necesitas, aquí estoy» es despedida")
revisa(D.esDespedida("Perfecto, ya quedó programado. ¡Hasta luego, Juan!"), "«¡Hasta luego, Juan!» al final es despedida")
revisa(D.esDespedida("Me encargo. Cuídate."), "«Me encargo. Cuídate.» es despedida")
revisa(D.esDespedida("Que descanses"), "sin punto final también")
revisa(!D.esDespedida("¡Hola, Juan! Aquí estoy. ¿Qué hacemos?"), "el saludo no es despedida")
revisa(!D.esDespedida("Listo, le escribí a Gabriel. ¿Algo más?"), "una pregunta al final no es despedida")
revisa(!D.esDespedida("Que descanses. ¿Quieres que te recuerde lo de mañana?"), "si termina preguntando, no cuelga")
revisa(!D.esDespedida("La reserva de mañana entra a las tres y sale el domingo."), "una respuesta con datos no es despedida")
revisa(!D.esDespedida("Te dejo el resumen en pantalla con las tres reservas de la semana, los montos y las horas de entrada de cada huésped."),
       "una frase larga con «te dejo» no es despedida")
revisa(!D.esDespedida(""), "vacío no es despedida")

// Cuándo cuelga
let t0 = Date(timeIntervalSince1970: 1_000_000), lejos = Date.distantPast
func c(_ fin: Double, _ ahora: Double, juan: Double? = nil, voz: Date = lejos, trabajando: Bool = false) -> Bool {
    D.cuelga(desde: t0, finVoz: t0.addingTimeInterval(fin), juanHablo: juan.map { t0.addingTimeInterval($0) }, vozJuan: voz,
             trabajando: trabajando, ahora: t0.addingTimeInterval(ahora))
}
revisa(!c(3, 2), "mientras suena la despedida, no cuelga")
revisa(!c(3, 4.3), "a 1.3 s del final todavía espera")
revisa(c(3, 4.6), "1.5 s de silencio después de la despedida: cuelga (Juan, 23-nov-2026: una despedida y se corta)")
revisa(!c(3, 30, juan: 3.5), "Juan dijo algo nuevo después de la despedida: no cuelga (la llamada sigue)")
revisa(c(3, 4.6, juan: -10), "lo que Juan dijo antes de la despedida no cuenta")
revisa(!c(3, 4.6, voz: t0.addingTimeInterval(4.2)), "Juan está sonando (el micrófono lo oye): espera un poco")
revisa(c(3, 6.1, voz: t0.addingTimeInterval(5.5)), "respaldo final: a 3 s del fin de su voz corta aunque siga sonando ruido")
revisa(!c(3, 5.5, trabajando: true) && c(3, 6.1, trabajando: true), "con una herramienta en curso espera, pero no más de 3 s")
revisa(!c(-1, 7) && c(-1, 8.1), "si la voz nunca sonó, cuelga al tope (8 s)")
revisa(D.tras <= 2 && D.forzado <= 3, "la llamada normal corta en ≤ 2 s y el respaldo forzado es de 3 s")

// Guardia 23-nov-2026 (Juan: «se despide 2 o 3 veces en modo conferencia y la llamada queda activa»).
// Casos de llamadas reales (anonimizados): en conferencia Alma decía «Te dejo; si me necesitas, aquí estoy», ElevenLabs le
// avisaba del silencio («...») a los ~10 s y lo volvía a decir; o Juan contestaba «gracias» y ella se despedía otra vez.
revisa(D.esDespedida("De nada, buen descanso."), "«buen descanso» es despedida")
revisa(D.esDespedida("Guía detenida. Que aproveches las compras."), "«Que aproveches las compras» es despedida")
revisa(D.esDespedida("Te dejo, buen camino."), "«Te dejo, buen camino» es despedida")
revisa(!D.esDespedida("Entendido, te aviso cuando esté listo."), "la frase de segundo plano no es despedida")
revisa(!D.esDespedida("Me encargo y te cuento."), "«Me encargo y te cuento» no es despedida")

// Cortesía: no reabre la llamada
revisa(D.esCortesia("Gracias."), "«Gracias» es cortesía")
revisa(D.esCortesia("Vale, gracias."), "«Vale, gracias» es cortesía")
revisa(D.esCortesia("No. Sí, aquí estoy. Gracias."), "«No. Sí, aquí estoy. Gracias.» es cortesía")
revisa(D.esCortesia("Igualmente, Alma."), "«Igualmente, Alma» es cortesía")
revisa(D.esCortesia("..."), "el aviso de silencio («...») no es nada nuevo")
revisa(!D.esCortesia("Gracias. ¿Y lo de Gabriel?"), "una pregunta después de la cortesía sí es algo nuevo")
revisa(!D.esCortesia("Mándale a Gabriel que llego en 20 minutos."), "un pedido es algo nuevo")
revisa(!D.esCortesia("Vale, gracias, y agéndame la limpieza de mañana con Flor."), "una frase larga es algo nuevo")

// Cuál despedida es: la segunda nunca suena
let a = t0, j = { (s: Double) in t0.addingTimeInterval(s) }
revisa(D.queHace(antes: nil, juanSiguio: nil, continua: true) == .primera, "la primera despedida suena")
revisa(D.queHace(antes: a, juanSiguio: nil, continua: false) == .segunda, "llamada normal: otra despedida sin nada nuevo de Juan es la segunda")
revisa(D.queHace(antes: a, juanSiguio: j(-20), continua: false) == .segunda, "lo que Juan dijo antes de la despedida no cuenta")
revisa(D.queHace(antes: a, juanSiguio: j(5), continua: false) == .primera, "llamada normal: Juan siguió con algo nuevo, otra despedida vale")
revisa(D.queHace(antes: a, juanSiguio: j(5), continua: true) == .segunda, "conferencia: una sola despedida por conversación, aunque hablen al lado")

// Conversación continua: corta en ≤ 2 s tras la voz, sin esperar respuesta
func cc(_ fin: Double, _ ahora: Double, juan: Double? = nil, voz: Date = lejos, trabajando: Bool = false) -> Bool {
    D.cuelga(desde: t0, finVoz: t0.addingTimeInterval(fin), juanHablo: juan.map { t0.addingTimeInterval($0) }, vozJuan: voz,
             trabajando: trabajando, ahora: t0.addingTimeInterval(ahora), continua: true)
}
revisa(!cc(3, 2.9), "conferencia: mientras suena la despedida, no corta")
revisa(!cc(3, 4.3), "conferencia: a 1.3 s del final todavía no")
revisa(cc(3, 4.6), "conferencia: 1.5 s después de la despedida corta (≤ 2 s)")
revisa(D.trasContinua <= 2, "el corte en conversación continua es de 2 s o menos")
revisa(D.trasContinua < 10, "corta antes del aviso de silencio de ElevenLabs (~10 s): no hay tiempo para otra despedida")
revisa(!cc(3, 4.6, juan: 3.5), "conferencia: Juan dijo algo nuevo justo después: no corta")
revisa(!cc(3, 4.6, voz: t0.addingTimeInterval(4.0)), "conferencia: Juan está sonando: espera a que termine")
revisa(cc(3, 5.6, voz: t0.addingTimeInterval(4.0)), "conferencia: y 1.5 s después de su último sonido corta")
revisa(cc(3, 6.1, voz: t0.addingTimeInterval(6)), "conferencia: ruido sin palabras no la deja abierta más de 3 s (respaldo final)")
revisa(!cc(3, 5.5, trabajando: true) && cc(3, 6.1, trabajando: true), "conferencia: una herramienta en curso no la deja abierta más de 3 s")

// Guardia 23-nov-2026, tarde (Juan: «Alma se despide pero nunca cuelga la llamada»). Llamada real en conferencia: Alma dijo
// «Gracias por tu tiempo, ¡que tengas un excelente día!» y la lista de frases no la reconoció. Ahora se mira la forma.
revisa(D.esDespedida("Gracias por tu tiempo, ¡que tengas un excelente día!"), "«Gracias por tu tiempo, ¡que tengas un excelente día!» es despedida (la del reporte)")
revisa(D.esDespedida("¡Que tengas un excelente día!"), "«¡Que tengas un excelente día!» es despedida")
revisa(D.esDespedida("Gracias por tu tiempo."), "«Gracias por tu tiempo» es despedida")
revisa(D.esDespedida("Listo, quedó. Que pases una linda tarde."), "«Que pases una linda tarde» es despedida")
revisa(D.esDespedida("Perfecto. ¡Que tengas muy buena noche, Juan!"), "«Que tengas muy buena noche» es despedida")
revisa(D.esDespedida("Que disfrutes la cena."), "«Que disfrutes la cena» es despedida")
revisa(D.esDespedida("Excelente viaje, Juan."), "«Excelente viaje» es despedida")
revisa(D.esDespedida("Bonito fin de semana."), "«Bonito fin de semana» es despedida")
revisa(D.esDespedida("Fue un gusto. Me despido."), "«Me despido» es despedida")
revisa(D.esDespedida("Hasta otra, Juan."), "«Hasta otra» es despedida")
revisa(!D.esDespedida("¡Buenos días, Juan! Aquí estoy."), "un saludo con «buenos días» no es despedida")
revisa(!D.esDespedida("Buenas tardes. Te escucho."), "«Buenas tardes. Te escucho.» no es despedida")
revisa(!D.esDespedida("Hola, buen día."), "«Hola, buen día» no es despedida")
revisa(!D.esDespedida("Que tengas un excelente día. ¿Algo más?"), "si termina preguntando, no es despedida")
revisa(!D.esDespedida("La limpieza del viernes quedó para las tres con Flor."), "un dato con un día no es despedida")
revisa(!D.esDespedida("Mañana llegan cuatro huéspedes, dos todavía sin registro."), "«Mañana llegan…» no es despedida")
for s in VozDeAlmaSaludos.lista { revisa(!D.esDespedida(s), "el saludo «\(s)» no es despedida") }


// Pedido nuevo de Juan tras la despedida: la llamada sigue; una cortesía no.
revisa(!D.esCortesia("Ah, espera, mándale a Flor lo de mañana."), "«Ah, espera, mándale a Flor…» mantiene la llamada")
revisa(D.esCortesia("Igualmente, gracias."), "«Igualmente, gracias» no la mantiene")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
