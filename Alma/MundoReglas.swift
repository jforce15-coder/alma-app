import Foundation

/// Un solo orden para todo lo de la persona (Juan, 26-dic-2026: «un solo sistema de clasificación que abarque todo lo de la
/// persona… que se adapte a la persona»; specs/2026-12-26-un-solo-orden). Dos niveles y nada más: Mundo › Carpeta. Una página,
/// una foto, un archivo, un correo o una conversación son la misma cosa aquí: una Pieza con su lugar.
///
///  · Los mundos salen de lo que la persona ya tiene (proponer). De fábrica solo hay unos neutros, y se ven cuando tienen algo.
///  · Un álbum o una carpeta que ya existe se respeta entero: conserva su nombre y lo de adentro, y solo gana un lugar.
///  · Lo que la persona corrige gana siempre y enseña. Lo que no está claro queda «por confirmar», con una sugerencia.
///  · Lo que abren Los 4, las manos o la Macro no entra: una Pieza pide el sello DeLaPersona, que solo da Rastro.
///
/// Lógica pura del Núcleo común (solo Foundation): no borra ni mueve ningún original, y nada sale del teléfono.
/// Lo guarda MundosGuardados. Pruebas: Pruebas/Mundo/main.swift.
enum MundoReglas {

    // MARK: - Las palabras del orden

    /// De qué está hecha una pieza.
    enum Tipo: String, Codable { case pagina, foto, video, archivo, correo, conversacion }

    /// Dónde vive el original.
    enum Fuente: String, Codable { case navegador, fotos, archivos, icloud, drive, correo, alma, asistente }

    /// Quién la abrió o la trajo. Un solo caso a propósito: lo de un agente no se puede ni escribir.
    enum Quien: String, Codable { case persona }

    struct Mundo: Codable, Equatable, Identifiable {
        var id: String
        var nombre: String
        /// Lo creó o lo aceptó la persona. Los neutros de fábrica, no.
        var tuyo: Bool
    }

    /// Un álbum, una carpeta o un proyecto que la persona ya tenía. `ref` es su identificador allá: aquí nunca se cambia.
    struct Original: Codable, Equatable {
        enum Clase: String, Codable { case album, carpeta, proyecto }
        var fuente: Fuente
        var ref: String
        var nombre: String
        var clase: Clase
        /// Cuántas cosas tiene adentro (para ordenar lo que se propone).
        var cuantas = 0
        var idCarpeta: String { "org:" + fuente.rawValue + ":" + ref }
    }

    /// Una carpeta vive en un mundo y no tiene otra carpeta arriba: un tercer nivel no se puede escribir.
    struct Carpeta: Codable, Equatable, Identifiable {
        var id: String
        var nombre: String
        var mundo: String
        /// El álbum o la carpeta que respeta. nil: nació aquí.
        var original: Original?
        /// La persona eligió su mundo: Alma ya no la mueve.
        var puesta = false
        var confianza = 1.0
    }

    /// El lugar de una pieza. Con carpeta, el mundo es el de la carpeta: si la carpeta cambia de mundo, lo de adentro va con ella.
    enum Lugar: Codable, Hashable { case mundo(String), carpeta(String) }

    /// Una cosa de la persona. Solo guarda cómo llegar al original (`ref`), nunca una copia.
    struct Pieza: Codable, Equatable, Identifiable {
        let tipo: Tipo
        let fuente: Fuente
        let ref: String
        let quien: Quien
        var titulo: String
        var fecha: Date
        /// El álbum o la carpeta de donde viene (Original.idCarpeta), si viene de uno.
        var dentroDe: String?
        var id: String { MundoReglas.id(tipo, ref) }

        init(_ tipo: Tipo, fuente: Fuente, ref: String, titulo: String, fecha: Date, dentroDe: String? = nil, sello: DeLaPersona) {
            self.tipo = tipo; self.fuente = fuente; self.ref = ref; self.titulo = titulo; self.fecha = fecha; self.dentroDe = dentroDe
            quien = sello.quien
        }
    }

    static func id(_ tipo: Tipo, _ ref: String) -> String { tipo.rawValue + ":" + ref }

    // MARK: - Quién la abrió

    /// La prueba de que algo es de la persona. Fuera de este archivo no se puede crear: lo da Rastro (una página).
    /// Lo que llegue de Fotos, Archivos o Drive tendrá su propia puerta aquí, cuando toque (tickets 2 a 5).
    struct DeLaPersona: Equatable {
        let quien: Quien
        fileprivate init() { quien = .persona }
    }

