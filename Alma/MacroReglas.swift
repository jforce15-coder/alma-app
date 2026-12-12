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
        var datos: [Campo] = []     // lo que Juan enseñó que hay que sacar, y junto a qué texto de la página está
        var cuidados = ""           // lo que Juan dijo que hay que cuidar (va en el archivo, para quien revisa)
        // Lista sin enlaces (cada pedido es una tarjeta que se toca): el texto que deben traer («de nov»; vacío = todas),
        // cuántas son y dónde está la lista. Con `tarjeta` distinto de nil, el recorrido toca tarjetas en vez de abrir enlaces.
        var tarjeta: String?
        var cuantas: Int?
        /// Las tarjetas ya tocadas, por su texto: en listas que se repintan, la posición no sirve para saber cuál sigue.
        var claves: [String]?
        /// Hasta cuántas tarjetas seguir aunque al empezar se vieran menos (listas que cargan más al bajar).
        var topeTarjetas: Int?
        var lista: String?
    }

    /// Cuántas páginas tiene el recorrido: los enlaces, o las tarjetas contadas al empezar.
    static func total(_ plan: Plan) -> Int { plan.tarjeta != nil ? (plan.cuantas ?? 0) : plan.urls.count }

    /// ¿Sigue el recorrido? Con enlaces, hasta el último. Con tarjetas, lo contado al empezar NO es el final: la lista
    /// carga más al bajar, así que sigue hasta el tope y es la página la que dice cuándo ya no hay más.
    static func sigue(_ plan: Plan, hechas: Int) -> Bool {
        guard plan.tarjeta != nil else { return hechas < plan.urls.count }
        return hechas < max(plan.cuantas ?? 0, min(plan.topeTarjetas ?? 0, maximo))
    }
    /// Las tarjetas que se ven ahora (la lista creció al bajar): el total que se muestra nunca baja de lo ya hecho ni pasa del tope.
    static func cuantasVistas(hay: Int, hechas: Int, tope: Int?) -> Int { max(hechas, min(hay, min(tope ?? maximo, maximo))) }
    /// Qué hacer cuando en la página no queda ninguna tarjeta nueva (listas largas que cargan al bajar y quitan lo de arriba).
    /// Mientras la página se mueva, se sigue bajando. Si deja de moverse (el final, o algo que tarda), se espera unas vueltas;
    /// luego, UNA vez, se vuelve arriba y se repasa la lista entera (la página pudo saltarse tarjetas al cargar). Si ni así
    /// aparece una nueva, se acabó. Tocar una nueva reinicia todo (Juan, 7-dic-2026: «Solo hizo 16 y esos no son ni la mitad»).
    enum TrasFalta: Equatable { case bajar, desdeArriba, terminar }
    static let esperasQuieta = 4
    static let maxBajadas = 400
    /// `corte`: la lista ya pasó el bloque del filtro (debajo de la última tarjeta que calza vienen otras que no; las
    /// listas de pedidos van del más nuevo al más viejo). No se baja más: se repasa UNA vez desde arriba y, si de nuevo
    /// llega al corte, termina. Así «de nov» se queda en el noviembre más reciente y no sigue al del año anterior
    /// (Juan, 8-dic-2026: «terminó 2026 y empezó a buscar en 2025… tenemos que estar atados al año»).
    static func trasFalta(movio: Bool, quieta: Int, repasada: Bool, bajadas: Int, corte: Bool = false) -> (TrasFalta, quieta: Int, repasada: Bool) {
        if bajadas >= maxBajadas { return (.terminar, quieta, repasada) }
        if corte { return repasada ? (.terminar, quieta, true) : (.desdeArriba, 0, true) }
        if movio { return (.bajar, 0, repasada) }
        if quieta + 1 < esperasQuieta { return (.bajar, quieta + 1, repasada) }
        return repasada ? (.terminar, quieta + 1, true) : (.desdeArriba, 0, true)
    }

    /// El año escrito junto a una fecha («30 de nov de 2025», «nov. 2025», «30/11/2025»), o nil si la tarjeta no lo dice.
    /// Solo cuenta un año pegado a un mes o a una fecha: un monto o un número de pedido no es un año.
    static func anioExplicito(_ texto: String) -> Int? {
        let t = llano(texto)
        for patron in [#"\b(?:ene|feb|mar|abr|may|jun|jul|ago|sep|set|oct|nov|dic)[a-z]*\.?,?\s+(?:del?\s+)?((?:19|20)\d\d)\b"#,
                       #"\b\d{1,2}[/.-]\d{1,2}[/.-]((?:19|20)\d\d)\b"#, #"\b((?:19|20)\d\d)-\d{1,2}-\d{1,2}\b"#] {
            guard let re = try? NSRegularExpression(pattern: patron), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let r = Range(m.range(at: 1), in: t), let a = Int(t[r]) else { continue }
            return a
        }
        return nil
    }
    /// El año al que queda atado un recorrido de tarjetas: el que trae el filtro («de nov 2025»); si no, el de la primera
    /// tarjeta tocada; si esa no lo dice, el de hoy (las listas callan el año en curso). Sin tarjetas aún: nil (todavía
    /// no se sabe). Una tarjeta que dice otro año no calza con el filtro (ManosAlma, tocar_nueva).
    static func anioRecorrido(filtro: String, primera: String?, hoy: Int) -> Int? {
        if let a = anioExplicito(filtro) ?? anioSuelto(filtro) { return a }
        guard let p = primera, !p.isEmpty else { return nil }
        return anioExplicito(p) ?? hoy
    }
    private static func anioSuelto(_ t: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: #"\b((?:19|20)\d\d)\b"#), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let r = Range(m.range(at: 1), in: t) else { return nil }
        return Int(t[r])
    }

    /// ¿Es la misma página? (sin el «#…» ni la barra final: al volver de un pedido la lista puede traerlos distintos).
    static func mismaPagina(_ a: String, _ b: String) -> Bool {
        func n(_ s: String) -> String {
            var x = s.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? s
            while x.hasSuffix("/") { x.removeLast() }
            return x.lowercased()
        }
        return !a.isEmpty && n(a) == n(b)
    }

    /// El filtro de tarjetas que pidió Juan o Alma: «todas», «*» o vacío = todas.
    static func filtroTarjetas(_ t: String) -> String {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["todas", "todos", "*", "todo"].contains(llano(x)) ? "" : String(x.prefix(60))
    }

    /// Lo guardado de una tarjeta: lo que dice su página y, si ahí falta la fecha o el monto, lo que decía la tarjeta en
    /// la lista. Si al tocarla no abrió página (`abrio` falso), queda solo lo de la lista y se dice.
    static func hallazgoTarjeta(url: String, texto: String, tarjeta: String, numero n: Int, abrio: Bool, hoy: (anio: Int, mes: Int), datos: [Campo] = [], motivo: String = "") -> Hallazgo {
        var h = hallazgo(url: url, texto: abrio ? texto : "", hoy: hoy, datos: datos)
        if h.fecha.isEmpty { h.fecha = fecha(tarjeta, hoy: hoy) }
        if h.monto.isEmpty { h.monto = numero(tarjeta) ?? "" }
        if !abrio {
            h.id = "tarjeta \(n)"; h.texto = String(tarjeta.prefix(textoMaximo))
            h.nota = motivo.isEmpty ? "Al tocarla no abrió su página; solo tengo lo que dice la lista." : motivo
            return h
        }
        if h.datos["estado"] == "cancelado" { return h }   // pedido cancelado: queda marcado (hallazgo) y no va a la hoja
        var falta: [String] = []
        if h.fecha.isEmpty { falta.append("la fecha") }
        if h.monto.isEmpty { falta.append("el monto") }
        if h.direccion.isEmpty { falta.append("la dirección") }
        h.nota = falta.isEmpty ? "" : "No encontré " + falta.joined(separator: ", ") + "; revisa el enlace."
        return h
    }

    /// Un dato que Juan enseñó: su nombre («dirección») y el texto de la página que lo anuncia («Dirección de entrega»).
    struct Campo: Codable, Equatable {
        var nombre = ""
        var etiqueta = ""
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
        var datos: [String: String] = [:]   // los datos que Juan enseñó, por su nombre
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

    static func hallazgo(url: String, texto: String, hoy: (anio: Int, mes: Int), datos: [Campo] = []) -> Hallazgo {
        var h = Hallazgo(url: url, id: idPagina(url))
        // Primero lo que Juan enseñó (el dato está junto a su etiqueta); lo que no enseñó, por las reglas de siempre.
        for c in datos {
            let v = valor(texto, etiqueta: c.etiqueta)
            guard !v.isEmpty else { continue }
            h.datos[c.nombre] = v
            let n = llano(c.nombre)
            if n.hasPrefix("fecha"), h.fecha.isEmpty { h.fecha = fecha(v, hoy: hoy) }
            else if n.hasPrefix("monto") || n.hasPrefix("total") || n.hasPrefix("valor"), h.monto.isEmpty { h.monto = numero(v) ?? "" }
            else if n.hasPrefix("direc") || n.hasPrefix("apart"), h.direccion.isEmpty { h.direccion = v }
        }
        if h.fecha.isEmpty { h.fecha = fecha(texto, hoy: hoy) }
        if h.monto.isEmpty { h.monto = monto(texto) }
        if h.direccion.isEmpty { h.direccion = direccion(texto) }
        h.texto = String(texto.prefix(textoMaximo))
        // Juan, 7-dic-2026: «evita los pedidos que aparecen como cancelados». Se marca (sin cambiar Hallazgo: el macro.json viejo sigue abriendo).
        if cancelado(texto) { h.datos["estado"] = "cancelado"; h.nota = "Pedido cancelado: no se carga."; return h }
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

    // MARK: - Lo que Juan enseña

    /// «fecha: Entregado el; monto: Total; dirección: Dirección de entrega» → los datos a sacar (como mucho 8).
    static func campos(_ t: String) -> [Campo] {
        var salida: [Campo] = []
        for parte in t.split(whereSeparator: { $0 == ";" || $0 == "\n" }) {
            let p = parte.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count == 2, !p[0].isEmpty, p[1].count >= 2, salida.count < 8 else { continue }
            salida.append(Campo(nombre: String(p[0].prefix(30)), etiqueta: String(p[1].prefix(60))))
        }
        return salida
    }

    /// El dato que está junto a una etiqueta de la página: lo que sigue en su renglón o, si el renglón es solo la etiqueta,
    /// los dos renglones siguientes.
    static func valor(_ texto: String, etiqueta: String) -> String {
        let e = llano(etiqueta).trimmingCharacters(in: .whitespaces)
        guard e.count >= 2 else { return "" }
        let ls = lineas(texto)
        for (i, l) in ls.enumerated() {
            let ll = llano(l)
            guard let r = ll.range(of: e) else { continue }
            let despues = ll.distance(from: ll.startIndex, to: r.upperBound)
            let resto = String(l.dropFirst(min(despues, l.count))).trimmingCharacters(in: CharacterSet(charactersIn: " :·-–—\t"))
            if resto.count >= 2 { return String(resto.prefix(200)) }
            let siguientes = ls[(i + 1)...].prefix(2)
            if !siguientes.isEmpty { return String(siguientes.joined(separator: ", ").prefix(200)) }
        }
        return ""
    }

    /// Un paso de la lección, como lo ve Alma: «tocó «Pedido 12» (abre …/order-details?orderId=…)».
    static func paso(texto: String, enlace: String) -> String {
        let t = texto.trimmingCharacters(in: .whitespaces)
        let que = t.isEmpty ? "algo sin texto" : "«" + String(t.prefix(80)) + "»"
        return "tocó " + que + (enlace.isEmpty ? "" : " (abre " + String(enlace.prefix(160)) + ")")
    }

    /// El pedazo de dirección que comparten las páginas que Juan abrió al enseñar (sin el número del pedido): «/order-details?orderId=».
    static func filtroDe(_ abiertas: [String], lista: String) -> String {
        func limpia(_ u: String) -> String { var t = llano(u).trimmingCharacters(in: .whitespaces); while t.hasSuffix("/") { t.removeLast() }; return t }
        let l = limpia(lista)
        var pedazos: [String] = []
        for a in abiertas {
            let id = idPagina(a)
            guard !id.isEmpty, limpia(a) != l, let c = URLComponents(string: a), let esquema = c.scheme?.lowercased(),
                  esquema == "https" || esquema == "http" else { continue }
            let resto = c.percentEncodedPath + (c.percentEncodedQuery.map { "?" + $0 } ?? "")
            guard let r = resto.range(of: id) else { continue }
            pedazos.append(String(resto[..<r.lowerBound]))
        }
        guard var comun = pedazos.first else { return "" }
        for p in pedazos.dropFirst() {
            comun = String(zip(comun, p).prefix(while: { $0 == $1 }).map { $0.0 })
        }
        comun = comun.replacingOccurrences(of: " ", with: "")
        return comun.count < 3 || comun == "/" ? "" : comun
    }

    /// Lo que Juan tocó DENTRO de un pedido (no en la lista) y sirve para repetirlo: sin repetir, sin vacíos ni «volver». Como mucho 3.
    static func toquesDe(_ textos: [String]) -> [String] {
        let fuera = ["volver", "atras", "regresar", "back", "cerrar", "mis pedidos", "inicio"]
        var vistos = Set<String>(), salida: [String] = []
        for t in textos {
            let x = t.trimmingCharacters(in: .whitespacesAndNewlines), n = llano(x)
            guard !x.isEmpty, n != "algo sin texto", x.count <= 60, !fuera.contains(where: { n == $0 || n.hasPrefix($0) }) else { continue }
            if vistos.insert(n).inserted { salida.append(x) }
        }
        return Array(salida.prefix(3))
    }

    /// ¿La página dice que el pedido se canceló? («Pedido cancelado», «Cancelado», «fue cancelado»). «Cancelar pedido» (el botón) no cuenta.
    static func cancelado(_ texto: String) -> Bool {
        lineas(texto).contains { l in
            let n = llano(l)
            return n.hasPrefix("cancelado") || n.hasPrefix("cancelada") || n.contains("pedido cancelado") || n.contains("orden cancelada") || n.contains("fue cancelado")
        }
    }

    /// El nombre de un recorrido sin nombre: en PedidosYa, «Pedidos de <mes anterior>»; en otro sitio, vacío (la receta pone «Recorrido de <sitio>»).
    static func nombrePorDefecto(sitio: String, hoy: (anio: Int, mes: Int)) -> String {
        guard llano(sitio).contains("pedidosya") else { return "" }
        let nombres = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        let m = hoy.mes <= 1 ? 12 : hoy.mes - 1
        return "Pedidos de " + nombres[m - 1]
    }

    /// La ficha de la llamada mientras Juan enseña (botón Macro del navegador).
    static let fichaEnsenar = "JUAN TE ESTÁ ENSEÑANDO UNA MACRO (tocó el botón Macro): va a hacer el recorrido UNA vez él mismo mientras te explica "
        + "dónde está cada dato y qué cuidar. Tú NO toques la página: mira y escucha. Con cada cosa que toque te llega «JUAN TOCÓ…» y lo que quedó a la vista. "
        + "Pregunta solo lo que no quede claro. Cuando diga que terminó de enseñar, dile en una o dos frases lo que entendiste (qué páginas, qué tocar, qué datos, "
        + "qué cuidar) y, con su sí, llama macro con accion: empezar EN ESE MISMO TURNO (enlaces y tocar son opcionales: la app los saca de lo que Juan "
        + "abrió y tocó), datos («nombre: texto que lo anuncia en la página», separados por punto y coma) y cuidados (lo que te pidió cuidar). "
        + "La app vuelve sola a la lista. Dile cuántas páginas son y que ya puede colgar. Si Juan toca y la página no abre nada, díselo: sin "
        + "una página abierta por él no hay recorrido que repetir. "
        + "Si Juan dice «empieza», «ya», «listo» o «sí», no preguntes más: llama macro accion empezar. Si la herramienta da error, dile en una frase "
        + "qué falta (por ejemplo, que abra un pedido de la lista tocándolo) y que puede tocar el botón Listo de la franja. Si empezar falla, no insistas: dile qué pasó y espera. "
        // Hub #1444 (7-dic-2026): Juan enseñó un formulario del banco, empezar falló y Alma dijo «quedó anotado».
        + "Si lo que enseñó es un formulario de varios pasos (una transferencia, un trámite) y no una lista de páginas, con su sí llama macro con "
        + "accion: guardar y nombre: queda como guía de pasos. Solo di que quedó guardada si la respuesta trae «guardada»; con un error NO quedó "
        + "nada: dile que no pudiste y por qué. Si Juan ya dijo que sí, no vuelvas a preguntarle si la guardas."

    /// Lo que Alma oye cuando el recorrido no pudo empezar. A la segunda vez seguida se le pide parar y decírselo a Juan
    /// (Juan, 7-dic-2026: «me dijo que sí, pero después se quedó atorada en un loop y jamás ejecutaba»).
    static func noPude(_ motivo: String, intentos: Int) -> String {
        guard intentos >= 2 else { return motivo }
        return "NO LO INTENTES OTRA VEZ. Ya van \(intentos) intentos y el recorrido no empieza. Dile a Juan en una frase que no pudiste empezar y por qué, "
            + "y espera a que él te diga qué hacer. El motivo: " + motivo
    }

    // MARK: - Lo que se entrega

    /// El archivo del recorrido (JSON) para la app Mi: un renglón por página, con su enlace.
    static func archivo(_ plan: Plan, _ hallazgos: [Hallazgo], cuando: String) -> String {
        let pedidos: [[String: String]] = hallazgos.map {
            var p = ["orderId": $0.id, "orderUrl": $0.url, "fecha": $0.fecha, "monto": $0.monto, "direccion": $0.direccion, "nota": $0.nota, "texto": $0.texto]
            for (k, v) in $0.datos where p["dato " + k] == nil { p["dato " + k] = v }
            p["cancelado"] = $0.datos["estado"] == "cancelado" ? "sí" : ""
            return p
        }
        let o: [String: Any] = ["macro": "recorrido", "nombre": plan.nombre, "cuando": cuando, "cuidados": plan.cuidados, "pedidos": pedidos]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    // MARK: - A la hoja (Juan, 7-dic-2026: «No quiero que me dé texto, quiero que las escriba en la hoja»)

    /// ¿Esta página es un pedido de PedidosYa? Solo esos van a la hoja de gastos.
    static func esPedido(_ url: String) -> Bool {
        guard let c = URLComponents(string: url), c.scheme == "https", let h = c.host?.lowercased() else { return false }
        let sitio = h == "pedidosya.com.gt" || h.hasSuffix(".pedidosya.com.gt") || h == "pedidosya.com" || h.hasSuffix(".pedidosya.com")
        return sitio && (c.queryItems ?? []).contains { $0.name == "orderId" && !($0.value ?? "").isEmpty }
    }
    /// Lo que se entrega al Hub para la hoja «insumos & gastos»: un pedido por página, solo lo que la hoja necesita
    /// (nunca el texto de la página). Sin pedidos de PedidosYa, nada.
    static func paraHoja(_ hallazgos: [Hallazgo]) -> [[String: String]] {
        hallazgos.filter { esPedido($0.url) && $0.datos["estado"] != "cancelado" }.map { ["orderId": $0.id, "orderUrl": $0.url, "fecha": $0.fecha, "monto": $0.monto, "direccion": $0.direccion] }
    }
    /// Lo que la franja dice de la entrega a la hoja.
    static func fraseHoja(ok: Bool, frase: String?, error: String?, sinRed: Bool) -> String {
        if ok, let f = frase, !f.isEmpty { return f }
        if sinRed { return "No pude escribir en la hoja: sin red. Toca la tabla para intentarlo otra vez." }
        if error == "session" { return "No pude escribir en la hoja: abre Alma con tu sesión y toca la tabla." }
        return "No pude escribir en la hoja: " + (error.flatMap { $0.isEmpty ? nil : $0 } ?? "el Hub no contestó.") + " Toca la tabla para intentarlo otra vez."
    }

    /// Lo que Alma recibe cuando pregunta cómo va (la herramienta macro con accion: estado).
    static func resumen(_ plan: Plan, hechas: Int, incompletas: Int, estado: Estado) -> String {
        let total = MacroReglas.total(plan)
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
    // MARK: - Las macros guardadas

    /// Una macro que Juan ya enseñó, guardada para repetirla sin volver a explicarla: dónde está la lista, qué páginas
    /// se abren, qué se toca en cada una y qué datos se sacan. No guarda páginas ni resultados: cada vez recorre lo que
    /// la lista muestre en ese momento.
    struct Receta: Codable, Equatable, Identifiable {
        var nombre = ""
        var sitio = ""              // «pedidosya.com.gt»
        var lista = ""              // la página donde está la lista
        var filtro = ""
        var toques: [String] = []
        var datos: [Campo] = []
        var cuidados = ""
        var tarjeta: String? = nil   // lista sin enlaces: el texto que deben traer las tarjetas (vacío = todas)
        /// Guía de pasos (Hub #1444, 7-dic-2026): lo que Juan enseñó en un formulario de varios pasos (una transferencia del
        /// banco), no en una lista. No corre sola: al repetirla, Alma lo guía paso a paso (senalar) y Juan escribe lo privado.
        var pasos: [String]? = nil
        /// Su versión directa a prueba (Hub macroMejoras, mejora continua T5): la forma que dejó el Equipo de ahorro y mejora
        /// continua. Se ve al lado como «<nombre> · directa (a prueba)»; no reemplaza a esta receta sin `reemplaza`.
        var candidata: FormaHub? = nil
        var id: String { MacroReglas.llano(nombre) }
        var esGuia: Bool { !(pasos ?? []).isEmpty }
    }
    static let recetasMaximo = 30

    /// La receta de un recorrido que acaba de empezar. Sin nombre, lleva el del sitio.
    static func receta(_ plan: Plan, lista: String, sitio: String) -> Receta {
        let base = NavegadorReglasSitio.base(sitio)
        let n = plan.nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        return Receta(nombre: n.isEmpty ? "Recorrido de " + base : n, sitio: base, lista: lista, filtro: plan.filtro,
                      toques: plan.toques, datos: plan.datos, cuidados: plan.cuidados, tarjeta: plan.tarjeta)
    }

    /// La guía de pasos de un formulario que Juan enseñó (accion guardar). Sin pasos o sin nombre no hay guía.
    static func guia(nombre: String, pasos: [String], lista: String, sitio: String) -> Receta? {
        let n = String(nombre.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let p = pasos.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !n.isEmpty, !p.isEmpty else { return nil }
        return Receta(nombre: n, sitio: NavegadorReglasSitio.base(sitio), lista: lista, pasos: Array(p.prefix(40)))
    }

    /// Se guarda la más nueva primero; una con el mismo nombre reemplaza a la anterior. Si es la misma receta, conserva su
    /// versión directa a prueba (repetirla no la borra).
    static func guardar(_ r: Receta, en todas: [Receta]) -> [Receta] {
        guard !r.filtro.isEmpty || r.tarjeta != nil || r.esGuia, !r.id.isEmpty else { return todas }
        var nueva = r
        if nueva.candidata == nil, let vieja = todas.first(where: { $0.id == r.id }), sinCandidata(vieja) == r { nueva = vieja }
        return Array(([nueva] + todas.filter { $0.id != r.id }).prefix(recetasMaximo))
    }
    static func sinCandidata(_ r: Receta) -> Receta { var x = r; x.candidata = nil; return x }

    /// La guardada que Juan nombró: el nombre exacto o, si solo una calza, un pedazo («pedidos» → «Pedidos de noviembre»).
    static func buscar(_ nombre: String, en todas: [Receta]) -> Receta? {
        let n = llano(nombre).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return nil }
        if let r = todas.first(where: { $0.id == n }) { return r }
        guard n.count >= 3 else { return nil }
        let c = todas.filter { $0.id.contains(n) || n.contains($0.id) }
        return c.count == 1 ? c[0] : nil
    }

    // MARK: - Mejora continua (Hub: specs/2026-12-08-mejora-continua, T2 y T3)
    // Juan, 8-dic-2026: «optimizar continuamente todos los skills y todos los macros: menos pasos, más directo». El Equipo
    // de ahorro y mejora continua del Hub recibe la forma de cada Macro guardada y el recibo de cada corrida. Nunca lo
    // leído de las páginas, montos, números largos, correos, nombres de personas ni lo escrito (repo y Hub sin datos).

    /// La forma de una Macro guardada (acción macroGuardada del Hub): sitio, la ruta de la lista, filtro, toques, datos,
    /// cuidados y la lección en toques. Nada más.
    struct FormaHub: Codable, Equatable {
        var nombre = ""
        var sitio = ""
        var tipo = "recorrido"      // recorrido · guia
        var lista = ""              // solo la ruta: sin el sitio, la consulta ni el fragmento
        var filtro = ""
        var tarjeta: String? = nil
        var toques: [String] = []
        var datos: [Campo] = []
        var cuidados = ""
        var pasos: [String] = []    // lo que Juan tocó al enseñar (o los pasos de la guía), con los enlaces como su ruta
    }
    static func paraHub(_ r: Receta, leccion: [String]) -> FormaHub {
        let pasos = r.esGuia ? (r.pasos ?? []) : leccion
        return FormaHub(nombre: String(r.nombre.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)), sitio: NavegadorReglasSitio.base(r.sitio),
                        tipo: r.esGuia ? "guia" : "recorrido", lista: r.lista.isEmpty ? "" : ruta(r.lista), filtro: limpio(r.filtro, 60),
                        tarjeta: r.tarjeta.map { limpio($0, 60) },
                        toques: r.toques.prefix(3).map { limpio($0, 60, nombres: true) }.filter { !$0.isEmpty },
                        datos: r.datos.prefix(8).map { Campo(nombre: limpio($0.nombre, 30), etiqueta: limpio($0.etiqueta, 60)) },
                        cuidados: limpio(r.cuidados, 200, nombres: true),
                        pasos: pasos.prefix(40).map { limpio(sinEnlaces($0), 140, nombres: true) }.filter { !$0.isEmpty })
    }

    /// Quita lo que nunca sale del teléfono: correos, montos y números de 5 cifras o más (pedidos, teléfonos, tarjetas,
    /// fechas). Con `nombres`, también dos o más palabras seguidas con mayúscula («Ana Prueba»): en lo que Juan tocó puede
    /// ir una persona. La misma regla que mcLimpio_ del Hub.
    static func limpio(_ t: String, _ maximo: Int, nombres: Bool = false) -> String {
        var s = t
        func cambia(_ patron: String, _ por: String, mayusculas: Bool = false) {
            guard let re = try? NSRegularExpression(pattern: patron, options: mayusculas ? [] : [.caseInsensitive]) else { return }
            s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: por)
        }
        cambia(#"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#, "(correo)")
        cambia(#"(?:\bGTQ|\bUSD|\bQ|US\$|\$|€)\s?\.?\s?\d[\d.,]*"#, "(monto)")
        cambia(#"(?:\d[ ./-]?){4,}\d"#, "#")
        if nombres { cambia(#"(?<!\p{L})\p{Lu}\p{Ll}+(?:\s+\p{Lu}\p{Ll}+)+(?!\p{L})"#, "(nombre)", mayusculas: true) }
        return String(s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(maximo))
    }
    /// Un enlace → solo su ruta («/order-details»), sin el sitio, la consulta, el fragmento ni números largos.
    static func ruta(_ u: String) -> String {
        let t = u.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = URLComponents(string: t).flatMap { $0.host == nil ? nil : $0.path } ?? String(t.split(whereSeparator: { $0 == "?" || $0 == "#" }).first ?? "")
        return limpio(p.isEmpty ? "/" : p, 120)
    }
    /// Los enlaces dentro de un paso de la lección («(abre https://…?orderId=…)») quedan como su ruta.
    static func sinEnlaces(_ t: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"https?://[^\s)»]+"#, options: [.caseInsensitive]) else { return t }
        var s = t
        for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range, in: s) else { continue }
            s.replaceSubrange(r, with: ruta(String(s[r])))
        }
        return s
    }

    /// El recibo de corrida (acción macroCorrida del Hub): solo conteos, cuánto tardó y cómo terminó. Nunca enlaces,
    /// montos ni textos de las páginas.
    struct Recibo: Codable, Equatable {
        var nombre = ""
        var sitio = ""
        var version = "original"    // original · directa
        var modo = "enlaces"        // enlaces · tarjetas
        var pasos = 0               // por página: abrirla y sus toques
        var paginas = 0             // las leídas
        var total = 0
        var completas = 0
        var incompletas = 0
        var noAbrio = 0
        var esperoJuan = 0          // cuántas veces se detuvo con «te toca a ti»
        var ms = 0
        var fin = "terminó"         // terminó · paró · falló
    }
    enum FinCorrida: String { case termino = "terminó", paro = "paró", fallo = "falló" }

    /// El sitio de un recorrido: el de su lista o el de su primera página.
    static func sitioDe(_ plan: Plan) -> String {
        let u = (plan.lista ?? "").isEmpty ? (plan.urls.first ?? "") : (plan.lista ?? "")
        return NavegadorReglasSitio.base(URL(string: u)?.host ?? "")
    }

    /// Un recorrido que no leyó ninguna página no terminó: falló.
    static func reciboCorrida(_ plan: Plan, _ hallazgos: [Hallazgo], sitio: String, inicio: Date, fin: Date, esperoJuan: Int, como: FinCorrida,
                              version: String = "original") -> Recibo {
        let noAbrio = hallazgos.filter { $0.id.hasPrefix("tarjeta ") }.count
        let completas = hallazgos.filter { $0.nota.isEmpty }.count
        let cierre: FinCorrida = hallazgos.isEmpty && como == .termino ? .fallo : como
        return Recibo(nombre: String(plan.nombre.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)), sitio: NavegadorReglasSitio.base(sitio),
                      version: version == "directa" ? "directa" : "original", modo: plan.tarjeta != nil ? "tarjetas" : "enlaces",
                      pasos: 1 + plan.toques.count, paginas: hallazgos.count, total: max(total(plan), hallazgos.count), completas: completas,
                      incompletas: max(0, hallazgos.count - completas - noAbrio), noAbrio: noAbrio, esperoJuan: max(0, esperoJuan),
                      ms: max(0, Int(fin.timeIntervalSince(inicio) * 1000)), fin: cierre.rawValue)
    }

    // MARK: - La directa reemplaza a la original (Hub: specs/2026-12-08-mejora-continua, T5; R-04)
    // Al abrir el navegador, la app pide macroMejoras: las directas a prueba (candidatas) y las decisiones de los últimos 30
    // días. Una directa solo reemplaza a su original con la prueba en «Funcionó» Y una corrida igual o mejor (completas ≥ y
    // pasos ≤): lo decide el Hub (mcReemplazo_) y aquí se vuelve a comprobar (reemplaza). La original queda 30 días aparte
    // para Deshacer. Una guía de pasos sigue sin correr sola: como no deja corrida, a su directa le basta el «Funcionó».

    /// Una directa a prueba, como la manda el Hub.
    struct Candidata: Codable, Equatable {
        var nombre = ""
        var sitio = ""
        var forma: FormaHub? = nil
    }
    /// Lo justo de una corrida para volver a comprobar la decisión aquí.
    struct CorridaCorta: Codable, Equatable {
        var completas = 0
        var total = 0
        var pasos = 0
        var fin = ""
    }
    /// Una decisión del Hub: aplicar (con la forma directa), descartar o deshacer.
    struct Decision: Codable, Equatable {
        var id = ""                 // el de la hoja del Hub (nombre·sitio)
        var nombre = ""
        var sitio = ""
        var decision = ""           // aplicar · descartar · deshacer
        var motivo = ""
        var ts: Double = 0
        var forma: FormaHub? = nil
        var prueba = ""             // funciono · fallo
        var original: CorridaCorta? = nil
        var directa: CorridaCorta? = nil
    }
    struct Mejoras: Codable, Equatable {
        var ok: Bool? = nil
        var candidatas: [Candidata]? = nil
        var decisiones: [Decision]? = nil
    }
    /// La original de una Macro que su directa reemplazó: queda aquí 30 días para Deshacer.
    struct Respaldo: Codable, Equatable {
        var original: Receta
        var hasta: Date
        var hubId = ""
    }
    static let diasDeshacer = 30

    /// ¿Esta forma del Hub (nombre y sitio) es de esta receta?
    static func esDe(_ nombre: String, _ sitio: String, _ r: Receta) -> Bool {
        llano(limpio(r.nombre, 60)) == llano(limpio(nombre, 60)) && NavegadorReglasSitio.base(r.sitio) == NavegadorReglasSitio.base(sitio)
    }

    /// La receta directa: la original con lo que la forma directa quita, junta o reordena. Nunca agrega un toque, nunca
    /// cambia de sitio ni deja de leer un dato; si la forma pide algo de eso, no hay directa (nil). El ritmo, el tope y la
    /// pausa de privacidad no viven en la receta: no cambian.
    static func directa(_ r: Receta, _ f: FormaHub) -> Receta? {
        guard esDe(f.nombre, f.sitio, r), (f.tipo == "guia") == r.esGuia else { return nil }
        func igual(_ a: String, _ b: String) -> Bool { llano(a).trimmingCharacters(in: .whitespaces) == llano(b).trimmingCharacters(in: .whitespaces) }
        var d = sinCandidata(r)
        // Toques: solo los que la original ya tenía, en el orden de la directa.
        var toques: [String] = []
        for t in f.toques {
            guard let o = r.toques.first(where: { igual(limpio($0, 60, nombres: true), t) || igual($0, t) }) else { return nil }
            if !toques.contains(o) { toques.append(o) }
        }
        d.toques = toques
        // Tarjetas: solo pueden pasar a enlaces (con su filtro); nunca a otra tarjeta.
        if let t = f.tarjeta {
            guard let o = r.tarjeta, igual(limpio(o, 60), t) else { return nil }
        } else { d.tarjeta = nil }
        if !igual(limpio(r.filtro, 60), f.filtro) { d.filtro = f.filtro }
        if d.tarjeta == nil && d.filtro.isEmpty && !r.esGuia { return nil }
        // Otra lista: solo una ruta limpia (sin «#» ni «(…)», lo que se quitó al mandarla), en el mismo sitio.
        if !f.lista.isEmpty, f.lista != ruta(r.lista), !f.lista.contains("#"), !f.lista.contains("(") { d.lista = conRuta(r.lista, f.lista, sitio: r.sitio) }
        // Datos: todos los de la original (y los que la directa sume).
        for c in r.datos where !f.datos.contains(where: { igual($0.nombre, limpio(c.nombre, 30)) || igual($0.nombre, c.nombre) }) { return nil }
        d.datos = r.datos + f.datos.filter { n in !r.datos.contains { igual(limpio($0.nombre, 30), n.nombre) || igual($0.nombre, n.nombre) } }
        // Guía: sus pasos de ahora (los de la original, o el texto del paso que junta dos).
        if r.esGuia {
            let orig = r.pasos ?? []
            let p = f.pasos.map { x in orig.first { igual(limpio(sinEnlaces($0), 140, nombres: true), x) } ?? x }.filter { !$0.isEmpty }
            guard !p.isEmpty else { return nil }
            d.pasos = Array(p.prefix(40))
        }
        return d
    }
    /// La lista con otra ruta: el mismo sitio de la original, sin su consulta.
    static func conRuta(_ lista: String, _ ruta: String, sitio: String) -> String {
        guard var c = URLComponents(string: lista), c.host != nil else { return "https://" + sitio + ruta }
        c.path = ruta; c.query = nil; c.fragment = nil
        return c.string ?? lista
    }

    /// ¿Reemplaza? Solo con la decisión «aplicar», la prueba en «Funcionó» y si la receta tiene su directa a prueba. Una
    /// Macro que corre sola pide además una corrida de la directa igual o mejor que la de la original (completas ≥, pasos ≤,
    /// sin fallar). Una guía de pasos no corre sola ni deja corrida: le basta el «Funcionó» (Juan, 8-dic-2026; igual que
    /// mcReemplazo_ del Hub). → la receta directa o nil.
    static func reemplaza(_ r: Receta, _ d: Decision) -> Receta? {
        guard d.decision == "aplicar", d.prueba == "funciono", r.candidata != nil, let f = d.forma else { return nil }
        if r.esGuia { return directa(r, f) }
        guard let o = d.original, let x = d.directa, x.fin != FinCorrida.fallo.rawValue,
              x.completas >= o.completas, x.pasos <= o.pasos else { return nil }
        return directa(r, f)
    }

    /// Lo que llegó del Hub, aplicado a las recetas: las decisiones (en orden) y las directas a prueba. Lo aplicado deja su
    /// respaldo 30 días; lo vencido se va.
    static func mejoras(_ recetas: [Receta], respaldos: [Respaldo], _ m: Mejoras, ahora: Date) -> (recetas: [Receta], respaldos: [Respaldo]) {
        var rs = recetas, resp = vigentes(respaldos, ahora: ahora)
        for d in (m.decisiones ?? []).sorted(by: { $0.ts < $1.ts }) {
            guard let i = rs.firstIndex(where: { esDe(d.nombre, d.sitio, $0) }) else { continue }
            switch d.decision {
            case "aplicar":
                guard let nueva = reemplaza(rs[i], d) else { continue }
                let rid = rs[i].id
                resp.removeAll { $0.original.id == rid }
                resp.append(Respaldo(original: sinCandidata(rs[i]), hasta: ahora.addingTimeInterval(Double(diasDeshacer) * 86400), hubId: d.id))
                rs[i] = nueva
            case "descartar": rs[i].candidata = nil
            case "deshacer":
                let rid = rs[i].id
                if let j = resp.firstIndex(where: { $0.original.id == rid }) { rs[i] = resp[j].original; resp.remove(at: j) }
            default: continue
            }
        }
        let cs = m.candidatas ?? []
        for i in rs.indices {
            var forma: FormaHub? = nil
            if let c = cs.first(where: { esDe($0.nombre, $0.sitio, rs[i]) }), let f = c.forma, directa(rs[i], f) != nil { forma = f }
            rs[i].candidata = forma
        }
        return (rs, resp)
    }
    static func vigentes(_ l: [Respaldo], ahora: Date) -> [Respaldo] { l.filter { $0.hasta > ahora } }

    /// Deshacer (en 30 días): vuelve la original y su respaldo se va. Sin respaldo vigente, nil.
    static func deshacer(_ id: String, recetas: [Receta], respaldos: [Respaldo], ahora: Date) -> (recetas: [Receta], respaldos: [Respaldo], hubId: String)? {
        guard let o = vigentes(respaldos, ahora: ahora).first(where: { $0.original.id == id }) else { return nil }
        var rs = recetas
        if let i = rs.firstIndex(where: { $0.id == id }) { rs[i] = o.original } else { rs.insert(o.original, at: 0) }
        return (rs, respaldos.filter { $0.original.id != id }, o.hubId)
    }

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
