import Foundation

/// Cómo terminó un mensaje al chat de Alma desde fuera de la pantalla (ChatAlma.mandar, IntentsAlma.swift): lo usan «Mándale
/// a Alma» y la respuesta por Siri. Vive aquí para que las reglas se prueben sin iOS.
enum EnvioAlma: Equatable {
    case listo(alma: String)   // el Hub lo tomó; lo que Alma contestó (puede venir vacío)
    case sinSesion             // nunca se entró en la app: no hay sesión guardada
    case fallo                 // el Hub contestó que no (sesión vencida, error)
    case sinRed                // no se pudo conectar
    case tarde                 // se cortó la espera, no el pedido: el Hub lo sigue y la respuesta queda en el chat
}

/// Responderle a Alma por Siri (Juan, 10-dic-2026: «cuando Alma está cerrada completamente, por medio de Siri nos va a dar
/// la notificación. Si respondemos, debería interpretarse esa respuesta: Siri escucha, interpreta y se lo comparte a Alma.
/// Como el modo calle: una respuesta rápida (listo, lo tomo, me pongo en eso) y Alma lo procesa y lo trabaja»).
/// Siri anuncia el aviso (notificación de comunicación de Alma, NotifComunicacion.swift); si Juan contesta, iOS despierta la
/// app y le pasa un INSendMessageIntent (RespuestaSiri.swift). Aquí, sin iOS, lo que se decide (Pruebas/RespuestaSiri):
///   · si se acepta: solo si va para Alma (el remitente del aviso) y trae texto. Nunca a otra persona: esto no le escribe a
///     terceros, solo deja la respuesta de Juan en su propio chat con Alma;
///   · a qué aviso contesta (el último del mismo hilo en el centro de notificaciones), para mandar su tema (orbita) al Hub;
///   · qué le dice Siri (listo, falló o abre la app) y la frase corta que Alma deja después, estilo Modo calle.
enum RespuestaSiriReglas {
    /// Va en el pedido al Hub (opEnviar) para marcar que vino de un aviso por Siri. Juan, 10-dic-2026: el Hub de hoy no lo
    /// usa (lo ignora sin error); queda para cuando quiera tratarlo distinto.
    static let via = "siri_aviso"
    /// Lo que Siri espera al Hub antes de decir que se mandó (si tarda más, el pedido sigue y Siri no se queda colgada).
    static let esperaSiri: TimeInterval = 2
    /// Lo más largo que se manda (Siri ya corta lo que dices; esto es por si acaso).
    static let maxLetras = 1000
    /// El remitente de los avisos (NotifComunicacion.alma: customIdentifier y personHandle «alma»).
    static let idAlma = "alma"

    // MARK: - ¿Se acepta?

    /// Lo que iOS dice del destinatario (INPerson), sin iOS.
    struct Persona: Equatable {
        var id: String? = nil       // customIdentifier
        var handle: String? = nil   // personHandle.value
        var nombre: String? = nil   // displayName
    }

