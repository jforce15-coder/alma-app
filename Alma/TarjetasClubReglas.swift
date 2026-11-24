import Foundation

/// Tarjetas de clubes (Juan, 17-nov-2026): «guardar en mi perfil las tarjetas de clubes de compra o de cliente frecuente
/// (como las del supermercado) y que, al pedirlas por voz, se muestren en pantalla para enseñárselas al dependiente».
/// Ajuste del mismo día: también boletos de avión, tren, conciertos y eventos (TipoTarjeta), con su fecha y un detalle.
/// Ajuste (Juan, 24-nov-2026): también se agregan subiendo una imagen (Fotos o Archivos: foto, captura o PDF). Qué se hace
/// con lo que Vision encontró en ella (un código, varios o ninguno) y qué se prellena del texto: al final de este archivo.
/// Aquí va solo la lógica pura (sin iOS), probada sola en Pruebas/TarjetasClub: el código de barras de cada formato, cómo
/// se encuentra la tarjeta que pidió por su nombre y qué se le contesta a Alma. La pantalla y el llavero: TarjetasClub.swift.

/// Qué es (Juan, 17-nov-2026, ajuste: «sumar el soporte para tickets de avión, tren, conciertos y eventos ocasionales para
/// mostrarlos por voz»). Una tarjeta de club no vence; un boleto lleva su fecha y deja de ofrecerse un día después.
enum TipoTarjeta: String, Codable, CaseIterable {
    case club, avion, tren, concierto, evento

    var nombre: String {
        switch self {
        case .club: return "Tarjeta de club"
        case .avion: return "Boleto de avión"
        case .tren: return "Boleto de tren"
        case .concierto: return "Boleto de concierto"
        case .evento: return "Boleto de evento"
        }
    }
    var boleto: Bool { self != .club }
    /// «la tarjeta de La Torre», «el boleto de Vuelo a Madrid»: como Alma lo dice.
    func cual(_ nombre: String) -> String { (boleto ? "el boleto de " : "la tarjeta de ") + nombre }
    /// Palabras con que se pide por voz cuando no se dice el nombre («mi boleto de avión», «la entrada del concierto»).
    var palabras: Set<String> {
        switch self {
        case .club: return ["tarjeta", "club", "cliente", "frecuente", "puntos", "super", "supermercado"]
        case .avion: return ["avion", "vuelo", "aerolinea", "abordar", "embarque", "aeropuerto"]
        case .tren: return ["tren", "estacion"]
        case .concierto: return ["concierto", "show", "festival"]
        case .evento: return ["evento", "partido", "teatro", "museo", "cine", "feria", "obra"]
        }
    }
}

/// Una tarjeta de club o un boleto guardado en el iPhone.
struct TarjetaClub: Codable, Identifiable, Equatable {
    var id: String
    /// El nombre del club como Juan lo dice («La Torre», «PriceSmart»).
    var nombre: String
    /// El número o el texto que lleva el código.
    var numero: String
    var formato: FormatoCodigo
    /// Opcional: a nombre de quién está (algunas cajas lo piden).
    var titular: String = ""
    var tipo: TipoTarjeta = .club
    /// Solo boletos: el día (yyyy-MM-dd), opcional.
    var fecha: String = ""
    /// Solo boletos: asiento, puerta, sección… (opcional).
    var detalle: String = ""
}

extension TarjetaClub {
    /// Las tarjetas guardadas antes de los boletos no traen tipo, fecha ni detalle: se leen igual (como tarjeta de club).
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        nombre = try c.decode(String.self, forKey: .nombre)
        numero = try c.decode(String.self, forKey: .numero)
        formato = try c.decode(FormatoCodigo.self, forKey: .formato)
        titular = try c.decodeIfPresent(String.self, forKey: .titular) ?? ""
        tipo = (try? c.decodeIfPresent(TipoTarjeta.self, forKey: .tipo)) ?? .club
        fecha = try c.decodeIfPresent(String.self, forKey: .fecha) ?? ""
        detalle = try c.decodeIfPresent(String.self, forKey: .detalle) ?? ""
    }
}

