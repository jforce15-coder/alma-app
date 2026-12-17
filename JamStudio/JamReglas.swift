import Foundation

/// Jam Studio como App aparte (Juan, 16-dic-2026: «Sí, empieza con Jam Studio como primera app aparte»; Hub: Decisión 065).
/// Jam Studio es una página del Hub (alma/musica-estudio.html) que vive dentro de Alma y, con esta Cáscara, también es una app
/// que se instala sola: el target JamStudio abre ESA página a pantalla completa (PaginaCompleta.swift, la misma de la Sala).
///   · Solo esa dirección: https://hub.spacioam.com/alma/musica-estudio.html. Ninguna otra página se abre aquí, ni dentro ni
///     fuera (ni Safari).
///   · Solo sus recursos: lo que la página carga pasa por una lista (contenido). Entra lo estático de Jam Studio en el Hub y
///     sus letras; no entra nada más de la red. Lo que es de Alma no se carga nunca: la sesión compartida (sa-sesion.js), el
///     menú y la roca (sa-nav.js) y las Actividades en vivo (alma-actividad.js). Sin Apps Script: aquí no hay sesión, roles,
///     llaves ni datos del negocio, y lo que no entra no se puede fugar.
///   · El micrófono, solo para la página de Jam Studio (el marco principal, por https). La cámara, nunca.
///   · La página sabe que está en su app aparte por el agente del navegador («JamStudioApp») y no muestra lo de Alma.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Jam. La usa JamStudio/JamStudioApp.swift.
enum JamReglas {
    /// El equipo de Apple y el identificador propio de la app aparte (los mismos de project.yml). No es hijo del de Alma
    /// (com.spacioam.alma): una app aparte no es una extensión ni un App Clip.
    static let equipo = "P873UDT96V"
    static let bundle = "com.spacioam.jamstudio"
    /// El nombre bajo el ícono.
    static let nombre = "Jam Studio"

    // MARK: - El ícono que rota

    /// El ícono (Juan, 16-dic-2026, prueba «Jam Studio › Nombre e ícono»): A · blanco y negro, la roca y las notas en ámbar.
    /// Del músico dijo «me gustan todas… las pondría en rotación»: el ícono cambia de instrumento cada semana, en este orden.
    /// iOS deja cambiar el ícono desde la app (setAlternateIconName) y avisa con su mensajito cada vez; por eso es una vez por
    /// semana y nunca más seguido. Cada instrumento tiene su juego de ícono en JamStudio/Assets.xcassets (nombre en `icono`).
    enum Instrumento: String, CaseIterable {
        case trompeta, saxofon, piano

        /// El juego de íconos del catálogo. La trompeta es el ícono principal (AppIcon): nil = volver al principal.
        var icono: String? {
            switch self {
            case .trompeta: return nil
            case .saxofon: return "AppIconSaxofon"
            case .piano: return "AppIconPiano"
            }
        }
    }

    /// Los íconos alternos que lleva la app (project.yml: ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES, en este orden).
    static var iconosAlternos: [String] { Instrumento.allCases.compactMap(\.icono) }

    /// El lunes desde el que se cuentan las semanas (14-dic-2026, 00:00 UTC: la semana en que Juan eligió; empieza la trompeta). Fijo: la rotación no depende de cuándo se instaló.
    static let inicioRotacion = Date(timeIntervalSince1970: 1_797_206_400)
    static let semana: TimeInterval = 7 * 24 * 3600

    /// El instrumento de la semana de `fecha`: uno por semana, en orden, y los tres se repiten. Antes del inicio, la trompeta.
    static func instrumento(en fecha: Date) -> Instrumento {
        let t = fecha.timeIntervalSince(inicioRotacion)
        guard t >= 0, t.isFinite else { return .trompeta }
        let n = Int(t / semana)
        let todos = Instrumento.allCases
        return todos[n % todos.count]
    }

    /// ¿Hay que cambiar el ícono? Solo si el de la semana no es el que ya tiene (`actual`: alternateIconName; nil = principal).
    static func cambiaIcono(actual: String?, en fecha: Date) -> String?? {
        let quiere = instrumento(en: fecha).icono
        return quiere == actual ? nil : .some(quiere)
    }

    /// El único dominio y la única página.
    static let dominio = "hub.spacioam.com"
    static let ruta = "/alma/musica-estudio.html"
    /// Lo que la Cáscara agrega al agente del navegador: la página así sabe que está en su app aparte.
    static let agente = "JamStudioApp"

    /// La dirección que abre la Cáscara. Siempre la misma: no se arma con nada de afuera.
    static var pagina: URL {
        var c = URLComponents()
        c.scheme = "https"
        c.host = dominio
        c.path = ruta
        return c.url!
    }

