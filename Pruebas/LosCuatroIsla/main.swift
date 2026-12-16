// Pruebas de Los 4 viven en la isla (Alma/LosCuatroIslaReglas.swift; Hub Decisión 061): salen de la isla, descansan en la
// isla (visibles) y vuelven a ella, con los mismos números que la isla del Hub.
//   swiftc Alma/AlmaEnIslaReglas.swift Alma/LosCuatroIslaReglas.swift Pruebas/LosCuatroIsla/main.swift -o /tmp/los4isla && /tmp/los4isla
// Las corre el robot en cada PR (testflight.yml, «Probar Los 4 en la isla»).
import CoreGraphics
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias L = LosCuatroIslaReglas
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.01) -> Bool { abs(a - b) < e }
func cerca(_ a: L.P, _ b: L.P, _ e: Double = 0.01) -> Bool { cerca(a.x, b.x, e) && cerca(a.y, b.y, e) }

// 1 · dónde viven
let tel = L.lugar(ancho: 393, alto: 852, arriba: 59), pad = L.lugar(ancho: 1024, alto: 1366, arriba: 24), muesca = L.lugar(ancho: 390, alto: 844, arriba: 47)
if case .isla(let ap) = tel { revisa(!ap.ipad, "iPhone con isla: viven en la isla de la cámara") } else { revisa(false, "iPhone con isla: viven en la isla de la cámara") }
if case .isla(let ap) = pad { revisa(ap.ipad, "iPad: viven junto a la isla propia de Alma") } else { revisa(false, "iPad: viven junto a la isla propia de Alma") }
revisa(muesca == .arriba(ancho: 390), "iPhone con muesca: sin isla, arriba al centro")

// 2 · su casa: los mismos asientos de la isla del Hub (AlmaIslaReglas.asientos)
let c0 = L.casa(0, tel), c3 = L.casa(3, tel)
revisa(cerca(c0, L.P(133.5 - 39.5, 11 + 37.33 / 2)) && cerca(c3.x, 133.5 - 39.5 + 3 * 10.5), "iPhone: en la oreja, entre la hora y la isla (39,5 pt antes, cada 10,5)")
revisa(c3.x < 133.5, "iPhone: nunca encima de la isla de la cámara")
let p0 = L.casa(0, pad), p1 = L.casa(1, pad), p2 = L.casa(2, pad), p3 = L.casa(3, pad)
revisa(p0.x < p1.x && p1.x < 512 && p2.x > 512 && p2.x < p3.x, "iPad: dos a cada lado de su isla, en orden")
revisa(cerca(p1.x, 512 - (32 + 15)) && cerca(p2.x, 512 + 32 + 15) && cerca(p0.x, 512 - (32 + 15 + 19)), "iPad: los mismos números que el Hub (15 pt de aire, 19 entre uno y otro)")
let a0 = L.casa(0, muesca), a3 = L.casa(3, muesca)
revisa(a0.y < 0 && cerca(a0.y, -12) && cerca((a0.x + a3.x) / 2, 195), "sin isla: esperan arriba al centro, por encima del borde")
revisa(cerca(L.casa(9, tel).x, c3.x) && cerca(L.casa(-2, tel).x, c0.x), "un número fuera de 0…3 cuenta como el más cercano")

// 3 · salir: de la isla al trabajo, uno tras otro, con curva, creciendo
let trabajo = L.P(120, 500)
let s0 = L.salir(0, tel, a: trabajo, t: 0), sFin = L.salir(0, tel, a: trabajo, t: L.Num.sale)
revisa(cerca(s0.pos, c0) && cerca(s0.escala, L.Num.reposo), "salir: empieza en su casa, de su tamaño de reposo")
revisa(cerca(sFin.pos, trabajo) && cerca(sFin.escala, 1) && sFin.u == 1, "salir: termina en su punto de trabajo, de su tamaño")
revisa(L.salir(3, tel, a: trabajo, t: 3 * L.Num.escalon).u == 0 && L.salir(3, tel, a: trabajo, t: 3 * L.Num.escalon + 0.2).u > 0, "salir: uno tras otro (el 4.º espera 3 escalones)")
let medio = L.salir(0, tel, a: trabajo, t: L.Num.sale / 2), recta = L.P((c0.x + trabajo.x) / 2, (c0.y + trabajo.y) / 2)
revisa(!cerca(medio.pos, recta, 1), "salir: va en curva, nunca en línea recta")
var antes = -1.0, sube = true
for k in 0...40 { let u = L.salir(1, pad, a: trabajo, t: Double(k) * 0.05).u; if u < antes { sube = false }; antes = u }
revisa(sube, "salir: nunca da un paso atrás (sin saltos)")

// 4 · volver: de donde está a su casa, encogiéndose
let v0 = L.volver(2, tel, desde: trabajo, t: 0), vFin = L.volver(2, tel, desde: trabajo, t: L.Num.vuelve + 2 * L.Num.escalon)
revisa(cerca(v0.pos, trabajo) && cerca(v0.escala, 1), "volver: empieza donde trabajaba")
revisa(cerca(vFin.pos, L.casa(2, tel)) && cerca(vFin.escala, L.Num.reposo), "volver: llega a su casa en la isla, chiquito pero visible (disponible)")
revisa(L.Num.reposo > 0.3, "en casa se ven: el reposo no es esconderse")

// 5 · tiempos
revisa(cerca(L.total(L.Num.sale), L.Num.sale + 3 * L.Num.escalon), "todo el viaje dura el del último")
revisa(L.avance(0, t: .nan, dur: 1) == 1 && L.avance(0, t: 5, dur: 0) == 1, "sin tiempo válido: ya en su lugar (reducir movimiento)")

print(fallos == 0 ? "OK: Los 4 viven en la isla" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