/// Cómo se dibuja el número para que la caja lo lea.
enum FormatoCodigo: String, Codable, CaseIterable {
    case ean13, ean8, code128, code39, qr, pdf417, aztec
    /// Solo el número, sin código (tarjetas que el cajero teclea).
    case numero
    /// La imagen que subió, tal cual (no tenía un código que la app sepa dibujar igual): tarjeta o boleto visual.
    case imagen

    var nombre: String {
        switch self {
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .code128: return "Code 128"
        case .code39: return "Code 39"
        case .qr: return "QR"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .numero: return "Solo el número"
        case .imagen: return "La imagen tal cual"
        }
    }
    /// Los que se dibujan en dos dimensiones (cuadrados).
    var cuadrado: Bool { self == .qr || self == .aztec }
}

enum ReglasTarjetas {

    // MARK: - Formato

    /// El formato que mejor encaja con un número tecleado: EAN si son 13, 12 (UPC-A) u 8 dígitos con su dígito de control
    /// bien; si no, Code 128, que lee casi cualquier caja.
    static func formatoSugerido(_ numero: String) -> FormatoCodigo {
        let d = limpio(numero)
        guard !d.isEmpty, d.allSatisfy(\.isASCIIDigit) else { return .code128 }
        if d.count == 13, eanValido(d) { return .ean13 }
        if d.count == 12, eanValido("0" + d) { return .ean13 }   // UPC-A es un EAN-13 que empieza en 0
        if d.count == 8, eanValido(d) { return .ean8 }
        return .code128
    }

    /// El número sin espacios ni guiones (como lo teclean o lo copian de la tarjeta).
    static func limpio(_ s: String) -> String {
        s.filter { !$0.isWhitespace && $0 != "-" }
    }

