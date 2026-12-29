import Foundation

/// Direcciones más limpias para los agentes (specs/2026-12-23-navegador-search): lo que un agente recibe de una dirección es el
/// sitio, la ruta y los parámetros que dicen algo (una búsqueda, unas fechas, un número corto). El usuario y la clave, los
/// parámetros de sesión y los valores largos al azar se quedan en el aparato y en su lugar va una marca con un número
/// («alma-oculto-7»). Si el agente pide abrir esa dirección, el aparato sabe cuál es (Direcciones.real).
/// Una sola función para todo lo que sale; la navegación del aparato sigue con la dirección completa. Sin iOS: se prueba sola
/// (Pruebas/Direcciones). Que nada salga sin pasar por aquí lo cuida .github/direcciones-limpias.py.
enum DireccionReglas {
    static let prefijo = "alma-oculto-"

    /// La dirección limpia, entera o relativa. `marca` va en el lugar de cada valor que se queda.
    static func limpia(_ url: String, marca: String) -> String {
        guard url.contains("://") else {
            // «data:» y parecidas son contenido, no una dirección; «mailto:» y «tel:» son un dato de alguien.
            if let dos = url.firstIndex(of: ":") {
                let e = url[..<dos].lowercased()
                if ["data", "blob", "javascript"].contains(e) { return url[...dos] + "…" }
                if ["mailto", "tel", "sms", "whatsapp", "facetime"].contains(e) { return url[...dos] + marca }
            }
            return rara(url) ? marca : resto(url, marca)
        }
        return conSitio(url, marca, 0)
    }
    /// Con «\\» antes de los parámetros no se sabe a qué sitio va (cada quien lo lee distinto): no se muestra ni se abre.
    static func rara(_ url: String) -> Bool { url.prefix { $0 != "?" && $0 != "#" }.contains("\\") }

    private static func conSitio(_ u: String, _ marca: String, _ nivel: Int) -> String {
        guard let p = u.range(of: "://") else { return resto(u, marca, nivel: nivel + 1) }
        let c = u[p.upperBound...], fin = c.firstIndex { "/?#".contains($0) } ?? c.endIndex
        var sitio = c[..<fin]
        if rara(String(c)) { return String(u[..<p.upperBound]) + marca }
        if let arroba = sitio.lastIndex(of: "@") { sitio = sitio[sitio.index(after: arroba)...] }
        return String(u[..<p.upperBound]) + String(sitio) + resto(String(c[fin...]), marca, nivel: nivel + 1)
    }

    private static let topeNivel = 5
    /// Ruta, parámetros y fragmento.
    private static func resto(_ t: String, _ marca: String, nivel: Int = 0) -> String {
        guard nivel <= topeNivel else { return marca }
        var r = t[...], fragmento = ""
        if let g = r.firstIndex(of: "#") {
            let f = String(r[r.index(after: g)...]); r = r[..<g]
            // «#token=…» son parámetros; «#/pagina?x=…», una ruta.
            fragmento = "#" + (f.contains("=") && !f.contains("?") && !f.hasPrefix("/") && !f.hasPrefix("!/") ? parametros(f, marca, nivel) : resto(f, marca, nivel: nivel + 1))
        }
        var consulta = ""
        if let q = r.firstIndex(of: "?") { consulta = "?" + parametros(String(r[r.index(after: q)...]), marca, nivel); r = r[..<q] }
        return ruta(String(r), marca, nivel) + consulta + fragmento
    }

