import Foundation

/// Reglas puras de las Sesiones de los 4 (Hub apps-script/sesiones.js; specs/2026-12-12-sesiones-de-los-4).
/// Sin iOS ni WebKit: se prueban solas (Pruebas/Sesiones). Las usan SesionAgente.swift y SesionesVista.swift.
/// Juan, 12-dic-2026: «ni siquiera tengamos que usar Safari, sino que adentro de Alma App tengamos las cuatro pestañas».
///  · Cuatro pestañas de agente, una por cada uno de Los 4, y un solo almacén de sitio para todas (`almacen`): el login se
///    hace una vez y lo usan las cuatro (Juan, 13-dic-2026).
///  · El Hub manda PASOS de una lista cerrada, nunca código: la app solo corre estos (`validar` se niega a lo demás).
///  · Pausa de privacidad: con una contraseña, un código, una tarjeta o un captcha a la vista, de esa pestaña no sale nada
///    al Hub (ni texto, ni elementos, ni captura): solo «te toca» con el motivo y el sitio (`salida`).
///  · Turno de trabajo: un solo aparato corre los pasos (el Hub decide: iPad si está conectado, si no el iPhone); la app
///    le cuenta si está en un paso seguro (`pasoSeguro`).
///  · Bandeja del aparato: lo que se baja cae en una carpeta de la app, compartida por las 4 pestañas (nombres seguros).
///  · La vista: iPad mosaico 2 × 2; iPhone tarjetas tipo selector de apps (Juan, 12-dic-2026).
///  · Un solo lugar para la pestaña viva (`dondeVive`) y la página que recuerda al volver a abrir la app (`paraRecordar`).
///  · Todo paso tiene tope y siempre contesta (`topePaso`, `topeJS`); el latido no depende del paso (`late`, `trabada`) y
///    lo que la página pide sola (alert, confirm, otra ventana, otra app) se resuelve solo y queda dicho (`conPedidos`).
enum SesionesReglas {

    // MARK: - Los 4

    enum Rol: String, CaseIterable, Identifiable {
        case coordinador, buscador, navegador, revisor
        var id: String { rawValue }
        var nombre: String {
            switch self {
            case .coordinador: return "Coordinador"
            case .buscador: return "Buscador"
            case .navegador: return "Navegador"
            case .revisor: return "Revisor"
            }
        }
        /// Sus colores en neón, los mismos del Hub (js/alma-cuatro-colores.js: [centro, luz, borde, punto]; Juan, 16-dic-2026:
        /// «El color del centro del círculo, más intenso, casi neón… El naranja no es naranja: es un peach orange… el blanco:
        /// en su lugar va el amarillo»). colorHex es su punto: peach orange, verde, azul y amarillo (antes blanco, que no se
        /// veía en claro). Hub Decisión 062.
        var colorHex: UInt32 {
            switch self {
            case .coordinador: return 0xFF9A62
            case .buscador: return 0x22DD77
            case .navegador: return 0x3D8BFF
            case .revisor: return 0xFFC800
            }
        }
        /// Su núcleo casi blanco (el centro del tubo de neón; Hub ROLES[0]).
        var nucleoHex: UInt32 {
            switch self {
            case .coordinador: return 0xFFF2EA
            case .buscador: return 0xEDFFF4
            case .navegador: return 0xEEF5FF
            case .revisor: return 0xFFFBE3
            }
        }
        /// Su luz: el tubo de la chispa (el círculo debajo de la estrella y el resplandor cerca del centro; Hub ROLES[1]).
        var luzHex: UInt32 {
            switch self {
            case .coordinador: return 0xFFA675
            case .buscador: return 0x4DF59A
            case .navegador: return 0x5EA4FF
            case .revisor: return 0xFFDD3C
            }
        }
        /// Su halo de siempre en el mismo tono más hondo (el resplandor que lo hace legible en claro; Hub ROLES[2], AlmaCuatroColores.halo).
        var haloHex: UInt32 {
            switch self {
            case .coordinador: return 0xFF7A45
            case .buscador: return 0x0FBF5C
            case .navegador: return 0x1F6BFF
            case .revisor: return 0xEA9600
            }
        }
        /// Su borde en claro: el mismo tono, más saturado y hondo, para que el punto se lea sobre lo claro (3:1 contra la barra
        /// de día del Hub y el blanco; Hub AlmaCuatroColores.claro). Lo usa LosCuatroIsla.punto(claro: true); el oscuro no cambia.
        var claroHex: UInt32 {
            switch self {
            case .coordinador: return 0xD54E00
            case .buscador: return 0x008C40
            case .navegador: return 0x1271FF
            case .revisor: return 0xA87000
            }
        }
        /// El Coordinador reparte (no navega); el Revisor solo mira.
        var pasos: Set<String> {
            switch self {
            case .coordinador: return []
            case .revisor: return SesionesReglas.pasosQueMiran
            default: return SesionesReglas.pasos
            }
        }
    }

    // MARK: - El almacén de las pestañas

    /// El almacén de sitio de las pestañas de agente (el identificador del WKWebsiteDataStore), UNO para todas. Juan, 13-dic-2026:
    /// «Le hago el login de Airbnb, termina una tarea y en la nueva sesión de navegación me lo vuelve a pedir… Que solo se
    /// tenga que hacer login una vez.» Antes cada rol tenía el suyo: si la tarea siguiente la tomaba otro agente, el sitio
    /// pedía entrar de nuevo. Es el UUID que era del Navegador, así los logins que ya había ahí siguen. Nunca es el almacén
    /// de Juan (.default()). No vuelvas a separarlo por rol: Juan tendría que entrar una vez por agente.
    static let almacen = UUID(uuidString: "5E510A04-0003-4C4F-9A11-0000000000A0")!
    /// Los almacenes que tenían el Coordinador, el Buscador y el Revisor antes del 13-dic-2026: sus logins pasan una vez al
    /// único y luego se borran (AlmacenAgentes.unirViejos).
    static let almacenesViejos = ["5E510A04-0001-4C4F-9A11-0000000000C0", "5E510A04-0002-4C4F-9A11-0000000000B0",
                                  "5E510A04-0004-4C4F-9A11-0000000000D0"].compactMap(UUID.init(uuidString:))

