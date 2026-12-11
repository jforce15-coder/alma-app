// Pruebas de la Cabeza de Alma (Alma/CabezaAlmaReglas.swift).
//   swiftc Alma/RocaTokens.swift Alma/RocaPulso.swift Alma/SeguimientoReglas.swift Alma/CabezaAlmaReglas.swift Pruebas/CabezaAlma/main.swift -o /tmp/cabeza-alma && /tmp/cabeza-alma
// Las corre el robot en cada PR (testflight.yml, «Probar la cabeza de Alma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
var semilla = 0.37
func azarFijo() -> Double { semilla = (semilla * 9301 + 0.49297).truncatingRemainder(dividingBy: 1); return semilla }

/// La voz de Alma de mentira: sube y baja con golpes.
func voz(_ t: Double) -> Double { max(0, min(1, 0.45 + 0.4 * sin(t * 9) + (Int(t * 10) % 7 == 0 ? 0.3 : 0))) }

// 1 · Callada: la cabeza no se mueve
let c0 = CabezaAlma.Cabeza()
var quieta = true
for i in 1...30 { let p = c0.paso(Double(i) * 0.1, nivel: 0, habla: false); quieta = quieta && p == .nada }
revisa(quieta, "1 · callada: la cabeza en 0")

// 2 · Tu voz no la mueve (solo la de Alma)
let c1 = CabezaAlma.Cabeza()
var tuya = true
for i in 1...30 { let p = c1.paso(Double(i) * 0.1, nivel: 0.9, habla: false); tuya = tuya && p.altura == 0 && p.rumbo == 0 }
revisa(tuya, "2 · cuando hablas tú: quieta (solo asiente con la voz de Alma)")

// 3 · Alma habla: leve, nunca más de lo dicho, y sin tirones
semilla = 0.37
let c2 = CabezaAlma.Cabeza(azar: azarFijo)
var maxA = 0.0, maxR = 0.0, maxV = 0.0, siempreAdentro = true
for i in 1...80 {
    let t = Double(i) * 0.1
    let p = c2.paso(t, nivel: voz(t), habla: true)
    maxA = max(maxA, p.altura); maxR = max(maxR, abs(p.rumbo)); maxV = max(maxV, abs(p.velAltura), abs(p.velRumbo))
    siempreAdentro = siempreAdentro && p.altura >= 0 && p.altura <= CabezaAlma.alturaMax && abs(p.rumbo) <= CabezaAlma.rumboMax
}
revisa(maxA > 0.5, "3 · hablando, inclina la pantalla (hasta \(String(format: "%.1f", maxA))°)")
revisa(siempreAdentro, "3 · nunca más de \(CabezaAlma.alturaMax)° arriba ni \(CabezaAlma.rumboMax)° a los lados")
revisa(maxV <= CabezaAlma.velMax, "3 · sin tirones: a lo más \(CabezaAlma.velMax)°/s (\(String(format: "%.1f", maxV)))")

// 4 · Al callar vuelve a 0 sí o sí
var fin = Seguimiento.Extra(altura: 9, rumbo: 9)
for i in 81...(80 + Int((CabezaAlma.soltarTras + 0.2) * 10)) { fin = c2.paso(Double(i) * 0.1, nivel: 0, habla: false) }
revisa(fin.altura == 0 && fin.rumbo == 0, "4 · callada \(CabezaAlma.soltarTras) s: vuelve a 0")
// la suma de lo que se movió vuelve a 0 (la velocidad que se manda deshace el tilt)
semilla = 0.37
let c3 = CabezaAlma.Cabeza(azar: azarFijo)
var integral = 0.0, antes = 0.0
for i in 1...60 {
    let t = Double(i) * 0.1
    let p = c3.paso(t, nivel: i <= 30 ? voz(t) : 0, habla: i <= 30)
    if i > 1 { integral += p.velAltura * (t - antes) }
    antes = t
}
revisa(abs(integral) < 0.6, "4 · lo que subió, lo bajó: termina en su centro (queda \(String(format: "%.2f", integral))°)")

// 5 · Al ritmo de la roca: la misma gelatina, con la misma voz y los mismos pasitos de 1/60 s
semilla = 0.37
let c4 = CabezaAlma.Cabeza(azar: azarFijo)
var semillaRoca = 0.37
let roca = RocaPulso.Gelatina()
roca.azar = { semillaRoca = (semillaRoca * 9301 + 0.49297).truncatingRemainder(dividingBy: 1); return semillaRoca }
var r = 0.1 - CabezaAlma.paso
var igual = true
for i in 1...50 {
    let t = Double(i) * 0.1, n = voz(t)
    let p = c4.paso(t, nivel: n, habla: true)
    while r + CabezaAlma.paso <= t + 1e-9 { r += CabezaAlma.paso; roca.paso(r, nivel: n) }
    let esperada = min(CabezaAlma.alturaMax, max(0, roca.v) / RocaTokens.Gelatina.tope * CabezaAlma.alturaMax)
    igual = igual && abs(p.altura - esperada) < 1e-9
}
revisa(igual, "5 · la cabeza sube cuando la roca rebota (la misma gelatina, a su ritmo)")

// 6 · Un reloj raro o una voz inválida no la rompen
let c5 = CabezaAlma.Cabeza()
let a = c5.paso(1, nivel: .nan, habla: true), b = c5.paso(500, nivel: 0.8, habla: true), d = c5.paso(.nan, nivel: 0.8, habla: true)
revisa([a.altura, a.rumbo, b.altura, b.velAltura, d.altura].allSatisfy { $0.isFinite } && b.velAltura == 0, "6 · voz inválida, un hueco largo o un reloj malo: sin saltos")
c5.reiniciar()
revisa(c5.pose == .nada, "6 · reiniciar: en 0")

print(fallos == 0 ? "Cabeza de Alma: todo bien." : "Cabeza de Alma: \(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
