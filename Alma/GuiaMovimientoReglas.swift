import Foundation

/// **Guía de movimiento** (Juan, 24-dic-2026: «las líneas de guía… donde te iban orientando hacia un camino, hacia un paneo. Sí he
/// visto textos, pero no es lo mismo»). La Guía de la toma (GuiaTomaReglas) ayuda a encuadrar; esta sigue desde ahí: un camino
/// punteado sobre la imagen de Moments, un punto que lo recorre al ritmo justo y un aro que es el teléfono. Cuatro movimientos
/// (paneo a un lado o al otro, inclinación arriba o abajo) y quedarse quieto, según la composición y la forma del cuadro.
///   · Antes de grabar se propone: cuando la composición quedó LISTA, si la persona lleva un rato sin alinearla o, sin nada
///     claro, cada tanto y con descansos (ahí habla Alma en la isla: una sola voz a la vez).
///   · Mientras graba sigue viva SOLO con el giroscopio: ningún cuadro de video se analiza (a 240 por segundo se perderían).
///     Si va muy rápido o se tuerce, lo dice el aro; al llegar, ámbar. Si la persona hace otra cosa, la guía se va sola.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/GuiaMovimiento (testflight.yml, «Probar la guía de movimiento»). La usa
/// GuiaMovimiento.swift (el giroscopio y el dibujo). Nunca llega al archivo.
enum GuiaMovimientoReglas {
    typealias T = GuiaTomaReglas

    /// Hacia dónde se mueve el teléfono.
    enum Rumbo: Equatable, CaseIterable {
        case derecha, izquierda, arriba, abajo, quieto

        var aLoAncho: Bool { self == .derecha || self == .izquierda }
        /// Hacia dónde apunta la flecha (nil: quieto no lleva).
        var flecha: T.Flecha? {
            switch self {
            case .derecha: return .derecha
            case .izquierda: return .izquierda
            case .arriba: return .arriba
            case .abajo: return .abajo
            case .quieto: return nil
            }
        }
        var alReves: Rumbo {
            switch self {
            case .derecha: return .izquierda
            case .izquierda: return .derecha
            case .arriba: return .abajo
            case .abajo: return .arriba
            case .quieto: return .quieto
            }
        }
    }

    /// Un movimiento: el rumbo y cuánto del cuadro recorre (0…1 del lado por el que va).
    struct Movimiento: Equatable {
        var rumbo: Rumbo
        var parte: Double
        /// Lo que dice el visor en vez del rumbo (una toma elegida: «ACÉRCATE DESPACIO»; ElegirSujetoReglas).
        var dice: String? = nil
        /// La persona camina (se acerca, se aleja o da la vuelta): el teléfono se mueve más y el margen es más ancho.
        var camina = false
        /// Los grados de punta a punta, si no dependen del cuadro.
        var grados: Double? = nil
        /// 1: hay que acercarse; -1: alejarse (el aro crece o se achica con el ritmo). Los pasos no se miden.
        var acerca = 0.0
    }

    /// Lo que la Guía de la toma ve ahora, ya en la pantalla (0…1).
    struct Compuesta: Equatable {
        var tipo: T.Tipo
        var lista: Bool
        var punto: T.Punto? = nil
    }

    // MARK: - Qué movimiento

    /// Lo que recorre un paneo o una inclinación: poco más de medio cuadro a lo angosto y menos a lo largo (sale de unos 25° en
    /// ×1, que en 4 s es la velocidad con que un paneo no marea).
    static let parteAngosta = 0.6
    static let parteLarga = 0.38
    /// Con un sujeto, de un tercio al otro: no sale del cuadro.
    static let parteTercios = 1.0 / 3
    /// Más cerca del centro que esto, el punto no pide ir a ningún lado.
    static let alCentro = 0.08
    /// Mirando así de arriba o de abajo (grados), un paneo es girar sobre uno mismo: mejor quieto.
    static let muyInclinado = 60.0
    /// Desde aquí (grados) el teléfono ya mira hacia arriba o hacia abajo y la inclinación vuelve hacia el horizonte.
    static let yaInclinado = 15.0

