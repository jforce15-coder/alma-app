// Pruebas de la franja de arriba del inicio (Alma/FranjaReglas.swift): nunca tapa los botones de arriba de la página.
//   swiftc Alma/FranjaReglas.swift Pruebas/FranjaArriba/main.swift -o /tmp/franja && /tmp/franja
// Las corre el robot en cada PR (testflight.yml, «Probar la franja de arriba»).
import CoreGraphics
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = FranjaReglas

// iPad sin barra, iPhone con botón (20), iPad (24), notch (44–50), isla dinámica (54–62)
for arriba in [0, 20, 24, 44, 47, 48, 50, 54, 59, 62] as [CGFloat] {
    revisa(F.alto(arriba: arriba) <= F.botonesDesde(arriba: arriba) - 4, "arriba \(Int(arriba)): la franja termina antes de los botones, con aire")
}
for arriba in [20, 24, 44, 47, 54, 59, 62] as [CGFloat] {
    revisa(F.alto(arriba: arriba) >= 16, "arriba \(Int(arriba)): la franja tiene alto para empezar a deslizar")
}
revisa(F.alto(arriba: 59) == 59 && F.botonesDesde(arriba: 59) == 63, "isla dinámica: la franja es la zona de la hora; los botones empiezan en 63")
revisa(F.alto(arriba: 20) == 20 && F.botonesDesde(arriba: 20) == 24, "iPhone con botón: 20 de franja, botones desde 24")
revisa(F.alto(arriba: 0) >= 0, "sin barra de estado: nunca negativa")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
