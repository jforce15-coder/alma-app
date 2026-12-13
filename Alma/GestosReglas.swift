import Foundation

/// Gestos con la mano (Juan, 12-dic-2026: «Implementa cuando el estabilizador esté conectado»). Lógica pura, sin iOS: se
/// prueba sola en Pruebas/Gestos. La cámara y Vision están en CamaraSeguimiento.swift (la misma sesión y la misma petición de
/// «Alma te sigue»); lo que hace cada gesto con la voz, en GestosMano.swift.
///   · Activos solo con el estabilizador conectado, Alma a la vista y el ajuste «Gestos con la mano» encendido (Wearables →
///     Estabilizador; encendido de fábrica). Sin permiso de cámara, o con el teléfono muy caliente, no.
///   · Pellizco (la punta del índice con la punta del pulgar) sostenido: Alma escucha, como mantener apretado para hablar; al
///     soltar, lo dicho se manda. Con la conversación de voz abierta es «hablo yo»: Alma se calla y te escucha.
///   · Mano abierta (la palma a la cámara) `abiertaTras` segundos: Alma se calla.
///   · Solo cuenta UNA mano que se ve entera, con confianza alta y no muy lejos. Dos manos sin una que ya se venía siguiendo:
///     nada (no se sabe cuál es la tuya). Una mano que está pero no hace ningún gesto claro: nada.
///   · Para no dispararse solo: el pellizco entra estable `empezarTras` y sale con los dedos separados `soltarTras`, con
///     histéresis en la distancia medida en palmas (la mano lejos o cerca da lo mismo). La mano abierta no calla justo al
///     soltar un pellizco: primero se cierra o se va.
enum Gestos {
    // MARK: - Los números

    static let confianzaMano = 0.5      // la mano entera (VNHumanHandPoseObservation.confidence) como mínimo
    static let confianzaPunto = 0.5     // cada punto de la mano como mínimo: una mano tapada no los da
    static let margen = 0.01            // un punto pegado al borde de la imagen: la mano no se ve entera
    static let palmaMin = 0.05          // la palma (muñeca → base del dedo medio), en altos de imagen: más chica, está lejos
    static let palmaMax = 0.9           // más grande: pegada a la cámara (no se ve entera)
    static let pellizcoEntra = 0.25     // punta del índice a punta del pulgar, en palmas: más cerca, pellizco…
    static let pellizcoSale = 0.45      // …y deja de serlo más lejos que esto (histéresis)
    static let indiceLejos = 0.85       // la punta del índice lejos de la muñeca (en palmas): pellizco, no un puño
    static let dedoAbierto = 1.45       // punta del índice, medio o anular a la muñeca, en palmas: estirado
    static let meniqueAbierto = 1.1
    static let pulgarAbierto = 0.55     // punta del pulgar a la base del índice, en palmas: abierto
    static let empezarTras = 0.25       // segundos de pellizco estable para empezar
    static let soltarTras = 0.3         // segundos con los dedos separados para soltar
    static let soltarSinMano = 0.6      // segundos sin ver la mano mientras pellizcas: suelta (lo dicho se manda)
    static let pellizcoMax = 90.0       // un pellizco más largo se suelta solo
    static let abiertaTras = 0.6        // segundos de mano abierta: Alma se calla
    static let hueco = 1.0              // segundos sin cuadros (cámara en pausa): lo que se venía viendo ya no vale
    static let seguirRadio = 0.25       // la muñeca de la mano que se sigue no salta más que esto entre cuadros
    static let cadaCuadros = 2          // la mano se busca cada 2 cuadros (6 veces por segundo con la cámara a 12)
    static let esperaFinal = 0.6        // al soltar: lo que el dictado tarda en escribir lo último

    // MARK: - La mano

    /// Los puntos de la mano que se usan (los nombres de VNHumanHandPoseObservation.JointName).
    enum Punto: CaseIterable {
        case muneca, pulgarPunta, pulgarIP, indicePunta, indicePIP, indiceBase, medioPunta, medioPIP, medioBase,
             anularPunta, anularPIP, anularBase, meniquePunta, meniquePIP, meniqueBase
    }

    /// Un punto normalizado 0…1 (origen abajo a la izquierda, como lo da Vision) y su confianza.
    struct P: Equatable {
        var x: Double
        var y: Double
        var confianza: Double
    }

    /// Una mano como la ve Vision. `aspecto` es ancho / alto de la imagen: las distancias se miden en altos de imagen.
    struct Mano: Equatable {
        var puntos: [Punto: P]
        var confianza: Double
        var aspecto = 1.0
    }

