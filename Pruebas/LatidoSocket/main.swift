// Pruebas del latido del socket (Alma/LatidoSocketReglas.swift; guardia 10-dic-2026, cortes 1002 y 1006).
//   swiftc Alma/LatidoSocketReglas.swift Pruebas/LatidoSocket/main.swift -o /tmp/latido && /tmp/latido
// Las corre el robot en cada PR (testflight.yml, «Probar el latido del socket»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias L = LatidoSocketReglas
let t0 = Date(timeIntervalSince1970: 1_800_000_000)

revisa(!L.latir(ahora: t0.addingTimeInterval(30), ultimoEnvio: t0, hablando: false, fichaMandada: true), "sin llamada hablando no late")
revisa(!L.latir(ahora: t0.addingTimeInterval(30), ultimoEnvio: t0, hablando: true, fichaMandada: false), "sin la ficha mandada no late (nada de audio antes de la ficha)")
revisa(!L.latir(ahora: t0.addingTimeInterval(1.5), ultimoEnvio: t0, hablando: true, fichaMandada: true), "a 1.5 s del último audio no late")
revisa(L.latir(ahora: t0.addingTimeInterval(2), ultimoEnvio: t0, hablando: true, fichaMandada: true), "a 2 s sin audio late")
revisa(L.latir(ahora: t0.addingTimeInterval(30), ultimoEnvio: t0, hablando: true, fichaMandada: true), "a 30 s sin audio late")
revisa(L.latir(ahora: t0, ultimoEnvio: .distantPast, hablando: true, fichaMandada: true), "si nunca mandó audio, late")

let s = L.silencio()
revisa(s.count == 6400 && s.allSatisfy { $0 == 0 }, "200 ms de silencio: 6400 bytes en cero")
revisa(L.silencio(ms: 5).count == 640, "un trozo muy corto usa el mínimo de 20 ms (640 bytes)")

revisa(L.nota(ultimoEnvio: .distantPast, ahora: t0).contains("no había mandado audio"), "nota: nunca mandó audio")
revisa(L.nota(ultimoEnvio: t0, ahora: t0.addingTimeInterval(1)) == "", "nota: con audio reciente no dice nada")
revisa(L.nota(ultimoEnvio: t0, ahora: t0.addingTimeInterval(12)).contains("llevaba 12 s sin mandar audio"), "nota: cuántos segundos llevaba sin audio")

print(fallos == 0 ? "OK latido del socket" : "Fallan \(fallos)")
exit(Int32(fallos))