    /// Lo que de verdad lleva el código de ese formato (UPC-A de 12 dígitos pasa a EAN-13 con un 0 adelante).
    static func contenido(_ numero: String, _ f: FormatoCodigo) -> String {
        switch f {
        case .ean13: let d = limpio(numero); return d.count == 12 ? "0" + d : d
        case .ean8: return limpio(numero)
        case .code39: return numero.trimmingCharacters(in: .whitespaces).uppercased()
        default: return numero.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// ¿Ese número se puede dibujar en ese formato? (para avisar al guardar, no después en la caja)
    static func sePuede(_ numero: String, _ f: FormatoCodigo) -> Bool {
        if f == .imagen { return true }
        let c = contenido(numero, f)
        guard !c.isEmpty else { return false }
        switch f {
        case .ean13: return barrasEAN13(c) != nil
        case .ean8: return barrasEAN8(c) != nil
        case .code39: return barrasCode39(c) != nil
        case .code128: return c.allSatisfy { $0.isASCII && ($0.asciiValue ?? 0) >= 32 && ($0.asciiValue ?? 0) < 127 } && c.count <= 80
        case .qr, .pdf417, .aztec: return c.utf8.count <= 1000
        case .numero, .imagen: return true
        }
    }

    // MARK: - EAN

    /// El dígito de control de un EAN (8 o 13) a partir de los dígitos sin él.
    static func digitoControl(_ cuerpo: String) -> Int? {
        let n = cuerpo.compactMap { $0.wholeNumberValue }
        guard n.count == cuerpo.count, !n.isEmpty else { return nil }
        let suma = n.reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - suma % 10) % 10
    }

    static func eanValido(_ d: String) -> Bool {
        guard d.count >= 8, d.allSatisfy(\.isASCIIDigit), let ultimo = d.last?.wholeNumberValue else { return false }
        return digitoControl(String(d.dropLast())) == ultimo
    }

    private static let L = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static func R(_ n: Int) -> String { String(L[n].map { $0 == "0" ? "1" : "0" }) }
    private static func G(_ n: Int) -> String { String(R(n).reversed()) }
    private static let paridad = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"]

    /// Las 95 franjas de un EAN-13 (true = barra negra), o nil si el número no es un EAN-13 válido.
    static func barrasEAN13(_ d: String) -> [Bool]? {
        guard d.count == 13, eanValido(d) else { return nil }
        let n = d.compactMap { $0.wholeNumberValue }
        let p = Array(paridad[n[0]])
        var s = "101"
        for i in 1...6 { s += p[i - 1] == "L" ? L[n[i]] : G(n[i]) }
        s += "01010"
        for i in 7...12 { s += R(n[i]) }
        s += "101"
        return s.map { $0 == "1" }
    }

    /// Las 67 franjas de un EAN-8, o nil si no es válido.
    static func barrasEAN8(_ d: String) -> [Bool]? {
        guard d.count == 8, eanValido(d) else { return nil }
        let n = d.compactMap { $0.wholeNumberValue }
        var s = "101"
        for i in 0...3 { s += L[n[i]] }
        s += "01010"
        for i in 4...7 { s += R(n[i]) }
        s += "101"
        return s.map { $0 == "1" }
    }

    // MARK: - Code 39

    /// Cada carácter: 9 elementos (barra, espacio, barra…), 1 = ancho. Siempre 3 anchos.
    static let tablaCode39: [Character: String] = [
        "0": "000110100", "1": "100100001", "2": "001100001", "3": "101100000", "4": "000110001",
        "5": "100110000", "6": "001110000", "7": "000100101", "8": "100100100", "9": "001100100",
        "A": "100001001", "B": "001001001", "C": "101001000", "D": "000011001", "E": "100011000",
        "F": "001011000", "G": "000001101", "H": "100001100", "I": "001001100", "J": "000011100",
        "K": "100000011", "L": "001000011", "M": "101000010", "N": "000010011", "O": "100010010",
        "P": "001010010", "Q": "000000111", "R": "100000110", "S": "001000110", "T": "000010110",
        "U": "110000001", "V": "011000001", "W": "111000000", "X": "010010001", "Y": "110010000",
        "Z": "011010000", "-": "010000101", ".": "110000100", " ": "011000100", "$": "010101000",
        "/": "010100010", "+": "010001010", "%": "000101010", "*": "010010100"]

    /// Las franjas de un Code 39 con sus asteriscos de inicio y fin (ancho = 3 módulos), o nil si trae algo que no cabe.
    static func barrasCode39(_ texto: String) -> [Bool]? {
        let t = texto.uppercased()
        guard !t.isEmpty, !t.contains("*"), t.allSatisfy({ tablaCode39[$0] != nil }) else { return nil }
        var r: [Bool] = []
        for (k, c) in ("*" + t + "*").enumerated() {
            if k > 0 { r.append(false) }   // el espacio angosto entre caracteres
            for (i, e) in tablaCode39[c]!.enumerated() {
                r += Array(repeating: i % 2 == 0, count: e == "1" ? 3 : 1)
            }
        }
        return r
    }

    // MARK: - Encontrar la que pidió

    // MARK: - Fechas de los boletos

    private static let meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    /// Hoy en el teléfono, como yyyy-MM-dd.
    static func hoy(_ ahora: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: ahora)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Un boleto ya pasó al día siguiente de su fecha (el de un vuelo de madrugada sigue sirviendo ese día). Una tarjeta
    /// de club o un boleto sin fecha nunca pasa.
    static func paso(_ t: TarjetaClub, hoy: String) -> Bool {
        guard t.tipo.boleto, t.fecha.count == 10 else { return false }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        guard let d = f.date(from: t.fecha) else { return false }
        return f.string(from: d.addingTimeInterval(86_400)) < hoy
    }

    /// «20 nov» (con el año si no es este).
    static func fechaCorta(_ f: String, hoy: String) -> String {
        let p = f.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return "" }
        return "\(p[2]) \(meses[p[1] - 1])" + (hoy.hasPrefix(String(format: "%04d", p[0])) ? "" : " \(p[0])")
    }

