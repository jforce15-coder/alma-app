import Foundation

/// La Cámara de Alma, rebanada 1: «del carrete al video» (Juan, 13-dic-2026: «Voy a subir las tomas de la bici en la herramienta
/// de la cámara cuando esté listo»; spec en Hub-Spacioam specs/2026-12-13-camara-de-alma, historias 1 a 7). Lógica pura, sin
/// iOS: se prueba sola en Pruebas/Camara (testflight.yml, «Probar la Cámara de Alma»). La usan CamaraRollos.swift (los rollos
/// guardados), CamaraVista.swift y CamaraEdicion.swift (las pantallas) y CamaraVideo.swift (la vista previa y el video).
///   · Palabras (glosario): **Rollo** (lo que Juan llama «sesión»; nunca «proyecto» ni «álbum»), **Toma** (nunca «clip»),
///     **Mood del rollo**, **Look** y **Gancho**.
///   · Un rollo junta tomas (fotos y videos importados del carrete). Una foto dura 2,5 s con un acercamiento suave; un video se
///     recorta con su inicio y su fin.
///   · Cerrar el rollo: el Mood de un toque (Calma · Nostalgia · Fiesta) pone el look y lo largo de los cortes; el Look (Cine ·
///     Cálida · Suave · Viva · Blanco y negro) lleva grano suave. Cine es el de fábrica (CineReglas).
///   · El gancho de 6 s (Juan, 13-dic-2026): un texto corto de 0 a 6 s, máximo unas 12 palabras, en tres formas con la
///     **inferida** primero (las otras: reflexión y pregunta abierta). Nunca opciones A, B o C ni un llamado a comentar.
///   · Voz encima: subtítulos palabra por palabra con el tiempo de cada palabra (dictado en el teléfono), que se corrigen a mano;
///     título por plantilla (Postal · Cartel · Diario · Fecha · Sin título).
///   · El video: 1080 × 1920 (vertical) a 30 cuadros, sin sonido salvo la voz.
enum CamaraReglas {

    // MARK: - El video

    static let ancho = 1080
    static let alto = 1920
    static let cuadros = 30
    /// Una foto en el video (Juan: «una foto dura 2,5 s con acercamiento suave»).
    static let duracionFoto = 2.5
    /// Lo más corto que puede quedar una toma de video al recortarla.
    static let recorteMinimo = 0.5
    /// El gancho va de 0 a 6 s.
    static let ganchoSegundos = 6.0
    static let ganchoMaxPalabras = 12
    /// El título por plantilla dura lo que la postal del final.
    static let tituloSegundos = 3.0
    /// Lo que más acerca una foto al terminar sus 2,5 s (1 = nada).
    static let zoomFotoMaximo = 1.08

    // MARK: - Rollo y tomas

    enum TipoToma: String, Codable { case foto, video }

    struct Toma: Codable, Identifiable, Equatable {
        var id: UUID
        var tipo: TipoToma
        /// El archivo dentro de la carpeta del rollo (privado, en la app).
        var archivo: String
        /// Lo que dura la toma original (video); 0 en una foto.
        var duracion: Double
        /// El recorte, en segundos de la toma original (video). En una foto, 0 y 2,5.
        var inicio: Double
        var fin: Double
        /// Juan movió las manijas: el Mood ya no cambia este recorte.
        var recorteManual: Bool
        /// Un Moment de la cámara en vivo (rebanada 2, MomentsReglas.swift): ya trae su lento armado. nil en lo de antes.
        var momento: Bool? = nil
        /// El Moment se guardó sin ningún color encima (Juan, 24-dic-2026: «para que todavía se pueda seguir editando»): el
        /// look es una receta que se pone al verlo y al armar el video. nil en los de antes, que ya llevan la luz cálida.
        var neutro: Bool? = nil
        /// La luz de la toma (con la que el Look Cine se adapta), medida al revisarla. nil: se mide al armar.
        var medida: MedidaLuz? = nil
        /// La grabación original, recortada alrededor del Moment, con todos sus cuadros. nil si no cupo o en las de antes.
        var base: Base? = nil
        /// El RAW de la foto (mismo rollo), si se tomó en ese formato: para compartirlo y editarlo a fondo.
        var raw: String? = nil
        /// La zona horaria del teléfono al grabar un Moment («America/Guatemala»): su Session dice «por la tarde» con la hora de
        /// allá aunque después se mire desde otro país. nil en los de antes (se usa la de ahora).
        var zona: String? = nil
        /// El Moment ya está en la app Fotos: el identificador de su copia (MomentsGuardadoReglas). nil: todavía no.
        var enFotos: String? = nil
    }

