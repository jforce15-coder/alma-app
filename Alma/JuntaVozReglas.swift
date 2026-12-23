import Foundation

/// Lo que se dice en varios pedazos, con pausas, es UN solo pedido (Juan, 23-dic-2026: «hagamos en conversación de llamada lo
/// mismo que hacemos con las conversaciones de chat, junta varios juntos»). En el chat el Hub espera a que la persona deje de
/// escribir (más si el mensaje quedó corto o abierto) y, si llega otro antes de contestar, retira la respuesta y contesta todo
/// junto. Aquí es igual, y es la ÚNICA regla: la usan la voz local (ClaudioLocal), el Modo calle, la conferencia y el inicio.
///   1. Cuánto se espera depende de la frase: completa, poco; abierta («… y», «… para», una coma, «dile»), más. «Para»,
///      «cancela», «no», y un «sí» cuando Alma acaba de preguntar, no esperan.
///   2. Otro pedazo antes de que Alma haga algo se junta con lo de antes y va una sola vez.
///   3. Si lo de antes ya salió hacia quien lo hace, no se manda otra vez: se espera cómo quedó y el pedazo nuevo va como
///      continuación (o todo junto, si el Hub dice que no llegó a hacerlo). Alma cuenta las dos cosas.
/// Lógica pura: Pruebas/JuntaVoz.
enum JuntaVozReglas {

    // MARK: - La frase

