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

    // MARK: - Quién las encendió y cuánto duran

    /// `toque`: el botón, o Juan lo escribió en el chat. `voz`: alguien lo pidió hablando. `alma`: el Modo Inicio oyó «Alma»
    /// (escucha unos minutos). `llamada`: lo que queda escuchando después de una llamada larga.
    enum Origen: String { case toque, voz, alma, llamada }
    /// Pedidas por voz (o encendida por «Alma»): 7 minutos. Para seguir, el toque de Juan («Seguir tomando notas»).
    static let limiteVoz: TimeInterval = 7 * 60
    static let avisoVoz: TimeInterval = 60
    /// Para todas, también con el botón: 3 horas, con aviso 10 minutos antes.
    static let tope: TimeInterval = 3 * 3600
    static let avisoTope: TimeInterval = 10 * 60

    /// Son notas que alguien pidió (no la escucha de unos minutos de «Alma»).
    static func esNota(_ o: Origen) -> Bool { o == .toque || o == .voz }
    /// Ya escuchaba y piden notas: solo el toque quita el límite; la voz nunca lo quita ni lo alarga.
    static func cambiar(_ hoy: Origen, pide: Origen) -> Origen {
        if pide == .toque || hoy == .toque { return .toque }
        return hoy == .voz ? .voz : pide
    }
    /// ¿El reloj de los 7 minutos vuelve a empezar al terminar de hablar con Alma? El de las notas pedidas por voz, no.
    static func renueva(_ o: Origen) -> Bool { o == .alma || o == .llamada }
    /// Cuándo se apaga sola. `inicio`: cuando empezó a escuchar; `desde`: cuando la pidieron (o la última vez que la llamaron).
    static func hasta(_ o: Origen, inicio: Date, desde: Date) -> Date {
        let t = inicio.addingTimeInterval(tope)
        return o == .toque ? t : min(t, desde.addingTimeInterval(limiteVoz))
    }

    enum Toca: Equatable { case sigue, avisaVoz, avisaTope, apagaVoz, apagaTope }
    /// Lo que toca ahora (la app pregunta cada pocos segundos). Cada aviso, una vez.
    static func toca(_ o: Origen, inicio: Date, desde: Date, ahora: Date, avisoVozDado: Bool, avisoTopeDado: Bool) -> Toca {
        if ahora >= hasta(o, inicio: inicio, desde: desde) { return ahora.timeIntervalSince(inicio) >= tope ? .apagaTope : .apagaVoz }
        if !avisoTopeDado, ahora.timeIntervalSince(inicio) >= tope - avisoTope { return .avisaTope }
        if o == .voz, !avisoVozDado, ahora.timeIntervalSince(desde) >= limiteVoz - avisoVoz { return .avisaVoz }
        return .sigue
    }

    /// Lo que Alma dice en voz alta antes de tomar notas que le pidieron hablando.
    static let alDecir = "Estoy tomando notas por siete minutos. Avísales a los demás."
    static let botonSeguir = "Seguir tomando notas", botonTerminar = "Terminar", botonSoloVoz = "Solo 7 minutos"
    static let preguntaSeguir = "Me apago sola a los 7 minutos. ¿Sigo hasta que me digas?"
    static let porApagarVoz = "En un minuto dejo de tomar notas. Si quieres que siga, toca «Seguir tomando notas»."
    static let porApagarTope = "Llevo casi 3 horas. En 10 minutos dejo de tomar notas y guardo todo; si la reunión sigue, enciéndelas otra vez."
    static let apagadaVoz = "Dejé de tomar notas a los 7 minutos y guardé lo que oí."
    static let apagadaTope = "Dejé de tomar notas a las 3 horas y guardé todo."
    static let sinDecirlo = "No pude decir en voz alta que iba a tomar notas, así que no las encendí. Tócalo en el inicio o escríbemelo."
    static let otraVoz = "No reconocí tu voz, así que no encendí las notas. Tócalo en el inicio o escríbemelo."

    /// En la llamada, con Voice ID guardada: solo si la voz de ESTE turno es la de Juan (VozIDReglas.Tramos). `nuevos`: el
    /// veredicto de cada tramo del turno; `previos`: los que venían de antes sin veredicto. nil: todavía no llega. Un tramo muy
    /// corto («poca») no decide; sin ninguno que sea su voz, no vale. Sin huella, como siempre.
    static func vozVale(huella: Bool, nuevos: [String?], previos: [String?]) -> Bool {
        guard huella else { return true }
        return (nuevos + previos).allSatisfy { $0 == "tuya" || $0 == "poca" } && nuevos.contains("tuya")
    }

    /// Por qué no se puede encender ahora; nil si se puede. `telefono`: una llamada en este iPhone. `alma`: una con Alma.
    static func impide(telefono: Bool, alma: Bool) -> String? {
        if alma { return "No puedo tomar notas mientras hablamos. Termina la llamada conmigo y pídemelo otra vez." }
        if telefono { return "No encendí las notas: hay una llamada en este teléfono y el iPhone no me deja escucharla. " + comoSi }
        return nil
    }

    // MARK: - Que siempre se vea

    enum AlSalir: Equatable { case apaga, notifica, nada }
    /// La app se va de la vista. `seVe`: la Actividad en vivo «Tomando notas» está puesta. En el iPad no hay isla: siempre va
    /// también la notificación. En silencio no escucha: no se anuncia.
    static func alSalir(_ o: Origen, mudo: Bool, seVe: Bool, ipad: Bool) -> AlSalir {
        if o == .alma { return .apaga }
        if mudo { return .nada }
        return seVe && !ipad ? .nada : .notifica
    }
    /// Con la app ya fuera de la vista, la Actividad puede faltar después (la quitaron de la pantalla bloqueada): entonces va la
    /// notificación, una vez (`dada`) mientras no se vuelva a la app.
    static func notificaFuera(_ o: Origen, mudo: Bool, seVe: Bool, ipad: Bool, fuera: Bool, dada: Bool) -> Bool {
        fuera && !dada && alSalir(o, mudo: mudo, seVe: seVe, ipad: ipad) == .notifica
    }
    /// Ni Actividad en vivo (en el iPad no cuenta) ni notificaciones: fuera de la app no hay dónde decir que escucha.
    static func sinDondeVerse(isla: Bool, ipad: Bool, permiso: Bool) -> Bool { !permiso && (ipad || !isla) }
    /// También se dice en voz alta: sin la palabra «Alma», que la despertaría.
    static let sinDonde = "Con el teléfono bloqueado no verás que sigo escuchando. Para verlo, activa mis notificaciones en Ajustes."
    /// Fuera de la vista, sin la Actividad: la notificación y, si no hay permiso, nunca escuchar sin que se sepa. `dicho`: ya se le
    /// dijo, en esta reunión, que no lo vería. Lo que nadie pidió como notas se apaga; las notas se dicen en voz alta.
    enum SinActividad: Equatable { case notifica, sigue, dice, apaga }
    static func sinActividad(_ o: Origen, puedeAvisar: Bool, dicho: Bool) -> SinActividad {
        if puedeAvisar { return .notifica }
        guard esNota(o) else { return .apaga }
        return dicho ? .sigue : .dice
    }
    /// Se apagó sola por eso: una línea, al volver a la app.
    static func apagadaSinVerse(oyo: Bool) -> String { "Dejé de escuchar al salir de la app: no tenía cómo mostrarte que seguía." + (oyo ? " Guardé lo que oí." : "") }
    /// Lo que Alma dice en voz alta, completo.
    static func frase(yaConToque: Bool, sinDonde falta: Bool) -> String { (yaConToque ? avisales : alDecir) + (falta ? " " + sinDonde : "") }
    /// Lo que dicen la Actividad en vivo y la notificación. Nada de lo que se habla: la pantalla bloqueada la ve cualquiera.
    static func rotulo(_ o: Origen, mudo: Bool, oye: Oye) -> (titulo: String, linea: String) {
        let nota = esNota(o)
        if mudo { return (nota ? "Notas en pausa" : "Alma en pausa", "No estoy escuchando") }
        if oye != .si { return (nota ? "Tomando notas" : "Alma escucha", "No oigo la reunión. Toca para ver qué pasa") }
        switch o {
        case .toque: return ("Tomando notas", "Avísales a los demás")
        case .voz: return ("Tomando notas", "Por 7 minutos. Avísales a los demás")
        case .alma, .llamada: return ("Alma escucha", "Di «Alma» para hablarle")
        }
    }

    // MARK: - Encender y arrepentirse

    /// Encender tarda (permisos, decirlo en voz alta). Si mientras tanto se apaga o se pide otra vez, el intento de antes ya no vale.
    struct Intento {
        private var n = 0
        init() {}
        mutating func nuevo() -> Int { n += 1; return n }
        mutating func cancelar() { n += 1 }
        func vale(_ i: Int) -> Bool { i == n }
    }
    /// El id de una reunión: «cf» y sus segundos, nunca el de la anterior.
    static func idNuevo(ahora: Date, antes: String) -> String {
        let n = Int(ahora.timeIntervalSince1970), a = Int(antes.dropFirst(2)) ?? 0
        return "cf" + String(max(n, a + 1))
    }
    /// Terminó sin haber oído a nadie: no se guarda una nota vacía y se dice por qué. nil si hubo algo que guardar.
    static func sinNota(oyo: Bool, ultimo: Oye) -> String? {
        guard !oyo else { return nil }
        return "No guardé la nota: no oí a nadie. " + (ultimo == .llamada ? "El iPhone no me deja escuchar una llamada de este mismo teléfono. " : "") + comoSi
    }

    // MARK: - Mandar el final

    /// Cuánto esperar antes de volver a mandar el cierre si el Hub no contestó (`van`: intentos hechos); nil: ya no más.
    static func esperaReintento(van: Int) -> TimeInterval? { [3, 10, 30, 90, 240].indices.contains(van - 1) ? [3, 10, 30, 90, 240][van - 1] : nil }
}

