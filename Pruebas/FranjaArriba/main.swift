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

// Los 4 en la isla (Hub Decisión 058): el toque corto pasa a la página, el deslizar hacia abajo trae la barra
revisa(F.gesto(dx: 0, dy: 0) == .toque, "un toque sin moverse pasa a la página")
revisa(F.gesto(dx: 4, dy: -3) == .toque && F.gesto(dx: 6, dy: 7) == .toque, "un toque con el dedo un poco movido sigue siendo toque")
revisa(F.gesto(dx: 0, dy: 31) == .barra && F.gesto(dx: 20, dy: 60) == .barra, "deslizar hacia abajo trae la barra (como antes: más de 30 pt)")
revisa(F.gesto(dx: 80, dy: 40) == .nada, "deslizar de lado no trae la barra ni toca la página")
revisa(F.gesto(dx: 0, dy: -40) == .nada && F.gesto(dx: 0, dy: 20) == .nada, "hacia arriba o un deslizar corto: nada")
revisa(F.gesto(dx: 0, dy: F.toqueMax + 1) == .nada, "pasado el tope del toque ya no es toque")
revisa(F.pasaToque(.toque, hastaArriba: true) && !F.pasaToque(.toque, hastaArriba: false) && !F.pasaToque(.barra, hastaArriba: true), "el toque llega a la página solo si la página llega hasta arriba (inicio, prueba)")
let js = F.jsToque(x: 196.4, y: 29.7)
revisa(js.contains("elementFromPoint(x,y)") && js.hasSuffix("(196,30)"), "el toque se hace en el punto de la franja (redondeado)")
revisa(F.jsToque(x: .nan, y: .infinity).hasSuffix("(0,0)"), "un punto raro no rompe el JavaScript")
revisa(F.ocultaHora(pedida: true, enInicio: true, esIpad: false), "iPhone: con un aviso, la hora de iOS se esconde")
revisa(!F.ocultaHora(pedida: true, enInicio: true, esIpad: true), "iPad: la hora de iOS nunca se esconde")
revisa(!F.ocultaHora(pedida: true, enInicio: false, esIpad: false) && !F.ocultaHora(pedida: false, enInicio: true, esIpad: false), "fuera del inicio o sin pedirla, la hora se ve")

// Hub Decisión 142: una pantalla de la app encima del inicio apaga la isla de la página; en otra página, nada
revisa(F.tapada(presentada: true, enInicio: true) && !F.tapada(presentada: false, enInicio: true) && !F.tapada(presentada: true, enInicio: false), "tapada solo con una pantalla encima del inicio")
revisa(F.jsTapada(true) == "window.AlmaIsla&&AlmaIsla.tapada&&AlmaIsla.tapada(true)" && F.jsTapada(false).hasSuffix("tapada(false)"), "el JavaScript llama a AlmaIsla.tapada (Hub js/alma-isla.js)")
revisa(!F.encima(propias: [false, false], otras: []) && F.encima(propias: [false, true], otras: []) && F.encima(propias: [], otras: ["progreso"]), "una pantalla propia o una anotada (Progreso) tapa el inicio; ninguna, no")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