    /// Lo que las manos de Alma hacen sin tocar la página. Cualquier otra orden, también una nueva, cuenta como del agente.
    static let soloMiran: Set<String> = ["leer", "medir", "estado", "enlaces", "texto", "tarjetas", "tabla", "senalar", "limpiar"]

    /// Quién movió por última vez una pestaña. Lo de la persona se demuestra: su dedo en la página (un toque de verdad, que
    /// ninguna orden de JavaScript puede fingir), lo que escribió en la barra o un enlace que tocó en otra app. Sin esa prueba, o
    /// si un agente actuó cerca, la página no se clasifica: mejor que falte una a que entre una de Los 4.
    struct Rastro: Equatable {
        enum Paso { case enlace, formulario, otra, vuelta }
        private var dedo: Date?
        private var pedida: Date?
        private var agente: Date?

        /// Un clic abre en seguida; un formulario tarda lo que se tarda en llenarlo.
        static let trasDedo: TimeInterval = 5
        static let trasDedoFormulario: TimeInterval = 180
        static let trasPedir: TimeInterval = 10
        /// Lo que puede tardar en abrirse algo que tocó un agente (NavegadorReglas.topeDespues).
        static let sombra: TimeInterval = NavegadorReglas.topeDespues

        init() {}

        mutating func toco(_ ahora: Date) { dedo = ahora }
        mutating func actuoAgente(_ ahora: Date) { agente = ahora; pedida = nil }
        /// Escribió en la barra y le dio a ir: es suya, aunque un agente acabara de actuar.
        mutating func escribio(_ ahora: Date) { pedida = ahora; agente = nil }
        /// Un enlace que llegó de otra app: si un agente acababa de actuar, pudo abrirlo él.
        mutating func llego(_ ahora: Date) { if !cercaDeAgente(ahora) { pedida = ahora } }

        private func cercaDeAgente(_ t: Date) -> Bool { agente.map { $0 > t.addingTimeInterval(-Rastro.sombra) } ?? false }

        /// El sello para la página que se está abriendo, o nil. `prestada`: la pestaña la tienen Los 4.
        func sello(_ paso: Paso, prestada: Bool, ahora: Date) -> DeLaPersona? {
            // Volver, recargar o despertar una pestaña no es abrir algo nuevo.
            guard !prestada, paso != .vuelta else { return nil }
            if let p = pedida, (0...Rastro.trasPedir).contains(ahora.timeIntervalSince(p)) { return DeLaPersona() }
            let tope = paso == .formulario ? Rastro.trasDedoFormulario : Rastro.trasDedo
            guard let d = dedo, (0...tope).contains(ahora.timeIntervalSince(d)), !cercaDeAgente(d) else { return nil }
            return DeLaPersona()
        }
    }

    // MARK: - Qué páginas entran

    /// La página lista para guardar, o nil si no entra nunca: bancos, entrar, contraseñas, pagos, correo web, páginas de Spacio AM,
    /// aparatos de la casa y resultados del buscador. La dirección va sin usuario, sin lo de después del ? y sin el #.
    static func pagina(_ url: String, titulo: String, buscador: Bool, fecha: Date, sello: DeLaPersona) -> Pieza? {
        guard NavegadorReglas.seGuarda(url), let limpia = NavegadorReglas.sinParametros(url), let u = URL(string: limpia),
              let host = u.host?.lowercased(), !NavegadorReglas.esDeSpacio(host), !esPrivada(host: host, ruta: u.path, titulo: titulo),
              !(buscador && esResultados(u.path)), !seAbrePorSuConsulta(url) else { return nil }
        return Pieza(.pagina, fuente: .navegador, ref: limpia, titulo: tituloLimpio(titulo, url: limpia), fecha: fecha, sello: sello)
    }

    /// Hay páginas que son su «?»: un video es watch?v=…, un artículo es ?id=… Como lo del ? no se guarda, su dirección ya no
    /// llevaría a ella: no entran, para que tocar una página guardada siempre la abra.
    private static func seAbrePorSuConsulta(_ url: String) -> Bool {
        (URLComponents(string: url)?.queryItems ?? []).contains { ["v", "id", "p", "q", "s", "list", "item", "pid", "sku", "story_fbid", "page_id"].contains($0.name.lowercased()) }
    }

    /// Los resultados de un buscador: sin el ? no dicen nada, y el título lleva lo que se buscó.
    private static func esResultados(_ ruta: String) -> Bool {
        let primera = ruta.split(separator: "/").first.map { $0.lowercased() } ?? ""
        return ["", "search", "url", "imgres", "images", "videos", "news", "html", "webhp"].contains(primera)
    }