/// Lo de UNA reunión: su id, su texto, su inicio y sus partes de audio. Cada una guarda lo suyo: lo que falla vuelve a su hoja
/// aunque ya se haya encendido otra, y el cierre sale una sola vez, cuando ya no hay nada suyo en camino.
final class HojaNotas {
    let id: String
    let inicio: Date
    private(set) var pendiente: [String] = []
    private var enCamino: [String]?
    /// Se guardó algún tramo.
    private(set) var oyo = false
    private(set) var cerrada = false
    private var finTomado = false
    /// El Hub dijo que son varias personas: el audio se sube para distinguir las voces.
    private(set) var voces = false

    struct Parte { var url: URL; var subiendo = false; var intentos = 0 }
    private(set) var partes: [Int: Parte] = [:]
    private(set) var siguiente = 0
    private(set) var subidas = 0
    /// Cuántas veces se intenta subir una parte después de cerrar; luego se borra.
    static let subidasMax = 3

    init(id: String, inicio: Date) { self.id = id; self.inicio = inicio }

    func anotar(_ l: String) { oyo = true; pendiente.append(l) }

    /// El texto que toca mandar; nil si no hay, si uno va en camino o si ya se cerró (lo lleva el cierre).
    func trozo() -> String? {
        guard !cerrada, enCamino == nil, !pendiente.isEmpty else { return nil }
        let t = pendiente.joined(separator: "\n")
        enCamino = pendiente; pendiente = []
        return t
    }
    /// Contestó el Hub (o no): si falló, su texto vuelve a esta hoja, antes de lo que se dijo después.
    func trozoLlego(_ ok: Bool) {
        if !ok, let e = enCamino { pendiente.insert(contentsOf: e, at: 0) }
        enCamino = nil
    }
    /// true: desde ahora va con voces (y se suben también las partes de antes).
    func conVoces() -> Bool { guard !cerrada, !voces else { return false }; voces = true; return true }
    func cerrar() { cerrada = true }
    /// El cierre, una sola vez: cuando el trozo en camino ya contestó y no queda audio por subir. nil: todavía no.
    func fin() -> (texto: String, partes: Int)? {
        guard cerrada, !finTomado, enCamino == nil, !voces || partes.isEmpty else { return nil }
        finTomado = true
        let t = pendiente.joined(separator: "\n"); pendiente = []
        return (t, voces ? subidas : 0)
    }

    func nuevaParte(_ u: URL) { partes[siguiente] = Parte(url: u); siguiente += 1 }
    /// Las que toca subir ahora: quedan marcadas para no subirlas dos veces.
    func porSubir() -> [(n: Int, url: URL)] {
        guard voces else { return [] }
        let l = partes.filter { !$0.value.subiendo }.sorted { $0.key < $1.key }.map { (n: $0.key, url: $0.value.url) }
        for p in l { partes[p.n]?.subiendo = true }
        return l
    }
    /// Contestó el Hub: devuelve el archivo que ya se puede borrar (subió, no sirve o se agotaron los intentos).
    func parteLlego(_ n: Int, ok: Bool, sirve: Bool = true) -> URL? {
        guard var p = partes[n] else { return nil }
        p.subiendo = false
        if cerrada { p.intentos += 1 }
        if ok { subidas += 1 }
        if ok || !sirve || p.intentos >= HojaNotas.subidasMax { partes[n] = nil; return p.url }
        partes[n] = p
        return nil
    }
    /// Cerró sin voces: el audio no sale del teléfono y se borra.
    func soltarAudio() -> [URL] { let l = partes.values.map { $0.url }; partes = [:]; return l }
}
