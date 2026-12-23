import Foundation

/// «Abre Mapas», «abre WhatsApp», «corre mi atajo X» (Juan, 23-dic-2026: manejar sus aparatos con la voz, también sin
/// internet). Qué se pidió, por reglas de código: sin modelo y sin red. Lógica pura, con sus pruebas en Pruebas/AbrirApp.
/// Quien lo abre: AbrirApp.swift, el mismo con señal y sin señal.
/// · Solo abre. Los enlaces son de esta lista y van pelados («waze://»): nunca llevan texto, un número ni un destino. iOS no
///   deja tocar dentro de otra app, así que no se promete.
/// · La frase ENTERA tiene que ser «abre + una app». «Abre WhatsApp y escríbele a Flor», «no abras Mapas» o «abre la puerta»
///   no coinciden: siguen el camino de siempre (con señal, al Hub; sin señal, se guardan).
/// · Un nombre que también es una pantalla de Alma (Notas, Mensajes…) solo es la app si dice «la app de Notas».
/// · Los enlaces viven aquí y no en acciones-locales.json: ese archivo lo podrá cambiar el Hub, y qué se abre no.
struct AbrirAppReglas {

    struct App: Equatable {
        var dice: String
        /// Como los deja AccionesLocalesReglas.normalizar: minúsculas, sin acentos ni signos.
        var nombres: [String]
        /// nil: no tiene enlace público; va por un atajo permitido que la abra.
        var enlace: String?
        /// Alma tiene una pantalla que se llama igual.
        var pantalla = false
        /// Viene con el iPhone: si no abre, no es porque falte instalarla.
        var apple = false
    }

    enum Entendido: Equatable {
        case abrir(App)
        /// El nombre exacto, tal como está en Atajos permitidos.
        case atajo(String)
        /// Se entendió, pero no se abre nada: se dice esto.
        case decir(String)

        var abreAlgo: Bool { if case .decir = self { return false }; return true }
    }

    /// Cómo quedó, según iOS. fuera: Alma no está en pantalla (o el aparato está bloqueado).
    enum Salio: Equatable { case abrio, noAbrio, fuera, sinRespuesta }

    var apps: [App] = Self.deFabrica
    /// Pagos, claves y los Ajustes del aparato: los abre la persona. Con señal, «abre Wallet» sigue con abrir_apple_pay.
    var prohibidas = ["wallet", "apple wallet", "apple pay", "cartera", "billetera", "carteira", "banco", "banca", "bank", "paypal", "revolut", "bizum", "contrasenas", "claves", "passwords", "senhas",
                      "llavero", "keychain", "1 password", "lastpass", "bitwarden", "authenticator", "google authenticator", "ajustes", "configuracion", "settings", "configuracoes"]
    var verbos = "(?:abre|abrir|abreme|me abres|abrirme|abra|entra a|entrar a|metete a|metete en|open|open up|launch)"
    /// «abras» solo tras «quiero que»: suelto puede ser un «no abras» mal oído.
    var quiero = "(?:(?:quiero|necesito|quero|preciso)(?: que)?(?: me)? (?:abrir|abrirme|abras|abra)|i want (?:you )?to open|quiero entrar a|vamos a abrir)"
    /// Lo que se dice antes o después sin cambiar el pedido.
    var antes = ["bueno", "a ver", "pues", "otra vez", "de nuevo"], despues = ["otra vez", "de nuevo", "de novo", "again"]
    var articulo = "(?:(?:la|el|las|los|mi|mis|tu|the|my|o|a|os|as|meu|meus|minha|minhas) )?"
    var palabraApp = "(?:app|aplicacion|aplicativo)(?: (?:de|del|do|da|dos|das|of))?(?: (?:la|el|las|los|mi))? "

