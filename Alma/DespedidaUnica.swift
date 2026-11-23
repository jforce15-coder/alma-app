import Foundation

/// Despedida única (Juan, 19-nov-2026: «solo te puedes despedir una vez, a menos que haya una interrupción del usuario
/// antes de cortar la llamada… si te despides, cuelgas, pero dejas unos segundos después de despedirte para esperar una
/// respuesta. Si el usuario no responde, cuelgas»). En una llamada normal de la app (la roca, el anillo) el silencio no
/// cierra la llamada (LlamadaContinua): si Alma se despedía y no usaba end_call, la llamada quedaba abierta. Ahora, cuando
/// lo último que dijo Alma es una despedida, la app espera `tras` segundos de silencio desde que su voz terminó y cuelga.
/// Si Juan habla en ese rato, no cuelga: la conversación sigue y una despedida nueva vuelve a empezar la cuenta.
/// La regla del Hub (voz.js, DESPEDIDA ÚNICA) le pide a Alma lo mismo con end_call; esto es el respaldo de la app.
/// Guardia 23-nov-2026 (Juan: «Alma se está despidiendo 2 o incluso 3 veces en modo conferencia… se despide, pero la
/// llamada queda activa»): en conferencia y en el Modo calle la app no miraba la despedida (ahí Alma no debe despedirse),
/// pero el modelo igual se despedía cuando ElevenLabs le avisaba del silencio («...» cada ~10 s) y la llamada seguía
/// abierta hasta 30 s: otra despedida en cada aviso. Ahora:
///   1. En conversación continua (calle, conferencia, llamada larga) la despedida cierra la llamada `trasContinua` s
///      después de que su voz terminó: sin esperar respuesta (para volver, se dice «Alma»).
///   2. Una cortesía de Juan después de la despedida («gracias», «vale», «igualmente») no la reabre: se cuelga igual.
///   3. Una segunda despedida sin que Juan haya dicho algo nuevo no suena nunca: se calla y la llamada se corta ya.
/// Guardia 23-nov-2026 (tarde; Juan: «Alma se despide pero nunca cuelga la llamada»). En conferencia Alma dijo «Gracias por
/// tu tiempo, ¡que tengas un excelente día!»: la lista de frases no la reconoció («que tengas un buen» no es «que tengas un
/// excelente») y la ficha le prohibía end_call; la llamada siguió abierta con «Te escucho». Juan: «se despide una sola vez,
/// después silencio y debe desconectar la llamada», en todos los modos. Ahora, por pirámide:
///   a. Alma se despide con end_call en el mismo turno (ficha y voz del Hub) y la app corta en cuanto lo ve.
///   b. El detector entiende la forma de una despedida (deseo «que tengas/pases…», adjetivo + día/tarde/noche/viaje,
///      «gracias por tu tiempo», «me despido»…), no solo una lista fija. Sin nada nuevo de Juan, corta a `tras` (1.5 s).
///   c. Respaldo final: `forzado` s después de su voz la llamada se cierra aunque haya ruido o una herramienta en curso;
///      solo algo nuevo de Juan (escrito, no una cortesía) la deja abierta.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/DespedidaUnica.
enum DespedidaUnica {
    /// Segundos de silencio después de la despedida (cuando su voz terminó de sonar) antes de colgar. Antes 5 s en la llamada
    /// normal; desde el 23-nov-2026 igual que en conversación continua: una despedida y se corta.
    static let tras: TimeInterval = 1.5
    /// Respaldo final: a estos segundos del fin de su voz se corta aunque suene ruido o haya una herramienta en curso.
    static let forzado: TimeInterval = 3
    /// Si la voz de la despedida nunca llega a sonar, cuelga a estos segundos.
    static let tope: TimeInterval = 8
    /// Juan hablando (el micrófono oyó voz hace menos de esto): no se cuelga encima de él.
    static let oyendo: TimeInterval = 1.5
    /// Una despedida es una frase corta: más palabras en la última frase ya no es un cierre.
    static let palabrasMaximas = 14
    /// Conversación continua (calle, conferencia, llamada larga): segundos tras el fin de la voz de la despedida para cortar.
    static let trasContinua: TimeInterval = 1.5
    /// Una cortesía es una frase corta, de estas palabras nada más.
    static let palabrasCortesia = 6