    /// La grabación base de un Moment: su archivo dentro del rollo, tal como salió de la cámara, y con qué se grabó.
    struct Base: Codable, Equatable {
        var archivo: String
        /// El segundo de la grabación base donde empieza el Moment.
        var inicio: Double
        var fps: Double
        var zoom: Double
        var isoRelativo: Double
        var escala: Double
    }

    /// Lo que se mide de la luz de una toma, todo de 0 a 1 salvo `tinte`: `luz` es el brillo medio y `tinte` hacia dónde tira
    /// lo casi gris (más de 0 = azul, sombra o neblina; menos de 0 = cálido, las lámparas de una casa).
    struct MedidaLuz: Codable, Equatable {
        var luz: Double
        var tinte: Double
        static let neutra = MedidaLuz(luz: 0.45, tinte: 0)
    }

    /// El retoque del rollo (Juan, 24-dic-2026: «después el usuario puede decidir si le cambia el color, el detalle, las
    /// luces»): cada uno de −1 a 1; 0 es lo automático.
    struct Retoque: Codable, Equatable {
        var color = 0.0
        var detalle = 0.0
        var luces = 0.0
        var nada: Bool { color == 0 && detalle == 0 && luces == 0 }
    }

    /// El tope de lo que ocupan las grabaciones base entre todos los rollos, y lo que siempre queda libre en el teléfono. Al
    /// llegar, un Moment nuevo se guarda sin su base (su color se sigue cambiando); nunca se borra una de antes.
    static let baseTope: Int64 = 2_000_000_000
    static let baseLibre: Int64 = 3_000_000_000
    /// Lo que se guarda de más a cada lado del Moment, para poder correrlo después.
    static let baseMargen = 0.75

    static func cabeBase(usado: Int64, nueva: Int64, libre: Int64) -> Bool {
        nueva > 0 && usado + nueva <= baseTope && libre - nueva >= baseLibre
    }

    /// Qué parte de la toma se guarda como base.
    static func tramoBase(inicio: Double, fin: Double, duracion: Double) -> (inicio: Double, fin: Double) {
        (max(0, inicio - baseMargen), min(max(0, duracion), fin + baseMargen))
    }

    /// El Mood del rollo: un toque al cerrarlo pone el look y lo largo de los cortes; después se afina.
    enum Mood: String, Codable, CaseIterable {
        case calma, nostalgia, fiesta

        var nombre: String {
            switch self {
            case .calma: return "Calma"
            case .nostalgia: return "Nostalgia"
            case .fiesta: return "Fiesta"
            }
        }
        var detalle: String {
            switch self {
            case .calma: return "lento y suave"
            case .nostalgia: return "cálido, fluido"
            case .fiesta: return "rápido"
            }
        }
        var look: Look {
            switch self {
            case .calma: return .suave
            case .nostalgia: return .calida
            case .fiesta: return .viva
            }
        }
        /// Lo más largo que queda cada toma de video mientras Juan no la recorta a mano (la ventana va al centro de la toma).
        var corteMaximo: Double {
            switch self {
            case .calma: return 7
            case .nostalgia: return 5
            case .fiesta: return 2.5
            }
        }
    }

    /// El Look: pocos, de película clásica y con grano (Juan: «no tantos efectos, más old school»).
    enum Look: String, Codable, CaseIterable {
        /// Cine va primero y es el de fábrica en un rollo nuevo (Juan, 24-dic-2026: «este debería ser el preset por default»).
        case cine, editorial, calida, suave, viva, byn

        var nombre: String {
            switch self {
            case .cine: return "Cine"
            case .editorial: return "Editorial"
            case .calida: return "Cálida"
            case .suave: return "Suave"
            case .viva: return "Viva"
            case .byn: return "Blanco y negro"
            }
        }
        var ajuste: AjusteLook {
            switch self {
            // El color de Cine es una receta aparte que se adapta a la luz (CineReglas); esto es lo que se ve en vivo, su grano y viñeta.
            case .cine: return AjusteLook(calidez: 0, desvanecido: 0.2, saturacion: 0.92, contraste: 1.03, brillo: -0.015, grano: 0.03, vineta: 0.3, byn: false, teal: 0.07)
            // Luz de tarde, poco contraste y sombras café en vez de negras (el de las Sessions).
            case .editorial: return AjusteLook(calidez: 0.1, desvanecido: 0, saturacion: 0.88, contraste: 1, brillo: 0, grano: 0.028, vineta: 0.2, byn: false, cafe: 1)
            case .calida: return AjusteLook(calidez: 0.6, desvanecido: 0.35, saturacion: 0.95, contraste: 1.04, brillo: 0.01, grano: 0.05, vineta: 0.6, byn: false)
            case .suave: return AjusteLook(calidez: 0.15, desvanecido: 0.6, saturacion: 0.78, contraste: 0.92, brillo: 0.02, grano: 0.04, vineta: 0.35, byn: false)
            case .viva: return AjusteLook(calidez: 0.05, desvanecido: 0, saturacion: 1.22, contraste: 1.08, brillo: 0, grano: 0.035, vineta: 0.3, byn: false)
            case .byn: return AjusteLook(calidez: 0, desvanecido: 0.15, saturacion: 0, contraste: 1.12, brillo: 0, grano: 0.07, vineta: 0.7, byn: true)
            }
        }
    }

