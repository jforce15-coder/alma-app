// Pruebas de la Reunión del grupo (Clubs/ClubsReunionReglas.swift; cascarón de T1, Hub Decisión 067): sale si hay una
// reunión y se va 2 h después de su hora; la zona de fábrica es la del calendario de Alma. T6 suma aquí la tarjeta y el
// evento. Las corre el robot en cada PR (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias R = ClubsReunionReglas

let ahora = Date(timeIntervalSince1970: 1_797_000_000)
func reunion(en horas: Double) -> ClubsReunion {
    ClubsReunion(titulo: "Entrenar", lugar: "Gimnasio del parque", cuando: ahora.addingTimeInterval(horas * 3600), zona: R.zonaDeFabrica)
}
revisa(R.zonaDeFabrica == "Europe/Madrid" && TimeZone(identifier: R.zonaDeFabrica) != nil, "la zona de fábrica es la del calendario de Alma")
revisa(!R.sale(nil, ahora: ahora), "sin reunión, no hay tarjeta")
revisa(R.sale(reunion(en: 30), ahora: ahora), "con una reunión que viene, sale")
revisa(R.sale(reunion(en: -1.5), ahora: ahora), "sigue hasta 2 h después de su hora")
revisa(!R.sale(reunion(en: -2), ahora: ahora) && !R.sale(reunion(en: -5), ahora: ahora), "a las 2 h se va")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
