import Foundation

/// Alma te sigue, fase 1 (Juan, 11-dic-2026; Hub specs/2026-12-11-alma-te-sigue). Lógica pura, sin iOS: se prueba sola en
/// Pruebas/Seguimiento. La cámara y Vision están en CamaraSeguimiento.swift; el motor que lo junta todo, en AlmaTeSigue.swift.
///   · Siempre que el estabilizador está conectado y Alma a la vista (Juan, 11-dic-2026: no solo en llamada), la cámara
///     frontal en modo mínimo ve dónde está la persona de enfrente (un recuadro, solo números en memoria; ningún cuadro se
///     guarda ni sale del teléfono). El iconito de la cámara es el interruptor «Seguirme» (un toque apaga el seguimiento y la
///     cámara; otro lo prende; se recuerda). Con la app al fondo iOS no deja la cámara: se pausa.
///   · El Control vuelve el error del recuadro respecto al medio de la imagen en velocidad de giro (04·0C): zona muerta (entra
///     pasados `zonaEntra` grados y se calma bajo `zonaSale`), límite de velocidad y suavizado. Usa los signos que midió la
///     calibración (cómo responde la pantalla a un yaw + y a un pitch +) y, si un eje va al revés, lo aprende solo.
///   · Sport del seguimiento (como el de Mimo, pero decidido por la app): si el sujeto se mueve rápido sube la ganancia y el
///     límite; al calmarse vuelve. Con histéresis, para que no salte de ida y vuelta.
///   · Si pierde a la persona, se queda quieto; pasados `devolverTras` segundos el control del centro del usuario (CentroReglas)
///     vuelve a mandar y lo lleva a su centro.
///   · La Cabeza de Alma (CabezaAlmaReglas.swift) se suma: el seguimiento no la corrige y su velocidad va por delante.
enum Seguimiento {
    // MARK: - La cámara (modo mínimo)

    static let fps = 12.0               // cuadros por segundo de la cámara
    static let detectarCada = 6         // cuadros: buscar a la persona de nuevo (2 veces por segundo); entre medio, el rastreador
    static let confianzaMin = 0.3       // el rastreador de Vision por debajo de esto: se perdió

    // MARK: - El control

    static let zonaEntra = 5.0          // grados del sujeto fuera del medio: empieza a girar
    static let zonaSale = 2.0           // grados: ya está al medio, deja de girar (no tiembla en el borde)
    static let kNormal = 1.6            // grados por segundo por cada grado de error
    static let kSport = 3.2
    static let velMaxNormal = 40.0      // grados por segundo como mucho
    static let velMaxSport = 120.0
    static let suave = 0.45             // qué parte de la velocidad nueva entra en cada paso (suavizado)
    static let sportEntra = 30.0        // grados por segundo del sujeto: pasa a Sport…
    static let sportEntraTras = 0.4     // …si dura esto
    static let sportSale = 12.0         // grados por segundo: se calmó…
    static let sportSaleTras = 2.0      // …si dura esto
    static let perderTras = 0.5         // segundos sin recuadro: se queda quieto
    static let devolverTras = 3.0       // segundos perdido: vuelve el control del centro del usuario
    static let cada = 0.1               // segundos entre órdenes como mucho (10 por segundo)
    static let reenviar = 0.3           // segundos: mientras gira, la orden se repite aunque no cambie
    static let cambioMin = 0.5          // grados por segundo: un cambio más chico no se manda
    static let aprenderGiro = 8.0       // grados girados en un sentido para juzgar si el eje va al revés…
    static let aprenderPeor = 4.0       // …y el error empeoró al menos esto: ese eje va al revés

    // MARK: - El recuadro de la persona

    /// Normalizado 0…1 con el origen abajo a la izquierda (como lo da Vision), en la imagen derecha y en espejo: como te ves
    /// en la pantalla con la cámara frontal.
    struct Recuadro: Equatable {
        var x: Double
        var y: Double
        var ancho: Double
        var alto: Double

