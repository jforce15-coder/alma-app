import Foundation

/// Find by ALMA, la app aparte del navegador (Juan, 17-dic-2026: «Vamos a poner Find by ALMA»; 20-dic-2026, eligió
/// «A · Funcionalidad primero»: gratis, sin anuncios, y se mide el uso; Hub specs/2026-12-17-alma-navegador; Decisión 065).
/// Sin iOS ni WebKit: se prueba sola (Pruebas/Find). La usan FindNavegador.swift y FindVista.swift.
///
/// Es el mismo motor que el Navegador de Alma: WebKit y las reglas del Núcleo común (NavegadorReglas, PestanasReglas,
/// SitioSeguroReglas). Lo que cambia aquí: no hay pestaña de Alma (todas son de navegar y todas se cierran), no hay Los 4,
/// ni voz, ni sesión con el Hub. Lo que Apple rechaza en un navegador por defecto (Apple Salud, Bluetooth siempre, ubicación
/// siempre, la galería completa) no está: por eso es una app aparte.
enum FindReglas {
    static let nombre = "Find by ALMA"
    static let bundle = "com.spacioam.findbyalma"
    /// El buscador de siempre (el mismo del Navegador de Alma). Camino A: ninguno nos paga por búsqueda.
    static let buscador = "https://www.google.com/search"

    // MARK: - La barra

