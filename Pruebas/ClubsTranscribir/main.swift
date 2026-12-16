// Pruebas de lo que dices en una nota, escrito en tu teléfono (Clubs/ClubsTranscribirReglas.swift, T3): solo en el teléfono
// (sin permiso o sin poder hacerlo sin internet, la nota va sin texto), en español de México, cómo queda el texto y cuál vale
// al soltar. Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias T = ClubsTranscribirReglas

revisa(T.idioma == "es-MX", "en español de México, como el resto de la app")
revisa(T.transcribe(permiso: true, enElTelefono: true), "con permiso y en el teléfono, transcribe")
revisa(!T.transcribe(permiso: true, enElTelefono: false), "si el teléfono no sabe hacerlo sin internet, no: la voz nunca sale")
revisa(!T.transcribe(permiso: false, enElTelefono: true), "sin permiso, no")
revisa(T.esperaFinal > 0 && T.esperaFinal <= 2, "al soltar espera el texto final un momento (máximo 2 s)")
revisa(T.limpiar("  yo también   voy el martes \n") == "Yo también voy el martes", "sin espacios de más y con mayúscula")
revisa(T.limpiar("   ") == "" && T.limpiar("") == "", "vacío queda vacío")
revisa(T.limpiar(String(repeating: "a ", count: 800)).count == T.largo, "nunca más largo que el tope del texto")
let treinta = Array(repeating: "Llevo las vendas y el agua para todos", count: 11).joined(separator: " ")
revisa(T.limpiar(treinta).count < T.largo, "30 s de voz (unas 80 palabras) caben enteros")
revisa(T.limpiar("ñandú") == "Ñandú", "la mayúscula también con acentos y eñe")
revisa(T.elegir(definitivo: "Voy el martes.", parcial: "voy el") == "Voy el martes.", "vale el texto final")
revisa(T.elegir(definitivo: nil, parcial: "voy el") == "Voy el", "si no llegó el final, lo último que entendió")
revisa(T.elegir(definitivo: "  ", parcial: "voy") == "Voy", "un final vacío no borra lo que entendió")
revisa(T.elegir(definitivo: nil, parcial: "") == "", "sin nada, sin texto")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
