import Foundation

/// Bloqueo de rastreadores y anuncios del Navegador de Alma (idea de Obscura, Juan 24-nov-2026, «Navegador B»). Reglas puras,
/// sin iOS ni WebKit: se prueban solas (Pruebas/Navegador). Bloqueo.swift las compila como WKContentRuleList.
///  · Las listas vienen de EasyPrivacy (rastreadores) y EasyList (servidores de anuncios), con su licencia CC BY-SA 3.0:
///    Alma/Recursos/Bloqueo/*.txt (la cabecera de cada archivo dice de dónde y cómo se sacó).
///  · Solo se bloquea lo de terceros: un sitio nunca pierde lo suyo.
///  · Sitios de trabajo (Airbnb, Booking, Hospitable, Google, Meta, bancos, Spacio AM): ahí no se bloquea nada.
///  · Lo que hace falta para entrar o pagar en cualquier sitio (Google, Apple, captchas, Stripe, PayPal) nunca se bloquea.
///  · Las excepciones de EasyPrivacy («en este sitio, esto sí se deja») se respetan: así no se rompen las páginas que lo
///    necesitan (p. ej. Google Tag Manager en algunas tiendas).
enum BloqueoReglas {

    /// Una línea de la lista: bloquear lo que empieza con `prefijo` (un host y sus subdominios, con o sin ruta; `*` = lo que
    /// sea) cuando lo pide otro sitio. `tipos` vacío = todo.
    struct Bloqueo: Equatable { var prefijo: String; var tipos: [String] = [] }
    /// Una excepción de la lista: lo que empieza con `prefijo` (host y ruta, `*` = lo que sea) se deja en `sitios` (vacío = en todos).
    struct Permiso: Equatable { var prefijo: String; var sitios: [String] = [] }
    struct Lista: Equatable { var bloqueos: [Bloqueo] = []; var permisos: [Permiso] = [] }

    /// Sitios de trabajo: ahí el bloqueo no toca nada (pedido de Juan). Cuenta el dominio y sus subdominios.
    static let sitiosDeTrabajo: [String] = [
        "spacioam.com",
        // Airbnb y Booking (cada país tiene su dominio)
        "airbnb.com", "airbnb.es", "airbnb.mx", "airbnb.com.gt", "airbnb.co.uk", "airbnb.fr", "airbnb.de", "airbnb.it", "airbnb.ca",
        "airbnb.com.co", "airbnb.cl", "airbnb.com.ar", "airbnb.com.br", "airbnb.pt", "airbnbmail.com", "muscache.com",
        "booking.com", "bstatic.com", "booking.net",
        "hospitable.com", "smartbnb.io",
        // Google
        "google.com", "google.es", "google.com.gt", "google.com.mx", "googleapis.com", "gstatic.com", "youtube.com", "gmail.com",
        "googleusercontent.com", "withgoogle.com",
        // Meta
        "facebook.com", "fb.com", "messenger.com", "instagram.com", "whatsapp.com", "whatsapp.net", "meta.com", "fbcdn.net",
        "apple.com", "icloud.com",
    ] + bancos
    /// Bancos y pagos de Guatemala y España. También: de sus páginas no se toma foto en los Pasos del pedido.
    static let bancos: [String] = [
        "bi.com.gt", "corporacionbi.com", "banrural.com.gt", "bam.com.gt", "gyt.com.gt", "baccredomatic.com", "bac.net",
        "promerica.com.gt", "bantrab.com.gt", "bancoazteca.com.gt", "visanet.com.gt", "neonet.com.gt",
        "bbva.es", "bbva.com", "santander.es", "bancosantander.es", "caixabank.es", "caixabank.com", "bancsabadell.com",
        "ing.es", "bankinter.com", "unicajabanco.es", "kutxabank.es", "abanca.com", "openbank.es", "revolut.com", "wise.com",
        "n26.com", "paypal.com", "stripe.com",
    ]

    /// Lo que nunca se bloquea, lo pida quien lo pida: entrar con Google o Apple, los «no soy un robot» y los pagos.
    static let siemprePermitidos: [String] = [
        "accounts.google.com", "apis.google.com", "gstatic.com", "recaptcha.net", "google.com/recaptcha",
        "hcaptcha.com", "challenges.cloudflare.com", "appleid.apple.com", "appleid.cdn-apple.com",
        "js.stripe.com", "m.stripe.network", "paypal.com", "paypalobjects.com", "spacioam.com",
    ]

    // MARK: - Leer la lista (Alma/Recursos/Bloqueo/*.txt)