    /// Los números del look para Core Image (CamaraVideo.swift), todos de 0 a 1 salvo saturación y contraste (1 = igual):
    /// `calidez` sube el rojo y baja el azul, `desvanecido` levanta los negros (película vieja), `grano` y `vineta` el resto.
    struct AjusteLook: Equatable {
        var calidez: Double
        var desvanecido: Double
        var saturacion: Double
        var contraste: Double
        var brillo: Double
        var grano: Double
        var vineta: Double
        var byn: Bool
        /// Cuánto teal se ve encima de la imagen en vivo (solo la vista previa de Cine).
        var teal = 0.0
        /// Cuánto se vuelven café las sombras y crema lo blanco (`cafeSombra`, `cafeLuz`): 0 nada, 1 todo.
        var cafe = 0.0
    }

    /// A dónde llegan lo negro y lo blanco con `cafe` en 1, en luz lineal (como trabaja Core Image): un café profundo, nunca
    /// negro, y un blanco crema.
    static let cafeSombra = (r: 0.024, g: 0.018, b: 0.011)
    static let cafeLuz = (r: 0.974, g: 0.953, b: 0.911)

    /// Las tres formas del gancho, la inferida primero (Juan, 13-dic-2026).
    enum FormaGancho: String, Codable, CaseIterable {
        case inferida, reflexion, preguntaAbierta

        var nombre: String {
            switch self {
            case .inferida: return "Inferida"
            case .reflexion: return "Reflexión"
            case .preguntaAbierta: return "Pregunta abierta"
            }
        }
        var detalle: String {
            switch self {
            case .inferida: return "la pregunta queda en el aire"
            case .reflexion: return "una frase que resuena"
            case .preguntaAbierta: return "sin respuesta correcta"
            }
        }
        /// El ejemplo que se propone cuando el rollo no tiene gancho (se edita). La inferida es la del primer video de Juan.
        var sugerencia: String {
            switch self {
            case .inferida: return "Primera vez sin rueditas. La bici empieza a temblar."
            case .reflexion: return "Soltar también es una forma de sostener."
            case .preguntaAbierta: return "¿Cuándo fue la última vez que te soltaste?"
            }
        }
    }

    struct Gancho: Codable, Equatable {
        var forma: FormaGancho = .inferida
        /// nil: Juan nunca lo escribió (se usa la sugerencia de la forma). "": eligió «Sin gancho».
        var texto: String? = nil
    }

    /// Una palabra dicha, con su tiempo en el video (el dictado del teléfono da el de cada palabra).
    struct Palabra: Codable, Equatable {
        var texto: String
        var inicio: Double
        var duracion: Double
        var fin: Double { inicio + duracion }
    }

    /// La voz encima: el audio dentro de la carpeta del rollo y sus palabras (corregibles a mano).
    struct Voz: Codable, Equatable {
        var archivo: String
        var duracion: Double
        var palabras: [Palabra]
    }

    enum Plantilla: String, Codable, CaseIterable {
        case postal, cartel, diario, fecha, editorial, sinTitulo

        var nombre: String {
            switch self {
            case .postal: return "Postal"
            case .cartel: return "Cartel"
            case .diario: return "Diario"
            case .fecha: return "Fecha"
            case .editorial: return "Editorial"
            case .sinTitulo: return "Sin título"
            }
        }
        var detalle: String {
            switch self {
            case .postal: return "grande + cursiva"
            case .cartel: return "palabra enorme"
            case .diario: return "una línea"
            case .fecha: return "sello de rollo"
            case .editorial: return "portada y firma"
            case .sinTitulo: return ""
            }
        }
    }

    /// Los textos que pide cada plantilla (la pantalla muestra solo esos).
    enum CampoTitulo: String, CaseIterable { case grande, cursiva, chica }

