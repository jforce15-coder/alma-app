// Pruebas de las órbitas del Grupo privado (Clubs/ClubsOrbitasReglas.swift; cascarón de T1, Hub Decisión 067): tres
// órbitas, 5 en la 1ª y 6 en la 2ª, el tiempo de una persona nueva (supuesto S3). T2 suma aquí el orden y los lugares.
// Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias O = ClubsOrbitasReglas

revisa(O.orbitas == 3 && O.capacidad == [5, 6], "tres órbitas: 5 en la 1ª, 6 en la 2ª y el resto en la 3ª")
revisa((0..<5).allSatisfy { O.orbita(lugar: $0) == 1 }, "los lugares 0 a 4 van a la 1ª")
revisa((5..<11).allSatisfy { O.orbita(lugar: $0) == 2 }, "los lugares 5 a 10 van a la 2ª")
revisa((11..<30).allSatisfy { O.orbita(lugar: $0) == 3 }, "del 11 en adelante, la 3ª")
revisa(O.nuevoHoras == 48 && O.nuevoTrasPersonas == 5 && O.diasActividad == 14, "nuevo: 48 h o 5 personas; actividad: 14 días (S3)")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