    /// Qué tipo pidió, si lo dijo («mi boleto de avión» → avión). Nil si no dijo ninguno de boleto.
    static func tipoPedido(_ pedido: String) -> TipoTarjeta? {
        let w = Set(pedido.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }.reduce(into: "") { $0.append($1) }.split(separator: " ").map(String.init))
        return TipoTarjeta.allCases.first { $0.boleto && !$0.palabras.isDisjoint(with: w) }
    }

    enum Encontrada: Equatable {
        case una(TarjetaClub)
        case varias([TarjetaClub])
        case ninguna
    }

    /// Palabras que se dicen alrededor del nombre y no lo distinguen («mi tarjeta del club de La Torre»).
    private static let relleno: Set<String> = ["tarjeta", "tarjetas", "club", "clubes", "de", "del", "la", "el", "los", "las", "mi", "mis",
                                                "cliente", "frecuente", "puntos", "socio", "membresia", "card", "the", "my", "rewards",
                                                "boleto", "boletos", "ticket", "tickets", "entrada", "entradas", "pase", "a", "al", "para", "en"]

    static func normal(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }
            .reduce(into: "") { $0.append($1) }
            .split(separator: " ").filter { !relleno.contains(String($0)) }.joined(separator: " ")
    }

    /// La tarjeta o el boleto que pidió por voz. Primero entre lo vigente (los boletos que ya pasaron no se ofrecen); si ahí
    /// no está, entre todo. Si no dijo un nombre que encaje pero sí el tipo («mi boleto de avión»), el de ese tipo: con
    /// varios, el más próximo por fecha.
    static func buscar(_ pedido: String, en tarjetas: [TarjetaClub], hoy: String = ReglasTarjetas.hoy()) -> Encontrada {
        let vigentes = tarjetas.filter { !paso($0, hoy: hoy) }
        let r = buscarNombre(pedido, en: vigentes)
        if r != .ninguna { return r }
        if let tipo = tipoPedido(pedido) {
            let deTipo = vigentes.filter { $0.tipo == tipo }
            if deTipo.count == 1 { return .una(deTipo[0]) }
            let conFecha = deTipo.filter { !$0.fecha.isEmpty }.sorted { $0.fecha < $1.fecha }
            if deTipo.count > 1, conFecha.count == deTipo.count, conFecha[0].fecha != conFecha[1].fecha { return .una(conFecha[0]) }
            if deTipo.count > 1 { return .varias(deTipo) }
        }
        return vigentes.count == tarjetas.count ? .ninguna : buscarNombre(pedido, en: tarjetas.filter { paso($0, hoy: hoy) })
    }

    /// Por el nombre: primero el nombre igual, luego el que contiene lo que dijo (o al revés), luego por palabras sueltas.
    /// Sin nombre y con una sola guardada, esa.
    static func buscarNombre(_ pedido: String, en tarjetas: [TarjetaClub]) -> Encontrada {
        guard !tarjetas.isEmpty else { return .ninguna }
        let q = normal(pedido)
        if q.isEmpty { return tarjetas.count == 1 ? .una(tarjetas[0]) : .varias(tarjetas) }
        let sinEspacio = { (s: String) in s.replacingOccurrences(of: " ", with: "") }
        let iguales = tarjetas.filter { sinEspacio(normal($0.nombre)) == sinEspacio(q) }
        if iguales.count == 1 { return .una(iguales[0]) }
        if iguales.count > 1 { return .varias(iguales) }
        let contienen = tarjetas.filter {
            let n = sinEspacio(normal($0.nombre)); let p = sinEspacio(q)
            return !n.isEmpty && (n.contains(p) || p.contains(n))
        }
        if contienen.count == 1 { return .una(contienen[0]) }
        if contienen.count > 1 { return .varias(contienen) }
        let palabras = Set(q.split(separator: " ").map(String.init).filter { $0.count >= 3 })
        let porPalabra = tarjetas.filter { !palabras.isDisjoint(with: normal($0.nombre).split(separator: " ").map(String.init)) }
        if porPalabra.count == 1 { return .una(porPalabra[0]) }
        if porPalabra.count > 1 { return .varias(porPalabra) }
        return .ninguna
    }

    // MARK: - Lo que se le contesta a Alma

    static func lista(_ t: [TarjetaClub]) -> String {
        let n = t.map(\.nombre)
        if n.count <= 1 { return n.first ?? "" }
        return n.dropLast().joined(separator: ", ") + " y " + n.last!
    }

    /// Qué se hace y qué se le dice a Alma (la herramienta mostrar_tarjeta_club). `mostrar` es la tarjeta que se pone en
    /// pantalla (nil si no se muestra nada); `pendiente` = se mostrará al abrir la app (el teléfono estaba bloqueado).
    static func respuesta(pedido: String, tarjetas: [TarjetaClub], pantalla: Bool, hoy: String = ReglasTarjetas.hoy()) -> (texto: String, mostrar: TarjetaClub?, pendiente: Bool, error: Bool) {
        if tarjetas.isEmpty {
            return ("No tiene ninguna tarjeta ni boleto guardado en este iPhone. Dile en una frase que lo agregue en Ajustes → Tarjetas y boletos (puede escanearlo con la cámara o subir una imagen) y que luego te lo pida.", nil, false, true)
        }
        switch buscar(pedido, en: tarjetas, hoy: hoy) {
        case .una(let t):
            let cual = t.tipo.cual(t.nombre)
            if pantalla {
                return ("Listo: \(cual) ya está en la pantalla, con el brillo al máximo, para enseñarlo. Dilo en una frase corta; no leas el número.", t, false, false)
            }
            return ("El teléfono está bloqueado: \(cual) aparece en cuanto abra la app. Dilo en una frase corta; no leas el número.", t, true, false)
        case .varias(let v):
            return ("Hay varias que encajan: \(lista(v)). Pregúntale cuál, en una frase, y vuelve a llamar con ese nombre.", nil, false, true)
        case .ninguna:
            let vigentes = tarjetas.filter { !paso($0, hoy: hoy) }
            return ("No tiene guardado «\(pedido)». Lo que tiene: \(vigentes.isEmpty ? "solo boletos que ya pasaron" : lista(vigentes)). Díselo en una frase; si quiere otro, se agrega en Ajustes → Tarjetas y boletos.", nil, false, true)
        }
    }
}

