import Foundation

/// Notas de una reunión (Juan, 27-dic-2026; Hub specs/2026-12-27-notas-de-reunion): «toma notas de esta reunión» y «termina las notas», dichas en el
/// inicio, en el Modo calle, en la conferencia o en una llamada con Alma, encienden o apagan el modo conferencia. Y cuando el
/// iPhone no deja oír (una llamada en este mismo teléfono, otra app con el micrófono), se dice, en vez de guardar una nota vacía.
///   · La frase ENTERA tiene que ser el pedido: lo que sobra («…y mándaselas a Ana»), una negación, una pregunta o una reunión
///     de otro día no enciende el micrófono; sigue a Alma como cualquier pedido.
///   · La misma regla vive en la página para lo escrito en el chat (Hub js/notas-reunion.js): si cambias una, cambia la otra.
/// Lógica pura, sin iOS (Pruebas/NotasReunion/main.swift; paso «Probar las notas de una reunión» de testflight.yml).
enum NotasReunionReglas {
    enum Pide: Equatable { case empezar, terminar }

    private static let evento = "(?:reunion|junta|llamada|videollamada|clase|conferencia|platica|sesion|meeting)"
    private static let esta = "(?:la|esta|mi|nuestra|una)(?: siguiente)? "
    private static let antes = "^(?:(?:alma|oye|hola|bueno|ok|vale|por favor|porfa|puedes|podrias|me puedes|me podrias|quiero que|necesito que|te pido que|ayudame a|ahora|ya) )+"
    private static let despues = "(?: (?:por favor|porfa|gracias|ya|ahora|ahora mismo|alma|en silencio|callada|please))+$"
    private static let resumen = " y (?:(?:al final|al terminar|cuando termine|luego|despues) )?(?:me )?(?:haz|haces|hazme|das|dame|dejas|dejame|mandas|mandame) (?:un|el) resumen(?: (?:al final|al terminar))?$"
    /// Nombran la reunión o el modo: valen en cualquier lado.
    private static let empezar = [
        "^(?:toma|tomar|tomes|tomas|tomame|empieza a tomar|comienza a tomar|saca|lleva|haz) (?:(?:las|unas) )?(?:notas?|apuntes) (?:de|en|para|sobre) " + esta + evento + "(?: con (?:[a-z]+ ?){1,4})?$",
        "^(?:escucha|escuches|graba|grabes|anota|anotes) (?:en silencio )?" + esta + evento + "$",
        "^(?:enciende|activa|prende|pon|ponte en|entra en) (?:el )?modo (?:conferencia|reunion)$",
        "^(?:take|start taking) (?:meeting )?notes (?:on|of|for|in) (?:this|the|my) (?:meeting|call)$"
    ]
    /// Sin nombrar la reunión: en una llamada con Alma no bastan (podría venir el dictado de una nota: no se le cuelga).
    private static let sueltas = [
        "^(?:toma|tomar|tomes|tomame|empieza a tomar|comienza a tomar) (?:(?:las|unas) )?(?:notas|apuntes)(?: (?:de|a) (?:esto|todo|lo que (?:se )?(?:diga|digan|digamos|hable|hablen|hablemos)))?$",
        "^escucha(?: en silencio)? y toma (?:notas|apuntes)$",
        "^(?:take|start taking) (?:meeting )?notes$"
    ]
    private static let terminar = [
        "^(?:termina|terminar|termines|para|deten|detener|apaga|cierra|acaba|corta|finaliza)(?: de tomar)?(?: (?:las|tus|mis))? (?:notas|apuntes)(?: de " + esta + evento + ")?$",
        "^(?:deja|dejes) de (?:tomar (?:las )?(?:notas|apuntes)|escuchar|grabar)(?: (?:de )?" + esta + evento + ")?$",
        "^(?:apaga|quita|termina|cierra|sal de|salte de|sal del) (?:el )?modo (?:conferencia|reunion)$",
        "^(?:(?:se )?termino|(?:se )?acabo) " + esta + evento + "$",
        "^(?:stop|finish|end) (?:taking )?(?:the )?(?:meeting )?notes$"
    ]
    private static let otroDia = " (?:manana|ayer|anoche|pasad[oa]|proxim[oa]|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|mes|hoy|tarde|noche|luego|cuando)(?: |$)"

