import Foundation

/// La Tarjeta de ayuda de Los 4 (Juan, 17-dic-2026: «que pregunten el tipo de ayuda, pero que sea una tarjeta inteligente. Si
/// hay datos que llenar, que haya una opción para rellenar datos. Si no hay nada que llenar y es un tema de navegación,
/// activar para navegar en la página… si hiciéramos trámites, me gustaría que fuera fácil, fluido y que tuviéramos siempre una
/// ayuda»). Lee lo que la página tiene (Los4Ayuda.sondeo: cuántos campos, si hay pasos, cuánto texto; nunca lo que dicen
/// los campos) y arma las opciones, la que mejor cabe primero y marcada. El Hub recibe { pagina: { modo, url, titulo, que } }
/// (cuatroPaginaPedir_, Hub Decisión 079): nada se envía ni se paga sin el sí de Juan.
enum Los4AyudaReglas {
    struct Senales: Equatable {
        var campos = 0      // campos para llenar a la vista (sin búsqueda, sin ocultos)
        var secretos = 0    // contraseñas, códigos, tarjeta: esos los escribe Juan
        var pasos = false   // un trámite con pasos («Paso 2 de 4», una barra de pasos)
        var palabras = 0    // cuánto texto tiene la página
        var precios = 0     // cuántos precios a la vista (Q 120, US$ 9.99, € 15)
        var carrito = false // un botón de comprar o agregar al carrito
        var resultados = false // una página de resultados de búsqueda (?q=, /search)
        var tablas = 0      // tablas y gráficas a la vista
    }

    /// La situación de la página (Juan, 20-dic-2026: «tiene que ser una tarjeta inteligente que se adapte a la búsqueda y al
    /// objetivo del usuario… si es una búsqueda de productos, si estamos haciendo un trámite, si estamos buscando algo, si
    /// estamos analizando algo, debería darnos diferentes opciones que podamos elegir»). Hub docs/GLOSARIO.md.
    enum Situacion: String, CaseIterable, Identifiable {
        case compra, tramite, busqueda, analisis, general
        var id: String { rawValue }
        var nombre: String { ["compra": "Compra", "tramite": "Trámite", "busqueda": "Búsqueda", "analisis": "Análisis", "general": "Otra"][rawValue]! }
        /// Lo que la tarjeta dice arriba: lo que entendió.
        var frase: String { ["compra": "Estás comprando", "tramite": "Estás en un trámite", "busqueda": "Estás buscando", "analisis": "Estás analizando", "general": "Los 4 te ayudan aquí"][rawValue]! }
    }

    /// Lee la situación: trámite (pasos o un formulario largo) gana, luego compra (precios o carrito; una búsqueda de
    /// productos es compra), búsqueda, análisis (tablas o mucho texto) y, si nada encaja, general.
    static func situacion(_ s: Senales) -> Situacion {
        if s.pasos || s.campos >= 4 { return .tramite }
        if s.carrito || s.precios >= 3 { return .compra }
        if s.resultados { return .busqueda }
        if s.tablas >= 1 || s.palabras >= 900 { return .analisis }
        return .general
    }
    struct Opcion: Equatable, Identifiable {
        var modo: String; var titulo: String; var detalle: String; var pideTexto: Bool; var pista: String; var recomendada = false
        var id: String { modo }
    }