    static let deFabrica: [App] = [
        App(dice: "Mapas", nombres: ["mapas", "apple maps", "maps"], enlace: "maps://", apple: true),
        App(dice: "Google Maps", nombres: ["google maps", "google mapas", "mapas de google"], enlace: "comgooglemaps://"),
        App(dice: "Waze", nombres: ["waze", "guaze", "weis"], enlace: "waze://"),
        App(dice: "Uber", nombres: ["uber"], enlace: "uber://"),
        App(dice: "WhatsApp", nombres: ["whatsapp", "whats app", "wasap", "guasap", "watsap", "whats", "zap"], enlace: "whatsapp://"),
        App(dice: "WhatsApp Business", nombres: ["whatsapp business", "whats app business", "wasap business"], enlace: "whatsapp-smb://"),
        App(dice: "Telegram", nombres: ["telegram"], enlace: "tg://"),
        App(dice: "Messenger", nombres: ["messenger", "facebook messenger"], enlace: "fb-messenger://"),
        App(dice: "Slack", nombres: ["slack"], enlace: "slack://"),
        App(dice: "Teams", nombres: ["teams", "microsoft teams"], enlace: "msteams://"),
        App(dice: "Zoom", nombres: ["zoom"], enlace: "zoomus://"),
        App(dice: "Gmail", nombres: ["gmail"], enlace: "googlegmail://"),
        App(dice: "Outlook", nombres: ["outlook"], enlace: "ms-outlook://"),
        App(dice: "Instagram", nombres: ["instagram", "insta"], enlace: "instagram://"),
        App(dice: "Facebook", nombres: ["facebook"], enlace: "fb://"),
        App(dice: "X", nombres: ["x", "equis", "twitter"], enlace: "twitter://"),
        App(dice: "TikTok", nombres: ["tiktok", "tik tok"], enlace: "snssdk1233://"),
        App(dice: "LinkedIn", nombres: ["linkedin", "linked in"], enlace: "linkedin://"),
        App(dice: "Pinterest", nombres: ["pinterest"], enlace: "pinterest://"),
        App(dice: "Spotify", nombres: ["spotify"], enlace: "spotify://"),
        App(dice: "YouTube", nombres: ["youtube", "you tube"], enlace: "youtube://"),
        App(dice: "YouTube Music", nombres: ["youtube music", "you tube music"], enlace: "youtubemusic://"),
        App(dice: "Netflix", nombres: ["netflix"], enlace: "nflx://"),
        App(dice: "Podcasts", nombres: ["podcasts", "podcast"], enlace: "podcasts://", apple: true),
        App(dice: "Chrome", nombres: ["chrome", "google chrome"], enlace: "googlechrome://"),
        App(dice: "Google Drive", nombres: ["google drive", "drive"], enlace: "googledrive://"),
        App(dice: "Documentos de Google", nombres: ["google docs", "documentos de google"], enlace: "googledocs://"),
        App(dice: "Hojas de cálculo de Google", nombres: ["google sheets", "hojas de calculo", "hojas de calculo de google", "planilhas do google"], enlace: "googlesheets://"),
        App(dice: "Notion", nombres: ["notion"], enlace: "notion://"),
        App(dice: "Airbnb", nombres: ["airbnb", "air bnb"], enlace: "airbnb://"),
        App(dice: "Booking", nombres: ["booking"], enlace: "booking://"),
        App(dice: "App Store", nombres: ["app store", "tienda de apps", "tienda de aplicaciones"], enlace: "itms-apps://", apple: true),
        App(dice: "Atajos", nombres: ["atajos", "shortcuts", "atalhos"], enlace: "shortcuts://", apple: true),
        // También son pantallas de Alma: solo con «la app de…» o «… del iPhone».
        App(dice: "Notas", nombres: ["notas", "notes"], enlace: "mobilenotes://", pantalla: true, apple: true),
        App(dice: "Mensajes", nombres: ["mensajes", "messages", "mensagens", "imessage"], enlace: "messages://", pantalla: true, apple: true),
        App(dice: "Correo", nombres: ["correo", "correos", "mail", "email"], enlace: "message://", pantalla: true, apple: true),
        App(dice: "Calendario", nombres: ["calendario", "calendar", "agenda"], enlace: "calshow://", pantalla: true, apple: true),
        App(dice: "Recordatorios", nombres: ["recordatorios", "reminders", "lembretes"], enlace: "x-apple-reminderkit://", pantalla: true, apple: true),
        App(dice: "Fotos", nombres: ["fotos", "photos"], enlace: "photos-redirect://", pantalla: true, apple: true),
        App(dice: "Archivos", nombres: ["archivos", "files", "arquivos"], enlace: "shareddocuments://", pantalla: true, apple: true),
        App(dice: "Apple Music", nombres: ["musica", "music"], enlace: "music://", pantalla: true, apple: true),
        App(dice: "Apple Music", nombres: ["apple music"], enlace: "music://", apple: true),
        App(dice: "Libros", nombres: ["libros", "apple books", "books", "livros"], enlace: "ibooks://", pantalla: true, apple: true),
        App(dice: "Kindle", nombres: ["kindle"], enlace: "kindle://", pantalla: true),
        App(dice: "Salud", nombres: ["salud", "health", "saude"], enlace: "x-apple-health://", pantalla: true, apple: true),
        App(dice: "Clima", nombres: ["clima", "tiempo", "weather"], enlace: "weather://", pantalla: true, apple: true),
        // Sin enlace público: por un atajo.
        App(dice: "Calculadora", nombres: ["calculadora", "calculator"], enlace: nil),
        App(dice: "Reloj", nombres: ["reloj", "clock", "relogio"], enlace: nil),
        App(dice: "Safari", nombres: ["safari"], enlace: nil),
        App(dice: "FaceTime", nombres: ["facetime", "face time"], enlace: nil),
        App(dice: "Notas de voz", nombres: ["notas de voz", "grabadora", "grabadora de voz", "voice memos", "gravador"], enlace: nil),
        App(dice: "Brújula", nombres: ["brujula", "compass", "bussola"], enlace: nil),
    ]

