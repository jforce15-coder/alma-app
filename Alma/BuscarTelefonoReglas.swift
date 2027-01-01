import Foundation

/// Buscar en mi teléfono (Juan, 31-dic-2026: «Alma debería tener acceso a mis fotos si hoy no está teniendo»). Juan le pide a
/// Alma algo que está en sus Fotos o en sus Archivos; el Hub deja un pedido (qué buscar) y la app, abierta, busca aquí mismo.
/// La lógica, sin PhotoKit ni red. Quien busca: BuscarTelefono.swift. La única salida: BuscarTelefonoHub.swift.
/// Decisión 260 del Hub (docs/decisiones/260-alma-busca-en-tu-telefono.md); contrato: specs/2026-12-31-alma-busca-fotos/spec.md
///   · Sale del teléfono solo lo que encaja con lo que pidió en ese momento: como mucho `maxCosas`, reducidas y sin ubicación.
///   · Nunca el carrete, ni el índice, ni una lista de nombres, ni una subida de fondo.
///   · Una foto con personas no sale: se le muestra a él aquí. Si no se pudo saber si hay personas, tampoco sale.
///   · Los números largos se leen en el momento para comparar y no se guardan.
///   · Lo que no se pudo mirar se dice con un código cerrado (NoPude); el Hub pone la frase.
enum BuscarTelefonoReglas {
    enum Tipo: String { case todo, capturas, documentos, fotos, archivos }
    enum Clase: String { case captura, documento, foto, archivo }
    enum NoPude: String, CaseIterable {
        case fotosSinPermiso = "fotos_sin_permiso", fotosLimitado = "fotos_limitado", fotosNube = "fotos_nube", fotosTiempo = "fotos_tiempo"
        case archivosSinCarpeta = "archivos_sin_carpeta", archivosSinPermiso = "archivos_sin_permiso", archivosNube = "archivos_nube"
        case archivosTiempo = "archivos_tiempo", archivosTipo = "archivos_tipo"

        /// Lo mismo, en la hoja de la app.
        var frase: String {
            switch self {
            case .fotosSinPermiso: return "Alma no tiene permiso de ver tus Fotos."
            case .fotosLimitado: return "Alma solo puede ver algunas de tus fotos."
            case .fotosNube: return "Algunas fotos están en iCloud y no en el teléfono."
            case .fotosTiempo: return "Alcancé a mirar una parte de tus fotos: primero las capturas y las más nuevas."
            case .archivosSinCarpeta: return "Todavía no has elegido en qué carpetas de Archivos puedo buscar."
            case .archivosSinPermiso: return "Una de tus carpetas de Archivos hay que elegirla otra vez."
            case .archivosNube: return "Algunos archivos están en iCloud y no en el teléfono."
            case .archivosTiempo: return "Alcancé a mirar una parte de tus archivos."
            case .archivosTipo: return "Algunos archivos son de un tipo que todavía no sé leer."
            }
        }
    }

    // MARK: Topes

    static let maxCosas = 4
    /// Cuántas fotos lee por encima en una búsqueda, y cuántas relee en grande.
    static let maxLeer = 400, maxReleer = 10
    static let segundosFotos = 25.0, segundosArchivos = 12.0
    static let maxArchivos = 4000, maxAbrir = 80, maxCarpetas = 6
    static let bytesArchivo: Int64 = 15_000_000
    /// Lo que sube: el lado mayor en px, los bytes de la imagen y las letras del texto.
    static let ladoSube = 1600.0, bytesImagen = 740_000, letras = 4000
    static let ladoLeer = 1000.0, ladoReleer = 2000.0
    /// Desde cuántos puntos algo «encaja».
    static let minimo = 2

    // MARK: El pedido del Hub

    struct Pedido: Equatable {
        var id: String
        var que: [String]
        var desde: Date?
        /// El primer instante que ya no cuenta (el día siguiente a «hasta»).
        var antesDe: Date?
        var tipo: Tipo
        var vence: Date
        var enFotos: Bool { tipo != .archivos }
        var enArchivos: Bool { tipo == .todo || tipo == .archivos || tipo == .documentos }
    }

