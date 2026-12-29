import Foundation

/// Navegación por voz en el Navegador de Alma (Juan, 17-dic-2026; Decisión 084 del Hub): Juan abre una página, dice qué
/// busca y Alma encuentra en la navegación de la página la opción que más se parece y lo lleva ahí. Si llega a un inicio de
/// sesión, se lo muestra y se detiene («te toca a ti»). Aquí solo las reglas puras (se prueban solas: Pruebas/NavegadorVoz);
/// lo que escucha y toca está en NavegadorVoz.swift, y la tabla de elementos en el JS de las manos (ManosAlma.swift, «tabla»
/// e «ir»).
/// Ideas adaptadas, no copiadas (los dos repos se leyeron el 17-dic-2026):
///  · Freefall (github.com/walidboulanouar/freefall, MIT): atajos que no pasan por ningún modelo (instant.py); encontrar un
///    objetivo descrito por palabras y, si hay duda, una sola pregunta de opciones numeradas con «ninguna de estas»
///    (live/resolve.py); volver a comprobar el elemento justo antes de tocarlo (stale_target) y pararse en el muro del
///    inicio de sesión (needs_replan).
///  · OpenUltron (github.com/codeWithNitish01/OpenUltron, Apache 2.0): comandos instantáneos por patrones, sin modelo.
enum NavegadorVozReglas {

    // MARK: - Cómo se activa y cuánto escucha

    // Juan eligió (17-dic-2026) la entrada: un botón «Navega con la voz» en el mismo lugar y del mismo tamaño que el
    // obturador de la Cámara de Alma, en vertical y en horizontal (ObturadorReglas.lugar y ObturadorReglas.lado: si el
    // obturador se mueve, este botón se mueve con él). Decisión 084.

    /// La pausa que cierra lo dicho, y lo más que se escucha.
    static let silencioFin: TimeInterval = 1.3
    /// Cuando lo dicho a medias ya apunta a algo seguro (un atajo, o una opción clara de la página): basta una pausa corta.
    static let silencioPronto: TimeInterval = 0.7
    static let escuchaMax: TimeInterval = 12
    /// Lo que se espera a la IA del Hub cuando hay duda; si no contesta, va la mejor por puntaje.
    static let esperaHub: TimeInterval = 4

    // MARK: - Palabras

    /// Minúsculas, sin acentos (la ñ queda n) y sin signos.
    static func llano(_ s: String) -> String {
        let a = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        let solo = a.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(solo).split(separator: " ").joined(separator: " ")
    }

    /// Palabras que no dicen qué se busca.
    static let vacias: Set<String> = ["el", "la", "los", "las", "un", "una", "unos", "unas", "de", "del", "al", "a", "en", "y", "o",
        "por", "para", "con", "sin", "que", "mi", "mis", "tu", "tus", "su", "sus", "lo", "le", "me", "se", "es", "esta", "este",
        "favor", "porfa", "alma", "pagina", "seccion", "parte", "boton", "enlace", "opcion", "donde", "como", "the", "of", "to", "and"]

    static func palabras(_ s: String) -> [String] {
        llano(s).split(separator: " ").map(String.init).filter { !vacias.contains($0) && !$0.isEmpty }
    }

    /// Lo que Juan dice, sin la forma de pedirlo: «llévame a precios» → «precios».
    static func consulta(_ dicho: String) -> String {
        var t = " " + llano(dicho) + " "
        let pedir = ["por favor", "alma", "llevame a", "llevame", "quiero ver", "quiero ir a", "quiero", "necesito ver", "necesito",
                     "muestrame", "ensename", "abre", "abrir", "ve a", "ir a", "vamos a", "entra a", "entrar a", "busca", "buscar", "buscame",
                     "encuentra", "donde esta", "donde estan", "donde puedo", "donde se", "como llego a", "dame", "pon", "la seccion de",
                     "la pagina de", "el boton de", "el enlace de", "la parte de", "la opcion de", "en esta pagina", "aqui"]
        for p in pedir { t = t.replacingOccurrences(of: " " + p + " ", with: " ") }
        return t.split(separator: " ").joined(separator: " ")
    }