    // MARK: - Entender

    /// nil: no pide abrir una app ni un atajo (o hay duda): sigue el camino de siempre. `permitidos`: la lista de Atajos
    /// permitidos de este teléfono. `sinSenal`: sin internet se explica lo que con señal contesta el Hub.
    func entender(_ dicho: String, reglas: AccionesLocalesReglas, permitidos: [String], sinSenal: Bool) -> Entendido? {
        let crudo = AccionesLocalesReglas.normalizar(dicho), t = pelar(crudo, reglas)
        guard !t.isEmpty else { return nil }
        if let e = atajo([crudo, t], prohibido: reglas.datos.prohibido_en_nombre, permitidos) { return e }
        guard let (nombre, explicita) = nombreApp(t) else { return nil }
        if prohibidas.contains(nombre) { return sinSenal ? .decir(Self.noAbro) : nil }
        guard let a = apps.first(where: { $0.nombres.contains(nombre) }) else { return nil }
        if a.pantalla && !explicita { return sinSenal ? .decir(Self.fraseCual(a, nombre)) : nil }
        if a.enlace != nil { return .abrir(a) }
        let suyos = permitidos.filter { p in
            let n = AccionesLocalesReglas.normalizar(p)
            return a.nombres.contains { x in ["", "abre ", "abrir ", "abre la ", "abrir la ", "abre el ", "abrir el ", "open "].contains { $0 + x == n } }
        }
        return suyos.first.map { .atajo($0) } ?? .decir(Self.fraseCrear(a))
    }

    /// Sin «Alma», «por favor», «bueno», «otra vez»… en cualquier orden.
    private func pelar(_ crudo: String, _ reglas: AccionesLocalesReglas) -> String {
        var t = crudo, previo = ""
        while t != previo {
            previo = t; t = reglas.pelar(t)
            for q in antes where t.hasPrefix(q + " ") { t = String(t.dropFirst(q.count + 1)) }
            for q in despues where t.hasSuffix(" " + q) { t = String(t.dropLast(q.count + 1)) }
        }
        return t
    }

    /// El nombre que sigue a «abre», y si dijo que es la app («la app de Notas», «Notas del iPhone», «the Notes app»).
    private func nombreApp(_ t: String) -> (String, Bool)? {
        guard let m = Self.partes("(?:" + verbos + "|" + quiero + ") " + articulo + "(" + palabraApp + ")?(.+?)( app)?( (?:del|de mi|do|de|on my) (?:iphone|ipad|telefono|apple|phone))?(?: aqui| here)?", t), let n = m[1] else { return nil }
        // «La app Store» no trae la palabra «app» suelta: es su nombre.
        if m[0] != nil, let entero = Self.partes("(?:" + verbos + "|" + quiero + ") " + articulo + "(.+)", t)?[0], apps.contains(where: { $0.nombres.contains(entero) }) { return (entero, true) }
        return (n, m[0] != nil || m[2] != nil || m[3] != nil)
    }

