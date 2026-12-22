import Foundation

/// La isla con Alma en segundo plano (Juan, 16-dic-2026: «Cuando estemos en otra app, pero tengamos abierta Alma en el
/// background, tenemos que poner del lado izquierdo a Alma, pero Alma tiene que estar viva, en movimiento, y ponemos del
/// otro lado a los 4 fantásticos […] Si los 4 fantásticos están trabajando […] van girando, hacen un círculo y van girando
/// todos en círculo. Y si están en reposo, pues solo están los 4 ahí como siempre»). Antes, con Alma en segundo plano la isla
/// solo mostraba lo que pone iOS (el ícono de la app y «······»): no había Actividad en vivo para eso.
///
/// La Actividad «fondo» (ActividadReglas.Tipo.fondo): a la izquierda Alma viva (la roca con su aro que da la vuelta y respira),
/// a la derecha Los 4 (su dibujo de siempre, LosCuatroIsla.punto): en fila y juntos cuando descansan (nunca 2 y 2, tinta 34);
/// cuando trabajan, girando en su mismo lugar en un círculo del tamaño de la roca de Alma (tinta 35: «sin salirse de ese
/// mismo espacio, hicieran como un círculo del tamaño de Alma roca […] las 4 bolitas girando»). Lógica pura, sin
/// iOS: la usan la app (IslaActividades.swift, que la empieza, la cambia y la termina) y la extensión de la isla (IslaAlma),
/// y se prueba sola (Pruebas/IslaFondo).
///
/// Lo que Apple deja animar en una Actividad en vivo (y por eso está hecho así): no corre bucles propios ni TimelineView; lo
/// que avanza solo son los relojes del sistema (Text(timerInterval:) y ProgressView(timerInterval:)), y lo demás se anima
/// solo cuando la app manda un contenido nuevo (transiciones de hasta 2 s). Así que:
///   · Alma viva: un aro de ProgressView(timerInterval:) alrededor de la roca que se llena en `aroPeriodo` s y en la vuelta
///     siguiente se vacía (nunca salta), y la roca respira un poco en cada cambio de vuelta.
///   · Los 4 girando: la app avanza el círculo un cuarto de vuelta (`pasoGiro`) cada `cadaGiro` s y la isla lo anima; entre
///     paso y paso, una estela de ProgressView(timerInterval:) da la vuelta sola delante del primero, al mismo ritmo.
///   · En reposo, un cambio cada `aroPeriodo` s (solo el aro de Alma); trabajando, uno cada `cadaGiro` s. Nada más: la
///     Actividad solo existe mientras Alma sigue viva en segundo plano (el audio la mantiene) y se quita al volver a la app.
enum IslaFondoReglas {
    typealias A = ActividadReglas

    // MARK: - Reposo o trabajando

    enum Modo: String, Codable, Equatable {
        /// Los 4 descansan: en fila, como siempre.
        case reposo
        /// Alguno de Los 4 trabaja (en el Hub, sin la app a la vista): en círculo, girando.
        case trabajando
    }

    /// Trabajan si alguno tiene un paso corriendo o está «trabajando» (ActividadReglas.Agente.trabajando).
    static func modo(_ agentes: [A.Agente]) -> Modo { agentes.contains { $0.trabajando } ? .trabajando : .reposo }

    /// Cómo se acomodan Los 4.
    enum Forma: String, Codable, Equatable { case fila, circulo }
    static func forma(_ m: Modo) -> Forma { m == .trabajando ? .circulo : .fila }

    // MARK: - Qué va en cada presentación

    enum Presentacion: String, CaseIterable { case compacta, minima, expandida, bloqueada }
    enum Pieza: String, Equatable { case alma, los4 }

    /// Lo que va a la izquierda y a la derecha. La mínima (cuando otra app comparte la isla) es un solo círculo: Los 4
    /// girando si trabajan (es lo que está pasando); si descansan, Alma viva.
    static func piezas(_ p: Presentacion, _ m: Modo) -> (izquierda: Pieza?, derecha: Pieza?) {
        switch p {
        case .compacta, .expandida, .bloqueada: return (.alma, .los4)
        case .minima: return m == .trabajando ? (nil, .los4) : (.alma, nil)
        }
    }

    /// El alto de Los 4 en cada presentación (pt): la pastilla compacta mide 22 de alto y la mínima un círculo de unos 22.
    static func alto(_ p: Presentacion) -> Double {
        switch p {
        case .compacta: return 22
        case .minima: return 20
        case .expandida: return 30
        case .bloqueada: return 30
        }
    }

    /// El lado de Alma (la roca con su aro) en cada presentación (pt).
    static func ladoAlma(_ p: Presentacion) -> Double {
        switch p {
        case .compacta: return 22
        case .minima: return 22
        case .expandida: return 36
        case .bloqueada: return 40
        }
    }

    /// El margen hacia la cámara en la pastilla compacta (pt): el sistema pega el contenido al sensor y la última letra
    /// quedaba tapada por la isla física (Juan, 18-dic-2026: «la última A de Alma aparece cortada»).
    static let holguraSensor: Double = 6

