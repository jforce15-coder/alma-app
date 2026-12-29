import Foundation

/// Reglas puras del Navegador de Alma en sus modos (Hub #773).
/// Sin iOS ni WebKit: se prueban solas (Pruebas/Navegador). Las usan Navegador.swift, ManosAlma.swift y GuiaNavegador.swift.
///  · Pausa de privacidad: una contraseña, un código de verificación, un dato de tarjeta o un «no soy un robot» a la vista
///    → Alma no ve (ni texto, ni captura) y avisa «Te toca a ti». Lo escribe Juan solo.
///  · Tarjeta de datos (modo guiado): lo que Juan copia y pega, nunca una contraseña, un código o una tarjeta.
///  · Ritmo humano (modo control): una acción a la vez, una pausa al azar antes de cada una y un tope por sitio.
enum NavegadorReglas {

    // MARK: - Rutas del Hub (Juan, 2-dic-2026, con capturas)

    /// La ruta sin «.html», sin «index.html» y sin «/» al final: «/alma/inicio.html» y «/alma/inicio» son la misma página,
    /// igual «/health/», «/health/index.html» y «/health». Desde que el Hub se sirve en Cloudflare la dirección llegaba sin
    /// «.html» y la app abría su inicio como una página más (con la barra y la pantalla «Conectando…» al llamar).
    static func ruta(_ p: String) -> String {
        var r = p.isEmpty ? "/" : p
        if r.hasSuffix("/index.html") { r.removeLast("index.html".count) }
        else if r.hasSuffix(".html") { r.removeLast(".html".count) }
        while r.count > 1 && r.hasSuffix("/") { r.removeLast() }
        return r
    }
    /// ¿Las dos rutas son la misma página del Hub?
    static func mismaRuta(_ a: String, _ b: String) -> Bool { ruta(a) == ruta(b) }

    // MARK: - Lo web se queda en Alma

    /// Lo que el navegador carga él mismo.
    static func esWeb(_ esquema: String) -> Bool {
        ["http", "https", "about", "data", "blob", "file", "javascript"].contains(esquema.lowercased())
    }
    /// Lo que siempre es del teléfono: llamar, escribir, el mapa.
    static let delTelefono: Set<String> = ["tel", "telprompt", "sms", "mailto", "facetime", "facetime-audio", "maps", "whatsapp"]
    /// ¿Se abre otra app con este enlace? Lo del teléfono, siempre; el esquema de cualquier otra app, solo si Juan tocó
    /// ese enlace (una página que lo dispara sola no lo saca de Alma).
    static func abreApp(esquema: String, tocado: Bool) -> Bool {
        let s = esquema.lowercased()
        if esWeb(s) { return false }
        return delTelefono.contains(s) || tocado
    }

    // MARK: - Pestañas

