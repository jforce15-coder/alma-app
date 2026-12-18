// Pruebas del Contexto del momento (Alma/ContextoReglas.swift; Alma guía, Hub Decisión 121; Juan, 14-dic-2026 eligió la C).
//   swiftc Alma/ContextoReglas.swift Pruebas/Contexto/main.swift -o /tmp/contexto && /tmp/contexto
// Las corre el robot en cada PR (testflight.yml, «Probar el contexto del momento»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = ContextoReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)
func en(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// MARK: - La actividad
revisa(R.actividad(estacionario: true, caminando: true, corriendo: false, bici: true, carro: true, confianza: 2) == .carro, "carro gana a todo")
revisa(R.actividad(estacionario: true, caminando: true, corriendo: true, bici: true, carro: false, confianza: 1) == .bici, "bici gana a correr y caminar")
revisa(R.actividad(estacionario: true, caminando: true, corriendo: true, bici: false, carro: false, confianza: 2) == .corriendo, "correr gana a caminar")
revisa(R.actividad(estacionario: true, caminando: false, corriendo: false, bici: false, carro: false, confianza: 2) == .quieto, "solo quieto: quieto")
revisa(R.actividad(estacionario: false, caminando: false, corriendo: false, bici: true, carro: true, confianza: 0) == .desconocido, "confianza baja: no se sabe")

// MARK: - El contexto
revisa(R.contexto(actual: .carro, desde: t0, anterior: nil, ultimaCamara: nil, ahora: en(60)) == .ruta, "en carro: ruta")
revisa(R.contexto(actual: .bici, desde: t0, anterior: nil, ultimaCamara: nil, ahora: en(60)) == .bici, "en bici: bici")
revisa(R.contexto(actual: .corriendo, desde: t0, anterior: nil, ultimaCamara: nil, ahora: en(60)) == .caminando, "corriendo cuenta como caminando")
revisa(R.contexto(actual: .quieto, desde: t0, anterior: .bici, ultimaCamara: nil, ahora: en(120)) == .parado, "quieto 2 min tras bici: parado")
revisa(R.contexto(actual: .quieto, desde: t0, anterior: .carro, ultimaCamara: nil, ahora: en(240)) == .sin, "quieto 4 min tras carro: ya no está parado")
revisa(R.contexto(actual: .quieto, desde: t0, anterior: .caminando, ultimaCamara: nil, ahora: en(120)) == .sin, "quieto 2 min tras caminar: no es parado")
revisa(R.contexto(actual: .quieto, desde: t0, anterior: nil, ultimaCamara: nil, ahora: en(660)) == .casa, "quieto 11 min: en casa")
revisa(R.contexto(actual: .carro, desde: t0, anterior: nil, ultimaCamara: en(300), ahora: en(600)) == .creando, "cámara hace 5 min: creando (gana a todo)")
revisa(R.contexto(actual: .quieto, desde: t0, anterior: nil, ultimaCamara: en(-1200), ahora: en(60)) == .sin, "cámara hace 20 min: ya no")
revisa(R.contexto(actual: .desconocido, desde: t0, anterior: nil, ultimaCamara: nil, ahora: en(60)) == .sin, "sin saber: sin")

// MARK: - Para la página
let p = R.paraPagina(.bici, disponible: true)
revisa(p["contexto"] as? String == "bici" && p["disponible"] as? Bool == true && p.count == 2, "a la página: solo contexto y disponible")
revisa(R.funcionPagina == "AlmaGuia.contexto", "la función de la página es AlmaGuia.contexto")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