    /// ¿Es la página de Jam Studio del Hub? (https, hub.spacioam.com, esa ruta exacta; sin usuario, sin otro puerto y sin
    /// parámetros)
    static func esJam(_ u: URL) -> Bool {
        guard u.scheme?.lowercased() == "https",
              let c = URLComponents(url: u, resolvingAgainstBaseURL: false),
              c.host?.lowercased() == dominio, c.user == nil, c.password == nil,
              c.port == nil || c.port == 443 else { return false }
        return c.percentEncodedPath == ruta && (c.percentEncodedQuery ?? "").isEmpty
    }

    /// Lo que hace la Cáscara con una navegación: se queda si es la página de Jam Studio; lo demás no se abre (ni aquí ni en
    /// Safari). Una página vacía (about:) sigue: así se suelta el micrófono al cerrar.
    enum Paso: Equatable { case sigue, nada }
    static func navegacion(_ u: URL?, principal: Bool) -> Paso {
        guard let u else { return .nada }
        if u.scheme?.lowercased() == "about" { return .sigue }
        return principal && esJam(u) ? .sigue : .nada
    }

    /// Lo que una página puede pedir: el micrófono, la cámara o los dos.
    enum Medio: Equatable { case microfono, camara, ambos }
    /// ¿Se le da el micrófono? Solo a la página de Jam Studio del Hub, por https, en el marco principal, y solo el micrófono
    /// (la cámara, sola o junto con él, nunca).
    static func concedeMicrofono(protocolo: String, host: String, principal: Bool, medio: Medio) -> Bool {
        principal && medio == .microfono && protocolo.lowercased() == "https" && host.lowercased() == dominio
    }

    // MARK: - Sus recursos (reglas de contenido de WebKit)

    /// Una regla: a qué direcciones toca (una expresión de las que acepta WebKit: sin «|», sin llaves) y si las deja pasar.
    struct Regla: Equatable {
        let filtro: String
        let deja: Bool
    }

    /// El nombre con que WebKit guarda la lista (si cambian las reglas, sube el número).
    static let contenidoID = "jam-studio-1"

    /// La lista, en orden: gana la última regla que toca a la dirección. Primero nada de la red; después lo estático de Jam
    /// Studio en el Hub y sus letras; al final, lo que es de Alma, que no se carga nunca en la app aparte.
    /// La página se revisa del otro lado con esta misma lista: Hub, .github/jam-aparte.js (CONTENIDO). Si cambias una,
    /// cambia la otra en su repo: un archivo que la página cargue y esta lista no deje pasar no llega a la app aparte.
    static let contenido: [Regla] = [
        Regla(filtro: "^https?://", deja: false),
        Regla(filtro: "^wss?://", deja: false),
        Regla(filtro: "^https://hub\\.spacioam\\.com/alma/musica-estudio\\.html", deja: true),
        Regla(filtro: "^https://hub\\.spacioam\\.com/js/", deja: true),
        Regla(filtro: "^https://hub\\.spacioam\\.com/ds/", deja: true),
        Regla(filtro: "^https://hub\\.spacioam\\.com/assets/", deja: true),
        Regla(filtro: "^https://fonts\\.googleapis\\.com/css2\\?", deja: true),
        Regla(filtro: "^https://fonts\\.gstatic\\.com/s/", deja: true),
        Regla(filtro: "^https://hub\\.spacioam\\.com/js/sa-sesion\\.js", deja: false),
        Regla(filtro: "^https://hub\\.spacioam\\.com/js/sa-nav\\.js", deja: false),
        Regla(filtro: "^https://hub\\.spacioam\\.com/js/alma-actividad\\.js", deja: false)
    ]

    /// La lista como la pide WebKit (WKContentRuleList): «block» no deja pasar; «ignore-previous-rules» deja pasar lo que una
    /// regla de antes cerró.
    static var contenidoJSON: String {
        let reglas = contenido.map { r in
            "{\"trigger\":{\"url-filter\":\"" + r.filtro.replacingOccurrences(of: "\\", with: "\\\\")
                + "\"},\"action\":{\"type\":\"" + (r.deja ? "ignore-previous-rules" : "block") + "\"}}"
        }
        return "[" + reglas.joined(separator: ",") + "]"
    }

    /// ¿La página puede cargar esto? Lo mismo que hará WebKit con la lista (para probarlo aquí): gana la última regla que
    /// toca a la dirección; lo que no va por la red (blob:, data:, about:) no pasa por la lista. Sin esquema no es una dirección.
    static func cargaRecurso(_ direccion: String) -> Bool {
        guard let u = URL(string: direccion)?.standardized, u.scheme != nil else { return false }
        let s = u.absoluteString
        var deja = true
        for r in contenido where s.range(of: r.filtro, options: [.regularExpression, .caseInsensitive]) != nil { deja = r.deja }
        return deja
    }
}