    /// Ante la duda es privada: que falte una página de noticias sobre bancos no le hace daño a nadie.
    static func esPrivada(host: String, ruta: String, titulo: String) -> Bool {
        let partes = host.lowercased().split(separator: ".").map(String.init)
        // Una dirección sin dominio es un aparato de la casa (el router, una cámara).
        guard partes.count >= 2, !host.contains(":"), partes.last?.contains(where: { $0.isLetter }) == true else { return true }
        if partes.dropLast().contains(where: { sitiosPrivados.contains($0) }) { return true }   // sin la terminación: .id es un país
        if partes.contains(where: { p in trozosPrivados.contains { p.contains($0) } }) { return true }
        let r = palabras(ruta), t = palabras(titulo)
        if !Set(r).isDisjoint(with: rutasPrivadas) || !Set(t).isDisjoint(with: titulosPrivados) { return true }
        let rs = " " + r.joined(separator: " ") + " ", ts = " " + t.joined(separator: " ") + " "
        return frasesPrivadas.contains { rs.contains(" " + $0 + " ") || ts.contains(" " + $0 + " ") }
    }

    private static let trozosPrivados = ["bank", "banco", "banca", "banrural", "bantrab", "credomatic", "paypal", "wallet", "creditunion"]
    private static let sitiosPrivados: Set<String> = [
        "bbva", "santander", "hsbc", "citi", "chase", "wellsfargo", "capitalone", "americanexpress", "amex", "visa", "mastercard", "bac", "bi",
        "gyt", "ing", "revolut", "wise", "n26", "venmo", "zellepay", "bizum", "nequi", "daviplata", "mercadopago", "klarna", "stripe",
        "coinbase", "binance", "kraken",
        "login", "signin", "accounts", "account", "auth", "sso", "oauth", "id", "secure", "checkout", "pay", "pago", "pagos", "payments", "billing",
        "mail", "webmail", "outlook", "correo", "1password", "bitwarden", "lastpass", "dashlane"]
    private static let rutasPrivadas: Set<String> = [
        "login", "signin", "signup", "logout", "auth", "oauth", "oauth2", "authorize", "sso", "saml", "otp", "2fa", "mfa", "password", "passwords",
        "passwd", "contrasena", "reset", "recover", "recuperar", "token", "magic", "verify", "verificar", "confirm", "confirmar", "activate",
        "activar", "invite", "invitacion", "unsubscribe", "checkout", "payment", "payments", "pay", "pago", "pagos", "pagar", "billing",
        "tarjeta", "tarjetas", "wallet", "banco", "bank", "banking"]
    private static let titulosPrivados: Set<String> = [
        "login", "signin", "password", "passwords", "contrasena", "contrasenas", "checkout", "otp", "banco", "bank", "banking", "banca"]
    private static let frasesPrivadas = ["sign in", "log in", "iniciar sesion", "inicia sesion", "inicio de sesion", "codigo de verificacion",
                                         "verification code", "finalizar compra", "metodo de pago", "payment method", "datos de pago"]