    /// El diámetro de la roca de Alma en cada presentación (pt): la isla la dibuja con este diámetro (RocaAlma fija) dentro
    /// de su lado, y es también el tamaño del círculo de Los 4 cuando giran (Juan, 16-dic-2026, tinta 35: «sin salirse de ese
    /// mismo espacio, hicieran como un círculo del tamaño de Alma roca»).
    static let rocaEnLado = 0.72
    static func diametroRoca(_ p: Presentacion) -> Double { ladoAlma(p) * rocaEnLado }

    // MARK: - Dónde va cada uno (en pt, desde el centro de su caja; y hacia abajo)

    /// La fila: separación y tamaño de cada uno, en partes del alto (los 4 juntos y sin tocarse; nunca 2 y 2, tinta 34).
    static let sepFila = 0.5
    static let tamanoFila = 0.2
    /// El círculo: en partes del diámetro de la roca. Cada uno entero adentro del círculo de la roca (radio de la órbita +
    /// su tamaño = medio diámetro), en su mismo lugar: el centro de la caja.
    static let orbita = 0.33
    static let tamanoCirculo = 0.17

    /// El ancho de la caja de Los 4: siempre el de la fila (la pastilla no cambia de ancho al pasar a círculo; el círculo
    /// gira en el centro de esa misma caja). La mínima es un solo círculo: el lado de la roca.
    static func ancho(_ p: Presentacion) -> Double { p == .minima ? ladoAlma(p) : (3 * sepFila + 2 * tamanoFila) * alto(p) }

    /// El radio de cada uno (pt) en esa forma.
    static func radio(_ f: Forma, _ p: Presentacion) -> Double {
        f == .fila ? tamanoFila * alto(p) : tamanoCirculo * diametroRoca(p)
    }

    /// Dónde va el i (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor), sin el giro: en fila, juntos de izquierda a
    /// derecha; en círculo, el Coordinador arriba y los demás en el sentido del reloj, en una órbita del tamaño de la roca.
    /// El giro lo pone la caja entera (rotationEffect, que la isla anima por el arco, no en línea recta).
    static func posicion(_ i: Int, _ f: Forma, _ p: Presentacion) -> (x: Double, y: Double) {
        let k = Double(max(0, min(3, i)))
        func r3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
        switch f {
        case .fila: return (r3((k - 1.5) * sepFila * alto(p)), 0)
        case .circulo:
            let an = k * Double.pi / 2 - Double.pi / 2, ro = orbita * diametroRoca(p)
            return (r3(cos(an) * ro), r3(sin(an) * ro))
        }
    }

    // MARK: - El giro (Los 4 trabajando)

    /// Un cuarto de vuelta por paso: cada uno llega al lugar del siguiente.
    static let pasoGiro = 90.0
    /// Cada cuánto da el paso la app (s). iOS acepta cambios seguidos de una Actividad viva de la app en primer o segundo
    /// plano; más seguido que esto no se ve mejor (la isla anima cada cambio en hasta 2 s) y gasta más.
    static let cadaGiro: TimeInterval = 3
    /// Una vuelta entera (s): la estela da la vuelta en este tiempo, al mismo ritmo de los pasos.
    static var vuelta: TimeInterval { cadaGiro * 360 / pasoGiro }

    /// El siguiente múltiplo de 360 (o el mismo): donde Los 4 se acomodan en fila (la fila girada 360 se ve igual).
    static func vueltaEntera(_ g: Double) -> Double {
        let u = g.isFinite ? max(0, g) : 0
        return (u / 360).rounded(.up) * 360
    }

    /// El giro (grados) a esta hora. Trabajando: desde `base` (redondeada a vuelta entera: donde se quedaron al empezar) un
    /// paso cada `cadaGiro` s desde `desde`. Descansando: la vuelta entera siguiente a `base` (lo último que se mandó): terminan
    /// su vuelta y se acomodan en fila. Nunca baja: la isla no da vueltas para atrás.
    static func giro(_ m: Modo, desde: Date?, ahora: Date, base: Double) -> Double {
        let b = vueltaEntera(base)
        guard m == .trabajando, let d = desde else { return b }
        let pasos = max(0, (ahora.timeIntervalSince(d) / cadaGiro).rounded(.down))
        return b + min(pasos, 1e6) * pasoGiro
    }

    /// La estela de Los 4 (trabajando): da una vuelta entera en `vuelta` s empezando arriba, al mismo tiempo que los pasos,
    /// así su punta va delante del Coordinador y él la alcanza en cada paso.
    static func estela(desde: Date, ahora: Date) -> ClosedRange<Date> {
        let n = max(0, (ahora.timeIntervalSince(desde) / vuelta).rounded(.down))
        let a = desde.addingTimeInterval(n * vuelta)
        return a...a.addingTimeInterval(vuelta)
    }

    // MARK: - Alma viva (el aro y el respiro)

