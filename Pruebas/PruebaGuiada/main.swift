// Pruebas de la prueba guiada (Alma/PruebaGuiadaReglas.swift; Hub #1063, Juan 26-nov-2026).
//   swiftc Alma/PruebaGuiadaReglas.swift Pruebas/PruebaGuiada/main.swift -o /tmp/prueba-guiada && /tmp/prueba-guiada
// Las corre el robot en cada PR (testflight.yml, «Probar la prueba guiada»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let R = PruebaGuiadaReglas.self

// Lo que lee la voz
revisa(R.paraDecir("Paso 1 de 3. Di «Alice, ¿qué hora es?» Debería pasar: contesta.") == "Paso 1 de 3. Di Alice, ¿qué hora es? Debería pasar: contesta.", "las comillas «» no se leen")
revisa(R.paraDecir("Abre **Pendientes** en https://hub.spacioam.com/alma/ [warm]") == "Abre Pendientes en", "sin markdown, enlaces ni etiquetas")
revisa(R.paraDecir(String(repeating: "a", count: 900)).count == 600, "600 caracteres como mucho")
revisa(R.paraDecir("   ") == "", "vacío queda vacío")

// Cuánto se espera a la voz local
revisa(R.espera("Hola") == 5, "una frase corta espera 5 s")
revisa(R.espera(String(repeating: "a", count: 250)) == 14, "una larga, más (4 + 250/25)")
revisa(R.espera(String(repeating: "a", count: 2000)) == 20, "nunca más de 20 s")

// Cuánto se escucha
revisa(R.tope(8) == 8 && R.tope(1) == 3 && R.tope(60) == 20 && R.tope(.nan) == 8, "el tope se queda entre 3 y 20 s")

// Cuándo terminó de hablar
revisa(R.cierre(oido: "", desdeInicio: 2, desdeCambio: 2, tope: 8) == .sigue, "sin oír nada todavía: sigue")
revisa(R.cierre(oido: "", desdeInicio: 9, desdeCambio: 9, tope: 8) == .nada, "sin oír nada hasta el tope: nada")
revisa(R.cierre(oido: "funcionó", desdeInicio: 3, desdeCambio: 0.5, tope: 8) == .sigue, "hablando: sigue")
revisa(R.cierre(oido: "algo raro, tardó", desdeInicio: 4, desdeCambio: 1.7, tope: 8) == .listo, "1,6 s callado tras hablar: listo")
revisa(R.cierre(oido: "bla bla", desdeInicio: 15, desdeCambio: 0.2, tope: 8) == .listo, "si no para de oír ruido, al tope + 6 s se cierra")

// Con qué voz (las conversaciones de ejemplo del banco de prueba, Hub #1213)
revisa(R.voz("claudio") == "claudio" && R.voz(" Maricarmen ") == "maricarmen" && R.voz("ALMA") == "alma", "las tres voces locales")
revisa(R.voz(nil) == "alma" && R.voz("") == "alma" && R.voz("elevenlabs") == "alma" && R.voz(7) == "alma", "nada o algo desconocido: Alma")

// Narrar con la voz que suena (Hub Decisión 019): «empieza» y «va» solo a la página que los pidió
let pide = R.eventosPedidos(["empieza", "va", "otro", 3])
revisa(pide == ["empieza", "va"] && R.eventosPedidos(nil).isEmpty && R.eventosPedidos("empieza").isEmpty, "solo los eventos que existen, y solo si vienen en lista")
revisa(R.empieza(id: "d1", duracion: 2.4, pedidos: []) == nil && R.va(id: "d1", indice: 3, pedidos: []) == nil, "a una página vieja no se le manda nada antes del fin (lo tomaría como el fin)")
let e1 = R.empieza(id: "d1", duracion: 2.4567, pedidos: pide)
revisa(e1?["tipo"] as? String == "empieza" && e1?["id"] as? String == "d1" && e1?["duracion"] as? Double == 2.457, "«empieza» con su id y lo que dura el audio")
let e2 = R.empieza(id: "d2", duracion: nil, pedidos: pide), e3 = R.empieza(id: "d3", duracion: .nan, pedidos: pide)
revisa(e2 != nil && e2?["duracion"] == nil && e3?["duracion"] == nil, "la voz del iPhone: «empieza» sin duración")
revisa(R.empieza(id: "", duracion: 1, pedidos: pide) == nil, "sin id, nada")
let v1 = R.va(id: "d2", indice: 11, pedidos: pide)
revisa(v1?["tipo"] as? String == "va" && v1?["i"] as? Int == 11 && R.va(id: "d2", indice: -1, pedidos: pide) == nil, "«va» con la palabra que suena")

// La esfera de encargo del Hub (js/sa-esfera.js): los pedazos mientras habla y el dedo que se levanta
let o1 = R.oyendo(id: "mic1", texto: " Necesito una cafetera ", antes: "", pedido: true)
revisa(o1?["tipo"] as? String == "oyendo" && o1?["id"] as? String == "mic1" && o1?["texto"] as? String == "Necesito una cafetera", "«oyendo» con lo que va diciendo")
revisa(R.oyendo(id: "mic1", texto: "Necesito", antes: "", pedido: false) == nil, "sin parciales pedidos, solo el «oido» del final (una página vieja)")
revisa(R.oyendo(id: "mic1", texto: "  ", antes: "", pedido: true) == nil && R.oyendo(id: "", texto: "hola", antes: "", pedido: true) == nil, "sin texto o sin id, nada")
revisa(R.oyendo(id: "mic1", texto: "hola", antes: "hola ", pedido: true) == nil, "lo mismo de antes no se repite")
revisa((R.oyendo(id: "mic1", texto: String(repeating: "a", count: 900), antes: "", pedido: true)?["texto"] as? String)?.count == 500, "500 letras como mucho")
revisa(R.soltar(id: "mic1", abierto: "mic1"), "soltar el escuchar abierto lo cierra ya")
revisa(!R.soltar(id: "mic0", abierto: "mic1") && !R.soltar(id: "mic1", abierto: nil) && !R.soltar(id: "", abierto: ""), "un soltar viejo, sin escuchar abierto o sin id no corta nada")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Prueba guiada: OK.")
