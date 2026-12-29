// Pruebas de la Guía de movimiento (Alma/GuiaMovimientoReglas.swift; Juan, 24-dic-2026: «las líneas de guía… donde te iban
// orientando hacia un camino, hacia un paneo»): qué movimiento toca, cuándo se propone, los grados, el giroscopio y la marcha.
//   swiftc Alma/GuiaMovimientoReglas.swift Alma/GuiaTomaReglas.swift Moments/MomentsConsejoReglas.swift Moments/MomentoImagenReglas.swift Moments/MomentsReglas.swift Moments/MomentsMarcasReglas.swift Pruebas/GuiaMovimiento/main.swift -o /tmp/movimiento && /tmp/movimiento
// Las corre el robot en cada PR (testflight.yml, «Probar la guía de movimiento»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias R = GuiaMovimientoReglas
typealias T = GuiaTomaReglas
func rumbo(_ t: T.Tipo?, x: Double = 0.5, dePie: Bool = true, mira: Double = 0) -> R.Rumbo {
    R.elegir(t.map { R.Compuesta(tipo: $0, lista: true, punto: T.Punto(x: x, y: 0.4)) }, dePie: dePie, elevacion: mira).rumbo
}

// 1) Qué movimiento
revisa(rumbo(.tercios, x: 0.33) == .izquierda && rumbo(.tercios, x: 0.67) == .derecha, "tercios: el sujeto cruza al otro tercio sin salirse")
revisa(cerca(R.elegir(.init(tipo: .tercios, lista: true, punto: T.Punto(x: 0.33, y: 0.3)), dePie: true, elevacion: 0).parte, 1.0 / 3), "tercios: justo un tercio")
revisa(rumbo(.primerPlano) == .quieto && rumbo(.marco, dePie: false) == .quieto, "una cara o una puerta: quieto")
revisa(rumbo(.simetria) == .arriba && rumbo(.simetria, dePie: false) == .quieto && rumbo(.simetria, mira: 25) == .abajo, "simetría: inclinar conserva el eje; mirando arriba, baja")
revisa(rumbo(.capas) == .derecha && rumbo(.capas, dePie: false) == .derecha, "capas: paneo por el horizonte")
revisa(rumbo(.lineas, x: 0.33) == .izquierda && rumbo(.lineas, x: 0.67) == .derecha && rumbo(.lineas) == .arriba, "líneas: hacia donde se juntan")
revisa(rumbo(.reflejo) == .arriba && rumbo(.reflejo, dePie: false) == .derecha, "reflejo: de pie, del reflejo a lo de verdad")
revisa(rumbo(nil) == .derecha && rumbo(nil, dePie: false) == .derecha && rumbo(nil, mira: -30) == .arriba && rumbo(nil, mira: 30) == .abajo, "nada claro: paneo; mirando al suelo o al cielo, vuelve al horizonte")
revisa(R.Rumbo.allCases.allSatisfy { _ in rumbo(.capas, mira: -75) == .quieto } && rumbo(nil, mira: .nan) == .quieto, "boca abajo (una mesa desde arriba): quieto")

// 2) Cuándo se propone
func corre(_ c: (Double) -> R.Compuesta?, hasta: Double) -> [(t: Double, m: R.Movimiento?)] {
    var p = R.Propuesta(), s: [(Double, R.Movimiento?)] = []
    for k in 0 ... Int(hasta * 4) { let t = Double(k) / 4; p = R.proponer(p, c(t), dePie: true, elevacion: 0, ahora: 100 + t); s.append((t, p.movimiento)) }
    return s
}
let lista = R.Compuesta(tipo: .simetria, lista: true), floja = R.Compuesta(tipo: .simetria, lista: false)
let a = corre({ _ in lista }, hasta: 20)
revisa(a.first { $0.m != nil }?.t == 1 && a.last?.m?.rumbo == .arriba, "LISTA se ve sola un momento y sale el camino; se queda")
let b = corre({ $0 < 3 ? floja : lista }, hasta: 6)
revisa(b.filter { $0.t < 3 }.allSatisfy { $0.m == nil } && b.last?.m != nil, "mientras encuadra no estorba; al quedar lista, el camino")
let sinLista = corre({ _ in floja }, hasta: 8)
revisa(sinLista.first { $0.m != nil }?.t == R.paciencia, "si no la alinea en 5 s, el camino sale igual")
let nada = corre({ _ in nil }, hasta: 30)
let vistos = nada.filter { $0.m != nil }.count
revisa(nada.first { $0.m != nil }?.t == R.sinNada && vistos > 60 && vistos < 90, "sin nada claro sale a los 2,5 s, con descansos (\(vistos) de \(nada.count) lecturas)")
let titila = corre({ Int($0 * 4) % 2 == 0 ? lista : floja }, hasta: 10)
let cambia = zip(titila, titila.dropFirst()).filter { ($0.m == nil) != ($1.m == nil) }.count
revisa(cambia <= 1, "una composición que titila no hace parpadear el camino (\(cambia))")

