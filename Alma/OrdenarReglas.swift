import Foundation

/// Ordenar el teléfono (Juan, 14-dic-2026: «la memoria de mi iPhone está llena»): la lógica pura de qué tipo y qué carpeta le
/// toca a cada foto y a cada archivo, qué se sugiere para eliminar, el nombre claro y el espacio que se libera. Sin PhotoKit ni
/// archivos: OrdenarFotos.swift y OrdenarArchivos.swift leen el teléfono y le pasan aquí solo números, fechas y etiquetas.
/// Nada de esto sale del teléfono. Alma nunca borra sola: aquí solo se SUGIERE; borrar fotos lo confirma Juan y luego iOS, y
/// los archivos nunca se borran (van a «Para revisar · eliminar»). Pruebas: Pruebas/Ordenar/main.swift.
enum OrdenarReglas {

    // MARK: - Carpetas de Fotos (álbumes; agregar a un álbum no ocupa espacio ni mueve el original)

    static let carpetaPorAnio = "Alma · Por año"
    static let carpetaPorTipo = "Alma · Por tipo"
    /// Por categorías (Juan, 16-dic-2026: «no deberíamos de clasificar por año, sino… por tipo, por categoría»): un álbum por
    /// categoría dentro de esta carpeta, 2 niveles y sin años (CategoriasReglas).
    static let carpetaCategorias = "Alma · Categorías"
    /// Álbum suelto (y carpeta en Archivos) con lo sugerido: Juan lo revisa antes de eliminar.
    static let paraRevisar = "Para revisar · eliminar"
    static let albumParaRevisar = "Alma · " + paraRevisar

    /// Capturas de pantalla de más de estos días se sugieren para eliminar (fotos y archivos).
    static let diasCaptura = 30

    enum TipoFoto: String, CaseIterable, Codable {
        case capturas, videos, documentos, casa, comida, personas, paisajes, otros

        /// El nombre del álbum dentro de «Alma · Por tipo».
        var album: String {
            switch self {
            case .capturas: return "Capturas"
            case .videos: return "Videos"
            case .documentos: return "Documentos"
            case .casa: return "Casa y apartamentos"
            case .comida: return "Comida"
            case .personas: return "Personas"
            case .paisajes: return "Paisajes"
            case .otros: return "Otros"
            }
        }

        /// El nombre de su categoría de fábrica en «Alma · Categorías» (supuesto S6 del spec «Ordenar por categorías»): las
        /// primeras las arma Alma sola con lo que ve Vision; las finas («Bancos», «Cocina de la casa del lago») las crea el
        /// usuario. Aquí y no en CategoriasReglas para que OrdenarReglas se siga compilando sola (CategoriasReglas.deFabrica
        /// la usa: un solo lugar para los nombres).
        var categoria: String {
            switch self {
            case .capturas: return "Capturas"
            case .videos: return "Videos"
            case .documentos: return "Documentos"
            case .casa: return "Casa y diseño"
            case .comida: return "Comida"
            case .personas: return "Personas y familia"
            case .paisajes: return "Paisajes"
            case .otros: return "Otros"
            }
        }
    }

    /// Lo que OrdenarFotos lee de cada foto o video (PHAsset): números, fechas y las etiquetas de Vision. Nada más.
    struct Foto: Equatable {
        var id: String
        var fecha: Date?
        var bytes: Int64
        var ancho: Int = 0
        var alto: Int = 0
        var esVideo = false
        var duracion: Double = 0
        var esCaptura = false
        var esSelfie = false
        var esLive = false
        var esFavorita = false
        /// Ráfaga: el mismo id para todas las fotos de una ráfaga; `elegidaRafaga` = la que Juan (o iOS) eligió.
        var rafaga: String? = nil
        var elegidaRafaga = false
        /// VNClassifyImageRequest (identificador, confianza 0…1); vacío si aún no se miró o no se pudo.
        var etiquetas: [EtiquetaVision] = []
        /// El tipo que Vision ya dio en un análisis anterior (guardado solo en este teléfono, OrdenarFotos); vale si no hay etiquetas.
        var tipoGuardado: TipoFoto? = nil
        /// false: `bytes` es un cálculo por píxeles o duración (pesoEstimado), aún no lo que ocupa de verdad. Leer rápido
        /// (Juan, 15-dic-2026) pesa de verdad solo lo que se puede sugerir (porPesar); el resto, después y sin esperar.
        var pesoExacto = true
        /// Limpieza segura (Juan, 15-dic-2026), del índice de fotos de este teléfono (Vista). `caras`: cuántas caras vio Vision
        /// (VNDetectFaceRectanglesRequest, sin saber de quién son); nil = Vision aún no la miró o no pudo, y entonces la foto
        /// está protegida (mejor guardar de más). `estetica` (−1…1) y `utilitaria`: solo desde iOS 18
        /// (VNCalculateImageAestheticsScoresRequest); nil en iOS 17. `conUbicacion`: PHAsset.location (si hay, no dónde).
        var caras: Int? = nil
        var estetica: Double? = nil
        var utilitaria: Bool? = nil
        var conUbicacion = false
        /// Dónde se tomó, redondeado a ~100 m (`lugar(lat:lng:)`), solo en memoria: para proponer Viajes
        /// (CategoriasPropuestasReglas). nil si la foto no lo trae.
        var lugar: Lugar? = nil
        /// Buscar con palabras (T4 de «Ordenar por categorías»): las palabras leídas de una captura o un documento, ya
        /// normalizadas (palabrasLeidas, como mucho 40). nil = aún no se leyó; vacío = se leyó y no había texto.
        var palabras: [String]? = nil
        /// Liberar espacio (Juan, 18-dic-2026). `enAlbumUsuario`: está en un álbum que armó la persona (no uno de Alma ni de
        /// una app): está protegida. `deApp`: está en el álbum de una app (WhatsApp, Telegram, Instagram, Descargas…), es
        /// algo guardado, no algo que la persona tomó (memes, referencias).
        var enAlbumUsuario = false
        var deApp = false
    }

    struct EtiquetaVision: Equatable, Codable {
        var id: String
        var confianza: Double
        init(_ id: String, _ confianza: Double) { self.id = id; self.confianza = confianza }
        /// Corto en el índice de fotos (son decenas de miles).
        enum CodingKeys: String, CodingKey { case id = "i", confianza = "c" }
    }

    /// Confianza mínima de una etiqueta de Vision para que cuente.
    static let confianzaMinima = 0.3

    /// Palabras de los identificadores de Vision que llevan a cada tipo (se buscan como partes del identificador, sin acentos ni
    /// mayúsculas: «interior_room», «sunset_sunrise»…). El orden importa en un empate: documentos antes que casa (un papel sobre
    /// una mesa) y comida antes que casa (un plato en la cocina).
    static let palabras: [(TipoFoto, [String])] = [
        (.documentos, ["document", "receipt", "paper", "text", "handwriting", "screenshot", "menu", "letter", "book", "whiteboard", "poster", "sign", "id_card", "credit_card", "ticket"]),
        (.comida, ["food", "dish", "meal", "dessert", "fruit", "vegetable", "drink", "beverage", "coffee", "bread", "pizza", "cake", "salad", "sushi", "wine", "cocktail", "breakfast", "burger", "pasta", "soup", "meat", "seafood", "cheese", "baked_goods"]),
        (.casa, ["interior", "room", "kitchen", "bedroom", "bathroom", "living", "furniture", "sofa", "couch", "bed", "house", "apartment", "building", "window", "door", "lamp", "toilet", "sink", "shower", "balcony", "pool", "stairs", "hallway", "home", "hotel"]),
        (.personas, ["people", "person", "adult", "child", "baby", "portrait", "selfie", "crowd", "face", "wedding", "teen", "group", "family"]),
        (.paisajes, ["landscape", "mountain", "beach", "sky", "sunset", "sunrise", "ocean", "sea", "lake", "forest", "tree", "nature", "waterfall", "desert", "snow", "river", "field", "cityscape", "garden", "volcano", "cloud", "park", "shore", "hill", "flower"]),
    ]