    static let rellenar = Opcion(modo: "rellenar", titulo: "Rellenar mis datos", detalle: "Llenan los campos con lo que tú les das. Contraseñas, códigos y tarjeta los escribes tú. No envían nada sin tu sí.", pideTexto: false, pista: "Lo que quieres que pongan (opcional)")
    static let navegar = Opcion(modo: "navegar", titulo: "Ayúdame a navegar aquí", detalle: "Dime qué buscas: lo encuentran y te lo dejan abierto.", pideTexto: true, pista: "Ej.: dónde se emiten las facturas")
    static let trabajar = Opcion(modo: "trabajar", titulo: "Déjalos trabajando con una instrucción", detalle: "Se quedan trabajando desde esta página. Te avisan cuando terminan o te necesitan.", pideTexto: true, pista: "Qué quieres que hagan")
    static let falta = Opcion(modo: "falta", titulo: "¿Qué me falta para terminar?", detalle: "Revisan los pasos del trámite y te dicen qué ya está y qué falta.", pideTexto: false, pista: "")
    static let comparar = Opcion(modo: "comparar", titulo: "Compara los productos", detalle: "Te dejan las 3 mejores por precio con envío, opiniones y entrega. No compran nada.", pideTexto: false, pista: "Lo que te importa (opcional): precio, talla, marca")
    static let barato = Opcion(modo: "barato", titulo: "Búscalo más barato", detalle: "Buscan lo mismo en otras tiendas confiables y te dicen dónde sale mejor.", pideTexto: false, pista: "")
    static let mejores = Opcion(modo: "mejores", titulo: "Dame las 3 mejores", detalle: "Revisan estos resultados y te dejan las 3 mejores, con por qué.", pideTexto: false, pista: "Para qué la quieres (opcional)")
    static let resumir = Opcion(modo: "resumir", titulo: "Resúmelo y sácale lo importante", detalle: "Las cifras clave, lo que llama la atención y una conclusión en una línea.", pideTexto: false, pista: "Qué quieres saber (opcional)")
    static let explicar = Opcion(modo: "explicar", titulo: "Explícame esta página", detalle: "Te la cuentan en simple: qué es, qué pide y qué sigue.", pideTexto: false, pista: "")

    /// Hay datos que llenar: dos campos o más (un solo cuadro suele ser la búsqueda).
    static func hayQueLlenar(_ s: Senales) -> Bool { s.campos >= 2 }

    /// Las opciones según la situación (la de la página, o la que Juan eligió en la fila de arriba), la recomendada primero,
    /// como mucho 4 y siempre «Déjalos trabajando» al final. Con campos para llenar, «Rellenar mis datos» siempre está.
    static func opciones(_ s: Senales, situacion: Situacion? = nil) -> [Opcion] {
        let llenar = hayQueLlenar(s)
        var L: [Opcion]
        switch situacion ?? self.situacion(s) {
        case .compra:   L = llenar ? [rellenar, comparar, barato] : [comparar, barato, navegar]
        case .tramite:  L = [llenar ? rellenar : navegar, falta, explicar]
        case .busqueda: L = [mejores, navegar] + (llenar ? [rellenar] : [])
        case .analisis: L = [resumir, explicar] + (llenar ? [rellenar] : [])
        case .general:  L = [llenar ? rellenar : navegar] + (s.palabras >= 350 ? [explicar] : [])
        }
        L = Array(L.prefix(3))
        L.append(trabajar)
        L[0].recomendada = true
        return L
    }

    /// Solo páginas https y fuera de Spacio AM (ahí Alma ya está).
    static func disponible(url: String) -> Bool {
        guard let u = URL(string: url), u.scheme == "https", let h = u.host?.lowercased(), !h.isEmpty else { return false }
        return !(h == "spacioam.com" || h.hasSuffix(".spacioam.com"))
    }

