import Foundation

/// La fuente de objetos de la Guía de camino 3D: de dónde sale lo gris que se ve alrededor (carros, camiones, personas,
/// bicis). La escena 3D solo dibuja la lista que le da la fuente: no sabe si viene del mapa o de una cámara.
///   · FuenteSimulada (hoy): carros por los carriles en su sentido, que se siguen y frenan en el rojo; bicis por las
///     ciclovías; personas solo por las aceras y los pasos de cebra (cruzan con su verde). Todo sale del mapa real
///     (MapaOSM.swift).
///   · FuenteCamara (pronto): la cámara del teléfono con un detector (Vision o un modelo en el teléfono) da cajas por
///     cuadro; con la altura y el ángulo de la cámara cada caja se baja al suelo (x a tu derecha, y adelante) y un
///     seguidor simple le pone id y velocidad entre cuadros. Devuelve la MISMA lista; la escena no cambia.
/// Lógica pura, sin pantalla, para probarla sola (Pruebas/GuiaCamino).

/// Algo visto alrededor tuyo, RELATIVO a ti.
struct ObjetoVisto: Equatable {
    enum Tipo: String, Equatable { case carro, camion, persona, bici }
    var id: Int
    var tipo: Tipo
    /// Metros a tu derecha y adelante.
    var x: Double
    var y: Double
    /// Hacia dónde va (rad), relativo a tu rumbo: 0 = hacia donde vas tú.
    var rumbo: Double
    /// m/s.
    var velocidad: Double
    var largo: Double
    /// 0…1 (la simulación siempre 1; la cámara, lo que diga el detector).
    var confianza: Double
    /// Solo para animar (pasos de una persona, pedales de una bici).
    var fase: Double
}

/// Tú en el mapa local: dónde (m), hacia dónde (rad, 0 = este, contra reloj), qué tan rápido y en qué pista vas, si vas en
/// una (para que los carros de tu carril te respeten).
struct YoEnMapa: Equatable {
    var x: Double
    var y: Double
    var rumbo: Double
    var v: Double
    var pista: Int?
    var u: Double
    var largo: Double
}

/// El contrato de cualquier fuente.
protocol FuenteObjetos: AnyObject {
    var nombre: String { get }
    /// false mientras no puede dar nada (la cámara sin permiso o sin detector).
    var lista: Bool { get }
    /// Avanza `dt` segundos (la simulación se mueve; la cámara no lo necesita).
    func avanzar(dt: Double, t: Double, yo: YoEnMapa?)
    /// Lo que hay alrededor de `yo` en el segundo `t`, relativo a `yo`, a menos de `radio` metros.
    func objetos(yo: YoEnMapa, t: Double, radio: Double) -> [ObjetoVisto]
}

/// Pronto: la cámara. Hoy no da nada (`lista` = false) y la pantalla dice «Cámara · pronto».
/// Para conectarla: AVCaptureSession (cámara trasera) → VNCoreMLRequest con un detector (personas, carros, bicis,
/// camiones) → cada caja al suelo con la altura y la inclinación del teléfono → un seguidor (id y velocidad entre
/// cuadros) → `objetos` devuelve esa lista. La escena 3D no cambia.
final class FuenteCamara: FuenteObjetos {
    var nombre: String { "Cámara" }
    var lista: Bool { false }
    func avanzar(dt: Double, t: Double, yo: YoEnMapa?) {}
    func objetos(yo: YoEnMapa, t: Double, radio: Double) -> [ObjetoVisto] { [] }
}

/// La simulación desde el mapa real.
final class FuenteSimulada: FuenteObjetos {
    struct Agente: Equatable {
        var id: Int
        var pista: Int
        var u: Double
        var v: Double
        var v0: Double
        var tipo: ObjetoVisto.Tipo
        var largo: Double
        var fase: Double
    }

    let mapa: MapaLocal
    private(set) var agentes: [Agente] = []
    /// Los agentes de cada pista (índices en `agentes`).
    private var porPista: [[Int]] = []

    var nombre: String { "Simulación" }
    var lista: Bool { true }

    /// Topes para que vaya fluido en el teléfono.
    static let maximo: [ObjetoVisto.Tipo: Int] = [.carro: 160, .camion: 30, .persona: 320, .bici: 50]