    /// El tipo de una foto: captura y video mandan (son lo que más pesa y lo que más sobra); una selfie es Personas; si no, el
    /// tipo con más confianza sumada en sus etiquetas de Vision; sin etiquetas que alcancen, Otros.
    static func tipo(_ f: Foto) -> TipoFoto {
        if f.esCaptura { return .capturas }
        if f.esVideo { return .videos }
        if f.esSelfie { return .personas }
        // El tipo guardado manda: se calculó con todas las etiquetas; el índice guarda solo las principales.
        if let t = f.tipoGuardado { return t }
        return tipo(etiquetas: f.etiquetas)
    }

    /// Si el identificador de Vision tiene una de estas palabras (como parte entera: «cardboard» no es «card»).
    static func coincide(_ id: String, _ ps: [String]) -> Bool {
        let entero = id.lowercased()
        let partes = Set(entero.split(whereSeparator: { !$0.isLetter }).map(String.init))
        return ps.contains(where: { partes.contains($0) || ($0.contains("_") && entero.contains($0)) })
    }

    static func tipo(etiquetas: [EtiquetaVision]) -> TipoFoto {
        var puntos: [TipoFoto: Double] = [:]
        for e in etiquetas where e.confianza >= confianzaMinima {
            for (t, ps) in palabras where coincide(e.id, ps) {
                puntos[t, default: 0] += e.confianza
                break   // una etiqueta cuenta para un solo tipo: el primero en el orden
            }
        }
        var mejor: (TipoFoto, Double)? = nil
        for (t, _) in palabras {
            guard let p = puntos[t] else { continue }
            if mejor == nil || p > mejor!.1 { mejor = (t, p) }
        }
        return mejor?.0 ?? .otros
    }

    /// El álbum de año («2026»); sin fecha, «Sin fecha».
    static func album(anio fecha: Date?) -> String {
        guard let f = fecha else { return "Sin fecha" }
        return String(calendario.component(.year, from: f))
    }

    // MARK: - Sugerir para eliminar (fotos)

    enum Motivo: String, Codable, CaseIterable {
        case capturaVieja, descargaVieja, duplicado, rafaga, repetido, comprimidoViejo, malaCalidad

        var texto: String {
            switch self {
            case .capturaVieja: return "Captura de más de \(OrdenarReglas.diasCaptura) días"
            case .descargaVieja: return "Meme o imagen guardada de más de \(OrdenarReglas.diasDescarga) días"
            case .malaCalidad: return "Borrosa o de mala calidad"
            case .duplicado: return "Repetida (se queda la mejor)"
            case .rafaga: return "De una ráfaga (se queda la elegida)"
            case .repetido: return "Archivo repetido (se queda el más antiguo)"
            case .comprimidoViejo: return "Comprimido de hace más de un año"
            }
        }
    }

    struct Sugerencia: Equatable {
        var id: String
        var motivo: Motivo
        var bytes: Int64
    }

    /// Lo que se sugiere eliminar: capturas y descargas probables de más de 30 días, duplicados (se queda la mejor) y ráfagas
    /// sobrantes (se queda la elegida). Nunca una foto protegida (protegida: favoritas, personas, paisajes, arte, bonitas…).
    /// Una foto sale una sola vez, con el primer motivo. Juan revisa y quita las que quiere guardar.
    static func sugerencias(_ fotos: [Foto], hoy: Date) -> [Sugerencia] {
        var r: [Sugerencia] = []
        var ya = Set<String>()
        func poner(_ f: Foto, _ m: Motivo) {
            guard !ya.contains(f.id), let s = sugerencia(f, m) else { return }
            ya.insert(f.id); r.append(s)
        }
        for f in fotos where f.esCaptura && esVieja(f.fecha, dias: diasCaptura, hoy: hoy) { poner(f, .capturaVieja) }
        for f in fotos where esVieja(f.fecha, dias: diasDescarga, hoy: hoy) && descargaProbable(f) { poner(f, .descargaVieja) }
        for g in duplicados(fotos) { for f in g.dropFirst() { poner(f, .duplicado) } }
        for g in rafagasSobrantes(fotos) { poner(g, .rafaga) }
        for f in fotos where bajaCalidad(f) && esVieja(f.fecha, dias: diasCaptura, hoy: hoy) { poner(f, .malaCalidad) }
        return r
    }

    /// La ÚNICA puerta para sugerir eliminar una foto: si está protegida no hay sugerencia. Armar una Sugerencia va una sola
    /// vez en Alma/, aquí y en la misma línea que protegida (check en testflight.yml, «Probar Ordenar el teléfono»).
    static func sugerencia(_ f: Foto, _ m: Motivo) -> Sugerencia? {
        protegida(f, m) ? nil : Sugerencia(id: f.id, motivo: m, bytes: f.bytes)
    }

    /// Protegida para este motivo (Juan, 18-dic-2026: «evitar siempre que se eliminen fotografías de recuerdos o fotografías
    /// que la persona tomó»): lo siempre protegido (protegida(f)) y, además, lo que la persona tomó con la cámara, salvo una
    /// copia que sobra (repetida o de ráfaga: la mejor se queda) o una de mala calidad. La usa la única puerta (sugerencia).
    static func protegida(_ f: Foto, _ m: Motivo) -> Bool {
        if protegida(f) { return true }
        if m == .malaCalidad { return !bajaCalidad(f) }
        guard tomadaPorLaPersona(f) else { return false }
        return !(m == .duplicado || m == .rafaga)
    }

    /// Una foto o un video que la persona tomó con la cámara: no es captura ni algo guardado de una app, y tiene ubicación,
    /// medidas de cámara, es Live o es video. Lo que se guarda de internet casi nunca tiene nada de eso.
    static func tomadaPorLaPersona(_ f: Foto) -> Bool {
        guard !f.esCaptura, !f.deApp else { return false }
        return f.esVideo || f.esLive || f.conUbicacion || medidasDeCamara(ancho: f.ancho, alto: f.alto)
    }

    /// Nota de estética (iOS 18) hasta la que una foto es borrosa, oscura o movida.
    static let notaMala = -0.4

    /// De mala calidad: una foto (no video) que Vision miró, sin caras, con nota de estética de −0,4 o menos y que no es
    /// utilitaria (un papel o una pizarra no se juzga por bonito). Sin nota (iOS 17 o sin mirar) nunca es de mala calidad.
    static func bajaCalidad(_ f: Foto) -> Bool {
        guard !f.esVideo, !f.esCaptura, f.caras == 0, let e = f.estetica, f.utilitaria != true else { return false }
        return e <= notaMala
    }