        var centroX: Double { x + ancho / 2 }
        var centroY: Double { y + alto / 2 }
        var area: Double { max(0, ancho) * max(0, alto) }
        var valido: Bool { [x, y, ancho, alto].allSatisfy { $0.isFinite } && ancho > 0 && alto > 0 && ancho <= 1.5 && alto <= 1.5 }
    }

    /// Cuánto se encima un recuadro con otro (0…1).
    static func iou(_ a: Recuadro, _ b: Recuadro) -> Double {
        guard a.valido, b.valido else { return 0 }
        let w = min(a.x + a.ancho, b.x + b.ancho) - max(a.x, b.x)
        let h = min(a.y + a.alto, b.y + b.alto) - max(a.y, b.y)
        guard w > 0, h > 0 else { return 0 }
        let i = w * h
        return i / (a.area + b.area - i)
    }

    /// La primera vez: la persona más grande y más al medio (la de enfrente). Después: la que más se parece a la de antes;
    /// si ninguna se le parece, nil (se sigue con el rastreador, no se salta a otra persona).
    static func elegir(_ candidatos: [Recuadro], anterior: Recuadro?) -> Recuadro? {
        let c = candidatos.filter { $0.valido }
        guard !c.isEmpty else { return nil }
        if let a = anterior, a.valido {
            let mejor = c.max { iou($0, a) < iou($1, a) }!
            if iou(mejor, a) >= 0.1 { return mejor }
            let cerca = c.min { dist($0, a) < dist($1, a) }!
            return dist(cerca, a) <= 0.25 ? cerca : nil
        }
        func puntaje(_ r: Recuadro) -> Double {
            let d = ((r.centroX - 0.5) * (r.centroX - 0.5) + (r.centroY - 0.5) * (r.centroY - 0.5)).squareRoot()
            return r.area * (1 - min(0.9, d / 0.7))
        }
        return c.max { puntaje($0) < puntaje($1) }
    }

    static func dist(_ a: Recuadro, _ b: Recuadro) -> Double {
        let dx = a.centroX - b.centroX, dy = a.centroY - b.centroY
        return (dx * dx + dy * dy).squareRoot()
    }

    // MARK: - La orientación y el campo de la cámara

    /// Cómo está el teléfono (los nombres de UIDeviceOrientation).
    enum Lado: Equatable { case vertical, verticalAlReves, horizontalIzquierda, horizontalDerecha }

    /// El número de CGImagePropertyOrientation para la cámara frontal (el de la muestra de Apple «Tracking the User's Face in
    /// Real Time»): Vision ve la imagen derecha y en espejo, como en la pantalla.
    static func orientacion(_ l: Lado) -> UInt32 {
        switch l {
        case .vertical: return 5              // leftMirrored
        case .verticalAlReves: return 7       // rightMirrored
        case .horizontalIzquierda: return 4   // downMirrored
        case .horizontalDerecha: return 2     // upMirrored
        }
    }

    /// Los grados que ve la imagen derecha (ancho, alto). `fovSensor` es el campo horizontal del sensor (videoFieldOfView, el
    /// lado largo); `largo` y `corto`, los pixeles del sensor. En vertical, el ancho de la imagen es el lado corto del sensor.
    static func campo(fovSensor: Double, largo: Double, corto: Double, vertical: Bool) -> (ancho: Double, alto: Double) {
        let f = fovSensor.isFinite && fovSensor > 20 && fovSensor < 150 ? fovSensor : 60
        let p = largo.isFinite && corto.isFinite && largo > 0 && corto > 0 ? min(largo, corto) / max(largo, corto) : 0.75
        let otro = 2 * atan(tan(f / 2 * Double.pi / 180) * p) * 180 / Double.pi
        return vertical ? (otro, f) : (f, otro)
    }

