// Pruebas del centro del Grupo privado (Clubs/ClubsCentroReglas.swift; cascarón de T1, Hub Decisión 067): lo que dice en
// silencio. T2 suma aquí la reacción de la roca y T4 lo que muestra mientras suena una nota. Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias Ce = ClubsCentroReglas

revisa(Ce.etiqueta(nuevas: 0) == "Al día" && Ce.etiqueta(nuevas: -3) == "Al día", "sin nuevas: «Al día»")
revisa(Ce.etiqueta(nuevas: 1) == "1 nueva", "una: «1 nueva»")
revisa(Ce.etiqueta(nuevas: 5) == "5 nuevas", "varias: «5 nuevas»")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
