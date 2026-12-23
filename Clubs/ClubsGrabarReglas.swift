import Foundation

/// GRABAR UNA NOTA DEL GRUPO (Juan, 16-dic-2026: «El mensaje dura el tiempo que la persona que lo subió elija»; y luego, en
/// otra nota de voz del mismo día: «Vamos a ponerle treinta segundos… una sola persona no puede poner más de cinco seguidos»;
/// banco v2 que Juan aprobó). Lógica pura, sin iOS: se prueba sola en Pruebas/ClubsGrabar («Probar Clubs»). La usan
/// ClubsGrabarControl.swift (lo que pasa al tocar), ClubsGrabador.swift (la cámara con voz) y ClubsGrabarVista.swift (el botón).
///   · El botón, como el obturador de Moments pero con sus propios números (Clubs no copia el Obturador de goma: su toque y su
///     tope son distintos): mantener y soltar manda; un toque de menos de 0,3 s deja grabando y otro toque manda; mientras se
///     mantiene, deslizar 56 pt hacia arriba muestra «Suelta para cancelar» y soltar ahí cancela; una nota de menos de 0,6 s no
///     se manda («Muy corta…»); al tope (30 s) corta sola y se manda.
///   · Quien graba elige cuánto dura: lo que mantuvo (o lo que hubo entre los dos toques), nunca más que el tope.
///   · Cuatro maneras de dejar algo: con cámara (de fábrica, la frontal), solo audio, una foto y, al final, un texto corto.
///   · La envolvente: el volumen de la voz, 20 niveles por segundo, para que el centro reaccione igual en cualquier teléfono.
///   · Cinco seguidas: una persona pone como mucho 5 cosas seguidas; para volver a poner, otra persona tiene que poner algo
///     (puedePoner). Con 5, el botón queda apagado y dice «Ya pusiste 5 seguidas…».
///   · El tope vive solo aquí (lo revisa «Probar Clubs»).
enum ClubsGrabarReglas {
    /// Lo más que dura una nota, en segundos: al llegar corta sola.
    static let tope: Double = 30
    /// Menos que esto (segundos) es un toque: deja grabando y otro toque manda.
    static let mantener: Double = 0.3
    /// Una nota más corta que esto (segundos) no se manda («Muy corta»).
    static let corta: Double = 0.6
    /// Deslizar hacia arriba esta distancia (puntos) muestra «Suelta para cancelar».
    static let cancelarArriba: Double = 56
    /// Lo más largo de un texto (el banco: 90 letras). El texto es la última opción: lo principal es la voz.
    static let largoTexto = 90

    /// El tiempo junto al botón: «0:03 / 30 s» (nunca más que el tope ni menos que cero).
    static func etiqueta(_ segundos: Double) -> String {
        reloj(segundos) + " / \(Int(tope)) s"
    }

    /// El tiempo en el centro mientras grabas: «Tú 0:03 / 30 s».
    static func etiquetaCentro(_ segundos: Double) -> String { "Tú " + etiqueta(segundos) }