    /// El título sin correos ni números largos (teléfonos, cuentas, pedidos). Sin título, el sitio.
    static func tituloLimpio(_ titulo: String, url: String) -> String {
        let t = titulo.replacingOccurrences(of: "\\S+@\\S+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\+?\\d(?:[ .()-]?\\d){5,}", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–—|·:"))
        return String(NavegadorReglas.nombrePestana(titulo: t, url: url).prefix(120))
    }

    // MARK: - Los mundos

    static let porOrdenar = Mundo(id: "por-ordenar", nombre: "Por ordenar", tuyo: false)

    /// Los de fábrica: neutros, para cualquiera. Los de verdad salen de lo que la persona ya tiene (proponer) y de lo que ella crea.
    private static let fabrica: [(mundo: Mundo, palabras: Set<String>)] = [
        (Mundo(id: "familia", nombre: "Familia", tuyo: false),
         ["familia", "family", "mama", "papa", "hijo", "hija", "bebe", "baby", "abuela", "abuelo", "boda", "wedding", "cumpleanos", "birthday",
          "escuela", "colegio", "crianza", "parenting"]),
        (Mundo(id: "trabajo", nombre: "Trabajo", tuyo: false),
         ["trabajo", "work", "oficina", "office", "cliente", "client", "reunion", "meeting", "proyecto", "project", "presentacion", "contrato",
          "contract", "negocio", "business", "empleo", "job", "marketing", "propuesta"]),
        (Mundo(id: "casa", nombre: "Casa", tuyo: false),
         ["casa", "home", "hogar", "mueble", "furniture", "sofa", "cocina", "kitchen", "receta", "recipe", "jardin", "garden", "decoracion",
          "bano", "lampara", "remodelacion", "limpieza"]),
        (Mundo(id: "salud", nombre: "Salud", tuyo: false),
         ["salud", "health", "medico", "doctor", "clinica", "clinic", "hospital", "ejercicio", "workout", "yoga", "dieta", "nutricion",
          "nutrition", "sintoma", "medicina", "sueno", "gimnasio", "gym"]),
        (Mundo(id: "dinero", nombre: "Dinero", tuyo: false),
         ["dinero", "money", "factura", "invoice", "recibo", "receipt", "impuesto", "tax", "seguro", "insurance", "inversion", "investment",
          "presupuesto", "budget", "ahorro", "hipoteca", "mortgage"]),
        (Mundo(id: "viajes", nombre: "Viajes", tuyo: false),
         ["viaje", "travel", "trip", "vuelo", "flight", "hotel", "aeropuerto", "airport", "itinerario", "itinerary", "playa", "beach",
          "vacaciones", "vacation", "pasaporte", "passport", "tren", "turismo", "tourism"]),
        (Mundo(id: "compras", nombre: "Compras", tuyo: false),
         ["compra", "shopping", "tienda", "shop", "store", "oferta", "deal", "precio", "price", "zapato", "shoe", "ropa", "clothing", "envio", "carrito"]),
        (Mundo(id: "aprender", nombre: "Aprender", tuyo: false),
         ["curso", "course", "tutorial", "clase", "lesson", "libro", "book", "guia", "guide", "universidad", "university", "aprender", "learn",
          "wikipedia", "documentacion", "documentation"]),
        (Mundo(id: "tiempo-libre", nombre: "Tiempo libre", tuyo: false),
         ["pelicula", "movie", "serie", "musica", "music", "cancion", "song", "juego", "game", "concierto", "concert", "futbol", "football",
          "deporte", "sport", "podcast", "receso"])
    ]

    // MARK: - Lo guardado

    /// Una pieza con su lugar.
    struct Ficha: Codable, Equatable {
        var pieza: Pieza
        var lugar: Lugar
        /// A dónde iría, si no está claro (solo mientras está por confirmar).
        var sugerido: Lugar?
        var confianza: Double
        var motivo: Motivo
    }

    /// Por qué quedó ahí (la pantalla lo dirá con palabras).
    enum Motivo: String, Codable { case persona, original, aprendido, nombre, palabras, nada }

    struct Estado: Codable, Equatable {
        var mundos: [Mundo] = [porOrdenar] + fabrica.map { $0.mundo }
        var carpetas: [Carpeta] = []
        var piezas: [String: Ficha] = [:]
        /// Lo que la persona corrigió, por pieza. Aparte de `piezas`: se recuerda aunque la pieza salga y vuelva.
        var correcciones: [String: Lugar] = [:]
        /// Lo que esas correcciones enseñan: por sitio, cuántas veces a cada lugar.
        var aprendido: [String: [Lugar: Int]] = [:]
        /// La persona apagó que se guarden sus páginas: lo de antes sigue, lo nuevo no entra.
        var apagado = false
        init() {}
    }

    static func mundo(de l: Lugar, _ e: Estado) -> String {
        switch l {
        case .mundo(let m): return m
        case .carpeta(let c): return e.carpetas.first { $0.id == c }?.mundo ?? porOrdenar.id
        }
    }
    static func existe(_ l: Lugar, _ e: Estado) -> Bool {
        switch l {
        case .mundo(let m): return e.mundos.contains { $0.id == m }
        case .carpeta(let c): return e.carpetas.contains { $0.id == c }
        }
    }
    /// «Casa › Cocina», o «Casa» si está suelta en su mundo.
    static func ruta(_ l: Lugar, _ e: Estado) -> String {
        let m = e.mundos.first { $0.id == mundo(de: l, e) }?.nombre ?? porOrdenar.nombre
        if case .carpeta(let c) = l, let x = e.carpetas.first(where: { $0.id == c }) { return m + " › " + x.nombre }
        return m
    }
    /// Los mundos que se enseñan: los de la persona siempre; los demás, solo con algo adentro. «Por ordenar», al final.
    static func visibles(_ e: Estado) -> [Mundo] {
        let usados = Set(e.piezas.values.map { mundo(de: $0.lugar, e) } + e.carpetas.map { $0.mundo })
        let ver = e.mundos.filter { $0.tuyo || usados.contains($0.id) }
        return ver.filter { $0.tuyo } + ver.filter { !$0.tuyo && $0.id != porOrdenar.id } + ver.filter { $0.id == porOrdenar.id }
    }
    static func porConfirmar(_ e: Estado) -> [Ficha] {
        e.piezas.values.filter { $0.confianza < umbral }.sorted { ($0.pieza.fecha, $0.pieza.id) > ($1.pieza.fecha, $1.pieza.id) }
    }

    // MARK: - Cómo se ve

    /// Las tres formas de ver lo mismo (Juan, 26-dic-2026: «que tal vez el default sea carpetas, pero que también haya un toggle… en
    /// la parte de arriba»). Solo cambia cómo se dibuja: el orden de abajo es uno. El valor guardado no se renombra.
    enum Vista: String, CaseIterable, Identifiable {
        case carpetas, barra, estantes
        var id: String { rawValue }
        var nombre: String {
            switch self { case .carpetas: return "Carpetas"; case .barra: return "Barra"; case .estantes: return "Estantes" }
        }
        static let deFabrica = Vista.carpetas
        /// La que eligió la última vez; si no eligió, o no se entiende, la de fábrica.
        static func guardada(_ s: String?) -> Vista { s.flatMap { Vista(rawValue: $0) } ?? deFabrica }
    }

    /// Todo ya repartido, para dibujar cualquiera de las tres vistas sin volver a contar.
    struct Tablero: Equatable {
        var estado: Estado
        var mundos: [Mundo]
        var porConfirmar: [Ficha]
        /// Lo de cada mundo, lo más nuevo primero.
        var deMundo: [String: [Ficha]]

        init(_ e: Estado) {
            estado = e
            mundos = MundoReglas.visibles(e)
            porConfirmar = MundoReglas.porConfirmar(e)
            let casa = Dictionary(e.carpetas.map { ($0.id, $0.mundo) }, uniquingKeysWith: { a, _ in a })
            deMundo = Dictionary(grouping: e.piezas.values.sorted { ($0.pieza.fecha, $0.pieza.id) > ($1.pieza.fecha, $1.pieza.id) }) { f in
                switch f.lugar { case .mundo(let m): return m; case .carpeta(let c): return casa[c] ?? porOrdenar.id }
            }
        }

        func todo(_ mundo: String) -> [Ficha] { deMundo[mundo] ?? [] }
        func carpetas(_ mundo: String) -> [Carpeta] { estado.carpetas.filter { $0.mundo == mundo } }
        func dentro(_ carpeta: Carpeta) -> [Ficha] { todo(carpeta.mundo).filter { $0.lugar == .carpeta(carpeta.id) } }
        /// Las que están en el mundo sin carpeta.
        func sueltas(_ mundo: String) -> [Ficha] { todo(mundo).filter { $0.lugar == .mundo(mundo) } }

        /// Buscar en todo: cada palabra tiene que estar en el título, el sitio o el lugar.
        func buscar(_ q: String) -> [Ficha] {
            let ps = palabras(q)
            guard !ps.isEmpty else { return [] }
            return mundos.flatMap { todo($0.id) }.filter { f in
                let t = palabras([f.pieza.titulo, f.pieza.ref, ruta(f.lugar, estado)].joined(separator: " "))
                return ps.allSatisfy { p in t.contains { $0.hasPrefix(p) } }
            }
        }
    }

    /// El color de cada mundo, siempre el mismo. Todos aguantan letra blanca (la prueba lo mide).
    static let colores: [UInt32] = [0x7F4334, 0x3F4A5E, 0x7A3F4C, 0x2F5B63, 0x5A5638, 0x3D5943, 0x5E4A6B, 0x6B4A2F, 0x35566E]
    static let colorPorOrdenar: UInt32 = 0x5F5957
    static func color(_ mundo: String) -> UInt32 {
        if mundo == porOrdenar.id { return colorPorOrdenar }
        if let i = fabrica.firstIndex(where: { $0.mundo.id == mundo }) { return colores[i % colores.count] }
        return colores[mundo.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 9973 } % colores.count]
    }
    /// Su símbolo del sistema.
    static func simbolo(_ mundo: String) -> String {
        ["familia": "heart", "trabajo": "briefcase", "casa": "house", "salud": "cross.case", "dinero": "banknote", "viajes": "airplane",
         "compras": "bag", "aprender": "book", "tiempo-libre": "music.note", porOrdenar.id: "tray"][mundo] ?? "circle.hexagongrid"
    }

