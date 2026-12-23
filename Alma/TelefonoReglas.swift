import Foundation

/// Maneja el teléfono con la voz, parte 1 (Juan, 23-dic-2026: «Alma maneja el teléfono con la voz, nuestro Skydive»). Qué se
/// pidió, por reglas de código: sin modelo y sin red. Lógica pura, con sus pruebas en Pruebas/Telefono. Quien lo hace:
/// Telefono.swift, igual con señal y sin señal. Lo usan la voz local (ClaudioLocal), el Modo calle y AccionesLocales.
/// · Cuatro cosas: llamar o FaceTime a un contacto, dejar un mensaje LISTO (la persona toca Enviar), ir a un lugar en Mapas,
///   Google Maps o Waze, y el brillo de la pantalla. iOS no deja tocar dentro de otra app: no se promete más que eso.
/// · Alma nunca llama ni manda sola: iOS pregunta «¿Llamar?» y el mensaje queda escrito para que la persona lo revise y lo
///   envíe. Por eso esto no es un mensaje a terceros de Alma (CLAUDIO.md §6): lo manda la persona, desde su teléfono.
/// · Solo frases que dicen «desde MI teléfono»: «llama a Gabriel», «mándale un WhatsApp a Flor» o «llévame a casa» siguen
///   yendo al Hub (ahí Alma llama o escribe desde su número, o pide el transporte). Aquí entran «quiero llamar a…»,
///   «márcale a… desde mi teléfono», «FaceTime a…», «… desde mi WhatsApp que…», «llévame a… en Waze», «sube el brillo».
/// · La frase ENTERA tiene que ser una de estas. Una negación («no le marques…»), un nombre de más de 4 palabras o con «y»,
///   «que»… no coinciden: sigue el camino de siempre.
/// · Los enlaces salen solo de aquí y todo lo que llevan va codificado (solo letras y números quedan como están).
struct TelefonoReglas {

    enum Mapa: String, Equatable {
        case apple, google, waze
        var dice: String { switch self { case .apple: return "Mapas"; case .google: return "Google Maps"; case .waze: return "Waze" } }
    }

    enum Brillo: Equatable { case subir, bajar, nivel(Double) }

    enum Pedido: Equatable {
        /// nombre: como lo deja AccionesLocalesReglas.normalizar (se busca en Contactos).
        case llamar(nombre: String, video: Bool)
        /// texto: tal como lo dijo (con acentos), sin la parte del pedido.
        case mensaje(nombre: String, texto: String, whatsapp: Bool)
        case ir(destino: String, mapa: Mapa)
        case brillo(Brillo)
    }

    enum Entendido: Equatable {
        case hacer(Pedido)
        /// Se entendió, pero falta un dato: se dice esto y no se hace nada.
        case decir(String)
    }

    // MARK: - Entender

