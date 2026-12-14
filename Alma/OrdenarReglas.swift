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
    }

    struct EtiquetaVision: Equatable, Codable {
        var id: String
        var confianza: Double
        init(_ id: String, _ confianza: Double) { self.id = id; self.confianza = confianza }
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
        if f.etiquetas.isEmpty, let t = f.tipoGuardado { return t }
        return tipo(etiquetas: f.etiquetas)
    }

    static func tipo(etiquetas: [EtiquetaVision]) -> TipoFoto {
        var puntos: [TipoFoto: Double] = [:]
        for e in etiquetas where e.confianza >= confianzaMinima {
            let partes = Set(e.id.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
            let entero = e.id.lowercased()
            for (t, ps) in palabras where ps.contains(where: { partes.contains($0) || ($0.contains("_") && entero.contains($0)) }) {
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

    enum Motivo: String, Codable {
        case capturaVieja, duplicado, rafaga, repetido, comprimidoViejo

        var texto: String {
            switch self {
            case .capturaVieja: return "Captura de más de \(OrdenarReglas.diasCaptura) días"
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

    /// Lo que se sugiere eliminar: capturas de más de 30 días, duplicados (se queda la mejor) y ráfagas sobrantes (se queda la
    /// elegida). Las favoritas nunca. Una foto sale una sola vez, con el primer motivo. Juan revisa y quita las que quiere guardar.
    static func sugerencias(_ fotos: [Foto], hoy: Date) -> [Sugerencia] {
        var r: [Sugerencia] = []
        var ya = Set<String>()
        func poner(_ f: Foto, _ m: Motivo) {
            guard !f.esFavorita, !ya.contains(f.id) else { return }
            ya.insert(f.id); r.append(Sugerencia(id: f.id, motivo: m, bytes: f.bytes))
        }
        for f in fotos where f.esCaptura && esVieja(f.fecha, dias: diasCaptura, hoy: hoy) { poner(f, .capturaVieja) }
        for g in duplicados(fotos) { for f in g.dropFirst() { poner(f, .duplicado) } }
        for g in rafagasSobrantes(fotos) { poner(g, .rafaga) }
        return r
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
    static func duplicados(_ fotos: [Foto]) -> [[Foto]] {
        let candidatas = fotos.filter { $0.rafaga == nil && $0.fecha != nil && $0.bytes > 0 }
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

    /// La carpeta de destino: Categoría/Año («Documentos/2026»), o Categoría/Sin fecha.
    static func carpeta(_ a: Archivo) -> String {
        categoria(a).carpeta + "/" + album(anio: a.fecha)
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

    /// El plan de movimientos: cada archivo a Categoría/Año con su nombre claro; los repetidos (misma huella, se queda el más
    /// antiguo), las capturas de más de 30 días y los comprimidos de más de un año a «Para revisar · eliminar/Categoría».
    /// Los documentos, contratos y facturas nunca van a revisar por viejos. Lo que ya está donde le toca no se mueve. Dos
    /// archivos con el mismo destino no se pisan: «nombre (2).ext». `existentes` son las rutas que ya hay en la carpeta.
    static func plan(_ archivos: [Archivo], hoy: Date, existentes: Set<String> = []) -> [Movimiento] {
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
            let dir = motivo == nil ? carpeta(a) : paraRevisar + "/" + cat.carpeta
            var destino = dir + "/" + nombreClaro(a)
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
