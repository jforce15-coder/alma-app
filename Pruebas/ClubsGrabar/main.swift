// Pruebas de grabar una nota del grupo (Clubs/ClubsGrabarReglas.swift; cascarón de T1, Hub Decisión 067): el tope de 10 s
// (Juan, 16-dic-2026), el toque de 0,3 s, la nota corta de 0,6 s, deslizar 56 pt para cancelar y el tiempo junto al botón.
// T3 suma aquí las fases del botón. Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias G = ClubsGrabarReglas

revisa(G.tope == 10, "el tope es 10 s (Juan, 16-dic-2026)")
revisa(G.mantener == 0.3 && G.corta == 0.6 && G.cancelarArriba == 56, "toque 0,3 s, corta 0,6 s, cancelar a 56 pt (banco v2)")
revisa(G.mantener < G.corta && G.corta < G.tope, "toque < corta < tope")
revisa(G.etiqueta(0) == "0:00 / 10 s" && G.etiqueta(3.7) == "0:03 / 10 s", "el tiempo junto al botón")
revisa(G.etiqueta(14) == "0:10 / 10 s" && G.etiqueta(-2) == "0:00 / 10 s" && G.etiqueta(.nan) == "0:00 / 10 s", "nunca más que el tope ni menos que cero")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
