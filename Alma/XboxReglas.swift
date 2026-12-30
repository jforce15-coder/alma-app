import Foundation

/// XBOX EN ENTRETENIMIENTO (Juan, 17-dic-2026: «nos tiene que aparecer un bento box donde aparezca Xbox Play, pero ya
/// debería de venir con el user script instalado y a la corrección de la nueva URL corregida para que solo al ingresar ya
/// se pueda utilizar»). El cuadro Xbox de la pantalla Entretenimiento (Hub js/alma-tablero.js) abre XboxVista.swift: el
/// sitio de Xbox Cloud Gaming a pantalla completa (PaginaCompleta, la del Núcleo común) con el user script Better xCloud
/// ya puesto. Lógica pura, sin iOS: Pruebas/Xbox.
///   · La nueva URL: Xbox estrenó su sitio nuevo en play.xbox.com y Better xCloud solo funciona en el de siempre,
///     www.xbox.com/<idioma>/play (con su @match). El iPad de Juan estaba en play.xbox.com y por eso «Better Cloud» no cargaba
///     (Hub, 15-dic-2026). La corrección: la pantalla entra siempre por www.xbox.com/es-ES/play y, si Xbox la manda a
///     play.xbox.com, la regresa a la misma página del sitio de siempre (corregida) por la puerta con que el mismo Xbox deja la
///     vista previa (salida). Medido el 24-dic-2026: en cada entrada Xbox sortea a qué sitio manda (cerca de la mitad) y, si
///     el nuevo alcanzó a cargar, deja una marca y ya manda siempre ahí; la salida borra la marca y vuelve a sortear. Por eso
///     se insiste hasta vueltasTope veces (24 de 24 entradas quedaron en 6 o menos) y después la pantalla dice cómo salir a
///     mano. Las páginas con que Xbox sale de la vista previa y entra a la cuenta (depaso) nunca se cortan: cortarlas era lo
///     que no dejaba salir (Juan: «no me deja salir de esa versión»).
///   · El user script: Better xCloud (de redphx, licencia MIT) se baja de su fuente oficial (la última versión publicada en
///     GitHub) y se guarda en el aparato tal cual, con su aviso de licencia: esa versión queda fija hasta que Juan toca
///     «Buscar versión nueva». No se copia al repo ni se cambia. Antes de usarlo se revisa su cabecera (cabecera, valida) y
///     solo corre en las direcciones de su @match (envolver): nunca en otra página. La página no tiene puente con la app.
///   · Nunca se guardan ni se piden contraseñas: Juan entra él mismo a su cuenta de Microsoft en la página.
enum XboxReglas {
    /// El idioma y la región del sitio de Xbox (Juan juega desde España).
    static let idioma = "es-ES"
    /// Donde entra la pantalla: el sitio de siempre, el que conoce Better xCloud.
    static var inicio: URL { URL(string: "https://www.xbox.com/\(idioma)/play")! }
    /// La fuente oficial del user script (la única dirección de la que se baja).
    static let fuente = URL(string: "https://github.com/redphx/better-xcloud/releases/latest/download/better-xcloud.user.js")!
    /// Lo más que puede pesar el script (bytes): uno más grande no es el de verdad.
    static let pesoTope = 4_000_000
    /// El sitio nuevo de Xbox (la nueva URL).
    static let sitioNuevo = "play.xbox.com"
    /// La puerta de Xbox para dejar la vista previa y volver al sitio de siempre (la que usa el «opt-out» de Better xCloud).
    static func salida(a vuelta: URL) -> URL {
        let v = vuelta.absoluteString.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? ""
        return URL(string: "https://\(sitioNuevo)/migration/clear?returnUrl=\(v)")!
    }
    /// Las páginas del sitio nuevo que solo van de paso: salir de la vista previa y entrar a la cuenta.
    static let depaso = ["migration", "auth"]
    /// Cuántas veces se regresa a Xbox al sitio de siempre en ventanaVueltas segundos antes de dejarlo en el nuevo.
    static let vueltasTope = 8
    static let ventanaVueltas: TimeInterval = 40
    /// Lo que dice la pantalla cuando Xbox insiste en el sitio nuevo.
    static let insiste = "Xbox insiste en su sitio nuevo y ahí Better xCloud no funciona. Entra a tu cuenta, toca tu perfil y elige «Salir de la vista previa»."
    /// Los dominios que se quedan en la pantalla (Xbox y el inicio de sesión de Microsoft); lo demás se abre en Safari.
    static let dominios = ["xbox.com", "xboxlive.com", "live.com", "microsoft.com", "microsoftonline.com", "msauth.net", "msftauth.net", "live.net", "gamepass.com"]