// 3) Los grados
let vista = (ancho: 393.0, alto: 640.0)
let pan = R.recorrido(.init(rumbo: .derecha, parte: R.parteAngosta), vista: vista, zoom: 1)
revisa(pan.grados > 20 && pan.grados < 30 && pan.grados / R.dura < 8, "de pie ×1: el paneo son unos 25° en 4 s (\(pan.grados))")
let pan3 = R.recorrido(.init(rumbo: .derecha, parte: R.parteAngosta), vista: vista, zoom: 3)
revisa(pan3.grados < pan.grados / 2.5 && pan3.margen >= R.temblor && pan3.margen < pan.margen, "con ×3 gira un tercio y el margen se achica, nunca bajo el temblor de la mano")
let acostado = R.recorrido(R.elegir(nil, dePie: false, elevacion: 0), vista: (640, 360), zoom: 1)
revisa(acostado.grados > 20 && acostado.grados < 30, "acostado, parecido (\(acostado.grados))")
revisa(R.recorrido(.init(rumbo: .quieto, parte: 0), vista: vista, zoom: 1).grados == 0, "quieto no recorre")

// 4) El giroscopio (ejes del aparato: x a la derecha, y hacia arriba, z hacia la persona)
revisa(R.haciaLaDerecha(giro: (0, -0.2, 0), gravedad: (0, -1, 0)) > 0.19, "de pie, girar a la derecha es positivo")
revisa(R.haciaLaDerecha(giro: (0.2, 0, 0), gravedad: (1, 0, 0)) > 0.19, "de lado, girando sobre su costado, también")
revisa(cerca(R.haciaLaDerecha(giro: (0.5, 0, 0), gravedad: (0, -1, 0)), 0), "inclinar no es girar")
revisa(cerca(R.elevacion(gravedad: (0, 0, -1)), -90) && cerca(R.elevacion(gravedad: (0, -1, 0)), 0) && R.elevacion(gravedad: (0, -0.8, 0.6)) > 30, "boca arriba en la mesa la cámara mira al suelo; de pie, al frente")

