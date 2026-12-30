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

    /// El brillo del borde de Alma expandida (Decisión 227 del Hub), sin la voz: respira con la piedra, en fase con su halo,
    /// igual que la web (js/alma-expandida.js: .84 + .32 · J.p, con J.p el pulso de sa-nav). Antes respiraba con su propio
    /// ciclo de 4,6 s y se desfasaba del halo. Con «reducir movimiento», fijo en 1 (la web: RM → 1).
    static func borde(_ t: Double, quieto: Bool) -> Double { quieto ? 1 : 0.84 + 0.32 * fase(t) }

    /// El brillo del halo (0…1): respira con la piedra (en fase) y sube con la voz. Es su propia capa (no comparte transform).
    /// Con «reducir movimiento», fijo (RocaTokens.haloReducir).
    static func halo(_ t: Double, nivel n: Double, quieto: Bool) -> Double {
        if quieto { return RocaTokens.haloReducir }
        let r = RocaTokens.haloRespira, base = RocaTokens.haloReposo * (r.min + (r.max - r.min) * fase(t))
        return min(1, base + 0.45 * nivel(n))
    }

    /// UNA SOLA CARA (Juan, 17-dic-2026): el parpadeo de los ojos de la roca, la misma cuenta que rocaCaraPose de la web
    /// (js/sa-nav.js): cada RocaTokens.Ojos.parpadeo s se cierran un momento (dura s) hasta Ojos.cierra del ojo. Devuelve
    /// cuánto están cerrados (0 = abiertos). Con «Reducir movimiento» o un reloj inválido, abiertos y quietos.
    static func parpadeo(_ t: Double, quieto: Bool) -> Double {
        let O = RocaTokens.Ojos.self
        guard !quieto, t.isFinite, O.parpadeo > 0, O.dura > 0 else { return 0 }
        var ph = (t + O.parpadeo / 2).truncatingRemainder(dividingBy: O.parpadeo)
        if ph < 0 { ph += O.parpadeo }
        return ph < O.dura ? O.cierra * sin(Double.pi * ph / O.dura) : 0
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

// EL BRILLO INTERNO (Juan, 4-dic-2026: «el glow interno del botón roca está muy fuerte… un poquito más blanco, pero siempre
// con un tono anaranjado» y «nunca los glow internos van a ser adicionales: siempre el del botón roca, el oficial»). Uno solo
// (RocaAlma.brilloInterno), blanco cálido con tono melocotón y su fuerza (RocaTokens.luz*). Una expresión no le suma otra
// luz: lo tiñe de su color (RocaAlma luzColor) y, al terminar, vuelve a su color de reposo con un fundido. La cuenta pura,
// gemela de rocaBrilloMezcla de la web (js/sa-nav.js).
enum RocaBrillo {
    /// Un color (0xRRGGBB) mezclado hacia `hacia` en k (0…1). Sin `hacia`, o con k 0 o inválido, el mismo.
    static func mezcla(_ base: UInt32, hacia: UInt32?, _ k: Double) -> UInt32 {
        guard let c = hacia, k.isFinite, k > 0 else { return base }
        let f = min(1, k)
        var r: UInt32 = 0
        for s: UInt32 in [16, 8, 0] {
            let a = Double((base >> s) & 0xFF), b = Double((c >> s) & 0xFF)
            r |= UInt32(max(0, min(255, (a + (b - a) * f).rounded()))) << s
        }
        return r
    }

    /// Los 6 colores del brillo (los 3 del núcleo y los 3 del tinte) teñidos hacia `color` en `tine`; el núcleo, solo
    /// RocaTokens.luzTineNucleo de eso. Sin color, los de reposo exactos.
    static func colores(_ color: UInt32?, tine: Double = 1) -> [UInt32] {
        let k = tine.isFinite ? max(0, min(1, tine)) : 0
        return RocaTokens.luzNucleo.map { mezcla($0, hacia: color, k * RocaTokens.luzTineNucleo) } + RocaTokens.luzTinte.map { mezcla($0, hacia: color, k) }
    }

    /// Cuánto va el fundido (0…1) `t` segundos después de un cambio: suave; con reducir movimiento (o sin cambio), ya.
    static func fundido(_ t: Double, quieto: Bool) -> Double {
        guard !quieto, t.isFinite, RocaTokens.luzFundido > 0 else { return 1 }
        let x = max(0, min(1, t / RocaTokens.luzFundido))
        return x * x * (3 - 2 * x)
    }

    /// El color del brillo a lo largo del tiempo: desde como estaba hasta el nuevo, con su fundido (sin saltos si cambia a mitad).
    struct Fundido {
        var desde: [UInt32] = RocaBrillo.colores(nil)
        var hasta: [UInt32] = RocaBrillo.colores(nil)
        var t0: Double = -.infinity
        func ahora(_ t: Double, quieto: Bool) -> [UInt32] {
            let e = RocaBrillo.fundido(t - t0, quieto: quieto)
            return zip(desde, hasta).map { RocaBrillo.mezcla($0.0, hacia: $0.1, e) }
        }
        /// Un color nuevo (nil = el de reposo) a partir de `t`.
        mutating func cambia(a color: UInt32?, t: Double, quieto: Bool) {
            desde = ahora(t, quieto: quieto); hasta = RocaBrillo.colores(color); t0 = t
        }
        /// Sin fundido (al aparecer la roca).
        mutating func fija(_ color: UInt32?) { desde = RocaBrillo.colores(color); hasta = desde; t0 = -.infinity }
    }
}