    // MARK: - Foto protegida (Juan, 15-dic-2026: «NUNCA se borran arte, fotos bonitas, paisajes, fotografías ni fotos de
    // personas. Sí desechar capturas y descargas que se acumulan y ya no sirven.»). Seiri de las 5S: separar.

    /// Palabras de Vision de arte (las de personas y paisajes son las de `palabras`).
    static let palabrasArte = ["art", "artwork", "painting", "sculpture", "statue", "drawing", "sketch", "illustration", "illustrations",
                               "mural", "graffiti", "museum", "mosaic", "calligraphy", "flowers"]
    /// Lo que Vision ve en una foto que la protege: personas, paisajes y naturaleza (flores incluidas) y arte.
    static let palabrasProtegen: [String] = {
        var r = palabrasArte
        for (t, ps) in palabras where t == .personas || t == .paisajes { r += ps }
        return r
    }()
    /// Nota de estética (VNCalculateImageAestheticsScoresRequest, de −1 a 1, iOS 18) desde la que una foto es «bonita».
    static let notaBonita = 0.5

    /// Una foto protegida NUNCA se sugiere para eliminar, por ningún motivo (ni repetida ni de ráfaga): favorita, selfie, en un
    /// álbum de la persona, Live Photo, con caras, con etiquetas de personas, paisaje, arte o flores o con nota de estética de
    /// 0,5 o más. Sin mirar (Vision aún no la vio, o no pudo: solo en iCloud) también: mejor guardar de más. La foto de cámara
    /// (antes, «con ubicación») la cuida protegida(f, motivo): solo puede salir como copia repetida o de mala calidad.
    static func protegida(_ f: Foto) -> Bool {
        if f.esFavorita || f.esSelfie { return true }
        // Juan, 18-dic-2026: lo que está en un álbum que armó la persona y los Live Photos (momentos, eventos), nunca.
        if f.enAlbumUsuario { return true }
        if f.esLive && !f.esCaptura { return true }
        guard let caras = f.caras else { return true }
        if caras > 0 { return true }
        if let e = f.estetica, e >= notaBonita { return true }
        if f.tipoGuardado == .personas || f.tipoGuardado == .paisajes { return true }
        return f.etiquetas.contains { $0.confianza >= confianzaMinima && coincide($0.id, palabrasProtegen) }
    }

    /// Una descarga se sugiere desde los mismos días que una captura (supuesto S3 del spec «Ordenar por temas y proyectos»).
    static var diasDescarga: Int { diasCaptura }

    /// Medidas de una cámara de iPhone: 4:3, 16:9 o cuadrada con el lado largo de 2 000 px o más, o una panorámica. Una
    /// descarga (la web, un meme, un PDF hecho foto) casi nunca las tiene.
    static func medidasDeCamara(ancho: Int, alto: Int) -> Bool {
        let largo = max(ancho, alto), corto = min(ancho, alto)
        guard corto > 0 else { return false }
        let r = Double(largo) / Double(corto)
        if r >= 2.5 { return largo >= 4000 }
        guard largo >= 2000 else { return false }
        return [4.0 / 3.0, 16.0 / 9.0, 1.0].contains { abs(r - $0) / $0 <= 0.02 }
    }

    /// Lo que se sabe sin Vision de una posible descarga (iOS no dice de qué app vino una foto; si está en el álbum de una
    /// app, `deApp`, sí se sabe y basta): no es captura, video ni
    /// selfie, no tiene ubicación y sus medidas no son de cámara.
    static func descargaPosible(_ f: Foto) -> Bool {
        guard !f.esCaptura, !f.esVideo, !f.esSelfie else { return false }
        return f.deApp || (!f.conUbicacion && !medidasDeCamara(ancho: f.ancho, alto: f.alto))
    }

    /// Una descarga probable: descargaPosible y, además, utilitaria (iOS 18) o Vision la ve como documento o texto.
    static func descargaProbable(_ f: Foto) -> Bool {
        guard descargaPosible(f), f.caras != nil else { return false }
        // Con texto leído en la imagen (memes, referencias guardadas; Juan, 18-dic-2026) también.
        return f.utilitaria == true || tipo(f) == .documentos || !(f.palabras ?? []).isEmpty
    }

    static func esVieja(_ fecha: Date?, dias: Int, hoy: Date) -> Bool {
        guard let f = fecha else { return false }   // sin fecha no se sabe: no se sugiere
        return hoy.timeIntervalSince(f) > Double(dias) * 86_400
    }

    /// Segundos de diferencia y parte del tamaño para llamar «casi igual» a dos fotos del mismo ancho y alto.
    static let duplicadoSegundos = 2.0
    static let duplicadoTamano = 0.02

    /// Grupos de duplicados exactos o casi iguales: mismo tipo (foto o video), mismo ancho y alto, fechas a 2 s o menos y tamaño
    /// a 2 % o menos. Las ráfagas no cuentan (tienen su propia regla). En cada grupo, la primera es la que se queda (`mejor`).
    /// Solo con el peso de verdad (`pesoExacto`): dos fotos del mismo tamaño en píxeles «pesan» igual por cálculo y no por eso
    /// son repetidas (mejor guardar de más que de menos).
    static func duplicados(_ fotos: [Foto]) -> [[Foto]] {
        let candidatas = fotos.filter { $0.rafaga == nil && $0.fecha != nil && $0.bytes > 0 && $0.pesoExacto }
        let porForma = Dictionary(grouping: candidatas) { "\($0.esVideo ? "v" : "f")-\($0.ancho)x\($0.alto)" }
        var grupos: [[Foto]] = []
        for (_, lista) in porForma where lista.count > 1 {
            let orden = lista.sorted { ($0.fecha!, $0.id) < ($1.fecha!, $1.id) }
            var actual: [Foto] = []
            for f in orden {
                if let u = actual.last, f.fecha!.timeIntervalSince(u.fecha!) <= duplicadoSegundos, casiIgual(f.bytes, actual[0].bytes) {
                    actual.append(f)
                } else {
                    if actual.count > 1 { grupos.append(actual) }
                    actual = [f]
                }
            }
            if actual.count > 1 { grupos.append(actual) }
        }
        return grupos.map { $0.sorted(by: mejor) }.sorted { ($0[0].fecha!, $0[0].id) < ($1[0].fecha!, $1[0].id) }
    }

    static func casiIgual(_ a: Int64, _ b: Int64) -> Bool {
        let m = max(a, b)
        guard m > 0 else { return false }
        return Double(abs(a - b)) / Double(m) <= duplicadoTamano
    }

    /// Cuál se queda entre duplicados: la favorita, luego la de más píxeles, luego la que más pesa (más calidad), luego la primera.
    static func mejor(_ a: Foto, _ b: Foto) -> Bool {
        if a.esFavorita != b.esFavorita { return a.esFavorita }
        let pa = a.ancho * a.alto, pb = b.ancho * b.alto
        if pa != pb { return pa > pb }
        if a.bytes != b.bytes { return a.bytes > b.bytes }
        if a.fecha != b.fecha { return (a.fecha ?? .distantFuture) < (b.fecha ?? .distantFuture) }
        return a.id < b.id
    }