    /// «0:03», sin pasar del tope.
    static func reloj(_ segundos: Double) -> String {
        let s = segundos.isFinite ? Int(min(tope, max(0, segundos)).rounded(.down)) : 0
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    /// Lo que va del aro, de 0 a 1 (se llena en el tope).
    static func avance(_ segundos: Double) -> Double {
        guard segundos.isFinite else { return 0 }
        return min(1, max(0, segundos / tope))
    }

    // MARK: - Cinco seguidas

    /// Lo más que una persona pone seguido (Juan, 16-dic-2026: «una sola persona no puede poner más de cinco seguidos. Tiene
    /// que haber otra persona que interactúe para volver a habilitarle»).
    static let seguidas = 5
    /// Lo que se lee junto al botón apagado.
    static let yaPusiste = "Ya pusiste 5 seguidas. Espera a que alguien más hable"
    /// El botón apagado: se encoge un poco y se aclara, con el mismo resorte suave de la goma.
    static let escalaApagado = 0.94
    static let opacidadApagado = 0.4

    /// Cuántas cosas mías van seguidas al final de las historias, desde la última de otra persona. Cuenta toda nota del grupo
    /// (video, voz, foto, texto, Moment). Las borradas ya no están en las historias, así que no cuentan; las líneas de captura
    /// (ClubsCaptura) no son notas: no cuentan ni cortan la racha.
    static func misSeguidas(_ notas: [ClubsNota], yo: String) -> Int {
        let orden = notas.enumerated().sorted { ($0.element.creada, $0.offset) < ($1.element.creada, $1.offset) }.map(\.element)
        var n = 0
        for nota in orden.reversed() {
            guard nota.de == yo else { break }
            n += 1
        }
        return n
    }

    /// ¿Puedo poner algo en el grupo? No con 5 seguidas mías: otra persona tiene que poner algo antes.
    static func puedePoner(_ notas: [ClubsNota], yo: String?) -> Bool {
        guard let yo, !yo.isEmpty else { return true }
        return misSeguidas(notas, yo: yo) < seguidas
    }

    /// El nombre del botón para VoiceOver cuando está apagado.
    static let nombreApagado = "Grabar, apagado. " + yaPusiste

    // MARK: - Las maneras de dejar algo

    /// Con cámara (de fábrica), solo audio, una foto o un texto corto.
    enum Modo: String, CaseIterable, Equatable {
        case camara, audio, foto, texto

        /// Qué nota del grupo queda.
        var tipo: ClubsTipoNota {
            switch self {
            case .camara: return .video
            case .audio: return .voz
            case .foto: return .foto
            case .texto: return .texto
            }
        }

        /// ¿Usa la cámara? ¿El micrófono?
        var usaCamara: Bool { self == .camara || self == .foto }
        var usaMicrofono: Bool { self == .camara || self == .audio }
    }

    /// Qué graba el botón: con cámara de fábrica; con «Solo audio», solo la voz.
    static func modo(soloAudio: Bool) -> Modo { soloAudio ? .audio : .camara }

    /// Qué cámara: de fábrica la frontal (te ves tú); el botón de girar pasa a la de atrás.
    enum Lado: String, Equatable {
        case frontal, trasera
        var otro: Lado { self == .frontal ? .trasera : .frontal }
    }
    static let ladoDeFabrica = Lado.frontal

    // MARK: - El botón

    /// Lo que pasa con el botón.
    enum Fase: Equatable {
        /// Nadie graba.
        case quieto
        /// El dedo está abajo y graba (si suelta antes de 0,3 s, queda grabando sin dedo).
        case manteniendo
        /// Fue un toque: sigue grabando sin dedo y el siguiente toque manda.
        case fija
        /// El dedo subió 56 pt o más: «Suelta para cancelar».
        case cancelando
    }

    /// Lo que hay que hacer después de un toque, un movimiento o un tic del reloj.
    enum Paso: Equatable {
        case nada
        /// Empezar a grabar.
        case empezar
        /// Parar y mandar la nota de estos segundos.
        case mandar(Double)
        /// Parar y tirar: fue de menos de 0,6 s.
        case muyCorta
        /// Parar y tirar: la persona canceló (o iOS cortó el toque mientras mantenía).
        case cancelada
    }

    /// El botón de grabar. Los tiempos `t` son segundos de un mismo reloj (el del teléfono).
    struct Boton: Equatable {
        private(set) var fase: Fase = .quieto
        /// Cuándo empezó a grabar.
        private(set) var desde: Double = 0

        init() {}

        var grabando: Bool { fase != .quieto }

        /// Cuánto lleva grabado, sin pasar del tope.
        func segundos(_ t: Double) -> Double {
            grabando ? min(ClubsGrabarReglas.tope, max(0, t - desde)) : 0
        }

        /// El dedo baja: empieza a grabar o, si había quedado grabando con un toque, para y manda.
        mutating func apretar(_ t: Double) -> Paso {
            switch fase {
            case .quieto:
                fase = .manteniendo
                desde = t
                return .empezar
            case .fija:
                return terminar(t)
            case .manteniendo, .cancelando:
                return .nada
            }
        }

        /// El dedo se mueve: `arriba` son los puntos que subió desde donde tocó (solo mientras mantiene).
        mutating func mover(arriba: Double) {
            guard fase == .manteniendo || fase == .cancelando else { return }
            fase = arriba >= ClubsGrabarReglas.cancelarArriba ? .cancelando : .manteniendo
        }

        /// El dedo sube: un toque deja grabando; si no, manda (o cancela, si estaba en «Suelta para cancelar»).
        mutating func soltar(_ t: Double) -> Paso {
            switch fase {
            case .manteniendo:
                if t - desde < ClubsGrabarReglas.mantener {
                    fase = .fija
                    return .nada
                }
                return terminar(t)
            case .cancelando:
                fase = .quieto
                return .cancelada
            case .quieto, .fija:
                return .nada
            }
        }

        /// iOS cortó el toque (una llamada, un gesto del sistema): si mantenía, se cancela; si había quedado grabando, sigue.
        mutating func interrumpir() -> Paso {
            guard fase == .manteniendo || fase == .cancelando else { return .nada }
            fase = .quieto
            return .cancelada
        }

        /// El reloj avanza: al tope corta sola y manda (si estaba en «Suelta para cancelar», cancela).
        mutating func tic(_ t: Double) -> Paso {
            guard grabando, t - desde >= ClubsGrabarReglas.tope else { return .nada }
            if fase == .cancelando {
                fase = .quieto
                return .cancelada
            }
            return terminar(t)
        }

        /// Se cierra la pantalla o algo falló: deja de grabar sin mandar.
        mutating func parar() { fase = .quieto }

        private mutating func terminar(_ t: Double) -> Paso {
            let d = min(ClubsGrabarReglas.tope, max(0, t - desde))
            fase = .quieto
            return d < ClubsGrabarReglas.corta ? .muyCorta : .mandar(d)
        }
    }

    /// La goma del botón (banco v2): crece al grabar y se encoge en «Suelta para cancelar».
    static func escala(_ f: Fase) -> Double {
        switch f {
        case .quieto: return 1
        case .manteniendo, .fija: return 1.08
        case .cancelando: return 0.92
        }
    }
    /// El resorte de esa goma (respuesta y amortiguación, los del banco).
    static let resorteRespuesta = 0.28
    static let resorteAmortiguacion = 0.72

    // MARK: - Lo que se lee junto al botón

    static let sueltaParaCancelar = "Suelta para cancelar"
    static let cancelada = "Nota cancelada"
    static let muyCorta = "Muy corta: mantén apretado, o toca una vez para empezar"
    static let escribeAlgo = "Escribe algo corto, o mejor deja una nota"
    static let textoEnviado = "Texto enviado al grupo"
    static let fotoEnviada = "Foto subida a las historias del grupo"

    /// Mientras graba: «Cámara 0:03 de 30 s · suelta para enviar» (o «toca para enviar» si quedó grabando con un toque).
    static func pista(_ fase: Fase, modo: Modo, segundos: Double) -> String? {
        switch fase {
        case .quieto: return nil
        case .cancelando: return sueltaParaCancelar
        case .manteniendo, .fija:
            let que = (modo == .audio ? "Audio " : "Cámara ") + reloj(segundos) + " de \(Int(tope)) s"
            return que + (fase == .fija ? " · toca para enviar" : " · suelta para enviar")
        }
    }

    /// Al cambiar «Solo audio».
    static func pistaModo(soloAudio: Bool) -> String { soloAudio ? "Solo audio: se ve tu foto" : "Con cámara (de fábrica)" }

    /// Al mandar: «Nota con video de 0:03 enviada» o, si cortó al tope, «Tope de 30 s: nota de voz de 0:30 enviada».
    static func enviada(_ modo: Modo, segundos: Double) -> String {
        let alTope = segundos >= tope
        let que = modo == .audio ? "nota de voz" : "nota con video"
        let s = max(1, segundos.isFinite ? segundos.rounded() : 1)
        let frase = que + " de " + reloj(s) + " enviada"
        return alTope ? "Tope de \(Int(tope)) s: " + frase : frase.prefix(1).uppercased() + frase.dropFirst()
    }

    /// El nombre del botón para VoiceOver.
    static func nombreBoton(_ modo: Modo, grabando: Bool) -> String {
        if grabando { return "Grabando. Toca para enviar" }
        return (modo == .audio ? "Grabar solo audio" : "Grabar con cámara")
            + ": mantén apretado y suelta para enviar, o toca para empezar y toca otra vez para enviar"
    }

    // MARK: - El texto corto

    /// El texto como se manda: sin espacios de más y hasta 90 letras; nil si quedó vacío.
    static func textoCorto(_ s: String) -> String? {
        let limpio = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !limpio.isEmpty else { return nil }
        return String(limpio.prefix(largoTexto))
    }

    // MARK: - Los permisos

    /// Lo que dijo la persona de un permiso.
    enum Permiso: Equatable { case si, no, preguntar }

    /// Antes de grabar: grabar, pedir los permisos que faltan (y no grabar este toque) o decir cuál falta.
    enum Antes: Equatable { case grabar, pedir, sinCamara, sinMicrofono }

    static func antes(_ modo: Modo, camara: Permiso, microfono: Permiso) -> Antes {
        if modo.usaMicrofono && microfono == .no { return .sinMicrofono }
        if modo.usaCamara && camara == .no { return .sinCamara }
        if (modo.usaMicrofono && microfono == .preguntar) || (modo.usaCamara && camara == .preguntar) { return .pedir }
        return .grabar
    }

    /// Lo que se lee si falta un permiso (nil: no falta nada).
    static func textoPermiso(_ a: Antes) -> String? {
        switch a {
        case .grabar: return nil
        case .pedir: return "Da el permiso y vuelve a grabar"
        case .sinCamara: return "Sin permiso de la cámara: dalo en Ajustes, o enciende «Solo audio»"
        case .sinMicrofono: return "Sin permiso del micrófono: dalo en Ajustes"
        }
    }

    // MARK: - La envolvente (el volumen de la voz)

    /// Lo más bajo que cuenta como voz, en decibeles (más bajo es silencio: nivel 0).
    static let pisoDb: Double = -50

    /// El nivel de 0 a 1 de un trozo de audio con este volumen (RMS de muestras entre -1 y 1).
    static func nivel(rms: Double) -> Float {
        guard rms.isFinite, rms > 0 else { return 0 }
        let db = 20 * log10(rms)
        return Float(min(1, max(0, (db - pisoDb) / -pisoDb)))
    }

    /// Junta las muestras del micrófono en niveles: ClubsModelo.envolventePorSegundo por segundo, hasta el tope.
    struct Envolvente: Equatable {
        /// Cuántas muestras van en cada nivel.
        let porPaso: Int
        private var suma: Double = 0
        private var cuenta = 0
        private(set) var niveles: [Float] = []

        /// `frecuencia`: muestras por segundo del micrófono.
        init(frecuencia: Double) {
            let f = frecuencia.isFinite && frecuencia > 0 ? frecuencia : 44_100
            porPaso = max(1, Int((f / Double(ClubsModelo.envolventePorSegundo)).rounded()))
        }

        /// Lo más que guarda: los niveles del tope.
        static var maximo: Int { Int(ClubsGrabarReglas.tope) * ClubsModelo.envolventePorSegundo }

        /// Agrega muestras (entre -1 y 1). Devuelve el último nivel nuevo, si salió alguno.
        @discardableResult
        mutating func agregar(_ muestras: [Float]) -> Float? {
            var ultimo: Float?
            for m in muestras {
                let v = m.isFinite ? Double(m) : 0
                suma += v * v
                cuenta += 1
                if cuenta >= porPaso {
                    let n = ClubsGrabarReglas.nivel(rms: (suma / Double(cuenta)).squareRoot())
                    if niveles.count < Envolvente.maximo { niveles.append(n) }
                    ultimo = n
                    suma = 0
                    cuenta = 0
                }
            }
            return ultimo
        }

        /// Los niveles de una nota de estos segundos (sin pasar de lo que dura).
        func para(segundos: Double) -> [Float] {
            let n = Int((min(ClubsGrabarReglas.tope, max(0, segundos)) * Double(ClubsModelo.envolventePorSegundo)).rounded(.up))
            return Array(niveles.prefix(n))
        }
    }

    // MARK: - La nota que queda

    /// La nota que se manda al grupo (el servidor le pone su id, quién la mandó y la hora).
    static func nota(_ modo: Modo, segundos: Double, envolvente: [Float], texto: String, palabras: [ClubsPalabra] = [],
                     archivo: String?, ahora: Date) -> ClubsNota {
        let suena = modo.tipo.suena
        let d = suena && segundos.isFinite ? min(tope, max(0, segundos)) : 0
        let maximo = Int((d * Double(ClubsModelo.envolventePorSegundo)).rounded(.up))
        // Las palabras caben en lo que dura la nota; sin ninguna, nil.
        let dichas = palabras.filter { $0.inicio < d }.map { ClubsPalabra(texto: $0.texto, inicio: $0.inicio, duracion: min($0.duracion, d - $0.inicio)) }
        return ClubsNota(id: "", de: "", tipo: modo.tipo, creada: ahora, duracion: d,
                         envolvente: suena ? Array(envolvente.prefix(maximo)) : [], texto: texto, archivo: archivo,
                         dibujo: nil, vista: true, palabras: dichas.isEmpty ? nil : dichas)
    }
}
