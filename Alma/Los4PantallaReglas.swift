import Foundation

/// La pantalla de Los 4 (Juan, 17-dic-2026): las reglas sin pantalla. La usan Los4MapaVista y SesionesVista; las prueba
/// Pruebas/Los4Pantalla (testflight.yml, «Probar la pantalla de Los 4»).
///   · El aviso de arriba: «me aparece esta notificación de que necesita mi autorización para pagar. No me dice ni de qué
///     proceso estamos hablando. Y cuando hago tap en ese botón, me lleva a ningún lado». Causa: la vista del Hub manda
///     `compra: null` a los que no pagan y JSONSerialization lo vuelve NSNull, que no es nil: los cuatro «pedían pagar» y el
///     primero era el Coordinador, que no tiene pestaña. Ahora una compra es solo un diccionario, el aviso dice el trámite,
///     el monto y el sitio, y su destino es siempre una pestaña que existe (aviso, destinoPago).
///   · Las miniaturas: «deberían haber miniaturas como screenshots del website. Si no está en uso algún navegador… quitar
///     el cuadro». Cada pestaña guarda la foto de sus últimas páginas (sumarFoto); sin fotos no se dibuja ningún cuadro.
///   · La barra de direcciones y la voz dentro de una pestaña: «el usuario humano debería poder escribir en la barra de URL
///     y navegar él… un botón de navegación por voz… no quiero que lo compres en esta tienda, quiero que te metas a esta
///     otra» (direccion, voz). Hub glosario: «Navegar a mano» y «Corrección de Juan».
enum Los4PantallaReglas {
    static let conPestana: [String] = ["buscador", "navegador", "revisor"]
    static let roles: [String] = ["coordinador"] + conPestana

