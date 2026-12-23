import Foundation

/// El navegador con Alma en la isla (Juan, 23-dic-2026: los botones de encima de la página «obstruyen lo que estamos viendo»
/// y «¿cómo hacemos ese pedido estando en el navegador?»; eligió «A · Una frase y se va» mirando el banco).
///   · Abajo, en su propio espacio: regresar, «Navega con la voz» y pestañas. Al bajar la página se encoge a una línea.
///   · Arriba, la isla dice una frase y una sugerencia y se va sola. Al tocarla: el campo, tres sugerencias y cinco acciones.
/// Aquí están las decisiones, sin pantalla (la pinta NavegadorIsla.swift). Las sugerencias salen de la dirección, el título y
/// lo que cuenta Los4AyudaReglas.sondeo, todo en el aparato: no se manda nada ni se llama a la IA.
/// Se prueba sola: Pruebas/NavegadorIsla.
enum NavegadorIslaReglas {
    static let invitacion = "Pide, busca o navega"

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
        if Los4ToqueReglas.esDireccion(t) { return .ir }
        let w = Los4ToqueReglas.sinAcentos(t).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard let primera = w.first else { return .buscar }
        if w.count >= 2, empiezaHaciendo(primera) { return .alma }
        return IntencionReglas.esTramite(t, voz: true) ? .alma : .buscar
    }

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

    /// Encogerse al bajar y volver al subir. El umbral de volver pasa de lo que crece la página al encogerse la barra: así,
    /// al final de una página, no se abre y se cierra sola.
    struct Encoge: Equatable {
        static let bajar = 24.0, volver = 44.0, arriba = 40.0, corta = 160.0
        private(set) var encogida = false
        private var ancla = 0.0

        mutating func reinicia(y: Double = 0) { encogida = false; ancla = max(0, y) }
        /// y: lo que bajó la página; alcance: hasta dónde puede bajar; dedo: la mueve Juan (no un salto de la página).
        mutating func mueve(y y0: Double, alcance: Double, dedo: Bool) {
            guard y0.isFinite, alcance.isFinite, encogida || alcance > Encoge.corta else { reinicia(); return }
            let y = min(max(0, y0), max(0, alcance))
            guard dedo else { ancla = y; return }
            if y <= Encoge.arriba { encogida = false; ancla = y; return }
            if encogida {
                if y > ancla { ancla = y } else if ancla - y >= Encoge.volver { encogida = false; ancla = y }
            } else {
                if y < ancla { ancla = y } else if y - ancla >= Encoge.bajar { encogida = true; ancla = y }
            }
        }
    }

    /// El alto de la barra de abajo: entera, o la línea encogida, que con la zona segura de abajo suma siempre 44 o más.
    static let alto = 56.0, linea = 28.0
    static func altoLinea(abajo: Double) -> Double { max(linea, Medida.tocar - max(0, abajo)) }

    /// Los tamaños: todo se toca en 44 o más.
    enum Medida {
        static let tocar = 44.0, voz = 46.0, vozAncho = 230.0, abajoAncho = 560.0, lados = 14.0, hueco = 10.0
        static let panel = 460.0, panelDeLado = 640.0, margen = 8.0
    }
    static func deLado(ancho: Double, alto: Double) -> Bool { ancho > alto && alto < 500 }
    static func anchoPanel(ancho: Double, alto: Double) -> Double {
        max(0, min(ancho - 2 * Medida.margen, deLado(ancho: ancho, alto: alto) ? Medida.panelDeLado : Medida.panel))
    }
    /// La píldora de la voz: lo que queda entre los dos botones, sin pasar de su ancho.
    static func anchoVoz(ancho: Double) -> Double {
        let fila = min(ancho, Medida.abajoAncho) - 2 * Medida.lados
        return max(0, min(Medida.vozAncho, fila - 2 * Medida.tocar - 2 * Medida.hueco))
    }
}
