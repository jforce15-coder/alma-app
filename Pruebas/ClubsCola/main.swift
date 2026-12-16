// Pruebas de la cola del Grupo privado (Clubs/ClubsColaReglas.swift; cascarón de T1, Hub Decisión 067): lo nuevo en orden y
// las Últimas 10 (Juan, 16-dic-2026). T4 suma aquí dónde seguir, lo oído y la llamada. Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias Q = ClubsColaReglas

let base = Date(timeIntervalSince1970: 1_797_000_000)
func nota(_ i: Int, vista: Bool) -> ClubsNota {
    ClubsNota(id: "n\(i)", de: "p\(i % 3)", tipo: .voz, creada: base.addingTimeInterval(Double(i) * 60), duracion: 3, envolvente: [],
              texto: "nota \(i)", archivo: nil, dibujo: nil, vista: vista)
}
let todas = (1...14).map { nota($0, vista: $0 <= 9) }.shuffled()
revisa(Q.nuevas(todas).map { $0.id } == ["n10", "n11", "n12", "n13", "n14"], "lo nuevo, de lo más viejo a lo más nuevo")
revisa(Q.ultimas == 10, "Últimas 10 son diez")
revisa(Q.ultimasDiez(todas).map { $0.id } == (5...14).map { "n\($0)" }, "las últimas diez, de la décima más reciente a la última")
let pocas = (1...4).map { nota($0, vista: true) }
revisa(Q.ultimasDiez(pocas).count == 4 && Q.nuevas(pocas).isEmpty, "con menos de diez, las que haya; nada nuevo si todo se oyó")
revisa(Q.ultimasDiez([]).isEmpty, "sin notas, nada suena")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