    // MARK: - A dónde va

    /// Con menos que esto no se acomoda sola: queda en «Por ordenar» con su sugerencia.
    static let umbral = 0.7

    struct Veredicto: Equatable {
        var lugar: Lugar
        var sugerido: Lugar?
        var confianza: Double
        var motivo: Motivo
    }

    /// LA regla de a dónde va una pieza. En orden: lo que la persona corrigió, el álbum o la carpeta de donde viene, y lo que dicen
    /// sus correcciones, los nombres de sus mundos y carpetas y las palabras. Si dos mundos distintos están igual de claros, pregunta.
    static func clasificar(_ p: Pieza, en e: Estado) -> Veredicto {
        if let l = e.correcciones[p.id], existe(l, e) { return Veredicto(lugar: l, sugerido: nil, confianza: 1, motivo: .persona) }
        if let c = p.dentroDe, e.carpetas.contains(where: { $0.id == c }) {
            return Veredicto(lugar: .carpeta(c), sugerido: nil, confianza: 1, motivo: .original)
        }
        var opciones = porTexto(p.titulo + " " + (p.tipo == .pagina ? textoDe(p.ref) : ""), e, conCarpetas: true)
        if let s = sitio(p), let votos = e.aprendido[s]?.filter({ existe($0.key, e) }), let (l, n) = votos.max(by: { ($0.value, clave($1.key)) < ($1.value, clave($0.key)) }) {
            let total = votos.values.reduce(0, +)
            opciones.append((l, (n >= 2 ? 0.9 : 0.75) * Double(n) / Double(total), .aprendido))
        }
        return decidir(opciones, e)
    }