    // MARK: - Los pasos (la lista cerrada)

    /// «tarjeta» (Hub Decisión 071): solo el Navegador, con la tarjeta que pone el Hub en la entrega (TarjetaReglas).
    static let pasos: Set<String> = ["abrir", "leer", "tocar", "escribir", "bajar", "esperar", "atras", "enlaces", "descargar", "adjuntar", "bandeja", "tarjeta"]
    static let pasosQueMiran: Set<String> = ["abrir", "leer", "bajar", "esperar", "atras", "enlaces", "bandeja"]
    /// Los que actúan sobre la página (ritmo humano y tope por sitio, como el modo control de las Manos de Alma).
    static let actuan: Set<String> = ["tocar", "escribir", "bajar", "adjuntar"]
    static let textoMax = 500
    static let archivosMax = 20

    /// Una dirección que la pestaña puede abrir: solo https, con sitio, sin usuario ni contraseña adentro.
    static func urlSegura(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 2000, !t.contains(" "), let u = URL(string: t), u.scheme?.lowercased() == "https",
              let h = u.host, h.contains("."), u.user == nil, u.password == nil else { return false }
        return true
    }

    /// nil si el paso se puede correr; si no, por qué no. Es lo único que la app acepta del Hub.
    static func validar(rol: Rol, accion: String, datos: [String: Any]) -> String? {
        guard pasos.contains(accion) else { return "La pestaña no conoce «\(accion)»." }
        guard rol.pasos.contains(accion) else { return rol.pasos.isEmpty ? "El \(rol.nombre) no tiene pestaña." : "La pestaña del \(rol.nombre) solo mira." }
        let texto = { (k: String) -> String in (datos[k] as? String) ?? ((datos[k] as? NSNumber)?.stringValue ?? "") }
        switch accion {
        case "abrir", "descargar":
            if !urlSegura(texto("url")) { return "Solo abro direcciones https completas." }
        case "tocar", "escribir":
            let n = texto("numero")
            if n.isEmpty || n.count > 6 || !n.allSatisfy({ $0.isNumber }) { return "Falta el número del elemento." }
            if accion == "escribir" {
                let t = texto("texto")
                if t.trimmingCharacters(in: .whitespaces).isEmpty || t.count > textoMax { return "El texto va de 1 a \(textoMax) letras." }
                if pareceTarjeta(t) { return "Eso parece una tarjeta: la escribe Juan." }
            }
        case "tarjeta":
            if rol != .navegador { return soloNavegadorPaga }
        case "adjuntar":
            let ids = (datos["archivos"] as? [String]) ?? []
            if ids.isEmpty || ids.count > archivosMax || !ids.allSatisfy(idValido) { return "Faltan los archivos de la bandeja (máximo \(archivosMax))." }
        default: break
        }
        return nil
    }

    /// 13 a 19 cifras que pasan la prueba de Luhn.
    /// Se compila solo en varias pruebas (sin TarjetaReglas): el texto vive aquí y TarjetaReglas lo reusa.
    static let soloNavegadorPaga = "Solo el Navegador paga con la Tarjeta de Alma."
    static func pareceTarjeta(_ s: String) -> Bool {
        let d = s.compactMap { $0.wholeNumberValue }
        guard (13...19).contains(d.count), s.allSatisfy({ $0.isNumber || $0 == " " || $0 == "-" }) else { return false }
        var suma = 0
        for (i, x) in d.reversed().enumerated() { let y = i % 2 == 1 ? x * 2 : x; suma += y > 9 ? y - 9 : y }
        return suma % 10 == 0
    }