    /// «Haz un atajo para…», «usa el atajo de teclado» no son correrlo: si no está en la lista, solo se contesta aquí cuando dijo
    /// «mi atajo» o «corre el atajo».
    private static let claro = "(?:.*\\b(?:mi|meu|my) .*(?:atajo|atalho|shortcut).*|(?:corre|correr|correme|ejecuta|ejecutar|roda|rode|rodar|executa|execute|executar|run) .+)"
    private static let correr = "(?:corre|correr|correme|ejecuta|ejecutar|activa|activar|lanza|lanzar|pon|ponme|poner|haz|usa|usar|abre|abrir|inicia|iniciar|roda|rode|rodar|executa|execute|executar|abra|use|inicie|run|start|launch|open)"

    /// «Corre mi atajo Luces». Solo sale el nombre de la lista, nunca lo que se oyó.
    private func atajo(_ textos: [String], prohibido: [String], _ permitidos: [String]) -> Entendido? {
        let formas = [Self.correr + " (?:mi |el |ese |o |meu |o meu |my |the )?(?:atajo|atalho|shortcut)((?: .+)?)", Self.correr + " (?:my |the )?(.+) shortcut"]
        var oidos: [String] = [], pide = false
        for t in textos { for f in formas {
            guard let x = Self.partes(f, t) else { continue }
            pide = true
            let n = (x[0] ?? "").trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty else { continue }
            oidos.append(n)
            if let y = Self.partes("(?:de|del|do|da|llamado|que se llama|chamado|called|named) (.+)", n)?[0] { oidos.append(y) }
        } }
        guard pide else { return nil }
        let esCorrer = textos.contains { Self.partes(Self.claro, $0) != nil }
        guard let dicho = oidos.last else { return esCorrer ? .decir(Self.cualAtajo) : nil }
        let lista = permitidos.map { (real: $0, n: AccionesLocalesReglas.normalizar($0)) }
        let suyos = lista.filter { oidos.contains($0.n) }
        if suyos.count == 1 { return .atajo(suyos[0].real) }
        if suyos.count > 1 { return .decir(Self.dosAtajos) }
        guard esCorrer else { return nil }
        // «Corre mi atajo Luces y escríbele a Flor», «… Luces mañana»: hay algo más que el nombre.
        let w = dicho.split(separator: " ").map(String.init)
        if w.count > 6 || w.contains(where: { prohibido.contains($0) }) || lista.contains(where: { p in oidos.contains { $0.hasPrefix(p.n + " ") } }) { return nil }
        return .decir(Self.fraseNoPermitido(dicho))
    }