// MARK: - Subir una imagen (Juan, 24-nov-2026)

/// Un código que Vision encontró en la imagen subida: lo que lleva y su simbología (el rawValue de VNBarcodeSymbology,
/// p. ej. «VNBarcodeSymbologyQR»; también vale «QR»).
struct CodigoEnImagen: Equatable {
    var texto: String
    var simbologia: String
}

/// Una línea de texto que Vision leyó y su alto (0–1, relativo a la imagen): la letra más grande suele ser el nombre.
struct LineaTexto: Equatable {
    var texto: String
    var alto: Double
}

/// Qué se hace con la imagen subida («Subir una imagen» en Ajustes → Tarjetas y boletos).
enum EleccionImagen: Equatable {
    /// Un solo código que la app sabe dibujar igual: la tarjeta se crea como al escanear.
    case codigo(CodigoEnImagen)
    /// Varios: Juan elige cuál (o la imagen tal cual).
    case varios([CodigoEnImagen])
    /// Ninguno que se pueda dibujar igual: se guarda la imagen tal cual (tarjeta o boleto visual). `numero` = lo que lleva
    /// un código que la app no sabe dibujar (Data Matrix, UPC-E…), si es uno solo y corto, para verlo debajo; si no, vacío.
    case imagen(numero: String)
}

/// Lo que se prellena al subir una imagen. Vacío = no se encontró.
struct SugerenciaImagen: Equatable {
    var nombre = ""
    var fecha = ""
    var detalle = ""
    var tipo: TipoTarjeta? = nil
}

extension ReglasTarjetas {

    /// El formato para volver a dibujar un código leído (con la cámara o en una imagen) igual al original, o nil si la app
    /// no sabe dibujarlo así (Data Matrix, UPC-E, ITF, Codabar…) o no cabe.
    static func formatoDe(_ simbologia: String, _ texto: String) -> FormatoCodigo? {
        var s = simbologia.lowercased()
        if s.hasPrefix("vnbarcodesymbology") { s.removeFirst("vnbarcodesymbology".count) }
        let f: FormatoCodigo?
        switch s {
        case "ean13": f = sePuede(texto, .ean13) ? .ean13 : .code128
        case "ean8": f = sePuede(texto, .ean8) ? .ean8 : .code128
        case "code39", "code39checksum", "code39fullascii", "code39fullasciichecksum": f = sePuede(texto, .code39) ? .code39 : .code128
        case "code128": f = .code128
        case "qr", "microqr": f = .qr
        case "pdf417", "micropdf417": f = .pdf417
        case "aztec": f = .aztec
        default: f = nil
        }
        guard let f, sePuede(texto, f) else { return nil }
        return f
    }