    /// El movimiento para esta composición (nil: nada claro) en un cuadro alto (`dePie`) o ancho, con el teléfono mirando
    /// `elevacion` grados hacia arriba (+) o hacia abajo (−).
    static func elegir(_ c: Compuesta?, dePie: Bool, elevacion: Double) -> Movimiento {
        let quieto = Movimiento(rumbo: .quieto, parte: 0)
        guard elevacion.isFinite, abs(elevacion) < muyInclinado else { return quieto }
        let ancho = dePie ? parteAngosta : parteLarga, alto = dePie ? parteLarga : parteAngosta
        // Arriba, salvo que el teléfono ya mire hacia arriba.
        let inclina = Movimiento(rumbo: elevacion > yaInclinado ? .abajo : .arriba, parte: alto)
        let paneo = Movimiento(rumbo: .derecha, parte: ancho)
        guard let c else {
            // Nada claro: lo dice la forma. De pie y mirando hacia abajo o hacia arriba, vuelve al horizonte; si no, paneo.
            return dePie && abs(elevacion) > yaInclinado ? inclina : paneo
        }
        let x = c.punto?.x ?? 0.5
        switch c.tipo {
        case .primerPlano, .marco: return quieto             // la cara o lo que pasa por la puerta hacen el momento
        case .simetria: return dePie ? inclina : quieto       // inclinar conserva el eje; un paneo lo rompe
        case .reflejo: return dePie ? inclina : paneo          // del reflejo a lo de verdad
        case .capas: return paneo                             // a lo largo del horizonte
        case .lineas:                                         // hacia donde se juntan
            if abs(x - 0.5) >= alCentro { return Movimiento(rumbo: x < 0.5 ? .izquierda : .derecha, parte: ancho) }
            return dePie ? inclina : quieto
        case .tercios:                                        // el sujeto cruza de un tercio al otro sin salirse
            if abs(x - 0.5) < alCentro { return quieto }
            return Movimiento(rumbo: x < 0.5 ? .izquierda : .derecha, parte: parteTercios)
        }
    }

    // MARK: - Antes de grabar: cuándo se propone

    /// Lo que LISTA se ve sola antes de que salga el camino (s).
    static let trasLista = 0.8
    /// Sin alinear este rato (s), el camino sale igual (la composición no se le exige a nadie).
    static let paciencia = 5.0
    /// Sin nada claro: lo que espera, lo que se ve y lo que descansa (s).
    static let sinNada = 2.5
    static let seVe = 9.0
    static let descansa = 6.0
    /// Lo que algo nuevo tiene que durar para contar (s): sin saltos.
    static let calma = 0.6

    /// Lo que pasa con la composición: el tipo (nil: nada claro) y si está lista.
    struct Caso: Equatable {
        var tipo: T.Tipo?
        var lista = false
    }

    struct Propuesta: Equatable {
        var caso = Caso()
        var desde: Double?
        var nuevo: Caso?
        var nuevoDesde = 0.0
        /// Lo que se propone ahora (nil: nada a la vista). Mientras se ve no cambia de rumbo.
        var movimiento: Movimiento?
    }

    /// Una lectura más (4 por segundo) antes de grabar.
    static func proponer(_ p: Propuesta, _ c: Compuesta?, dePie: Bool, elevacion: Double, ahora: Double) -> Propuesta {
        var n = p
        let caso = Caso(tipo: c?.tipo, lista: c?.lista ?? false)
        if n.desde == nil {
            n.caso = caso; n.desde = ahora
        } else if caso == n.caso {
            n.nuevo = nil
        } else if n.nuevo != caso {
            n.nuevo = caso; n.nuevoDesde = ahora
        } else if ahora - n.nuevoDesde >= calma {
            n.caso = caso; n.desde = n.nuevoDesde; n.nuevo = nil; n.movimiento = nil
        }
        let t = ahora - (n.desde ?? ahora)
        let toca: Bool
        if n.caso.tipo == nil {
            toca = t >= sinNada && (t - sinNada).truncatingRemainder(dividingBy: seVe + descansa) < seVe
        } else {
            toca = t >= (n.caso.lista ? trasLista : paciencia)
        }
        if !toca { n.movimiento = nil } else if n.movimiento == nil { n.movimiento = elegir(c, dePie: dePie, elevacion: elevacion) }
        return n
    }

    // MARK: - Cuántos grados

    /// Lo que ve el lente normal (×1) en video, de lado a lado (grados): el lado largo del cuadro y el corto.
    static let ladoLargo = 67.0
    static let ladoCorto = 41.0

    /// Los grados que cubre `parte` de la pantalla en un lado, con la parte `visible` de la imagen y el zoom que se ve (×0,5…).
    static func grados(_ parte: Double, largo: Bool, visible: Double, zoom: Double) -> Double {
        let z = zoom.isFinite && zoom > 0 ? zoom : 1, v = max(0.1, min(1, visible))
        let medio = tan((largo ? ladoLargo : ladoCorto) / 2 * .pi / 180) * v / z
        return 2 * atan(medio) * 180 / .pi * max(0, parte)
    }

    /// El recorrido y el margen de una toma: cuántos grados avanza y cuántos se puede torcer.
    struct Recorrido: Equatable {
        var movimiento: Movimiento
        /// Grados de punta a punta (0 en quieto).
        var grados: Double
        /// Desde aquí (grados) se tuerce; en quieto, se movió.
        var margen: Double
    }