    /// Las fotos de ráfaga que sobran: en cada ráfaga se quedan las elegidas; si ninguna está elegida, la primera.
    static func rafagasSobrantes(_ fotos: [Foto]) -> [Foto] {
        let grupos = Dictionary(grouping: fotos.filter { $0.rafaga != nil }) { $0.rafaga! }
        var r: [Foto] = []
        for k in grupos.keys.sorted() {
            let g = grupos[k]!.sorted { (($0.fecha ?? .distantPast), $0.id) < (($1.fecha ?? .distantPast), $1.id) }
            guard g.count > 1 else { continue }
            let quedan: Set<String> = g.contains(where: { $0.elegidaRafaga }) ? Set(g.filter { $0.elegidaRafaga }.map { $0.id }) : [g[0].id]
            r += g.filter { !quedan.contains($0.id) }
        }
        return r
    }

    // MARK: - Resumen (lo que se muestra arriba antes de cambiar nada)

    struct Cuenta: Equatable {
        var cantidad = 0
        var bytes: Int64 = 0
        mutating func suma(_ b: Int64) { cantidad += 1; bytes += b }
    }

    struct Resumen: Equatable {
        var total = Cuenta()
        var porTipo: [TipoFoto: Cuenta] = [:]
        var porAnio: [String: Cuenta] = [:]
        var selfies = Cuenta()
        var live = Cuenta()
        var rafagas = Cuenta()
        var videosGrandes = Cuenta()
        /// Años de más nuevo a más viejo («Sin fecha» al final).
        var anios: [String] { porAnio.keys.sorted { a, b in a == "Sin fecha" ? false : b == "Sin fecha" ? true : a > b } }
    }

    /// Un video de más de esto es «grande» (los que más espacio liberan si sobran).
    static let videoGrande: Int64 = 200 * 1_000_000

    static func resumen(_ fotos: [Foto]) -> Resumen {
        var r = Resumen()
        for f in fotos {
            r.total.suma(f.bytes)
            r.porTipo[tipo(f), default: Cuenta()].suma(f.bytes)
            r.porAnio[album(anio: f.fecha), default: Cuenta()].suma(f.bytes)
            if f.esSelfie { r.selfies.suma(f.bytes) }
            if f.esLive { r.live.suma(f.bytes) }
            if f.rafaga != nil { r.rafagas.suma(f.bytes) }
            if f.esVideo && f.bytes >= videoGrande { r.videosGrandes.suma(f.bytes) }
        }
        return r
    }