    /// Una vuelta del aro de Alma (s): se llena en una y se vacía en la siguiente.
    static let aroPeriodo: TimeInterval = 10
    /// Cuánto crece la roca al respirar (en cada cambio de vuelta del aro, la isla lo anima).
    static let respira = 0.06

    /// La vuelta del aro a esta hora: su rango, si se vacía (countsDown) y el número de vuelta (el respiro va con su paridad).
    static func aro(desde: Date, ahora: Date) -> (rango: ClosedRange<Date>, vacia: Bool, vuelta: Int) {
        let n = max(0, (ahora.timeIntervalSince(desde) / aroPeriodo).rounded(.down))
        let a = desde.addingTimeInterval(n * aroPeriodo)
        let v = Int(min(n, 1e9))
        return (a...a.addingTimeInterval(aroPeriodo), v % 2 == 1, v)
    }

    /// La escala de la roca en la vuelta v: respira hacia afuera en las pares y vuelve en las impares.
    static func escalaAlma(vuelta v: Int) -> Double { v % 2 == 0 ? 1 + respira : 1 }

    // MARK: - Cuándo se manda el próximo cambio

    /// Cada cuánto, como mucho, se manda un cambio que es solo movimiento.
    static func cada(_ m: Modo) -> TimeInterval { m == .trabajando ? cadaGiro : aroPeriodo }

    /// El próximo cambio: el próximo paso del giro (trabajando) o la próxima vuelta del aro (reposo), lo que llegue primero.
    static func proxima(_ m: Modo, aroDesde: Date, giroDesde: Date?, ahora: Date) -> Date {
        func siguiente(_ d: Date, _ cada: TimeInterval) -> Date {
            let n = max(0, (ahora.timeIntervalSince(d) / cada).rounded(.down)) + 1
            return d.addingTimeInterval(n * cada)
        }
        let a = siguiente(aroDesde, aroPeriodo)
        guard m == .trabajando, let g = giroDesde else { return a }
        return min(a, siguiente(g, cadaGiro))
    }

    // MARK: - Lo que va a la isla

    /// Lo propio de la Actividad «fondo» (ActividadReglas.Estado.fondo).
    struct Fondo: Codable, Hashable {
        var modo: Modo
        /// Quién de Los 4 trabaja (en su orden). Sus colores y su dibujo los pone la isla con LosCuatroIsla (la única pieza).
        var trabajan: [Bool]
        /// La vuelta del aro de Alma.
        var aroDesde: Date
        var aroHasta: Date
        var aroVacia: Bool
        var vuelta: Int
        /// La estela de Los 4 (solo trabajando).
        var estelaDesde: Date?
        var estelaHasta: Date?
    }

    /// La Actividad a esta hora. Arriba «Alma» y «Contigo en segundo plano»; trabajando, «Los 4 trabajan» con el paso del que
    /// trabaja (limpio: la pantalla bloqueada la ve cualquiera). El toque vuelve a Alma (o a Los 4 si trabajan).
    static func estado(_ agentes: [A.Agente], aroDesde: Date, giroDesde: Date?, giroBase: Double, ahora: Date) -> A.Estado {
        let m = modo(agentes)
        let a = aro(desde: aroDesde, ahora: ahora)
        let est = m == .trabajando ? giroDesde.map { estela(desde: $0, ahora: ahora) } : nil
        let f = Fondo(modo: m, trabajan: agentes.prefix(4).map { $0.trabajando }, aroDesde: a.rango.lowerBound, aroHasta: a.rango.upperBound, aroVacia: a.vacia,
                      vuelta: a.vuelta, estelaDesde: est?.lowerBound, estelaHasta: est?.upperBound)
        var linea = "Contigo en segundo plano"
        if m == .trabajando {
            let quien = agentes.first { $0.trabajando }
            let paso = A.limpio(quien?.paso ?? "")
            linea = paso.isEmpty ? "Trabajando en tu encargo" : A.limpio((quien?.nombre ?? "") + " · " + paso)
        }
        var e = A.Estado(titulo: m == .trabajando ? "Los 4 trabajan" : "Alma", linea: linea, color: A.coral,
                         enlace: A.enlace(tipo: m == .trabajando ? .encargo : .fondo))
        e.giro = giro(m, desde: giroDesde, ahora: ahora, base: giroBase)
        e.fondo = f
        return e
    }

    // MARK: - Cuándo vive

    /// Se empieza al irse Alma de la vista (la app todavía en primer plano, como pide Apple) si algo la mantiene viva en
    /// segundo plano: el audio (la llamada, la escucha, el Modo calle…). Sin eso iOS la duerme y la isla quedaría quieta.
    static func empezar(audioActivo: Bool, yaViva: Bool) -> Bool { audioActivo && !yaViva }

    /// Se quita al volver a la app (adentro, la isla del iPhone no muestra la Actividad de la app que está a la vista) o al
    /// soltar el audio (Alma se duerme).
    static func quitar(appActiva: Bool, audioActivo: Bool) -> Bool { appActiva || !audioActivo }
}
