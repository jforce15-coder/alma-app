import Foundation

/// La Sala de Alma en la app (Juan, 15-dic-2026: «que se vea en pantalla completa»). En el iPhone ningún navegador deja poner
/// una página a pantalla completa; en la app sí: la pantalla Sala (SalaVista.swift) carga la Sala del Hub sin barras ni hora.
/// Hub: sala/index.html y la Decisión 061 (docs/decisiones/061-nunca-dos-islas.md del Hub).
///   · Entra por alma://sala?s=abc-defg-hij, por alma://abrir?u=<enlace de la sala> (Compartir de iOS) o cuando una página de la
///     app va a https://hub.spacioam.com/sala/… (Alma, un enlace o el control «Sala» del Centro de control).
///   · El código de la sala se limpia igual que en la página (minúsculas, letras, números y guiones, hasta 40); sin código abre
///     una sala nueva, como la web. Con rol=control abre el control del iPad.
///   · Solo hub.spacioam.com por https: la cámara y el micrófono se conceden solo a esa página (el marco principal), nunca a
///     otro sitio ni al marco de Canva.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Sala. La usan AlmaApp.swift (.onOpenURL), Navegador.swift y SalaVista.swift.
enum SalaReglas {
    /// El único dominio de la Sala (el mismo del Hub).
    static let dominio = "hub.spacioam.com"
    /// La ruta de la Sala en el Hub.
    static let ruta = "/sala/"
    /// Lo que la app agrega al agente del navegador de la pantalla Sala: la página así sabe que está en la app (no hay barras
    /// ni hora; «Salir» cierra la pantalla).
    static let agente = "AlmaSala"
    /// El nombre del mensaje que la página le manda a la app (window.webkit.messageHandlers.sala).
    static let mensajes = "sala"

    /// El código limpio de la sala, o nil si no hay (como en sala/index.html).
    static func codigo(_ s: String?) -> String? {
        let permitido = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
        var c = String((s ?? "").lowercased().filter { permitido.contains($0) })
        while c.hasPrefix("-") { c.removeFirst() }
        while c.hasSuffix("-") { c.removeLast() }
        c = String(c.prefix(40))
        while c.hasSuffix("-") { c.removeLast() }
        return c.isEmpty ? nil : c
    }

    /// La dirección de la Sala del Hub: con su sala (y el rol de control, si se pide) o una sala nueva.
    static func direccion(codigo s: String?, control: Bool = false) -> URL {
        var c = URLComponents()
        c.scheme = "https"
        c.host = dominio
        c.path = ruta
        var q: [URLQueryItem] = []
        if let s = codigo(s) {
            q.append(URLQueryItem(name: "s", value: s))
            if control { q.append(URLQueryItem(name: "rol", value: "control")) }
        }
        c.queryItems = q.isEmpty ? nil : q
        return c.url!
    }

    /// ¿Es una página de la Sala del Hub? (https, hub.spacioam.com, /sala o /sala/…; sin usuario ni otro puerto)
    static func esSala(_ u: URL) -> Bool {
        guard u.scheme?.lowercased() == "https",
              let c = URLComponents(url: u, resolvingAgainstBaseURL: false),
              c.host?.lowercased() == dominio, c.user == nil, c.password == nil,
              c.port == nil || c.port == 443 else { return false }
        let p = c.percentEncodedPath
        return p == "/sala" || p == ruta || p == ruta + "index.html"
    }

    /// La Sala que abre un enlace, o nil si el enlace no es de la Sala:
    ///   alma://sala[?s=…][&rol=control] · alma://abrir?u=<enlace de la sala> · https://hub.spacioam.com/sala/?s=…
    /// Siempre se arma de nuevo con el dominio fijo: queda solo el código y el rol.
    static func desdeEnlace(_ u: URL) -> URL? {
        let esquema = u.scheme?.lowercased() ?? ""
        let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func valor(_ n: String) -> String? { items.first(where: { $0.name == n })?.value }
        if esquema == "alma" {
            switch u.host?.lowercased() {
            case "sala":
                return direccion(codigo: valor("s"), control: valor("rol") == "control")
            case "abrir":
                guard let t = valor("u") ?? valor("url"), let d = URL(string: t.trimmingCharacters(in: .whitespacesAndNewlines)), d.scheme?.lowercased() == "https" else { return nil }
                return desdeEnlace(d)
            default:
                return nil
            }
        }
        guard esSala(u) else { return nil }
        return direccion(codigo: valor("s"), control: valor("rol") == "control")
    }

    /// ¿Se le dan la cámara y el micrófono? Solo a la Sala del Hub por https y en el marco principal (no a Canva ni a otro sitio).
    static func concedeMedios(protocolo: String, host: String, principal: Bool) -> Bool {
        principal && protocolo.lowercased() == "https" && host.lowercased() == dominio
    }

    /// Lo que hace la pantalla Sala con una navegación del marco principal: se queda si es la Sala; si no, la abre fuera
    /// (Safari u otra app) y la pantalla sigue en la Sala. Los marcos de adentro (Canva) siempre siguen.
    enum Paso: Equatable { case sigue, fuera }
    static func navegacion(_ u: URL?, principal: Bool) -> Paso {
        guard principal, let u else { return .sigue }
        let e = u.scheme?.lowercased() ?? ""
        if e == "about" || e == "blob" || e == "data" { return .sigue }
        return esSala(u) ? .sigue : .fuera
    }

    /// Lo que la página manda por «sala»: «salir» cierra la pantalla; «fase» dice si está en la entrada (se ve el botón
    /// de cerrar de la app) o ya en la llamada (no se ve nada de la app).
    enum Mensaje: Equatable { case salir, entrada, enLlamada, otro }
    static func mensaje(_ cuerpo: Any) -> Mensaje {
        guard let d = cuerpo as? [String: Any], let que = d["que"] as? String else { return .otro }
        if que == "salir" { return .salir }
        if que == "fase" { return (d["fase"] as? String) == "sala" ? .enLlamada : .entrada }
        return .otro
    }
}
