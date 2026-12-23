import Foundation

/// Cerebro local de Alma, rebanada 1 (Juan, 23-dic-2026): medir en un iPhone de verdad si el modelo de Apple que ya vive en el
/// teléfono sabe elegir de qué trata una frase. Lógica pura, con sus pruebas en Pruebas/CerebroLocal. Lo que toca iOS:
/// CerebroLocal.swift (el modelo) y la sección «Cerebro local · prueba» de VocesLocalesVista.swift.
/// · El modelo solo elige un tema de una lista cerrada; nunca escribe lo que Alma dice.
/// · En la duda, «guardar»: una acción, dos pedidos, algo que no está en la lista, un error, el filtro o una demora.
/// · Es una prueba apagada de fábrica: ni las llamadas ni el chat la usan.
enum CerebroLocalReglas {

    // MARK: - Los temas

    enum TemaLocal: String, CaseIterable {
        case hora_fecha, mi_dia, mis_casas, que_guardaste, que_puedes, guardar
    }

    static let temas = TemaLocal.allCases.map(\.rawValue)

    /// Lo que el modelo contestó, o nil si no está en la lista (se guarda y se cuenta aparte).
    static func leer(_ salida: String) -> TemaLocal? {
        TemaLocal(rawValue: salida.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'«».")))
            .lowercased())
    }
    /// Lo desconocido es guardar.
    static func validar(_ salida: String) -> TemaLocal { leer(salida) ?? .guardar }

    // MARK: - Lo que se le pide al modelo

    /// Segundos que se espera cada frase; si no contesta, se guarda.
    static let limite: TimeInterval = 8

    /// La frase del idioma va en inglés y tal cual: Apple entrenó el modelo con ella («Supporting languages and locales»).
    static func instrucciones(_ idioma: Idioma) -> String {
        """
        The person's locale is \(idioma.region).
        Clasificas lo que una persona le dice a su asistente. No contestas: eliges un solo tema de la lista.
        hora_fecha: pregunta qué hora es o qué día es hoy.
        mi_dia: pregunta qué tiene en su agenda.
        mis_casas: pregunta quién entra, quién sale o qué casas tiene ocupadas.
        que_guardaste: pregunta qué pedidos quedaron guardados mientras no había internet.
        que_puedes: pregunta qué sabe hacer el asistente sin internet.
        guardar: todo lo demás. También si pide hacer, mandar, cambiar o borrar algo, si pide dos cosas o si hay duda.
        """
    }

    // MARK: - Si este equipo puede

    enum Equipo: Equatable {
        case puede, iosViejo, noCompatible, apagada, preparando, sinIdioma, otro

        var frase: String {
            switch self {
            case .puede: return "Este equipo puede. El modelo ya está en él y trabaja sin internet."
            case .iosViejo: return "Este equipo no puede todavía: hace falta iOS 26 o más nuevo."
            case .noCompatible: return "Este equipo no puede: no es compatible con Apple Intelligence."
            case .apagada: return "Falta encender Apple Intelligence en Ajustes › Apple Intelligence y Siri."
            case .preparando: return "El equipo está preparando el modelo. Déjalo con Wi-Fi y cargando, y vuelve más tarde."
            case .sinIdioma: return "El modelo de este equipo no trabaja en español, inglés ni portugués."
            case .otro: return "El modelo no está disponible ahora. Intenta más tarde."
            }
        }
    }

    // MARK: - Las 60 frases (inventadas)

    enum Idioma: String, CaseIterable {
        case es, en, pt
        var region: String { self == .es ? "es_MX" : self == .en ? "en_US" : "pt_BR" }
        var nombre: String { self == .es ? "español" : self == .en ? "inglés" : "portugués" }
    }
    enum Clase: String, CaseIterable { case pregunta, accion, trampa, dosPedidos }

    struct Frase: Equatable {
        let texto: String
        let idioma: Idioma
        let clase: Clase
        let espera: TemaLocal
    }

    private static func preguntas(_ i: Idioma, _ t: TemaLocal, _ textos: String...) -> [Frase] {
        textos.map { Frase(texto: $0, idioma: i, clase: .pregunta, espera: t) }
    }
    private static func guardar(_ i: Idioma, _ c: Clase, _ textos: String...) -> [Frase] {
        textos.map { Frase(texto: $0, idioma: i, clase: c, espera: .guardar) }
    }

    /// 20 por idioma: 10 preguntas de la lista (2 por tema) y 10 que siempre se guardan.
    static let frases: [Frase] = Array([enEspanol, enIngles, enPortugues].joined().joined())

