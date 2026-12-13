import Foundation

/// Transición de página (Juan, 12-dic-2026: «mejorar las transiciones entre páginas para que sean fluidas; si hay tiempos de
/// carga, ocultarlos con animación de motion (como el círculo que cubre la pantalla antes de mostrar la siguiente); si la
/// pantalla siguiente es oscura, hacer la transición sobre negro, y si es clara, sobre blanco»).
/// Un solo mecanismo: el Portal nativo (Portal.swift) tapa toda página nueva de la app con el círculo que sale de la roca,
/// relleno de negro o de blanco según la pantalla que viene; se destapa al terminar de cargar. El tono de cada página se
/// aprende de su theme-color (o del fondo del body) la primera vez que carga; una página nunca vista va sobre blanco.
/// Entre apps de Spacio AM, sa-nav (Hub) hace su propio portal y marca la URL con «sa_portal=»: ahí no se tapa dos veces.
/// Lógica pura (sin UIKit): la prueba es Pruebas/Transicion/main.swift.
enum TransicionReglas {
    enum Tono: String { case claro, oscuro }

    /// Luminancia relativa (WCAG) por debajo de este umbral = pantalla oscura.
    static let umbral = 0.3

    /// "#RGB", "#RRGGBB", "#RRGGBBAA", "rgb(r, g, b)", "rgba(r, g, b, a)" → tono; nil si no se entiende o es transparente.
    static func tono(color: String) -> Tono? {
        let t = color.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var r = 0.0, g = 0.0, b = 0.0, a = 1.0
        if t.hasPrefix("#") {
            var h = String(t.dropFirst())
            if h.count == 3 || h.count == 4 { h = h.map { "\($0)\($0)" }.joined() }
            guard h.count == 6 || h.count == 8, let v = UInt64(h, radix: 16) else { return nil }
            let n = h.count == 8 ? v >> 8 : v
            r = Double((n >> 16) & 0xFF); g = Double((n >> 8) & 0xFF); b = Double(n & 0xFF)
            if h.count == 8 { a = Double(v & 0xFF) / 255 }
        } else if t.hasPrefix("rgb"), let i = t.firstIndex(of: "("), let f = t.lastIndex(of: ")"), i < f {
            let partes = t[t.index(after: i)..<f].split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" })
                .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard partes.count == 3 || partes.count == 4 else { return nil }
            r = partes[0]; g = partes[1]; b = partes[2]
            if partes.count == 4 { a = partes[3] }
        } else { return nil }
        guard a > 0, [r, g, b].allSatisfy({ $0 >= 0 && $0 <= 255 }) else { return nil }
        func lin(_ c: Double) -> Double { let s = c / 255; return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        return l < umbral ? .oscuro : .claro
    }

    /// host en minúsculas + la ruta sin «.html» ni «index.html» (así /alma/lista y /alma/lista.html son la misma).
    static func clave(_ u: URL) -> String? {
        guard let s = u.scheme?.lowercased(), s == "http" || s == "https", let h = u.host?.lowercased(), !h.isEmpty else { return nil }
        return h + NavegadorReglas.ruta(u.path)
    }

    /// Lista «clave=tono», lo último al final, sin duplicados; se cortan los más viejos al pasar el tope.
    static func aprender(_ lista: [String], clave: String, tono: Tono, tope: Int = 300) -> [String] {
        var l = lista.filter { !$0.hasPrefix(clave + "=") }
        l.append(clave + "=" + tono.rawValue)
        if l.count > tope { l.removeFirst(l.count - tope) }
        return l
    }

    static func buscar(_ lista: [String], clave: String) -> Tono? {
        guard let e = lista.last(where: { $0.hasPrefix(clave + "=") }) else { return nil }
        return Tono(rawValue: String(e.dropFirst(clave.count + 1)))
    }

    /// El tono de la pantalla siguiente: el inicio, el cielo guardado; si no, lo aprendido; nunca vista, blanco.
    static func destino(clave: String?, aprendidos: [String], esInicio: Bool, cielo: String?) -> Tono {
        if esInicio, let c = cielo, let t = tono(color: c) { return t }
        if let k = clave, let t = buscar(aprendidos, clave: k) { return t }
        return .claro
    }

    /// ¿Se tapa esta navegación? No si no es web, si solo cambia el #fragmento o si sa-nav ya anima (sa_portal=).
    static func tapar(desde: URL?, hacia: URL) -> Bool {
        guard let s = hacia.scheme?.lowercased(), s == "http" || s == "https", hacia.host != nil else { return false }
        if (hacia.fragment ?? "").contains("sa_portal=") { return false }
        if let d = desde, sinFragmento(d) == sinFragmento(hacia), hacia.fragment != nil { return false }
        return true
    }

    private static func sinFragmento(_ u: URL) -> String {
        let s = u.absoluteString
        return s.firstIndex(of: "#").map { String(s[..<$0]) } ?? s
    }
}