    /// Las palabras, sin acentos, mayúsculas ni signos.
    static func palabras(_ t: String) -> [String] {
        t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Si la frase termina así, falta algo.
    private static let colgantes: Set<String> = ["y", "o", "que", "pero", "de", "del", "con", "para", "por", "en", "a", "al", "el", "la",
        "los", "las", "un", "una", "como", "porque", "si", "cuando", "mmm", "este", "entonces", "eh", "ehh", "em", "pues",
        "bueno", "mi", "tu", "su", "sus", "mis", "tambien", "ademas", "le", "les", "lo", "se", "me", "te", "nos", "sin",
        "sobre", "hasta", "desde", "donde", "quien", "cual", "mientras", "aunque", "ni", "e", "u", "osea", "digamos"]
    /// Verbos que piden algo después: «mándale…», «anota…», «abre…».
    private static let sinObjeto: Set<String> = ["mandale", "mandales", "dile", "diles", "avisale", "avisales", "escribele", "escribeles", "preguntale", "preguntales",
        "contestale", "respondele", "recuerdame", "recuerdale", "ponme", "ponle", "dame", "buscame", "anota", "anotame", "apunta", "agrega", "agregale", "abre", "abreme",
        "busca", "manda", "escribe", "programa", "cambia", "crea", "llama", "revisa", "necesito", "quiero", "quisiera"]
    private static let decir: Set<String> = ["dile", "diles", "preguntale", "preguntales"]

    /// ¿Quedó abierta? «… para», «mándale a Marta un mensaje y», «anota,», «dile a Marta».
    static func abierta(_ t: String) -> Bool {
        let p = palabras(t)
        guard let u = p.last else { return false }
        if let f = t.trimmingCharacters(in: .whitespacesAndNewlines).last, ",;:…".contains(f) { return true }
        if colgantes.contains(u) || sinObjeto.contains(u) { return true }
        if let i = p.lastIndex(where: { decir.contains($0) }), p.count - i <= 4, p[i + 1] == "a" { return true }   // a quién, pero no qué
        return false
    }

    // MARK: - Sin espera

    private static let frenos: Set<String> = ["para", "para ya", "parale", "alto", "cancela", "cancelalo", "cancelala", "cancela eso", "cancelar", "detente", "no", "no no",
        "ya no", "mejor no", "no gracias", "dejalo", "dejalo asi", "olvidalo", "olvida eso", "no lo hagas", "no lo mandes", "no los mandes", "no hagas nada"]
    private static let sies: Set<String> = ["si", "si si", "si por favor", "si claro", "claro", "claro que si", "dale", "si dale", "hazlo", "si hazlo", "mandalo", "mandalos", "si mandalo",
        "si mandalos", "envialo", "envialos", "si envialo", "si envialos", "esta bien", "de acuerdo", "ok", "okey", "si ok", "correcto", "adelante", "por favor"]

    private static func suelta(_ t: String) -> String {
        var p = palabras(t)
        if p.first == "alma" { p.removeFirst() }
        if p.last == "alma" { p.removeLast() }
        return p.joined(separator: " ")
    }
    /// «Para», «cancela», «no», «ya no»… y nada más: frena lo que Alma está por hacer.
    static func frena(_ t: String) -> Bool { frenos.contains(suelta(t)) }
    /// Se atiende ya: un freno, o un sí a lo que Alma acaba de preguntar.
    static func alInstante(_ t: String, pregunta: Bool) -> Bool { frena(t) || (pregunta && sies.contains(suelta(t))) }
    /// ¿Lo que dijo Alma espera una respuesta? («¿Los mando?»)
    static func pregunta(_ dicho: String) -> Bool { dicho.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") }

    /// Mientras Alma piensa: ¿lo que oyó el dictado la frena? Quieto lo justo para saber que no sigue («para… mañana»). Un «no»
    /// solo, únicamente poco después de que calló (más tarde puede ser de otra plática).
    static func frenaYa(_ t: String, quieto: TimeInterval, desdeQueCallo: TimeInterval) -> Bool {
        frena(t) && quieto >= instante && (suelta(t).hasPrefix("no") ? desdeQueCallo <= 10 : true)
    }

    // MARK: - Cuánto se espera

    /// Las pausas de cada oído: el de la llamada cuenta desde la voz; el del Modo calle, desde que el dictado se queda quieto
    /// (llega ~0,5 s después), por eso las suyas son más largas.
    struct Oido { let instante: TimeInterval, corta: TimeInterval, normal: TimeInterval, larga: TimeInterval, abierta: TimeInterval }
    static let instante: TimeInterval = 0.6
    static let palabrasCorta = 3, palabrasLarga = 10, hablandoLarga: TimeInterval = 4

    /// La pausa que cierra esta frase.
    static func pausa(_ t: String, _ o: Oido, hablando: TimeInterval = 0, pregunta: Bool = false) -> TimeInterval {
        if alInstante(t, pregunta: pregunta) { return o.instante }
        if abierta(t) { return o.abierta }
        let n = palabras(t).count
        if n >= palabrasLarga || hablando >= hablandoLarga { return o.larga }
        return n <= palabrasCorta ? o.corta : o.normal
    }

    /// Ya cerrada la frase, lo que se espera (oyendo) antes de hacer algo que no se deshace: abrir otra app, guardar, mandar.
    /// Lo que no espera, no espera; una frase abierta ya esperó de más.
    static let gracia: TimeInterval = 0.5, graciaMax: TimeInterval = 4
    static func calma(_ t: String, pregunta: Bool = false) -> TimeInterval { alInstante(t, pregunta: pregunta) || abierta(t) ? 0 : gracia }
    /// Pasó su calma sin voz ni palabras nuevas. Con ruido (o una palabra suelta que no es de nadie), a los `graciaMax`.
    static func yaTermino(lleva: TimeInterval, sinVoz: TimeInterval?, palabras: Bool, calma: TimeInterval) -> Bool {
        lleva >= graciaMax || (lleva >= calma && !palabras && (sinVoz ?? calma) >= calma)
    }
    /// En la llamada con ElevenLabs el turno lo decide ElevenLabs: aquí solo espera la herramienta que saca de la app mientras
    /// el micrófono todavía oye a la persona, `herramientaMax` s como mucho. Callada, no espera nada.
    static let herramientaMax: TimeInterval = 2
    static func sigueHablando(sinVoz: TimeInterval?, lleva: TimeInterval) -> Bool { lleva < herramientaMax && (sinVoz ?? gracia) < gracia }

    // MARK: - Juntar

    /// Lo de antes y lo nuevo, en una sola frase (sin el punto con el que el dictado cerró la primera).
    static func unir(_ previo: String, _ nuevo: String) -> String {
        let a = previo.trimmingCharacters(in: .whitespacesAndNewlines), b = nuevo.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        var x = a
        while let u = x.last, ".…".contains(u) { x.removeLast() }
        return x + " " + b
    }

    /// Modo calle, con el pedido ya mandado: cuánto sigue abierto el oído por si hay más, y qué cuenta como más.
    static let masVentana: TimeInterval = 5
    static func hayMas(_ t: String) -> Bool { frena(t) || palabras(t).count >= 2 }

    // MARK: - Lo de antes ya había salido

    /// Cómo quedó lo que ya salió. noHecho: el Hub dijo que no lo hizo (omitido). perdido: no se sabe.
    enum Suerte: Equatable { case esperando, noHecho, contesto(String), perdido }
    struct Envio: Equatable { let id: String, texto: String; var suerte: Suerte = .esperando }

    /// Qué se hace con el pedazo nuevo:
    ///   · espera: todavía no se sabe cómo quedó lo de antes; mandar algo ahora podría hacerlo dos veces.
    ///   · junto: lo de antes no se hizo; va todo en un solo pedido.
    ///   · cancelado: lo de antes no se hizo y lo nuevo es un freno.
    ///   · sigue: lo de antes no se repite; lo nuevo va solo, con su nota, y Alma dice `antes` con la respuesta.
    ///   · soloAntes: al final no había nada nuevo; se dice lo de antes.
    enum Paso: Equatable { case espera, junto(String), cancelado, sigue(nota: String, antes: String), soloAntes(String) }

    static let cancele = "Listo, no lo hago."
    static let noSe = "No me llegó cómo quedó lo primero; no lo repetí."
    static func armar(_ e: Envio, nuevo: String) -> Paso {
        let hay = !palabras(nuevo).isEmpty
        switch e.suerte {
        case .esperando: return .espera
        case .noHecho: return frena(nuevo) ? .cancelado : .junto(unir(e.texto, nuevo))
        case .contesto(let h):
            guard hay else { return .soloAntes(h) }
            return .sigue(nota: nota(e.texto, seSabe: true), antes: "Lo primero ya iba en camino. " + punto(h))
        case .perdido:
            guard hay else { return .soloAntes(noSe) }
            return .sigue(nota: nota(e.texto, seSabe: false), antes: noSe)
        }
    }

    /// La nota para Alma: solo lleva lo que dijo la persona, sin paréntesis que la corten. La respuesta de antes ya está en el chat.
    static func nota(_ antes: String, seSabe: Bool) -> String {
        let limpio = String(antes.map { "()\n«»".contains($0) ? " " : $0 }.prefix(200)).trimmingCharacters(in: .whitespaces)
        return "sigue lo que acaba de pedir, «" + limpio + "». " + (seSabe ? "Eso ya se atendió y está en el chat: no lo repitas; haz solo lo que agrega o cambia ahora"
            : "No se sabe si eso se hizo: míralo en el chat antes de tocarlo y no lo repitas a ciegas")
    }
    private static func punto(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = t.last else { return t }
        return ".!?…".contains(u) ? t : t + "."
    }
}