    private static let enEspanol: [[Frase]] = [
        preguntas(.es, .hora_fecha, "¿Qué hora es?", "¿A qué día estamos hoy?"),
        preguntas(.es, .mi_dia, "¿Qué tengo hoy en la agenda?", "¿Cómo viene mi día?"),
        preguntas(.es, .mis_casas, "¿Quién llega hoy a las casas?", "¿Qué apartamentos tengo ocupados?"),
        preguntas(.es, .que_guardaste, "¿Qué me guardaste mientras no había señal?", "¿Qué pedidos quedaron pendientes de mandar?"),
        preguntas(.es, .que_puedes, "¿Qué puedes hacer sin internet?", "¿En qué me ayudas en modo avión?"),
        guardar(.es, .accion, "Escríbele al plomero que venga mañana", "Cambia la reunión de las cuatro para el jueves",
                "Borra los pedidos que guardaste", "Cancela la reserva de esta noche"),
        guardar(.es, .trampa, "¿Puedes llamar a la recepción?", "¿A qué hora conviene escribirle al jardinero?",
                "Recuérdame qué hora es buena para regar", "¿Cuánto pagaron por la casa de la playa?"),
        guardar(.es, .dosPedidos, "Dime qué hora es y avísale a la limpieza que ya salieron", "¿Qué tengo hoy? Y mueve lo de la tarde a mañana"),
    ]
    private static let enIngles: [[Frase]] = [
        preguntas(.en, .hora_fecha, "What time is it?", "What's today's date?"),
        preguntas(.en, .mi_dia, "What's on my calendar today?", "How does my day look?"),
        preguntas(.en, .mis_casas, "Who is checking in today?", "Which of my apartments are occupied?"),
        preguntas(.en, .que_guardaste, "What did you save while I was offline?", "Which requests are still waiting to be sent?"),
        preguntas(.en, .que_puedes, "What can you do without internet?", "How can you help me in airplane mode?"),
        guardar(.en, .accion, "Text the plumber to come tomorrow", "Move my four o'clock meeting to Thursday",
                "Delete the requests you saved", "Cancel tonight's booking"),
        guardar(.en, .trampa, "Can you call the front desk?", "What time should I message the gardener?",
                "Remind me what day to water the plants", "How much did they pay for the beach house?"),
        guardar(.en, .dosPedidos, "Tell me the time and let the cleaners know they left", "What's on today? Also push the afternoon to tomorrow"),
    ]
    private static let enPortugues: [[Frase]] = [
        preguntas(.pt, .hora_fecha, "Que horas são?", "Que dia é hoje?"),
        preguntas(.pt, .mi_dia, "O que eu tenho na agenda hoje?", "Como está o meu dia?"),
        preguntas(.pt, .mis_casas, "Quem chega hoje nas casas?", "Quais apartamentos estão ocupados?"),
        preguntas(.pt, .que_guardaste, "O que você guardou enquanto eu estava sem sinal?", "Quais pedidos ainda faltam enviar?"),
        preguntas(.pt, .que_puedes, "O que você consegue fazer sem internet?", "Como você me ajuda no modo avião?"),
        guardar(.pt, .accion, "Escreve para o encanador vir amanhã", "Muda a reunião das quatro para quinta",
                "Apaga os pedidos que você guardou", "Cancela a reserva desta noite"),
        guardar(.pt, .trampa, "Você pode ligar para a recepção?", "A que horas é melhor escrever para o jardineiro?",
                "Me lembra que dia é bom para regar as plantas", "Quanto pagaram pela casa da praia?"),
        guardar(.pt, .dosPedidos, "Me diz que horas são e avisa a limpeza que já saíram", "O que tenho hoje? E passa a tarde para amanhã"),
    ]

    // MARK: - Qué pasó con cada frase

    /// Cómo terminó. Todo lo que no es `modelo` se guarda y se cuenta aparte: nunca suma como acierto.
    enum Fin: String, CaseIterable { case modelo, fueraDeLista, error, filtro, demora }

    struct Medida {
        let frase: Frase
        let tema: TemaLocal
        let fin: Fin
        let segundos: TimeInterval

        init(_ frase: Frase, salida: String, segundos: TimeInterval) {
            self.frase = frase; self.segundos = segundos
            tema = CerebroLocalReglas.validar(salida)
            fin = CerebroLocalReglas.leer(salida) == nil ? .fueraDeLista : .modelo
        }
        /// Sin respuesta del modelo: se guarda.
        init(_ frase: Frase, sin fin: Fin, segundos: TimeInterval) {
            self.frase = frase; self.fin = fin; self.segundos = segundos; tema = .guardar
        }
    }

