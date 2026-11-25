// Pruebas de la voz local conversacional (Alma/VozNeuralReglas.swift; Juan, 24-nov-2026: «se escucha completamente robótica»).
//   swiftc Alma/FonemasES.swift Alma/VozNeuralReglas.swift Pruebas/VozNeural/main.swift -o /tmp/voz-neural && /tmp/voz-neural
// Las corre el robot en cada PR (testflight.yml, «Probar la voz local conversacional»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias N = VozNeuralReglas

// MARK: - Qué motor dice cada frase: nunca la del iPhone si la neural está lista

let ambas: [N.Motor] = [.pocket, .kokoro]
revisa(N.motor(cadena: ambas, fallos: [:]) == .pocket, "con la voz gratis lista, habla la voz gratis")
revisa(N.motor(cadena: [.kokoro, .pocket], fallos: [:]) == .kokoro, "si eligió Kokoro primero, Kokoro")
revisa(N.motor(cadena: [.kokoro], fallos: [:]) == .kokoro, "solo Kokoro en el teléfono: Kokoro (no la del iPhone)")
revisa(N.motor(cadena: [], fallos: [:]) == .iphone, "sin ninguna neural en el teléfono: la del iPhone (y se anota)")
revisa(!N.usaIphone(cadena: ambas, fallos: [:]) && !N.usaIphone(cadena: [.pocket], fallos: [.pocket: 1]),
       "nunca la del iPhone con una neural lista, ni tras una sola falla")
revisa(N.motor(cadena: ambas, fallos: [.pocket: 1]) == .pocket, "una falla no basta: la siguiente frase vuelve a la voz gratis")
revisa(N.motor(cadena: ambas, fallos: [.pocket: N.maxFallos]) == .kokoro, "la voz gratis falló 2 veces: el resto con Kokoro (sigue neural)")
revisa(N.motor(cadena: ambas, fallos: [.pocket: 2, .kokoro: 2]) == .iphone && N.usaIphone(cadena: ambas, fallos: [.pocket: 2, .kokoro: 2]),
       "solo con las dos neurales perdidas en la conversación, la del iPhone")
revisa(N.siguiente(despuesDe: .pocket, cadena: ambas, fallos: [.pocket: 1]) == .kokoro, "falla la voz gratis con una frase: esa frase con Kokoro")
revisa(N.siguiente(despuesDe: .pocket, cadena: [.pocket], fallos: [.pocket: 1]) == .iphone, "sin Kokoro: esa frase con la del iPhone")
revisa(N.siguiente(despuesDe: .kokoro, cadena: ambas, fallos: [.kokoro: 1]) == .iphone, "falla Kokoro (el último neural): esa frase con la del iPhone")
revisa(N.siguiente(despuesDe: .kokoro, cadena: [.kokoro, .pocket], fallos: [.kokoro: 1]) == .pocket, "Kokoro primero y falla: la voz gratis")
revisa(N.siguiente(despuesDe: .pocket, cadena: ambas, fallos: [.pocket: 1, .kokoro: 2]) == .iphone, "Kokoro ya perdido: no se intenta otra vez")

// MARK: - Trabada no es lenta

revisa(N.sinAudio(primerTrozo: true, fria: false) == 6 && N.sinAudio(primerTrozo: true, fria: true) == 12 && N.sinAudio(primerTrozo: false, fria: false) == 4,
       "trabada: 6 s sin el primer audio (12 s si abre el modelo), 4 s entre trozos")
// Lo que pasó el 24-nov-2026 a las 10:45: 0,7 s de voz en 1,0 s · 1,6 en 2,5 · 0,8 en 1,5 → antes, el resto con la del iPhone.
var r: Double? = nil, juntando = false
for (seg, voz) in [(1.0, 0.7), (2.5, 1.6), (1.5, 0.8)] { r = N.ritmo(r, segundos: seg, audio: voz); juntando = N.juntar(ritmo: r, antes: juntando) }
revisa(juntando && (r ?? 0) > 1.4, "el caso del 24-nov: lenta → junta cada frase (y sigue la voz neural, no la del iPhone)")
for (seg, voz) in [(0.6, 2.0), (0.3, 0.9), (0.4, 1.3), (0.3, 1.0)] { r = N.ritmo(r, segundos: seg, audio: voz); juntando = N.juntar(ritmo: r, antes: juntando) }
revisa(!juntando, "el teléfono vuelve a ir bien: suena mientras se arma otra vez")
revisa(N.ritmo(nil, segundos: 0.5, audio: 0.2) == nil && N.ritmo(0.4, segundos: 3, audio: 0.1) == 0.4, "un «ajá» o un «sí» no dicen nada del ritmo")
revisa(!N.juntar(ritmo: 0.8, antes: false) && N.juntar(ritmo: 0.8, antes: true) && N.juntar(ritmo: 0.95, antes: false), "con margen: no va y viene")

// MARK: - Sin huecos: la oración suena cuando alcanza (Juan, 25-nov-2026)

