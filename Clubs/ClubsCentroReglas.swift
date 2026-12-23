import Foundation

/// EL CENTRO DEL GRUPO PRIVADO (Juan, 16-dic-2026; banco v2): el círculo grande con el brillo y la reacción de la roca. En
/// silencio dice cuántas notas nuevas hay; mientras suena una, muestra a quien habla con su nombre (T4).
/// Se mueve con la cuenta de la roca del Núcleo común, nunca con otra (ni otra roca): el pulso de 3,6 s con (1 − cos) / 2 y
/// la respiración «quieta» de RocaPulso; con la voz, la gelatina de RocaPulso.Gelatina (rebote, golpe y bamboleo) y el halo y
/// la luz de la roca (las fórmulas de stoneRender que copió el banco: aL y aH suben con su resorte al empezar a sonar y bajan
/// al volver). La luz de adentro son los colores de RocaBrillo. Con «Reducir movimiento»: quieto, sin gelatina y halo fijo
/// 0,5 (RocaTokens.haloReducir), así nunca hay más de 3 destellos por segundo.
/// En silencio no corre ningún bucle: la vista anima la fase con la curva del pulso; con voz la avanza el único bucle de la
/// escena (ClubsMovimiento). Lógica pura: Pruebas/ClubsCentro.
enum ClubsCentroReglas {
    /// Lo que dice el centro en silencio: «1 nueva», «5 nuevas» o «Al día».
    static func etiqueta(nuevas: Int) -> String {
        if nuevas <= 0 { return "Al día" }
        return nuevas == 1 ? "1 nueva" : "\(nuevas) nuevas"
    }

    /// La fuerza de la luz de adentro: la de la roca (RocaTokens.luzFuerza) a la mitad, como LUZ_OP del banco.
    static let luzFuerza = 0.5 * RocaTokens.luzFuerza
    /// La luz y el halo de base (aL y aH de la roca): quieta y sonando.
    static let luzQuieta = 0.2, luzSonando = 0.5, haloQuieto = 0.5, haloSonando = 0.85
    /// Los resortes del paso de quieta a sonando: q (cuánto suena) al empezar y al volver; la luz y el halo de base al empezar
    /// (al volver usan el de q). [respuesta (s), amortiguación].
    static let resorteEntra = [0.5, 1.0], resorteSale = [0.8, 0.9], resorteBase = [0.74, 0.32]
    /// Media vuelta del pulso: la vista anima la fase de 0 a 1 y de vuelta con esta duración y la curva (1 − cos) / 2
    /// (cubic-bezier 0,37 · 0 · 0,63 · 1, la misma del banco).
    static let mediaRespiracion = RocaPulso.periodo / 2
    static let curva = (0.37, 0.0, 0.63, 1.0)

    /// Lo que la voz le hace al centro en un instante (lo saca el bucle de RocaPulso.Gelatina y de sus resortes).
    struct Voz: Equatable {
        /// El tamaño extra y el bamboleo de la gelatina, su envolvente y el ángulo del bamboleo.
        var v = 0.0, w = 0.0, env = 0.0, angulo = 0.0
        /// Cuánto suena (0 quieta … 1 sonando).
        var q = 0.0
        var luzBase = ClubsCentroReglas.luzQuieta
        var haloBase = ClubsCentroReglas.haloQuieto
    }

    /// La foto de la gelatina de la roca (la única cuenta de la voz) con sus resortes.
    static func voz(de G: RocaPulso.Gelatina, q: Double, luzBase: Double, haloBase: Double) -> Voz {
        Voz(v: G.v, w: G.w, env: G.env, angulo: G.angulo, q: limpia(q), luzBase: luzBase, haloBase: haloBase)
    }

    /// ¿Ya no se mueve nada por la voz? (el bucle se puede apagar).
    static func enReposo(_ G: RocaPulso.Gelatina, q: Double) -> Bool {
        q < 0.003 && abs(G.v) < 0.003 && abs(G.w) < 0.003 && G.env < 0.01
    }

    /// Lo que se pinta del centro.
    struct Cuadro: Equatable {
        /// El tamaño de todo el círculo (halo, anillo, disco y luz juntos: un solo objeto, como la roca).
        var escala: Double
        /// El bamboleo: se estira 1 + estira en `angulo` y se aplasta 1 − estira × aplasta.
        var estira: Double
        var angulo: Double
        /// La opacidad del halo y la de la luz de adentro (0…1).
        var halo: Double
        var luz: Double
    }

    /// Con «Reducir movimiento»: quieto, sin gelatina, halo fijo (RocaTokens.haloReducir) y la luz de reposo.
    static let reducido = Cuadro(escala: 1, estira: 0, angulo: 0, halo: RocaTokens.haloReducir, luz: luzQuieta * luzFuerza)

    /// Quieta, en la fase `p` (0…1) del pulso: la respiración «quieta» de la roca (RocaPulso.respira y RocaPulso.halo sin voz).
    static func quieta(fase p: Double, quieto: Bool) -> Cuadro {
        if quieto { return reducido }
        let p = limpia(p), r = RocaTokens.haloRespira
        return Cuadro(escala: 1 + RocaTokens.quieta * p, estira: 0, angulo: 0,
                      halo: RocaTokens.haloReposo * (r.min + (r.max - r.min) * p),
                      luz: (luzQuieta + 0.35 * p) * luzFuerza)
    }

    /// En la fase `p`, con lo que la voz le hace: entre la respiración quieta y la de la llamada (con la gelatina) según q,
    /// para que el paso de una a otra no salte.
    static func cuadro(fase p: Double, voz V: Voz, quieto: Bool) -> Cuadro {
        if quieto { return reducido }
        let p = limpia(p), q = limpia(V.q)
        let Q = quieta(fase: p, quieto: false)
        if q == 0 { return Q }
        let G = RocaTokens.Gelatina.self
        let bth = 0.55 * p + V.env * 0.7
        let s = 1 + RocaTokens.llamada * p + V.v
        let l = (V.luzBase + 0.3 * bth + V.v * G.luzVoz) * luzFuerza
        let h = V.haloBase * (0.72 + 0.3 * bth + V.v * G.haloVoz)
        return Cuadro(escala: Q.escala + (s - Q.escala) * q, estira: V.w * q, angulo: V.angulo,
                      halo: min(1, max(0, Q.halo + (h - Q.halo) * q)), luz: min(1, max(0, Q.luz + (l - Q.luz) * q)))
    }

    /// ¿Se ve tu Foto que habla en el centro? (Hub specs/2026-12-17-foto-que-habla, T3.) Solo en una nota de solo voz (con
    /// video se ve lo grabado) y solo si la nota es tuya: tu foto se mueve únicamente con lo que tú grabaste, nunca la de otro
    /// (R-01). Lo demás muestra la cara de siempre.
    static func hablaMiFoto(soloVoz: Bool, esMia: Bool) -> Bool { soloVoz && esMia }

    /// Un número de 0 a 1 (lo inválido cuenta como 0).
    static func limpia(_ x: Double) -> Double { x.isFinite ? min(1, max(0, x)) : 0 }
}