    /// Tapa en un texto todo número de tarjeta: 13 a 19 cifras, seguidas o en grupos separados por espacios o guiones, que pasan
    /// Luhn. También si van pegadas a otras cifras («4242 4242 4242 4242 07 29»). Los grupos son de 3 cifras o más: así los días
    /// de un calendario (10 11 12…) no se toman por una tarjeta.
    static func tapar(_ s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"[0-9]+(?:[\s\-]{1,3}[0-9]+)*"#), let grupo = try? NSRegularExpression(pattern: "[0-9]+") else { return s }
        var o = s
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            guard m.range.length >= 13, let r = Range(m.range, in: s) else { continue }
            let tramo = String(s[r])
            let g = grupo.matches(in: tramo, range: NSRange(tramo.startIndex..., in: tramo)).compactMap { Range($0.range, in: tramo) }
            var hecho = "", desde = tramo.startIndex, i = 0
            while i < g.count {
                var n = "", fin: Int?
                for j in i..<g.count {
                    let largo = tramo.distance(from: g[j].lowerBound, to: g[j].upperBound)
                    if j > i || largo < 13 { guard (3...12).contains(largo) else { break } }
                    n += String(tramo[g[j]])
                    if n.count > 19 { break }
                    if n.count >= 13, pareceTarjeta(n) { fin = j }
                }
                guard let f = fin else { i += 1; continue }
                hecho += String(tramo[desde..<g[i].lowerBound]) + "[tarjeta]"
                desde = g[f].upperBound
                i = f + 1
            }
            o.replaceSubrange(Range(m.range, in: o)!, with: hecho + String(tramo[desde...]))
        }
        return o
    }
    /// Lo mismo en todo lo que sale. De una dirección se tapa lo que va después de «?» o «#»: en la ruta, un número largo es
    /// el de un anuncio o un pedido, y sin él el enlace no abre.
    static func taparTodo(_ v: Any, llave: String = "") -> Any {
        if let s = v as? String {
            guard llave == "url", let c = s.firstIndex(where: { $0 == "?" || $0 == "#" }) else { return llave == "url" ? s : tapar(s) }
            return String(s[..<c]) + tapar(String(s[c...]))
        }
        if let l = v as? [Any] { return l.map { taparTodo($0) } }
        if let d = v as? [String: Any] { return d.reduce(into: [String: Any]()) { $0[$1.key] = taparTodo($1.value, llave: $1.key) } }
        return v
    }

    // MARK: - El toque tapado, otra vez (Mejora de navegación, 28-dic-2026)

    /// 16 de 17 errores del día fueron un toque tapado en App Store Connect (su menú todavía se acomodaba). Un toque tapado se
    /// vuelve a intentar UNA vez en el mismo paso, tras `tapadoEsperaS` (la página termina de moverse y se vuelve a centrar): no
    /// cuenta como otro paso ni como reintento. Nunca con un aviso que ya se cerró solo (eso lo lleva AvisosReglas), con un sí
    /// de Juan de por medio (ese sí es para un toque) ni con algo que pide permiso.
    static let tapadoEsperaS: TimeInterval = 0.4
    static let tapadoOtraVezMax = 1
    static func otraVezTapado(_ r: [String: Any], vueltas: Int, conSi: Bool) -> Bool {
        (r["tapado"] as? Bool) == true && r["aviso_cerrado"] == nil && r["necesita_permiso"] == nil && !conSi && vueltas < tapadoOtraVezMax
    }

    // MARK: - Releer en el mismo paso

    /// Un «no» que se arregla leyendo otra vez (Mejora de navegación, 13-dic-2026): el número cambió o el texto no salió. La pestaña
    /// lee la página en el mismo paso y la manda con el error; el agente elige sin otra vuelta. Nunca reintenta el toque.
    static func releer(_ accion: String, _ r: [String: Any]) -> Bool {
        guard (r["ok"] as? Bool) != true, r["necesita_permiso"] == nil, r["te_toca"] == nil, (r["tapado"] as? Bool) != true else { return false }
        let e = (r["error"] as? String) ?? ""
        switch accion {
        case "tocar", "escribir", "adjuntar": return e.hasPrefix("No encuentro ese elemento")
        case "esperar": return e.hasPrefix("Esperé ")
        default: return false
        }
    }

    /// El error con la lectura nueva (texto, elementos, título y dirección), sin pisar lo que ya venía; sigue siendo un «no».
    static func conLectura(_ r: [String: Any], _ l: [String: Any]?) -> [String: Any] {
        guard let l else { return r }
        var o = r; o["ok"] = false
        for k in ["texto", "elementos", "titulo", "url"] where o[k] == nil { if let v = l[k] { o[k] = v } }
        if let e = o["error"] as? String {
            o["error"] = e.replacingOccurrences(of: " Vuelve a leer la página (leer_pagina).", with: "").replacingOccurrences(of: " Vuelve a leer la página.", with: "") + " Ya leí la página otra vez: elige el número de esta lectura."
        }
        return o
    }

    // MARK: - Pausa de privacidad: lo que sale de la pestaña

    /// Lo que se manda al Hub después de un paso. Con pausa (o si la página contestó te_toca), solo el motivo y el sitio.
    /// Nunca valores de campos, cookies ni contraseñas, aunque vinieran en la respuesta.
    static func salida(_ r: [String: Any], pausa: String?, sitio: String) -> [String: Any] {
        if let m = pausa ?? (r["te_toca"] != nil ? (r["motivo"] as? String ?? "clave") : nil) {
            var q: [String: Any] = ["motivo": ["clave", "codigo", "tarjeta", "captcha", "pago", "acceso", "llave", "boton"].contains(m) ? m : "clave", "sitio": sitio]
            if m == "boton", let b = r["que"] as? String, !b.isEmpty { q["que"] = tapar(String(b.prefix(120))) }   // un botón que toca Juan: cuál es
            if (r["a_medias"] as? Bool) == true { q["medias"] = true }   // la tarjeta del teléfono quedó a medias (TarjetaReglas.trasLlenar)
            return ["te_toca": q]
        }
        var o: [String: Any] = [:]
        let permitidas: Set<String> = ["ok", "titulo", "url", "texto", "elementos", "cambio", "error", "necesita_permiso", "que", "fila", "archivo", "archivos", "enlaces"]
        for (k, v) in r where permitidas.contains(k) { o[k] = v }
        // Un «no» sin motivo no sirve a nadie (Juan, 13-dic-2026: «hay una pestaña abierta y no está haciendo nada»): si algo
        // tapa el elemento, sale qué lo tapa y su número; cualquier otro «no» mudo dice al menos que no hubo motivo.
        if (r["tapado"] as? Bool) == true, o["error"] == nil {
            let por = (r["tapado_por"] as? String).map { String($0.prefix(120)) } ?? "un aviso o un banner"
            let num = r["id_tapa"].map { " (su número es \($0))" } ?? ""
            o["ok"] = false
            o["error"] = "Algo tapa ese elemento: " + por + num + ". Si es un aviso o un anuncio, ciérralo tú (toca ese número si es skip, not now, cerrar o una X; no aceptes lo que ofrece) sin preguntarle a Juan, y vuelve a leer."
        } else if (o["ok"] as? Bool) == false, o["error"] == nil, o["necesita_permiso"] == nil {
            o["error"] = "La pestaña no pudo hacerlo y no dijo por qué. Vuelve a leer la página."
        }
        // La página comprueba en el aparato si quedó bien escrito; aquí sale el sí o el no, nunca el valor.
        if (r["confirmado"] as? Bool) == false { o["que"] = (o["que"] as? String ?? "") + " (ojo: el campo no quedó igual a lo que escribí; revísalo)" }
        o = o.reduce(into: [:]) { $0[$1.key] = taparTodo($1.value, llave: $1.key) }
        if let t = o["texto"] as? String, t.count > 1800 { o["texto"] = String(t.prefix(1800)) }
        if let e = o["elementos"] as? [Any], e.count > 60 { o["elementos"] = Array(e.prefix(60)) }
        if let e = o["enlaces"] as? [Any], e.count > 60 { o["enlaces"] = Array(e.prefix(60)) }
        return o
    }

    /// El sitio de una dirección (para «Inicia sesión en …»): sin «www.» y sin la ruta.
    static func sitio(_ url: String) -> String {
        guard let h = URL(string: url)?.host?.lowercased() else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    // MARK: - Turno de trabajo

    enum Aparato: String { case ipad, iphone }
    static func aparato(esPad: Bool) -> Aparato { esPad ? .ipad : .iphone }

    /// Un paso seguro: sin campo enfocado, sin pausa de privacidad, sin un paso corriendo y con la página lista. Solo ahí
    /// el Hub pasa el turno a otro aparato.
    static func pasoSeguro(enfocado: Bool, pausa: Bool, corriendo: Bool, lista: Bool) -> Bool {
        !enfocado && !pausa && !corriendo && lista
    }

    /// Cada cuánto late la app: lo que dice el Hub (3 s con Los 4 activos, 20 s sin ellos), entre 2 y 20 s. Nunca más de
    /// 20 s (Mejora de navegación, 15-dic-2026): el Hub da por inactivo al aparato que no late en 45 s (sesiones.js).
    static let latidoActivo: TimeInterval = 3
    static let latidoQuieto: TimeInterval = 20
    static func cada(_ hub: Double?) -> TimeInterval { min(latidoQuieto, max(2, hub ?? latidoQuieto)) }
    // MARK: - La conexión con el Hub (Juan, 17-dic-2026: «Sin conexión con el Hub» arriba mientras el Buscador seguía
    // trabajando). Un solo latido lento (15 s: el Hub ocupado con su candado o con el tic de Los 4) ya decía «Sin conexión»
    // y esperaba 20 s; el Hub dejaba de verlo latir. Ahora el primer fallo dice «Reconectando…» y reintenta en 3 s; solo
    // desde el segundo seguido dice «Sin conexión con el Hub». Si el Hub contesta que no, se dice lo que contestó.

    enum Conexion: Equatable { case bien, reconectando, sin }
    static func conexion(fallos: Int) -> Conexion { fallos <= 0 ? .bien : fallos == 1 ? .reconectando : .sin }
    /// Cuándo vuelve a latir: el ritmo del Hub si todo bien; tras un fallo, pronto (3 s, 8 s) y después cada 20 s; si el Hub
    /// dijo que no (no es el administrador principal), cada 5 min.
    static func reintento(fallos: Int, negado: Bool, cada: TimeInterval) -> TimeInterval {
        if negado { return 300 }
        switch fallos { case ...0: return cada; case 1: return 3; case 2: return 8; default: return latidoQuieto }
    }
    /// La línea de arriba de Los 4.
    static func textoConexion(_ c: Conexion, trabajando: String, error: String?) -> String {
        if let e = error?.trimmingCharacters(in: .whitespacesAndNewlines), !e.isEmpty { return corto(e) }
        switch c { case .bien: return trabajando.isEmpty ? "…" : trabajando; case .reconectando: return "Reconectando…"; case .sin: return "Sin conexión con el Hub" }
    }

    // MARK: - La Base de Los 4 (Hub cuatrobase.js, Decisión 083): la pantalla intermedia a la que vuelve el agente trabado.

    static let baseHost = "hub.spacioam.com", basePath = "/alma/base-los4.html"
    /// Solo la Base del Hub puede hablarle a la app (almaBase): cualquier otra página que lo intente no hace nada.
    static func esBase(_ u: URL?) -> Bool { u?.scheme == "https" && u?.host == baseHost && u?.path == basePath }
    enum QueBase: String { case seguir, hecha }
    struct AccionBase: Equatable { let que: QueBase; let pedido: String; let parte: String }
    /// Lo que pide la Base: «Seguir» o «Darla por hecha», con su pedido y su parte (ids cortos del Hub, nada más).
    static func accionBase(_ cuerpo: Any?) -> AccionBase? {
        guard let d = cuerpo as? [String: Any], let q = QueBase(rawValue: d["que"] as? String ?? "") else { return nil }
        let id = { (k: String) -> String? in
            let v = d[k] as? String ?? ""
            return v.count <= 40 && v.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) ? v : nil
        }
        guard let pe = id("pedido"), let pa = id("parte") else { return nil }
        return AccionBase(que: q, pedido: pe, parte: pa)
    }
    /// «Reiniciar» en la tarjeta: solo para un agente con pestaña que tiene algo a medias (trabajando, dormido o trabado).
    static func puedeReiniciar(_ rol: Rol, estado: String) -> Bool { !rol.pasos.isEmpty && ["trabajando", "durmiendo", "trabado"].contains(estado) }

    /// La pantalla no se duerme mientras los 4 trabajan en este aparato (Juan, 13-dic-2026: «tengo a los 4 haciendo nada»:
    /// el iPad se bloqueaba solo a los 2 o 3 minutos y, con la app fuera de la pantalla, las pestañas se detienen). Despierta
    /// si una pestaña corre un paso, o si el turno es de este aparato y hay un pedido abierto o el Hub pide el latido rápido
    /// (hubo un paso hace poco). En reposo, o si trabaja el otro aparato, vuelve el bloqueo automático de siempre.
    static func despierta(tuyo: Bool, activos: Bool, corriendo: Bool, cada: TimeInterval) -> Bool {
        corriendo || (tuyo && (activos || cada <= latidoActivo + 1))
    }

    // MARK: - El tope de cada paso y el latido (13-dic-2026: un «tocar» nunca contestó y el aparato dejó de latir)

    /// Un «tocar» en el editor de anuncios nunca contestó y el Hub dejó de ver al aparato hasta que Juan volvió a abrir la
    /// app. La pestaña esperaba sin tope la respuesta del JavaScript de la página (si ese proceso se traba, WKWebView no
    /// contesta nunca), quedaba «ocupada» para siempre y, con la app trabada o fuera de la pantalla, nadie le decía nada
    /// al Hub. Ahora todo paso tiene tope y siempre contesta, con el motivo en palabras simples.
    /// A los cuántos segundos el Hub vuelve a entregar un paso sin respuesta (sesiones.js, SES_ENTREGADO_S_).
    static let entregaHub: TimeInterval = 90
    /// Lo más que se espera una respuesta del JavaScript de la página.
    static let topeJS: TimeInterval = 10
    /// Lo más que dura un paso entero: pasado esto la pestaña contesta «no» con el motivo y queda libre. Todos contestan
    /// antes de que el Hub lo vuelva a entregar, menos «descargar», que lleva su propio tope de 3 minutos.
    static func topePaso(_ accion: String) -> TimeInterval {
        switch accion {
        case "descargar": return 190
        case "adjuntar": return 75
        case "bandeja": return 5
        case "tarjeta": return 80   // caben la hoja «Llenar» (TarjetaTelefonoReglas.topeHoja), Face ID (topeFaceID) y tres respuestas de la página
        default: return 45
        }
    }
    /// Sitio con riesgo de salida (Mejora de navegación, 20-dic-2026; Hub cuatro.js, cuatroRiesgoSalida_): el Hub manda el
    /// «abrir» con esta nota interna. La pestaña le da 60 s de tope (sigue antes de los 90 s en que el Hub lo vuelve a dar) y
    /// SesionAgente pide tiempo a iOS (beginBackgroundTask) mientras corre, para que el paso termine aunque la app salga.
    static let notaRiesgoSalida = "sitio_riesgo_salida"
    static let topeRiesgoSalida: TimeInterval = 60
    static func riesgoSalida(_ nota: String?) -> Bool { nota == notaRiesgoSalida }
    static func topePaso(_ accion: String, riesgoSalida: Bool) -> TimeInterval {
        accion == "abrir" && riesgoSalida ? max(topePaso(accion), topeRiesgoSalida) : topePaso(accion)
    }
    /// Cómo se nombra un paso en un motivo: «tocar 5», «abrir example.com»; nunca el texto escrito ni la dirección entera.
    static func pasoCorto(_ accion: String, datos: [String: Any]) -> String {
        let n = (datos["numero"] as? String) ?? ((datos["numero"] as? NSNumber)?.stringValue ?? "")
        let donde = sitio((datos["url"] as? String) ?? "")
        var o = accion
        if !n.isEmpty { o += " \(n.prefix(6))" }
        if !donde.isEmpty { o += " \(donde)" }
        return o
    }
    static func fraseTope(_ paso: String, segundos: TimeInterval) -> String {
        "La pestaña no terminó «\(paso)» en \(Int(segundos)) s y lo soltó. Puede que sí se haya hecho: lee la página antes de repetirlo."
    }
    static let fraseCambioPestana = "La pestaña cambió mientras empezaba el paso. No hice nada: lee la página y vuelve a intentar."
    static let fraseJSMudo = "La página no contestó en 10 s: su JavaScript está trabado o espera algo. No pude confirmar el resultado. Lee la página; si sigue igual, ábrela de nuevo con abrir."
    static func fraseTrabada(_ paso: String, segundos: TimeInterval) -> String {
        "La app dejó de responder \(Int(segundos)) s mientras hacía «\(paso)» (la pantalla se trabó). Puede que sí se haya hecho. No repitas ese paso en este aparato hasta que Juan cierre y abra la app."
    }
    static func fraseSalio(_ paso: String) -> String {
        "La app salió de la pantalla mientras hacía «\(paso)» (se abrió otra app o alguien cambió de app) y la pestaña se detuvo. Puede que sí se haya hecho: lee la página antes de repetirlo."
    }
    static func fraseCerrada(_ paso: String) -> String {
        "La app se cerró mientras hacía «\(paso)». Puede que sí se haya hecho: abre la página otra vez y léela antes de repetirlo."
    }

    /// Un paso que llega con la pestaña libre se corre; si es el mismo que ya corre (el Hub lo volvió a entregar) se deja
    /// seguir; si es otro, se contesta ya que la pestaña sigue ocupada (antes se tiraba en silencio y el Hub esperaba 90 s).
    enum Entrega: Equatable { case correr, repetida, ocupada }
    static func entrega(id: String, enCurso: String?) -> Entrega {
        guard let c = enCurso else { return .correr }
        return c == id ? .repetida : .ocupada
    }

    /// ¿Late la app? Con la app en la pantalla, aunque tenga encima un aviso del sistema o el centro de control (inactiva):
    /// las pestañas siguen trabajando. En segundo plano no: iOS las detiene.
    enum Vida: Equatable { case activa, inactiva, fondo }
    static func late(_ v: Vida) -> Bool { v != .fondo }
    /// El estado que va en cada latido (Hub sesiones.js, sesLatidoApp_): «activa» en la pantalla (aunque tenga algo del
    /// sistema encima), «al_fondo» en el último latido al irse. Con «al_fondo» más de 20 s el Hub no le da partes nuevas y
    /// pasa su «abrir» al otro aparato; 30 s sin otro latido, la da por no disponible hasta que vuelva.
    static func estado(_ v: Vida) -> String { v == .fondo ? "al_fondo" : "activa" }
    /// Lo que dice cada latido, completo. De la tarjeta de este aparato, solo que hay una que sirve: nunca cuál (Hub Decisión 071).
    static func latido(aparato: String, version: String, seguro: Bool, bandeja: Int, vida: Vida, tarjeta: Bool) -> [String: Any] {
        var b: [String: Any] = ["op": "latido", "aparato": aparato, "version": version, "seguro": seguro, "bandeja": bandeja, "estado": estado(vida)]
        if tarjeta { b["tarjeta_local"] = true }
        return b
    }
    /// ¿Se corre el paso que llegó? Solo con la app al frente (Mejora de navegación, 15-dic-2026: «abrir airbnb.com» fallaba
    /// con «la app salió de la pantalla»). Si no, la app no lo intenta: lo devuelve con no_disponible y el Hub lo reencola
    /// (al otro aparato si es un «abrir»; si no, espera a que esta app vuelva), sin contarlo como error.
    static func alFrente(_ v: Vida) -> Bool { v == .activa }
    static let noDisponible: [String: Any] = ["ok": false, "no_disponible": true]

    /// El vigía del latido corre en otro hilo: cada `vigiaCada` s mira cuánto hace que el hilo de la pantalla dio señal.
    /// Trabada = `trabadaTras` s sin señal con la app en la pantalla. Si el propio vigía llegó tarde (iOS congeló la app
    /// entera, en segundo plano), no cuenta: no es que la pantalla se haya trabado.
    static let vigiaCada: TimeInterval = 2
    static let trabadaTras: TimeInterval = 10
    static func trabada(sinSenal: TimeInterval, vigiaTarde: TimeInterval, enPantalla: Bool) -> Bool {
        enPantalla && vigiaTarde < vigiaCada * 2.5 && sinSenal >= trabadaTras
    }

    // MARK: - Lo que la página pide sola (alert, confirm, prompt, otra ventana, otra app, la cámara)

    /// En la pestaña de un agente nadie mira: lo que la página pide con una ventana del sistema se resuelve solo y de la
    /// forma segura, y el resultado del paso lo dice. Un confirm() o un prompt() SIEMPRE se cancela: un agente nunca acepta
    /// solo algo que puede borrar, enviar o pagar (eso pasa por el permiso de Juan en el Hub).
    enum Pide: Equatable {
        case alerta(String), confirmacion(String), pregunta(String), ventana(String), app(String), camara, archivos, llaveAcceso
    }
    /// Lo que la página pidió en un paso: seis como mucho, y la llave de acceso una sola vez.
    static func sumar(_ p: Pide, a l: [Pide]) -> [Pide] { l.count >= 6 || (p == .llaveAcceso && l.contains(p)) ? l : l + [p] }
    static let pideMax = 160
    /// Lo que contesta la pestaña a un confirm() de la página: siempre que no. No lo cambies a «sí»: lo que borra, envía o
    /// paga pasa por el permiso de Juan en el Hub, nunca por una ventana que nadie ve.
    static let aceptaConfirmacion = false
    /// La cámara o el micrófono se preguntan solo con la pestaña a pantalla completa delante de Juan y sin un paso
    /// corriendo; si no, se niegan en el acto.
    static func preguntaCamara(aLaVista: Bool, corriendo: Bool) -> Bool { aLaVista && !corriendo }
    /// El texto de la página, en una línea y corto (`pideMax`).
    static func corto(_ t: String) -> String {
        let u = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if u.count <= pideMax { return u }
        return String(u.prefix(pideMax - 1)) + "…"
    }
    static func frase(_ p: Pide) -> String {
        switch p {
        case .alerta(let t): return "La página mostró un aviso: «\(corto(t))» (se cerró solo)."
        case .confirmacion(let t): return "La página pidió confirmación: «\(corto(t))». Se canceló: un agente nunca la acepta solo. Si de verdad hace falta, pide permiso a Juan."
        case .pregunta(let t): return "La página pidió escribir algo en una ventana: «\(corto(t))». Se canceló."
        case .ventana(let s):
            let donde = s.isEmpty ? "" : " (\(s))"
            return "La página abrió otra ventana\(donde): se abrió en esta misma pestaña."
        case .app(let e): return "La página quiso abrir otra app (\(corto(e))): no se abrió."
        case .camara: return "La página pidió la cámara o el micrófono: se negó."
        case .archivos: return "La página quiso abrir el selector de archivos del aparato: no se abrió. Los archivos van con adjuntar."
        case .llaveAcceso: return "La página pidió una llave de acceso (passkey): en esta app no funciona. Elige entrar con contraseña; la escribe Juan."
        }
    }
    /// ¿Eso deja sin hacer lo que el paso quería? (la confirmación o la pregunta canceladas)
    static func cancela(_ p: Pide) -> Bool {
        switch p {
        case .confirmacion, .pregunta: return true
        default: return false
        }
    }
    /// El resultado del paso con lo que la página pidió: siempre queda dicho en «cambio»; si el paso actuaba (tocar,
    /// escribir, adjuntar) y la página canceló por una confirmación, el paso sale «no» con ese motivo.
    static func conPedidos(_ r: [String: Any], _ pedidos: [Pide], actua: Bool) -> [String: Any] {
        guard !pedidos.isEmpty else { return r }
        var o = r
        var vistas: [String] = []
        for p in pedidos { let f = frase(p); if !vistas.contains(f) { vistas.append(f) } }
        var partes: [String] = []
        if let antes = o["cambio"] as? String, !antes.isEmpty { partes.append(antes) }
        partes.append(contentsOf: vistas.prefix(3))
        o["cambio"] = String(partes.joined(separator: " ").prefix(400))
        if actua, o["error"] == nil, o["necesita_permiso"] == nil, let c = pedidos.first(where: cancela) {
            o["ok"] = false
            o["error"] = frase(c)
        }
        return o
    }

    // MARK: - Bandeja del aparato

    /// Un archivo por debajo de este tamaño (las fotos de un anuncio caben de sobra).
    static let archivoMax: Int64 = 80 * 1024 * 1024
    /// El nombre en la bandeja: sin carpetas, sin caracteres raros, con su extensión; nunca vacío.
    static func nombreSeguro(_ n: String) -> String {
        let base = (n as NSString).lastPathComponent
        let permitidos = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " ._-()"))
        var t = String(base.unicodeScalars.map { permitidos.contains($0) ? Character($0) : "_" })
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if t.isEmpty { t = "archivo" }
        if t.count > 120 { let ext = (t as NSString).pathExtension; t = String(t.prefix(110)) + (ext.isEmpty ? "" : "." + ext) }
        return t
    }
    /// El id de un archivo de la bandeja (lo que el agente usa con adjuntar).
    static func idValido(_ s: String) -> Bool {
        (4...40).contains(s.count) && s.allSatisfy { ($0.isLetter && $0.isASCII) || $0.isNumber || $0 == "-" }
    }
    static func idArchivo(n: Int, nombre: String) -> String {
        let limpio = nombreSeguro(nombre).lowercased().filter { ($0.isLetter && $0.isASCII) || $0.isNumber }.prefix(16)
        return "b\(n)-" + (limpio.isEmpty ? "archivo" : String(limpio))
    }
    /// El tipo de un archivo por su extensión (para armarlo en la página con DataTransfer).
    static func tipo(_ nombre: String) -> String {
        switch (nombre as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "heic": return "image/heic"
        case "webp": return "image/webp"
        case "gif": return "image/gif"
        case "pdf": return "application/pdf"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "zip": return "application/zip"
        default: return "application/octet-stream"
        }
    }

    // MARK: - La vista (Juan, 12-dic-2026)

    enum Disposicion: Equatable { case mosaico, tarjetas }
    /// iPad: las cuatro a la vez (mosaico 2 × 2). iPhone: tarjetas que se recorren de lado como el selector de apps.
    static func disposicion(esPad: Bool) -> Disposicion { esPad ? .mosaico : .tarjetas }
    /// Cuántas cosas del historial se ven por agente.
    static let historialMax = 5
    static func historial(_ h: [String]) -> [String] { Array(h.prefix(historialMax)) }

    // MARK: - La historia de cada agente (Juan, 13-dic-2026: «debería estar en forma cronológica, debería verse muy claro
    //   cuál fue la última que se está procesando… o si necesita alguna acción… no queda claro cuál es el primero y cuál
    //   es el último»). Arriba una sola fila «Ahora»; debajo «Lo que hizo», del más nuevo al más viejo, cada paso con su
    //   hora de reloj (12 h, hora del aparato) y el primero con la marca «Último». Nada de numerar 1-5.
    //   Las mismas palabras en Los 4 del Hub (alma/los4.html, ahoraDe y lineaDeTiempo): si cambias una, cambia la otra.

    /// Lo que pasa ahora con el agente: una sola cosa, en este orden (lo que necesita a Juan va primero).
    enum Ahora: Equatable { case permiso, teToca, trabaja, libre }
    struct FilaAhora: Equatable { let tipo: Ahora; let texto: String }
    static let tituloHistoria = "Lo que hizo"
    static let marcaUltimo = "Último"
    static let sinHistoria = "Todavía no hizo nada."
    /// pide: lo que pide permiso (d["pide"]["que"]); pausa: el aviso de «te toca» (d["pausa"]["aviso"] o la frase local);
    /// paso: lo que hace ahora (d["paso"]); trabajando: estado «trabajando» o un paso corriendo; ultimo: la hora (ms) del
    /// último paso, para «Libre · no necesita nada de ti · último paso a las …» (o «Trabajando paso a paso» si fue hace poco).
    /// Un paso hace menos de esto (s) = sigue trabajando aunque el estado diga libre: Claude o un agente van paso a paso y
    /// entre paso y paso la pestaña queda «libre» (Juan, 13-dic-2026: un aviso de Airbnb abierto y la fila decía «Libre»;
    /// «¿qué espera de mí el navegador? No entiendo»).
    static let pasoReciente: Double = 180
    /// Lo que se dice cuando nada es de Juan: que no tiene que hacer nada.
    static let nadaDeTi = "no necesita nada de ti"
    static func ahora(pide: String?, pausa: String?, paso: String, trabajando: Bool, ultimo: Double?, zona: TimeZone = .current,
                      ahoraMs: Double = Date().timeIntervalSince1970 * 1000) -> FilaAhora {
        func limpio(_ s: String?) -> String? {
            guard var t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            while t.hasSuffix(".") { t.removeLast() }
            return t.isEmpty ? nil : t
        }
        if let p = pide { return FilaAhora(tipo: .permiso, texto: limpio(p).map { "Necesita tu sí: " + $0 } ?? "Necesita tu sí") }
        if let t = pausa { return FilaAhora(tipo: .teToca, texto: limpio(t).map { "Te toca a ti: " + $0 } ?? "Te toca a ti") }
        if trabajando { return FilaAhora(tipo: .trabaja, texto: "Ahora: " + (limpio(paso) ?? "trabajando")) }
        if let u = ultimo, u > 0, ahoraMs - u >= 0, ahoraMs - u < pasoReciente * 1000 {
            return FilaAhora(tipo: .trabaja, texto: "Trabajando paso a paso · " + nadaDeTi + " · último paso a las " + hora12(u, zona: zona))
        }
        if let u = ultimo, u > 0 { return FilaAhora(tipo: .libre, texto: "Libre · " + nadaDeTi + " · último paso a las " + hora12(u, zona: zona)) }
        return FilaAhora(tipo: .libre, texto: "Libre · todavía sin pasos")
    }

    /// Un paso de «Lo que hizo»: su hora de reloj, qué hizo y si es el último (el de más arriba).
    struct PasoHecho: Equatable { let hora: String; let texto: String; let esUltimo: Bool }
    /// Del más nuevo (arriba) al más viejo (abajo), hasta `historialMax`, aunque el Hub los mande en otro orden; los que
    /// llegan sin hora quedan abajo, en el orden en que llegaron. ts en milisegundos (como lo manda sesiones.js).
    static func lineaDeTiempo(_ hist: [(ts: Double, que: String)], zona: TimeZone = .current) -> [PasoHecho] {
        var buenos: [(i: Int, ts: Double, que: String)] = []
        for (i, h) in hist.enumerated() {
            let t = h.que.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { buenos.append((i: i, ts: h.ts.isFinite ? h.ts : 0, que: t)) }
        }
        buenos.sort { a, b in a.ts != b.ts ? a.ts > b.ts : a.i < b.i }
        var out: [PasoHecho] = []
        for (k, h) in buenos.prefix(historialMax).enumerated() {
            out.append(PasoHecho(hora: h.ts > 0 ? hora12(h.ts, zona: zona) : "", texto: h.que, esUltimo: k == 0))
        }
        return out
    }
    /// Lo que llega del Hub (d["hist"]) en la forma de `lineaDeTiempo`.
    static func hist(_ d: Any?) -> [(ts: Double, que: String)] {
        ((d as? [[String: Any]]) ?? []).map { x in
            let ts = (x["ts"] as? NSNumber)?.doubleValue ?? Double(x["ts"] as? String ?? "") ?? 0
            return (ts: ts, que: x["que"] as? String ?? "")
        }
    }
    /// La hora de reloj en 12 horas, como SAHora.texto del Hub: «10:32 a. m.» (sin cero adelante, espacio que no se corta).
    static func hora12(_ ms: Double, zona: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zona
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        let h = c.hour ?? 0, m = c.minute ?? 0
        let nb = "\u{00A0}"
        return "\(h % 12 == 0 ? 12 : h % 12):" + (m < 10 ? "0" : "") + "\(m)" + nb + (h < 12 ? "a." + nb + "m." : "p." + nb + "m.")
    }
    /// Al deslizar hacia arriba una tarjeta abierta (pantalla completa) se minimiza: más de 120 puntos o un tirón rápido.
    static func minimiza(arrastre dy: Double, velocidad v: Double) -> Bool { dy < -120 || v < -800 }
    // MARK: - Dónde vive la pestaña (Juan, 13-dic-2026: «la abro y sale en blanco… no me deja ingresar»)

    /// Un WKWebView vive en una sola vista a la vez. Antes, la tarjeta y la pantalla completa se lo quitaban en cada
    /// actualización de SwiftUI y se lo quedaba la última en actualizarse (la tarjeta que se iba): la pantalla completa salía
    /// en blanco y no había nada que tocar. Ahora cada lugar se pide con su nombre y solo ese contenedor lo recibe.
    enum Lugar: String, CaseIterable { case tarjeta, completa, aviso }
    /// A qué contenedor va la pestaña: el pedido si está en pantalla; si no, la tarjeta si está; si no, ninguno (el garaje,
    /// detrás de todo en la ventana de la app, para que siga dibujándose y la miniatura del aviso salga viva).
    static func dondeVive(pedido: Lugar, hay: Set<Lugar>) -> Lugar? {
        if hay.contains(pedido) { return pedido }
        return hay.contains(.tarjeta) ? .tarjeta : nil
    }
    /// La pantalla de trabajo de la pestaña (13-dic-2026: en la tarjeta del mosaico la página medía muy poco de alto y la
    /// barra fija de abajo del sitio quedaba encima de los botones de arriba: el toque salía «tapado»). La página siempre
    /// se dibuja en una pantalla de tamaño real, como mínimo la de un teléfono; en la tarjeta
    /// se ve en miniatura (misma proporción), nunca recortada ni apretada. A pantalla completa y en «Te toca a ti» la usa Juan y
    /// en el garaje ocupa la ventana: ahí va a su tamaño, sin escala. Un contenedor sin tamaño todavía: el mínimo.
    static let trabajoAncho = 390.0, trabajoAlto = 640.0
    struct Marco: Equatable { let ancho: Double; let alto: Double; let escala: Double }
    static func marco(ancho: Double, alto: Double, lugar: Lugar?) -> Marco {
        guard ancho >= 1, alto >= 1 else { return Marco(ancho: trabajoAncho, alto: trabajoAlto, escala: 1) }
        guard lugar == .tarjeta else { return Marco(ancho: ancho, alto: alto, escala: 1) }
        let e = min(1, ancho / trabajoAncho, alto / trabajoAlto)
        return Marco(ancho: (ancho / e).rounded(), alto: (alto / e).rounded(), escala: e)
    }
    /// La versión que va en el latido: «1.4 (812)», con el número de compilación, corta (el Hub guarda 20 letras).
    static func version(_ v: String?, compilacion: String?) -> String {
        let a = (v ?? "").trimmingCharacters(in: .whitespaces), b = (compilacion ?? "").trimmingCharacters(in: .whitespaces)
        return String((b.isEmpty ? a : a + " (" + b + ")").prefix(20))
    }
    /// La página que la pestaña recuerda para volver a abrirla si la app se cerró (una actualización de TestFlight): solo
    /// https, sin la parte de después de «?» ni «#» (ahí pueden ir códigos de un inicio de sesión). nil = no se recuerda.
    static func paraRecordar(_ url: String?) -> String? {
        guard let s = url, urlSegura(s), var c = URLComponents(string: s.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        c.query = nil; c.fragment = nil
        guard let r = c.string, urlSegura(r) else { return nil }
        return r
    }

    /// Lo que dice la pastilla de estado de cada uno.
    static func estado(_ e: String, espera: String, pausa: Bool) -> String {
        if pausa { return "Te toca a ti" }
        switch e {
        case "trabajando": return "Trabajando"
        case "durmiendo":
            switch espera {
            case "pagina": return "En su pestaña"
            case "aprobacion": return "Espera tu sí"
            case "pago": return "Aprobar pago"
            case "persona": return "Te espera"
            default: return "Descansando"
            }
        case "trabado": return "Trabado"
        case "terminado": return "Terminó"
        case "apagado": return "Se apagó"   // la hora se acabó a medias (Hub #1800): nunca «Libre» con trabajo a medio hacer
        default: return "Libre"
        }
    }
}