    private static func parametros(_ q: String, _ marca: String, _ nivel: Int) -> String {
        guard nivel <= topeNivel else { return marca }
        var o = "", par = ""
        for c in q { if c == "&" || c == ";" { o += parametro(par, marca, nivel) + String(c); par = "" } else { par.append(c) } }
        return o + parametro(par, marca, nivel)
    }
    private static func parametro(_ par: String, _ marca: String, _ nivel: Int) -> String {
        guard let i = par.firstIndex(of: "=") else { return valor(par, marca, nivel) }
        let nombre = String(par[..<i]), v = String(par[par.index(after: i)...])
        if v.isEmpty || esMarca(v) { return par }
        guard let n = abierta(nombre) else { return marca }
        if secreto(nombre: n) || personal(nombre: n, valor: v) { return nombre + "=" + marca }
        return nombre + "=" + valor(v, marca, nivel)
    }
    /// Un valor suelto: se abre del todo y se vuelve a mirar, porque adentro puede venir otra dirección u otros parámetros.
    private static func valor(_ v: String, _ marca: String, _ nivel: Int) -> String {
        guard let claro = abierta(v) else { return marca }
        let otra = claro.contains("://")   // «ana:abc@sitio» de una dirección se quita, no es un correo
        if secreto(valor: claro) || (!otra && tieneCorreo(claro)) || claveAdentro(claro) { return marca }
        guard claro.contains(where: { "?#/&=;".contains($0) }) else { return v }
        let l = otra ? conSitio(claro, marca, nivel)
            : claro.contains("?") || claro.contains("#") || claro.contains("/") ? resto(claro, marca, nivel: nivel + 1) : parametros(claro, marca, nivel + 1)
        if otra, tieneCorreo(l) { return marca }
        return l == claro ? v : cerrada(l) ?? marca
    }
    private static func cerrada(_ t: String) -> String? { t.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) }
    private static let campos = try! NSRegularExpression(pattern: #"["']([\w-]{2,40})["']\s*:"#)
    /// Un objeto escrito en un valor («{"token":"…"}»).
    private static func claveAdentro(_ t: String) -> Bool {
        guard t.contains(":") else { return false }
        return campos.matches(in: t, range: NSRange(t.startIndex..., in: t)).contains { m in Range(m.range(at: 1), in: t).map { secreto(nombre: String(t[$0])) } == true }
    }

    private static func ruta(_ r: String, _ marca: String, _ nivel: Int) -> String {
        // Otra dirección adentro de la ruta («/ir/https://…»).
        if let p = r.range(of: "[a-z][a-z0-9+.-]*:/+", options: [.regularExpression, .caseInsensitive]), nivel <= topeNivel {
            let esquema = r[p].prefix { $0 != "/" }
            return ruta(String(r[..<p.lowerBound]), marca, nivel + 1) + conSitio(esquema + "://" + r[p.upperBound...], marca, nivel + 1)
        }
        var fuerte = false, debil = false
        return r.split(separator: "/", omittingEmptySubsequences: false).map { t0 -> String in
            // «pagina;jsessionid=…»
            let partes = t0.split(separator: ";", omittingEmptySubsequences: false)
            let cola = partes.dropFirst().map { ";" + parametros(String($0), marca, nivel + 1) }.joined()
            let t = String(partes.first ?? "")
            if t.isEmpty || esMarca(t) { return t + cola }
            guard let claro = abierta(t) else { return marca + cola }
            if claro.contains(where: { "=&".contains($0) }) || (claro != t && claro.contains { "/?#;".contains($0) }) {
                let l = claro.contains("=") && !claro.contains { "/?#".contains($0) } ? parametros(claro, marca, nivel + 1) : valor(t, marca, nivel + 1)
                if l != claro && l != t { return (claro == t ? l : l.contains("%") ? l : cerrada(l) ?? marca) + cola }
            }
            let suelto = (fuerte && !normal(claro)) || (debil && claro.count >= 6 && !normal(claro) && claro.contains { $0.isNumber })
            if secreto(valor: claro) || tieneCorreo(claro) || suelto { return marca + cola }
            let ps = Set(palabras(claro))
            if !ps.isDisjoint(with: trasFuerte) { fuerte = true } else if !ps.isDisjoint(with: trasDebil) { debil = true }
            return t + cola
        }.joined(separator: "/")
    }
    /// Después de estas palabras en la ruta va casi siempre la llave de un enlace de un solo uso.
    private static let trasFuerte: Set<String> = ["reset", "restablecer", "recuperar", "recover", "recovery", "magic", "magiclink", "invite", "invitation", "invitacion",
                                                  "verify", "verificar", "verification", "token", "activate", "activar", "activation", "password", "contrasena", "otp"]
    private static let trasDebil: Set<String> = ["login", "signin", "entrar", "acceso", "access", "auth", "sso", "oauth", "session", "sesion", "confirm", "confirmar", "unlock", "unsubscribe", "callback"]

    /// ¿Se lee? Palabras de verdad, con guiones o sin ellos («set-password», «como-recuperar-fotos», «es»).
    private static func normal(_ t: String) -> Bool {
        let ps = t.split { "-_.+ ".contains($0) }
        return !ps.isEmpty && ps.allSatisfy { p in
            let m = p.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            return p.count <= 15 && m.allSatisfy(\.isLetter) && (p.dropFirst().allSatisfy(\.isLowercase)) && Double(m.filter { "aeiou".contains($0) }.count) >= Double(m.count) * 0.2
        }
    }

    // MARK: - Qué se queda

    /// Las palabras de un nombre: «accessToken», «access_token» y «access-token» son lo mismo.
    static func palabras(_ n: String) -> [String] {
        var s = "", antes: Character?
        for c in n {
            if c.isUppercase, let a = antes, a.isLowercase { s += " " }
            s.append(c.isLetter || c.isNumber ? c : " "); antes = c
        }
        return s.lowercased().folding(options: .diacriticInsensitive, locale: nil).split(separator: " ").map(String.init)
    }
    static func secreto(nombre: String) -> Bool {
        let ps = palabras(nombre), junto = ps.joined()
        if ps.contains("palabra") || ps.contains("palabras") { return false }
        if ["token", "secret", "passw", "jwt", "session", "sessid", "signature", "apikey", "credential", "oauth", "contrasena", "authcode"].contains(where: junto.contains) { return true }
        if !Set(ps).isDisjoint(with: ["key", "auth", "sig", "sid", "pass", "pwd", "pin", "otp", "clave", "ticket", "nonce", "csrf", "xsrf", "sso", "saml", "hmac", "sesion", "samlresponse", "magic"]) { return true }
        // «code» solo, o el de entrar; el postal, el del país o el de un cupón se quedan.
        guard ps.contains("code") || ps.contains("codigo") else { return false }
        return ps.count == 1 || !Set(ps).isDisjoint(with: ["access", "login", "verification", "verify", "confirm", "confirmation", "reset", "device", "invite", "security", "acceso", "verificacion", "seguridad"])
    }

    private static let conocidas = try! NSRegularExpression(pattern: #"(^|[^A-Za-z0-9])(eyJ[A-Za-z0-9_-]{8,}|sk-[A-Za-z0-9_-]{16,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|xox[abprs]-[A-Za-z0-9-]{10,})"#)
    /// Un valor largo que parece hecho al azar (o una llave conocida). Una frase, una fecha o un número corto, no.
    static func secreto(valor v: String) -> Bool {
        if v.count < 16 || esMarca(v) { return false }
        if conocidas.firstMatch(in: v, range: NSRange(v.startIndex..., in: v)) != nil { return true }
        // Cada tramo sin espacios ni signos de dirección, por separado.
        return v.split { " /?&#,;:|()".contains($0) }.contains { azar(String($0)) }
    }
    private static func azar(_ t: String) -> Bool {
        guard t.count >= 20 else { return false }
        let l = t.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard l.count >= 18 else { return false }
        if l.allSatisfy(\.isNumber) { return l.count >= 20 && !t.contains("-") }
        // Cuántas veces cambia entre minúscula, mayúscula y número dentro de cada pedazo: en palabras, casi nunca.
        func clase(_ c: Character) -> Int { c.isNumber ? 0 : c.isUppercase ? 1 : 2 }
        var cambios = 0, antes: Character?
        for c in t { if let a = antes, l.contains(a), l.contains(c), clase(a) != clase(c) { cambios += 1 }; antes = c.isLetter || c.isNumber ? c : nil }
        if Double(cambios) >= Double(l.count) * 0.2 { return true }
        // Todo letras y sin guiones: casi sin vocales, o más largo que cualquier palabra y con muchas mayúsculas.
        return t.split { "-_.".contains($0) }.contains { p in
            p.count >= 20 && Double(p.lowercased().filter { "aeiou".contains($0) }.count) < Double(p.count) * 0.25
        }
    }

    static func esMarca(_ v: String) -> Bool { v.hasPrefix(prefijo) && v.dropFirst(prefijo.count).allSatisfy(\.isNumber) }
    // MARK: - El correo y el teléfono de alguien

    private static let correo = try! NSRegularExpression(pattern: #"[^\s@/?&=]+@[^\s@/?&=]+\.[^\s@/?&=]+"#)
    private static func tieneCorreo(_ t: String) -> Bool { t.contains("@") && correo.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil }
    private static let telefono = try! NSRegularExpression(pattern: #"^(?:\+\s?\(?\d[\d\s().-]{6,20}|\(\d{2,4}\)\s?\d{3,4}[\s.-]?\d{3,4}|\d{2,4}[\s-]\d{3,4}[\s-]\d{3,4}|\d{4}[\s-]\d{4})$"#)
    private static func personal(nombre n: String, valor v: String) -> Bool {
        guard let claro = abierta(v) else { return true }
        let ps = Set(palabras(n)), junto = palabras(n).joined()
        let cifras = claro.filter(\.isNumber).count
        if junto.contains("email") || !ps.isDisjoint(with: ["mail", "correo", "courriel"]) { return claro.count > 1 && !["true", "false", "yes", "no"].contains(claro.lowercased()) }
        if (junto.contains("phone") && !junto.contains("headphone")) || !ps.isDisjoint(with: ["telefono", "telefone", "tel", "celular", "cel", "movil", "mobile", "whatsapp", "msisdn"]) { return cifras >= 5 }
        // Sin pista en el nombre: con «+» o con separadores, y que no sea un pedido, una reserva, una búsqueda ni unos años.
        let m = v.hasPrefix("+") && !claro.hasPrefix("+") ? "+" + claro.trimmingCharacters(in: .whitespaces) : claro
        guard (8...15).contains(cifras), telefono.firstMatch(in: m, range: NSRange(m.startIndex..., in: m)) != nil else { return false }
        if m.hasPrefix("+") { return true }
        return ps.isDisjoint(with: ["q", "query", "search", "buscar", "order", "orden", "pedido", "reserva", "booking", "reservation", "id", "ref", "invoice", "factura", "monto", "precio", "price", "amount", "budget", "presupuesto", "zip", "postal"])
            && m.range(of: #"^(19|20)\d\d[\s-](19|20)\d\d$"#, options: .regularExpression) == nil
    }

    /// Un valor abierto del todo (%2574 → %74 → t). nil si después de varias vueltas todavía cambia: no se adivina.
    static func abierta(_ v: String) -> String? {
        var s = v.replacingOccurrences(of: "+", with: " ")
        for _ in 0..<8 {
            let d = unaVuelta(s)
            if d == s { return s.contains(" ") && !v.contains("%") && !v.contains(" ") && !normal(s) ? s.replacingOccurrences(of: " ", with: "+") : s }
            s = d
        }
        return nil
    }
    /// Abre cada %XX que esté bien escrito y deja los demás como están (igual que un navegador).
    private static func unaVuelta(_ s: String) -> String {
        guard s.contains("%") else { return s }
        let b = Array(s.utf8); var o: [UInt8] = [], i = 0
        while i < b.count {
            if b[i] == 37, i + 2 < b.count, let n = UInt8(String(decoding: b[(i + 1)...(i + 2)], as: UTF8.self), radix: 16), b[i + 1] != 43 { o.append(n); i += 3 } else { o.append(b[i]); i += 1 }
        }
        return String(decoding: o, as: UTF8.self)
    }

    /// Las direcciones que hay dentro de un texto (con https:// o sin él).
    static let enTexto = try! NSRegularExpression(pattern: #"(?:[a-z][a-z0-9+.-]*://[^\s<>"'«»`]+|(?<![\w@/.])(?:[a-z0-9-]+\.)+[a-z]{2,}(?::\d+)?[/?#][^\s<>"'«»`]*|(?<![\w/.:@…-])/[\w.~%-]+[/?#;][^\s<>"'«»`]*)"#, options: .caseInsensitive)
}

/// Lo que el aparato recuerda para volver de una dirección limpia a la completa: solo en memoria y solo las últimas.
final class Libreta {
    static let tope = 600
    private var real: [String: String] = [:], numero: [String: Int] = [:], orden: [(limpia: String, url: String)] = [], sigue = 0
    private let candado = NSLock()

    func limpia(_ url: String) -> String {
        candado.lock(); defer { candado.unlock() }
        let prueba = DireccionReglas.limpia(url, marca: DireccionReglas.prefijo + "0")
        // Una relativa o una que no se entiende no se guarda: no se puede volver a abrir desde aquí.
        guard url.contains("://"), !DireccionReglas.rara(url), prueba.contains(DireccionReglas.prefijo + "0"), prueba != url else { return prueba }
        let n = numero[url] ?? sigue + 1
        let l = DireccionReglas.limpia(url, marca: DireccionReglas.prefijo + String(n))
        if numero[url] == nil {
            sigue = n; numero[url] = n; real[Libreta.pareja(l)] = url; orden.append((Libreta.pareja(l), url))
            if orden.count > Libreta.tope { let v = orden.removeFirst(); real[v.limpia] = nil; numero[v.url] = nil }
        }
        return l
    }

    /// Un texto con direcciones adentro.
    func texto(_ t: String) -> String {
        guard t.contains(".") || t.contains("/") else { return t }
        var o = t
        for m in DireccionReglas.enTexto.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range, in: o) else { continue }
            var u = String(o[r]), cola = ""
            // El punto o el paréntesis del final son de la frase.
            while let c = u.last, ".,;:!)]}".contains(c) { if c == ")", u.contains("(") { break }; cola = String(c) + cola; u.removeLast() }
            let l: String
            if u.hasSuffix("…") {   // llegó cortada: el último pedazo puede ser medio valor, y suelto no se reconoce
                var corta = u.dropLast()
                while let c = corta.last, !"/?&=#;".contains(c) { corta.removeLast() }
                l = DireccionReglas.limpia(String(corta), marca: DireccionReglas.prefijo + "0") + "…"
            } else { l = u.contains("://") || u.hasPrefix("/") ? limpia(u) : String(limpia("https://" + u).dropFirst(8)) }
            if l != u { o.replaceSubrange(r, with: l + cola) }
        }
        return o
    }

    /// Todo lo que va adentro de una respuesta (listas, objetos, textos). Los nombres de los campos no cambian.
    func salida(_ o: Any) -> Any {
        switch o {
        case let s as String: return texto(s)
        case let l as [Any]: return l.map(salida)
        case let d as [String: Any]: return d.mapValues(salida)
        default: return o
        }
    }

    /// La dirección completa de una limpia. La misma si no tenía marca; nil si la marca ya no se conoce (otra dirección, otro
    /// aparato o hace mucho): nunca se adivina.
    func completa(_ t: String) -> String? {
        if t.contains("://"), DireccionReglas.rara(t) { return nil }
        guard t.contains(DireccionReglas.prefijo), !t.contains(" ") else { return t }
        candado.lock(); defer { candado.unlock() }
        return real[Libreta.pareja(t)]
    }
    private static func pareja(_ u: String) -> String {
        var s = u.contains("://") ? u : "https://" + u
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}

/// La única puerta de las direcciones que salen del aparato (al Hub o al modelo) y la vuelta de lo que el agente pide abrir.
enum Direcciones {
    private static let libreta = Libreta()
    static func limpia(_ url: String) -> String { libreta.limpia(url) }
    static func limpia(_ url: URL?) -> URL? { url.flatMap { URL(string: libreta.limpia($0.absoluteString)) } }
    /// El valor de una llave (LlavesReglas) nunca sale: va tapado.
    static func texto(_ t: String) -> String { LlavesReglas.tapar(libreta.texto(t)) }
    static func salida(_ o: [String: Any]) -> [String: Any] { tapar(libreta.salida(o)) as? [String: Any] ?? [:] }
    private static func tapar(_ o: Any) -> Any {
        switch o {
        case let s as String: return LlavesReglas.tapar(s)
        case let l as [Any]: return l.map(tapar)
        case let d as [String: Any]: return d.mapValues(tapar)
        default: return o
        }
    }
    static func completa(_ t: String) -> String? { libreta.completa(t) }
    static let noLaTengo = "Esa dirección va recortada y este aparato ya no tiene la completa. Vuelve a leer la página y toca el enlace por su número."
}