    /// Lo que se manda al Hub. El texto de Juan pasa sin claves: si parece un secreto, no sale (lo escribe él en la página).
    static func pedido(_ o: Opcion, url: String, titulo: String, texto: String) -> [String: Any]? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if o.pideTexto && t.count < 4 { return nil }
        if pareceSecreto(t) { return nil }
        return ["modo": o.modo, "url": url.components(separatedBy: "#")[0], "titulo": String(titulo.prefix(120)), "que": String(t.prefix(queMax))]
    }
    /// El mismo tope que Los4ToqueReglas.queMax (cada uno se prueba solo; Pruebas/NavegadorIsla revisa que sean iguales).
    static let queMax = 1500
    /// Todo espacio (renglones, tabuladores, los que no se ven) cuenta como uno: un secreto partido en dos renglones es el mismo.
    private static func unRenglon(_ t: String) -> String {
        let visibles = t.unicodeScalars.filter { $0.properties.generalCategory != .format }.map(Character.init)
        return String(visibles).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    /// Una tarjeta escrita en grupos con otros separadores. Dos teléfonos en dos renglones también suman 16 cifras: aquí tiene
    /// que cuadrar además su cuenta (Luhn), que casi ninguna otra lista de números cumple.
    private static func tarjetaPartida(_ n: String) -> Bool {
        var grupos: [[Int]] = [], ahora: [Int] = [], sueltos = 0, tiras: [[[Int]]] = []
        for c in n {
            if let d = c.wholeNumberValue, (0...9).contains(d) {
                if sueltos > 0, !ahora.isEmpty { grupos.append(ahora); ahora = [] }
                sueltos = 0; ahora.append(d)
            } else {
                sueltos += 1
                if !" -–—.·/_".contains(c) || sueltos > 3 {
                    if !ahora.isEmpty { grupos.append(ahora); ahora = [] }
                    if !grupos.isEmpty { tiras.append(grupos); grupos = [] }
                }
            }
        }
        if !ahora.isEmpty { grupos.append(ahora) }
        if !grupos.isEmpty { tiras.append(grupos) }
        return tiras.contains { g in g.indices.contains { i in
            var junto: [Int] = []
            for x in g[i...] { junto += x; if junto.count > 19 { return false }; if junto.count >= 13, luhn(junto) { return true } }
            return false
        } }
    }
    private static func luhn(_ d: [Int]) -> Bool {
        var s = 0
        for (i, x) in d.reversed().enumerated() { let y = i % 2 == 1 ? x * 2 : x; s += y > 9 ? y - 9 : y }
        return s > 0 && s % 10 == 0
    }
    static func pareceSecreto(_ t: String) -> Bool {
        let n = unRenglon(t).lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let digitos = t.filter { $0.isNumber }.count
        if digitos >= 13 && (t.range(of: "(?:\\d[ -]?){13,19}", options: .regularExpression) != nil || tarjetaPartida(n)) { return true }
        return ["contrasena", "password", "cvv", "cvc", "codigo de verificacion", "codigo de seguridad", "clave de acceso", "token", "api key"].contains { n.contains($0) }
    }

    /// El sondeo de la página: solo cuenta (nunca lee lo que dicen los campos ni el texto).
    static let sondeo = """
    (function(){var v=function(e){var r=e.getBoundingClientRect();var s=getComputedStyle(e);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none';};
    var c=0,x=0;document.querySelectorAll('input,select,textarea').forEach(function(e){var t=(e.type||'').toLowerCase();
    if(['hidden','submit','button','reset','image','file','checkbox','radio','range','color'].indexOf(t)>=0||!v(e))return;
    var n=((e.name||'')+' '+(e.id||'')+' '+(e.autocomplete||'')).toLowerCase();
    if(t==='search'||/(^|\\W)(q|search|buscar|busqueda)(\\W|$)/.test(n))return;
    if(t==='password'||/cc[-_ ]|card|tarjeta|cvv|cvc|otp|one-time-code|pin/.test(n)){x++;return;}c++;});
    var txt=(document.body&&document.body.innerText)||'';var p=/paso\\s*\\d+\\s*(de|\\/)\\s*\\d+|step\\s*\\d+\\s*(of|\\/)\\s*\\d+/i.test(txt)||!!document.querySelector('[class*=stepper],[class*=wizard],[aria-label*=paso i],[role=progressbar]');
    var pr=(txt.match(/(?:US\\$|\\$|Q\\.?|€|£|MXN|USD|EUR)\\s?\\d[\\d.,]*/g)||[]).length;
    var ca=/agregar al carrito|añadir al carrito|anadir a la cesta|add to cart|add to bag|comprar ahora|buy now/i.test(txt);
    var re=/[?&](q|query|k|s|search|buscar|keyword|keywords)=/i.test(location.search)||/\\/(search|buscar|busqueda|resultados)(\\/|$)/i.test(location.pathname);
    var tb=0;document.querySelectorAll('table,canvas,svg[role=img],[class*=chart]').forEach(function(e){if(v(e))tb++;});
    return JSON.stringify({campos:c,secretos:x,pasos:p,palabras:txt.split(/\\s+/).length,precios:pr,carrito:ca,resultados:re,tablas:tb});})()
    """
    static func senales(_ json: String?) -> Senales {
        guard let d = json?.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return Senales() }
        return Senales(campos: (j["campos"] as? NSNumber)?.intValue ?? 0, secretos: (j["secretos"] as? NSNumber)?.intValue ?? 0,
                       pasos: (j["pasos"] as? Bool) ?? false, palabras: (j["palabras"] as? NSNumber)?.intValue ?? 0,
                       precios: (j["precios"] as? NSNumber)?.intValue ?? 0, carrito: (j["carrito"] as? Bool) ?? false,
                       resultados: (j["resultados"] as? Bool) ?? false, tablas: (j["tablas"] as? NSNumber)?.intValue ?? 0)
    }
}
