import Foundation

/// Nivel parejo en la llamada (Hub #1160 y #1161; Juan, 2-dic-2026: «El ajuste que habíamos hecho para el audio … no lo
/// percibo en Alma en llamada. Debemos aplicarlo»). Lógica pura, con sus pruebas en Pruebas/NivelLlamada. Lo que toca iOS:
/// VozNativa.sonar (todo lo que suena con la voz de ElevenLabs en la llamada pasa por aquí antes del parlante).
/// · Es la misma nivelación de la voz gratis (VozPocketReglas.nivelar, 25-nov-2026, la que Juan oyó con Claudio): una ganancia
///   lenta por bloques de 10 ms, sin limitador ni compresor, que corrige parte de la diferencia (entre −4 y +6 dB) y nunca deja
///   un pico sobre 0,9; tras una pausa arranca con el nivel de lo que viene, así el cambio cae en el silencio.
/// · Lo único distinto es el nivel al que lleva la voz: la voz gratis va a −26,5 dB; la de ElevenLabs llega a su propio nivel
///   (no se midió aquí: su audio nunca se usa como entrada). Por eso el objetivo es el nivel de fondo de la misma llamada (lo
///   que va sonando, seguido muy despacio): la voz no baja ni sube de volumen en general; solo se emparejan la oración fuerte
///   y la suave, y el arranque y el final de cada una.
/// · Solo la voz de ElevenLabs (el agente): la voz local ya viene nivelada (VozPocket) y su tecleo y su «ajá» son bajitos a
///   propósito (nivelarlos los subiría).
/// · El «tono alegre» (Hub #1094, 27-nov-2026) vive en el agente (etiquetas [cheerful], [warmly], [friendly], [happy] del
///   modelo eleven_v3): la app no lo toca.
enum NivelLlamadaReglas {

    /// El estado de una llamada: el de la nivelación de la voz gratis y el nivel de fondo de la voz de esta llamada (dB).
    struct Estado {
        var pulido = VozPocketReglas.Pulido()
        var fondo: Float? = nil
    }

    /// El nivel de fondo sigue a la voz muy despacio (`tauFondo` s de voz) y queda entre `fondoMin` y `fondoMax`.
    static let tauFondo: Float = 6
    static let fondoMin: Float = -36, fondoMax: Float = -14

    /// ¿Se nivela este audio? Solo la voz de ElevenLabs (sin voz local) y si el Hub no la apagó (ficha `nivel_llamada: false`).
    static func aplica(conVozLocal: Bool, encendido: Bool) -> Bool { encendido && !conVozLocal }

    /// Lo que dice la ficha del Hub: nil o cualquier otra cosa = encendido (de fábrica); false = apagado (por si suena mal).
    static func encendido(_ ficha: [String: Any]?) -> Bool { (ficha?["nivel_llamada"] as? Bool) ?? true }

    /// Un trozo de la voz (muestras de −1 a 1) → el mismo trozo nivelado. El estado sigue de un trozo al siguiente.
    static func nivelar(_ a: [Float], _ e: inout Estado, hz: Int) -> [Float] {
        guard !a.isEmpty, hz > 0 else { return a }
        let B = max(1, hz / 100), nb = (a.count + B - 1) / B
        let umbral = 20 * log10(VozPocketReglas.rmsSilencio)
        let paso = 1 - exp(-0.01 / tauFondo)
        for k in 0..<nb {
            let s = k * B, f = min(a.count, s + B)
            var m: Float = 0
            for j in s..<f { m += a[j] * a[j] }
            let L = 10 * log10(m / Float(f - s) + 1e-12)
            guard L >= umbral else { continue }   // el silencio no mueve el fondo
            if let x = e.fondo { e.fondo = x + (L - x) * paso } else { e.fondo = L }
        }
        guard let fondo = e.fondo else { return a }   // todavía nada de voz: tal cual
        let objetivo = min(fondoMax, max(fondoMin, fondo))
        return VozPocketReglas.nivelar(a, &e.pulido, hz: hz, objetivo: objetivo)
    }

    /// Lo mismo con el audio como llega de ElevenLabs: PCM de 16 bits, little endian, un canal.
    static func nivelarPCM16(_ d: Data, _ e: inout Estado, hz: Int) -> Data {
        let n = d.count / 2
        guard n > 0 else { return d }
        var a = [Float](repeating: 0, count: n)
        d.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
            for i in 0..<n {
                let v = UInt16(r[2 * i]) | (UInt16(r[2 * i + 1]) << 8)
                a[i] = Float(Int16(bitPattern: v)) / 32768
            }
        }
        let b = nivelar(a, &e, hz: hz)
        var out = Data(count: n * 2)
        out.withUnsafeMutableBytes { (w: UnsafeMutableRawBufferPointer) in
            for i in 0..<n {
                let v = UInt16(bitPattern: Int16(max(-32768, min(32767, (b[i] * 32768).rounded()))))
                w[2 * i] = UInt8(v & 0xff); w[2 * i + 1] = UInt8(v >> 8)
            }
        }
        return out
    }
}