    static func esAlma(_ p: Persona) -> Bool {
        let id = (p.id ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        let h = (p.handle ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        if !id.isEmpty || !h.isEmpty { return id == idAlma || h == idAlma }
        return (p.nombre ?? "").trimmingCharacters(in: .whitespaces).lowercased() == idAlma
    }

    /// ¿Va para Alma? Sin destinatario (contestar al aviso o «mándale a Alma»), sí. Con destinatarios, solo si todos son Alma:
    /// «mándale a Pedro con Alma» no se acepta (Siri dice que no se puede y no se manda nada).
    static func esParaAlma(_ ps: [Persona]?) -> Bool {
        guard let ps, !ps.isEmpty else { return true }
        return ps.allSatisfy(esAlma)
    }

    /// El texto que dictó Juan, limpio: sin espacios de más y con tope.
    static func limpio(_ t: String?) -> String {
        let s = (t ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(s.prefix(maxLetras))
    }

    // MARK: - ¿A qué aviso contesta?

    /// Un aviso que sigue en el centro de notificaciones.
    struct Aviso: Equatable {
        var hilo: String
        var fecha: Date
        var orbita: String? = nil   // el anillo o tema del que habla (Hub #583), ya revisado (NotifPush.orbita)
        var tipo: String? = nil     // urgentes, huéspedes… (AjustesNotif)
    }

    /// El último aviso del mismo hilo: Siri contesta con el conversationIdentifier del mensaje donado, que es el hilo de la
    /// notificación (NotifComunicacion). Sin hilo, ninguno (el mensaje va al chat sin tema, como «Mándale a Alma»).
    static func delAviso(_ l: [Aviso], conversacion: String?) -> Aviso? {
        guard let c = conversacion?.trimmingCharacters(in: .whitespaces), !c.isEmpty else { return nil }
        return l.filter { $0.hilo == c }.max { $0.fecha < $1.fecha }
    }

    /// Lo que se suma al pedido de opEnviar: la marca de Siri y, si el aviso habla de un tema, su id (el Hub lo lleva a ese
    /// tema sin adivinar, como al tocar la notificación).
    static func pedido(orbita: String?) -> [String: String] {
        var b = ["via": via]
        if let o = orbita?.trimmingCharacters(in: .whitespaces), !o.isEmpty { b["orbita"] = o }
        return b
    }

    // MARK: - Qué dice Siri y qué deja Alma

    enum Siri: Equatable { case listo, fallo, abrirApp }

    struct Decision: Equatable {
        var siri: Siri
        var aviso: String?   // la notificación corta de Alma después (Siri la anuncia si el tipo lo tiene)
    }

    static let textoSinSesion = "Abre Alma una vez con tu sesión para que pueda tomar tus respuestas por Siri."
    static let textoSinRed = "No pude mandárselo a Alma: no hay internet. Díselo otra vez en un rato."
    static let textoFallo = "No pude mandárselo a Alma ahora. Díselo otra vez."

    /// Al contestarle a Siri. `pronto`: lo que dijo el Hub dentro de `esperaSiri` (nil si sigue trabajando: ya le llegó).
    static func alResponder(_ pronto: EnvioAlma?, texto: String) -> Decision {
        switch pronto {
        case nil, .listo?, .tarde?: return Decision(siri: .listo, aviso: frase(texto))
        case .sinSesion?: return Decision(siri: .abrirApp, aviso: textoSinSesion)
        case .sinRed?: return Decision(siri: .fallo, aviso: textoSinRed)
        case .fallo?: return Decision(siri: .fallo, aviso: textoFallo)
        }
    }

    /// Cuando el Hub termina. Solo dice algo si Siri ya había dicho «listo» (pronto nil) y al final no llegó.
    static func despues(_ final: EnvioAlma, pronto: EnvioAlma?, texto: String) -> String? {
        guard pronto == nil else { return nil }
        let corto = texto.split(separator: " ").prefix(8).joined(separator: " ")
        let cita = corto.isEmpty ? "" : " «" + corto + (texto.split(separator: " ").count > 8 ? "…" : "") + "»"
        switch final {
        case .listo, .tarde: return nil
        case .sinSesion: return textoSinSesion
        case .sinRed, .fallo: return "No le llegó a Alma tu respuesta" + cita + ". Díselo otra vez."
        }
    }

    // MARK: - La frase corta (estilo Modo calle)

    static let fraseListo = "Listo, lo tomo."
    static let fraseReviso = "Ahora lo reviso."
    static let frasePongo = "Me pongo en eso."

    /// Lo que se dice antes de lo importante y no cambia la frase.
    private static let relleno: Set<String> = ["si", "ok", "okay", "vale", "va", "claro", "porfa", "porfavor", "alma", "oye", "bueno",
                                               "mira", "ah", "eh", "ya", "listo", "perfecto"]
    /// Preguntas (con su tilde, como las escribe Siri) y pedidos de revisar.
    private static let preguntas: Set<String> = ["qué", "cómo", "cuándo", "dónde", "cuánto", "cuánta", "cuántos", "cuántas", "quién",
                                                 "quiénes", "cuál", "cuáles", "por qué"]
    private static let revisar: Set<String> = ["revisa", "revisalo", "revisame", "checa", "checalo", "chequea", "fijate", "verifica",
                                               "averigua", "busca", "buscame", "investiga", "confirma", "confirmame"]
    /// Pedidos de hacer algo.
    private static let hacer: Set<String> = ["haz", "hazlo", "hazle", "manda", "mandale", "mandalo", "mandales", "envia", "enviale",
                                             "envialo", "programa", "programalo", "agenda", "agendalo", "pon", "ponle", "ponlo", "cambia",
                                             "cambialo", "escribe", "escribele", "escribeles", "avisa", "avisale", "avisales", "dile",
                                             "diles", "llama", "llamale", "paga", "pagale", "cobra", "cobrale", "reserva", "cancela",
                                             "cancelalo", "mueve", "muevelo", "prepara", "preparalo", "arma", "sube", "borra", "quita",
                                             "apaga", "enciende", "contesta", "contestale", "responde", "respondele", "resuelve",
                                             "resuelvelo", "arregla", "arreglalo", "compra", "pide", "pidele", "organiza", "anota",
                                             "apunta", "guarda", "recuerdame", "recuerdale"]

    private static func sinTilde(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
    }

    /// La frase corta para lo que dijo Juan: «Ahora lo reviso.» a una pregunta o un «revisa…», «Me pongo en eso.» a un pedido
    /// de hacer algo y «Listo, lo tomo.» a lo demás (un «sí», un dato, un «no»).
    static func frase(_ texto: String) -> String {
        let t = texto.lowercased()
        if t.contains("?") || t.contains("¿") { return fraseReviso }
        var palabras = t.replacingOccurrences(of: "[,.;:!¡\"«»()]", with: " ", options: .regularExpression)
            .split(separator: " ").map(String.init)
        while palabras.count > 1 {
            if palabras[0] == "por", palabras[1] == "favor" { palabras.removeFirst(2); continue }
            if relleno.contains(sinTilde(palabras[0])) { palabras.removeFirst(); continue }
            break
        }
        guard let primera = palabras.first else { return fraseListo }
        let dos = palabras.count > 1 ? primera + " " + palabras[1] : primera
        if preguntas.contains(primera) || preguntas.contains(dos) { return fraseReviso }
        let p = sinTilde(primera)
        if revisar.contains(p) { return fraseReviso }
        if hacer.contains(p) { return frasePongo }
        return fraseListo
    }

    // MARK: - Una sola ventana

    /// Apple solo le pasa el intent a la app si declara varias escenas (UIApplicationSupportsMultipleScenes, project.yml).
    /// Alma sigue con una sola ventana: en el iPad, una ventana nueva se cierra al conectarse si ya hay otra.
    static func ventanaDeMas(otras: Int) -> Bool { otras > 0 }
}
