import Foundation

/// Reglas puras de la Macro del Navegador de Alma (glosario del Hub: «Macro»; Juan, 7-dic-2026: «una vez que se da la
/// instrucción, deberíamos de poder cortar la llamada y que Alma siga»).
/// Juan le enseña a Alma un recorrido en la llamada (la lista de pedidos abierta, qué enlaces abrir y qué tocar en cada
/// uno); la app lo repite sola, sin llamada, y guarda de cada página la fecha, el monto, la dirección y su enlace.
/// Sin iOS ni WebKit: se prueban solas (Pruebas/Macro). Las usa Macro.swift.
///  · Ritmo: una página a la vez, con una pausa al azar entre una y otra, y un tope de páginas por recorrido.
///  · Con una contraseña, un código, una tarjeta o un «soy humano» a la vista, se detiene y espera a Juan (te toca a ti).
///  · Solo lee: nunca toca lo que compra, paga, envía, borra o confirma (lo decide el JS de las manos).
enum MacroReglas {

    /// Lo que Alma pide al empezar (la herramienta macro).
    struct Plan: Codable, Equatable {
        var nombre = ""             // cómo se llama el recorrido («Pedidos de noviembre»)
        var filtro = ""             // lo que lleva la dirección de cada página a abrir («order-details»)
        var toques: [String] = []   // lo que se toca en cada página antes de leerla («Dirección de entrega»)
        var urls: [String] = []     // las páginas, en orden
    }

    /// Lo que se guardó de una página. `texto` es la lectura de la página (recortada), por si un dato no se pudo sacar.
    struct Hallazgo: Codable, Equatable {
        var url = ""
        var id = ""
        var fecha = ""       // 2026-11-03, o vacío
        var monto = ""       // 123.45, o vacío
        var direccion = ""
        var texto = ""
        var nota = ""        // por qué quedó incompleto, si quedó
    }

    enum Estado: String, Codable { case quieta, corriendo, pausada, teToca, terminada }

    /// Como mucho, páginas por recorrido: un recorrido más largo se parte en dos días (el sitio no ve una máquina).
    static let maximo = 150
    /// Lo que se guarda del texto de cada página.
    static let textoMaximo = 2500

    // MARK: - Qué páginas se abren