    private typealias Opcion = (lugar: Lugar, confianza: Double, motivo: Motivo)

    private static func clave(_ l: Lugar) -> String {
        switch l { case .mundo(let m): return "m" + m; case .carpeta(let c): return "c" + c }
    }

    private static func decidir(_ opciones: [Opcion], _ e: Estado) -> Veredicto {
        let nada = Lugar.mundo(porOrdenar.id)
        // Con la misma confianza, primero la carpeta (es más precisa) y luego siempre en el mismo orden.
        let orden = opciones.sorted { a, b in
            if a.confianza != b.confianza { return a.confianza > b.confianza }
            return clave(a.lugar) < clave(b.lugar)
        }
        guard let mejor = orden.first else { return Veredicto(lugar: nada, sugerido: nil, confianza: 0, motivo: .nada) }
        let m = mundo(de: mejor.lugar, e)
        let choca = orden.contains { $0.confianza >= umbral && mundo(de: $0.lugar, e) != m }
        let confianza = choca ? min(mejor.confianza, 0.5) : mejor.confianza
        if confianza >= umbral { return Veredicto(lugar: mejor.lugar, sugerido: nil, confianza: confianza, motivo: mejor.motivo) }
        return Veredicto(lugar: nada, sugerido: mejor.lugar, confianza: confianza, motivo: mejor.motivo)
    }

    private static func porTexto(_ texto: String, _ e: Estado, conCarpetas: Bool) -> [Opcion] {
        let t = Set(palabras(texto))
        guard !t.isEmpty else { return [] }
        var salen: [Opcion] = []
        for m in e.mundos where m.tuyo && nombra(m.nombre, t) { salen.append((.mundo(m.id), 0.85, .nombre)) }
        if conCarpetas {
            for c in e.carpetas where nombra(c.nombre, t) {
                // Una sola palabra («Casa», «2023») se parece a muchas cosas: solo sugiere.
                salen.append((.carpeta(c.id), palabras(c.nombre).count >= 2 ? 0.85 : 0.6, .nombre))
            }
        }
        for f in fabrica where e.mundos.contains(where: { $0.id == f.mundo.id }) {
            let n = f.palabras.filter { t.contains($0) || t.contains($0 + "s") || t.contains($0 + "es") }.count
            if n > 0 { salen.append((.mundo(f.mundo.id), n == 1 ? 0.5 : n == 2 ? 0.75 : 0.85, .palabras)) }
        }
        return salen
    }

    /// ¿Están todas las palabras del nombre?
    private static func nombra(_ nombre: String, _ t: Set<String>) -> Bool {
        let n = palabras(nombre)
        return !n.isEmpty && n.contains { $0.count >= 3 } && t.isSuperset(of: n)
    }