    /// Lo que se escribe en la barra: una dirección (con o sin https://) o una búsqueda. Igual que Navegador.abrir(texto:).
    static func destino(_ texto: String) -> URL? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let u = URL(string: t), let s = u.scheme?.lowercased(), s == "http" || s == "https", u.host != nil { return u }
        if !t.contains(" "), t.contains("."), !t.hasPrefix("."), !t.hasSuffix("."), let u = URL(string: "https://" + t), u.host != nil { return u }
        var c = URLComponents(string: buscador)!
        c.queryItems = [URLQueryItem(name: "q", value: t)]
        return c.url
    }

    /// ¿Lo escrito fue una búsqueda (y no una dirección)? Es uno de los 4 números.
    static func esBusqueda(_ texto: String) -> Bool {
        guard let u = destino(texto) else { return false }
        return u.absoluteString.hasPrefix(buscador + "?")
    }

    /// Lo que se ve en la barra cuando no se escribe: el sitio, sin www (como Safari).
    static func enBarra(_ url: String) -> String {
        NavegadorReglas.sitioPestana(url)
    }

    // MARK: - Un enlace que llega (navegador por defecto)

    /// Un enlace web que llega de otra app: va directo a su dirección, sin cambiarla, en una pestaña nueva. Aquí no hay
    /// pestaña de Alma: una página de Spacio AM también va en una pestaña nueva. Lo que no es web, nada.
    static func entrante(_ u: URL) -> URL? {
        switch PestanasReglas.entrante(u) {
        case .enAlma(let x)?, .nueva(let x)?: return x
        case nil: return nil
        }
    }

    // MARK: - Pestañas (todas de navegar)

    /// Cuántas caben: las mismas que en el Navegador de Alma (cada una es una página viva).
    static let tope = NavegadorReglas.pestanasTope

    /// Al deslizar la barra: PestanasReglas, con la cuenta de Find (sin pestaña de Alma, la 0 también es de navegar). Más
    /// allá de la última entra una nueva si cabe; antes de la primera, nada.
    static func alSoltar(actual: Int, cuantas: Int, dx: Double, velocidad: Double, ancho: Double) -> PestanasReglas.Soltar {
        PestanasReglas.alSoltar(actual: actual, cuantas: cuantas, dx: dx, velocidad: velocidad, ancho: ancho, deNavegarTope: tope - 1)
    }
    static func vecina(actual: Int, cuantas: Int, dx: Double) -> PestanasReglas.Soltar {
        PestanasReglas.vecina(actual: actual, cuantas: cuantas, dx: dx, deNavegarTope: tope - 1)
    }

    /// Al cerrar la pestaña i de `cuantas`: a cuál se pasa, contando ya sin la cerrada. La de la derecha; si era la última, la
    /// de la izquierda; si era la única, nil (se abre una en blanco: Find nunca se queda sin pestaña).
    static func alCerrar(_ i: Int, cuantas: Int) -> Int? {
        guard cuantas > 1, i >= 0, i < cuantas else { return nil }
        return i + 1 < cuantas ? i : i - 1
    }

    /// Una tarjeta de la cuadrícula se cierra deslizándola a la izquierda (como en el Navegador de Alma), y aquí también la
    /// primera: no hay pestaña de Alma que cuidar.
    static func cierraDeslizando(indice: Int, dx: Double, velocidad: Double, ancho: Double) -> Bool {
        indice >= 0 && PestanasReglas.cierraDeslizando(indice: indice + 1, dx: dx, velocidad: velocidad, ancho: ancho)
    }

    /// Lo que se guarda para la próxima vez: solo páginas web de verdad, como mucho `tope`, y sin lo que va después del ? o
    /// del # (ahí viajan códigos de un solo uso, de inicio de sesión o de cambiar la contraseña: no se quedan en el teléfono).
    static func paraGuardar(_ urls: [String]) -> [String] {
        Array(urls.filter(NavegadorReglas.seGuarda).compactMap(sinParametros).prefix(tope))
    }

    static func sinParametros(_ url: String) -> String? {
        guard var c = URLComponents(string: url) else { return nil }
        c.query = nil
        c.fragment = nil
        return c.string
    }

    // MARK: - Lo que la página lanza

    /// ¿La página puede llevar la pestaña entera (el marco principal) a esta dirección? Solo a http, https o la página en
    /// blanco: una data:, blob:, file: o javascript: no tiene sitio que juzgar y saltaría el aviso de sitio no seguro.
    static func principalPermitido(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "http"?, "https"?: return true
        case "about"?: return url.absoluteString.lowercased() == "about:blank"
        default: return false
        }
    }

    /// ¿Se abre otra app (llamar, Mensajes, WhatsApp, el mapa, cualquier otra)? En Find, solo si la persona tocó el enlace:
    /// una página no la saca sola a otra app, ni con un texto ya escrito (más estricto que dentro de Alma).
    static func abreApp(esquema: String, tocado: Bool) -> Bool {
        tocado && NavegadorReglas.abreApp(esquema: esquema, tocado: true)
    }

    // MARK: - Los 4 números (camino A: medir desde el día uno)

    /// Lo que se cuenta, solo en este teléfono, para la revisión de los 6 meses (o los 20 000 activos al mes): si se usó este
    /// mes, búsquedas por día, si está como navegador por defecto y tareas de Los 4 hechas aquí. Sin direcciones, sin lo que
    /// se buscó, sin páginas: solo cuentas. Todavía no sale del teléfono.
    struct Medidas: Codable, Equatable {
        /// Los días (aaaa-mm-dd) en que se abrió, los últimos 31.
        var dias: [String] = []
        /// Búsquedas por día (aaaa-mm-dd → cuántas), los últimos 31 días.
        var busquedas: [String: Int] = [:]
        /// Lo último que dijo iOS: ¿es el navegador por defecto? nil = iOS no lo dice (antes de iOS 18.2).
        var porDefecto: Bool?
        /// Tareas de Los 4 hechas en Find by ALMA. Hoy siempre 0: Los 4 todavía no trabajan en la app aparte.
        var tareasLos4 = 0
    }

    static let diasQueSeGuardan = 31

    static func dia(_ fecha: Date, zona: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zona
        let c = cal.dateComponents([.year, .month, .day], from: fecha)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Se abrió hoy.
    static func abrio(_ m: Medidas, hoy: String) -> Medidas {
        var n = m
        if !n.dias.contains(hoy) { n.dias.append(hoy) }
        return recortar(n, hoy: hoy)
    }

    /// Se buscó algo hoy.
    static func busco(_ m: Medidas, hoy: String) -> Medidas {
        var n = abrio(m, hoy: hoy)
        n.busquedas[hoy, default: 0] += 1
        return n
    }

    /// Se queda lo de los últimos `diasQueSeGuardan` días (las fechas aaaa-mm-dd se comparan como texto).
    static func recortar(_ m: Medidas, hoy: String) -> Medidas {
        guard let desde = restar(dias: diasQueSeGuardan - 1, a: hoy) else { return m }
        var n = m
        n.dias = n.dias.filter { $0 >= desde && $0 <= hoy }.sorted()
        n.busquedas = n.busquedas.filter { $0.key >= desde && $0.key <= hoy }
        return n
    }

    /// ¿Se usó en los últimos 30 días? (cuenta como usuario activo al mes).
    static func activoEnElMes(_ m: Medidas, hoy: String) -> Bool {
        guard let desde = restar(dias: 29, a: hoy) else { return false }
        return m.dias.contains { $0 >= desde && $0 <= hoy }
    }

    /// Búsquedas por día, en los días en que se usó (últimos 30). Sin días, 0.
    static func busquedasPorDia(_ m: Medidas, hoy: String) -> Double {
        guard let desde = restar(dias: 29, a: hoy) else { return 0 }
        let usados = m.dias.filter { $0 >= desde && $0 <= hoy }
        guard !usados.isEmpty else { return 0 }
        let total = m.busquedas.filter { $0.key >= desde && $0.key <= hoy }.values.reduce(0, +)
        return Double(total) / Double(usados.count)
    }

    private static func restar(dias: Int, a hoy: String) -> String? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: hoy) else { return nil }
        return f.string(from: d.addingTimeInterval(-Double(dias) * 86_400))
    }
}