    /// Cuántas pestañas de navegar caben (aparte de la de Alma). Cada una es una página viva: más pesan en la memoria.
    static let pestanasTope = 8
    /// Al cerrar la pestaña i de `cuantas` (la 0 es la de Alma): a cuál se pasa, contando como antes de cerrar. La de la
    /// derecha; si era la última, la de la izquierda; si no queda ninguna de navegar, la de Alma.
    static func alCerrar(_ i: Int, cuantas: Int) -> Int {
        if i + 1 < cuantas { return i + 1 }
        return i - 1 >= 1 ? i - 1 : 0
    }
    /// Cómo se llama una pestaña en la lista: su título; sin título, el sitio; sin nada, «Pestaña nueva».
    static func nombrePestana(titulo: String, url: String) -> String {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        if let h = URL(string: url)?.host, !h.isEmpty { return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h }
        return "Pestaña nueva"
    }
    /// El sitio de una pestaña, para el renglón chico de la lista.
    static func sitioPestana(_ url: String) -> String {
        guard let h = URL(string: url)?.host else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    /// Solo se guardan páginas web de verdad (http o https).
    static func seGuarda(_ url: String) -> Bool {
        guard let u = URL(string: url), let s = u.scheme?.lowercased(), s == "http" || s == "https", u.host != nil else { return false }
        return true
    }
    /// La dirección sin usuario, sin lo que va después del ? y sin el # (ahí viajan códigos de un solo uso y de inicio de sesión).
    /// La usan Find by ALMA (sus pestañas guardadas) y Un solo orden (MundoReglas).
    static func sinParametros(_ url: String) -> String? {
        guard var c = URLComponents(string: url) else { return nil }
        c.user = nil
        c.password = nil
        c.query = nil
        c.fragment = nil
        return c.string
    }
    /// ¿Es una página de Spacio AM? Esas viven en la pestaña de Alma.
    static func esDeSpacio(_ host: String?) -> Bool {
        guard let h = host?.lowercased() else { return false }
        return h == "spacioam.com" || h.hasSuffix(".spacioam.com")
    }

    /// ¿Lo que una página de la pestaña de Alma abre aparte (target="_blank", window.open) va a su propia pestaña? Sí, si es web y
    /// de fuera (Juan, 29-dic-2026: Miffy, desde Entretenimiento, «no la puedo poner en pantalla completa»). Encima del inicio, esa
    /// página no tenía permiso de pantalla completa ni las barras que se esconden con el video (VideoCompleto).
    static func abreAparte(_ u: URL) -> Bool { ["http", "https"].contains(u.scheme?.lowercased() ?? "") && u.host != nil && !esDeSpacio(u.host) }

    /// Borde a borde en horizontal (Juan, 12-dic-2026, en la Cocina): fuera del inicio, la página queda dentro de la zona
    /// segura y deja franjas a los costados. Llega hasta los bordes solo la página de Spacio AM que lo declara con
    /// <meta name="alma-borde" content="completo"> (ya maneja env(safe-area-inset-left/right)). Las demás se quedan como
    /// estaban: las externas y las del Hub que no lo dicen (varias no manejan safe-area-inset-left).
    static let jsBorde = "(function(){var m=document.querySelector('meta[name=alma-borde]');return m?String(m.content||''):''})()"
    static func bordeCompleto(host: String?, meta: String?) -> Bool {
        esDeSpacio(host) && meta?.trimmingCharacters(in: .whitespaces).lowercased() == "completo"
    }

    /// Sitios que en el iPhone se abren como en una computadora (Juan, 7-dic-2026): la versión de teléfono de PedidosYa
    /// manda a su app al tocar un pedido y en Alma no pasaba nada; la de escritorio (la del iPad) sí abre el pedido.
    /// Solo ese sitio, con todas sus páginas.
    static let sitiosEscritorio = ["pedidosya.com.gt"]
    static func escritorio(_ host: String) -> Bool {
        let h = host.lowercased()
        return sitiosEscritorio.contains { h == $0 || h.hasSuffix("." + $0) }
    }
    /// Cómo se presenta el navegador en esos sitios: Safari de Mac, de la misma versión de iOS.
    static func agenteEscritorio(mayor: Int, menor: Int) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(mayor).\(menor) Safari/605.1.15"
    }
    /// ¿Hay que cambiar cómo se presenta antes de abrir esta página? Devuelve el agente nuevo ("" = el de siempre), o nil
    /// si ya está bien. Solo en el teléfono, en páginas web, con peticiones normales y no al ir atrás o adelante.
    static func cambioDeAgente(host: String, actual: String?, telefono: Bool, metodo: String?, atrasAdelante: Bool, escritorio agente: String) -> String? {
        guard telefono, !atrasAdelante, (metodo ?? "GET").uppercased() == "GET" else { return nil }
        let quiere = escritorio(host) ? agente : ""
        return (actual ?? "") == quiere ? nil : quiere
    }