    /// Con lo que Vision encontró: uno que se sabe dibujar → ese; varios → que elija; ninguno → la imagen tal cual.
    /// El mismo contenido leído dos veces cuenta una.
    static func eleccion(_ codigos: [CodigoEnImagen]) -> EleccionImagen {
        var vistos = Set<String>(), unicos: [CodigoEnImagen] = []
        for c in codigos {
            let clave = c.texto.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clave.isEmpty, vistos.insert(clave).inserted else { continue }
            unicos.append(c)
        }
        let buenos = unicos.filter { formatoDe($0.simbologia, $0.texto) != nil }
        if buenos.count == 1 { return .codigo(buenos[0]) }
        if buenos.count > 1 { return .varios(buenos) }
        guard unicos.count == 1 else { return .imagen(numero: "") }
        let n = unicos[0].texto.trimmingCharacters(in: .whitespacesAndNewlines)
        return .imagen(numero: n.count <= 40 && !n.contains("\n") ? n : "")
    }

    /// Lo que se prellena al subir una imagen. Si el código elegido es un pase de abordar (BCBP), de ahí: el vuelo, la
    /// fecha y el asiento. Si no, del texto: el nombre es la línea con la letra más grande que parece un nombre; la fecha,
    /// la más próxima de ayer en adelante; el tipo, por sus palabras (vuelo, tren, concierto, entrada…).
    static func sugerencia(lineas: [LineaTexto], codigo: String = "", hoy: String = ReglasTarjetas.hoy()) -> SugerenciaImagen {
        if let p = paseDeAbordar(codigo, hoy: hoy) { return p }
        let textos = lineas.map(\.texto)
        return SugerenciaImagen(nombre: nombreProbable(lineas, codigo: codigo, hoy: hoy), fecha: fechaProbable(textos, hoy: hoy),
                                detalle: "", tipo: tipoProbable(textos))
    }

    /// Solo se prellena lo que sigue vacío (lo que Juan ya escribió no se toca); el tipo, solo si seguía en «Tarjeta de club».
    static func prellenar(_ t: TarjetaClub, con s: SugerenciaImagen) -> TarjetaClub {
        var t = t
        if t.nombre.trimmingCharacters(in: .whitespaces).isEmpty { t.nombre = s.nombre }
        if t.tipo == .club, let tipo = s.tipo { t.tipo = tipo }
        if t.fecha.isEmpty { t.fecha = s.fecha }
        if t.detalle.isEmpty { t.detalle = s.detalle }
        return t
    }

    // MARK: Pase de abordar (BCBP, el PDF417 o Aztec de las aerolíneas)