    /// Lo que se libera al eliminar estas sugerencias (menos las que Juan quiso guardar).
    static func bytes(_ s: [Sugerencia], sin guardar: Set<String> = []) -> Int64 {
        s.filter { !guardar.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }

    /// «1,2 GB», «350 MB», «12 KB» (base 1000, como Ajustes › General › Almacenamiento del iPhone; coma decimal).
    static func texto(bytes b: Int64) -> String {
        let d = Double(max(0, b))
        if d >= 1e9 { return decimal(d / 1e9) + " GB" }
        if d >= 1e6 { return "\(Int((d / 1e6).rounded())) MB" }
        if d >= 1e3 { return "\(Int((d / 1e3).rounded())) KB" }
        return "\(Int(d)) B"
    }

    private static func decimal(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        if r >= 100 || r == r.rounded() { return "\(Int(r.rounded()))" }
        return String(format: "%.1f", r).replacingOccurrences(of: ".", with: ",")
    }

    /// Lo que la pantalla dice después de mover a Eliminado: el espacio no vuelve hasta vaciar «Eliminado».
    static func avisoEliminado(cantidad: Int, bytes b: Int64) -> String {
        let que = cantidad == 1 ? "1 foto quedó" : "\(cantidad) fotos quedaron"
        return "\(que) en «Eliminado» por 30 días. Para liberar \(texto(bytes: b)) ya, vacía Eliminado: Fotos › Álbumes › Eliminado › Seleccionar › Eliminar todo."
    }

    // MARK: - Archivos (la carpeta que Juan elige en Archivos o iCloud Drive)

    enum Categoria: String, CaseIterable {
        case documentos, contratos, facturas, hojas, presentaciones, fotos, capturas, videos, audio, comprimidos, otros

        /// La carpeta de primer nivel.
        var carpeta: String {
            switch self {
            case .documentos: return "Documentos"
            case .contratos: return "Contratos"
            case .facturas: return "Facturas"
            case .hojas: return "Hojas de cálculo"
            case .presentaciones: return "Presentaciones"
            case .fotos: return "Fotos"
            case .capturas: return "Capturas"
            case .videos: return "Videos"
            case .audio: return "Audio"
            case .comprimidos: return "Comprimidos"
            case .otros: return "Otros"
            }
        }
    }

    /// Lo que OrdenarArchivos lee de cada archivo. `ruta` es relativa a la carpeta elegida («Descargas/foo.pdf»).
    struct Archivo: Equatable {
        var ruta: String
        var bytes: Int64
        var fecha: Date?
        /// Huella del contenido (SHA-256) solo para los que podrían ser repetidos; nil si no se calculó.
        var huella: String? = nil
        var nombre: String { (ruta as NSString).lastPathComponent }
        var ext: String { (nombre as NSString).pathExtension.lowercased() }
    }

    static let extensiones: [(Categoria, Set<String>)] = [
        (.hojas, ["xls", "xlsx", "csv", "numbers", "ods", "tsv"]),
        (.presentaciones, ["ppt", "pptx", "key", "odp"]),
        (.fotos, ["jpg", "jpeg", "heic", "heif", "png", "gif", "webp", "tif", "tiff", "dng", "raw", "bmp"]),
        (.videos, ["mov", "mp4", "m4v", "avi", "mkv", "3gp", "webm"]),
        (.audio, ["m4a", "mp3", "wav", "aac", "aiff", "caf", "flac", "ogg", "opus"]),
        (.comprimidos, ["zip", "rar", "7z", "gz", "tar", "tgz", "dmg", "ipa", "pkg"]),
        (.documentos, ["pdf", "doc", "docx", "pages", "txt", "rtf", "odt", "md", "epub", "html", "htm"]),
    ]

    static let palabrasContrato = ["contrato", "contract", "arrendamiento", "alquiler", "lease", "acuerdo", "agreement", "convenio", "escritura"]
    static let palabrasFactura = ["factura", "invoice", "recibo", "receipt", "boleta", "comprobante", "fel", "voucher", "estado de cuenta", "statement"]
    static let palabrasCaptura = ["captura", "screenshot", "screen shot", "screen recording", "grabacion de pantalla"]

    /// La categoría de un archivo: por su nombre si dice contrato, factura o captura; si no, por su extensión.
    static func categoria(_ a: Archivo) -> Categoria {
        let n = sinAcentos((a.nombre as NSString).deletingPathExtension).lowercased()
        let palabrasN = Set(n.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        // Una palabra suelta coincide entera; las de 5 letras o más también como comienzo («recibos», «contrato2025»).
        func dice(_ ps: [String]) -> Bool {
            ps.contains { p in p.contains(" ") ? n.contains(p) : palabrasN.contains { $0 == p || (p.count >= 5 && $0.hasPrefix(p)) } }
        }
        let porExt = extensiones.first { $0.1.contains(a.ext) }?.0 ?? .otros
        if ([.fotos, .videos] as [Categoria]).contains(porExt), dice(palabrasCaptura) { return .capturas }
        if ([.documentos, .fotos, .hojas, .otros] as [Categoria]).contains(porExt) {
            if dice(palabrasContrato) { return .contratos }
            if dice(palabrasFactura) { return .facturas }
        }
        return porExt
    }

    /// La carpeta de destino: solo la categoría («Documentos»), sin año (Juan, 16-dic-2026: «no deberíamos de clasificar por
    /// año, sino… por categoría»). Las carpetas de año que ya existen se quedan; al ordenar otra vez, Alma propone sacar de
    /// ahí lo que tiene (se puede deshacer y nada se borra).
    static func carpeta(_ a: Archivo) -> String {
        categoria(a).carpeta
    }

    /// La carpeta en Archivos con el MISMO sistema que el usuario eligió para sus fotos (Juan, 18-dic-2026: «ese mismo sistema
    /// se va a aplicar… igual con los archivos»): por categorías o por tipo, la categoría («Documentos»); por año, «2026»; por
    /// año y mes, «2026/12 · Diciembre»; por tipo dentro de cada año, «2026/Documentos». Por año y por tipo (en Fotos, dos
    /// álbumes) en Archivos va por categoría: un archivo vive en un solo lugar.
    static func carpeta(_ a: Archivo, forma: Forma) -> String {
        let anio = album(anio: a.fecha)
        switch forma {
        case .categorias, .tipo, .anioYTipo: return carpeta(a)
        case .anio: return anio
        case .anioMes: return a.fecha == nil ? anio : anio + "/" + album(mes: a.fecha)
        case .tipoEnAnio: return anio + "/" + carpeta(a)
        }
    }

    /// Las carpetas que arma Alma en Archivos (por cualquier forma): una categoría, un año («2026», «Sin fecha») o un mes
    /// («12 · Diciembre»). Para volver a ordenar lo que ya está en ellas cuando el usuario cambia de sistema; las carpetas
    /// que armó la persona no se abren (salvo que pida «Incluir subcarpetas»).
    static func esCarpetaDeAlma(_ nombre: String) -> Bool {
        if Categoria.allCases.contains(where: { $0.carpeta == nombre }) || nombre == "Sin fecha" { return true }
        if nombre.count == 4, nombre.allSatisfy({ $0.isNumber }) { return true }
        return meses.indices.contains { album(mesNumero: $0 + 1) == nombre }
    }

    /// Una ruta de carpeta («2026/12 · Diciembre») hecha solo de carpetas de Alma (vacía: la carpeta elegida).
    static func esRutaDeAlma(_ dir: String) -> Bool {
        dir.isEmpty || dir.split(separator: "/").allSatisfy { esCarpetaDeAlma(String($0)) }
    }

    static func album(mesNumero m: Int) -> String {
        String(format: "%02ld · ", m) + meses[max(1, min(12, m)) - 1]
    }

    /// Nombre claro: «AAAA-MM-DD · nombre.ext». Quita guiones bajos y espacios de más; si ya empieza con una fecha, lo deja.
    /// Nunca deja «/» ni «:» (Archivos no los acepta). La extensión va en minúsculas.
    static func nombreClaro(_ a: Archivo) -> String {
        let ext = a.ext
        var base = (a.nombre as NSString).deletingPathExtension
        let yaTieneFecha = empiezaConFecha(base)   // «2025_11_30 reporte» también: se mira antes de limpiar
        base = base.replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: ":", with: ".")
        base = base.replacingOccurrences(of: "_", with: " ")
        base = base.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -.·"))
        if base.isEmpty { base = categoria(a).carpeta.lowercased() }
        let conExt = ext.isEmpty ? base : base + "." + ext
        if yaTieneFecha || empiezaConFecha(base) { return conExt }
        guard let f = a.fecha else { return conExt }
        return fechaCorta(f) + " · " + conExt
    }

    static func empiezaConFecha(_ s: String) -> Bool {
        let c = Array(s.prefix(10))
        guard c.count == 10, c[4] == "-" || c[4] == "_" || c[4] == ".", c[7] == c[4] else { return false }
        return (c[0..<4] + c[5..<7] + c[8..<10]).allSatisfy { $0.isNumber }
    }

    static func fechaCorta(_ f: Date) -> String {
        let c = calendario.dateComponents([.year, .month, .day], from: f)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    struct Movimiento: Equatable {
        var desde: String
        var hasta: String
        /// Con motivo: va a «Para revisar · eliminar» (Juan decide); sin motivo: solo se ordena.
        var motivo: Motivo?
        var bytes: Int64
    }

    /// Un comprimido o instalador sin tocar en más de esto se sugiere revisar.
    static let diasComprimido = 365

    /// El plan de movimientos: cada archivo a su carpeta del sistema elegido (`forma`; de fábrica, su categoría, sin año) con su nombre claro; los repetidos (misma huella, se queda el más
    /// antiguo), las capturas de más de 30 días y los comprimidos de más de un año a «Para revisar · eliminar/Categoría».
    /// Los documentos, contratos y facturas nunca van a revisar por viejos. Lo que ya está donde le toca no se mueve. Dos
    /// archivos con el mismo destino no se pisan: «nombre (2).ext». `existentes` son las rutas que ya hay en la carpeta.
    static func plan(_ archivos: [Archivo], hoy: Date, existentes: Set<String> = [], forma: Forma = .categorias) -> [Movimiento] {
        var repetidos = Set<String>()
        let conHuella = Dictionary(grouping: archivos.filter { $0.huella != nil }) { "\($0.huella!)-\($0.bytes)" }
        for (_, g) in conHuella where g.count > 1 {
            let orden = g.sorted { (($0.fecha ?? .distantFuture), $0.ruta) < (($1.fecha ?? .distantFuture), $1.ruta) }
            for a in orden.dropFirst() { repetidos.insert(a.ruta) }
        }
        var ocupadas = existentes
        var r: [Movimiento] = []
        for a in archivos.sorted(by: { $0.ruta < $1.ruta }) {
            if a.ruta.hasPrefix(paraRevisar + "/") { continue }   // lo que Juan ya tiene en revisar no se toca
            let cat = categoria(a)
            let motivo: Motivo?
            if repetidos.contains(a.ruta) { motivo = .repetido }
            else if cat == .capturas && esVieja(a.fecha, dias: diasCaptura, hoy: hoy) { motivo = .capturaVieja }
            else if cat == .comprimidos && esVieja(a.fecha, dias: diasComprimido, hoy: hoy) { motivo = .comprimidoViejo }
            else { motivo = nil }
            let dir = motivo == nil ? carpeta(a, forma: forma) : paraRevisar + "/" + cat.carpeta
            // Lo que ya está en una carpeta de Alma (de este sistema o de otro que el usuario eligió antes) se cambia de
            // carpeta si hace falta, con el nombre que ya tiene: nunca se le vuelve a poner fecha a lo que ya se ordenó.
            let actual = (a.ruta as NSString).deletingLastPathComponent
            let yaOrdenado = !actual.isEmpty && esRutaDeAlma(actual)
            if motivo == nil && yaOrdenado && actual == dir { continue }
            var destino = dir + "/" + (yaOrdenado ? a.nombre : nombreClaro(a))
            if destino == a.ruta { continue }
            destino = libre(destino, ocupadas: ocupadas)
            ocupadas.insert(destino)
            r.append(Movimiento(desde: a.ruta, hasta: destino, motivo: motivo, bytes: a.bytes))
        }
        return r
    }

    /// «dir/nombre.ext» si está libre; si no, «dir/nombre (2).ext», «(3)»…
    static func libre(_ ruta: String, ocupadas: Set<String>) -> String {
        libre(ruta) { ocupadas.contains($0) }
    }

    /// Igual, preguntando si una ruta ya existe (al mover de verdad: OrdenarArchivos mira el disco justo antes).
    static func libre(_ ruta: String, existe: (String) -> Bool) -> String {
        guard existe(ruta) else { return ruta }
        let ns = ruta as NSString
        let dir = ns.deletingLastPathComponent, ext = ns.pathExtension
        let base = (ns.lastPathComponent as NSString).deletingPathExtension
        var n = 2
        while true {
            let nombre = base + " (\(n))" + (ext.isEmpty ? "" : "." + ext)
            let c = dir.isEmpty ? nombre : dir + "/" + nombre
            if !existe(c) { return c }
            n += 1
        }
    }

    /// Los archivos que podrían ser repetidos (mismo tamaño y extensión): solo a estos se les calcula la huella.
    static func candidatosRepetidos(_ archivos: [Archivo]) -> Set<String> {
        let g = Dictionary(grouping: archivos.filter { $0.bytes > 0 }) { "\($0.bytes)-\($0.ext)" }
        return Set(g.values.filter { $0.count > 1 }.flatMap { $0.map { $0.ruta } })
    }

    // MARK: - Forma de ordenar (Juan, 15-dic-2026: «si el usuario dice no lo quiero ordenado de esta forma, lo quiero
    // ordenado de esta otra, tenemos que guardarlo en la configuración para que cada vez que le ordenemos a ese usuario lo
    // hacemos de la forma que quiere»). Vive en este iPhone (UserDefaults, claveForma); OrdenarFotos la usa cada vez que
    // ordena (con el botón, desde la Carpeta, un aviso o de noche). Por lugar no está: nombrar un lugar pide internet.

    enum Forma: String, CaseIterable, Codable {
        case categorias, anioYTipo, anio, anioMes, tipo, tipoEnAnio

        var nombre: String {
            switch self {
            case .categorias: return "Por categorías"
            case .anioYTipo: return "Por año y por tipo"
            case .anio: return "Por año"
            case .anioMes: return "Por año y mes"
            case .tipo: return "Por tipo"
            case .tipoEnAnio: return "Por tipo dentro de cada año"
            }
        }

        /// Cómo queda en Fotos › Álbumes, con un ejemplo.
        var ejemplo: String {
            switch self {
            case .categorias: return "Familia · Capturas · Casa y diseño…"
            case .anioYTipo: return "2026, 2025… y aparte Comida, Personas…"
            case .anio: return "2026 · 2025 · 2024…"
            case .anioMes: return "2026 › 12 · Diciembre"
            case .tipo: return "Comida · Personas · Paisajes…"
            case .tipoEnAnio: return "2026 › Comida"
            }
        }

        /// «por año y por tipo» (para «Alma las ordena en álbumes …»).
        var frase: String { nombre.prefix(1).lowercased() + String(nombre.dropFirst()) }

        /// Si necesita saber de qué es cada foto (Vision, lo largo). Por año y Por año y mes no esperan a Vision.
        var necesitaMirar: Bool { self == .categorias || self == .anioYTipo || self == .tipo || self == .tipoEnAnio }

        /// Las carpetas de álbumes de Alma que arma (de primer nivel en Fotos › Álbumes).
        var carpetas: [String] {
            switch self {
            case .categorias: return [OrdenarReglas.carpetaCategorias]
            case .anioYTipo: return [OrdenarReglas.carpetaPorAnio, OrdenarReglas.carpetaPorTipo]
            case .anio: return [OrdenarReglas.carpetaPorAnio]
            case .anioMes: return [OrdenarReglas.carpetaPorAnioMes]
            case .tipo: return [OrdenarReglas.carpetaPorTipo]
            case .tipoEnAnio: return [OrdenarReglas.carpetaTipoEnAnio]
            }
        }
    }

    static let carpetaPorAnioMes = "Alma · Por año y mes"
    static let carpetaTipoEnAnio = "Alma · Por tipo en cada año"

    /// De fábrica, Por categorías (Juan, 16-dic-2026). Quien había elegido otra forma la conserva (se guardó en su iPhone);
    /// quien nunca eligió, pasa a Por categorías. Las formas viejas siguen en el selector (supuesto S1).
    static let formaDeFabrica: Forma = .categorias
    /// Con qué forma quedaron armados los álbumes la última vez (UserDefaults): para avisar una vez que los álbumes viejos ya
    /// no se llenan (avisoOrdenado).
    static let claveFormaArmada = "ordenar_forma_armada"
    /// La clave de UserDefaults (solo en este iPhone, como el ritmo de CarpetaReglas).
    static let claveForma = "ordenar_forma"
    static func forma(_ s: String?) -> Forma { s.flatMap { Forma(rawValue: $0) } ?? formaDeFabrica }
    /// La pantalla de Fotos dice «Categoría» (Juan, 18-dic-2026: «nos muestra las carpetas muy bonito, pero no las ordena»):
    /// quien se quedó con una forma vieja (Por año y por tipo, de antes del 16-dic) veía tarjetas vacías y sus álbumes iban a
    /// otra carpeta. Una sola vez, al abrir, pasa a Por categorías; después, lo que elija se respeta.
    static let clavePasoCategorias = "ordenar_forma_paso_categorias"
    /// El usuario dijo «Crear álbumes» (UserDefaults): desde entonces cada orden pone al día los álbumes sin volver a preguntar.
    static let claveAlbumesSi = "ordenar_albumes_si"

    /// Después de «Quitar los álbumes de Alma».
    static func avisoQuitados(albumes: Int, carpetas: Int) -> String {
        let a = albumes == 1 ? "1 álbum" : "\(albumes) álbumes"
        let c = carpetas == 0 ? "" : (carpetas == 1 ? " y 1 carpeta" : " y \(carpetas) carpetas")
        return "Listo: quité \(a)\(c) de Alma en Fotos. Tus fotos siguen todas en tu fototeca."
    }
    static func formaAlAbrir(_ guardada: String?, yaPaso: Bool) -> Forma { yaPaso ? forma(guardada) : .categorias }

    static let meses = ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"]

    /// El álbum de mes: «12 · Diciembre» (con el número, para que se ordenen solos); sin fecha, «Sin fecha».
    static func album(mes fecha: Date?) -> String {
        guard let f = fecha else { return "Sin fecha" }
        let m = calendario.component(.month, from: f)
        return String(format: "%02ld · ", m) + meses[max(1, min(12, m)) - 1]
    }

    /// Las rutas de una foto según la forma: carpeta › … › álbum (la última parte es el álbum; las de antes, carpetas). Una
    /// foto puede ir a más de un álbum (Por año y por tipo: dos). Agregar a un álbum no copia ni mueve la foto.
    static func rutas(_ f: Foto, forma: Forma) -> [[String]] {
        let anio = album(anio: f.fecha), t = tipo(f).album
        switch forma {
        case .categorias: return [[carpetaCategorias, tipo(f).categoria]]
        case .anioYTipo: return [[carpetaPorAnio, anio], [carpetaPorTipo, t]]
        case .anio: return [[carpetaPorAnio, anio]]
        case .anioMes: return f.fecha == nil ? [[carpetaPorAnioMes, anio]] : [[carpetaPorAnioMes, anio, album(mes: f.fecha)]]
        case .tipo: return [[carpetaPorTipo, t]]
        case .tipoEnAnio: return [[carpetaTipoEnAnio, anio, t]]
        }
    }

    /// Cada álbum con sus fotos, en el orden en que se arman: lo más nuevo primero (años y meses de mayor a menor, «Sin fecha»
    /// al final) y los tipos en su orden de siempre.
    static func albumes(_ fotos: [Foto], forma: Forma) -> [(ruta: [String], ids: [String])] {
        var m: [[String]: [String]] = [:]
        for f in fotos { for r in rutas(f, forma: forma) { m[r, default: []].append(f.id) } }
        return m.keys.sorted(by: antes).map { (ruta: $0, ids: m[$0]!) }
    }

    /// El orden de dos rutas, parte por parte.
    static func antes(_ a: [String], _ b: [String]) -> Bool {
        for (x, y) in zip(a, b) where x != y { return parteAntes(x, y) }
        return a.count < b.count
    }

    private static func parteAntes(_ x: String, _ y: String) -> Bool {
        if x == "Sin fecha" || y == "Sin fecha" { return y == "Sin fecha" }
        let nx = Int(x.prefix { $0.isNumber }), ny = Int(y.prefix { $0.isNumber })
        if let nx, let ny, nx != ny { return nx > ny }   // 2026 antes que 2025; diciembre antes que enero
        let tipos = TipoFoto.allCases.map { $0.album }
        if let ix = tipos.firstIndex(of: x), let iy = tipos.firstIndex(of: y) { return ix < iy }
        let cats = TipoFoto.allCases.map { $0.categoria }
        if let ix = cats.firstIndex(of: x), let iy = cats.firstIndex(of: y) { return ix < iy }
        return x < y
    }

    /// Cambiar la forma pregunta «¿Lo ordeno así ahora?» solo si de verdad cambió y Alma no está ordenando ya.
    static func preguntar(antes: Forma, ahora: Forma, trabajando: Bool) -> Bool { antes != ahora && !trabajando }

    static let preguntaForma = "¿Lo ordeno así ahora?"
    static let siForma = "Sí, ordénalo"
    static let despuesForma = "Después"

    static func mensajeForma(_ f: Forma) -> String {
        "Quedó guardado: desde ahora Alma ordena tus fotos \(f.frase). Tus fotos no se mueven ni se borran: solo se arman los álbumes."
    }

    /// Lo que dice la pantalla al terminar de ordenar, con las carpetas de la forma. Si antes los álbumes se armaron con otra
    /// forma (`antes`), una vez: sus carpetas ya no se llenan y las fotos siguen ahí (Alma nunca borra álbumes).
    static func avisoOrdenado(_ f: Forma, antes: Forma? = nil) -> String {
        let cs = f.carpetas.map { "«\($0)»" }
        let carpetas = cs.count > 1 ? "las carpetas " + cs.joined(separator: " y ") : "la carpeta " + cs[0]
        var t = "Listo: en Fotos › Álbumes están \(carpetas) y el álbum «\(albumParaRevisar)». Tus fotos siguen en su lugar: un álbum no ocupa espacio."
        let viejas = (antes ?? f).carpetas.filter { !f.carpetas.contains($0) }.map { "«\($0)»" }
        if !viejas.isEmpty {
            t += viejas.count > 1 ? " Los álbumes de " + viejas.joined(separator: " y ") + " ya no se llenan; tus fotos siguen ahí."
                                  : " Los álbumes de " + viejas[0] + " ya no se llenan; tus fotos siguen ahí."
        }
        return t
    }

    /// Con qué forma se armaron los álbumes antes de este orden: la guardada; si no hay y ya había ordenado alguna vez, la de
    /// fábrica de entonces (Por año y por tipo); si nunca ordenó, ninguna (no hay álbumes viejos que avisar).
    static func formaAntes(guardada: String?, yaOrdeno: Bool) -> Forma? {
        if let g = guardada, let f = Forma(rawValue: g) { return f }
        return yaOrdeno ? .anioYTipo : nil
    }

    // MARK: - Leer rápido (Juan, 15-dic-2026: «que la lectura de fotos y la organización sea muy rápido»)

    /// Lo que pesa una foto o un video por cálculo, sin preguntarle a la fototeca (PHAssetResource es lento: una consulta por
    /// foto). Foto: ~0,25 bytes por píxel (HEIC/JPEG de 12 MP ≈ 3 MB). Video: ~0,55 bytes por píxel y por segundo (1080p ≈
    /// 1,1 MB/s; 4K ≈ 4,6 MB/s). Nunca 0.
    static func pesoEstimado(esVideo: Bool, ancho: Int, alto: Int, duracion: Double) -> Int64 {
        let px = Double(max(1, ancho) * max(1, alto))
        if esVideo { return max(1, Int64(px * max(1, duracion) * 0.55)) }
        return max(1, Int64(px * 0.25))
    }

    /// Las que podrían ser repetidas, mirando solo la forma y la hora (sin el peso): mismo tipo, mismo ancho y alto y a 2 s
    /// o menos de otra. Solo a estas les hace falta el peso de verdad para decidir.
    static func candidatosDuplicado(_ fotos: [Foto]) -> Set<String> {
        let candidatas = fotos.filter { $0.rafaga == nil && $0.fecha != nil }
        let porForma = Dictionary(grouping: candidatas) { "\($0.esVideo ? "v" : "f")-\($0.ancho)x\($0.alto)" }
        var r = Set<String>()
        for (_, lista) in porForma where lista.count > 1 {
            let orden = lista.sorted { ($0.fecha!, $0.id) < ($1.fecha!, $1.id) }
            for i in 1..<orden.count where orden[i].fecha!.timeIntervalSince(orden[i - 1].fecha!) <= duplicadoSegundos {
                r.insert(orden[i].id); r.insert(orden[i - 1].id)
            }
        }
        return r
    }

    /// Las que hay que pesar de verdad antes de sugerir: las que podrían ser repetidas, las capturas viejas y las ráfagas que
    /// sobran (sin favoritas, que nunca se sugieren). Las que ya tienen su peso de verdad, no.
    static func porPesar(_ fotos: [Foto], hoy: Date) -> Set<String> {
        var r = candidatosDuplicado(fotos)
        for f in fotos where f.esCaptura && esVieja(f.fecha, dias: diasCaptura, hoy: hoy) { r.insert(f.id) }
        for f in fotos where descargaPosible(f) && esVieja(f.fecha, dias: diasDescarga, hoy: hoy) { r.insert(f.id) }
        for f in rafagasSobrantes(fotos) { r.insert(f.id) }
        let sin = Set(fotos.filter { $0.esFavorita || $0.pesoExacto }.map { $0.id })
        return r.subtracting(sin)
    }

    /// Las que podrían sugerirse (capturas y descargas posibles de más de 30 días, candidatas a repetidas y ráfagas que sobran)
    /// y que Vision aún no miró para saber si están protegidas (caras == nil). Sin favoritas ni selfies: ya lo están.
    static func porMirarLimpieza(_ fotos: [Foto], hoy: Date) -> Set<String> {
        var r = candidatosDuplicado(fotos)
        for f in fotos where (f.esCaptura || descargaPosible(f)) && esVieja(f.fecha, dias: diasCaptura, hoy: hoy) { r.insert(f.id) }
        for f in rafagasSobrantes(fotos) { r.insert(f.id) }
        let sin = Set(fotos.filter { $0.esFavorita || $0.esSelfie || $0.caras != nil }.map { $0.id })
        return r.subtracting(sin)
    }

    /// Todo lo que Vision mira en una pasada, de la más nueva a la más vieja y sin repetir: lo de la forma (si va por tipo) y,
    /// con cualquier forma, lo que podría sugerirse (para protegerlo antes de sugerirlo).
    static func porMirar(_ fotos: [Foto], forma: Forma, hoy: Date) -> [String] {
        let todas = porMirarLimpieza(fotos, hoy: hoy).union(forma.necesitaMirar ? ordenMirar(fotos) : [])
            .union(forma == .categorias ? porLeer(fotos) : [])
        return fotos.filter { todas.contains($0.id) }
            .sorted { (($0.fecha ?? .distantPast), $0.id) > (($1.fecha ?? .distantPast), $1.id) }
            .map { $0.id }
    }

    // MARK: - El índice de fotos (OrdenarFotos lo guarda en Application Support, fuera del respaldo de iCloud y solo en este
    // teléfono): lo que Vision vio de cada foto. Solo etiquetas y números: ninguna foto, ningún nombre.

    struct Lugar: Codable, Equatable {
        var lat: Double
        var lng: Double
    }

    /// El lugar redondeado a 3 decimales (~100 m): basta para saber el edificio (T4) y no guarda la casa exacta.
    static func lugar(lat: Double, lng: Double) -> Lugar {
        Lugar(lat: (lat * 1000).rounded() / 1000, lng: (lng * 1000).rounded() / 1000)
    }

    struct Vista: Codable, Equatable {
        var tipo: TipoFoto
        var etiquetas: [EtiquetaVision] = []
        var caras: Int? = nil
        var estetica: Double? = nil
        var utilitaria: Bool? = nil
        var lugar: Lugar? = nil
        /// Las palabras leídas (solo capturas y documentos; ver leerTexto). nil en lo de antes: se lee una vez.
        var palabras: [String]? = nil
        enum CodingKeys: String, CodingKey { case tipo = "t", etiquetas = "e", caras = "c", estetica = "s", utilitaria = "u", lugar = "l", palabras = "w" }
    }

    /// Cuántas etiquetas principales guarda el índice por foto (más las que protegen, aunque vengan después).
    static let etiquetasGuardadas = 5

    /// Lo que se guarda de una mirada de Vision: el tipo (con todas las etiquetas), las 5 principales más cualquier otra que
    /// proteja la foto (con 2 decimales), las caras, la estética, si es utilitaria y el lugar.
    static func vista(etiquetas: [EtiquetaVision], caras: Int?, estetica: Double? = nil, utilitaria: Bool? = nil, lugar: Lugar? = nil,
                      palabras: [String]? = nil) -> Vista {
        let validas = etiquetas.filter { $0.confianza >= confianzaMinima }.sorted { $0.confianza > $1.confianza }
        let guardar = validas.enumerated().filter { $0.offset < etiquetasGuardadas || coincide($0.element.id, palabrasProtegen) }
            .map { EtiquetaVision($0.element.id, ($0.element.confianza * 100).rounded() / 100) }
        return Vista(tipo: tipo(etiquetas: validas), etiquetas: guardar, caras: caras,
                     estetica: estetica.map { ($0 * 100).rounded() / 100 }, utilitaria: utilitaria, lugar: lugar,
                     palabras: palabras.map { Array($0.prefix(maxPalabras)) })
    }

    /// Pone en la foto lo que dice el índice.
    static func aplicar(_ v: Vista, a f: inout Foto) {
        f.tipoGuardado = v.tipo
        f.etiquetas = v.etiquetas
        f.caras = v.caras
        f.estetica = v.estetica
        f.utilitaria = v.utilitaria
        f.palabras = v.palabras
    }

    /// Lo que había antes del índice (ordenar-tipos.json: solo el tipo) pasa al índice sin caras: esas fotos siguen protegidas
    /// hasta que Vision las vuelva a mirar.
    static func indice(deTipos t: [String: TipoFoto]) -> [String: Vista] { t.mapValues { Vista(tipo: $0) } }

    /// Las que Vision tiene que mirar (no son captura, video ni selfie y no tienen tipo de antes), de la más nueva a la más
    /// vieja: si se para a medias, lo reciente ya quedó visto (y guardado).
    static func ordenMirar(_ fotos: [Foto]) -> [String] {
        fotos.filter { !$0.esCaptura && !$0.esVideo && !$0.esSelfie && $0.tipoGuardado == nil && $0.etiquetas.isEmpty }
            .sorted { (($0.fecha ?? .distantPast), $0.id) > (($1.fecha ?? .distantPast), $1.id) }
            .map { $0.id }
    }

    // MARK: Buscar con palabras (T4 de «Ordenar por categorías», Juan 16-dic-2026: buscar «recibo de luz», «cocina», «playa»).
    // En la misma pasada de Vision, solo en capturas y documentos, se lee el texto (rápido, en español e inglés, sin internet)
    // y se guardan como mucho 40 palabras normalizadas en el índice de fotos. Nada sale del teléfono.

    /// Cuántas palabras leídas guarda el índice por foto.
    static let maxPalabras = 40
    /// El lado de la imagen para leer texto: en la miniatura de 299 px la letra de una captura no se lee.
    static let ladoTexto = 1000.0

    /// Si en esta foto se lee el texto: solo capturas y documentos (leer en todas alargaría Vision para nada).
    static func leerTexto(esCaptura: Bool, tipo: TipoFoto) -> Bool { esCaptura || tipo == .documentos }
    static func leerTexto(_ f: Foto) -> Bool { !f.esVideo && leerTexto(esCaptura: f.esCaptura, tipo: tipo(f)) }

    /// Las capturas y los documentos que aún no se leyeron (lo de antes del índice con palabras se lee una sola vez).
    static func porLeer(_ fotos: [Foto]) -> Set<String> {
        Set(fotos.filter { $0.palabras == nil && leerTexto($0) }.map { $0.id })
    }

    /// Las palabras de lo leído: sin acentos ni mayúsculas, de 3 a 24 letras, con al menos una letra y como mucho 4 cifras
    /// (ningún número largo: ni cuentas, ni tarjetas, ni teléfonos), sin repetir y como mucho 40, en el orden en que salen.
    static func palabrasLeidas(_ textos: [String]) -> [String] {
        var r: [String] = []
        var ya = Set<String>()
        for t in textos {
            for w in sinAcentos(t).lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                let p = String(w)
                guard p.count >= 3, p.count <= 24, p.contains(where: { $0.isLetter }), p.filter({ $0.isNumber }).count <= 4,
                      ya.insert(p).inserted else { continue }
                r.append(p)
                if r.count == maxPalabras { return r }
            }
        }
        return r
    }

    /// Cuántas fotos mira Vision a la vez: una por núcleo menos uno (la pantalla sigue suave), entre 1 y 4.
    static func tareasMirar(nucleos: Int) -> Int { min(4, max(1, nucleos - 1)) }

    /// Cada cuántas fotos miradas se guarda lo visto (si se para o se cierra la app, no se pierde).
    static let guardarCada = 2000

    // MARK: - Entrada

    /// alma://ordenar abre la pantalla.
    static func esPantalla(_ u: URL) -> Bool {
        u.scheme?.lowercased() == "alma" && u.host?.lowercased() == "ordenar"
    }

    // MARK: - Piezas

    static var calendario: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }()

    static func sinAcentos(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
    }
}
