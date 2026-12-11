import Foundation

/// Calibración del estabilizador con el nivelador (Juan, 11-dic-2026: «el botón roca es el nivelador: aparece una línea y la
/// roca se balancea sobre ella como en un subibaja… el usuario mueve el teléfono hasta que la roca queda en equilibrio,
/// toca Aceptar y se guarda la calibración sola»). Lógica pura, sin iOS: se prueba sola en Pruebas/Nivelador. La pantalla
/// está en Nivelador.swift (paso «Nivel fino» de Calibrar; el resto del flujo está en CentroReglas.swift).
///   · Qué mide: la inclinación del iPhone por su gravedad (CoreMotion, en g). Es la medida fiable que hay: la actitud del
///     DJI Osmo Mobile 3 (04·05) se lee con la regla de una sola fuente (hackathon_sciencespo_2026) y en ese marco el «yaw»
///     dice vertical u horizontal, así que no sirve de nivel. El estabilizador solo se compara contra el iPhone al aceptar.
///   · roll = cuánto gira la pantalla sobre sí misma respecto del lado más cercano (vertical u horizontal), en grados:
///     positivo = el lado derecho de la pantalla quedó más abajo. pitch = cuánto se echa hacia atrás (+) o adelante (−).
///   · Nivelado = el roll suavizado dentro de ±`umbral` (1°), quieto (casi sin girar ni sacudirse) durante `quietoTras`.
///     Sale con histéresis (`umbral` × `salida`) para que no parpadee justo en el borde.
///   · Lo que se guarda (Calibracion): el roll y el pitch del iPhone al aceptar, cuánto hay que restarle al pitch y al roll
///     del estabilizador para que su cero sea el nivel de verdad (solo si su lectura queda cerca: más de `correccionMax` es
///     otro marco y no se guarda), y el ruido del acelerómetro quieto (lo que el Sport automático descuenta).
///   · Es una calibración de la app: no le manda nada al estabilizador. La orden pública de autocalibración (04·08,
///     dji-firmware-tools, de un Phantom 3 / Spark) va aparte como candidata de la segunda vuelta, sin probar en un OM3.
enum Nivelador {
    static let umbral = 1.0          // grados: la línea está derecha dentro de ±1°
    static let salida = 1.5          // × umbral: deja de estar nivelado pasado 1,5°
    static let quietoTras = 1.0      // segundos nivelado y quieto antes de decir «nivelado»
    static let suave = 0.15          // segundos del promedio (filtro de paso bajo del ángulo)
    static let giroMax = 3.0         // grados por segundo: más que esto, todavía se está moviendo
    static let sacudidaMax = 0.05    // g del acelerómetro sin gravedad: más que esto, no está quieto
    static let pitchMax = 40.0       // grados: más echado (casi acostado), el horizonte no se puede medir
    static let correccionMax = 15.0  // grados: lo más que se corrige el cero del estabilizador
    static let ruidoMax = 0.05       // g: lo más que el Sport descuenta (nunca tapa un movimiento de verdad: Sport sale en 0,12)

    // MARK: - Lo que dibuja la pantalla (el subibaja)

    static let ganancia = 2.0        // la tabla se inclina el doble de lo que se inclina el teléfono (1° se nota)
    static let inclinaMax = 24.0     // grados en pantalla, como mucho
    static let rodarHasta = 8.0      // grados: desde aquí la roca ya llegó a la punta de la tabla

    struct Angulos: Equatable {
        var roll: Double
        var pitch: Double
        var lado: Int    // vueltas de 90° desde vertical: 0 vertical, 1 o −1 horizontal, 2 o −2 de cabeza
    }

    /// Los ángulos por la gravedad del iPhone (gx, gy, gz en g, como CMDeviceMotion.gravity). nil = casi acostado.
    static func angulos(gx: Double, gy: Double, gz: Double) -> Angulos? {
        let g: Double = 180 / Double.pi
        let plano = (gx * gx + gy * gy).squareRoot()
        guard plano > 0.05, [gx, gy, gz].allSatisfy({ $0.isFinite }) else { return nil }
        let pitch = atan2(-gz, plano) * g
        guard abs(pitch) <= pitchMax else { return nil }
        let a = atan2(gx, -gy) * g                 // 0 = vertical; + = el lado derecho de la pantalla abajo
        let lado = Int((a / 90).rounded())
        var r = a - Double(lado) * 90
        if r > 45 { r -= 90 } else if r <= -45 { r += 90 }
        return Angulos(roll: r, pitch: pitch, lado: lado)
    }