    init(mapa: MapaLocal, semilla: UInt64 = 42) {
        self.mapa = mapa
        var azar = Azar(semilla)
        var cuenta: [ObjetoVisto.Tipo: Int] = [:]
        porPista = Array(repeating: [], count: mapa.pistas.count)
        for (pi, p) in mapa.pistas.enumerated() {
            let principal = mapa.calles[p.calle].principal
            let cada: Double
            switch p.tipo {
            case .auto: cada = principal ? 30 : 55
            case .bici: cada = 70
            case .peaton: cada = principal ? 16 : 26
            }
            let n = Int((p.largo / cada).rounded(.down))
            guard n > 0 else { continue }
            for k in 0..<n {
                var tipo: ObjetoVisto.Tipo
                switch p.tipo {
                case .auto: tipo = principal && azar.siguiente() < 0.2 ? .camion : .carro
                case .bici: tipo = .bici
                case .peaton: tipo = .persona
                }
                if cuenta[tipo, default: 0] >= FuenteSimulada.maximo[tipo, default: 0] {
                    if tipo == .camion { tipo = .carro } else { continue }
                    if cuenta[tipo, default: 0] >= FuenteSimulada.maximo[tipo, default: 0] { continue }
                }
                cuenta[tipo, default: 0] += 1
                let u = p.largo * (Double(k) + azar.siguiente() * 0.6) / Double(n)
                let v0: Double
                switch tipo {
                case .persona: v0 = 1.1 + azar.siguiente() * 0.5
                case .bici: v0 = 4 + azar.siguiente() * 1.8
                case .carro: v0 = p.maxMs * (0.7 + azar.siguiente() * 0.35)
                case .camion: v0 = p.maxMs * (0.7 + azar.siguiente() * 0.35) * 0.85
                }
                let largo: Double = tipo == .camion ? 12 : (tipo == .carro ? 4.6 : (tipo == .bici ? 1.8 : 0.6))
                porPista[pi].append(agentes.count)
                agentes.append(Agente(id: agentes.count, pista: pi, u: u, v: v0 * 0.6, v0: v0, tipo: tipo, largo: largo, fase: azar.siguiente() * 6.28))
            }
        }
    }

    /// Calienta el tráfico para que no arranque todo alineado.
    func calentar(segundos: Double = 20, desde t0: Double = 0) {
        var t = t0
        while t < t0 + segundos { t += 0.1; avanzar(dt: 0.1, t: t, yo: nil) }
    }

    func avanzar(dt: Double, t: Double, yo: YoEnMapa?) {
        guard dt > 0, dt.isFinite else { return }
        let d = min(dt, 0.1)
        var mudanzas: [(Int, Int)] = []   // (agente, pista nueva)
        for (pi, lista) in porPista.enumerated() where !lista.isEmpty {
            let p = mapa.pistas[pi]
            // De adelante hacia atrás: cada uno ve al de adelante (y a ti, si vas en esta pista).
            let orden = lista.sorted { agentes[$0].u > agentes[$1].u }
            var lider: (u: Double, v: Double, largo: Double)?
            var yoPend: (u: Double, v: Double, largo: Double)? = nil
            if let y = yo, y.pista == pi { yoPend = (y.u, y.v, y.largo) }
            for i in orden {
                var a = agentes[i]
                if let y = yoPend, y.u > a.u { lider = y; yoPend = nil }
                if p.tipo == .peaton {
                    var vObj = a.v0
                    for q in p.paradas {
                        let dist = q.u - a.u
                        if dist > 0, dist < 1.2, Semaforo.luz(mapa.cruces[q.cruce], grupo: q.grupo, t: t) != .verde { vObj = 0; break }
                    }
                    a.v += (vObj - a.v) * min(1, d * 4)
                    a.fase += a.v * d * 2.4
                } else {
                    a.v = FuenteSimulada.idm(a, lider: lider, paradas: p.paradas, cruces: mapa.cruces, t: t, dt: d)
                    a.fase += a.v * d * (a.tipo == .bici ? 1.6 : 1)
                }
                a.u += a.v * d
                if a.u > p.largo {
                    // Sigue por la pista que continúa (o vuelve a entrar por el principio de la suya).
                    if !p.siguientes.isEmpty {
                        mudanzas.append((i, p.siguientes[(a.id + Int(t)) % p.siguientes.count]))
                        a.u -= p.largo
                    } else {
                        a.u = 0
                    }
                }
                agentes[i] = a
                lider = (a.u, a.v, a.largo)
            }
        }
        for (i, nueva) in mudanzas {
            let vieja = agentes[i].pista
            porPista[vieja].removeAll { $0 == i }
            porPista[nueva].append(i)
            agentes[i].pista = nueva
            agentes[i].u = min(agentes[i].u, mapa.pistas[nueva].largo)
        }
    }