    /// «M1APELLIDO/NOMBRE…» con sus campos fijos: origen (30-32), destino (33-35), aerolínea (36-38), vuelo (39-43),
    /// día del año (44-46) y asiento (48-51). Nil si no es un pase de abordar.
    static func paseDeAbordar(_ codigo: String, hoy: String) -> SugerenciaImagen? {
        let a = Array(codigo)
        guard a.count >= 58, a[0] == "M", ("1"..."4").contains(a[1]) else { return nil }
        func campo(_ i: Int, _ n: Int) -> String { String(a[i..<(i + n)]).trimmingCharacters(in: .whitespaces) }
        let desde = campo(30, 3), hasta = campo(33, 3)
        guard desde.count == 3, hasta.count == 3, (desde + hasta).allSatisfy({ $0.isLetter && $0.isUppercase }) else { return nil }
        var s = SugerenciaImagen(nombre: "Vuelo \(desde)-\(hasta)", tipo: .avion)
        if let d = Int(campo(44, 3)) { s.fecha = fechaJuliana(d, hoy: hoy) }
        let linea = campo(36, 3), vuelo = String(campo(39, 5).drop(while: { $0 == "0" })),
            asiento = String(campo(48, 4).drop(while: { $0 == "0" }))
        s.detalle = [linea.isEmpty || vuelo.isEmpty ? "" : "\(linea) \(vuelo)", asiento.isEmpty ? "" : "Asiento \(asiento)"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        return s
    }

    /// El día del año del pase (1-366) en el año más cercano a hoy (un vuelo de fin de año visto en enero, o al revés).
    static func fechaJuliana(_ dia: Int, hoy: String) -> String {
        guard (1...366).contains(dia), let y = Int(hoy.prefix(4)), let h = fechaISO(hoy) else { return "" }
        var mejor: (String, Double)?
        for anio in [y - 1, y, y + 1] {
            guard let inicio = fechaISO(String(format: "%04d-01-01", anio)) else { continue }
            let d = inicio.addingTimeInterval(Double(dia - 1) * 86_400)
            let texto = formatoISO().string(from: d)
            guard texto.hasPrefix(String(format: "%04d", anio)) else { continue }   // el 366 en un año que no es bisiesto
            let dist = abs(d.timeIntervalSince(h))
            if mejor == nil || dist < mejor!.1 { mejor = (texto, dist) }
        }
        return mejor?.0 ?? ""
    }

    // MARK: Del texto de la imagen

    /// Palabras que no son el nombre del club ni del evento (las etiquetas del boleto o de la tarjeta).
    private static let noNombre: Set<String> = ["boarding", "pass", "pase", "abordar", "embarque", "tarjeta", "card", "nombre", "name", "fecha",
        "date", "gate", "puerta", "seat", "asiento", "vuelo", "flight", "ticket", "tickets", "boleto", "entrada", "admit", "one", "socio",
        "member", "miembro", "numero", "number", "no", "hora", "time", "sala", "fila", "row", "section", "seccion", "precio", "price",
        "total", "valido", "valid", "hasta", "until", "desde", "from", "to", "de", "del", "la", "el", "the", "of", "y", "and"]

    /// La línea con la letra más grande que parece un nombre: con letras, sin enlaces, sin fechas, que no sea el código.
    /// Si viene toda en mayúsculas, se escribe como nombre («LA TORRE» → «La Torre»).
    static func nombreProbable(_ lineas: [LineaTexto], codigo: String = "", hoy: String = ReglasTarjetas.hoy()) -> String {
        var mejor: LineaTexto?
        for l in lineas {
            let t = l.texto.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            let sinEspacio = t.filter { !$0.isWhitespace }
            let letras = sinEspacio.filter(\.isLetter).count
            guard (3...40).contains(t.count), letras >= 3, Double(letras) >= 0.6 * Double(sinEspacio.count) else { continue }
            let w = t.lowercased()
            if w.contains("http") || w.contains("www") || w.contains("@") || w.contains(".com") { continue }
            if !codigo.isEmpty, codigo.contains(t) { continue }
            guard tokens(t).contains(where: { $0.count >= 2 && $0.contains(where: \.isLetter) && !noNombre.contains($0) }),
                  fechasEn(t, hoy: hoy).isEmpty else { continue }
            if mejor == nil || l.alto > mejor!.alto { mejor = LineaTexto(texto: t, alto: l.alto) }
        }
        guard let t = mejor?.texto else { return "" }
        return t == t.uppercased() && t != t.lowercased() ? t.lowercased().capitalized : t
    }

    /// La fecha del boleto: la más próxima de ayer en adelante (las ya pasadas, como la de compra o la de nacimiento,
    /// no se ofrecen). Vacía si no hay.
    static func fechaProbable(_ textos: [String], hoy: String) -> String {
        textos.flatMap { fechasEn($0, hoy: hoy) }.filter { diaSiguiente($0) >= hoy }.min() ?? ""
    }

    /// El tipo por sus palabras: avión, tren, concierto o evento (en ese orden). Nil = parece tarjeta de club.
    static func tipoProbable(_ textos: [String]) -> TipoTarjeta? {
        let w = Set(textos.flatMap(tokens))
        let pistas: [(TipoTarjeta, Set<String>)] = [
            (.avion, ["boarding", "abordar", "embarque", "flight", "vuelo", "airline", "airlines", "airways", "aerolinea", "gate"]),
            (.tren, ["tren", "train", "renfe", "ouigo", "iryo", "anden", "platform", "vagon", "rail"]),
            (.concierto, ["concierto", "concert", "tour", "festival", "gira"]),
            (.evento, ["entrada", "ticket", "tickets", "admit", "evento", "event", "partido", "match", "teatro", "theatre", "theater",
                       "cine", "cinema", "museo", "museum", "estadio", "stadium", "boleto"])]
        return pistas.first { !$0.1.isDisjoint(with: w) }?.0
    }

    /// Las palabras sin tildes ni mayúsculas.
    static func tokens(_ s: String) -> [String] {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }.reduce(into: "") { $0.append($1) }
            .split(separator: " ").map(String.init)
    }