    /// Lo que se puede torcer, en partes del lado angosto de la pantalla, y nunca menos que lo que tiembla una mano (grados).
    static let parteMargen = 0.1
    static let temblor = 1.2

    /// Caminando, el margen se ensancha esta vez.
    static let margenCamina = 2.5

    static func recorrido(_ m: Movimiento, vista: (ancho: Double, alto: Double), zoom: Double) -> Recorrido {
        let dePie = vista.alto >= vista.ancho
        let v = T.visible(imagen: dePie ? (9, 16) : (16, 9), vista: vista)
        let g = m.rumbo == .quieto ? 0 : m.grados != nil ? m.grados! : m.rumbo.aLoAncho ? grados(m.parte, largo: !dePie, visible: v.ancho, zoom: zoom)
                                                          : grados(m.parte, largo: dePie, visible: v.alto, zoom: zoom)
        return Recorrido(movimiento: m, grados: g, margen: (m.camina ? margenCamina : 1) * max(temblor, grados(parteMargen, largo: false, visible: dePie ? v.ancho : v.alto, zoom: zoom)))
    }

    // MARK: - El giroscopio

    /// Lo que gira por segundo hacia la derecha (radianes): la velocidad de giro del teléfono proyectada en la gravedad, los dos
    /// en los ejes del aparato. Da igual cómo se sostenga: de pie, de lado o inclinado.
    static func haciaLaDerecha(giro w: (x: Double, y: Double, z: Double), gravedad g: (x: Double, y: Double, z: Double)) -> Double {
        let n = (g.x * g.x + g.y * g.y + g.z * g.z).squareRoot()
        guard n > 0.1 else { return 0 }
        return (w.x * g.x + w.y * g.y + w.z * g.z) / n
    }

    /// Cuántos grados mira hacia arriba (+) o hacia abajo (−) la cámara de atrás: boca arriba en la mesa, −90.
    static func elevacion(gravedad g: (x: Double, y: Double, z: Double)) -> Double {
        let n = (g.x * g.x + g.y * g.y + g.z * g.z).squareRoot()
        guard n > 0.1 else { return 0 }
        return asin(max(-1, min(1, g.z / n))) * 180 / .pi
    }

    // MARK: - Mientras graba

    /// Lo que dura el recorrido (s): cabe en los 5 s de un Moment, con aire para empezar y quedarse al final.
    static let dura = 4.0
    /// Con lo que ya va cumplido, llegó.
    static let llega = 0.97
    /// Al empezar no se avisa nada (el dedo acaba de tocar), s.
    static let gracia = 0.4
    /// Muy rápido: esta vez la velocidad más alta del punto, o esta parte del camino por delante de él. Deja de avisar más abajo.
    static let rapido = 1.8, yaNoRapido = 1.35
    static let adelante = 0.22, yaNoAdelante = 0.12
    /// La persona hace otra cosa (la guía se va): va al revés esta parte del camino o se tuerce esta vez el margen.
    static let alReves = -0.25
    static let otraCosa = 3.5

    /// Dónde va el punto que marca el ritmo (0…1): arranca y llega suave, y en medio va parejo.
    static func ritmo(_ t: Double) -> Double {
        let u = max(0, min(1, t / dura))
        return 0.5 * u + 0.5 * u * u * (3 - 2 * u)
    }
    /// Lo más rápido que va el punto respecto de ir parejo (en la mitad del camino).
    static let picoRitmo = 1.25

    enum Aviso: Equatable { case bien, rapido, torcido, llego, seFue }

    /// Lo que se dibuja mientras graba.
    struct Marcha: Equatable {
        /// Lo que lleva el teléfono y dónde va el punto (0…1).
        var avance = 0.0
        var punto = 0.0
        /// Cuánto se salió del camino, en márgenes: −1…1 es adentro. A lo ancho del rumbo: en un paneo, + es hacia arriba; en
        /// una inclinación, + es hacia la derecha. En quieto, `desvio` es a la derecha y `desvioAlto` hacia arriba.
        var desvio = 0.0
        var desvioAlto = 0.0
        var aviso = Aviso.bien
    }