    struct Titulo: Codable, Equatable {
        var plantilla: Plantilla = .postal
        var grande: String = ""
        var cursiva: String = ""
        var chica: String = ""
    }

    struct Rollo: Codable, Identifiable, Equatable {
        var id: UUID
        var numero: Int
        var creado: Date
        var tomas: [Toma] = []
        var mood: Mood = .nostalgia
        var look: Look = .cine
        /// Lo que Juan cambió a mano. nil: todo automático.
        var retoque: Retoque? = nil
        var gancho = Gancho()
        var voz: Voz? = nil
        var titulo = Titulo()
        /// Un Recopilado (RecopiladoReglas.swift): Moments escogidos de otros rollos. nil en un rollo de siempre.
        var recopilado: Bool? = nil
        /// Lo que dura el fundido entre una toma y la siguiente, en segundos. nil: cortes secos, como siempre.
        var fundido: Double? = nil

        init(id: UUID = UUID(), numero: Int, creado: Date) {
            self.id = id; self.numero = numero; self.creado = creado
        }

        // Un rollo guardado por una versión vieja (sin algún campo) abre con lo de fábrica, no se pierde.
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            id = try c.decode(UUID.self, forKey: .id)
            numero = try c.decodeIfPresent(Int.self, forKey: .numero) ?? 1
            creado = try c.decodeIfPresent(Date.self, forKey: .creado) ?? Date(timeIntervalSince1970: 0)
            tomas = try c.decodeIfPresent([Toma].self, forKey: .tomas) ?? []
            mood = try c.decodeIfPresent(Mood.self, forKey: .mood) ?? .nostalgia
            look = try c.decodeIfPresent(Look.self, forKey: .look) ?? mood.look
            gancho = try c.decodeIfPresent(Gancho.self, forKey: .gancho) ?? Gancho()
            voz = try c.decodeIfPresent(Voz.self, forKey: .voz)
            titulo = try c.decodeIfPresent(Titulo.self, forKey: .titulo) ?? Titulo()
            recopilado = try c.decodeIfPresent(Bool.self, forKey: .recopilado)
            retoque = try c.decodeIfPresent(Retoque.self, forKey: .retoque)
            fundido = try c.decodeIfPresent(Double.self, forKey: .fundido)
        }
    }

    // MARK: - Nombres

    static func dos(_ n: Int) -> String { n < 10 && n >= 0 ? "0\(n)" : "\(n)" }

    /// «Rollo 01» (o «Recopilado 01»: RecopiladoReglas.nombre).
    static func nombre(_ numero: Int, recopilado: Bool = false) -> String { (recopilado ? "Recopilado " : "Rollo ") + dos(numero) }

    /// El nombre de un rollo: «Rollo 01», o «Recopilado 01» si junta Moments de otros rollos.
    static func nombre(_ r: Rollo) -> String { nombre(r.numero, recopilado: r.recopilado == true) }

    /// El número del rollo nuevo: uno más que el más alto (los borrados no se reusan mientras quede uno mayor).
    static func siguienteNumero(_ existentes: [Int]) -> Int { (existentes.max() ?? 0) + 1 }

    // MARK: - Abrir la Cámara (Juan, 14-dic-2026: «Al seleccionar el ícono de la cámara nos vamos directo a ver la cámara»)
    // Tocar Cámara abre la cámara en vivo al instante con un rollo nuevo, sin pantalla previa. Dentro de la cámara, el chip de
    // arriba («Rollo nuevo ▾») deja seguir un rollo anterior o empezar otro. Un rollo nuevo vive solo en memoria hasta su primera
    // toma: si se sale vacío, no queda (nada de rollos vacíos acumulados).

    /// ¿Se escribe el rollo en el teléfono? Un rollo nuevo, solo cuando ya tiene su primera toma; uno anterior, siempre.
    static func seEscribe(_ r: Rollo, nuevo: Bool) -> Bool { !nuevo || !r.tomas.isEmpty }

    /// Vacío: sin tomas ni voz. Al salir de la Cámara (o al cambiar de rollo) y al abrir la app, un rollo vacío no se queda.
    static func vacio(_ r: Rollo) -> Bool { r.tomas.isEmpty && r.voz == nil }

    /// Los rollos que se ofrecen para seguir: los que tienen algo, el más nuevo primero.
    static func paraSeguir(_ rollos: [Rollo]) -> [Rollo] { rollos.filter { !vacio($0) }.sorted { $0.numero > $1.numero } }

    /// Lo que dice el chip de arriba de la cámara: «Rollo nuevo» mientras el nuevo está vacío; después, su nombre.
    static func chip(_ r: Rollo?, nuevo: Bool) -> String {
        guard let r else { return "Rollo nuevo" }
        return nuevo && vacio(r) ? "Rollo nuevo" : nombre(r)
    }

    /// El sello de la plantilla Fecha: «ROLLO 01 · 13 12 26».
    static func sello(numero: Int, fecha: Date, calendario: Calendar = .current) -> String {
        let c = calendario.dateComponents([.day, .month, .year], from: fecha)
        return "ROLLO " + dos(numero) + " · " + dos(c.day ?? 1) + " " + dos(c.month ?? 1) + " " + dos((c.year ?? 2000) % 100)
    }

    static let meses = ["ENERO", "FEBRERO", "MARZO", "ABRIL", "MAYO", "JUNIO", "JULIO", "AGOSTO", "SEPTIEMBRE", "OCTUBRE", "NOVIEMBRE", "DICIEMBRE"]

    /// La línea chica que se pone sola si Juan no la escribe: «ROLLO 01 · DICIEMBRE».
    static func lineaChica(numero: Int, fecha: Date, calendario: Calendar = .current) -> String {
        let m = calendario.component(.month, from: fecha)
        return "ROLLO " + dos(numero) + " · " + meses[max(0, min(11, m - 1))]
    }

    /// «5 tomas», «1 toma», «Vacío».
    static func cuantas(_ n: Int) -> String { n == 0 ? "Vacío" : n == 1 ? "1 toma" : "\(n) tomas" }

    /// «2,5 s», «12 s», «1:05».
    static func segundos(_ s: Double) -> String {
        let s = max(0, s)
        if s >= 60 { let t = Int(s.rounded()); return "\(t / 60):" + dos(t % 60) }
        if s < 10 {
            let d = (s * 10).rounded() / 10
            return d == d.rounded() ? "\(Int(d)) s" : String(format: "%.1f", d).replacingOccurrences(of: ".", with: ",") + " s"
        }
        return "\(Int(s.rounded())) s"
    }

    // MARK: - Tomas: alta, recorte, orden

    /// La ventana que pone el Mood a un video que Juan no recortó: al centro de la toma, de lo que dé el corte máximo.
    static func ventana(duracion: Double, mood: Mood) -> (inicio: Double, fin: Double) {
        let d = max(0, duracion)
        let largo = min(d, mood.corteMaximo)
        let inicio = (d - largo) / 2
        return (inicio, inicio + largo)
    }

    static func nuevaToma(id: UUID = UUID(), tipo: TipoToma, archivo: String, duracion: Double, mood: Mood) -> Toma {
        switch tipo {
        case .foto:
            return Toma(id: id, tipo: .foto, archivo: archivo, duracion: 0, inicio: 0, fin: duracionFoto, recorteManual: false)
        case .video:
            let v = ventana(duracion: duracion, mood: mood)
            return Toma(id: id, tipo: .video, archivo: archivo, duracion: max(0, duracion), inicio: v.inicio, fin: v.fin, recorteManual: false)
        }
    }

    /// Un Moment entra entero (ya trae su lento armado: normal → lento → normal) y el Mood no lo corta; las manijas sí.
    static func tomaMoment(id: UUID = UUID(), archivo: String, duracion: Double) -> Toma {
        let d = max(0, duracion)
        return Toma(id: id, tipo: .video, archivo: archivo, duracion: d, inicio: 0, fin: d, recorteManual: true, momento: true)
    }

    /// Las manijas de inicio y fin: dentro de la toma y nunca más corta que `recorteMinimo` (una toma más corta queda entera).
    /// Queda como recorte de Juan: el Mood ya no lo cambia.
    static func recortar(_ t: Toma, inicio: Double, fin: Double) -> Toma {
        guard t.tipo == .video else { return t }
        var r = t
        let d = max(0, t.duracion)
        let minimo = min(recorteMinimo, d)
        var i = max(0, min(inicio, d))
        var f = max(0, min(fin, d))
        if f < i { swap(&i, &f) }
        if f - i < minimo {
            // Se mueve la manija que no se tocó lo justo; contra la orilla, la otra.
            f = min(d, i + minimo)
            i = max(0, f - minimo)
        }
        r.inicio = i; r.fin = f; r.recorteManual = true
        return r
    }

    /// Cambiar el Mood: pone su look y rehace la ventana de los videos que Juan no recortó a mano.
    static func aplicarMood(_ r: Rollo, _ m: Mood) -> Rollo {
        var n = r
        n.mood = m
        n.look = m.look
        n.tomas = r.tomas.map { t in
            guard t.tipo == .video, !t.recorteManual else { return t }
            var c = t
            let v = ventana(duracion: t.duracion, mood: m)
            c.inicio = v.inicio; c.fin = v.fin
            return c
        }
        return n
    }

    /// Lo que dura la toma en el video.
    static func duracionUtil(_ t: Toma) -> Double {
        t.tipo == .foto ? duracionFoto : max(0, t.fin - t.inicio)
    }

    /// Arrastrar una toma de la tira y soltarla sobre otra: queda en el lugar de esa otra (las demás se corren).
    static func mover<T>(_ a: [T], desde: Int, hacia: Int) -> [T] {
        guard a.indices.contains(desde), desde != hacia else { return a }
        var r = a
        let x = r.remove(at: desde)
        r.insert(x, at: max(0, min(hacia, r.count)))
        return r
    }

    /// Un tramo del video: qué toma va, cuándo en el video y qué parte de la toma original.
    struct Tramo: Equatable {
        var indice: Int
        var tipo: TipoToma
        var desde: Double
        var hasta: Double
        var fuenteInicio: Double
        var fuenteFin: Double
        var duracion: Double { hasta - desde }
    }

    /// Las tomas una tras otra, en el orden de la tira. Las de duración 0 no entran. Con `fundido`, cada una empieza un poco antes
    /// de que termine la de antes; sin él, cortes secos.
    static func linea(_ tomas: [Toma], fundido: Double = 0) -> [Tramo] {
        var r: [Tramo] = []
        var t = 0.0
        for (i, toma) in tomas.enumerated() {
            let d = duracionUtil(toma)
            guard d > 0 else { continue }
            if let antes = r.last { t -= cruce(antes.duracion, d, fundido) }
            let fi = toma.tipo == .foto ? 0 : toma.inicio
            r.append(Tramo(indice: i, tipo: toma.tipo, desde: t, hasta: t + d, fuenteInicio: fi, fuenteFin: fi + d))
            t += d
        }
        return r
    }

    /// Lo que se enciman dos tomas seguidas: el fundido pedido, sin pasar de un tercio de la más corta (así una toma nunca se
    /// funde con dos a la vez).
    static func cruce(_ a: Double, _ b: Double, _ fundido: Double) -> Double { max(0, min(fundido, min(a, b) / 3)) }

    /// De 0 a 1 sin golpes: lento al empezar y al terminar.
    static func suave(_ x: Double) -> Double {
        let p = max(0, min(1, x))
        return p * p * (3 - 2 * p)
    }

    static func duracionTotal(_ tomas: [Toma]) -> Double { tomas.reduce(0) { $0 + duracionUtil($1) } }

    // MARK: - El gancho de 6 s

    static func palabras(_ texto: String) -> [String] {
        texto.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init)
    }

    /// El texto que va en el video: lo que escribió Juan; si nunca lo escribió, la sugerencia de la forma.
    static func textoGancho(_ g: Gancho) -> String {
        (g.texto ?? g.forma.sugerencia).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    enum ProblemaGancho: Equatable {
        case largo(Int)
        case opciones
        case comentar

        var texto: String {
            switch self {
            case .largo(let n): return "Máximo unas \(ganchoMaxPalabras) palabras (llevas \(n))."
            case .opciones: return "Sin opciones A, B o C: deja la pregunta en el aire."
            case .comentar: return "Sin pedir comentarios: que la escena hable."
            }
        }
    }

    /// nil si el gancho sirve (vacío también: es «Sin gancho»). Rechaza opciones A/B/C y cualquier llamado a comentar.
    static func validarGancho(_ texto: String) -> ProblemaGancho? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.range(of: "coment", options: [.caseInsensitive, .diacriticInsensitive]) != nil { return .comentar }
        let opciones = [
            #"(?i)(^|[\s¿¡("“«])(opci[oó]n\s+)?[abc]\s*[\)\]:]"#,   // «A) …», «b: …», «opción C: …»
            #"(?i)\bopci[oó]n(es)?\s+[abc]\b"#,                       // «la opción A»
            #"\b[ABC]\s*(,|/|\bo\b|\by\b)\s*[ABC]\b"#,                // «¿A o B?», «A/B», «A, B o C»
        ]
        for p in opciones where t.range(of: p, options: .regularExpression) != nil { return .opciones }
        let n = palabras(t).count
        if n > ganchoMaxPalabras { return .largo(n) }
        return nil
    }

    /// De 0 a 6 s (o hasta donde dure el video). nil sin video o sin texto.
    static func tramoGancho(total: Double, texto: String) -> (inicio: Double, fin: Double)? {
        guard total > 0, !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (0, min(ganchoSegundos, total))
    }

    // MARK: - El título por plantilla

    static func campos(_ p: Plantilla) -> [CampoTitulo] {
        switch p {
        case .postal: return [.grande, .cursiva, .chica]
        case .cartel: return [.cursiva, .grande, .chica]
        case .editorial: return [.grande, .cursiva, .chica]
        case .diario: return [.cursiva]
        case .fecha, .sinTitulo: return []
        }
    }

    /// ¿La plantilla tiene algo que pintar? Fecha siempre (el sello sale solo); las demás, con algún texto suyo escrito.
    static func tituloVisible(_ t: Titulo) -> Bool {
        switch t.plantilla {
        case .sinTitulo: return false
        case .fecha: return true
        case .postal, .cartel, .editorial: return !(t.grande + t.cursiva).trimmingCharacters(in: .whitespaces).isEmpty
        case .diario: return !t.cursiva.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    /// El título es la postal del final: los últimos 3 s, nunca encima del gancho. Si el video no da para al menos 1 s después
    /// del gancho, el título no sale (el gancho manda).
    static func tramoTitulo(total: Double, finGancho: Double?) -> (inicio: Double, fin: Double)? {
        guard total > 0 else { return nil }
        let inicio = max(finGancho ?? 0, total - tituloSegundos)
        guard total - inicio >= 1 else { return nil }
        return (inicio, total)
    }

    // MARK: - Portada y firma (la plantilla Editorial)

    static let portadaSegundos = 3.2
    static let firmaSegundos = 2.4
    /// Lo que tardan en entrar y salir la portada y la firma.
    static let entradaEditorial = 0.8

    /// La portada va al empezar. Con gancho no sale (un solo texto por pantalla: el gancho manda).
    static func tramoPortada(total: Double, conGancho: Bool) -> (inicio: Double, fin: Double)? {
        guard total >= 2, !conGancho else { return nil }
        return (0, min(portadaSegundos, total * 0.5))
    }

    /// La firma va en el respiro del final, sobre crema. Nunca encima del gancho.
    static func tramoFirma(total: Double, finGancho: Double?) -> (inicio: Double, fin: Double)? {
        guard total >= 2 else { return nil }
        let inicio = max(finGancho ?? 0, total - min(firmaSegundos, total * 0.35))
        return total - inicio >= 0.7 ? (inicio, total) : nil
    }

    /// Cuánto se ve la portada en el segundo `t`: entra y sale suave.
    static func opacidadPortada(_ t: Double, inicio: Double, fin: Double) -> Double {
        guard t >= inicio, t < fin else { return 0 }
        let entra = min(entradaEditorial, (fin - inicio) / 3)
        return suave((t - inicio) / entra) * suave((fin - t) / entra)
    }

    /// Cuánto se ve la firma: entra suave y se queda hasta el final.
    static func opacidadFirma(_ t: Double, inicio: Double, fin: Double) -> Double {
        guard t >= inicio else { return 0 }
        return suave((t - inicio) / min(entradaEditorial, max(0.1, (fin - inicio) / 2)))
    }

    /// El texto de la firma: el título en una sola línea.
    static func firma(_ t: Titulo) -> String {
        [t.grande, t.cursiva].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: - Subtítulos palabra por palabra

    /// Una línea de subtítulos: las palabras `desde ..< desde + cuenta` de la voz.
    struct LineaSub: Equatable {
        var desde: Int
        var cuenta: Int
        var inicio: Double
        var fin: Double
    }

    /// Lo que queda en pantalla después de la última palabra de una línea.
    static let subQueda = 0.5
    /// Una pausa así de larga corta la línea.
    static let subPausa = 0.7

    /// Agrupa las palabras en líneas cortas (hasta 4 palabras o 26 letras); corta también en un punto, una coma o una pausa.
    static func lineas(_ ps: [Palabra], maxPalabras: Int = 4, maxLetras: Int = 26) -> [LineaSub] {
        var r: [LineaSub] = []
        var desde = 0
        while desde < ps.count {
            var n = 1
            var letras = ps[desde].texto.count
            while desde + n < ps.count && n < maxPalabras {
                let prev = ps[desde + n - 1]
                let sig = ps[desde + n]
                if let u = prev.texto.last, ".,;:?!…".contains(u) { break }
                if sig.inicio - prev.fin > subPausa { break }
                if letras + 1 + sig.texto.count > maxLetras { break }
                letras += 1 + sig.texto.count
                n += 1
            }
            let ultima = ps[desde + n - 1]
            r.append(LineaSub(desde: desde, cuenta: n, inicio: ps[desde].inicio, fin: ultima.fin + subQueda))
            desde += n
        }
        // Una línea no se queda encima de la siguiente.
        for i in r.indices.dropLast() where r[i].fin > r[i + 1].inicio { r[i].fin = max(r[i].inicio, r[i + 1].inicio) }
        return r
    }

    /// El texto de una línea.
    static func texto(_ l: LineaSub, _ ps: [Palabra]) -> String {
        ps[l.desde ..< min(ps.count, l.desde + l.cuenta)].map(\.texto).joined(separator: " ")
    }

    /// Qué línea va en el segundo `t` y cuántas de sus palabras ya se dijeron (salen una por una). nil: ninguna.
    static func subtitulo(en t: Double, _ ls: [LineaSub], _ ps: [Palabra]) -> (indice: Int, visibles: Int)? {
        guard let i = ls.firstIndex(where: { t >= $0.inicio && t < $0.fin }) else { return nil }
        let l = ls[i]
        let dichas = ps[l.desde ..< min(ps.count, l.desde + l.cuenta)].filter { $0.inicio <= t }.count
        return (i, max(1, dichas))
    }

    /// Corregir a mano una línea: las palabras nuevas se reparten en el mismo tiempo, según lo largo de cada una.
    static func corregir(_ ps: [Palabra], linea l: LineaSub, texto: String) -> [Palabra] {
        guard l.desde >= 0, l.desde + l.cuenta <= ps.count, l.cuenta > 0 else { return ps }
        let viejas = Array(ps[l.desde ..< l.desde + l.cuenta])
        let ini = viejas.first!.inicio
        let fin = max(ini, viejas.last!.fin)
        let hechas = repartir(texto, desde: ini, hasta: fin)
        return Array(ps[0 ..< l.desde]) + hechas + Array(ps[(l.desde + l.cuenta)...])
    }

    /// Reparte un texto en el tiempo `desde ... hasta`, según lo largo de cada palabra (corregir a mano, o escribir los
    /// subtítulos sin dictado).
    static func repartir(_ texto: String, desde ini: Double, hasta fin: Double) -> [Palabra] {
        let nuevas = palabras(texto)
        guard !nuevas.isEmpty else { return [] }
        let largo = max(0, fin - ini)
        let pesos = nuevas.map { Double($0.count + 1) }
        let total = pesos.reduce(0, +)
        var r: [Palabra] = []
        var t = ini
        for (k, w) in nuevas.enumerated() {
            let d = largo * pesos[k] / total
            r.append(Palabra(texto: w, inicio: t, duracion: d))
            t += d
        }
        return r
    }

    /// Las palabras del dictado que caben en el video (la voz se corta donde termina el video).
    static func palabrasEnVideo(_ ps: [Palabra], total: Double) -> [Palabra] {
        ps.filter { $0.inicio < total && !$0.texto.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    // MARK: - Encuadre y movimiento

    /// Llenar el cuadro vertical sin bandas negras: la escala y el corrimiento para centrar una imagen de `w × h` en `W × H`.
    static func llenar(w: Double, h: Double, W: Double = Double(ancho), H: Double = Double(alto)) -> (escala: Double, dx: Double, dy: Double) {
        guard w > 0, h > 0 else { return (1, 0, 0) }
        let e = max(W / w, H / h)
        return (e, (W - w * e) / 2, (H - h * e) / 2)
    }

    /// El acercamiento suave de una foto: de 1 a 1,08 a lo largo de su tiempo, lento al empezar y al terminar.
    static func zoomFoto(t: Double, duracion: Double = duracionFoto) -> Double {
        guard duracion > 0 else { return 1 }
        return 1 + (zoomFotoMaximo - 1) * suave(t / duracion)
    }

    /// Hacia dónde está girado un video según su transformación (a, b, c, d) de iOS.
    enum Giro: Equatable { case arriba, derecha, izquierda, abajo }

    static func giro(a: Double, b: Double, c: Double, d: Double) -> Giro {
        if abs(a) < 0.5 && abs(d) < 0.5 { return b > 0 ? .derecha : .izquierda }
        return a < 0 ? .abajo : .arriba
    }

    /// El tamaño ya girado (un video vertical del iPhone viene acostado con giro a la derecha).
    static func tamanoGirado(w: Double, h: Double, _ g: Giro) -> (w: Double, h: Double) {
        g == .derecha || g == .izquierda ? (h, w) : (w, h)
    }
}
