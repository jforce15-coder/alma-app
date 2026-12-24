import Foundation

/// El navegador con Alma en la isla (Juan, 23-dic-2026: los botones de encima de la página «obstruyen lo que estamos viendo»
/// y «¿cómo hacemos ese pedido estando en el navegador?»; eligió «A · Una frase y se va» mirando el banco).
///   · Abajo, en su propio espacio (Juan, 24-dic-2026): un cuadro de texto siempre a la vista y, debajo, regresar, «Navega con
///     la voz» y pestañas (acostado y en iPad, un renglón). Al bajar la página se encoge a una línea.
///   · Arriba, la isla dice una frase y una sugerencia y se va sola. Al tocarla: el campo, tres sugerencias y cinco acciones.
/// Aquí están las decisiones, sin pantalla (la pinta NavegadorIsla.swift). Las sugerencias salen de la dirección, el título y
/// lo que cuenta Los4AyudaReglas.sondeo, todo en el aparato: no se manda nada ni se llama a la IA.
/// Se prueba sola: Pruebas/NavegadorIsla.
enum NavegadorIslaReglas {
    static let invitacion = "Pide, busca o navega"
    static let invitacionAbajo = "Busca, escribe una dirección o pide algo"

    // MARK: - Lo que se escribe

    enum Que: String { case nada, secreto, ir, buscar, alma }

    /// Con lo que empieza un pedido en una página abierta (además de lo que Los 4 ya toman como tarea).
    private static let deHacer = ["cambia", "actualiza", "responde", "contesta", "escribe", "reserva", "cancela", "pon", "quita", "agrega",
                                  "anade", "guarda", "revisa", "dime", "resume", "resumir", "explica", "traduce", "compara", "descarga",
                                  "haz", "hazme", "llena", "rellena", "completa", "sube", "borra", "elimina", "modifica", "corrige",
                                  "publica", "programa", "ayudame", "encuentra", "consigue", "copia", "saca", "marca", "dame"]
    private static let terminaciones = ["", "r", "me", "lo", "la", "le", "les", "los", "las", "melo", "mela", "rme", "rlo", "rla", "n"]
    private static func empiezaHaciendo(_ palabra: String) -> Bool {
        deHacer.contains { b in terminaciones.contains { palabra == b + $0 } }
            || ["buscalo", "buscala", "responder", "escribir", "poner", "hacer", "resumir", "traducir", "corregir", "conseguir", "subir", "anadir"].contains { palabra.hasPrefix($0) }
    }

    /// Una dirección se abre, una búsqueda se busca y un pedido va a Alma. Las otras lecturas quedan a la vista (lecturas).
    static func que(_ texto: String) -> Que {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        switch Los4ToqueReglas.clasificar(t, pareceSecreto: Los4AyudaReglas.pareceSecreto) {
        case .nada: return .nada
        case .secreto: return .secreto
        case .tarea: return .alma
        case .navegar: break
        }
        if t.rangeOfCharacter(from: .whitespacesAndNewlines) == nil, Los4ToqueReglas.esDireccion(t) { return .ir }
        if esLargo(t) { return .alma }
        let w = Los4ToqueReglas.sinAcentos(t).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard let primera = w.first else { return .buscar }
        if w.count >= 2, empiezaHaciendo(primera) { return .alma }
        return IntencionReglas.esTramite(t, voz: true) ? .alma : .buscar
    }