    // MARK: - La cabecera del user script

    struct Cabecera: Equatable {
        var nombre = ""
        var version = ""
        var licencia = ""
        var matches: [String] = []
    }

    /// La cabecera «// ==UserScript== … // ==/UserScript==» del script, o nil si no la tiene.
    static func cabecera(_ texto: String) -> Cabecera? {
        guard let a = texto.range(of: "// ==UserScript=="), let b = texto.range(of: "// ==/UserScript==", range: a.upperBound..<texto.endIndex) else { return nil }
        var c = Cabecera()
        for linea in texto[a.upperBound..<b.lowerBound].split(whereSeparator: \.isNewline) {
            var l = linea.trimmingCharacters(in: .whitespaces)
            guard l.hasPrefix("//") else { continue }
            l = String(l.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            guard l.hasPrefix("@") else { continue }
            let partes = l.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            let clave = String(partes[0]), valor = partes.count > 1 ? partes[1].trimmingCharacters(in: .whitespaces) : ""
            switch clave {
            case "@name": if c.nombre.isEmpty { c.nombre = valor }
            case "@version": c.version = valor
            case "@license": c.licencia = valor
            case "@match": if !valor.isEmpty { c.matches.append(valor) }
            default: break
            }
        }
        return c
    }

    /// ¿Es Better xCloud de verdad? Su nombre, su versión y al menos un @match en xbox.com.
    static func valida(_ c: Cabecera?) -> Bool {
        guard let c else { return false }
        return c.nombre.lowercased().contains("better xcloud") && !c.version.isEmpty && c.matches.contains { $0.contains("xbox.com") }
    }

    /// ¿Se puede usar este texto como el script? Pesa lo normal y su cabecera es la de Better xCloud.
    static func usable(_ texto: String) -> Bool {
        texto.utf8.count <= pesoTope && valida(cabecera(texto))
    }

    // MARK: - Dónde corre (@match)

    /// Un @match («https://www.xbox.com/*/play*») como expresión regular sobre la dirección completa: * es cualquier cosa.
    static func patron(_ match: String) -> String {
        "^" + match.split(separator: "*", omittingEmptySubsequences: false).map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: ".*") + "$"
    }

    /// ¿La dirección está en alguno de los @match? (lo mismo que revisa la página con envolver)
    static func coincide(_ url: URL, matches: [String]) -> Bool {
        let s = url.absoluteString
        return matches.contains { m in
            (try? NSRegularExpression(pattern: patron(m)))?.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
        }
    }

    /// El script listo para la página: dentro de una función que primero mira si la dirección está en sus @match (si no,
    /// no hace nada). El script va tal cual, con su aviso de licencia.
    static func envolver(_ script: String, matches: [String]) -> String {
        let lista = (try? JSONSerialization.data(withJSONObject: matches.map(patron))).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return "(function(){var unsafeWindow=window;var P=" + lista + ";var u=location.href;"
            + "if(!P.some(function(p){try{return new RegExp(p).test(u)}catch(e){return false}}))return;\n"
            + script + "\n})();"
    }

    // MARK: - Un nombre por control

