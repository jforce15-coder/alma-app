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
func dicho(_ s: String, _ ps: [ClubsPalabra] = []) -> T.Dicho { T.Dicho(texto: s, palabras: ps) }
func palabra(_ t: String, _ i: Double, _ d: Double) -> ClubsPalabra { ClubsPalabra(texto: t, inicio: i, duracion: d) }
revisa(T.elegir(definitivo: dicho("Voy el martes."), parcial: dicho("voy el")).texto == "Voy el martes.", "vale el texto final")
revisa(T.elegir(definitivo: nil, parcial: dicho("voy el")).texto == "Voy el", "si no llegó el final, lo último que entendió")
revisa(T.elegir(definitivo: dicho("  "), parcial: dicho("voy")).texto == "Voy", "un final vacío no borra lo que entendió")
revisa(T.elegir(definitivo: nil, parcial: dicho("")) == dicho(""), "sin nada, sin texto")

// El tiempo de cada palabra: el que da iOS, del mismo resultado que el texto; nunca inventado.
let buenas = [palabra("Voy", 0.3, 0.2), palabra("el", 0.5, 0.1), palabra("martes.", 0.6, 0.5)]
let enCero = [palabra("voy", 0, 0), palabra("el", 0, 0)]
revisa(T.elegir(definitivo: dicho("Voy el martes.", buenas), parcial: dicho("voy el", enCero)).palabras == buenas, "el texto final va con sus tiempos")
revisa(T.elegir(definitivo: nil, parcial: dicho("voy el", enCero)).palabras.isEmpty, "a medias iOS da ceros: la nota va sin tiempos")
revisa(T.elegir(definitivo: dicho("", buenas), parcial: dicho("voy el", enCero)) == dicho("Voy el"), "los tiempos nunca son de otro texto")
revisa(T.conTiempo([palabra("a", 1, 0.2), palabra("b", 0, 0)]).isEmpty, "si uno va para atrás, ninguno")
revisa(T.conTiempo([palabra("a", .nan, 0.2)]).isEmpty && T.conTiempo([palabra("a", -1, 2)]).isEmpty, "un tiempo raro no entra")
revisa(T.conTiempo([palabra("a", 0, 0.2), palabra(" ", 0.2, 0.1)]) == [palabra("a", 0, 0.2)], "una palabra en blanco no cuenta; empezar en cero sí vale")
revisa(T.conTiempo([]).isEmpty, "sin palabras, nada")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
