import Foundation

/// La Cabeza de Alma (Juan, 11-dic-2026; Hub specs/2026-12-11-alma-te-sigue): «mientras Alma habla, el estabilizador es una
/// extensión de los movimientos del botón roca, como su cabeza: muy leve, sin exagerar, un tilt cuando habla, siempre volviendo
/// al centro y siguiendo fijo al sujeto». Lógica pura, sin iOS: se prueba sola en Pruebas/CabezaAlma.
///   · Es la misma gelatina de la roca (RocaPulso.Gelatina, los números de RocaTokens) con el mismo nivel de voz de VozNativa:
///     cuando la roca rebota, la pantalla se inclina hacia arriba hasta `alturaMax` grados; cuando la roca se bambolea, la
///     pantalla se mece hasta `rumboMax` grados a los lados. Avanza en pasitos de 1/60 s, como la roca, para ir a su ritmo
///     aunque el motor la pida 10 veces por segundo.
///   · Solo mientras habla Alma (no con tu voz). Al callar, la gelatina se calma sola y a los `soltarTras` segundos la cabeza
///     vuelve a 0 sí o sí.
///   · Devuelve un Seguimiento.Extra (dónde está y a qué velocidad va) que el Control del seguimiento suma sin corregirlo.
enum CabezaAlma {
    static let alturaMax = 2.5          // grados hacia arriba como mucho (el tilt)
    static let rumboMax = 1.0           // grados a cada lado como mucho (el bamboleo)
    static let paso = 1.0 / 60          // segundos de cada pasito de la gelatina (la roca dibuja a 60 cuadros)
    static let soltarTras = 1.5         // segundos callada: la cabeza vuelve a 0 sí o sí
    static let velMax = 30.0            // grados por segundo como mucho (nunca un tirón)
    static let saltoMax = 0.5           // segundos: un hueco más largo que esto empieza de nuevo (no se pone al día de golpe)

    final class Cabeza {
        private let gelatina = RocaPulso.Gelatina()
        private var reloj: Double?          // hasta dónde avanzó la gelatina
        private var ultimo: Double?         // el último paso del motor
        private var callada: Double?
        private(set) var pose = Seguimiento.Extra.nada

        init(azar: (() -> Double)? = nil) { if let a = azar { gelatina.azar = a } }

        /// Cada paso del motor: el reloj, el nivel de la voz (0…1) y si es Alma la que habla.
        func paso(_ t: Double, nivel: Double, habla: Bool) -> Seguimiento.Extra {
            guard t.isFinite else { return pose }
            let n = habla ? RocaPulso.nivel(nivel) : 0
            if habla { callada = nil } else if callada == nil { callada = t }
            if let r = reloj, t - r > CabezaAlma.saltoMax || t < r { reloj = t - CabezaAlma.paso }
            var r = reloj ?? (t - CabezaAlma.paso)
            while r + CabezaAlma.paso <= t + 1e-9 {
                r += CabezaAlma.paso
                gelatina.paso(r, nivel: n)
            }
            reloj = r
            var altura = max(0, gelatina.v) / RocaTokens.Gelatina.tope * CabezaAlma.alturaMax
            var rumbo = gelatina.w / RocaTokens.Gelatina.bamboleoMax * CabezaAlma.rumboMax
            if let c = callada, t - c >= CabezaAlma.soltarTras { gelatina.reiniciar(); altura = 0; rumbo = 0 }
            altura = min(CabezaAlma.alturaMax, max(0, altura.isFinite ? altura : 0))
            rumbo = min(CabezaAlma.rumboMax, max(-CabezaAlma.rumboMax, rumbo.isFinite ? rumbo : 0))
            var nueva = Seguimiento.Extra(altura: altura, rumbo: rumbo)
            if let u = ultimo, t - u > 1e-3, t - u <= CabezaAlma.saltoMax {
                let dt = t - u
                nueva.velAltura = min(CabezaAlma.velMax, max(-CabezaAlma.velMax, (altura - pose.altura) / dt))
                nueva.velRumbo = min(CabezaAlma.velMax, max(-CabezaAlma.velMax, (rumbo - pose.rumbo) / dt))
            }
            ultimo = t
            pose = nueva
            return nueva
        }

        /// Al colgar o apagar: la cabeza en 0 y la gelatina quieta.
        func reiniciar() {
            gelatina.reiniciar(); reloj = nil; ultimo = nil; callada = nil; pose = .nada
        }
    }
}