    static func idValido(_ s: String) -> Bool {
        s.count == 33 && s.hasPrefix("b") && s.allSatisfy { $0.isASCII && ($0.isNumber || $0.isLowercase) }
    }

    /// Lo que contestó el Hub a «tomar». Sin pedido, mal armado o vencido: nil, y no se busca nada.
    static func pedido(_ j: [String: Any]?, ahora: Date, calendario: Calendar = .current) -> Pedido? {
        guard let j, (j["ok"] as? Bool) == true, let p = j["pedido"] as? [String: Any], let id = p["id"] as? String, idValido(id),
              let seg = (p["vence_s"] as? NSNumber)?.doubleValue, seg > 0 else { return nil }
        let que = (p["que"] as? [Any] ?? []).compactMap { $0 as? String }.map(normal).filter { $0.count >= 2 && $0.count <= 40 }
        let desde = dia(p["desde"] as? String, calendario)
        let hasta = dia(p["hasta"] as? String, calendario).flatMap { calendario.date(byAdding: .day, value: 1, to: $0) }
        guard !que.isEmpty || desde != nil else { return nil }
        return Pedido(id: id, que: Array(que.prefix(12)), desde: desde, antesDe: hasta, tipo: Tipo(rawValue: p["tipo"] as? String ?? "") ?? .todo,
                      vence: ahora.addingTimeInterval(min(seg, 7200)))
    }

    static func dia(_ s: String?, _ c: Calendar) -> Date? {
        let p = (s ?? "").split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, p[0] > 1990, p[0] < 2200, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        var d = DateComponents(); d.year = p[0]; d.month = p[1]; d.day = p[2]
        return c.date(from: d)
    }
    static func diaTexto(_ f: Date?, _ c: Calendar = .current) -> String {
        guard let f else { return "" }
        let d = c.dateComponents([.year, .month, .day], from: f)
        return String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
    }

    static func enFechas(_ f: Date?, _ p: Pedido) -> Bool {
        guard p.desde != nil || p.antesDe != nil else { return true }
        guard let f else { return false }
        return f >= (p.desde ?? .distantPast) && f < (p.antesDe ?? .distantFuture)
    }

    // MARK: ¿Encaja?

    static func cifra(_ c: Character) -> Bool { c.isASCII && c.isNumber }
    static func normal(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
    }

    /// Un número como se compara: «1,250.00», «1250» y «Q1.250,00» son el mismo. "" si no hay cifras.
    static func numero(_ s: String) -> String {
        var t = s.filter { cifra($0) || $0 == "," || $0 == "." }
        while let u = t.last, !cifra(u) { t.removeLast() }
        while let u = t.first, !cifra(u) { t.removeFirst() }
        guard !t.isEmpty else { return "" }
        var entero = t, decimales = ""
        if let i = t.lastIndex(where: { $0 == "," || $0 == "." }) {
            let cola = String(t[t.index(after: i)...])
            if cola.count <= 2 { entero = String(t[..<i]); decimales = cola }   // tres cifras después: era separador de miles
        }
        entero = entero.filter { $0 != "," && $0 != "." }
        while entero.count > 1, entero.hasPrefix("0") { entero.removeFirst() }
        while decimales.hasSuffix("0") { decimales.removeLast() }
        return decimales.isEmpty ? entero : entero + "." + decimales
    }
    static func esNumero(_ s: String) -> Bool {
        let cifras = s.filter(cifra).count
        return cifras > 0 && s.filter { $0.isLetter }.count <= 2 && cifras >= s.filter { $0.isLetter }.count
    }