    /// Cuánto le falta a la pantalla para mirar al sujeto, en grados: rumbo (+ = hacia la izquierda visto desde arriba, el
    /// sentido del rumbo de CoreMotion que usa CentroReglas) y altura (+ = hacia arriba). En la imagen en espejo, el sujeto a
    /// la derecha está a la izquierda de la cámara.
    static func error(_ r: Recuadro, campo: (ancho: Double, alto: Double)) -> (rumbo: Double, altura: Double) {
        ((r.centroX - 0.5) * campo.ancho, (r.centroY - 0.5) * campo.alto)
    }

    // MARK: - Lo que se suma (la Cabeza de Alma)

    /// Un movimiento que se suma al seguimiento: dónde está (grados) y a qué velocidad va (grados por segundo), en el marco
    /// de la pantalla (rumbo y altura).
    struct Extra: Equatable {
        var altura = 0.0
        var rumbo = 0.0
        var velAltura = 0.0
        var velRumbo = 0.0
        static let nada = Extra()
    }

    // MARK: - El control

    /// Una orden de velocidad para el estabilizador (04·0C): grados por segundo de yaw y de pitch.
    struct Orden: Equatable {
        var yaw: Double
        var pitch: Double
    }

    struct Control {
        var signoRumbo = 1.0     // cómo responde el rumbo de la pantalla a un yaw + (lo midió la calibración)
        var signoAltura = 1.0    // cómo responde la altura a un pitch +
        private(set) var sport = false
        private(set) var visto = -100.0          // la última vez que vio a la persona
        private(set) var corrigiendo = false
        private(set) var velRumbo = 0.0          // grados por segundo del seguimiento (sin la cabeza), suavizados
        private(set) var velAltura = 0.0
        private(set) var velSujeto = 0.0         // grados por segundo del sujeto en el mundo, suavizados
        private(set) var vueltas = 0             // cuántas veces aprendió que un eje iba al revés
        private var ultPaso: Double?
        private var ultOrden = -100.0
        private var mandado = Orden(yaw: 0, pitch: 0)
        private var errAntes: (t: Double, rumbo: Double, altura: Double)?
        private var rapidoDesde: Double?
        private var calmoDesde: Double?
        private var tramoR: (err0: Double, giro: Double, sentido: Double)?
        private var tramoA: (err0: Double, giro: Double, sentido: Double)?

        init(signoRumbo: Double = 1, signoAltura: Double = 1) {
            self.signoRumbo = signoRumbo < 0 ? -1 : 1
            self.signoAltura = signoAltura < 0 ? -1 : 1
        }

        /// ¿Tiene a la persona? (la vio hace menos de `perderTras`)
        func conSujeto(_ t: Double) -> Bool { t - visto <= Seguimiento.perderTras }
        /// ¿Sigue a alguien? Mientras sí, el control del centro del usuario espera; perdido más de `devolverTras`, vuelve.
        func siguiendo(_ t: Double) -> Bool { t - visto <= Seguimiento.devolverTras }