// 5) La marcha
func graba(_ r: R.Recorrido, _ f: (Double) -> (d: Double, a: Double), hasta: Double = 5) -> [R.Marcha] {
    var m = R.Marcha(), s = [m], antes = f(0), vel = 0.0
    for k in 1 ... Int(hasta * 30) {
        let t = Double(k) / 30, x = f(t)
        let v: Double
        switch r.movimiento.rumbo {
        case .derecha: v = x.d - antes.d
        case .izquierda: v = antes.d - x.d
        case .arriba: v = x.a - antes.a
        case .abajo: v = antes.a - x.a
        case .quieto: v = 0
        }
        vel += 0.25 * (v * 30 - vel); antes = x
        m = R.marchar(m, r, derecha: x.d, arriba: x.a, velocidad: vel, t: t)
        s.append(m)
    }
    return s
}
for rb in [R.Rumbo.derecha, .izquierda, .arriba, .abajo] {
    let r = R.recorrido(.init(rumbo: rb, parte: 0.5), vista: vista, zoom: 1)
    let s: Double = rb == .derecha || rb == .arriba ? 1 : -1
    let m = graba(r) { t in
        let g = s * r.grados * R.ritmo(t), tiembla = 0.4 * sin(t * 40)
        return rb.aLoAncho ? (g + tiembla, tiembla) : (tiembla, g + tiembla)
    }
    revisa(m.last?.aviso == .llego && !m.contains { $0.aviso == .rapido || $0.aviso == .torcido || $0.aviso == .seFue }, "\(rb): al ritmo y con pulso de mano, llega sin avisos")
}
let rapida = graba(pan) { t in (min(pan.grados, pan.grados * t / 1.2), 0) }
revisa(rapida.contains { $0.aviso == .rapido }, "tres veces más rápido: avisa")
let frena = graba(pan) { t in (t < 0.8 ? pan.grados * 0.5 * t / 0.8 : pan.grados * max(0.5, R.ritmo(t)), 0) }
revisa(frena.contains { $0.aviso == .rapido } && frena.last?.aviso == .llego, "si afloja y espera al punto, el aviso se va y llega")
let chueca = graba(pan) { t in (pan.grados * R.ritmo(t), t > 1.5 && t < 2.5 ? pan.margen * 1.5 : 0) }
revisa(chueca.contains { $0.aviso == .torcido && $0.desvio > 1 } && chueca.last?.aviso == .llego, "torcido hacia arriba: avisa hacia dónde, y al volver sigue")
let sube = graba(pan) { t in (0, 20 * t) }
revisa(sube.last?.aviso == .seFue, "la persona hace otra cosa: la guía se va sola")
let contra = graba(pan) { t in (-pan.grados * t / 3, 0) }
revisa(contra.last?.aviso == .seFue, "al revés, también")
let lenta = graba(pan) { t in (pan.grados * 0.1 * t, 0) }
revisa(!lenta.contains { $0.aviso != .bien }, "ir lento no se regaña")
let q = R.recorrido(.init(rumbo: .quieto, parte: 0), vista: vista, zoom: 1)
revisa(graba(q) { t in (0.5 * sin(t * 9), 0.5 * cos(t * 7)) }.last?.aviso == .llego, "quieto con pulso de mano: listo a los 4 s")
let movida = graba(q) { t in (t > 1 && t < 2 ? q.margen * 1.6 : 0, 0) }
revisa(movida.contains { $0.aviso == .torcido } && movida.last?.aviso == .llego, "quieto y se movió: avisa y vuelve")
var pasada = R.Marcha(); pasada.aviso = .llego
revisa(R.marchar(pasada, pan, derecha: pan.grados * 2, arriba: 9, velocidad: 50, t: 4.5).aviso == .llego, "ya llegó: no se desdice")
revisa(R.dura < MomentsReglas.segundos, "el recorrido cabe en un Moment")
let pasos: [Double] = (0 ... 40).map { R.ritmo(Double($0) / 10) }
let sube1: Bool = zip(pasos, pasos.dropFirst()).allSatisfy { $0 <= $1 }
revisa(cerca(pasos[0], 0) && cerca(pasos[40], 1) && cerca(pasos[20], 0.5) && sube1, "el punto arranca y llega suave, sin volver atrás")

// 6) En la pantalla
for rb in R.Rumbo.allCases {
    let c = R.camino(rb)
    let centro = T.Punto(x: 0.5, y: 0.5)
    var cabe = true
    for p in [c.de, c.a] {
        let adentro: Bool = p.x >= 0.15 && p.x <= 0.85 && p.y >= 0.3 && p.y <= 0.75
        if !adentro || p.distancia(centro) <= 0.15 { cabe = false }
    }
    revisa(cabe, "\(rb): el camino se ve entero y no tapa el centro")
    let m = R.Movimiento(rumbo: rb, parte: 0.4)
    for av in [nil, .bien, .rapido, .torcido, .llego] as [R.Aviso?] {
        let e = R.etiqueta(m, av)
        revisa(!e.isEmpty && e.count <= T.maxLetras && e == e.uppercased(), "«\(e)» cabe")
    }
    revisa(R.voz(m, nil).hasPrefix("Guía de movimiento: ") && R.voz(m, .bien).isEmpty && !R.voz(m, .llego).isEmpty, "\(rb): VoiceOver lo dice al salir y al llegar")
}

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