    /// Lo que se compara de una foto o un archivo: sus palabras y sus números. Vive solo mientras dura la búsqueda.
    struct Leido {
        var palabras = Set<String>()
        var numeros = Set<String>()
        init(_ textos: [String]) {
            for t in textos {
                for w in normal(t).split(whereSeparator: { !$0.isLetter && !$0.isNumber }) { palabras.insert(raiz(String(w))) }
                for n in t.split(whereSeparator: { !(cifra($0) || $0 == "," || $0 == ".") }) {
                    let x = numero(String(n)); if !x.isEmpty { numeros.insert(x) }
                }
            }
        }
    }
    /// «Recibos» y «recibo» son la misma palabra.
    static func raiz(_ w: String) -> String {
        if w.count > 5, w.hasSuffix("es") { return String(w.dropLast(2)) }
        if w.count > 4, w.hasSuffix("s") || w.hasSuffix("e") { return String(w.dropLast()) }
        return w
    }

    /// Cuánto encaja con lo pedido: una palabra vale 2; un monto, 5 (uno de una o dos cifras, 1: solo no alcanza).
    static func puntos(_ p: Pedido, _ l: Leido) -> Int {
        var n = 0
        for q in p.que {
            if esNumero(q) {
                let x = numero(q); guard l.numeros.contains(x) else { continue }
                n += x.count >= 3 ? 5 : 1
            } else {
                let partes = Leido([q]).palabras
                if !partes.isEmpty, partes.isSubset(of: l.palabras) { n += 2 }
            }
        }
        return n
    }
    /// Sin palabras (solo un día): encaja lo de esas fechas que tenga algo escrito.
    static func encaja(_ p: Pedido, _ l: Leido) -> Bool { p.que.isEmpty ? l.palabras.count >= 3 : puntos(p, l) >= minimo }

    struct Candidata: Equatable {
        var id: String
        var puntos: Int
        var fecha: Date?
        var clase: Clase
    }
    /// Lo que más encaja primero; en empate, capturas y documentos antes que fotos, y lo más nuevo.
    static func ordenar(_ l: [Candidata]) -> [Candidata] {
        l.sorted { a, b in
            if a.puntos != b.puntos { return a.puntos > b.puntos }
            if (a.clase == .foto) != (b.clase == .foto) { return b.clase == .foto }
            let x = a.fecha ?? .distantPast, y = b.fecha ?? .distantPast
            return x != y ? x > y : a.id < b.id
        }
    }

    // MARK: En qué orden se miran las fotos

    /// Lo que se sabe de una foto sin abrirla: su fecha, si es captura y lo del índice de Ordenar (solo palabras cortas).
    struct Foto: Equatable {
        var id: String
        var fecha: Date?
        var captura = false
        var documento = false
        /// Las palabras y etiquetas del índice; nil: Ordenar no la ha mirado.
        var indice: [String]? = nil
    }
    static func porTipo(_ f: Foto, _ t: Tipo) -> Bool {
        switch t {
        case .todo, .fotos: return true
        case .capturas: return f.captura
        case .documentos: return f.documento || (f.indice == nil && !f.captura)   // sin mirar: puede ser un documento
        case .archivos: return false
        }
    }
    /// Cuáles se leen y en qué orden: las que el índice ya dice que encajan, las capturas, los documentos, las que nadie ha
    /// mirado y, si no se pidió otra cosa, el resto. `recorte`: quedaron fotos sin mirar.
    static func turno(_ fotos: [Foto], _ p: Pedido) -> (ids: [String], recorte: Bool) {
        func grupo(_ f: Foto) -> Int {
            if let i = f.indice, !p.que.isEmpty, puntos(p, Leido(i)) >= minimo { return 0 }
            if f.captura { return 1 }
            if f.documento { return 2 }
            return f.indice == nil ? 3 : 4
        }
        let l = fotos.filter { enFechas($0.fecha, p) && porTipo($0, p.tipo) }.map { (f: $0, g: grupo($0)) }
            .filter { $0.g < 4 }   // Ordenar ya la miró, no tiene texto y no encaja: no se abre
            .sorted { a, b in
                if a.g != b.g { return a.g < b.g }
                let x = a.f.fecha ?? .distantPast, y = b.f.fecha ?? .distantPast
                return x != y ? x > y : a.f.id < b.f.id
            }
        return (l.prefix(maxLeer).map { $0.f.id }, l.count > maxLeer)
    }

