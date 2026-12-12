// Pruebas del centro del usuario y la calibración guiada (Alma/CentroReglas.swift).
//   swiftc Alma/DiagnosticoAnilloPuro.swift Alma/EstabilizadorReglas.swift Alma/CentroReglas.swift Pruebas/Centro/main.swift -o /tmp/centro && /tmp/centro
// Las corre el robot en cada PR (testflight.yml, «Probar el centro»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double?, _ b: Double, _ e: Double = 0.01) -> Bool { a.map { abs($0 - b) <= e } ?? false }
func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }
let rad = Double.pi / 180
typealias P = Centro.Postura

// MARK: - La postura de la pantalla

/// La tercera fila de la matriz para una pantalla que mira hacia rumbo r y altura a.
func fila(_ r: Double, _ a: Double) -> (Double, Double, Double) { (cos(a * rad) * cos(r * rad), cos(a * rad) * sin(r * rad), sin(a * rad)) }
let f1 = fila(30, 10)
let p1 = Centro.postura(m31: f1.0, m32: f1.1, m33: f1.2)
revisa(cerca(p1?.rumbo, 30) && cerca(p1?.altura, 10), "la postura sale de la normal de la pantalla: rumbo 30°, altura 10°")
let f2 = fila(-120, -20)
revisa(cerca(Centro.postura(m31: f2.0, m32: f2.1, m33: f2.2)?.rumbo, -120), "rumbo negativo")
revisa(Centro.postura(m31: 0.01, m32: 0, m33: 0.99) == nil, "pantalla al cielo: sin postura (el rumbo no se puede medir)")
revisa(Centro.postura(m31: .nan, m32: 0, m33: 0) == nil, "sin datos: nada")
revisa(cerca(Centro.dif(170, -170), -20) && cerca(Centro.dif(-170, 170), 20) && cerca(Centro.dif(10, 350), 20), "la diferencia da la vuelta por 360")
revisa(cerca(Centro.distancia(P(rumbo: 179, altura: 0), P(rumbo: -179, altura: 0)), 2), "la distancia cruza ±180 por el lado corto")

// MARK: - El búfer

var b = Centro.Bufer()
for i in 0...60 { b.meter(P(rumbo: Double(i), altura: 0), t: Double(i) / 20) }   // 3 s a 20 por segundo
revisa(b.muestras.count <= 41 && (b.muestras.first?.t ?? 0) >= 3 - Centro.buferSeg - 0.001, "guarda solo los últimos ~\(Centro.buferSeg) s")
revisa(cerca(b.antes(de: 2.5)?.rumbo, 50), "antes de 2,5 s: la postura de 2,5 s")
revisa(cerca(b.antes(de: 2.52)?.rumbo, 50), "entre dos muestras: la de antes")
revisa(b.antes(de: 0.2) == nil, "más viejo que el búfer: nada (no se inventa)")
revisa(b.antes(de: 0.85) != nil, "apenas más viejo (≤ 0,3 s): la más vieja")
b.meter(P(rumbo: 0, altura: 0), t: 1)
revisa(b.muestras.count == 1, "el reloj volvió atrás: empieza de nuevo")

// MARK: - El salto del recentrado de fábrica

/// Una serie a 20 por segundo: quieto en `de`, salta a `a` a `vel` °/s desde `t0`, y queda quieto.
func serie(de: P, a: P, vel: Double, t0: Double, hasta: Double = 4) -> [(Double, P)] {
    var r: [(Double, P)] = []
    let d = Centro.distancia(a, de), dura = d / vel
    var t = 0.0
    while t <= hasta {
        let f = t < t0 ? 0 : min(1, (t - t0) / dura)
        r.append((t, P(rumbo: de.rumbo + (a.rumbo - de.rumbo) * f, altura: de.altura + (a.altura - de.altura) * f)))
        t += 0.05
    }
    return r
}
func saltos(_ s: [(Double, P)], nuestro: (Double) -> Bool = { _ in false }, frente: P? = nil) -> [Double] {
    var x = Centro.Salto(), r: [Double] = []
    for (t, p) in s { if let d = x.medir(p, t: t, nuestro: nuestro(t), frente: frente) { r.append(d) } }
    return r
}
let fabrica = P(rumbo: 0, altura: 0), mirando = P(rumbo: -32, altura: 6)
let s1 = saltos(serie(de: mirando, a: fabrica, vel: 200, t0: 2))
revisa(s1.count == 1 && abs(s1[0] - 2) <= 0.06, "el recentrado de fábrica (200°/s, 32°) se ve y dice cuándo empezó")
revisa(saltos(serie(de: mirando, a: fabrica, vel: 200, t0: 2), frente: fabrica).count == 1, "y terminó en el frente: sí")
revisa(saltos(serie(de: mirando, a: P(rumbo: 40, altura: 0), vel: 200, t0: 2), frente: fabrica).isEmpty, "un salto que no termina en el frente no es el recentrado")
revisa(saltos(serie(de: mirando, a: fabrica, vel: 35, t0: 2)).isEmpty, "despacio (la mano, 35°/s): no es un salto")
revisa(saltos(serie(de: P(rumbo: -12, altura: 0), a: fabrica, vel: 200, t0: 2)).isEmpty, "chico (12°): no es un salto")
revisa(saltos(serie(de: mirando, a: fabrica, vel: 200, t0: 2), nuestro: { $0 > 1.5 && $0 < 3 }).isEmpty, "si lo mandó Alma: no es un salto")

