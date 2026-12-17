// Pruebas de Los 4 viven en la isla (Alma/LosCuatroIslaReglas.swift; Hub Decisión 061): salen de la isla, descansan en la
// isla (visibles) y vuelven a ella, con los mismos números que la isla del Hub.
//   swiftc Alma/SesionesReglas.swift Alma/AlmaEnIslaReglas.swift Alma/LosCuatroIslaReglas.swift Pruebas/LosCuatroIsla/main.swift -o /tmp/los4isla && /tmp/los4isla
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
revisa(p0.x < p1.x && p1.x < p2.x && p2.x < p3.x && p3.x < 512 - 32, "iPad: sin lado, los 4 juntos a la izquierda de su isla, en orden (nunca dos a cada lado)")
revisa(cerca(p3.x, 512 - (32 + 15)) && cerca(p2.x, 512 - (32 + 15 + 19)) && cerca(p0.x, 512 - (32 + 15 + 3 * 19)), "iPad: los mismos números que el Hub (15 pt de aire, 19 entre uno y otro)")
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

// 4c · en neón y la Espera viva (Juan, 16-dic-2026: «El color del centro del círculo, más intenso, casi neón… El naranja no es
// naranja: es un peach orange… el blanco: en su lugar va el amarillo… Estado pasivo: no deberían estar rebotando… nunca al
// mismo tiempo… A veces interactúan entre ellos… nunca se quedan quietos del todo»)
typealias Rol = SesionesReglas.Rol
// Los mismos del Hub (js/alma-cuatro-colores.js, ROLES: [centro, luz, borde, punto]; .github/los4-isla.js, NEON): si uno cambia, cambian los dos.
let neon: [(UInt32, UInt32, UInt32)] = [(0xFFF2EA, 0xFF7A45, 0xFF9A62), (0xEDFFF4, 0x0FBF5C, 0x22DD77), (0xEEF5FF, 0x1F6BFF, 0x3D8BFF), (0xFFFBE3, 0xEA9600, 0xFFC800)]
revisa(Rol.allCases.enumerated().allSatisfy { k, r -> Bool in r.nucleoHex == neon[k].0 && r.haloHex == neon[k].1 && r.colorHex == neon[k].2 }, "los colores en neón son los del Hub: núcleo, halo y punto (peach orange, verde, azul y amarillo)")
func canal(_ h: UInt32, _ s: UInt32) -> Double { Double((h >> s) & 0xFF) / 255 }
func lineal(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
func lum(_ h: UInt32) -> Double {
    let r: Double = lineal(canal(h, 16)), g: Double = lineal(canal(h, 8)), b: Double = lineal(canal(h, 0))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
func contraste(_ a: UInt32, _ b: UInt32) -> Double { let x = lum(a), y = lum(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
revisa(Rol.allCases.allSatisfy { r -> Bool in
    let nucleo: Bool = lum(r.nucleoHex) > 0.85, halo: Bool = contraste(r.haloHex, 0xE2DAD9) >= 1.7, punto: Bool = contraste(r.colorHex, 0x000000) >= 4.3
    return nucleo && halo && punto
}, "como neón: núcleo casi blanco, su halo se ve en claro (≥ 1,7:1 en la barra de día) y su punto en la isla (≥ 4,3:1)")
let rojo = canal(Rol.revisor.colorHex, 16), verde = canal(Rol.revisor.colorHex, 8), azul = canal(Rol.revisor.colorHex, 0)
revisa(rojo > 0.95 && verde > 0.7 && azul < 0.1 && contraste(Rol.revisor.haloHex, 0xE2DAD9) > contraste(0xC9D2EA, 0xE2DAD9), "el Revisor es amarillo y se ve en claro mejor que el blanco de antes")

// en claro (seguimiento del 16-dic-2026: en claro se veían pálidos): su borde, el mismo tono más hondo, llega a 3:1 contra la
// barra de día del Hub y el blanco; el mismo del Hub (AlmaCuatroColores.claro; .github/los4-isla.js, BORDE)
let bordes: [UInt32] = [0xD54E00, 0x008C40, 0x1271FF, 0xA87000]
revisa(Rol.allCases.enumerated().allSatisfy { k, r -> Bool in r.claroHex == bordes[k] }, "el borde en claro es el del Hub (Rol.claroHex)")
revisa(Rol.allCases.allSatisfy { r -> Bool in
    let barra: Double = contraste(r.claroHex, 0xE2DAD9), blanco: Double = contraste(r.claroHex, 0xFFFFFF)
    return barra >= 3 && blanco >= 3
}, "en claro el punto se lee: su borde llega a 3:1 contra la barra de día y el blanco")

// la chispa: el único dibujo de Los 4 (Juan, 16-dic-2026: «Tenemos que usar la versión de la chispa. La otra versión que
// tenemos en la de las fotos, ese dibujo no se tiene que usar»); las mismas proporciones de AlmaCuatroColores.chispa del Hub
let CH = L.Chispa.self
let est = CH.estrella()
revisa(est.count == 8 && CH.puntas == 4, "la chispa es la estrella de 4 puntas (8 vértices), no el punto con aro")
revisa(cerca(est[0].x, 0, 1e-9) && cerca(est[0].y, -1, 1e-9) && cerca(est[2].x, 1, 1e-9) && cerca(est[2].y, 0, 1e-9), "la primera punta hacia arriba y radio 1 en las puntas")
revisa(stride(from: 1, to: 8, by: 2).allSatisfy { k in cerca(hypot(est[k].x, est[k].y), 0.2, 1e-9) } && stride(from: 0, to: 8, by: 2).allSatisfy { k in cerca(hypot(est[k].x, est[k].y), 1, 1e-9) }, "los valles de la estrella a 0,2 y las puntas a 1")
let numerosC: [Bool] = [CH.lado == 4.4, CH.R == 2.1, CH.nube == 32, CH.semilla == 20261216, CH.descansa == 0.55, CH.nucleo == 0.9, CH.punta == 0.42, CH.valle == 0.2, CH.aro == 0.78, CH.aroAncho == 0.44, CH.borde.n == 14, CH.borde.s == 50,
                       CH.grupos.map { $0.k } == [0.45, 0.8, 0.3], CH.grupos.map { $0.phi } == [28, -52, 109], CH.grupos.map { $0.s } == [11, 8, 15], CH.grupos.map { $0.dir } == [1, 1, -1],
                       CH.titila == [1.6, 2.2, 2.9, 1.9, 2.5, 3.3], CH.paradas.count == 5, CH.paradas.map { $0.donde } == [0, 0.14, 0.34, 0.66, 1], CH.paradas.map { $0.color } == [0, 1, 1, 2, 2]]
revisa(!numerosC.contains(false), "el mini universo B con los números del Hub (AlmaCuatroColores.universo): nube de 32 en 3 órbitas, borde de 14, núcleo, estrella y aro")
// las mismas partículas que el Hub (.github/los4-isla.js, MUESTRAS_P): [k, nube|borde, i, r, th, rad]
let muestrasP: [(Int, String, Int, Double, Double, Double)] = [(0, "nube", 0, 1.146345, 4.462646, 0.230003), (3, "nube", 31, 0.539123, 3.74092, 0.377356), (1, "borde", 5, 1.949101, 2.315866, 0.11408), (2, "nube", 17, 0.873015, 5.537087, 0.287714)]
for (k, l, i, r, th, rad) in muestrasP {
    let q = l == "nube" ? CH.particulas(k).nube[i] : CH.particulas(k).borde[i]
    revisa(cerca(q.r, r, 1e-5) && cerca(q.th, th, 1e-5) && cerca(q.rad, rad, 1e-5), "la partícula \(l) \(i) de \(k) es la del Hub → (\(q.r), \(q.th), \(q.rad))")
}
revisa(CH.todas.allSatisfy { $0.nube.count == 32 && $0.borde.count == 14 } && CH.titila.allSatisfy { $0 >= 1.5 }, "32 partículas en su nube y 14 en su borde; titilan despacio (menos de 1 vez por segundo)")
let q0 = CH.todas[0].nube[0]
let quietas = stride(from: 0.0, to: 20, by: 0.37).allSatisfy { t in let d = CH.donde(q0, t: t, quieto: true), d0 = CH.donde(q0, t: 0, quieto: true); return d.x == d0.x && d.y == d0.y && d.alfa == 1 }
let titilan = stride(from: 0.0, to: 20, by: 0.05).map { CH.donde(q0, t: $0, quieto: false).alfa }
revisa(quietas && titilan.min()! >= 0.349 && titilan.max()! <= 1 && titilan.max()! - titilan.min()! > 0.5, "con Reducir movimiento las partículas quedan quietas y enteras; si no, titilan entre 0,35 y 1")
let giro = stride(from: 0.0, to: 11, by: 0.01).map { t -> Double in let d = CH.donde(q0, t: t, quieto: false); return hypot(d.x, d.y) }
revisa(giro.allSatisfy { $0 <= CH.R + 1e-9 } && cerca(CH.donde(q0, t: 11, quieto: false).x, CH.donde(q0, t: 0, quieto: false).x, 1e-9), "giran dentro de su nube y dan la vuelta en su tiempo (11 s la primera órbita)")
revisa(!numerosC.contains(false), "la chispa con los números del Hub: lado 4,4, círculo de luz 0,62, aro en claro 0,78 y 0,44, el resplandor núcleo → luz → borde")
let luzHub: [UInt32] = [0xFFA675, 0x4DF59A, 0x5EA4FF, 0xFFDD3C]
revisa(Rol.allCases.enumerated().allSatisfy { k, r -> Bool in r.luzHex == luzHub[k] }, "la luz de cada chispa es la del Hub (AlmaCuatroColores.roles[1])")

let EV = L.Espera.self
let numerosE: [Bool] = [EV.turno == 2, EV.turnos == 4, EV.descansanMax == 1, EV.charlaRacha == 4, EV.alto == 3.4, EV.lado == 2.6, EV.respira.count == 4, abs(EV.respira[0] - 1900.0 / 600) < 1e-9]
revisa(!numerosE.contains(false), "los mismos números del Hub (AlmaIslaReglas.ESPERA: turno 1200 ms → 2 s, respira 1900/2240/2560/2080 ms)")
// Las mismas muestras del Hub (.github/los4-isla.js, MUESTRAS_E; allá en ms del reloj de la roca: aquí ms / 600).
let muestrasE: [(UInt32, Int, Double, Double, Double, Double, Double, String)] = [(20261216, 0, 1781, 0, -0.5763, 1.0348, 1.2375, "despereza"), (20261216, 3, 2603, -0.6164, -0.2094, 1.0107, 1.0358, "vueltita"), (20261216, 1, 3699, -0.0649, -0.7682, 1.0144, 1, "pasitos"), (20261216, 3, 5069, 0, -1.2288, 1.0396, 1.0112, "rebote"), (20261216, 2, 7672, 0, 0.6552, 0.9091, 1, "dormita"), (20261216, 1, 8768, 0, -0.5416, 0.9616, 1, "picada"), (20261216, 2, 11097, -0.5168, -0.2203, 1.0252, 1.0308, "mira"), (20261216, 1, 11782, 1.0307, -0.1077, 1.0123, 1, "responde"), (20261216, 1, 19591, 1.5341, 0.0784, 0.991, 1.0589, "carrito"), (20261216, 1, 25482, -0.488, -0.3022, 1.0345, 1.0779, "empuja"), (20261216, 0, 26167, -2.416, -0.1635, 1.0187, 0.8504, "empujado"), (20261216, 1, 31510, 0.3053, 0.2739, 0.9687, 1, "desgano"), (20261216, 0, 43429, -0.817, -0.1119, 0.998, 1, "mece"), (20261216, 0, 61376, 0.6472, -0.3665, 0.9885, 1, "pendulo"), (20261216, 0, 63842, -0.2815, -0.6538, 1.04, 1, "guia"), (20261216, 1, 64253, -0.6366, -0.5059, 1.0064, 1, "sigue")]
for (s, i, ms, x, y, k, e, p) in muestrasE {
    let q = L.espera(i, t: ms / 600, semilla: s, paso: 10.5)
    revisa(cerca(q.x, x, 0.001) && cerca(q.y, y, 0.001) && cerca(q.escala, k, 0.001) && cerca(q.estira, e, 0.001) && q.pieza == p, "espera: la misma muestra que el Hub (\(i), \(ms) ms, \(p)) → (\(q.x), \(q.y), \(q.escala), \(q.estira), \(q.pieza))")
}
let qs = L.espera(2, t: 4321.0 / 600, semilla: 7, suave: true)
revisa(cerca(qs.y, -0.1363, 0.001) && cerca(qs.escala, 1.0156, 0.001) && qs.pieza == "", "espera con suave: la misma respiración que el Hub")
var igualE = 0, juntosE = 0, reboteE = 0
for s: UInt32 in [1, 2, 20261216] {
    var t = 0.0
    while t < 600 {
        let ps = (0 ..< 4).map { L.espera($0, t: t, semilla: s, paso: 10.5).pieza }.filter { !$0.isEmpty }
        if Set(ps).count < ps.count { igualE += 1 }
        if ps.filter({ EV.piezas.contains($0) }).count > 1 { juntosE += 1 }
        if ps.contains("rebote") && ps.count > 1 { reboteE += 1 }
        t += 0.05
    }
}
revisa(igualE == 0 && juntosE == 0 && reboteE == 0, "espera: nunca dos lo mismo a la vez; fuera de una charla, nunca dos a la vez; el rebote siempre suelto")
var charlasE: [Int] = [], minG = 9
for c in 0 ..< 450 { let p = L.plan(5, ciclo: c); if p.charla != nil { charlasE.append(c) } else { minG = min(minG, p.gestos.count) } }
let gapsE = zip(charlasE.dropFirst(), charlasE).map { $0 - $1 }
revisa(gapsE.min() == 3 && gapsE.max() == 5 && minG >= 3, "espera: una charla de vecinos cada 3 a 5 ciclos (24 a 40 s) y al menos 3 hacen algo en cada ciclo")
func secuencia(_ s: UInt32) -> String { (0 ..< 20).map { c in L.plan(s, ciclo: c).gestos.map { "\($0.i)\($0.pieza)" }.joined(separator: ",") }.joined(separator: "|") }
revisa(secuencia(1) != secuencia(2) && secuencia(1) == secuencia(1), "espera: cada semilla da su propia espera (y la misma semilla, la misma)")
var quietoE = 0, maxXE = 0.0
for k in 0 ..< 2400 { let q = L.espera(1, t: Double(k) * 0.05, semilla: 99, suave: true); if !q.pieza.isEmpty || q.x != 0 || abs(q.escala - 1) > 0.025 { quietoE += 1 }; maxXE = max(maxXE, abs(L.espera(k % 4, t: Double(k) * 0.05, semilla: 99, paso: 10.5).x)) }
revisa(quietoE == 0 && maxXE <= 0.45 * 10.5, "espera: con Reducir movimiento solo respiran; y tranquilos, en su sitio (hasta \(maxXE) pt de lado)")

// 7 · adentro y afuera, híbrido, nunca 2 y 2 (Hub Decisión 062; Juan, 16-dic-2026: «estén en un lado o estén en el otro o
// estén abajo… no me gusta que estén 2 de un lado y 2 del otro. Eso lo quiero eliminar»). Las mismas muestras del Hub
// (.github/los4-isla.js, 7).
let nombresLado: [String] = L.Lado.allCases.map { $0.rawValue }
let numerosAdentro: Bool = N.debajoAire == 9 && N.adentro == 30 && N.ladoBloque == 60 && N.cercaDura == 20
revisa(numerosAdentro && N.adentroCrece == 54 && N.adentroIpad == 24 && nombresLado == ["izquierda", "derecha", "debajo"],
       "adentro y afuera: los mismos números del Hub (LOS4: debajo 9 · adentro 30 s · lado 60 s · cerca 20 s · crece 54 y 24)")
func enFila(_ cs: [L.P], _ paso: Double) -> Bool { (1 ..< cs.count).allSatisfy { cerca(cs[$0].x - cs[$0 - 1].x, paso) && cerca(cs[$0].y, cs[0].y) } }
var malLado: [String] = []
for (nombre, l) in [("iPhone", tel), ("iPad", pad), ("iPhone Max", L.lugar(ancho: 430, alto: 932, arriba: 59)), ("iPad 11", L.lugar(ancho: 820, alto: 1180, arriba: 24))] {
    guard case .isla(let ap) = l else { malLado.append(nombre + " sin isla"); continue }
    let I = ap.isla, paso = ap.ipad ? N.ipadPaso : N.orejaPaso
    for lado in L.Lado.allCases {
        let cs = (0 ..< 4).map { L.casa($0, l, lado: lado) }
        let unLado: Bool
        switch lado {
        case .izquierda: unLado = cs.allSatisfy { $0.x < Double(I.minX) }
        case .derecha: unLado = cs.allSatisfy { $0.x > Double(I.maxX) }
        case .debajo: unLado = cs.allSatisfy { $0.y > Double(I.maxY) && abs($0.x - Double(I.midX)) < 2 * paso }
        }
        if !unLado || !enFila(cs, paso) { malLado.append(nombre + " " + lado.rawValue) }
        let grande = L.islaAdentro(l)!, ca = (0 ..< 4).map { L.casaAdentro($0, l, lado: lado)! }
        let dentro = ca.allSatisfy { $0.x - 6 > Double(grande.minX) && $0.x + 6 < Double(grande.maxX) && cerca($0.y, Double(I.midY)) }
        let deUnLado = ap.ipad || ca.allSatisfy { $0.x + 6 < Double(I.minX) } || ca.allSatisfy { $0.x - 6 > Double(I.maxX) }
        if !dentro || !deUnLado || !enFila(ca, N.orejaPaso) || !(grande.width > I.width) { malLado.append(nombre + " adentro " + lado.rawValue) }
    }
}
revisa(malLado.isEmpty, "nunca 2 y 2: en el iPhone y el iPad, a la izquierda, a la derecha, debajo y adentro de la isla grande, los 4 juntos en fila \(malLado)")
let iz3 = L.casa(3, tel, lado: .izquierda), de0 = L.casa(0, tel, lado: .derecha)
revisa(cerca(133.5 - iz3.x, de0.x - (133.5 + 126)) && cerca(L.casa(0, tel).x, 94) && de0.x + 3 * N.orejaPaso < 393 - 90, "iPhone: la derecha es el espejo de la oreja y no llega a la batería; sin lado, la oreja de siempre")
let ladoMuestras: [(UInt32, String)] = [(7, "der deb der izq der izq der izq deb izq deb der"), (12345, "izq deb der deb der izq der izq der izq deb izq"), (4000000000, "izq der izq deb izq deb izq deb der deb der izq")]
func secuenciaLado(_ s: UInt32) -> String {
    var partes: [String] = []
    for b in 0 ..< 12 { partes.append(String(L.ladoAfuera(semilla: s, t: Double(b) * 60 + 59.999).rawValue.prefix(3))) }
    return partes.joined(separator: " ")
}
revisa(ladoMuestras.allSatisfy { secuenciaLado($0.0) == $0.1 }, "ladoAfuera: las mismas muestras que el Hub (una sola cuenta en los dos lados)")
var repiteL = 0, cuentaL: [L.Lado: Int] = [:]
for b in 0 ..< 600 { let l = L.ladoAfuera(semilla: 99, t: Double(b) * 60); cuentaL[l, default: 0] += 1; if b > 0 && l == L.ladoAfuera(semilla: 99, t: Double(b - 1) * 60) { repiteL += 1 } }
revisa(repiteL == 0 && L.Lado.allCases.allSatisfy { (cuentaL[$0] ?? 0) > 150 }, "ladoAfuera: sin contexto cambia de lado cada bloque, nunca al mismo, y los tres salen parejo")
revisa(L.ladoAfuera(semilla: 7, t: 0) == L.ladoAfuera(semilla: 7, t: 59.9) && L.ladoAfuera(semilla: 7, t: 0, cerca: .debajo) == .debajo && L.ladoAfuera(semilla: 7, t: 120, bloque: 120) == L.ladoAfuera(semilla: 7, t: 60), "ladoAfuera: con calma, el mismo lado todo el bloque; el contexto manda")
revisa(L.ladoCerca(ancho: 390, x: 40) == .izquierda && L.ladoCerca(ancho: 390, x: 350) == .derecha && L.ladoCerca(ancho: 390, x: 195) == .debajo && L.ladoCerca(ancho: 0, x: 5) == nil, "ladoCerca: el tercio de la pantalla que se toca")
revisa(L.estado(desde: 0) == .adentro && L.estado(desde: 29.999) == .adentro && L.estado(desde: 30) == .afuera && L.estado(desde: nil) == .afuera && L.estado(desde: -1) == .afuera && L.estado(desde: 40, dura: 50) == .adentro, "estado: adentro los 30 s después de terminar, luego afuera")
var maxCrece = 0.0
for k in 0 ... 400 { maxCrece = max(maxCrece, L.creceIsla(desde: Double(k) * 0.1)) }
revisa(L.creceIsla(desde: nil) == 0 && L.creceIsla(desde: 0) == 0 && cerca(L.creceIsla(desde: 15), 1) && L.creceIsla(desde: 30 + N.vuelve) == 0 && maxCrece > 1.02 && maxCrece < 1.1, "la isla grande crece con el resorte (se pasa un poquito) y se recoge al pasar a afuera")
let vA = L.volverA(1, desde: L.casa(1, tel, lado: .izquierda), a: L.casa(1, tel, lado: .derecha), t: 0, desdeEscala: N.reposo), vB = L.volverA(1, desde: L.casa(1, tel, lado: .izquierda), a: L.casa(1, tel, lado: .derecha), t: L.total(N.vuelve))
revisa(cerca(vA.escala, N.reposo) && cerca(vB.pos, L.casa(1, tel, lado: .derecha)) && vB.u == 1, "cambiar de lado: viaja de una casa a la otra con el vuelo Weebo, sin crecer ni saltar")

// 7b · nunca por encima de la isla (16-dic-2026: en la isla del iPad, de 18 pt de alto, el resorte se pasaba hasta 16 pt y
// Los 4 se salían por arriba). Las mismas muestras del Hub (.github/los4-isla.js, 3d).
revisa(N.techo == 5 && N.techoSuave == 6 && L.techo(muesca) == nil && L.techo(pad).map { cerca($0, 0 + 5) } == true,
       "techo: los mismos números del Hub (LOS4.techo 5 · techo_suave 6), el borde de arriba de la isla más 5; sin isla, ninguno")
var saleArriba: [String] = [], malTecho: [String] = [], sinTechoPad = 99.0
for (nombre, l) in [("iPhone", tel), ("iPad", pad), ("iPhone Max", L.lugar(ancho: 430, alto: 932, arriba: 59)), ("iPad 11", L.lugar(ancho: 820, alto: 1180, arriba: 24))] {
    guard case .isla(let ap) = l, let te = L.techo(l) else { malTecho.append(nombre + " sin techo"); continue }
    let I = ap.isla
    var lugares: [(String, (Int) -> L.P)] = [("centro", { _ in L.P(Double(I.midX), Double(I.midY)) })]
    for lado in L.Lado.allCases {
        lugares.append((lado.rawValue, { L.casa($0, l, lado: lado) }))
        lugares.append(("adentro " + lado.rawValue, { L.casaAdentro($0, l, lado: lado)! }))
    }
    var peor = 99.0
    for (na, fa) in lugares { for (nb, fb) in lugares where na != nb { for i in 0 ..< 4 {
        var antes: L.P? = nil, salto = 0.0
        for k in 0 ... 240 {
            let t = Double(k) / 240 * N.sale + Double(i) * N.escalon, c = L.weebo(i, de: fa(i), a: fb(i), t: t, dur: N.sale, techo: te)
            peor = min(peor, c.pos.y - te)
            if let a = antes { salto = max(salto, hypot(c.pos.x - a.x, c.pos.y - a.y)) }
            antes = c.pos
            if nombre == "iPad" { sinTechoPad = min(sinTechoPad, L.weebo(i, de: fa(i), a: fb(i), t: t, dur: N.sale).pos.y - Double(I.minY)) }
        }
        let fin = L.weebo(i, de: fa(i), a: fb(i), t: N.sale + Double(i) * N.escalon, dur: N.sale, techo: te)
        let ini = L.weebo(i, de: fa(i), a: fb(i), t: Double(i) * N.escalon, dur: N.sale, techo: te)
        if !cerca(fin.pos, fb(i), 1e-9) || !cerca(ini.pos, fa(i), 1e-9) || salto > 6 { malTecho.append("\(nombre) \(na)→\(nb) #\(i)") }
    } } }
    if peor < 0 { saleArriba.append("\(nombre) (\(peor) pt)") }
}
revisa(saleArriba.isEmpty, "nunca por encima de la isla: en el iPhone y el iPad, entre cada lado, adentro y el centro, a 5 pt o más del borde de arriba \(saleArriba)")
revisa(malTecho.isEmpty, "con techo, sin saltos, sale de donde está y llega justo \(malTecho.prefix(4))")
revisa(sinTechoPad < 0, "sin techo el resorte del iPad sí los sacaba por arriba (\(sinTechoPad) pt): el techo hace falta")
revisa(cerca(L.bajoTecho(40, de: L.P(0, 30), a: L.P(0, 30), techo: 8), 40) && L.bajoTecho(-50, de: L.P(0, 30), a: L.P(0, 30), techo: 8) > 8 && cerca(L.bajoTecho(-50, de: L.P(0, 30), a: L.P(0, 30), techo: 8), 8, 1e-3) && L.bajoTecho(-50, de: L.P(0, 30), a: L.P(0, 30), techo: nil) == -50,
       "bajoTecho: igual lejos del techo, se acerca sin llegar nunca, sin techo no toca nada")
// las mismas muestras del Hub (TECHO_MUESTRAS: iPad 1024 × 1366 con 24 arriba, de debajo a adentro, con techo). Hub Decisión
// 087 (17-dic-2026): la isla plegada del iPad mide la barra de estado (y 0, alto 24), así que las muestras son las nuevas.
let techoMuestras: [(Int, Double, Double, Double, Double)] = [(0, 0.45, 499.15, 9.564, 0.8718), (1, 0.5, 508.218, 8.942, 0.9848), (3, 0.6, 522.632, 9.108, 1.0022), (0, 0.7, 501.044, 9.706, 0.9614)]
for (i, f, x, y, e) in techoMuestras {
    let c = L.weebo(i, de: L.casa(i, pad, lado: .debajo), a: L.casaAdentro(i, pad, lado: .izquierda)!, t: f * N.sale + Double(i) * N.escalon, dur: N.sale, techo: L.techo(pad))
    revisa(cerca(c.pos.x, x, 0.01) && cerca(c.pos.y, y, 0.01) && cerca(c.estira, e, 0.001), "con techo: la misma muestra que el Hub (\(i), \(f)) → (\(c.pos.x), \(c.pos.y), \(c.estira))")
}

// 7c · la hora de iOS en Ordenar (16-dic-2026: la isla grande de adentro se pintaba sobre la barra de estado y, en claro, la
// hora negra quedaba sobre negro): adentro, en el iPhone con isla, se esconde; afuera vuelve; en el iPad y sin isla, nunca.
revisa(L.escondeHora(.adentro, tel) && !L.escondeHora(.afuera, tel) && !L.escondeHora(.adentro, pad) && !L.escondeHora(.adentro, muesca)
       && L.escondeHora(L.estado(desde: 10), tel) && !L.escondeHora(L.estado(desde: 31), tel) && !L.escondeHora(L.estado(desde: nil), tel),
       "escondeHora: adentro (los 30 s después de terminar) se esconde en el iPhone; afuera vuelve; en el iPad y sin isla, nunca")

// 7d · la fila al lado de la isla (Hub Decisión 087: Los 4 del tamaño de los semáforos de Apple). La misma regla que
// AlmaIslaReglas.fila del Hub (lo revisa .github/los4-fila.js).
revisa(L.Semaforo.punto == 12 && L.Semaforo.hueco == 8 && L.Semaforo.toque == 44, "semáforo: 12 pt con 8 pt entre uno y otro (20 de centro a centro), toque de 44 pt; los mismos del Hub")
// el tamaño cambia, el dibujo no (Juan, 17-dic-2026: «ya no son destellos ni son galaxias… ahora son círculos»): en la fila
// cada uno es su mini universo (LosCuatroIsla.punto) con la escala Semaforo.chispa, con la que su nube mide 12 pt
revisa(cerca(2 * L.Chispa.R * 5.5 * L.Num.tamano * L.Semaforo.chispa * L.Chispa.porRadio, L.Semaforo.punto) && L.Semaforo.chispa >= 1,
       "en la fila su nube de partículas mide 12 pt (Semaforo.chispa), entera y sin atenuar: el aspecto de Los 4 solo lo cambia Juan")
var malFila: [String] = []
for (nombre, l) in [("iPhone", tel), ("iPad", pad), ("iPhone Max", L.lugar(ancho: 430, alto: 932, arriba: 59)), ("iPad 11", L.lugar(ancho: 820, alto: 1180, arriba: 24))] {
    guard case .isla(let ap) = l, let f = L.fila(ap) else { malFila.append(nombre + " sin fila"); continue }
    let I = ap.isla, ps = f.puntos
    let alLado = ps.count == 4 && cerca(ps[0].x - 6, Double(I.maxX) + 8) && ps.allSatisfy { cerca($0.y, Double(I.midY), 1) && $0.x - 6 > Double(I.maxX) }
    let pasos = (1 ..< 4).allSatisfy { cerca(ps[$0].x - ps[$0 - 1].x, 20) }
    let toque = f.toque.height >= 44 && f.toque.minX <= I.minX && Double(f.toque.maxX) >= ps[3].x + 6 && f.forma == I
    let cabe = ps[3].x + 6 <= Double(ap.ancho - AlmaEnIslaReglas.margen)
    if !alLado || !pasos || !toque || !cabe || f.cara != 12 { malFila.append(nombre) }
    if !(0 ..< 4).allSatisfy({ L.casaReposo($0, l, lado: .debajo) == ps[$0] }) { malFila.append(nombre + " casaReposo") }
}
revisa(malFila.isEmpty, "la fila: pegada a la derecha de la isla (8 pt), afuera de lo negro, a su centro vertical, cada 20 pt, con toque de 44 pt; la forma de reposo es la isla misma \(malFila)")
revisa(L.casaReposo(2, muesca) == L.casa(2, muesca), "sin isla: descansan en su casa de siempre (arriba al centro)")
if case .isla(let ap) = L.lugar(ancho: 393, alto: 852, arriba: 59) {
    let angosto = AlmaEnIslaReglas.Aparato(ipad: false, ancho: 300, arriba: 59, isla: ap.isla)
    revisa(L.fila(angosto) == nil, "si en este ancho no cabe, no hay fila (descansan en su casa de siempre)")
}
revisa(L.escondeHoraFila(tel, visible: true) && !L.escondeHoraFila(tel, visible: false) && !L.escondeHoraFila(pad, visible: true) && !L.escondeHoraFila(muesca, visible: true),
       "la hora con la fila: en el iPhone la fila pasa por la señal y la batería y se esconde la barra de estado; en el iPad y sin isla, nunca")
revisa(L.mostrarEnReposo(trabajando: false, teToca: false) && L.mostrarEnReposo(trabajando: true, teToca: false) && L.mostrarEnReposo(trabajando: false, teToca: true), "Los 4 siempre a la vista, también en reposo y en el iPhone (Juan, 17-dic-2026: «siempre están disponibles»)")
revisa(L.Aro.de(estado: "trabajando", encendido: true, pide: false) == .trabajando && L.Aro.de(estado: "trabado", encendido: true, pide: false) == .trabado
       && L.Aro.de(estado: "trabajando", encendido: true, pide: true) == .teToca && L.Aro.de(estado: "trabajando", encendido: false, pide: true) == .ninguno
       && L.Aro.de(estado: "libre", encendido: true, pide: false) == .ninguno, "el aro: te toca manda, luego trabado y trabajando; apagado, ninguno")
revisa(L.Aro.ambar == 0xE3A008 && L.Aro.durazno == 0xE9826A && L.Aro.ancho == 2.4 && L.Aro.aire == 5 && L.Aro.tenue == 0.45, "el aro y lo tenue: los mismos del Hub (ámbar E3A008, durazno E9826A, 2,4 pt a 5 pt, apagado 0,45)")
let l0 = L.Aro.latido(t: 0, quieto: false), l7 = L.Aro.latido(t: 0.7, quieto: false), lq = L.Aro.latido(t: 0.7, quieto: true)
revisa(cerca(l0.escala, 1) && cerca(l0.opacidad, 1) && cerca(l7.escala, 1.125) && cerca(l7.opacidad, 0.5) && lq.escala == 1 && lq.opacidad == 1, "te toca: el aro late (crece a 1,25 y se apaga en 1,4 s); con reducir movimiento, quieto")

// 5 · tiempos
revisa(cerca(L.total(L.Num.sale), L.Num.sale + 3 * L.Num.escalon), "todo el viaje dura el del último")
revisa(L.avance(0, t: .nan, dur: 1) == 1 && L.avance(0, t: 5, dur: 0) == 1, "sin tiempo válido: ya en su lugar (reducir movimiento)")

print(fallos == 0 ? "OK: Los 4 viven en la isla" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
