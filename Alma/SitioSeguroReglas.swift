import Foundation

/// Sitio seguro (Find by ALMA; Juan, 17-dic-2026: «siempre navegamos en ambientes seguros, y si vamos a ir a páginas no
/// seguras, pedimos la autorización especial del usuario para seguir y le hacemos ver los riesgos»). Hub Decisión 097
/// (docs/decisiones/097-sitio-no-seguro-pide-permiso.md).
/// UNA sola regla decide si un sitio es seguro. Es la misma del Hub (apps-script/sitioseguro.js, sitioSeguro_) con los mismos
/// casos de prueba (Hub .github/navegacion-ideal.js y aquí Pruebas/NavegacionIdeal): si cambias una, cambia la otra.
/// La usan el Navegador (una pestaña de navegar no abre un sitio no seguro sin el sí de Juan, Navegador.swift) y la
/// navegación por voz (NavegadorVozReglas.oficial: gana el sitio oficial).
/// Niveles: oficial (del gobierno o autorizado por él) · confiable (https y sin señales de riesgo) · noSeguro (alguna señal:
/// sin https, una IP, letras disfrazadas, se hace pasar por el gobierno, una terminación que usan las estafas). Sin red.
enum SitioSeguroReglas {
    enum Nivel: String { case oficial, confiable, noSeguro = "no_seguro" }
    struct Juicio: Equatable {
        var sitio: String
        var nivel: Nivel
        /// "", "oficial" o "autorizado".
        var oficial: String
        /// Para qué lo autorizó el gobierno (solo los autorizados).
        var para: String
        /// Los riesgos, en simple (lo que Juan lee antes de decir que sí).
        var riesgos: [String]
    }

    /// Terminaciones del gobierno: la penúltima o la última parte (sede.seg-social.gob.es, irs.gov, gov.uk, service-public.gouv.fr).
    static let gob: Set<String> = ["gob", "gov", "gouv", "govt", "go", "gub", "admin"]
    /// Oficiales que no terminan en .gob (lista corta y fija; quién la amplía es pregunta abierta del spec).
    static let oficiales = ["europa.eu", "agenciatributaria.es", "seg-social.es", "boe.es", "sepe.es", "dgt.es", "060.es", "policia.es"]
    static let autorizados: [String: String] = ["cervantes.es": "el examen DELE y CCSE de la nacionalidad española"]
    /// Terminaciones que casi solo usan las estafas.
    static let tldRiesgo: Set<String> = ["zip", "mov", "top", "xyz", "click", "gq", "tk", "ml", "cf", "ga", "work", "loan", "rest",
                                         "country", "kim", "cam", "buzz", "icu"]
    /// Palabras de gobierno: en un dominio que no es oficial, se hace pasar por uno.
    static let pareceGob: Set<String> = ["gob", "gobierno", "gov", "hacienda", "tributaria", "segsocial", "seguridadsocial", "extranjeria",
                                         "mjusticia", "migracion", "renap", "pasaporte", "pasaportes", "nacionalidad", "policia"]

    private static func coincide(_ t: String, _ patron: String) -> Bool { t.range(of: patron, options: [.regularExpression, .caseInsensitive]) != nil }

    /// El sitio de una dirección, en minúsculas y sin «www.»; "" si no tiene.
    static func host(_ url: String) -> String {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let r = u.range(of: "^[a-zA-Z][a-zA-Z0-9+.-]*://", options: .regularExpression) else { return "" }
        let resto = u[r.upperBound...]
        var h = String(resto.prefix { !"/?#".contains($0) })
        if let a = h.firstIndex(of: "@") { h = String(h[h.index(after: a)...]) }
        h = h.replacingOccurrences(of: ":\\d+$", with: "", options: .regularExpression)
        if h.hasPrefix("[") && h.hasSuffix("]") { h = String(h.dropFirst().dropLast()) }
        h = h.lowercased()
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        return h
    }

    private static func es(_ h: String, _ d: String) -> Bool { h == d || h.hasSuffix("." + d) }