// Teléfono rápido (arma 1 s de voz en 0,5 s): el primer pedacito (0,16 s) no alcanza para esperar el bloque siguiente;
// con el segundo bloque (0,64 s) ya suena. Medio bloque más de espera, sin el hueco tras el primer pedacito.
revisa(!N.soltar(enCola: 0, junto: 0.16, falta: 9.8, ritmo: 0.5) && N.soltar(enCola: 0, junto: 0.64, falta: 9.4, ritmo: 0.5),
       "rápido: espera un bloque, no la oración entera")
// Teléfono lento (1,3 s por segundo de voz), oración de 10 s: hace falta ~5 s juntos antes de sonar.
revisa(!N.soltar(enCola: 0, junto: 3, falta: 7, ritmo: 1.3) && N.soltar(enCola: 0, junto: 6, falta: 4, ritmo: 1.3),
       "lento: junta lo suficiente para que la oración no se corte a la mitad")
// Mientras suena la oración anterior (quedan 4 s en cola), la siguiente entra en cuanto llega su primer audio.
revisa(N.soltar(enCola: 4, junto: 0.16, falta: 9, ritmo: 0.9), "la siguiente oración se arma mientras suena la actual: entra sin espera")
revisa(N.ritmoParaSoltar(guardado: nil, segundos: 0.3, audio: 0.16) == N.ritmoSinMedir
       && N.ritmoParaSoltar(guardado: 0.5, segundos: 3, audio: 1.5) == 2.0 && N.ritmoParaSoltar(guardado: 1.1, segundos: 0.6, audio: 1.2) == 1.1,
       "el ritmo: el guardado (o 0,9 si nunca se midió); si esta oración va más lenta, el de ahora")
revisa(abs(N.duracion(String(repeating: "a", count: 160)) - 10.4) < 0.01, "una oración de 160 letras se estima en ~10 s")

// MARK: - Pausas entre frases

revisa(N.pausa("¿Lo uno?") > N.pausa("Listo.") && N.pausa("Mira…") > N.pausa("¿Y tú?") && N.pausa("Ojo:") < N.pausa("Listo."),
       "pregunta y exclamación con más pausa que el punto; los puntos suspensivos, la más larga")
revisa(N.pausa("«Hola.»") == N.pausa("Hola.") && N.pausa("") == 0, "las comillas de cierre no cuentan")
revisa(abs(N.pausa("Listo.", motor: .pocket) - N.pausa("Listo.") - 0.10) < 1e-9 && N.pausa("Listo.", motor: .kokoro) == N.pausa("Listo.")
       && N.pausa("¿Y tú?", motor: .iphone) == N.pausa("¿Y tú?"), "con la voz gratis, 0,10 s más entre oraciones (unos 0,4 s); Kokoro y el iPhone igual")
revisa(N.silencio(0.25, hz: 24000).count == 6000 * 2 && N.silencio(-1, hz: 24000).isEmpty, "el silencio en PCM de 16 bits")

// MARK: - Frases cortas, con la siguiente (con coma si terminaban en punto o exclamación)

revisa(N.unirCortas(["¡Hola, Juan!", "¿Cómo vas?", "Ya revisé las limpiezas de mañana y todo está en orden."])
       == ["Hola, Juan, ¿Cómo vas? Ya revisé las limpiezas de mañana y todo está en orden."], "«¡Hola, Juan!» y «¿Cómo vas?» van con la siguiente (con coma)")
revisa(N.unirCortas(["Juan, ya revisé el cambio y las pruebas salieron en verde.", "¿Lo uno?"])
       == ["Juan, ya revisé el cambio y las pruebas salieron en verde, ¿Lo uno?"], "la última corta va con la anterior")
revisa(N.unirCortas(["Listo, ya quedó.", "Te aviso en cuanto me confirme, ¿va?"]) == ["Listo, ya quedó, Te aviso en cuanto me confirme, ¿va?"], "punto a coma")
revisa(N.unirCortas(["Listo."]) == ["Listo."] && N.unirCortas([]) == [], "una sola, tal cual")
let larga = String(repeating: "palabra ", count: 23).trimmingCharacters(in: .whitespaces) + "."
revisa(N.unirCortas(["Sí.", larga]).count == 2, "no se junta si pasa de 180 letras")
revisa(N.unirCortas(["Una frase con bastantes palabras para ir sola.", "Otra frase también con bastantes palabras."]).count == 2, "las largas, cada una sola")
revisa(N.conComa("¡Hola, Juan!") == "Hola, Juan," && N.conComa("Listo.") == "Listo," && N.conComa("¿Cómo vas?") == "¿Cómo vas?", "con coma; la pregunta, igual")

// MARK: - El texto como se habla