        /// Cada paso (unas 10 veces por segundo): el recuadro de ahora (nil si no hay), los grados que ve la imagen, lo que
        /// suma la cabeza y el reloj. Devuelve la orden que toca mandar o nil.
        mutating func paso(_ r: Recuadro?, campo: (ancho: Double, alto: Double), cabeza: Extra = .nada, t: Double) -> Orden? {
            guard t.isFinite else { return nil }
            let dt = ultPaso.map { min(0.5, max(0, t - $0)) } ?? 0
            ultPaso = t
            var objR = 0.0, objA = 0.0
            if let r, r.valido {
                visto = t
                let e = Seguimiento.error(r, campo: campo)
                // La cabeza ya movió la pantalla: el sujeto se ve corrido justo eso. Lo que falta es el error más la cabeza.
                let eR = e.rumbo + cabeza.rumbo, eA = e.altura + cabeza.altura
                medirSujeto(e, t: t)
                let m = (eR * eR + eA * eA).squareRoot()
                if corrigiendo { if m < Seguimiento.zonaSale { corrigiendo = false } }
                else if m > Seguimiento.zonaEntra { corrigiendo = true }
                if corrigiendo {
                    let k = sport ? Seguimiento.kSport : Seguimiento.kNormal
                    let tope = sport ? Seguimiento.velMaxSport : Seguimiento.velMaxNormal
                    objR = k * eR; objA = k * eA
                    let largo = (objR * objR + objA * objA).squareRoot()
                    if largo > tope { objR *= tope / largo; objA *= tope / largo }
                }
                aprender(eR: eR, eA: eA, dt: dt)
            } else {
                errAntes = nil
                tramoR = nil; tramoA = nil
                if conSujeto(t) { objR = velRumbo * 0.5; objA = velAltura * 0.5 }   // un cuadro sin recuadro: frena, no para en seco
                else { corrigiendo = false }
                if !siguiendo(t) { sport = false; rapidoDesde = nil; calmoDesde = nil; velSujeto = 0 }
            }
            velRumbo += (objR - velRumbo) * Seguimiento.suave
            velAltura += (objA - velAltura) * Seguimiento.suave
            if objR == 0, abs(velRumbo) < 0.3 { velRumbo = 0 }
            if objA == 0, abs(velAltura) < 0.3 { velAltura = 0 }
            if ![velRumbo, velAltura].allSatisfy({ $0.isFinite }) { velRumbo = 0; velAltura = 0 }

            let vr = velRumbo + (cabeza.velRumbo.isFinite ? cabeza.velRumbo : 0)
            let va = velAltura + (cabeza.velAltura.isFinite ? cabeza.velAltura : 0)
            let o = Orden(yaw: redondo(vr * signoRumbo), pitch: redondo(va * signoAltura))
            guard t - ultOrden >= Seguimiento.cada - 0.02 else { return nil }   // el reloj del motor tiembla un poco
            let cambio = abs(o.yaw - mandado.yaw) >= Seguimiento.cambioMin || abs(o.pitch - mandado.pitch) >= Seguimiento.cambioMin
            let quieto = o.yaw == 0 && o.pitch == 0
            let paraYa = quieto && (mandado.yaw != 0 || mandado.pitch != 0)
            let repetir = !quieto && t - ultOrden >= Seguimiento.reenviar - 1e-9
            guard cambio || paraYa || repetir else { return nil }
            ultOrden = t
            mandado = o
            return o
        }

        /// Parar ya (al colgar, al apagar la cámara): la orden de quieto si se estaba moviendo.
        mutating func parar() -> Orden? {
            velRumbo = 0; velAltura = 0; corrigiendo = false; visto = -100; sport = false
            rapidoDesde = nil; calmoDesde = nil; errAntes = nil; tramoR = nil; tramoA = nil; ultPaso = nil
            guard mandado.yaw != 0 || mandado.pitch != 0 else { return nil }
            mandado = Orden(yaw: 0, pitch: 0)
            return mandado
        }

        private func redondo(_ v: Double) -> Double { (v * 10).rounded() / 10 }

        /// La velocidad del sujeto en el mundo: lo que se corrió en la imagen más lo que giró la pantalla. Y el Sport.
        private mutating func medirSujeto(_ e: (rumbo: Double, altura: Double), t: Double) {
            defer { errAntes = (t, e.rumbo, e.altura) }
            guard let a = errAntes, t - a.t > 0.02, t - a.t < 0.6 else { return }
            let dt = t - a.t
            let wr = (e.rumbo - a.rumbo) / dt + velRumbo, wa = (e.altura - a.altura) / dt + velAltura
            let v = (wr * wr + wa * wa).squareRoot()
            guard v.isFinite else { return }
            velSujeto += (v - velSujeto) * 0.35
            if !sport {
                if velSujeto > Seguimiento.sportEntra {
                    if rapidoDesde == nil { rapidoDesde = t }
                    if let d = rapidoDesde, t - d >= Seguimiento.sportEntraTras { sport = true; rapidoDesde = nil; calmoDesde = nil }
                } else { rapidoDesde = nil }
            } else {
                if velSujeto < Seguimiento.sportSale {
                    if calmoDesde == nil { calmoDesde = t }
                    if let d = calmoDesde, t - d >= Seguimiento.sportSaleTras { sport = false; calmoDesde = nil; rapidoDesde = nil }
                } else { calmoDesde = nil }
            }
        }