    static func dist(_ a: P, _ b: P, aspecto: Double) -> Double {
        let k = aspecto.isFinite && aspecto > 0 ? aspecto : 1
        let dx = (a.x - b.x) * k, dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// El tamaño de la mano: muñeca → base del dedo medio, en altos de imagen (nil si falta un punto).
    static func palma(_ m: Mano) -> Double? {
        guard let a = m.puntos[.muneca], let b = m.puntos[.medioBase] else { return nil }
        let d = dist(a, b, aspecto: m.aspecto)
        return d.isFinite && d > 0 ? d : nil
    }

    /// Una distancia entre dos puntos, en palmas.
    static func enPalmas(_ m: Mano, _ a: Punto, _ b: Punto) -> Double? {
        guard let pa = m.puntos[a], let pb = m.puntos[b], let l = palma(m) else { return nil }
        return dist(pa, pb, aspecto: m.aspecto) / l
    }

    /// ¿Cuenta? Todos los puntos, cada uno con confianza alta y dentro de la imagen (se ve entera), la mano con confianza alta
    /// y de un tamaño razonable (ni lejos ni pegada a la cámara).
    static func valida(_ m: Mano) -> Bool {
        guard m.confianza.isFinite, m.confianza >= confianzaMano else { return false }
        for k in Punto.allCases {
            guard let p = m.puntos[k], p.x.isFinite, p.y.isFinite, p.confianza.isFinite, p.confianza >= confianzaPunto,
                  p.x >= margen, p.x <= 1 - margen, p.y >= margen, p.y <= 1 - margen else { return false }
        }
        guard let l = palma(m) else { return false }
        return l >= palmaMin && l <= palmaMax
    }

    /// La punta del índice a la punta del pulgar, en palmas.
    static func pellizco(_ m: Mano) -> Double? { enPalmas(m, .pulgarPunta, .indicePunta) }

    /// Los cuatro dedos estirados y el pulgar abierto: la palma a la cámara.
    static func abierta(_ m: Mano) -> Bool {
        guard let i = enPalmas(m, .indicePunta, .muneca), let ip = enPalmas(m, .indicePIP, .muneca),
              let me = enPalmas(m, .medioPunta, .muneca), let mp = enPalmas(m, .medioPIP, .muneca),
              let a = enPalmas(m, .anularPunta, .muneca), let ap = enPalmas(m, .anularPIP, .muneca),
              let q = enPalmas(m, .meniquePunta, .muneca), let qp = enPalmas(m, .meniquePIP, .muneca),
              let pu = enPalmas(m, .pulgarPunta, .indiceBase), let pz = pellizco(m) else { return false }
        // Cada punta más lejos de la muñeca que su nudillo del medio (el dedo no está doblado) y lejos de verdad.
        let estirados = i >= dedoAbierto && i > ip && me >= dedoAbierto && me > mp && a >= dedoAbierto && a > ap && q >= meniqueAbierto && q > qp
        return estirados && pu >= pulgarAbierto && pz >= pellizcoSale
    }

    enum Forma: Equatable { case pellizco, abierta, separada, otra }

    /// Qué hace la mano. `enPellizco`: ya se está pellizcando (la salida usa el otro umbral: histéresis). Mientras se pellizca
    /// solo hay pellizco o separada (los dedos ya se abrieron).
    static func forma(_ m: Mano, enPellizco: Bool) -> Forma {
        guard let d = pellizco(m) else { return .otra }
        if enPellizco { return d < pellizcoSale ? .pellizco : .separada }
        if d < pellizcoEntra, let i = enPalmas(m, .indicePunta, .muneca), i >= indiceLejos { return .pellizco }
        if abierta(m) { return .abierta }
        return .otra
    }

    /// Cuál mano cuenta. Con una que se venía siguiendo (`anterior`, su muñeca): la válida más cerca, si no saltó lejos. Sin
    /// ella: solo si hay exactamente una válida (con dos no se sabe cuál es la tuya).
    static func elegir(_ manos: [Mano], anterior: P?) -> Mano? {
        let v = manos.filter { valida($0) }
        guard !v.isEmpty else { return nil }
        if let a = anterior {
            let cerca = v.compactMap { m -> (Mano, Double)? in m.puntos[.muneca].map { (m, dist($0, a, aspecto: m.aspecto)) } }
                .min { $0.1 < $1.1 }
            if let c = cerca, c.1 <= seguirRadio { return c.0 }
            return v.count == 1 ? v[0] : nil
        }
        return v.count == 1 ? v[0] : nil
    }

    // MARK: - En el tiempo

    enum Evento: Equatable { case empieza, suelta, callar }

    /// Cuadro a cuadro: de las manos que ve Vision a los gestos. `t` en segundos (systemUptime).
    struct Detector {
        private(set) var pellizcando = false
        private(set) var muneca: P?              // la mano que se sigue
        private var candidato: Double?           // desde cuándo se ve un pellizco (sin empezar todavía)
        private var separadaDesde: Double?       // pellizcando: desde cuándo los dedos están separados
        private var sinManoDesde: Double?        // pellizcando: desde cuándo no se ve la mano
        private var empezo = 0.0
        private var abiertaDesde: Double?
        private var abiertaArmada = true         // la mano abierta calla solo si antes no estaba abierta
        private var ultimo: Double?

        mutating func paso(_ manos: [Mano], t: Double) -> Evento? {
            guard t.isFinite else { return nil }
            if let u = ultimo, t - u > Gestos.hueco || t < u {
                candidato = nil; abiertaDesde = nil; separadaDesde = nil
                if !pellizcando { muneca = nil }
            }
            ultimo = t
            if pellizcando, t - empezo >= Gestos.pellizcoMax { return soltar() }
            guard let m = Gestos.elegir(manos, anterior: muneca) else {
                candidato = nil; abiertaDesde = nil; abiertaArmada = true
                guard pellizcando else { muneca = nil; return nil }
                separadaDesde = nil
                if sinManoDesde == nil { sinManoDesde = t }
                if let s = sinManoDesde, t - s >= Gestos.soltarSinMano { return soltar() }
                return nil
            }
            muneca = m.puntos[.muneca]
            sinManoDesde = nil
            let f = Gestos.forma(m, enPellizco: pellizcando)
            if pellizcando {
                if f == .separada {
                    if separadaDesde == nil { separadaDesde = t }
                    if let s = separadaDesde, t - s >= Gestos.soltarTras { return soltar() }
                } else { separadaDesde = nil }
                return nil
            }
            switch f {
            case .pellizco:
                abiertaDesde = nil; abiertaArmada = true
                if candidato == nil { candidato = t }
                if let c = candidato, t - c >= Gestos.empezarTras {
                    pellizcando = true; empezo = t; candidato = nil; separadaDesde = nil; sinManoDesde = nil
                    return .empieza
                }
            case .abierta:
                candidato = nil
                guard abiertaArmada else { return nil }
                if abiertaDesde == nil { abiertaDesde = t }
                if let a = abiertaDesde, t - a >= Gestos.abiertaTras {
                    abiertaDesde = nil; abiertaArmada = false   // una vez por gesto: para otra, la mano se cierra o se va
                    return .callar
                }
            case .otra, .separada:
                candidato = nil; abiertaDesde = nil; abiertaArmada = true
            }
            return nil
        }

        /// Apagado (el estabilizador se fue, Alma al fondo): se olvida todo. true si se estaba pellizcando (lo dicho no se manda).
        mutating func reiniciar() -> Bool {
            let p = pellizcando
            self = Detector()
            return p
        }

        private mutating func soltar() -> Evento {
            pellizcando = false; separadaDesde = nil; sinManoDesde = nil; candidato = nil; abiertaDesde = nil
            abiertaArmada = false   // al soltar la mano queda abierta: no calla a Alma justo cuando va a responder
            return .suelta
        }
    }

    // MARK: - Cuándo están activos

    struct Condiciones: Equatable {
        var conectado = false        // el estabilizador
        var alFrente = false         // Alma a la vista (iOS no deja la cámara con la app al fondo)
        var ajuste = true            // «Gestos con la mano» (Wearables → Estabilizador)
        var permiso: Bool? = nil     // de la cámara; nil = todavía no se preguntó
        var calor = 0                // ProcessInfo.thermalState: 3 = crítico
    }

    /// Por qué no están activos (para la nota y la pantalla); nil = activos.
    static func porQueNo(_ c: Condiciones) -> String? {
        if !c.ajuste { return "«Gestos con la mano» está apagado" }
        if !c.conectado { return "el estabilizador no está conectado" }
        if !c.alFrente { return "Alma no está a la vista" }
        if c.permiso == false { return "sin permiso de cámara" }
        if c.calor >= 3 { return "el teléfono está muy caliente" }
        return nil
    }

    static func activos(_ c: Condiciones) -> Bool { porQueNo(c) == nil }

    // MARK: - Gestos en la pantalla (Juan, 12-dic-2026; Hub, Decisión 051: docs/decisiones/051-gestos-niveles.md)

    /// Con una pantalla de niveles a la vista en la página (Tu equipo: la página lo avisa con { accion: "gestos", que:
    /// "pantalla", on }), la mano también maneja la pantalla: señalar con el índice es el cursor, abrir la mano entra un nivel
    /// en lo señalado y el puño sube uno. Quién decide es la página, con las MISMAS reglas que la computadora (Hub
    /// js/sa-gestos-reglas.js): la app solo le pasa los 15 puntos de la mano (nunca la imagen), en cada cuadro.
    ///   · El pellizco sigue siendo de la voz (hablarle a Alma), con o sin pantalla.
    ///   · La mano abierta NO calla a Alma mientras hay pantalla: abrir la mano es entrar un nivel.
    ///   · Solo con los gestos activos (el estabilizador conectado, Alma a la vista, el ajuste encendido): `activos`.
    static let pantallaCadaCuadros = 1   // con pantalla, la mano se busca en cada cuadro (el cursor necesita ir fluido)

    /// ¿La mano abierta calla a Alma? No mientras hay una pantalla de niveles a la vista.
    static func callaConManoAbierta(pantalla: Bool) -> Bool { !pantalla }

    /// Los 15 puntos para la página, en el orden de `Punto.allCases` ([x0, y0, x1, y1, …]), con el origen ARRIBA a la izquierda
    /// (como la pantalla; Vision lo da abajo) y redondeados a milésimas. La imagen de la cámara frontal ya viene en espejo
    /// (orientación «mirrored»): mover la mano a la derecha mueve el cursor a la derecha. nil si la mano no cuenta (`valida`).
    static func paraPagina(_ m: Mano) -> [Double]? {
        guard valida(m) else { return nil }
        var r: [Double] = []
        r.reserveCapacity(Punto.allCases.count * 2)
        for k in Punto.allCases {
            guard let p = m.puntos[k] else { return nil }
            r.append((p.x * 1000).rounded() / 1000)
            r.append(((1 - p.y) * 1000).rounded() / 1000)
        }
        return r
    }

    /// Qué mano va a la página: la misma que se venía siguiendo (o la única que se ve).
    static func manoPagina(_ manos: [Mano], anterior: P?) -> (puntos: [Double], aspecto: Double)? {
        guard let m = elegir(manos, anterior: anterior), let p = paraPagina(m) else { return nil }
        return (p, (m.aspecto * 1000).rounded() / 1000)
    }

    // MARK: - Qué hace cada gesto con la voz

    /// El pellizco empieza.
    enum AlEmpezar: Equatable {
        case habloYo      // la conversación de voz está abierta: Alma se calla y te escucha
        case dictar       // sin conversación: escucha en el teléfono mientras sostienes
        case botonCalle   // el Modo calle tiene el micrófono: su botón del caminante (escucha ya, sin «Alma»)
        case nada         // la llamada se está abriendo (ya te escucha) o la conferencia tiene el micrófono
    }

    static func alEmpezar(voz: String, calle: Bool, conferencia: Bool) -> AlEmpezar {
        if voz == "hablando" { return .habloYo }
        if voz == "conectando" { return .nada }
        if calle { return .botonCalle }
        if conferencia { return .nada }
        return .dictar
    }

    /// El pellizco del dictado se suelta: lo dicho va como el primer turno de la conversación o, en Modo instrucción, como
    /// instrucción. Sin palabras, nada.
    enum AlSoltar: Equatable { case conversar(String), instruccion(String), nada }

    static func alSoltar(_ texto: String, instruccion: Bool) -> AlSoltar {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.contains(where: { $0.isLetter || $0.isNumber }) else { return .nada }
        return instruccion ? .instruccion(t) : .conversar(t)
    }

    /// Lo que se le dice a Alma (contextual_update) cuando la mano abierta la calla.
    static let notaCallar = "Juan te calló con la mano (gesto de mano abierta): lo último que ibas diciendo no lo oyó entero. No lo repitas ni sigas con eso a menos que te lo pida; espera a que hable."
    /// …cuando el pellizco es «hablo yo».
    static let notaHabloYo = "Juan hizo el gesto de «hablo yo» (pellizco): te callé para que lo escuches; lo último que ibas diciendo no lo oyó entero. Escucha lo que dice y responde a eso."
    /// Al soltar «hablo yo», si Alma respondió mientras seguía el pellizco (esa respuesta no sonó): que responda ahora.
    static let respondeAhora = "(Terminé de hablar. Responde ahora, breve, a lo que te dije.)"
}