    /// Cuánto se inclina la tabla en pantalla (grados, + = baja a la derecha, como rotationEffect).
    static func inclinacion(_ roll: Double) -> Double { max(-inclinaMax, min(inclinaMax, roll * ganancia)) }

    /// Dónde está la roca sobre la tabla: −1 (punta izquierda) … 0 (al medio, en equilibrio) … 1 (punta derecha). Rueda
    /// hacia el lado que quedó abajo.
    static func posicion(_ roll: Double) -> Double { max(-1, min(1, roll / rodarHasta)) }

    // MARK: - El medidor

    enum Estado: Equatable {
        case acostado            // casi plano: no hay horizonte
        case inclinado           // fuera de ±1° o moviéndose
        case casi                // dentro de ±1° y quieto, contando
        case nivelado
    }

    struct Medidor {
        private(set) var roll: Double?
        private(set) var pitch: Double?
        private(set) var lado = 0
        private(set) var estado: Estado = .acostado
        private(set) var ruido = 0.0
        private var ultimo: Double?
        private var desde: Double?
        private var suma = 0.0
        private var n = 0

        var nivelado: Bool { estado == .nivelado }

        /// Cuánto lleva quieto y nivelado (0…1); 1 = nivelado.
        func progreso(t: Double) -> Double {
            if estado == .nivelado { return 1 }
            guard let d = desde else { return 0 }
            return max(0, min(1, (t - d) / Nivelador.quietoTras))
        }

        /// Cada lectura de CoreMotion: la gravedad y la aceleración sin gravedad (en g). Devuelve true justo al nivelarse.
        mutating func medir(gx: Double, gy: Double, gz: Double, sacudida: Double, t: Double) -> Bool {
            guard let a = Nivelador.angulos(gx: gx, gy: gy, gz: gz) else {
                roll = nil; pitch = nil; ultimo = nil; reiniciar(); estado = .acostado
                return false
            }
            let dt: Double = ultimo.map { max(0, min(1, t - $0)) } ?? 0
            ultimo = t
            // Si giró de lado (vertical ↔ horizontal), se empieza de nuevo: sin promedio viejo y sin nivelado.
            if a.lado != lado { lado = a.lado; roll = nil; pitch = nil; estado = .inclinado; reiniciar() }
            let antes = roll
            let k: Double = antes == nil || dt <= 0 ? 1 : min(1, dt / Nivelador.suave)
            let r = (antes ?? a.roll) + k * (a.roll - (antes ?? a.roll))
            roll = r
            pitch = (pitch.map { $0 + k * (a.pitch - $0) }) ?? a.pitch
            var giro = 0.0
            if let b = antes, dt > 0 { giro = abs(r - b) / dt }
            let quieto = giro <= Nivelador.giroMax && sacudida.isFinite && sacudida <= Nivelador.sacudidaMax
            if estado == .nivelado {
                if abs(r) > Nivelador.umbral * Nivelador.salida { estado = .inclinado; reiniciar() }
                return false
            }
            guard abs(r) <= Nivelador.umbral, quieto else { estado = .inclinado; reiniciar(); return false }
            let d0 = desde ?? t
            desde = d0
            suma += max(0, sacudida); n += 1
            guard t - d0 >= Nivelador.quietoTras else { estado = .casi; return false }
            estado = .nivelado
            ruido = n > 0 ? suma / Double(n) : 0
            desde = nil
            return true
        }

        private mutating func reiniciar() { desde = nil; suma = 0; n = 0 }
    }

    // MARK: - La calibración guardada

    struct Calibracion: Codable, Equatable {
        var roll: Double          // el iPhone al aceptar (dentro de ±1°)
        var pitch: Double         // cuánto estaba echado el iPhone
        var lado: Int
        var estabPitch: Double?   // lo que se le resta al pitch del estabilizador (nil = no se pudo comparar)
        var estabRoll: Double?    // lo que se le resta a su roll
        var ruido: Double         // g del acelerómetro quieto
        var fecha: Double         // segundos desde 1970
        // De «Calibrar» (CentroReglas.swift, Juan 11-dic-2026). Opcionales: una calibración vieja se sigue leyendo.
        var rollAjuste: Double? = nil    // grados de roll que Alma giró en el nivel fino (se repiten al conectar, tras centrar)
        var signoRumbo: Double? = nil    // cómo responde la pantalla a un yaw + (lo midió el barrido)
        var signoAltura: Double? = nil   // cómo responde a un pitch +
    }

