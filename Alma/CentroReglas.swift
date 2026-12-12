import Foundation

/// El centro del usuario y la calibración guiada del estabilizador (Juan, 11-dic-2026, corrección del nivelador). Lógica pura,
/// sin iOS: se prueba sola en Pruebas/Centro. Las pantallas están en Nivelador.swift (CalibrarVista y CentroVista) y el
/// Servicio del estabilizador (EstabilizadorServicio.swift) lo aplica mientras Alma está abierta.
///   · Calibrar imita en pasos el proceso de nivelación de la app de DJI (fuentes públicas: la guía de «Gimbal Auto
///     Calibration» y el «ajuste horizontal» fino): Prepáralo (quieto en una superficie plana) → Calibrando (el estabilizador
///     mira hacia todos lados mientras sube la barra) → Nivel fino (la roca es el nivelador) → Tu centro. El barrido lo hace
///     Alma con la orden de ángulo probada (04·14, relativa y suave) y de paso aprende hacia qué lado responde la pantalla a
///     cada eje (`aprender`). La autocalibración de DJI (04·08) solo se manda cuando la segunda prueba de Juan la confirme
///     (`Estab.autocalibracionProbada`).
///   · El centro del usuario: hacia dónde mira la pantalla (Postura: rumbo y altura de la normal de la pantalla, en el marco
///     de CoreMotion con la z hacia arriba). El usuario la apunta hacia él y toca «Este es mi centro»; desde ahí el Control
///     corrige la deriva con 04·14 relativo: zona muerta (entra pasados `entra` grados, se calma bajo `sale`), nunca más
///     rápido que `velMax`, y espera `pausaMano` si alguien lo mueve con la mano.
///   · Doble presión del gatillo = nuevo centro donde estaba mirando. El estabilizador, solo, vuelve a SU centro de fábrica:
///     por eso se guarda la postura de los últimos `buferSeg` (Bufer) y se toma la de justo antes de la primera presión.
///     Mientras no se sepa qué bit de 04·57 es el gatillo (`Estab.mapaBotones`), la doble presión se reconoce por el salto
///     brusco del recentrado de fábrica (Salto); con el bit, por `Estab.Toques.primero`.
///   · No hay una orden pública conocida de modo Lock (04·4C modo 0/1: las fuentes no coinciden), así que el control es del
///     lado de la app.
enum Centro {
    static let entra = 4.0          // grados: más lejos que esto del centro, Alma corrige
    static let sale = 1.5           // grados: más cerca que esto, deja de corregir (no tiembla en el borde)
    static let velMax = 30.0        // grados por segundo: lo más rápido que Alma lo mueve
    static let cada = 0.3           // segundos entre una orden y la siguiente
    static let k = 0.7              // qué parte del error corrige cada orden (lejos); cerca (≤ `todoBajo`) va de una
    static let todoBajo = 3.0
    static let ordenMax = 45.0      // grados: lo más que pide una orden
    static let manoVel = 20.0       // grados por segundo sin que Alma lo mandara: lo está moviendo alguien
    static let pausaMano = 4.0      // segundos que Alma espera después de que lo mueven con la mano
    static let saltoVel = 60.0      // grados por segundo: el recentrado de fábrica es brusco (la mano casi nunca va así)
    static let saltoMin = 20.0      // grados: un salto más chico no es un recentrado
    static let saltoDura = 1.2      // segundos: un recentrado dura menos que esto
    static let antesDelSalto = 0.6  // segundos: el salto llega justo después del segundo toque; el primero fue ~0,5 s antes
    static let buferSeg = 2.0       // segundos de postura guardados (alcanza para la pausa entre los dos toques)
    static let frenteCerca = 10.0   // grados: el salto terminó en el centro de fábrica (si se conoce el frente)
    static let esperaFabrica = 0.8  // segundos: con el bit del gatillo, se deja terminar el salto de fábrica antes de corregir
    static let alturaMax = 75.0     // grados: con la pantalla casi al cielo o al suelo el rumbo no se puede medir
    static let pasoFlecha = 5.0     // grados de cada toque de las flechas de «Definir mi centro»

    // MARK: - La postura de la pantalla

    struct Postura: Equatable {
        var rumbo: Double    // grados, −180…180, en el marco de CoreMotion (cambia en cada arranque del sensor)
        var altura: Double   // grados sobre el horizonte hacia donde mira la pantalla
    }