    private static let mesesTres: [String: Int] = ["ene": 1, "jan": 1, "feb": 2, "mar": 3, "abr": 4, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "ago": 8, "aug": 8, "sep": 9, "set": 9, "oct": 10, "nov": 11, "dic": 12, "dec": 12]
    private static let mesesLargos: Set<String> = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre",
        "setiembre", "octubre", "noviembre", "diciembre", "january", "february", "march", "april", "june", "july", "august", "september",
        "october", "november", "december", "sept"]

    /// «nov», «noviembre», «Nov.», «NOV» → 11. «martes», «mayor» o «set» solo no son meses.
    static func mes(_ palabra: String) -> Int? {
        let w = palabra.lowercased()
        guard w.count >= 3, w != "set", let m = mesesTres[String(w.prefix(3))] else { return nil }
        return w.count == 3 || mesesLargos.contains(w) ? m : nil
    }

    /// Todas las fechas que trae un texto, como yyyy-MM-dd: «2026-11-20», «20/11/2026», «20-11-26», «20 nov 2026»,
    /// «20 de noviembre de 2026», «20NOV», «Nov 20, 2026». Día primero (como en Guatemala y España). Sin año: el próximo.
    static func fechasEn(_ texto: String, hoy: String) -> [String] {
        let s = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        var r: [String] = []
        for g in grupos(#"(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)"#, s) {
            if let f = iso(Int(g[0]), Int(g[1]), Int(g[2])) { r.append(f) }
        }
        for g in grupos(#"(?<![\d-])(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?![\d-])"#, s) {
            guard var d = Int(g[0]), var m = Int(g[1]), let y = Int(g[2]) else { continue }
            if m > 12, d <= 12 { swap(&d, &m) }   // 11/20/2026: al estilo de EE. UU.
            if let f = iso(y < 100 ? 2000 + y : y, m, d) { r.append(f) }
        }
        for g in grupos(#"(?<!\d)(\d{1,2})(?:st|nd|rd|th)?\s*(?:de\s+)?([a-z]{3,10})\.?(?:,?\s*(?:del?\s+)?(\d{4}|\d{2})(?![\d:]))?"#, s) {
            guard let d = Int(g[0]), let m = mes(g[1]) else { continue }
            if let f = conAnio(g[2], m, d, hoy: hoy) { r.append(f) }
        }
        for g in grupos(#"(?<![a-z\d])(?<!\d\s)([a-z]{3,10})\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?![\d:])(?:,?\s+(\d{4}))?"#, s) {
            guard let m = mes(g[0]), let d = Int(g[1]) else { continue }
            if let f = conAnio(g[2], m, d, hoy: hoy) { r.append(f) }
        }
        return r
    }

    /// Con el año escrito (2 o 4 cifras) o, sin año, el primero en que la fecha todavía no pasó.
    private static func conAnio(_ anio: String, _ m: Int, _ d: Int, hoy: String) -> String? {
        if let y = Int(anio) { return iso(y < 100 ? 2000 + y : y, m, d) }
        guard let y = Int(hoy.prefix(4)) else { return nil }
        for a in [y, y + 1] { if let f = iso(a, m, d), diaSiguiente(f) >= hoy { return f } }
        return nil
    }

    /// yyyy-MM-dd si la fecha existe (no el 31 de noviembre) y el año es razonable.
    static func iso(_ y: Int?, _ m: Int?, _ d: Int?) -> String? {
        guard let y, let m, let d, (2000...2100).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
        let f = String(format: "%04d-%02d-%02d", y, m, d)
        guard let fecha = fechaISO(f), formatoISO().string(from: fecha) == f else { return nil }
        return f
    }

    private static func formatoISO() -> DateFormatter {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); f.isLenient = false
        return f
    }
    private static func fechaISO(_ s: String) -> Date? { formatoISO().date(from: s) }
    private static func diaSiguiente(_ s: String) -> String {
        guard let d = fechaISO(s) else { return "" }
        return formatoISO().string(from: d.addingTimeInterval(86_400))
    }

    /// Los grupos de cada coincidencia (vacío si un grupo opcional no vino).
    private static func grupos(_ patron: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: patron) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