    /// Lo que Alma le dice a Juan cuando la página quiso abrir su propia app y se frenó (Juan, 7-dic-2026, PedidosYa).
    static func fraseFrenada(esquema: String) -> String {
        let s = esquema.lowercased().trimmingCharacters(in: .whitespaces)
        let nombre = s.isEmpty ? "otra app" : "su app (" + s + "://)"
        return "La página quiso abrir " + nombre + " y la frené para que sigas en Alma. Si eso era lo único que hacía el botón, la versión web no lo tiene: busca otro enlace en la página."
    }

    // MARK: - Pausa de privacidad

    /// Lo que vio el detector de la página (Navegador.jsPrivada), ya sin ningún valor: solo qué hay a la vista.
    struct Senales: Equatable {
        var clave = false      // input type=password o autocomplete current-password / new-password
        var codigo = false     // autocomplete one-time-code o un campo de código de verificación (OTP, 2FA, SMS)
        var tarjeta = false    // autocomplete cc-* o un campo de tarjeta / CVV
        var captcha = false    // reCAPTCHA, hCaptcha, Turnstile, Arkose o «verifica que eres humano»
        var llave = false      // el valor de una llave a la vista (LlavesReglas): la copia Juan (Hub, Decisión 116)
        var enfocado = false   // el campo sensible tiene el cursor (Juan está escribiendo ahí)
    }
    /// Lo que contestó el detector. nil si no contestó o si falló: nunca se toma por «no hay nada privado».
    static func senales(_ v: Any?) -> Senales? {
        guard let d = v as? [String: Any] else { return nil }
        var falta = false
        let si = { (k: String) -> Bool in
            if let b = d[k] as? Bool { return b }
            if let n = d[k] as? NSNumber { return n.boolValue }
            falta = true; return false
        }
        let s = Senales(clave: si("clave"), codigo: si("codigo"), tarjeta: si("tarjeta"), captcha: si("captcha"), llave: si("llave"), enfocado: si("enfocado"))
        return falta ? nil : s
    }

    enum Motivo: String, Equatable {
        case clave, codigo, tarjeta, captcha, llave

        /// El aviso en la pantalla (arriba del navegador).
        var aviso: String {
            switch self {
            case .clave: return "Te toca a ti: escribe tu contraseña. Alma no mira."
            case .codigo: return "Te toca a ti: escribe el código. Alma no mira."
            case .tarjeta: return "Te toca a ti: escribe los datos de la tarjeta. Alma no mira."
            case .captcha: return "Te toca a ti: esta página quiere saber si eres humano."
            case .llave: return "Te toca a ti: copia tu llave nueva y guárdala en Ajustes › Llaves. Alma no mira."
            }
        }

        /// Lo que se le dice a Alma (la herramienta y el aviso en la llamada). Nunca lleva lo que hay en la pantalla.
        var paraAlma: String {
            let que: String
            switch self {
            case .clave: que = "una contraseña"
            case .codigo: que = "un código de verificación"
            case .tarjeta: que = "datos de tarjeta"
            case .captcha: que = "una prueba de «no soy un robot»"
            case .llave: que = "una llave nueva (API key)"
            }
            return "PAUSA DE PRIVACIDAD: en la página hay " + que + ". No la ves ni la lees, y no se guarda nada de esta pantalla. "
                + "Dile a Juan en una frase «te toca a ti» (que lo haga él solo) y nunca le pidas que te lo diga en voz alta. "
                + "Espera callada (skip_turn) a que diga «listo»: a «dame un segundo» o «espérame» no contestes, ni repitas que esperas. "
                // Hub #1444: Alma dijo 10 veces «Quedo a la espera» mientras Juan ponía su contraseña.
                + "Esta espera no es una pausa larga: no te despidas ni cuelgues. Con «listo», vuelve a intentar."
        }
    }

    /// ¿Hay que pausar? El captcha manda primero (siempre es de Juan); luego lo que está enfocado; luego lo que está a la vista.
    static func motivo(_ s: Senales) -> Motivo? {
        if s.captcha { return .captcha }
        if s.llave { return .llave }
        if s.clave { return .clave }
        if s.codigo { return .codigo }
        if s.tarjeta { return .tarjeta }
        return nil
    }