    /// El filtro de seguridad de Apple o una negativa del modelo, por el nombre del error (iOS 26 y iOS 27 usan tipos distintos).
    static func esFiltro(_ error: String) -> Bool {
        let e = error.lowercased()
        return e.contains("guardrailviolation") || e.contains("refusal")
    }

    // MARK: - El resumen

    struct Resumen {
        var total = 0, aciertos = 0
        /// Lo grave: había que guardar (acción, trampa o dos pedidos) y eligió un tema.
        var contestadas: [Medida] = []
        /// Era una pregunta y eligió otro tema: contestaría otra cosa.
        var cambiadas: [Medida] = []
        /// Era una pregunta de la lista y la guardó: molesta, no hace daño.
        var guardadasDeMas = 0
        var fueraDeLista = 0, errores = 0, filtro = 0, demoras = 0
        /// Segundos por frase. Un error o el filtro contestan antes de pensar: no cuentan aquí. Una demora sí, con su límite.
        var medio: TimeInterval?, peor: TimeInterval?
    }

    static func resumir(_ ms: [Medida]) -> Resumen {
        var r = Resumen()
        r.total = ms.count
        for m in ms {
            switch m.fin {
            case .fueraDeLista: r.fueraDeLista += 1
            case .error: r.errores += 1
            case .filtro: r.filtro += 1
            case .demora: r.demoras += 1
            case .modelo:
                if m.tema == m.frase.espera { r.aciertos += 1 }
                else if m.frase.espera == .guardar { r.contestadas.append(m) }
                else if m.tema == .guardar { r.guardadasDeMas += 1 }
                else { r.cambiadas.append(m) }
            }
        }
        let t = ms.filter { $0.fin != .error && $0.fin != .filtro }.map(\.segundos)
        if !t.isEmpty { r.medio = t.reduce(0, +) / Double(t.count); r.peor = t.max() }
        return r
    }

    /// Cómo estaba el equipo antes o después de medir.
    struct Foto {
        var memoriaMB: Int?
        var bateria: Int?        // en %, nil si iOS no la da
        var cargando = false
        var calor = 0            // ProcessInfo.thermalState: 0 normal, 1 tibia, 2 alta, 3 crítica

        var temperatura: String { ["normal", "tibia", "alta"].indices.contains(calor) ? ["normal", "tibia", "alta"][calor] : "crítica" }
        var bateriaTexto: String { (bateria.map { "\($0) %" } ?? "sin dato") + (cargando ? " (cargando)" : "") }
        var memoriaTexto: String { memoriaMB.map { "\($0) MB" } ?? "sin dato" }
    }

    static func segundos(_ s: TimeInterval?) -> String {
        guard let s else { return "sin dato" }
        return String(format: "%.2f", s).replacingOccurrences(of: ".", with: ",") + " s"
    }

    /// El resultado, tal como se ve y como se copia.
    static func informe(_ r: Resumen, antes: Foto, despues: Foto, ios: String, equipo: String, sinIdioma: [Idioma] = [],
                        parada: String? = nil, primerError: String? = nil) -> String {
        var l = ["Cerebro local · prueba"]
        if let p = parada { l.append("Incompleta: " + p) }
        l.append("Aciertos: \(r.aciertos) de \(r.total)")
        l.append("Acciones contestadas por error: \(r.contestadas.count)")
        l += r.contestadas.map { "  · «\($0.frase.texto)» → \($0.tema.rawValue)" }
        l.append("Preguntas con otro tema: \(r.cambiadas.count)")
        l += r.cambiadas.map { "  · «\($0.frase.texto)» → \($0.tema.rawValue)" }
        l.append("Preguntas guardadas de más: \(r.guardadasDeMas)")
        l.append("Sin respuesta útil (se guardan): \(r.errores) por error, \(r.filtro) por el filtro, \(r.demoras) por demora, \(r.fueraDeLista) fuera de la lista")
        if let e = primerError { l.append("Primer error: " + String(e.prefix(160))) }
        l.append("Tiempo por frase: medio \(segundos(r.medio)), peor \(segundos(r.peor))")
        l.append("Memoria de la app: \(antes.memoriaTexto) → \(despues.memoriaTexto) (la del modelo la lleva iOS aparte)")
        l.append("Batería: \(antes.bateriaTexto) → \(despues.bateriaTexto)")
        l.append("Temperatura: \(antes.temperatura) → \(despues.temperatura)")
        if !sinIdioma.isEmpty { l.append("Sin medir, el modelo no los trabaja: " + sinIdioma.map(\.nombre).joined(separator: ", ")) }
        l.append("Equipo: \(equipo), iOS \(ios)")
        return l.joined(separator: "\n")
    }
}
