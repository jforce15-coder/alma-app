// Pruebas de la despedida única (Alma/DespedidaUnica.swift; Juan, 19-nov-2026).
//   swiftc Alma/DespedidaUnica.swift Pruebas/DespedidaUnica/main.swift -o /tmp/despedida-unica && /tmp/despedida-unica
// Las corre el robot en cada PR (testflight.yml, «Probar la despedida única»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let D = DespedidaUnica.self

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
revisa(!c(3, 7), "a los 4 s del final todavía espera")
revisa(c(3, 8.1), "5 s de silencio después de la despedida: cuelga")
revisa(!c(3, 30, juan: 6), "Juan respondió después de la despedida: no cuelga (la llamada sigue)")
revisa(c(3, 8.1, juan: -10), "lo que Juan dijo antes de la despedida no cuenta")
revisa(!c(3, 8.1, voz: t0.addingTimeInterval(7.5)), "Juan está hablando (el micrófono lo oye): no cuelga encima")
revisa(!c(3, 10, voz: t0.addingTimeInterval(6)), "la cuenta de 5 s empieza de nuevo desde que Juan dejó de sonar")
revisa(c(3, 11.1, voz: t0.addingTimeInterval(6)), "y si no llega nada escrito, a los 5 s de su último sonido cuelga")
revisa(!c(3, 20, trabajando: true), "con una herramienta en curso no cuelga")
revisa(!c(-1, 10) && c(-1, 25.1), "si la voz nunca sonó, cuelga al tope")
revisa(c(3, 43.1, voz: t0.addingTimeInterval(43)), "ruido sin palabras 40 s después de la despedida: cuelga igual")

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
revisa(cc(3, 11.1, voz: t0.addingTimeInterval(11)), "conferencia: ruido sin palabras no la deja abierta más de 8 s")
revisa(!cc(3, 6, trabajando: true), "conferencia: con una herramienta en curso no corta")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
