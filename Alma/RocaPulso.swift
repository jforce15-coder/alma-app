import Foundation

// UNA SOLA ROCA (Juan, 16-nov y 26-nov-2026, Hub #1067): «el pulse de la roca es súper importante: siempre tiene que hacerlo
// y no tiene que tener ningún conflicto con las animaciones de alrededor». La cuenta pura (sin pantalla, sin iOS), para
// probarla sola (Pruebas/RocaPulso). Todos los números son los de la roca de la web: salen de ds/tokens/roca.json (Hub) por
// Alma/RocaTokens.swift. Un ciclo con la curva (1 − cos) / 2; quieta se encoge, en llamada respira hacia afuera, y con la
// voz la gelatina de la web (Juan, 26-nov-2026, A): un rebote suelto con un bamboleo corto en cada golpe de voz.
enum RocaPulso {
    /// Un ciclo de respiración (s): el mismo PULSE de la web.
    static let periodo: Double = RocaTokens.ciclo

    /// 0 → 1 → 0 en cada ciclo. `t` es el reloj (segundos); nunca devuelve algo fuera de 0…1.
    static func fase(_ t: Double) -> Double {
        guard t.isFinite else { return 0 }
        var x = t.truncatingRemainder(dividingBy: periodo) / periodo
        if x < 0 { x += 1 }
        return (1 - cos(2 * Double.pi * x)) / 2
    }

    /// La respiración de la piedra (escala). Quieta: se encoge (RocaTokens.quieta). En llamada: crece (RocaTokens.llamada).
    /// Con «reducir movimiento», quieta en 1.
    static func respira(_ t: Double, enLlamada: Bool, quieto: Bool) -> Double {
        if quieto { return 1 }
        let p = fase(t)
        return enLlamada ? 1 + RocaTokens.llamada * p : 1 + RocaTokens.quieta * p
    }

    /// El nivel de la voz (Alma, Claudio o la tuya) llevado a 0…1: un nivel inválido (NaN, negativo) cuenta como silencio,
    /// así la roca nunca se queda congelada.
    static func nivel(_ n: Double) -> Double { n.isFinite ? min(1, max(0, n)) : 0 }

    /// Cuánto puede crecer con la voz como mucho (el tope de la gelatina, 20 %).
    static func voz(_ n: Double) -> Double { 1 + RocaTokens.Gelatina.tope * nivel(n) }

    /// El brillo del halo (0…1): respira con la piedra (en fase) y sube con la voz. Es su propia capa (no comparte transform).
    /// Con «reducir movimiento», fijo (RocaTokens.haloReducir).
    static func halo(_ t: Double, nivel n: Double, quieto: Bool) -> Double {
        if quieto { return RocaTokens.haloReducir }
        let r = RocaTokens.haloRespira, base = RocaTokens.haloReposo * (r.min + (r.max - r.min) * fase(t))
        return min(1, base + 0.45 * nivel(n))
    }

    /// Escala total que se ve sin la gelatina (para revisar que nunca se achica de más ni crece sin voz).
    static func total(_ t: Double, nivel n: Double, enLlamada: Bool, quieto: Bool) -> Double {
        respira(t, enLlamada: enLlamada, quieto: quieto) * voz(n)
    }

    /// La gelatina de la voz (la misma cuenta que jStep de js/sa-nav.js): `v` es el tamaño extra (resorte poco amortiguado que
    /// sigue la envolvente de la voz) y `w` la deformación (el bamboleo) que se dispara en cada pico o subida brusca, en el
    /// ángulo `angulo`. Es una clase: la vista la guarda una vez y la avanza en cada cuadro sin redibujar de más.
    final class Gelatina {
        private(set) var env = 0.0, lenta = 0.0, v = 0.0, vv = 0.0, w = 0.0, wv = 0.0, angulo = 0.0
        private var ultimo = 0.0, pico = -1e9
        /// Para las pruebas: el azar del bamboleo (lado y ángulo) se puede fijar.
        var azar: () -> Double = { Double.random(in: 0..<1) }

        func reiniciar() { env = 0; lenta = 0; v = 0; vv = 0; w = 0; wv = 0; ultimo = 0 }

        /// Avanza a `t` (segundos) con el nivel de la voz (0…1). Un reloj o un nivel inválido no la rompen.
        func paso(_ t: Double, nivel n: Double) {
            let G = RocaTokens.Gelatina.self
            guard t.isFinite else { return }
            let lv = RocaPulso.nivel(n)
            let dt = ultimo > 0 ? min(0.05, max(0, t - ultimo)) : 0.016; ultimo = t
            let antes = env
            env += (lv - env) * (lv > env ? G.sube : G.baja)               // sube rápido, baja suave
            lenta += (lv - lenta) * G.lenta
            if lv - lenta > G.pico && (t - pico) * 1000 > G.picoMs {         // pico: golpe de rebote + bamboleo
                let g = min(1, lv - lenta); pico = t
                vv += G.golpe * g; wv += (azar() < 0.5 ? -1 : 1) * G.golpeBamboleo * g; angulo = azar() * Double.pi
            }
            wv += (env - antes) * G.estira                                  // las subidas también estiran
            let wn = 2 * Double.pi / G.resorte, k = wn * wn, c = 2 * G.amortiguacion * wn
            vv += (-k * (v - env * G.envolvente) - c * vv) * dt; v += vv * dt
            let wn2 = 2 * Double.pi / G.bamboleo, k2 = wn2 * wn2, c2 = 2 * G.bamboleoAmortiguacion * wn2
            wv += (-k2 * w - c2 * wv) * dt; w += wv * dt
            if v > G.tope { v = G.tope; if vv > 0 { vv *= G.reboteTope } }
            if v < G.piso { v = G.piso; if vv < 0 { vv *= G.rebotePiso } }  // nunca más chica que su tamaño en reposo
            w = min(G.bamboleoMax, max(-G.bamboleoMax, w))
            if ![env, lenta, v, vv, w, wv].allSatisfy({ $0.isFinite }) { reiniciar() }
        }
    }
}