    /// De los enlaces de la página, los que llevan el filtro y son del mismo sitio, sin repetir y en su orden.
    static func elegir(_ enlaces: [String], filtro: String, sitio: String, tope: Int = maximo) -> [String] {
        let f = llano(filtro).trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return [] }
        let base = NavegadorReglasSitio.base(sitio)
        var vistos = Set<String>(), salida: [String] = []
        for e in enlaces {
            guard let u = URL(string: e), let esquema = u.scheme?.lowercased(), esquema == "https" || esquema == "http",
                  let h = u.host, NavegadorReglasSitio.base(h) == base, llano(e).contains(f) else { continue }
            let clave = idPagina(e).isEmpty ? e : idPagina(e)
            if vistos.insert(clave).inserted { salida.append(e) }
            if salida.count >= tope { break }
        }
        return salida
    }

    /// El número de la página (el pedido): el parámetro que termina en «id» o, si no hay, el último número largo de la ruta.
    static func idPagina(_ url: String) -> String {
        guard let c = URLComponents(string: url) else { return "" }
        for q in c.queryItems ?? [] where q.name.lowercased().hasSuffix("id") {
            if let v = q.value, !v.isEmpty { return v }
        }
        for p in c.path.split(separator: "/").reversed() where p.count >= 5 && p.allSatisfy({ $0.isNumber }) { return String(p) }
        return ""
    }

    /// «Dirección, Ver detalle» → [«Dirección», «Ver detalle»]; como mucho 3 toques por página.
    static func toques(_ t: String) -> [String] {
        Array(t.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(3))
    }

    // MARK: - Ritmo

    /// La pausa entre una página y la siguiente (azar entre 0 y 1): de 5 a 11 segundos, como alguien que lee y sigue.
    static func pausaEntre(azar: Double) -> TimeInterval { 5 + 6 * min(max(azar, 0), 1) }
    /// La pausa antes de cada toque dentro de la página: de 0,8 a 1,8 segundos.
    static func pausaToque(azar: Double) -> TimeInterval { 0.8 + min(max(azar, 0), 1) }

    /// Lo que falta, para la franja: «unos 12 min».
    static func falta(_ paginas: Int, toques: Int) -> String {
        let s = Double(paginas) * (8 + 4 + Double(toques) * 3)
        if s < 90 { return "menos de 2 min" }
        return "unos \(Int((s / 60).rounded())) min"
    }

    // MARK: - Lo que se saca de cada página

    static func hallazgo(url: String, texto: String, hoy: (anio: Int, mes: Int)) -> Hallazgo {
        var h = Hallazgo(url: url, id: idPagina(url))
        h.fecha = fecha(texto, hoy: hoy)
        h.monto = monto(texto)
        h.direccion = direccion(texto)
        h.texto = String(texto.prefix(textoMaximo))
        var falta: [String] = []
        if h.fecha.isEmpty { falta.append("la fecha") }
        if h.monto.isEmpty { falta.append("el monto") }
        if h.direccion.isEmpty { falta.append("la dirección") }
        if !falta.isEmpty { h.nota = "No encontré " + falta.joined(separator: ", ") + "; revisa el enlace." }
        return h
    }

    /// El total del pedido: el renglón de «Total» (no «Subtotal»); el número puede venir en ese renglón o en el siguiente.
    static func monto(_ texto: String) -> String {
        let ls = lineas(texto)
        var mejor = ""
        for (i, l) in ls.enumerated() {
            let ll = llano(l)
            guard ll.contains("total"), !ll.contains("subtotal"), !ll.contains("sub total") else { continue }
            if let n = numero(l) { mejor = n; continue }
            if ll.count <= 30, i + 1 < ls.count, let n = numero(ls[i + 1]), llano(ls[i + 1]).count <= 20 { mejor = n }
        }
        return mejor
    }

    /// Un monto en el renglón: «Q 1,234.50», «Q83.80», «GTQ 216,30» → «1234.50», «83.80», «216.30». Sin moneda no cuenta.
    static func numero(_ l: String) -> String? {
        guard let r = l.range(of: #"\b(?:GTQ|Q)\s?\.?\s?([0-9][0-9.,]*)"#, options: .regularExpression) else { return nil }
        var s = String(l[r]).filter { $0.isNumber || $0 == "." || $0 == "," }
        while let u = s.last, u == "." || u == "," { s.removeLast() }
        while let p = s.first, p == "." || p == "," { s.removeFirst() }
        guard !s.isEmpty else { return nil }
        if let c = s.lastIndex(of: ","), let p = s.lastIndex(of: ".") {
            if c > p { s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
            else { s = s.replacingOccurrences(of: ",", with: "") }
        } else if let c = s.lastIndex(of: ",") {
            let dec = s.distance(from: c, to: s.endIndex) - 1
            s = dec == 2 ? s.replacingOccurrences(of: ",", with: ".") : s.replacingOccurrences(of: ",", with: "")
        }
        guard let v = Double(s), v > 0 else { return nil }
        return String(format: "%.2f", v)
    }

    static let meses = ["ene": 1, "feb": 2, "mar": 3, "abr": 4, "may": 5, "jun": 6, "jul": 7, "ago": 8, "sep": 9, "set": 9, "oct": 10, "nov": 11, "dic": 12]

    /// La primera fecha de la página: «03/11/2026», «2026-11-03», «3 de noviembre de 2026», «3 nov» (sin año: el más
    /// reciente que no cae en el futuro). Devuelve «2026-11-03» o vacío.
    static func fecha(_ texto: String, hoy: (anio: Int, mes: Int)) -> String {
        let t = llano(texto)
        func grupos(_ patron: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: patron), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
        }
        func arma(_ a: Int, _ m: Int, _ d: Int) -> String {
            guard (2000...2100).contains(a), (1...12).contains(m), (1...31).contains(d) else { return "" }
            return String(format: "%04d-%02d-%02d", a, m, d)
        }
        if let g = grupos(#"\b(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)"#) { let f = arma(Int(g[0]) ?? 0, Int(g[1]) ?? 0, Int(g[2]) ?? 0); if !f.isEmpty { return f } }
        if let g = grupos(#"\b(\d{1,2})[/.](\d{1,2})[/.](\d{4})\b"#) { let f = arma(Int(g[2]) ?? 0, Int(g[1]) ?? 0, Int(g[0]) ?? 0); if !f.isEmpty { return f } }
        if let g = grupos(#"\b(\d{1,2})\s+(?:de\s+)?(ene(?:ro)?|feb(?:rero)?|mar(?:zo)?|abr(?:il)?|may(?:o)?|jun(?:io)?|jul(?:io)?|ago(?:sto)?|sep(?:tiembre)?|set(?:iembre)?|oct(?:ubre)?|nov(?:iembre)?|dic(?:iembre)?)\b\.?,?(?:\s+(?:de\s+|del\s+)?(\d{4}))?"#),
           let d = Int(g[0]), let m = meses[String(g[1].prefix(3))] {
            let a = Int(g[2]) ?? (m > hoy.mes ? hoy.anio - 1 : hoy.anio)
            return arma(a, m, d)
        }
        return ""
    }

    /// La dirección de entrega: lo que sigue a «Dirección…» en su renglón o, si el renglón es solo el título, los dos
    /// renglones que siguen.
    static func direccion(_ texto: String) -> String {
        let ls = lineas(texto)
        for (i, l) in ls.enumerated() {
            let ll = llano(l)
            guard ll.hasPrefix("direccion") || ll.hasPrefix("entregado en") || ll.hasPrefix("lugar de entrega") else { continue }
            if let p = l.firstIndex(of: ":") {
                let resto = l[l.index(after: p)...].trimmingCharacters(in: .whitespaces)
                if resto.count >= 4 { return String(resto.prefix(200)) }
            } else if ll.count > 40 { continue }   // un párrafo que empieza con «dirección», no el título
            let siguientes = ls[(i + 1)...].prefix(2).filter { numero($0) == nil && $0.count >= 3 }
            if !siguientes.isEmpty { return String(siguientes.joined(separator: ", ").prefix(200)) }
        }
        return ""
    }

    // MARK: - Lo que se entrega

    /// El archivo del recorrido (JSON) para la app Mi: un renglón por página, con su enlace.
    static func archivo(_ plan: Plan, _ hallazgos: [Hallazgo], cuando: String) -> String {
        let pedidos: [[String: String]] = hallazgos.map {
            ["orderId": $0.id, "orderUrl": $0.url, "fecha": $0.fecha, "monto": $0.monto, "direccion": $0.direccion, "nota": $0.nota, "texto": $0.texto]
        }
        let o: [String: Any] = ["macro": "recorrido", "nombre": plan.nombre, "cuando": cuando, "pedidos": pedidos]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    /// Lo que Alma recibe cuando pregunta cómo va (la herramienta macro con accion: estado).
    static func resumen(_ plan: Plan, hechas: Int, incompletas: Int, estado: Estado) -> String {
        let total = plan.urls.count
        switch estado {
        case .quieta: return "No hay ningún recorrido en marcha."
        case .corriendo: return "Voy en \(hechas) de \(total). Faltan \(falta(total - hechas, toques: plan.toques.count))."
        case .pausada: return "El recorrido está en pausa: \(hechas) de \(total)."
        case .teToca: return "El recorrido espera a Juan: la página pide algo que solo él puede hacer (te toca a ti). Va en \(hechas) de \(total)."
        case .terminada: return "Terminé el recorrido: \(hechas) de \(total) páginas" + (incompletas > 0 ? ", \(incompletas) con algún dato que no encontré (llevan su enlace para revisarlas)." : ", todas completas.")
        }
    }

    // MARK: - Ayudas

    static func lineas(_ t: String) -> [String] {
        t.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    /// Sin acentos y en minúsculas.
    static func llano(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
    }
}

/// «www.sitio.com» y «m.sitio.com» son el mismo sitio (igual que NavegadorReglas.Tope.base; aquí aparte para que las reglas
/// de la Macro se prueben solas).
enum NavegadorReglasSitio {
    static func base(_ host: String) -> String {
        var h = host.lowercased()
        for p in ["www.", "m.", "mobile."] where h.hasPrefix(p) { h.removeFirst(p.count) }
        return h
    }
}
