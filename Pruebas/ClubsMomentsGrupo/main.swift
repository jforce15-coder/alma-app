// Pruebas de los Moments en el grupo (Clubs/ClubsMomentsGrupoReglas.swift; cascarón de T1, Hub Decisión 067): vigentes 24 h,
// anillo si hay uno sin ver, sin circulito si no compartió (supuesto S4). T5 suma aquí lo demás. Las corre el robot en cada
// PR (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias M = ClubsMomentsGrupoReglas

let ahora = Date(timeIntervalSince1970: 1_797_000_000)
func moment(_ id: String, de: String, horas: Double, visto: Bool) -> ClubsMoment {
    ClubsMoment(id: id, de: de, titulo: id, creado: ahora.addingTimeInterval(-horas * 3600), dibujo: nil, archivo: nil, visto: visto)
}
let ms = [moment("a", de: "ana", horas: 2, visto: true), moment("b", de: "ana", horas: 30, visto: false),
          moment("c", de: "ana", horas: 5, visto: true), moment("d", de: "beto", horas: 1, visto: false),
          moment("e", de: "ana", horas: -1, visto: false)]
revisa(M.vigencia == 24 * 3600, "un Moment vale 24 horas en el grupo (S4)")
revisa(M.vigentes(ms, de: "ana", ahora: ahora).map { $0.id } == ["c", "a"], "vigentes: solo las últimas 24 h, del más viejo al más nuevo")
revisa(!M.anillo(ms, de: "ana", ahora: ahora), "sin anillo si ya viste sus vigentes (el viejo sin ver no cuenta)")
revisa(M.anillo(ms, de: "beto", ahora: ahora), "con anillo si hay uno sin ver")
revisa(M.vigentes(ms, de: "carla", ahora: ahora).isEmpty && !M.anillo(ms, de: "carla", ahora: ahora), "sin Moments, sin circulito")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