    /// «Desde mi teléfono» y parecidos: lo que dice que lo hace el teléfono de la persona y no Alma desde su número.
    static let mio = "(?:desde|con|en|por|from|on|do|pelo|no) (?:mi|el|my|meu|o meu|o) (?:telefono|celular|cel|movil|iphone|ipad|linea|numero|phone|cell|telemovel)"
    static let verbosLlamar = "(?:llama|llamale|llamame|llamar|llamarle|marca|marcale|marcame|marcar|marcarle|hazle una llamada|hazme una llamada|haz una llamada|call|liga|ligar|liga para|ligue)"
    /// Solo «quiero»: «tengo que llamar a Gabriel mañana» es un recordatorio y va al Hub.
    static let quieroLlamar = "(?:quiero|i want to|quero) (?:llamar|llamarle|marcar|marcarle|call|ligar|ligar para)"
    static let facetime = "(?:facetime|face time|facetaim)"
    static let verbosMensaje = "(?:manda|mandale|envia|enviale|escribe|escribele|send|text|manda pra|envia pra|escreve pra|escreve para)"
    static let quieroMensaje = "(?:quiero|i want to|quero) (?:mandarle|mandar|enviarle|enviar|escribirle|escribir|send|text|mandar pra|escrever pra)"
    static let queMensaje = "(?:un |una |a |o |uma )?(?:mensaje de texto|mensaje|mensajito|sms|texto|whatsapp|whats|wasap|guasap|imessage|message|text|mensagem)"
    /// Por dónde sale el mensaje, dicho por la persona: el suyo.
    static let canal = "(?:" + mio + "|(?:desde|con|en|por|from|on|do|pelo) (?:mi|my|meu|o meu) (?:whatsapp|whats|wasap|guasap|imessage|mensajes|messages)|por (?:sms|imessage|mensaje de texto)|by text|by sms)"
    static let verbosIr = "(?:llevame|llevarme|llevanos|navega|navegar|guiame|dame la ruta|dame direcciones|ruta|como llego|como llegar|quiero ir|vamos|take me|navigate|directions|me leva|leva me|vamos para)"
    static let enMapa = "(?:en|con|por|usando|with|in|using|no|pelo) (?:el |la |the |o )?(waze|google maps|mapas de google|google mapas|apple maps|mapas de apple|mapas|maps)"
    static let abreMapa = "(?:abre|abreme|usa|pon|ponme|open|use|abra|abrir) (?:el |la |the |o )?(waze|google maps|mapas de google|google mapas|apple maps|mapas de apple|mapas|maps)"
    /// Lo largo primero: «a la oficina» deja «oficina», no «la oficina».
    static let a = "(?:rumbo a la|rumbo al|rumbo a|a la|al|a|hasta la|hasta el|hasta|hacia la|hacia el|hacia|para la|para el|para o|para a|para|to|ate|pra)"
    /// Lo que no puede estar en un nombre ni en un destino (además de prohibido_en_nombre de acciones-locales.json).
    /// Claudio, Alma y Maricarmen se piden al Hub o a la llamada («quiero hablar con Claudio»); una hora o un día es un
    /// recordatorio («… a Gabriel mañana»).
    static let noEnNombre: Set<String> = ["desde", "por", "con", "para", "telefono", "celular", "whatsapp", "mensaje", "llamada", "diciendo", "diciendole", "facetime",
                                          "claudio", "alma", "maricarmen", "desarrollo", "equipo", "manana", "hoy", "luego", "tarde", "noche", "ahorita", "rato", "semana", "horas", "hora",
                                          "minutos", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo", "tomorrow", "today", "later", "amanha", "hoje"]
    static let negacion = "(?:no|nunca|jamas|dont|do not|never|nao|ni) "

    /// nil: no es de aquí (o hay duda): sigue el camino de siempre. `reglas`: las de acciones-locales.json (normalizar y pelar).
    func entender(_ dicho: String, reglas: AccionesLocalesReglas) -> Entendido? {
        let t = Self.pelar(AccionesLocalesReglas.normalizar(dicho), reglas)
        guard !t.isEmpty, Self.partes(Self.negacion + ".*", t) == nil else { return nil }
        if let b = brillo(t, reglas) { return b }
        if let m = mensaje(t, dicho, reglas) { return m }
        if let l = llamar(t, reglas) { return l }
        return ir(t, reglas)
    }

    private func llamar(_ t: String, _ reglas: AccionesLocalesReglas) -> Entendido? {
        let n = "(.+?)"
        // FaceTime: Alma no hace FaceTime, así que no hace falta «desde mi teléfono».
        let video = [
            "(?:haz|hazme|haz un|hazme un|hazle un|quiero hacer un|make a|do a|faz um)? ?(?:un |a |um )?" + Self.facetime + "(?: de video| de audio)? (?:a|al|con|with|to|para|com) " + n,
            Self.facetime + " " + n,
            "(?:" + Self.verbosLlamar + "|" + Self.quieroLlamar + ") (?:a |al |para )?" + n + " (?:por|con|en|on|by|with|pelo|no) " + Self.facetime,
            "(?:videollamada|video llamada|video call|videochamada) (?:a|al|con|with|to|para|com) " + n + " (?:por|con|en|on|by|with|pelo|no) " + Self.facetime,
        ]
        for f in video { if let p = Self.partes(f, t), let x = p[0] { return quien(x, reglas).map { Entendido.hacer(.llamar(nombre: $0, video: true)) } ?? Entendido.decir(Self.aQuien) } }
        let voz = [
            Self.quieroLlamar + " (?:a |al |para |o |a )?" + n + "(?: " + Self.mio + ")?",
            Self.verbosLlamar + " (?:a |al |para |o )?" + n + " " + Self.mio,
            Self.verbosLlamar + " " + Self.mio + " (?:a |al |para |o )?" + n,
        ]
        for f in voz { if let p = Self.partes(f, t), let x = p[0] { return quien(x, reglas).map { Entendido.hacer(.llamar(nombre: $0, video: false)) } } }
        return nil
    }

    private func mensaje(_ t: String, _ dicho: String, _ reglas: AccionesLocalesReglas) -> Entendido? {
        let n = "(.+?)", que = " (?:que|diciendo|diciendole|diciendoles|saying|that|dizendo) (.+)"
        let pide = "(?:" + Self.verbosMensaje + "|" + Self.quieroMensaje + ")"
        // El canal es obligatorio, salvo «quiero escribirle a…» (lo hace la persona): «mándale un WhatsApp a Flor» es de Alma.
        let formas = [
            pide + " (?:" + Self.queMensaje + " )?(?:a |al |para |to |pra )?" + n + " " + Self.canal + que,
            pide + " (?:" + Self.queMensaje + " )?" + Self.canal + " (?:a |al |para |to |pra )?" + n + que,
            pide + " (?:a |al |para |to |pra )?" + n + " (?:" + Self.queMensaje + " )?" + Self.canal + que,
            Self.quieroMensaje + " (?:" + Self.queMensaje + " )?(?:a |al |para |to |pra )?" + n + que,
        ]
        for f in formas {
            guard let x = Self.partes(f, t), let nombre = x[0] else { continue }
            guard let persona = quien(nombre, reglas) else { return nil }
            let antes = String(t[..<t.index(t.endIndex, offsetBy: -((x[1] ?? "").count))])
            guard let texto = Self.textoOriginal(dicho, queAntes: Self.cuantosQue(antes)), !texto.isEmpty else { return .decir(Self.queDigo) }
            // Solo lo de antes del texto: «… que abra WhatsApp» no lo vuelve un WhatsApp.
            let whatsapp = Self.partes(".*\\b(?:whatsapp|whats|wasap|guasap)\\b.*", antes) != nil
            return .hacer(.mensaje(nombre: persona, texto: texto, whatsapp: whatsapp))
        }
        return nil
    }

    private func ir(_ t: String, _ reglas: AccionesLocalesReglas) -> Entendido? {
        let d = "(.+?)"
        let formas: [(String, Int, Int)] = [   // (regla, paréntesis del destino, paréntesis de la app)
            (Self.verbosIr + " " + Self.a + " " + d + " " + Self.enMapa, 0, 1),
            (Self.abreMapa + " (?:y |para |and |e )?(?:" + Self.verbosIr + "|ir|navegar|llegar|go|ir para) " + Self.a + " " + d, 1, 0),
            (Self.abreMapa + " " + Self.a + " " + d, 1, 0),
        ]
        for (f, iD, iM) in formas {
            guard let x = Self.partes(f, t), let dest = x[iD], let app = x[iM] else { continue }
            let w = dest.split(separator: " ").map(String.init)
            guard !w.isEmpty, w.count <= 8, !w.contains(where: { ["y", "and", "e", "luego", "despues", "then", "que"].contains($0) }) else { return nil }
            let mapa: Mapa = app.contains("waze") ? .waze : app.contains("google") ? .google : .apple
            return .hacer(.ir(destino: dest, mapa: mapa))
        }
        return nil
    }

    private func brillo(_ t: String, _ reglas: AccionesLocalesReglas) -> Entendido? {
        let br = "(?:el |al |la |the |o )?(?:brillo|brightness)(?: de la pantalla| de pantalla| del telefono| da tela| of the screen)?"
        if Self.partes("(?:sube|subele|subir|aumenta|aumentale|mas|turn up|increase|more|aumente|mais) " + br + "|" + br + " (?:mas alto|arriba|up)", t) != nil { return .hacer(.brillo(.subir)) }
        if Self.partes("(?:baja|bajale|bajar|reduce|reducele|menos|turn down|decrease|less|lower|abaixa|diminui|menos) " + br + "|" + br + " (?:mas bajo|abajo|down)", t) != nil { return .hacer(.brillo(.bajar)) }
        guard let p = Self.partes("(?:pon|ponme|pone|deja|dejame|cambia|set|put|coloca|ajusta)? ?" + br + " (?:al|a|en|to|at|no|em|para) (?:el |la |o )?(.+?)(?: por ciento| porciento| percent| %| por cento)?", t), let x = p[0] else { return nil }
        if ["maximo", "tope", "todo", "full", "max", "maximum", "maximo posible"].contains(x) { return .hacer(.brillo(.nivel(1))) }
        if ["minimo", "min", "minimum", "lo mas bajo"].contains(x) { return .hacer(.brillo(.nivel(0.05))) }
        if ["mitad", "medio", "half", "metade"].contains(x) { return .hacer(.brillo(.nivel(0.5))) }
        guard let v = Self.numero(x, reglas), v >= 0, v <= 100 else { return .decir(Self.cuantoBrillo) }
        return .hacer(.brillo(.nivel(max(0.05, v / 100))))
    }

    /// «cincuenta», «50», «setenta y cinco», «cien». nil: no es un número.
    static func numero(_ x: String, _ reglas: AccionesLocalesReglas) -> Double? {
        if let v = Double(x.replacingOccurrences(of: "_", with: ".")) { return v }
        if ["cien", "ciento", "hundred", "one hundred", "cem"].contains(x) { return 100 }
        let w = x.split(separator: " ").map(String.init).filter { !["y", "and", "e"].contains($0) }
        guard !w.isEmpty, w.count <= 2 else { return nil }
        var s = 0.0
        let mas: [String: Double] = ["setenta": 70, "ochenta": 80, "seventy": 70, "eighty": 80, "oitenta": 80]
        for p in w { guard let v = reglas.datos.numeros[p] ?? mas[p] else { return nil }; s += v }
        return s
    }

    /// El nombre, si parece un nombre: 1 a 4 palabras, sin «y», «que», «desde»…
    private func quien(_ n: String, _ reglas: AccionesLocalesReglas) -> String? {
        var w = n.split(separator: " ").map(String.init)
        while let p = w.first, ["a", "al", "para", "o", "to", "pra", "mi", "my", "meu", "minha"].contains(p) { w.removeFirst() }
        guard !w.isEmpty, w.count <= reglas.datos.max_palabras_nombre,
              !w.contains(where: { reglas.datos.prohibido_en_nombre.contains($0) || Self.noEnNombre.contains($0) }) else { return nil }
        return w.joined(separator: " ")
    }

    /// Sin «Alma», «por favor»… (acciones-locales.json), en cualquier orden.
    private static func pelar(_ crudo: String, _ reglas: AccionesLocalesReglas) -> String {
        var t = crudo, previo = ""
        while t != previo {
            previo = t; t = reglas.pelar(t)
            for q in ["bueno", "a ver", "pues", "oye"] where t.hasPrefix(q + " ") { t = String(t.dropFirst(q.count + 1)) }
        }
        return t
    }

    // MARK: - El texto del mensaje, tal como lo dijo

    /// Cuántas veces dice «que» (o «diciendo»…) antes del texto, ya normalizado.
    static func cuantosQue(_ antes: String) -> Int {
        antes.split(separator: " ").filter { ["que", "diciendo", "diciendole", "diciendoles", "saying", "that", "dizendo"].contains(String($0)) }.count
    }

    /// Lo que va después del «que» número `queAntes` en lo que dijo, con sus acentos y mayúsculas. Hasta 500 caracteres.
    static func textoOriginal(_ dicho: String, queAntes: Int) -> String? {
        guard queAntes >= 1, let re = try? NSRegularExpression(pattern: "\\b(?:qu[eé]|diciendo|diciéndole|diciendole|diciéndoles|diciendoles|saying|that|dizendo)\\b", options: [.caseInsensitive]) else { return nil }
        let ns = dicho as NSString
        let ms = re.matches(in: dicho, range: NSRange(location: 0, length: ns.length))
        guard ms.count >= queAntes else { return nil }
        let m = ms[queAntes - 1]
        var s = ns.substring(from: m.range.location + m.range.length).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).subtracting(CharacterSet(charactersIn: "?!¿¡.")))
        // «… por favor» y «gracias» al final son para Alma, no para la otra persona.
        for q in [", por favor", " por favor", ", gracias", " gracias", ", please", " please"] {
            if s.lowercased().hasSuffix(q) { s = String(s.dropLast(q.count)) }
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:")))
        guard !s.isEmpty else { return nil }
        if s.count > 500 { s = String(s.prefix(500)) }
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    // MARK: - Contactos (Telefono.swift los lee; aquí solo se elige)

    struct Contacto: Equatable {
        var nombre: String, pila: String, apodo: String
        /// (etiqueta de iOS, número como está guardado)
        var telefonos: [(String, String)]
        static func == (a: Contacto, b: Contacto) -> Bool { a.nombre == b.nombre && a.pila == b.pila && a.apodo == b.apodo && a.telefonos.map { $0.1 } == b.telefonos.map { $0.1 } }
    }

    enum Eleccion: Equatable {
        case uno(nombre: String, numero: String)
        /// Varios se llaman así: sus nombres (hasta 3).
        case varios([String])
        case ninguno
        case sinNumero(String)
    }

    /// El contacto que nombró: primero el nombre completo o el apodo exacto, después el nombre de pila, después «empieza con».
    static func elegir(_ dicho: String, en contactos: [Contacto]) -> Eleccion {
        let n = AccionesLocalesReglas.normalizar(dicho)
        guard !n.isEmpty else { return .ninguno }
        let norm: (String) -> String = AccionesLocalesReglas.normalizar
        let pasos: [(Contacto) -> Bool] = [
            { norm($0.nombre) == n || (!$0.apodo.isEmpty && norm($0.apodo) == n) },
            { norm($0.pila) == n },
            { norm($0.nombre).hasPrefix(n + " ") },
        ]
        for p in pasos {
            var vistos = Set<String>()
            let hay = contactos.filter(p).filter { vistos.insert(norm($0.nombre)).inserted }
            if hay.count == 1 {
                guard let num = numero(de: hay[0]) else { return .sinNumero(hay[0].nombre) }
                return .uno(nombre: hay[0].nombre, numero: num)
            }
            if hay.count > 1 { return .varios(Array(hay.prefix(3).map { $0.nombre })) }
        }
        return .ninguno
    }

    /// El celular primero (Mobile, iPhone, móvil); si no, el primero que tenga.
    static func numero(de c: Contacto) -> String? {
        let buenos = c.telefonos.filter { !soloNumero($0.1).isEmpty }
        let cel = buenos.first { e in ["mobile", "iphone", "movil", "celular", "cel"].contains { e.0.lowercased().contains($0) } }
        return (cel ?? buenos.first).map { soloNumero($0.1) }
    }

    /// Solo dígitos, con «+» si empezaba así.
    static func soloNumero(_ s: String) -> String {
        let d = s.filter { $0.isASCII && $0.isNumber }
        return s.trimmingCharacters(in: .whitespaces).hasPrefix("+") && !d.isEmpty ? "+" + d : d
    }

    /// Para WhatsApp: el número internacional sin «+». `pais`: el código del país del teléfono (Locale), para los números
    /// guardados sin él. nil: no se sabe; WhatsApp abre con el texto y la persona elige el chat.
    static func numeroInternacional(_ num: String, pais: String?) -> String? {
        let d = num.filter { $0.isNumber }
        if num.hasPrefix("+") { return d.count >= 8 ? d : nil }
        if d.hasPrefix("00") { return d.count >= 10 ? String(d.dropFirst(2)) : nil }
        guard let p = pais.flatMap({ codigos[$0] }), let largo = largos[p], d.count == largo else { return nil }
        return p + d
    }
    static let codigos = ["GT": "502", "ES": "34", "US": "1", "MX": "52", "SV": "503", "HN": "504", "CR": "506", "NI": "505", "PA": "507", "CO": "57"]
    static let largos = ["502": 8, "34": 9, "1": 10, "52": 10, "503": 8, "504": 8, "506": 8, "505": 8, "507": 8, "57": 10]

    // MARK: - Los enlaces (solo de aquí; todo va codificado)

    private static let seguros = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    static func codificar(_ s: String) -> String? { s.addingPercentEncoding(withAllowedCharacters: seguros) }

    /// tel: o facetime: con solo dígitos (y «+»): iOS pregunta antes de llamar.
    static func enlaceLlamar(_ numero: String, video: Bool) -> URL? {
        let n = soloNumero(numero)
        guard n.filter({ $0.isNumber }).count >= 3 else { return nil }
        return URL(string: (video ? "facetime:" : "tel:") + n)
    }

    /// Mensajes o WhatsApp con el texto escrito: no se envía; la persona toca Enviar.
    static func enlaceMensaje(_ numero: String, texto: String, whatsapp: Bool, pais: String?) -> URL? {
        guard let q = codificar(texto), !q.isEmpty else { return nil }
        if whatsapp {
            if let i = numeroInternacional(numero, pais: pais) { return URL(string: "whatsapp://send?phone=" + i + "&text=" + q) }
            return URL(string: "whatsapp://send?text=" + q)
        }
        let n = soloNumero(numero)
        guard n.filter({ $0.isNumber }).count >= 3 else { return nil }
        return URL(string: "sms:" + n + "&body=" + q)
    }

    static func enlaceIr(_ destino: String, _ m: Mapa) -> URL? {
        guard let q = codificar(destino), !q.isEmpty else { return nil }
        switch m {
        case .apple: return URL(string: "maps://?daddr=" + q + "&dirflg=d")
        case .google: return URL(string: "comgooglemaps://?daddr=" + q + "&directionsmode=driving")
        case .waze: return URL(string: "waze://?q=" + q + "&navigate=yes")
        }
    }

    /// El brillo nuevo (0 a 1): sube o baja un cuarto.
    static func brilloNuevo(_ b: Brillo, actual: Double) -> Double {
        switch b {
        case .subir: return min(1, actual + 0.25)
        case .bajar: return max(0.05, actual - 0.25)
        case .nivel(let v): return min(1, max(0.05, v))
        }
    }

    // MARK: - Lo que dice (sale de cómo quedó)

    enum Salio: Equatable { case abrio, noAbrio, fuera, sinRespuesta }

    static let aQuien = "¿A quién? Dime su nombre como lo tienes en tus contactos."
    static let queDigo = "¿Qué le escribo? Dímelo así: mándale un mensaje desde mi teléfono a Gabriel que voy tarde."
    static let cuantoBrillo = "¿A cuánto? Por ejemplo: brillo al cincuenta por ciento."
    static let sinPermiso = "Para buscar a alguien en tus contactos, dale permiso a Alma en Ajustes, Alma, Contactos."
    static let noArme = "No pude armar eso. Dímelo de otra forma."

    static func fraseEleccion(_ e: Eleccion, dicho: String) -> String? {
        switch e {
        case .uno: return nil
        case .ninguno: return "No encontré a «\(dicho)» en tus contactos."
        case .sinNumero(let n): return "\(n) no tiene número en tus contactos."
        case .varios(let ns): return "Tengo a " + lista(ns) + ". Dime el nombre con apellido."
        }
    }

    private static func lista(_ ns: [String]) -> String {
        ns.count <= 1 ? (ns.first ?? "") : ns.dropLast().joined(separator: ", ") + " y " + ns.last!
    }

    static func fraseLlamar(_ nombre: String, video: Bool, _ s: Salio) -> String {
        let que = video ? "un FaceTime" : "una llamada"
        switch s {
        case .abrio: return "Listo: toca \(video ? "FaceTime" : "Llamar") para hablar con \(nombre)."
        case .noAbrio: return "iOS no me dejó hacer \(que) a \(nombre) desde aquí."
        case .fuera: return "Para hacer \(que), desbloquea y ten Alma en la pantalla; desde afuera, iOS no me deja."
        case .sinRespuesta: return "Todavía no sé si salió \(que) a \(nombre)."
        }
    }

    static func fraseMensaje(_ nombre: String, whatsapp: Bool, conNumero: Bool, _ s: Salio) -> String {
        let app = whatsapp ? "WhatsApp" : "Mensajes"
        switch s {
        case .abrio: return whatsapp && !conNumero ? "Te dejé el mensaje escrito en WhatsApp: elige a \(nombre) y tócale Enviar." : "Te dejé el mensaje para \(nombre) escrito en \(app). Revísalo y tócale Enviar."
        case .noAbrio: return whatsapp ? "No se abrió WhatsApp. Puede que no esté instalado aquí." : "iOS no me dejó abrir Mensajes desde aquí."
        case .fuera: return "Para dejarte el mensaje, desbloquea y ten Alma en la pantalla; desde afuera, iOS no me deja."
        case .sinRespuesta: return "Todavía no sé si se abrió \(app)."
        }
    }

    static func fraseIr(_ destino: String, _ m: Mapa, _ s: Salio) -> String {
        switch s {
        case .abrio: return "Abrí \(m.dice) rumbo a \(destino)."
        case .noAbrio: return m == .apple ? "iOS no me dejó abrir Mapas desde aquí." : "No se abrió \(m.dice). Puede que no esté instalada aquí."
        case .fuera: return "Para abrir \(m.dice), desbloquea y ten Alma en la pantalla; desde afuera, iOS no me deja."
        case .sinRespuesta: return "Todavía no sé si se abrió \(m.dice)."
        }
    }

    static func fraseBrillo(_ v: Double) -> String {
        "Brillo al \(Int((v * 100).rounded())) por ciento."
    }

    // MARK: - Regla

    /// La frase entera contra una expresión: lo que tomó cada paréntesis. nil: no es esa.
    static func partes(_ regla: String, _ t: String) -> [String?]? {
        guard let re = try? NSRegularExpression(pattern: "^(?:" + regla + ")$"),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (1..<max(1, m.numberOfRanges)).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } }
    }
}
