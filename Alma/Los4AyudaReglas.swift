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
    }
    struct Opcion: Equatable, Identifiable {
        var modo: String; var titulo: String; var detalle: String; var pideTexto: Bool; var pista: String; var recomendada = false
        var id: String { modo }
    }

    static let rellenar = Opcion(modo: "rellenar", titulo: "Rellenar mis datos", detalle: "Llenan los campos con lo que tú les das. Contraseñas, códigos y tarjeta los escribes tú. No envían nada sin tu sí.", pideTexto: false, pista: "Lo que quieres que pongan (opcional)")
    static let navegar = Opcion(modo: "navegar", titulo: "Ayúdame a navegar aquí", detalle: "Dime qué buscas: lo encuentran y te lo dejan abierto.", pideTexto: true, pista: "Ej.: dónde se emiten las facturas")
    static let trabajar = Opcion(modo: "trabajar", titulo: "Déjalos trabajando con una instrucción", detalle: "Se quedan trabajando desde esta página. Te avisan cuando terminan o te necesitan.", pideTexto: true, pista: "Qué quieres que hagan")
    static let falta = Opcion(modo: "falta", titulo: "¿Qué me falta para terminar?", detalle: "Revisan los pasos del trámite y te dicen qué ya está y qué falta.", pideTexto: false, pista: "")
    static let explicar = Opcion(modo: "explicar", titulo: "Explícame esta página", detalle: "Te la cuentan en simple: qué es, qué pide y qué sigue.", pideTexto: false, pista: "")

    /// Hay datos que llenar: dos campos o más (un solo cuadro suele ser la búsqueda).
    static func hayQueLlenar(_ s: Senales) -> Bool { s.campos >= 2 }

    /// Las opciones, la recomendada primero: rellenar (si hay campos) o navegar, luego como mucho 2 usos de la página
    /// (qué falta en un trámite con pasos; explicar una página larga) y siempre «Déjalos trabajando».
    static func opciones(_ s: Senales) -> [Opcion] {
        var L: [Opcion] = [hayQueLlenar(s) ? rellenar : navegar]
        var extra: [Opcion] = []
        if s.pasos { extra.append(falta) }
        if s.palabras >= 350 { extra.append(explicar) }
        L += extra.prefix(2)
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
        return ["modo": o.modo, "url": url.components(separatedBy: "#")[0], "titulo": String(titulo.prefix(120)), "que": String(t.prefix(280))]
    }
    static func pareceSecreto(_ t: String) -> Bool {
        let n = t.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        let digitos = n.filter { $0.isNumber }.count
        if digitos >= 13 && n.range(of: "(?:\\d[ -]?){13,19}", options: .regularExpression) != nil { return true }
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
    return JSON.stringify({campos:c,secretos:x,pasos:p,palabras:txt.split(/\\s+/).length});})()
    """
    static func senales(_ json: String?) -> Senales {
        guard let d = json?.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return Senales() }
        return Senales(campos: (j["campos"] as? NSNumber)?.intValue ?? 0, secretos: (j["secretos"] as? NSNumber)?.intValue ?? 0,
                       pasos: (j["pasos"] as? Bool) ?? false, palabras: (j["palabras"] as? NSNumber)?.intValue ?? 0)
    }
}