    /// Un texto pegado de varios renglones o de muchas palabras es un encargo, no una búsqueda.
    static let palabrasDeEncargo = 16, palabrasConRenglones = 6
    static func esLargo(_ t: String) -> Bool {
        let n = t.split(whereSeparator: \.isWhitespace).count
        let renglones = t.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }.count
        return n >= palabrasDeEncargo || (renglones >= 2 && n >= palabrasConRenglones)
    }
    /// Más largo no se corta en silencio: se dice.
    static func cabe(_ t: String) -> Bool { t.count <= Los4ToqueReglas.queMax }
    static let fraseLargo = "Es muy largo para un solo pedido. Déjalo en \(Los4ToqueReglas.queMax) letras o menos."

    /// El cuadro crece en renglones, así que «Ir» del teclado llega como un salto de renglón: un solo salto escrito es «Ir»; los
    /// que vienen dentro de un texto pegado se quedan.
    static func esIr(antes: String, ahora: String) -> Bool {
        if ahora == "\n" { return !antes.isEmpty }   // con todo seleccionado
        guard ahora.count == antes.count + 1 else { return false }
        let igual = zip(antes, ahora).prefix { $0 == $1 }.count
        let i = ahora.index(ahora.startIndex, offsetBy: igual)
        return ahora[i] == "\n" && ahora[ahora.index(after: i)...] == antes[antes.index(antes.startIndex, offsetBy: igual)...]
    }
    /// Lo que Juan escribió. Al tocar el cuadro de abajo sale la dirección de la página, seleccionada para reemplazarla: sin
    /// cambiarla, todavía no ha escrito nada.
    /// Con la dirección puesta y algo más al lado («https://… resume esto»), lo escrito es lo demás: esa dirección no se busca ni
    /// se manda entera (puede traer la sesión).
    static func escrito(_ texto: String, puesto: String) -> String {
        guard !puesto.isEmpty, texto.contains(puesto) else { return texto }
        if texto == puesto { return "" }
        guard texto.contains(where: \.isWhitespace) else { return texto }   // le agregó algo a la dirección
        return texto.replacingOccurrences(of: puesto, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// El pedido es para el sitio que Juan tenía delante al empezar a escribir.
    static func mismoSitio(alAbrir: String, ahora: String) -> Bool { alAbrir == ahora }
    static func fraseCambio(_ sitio: String) -> String { "La página cambió" + (sitio.isEmpty ? "" : " a " + sitio) + ". Toca otra vez para pedirlo aquí." }

    /// Lo que se ofrece al escribir: primero lo que la app entendió (es lo que hace «Ir») y al lado la otra lectura.
    static func lecturas(_ texto: String) -> [Que] {
        switch que(texto) {
        case .nada, .secreto: return []
        case .ir: return [.ir, .buscar]
        case .alma: return [.alma, .buscar]
        case .buscar: return [.buscar, .alma]
        }
    }

    // MARK: - Sugerencias por tipo de página

    enum Pagina: String, CaseIterable { case nueva, perfil, reserva, tienda, formulario, resultados, articulo, otra }

    /// completa: se pide de una vez; si no, queda en el campo para que Juan la termine. modo: el de Los4AyudaReglas.
    struct Sugerencia: Equatable {
        let texto: String
        var modo: String = "trabajar"
        var completa = true
    }

    static func opcion(_ modo: String) -> Los4AyudaReglas.Opcion {
        [Los4AyudaReglas.rellenar, Los4AyudaReglas.falta, Los4AyudaReglas.comparar, Los4AyudaReglas.barato, Los4AyudaReglas.mejores,
         Los4AyudaReglas.resumir, Los4AyudaReglas.explicar].first { $0.modo == modo } ?? Los4AyudaReglas.trabajar
    }

    /// De qué tipo es la página. La dirección manda sobre lo que cuenta el sondeo; las palabras cuentan enteras.
    static func pagina(url: String, titulo: String, _ s: Los4AyudaReglas.Senales) -> Pagina {
        guard let u = URL(string: url), let h = u.host, !h.isEmpty else { return .nueva }
        let ruta = Set(partes(u.path)), nombre = Set(partes(titulo))
        let buscador = NavegadorVozReglas.sinPagina(url)
        if buscador { return s.resultados ? .resultados : .nueva }
        let dePerfil: Set<String> = ["profile", "perfil", "account", "cuenta", "settings", "ajustes", "preferences", "preferencias"]
        let deReserva: Set<String> = ["reservation", "reservations", "reserva", "reservas", "booking", "bookings", "trip", "trips", "viaje", "viajes",
                                      "itinerary", "itinerario", "hosting"]
        if !ruta.isDisjoint(with: dePerfil) || (ruta.contains("personal") && ruta.contains("info")) { return .perfil }
        if !ruta.isDisjoint(with: deReserva) { return .reserva }
        if s.resultados { return .resultados }
        if s.carrito { return .tienda }
        if s.pasos || s.campos >= 2 {
            if !nombre.isDisjoint(with: ["perfil", "profile", "cuenta", "account"]) { return .perfil }
            return .formulario
        }
        if !nombre.isDisjoint(with: ["reserva", "reservas", "reservation", "reservations", "booking"]) { return .reserva }
        if s.precios >= 8 { return .tienda }
        return s.palabras >= 350 ? .articulo : .otra
    }
    /// Una pestaña recién abierta: en blanco o en la portada del buscador (ahí se escribe).
    static func recien(_ url: String) -> Bool { NavegadorVozReglas.sinPagina(url) && (URL(string: url)?.query ?? "").isEmpty }
    private static func partes(_ t: String) -> [String] {
        Los4ToqueReglas.sinAcentos(t).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// Siempre tres, la más útil primero (es la que dice la isla).
    static func sugerencias(_ p: Pagina) -> [Sugerencia] {
        switch p {
        case .nueva: return [Sugerencia(texto: "Quiero hacer el trámite de ", completa: false), Sugerencia(texto: "Compara precios de ", completa: false),
                             Sugerencia(texto: "Encuentra ", completa: false)]
        case .perfil: return [Sugerencia(texto: "Cambia mi teléfono a ", completa: false), Sugerencia(texto: "Cambia mi correo a ", completa: false),
                              Sugerencia(texto: "Revisa que mis datos estén completos")]
        case .reserva: return [Sugerencia(texto: "Resume esta reserva", modo: "resumir"), Sugerencia(texto: "Escribe un mensaje que diga ", completa: false),
                               Sugerencia(texto: "Dime qué falta en esta reserva", modo: "falta")]
        case .tienda: return [Sugerencia(texto: "Compara las opciones", modo: "comparar"), Sugerencia(texto: "Búscalo más barato", modo: "barato"),
                              Sugerencia(texto: "Resume las opiniones", modo: "resumir")]
        case .formulario: return [Sugerencia(texto: "Rellena con mis datos", modo: "rellenar"), Sugerencia(texto: "Dime qué me falta para terminar", modo: "falta"),
                                  Sugerencia(texto: "Explícame qué pide", modo: "explicar")]
        case .resultados: return [Sugerencia(texto: "Dame las 3 mejores", modo: "mejores"), Sugerencia(texto: "Resume lo que salió", modo: "resumir"),
                                  Sugerencia(texto: "Encuentra el sitio oficial")]
        case .articulo: return [Sugerencia(texto: "Resume esta página", modo: "resumir"), Sugerencia(texto: "Explícamela en simple", modo: "explicar"),
                                Sugerencia(texto: "Encuentra algo parecido")]
        case .otra: return [Sugerencia(texto: "Explícame esta página", modo: "explicar"), Sugerencia(texto: "Encuentra aquí ", completa: false),
                            Sugerencia(texto: "Resume lo importante", modo: "resumir")]
        }
    }
    /// Cómo se lee una sugerencia por terminar: «Cambia mi teléfono a…».
    static func rotulo(_ s: Sugerencia) -> String {
        s.completa ? s.texto : s.texto.trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: - La frase de la isla

    enum Dice: Equatable { case nada, invita, sugiere }
    /// Cuánto se ve cada una; antes, un respiro para que la página se vea primero.
    static let respiro: TimeInterval = 0.65, invitaS: TimeInterval = 2.6, sugiereS: TimeInterval = 3.4
    static func sigue(_ d: Dice) -> (Dice, TimeInterval) {
        switch d {
        case .nada: return (.invita, invitaS)
        case .invita: return (.sugiere, sugiereS)
        case .sugiere: return (.nada, 0)
        }
    }
    /// Una vez por sitio mientras la app está abierta, y nunca encima de otra cosa que Juan ya está haciendo.
    static func habla(sitio: String, dichos: Set<String>, ocupado: Bool) -> Bool { !ocupado && !sitio.isEmpty && !dichos.contains(sitio) }

    // MARK: - Los controles de abajo

    /// Encogerse al bajar y volver al subir. Al encogerse la barra la página crece y su final sube: eso no es subir con el
    /// dedo, así que al final de una página no se abre y se cierra sola.
    struct Encoge: Equatable {
        static let bajar = 24.0, volver = 44.0, arriba = 40.0, corta = 160.0
        private(set) var encogida = false
        private var ancla = 0.0
        private var tope = 0.0

        mutating func reinicia(y: Double = 0) { encogida = false; ancla = max(0, y); tope = 0 }
        /// y: lo que bajó la página; alcance: hasta dónde puede bajar; dedo: la mueve Juan (no un salto de la página).
        mutating func mueve(y y0: Double, alcance: Double, dedo: Bool) {
            guard y0.isFinite, alcance.isFinite, encogida || alcance > Encoge.corta else { reinicia(); return }
            let y = min(max(0, y0), max(0, alcance)), crecio = alcance < tope
            tope = alcance
            if crecio, encogida, y >= alcance - 0.5 { ancla = y; return }
            guard dedo else { ancla = y; return }
            if y <= Encoge.arriba { encogida = false; ancla = y; return }
            if encogida {
                if y > ancla { ancla = y } else if ancla - y >= Encoge.volver { encogida = false; ancla = y }
            } else {
                if y < ancla { ancla = y } else if y - ancla >= Encoge.bajar { encogida = true; ancla = y }
            }
        }
    }

    /// El alto de la barra de abajo: entera (el cuadro y los botones, o todo en un renglón), o la línea encogida, que con la zona segura de abajo suma siempre 44 o más.
    static let alto = 56.0, linea = 28.0, altoCuadro = 52.0
    static func alto(renglon: Bool) -> Double { renglon ? alto : alto + altoCuadro }
    static func altoLinea(abajo: Double) -> Double { max(linea, Medida.tocar - max(0, abajo)) }

    /// Los tamaños: todo se toca en 44 o más.
    enum Medida {
        static let tocar = 44.0, voz = 46.0, vozAncho = 230.0, abajoAncho = 560.0, lados = 14.0, hueco = 10.0
        /// En un renglón: la barra puede ser más ancha y la voz deja lugar al cuadro.
        static let renglonDesde = 560.0, renglonAncho = 860.0, vozRenglon = 180.0
        static let panel = 460.0, panelDeLado = 640.0, margen = 8.0
    }
    static func deLado(ancho: Double, alto: Double) -> Bool { ancho > alto && alto < 500 }
    static func anchoPanel(ancho: Double, alto: Double) -> Double {
        max(0, min(ancho - 2 * Medida.margen, deLado(ancho: ancho, alto: alto) ? Medida.panelDeLado : Medida.panel))
    }
    /// Acostado y en iPad, el cuadro va en el mismo renglón que los botones.
    static func enRenglon(ancho: Double) -> Bool { ancho >= Medida.renglonDesde }
    static func anchoBarra(ancho: Double) -> Double { min(ancho, enRenglon(ancho: ancho) ? Medida.renglonAncho : Medida.abajoAncho) }
    static func anchoCuadro(ancho: Double) -> Double {
        let fila = anchoBarra(ancho: ancho) - 2 * Medida.lados
        return enRenglon(ancho: ancho) ? max(0, fila - 3 * Medida.tocar - anchoVoz(ancho: ancho) - 3 * Medida.hueco) : fila
    }
    /// La píldora de la voz: lo que queda entre los tres botones (Inicio y regresar van juntos), sin pasar de su ancho.
    static func anchoVoz(ancho: Double) -> Double {
        if enRenglon(ancho: ancho) { return Medida.vozRenglon }
        let fila = min(ancho, Medida.abajoAncho) - 2 * Medida.lados
        return max(0, min(Medida.vozAncho, fila - 3 * Medida.tocar - 2 * Medida.hueco))
    }
}