    /// Al tocar «Aceptar»: solo con el medidor nivelado. El estabilizador se compara contra el iPhone: su pitch y su roll
    /// cuando el iPhone está a nivel son su error de cero (dji-firmware-tools: el cero es «paralelo a la tierra»). El pitch
    /// solo si el iPhone estaba derecho (±`pitchDerecho`); cada eje solo si su error es razonable (≤ `correccionMax`).
    static let pitchDerecho = 5.0
    static func calibrar(_ m: Medidor, estabilizador e: Estab.Actitud?, fecha: Double) -> Calibracion? {
        guard m.nivelado, let r = m.roll, let p = m.pitch else { return nil }
        var c = Calibracion(roll: r, pitch: p, lado: m.lado, estabPitch: nil, estabRoll: nil, ruido: min(ruidoMax, m.ruido), fecha: fecha)
        if let e {
            let dp = e.pitch - p, dr = e.roll - r
            if abs(p) <= pitchDerecho, dp.isFinite, abs(dp) <= correccionMax { c.estabPitch = dp }
            if dr.isFinite, abs(dr) <= correccionMax { c.estabRoll = dr }
        }
        return c
    }

    /// La actitud del estabilizador desde el cero calibrado (sin calibración, la misma). El yaw no se toca: en este marco
    /// dice vertical u horizontal (Estab.horizontal) y no tiene un «nivel».
    static func corregida(_ a: Estab.Actitud, _ c: Calibracion?) -> Estab.Actitud {
        guard let c else { return a }
        var x = a
        x.pitch -= c.estabPitch ?? 0
        x.roll -= c.estabRoll ?? 0
        return x
    }

    /// El movimiento que mira el Sport automático, sin el ruido que el acelerómetro marca quieto.
    static func sinRuido(_ g: Double, _ c: Calibracion?) -> Double {
        guard g.isFinite else { return 0 }
        return max(0, g - min(ruidoMax, max(0, c?.ruido ?? 0)))
    }

    static func codificar(_ c: Calibracion) -> Data? { try? JSONEncoder().encode(c) }
    static func leer(_ d: Data?) -> Calibracion? {
        guard let d, let c = try? JSONDecoder().decode(Calibracion.self, from: d),
              [c.roll, c.pitch, c.ruido, c.fecha].allSatisfy({ $0.isFinite }) else { return nil }
        return c
    }

    // MARK: - Lo que dice la pantalla

    static func grados(_ v: Double) -> String {
        String(format: "%.1f°", abs(v)).replacingOccurrences(of: ".", with: ",")
    }

    /// El consejo de abajo: hacia dónde girarlo, o que ya está.
    static func consejo(_ m: Medidor) -> String {
        switch m.estado {
        case .acostado: return "Levanta el teléfono: acostado no hay horizonte."
        case .nivelado: return "Nivelado. Toca Aceptar."
        case .casi: return "Así. Quieto un momento…"
        case .inclinado:
            guard let r = m.roll else { return "" }
            if abs(r) <= umbral { return "Casi: déjalo quieto." }
            return (r > 0 ? "Gíralo un poco a la izquierda · " : "Gíralo un poco a la derecha · ") + grados(r)
        }
    }

    /// El resumen de la calibración guardada (Wearables → Estabilizador).
    static func resumen(_ c: Calibracion?) -> String {
        guard let c else { return "Sin calibrar" }
        var t = "iPhone a " + grados(c.roll) + " del nivel"
        if let p = c.estabPitch { t += " · estabilizador " + (p >= 0 ? "+" : "−") + grados(p) + " de pitch" }
        if let r = c.estabRoll { t += " · " + (r >= 0 ? "+" : "−") + grados(r) + " de roll" }
        if c.estabPitch == nil && c.estabRoll == nil { t += " · sin el estabilizador" }
        if let a = c.rollAjuste, abs(a) >= 0.25 { t += " · nivel fino " + (a >= 0 ? "+" : "−") + grados(a) }
        return t
    }
}
