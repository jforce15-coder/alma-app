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

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Prueba guiada: OK.")
