import Foundation

/// La guía de una página (Juan, 31-dic-2026: «tenía que regresar al homepage para ver qué era lo que me estaban pidiendo»): al
/// tocar «Conseguir la llave» en Ajustes, el Hub le dice a la app qué hay que buscar en esa página (pideClaro_), y la app lo
/// muestra arriba de ella, lo lleva a la página justa si primero tuvo que entrar y lo señala un momento.
/// Lógica pura: Pruebas/Instruccion. La vista: Alma/GuiaPagina.swift.
enum GuiaPaginaReglas {
    struct Guia: Equatable {
        /// La página donde está lo que hace falta (https).
        var url: String
        /// «Copia «App ID»», su nombre tal como sale en la página y dónde está, cómo es y qué no tocar.
        var que: String
        var nombre: String
        var detalle: String
        var desde: Date
    }
    /// Lo que se queda puesta si Juan no toca «Listo».
    static let dura: TimeInterval = 900
    /// Veces que se busca en la página lo que hay que señalar (tarda en dibujarse), y cada cuánto.
    static let intentos = 6
    static let cada: TimeInterval = 1.5

    /// ¿Lo manda el inicio de Alma? El origen exacto (https, hub.spacioam.com, su puerto de siempre), la página y no un marco adentro.
    static func deAlma(esquema: String, sitio: String, puerto: Int, principal: Bool, enInicio: Bool) -> Bool {
        esquema.lowercased() == "https" && sitio.lowercased() == "hub.spacioam.com" && (puerto == 0 || puerto == 443) && principal && enInicio
    }
    /// Después de entrar: si ya está en la página de la guía, llegó, y desde ahí se mueve él solo. Si cayó en otra parte, se le
    /// lleva una vez. `pidio`: si la entrada sigue pendiente. `lleva`: la dirección que hay que abrir, o nil.
    static func tras(pidio: Bool, _ x: EntrarReglas.Ahora, meta: String?, guia: String) -> (pidio: Bool, lleva: String?) {
        guard pidio else { return (false, nil) }
        if !x.delicada, !EntrarReglas.pareceEntrada(x.url), EntrarReglas.mismaPagina(guia, x.url) { return (false, nil) }
        switch EntrarReglas.trasEntrar(pidio: true, x, meta: meta) {
        case .espera: return (true, nil)
        case .suelta: return (false, nil)
        case .lleva(let u): return (false, u)
        }
    }

    /// Lo que mandó la página del Hub; nil si algo falta o no es una dirección https.
    static func guia(_ d: [String: Any], ahora: Date) -> Guia? {
        let t = { (k: String, n: Int) -> String in String((d[k] as? String ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(n)) }
        let g = Guia(url: t("url", 300), que: t("que", 80), nombre: t("nombre", 60), detalle: t("detalle", 700), desde: ahora)
        return EntrarReglas.familia(g.url).isEmpty || g.que.isEmpty || g.nombre.isEmpty ? nil : g
    }
    /// ¿Se ve en esta página? Solo en el sitio donde está lo que hace falta.
    static func seVe(_ g: Guia?, en url: String, ahora: Date) -> Bool {
        guard let g, ahora.timeIntervalSince(g.desde) < dura else { return false }
        return EntrarReglas.familia(url) == EntrarReglas.familia(g.url)
    }
}