// MARK: - El control

/// El estabilizador simulado: cada orden se hace en su tiempo; `real` = hacia dónde responde la pantalla de verdad.
func simular(centro: P, desde: P, real: (Double, Double) = (1, 1), dura: Double = 12, control: Centro.Control = Centro.Control(),
             mano: ((Double) -> P?)? = nil) -> (P, Int, Double, Centro.Control) {
    var c = control, pos = desde, t = 0.0, n = 0, velMax = 0.0
    var mov: (Centro.Orden, Double)?
    var antes = pos
    while t < dura {
        if let m = mov {
            let (o, t0) = m
            if t - t0 < o.tiempo {
                let f = 0.05 / o.tiempo
                pos.rumbo += o.yaw * real.0 * f; pos.altura += o.pitch * real.1 * f
                velMax = max(velMax, (o.yaw * o.yaw + o.pitch * o.pitch).squareRoot() / o.tiempo)
            } else { mov = nil }
        }
        if let h = mano, let p = h(t) { pos = p }
        c.movimiento(Centro.distancia(pos, antes) / 0.05, t: t)
        antes = pos
        if let o = c.paso(centro: centro, actual: pos, t: t) { n += 1; mov = (o, t) }
        t += 0.05
    }
    return (pos, n, velMax, c)
}
let centro = P(rumbo: 20, altura: 10)
let (q1, n1, v1, _) = simular(centro: centro, desde: P(rumbo: 0, altura: 0))
revisa(Centro.distancia(q1, centro) < Centro.sale && n1 >= 2, "vuelve al centro (a menos de \(Centro.sale)°) en pocas órdenes")
revisa(v1 <= Centro.velMax + 0.5, "nunca más rápido que \(Centro.velMax)°/s (fue \(Int(v1)))")
let (_, n2, _, _) = simular(centro: P(rumbo: 0, altura: 0), desde: P(rumbo: 3, altura: 0))
revisa(n2 == 0, "a 3° (dentro de la zona muerta de \(Centro.entra)°): no se toca")
let (q3, n3, _, _) = simular(centro: P(rumbo: 0, altura: 0), desde: P(rumbo: 5, altura: 0))
revisa(n3 >= 1 && abs(q3.rumbo) < Centro.sale, "a 5°: corrige hasta menos de \(Centro.sale)°")
let (q4, _, _, c4) = simular(centro: centro, desde: P(rumbo: 0, altura: 0), real: (-1, 1), dura: 20)
revisa(Centro.distancia(q4, centro) < Centro.sale && c4.signoRumbo == -1, "el rumbo respondía al revés: lo aprende y llega")
let (q5, _, _, c5) = simular(centro: centro, desde: P(rumbo: 0, altura: 0), real: (-1, -1), dura: 20)
revisa(Centro.distancia(q5, centro) < Centro.sale && c5.signoRumbo == -1 && c5.signoAltura == -1, "los dos ejes al revés: también")
let (q6, _, _, _) = simular(centro: P(rumbo: 170, altura: 0), desde: P(rumbo: -170, altura: 0))
revisa(Centro.distancia(q6, P(rumbo: 170, altura: 0)) < Centro.sale, "cruza ±180 por el lado corto")
let (q7, _, _, c7) = simular(centro: centro, desde: P(rumbo: 0, altura: 0), real: (-1, 1), control: Centro.Control(signoRumbo: -1, signoAltura: 1))
revisa(Centro.distancia(q7, centro) < Centro.sale && c7.signoRumbo == -1, "con el signo del barrido llega a la primera")

// La mano: alguien lo gira a 50°/s entre 1 y 1,5 s; Alma espera 4 s y luego vuelve.
var c8 = Centro.Control()
c8.movimiento(50, t: 1)
revisa(c8.paso(centro: centro, actual: P(rumbo: 0, altura: 0), t: 2) == nil, "lo mueven con la mano: espera")
revisa(c8.paso(centro: centro, actual: P(rumbo: 0, altura: 0), t: 1 + Centro.pausaMano + 0.01) != nil, "pasados \(Centro.pausaMano) s, vuelve")
var c9 = Centro.Control()
c9.mandado(t: 0, tiempo: 1)
c9.movimiento(50, t: 0.5)
revisa(c9.pausaHasta == 0, "si el movimiento es de una orden de Alma, no es la mano")
var c10 = Centro.Control()
c10.movimiento(50, t: 1)
c10.reanudar(desde: 1.2)
revisa(c10.paso(centro: centro, actual: P(rumbo: 18, altura: 10), t: 1.3) != nil, "nuevo centro: corrige ya, sin esperar la mano ni la zona muerta")