    /// Sinónimos simples (en los dos sentidos) para que «precios» encuentre «Tarifas».
    static let sinonimos: [[String]] = [
        ["precio", "precios", "tarifa", "tarifas", "pricing", "planes", "plan", "costo", "costos"],
        ["contacto", "contactanos", "contactar", "contact", "escribenos", "ayuda", "soporte", "support", "help"],
        ["factura", "facturas", "facturacion", "facturar", "invoice", "invoices", "billing", "recibos", "comprobantes"],
        ["cuenta", "perfil", "account", "profile"],
        ["entrar", "login", "acceder", "ingresar", "iniciar", "sesion", "signin"],
        ["carrito", "cesta", "bolsa", "cart", "basket"],
        ["pedido", "pedidos", "ordenes", "orden", "orders", "compras"],
        ["inicio", "home", "principal", "portada"],
        ["preguntas", "faq", "frecuentes", "dudas"],
        ["reserva", "reservas", "reservaciones", "booking", "bookings"],
        ["citas", "cita", "turno", "turnos", "agenda", "agendar"],
        ["tramites", "tramite", "gestiones", "servicios"],
        ["descargas", "descargar", "documentos", "formularios"],
    ]
    static func mismaFamilia(_ a: String, _ b: String) -> Bool {
        sinonimos.contains { $0.contains(a) && $0.contains(b) }
    }
    /// ¿Esta palabra de la página es la que se dijo? Igual, la misma raíz (5 letras: «factura» y «facturación»), o sinónimo.
    static func coincide(_ dicha: String, _ dePagina: String) -> Bool {
        if dicha == dePagina { return true }
        if dicha.count >= 4, dePagina.count >= 4 {
            let n = min(5, dicha.count, dePagina.count)
            if dicha.prefix(n) == dePagina.prefix(n) { return true }
        }
        return mismaFamilia(dicha, dePagina)
    }

    // MARK: - Atajos sin modelo

    enum Atajo: Equatable { case atras, adelante, recargar, arriba, abajo, principio, final, buscarEnPagina(String), cancelar }

    static func atajo(_ dicho: String) -> Atajo? {
        var t = llano(dicho)
        for p in ["alma ", "por favor ", "oye "] where t.hasPrefix(p) { t.removeFirst(p.count) }
        if t.hasSuffix(" por favor") { t.removeLast(" por favor".count) }
        let es = { (frases: [String]) in frases.contains(t) }
        if es(["atras", "ve atras", "hacia atras", "regresa", "regresar", "vuelve", "volver", "anterior", "pagina anterior", "vuelve atras"]) { return .atras }
        if es(["adelante", "ve adelante", "hacia adelante", "siguiente pagina", "avanza"]) { return .adelante }
        if es(["recarga", "recargar", "recarga la pagina", "actualiza", "actualizar", "actualiza la pagina", "refresca", "refrescar"]) { return .recargar }
        if es(["al principio", "hasta arriba", "arriba del todo", "ve al principio", "al inicio de la pagina"]) { return .principio }
        if es(["al final", "hasta abajo", "abajo del todo", "ve al final", "al final de la pagina"]) { return .final }
        if es(["arriba", "sube", "subir", "ve arriba", "mas arriba"]) { return .arriba }
        if es(["abajo", "baja", "bajar", "mas abajo", "sigue bajando"]) { return .abajo }
        if es(["cancela", "cancelar", "nada", "olvidalo", "dejalo", "para", "alto", "no"]) { return .cancelar }
        for p in ["busca en la pagina ", "busca en esta pagina ", "buscar en la pagina ", "buscar en esta pagina ", "encuentra en la pagina ", "encuentra en esta pagina "] where t.hasPrefix(p) {
            let q = String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
            if !q.isEmpty { return .buscarEnPagina(q) }
        }
        return nil
    }

    // MARK: - Candidatos