    /// La postura con la tercera fila de CMAttitude.rotationMatrix (el eje z del iPhone, el que sale de la pantalla, en el
    /// marco de referencia con la z hacia arriba). nil = casi acostado o sin datos.
    static func postura(m31: Double, m32: Double, m33: Double) -> Postura? {
        guard [m31, m32, m33].allSatisfy({ $0.isFinite }) else { return nil }
        let g: Double = 180 / Double.pi
        let plano = (m31 * m31 + m32 * m32).squareRoot()
        let altura = atan2(m33, plano) * g
        guard plano > 1e-6, abs(altura) <= alturaMax else { return nil }
        return Postura(rumbo: atan2(m32, m31) * g, altura: altura)
    }

    /// a − b en grados, dando la vuelta por 360 (−180…180).
    static func dif(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 } else if d < -180 { d += 360 }
        return d
    }

    /// Cuánto le falta a `actual` para llegar a `centro`, por eje.
    static func error(_ centro: Postura, _ actual: Postura) -> (rumbo: Double, altura: Double) {
        (dif(centro.rumbo, actual.rumbo), centro.altura - actual.altura)
    }

    static func distancia(_ a: Postura, _ b: Postura) -> Double {
        let e = error(a, b)
        return (e.rumbo * e.rumbo + e.altura * e.altura).squareRoot()
    }

    // MARK: - El búfer de postura (~2 s)

    struct Bufer {
        private(set) var muestras: [(t: Double, p: Postura)] = []

        mutating func meter(_ p: Postura, t: Double) {
            if let u = muestras.last, t < u.t { muestras.removeAll() }   // el reloj volvió atrás: se empieza de nuevo
            muestras.append((t, p))
            while let f = muestras.first, f.t < t - Centro.buferSeg { muestras.removeFirst() }
        }

        /// La postura de justo antes de `t` (la última guardada en o antes de ese instante). Si `t` es un poco más viejo
        /// que lo guardado (≤ 0,3 s), la más vieja; más viejo que eso, nil (no se inventa).
        func antes(de t: Double) -> Postura? {
            guard let f = muestras.first else { return nil }
            if t < f.t { return f.t - t <= 0.3 ? f.p : nil }
            return muestras.last(where: { $0.t <= t })?.p
        }

        mutating func vaciar() { muestras.removeAll() }
    }

    // MARK: - El salto del recentrado de fábrica (la doble presión sin el bit)

    struct Salto {
        private var ultima: (t: Double, p: Postura)?
        private var desde: Double?
        private var de: Postura?

        /// Cada muestra de postura. `nuestro` = Alma mandó un giro que todavía se está haciendo (eso no es un salto).
        /// `frente` = el centro de fábrica, si se conoce. Devuelve el instante en que empezó el salto cuando termina y fue
        /// un recentrado: brusco (> `saltoVel`), grande (> `saltoMin`), corto (< `saltoDura`) y, si se sabe, hacia el frente.
        mutating func medir(_ p: Postura, t: Double, nuestro: Bool, frente: Postura?) -> Double? {
            defer { ultima = (t, p) }
            guard let u = ultima, t > u.t else { return nil }
            if nuestro { desde = nil; de = nil; return nil }
            let vel = Centro.distancia(p, u.p) / max(0.01, t - u.t)
            if desde == nil {
                if vel > Centro.saltoVel { desde = u.t; de = u.p }
                return nil
            }
            guard let d0 = desde, let p0 = de else { return nil }
            if t - d0 > Centro.saltoDura + 0.4 { desde = nil; de = nil; return nil }   // demasiado largo: alguien lo mueve
            guard vel < 10 else { return nil }
            desde = nil; de = nil
            guard Centro.distancia(p, p0) > Centro.saltoMin, t - d0 <= Centro.saltoDura + 0.2 else { return nil }
            if let f = frente, Centro.distancia(p, f) > Centro.frenteCerca { return nil }
            return d0
        }
    }

    // MARK: - El control (zona muerta, límite de velocidad, signo que se aprende)

    /// Una orden para el estabilizador: grados de yaw y de pitch (04·14 relativo) y en cuánto tiempo hacerla.
    struct Orden: Equatable {
        var yaw: Double
        var pitch: Double
        var tiempo: Double
    }

    struct Control {
        var signoRumbo = 1.0    // cómo responde el rumbo de la pantalla a un yaw + del estabilizador (lo dice el barrido)
        var signoAltura = 1.0   // cómo responde la altura a un pitch +
        private(set) var corrigiendo = false
        private(set) var pausaHasta = 0.0
        private(set) var ocupadoHasta = -100.0
        private var ultOrden = -100.0
        private var antes: (e: (rumbo: Double, altura: Double), orden: Orden)?
        private var peorRumbo = 0
        private var peorAltura = 0

        init(signoRumbo: Double = 1, signoAltura: Double = 1) {
            self.signoRumbo = signoRumbo < 0 ? -1 : 1
            self.signoAltura = signoAltura < 0 ? -1 : 1
        }

        /// ¿El movimiento de ahora es de una orden de Alma?
        func nuestro(_ t: Double) -> Bool { t < ocupadoHasta }

        /// Alma (o una pantalla) manda un giro que dura `tiempo`: mientras, nada de mano ni de salto.
        mutating func mandado(t: Double, tiempo: Double) {
            ocupadoHasta = max(ocupadoHasta, t + tiempo + 0.3)
            antes = nil
        }

        /// La velocidad del iPhone (grados por segundo). Sin orden de Alma y rápida: alguien lo mueve con la mano → espera.
        mutating func movimiento(_ vel: Double, t: Double) {
            guard vel.isFinite, !nuestro(t), vel > Centro.manoVel else { return }
            pausaHasta = max(pausaHasta, t + Centro.pausaMano)
            antes = nil
        }

        mutating func pausar(hasta t: Double) { pausaHasta = max(pausaHasta, t); antes = nil }

        /// Nuevo centro: corrige ya (sin esperar a la zona muerta ni a la mano).
        mutating func reanudar(desde t: Double = 0) {
            pausaHasta = t
            corrigiendo = true
            antes = nil
            peorRumbo = 0; peorAltura = 0
        }

        /// Cada muestra: la orden que toca o nil.
        mutating func paso(centro: Postura, actual: Postura, t: Double) -> Orden? {
            guard t >= pausaHasta, t >= ocupadoHasta, t - ultOrden >= Centro.cada else { return nil }
            let e = Centro.error(centro, actual)
            let m = (e.rumbo * e.rumbo + e.altura * e.altura).squareRoot()
            // ¿La orden anterior empeoró un eje? Dos veces seguidas = ese eje va al revés.
            if let a = antes {
                if abs(a.orden.yaw) > 0.5 {
                    if abs(e.rumbo) > abs(a.e.rumbo) + 0.25 * abs(a.orden.yaw) { peorRumbo += 1 } else { peorRumbo = 0 }
                    if peorRumbo >= 2 { signoRumbo = -signoRumbo; peorRumbo = 0 }
                }
                if abs(a.orden.pitch) > 0.5 {
                    if abs(e.altura) > abs(a.e.altura) + 0.25 * abs(a.orden.pitch) { peorAltura += 1 } else { peorAltura = 0 }
                    if peorAltura >= 2 { signoAltura = -signoAltura; peorAltura = 0 }
                }
            }
            if corrigiendo {
                if m < Centro.sale { corrigiendo = false; antes = nil; return nil }
            } else {
                guard m > Centro.entra else { antes = nil; return nil }
                corrigiendo = true
            }
            let f = m <= Centro.todoBajo ? 1 : Centro.k
            var dr = e.rumbo * f, da = e.altura * f
            let largo = (dr * dr + da * da).squareRoot()
            if largo > Centro.ordenMax { dr *= Centro.ordenMax / largo; da *= Centro.ordenMax / largo }
            let tiempo = max(Centro.cada, min(Centro.ordenMax, largo) / Centro.velMax)
            let o = Orden(yaw: dr * signoRumbo, pitch: da * signoAltura, tiempo: (tiempo * 10 - 1e-9).rounded(.up) / 10)
            ultOrden = t
            ocupadoHasta = t + o.tiempo + 0.15
            antes = (e, o)
            return o
        }
    }

    // MARK: - El barrido de «Calibrando»

    struct Movimiento: Equatable {
        var yaw: Double      // grados (04·14 relativo)
        var pitch: Double
        var que: String
    }

    /// Arriba, abajo, izquierda, derecha y vuelta al centro: el estabilizador mira hacia todos lados, suave.
    static let barrido: [Movimiento] = [
        Movimiento(yaw: 0, pitch: 30, que: "arriba"), Movimiento(yaw: 0, pitch: -30, que: "al centro"),
        Movimiento(yaw: 0, pitch: -30, que: "abajo"), Movimiento(yaw: 0, pitch: 30, que: "al centro"),
        Movimiento(yaw: -45, pitch: 0, que: "a la izquierda"), Movimiento(yaw: 45, pitch: 0, que: "al centro"),
        Movimiento(yaw: 45, pitch: 0, que: "a la derecha"), Movimiento(yaw: -45, pitch: 0, que: "al centro"),
    ]
    static let giroBarrido = 1.0    // segundos de cada giro
    static let tramo = 1.4          // segundos entre órdenes (el giro y un momento quieto para medir)
    static let finBarrido = 1.5     // segundos después de «Centrar» al terminar

    static var duracionBarrido: Double { Double(barrido.count) * tramo + finBarrido }

    /// Cuánto del barrido va (0…1).
    static func progreso(_ transcurrido: Double) -> Double {
        max(0, min(1, transcurrido / duracionBarrido))
    }

    /// El signo de un eje por lo que se mandó y lo que midió el iPhone: +1 o −1; nil si la pantalla casi no se movió
    /// (menos de un tercio de lo pedido: no respondió o se midió mal).
    static func aprender(mandado: Double, medido: Double) -> Double? {
        guard mandado.isFinite, medido.isFinite, abs(mandado) > 1, abs(medido) >= abs(mandado) / 3 else { return nil }
        return (mandado > 0) == (medido > 0) ? 1 : -1
    }

    // MARK: - El nivel fino (el giro de la pantalla sobre sí misma)

    /// Alma gira el roll de a medio grado (04·14 relativo con roll) hasta que la roca queda al medio, y aprende el lado:
    /// si una orden empeora, la siguiente va al revés. Si tres órdenes seguidas no mueven nada, el estabilizador no lo
    /// acepta: `sinEfecto` y quedan las flechas.
    struct Ajuste {
        static let medio = 0.5      // grados de cada orden
        static let listo = 0.4      // grados: así de cerca, no se toca más
        static let espera = 0.6     // segundos entre órdenes (para medir)
        static let sinEfectoTras = 3
        private(set) var signo = 1.0
        private(set) var total = 0.0      // grados de roll mandados (lo que se guarda y se repite al conectar)
        private(set) var sinEfecto = false
        private var errAntes: Double?
        private var iguales = 0
        private var ultimo = -100.0

        init() {}

        /// Cada lectura del roll del iPhone (Nivelador.angulos). Devuelve la orden de roll en grados, o nil.
        mutating func paso(roll: Double, t: Double) -> Double? {
            guard !sinEfecto, roll.isFinite, t - ultimo >= Ajuste.espera else { return nil }
            if let a = errAntes {
                if abs(roll) > a + 0.15 { signo = -signo; iguales = 0 }
                else if abs(abs(roll) - a) < 0.1 {
                    iguales += 1
                    if iguales >= Ajuste.sinEfectoTras { sinEfecto = true; return nil }
                } else { iguales = 0 }
            }
            guard abs(roll) > Ajuste.listo else { errAntes = nil; iguales = 0; return nil }
            let o = (roll > 0 ? -1.0 : 1.0) * Ajuste.medio * signo
            total += o
            errAntes = abs(roll)
            ultimo = t
            return o
        }

        /// Las flechas: el usuario gira a mano (cuenta en el total).
        mutating func manual(_ o: Double) { total += o; errAntes = nil; iguales = 0 }
    }

    // MARK: - Lo que se guarda

    struct Guardado: Codable, Equatable {
        var rumboDesdeFrente: Double?   // grados desde el centro de fábrica (nil = no se conocía el frente al guardarlo)
        var altura: Double
        var fecha: Double               // segundos desde 1970
    }

    static func guardar(_ c: Postura, frente: Postura?, fecha: Double) -> Guardado {
        Guardado(rumboDesdeFrente: frente.map { dif(c.rumbo, $0.rumbo) }, altura: c.altura, fecha: fecha)
    }

    /// El centro de esta sesión: el frente medido después de «Centrar» más lo guardado. Sin frente, el rumbo de ahora.
    static func aplicar(_ g: Guardado, frente: Postura?, actual: Postura) -> Postura {
        let r: Double
        if let f = frente, let d = g.rumboDesdeFrente { r = dif(f.rumbo + d, 0) } else { r = actual.rumbo }
        return Postura(rumbo: r, altura: g.altura)
    }

    static func codificar(_ g: Guardado) -> Data? { try? JSONEncoder().encode(g) }
    static func leer(_ d: Data?) -> Guardado? {
        guard let d, let g = try? JSONDecoder().decode(Guardado.self, from: d), g.altura.isFinite, g.fecha.isFinite,
              g.rumboDesdeFrente.map({ $0.isFinite }) ?? true else { return nil }
        return g
    }

    // MARK: - Lo que dice la pantalla

    static func texto(_ g: Guardado?) -> String {
        guard let g else { return "Sin definir" }
        let alto = Int(g.altura.rounded())
        let a = alto == 0 ? "a la altura de la pantalla" : "\(abs(alto))° hacia " + (alto > 0 ? "arriba" : "abajo")
        guard let r = g.rumboDesdeFrente else { return a.prefix(1).uppercased() + a.dropFirst() }
        let d = Int(abs(r).rounded())
        return (d == 0 ? "Al frente" : "A \(d)° del frente") + " · " + a
    }
}
