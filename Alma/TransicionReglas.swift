import Foundation

/// Transición de página (Juan, 12-dic-2026: «mejorar las transiciones entre páginas para que sean fluidas; si hay tiempos de
/// carga, ocultarlos con animación de motion (como el círculo que cubre la pantalla antes de mostrar la siguiente); si la
/// pantalla siguiente es oscura, hacer la transición sobre negro, y si es clara, sobre blanco»).
/// Entre páginas ya no hay círculo (Juan, 24-dic-2026: «aparece y se pone toda la pantalla con la intro de la pantalla de
/// inicio… da la impresión que hay algún glitch»). El Portal (Portal.swift) solo tapa la carga del inicio en la pestaña de
/// Alma: abrir la app y volver al inicio. En todo lo demás la página anterior sigue a la vista hasta que la nueva pinta: en la
/// misma vista lo hace WebKit; en una vista nueva (salir del inicio, pestaña nueva o dormida), una imagen quieta (la previa).
/// El tono de cada página se aprende de su theme-color (o del fondo del body) al cargar.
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

    /// ¿Se tapa esta navegación con el círculo a pantalla completa? Solo hacia el inicio y en la pestaña de Alma. No si no es
    /// web, si solo cambia el #fragmento o si sa-nav ya anima (sa_portal=).
    static func tapar(desde: URL?, hacia: URL, esInicio: Bool, pestanaAlma: Bool) -> Bool {
        guard esInicio, pestanaAlma else { return false }
        guard let s = hacia.scheme?.lowercased(), s == "http" || s == "https", hacia.host != nil else { return false }
        if (hacia.fragment ?? "").contains("sa_portal=") { return false }
        if let d = desde, sinFragmento(d) == sinFragmento(hacia), hacia.fragment != nil { return false }
        return true
    }

    // MARK: - La previa: lo que se ve en una vista nueva mientras su página no pinta

    enum Previa: Equatable {
        /// La miniatura de la pestaña que despierta (la misma que entra al deslizar la barra).
        case suya
        /// Deslizando la barra, sin miniatura: la tarjeta con su nombre, que ya llegó a su lugar, se queda.
        case tarjeta
        /// La página de donde se viene.
        case anterior
    }
    /// nil: la vista ya tiene su página, no hace falta nada encima.
    /// Si la abrió la página (no Juan), tampoco: su imagen quedaría bajo el nombre de otro sitio. Se espera sobre el fondo liso.
    /// Del inicio al navegador, nunca la foto del inicio: el botón «Navegación» parecía no hacer nada mientras la página cargaba
    /// (Juan, 24-dic-2026). Se abre en el acto: su miniatura, o el fondo liso con la isla, la barra y la línea de carga.
    static func previa(yaPinto: Bool, deslizando: Bool, conMiniatura: Bool, laAbrioLaPagina: Bool = false, desdeInicio: Bool = false) -> Previa? {
        if yaPinto || laAbrioLaPagina { return nil }
        return conMiniatura ? .suya : deslizando ? .tarjeta : desdeInicio ? nil : .anterior
    }

    enum Senal: Equatable {
        /// La página nueva empezó a llegar, pero todavía no dibuja.
        case entro
        /// Ya dibujó (o pasó pintaMaximo desde que entró).
        case pinto
        /// Dejó de cargar: falló, se canceló o era una descarga. Si ya había entrado, manda pinto.
        case paro(entro: Bool)
        /// No se pudo preguntar si dibujó (otra dirección en camino vuelve a preguntar).
        case sinRespuesta(cargando: Bool)
        /// Se pasó a otra pestaña o a otra vista.
        case seFue
    }
    static func previaSeVa(_ s: Senal) -> Bool {
        switch s {
        case .entro: return false
        case .pinto, .seFue: return true
        case .paro(let entro): return !entro
        case .sinRespuesta(let cargando): return !cargando
        }
    }

    /// Ya entró y no dibuja nada (una página vacía): la previa no espera más que esto (s).
    static let pintaMaximo = 3.0
    /// Relojes del aparato, por si la página se traba o se recarga sola y nunca contesta (s): desde que se puso la previa, y
    /// desde que la página entró. Gana el que llegue primero.
    static let previaMaximo = 8.0, entroMaximo = pintaMaximo + 0.5
    /// Contesta cuando la página ya dibujó algo y ese cuadro salió a la pantalla (callAsyncJavaScript).
    static let jsPinto = """
    await new Promise(function (ok) {
      setTimeout(ok, tope);
      function ya() { requestAnimationFrame(function () { requestAnimationFrame(ok); }); }
      function dibujo(l) { return l.some(function (e) { return e.name === 'first-contentful-paint'; }); }
      if (dibujo(performance.getEntriesByType('paint'))) { ya(); return; }
      new PerformanceObserver(function (l, o) { if (dibujo(l.getEntries())) { o.disconnect(); ya(); } }).observe({ type: 'paint', buffered: true });
    });
    return true;
    """

    private static func sinFragmento(_ u: URL) -> String {
        let s = u.absoluteString
        return s.firstIndex(of: "#").map { String(s[..<$0]) } ?? s
    }
}