    /// En minúsculas, sin acentos y partido en palabras.
    static func palabras(_ s: String) -> [String] {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func textoDe(_ url: String) -> String {
        guard let u = URL(string: url) else { return "" }
        return NavegadorReglas.sitioPestana(url) + " " + u.path
    }

    /// Con qué se recuerda una corrección para otras piezas parecidas: en una página, su sitio.
    private static func sitio(_ p: Pieza) -> String? {
        guard p.tipo == .pagina, let h = URL(string: p.ref)?.host else { return nil }
        return NavegadorReglas.Tope.base(h)
    }

    /// Pone la pieza en su lugar (o la actualiza si ya estaba).
    static func meter(_ p: Pieza, en e: Estado) -> Estado {
        guard !(e.apagado && p.tipo == .pagina) else { return e }
        let v = clasificar(p, en: e)
        var r = e
        r.piezas[p.id] = Ficha(pieza: p, lugar: v.lugar, sugerido: v.sugerido, confianza: v.confianza, motivo: v.motivo)
        return podar(r, hoy: p.fecha)
    }

    /// Las páginas tienen tope y vencen; las que la persona acomodó, no. Las fotos y lo demás no vencen: viven en su lugar de siempre.
    static let topePaginas = 1000
    static let diasPagina = 180
    static func podar(_ e: Estado, hoy: Date) -> Estado {
        var r = e
        let limite = hoy.addingTimeInterval(-Double(diasPagina) * 86_400)
        let sueltas = e.piezas.values.filter { $0.pieza.tipo == .pagina && $0.motivo != .persona }
            .sorted { ($0.pieza.fecha, $0.pieza.id) > ($1.pieza.fecha, $1.pieza.id) }
        for (i, f) in sueltas.enumerated() where i >= topePaginas || f.pieza.fecha < limite { r.piezas[f.pieza.id] = nil }
        return r
    }

    /// La página resultó privada después de abrirse (apareció una contraseña o una tarjeta): sale, y también su corrección.
    static func olvidarPagina(_ url: String, en e: Estado) -> Estado {
        guard let limpia = NavegadorReglas.sinParametros(url) else { return e }
        var r = e
        let i = id(.pagina, limpia)
        r.piezas[i] = nil
        r.correcciones[i] = nil
        return r
    }

    /// La persona borró sus páginas: salen todas, con lo que ella corrigió de cada una y lo aprendido de sus sitios. Sus mundos,
    /// sus carpetas y todo lo que no es una página se quedan.
    static func olvidarPaginas(_ e: Estado) -> Estado {
        var r = e
        r.piezas = e.piezas.filter { $0.value.pieza.tipo != .pagina }
        r.correcciones = e.correcciones.filter { !$0.key.hasPrefix(id(.pagina, "")) }
        r.aprendido = [:]
        return r
    }

    // MARK: - Los álbumes y las carpetas que ya existen

    /// Les da un lugar sin tocarlos: cada uno es una carpeta con su mismo nombre. Si ya estaba, conserva su mundo cuando lo
    /// eligió la persona, y sigue el nombre que tenga ahora allá. Sin mundo claro, queda en «Por ordenar», entero.
    static func respetar(_ originales: [Original], en e: Estado) -> Estado {
        var r = e
        for o in originales {
            if let i = r.carpetas.firstIndex(where: { $0.id == o.idCarpeta }) {
                r.carpetas[i].nombre = o.nombre
                r.carpetas[i].original = o
                if r.carpetas[i].puesta { continue }
                let v = decidir(porTexto(o.nombre, r, conCarpetas: false), r)
                r.carpetas[i].mundo = mundo(de: v.lugar, r)
                r.carpetas[i].confianza = v.confianza
            } else {
                let v = decidir(porTexto(o.nombre, r, conCarpetas: false), r)
                r.carpetas.append(Carpeta(id: o.idCarpeta, nombre: o.nombre, mundo: mundo(de: v.lugar, r), original: o, confianza: v.confianza))
            }
        }
        return r
    }

    /// Un mundo que Alma propone porque la persona ya usa ese nombre. No existe hasta que ella lo acepta (Cambio.nuevoMundo).
    struct Propuesta: Equatable {
        var nombre: String
        var fuentes: Int
        var cuantas: Int
    }
    static let topePropuestas = 6

    /// Los nombres que se repiten en dos lugares o más (un álbum y una carpeta de Drive) y los proyectos. Nada de «Descargas».
    static func proponer(_ originales: [Original], en e: Estado) -> [Propuesta] {
        let ya = Set(e.mundos.map { palabras($0.nombre) })
        var grupos: [[String]: [Original]] = [:]
        for o in originales {
            let k = nombreSinAnio(o.nombre)
            if k.contains(where: { $0.count >= 3 }), !ya.contains(k), Set(k).isDisjoint(with: genericas) { grupos[k, default: []].append(o) }
        }
        return grupos.values.compactMap { g -> Propuesta? in
            let fuentes = Set(g.map { $0.fuente }).count
            guard fuentes >= 2 || g.contains(where: { $0.clase == .proyecto }) else { return nil }
            let corto = g.map { $0.nombre }.min { ($0.count, $0) < ($1.count, $1) } ?? ""
            return Propuesta(nombre: corto, fuentes: fuentes, cuantas: g.reduce(0) { $0 + $1.cuantas })
        }
        .sorted { ($0.fuentes, $0.cuantas, $1.nombre) > ($1.fuentes, $1.cuantas, $0.nombre) }
        .prefix(topePropuestas).map { $0 }
    }

    private static func nombreSinAnio(_ n: String) -> [String] {
        palabras(n).filter { !($0.count == 4 && ($0.hasPrefix("19") || $0.hasPrefix("20")) && $0.allSatisfy { $0.isNumber }) }
    }
    private static let genericas: Set<String> = [
        "descargas", "downloads", "documentos", "documents", "capturas", "screenshots", "favoritos", "favorites", "recientes", "recents", "camara",
        "camera", "whatsapp", "instagram", "videos", "fotos", "photos", "selfies", "otros", "varios", "nueva", "untitled", "backup", "escritorio", "desktop"]

    // MARK: - Lo que la persona cambia

    enum Cambio: Equatable {
        /// Una pieza a otro lugar (o confirmar el sugerido: es lo mismo).
        case mover(pieza: String, a: Lugar)
        case moverCarpeta(String, aMundo: String)
        case nuevoMundo(id: String, nombre: String)
        case nuevaCarpeta(id: String, nombre: String, mundo: String)
        case renombrarMundo(String, nombre: String)
    }
    enum Rechazo: Error, Equatable { case sinNombre, repetido, noExiste }

    /// La única puerta de los cambios a mano. Nada de esto toca los originales.
    static func aplicar(_ c: Cambio, a e: Estado) throws -> Estado {
        var r = e
        switch c {
        case .mover(let pieza, let l):
            guard var f = r.piezas[pieza], existe(l, r) else { throw Rechazo.noExiste }
            if let s = sitio(f.pieza) {
                // Si cambia de idea, la corrección de antes ya no cuenta.
                if let antes = r.correcciones[pieza], let n = r.aprendido[s]?[antes] { r.aprendido[s]?[antes] = n > 1 ? n - 1 : nil }
                r.aprendido[s, default: [:]][l, default: 0] += 1
            }
            r.correcciones[pieza] = l
            f.lugar = l; f.sugerido = nil; f.confianza = 1; f.motivo = .persona
            r.piezas[pieza] = f
        case .moverCarpeta(let id, let m):
            guard let i = r.carpetas.firstIndex(where: { $0.id == id }), existe(.mundo(m), r) else { throw Rechazo.noExiste }
            r.carpetas[i].mundo = m; r.carpetas[i].puesta = true; r.carpetas[i].confianza = 1
        case .nuevoMundo(let id, let nombre):
            r.mundos.append(Mundo(id: id, nombre: try nombreLibre(nombre, r.mundos.map { $0.nombre }), tuyo: true))
        case .nuevaCarpeta(let id, let nombre, let m):
            guard existe(.mundo(m), r) else { throw Rechazo.noExiste }
            let n = try nombreLibre(nombre, r.carpetas.filter { $0.mundo == m }.map { $0.nombre })
            r.carpetas.append(Carpeta(id: id, nombre: n, mundo: m, original: nil, puesta: true))
        case .renombrarMundo(let id, let nombre):
            guard id != porOrdenar.id, let i = r.mundos.firstIndex(where: { $0.id == id }) else { throw Rechazo.noExiste }
            r.mundos[i].nombre = try nombreLibre(nombre, r.mundos.filter { $0.id != id }.map { $0.nombre })
            r.mundos[i].tuyo = true
        }
        return r
    }

    private static func nombreLibre(_ nombre: String, _ ocupados: [String]) throws -> String {
        let n = nombre.trimmingCharacters(in: .whitespacesAndNewlines), k = palabras(n)
        guard !k.isEmpty else { throw Rechazo.sinNombre }
        guard !ocupados.contains(where: { palabras($0) == k }) else { throw Rechazo.repetido }
        return n
    }
}