    /// ¿Del gobierno o autorizado por él? → "", "oficial" o "autorizado".
    static func oficial(_ dominio: String) -> String {
        var h = dominio.lowercased()
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        let p = h.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard p.count >= 2 else { return "" }
        if gob.contains(p[p.count - 1]) || gob.contains(p[p.count - 2]) { return "oficial" }
        if oficiales.contains(where: { es(h, $0) }) { return "oficial" }
        if autorizados.keys.contains(where: { es(h, $0) }) { return "autorizado" }
        return ""
    }

    /// LA regla.
    static func juzgar(_ url: String) -> Juicio {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let sitio = host(u)
        guard !sitio.isEmpty else { return Juicio(sitio: "", nivel: .noSeguro, oficial: "", para: "", riesgos: ["No es una dirección web."]) }
        var riesgos: [String] = []
        let esquema = u.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
        if esquema != "https" { riesgos.append("No tiene candado (https): lo que escribas viaja sin protección y alguien en la red lo puede leer.") }
        if coincide(u, "^[^/?#]*://[^/?#]*@") { riesgos.append("La dirección esconde otro sitio antes de la @: es un truco para engañar.") }
        if coincide(sitio, "^\\d{1,3}(\\.\\d{1,3}){3}$") || sitio.contains(":") { riesgos.append("Es un número (una IP), no un nombre: los sitios serios no se ven así.") }
        if coincide(sitio, "(^|\\.)xn--") { riesgos.append("Tiene letras disfrazadas: puede imitar el nombre de otro sitio.") }
        let partes = sitio.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let tld = partes.last ?? "", of = oficial(sitio)
        if tldRiesgo.contains(tld) { riesgos.append("Termina en .\(tld), que usan mucho las estafas.") }
        if partes.count > 5 { riesgos.append("Tiene demasiadas partes en el nombre: así se esconden los sitios falsos.") }
        if of.isEmpty {
            var palabras: [String] = []
            for l in partes { palabras.append(l); palabras.append(l.replacingOccurrences(of: "-", with: "")); palabras += l.split(separator: "-").map(String.init) }
            if palabras.contains(where: { pareceGob.contains($0) }) { riesgos.append("Se parece a un sitio del gobierno, pero no lo es: puede cobrarte de más o robar tus datos.") }
        }
        let nivel: Nivel = !riesgos.isEmpty ? .noSeguro : (of.isEmpty ? .confiable : .oficial)
        let para = of == "autorizado" ? (autorizados.first { es(sitio, $0.key) }?.value ?? "") : ""
        return Juicio(sitio: sitio, nivel: nivel, oficial: riesgos.isEmpty ? of : "", para: para, riesgos: riesgos)
    }

    /// Lo que Juan lee antes de entrar (el aviso del Navegador): el sitio, sus riesgos y qué no escribir ahí.
    static func aviso(_ j: Juicio) -> String {
        "«\(j.sitio)» no es un sitio seguro. " + j.riesgos.joined(separator: " ") + " Si entras, no escribas ahí contraseñas, tarjetas ni datos personales."
    }
    // La pantalla del aviso: Juan eligió «B · Pantalla completa» en la prueba (17-dic-2026, banco «Página no segura»): tapa
    // toda la página, con el sitio, sus riesgos y dos botones (PaginaNoSeguraVista.swift).
    static let firma = "Find by ALMA te cuida"
    static let tituloAviso = "Mejor no entres aquí"
    static let notaAviso = "Si entras, no escribas contraseñas, tarjetas ni datos personales."
    static let botonVolver = "Volver a lo seguro"
    static let botonEntrar = "Entiendo los riesgos, entrar"

    /// ¿Hay que preguntar antes de abrir? Solo en una pestaña de navegar, en la página entera, si no es seguro y Juan no dijo
    /// ya que sí a ese sitio (el sí dura mientras la app sigue abierta). Las páginas de Spacio AM nunca preguntan.
    static func preguntar(_ url: String, permitidos: Set<String>) -> Juicio? {
        let j = juzgar(url)
        guard j.nivel == .noSeguro, !j.sitio.isEmpty, !permitidos.contains(j.sitio) else { return nil }
        if es(j.sitio, "spacioam.com") && url.lowercased().hasPrefix("https://") { return nil }
        let esquema = url.split(separator: ":", maxSplits: 1).first.map { $0.lowercased() } ?? ""
        guard esquema == "http" || esquema == "https" else { return nil }
        return j
    }
}