        /// Si girando en un sentido el error empeoró en vez de bajar, ese eje va al revés: se da vuelta el signo.
        private mutating func aprender(eR: Double, eA: Double, dt: Double) {
            var tr = tramoR, ta = tramoA
            if Control.alReves(&tr, err: eR, vel: velRumbo, dt: dt, activo: corrigiendo) { signoRumbo = -signoRumbo; vueltas += 1; velRumbo = 0 }
            if Control.alReves(&ta, err: eA, vel: velAltura, dt: dt, activo: corrigiendo) { signoAltura = -signoAltura; vueltas += 1; velAltura = 0 }
            tramoR = tr; tramoA = ta
        }

        /// Un eje: suma lo girado en un mismo sentido; pasados `aprenderGiro` grados, ¿el error empeoró? (true = va al revés)
        private static func alReves(_ tr: inout (err0: Double, giro: Double, sentido: Double)?, err: Double, vel: Double, dt: Double,
                                    activo: Bool) -> Bool {
            guard activo, abs(vel) > 2, dt > 0 else { tr = nil; return false }
            let s: Double = vel > 0 ? 1 : -1
            var x = tr ?? (abs(err), 0, s)
            if x.sentido != s { x = (abs(err), 0, s) }
            x.giro += abs(vel) * dt
            guard x.giro >= Seguimiento.aprenderGiro else { tr = x; return false }
            tr = nil
            return abs(err) > x.err0 + Seguimiento.aprenderPeor
        }
    }

    // MARK: - Cuándo se enciende

    struct Condiciones: Equatable {
        var conectado = false          // el estabilizador
        var interruptor = true         // «Seguirme» (el iconito de la cámara y Wearables → Estabilizador)
        var alFrente = false           // Alma a la vista (iOS no deja la cámara con la app al fondo)
        var bajoConsumo = false
        var calor = 0                  // ProcessInfo.thermalState: 0 normal, 1 tibio, 2 serio, 3 crítico
        var permiso: Bool? = nil       // nil = todavía no se preguntó
        var pantallas = false          // Calibrar o «Definir mi centro» abiertos (ellos mueven el estabilizador)
    }

    /// Por qué no se enciende (para la nota y la pantalla); nil = se enciende.
    static func porQueNo(_ c: Condiciones) -> String? {
        if !c.interruptor { return "«Seguirme» está apagado" }
        if !c.conectado { return "el estabilizador no está conectado" }
        if !c.alFrente { return "Alma no está a la vista (iOS apaga la cámara)" }
        if c.bajoConsumo { return "Modo de bajo consumo" }
        if c.calor >= 2 { return "el teléfono está caliente" }
        if c.permiso == false { return "sin permiso de cámara" }
        if c.pantallas { return "Calibrar o «Definir mi centro» abierto" }
        return nil
    }

    static func encender(_ c: Condiciones) -> Bool { porQueNo(c) == nil }

    // MARK: - La medida (para saber cuánto gasta)

    /// Cuenta cuadros y milisegundos de Vision; cada `cada` segundos da un texto para «Lo último».
    struct Medida {
        static let cada = 30.0
        private var desde: Double?
        private var cuadros = 0
        private var ms = 0.0

        mutating func cuadro(t: Double, ms m: Double) -> String? {
            guard t.isFinite else { return nil }
            if desde == nil || t < desde! { desde = t; cuadros = 0; ms = 0 }
            cuadros += 1
            if m.isFinite, m >= 0 { ms += m }
            let d = t - desde!
            guard d >= Medida.cada else { return nil }
            let txt = String(format: "Seguimiento: %.0f cuadros/s, Vision %.0f ms por cuadro.", Double(cuadros) / d, ms / Double(max(1, cuadros)))
            desde = t; cuadros = 0; ms = 0
            return txt
        }
    }
}