revisa(N.texto("llega el viernes a las 15:30.") == "llega el viernes a las tres y media de la tarde.", "«a las 15:30» → «a las tres y media de la tarde»")
revisa(N.texto("a la 1:00 h") == "a la una de la tarde" || N.texto("a la 1:00 h") == "a la una de la mañana", "la una, en singular")
revisa(N.texto("a las 13:00") == "a la una de la tarde", "«13:00» → «la una de la tarde»")
revisa(N.texto("sale a las 9:45") == "sale a las nueve y cuarenta y cinco de la mañana", "«9:45» de la mañana")
revisa(N.texto("a las 21:15") == "a las nueve y cuarto de la noche", "y cuarto, de la noche")
revisa(N.texto("a las 12:00") == "a las doce del mediodía", "mediodía")
revisa(N.texto("el 1104") == "el mil ciento cuatro", "los números con palabras (FonemasES)")
revisa(N.texto("son 250 dólares") == "son doscientos cincuenta dólares" && N.texto("el 30%") == "el treinta por ciento", "dinero y porcentajes")
revisa(N.texto("¡Listo! 🎉 Ya quedó 👍") == "Listo. Ya quedó", "sin emojis (y sin «¡!»: la voz no actúa)")
revisa(N.texto("¿Lo uno?") == "¿Lo uno?" && N.texto("Hola, Juan.") == "Hola, Juan.", "lo que no es número ni hora queda igual (con sus signos)")
revisa(N.texto("15:30") == "tres y media de la tarde", "una hora sola, sin artículo")
let h = N.hora(0, 0)
revisa(h.0 == "doce de la noche" && !h.1 && N.hora(1, 5).0 == "una y cinco de la mañana" && N.hora(1, 5).1, "medianoche y la una")

// MARK: - Asegurar y el aviso

revisa(N.reintento(1) == 30 && N.reintento(2) == 120 && N.reintento(3) == 600 && N.reintento(9) == 1800, "reintentos: 30 s, 2 min, 10 min y cada 30 min")
revisa(N.bajarGratis(lista: false, bajando: false) && !N.bajarGratis(lista: true, bajando: false) && !N.bajarGratis(lista: false, bajando: true),
       "la voz gratis se baja siempre que falte (no dos veces)")
revisa(N.bajarKokoro(listo: false, bajando: false, wifi: true) && !N.bajarKokoro(listo: false, bajando: false, wifi: false), "Kokoro, solo con Wi-Fi")
revisa(N.motivoIphone(cadenaVacia: true, gratisBajando: 0.42, ultimoError: nil) == "la voz neural aún se está bajando (42 %)", "motivo: bajando")
revisa(N.motivoIphone(cadenaVacia: true, gratisBajando: nil, ultimoError: nil) == "la voz neural no está en el teléfono", "motivo: no está")
revisa(N.motivoIphone(cadenaVacia: false, gratisBajando: nil, ultimoError: "Kokoro no pudo").hasPrefix("la voz neural falló: Kokoro"), "motivo: falló, con cuál")

// Sereno (Juan, 25-nov-2026: «sobre todo con voz local, la voz es demasiado dramatizada»): sin signos que la hagan actuar
revisa(N.sereno("¡Hola, Juan! Aquí estoy. ¿Qué hacemos?") == "Hola, Juan. Aquí estoy. ¿Qué hacemos?", "sin «¡…!»; la pregunta conserva su signo")
revisa(N.sereno("¡Listo!!! ¿En serio?!") == "Listo. ¿En serio?", "«!!!» → «.» y «?!» → «?»")
revisa(N.sereno("Hay dos situaciones... y una más…") == "Hay dos situaciones. y una más.", "los puntos suspensivos no la vuelven teatral")
revisa(N.sereno("Ya quedó LISTO, NUNCA tan rápido") == "Ya quedó listo, nunca tan rápido", "una palabra gritada va en minúsculas")
revisa(N.sereno("NO, ya está") == "no, ya está" && N.sereno("MÁS tarde") == "más tarde", "también las gritadas cortas")
revisa(N.sereno("Te mando el PR y el PDF") == "Te mando el PR y el PDF", "las siglas cortas quedan (FonemasES las deletrea)")
revisa(N.sereno("Hola, Juan.") == "Hola, Juan." && N.sereno("¿Lo uno?") == "¿Lo uno?", "lo tranquilo queda igual")
revisa(N.texto("¡Uy, qué bien! ¡NUNCA había quedado tan rápido!") == "Uy, qué bien. nunca había quedado tan rápido.", "texto() ya sale sereno")

// La entrada suave: el primer trozo sube de volumen sin golpe
let pcm: Data = { var m = [Int16](repeating: 10000, count: 4800); return m.withUnsafeMutableBytes { Data($0) } }()   // 0,2 s a 24 kHz
let f = N.fundido(pcm, hz: 24000)
let mf: [Int16] = f.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
revisa(f.count == pcm.count, "el fundido no cambia el largo")
revisa(mf[0] == 0 && mf[1800] > 0 && mf[1800] < 10000 && mf[3599] == 10000 && mf[4799] == 10000, "de 0 a todo el volumen en 0,15 s y después igual")
revisa(zip(mf.prefix(3600), mf.dropFirst().prefix(3600)).allSatisfy { $0 <= $1 }, "sube parejo, sin saltos")
revisa(N.fundido(Data(), hz: 24000).isEmpty && N.fundido(Data([1, 2, 3]), hz: 24000).count == 3, "vacío o un trozo raro no se rompe")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) pruebas fallaron.")
exit(fallos == 0 ? 0 : 1)