    /// Un elemento de la tabla del JS: el número vive en el mundo de la app (la página no lo ve).
    struct Elemento: Equatable {
        var id: String
        var rol: String
        var nombre: String
        /// «modal», «menu», «nav», «oculto» (un enlace de un menú cerrado) o "".
        var zona: String = ""
        /// La ruta del enlace (sin el dominio), si es enlace.
        var ruta: String = ""
        /// La misma, entera y sin abrir: solo para limpiarla antes de mandarla (paraHub).
        var camino: String = ""
        /// Compra, paga, envía, borra o confirma (el mismo `riesgo` de las manos): nunca se toca por voz.
        var riesgo: Bool = false
        var sensible: Bool = false
        /// Dónde estaba en la página (px desde arriba; −1 si no se sabe): el JS comprueba antes de tocar que no se movió.
        var y: Double = -1
        /// El sitio al que lleva, si es otro (sin «www.»): en los resultados de un buscador, cada sitio.
        var dominio: String = ""
    }

    /// Cuánto se parece un elemento a lo dicho: la parte de las palabras dichas que están en su nombre o su ruta (0…1), más
    /// un poco si el nombre es justo lo dicho o si está en el menú, menos si es un campo. Puede pasar de 1: así «Facturas»
    /// gana a «Facturación electrónica» cuando se dijo «facturas».
    static func puntaje(_ dichas: [String], _ e: Elemento) -> Double {
        guard !dichas.isEmpty, !e.sensible else { return 0 }
        let deNombre = palabras(e.nombre)
        let deRuta = palabras(e.ruta.replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " "))
        let todas = deNombre + deRuta
        guard !todas.isEmpty else { return 0 }
        let halladas = dichas.filter { d in todas.contains { coincide(d, $0) } }.count
        guard halladas > 0 else { return 0 }
        var p = Double(halladas) / Double(dichas.count)
        // El nombre entero es lo que se dijo (corto y sin palabras de más): más seguro.
        let sobran = deNombre.filter { w in !dichas.contains { coincide($0, w) } }.count
        if !deNombre.isEmpty && sobran == 0 { p += 0.12 } else if sobran > 4 { p -= 0.08 }
        switch e.zona {
        case "nav", "menu": p += 0.08
        case "modal": p += 0.05
        case "oculto": p += 0.03
        default: break
        }
        if e.rol == "campo" || e.rol == "contraseña" || e.rol == "lista" { p -= 0.3 }
        return max(0, p)
    }

    enum Decision: Equatable { case ir(Elemento), dudar([Elemento]), ninguna }
    static let umbral = 0.62, minimo = 0.34, margen = 0.15, opcionesMax = 5

    static func decidir(_ dicho: String, _ elementos: [Elemento]) -> Decision {
        let q = palabras(consulta(dicho))
        guard !q.isEmpty else { return .ninguna }
        var vistos = Set<String>()
        let orden = elementos.map { ($0, puntaje(q, $0)) }
            .filter { $0.1 >= minimo }
            .sorted { $0.1 > $1.1 }
            .filter { par in vistos.insert(llano(par.0.nombre) + "|" + par.0.ruta).inserted }
        guard let primero = orden.first else { return .ninguna }
        let segundo = orden.dropFirst().first?.1 ?? 0
        if primero.1 >= umbral && primero.1 - segundo >= margen { return .ir(primero.0) }
        return .dudar(Array(orden.prefix(opcionesMax).map { $0.0 }))
    }

    /// La respuesta de la IA del Hub: 1…n es una opción; 0, «ninguna» o algo raro es ninguna.
    static func elegido(_ n: Int, de ops: [Elemento]) -> Elemento? {
        guard n >= 1, n <= ops.count else { return nil }
        return ops[n - 1]
    }

    /// Las opciones numeradas para el Hub: solo el rol, el nombre y la ruta (nada de lo que se escribe en la página).
    /// `direccion` y `texto` son las de Direcciones: se limpia primero y se corta después.
    static func paraHub(_ ops: [Elemento], direccion: (String) -> String, texto: (String) -> String) -> [[String: Any]] {
        ops.enumerated().map { i, e in
            let r = direccion(e.camino.isEmpty ? e.ruta : e.camino)
            return ["n": i + 1, "rol": e.rol, "nombre": String(texto(e.nombre).prefix(70)), "ruta": String((r.removingPercentEncoding ?? r).prefix(80)), "zona": e.zona]
        }
    }

    /// El buscador del sitio, si hay: un campo que se llama buscar o search (nunca un campo sensible).
    static func buscador(_ elementos: [Elemento]) -> Elemento? {
        elementos.first { e in
            guard e.rol == "campo", !e.sensible, e.zona != "oculto" else { return false }
            let w = palabras(e.nombre + " " + e.ruta)
            return w.contains { ["buscar", "busca", "buscador", "busqueda", "search", "q", "encuentra"].contains($0) }
        }
    }

    // MARK: - Sin página: buscar en la web y abrir el sitio (Juan, 17-dic-2026: «muéstrame seguridad social de España»)

    /// ¿La pestaña no tiene una página propia? Vacía, en blanco o en el buscador (la pestaña nueva abre Google).
    static func sinPagina(_ direccion: String) -> Bool {
        guard let u = URL(string: direccion), let h = u.host?.lowercased(), !h.isEmpty else { return true }
        return esBuscador(h)
    }
    static func esBuscador(_ host: String) -> Bool {
        let h = host.lowercased()
        return ["google.", "bing.com", "duckduckgo.com", "search.yahoo.", "ecosia.org"].contains { h.hasPrefix($0) || h.contains("." + $0) }
    }

    /// ¿Es un sitio oficial? .gob.es, .gob.gt, .gov, .gov.uk, .gouv.fr, .go.jp, europa.eu… Solo para ordenar resultados (gana
    /// la terminación del gobierno). Si un sitio es seguro o no lo decide SitioSeguroReglas (Find by ALMA, Hub Decisión 097).
    static func oficial(_ dominio: String) -> Bool {
        let p = dominio.lowercased().split(separator: ".").map(String.init)
        guard p.count >= 2 else { return false }
        let gob: Set<String> = ["gob", "gov", "gouv", "govt", "go", "gub", "admin"]
        if gob.contains(p[p.count - 1]) || gob.contains(p[p.count - 2]) { return true }
        return dominio.lowercased().hasSuffix("europa.eu")
    }

    /// Países que se dicen y su dominio (el que se nombra gana en su país).
    static let paises: [String: String] = ["espana": "es", "guatemala": "gt", "mexico": "mx", "colombia": "co", "argentina": "ar",
        "chile": "cl", "peru": "pe", "ecuador": "ec", "salvador": "sv", "honduras": "hn", "nicaragua": "ni", "costa": "cr",
        "panama": "pa", "uruguay": "uy", "paraguay": "py", "bolivia": "bo", "venezuela": "ve", "francia": "fr", "italia": "it",
        "alemania": "de", "portugal": "pt", "inglaterra": "uk", "reino": "uk"]
    /// Palabras que no dicen qué sitio: «sitio oficial», «la web de…».
    static let deSitio: Set<String> = ["sitio", "web", "oficial", "portal", "pagina", "www", "com", "org", "net", "muestrame", "gobierno"]

    /// ¿La página del buscador trae resultados (enlaces a otros sitios)? Sin ellos: no hubo internet, o el buscador pidió
    /// otra cosa (aceptar cookies, «no soy un robot»).
    static func hayResultados(_ elementos: [Elemento]) -> Bool {
        elementos.contains { !$0.dominio.isEmpty && !esBuscador($0.dominio) && !$0.dominio.contains("google") }
    }

    /// El sitio que más se parece a lo pedido entre los resultados del buscador: las palabras en su nombre o su dominio, más
    /// si es oficial (gana un dominio como .gob.es) y si es del país que se dijo. Empates: el que el buscador puso antes.
    /// `todas`: en unos resultados que ya estaban abiertos, solo un sitio con todas las palabras (y del país, si se dijo);
    /// si no, se busca de nuevo.
    static func elegirSitio(_ dicho: String, _ elementos: [Elemento], todas: Bool = false) -> Elemento? {
        let q = palabras(consulta(dicho))
        let pais = q.compactMap { paises[$0] }.first
        let buscadas = q.filter { paises[$0] == nil && !deSitio.contains($0) }
        guard !buscadas.isEmpty else { return nil }
        var mejor: (Elemento, Double)?
        for e in elementos where !e.dominio.isEmpty && !esBuscador(e.dominio) && !e.dominio.contains("google") && !e.sensible && !e.riesgo {
            let suyas = palabras(e.nombre) + palabras(e.dominio.replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "-", with: " "))
            let halladas = buscadas.filter { d in suyas.contains { coincide(d, $0) } }.count
            guard halladas > 0 else { continue }
            if todas && (halladas < buscadas.count || pais.map { !e.dominio.lowercased().hasSuffix("." + $0) } == true) { continue }
            var p = Double(halladas) / Double(buscadas.count)
            if oficial(e.dominio) { p += 0.35 }
            if let pais, e.dominio.lowercased().hasSuffix("." + pais) { p += 0.2 }
            if p >= minimo, p > (mejor?.1 ?? 0) + 1e-9 { mejor = (e, p) }
        }
        return mejor?.0
    }

    /// Lo que falta buscar dentro del sitio, después de abrirlo: lo dicho sin lo que ya nombra al sitio ni el país.
    /// «muéstrame la vida laboral de la seguridad social de España» en seg-social.gob.es → «vida laboral».
    static func resto(_ dicho: String, sitio: Elemento) -> String {
        let suyas = palabras(sitio.nombre) + palabras(sitio.dominio.replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "-", with: " "))
        return palabras(consulta(dicho)).filter { d in paises[d] == nil && !deSitio.contains(d) && !suyas.contains { coincide(d, $0) } }
            .joined(separator: " ")
    }

    /// ¿Ya está ahí? Todo lo pedido (sin el país) está en el título o en el dominio de la página abierta.
    static func yaAqui(_ dicho: String, titulo: String, host: String) -> Bool {
        let q = palabras(consulta(dicho)).filter { paises[$0] == nil && !deSitio.contains($0) }
        guard !q.isEmpty else { return false }
        let suyas = palabras(titulo) + palabras(host.replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "-", with: " "))
        return q.allSatisfy { d in suyas.contains { coincide(d, $0) } }
    }

    /// ¿Pidió buscar en este mismo sitio? («busca horarios en esta página»): entonces el buscador del sitio, no la web.
    static func enEsteSitio(_ dicho: String) -> Bool {
        let t = " " + llano(dicho) + " "
        return [" en esta pagina ", " en este sitio ", " en esta web ", " aqui "].contains { t.contains($0) }
    }

    // MARK: - El inicio de sesión

    static let palabrasLogin = ["iniciar sesion", "inicia sesion", "inicio de sesion", "inicie sesion", "accede a tu cuenta",
                                "acceder", "ingresa", "ingresar", "identificate", "log in", "login", "sign in", "signin", "entrar a tu cuenta",
                                "entra a tu cuenta", "banca en linea", "clave de acceso"]

    /// ¿La página es un inicio de sesión? Una contraseña o un código a la vista lo es siempre; si no, lo dice el título o el
    /// encabezado principal (no un botón «Iniciar sesión» del menú, que hay en casi todas las páginas).
    static func esLogin(clave: Bool, codigo: Bool, titulos: String) -> Bool {
        if clave || codigo { return true }
        let t = " " + llano(titulos) + " "
        return palabrasLogin.contains { t.contains(" " + $0 + " ") }
    }

    /// ¿Juan pidió justo el inicio de sesión? Llegar ahí es llegar (y ahí se detiene).
    static func pideLogin(_ dicho: String) -> Bool {
        let t = " " + llano(dicho) + " "
        return palabrasLogin.contains { t.contains(" " + $0 + " ") } || palabras(dicho).contains("entrar")
    }

    // MARK: - Lo que dice

    static let fraseLogin = "Aquí está el inicio de sesión. Te toca a ti."
    static func fraseRiesgo(_ nombre: String) -> String { "Lo encontré: «" + corto(nombre, 40) + "». Eso cambia, paga, envía o borra: mejor tócalo tú." }
    /// Lo que cambia la cuenta (no lo que paga, envía o borra) sí se puede hacer con la voz: se pregunta y se espera el sí.
    static func frasePregunta(_ nombre: String) -> String { "«" + corto(nombre, 40) + "» puede cambiar tu cuenta. ¿Lo toco? Toca el micrófono y di «sí»." }
    static let fraseNoLoToco = "Está bien, no lo toco."
    /// Una pregunta sin contestar: vale poco rato, una sola vez y solo en la misma página.
    struct Pregunta: Equatable { var elemento: Elemento; var que: String; var direccion: String; var hasta: Date }
    static let preguntaVale: TimeInterval = 30
    /// Lo que se contestó: sí, no, o nil (dijo otra cosa: la pregunta se olvida y se hace lo nuevo).
    static func contesta(_ dicho: String) -> Bool? {
        let t = llano(dicho)
        if ["si", "si por favor", "si tocalo", "si hazlo", "si dale", "claro", "claro que si", "tocalo", "hazlo", "dale", "yes"].contains(t) { return true }
        if ["no", "no gracias", "no lo toques", "cancela", "cancelar", "mejor no"].contains(t) { return false }
        return nil
    }
    static func sigueValiendo(_ p: Pregunta, direccion: String, ahora: Date) -> Bool { !p.direccion.isEmpty && p.direccion == direccion && ahora <= p.hasta }
    static func fraseLlegada(nombre: String, titulo: String) -> String {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Listo: abrí «" + corto(nombre) + "»." : "Listo: estás en «" + corto(t) + "»."
    }
    static func fraseIgual(_ nombre: String) -> String { "Toqué «" + corto(nombre) + "», pero la página se ve igual." }
    static func fraseNinguna(_ dicho: String) -> String {
        let q = consulta(dicho)
        return "No encontré «" + corto(q.isEmpty ? dicho : q) + "» en esta página."
    }
    static let fraseBuscador = "No lo vi en el menú: lo busqué en el buscador del sitio."
    static let fraseNoOi = "No te oí. Toca de nuevo y dime qué buscas."
    static let fraseTapado = "Algo tapa esa opción en la página. Ciérralo y vuelve a pedírmelo."
    static func fraseYaAqui(_ titulo: String) -> String {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Ya estás ahí." : "Ya estás en «" + corto(t) + "»."
    }
    // Lo que no salió (cortas, dicen qué hacer; en un solo lugar para que suenen igual)
    static let fraseMicOcupado = "El micrófono lo está usando otro modo de Alma. Apágalo y vuelve a intentar."
    static let fraseSinDictado = "El dictado del iPhone no está disponible ahora."
    static let frasePermisos = "Activa el micrófono y el dictado para Alma en Ajustes del iPhone."
    static let fraseMicNo = "No pude abrir el micrófono. Vuelve a tocar en un momento."
    static let fraseSinRespuesta = "La página no contestó. Espera a que cargue y vuelve a pedírmelo."
    static let fraseCambio = "La página cambió mientras buscaba. Vuelve a pedírmelo."
    static let fraseSinAtras = "No hay página anterior."
    static let fraseSinAdelante = "No hay página siguiente."
    static let fraseNoBusca = "No pude buscar en esta página."
    static let fraseBuscandoWeb = "Lo busco en la web…"
    static let fraseSinResultados = "No me llegaron resultados de la web. Revisa el internet y vuelve a pedírmelo."
    static func fraseSinSitio(_ dicho: String) -> String {
        let q = consulta(dicho)
        return "Te dejo los resultados de «" + corto(q.isEmpty ? dicho : q) + "»: no vi un sitio claro."
    }
    static func fraseSitioSinResto(sitio: String, resto: String) -> String {
        "Abrí «" + corto(sitio, 32) + "», pero no encontré «" + corto(resto, 32) + "» en su menú."
    }

    static func corto(_ s: String, _ max: Int = 48) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > max ? String(t.prefix(max - 1)) + "…" : t
    }
}
