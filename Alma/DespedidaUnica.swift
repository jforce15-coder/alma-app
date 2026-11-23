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
/// Lógica pura, sin iOS: se prueba sola en Pruebas/DespedidaUnica.
enum DespedidaUnica {
    /// Segundos de silencio después de la despedida (cuando su voz terminó de sonar) antes de colgar.
    static let tras: TimeInterval = 5
    /// Si la voz de la despedida nunca llega a sonar, cuelga a estos segundos.
    static let tope: TimeInterval = 25
    /// Juan hablando (el micrófono oyó voz hace menos de esto): no se cuelga encima de él.
    static let oyendo: TimeInterval = 1.5
    /// Una despedida es una frase corta: más palabras en la última frase ya no es un cierre.
    static let palabrasMaximas = 14
    /// Conversación continua (calle, conferencia, llamada larga): segundos tras el fin de la voz de la despedida para cortar.
    static let trasContinua: TimeInterval = 1.5
    /// En conversación continua, el ruido sin palabras no la deja abierta más de esto tras la despedida.
    static let ruidoContinua: TimeInterval = 8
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
        return cierres.contains(where: { junto.contains(" " + $0 + " ") })
    }
    private static let cierres = ["que descanses", "descansa", "hasta luego", "hasta pronto", "hasta manana", "hasta la proxima",
                                  "nos vemos", "nos hablamos", "hablamos luego", "hablamos despues", "cuidate", "te dejo",
                                  "adios", "bye", "chao", "chau", "que te vaya bien", "que estes bien", "feliz noche", "feliz dia",
                                  "buen fin de semana", "que tengas buen", "que tengas un buen", "que tengas una buena",
                                  "aqui estare", "estare aqui", "solo llamame", "si me necesitas", "cuando me necesites",
                                  "buen descanso", "que aproveches", "buen camino", "buen viaje", "feliz tarde"]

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
        if let j = juanHablo, j >= desde { return false }
        if trabajando { return false }
        let sono = finVoz > desde, base = sono ? finVoz : desde, espera = sono ? (continua ? trasContinua : tras) : tope
        guard ahora >= base else { return false }
        if ahora.timeIntervalSince(base) >= (continua ? ruidoContinua : ruido) { return true }   // sonido sin palabras (tele, calle): no la deja abierta
        if ahora.timeIntervalSince(vozJuan) < oyendo { return false }
        return ahora.timeIntervalSince(max(base, vozJuan)) >= espera
    }
    /// Sonido en el micrófono sin que llegue nada escrito (ruido) no detiene el colgado más de esto.
    static let ruido: TimeInterval = 40
}