    private static func s(_ x: Any?) -> String { (x as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    static func sinPunto(_ t: String) -> String {
        var x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        while x.hasSuffix(".") { x.removeLast() }
        return x
    }
    static func agente(_ v: [String: Any], _ rol: String) -> [String: Any]? {
        ((v["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol }
    }

    // MARK: - El pago

    struct Pago: Equatable { var que: String; var sitio: String; var monto: String; var tarjeta: Bool }

    /// La compra que espera un agente: solo si el Hub la manda como diccionario con qué se paga. `compra: null` llega como
    /// NSNull y NO es una compra (ese era el error: los cuatro «pedían pagar» a la vez).
    static func pago(_ a: [String: Any]?) -> Pago? {
        guard let c = a?["compra"] as? [String: Any] else { return nil }
        let que = sinPunto(s(c["que"]))
        guard !que.isEmpty else { return nil }
        return Pago(que: que, sitio: s(c["sitio"]), monto: monto(c["monto"], moneda: s(c["moneda"])), tarjeta: (c["tarjeta"] as? Bool) == true)
    }
    /// «US$ 14», «GTQ 120.50»; "" sin monto.
    static func monto(_ x: Any?, moneda: String) -> String {
        let m = (x as? NSNumber)?.doubleValue ?? (x as? Double) ?? (x as? Int).map(Double.init) ?? Double(x as? String ?? "") ?? 0
        guard m > 0 else { return "" }
        let cifra = m == m.rounded() ? String(Int(m)) : String(format: "%.2f", m)
        return (moneda.isEmpty || moneda == "USD" ? "US$" : moneda) + " " + cifra
    }
    /// «Lámpara · US$ 14 · en tienda.com» (lo mismo que pagoDetalle de js/alma-cuatro-mapa.js del Hub).
    static func detallePago(_ p: Pago) -> String {
        [p.que, p.monto, p.sitio.isEmpty ? "" : "en " + p.sitio].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    /// La pestaña donde se paga: la del agente si tiene; si no, la que está en ese sitio; si no, la del Navegador (el único
    /// que llega a pagar, Hub Decisión 071). Nunca el Coordinador, que no navega.
    static func destinoPago(_ v: [String: Any], rol: String, sitio: String) -> String {
        if conPestana.contains(rol) { return rol }
        if !sitio.isEmpty, let r = conPestana.first(where: { s(agente(v, $0)?["sitio"]) == sitio }) { return r }
        return "navegador"
    }

    // MARK: - El aviso de arriba

    enum Tipo: Int, Equatable { case pago = 0, permiso, teToca, trabado }
    struct Aviso: Equatable {
        var rol: String
        var tipo: Tipo
        /// «Necesita tu sí para pagar», «Necesita tu sí», «Te toca a ti», «Se trabó».
        var titulo: String
        /// El trámite y lo demás que hace falta saber («Lámpara · US$ 14 · en tienda.com»).
        var detalle: String
        /// La pestaña (o la pantalla del Coordinador) que abre el botón. Nunca vacío.
        var destino: String
        var pago: Pago?
        /// El mismo aviso (para «Después»: no vuelve a salir hasta que cambie).
        var clave: String { rol + "|" + String(tipo.rawValue) + "|" + detalle }
        /// El botón: dice adónde lleva.
        var boton: String { destino == "coordinador" ? "Ver al Coordinador" : "Abrir su pestaña" }
    }

    /// El trámite en curso (lo que Juan pidió), para dar contexto cuando el agente no lo dice.
    static func tramite(_ v: [String: Any]) -> String { sinPunto(s((v["mapa"] as? [String: Any])?["objetivo"])) }

    /// Lo que necesita un agente de Juan, o nil. Sin trámite no hay aviso de pago.
    static func aviso(_ v: [String: Any], rol: String) -> Aviso? {
        guard let a = agente(v, rol) else { return nil }
        let estado = s(a["estado"]), espera = s(a["espera"]), paso = sinPunto(s(a["paso"]))
        if let p = pago(a) {
            return Aviso(rol: rol, tipo: .pago, titulo: "Necesita tu sí para pagar", detalle: detallePago(p),
                         destino: destinoPago(v, rol: rol, sitio: p.sitio), pago: p)
        }
        if let p = a["pide"] as? [String: Any] {
            let q = sinPunto(s(p["que"])), an = s(p["anuncio"])
            return Aviso(rol: rol, tipo: .permiso, titulo: "Necesita tu sí", detalle: [q, an].filter { !$0.isEmpty }.joined(separator: " · "),
                         destino: rol, pago: nil)
        }
        if let p = a["pausa"] as? [String: Any] {
            return Aviso(rol: rol, tipo: .teToca, titulo: "Te toca a ti", detalle: sinPunto(s(p["aviso"])), destino: rol, pago: nil)
        }
        if estado == "trabado" || (estado == "durmiendo" && espera == "persona") {
            let t = tramite(v)
            return Aviso(rol: rol, tipo: .trabado, titulo: estado == "trabado" ? "Se trabó" : "Espera algo de ti",
                         detalle: paso.isEmpty ? (t.isEmpty ? "Ábrelo y dile cómo seguir." : t) : paso, destino: rol, pago: nil)
        }
        return nil
    }

    /// El aviso que sale arriba (uno): el más urgente; con dos iguales, en el orden de Los 4.
    static func primero(_ v: [String: Any]) -> Aviso? {
        roles.compactMap { aviso(v, rol: $0) }.min { $0.tipo.rawValue < $1.tipo.rawValue }
    }

    // MARK: - El chip de cada uno (como «EN CURSO» y «LISTO» de Lo que pienso)

    enum Tono: Equatable { case curso, espera, listo, quieto }
    struct Chip: Equatable { var texto: String; var tono: Tono }
    static func chip(_ a: [String: Any]?) -> Chip {
        guard let a else { return Chip(texto: "LIBRE", tono: .quieto) }
        if pago(a) != nil || a["pide"] is [String: Any] || a["pausa"] is [String: Any] { return Chip(texto: "TE ESPERA", tono: .espera) }
        if (a["mano"] as? Bool) == true { return Chip(texto: "NAVEGAS TÚ", tono: .espera) }
        switch s(a["estado"]) {
        case "trabajando": return Chip(texto: "EN CURSO", tono: .curso)
        case "durmiendo": return Chip(texto: s(a["espera"]) == "persona" ? "TE ESPERA" : "ESPERANDO", tono: s(a["espera"]) == "persona" ? .espera : .curso)
        case "trabado": return Chip(texto: "TRABADO", tono: .espera)
        case "terminado": return Chip(texto: "LISTO", tono: .listo)
        case "apagado": return Chip(texto: "EN PAUSA", tono: .quieto)
        default: return (a["corriendo"] as? Bool) == true ? Chip(texto: "EN CURSO", tono: .curso) : Chip(texto: "LIBRE", tono: .quieto)
        }
    }

    // MARK: - Las miniaturas

    /// El sitio de una dirección, sin «www.» («tienda.com»).
    static func sitio(_ url: String) -> String {
        guard let h = URL(string: url)?.host?.lowercased() else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    /// ¿Se le puede tomar foto a la página? Nunca a una pantalla privada (clave, código, tarjeta, captcha) ni a la del
    /// pago o dar acceso: esas son de Juan. Tampoco en blanco, mientras carga
    /// o mientras Juan la usa.
    static func puedeFotografiar(direccion: String, privada: Bool, deJuan: Bool, cargando: Bool, enUso: Bool = false) -> Bool {
        !privada && !deJuan && !enUso && !cargando && direccion.hasPrefix("https://") && !sitio(direccion).isEmpty
    }
    /// Las fotos de una pestaña, de la más nueva a la más vieja: una por sitio (la nueva reemplaza a la vieja del mismo
    /// sitio y pasa adelante), como mucho `tope`.
    static func sumarFoto(_ claves: [String], nueva: String, tope: Int = 4) -> [String] {
        guard !nueva.isEmpty else { return claves }
        return Array(([nueva] + claves.filter { $0 != nueva }).prefix(tope))
    }
    /// Cuántas fotos caben en la burbuja: 4 en el iPad; en el iPhone, 3.
    static func fotosVisibles(esPad: Bool) -> Int { esPad ? 4 : 3 }

    // MARK: - El Coordinador por dentro (sin el panel vacío)

    struct Parte: Equatable { var rol: String; var que: String; var hecha: Bool; var trabaja: Bool }
    struct Resumen: Equatable {
        var tramite: String
        var plan: String
        /// Lo que reparte: cada parte con a quién le tocó.
        var reparte: [Parte]
        /// Lo que juntó: las partes ya entregadas.
        var junto: [Parte]
        var vacio: Bool { tramite.isEmpty && reparte.isEmpty }
    }
    static func resumen(_ v: [String: Any]) -> Resumen {
        let m = v["mapa"] as? [String: Any]
        let partes: [Parte] = ((m?["partes"] as? [[String: Any]]) ?? []).compactMap { x in
            let q = sinPunto(s(x["que"])), r = s(x["rol"]), e = s(x["estado"])
            guard !q.isEmpty, !r.isEmpty else { return nil }
            return Parte(rol: r, que: q, hecha: e == "hecha" || e == "cerrada", trabaja: e == "tomada" || e == "trabada")
        }
        return Resumen(tramite: tramite(v), plan: sinPunto(s(m?["plan"])), reparte: partes, junto: partes.filter { $0.hecha })
    }

    // MARK: - La barra de direcciones

    /// ¿Parece una dirección? («tienda.com», «https://…»)
    static func esDireccion(_ t: String) -> Bool {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if x.hasPrefix("http://") || x.hasPrefix("https://") { return !x.contains(" ") }
        return !x.contains(" ") && x.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.[a-z]{2,}(/.*)?$", options: .regularExpression) != nil
    }
    /// Lo que Juan escribe en la barra: una dirección se abre (siempre https); lo demás se busca. nil si no hay nada o si
    /// parece una clave o una tarjeta (no se manda a ningún buscador).
    static func direccion(_ texto: String, pareceSecreto: (String) -> Bool) -> URL? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !pareceSecreto(t) else { return nil }
        if esDireccion(t) {
            var u = t
            if u.lowercased().hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
            if !u.lowercased().hasPrefix("https://") { u = "https://" + u }
            return URL(string: u)
        }
        var c = URLComponents(string: "https://www.google.com/search")
        c?.queryItems = [URLQueryItem(name: "q", value: t)]
        return c?.url
    }

    // MARK: - La voz dentro de una pestaña

    /// Lo que se hace con lo que Juan dijo: la corrección va siempre a su agente; si nombra un sitio, la pestaña va ahí ya.
    struct Voz: Equatable { var corregir: String?; var ir: URL?; var secreto: Bool }

    /// «tienda punto com» → «tienda.com»: el dictado a veces deja el punto dicho.
    static func sitioDicho(_ t: String) -> String? {
        var n = " " + t.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es")) + " "
        n = n.replacingOccurrences(of: "\\s+punto\\s+", with: ".", options: .regularExpression)
        guard let r = n.range(of: "(https?://)?([a-z0-9-]+\\.)+[a-z]{2,}(/[^\\s]*)?", options: .regularExpression) else { return nil }
        var x = String(n[r])
        while x.hasSuffix(".") || x.hasSuffix(",") { x.removeLast() }
        return x.contains(".") ? x : nil
    }
    static func voz(_ dicho: String, conPestana: Bool, pareceSecreto: (String) -> Bool) -> Voz {
        let t = dicho.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return Voz(corregir: nil, ir: nil, secreto: false) }
        if pareceSecreto(t) { return Voz(corregir: nil, ir: nil, secreto: true) }
        let ir = conPestana ? sitioDicho(t).flatMap { direccion($0, pareceSecreto: pareceSecreto) } : nil
        return Voz(corregir: String(t.prefix(300)), ir: ir, secreto: false)
    }
    static let fraseSecreto = "Eso parece una clave o una tarjeta: no se lo mando a nadie. Escríbelo tú en la página."
    static let fraseNoOi = "No te oí. Toca el micrófono y dile qué cambiar."
}