    // MARK: Lo que sale

    /// Una cosa encontrada. `personas`: nil si no se pudo saber.
    struct Cosa: Equatable {
        var id: String
        var clase: Clase
        var fecha: Date?
        var nombre = ""
        var texto = ""
        var imagen: Data? = nil
        var personas: Bool? = nil
    }
    /// Solo sale lo que seguro no tiene personas y trae algo que leer.
    static func puedeSalir(_ c: Cosa) -> Bool {
        c.personas == false && ((c.imagen.map { !$0.isEmpty && $0.count <= bytesImagen } ?? false) || !c.texto.isEmpty)
    }
    struct Entrega { var cuerpo: [String: Any]; var salen: [String]; var quedan: [String] }
    /// Lo que se le manda al Hub, y nada más. El nombre va solo en un archivo; de una foto, ni su identificador.
    static func entrega(_ p: Pedido, _ cosas: [Cosa], noPude: Set<NoPude>, calendario: Calendar = .current) -> Entrega {
        let salen = Array(cosas.filter(puedeSalir).prefix(maxCosas))
        let l: [[String: Any]] = salen.map { c in
            var o: [String: Any] = ["clase": c.clase.rawValue, "fecha": diaTexto(c.fecha, calendario), "texto": String(c.texto.prefix(letras))]
            if c.clase == .archivo { o["nombre"] = String(c.nombre.prefix(120)) }
            if let d = c.imagen, d.count <= bytesImagen { o["imagen"] = d.base64EncodedString() }
            return o
        }
        let con = Array(cosas.filter { $0.personas != false }.prefix(maxCosas))   // con personas, o no se pudo saber
        return Entrega(cuerpo: ["que": "entregar", "id": p.id, "cosas": l, "con_personas": con.count, "no_pude": NoPude.allCases.filter(noPude.contains).map { $0.rawValue }],
                       salen: salen.map { $0.id }, quedan: con.map { $0.id })
    }

    struct Respuesta: Equatable { var texto: String; var usadas: [String] }
    /// Lo que contestó Alma. `usadas` son números (1, 2…) en el orden en que salieron.
    static func respuesta(_ j: [String: Any]?, salen: [String]) -> Respuesta? {
        guard let j, (j["ok"] as? Bool) == true, let t = j["respuesta"] as? String, !t.isEmpty else { return nil }
        let n = (j["usadas"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }
        return Respuesta(texto: t, usadas: n.filter { $0 >= 1 && $0 <= salen.count }.map { salen[$0 - 1] })
    }

    // MARK: Archivos

    enum Lector { case pdf, imagen, texto, ninguno }
    static func lector(_ nombre: String) -> Lector {
        switch (nombre as NSString).pathExtension.lowercased() {
        case "pdf": return .pdf
        case "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp": return .imagen
        case "txt", "csv", "md", "tsv": return .texto
        default: return .ninguno
        }
    }
    /// El nombre de un archivo de iCloud sin bajar: «.recibo.pdf.icloud» → «recibo.pdf».
    static func nombreDeNube(_ n: String) -> String? {
        guard n.hasPrefix("."), n.hasSuffix(".icloud"), n.count > 8 else { return nil }
        return String(n.dropFirst().dropLast(7))
    }

    // MARK: Cuándo

    /// Solo empieza con Alma abierta y al frente, en el iPhone, sin otra búsqueda. Nunca de fondo.
    static func puedeEmpezar(alFrente: Bool, iPhone: Bool, buscando: Bool) -> Bool { alFrente && iPhone && !buscando }
    /// El latido trajo un pedido (vivoTelefono { busca }).
    static func hayPedido(_ j: [String: Any]?) -> Bool { (j?["busca"] as? String).map(idValido) ?? false }
}