    /// `# …` comentario · `host[/ruta]` bloquear lo de terceros · `host[/ruta] script,raw` solo esos tipos ·
    /// `@ prefijo [sitio1|sitio2]` excepción (sin sitios: en todos).
    static func leer(_ texto: String) -> Lista {
        var l = Lista()
        for crudo in texto.split(whereSeparator: \.isNewline) {
            let linea = crudo.trimmingCharacters(in: .whitespaces)
            if linea.isEmpty || linea.hasPrefix("#") { continue }
            let p = linea.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            if p[0] == "@" {
                guard p.count >= 2 else { continue }
                let sitios = p.count >= 3 ? p[2].split(separator: "|").map { String($0).lowercased() } : []
                l.permisos.append(Permiso(prefijo: p[1].lowercased(), sitios: sitios))
            } else {
                l.bloqueos.append(Bloqueo(prefijo: p[0].lowercased(), tipos: p.count >= 2 ? p[1].split(separator: ",").map(String.init) : []))
            }
        }
        return l
    }

    // MARK: - La decisión (la misma que toma WebKit con las reglas de `reglas`)

    /// ¿`host` es `dominio` o un subdominio suyo?
    static func dentro(_ host: String, _ dominio: String) -> Bool {
        let h = host.lowercased(), d = dominio.lowercased()
        return h == d || h.hasSuffix("." + d)
    }

    /// ¿Son del mismo sitio? (www.a.com y cdn.a.com sí; a.com y b.com no). Aproximado: los dos últimos pedazos, o tres si
    /// el penúltimo es corto (com.gt, co.uk).
    static func base(_ host: String) -> String {
        let p = host.lowercased().split(separator: ".")
        guard p.count > 2 else { return p.joined(separator: ".") }
        let n = (p[p.count - 2].count <= 3 && p.last!.count == 2) ? 3 : 2
        return p.suffix(n).joined(separator: ".")
    }

    static func esDeTrabajo(_ pagina: String) -> Bool { sitiosDeTrabajo.contains { dentro(pagina, $0) } }

    /// ¿Se bloquea la petición `url` (de tipo `tipo`: script, image, raw, document…) que hace la página `pagina` (host)?
    static func bloquea(url: String, tipo: String = "script", pagina: String, lista: Lista) -> Bool {
        guard let u = URL(string: url), let h = u.host?.lowercased() else { return false }
        if esDeTrabajo(pagina) { return false }
        if base(h) == base(pagina) { return false }   // solo terceros
        let resto = h + u.path.lowercased() + (u.query.map { "?" + $0.lowercased() } ?? "")
        if siemprePermitidos.contains(where: { coincide(resto, $0) }) { return false }
        guard lista.bloqueos.contains(where: { coincide(resto, $0.prefijo) && ($0.tipos.isEmpty || $0.tipos.contains(tipo)) }) else { return false }
        return !lista.permisos.contains { p in coincide(resto, p.prefijo) && (p.sitios.isEmpty || p.sitios.contains { dentro(pagina, $0) }) }
    }

    /// `resto` (host + ruta) empieza con `prefijo` (que puede traer `*`), contando subdominios del host.
    static func coincide(_ resto: String, _ prefijo: String) -> Bool {
        let partes = prefijo.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let hostP = String(partes[0]), rutaP = partes.count > 1 ? "/" + partes[1] : ""
        let i = resto.firstIndex(where: { $0 == "/" || $0 == "?" }) ?? resto.endIndex
        let host = String(resto[..<i]), ruta = String(resto[i...])
        guard dentro(host, hostP) else { return false }
        if rutaP.isEmpty { return true }
        // ruta con comodines: cada pedazo entre * en orden, el primero al principio
        let trozos = rutaP.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
        var desde = ruta.startIndex
        for (n, t) in trozos.enumerated() where !t.isEmpty {
            guard let r = ruta.range(of: t, range: desde..<ruta.endIndex) else { return false }
            if n == 0 && r.lowerBound != ruta.startIndex { return false }
            desde = r.upperBound
        }
        return true
    }

    // MARK: - Apagarlo en un sitio (Juan, 23-dic-2026, con el navegador Search)