    /// «Listo» en el aviso: Alma vuelve a ver esa página, aunque el campo siga ahí (ya lleno), hasta que Juan vuelva a poner
    /// el cursor en un campo sensible o la página cambie. Un captcha o una llave a la vista no se liberan con «Listo»: con la
    /// llave, sigue cuando Juan cierra su cuadro o cambia de página (Hub, Decisión 116).
    static func pausar(_ s: Senales, liberada: Bool) -> Motivo? {
        guard let m = motivo(s) else { return nil }
        if m == .captcha || m == .llave { return m }
        if liberada && !s.enfocado { return nil }
        return m
    }

    /// ¿Las manos contestaron y pudieron preguntarle al detector? Si no, de la página no se cuenta nada: ni título ni dirección.
    static func comprobada(_ r: [String: Any]?) -> Bool { r != nil && r?["sin_detector"] == nil }
    static let fraseSinComprobar = "No pude comprobar la página después."
    /// Dónde quedó la página, para contarlo: vacío si no se pudo comprobar.
    static func donde(_ r: [String: Any]?, titulo: String?, url: String?) -> (titulo: String, url: String) {
        comprobada(r) ? (titulo ?? "", url ?? "") : ("", "")
    }

    /// El motivo, si las manos contestaron que la página es de Juan.
    static func motivo(de r: [String: Any]?) -> Motivo? {
        r?["te_toca"] == nil ? nil : Motivo(rawValue: r?["motivo"] as? String ?? "") ?? .clave
    }

    /// ¿Se queda el «Listo» de Juan con lo que se ve ahora? Se va si volvió al campo o si apareció una llave que no estaba.
    static func sigueListo(antes: Senales, ahora: Senales) -> Bool { !ahora.enfocado && (antes.llave || !ahora.llave) }

    /// ¿Se puede fotografiar o leer? Lo dice la página en ese momento; sin respuesta clara del detector, no.
    static func seVe(_ s: Senales?, liberada: Bool) -> Bool { s.map { pausar($0, liberada: liberada) == nil } ?? false }

    /// En pausa, ¿corre esta orden de un agente? Ninguna, menos dos: la bandeja (es del aparato, no de la página) y salir de la
    /// página (abrir, atrás), que deja a Los 4 seguir con otra cosa mientras Juan entra. Con una llave a la vista tampoco se
    /// sale: muchas se enseñan una sola vez. Sale cuando ya no se ve o cuando Juan dijo «Listo» (ya la copió).
    static func corre(_ accion: String, _ s: Senales, pausa: Motivo?, listo: Bool) -> Bool {
        switch accion {
        case "bandeja": return true
        case "abrir", "atras": return !s.llave || listo
        default: return pausa == nil
        }
    }

    /// Las manos no pudieron preguntarle al detector: «falta» es que todavía no carga (se vuelve a intentar un momento);
    /// si falló, se dice de una vez. En los dos casos, de la página no sale nada.
    static let reintentosDetector = 3, esperaDetector: TimeInterval = 0.3
    static func reintentaDetector(_ r: [String: Any]?, intento: Int) -> Bool { (r?["sin_detector"] as? String) == "falta" && intento < reintentosDetector }

    // MARK: - Tarjeta de datos (modo guiado)

    /// Un dato para copiar y pegar: «Número de reserva · HM4K2Q».
    struct Dato: Equatable, Identifiable {
        var etiqueta: String
        var valor: String
        var id: String { etiqueta.lowercased() }
    }

    static let maxDatos = 6
    static let maxValor = 300

