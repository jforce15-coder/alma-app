import Foundation

/// Qué carga la app cuando iOS mata el proceso de la página (Juan, 6-dic-2026: abrió una conversación desde el menú del Hub,
/// la página se recargó sola y segundos después WebKit mostró «A problem repeatedly occurred on …/?conv=…»).
/// La causa: la app volvía a cargar a ciegas la misma página pesada (la raíz del Hub, ~1,2 MB) y iOS la volvía a matar,
/// una y otra vez, hasta que WebKit se rendía. Lógica pura, sin iOS: se prueba sola en Pruebas/ProcesoMuerto.
///   · Nunca se recarga a ciegas la raíz del Hub ni una página que ya murió hace menos de `ventana` segundos: se va a la
///     vista liviana (inicio.html, con la misma conversación si la traía).
///   · La vista liviana lleva `muerto=1&desde=<ruta>` para que la caja negra del Hub anote «proceso_muerto» (la página que
///     murió ya no puede escribir). La ruta va sin ids ni datos: solo el camino, con los tramos largos como «:id».
enum ProcesoMuertoReglas {
    /// Si la misma página muere dos veces en este tiempo, no se vuelve a cargar.
    static let ventana: TimeInterval = 90
    static let inicio = "https://hub.spacioam.com/alma/inicio.html"

    enum Que: Equatable {
        case recargar
        case cargar(URL)
    }

    /// La última muerte: qué página (la dirección completa, solo para compararla) y cuándo.
    struct Muerte: Equatable {
        var url: String
        var t: TimeInterval
    }

    /// La raíz del Hub es la pesada: con una conversación abierta, iOS la mata en el iPhone.
    static func pesada(_ url: URL) -> Bool {
        guard (url.host ?? "").lowercased() == "hub.spacioam.com" else { return false }
        let p = camino(url)
        return p.isEmpty || p == "/" || p == "/index.html"
    }

    /// El camino tal cual (URL.path le quita la barra final; aquí se queda, como en el navegador).
    static func camino(_ url: URL) -> String {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.path ?? url.path
    }

    /// El id de la conversación que traía la dirección (?conv=), solo si es un id limpio.
    static func conv(_ url: URL) -> String? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let v = c.queryItems?.first(where: { $0.name == "conv" })?.value else { return nil }
        let ok = !v.isEmpty && v.count <= 80 && v.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
        return ok ? v : nil
    }

    /// La ruta sin datos para la caja negra: sin ? ni #, y cada tramo con un id se vuelve «:id» (igual que js/sa-sesion.js).
    static func ruta(_ url: URL?) -> String {
        guard let url = url else { return "" }
        let p = camino(url)
        let tramos = p.split(separator: "/", omittingEmptySubsequences: false).map { t -> String in
            let s = String(t)
            let digitos = s.range(of: "[0-9]{4,}", options: .regularExpression) != nil
            let largo = s.range(of: "[A-Za-z0-9_-]{20,}", options: .regularExpression) != nil
            return digitos || largo ? ":id" : s
        }
        let r = (url.host ?? "").replacingOccurrences(of: ".spacioam.com", with: "") + (p.isEmpty ? "/" : tramos.joined(separator: "/"))
        return String(r.prefix(80))
    }

    /// La vista liviana: inicio.html con la conversación (si la traía) y la marca para la caja negra.
    static func liviana(desde url: URL?, conConv: Bool = true) -> URL {
        var c = URLComponents(string: inicio)!
        var q: [URLQueryItem] = []
        if conConv, let url = url, let id = conv(url) { q.append(URLQueryItem(name: "conv", value: id)) }
        q.append(URLQueryItem(name: "muerto", value: "1"))
        let r = ruta(url)
        if !r.isEmpty { q.append(URLQueryItem(name: "desde", value: r)) }
        c.queryItems = q
        return c.url!
    }

    /// ¿Es ya la vista liviana? (para no darle la conversación otra vez si también murió ahí).
    static func esLiviana(_ url: URL) -> Bool {
        (url.host ?? "").lowercased() == "hub.spacioam.com" && camino(url) == "/alma/inicio.html"
    }

    /// La misma página, sin las marcas que pone esta regla (si no, la segunda muerte no se reconocería).
    static func clave(_ url: URL) -> String {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        let q = (c.queryItems ?? []).filter { $0.name != "muerto" && $0.name != "desde" }
        c.queryItems = q.isEmpty ? nil : q
        c.fragment = nil
        return c.url?.absoluteString ?? url.absoluteString
    }

    /// Qué hacer cuando murió `url`. `antes` es la muerte anterior (o nada). Devuelve también la muerte a guardar.
    static func decidir(murio url: URL?, antes: Muerte?, ahora: TimeInterval) -> (que: Que, guardar: Muerte?) {
        guard let url = url else { return (.cargar(liviana(desde: nil)), nil) }
        let k = clave(url)
        let repetida = antes.map { $0.url == k && ahora - $0.t >= 0 && ahora - $0.t < ventana } ?? false
        let guardar = Muerte(url: k, t: ahora)
        if esLiviana(url) {
            // La vista liviana también murió: una vez se recarga; dos veces seguidas, al inicio limpio, sin la conversación.
            return repetida ? (.cargar(liviana(desde: url, conConv: false)), guardar) : (.recargar, guardar)
        }
        if repetida || pesada(url) { return (.cargar(liviana(desde: url)), guardar) }
        return (.recargar, guardar)
    }
}