    /// El conductor inteligente (IDM) simplificado: acelera hasta su velocidad y frena por el de adelante y por el rojo
    /// (o el ámbar si alcanza a parar).
    static func idm(_ a: Agente, lider: (u: Double, v: Double, largo: Double)?, paradas: [Pista.Parada], cruces: [Cruce], t: Double, dt: Double) -> Double {
        var gap = Double.infinity, dv = 0.0
        if let l = lider { gap = l.u - a.u - (l.largo + a.largo) / 2; dv = a.v - l.v }
        for q in paradas {
            let dist = q.u - a.u - a.largo / 2
            guard dist > -0.5, dist < 90 else { continue }
            let luz = Semaforo.luz(cruces[q.cruce], grupo: q.grupo, t: t)
            if luz == .rojo || (luz == .ambar && dist > a.v * a.v / 6), dist < gap { gap = max(0, dist); dv = a.v }
            break
        }
        let amax = a.tipo == .camion ? 1.0 : 1.6, b = 2.5, s0 = 2.2, T = 1.3
        let sEst = s0 + max(0, a.v * T + a.v * dv / (2 * (amax * b).squareRoot()))
        let ratio = a.v / max(0.1, a.v0)
        var acc = amax * (1 - ratio * ratio * ratio * ratio - pow(sEst / max(0.1, gap), 2))
        acc = max(-8, acc)
        var v = max(0, a.v + acc * dt)
        if gap < 0.3 { v = 0 }
        return v
    }

    func objetos(yo: YoEnMapa, t: Double, radio: Double = 260) -> [ObjetoVisto] {
        var out: [ObjetoVisto] = []
        let r2 = radio * radio
        for a in agentes {
            let p = mapa.pistas[a.pista], pose = p.pose(a.u)
            let dx = pose.p.x - yo.x, dy = pose.p.y - yo.y
            let d2 = dx * dx + dy * dy
            guard d2 < r2 else { continue }
            // Nada encima de ti.
            if d2 < pow((yo.largo + a.largo) / 2 + 0.4, 2) { continue }
            let r = FuenteSimulada.relativo(P2(dx, dy), rumbo: yo.rumbo)
            out.append(ObjetoVisto(id: a.id, tipo: a.tipo, x: r.x, y: r.y, rumbo: pose.rumbo - yo.rumbo,
                                   velocidad: a.v, largo: a.largo, confianza: 1, fase: a.fase))
        }
        return out
    }

    /// Un desplazamiento del mapa (este, norte) visto desde quien va con `rumbo`: x a su derecha, y adelante.
    static func relativo(_ d: P2, rumbo: Double) -> P2 {
        let c = cos(rumbo), s = sin(rumbo)
        return P2(d.x * s - d.y * c, d.x * c + d.y * s)
    }

    /// Lo contrario: de (derecha, adelante) a (este, norte).
    static func absoluto(_ r: P2, rumbo: Double) -> P2 {
        let c = cos(rumbo), s = sin(rumbo)
        return P2(r.x * s + r.y * c, -r.x * c + r.y * s)
    }

    /// Dónde está cada agente en el mapa (para las pruebas).
    func lugar(_ a: Agente) -> P2 { mapa.pistas[a.pista].pose(a.u).p }
}

/// Números al azar con semilla (la misma simulación cada vez).
struct Azar {
    private var s: UInt64
    init(_ semilla: UInt64) { s = semilla &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func siguiente() -> Double {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