    /// Un paso del giroscopio: `derecha` y `arriba` son los grados girados desde que empezó a grabar; `velocidad`, los grados por
    /// segundo hacia el rumbo (suavizados); `t`, los segundos de grabación.
    static func marchar(_ m: Marcha, _ r: Recorrido, derecha: Double, arriba: Double, velocidad: Double, t: Double) -> Marcha {
        guard m.aviso != .seFue else { return m }
        var n = m
        let margen = max(0.1, r.margen)
        n.punto = ritmo(t)
        let fuera: Double
        switch r.movimiento.rumbo {
        case .quieto:
            n.desvio = derecha / margen; n.desvioAlto = arriba / margen
            fuera = (n.desvio * n.desvio + n.desvioAlto * n.desvioAlto).squareRoot()
            n.avance = n.punto
        case .derecha, .izquierda:
            n.avance = (r.movimiento.rumbo == .derecha ? derecha : -derecha) / max(1, r.grados)
            n.desvio = arriba / margen; fuera = abs(n.desvio)
        case .arriba, .abajo:
            n.avance = (r.movimiento.rumbo == .arriba ? arriba : -arriba) / max(1, r.grados)
            n.desvio = derecha / margen; fuera = abs(n.desvio)
        }
        let quieto = r.movimiento.rumbo == .quieto
        if m.aviso == .llego { n.avance = 1; n.punto = 1; return n }   // llegó una vez: no se desdice
        if n.avance < alReves || fuera > otraCosa { n.aviso = .seFue; return n }
        if n.avance >= (quieto ? 1 : llega) { n.avance = 1; n.punto = 1; n.aviso = .llego; return n }
        guard t >= gracia else { n.aviso = .bien; return n }
        let tope = r.grados / dura * picoRitmo
        let corre = !quieto && (velocidad > tope * (m.aviso == .rapido ? yaNoRapido : rapido)
                                || n.avance - n.punto > (m.aviso == .rapido ? yaNoAdelante : adelante))
        // Torcerse va primero que ir rápido: es lo que no se arregla después.
        if fuera > (m.aviso == .torcido ? 0.6 : 1) { n.aviso = .torcido } else { n.aviso = corre ? .rapido : .bien }
        return n
    }

    // MARK: - En la pantalla

    /// El camino en la pantalla (0…1): a lo ancho, debajo del centro (ahí van el nivel y el conteo) y de la línea del tercio, que
    /// si no se le confunde; de arriba abajo, a la derecha. En quieto, los dos extremos son el mismo punto.
    static func camino(_ r: Rumbo) -> (de: T.Punto, a: T.Punto) {
        let y = 0.74, x = 0.84
        switch r {
        case .derecha: return (T.Punto(x: 0.2, y: y), T.Punto(x: 0.8, y: y))
        case .izquierda: return (T.Punto(x: 0.8, y: y), T.Punto(x: 0.2, y: y))
        case .arriba: return (T.Punto(x: x, y: 0.7), T.Punto(x: x, y: 0.32))
        case .abajo: return (T.Punto(x: x, y: 0.32), T.Punto(x: x, y: 0.7))
        case .quieto: return (T.Punto(x: 0.5, y: 0.7), T.Punto(x: 0.5, y: 0.7))
        }
    }

    /// Antes de grabar, el punto recorre el camino y descansa un poco al final (0…1); `t` = segundos desde que se ve.
    static func muestra(_ t: Double) -> Double { ritmo(max(0, t).truncatingRemainder(dividingBy: dura + 1)) }

    /// Lo que dice el visor: corto, junto al dibujo.
    static func etiqueta(_ m: Movimiento, _ a: Aviso?) -> String {
        let quieto = m.rumbo == .quieto
        if let d = m.dice, a == nil || (a == .bien && m.camina) { return d }
        switch a {
        case nil:
            switch m.rumbo {
            case .derecha: return "PANEO · A LA DERECHA"
            case .izquierda: return "PANEO · A LA IZQUIERDA"
            case .arriba: return "INCLINA · HACIA ARRIBA"
            case .abajo: return "INCLINA · HACIA ABAJO"
            case .quieto: return "QUIETO · SOSTÉN FIRME"
            }
        case .bien: return quieto ? "SOSTÉN FIRME" : "SIGUE EL PUNTO"
        case .rapido: return "MÁS DESPACIO"
        case .torcido: return quieto ? "VUELVE AL CENTRO" : "VUELVE A LA LÍNEA"
        case .llego: return "LISTO"
        case .seFue: return ""
        }
    }

    /// Para VoiceOver (vacío: no dice nada).
    static func voz(_ m: Movimiento, _ a: Aviso?) -> String {
        let quieto = m.rumbo == .quieto
        if let d = m.dice, a == nil { return "Guía de movimiento: al grabar, " + d.lowercased() }
        switch a {
        case nil:
            switch m.rumbo {
            case .derecha: return "Guía de movimiento: al grabar, gira despacio a la derecha"
            case .izquierda: return "Guía de movimiento: al grabar, gira despacio a la izquierda"
            case .arriba: return "Guía de movimiento: al grabar, inclina despacio hacia arriba"
            case .abajo: return "Guía de movimiento: al grabar, inclina despacio hacia abajo"
            case .quieto: return "Guía de movimiento: al grabar, quédate quieto"
            }
        case .bien, .seFue: return ""
        case .rapido: return "Más despacio"
        case .torcido: return quieto ? "Te moviste, vuelve al centro" : "Te torciste, vuelve a la línea"
        case .llego: return "Listo, llegaste"
        }
    }
}