    /// El sitio que se anota al apagarlo: sin «www.». Vale para él y sus subdominios.
    static func sitioDe(_ host: String) -> String {
        let h = host.lowercased()
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    /// ¿Van las listas en esa página? `apagados`: los sitios donde se apagó.
    static func activo(host: String?, encendido: Bool, apagados: [String]) -> Bool {
        guard encendido else { return false }
        guard let h = host, !h.isEmpty else { return true }
        return !apagados.contains { dentro(h, $0) }
    }
    static let apagadosTope = 200
    /// Apagarlo o volver a prenderlo ahí. Prenderlo quita también el dominio de arriba si fue ahí donde se apagó.
    static func alternar(_ host: String, apagar: Bool, _ apagados: [String]) -> [String] {
        let s = sitioDe(host)
        let resto = apagados.filter { !dentro(s, $0) }
        return apagar ? Array((resto + [s]).suffix(apagadosTope)) : resto
    }

    // MARK: - Las reglas de WebKit (WKContentRuleList, JSON)

    /// El comienzo de toda dirección a ese host o sus subdominios (sintaxis de WebKit: sin «|» ni llaves).
    static func filtro(_ prefijo: String) -> String {
        let partes = prefijo.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        var f = "^[^:]+:(//)?([^/]+\\.)?" + escapar(String(partes[0]))
        if partes.count > 1 {
            f += "\\/" + String(partes[1]).split(separator: "*", omittingEmptySubsequences: false).map { escapar(String($0)) }.joined(separator: ".*")
        } else {
            f += "[/:?]"
        }
        return f
    }

    private static func escapar(_ s: String) -> String {
        var o = ""
        for c in s { if "\\.^$+?()[]{}|*/".contains(c) { o.append("\\") }; o.append(c) }
        return o
    }

    /// Los tipos de la lista a los de WebKit (los desconocidos se quitan; si no queda ninguno, todos).
    static let tiposWebKit: Set<String> = ["document", "image", "style-sheet", "script", "font", "raw", "svg-document", "media", "popup", "ping", "fetch", "websocket", "other"]

    /// Las reglas en orden: bloqueos (solo terceros) → excepciones de la lista → lo que nunca se bloquea → sitios de trabajo.
    /// En WebKit «ignore-previous-rules» deshace lo de arriba, por eso las excepciones van al final.
    static func reglas(_ l: Lista) -> [[String: Any]] {
        var r: [[String: Any]] = []
        for b in l.bloqueos {
            var t: [String: Any] = ["url-filter": filtro(b.prefijo), "load-type": ["third-party"]]
            let tipos = b.tipos.filter { tiposWebKit.contains($0) }
            if !tipos.isEmpty { t["resource-type"] = tipos }
            r.append(["trigger": t, "action": ["type": "block"]])
        }
        for p in l.permisos {
            var t: [String: Any] = ["url-filter": filtro(p.prefijo)]
            if !p.sitios.isEmpty { t["if-domain"] = p.sitios.map { "*" + $0 } }
            r.append(["trigger": t, "action": ["type": "ignore-previous-rules"]])
        }
        for s in siemprePermitidos {
            r.append(["trigger": ["url-filter": filtro(s)], "action": ["type": "ignore-previous-rules"]])
        }
        r.append(["trigger": ["url-filter": ".*", "if-domain": sitiosDeTrabajo.map { "*" + $0 }], "action": ["type": "ignore-previous-rules"]])
        return r
    }

    /// WebKit acepta hasta 150 000 reglas por lista.
    static let maxReglas = 150_000

    // MARK: - Cuánto baja la carga (Ajustes → Navegador → «Medir»)

    /// Lo que pesó una página: peticiones, KB (lo que el sitio deja ver) y cuánto tardó en estar lista.
    struct Carga: Equatable { var peticiones: Int; var kb: Double; var segundos: Double }

    /// La diferencia entre cargar sin bloqueo y con bloqueo (promedios de las mismas páginas). nil sin datos comparables.
    static func ahorro(sin: [Carga], con: [Carga]) -> (peticiones: Int, kb: Int, segundos: Double)? {
        guard !sin.isEmpty, sin.count == con.count else { return nil }
        let pS = sin.map { Double($0.peticiones) }.reduce(0, +), pC = con.map { Double($0.peticiones) }.reduce(0, +)
        let kS = sin.map(\.kb).reduce(0, +), kC = con.map(\.kb).reduce(0, +)
        let sS = sin.map(\.segundos).reduce(0, +), sC = con.map(\.segundos).reduce(0, +)
        guard pS > 0 else { return nil }
        let pct = { (a: Double, b: Double) in a > 0 ? Int(((a - b) / a * 100).rounded()) : 0 }
        return (pct(pS, pC), pct(kS, kC), ((sS - sC) / Double(sin.count) * 10).rounded() / 10)
    }

    /// La frase de Ajustes con el resultado de «Medir» (decimales con coma, como en español).
    static func frase(_ a: (peticiones: Int, kb: Int, segundos: Double)?, paginas: Int) -> String {
        guard let a else { return "No pude medir: ninguna página cargó. Revisa tu conexión y vuelve a probar." }
        let coma = { (x: Double) in String(format: "%.1f", x).replacingOccurrences(of: ".", with: ",") }
        let s = a.segundos >= 0.1 ? coma(a.segundos) + " s más rápido" : a.segundos <= -0.1 ? coma(-a.segundos) + " s más lento" : "casi igual de rápido"
        let kb = a.kb > 0 ? ", \(a.kb) % menos datos" : ""
        let p = paginas == 1 ? "1 página" : "\(paginas) páginas"
        return "Con el bloqueo: \(a.peticiones) % menos peticiones" + kb + " y " + s + " (promedio de " + p + ", sin y con bloqueo)."
    }
}