// MARK: - El barrido de «Calibrando»

let sy = Centro.barrido.reduce(0) { $0 + $1.yaw }, sp = Centro.barrido.reduce(0) { $0 + $1.pitch }
revisa(cerca(sy, 0) && cerca(sp, 0), "el barrido vuelve al centro (suma 0 en yaw y en pitch)")
revisa(Set(Centro.barrido.map { $0.que }).isSuperset(of: ["arriba", "abajo", "a la izquierda", "a la derecha"]), "mira arriba, abajo, izquierda y derecha")
revisa(Centro.barrido.allSatisfy { max(abs($0.yaw), abs($0.pitch)) / Centro.giroBarrido <= 45 }, "suave: a 45°/s o menos")
revisa(cerca(Centro.progreso(0), 0) && cerca(Centro.progreso(Centro.duracionBarrido), 1) && cerca(Centro.progreso(99), 1), "la barra va de 0 a 1")
revisa(Centro.aprender(mandado: 30, medido: 27) == 1 && Centro.aprender(mandado: -45, medido: 40) == -1, "aprende el signo de cada eje")
revisa(Centro.aprender(mandado: 30, medido: 3) == nil, "si casi no se movió: no aprende nada")

// MARK: - El nivel fino

func nivelar(_ inicio: Double, real: Double, veces: Int = 30) -> (Double, Centro.Ajuste) {
    var a = Centro.Ajuste(), roll = inicio, t = 0.0
    for _ in 0..<veces {
        if let o = a.paso(roll: roll, t: t) { roll += o * real }
        t += Centro.Ajuste.espera
    }
    return (roll, a)
}
let (r1, a1) = nivelar(2.4, real: 1)
revisa(abs(r1) <= Centro.Ajuste.listo && cerca(a1.total, -2.0, 0.01), "nivela de a medio grado (2,4° → \(r1)°)")
let (r2, a2) = nivelar(2.4, real: -1)
revisa(abs(r2) <= Centro.Ajuste.listo && a2.signo == -1 && !a2.sinEfecto, "la primera fue al revés: aprende el lado y nivela")
let (r3, a3) = nivelar(-1.7, real: 1)
revisa(abs(r3) <= Centro.Ajuste.listo && a3.total > 0, "al otro lado también")
let (_, a4) = nivelar(2.4, real: 0)
revisa(a4.sinEfecto, "si el estabilizador no gira el roll: quedan las flechas")
let roll = Estab.girar(yaw: 0, roll: 5, tiempo: 5, modo: .relativoConRoll)
revisa(hex(roll) == "55 15 04 a9 02 04 01 00 00 04 14 00 00 05 00 00 00 00 05 ce a0", "medio grado de roll: 04·14 relativo con roll (modo 00)")

// MARK: - Lo que se guarda

let g = Centro.guardar(P(rumbo: 50, altura: 12), frente: P(rumbo: 30, altura: 0), fecha: 1_800_000_000)
revisa(cerca(g.rumboDesdeFrente, 20) && cerca(g.altura, 12), "se guarda desde el frente de fábrica")
let ap = Centro.aplicar(g, frente: P(rumbo: -100, altura: 0), actual: P(rumbo: 0, altura: 0))
revisa(cerca(ap.rumbo, -80) && cerca(ap.altura, 12), "otra sesión (otro marco): frente + 20°")
let sinF = Centro.aplicar(Centro.Guardado(rumboDesdeFrente: nil, altura: 5, fecha: 0), frente: nil, actual: P(rumbo: 77, altura: 0))
revisa(cerca(sinF.rumbo, 77) && cerca(sinF.altura, 5), "sin frente: el rumbo de ahora y la altura guardada")
revisa(Centro.leer(Centro.codificar(g)) == g, "se guarda y se lee igual")
revisa(Centro.leer(Data("{}".utf8)) == nil && Centro.leer(nil) == nil, "algo roto: nada")
revisa(Centro.texto(g) == "A 20° del frente · 12° hacia arriba" && Centro.texto(nil) == "Sin definir", "el texto de Wearables")

// MARK: - La doble presión por el bit (cuando llegue)

var tq = Estab.Toques()
_ = tq.cambia(true, t: 10.0); _ = tq.cambia(false, t: 10.1)
_ = tq.cambia(true, t: 10.3); _ = tq.cambia(false, t: 10.4)
revisa(tq.revisar(t: 11) == .toques(2) && cerca(tq.primero, 10.0), "doble presión: dice cuándo fue la primera")
revisa(Estab.accion(.gatillo, .toques(2)) == .centrar, "el gatillo ×2 sigue siendo «centrar» (Alma lo usa para el nuevo centro)")
revisa(!Estab.autocalibracionProbada, "04·08 no se manda hasta la segunda prueba")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Todo bien.")