    /// ¿Lo último que dijo Alma es una despedida? Mira solo la última frase (sin pregunta) y busca un cierre claro
    /// («que descanses», «hasta luego», «te dejo», «si me necesitas, aquí estoy»). «¿Algo más?» o una respuesta con datos, no.
    static func esDespedida(_ texto: String) -> Bool {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty, !limpio.hasSuffix("?") else { return false }
        let frases = limpio.components(separatedBy: CharacterSet(charactersIn: ".!?…\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard var ultima = frases.last else { return false }
        // «Si me necesitas, aquí estoy» o «Que descanses, Juan»: la última frase puede ser corta; se junta con la de antes.
        if frases.count > 1, ultima.split(separator: " ").count <= 2 { ultima = frases[frases.count - 2] + " " + ultima }
        let n = ultima.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
        let palabras = n.split(separator: " ").map(String.init)
        guard !palabras.isEmpty, palabras.count <= palabrasMaximas else { return false }
        let junto = " " + palabras.joined(separator: " ") + " "
        if cierres.contains(where: { junto.contains(" " + $0 + " ") }) { return true }
        return deseoDeCierre(palabras)
    }
    private static let cierres = ["que descanses", "descansa", "hasta luego", "hasta pronto", "hasta manana", "hasta la proxima",
                                  "hasta otra", "nos vemos", "nos hablamos", "hablamos luego", "hablamos despues", "cuidate",
                                  "cuidese", "te dejo", "me despido", "adios", "bye", "chao", "chau", "que te vaya bien",
                                  "que estes bien", "que este bien", "feliz noche", "feliz dia", "buen fin de semana",
                                  "que tengas buen", "que tengas un buen", "que tengas una buena", "aqui estare", "estare aqui",
                                  "solo llamame", "si me necesitas", "cuando me necesites", "buen descanso", "que aproveches",
                                  "buen camino", "buen viaje", "buen vuelo", "feliz tarde", "gracias por tu tiempo",
                                  "gracias por llamar", "gracias por la llamada", "fue un gusto", "fue un placer",
                                  "un gusto hablar", "un placer hablar", "que lo disfrutes", "disfruta tu", "disfruta el",
                                  "disfruta la"]
    /// La forma de un deseo de cierre, no una frase fija: «que tengas/pases/disfrutes …» seguido de un buen deseo, o un
    /// adjetivo bueno pegado a un momento («excelente día», «linda tarde», «bonito viaje»).
    private static func deseoDeCierre(_ p: [String]) -> Bool {
        for (i, w) in p.enumerated() where w == "que" && i + 1 < p.count && deseos.contains(p[i + 1]) {
            let resto = p[(i + 2)...].prefix(4)
            if resto.contains(where: { buenos.contains($0) || momentos.contains($0) }) { return true }
        }
        // Sin «que tengas», «buen día» o «buenas tardes» también es un saludo: ahí solo cuentan los adjetivos que no saludan.
        for i in 0..<max(0, p.count - 1) where buenos.contains(p[i]) && !saludan.contains(p[i]) && momentos.contains(p[i + 1]) { return true }
        return false
    }
    private static let deseos: Set<String> = ["tengas", "pases", "disfrutes", "tenga", "pase", "disfrute", "tengan", "pasen"]
    private static let buenos: Set<String> = ["buen", "buena", "buenos", "buenas", "excelente", "lindo", "linda", "bonito", "bonita",
                                              "feliz", "gran", "hermoso", "hermosa", "maravilloso", "maravillosa", "increible",
                                              "estupendo", "estupenda", "genial", "tranquilo", "tranquila", "lindisimo", "bello", "bella"]
    private static let saludan: Set<String> = ["buen", "buena", "buenos", "buenas"]
    private static let momentos: Set<String> = ["dia", "tarde", "noche", "semana", "finde", "viaje", "vuelo", "descanso", "camino",
                                                "regreso", "domingo", "sabado", "lunes", "martes", "miercoles", "jueves", "viernes",
                                                "reunion", "cena", "comida", "almuerzo", "jornada", "manana", "fin"]

    /// ¿Lo que dijo Juan tras la despedida es solo una cortesía («gracias», «vale, gracias», «igualmente», «adiós»)? Entonces
    /// no es algo nuevo: no reabre la conversación. Una pregunta o un pedido sí («Gracias. ¿Y lo de Gabriel?»).
    static func esCortesia(_ texto: String) -> Bool {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.contains("?") else { return false }
        let n = limpio.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
        let palabras = n.split(separator: " ").map(String.init)
        if palabras.isEmpty { return true }   // ruido sin palabras: nada nuevo
        guard palabras.count <= palabrasCortesia else { return false }
        return palabras.allSatisfy { cortesias.contains($0) }
    }
    private static let cortesias: Set<String> = ["gracias", "muchas", "mil", "muchisimas", "vale", "ok", "okey", "okay", "va", "dale",
        "listo", "perfecto", "igualmente", "tu", "tambien", "adios", "bye", "chao", "chau", "hasta", "luego", "pronto", "manana",
        "nos", "vemos", "si", "no", "nada", "mas", "eso", "es", "todo", "bueno", "sale", "genial", "alma", "juan", "de",
        "acuerdo", "claro", "aja", "mhm", "eh", "ah", "ya", "bien", "super", "excelente", "aqui", "estoy", "que", "descanses",
        "cuidate", "un", "abrazo", "besos", "beso", "saludos", "the", "thanks", "thank", "you", "lo", "mismo"]

    /// ¿Qué hace la app con una despedida nueva de Alma? `antes`: cuándo fue la despedida anterior de esta conversación
    /// (nil: no hubo); `juanSiguio`: la última vez que Juan dijo algo que no es cortesía. En conversación continua hay una
    /// sola por conversación (en una reunión cualquier voz de fondo «siguió»). En una llamada normal, si Juan no dijo nada
    /// nuevo desde la anterior, es la segunda. La segunda no suena y la llamada se corta.
    enum Vez: Equatable { case primera, segunda }
    static func queHace(antes: Date?, juanSiguio: Date?, continua: Bool) -> Vez {
        guard let a = antes else { return .primera }
        if continua { return .segunda }
        if let j = juanSiguio, j >= a { return .primera }   // Juan siguió con algo nuevo: esta es otra despedida legítima
        return .segunda
    }

    /// ¿Ya cuelga la app? Alma se despidió en `desde`; `finVoz` es cuándo termina (o terminó) de sonar su voz; `juanHablo`,
    /// la última vez que Juan dijo algo (lo que llegó escrito); `vozJuan`, la última vez que el micrófono oyó su voz;
    /// `trabajando`, si hay una herramienta en curso (no se cuelga a media búsqueda).
    /// `juanHablo` cuenta solo lo nuevo (no las cortesías). `continua`: calle, conferencia o llamada larga (corte rápido).
    static func cuelga(desde: Date, finVoz: Date, juanHablo: Date?, vozJuan: Date, trabajando: Bool, ahora: Date, continua: Bool = false) -> Bool {
        if let j = juanHablo, j >= desde { return false }   // Juan dijo algo nuevo: la llamada sigue
        let sono = finVoz > desde, base = sono ? finVoz : desde
        guard ahora >= base else { return false }   // la despedida todavía suena
        if !sono { return ahora.timeIntervalSince(desde) >= tope }
        if ahora.timeIntervalSince(base) >= forzado { return true }   // respaldo final: ni el ruido ni una herramienta la dejan abierta
        if trabajando { return false }
        if ahora.timeIntervalSince(vozJuan) < oyendo { return false }
        return ahora.timeIntervalSince(max(base, vozJuan)) >= (continua ? trasContinua : tras)
    }
}
