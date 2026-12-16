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

// 4b · el vuelo Weebo y su punto (Juan, 16-dic-2026: «el glow de cada uno fuera un poco más intenso. Los círculos de cada uno
// fueran un poco más pequeños… cuando se mueven por la pantalla, todos los 4 fantásticos se deben mover con el movimiento weebo»)
let N = L.Num.self
revisa(N.tamano == 0.8 && N.halo == 1.6 && N.resorteZ == 0.66 && N.resorteW == 7.5 && N.pasa == 16 && N.mece == 9 && N.meceVueltas == 1.5 && N.desfase == 0.9 && N.salto == 10 && N.vuelta == 7 && N.corto == 160 && N.estira == 0.0005 && N.aplasta == 0.00015 && N.estiraMin == 0.78 && N.estiraMax == 1.4,
       "los mismos números del Hub (AlmaIslaReglas.LOS4: tamano 0,8 · halo 1,6 · resorte 0,66/7,5 · se pasa hasta 16 · mece 9 · salto 10 · vuelta 7)")
let W0 = L.P(94, 29.67), W1 = L.P(300, 700)
func wb(_ i: Int, _ f: Double, suave: Bool = false) -> L.Vuelo { L.weebo(i, de: W0, a: W1, t: f * N.sale + Double(i) * N.escalon, dur: N.sale, suave: suave) }
// Las mismas muestras del Hub (.github/los4-isla.js, MUESTRAS): si una cambia, cambian las dos.
let muestras: [(Int, Double, Double, Double, Double)] = [(0, 0.45, 310.736, 709.075, 0.78), (2, 0.45, 296.509, 703.618, 0.78), (1, 0.7, 295.915, 714.101, 0.9803), (3, 0.2, 245.108, 248.140, 1.4), (1, 0.3, 261.928, 500.997, 1.1383)]
for (i, f, x, y, e) in muestras {
    let c = wb(i, f)
    revisa(cerca(c.pos.x, x) && cerca(c.pos.y, y) && cerca(c.estira, e, 0.001), "vuelo Weebo: la misma muestra que el Hub (\(i), \(f)) → (\(c.pos.x), \(c.pos.y), \(c.estira))")
}
var maxQ = 0.0, minE = 9.0, maxE = 0.0, pasa = 0.0
for i in 0 ..< 4 { for k in 0 ... 200 { let c = wb(i, Double(k) / 200); maxQ = max(maxQ, c.llega); minE = min(minE, c.estira); maxE = max(maxE, c.estira); if i == 1 { pasa = max(pasa, c.pos.y - W1.y) } } }
revisa(maxQ > 1.02 && maxQ < 1.1 && pasa > 4 && pasa <= N.pasa + N.mece, "vuelo Weebo: se pasa un poquito al llegar (\(pasa) pt) y vuelve con resorte")
revisa(maxE > 1.2 && minE < 0.9 && minE >= N.estiraMin && maxE <= N.estiraMax, "vuelo Weebo: flexible, se estira al ir y se aplasta al frenar (\(minE)…\(maxE))")
revisa(cerca(wb(2, 1).pos, W1) && wb(2, 1).estira == 1 && cerca(wb(0, 0).pos, W0) && wb(0, 0).estira == 1, "vuelo Weebo: sale de donde está y llega justo, redondo")
let sv = wb(2, 0.45, suave: true), lado = (sv.pos.x - W0.x) * (W1.y - W0.y) - (sv.pos.y - W0.y) * (W1.x - W0.x)
revisa(abs(lado) < 1e-6 && sv.estira == 1, "con Reducir movimiento: directo y suave, sin vueltitas ni estirarse")
revisa(abs(L.weebo(2, de: L.P(0, 0), a: L.P(20, 0), t: 0.4 * N.sale + 2 * N.escalon, dur: N.sale).pos.y) < 6, "un brinco corto no hace piruetas grandes")
let sw = L.salir(1, tel, a: trabajo, t: 0.3 * N.sale + N.escalon)
revisa(sw.estira != 1 && sw.rumbo != 0, "salir lleva su deformación en la pose (LosCuatroIsla.punto la pinta)")

// 5 · tiempos
revisa(cerca(L.total(L.Num.sale), L.Num.sale + 3 * L.Num.escalon), "todo el viaje dura el del último")
revisa(L.avance(0, t: .nan, dur: 1) == 1 && L.avance(0, t: 5, dur: 0) == 1, "sin tiempo válido: ya en su lugar (reducir movimiento)")

print(fallos == 0 ? "OK: Los 4 viven en la isla" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