    /// El iPad da a todos los controles iguales el mismo nombre (gamepad.id) y Better xCloud guarda sus ajustes por ese nombre:
    /// cambiar los botones de uno los cambiaba en todos. Con esto cada control se llama «Control N · <su nombre>». Es un script
    /// aparte que corre antes: el de Better xCloud no se toca. Si la página no deja cambiar el nombre, todo queda como antes.
    /// OJO: N es el lugar en que se conectó (index + 1), no el aparato: la página no da nada propio de cada uno. Si se
    /// conectan en otro orden, los ajustes van con el número.
    static let nombrarControles = """
    try{var d=Object.getOwnPropertyDescriptor(Gamepad.prototype,"id");
    if(d&&d.get&&!d.get.deAlma){var suNombre=d.get;
    d.get=function(){return "Control "+(this.index+1)+" · "+suNombre.call(this)};
    d.get.deAlma=true;Object.defineProperty(Gamepad.prototype,"id",d)}}catch(e){}
    """

    // MARK: - La nueva URL

    /// La misma página en el sitio de siempre, si la dirección es del sitio nuevo (play.xbox.com); si no, nil.
    /// Un juego (/products/<id>/<nombre> o /<idioma>/play/games/<nombre>/<id>) va a /<idioma>/play/games/<nombre>/<id>; lo
    /// demás, al inicio de Xbox.
    static func corregida(_ url: URL) -> URL? {
        guard url.host?.lowercased() == sitioNuevo else { return nil }
        let p = url.path.split(separator: "/").map(String.init)
        if let primera = p.first?.lowercased(), depaso.contains(primera) { return nil }
        var juego: (nombre: String, id: String)?
        if p.count >= 3, p[0] == "products" { juego = (p[2], p[1]) }
        else if let g = p.firstIndex(of: "games"), p.count >= g + 3 { juego = (p[g + 1], p[g + 2]) }
        if let juego {
            let id = juego.id.filter { $0.isLetter || $0.isNumber }, nombre = juego.nombre.filter { $0.isLetter || $0.isNumber || $0 == "-" }
            if !id.isEmpty, !nombre.isEmpty, let u = URL(string: "https://www.xbox.com/\(idioma)/play/games/\(nombre)/\(id)") { return u }
        }
        return inicio
    }

    /// ¿Está en el sitio de siempre? (donde Better xCloud funciona)
    static func enCasa(_ url: URL) -> Bool {
        url.host?.lowercased() == "www.xbox.com" && url.path.split(separator: "/").contains("play")
    }

    /// Qué hacer con una navegación de la pantalla.
    enum Paso: Equatable {
        case sigue
        /// la nueva URL corregida: se abre esta en su lugar
        case ir(URL)
        /// fuera de Xbox y de Microsoft: en Safari
        case fuera
        /// no se abre (lo que no es web)
        case nada
    }

    /// vueltas: cuándo se regresó a Xbox al sitio de siempre (las recientes cuentan para no pelear sin fin).
    static func paso(_ url: URL?, principal: Bool, vueltas: [Date], ahora: Date) -> Paso {
        guard let url, let esquema = url.scheme?.lowercased() else { return .nada }
        if esquema == "about" || esquema == "blob" || esquema == "data" { return .sigue }
        guard esquema == "https" else { return principal ? .nada : .sigue }
        guard principal else { return .sigue }   // los marcos de adentro (el inicio de sesión, el juego) son de Xbox
        if let otra = corregida(url) {
            let recientes = vueltas.filter { ahora.timeIntervalSince($0) < ventanaVueltas }.count
            return recientes < vueltasTope ? .ir(salida(a: otra)) : .sigue
        }
        let host = url.host?.lowercased() ?? ""
        return dominios.contains { host == $0 || host.hasSuffix("." + $0) } ? .sigue : .fuera
    }

    /// ¿Xbox insiste en el sitio nuevo? (ya se dieron las vueltas y la pantalla está ahí): la pantalla muestra «insiste».
    static func insistio(_ url: URL?, vueltas: [Date], ahora: Date) -> Bool {
        guard let url, corregida(url) != nil else { return false }
        return vueltas.filter { ahora.timeIntervalSince($0) < ventanaVueltas }.count >= vueltasTope
    }
}