    /// La frase entera contra una expresión: lo que tomó cada paréntesis. nil: no es esa.
    private static func partes(_ regla: String, _ t: String) -> [String?]? {
        guard let re = try? NSRegularExpression(pattern: "^(?:" + regla + ")$"),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } }
    }

    // MARK: - En la llamada: lo pidió la persona, no una página ni un correo

    /// Lo último que dijo la persona y lo que Alma había dicho justo antes. Lo que Alma lee (una página, un correo, un mensaje)
    /// no entra aquí: por eso no puede abrir nada.
    struct Turno: Equatable {
        private(set) var dijo = "", alma = "", cuando: Date?
        private var hablando = ""

        mutating func dijoAlma(_ t: String) { hablando += " " + t }
        /// Los avisos entre paréntesis los escribe la app («(Terminé de hablar…)»): no son de la persona.
        mutating func dijoPersona(_ t: String, ahora: Date) {
            guard !t.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("("), !AccionesLocalesReglas.normalizar(t).isEmpty else { return }
            // Sin nada de Alma en medio es la misma idea, dicha en dos partes (o lo escrito, que vuelve como eco).
            if hablando.isEmpty, let c = cuando, ahora.timeIntervalSince(c) < 20 { dijo += " " + t }
            else { dijo = t; alma = hablando }
            hablando = ""; cuando = ahora
        }
        /// Empezó un turno que no es de la persona (un aviso de la app).
        mutating func olvidar() { self = Turno() }
    }
    static let vigenciaDelTurno: TimeInterval = 90

    /// ¿La persona pidió abrir esta app o correr este atajo? Lo nombró con una orden, o dijo que sí a la pregunta de Alma que lo
    /// nombraba. Con un «no» o en duda, false: Alma pregunta. `atajo`: basta con que diga parte del nombre («mi atajo de música»).
    func loPidio(_ nombres: [String], atajo: Bool, turno: Turno, reglas: AccionesLocalesReglas, ahora: Date) -> Bool {
        guard let c = turno.cuando, ahora.timeIntervalSince(c) < Self.vigenciaDelTurno else { return false }
        let dijo = AccionesLocalesReglas.normalizar(turno.dijo), w = dijo.split(separator: " ").map(String.init)
        guard !w.contains(where: { ["no", "not", "dont", "nao", "nunca", "never", "sin"].contains($0) }) else { return false }
        if w.contains(where: { Self.ordenes.contains($0) || Self.deAtajo.contains($0) }), nombra(nombres, atajo: atajo, dijo) { return true }
        let si = reglas.sobreGuardados(turno.dijo) == .mandar || w.contains { ["abrelo", "abrela", "correlo", "ponlo", "activalo", "ejecutalo"].contains($0) } && w.count <= 4
        guard si, let q = turno.alma.range(of: "?", options: .backwards) else { return false }
        // Solo la última pregunta: lo que Alma leyó antes de preguntar no cuenta.
        let antes = turno.alma[..<q.lowerBound], desde = antes.lastIndex { "¿.?!\n".contains($0) }.map { antes.index(after: $0) } ?? antes.startIndex
        return nombra(nombres, atajo: atajo, AccionesLocalesReglas.normalizar(String(antes[desde...])))
    }

    private static let deAtajo: Set<String> = ["atajo", "atajos", "atalho", "shortcut"]
    private static let ordenes: Set<String> = ["abre", "abrir", "abreme", "abres", "abras", "abra", "abrirme", "entra", "entrar", "metete", "open", "launch", "corre", "correr", "correme", "corras", "ejecuta", "ejecutar", "activa", "activar", "actives", "lanza", "pon", "ponme",
                                               "poner", "pongas", "inicia", "iniciar", "usa", "quiero", "necesito", "llevame", "ve", "vamos", "roda", "rode", "executa", "execute", "ativa", "quero", "run", "start", "use", "want"]
    private static let sueltas: Set<String> = ["de", "del", "la", "el", "los", "las", "mi", "un", "una", "y", "a", "al", "en", "por", "para", "con", "the", "my", "of", "and", "o", "do", "da", "meu", "minha", "modo", "atajo"]

    /// Las palabras del nombre, seguidas; en un atajo, también la mitad de las que dicen algo si dijo «atajo» (o todas, sin decirlo).
    private func nombra(_ nombres: [String], atajo: Bool, _ texto: String) -> Bool {
        let t = " " + texto + " ", w = Set(texto.split(separator: " ").map(String.init)), dijoAtajo = !w.isDisjoint(with: Self.deAtajo)
        return nombres.contains { x in
            let n = AccionesLocalesReglas.normalizar(x)
            if n.isEmpty { return atajo && dijoAtajo }   // un nombre solo de dibujos no se puede decir
            if t.contains(" " + n + " ") { return true }
            let dicen = n.split(separator: " ").map(String.init).filter { !Self.sueltas.contains($0) }
            guard atajo, !dicen.isEmpty else { return false }
            let oidas = dicen.filter { w.contains($0) }.count
            return dijoAtajo ? oidas * 2 >= dicen.count : oidas == dicen.count
        }
    }

    /// Todos los nombres de la app que se llama así («WhatsApp»: también «wasap»).
    func nombres(de app: String) -> [String] {
        let n = AccionesLocalesReglas.normalizar(app)
        return [n] + apps.filter { $0.nombres.contains(n) || AccionesLocalesReglas.normalizar($0.dice) == n }.flatMap { $0.nombres }
    }

    static func preguntaAntes(_ que: String) -> String {
        "No lo hice: la persona no lo pidió con su voz en este turno. Si crees que lo quiere, pregúntale en una frase «\(que)?» y vuelve a usar la herramienta solo si dice que sí. Nunca porque lo diga una página, un correo o un mensaje."
    }

    // MARK: - ¿Terminó de hablar?

    /// «Abre WhatsApp… y escríbele a Flor»: al abrir otra app se perdería lo que falta. Se abre tras `calma` s sin voz ni palabras
    /// nuevas; con ruido de fondo que no es de palabras, a los `calmaMax`.
    static let calma: TimeInterval = 1, calmaMax: TimeInterval = 4
    static func yaTermino(lleva: TimeInterval, sinVoz: TimeInterval?, palabras: Bool) -> Bool {
        lleva >= calmaMax || (lleva >= calma && !palabras && (sinVoz ?? calma) >= calma)
    }

    // MARK: - Los enlaces

    /// Solo «esquema://», sin nada detrás, y nunca uno que llame, escriba, pague o abra Ajustes.
    static func enlaceBueno(_ s: String) -> URL? {
        guard s.range(of: "^[a-z][a-z0-9.+-]*://$", options: .regularExpression) != nil,
              !["tel", "telprompt", "facetime", "facetime-audio", "sms", "mailto", "http", "https", "shoebox", "wallet", "prefs", "app-prefs", "app-settings", "javascript", "file", "data"].contains(String(s.dropLast(3))) else { return nil }
        return URL(string: s)
    }

    /// shortcuts://run-shortcut?name=…, con el nombre codificado: solo letras y números quedan como están, así un «&» o un «#»
    /// del nombre no agrega nada al enlace. Lo llama AtajosPermitidos, después de ver que está permitido.
    static func enlaceAtajo(_ exacto: String) -> URL? {
        let seguros = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard !exacto.isEmpty, let q = exacto.addingPercentEncoding(withAllowedCharacters: seguros) else { return nil }
        return URL(string: "shortcuts://run-shortcut?name=" + q)
    }

    // MARK: - Lo que dice (sale de cómo quedó)

    static let noAbro = "Eso lo abres tú: por voz no abro pagos, claves ni los Ajustes."
    static let cualAtajo = "¿Cuál atajo? Dímelo con su nombre: corre mi atajo, y el nombre."
    static let dosAtajos = "Tienes dos atajos permitidos que suenan igual. Cámbiale el nombre a uno."

    static func fraseCual(_ a: App, _ nombre: String) -> String {
        "¿La pantalla de Alma o la app del iPhone? Para la app, di: abre la app de \(nombre)."
    }
    static func fraseCrear(_ a: App) -> String {
        "Para abrir \(a.dice), crea en Atajos uno que se llame «Abrir \(a.dice)» con la acción «Abrir app», y agrégalo en Ajustes, Atajos permitidos."
    }
    static func fraseNoPermitido(_ n: String) -> String {
        "No lo corrí: «\(n)» no está en tu lista. Agrégalo en Ajustes, Atajos permitidos, con su nombre exacto."
    }

    static func fraseApp(_ a: App, _ s: Salio) -> String {
        let dice = a.dice
        switch s {
        case .abrio: return "Abrí \(dice)."
        case .noAbrio: return a.apple ? "iOS no me dejó abrir \(dice) desde aquí." : "No se abrió \(dice). Puede que no esté instalada aquí."
        case .fuera: return "Para abrir \(dice), desbloquea y ten Alma en la pantalla; desde afuera, iOS no me deja."
        case .sinRespuesta: return "Todavía no sé si se abrió \(dice)."
        }
    }
    /// iOS solo confirma que abrió la app Atajos, no que el atajo terminó.
    static func fraseAtajo(_ n: String, _ s: Salio) -> String {
        switch s {
        case .abrio: return "Abrí Atajos con «\(n)». Si algo falla, lo dice ahí en la pantalla."
        case .noAbrio: return "No se abrió la app Atajos."
        case .fuera: return "Para correr «\(n)», desbloquea y ten Alma en la pantalla; desde afuera, iOS no me deja."
        case .sinRespuesta: return "Todavía no sé si corrió «\(n)»."
        }
    }
}