    /// Lo que nunca va en la tarjeta: contraseñas, códigos y tarjetas. Devuelve el motivo del rechazo, o nil si se puede.
    static func rechazoDato(etiqueta: String, valor: String) -> String? {
        let e = etiqueta.lowercased(), v = valor.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return "Falta el dato." }
        if v.count > maxValor { return "El dato es muy largo para la tarjeta (máximo \(maxValor) letras)." }
        let sensibles = ["contraseña", "contrasena", "password", "clave", "pin", "cvv", "cvc", "código de seguridad", "codigo de seguridad",
                         "código de verificación", "codigo de verificacion", "verificación", "otp", "2fa", "token", "tarjeta", "card"]
        if sensibles.contains(where: { palabra(e, $0) }) {
            return "Eso es privado (contraseña, código o tarjeta): no va en la tarjeta. Que Juan lo escriba él solo."
        }
        if pareceTarjeta(v) { return "Parece un número de tarjeta: no va en la tarjeta. Que Juan lo escriba él solo." }
        return nil
    }

    /// Agrega o cambia un dato (misma etiqueta = se reemplaza); los más viejos salen si pasa de `maxDatos`.
    static func agregar(_ d: Dato, a lista: [Dato]) -> [Dato] {
        var l = lista.filter { $0.id != d.id }
        l.append(d)
        if l.count > maxDatos { l.removeFirst(l.count - maxDatos) }
        return l
    }

    /// 13 a 19 dígitos que pasan la prueba de Luhn (con o sin espacios y guiones).
    static func pareceTarjeta(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.allSatisfy({ $0.isNumber || $0 == " " || $0 == "-" }) else { return false }
        let d = t.compactMap { $0.wholeNumberValue }
        guard (13...19).contains(d.count) else { return false }
        var suma = 0
        for (i, x) in d.reversed().enumerated() { let y = i % 2 == 1 ? x * 2 : x; suma += y > 9 ? y - 9 : y }
        return suma % 10 == 0
    }

    /// La palabra entera (o la frase) dentro del texto: «pin» sí en «PIN de la tarjeta», no en «pintura».
    private static func palabra(_ texto: String, _ p: String) -> Bool {
        var desde = texto.startIndex
        while let r = texto.range(of: p, range: desde..<texto.endIndex) {
            let antes = r.lowerBound == texto.startIndex ? nil : texto[texto.index(before: r.lowerBound)]
            let despues = r.upperBound == texto.endIndex ? nil : texto[r.upperBound]
            let borde = { (c: Character?) in c.map { !($0.isLetter || $0.isNumber) } ?? true }
            if borde(antes) && borde(despues) { return true }
            desde = r.upperBound
        }
        return false
    }

    // MARK: - Ritmo humano (modo control)

    /// Una pausa al azar antes de actuar, como una persona (azar entre 0 y 1). Leer y señalar no esperan.
    static func pausa(_ herramienta: String, azar: Double) -> TimeInterval {
        let a = min(max(azar, 0), 1)
        switch herramienta {
        case "tocar": return 0.6 + 0.9 * a        // 0,6 a 1,5 s
        case "escribir": return 0.4 + 0.7 * a     // 0,4 a 1,1 s
        case "bajar": return 0.25 + 0.5 * a       // 0,25 a 0,75 s
        default: return 0
        }
    }

    /// Las herramientas que actúan sobre la página (las que cuentan para el tope por sitio y van una a la vez).
    static let actuan: Set<String> = ["tocar", "escribir", "bajar"]

    /// Tope por sitio: como mucho `porMinuto` acciones en 60 s y `porDia` en 24 h en el mismo dominio. Así una página como
    /// PedidosYa no ve una ráfaga de máquina y no bloquea la cuenta de Juan.
    struct Tope: Equatable {
        var porMinuto = 12
        var porDia = 300
        private(set) var marcas: [String: [Date]] = [:]

        init(porMinuto: Int = 12, porDia: Int = 300) { self.porMinuto = porMinuto; self.porDia = porDia }

        /// nil si puede actuar ya (y lo anota); si no, cuántos segundos faltan.
        mutating func pedir(_ dominio: String, ahora: Date) -> TimeInterval? {
            let d = Tope.base(dominio)
            var l = (marcas[d] ?? []).filter { ahora.timeIntervalSince($0) < 86_400 }
            let minuto = l.filter { ahora.timeIntervalSince($0) < 60 }
            if l.count >= porDia, let p = l.first { marcas[d] = l; return 86_400 - ahora.timeIntervalSince(p) }
            if minuto.count >= porMinuto, let p = minuto.first { marcas[d] = l; return max(1, 60 - ahora.timeIntervalSince(p)) }
            l.append(ahora); marcas[d] = l
            return nil
        }

        /// «www.pedidosya.com.gt» y «m.pedidosya.com.gt» cuentan juntos.
        static func base(_ host: String) -> String {
            var h = host.lowercased()
            for p in ["www.", "m.", "mobile."] where h.hasPrefix(p) { h.removeFirst(p.count) }
            return h
        }
    }

    // MARK: - Página lista (idea de Obscura: esperar a que la página esté de verdad lista antes de actuar)

    /// Lo que mide la página (LecturaPagina.jsVigia y la orden «medir» de las manos): sin ningún dato de lo que hay en ella.
    struct Medida: Equatable {
        var cargando = false        // WKWebView.isLoading
        var estado = "complete"     // document.readyState: loading · interactive · complete
        var red: Double = 10_000    // ms desde la última petición que terminó (fetch, XHR, imagen, script…)
        var dom: Double = 10_000    // ms desde el último cambio en la página (nodos que entran o salen)
        var ruedas = 0              // ruedas de carga, «cargando…» o esqueletos a la vista
    }

    enum EstadoLista: Equatable { case lista, esperar, tope(String) }

    /// Red quieta 500 ms, DOM quieto 300 ms, sin ruedas a la vista y la página ya armada. Si pasa el tope, se actúa igual
    /// pero se dice por qué no estaba lista (Alma lo sabe y se lo dice a Juan si algo no responde).
    static let redQuieta: Double = 500
    static let domQuieto: Double = 300

    static func lista(_ m: Medida, pasado: TimeInterval, tope: TimeInterval) -> EstadoLista {
        var falta: [String] = []
        if m.cargando || m.estado == "loading" { falta.append("la página seguía cargando") }
        if m.red < redQuieta { falta.append("seguía bajando cosas") }
        if m.dom < domQuieto { falta.append("seguía cambiando") }
        if m.ruedas > 0 { falta.append("tenía una rueda de «cargando» a la vista") }
        if falta.isEmpty { return .lista }
        return pasado >= tope ? .tope(falta.joined(separator: ", ")) : .esperar
    }

    /// Cuánto se espera: antes de tocar o escribir (modo control), al abrir una página y después de actuar.
    static let topeActuar: TimeInterval = 6
    static let topeAbrir: TimeInterval = 10
    static let topeDespues: TimeInterval = 8

    // MARK: - Leer la página en vez de capturarla

    /// Lo que midió la lectura rápida (orden «lectura» de las manos).
    struct Lectura: Equatable {
        var caracteres = 0      // texto principal (tipo Readability)
        var elementos = 0       // botones, enlaces y campos con nombre
        var medios = 0          // fotos, videos, mapas o lienzos grandes a la vista (lo que el texto no cuenta)
        var pantalla = 0.0      // qué parte de la pantalla tapan esos medios (0 a 1)
    }

    /// ¿Basta el texto para que Alma entienda la pantalla, sin mandar una captura a la IA? Con poco texto, o con fotos,
    /// mapas o videos que llenan la pantalla (lo que Juan quiere mostrar es eso), va la captura como antes.
    static func bastaTexto(_ l: Lectura) -> Bool {
        if l.pantalla >= 0.45 { return false }
        if l.medios >= 3 && l.pantalla >= 0.25 { return false }
        return l.caracteres >= 280 || (l.caracteres >= 120 && l.elementos >= 6) || l.elementos >= 12
    }

}