    private static func hay(_ patron: String, _ t: String) -> Bool { t.range(of: patron, options: .regularExpression) != nil }
    private static func sin(_ patron: String, _ t: String) -> String { t.replacingOccurrences(of: patron, with: "", options: .regularExpression) }

    /// Sin acentos, mayúsculas ni signos.
    static func llano(_ t: String) -> String {
        t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// ¿Pide empezar o terminar las notas? `enLlamada`: hablando con Alma; ahí tiene que nombrar la reunión.
    static func entender(_ texto: String, enLlamada: Bool = false) -> Pide? {
        var t = llano(texto)
        guard !t.isEmpty, t.count <= 160 else { return nil }
        var previo = ""
        while previo != t { previo = t; t = sin(resumen, sin(despues, sin(antes, t))) }
        if terminar.contains(where: { hay($0, t) }) { return .terminar }
        if hay(otroDia, " " + t + " ") || hay("[0-9]", t) { return nil }
        return (empezar + (enLlamada ? [] : sueltas)).contains { hay($0, t) } ? .empezar : nil
    }

    // MARK: - ¿De verdad está oyendo?

    /// `llamada`: hay una llamada en este iPhone (teléfono, WhatsApp, FaceTime…) y iOS le da el micrófono solo a ella.
    /// `otra`: otra app tiene el micrófono. `nada`: el micrófono está abierto y no llega ni ruido de fondo.
    enum Oye: String { case si, llamada, otra, nada }
    /// Un micrófono de verdad siempre trae algo de ruido; puros ceros tanto tiempo es que iOS no lo está dando.
    static let sinSonidoSeg: TimeInterval = 20
    static let pisoSonido: Float = 0.00001

    static func oye(llamadaActiva: Bool, interrumpida: Bool, microfono: Bool, sinSonido: TimeInterval) -> Oye {
        if llamadaActiva && (interrumpida || !microfono || sinSonido > 3) { return .llamada }
        if interrumpida || !microfono { return .otra }
        return sinSonido > sinSonidoSeg ? .nada : .si
    }

    private static let comoSi = "Pon la reunión en la computadora o en el iPad, con bocina, y deja el teléfono cerca."
    /// Lo que se le dice a Juan; "" si oye bien.
    static func aviso(_ o: Oye) -> String {
        switch o {
        case .si: return ""
        case .llamada: return "No oigo la reunión: hay una llamada en este teléfono y el iPhone no me deja escucharla. " + comoSi
        case .otra: return "No oigo la reunión: otra app tiene el micrófono. " + comoSi
        case .nada: return "El micrófono está abierto, pero no me llega ningún sonido. " + comoSi
        }
    }
    static let avisales = "Estoy tomando notas. Avísales a los demás."
    /// Terminó sin haber oído a nadie: no se guarda una nota vacía y se dice por qué. nil si hubo algo que guardar.
    static func sinNota(oyo: Bool, ultimo: Oye) -> String? {
        guard !oyo else { return nil }
        return "No guardé la nota: no oí a nadie. " + (ultimo == .llamada ? "El iPhone no me deja escuchar una llamada de este mismo teléfono. " : "") + comoSi
    }

    // MARK: - Mandar el final

    /// Cuánto esperar antes de volver a mandar el cierre si el Hub no contestó (`van`: intentos hechos); nil: ya no más.
    static func esperaReintento(van: Int) -> TimeInterval? { [3, 10, 30, 90, 240].indices.contains(van - 1) ? [3, 10, 30, 90, 240][van - 1] : nil }
}
