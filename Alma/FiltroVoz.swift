import Foundation

/// Filtro de la voz (Hub pc1795362470439; Juan, 22-nov-2026): lo que Alma no debe decir aunque ElevenLabs ya lo haya
/// convertido en voz. En una conferencia con gente al lado, Alma dijo «skip_turn» en voz alta 5 veces aunque la app ya lo
/// detectaba (ComandoInterno): la marca para callarla se borraba con cualquier voz que llegara (otra persona hablando, el
/// resultado de una herramienta) y el audio de esa misma respuesta, que llegaba después, sonaba. Y repetía frases seguidas
/// («Te leo. Te leo.», «Te dejo, Juan. Si me necesitas, aquí estoy.» dos veces).
/// Ahora:
///   1. Cada respuesta que se calla se recuerda por su número (`event_id`, el mismo en su texto y en todo su audio): su
///      audio no suena llegue cuando llegue, y nada de lo que pase alrededor la vuelve a encender.
///   2. Con el texto por letra que trae cada trozo de audio (`alignment`), la app quita del audio solo el pedazo que no va:
///      el nombre de una herramienta y una oración igual a la anterior. Se decide antes de que suene.
///   3. Una respuesta entera igual a la anterior (de 3 palabras o más, en menos de `ventana`) se calla. Una oración igual
///      a la anterior solo se quita dentro de la misma respuesta: un «Sí.» a dos preguntas distintas suena las dos veces.
/// Si ElevenLabs cortó a Alma (oyó voz), lo que diga después sí suena aunque sea igual: puede que no se haya oído.
///   4. Tras un silencio (Juan, 10-dic-2026: «se queda repitiendo en loop, sobre todo cuando hay silencios»): en una llamada
///      real Alma dijo «Gracias por la paciencia; apenas tenga el nombre te lo digo.» cuatro veces, una por cada silencio de
///      7 s, mientras la secretaria trabajaba. Si Juan no dijo nada desde la última respuesta, lo que Alma ya dijo en los
///      últimos `ventanaSilencio` no vuelve a sonar: se decide con el primer trozo de audio (si empieza igual que algo
///      reciente), antes de que suene, porque el texto completo a veces llega después del audio.
///      Guardia 12-dic-2026 (Hub #1594): el primer trozo puede traer una o dos palabras («Te entie»): se junta con los
///      siguientes hasta tener 3 palabras completas (sin la palabra cortada), y lo ya dicho también debe tener 3 o más
///      (un «Claro.» de antes no calla «Claro, ahora te cuento…»). Y una respuesta que empieza con algo ya dicho también
///      se calla.
///   5. Tras un sí o una frase de 8+ palabras igual a algo de los últimos 5 min (Juan, 10-dic-2026, conv de las 11:27 UTC:
///      la misma oferta 5 veces en los segundos 175-256, una justo después de «Eh, sí»). Asentir no pide nada nuevo: cuenta
///      como silencio. Y una frase larga ya dicha se calla aunque Juan haya hablado, salvo que pida que se repita
///      («¿qué dijiste?», «no te oí»). La app le avisa a Alma que ya lo dijo (`notaRepetida`).
///   6. Guardia 14-dic-2026 (conv de las 15:21 UTC, Juan en bici): Alma preguntó «¿cuál es la dirección de la escuela?», Juan
///      contestó y no se entendió; la misma pregunta se calló (reglas 3 y 5) y la nota le pidió callar: la llamada quedó muda.
///      Si Juan contestó algo (no solo asentir, aceptar ni pedir que repita), una pregunta repetida suena una vez (la de la
///      respuesta siguiente, `pase`); la nota de una pregunta callada le da salida (`nota(pregunta:)`).
///   7. Guardia 18-dic-2026 (Hub #1951, conv_1201ma4zwbtne3qrpxmvs9fjcy6y, segundos 113-129): con un encargo de Los 4 en
///      espera, Juan dijo «Vale, vale», «Sí, está bien», «Está bien» y Alma preguntó tres veces «¿Quieres que te avise en
///      cuanto llegue la respuesta de Los Cuatro?», cada vez con otra entrada («Gracias por tu paciencia.», «Gracias.»,
///      «Perfecto.»): la frase entera cambiaba y nada la atrapó. Tras un silencio o un asentir, si la pregunta final (de
///      `palabrasRepetida` o más) ya la hizo en los últimos `ventanaSilencio`, la respuesta se calla aunque cambie
///      el inicio, si ese inicio es una entrada corta (`entradaMaxima`): si trae algo nuevo, suena.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/FiltroVoz.
struct FiltroVoz {
    enum Motivo: Equatable { case comando, repetida }

    /// Una letra del trozo de audio y cuándo suena (ms desde el principio del trozo).
    struct Letra: Equatable { let c: String; let inicio: Int; let dura: Int }

    /// Cuánto tiempo cuenta una respuesta como «la anterior».
    static let ventana: TimeInterval = 30
    /// Una respuesta repetida se calla solo si tiene al menos estas palabras («Sí.» dos veces puede ser a dos preguntas).
    static let palabrasRepetida = 3
    /// Tras un silencio, cuánto tiempo cuenta lo que Alma ya dijo como «ya lo dijo».
    static let ventanaSilencio: TimeInterval = 300
    /// Cuántas respuestas recientes se recuerdan.
    static let cuantasRecientes = 6
    /// Una frase de al menos estas palabras igual a algo de los últimos `ventanaSilencio` se calla aunque Juan haya hablado.
    static let palabrasBucle = 8
    /// Lo que la app le dice a Alma (contextual_update) cuando calla una repetición, para que no la vuelva a intentar.
    static let notaRepetida = "Lo que ibas a decir ya lo dijiste hace un momento y Juan lo oyó: no lo repitas. Si Juan ya te dijo que sí, haz ahora lo que ofreciste (usa la herramienta) sin volver a ofrecerlo. Si no hay nada nuevo, quédate callada con skip_turn."
    /// Palabras que solo asienten («Eh, sí», «Está bien»): no piden nada nuevo.
    static let asentir: Set<String> = ["si", "eh", "em", "mm", "mmm", "aja", "ok", "okay", "va", "vale", "sale", "dale", "claro", "bueno",
                                       "bien", "esta", "listo", "perfecto", "gracias", "exacto", "correcto", "ya", "porfa", "por",
                                       "favor", "de", "acuerdo", "alma", "oye"]
    /// Primeras palabras con que Juan acepta lo que Alma ofreció («Sí, muéstrame…»): no es contestar otra cosa.
    static let aceptar: Set<String> = ["si", "claro", "dale", "ok", "okay", "va", "vale", "sale", "listo", "perfecto", "exacto", "correcto", "bueno", "andale", "simon"]
    /// La nota cuando lo callado era una pregunta: que no se quede muda si Juan contestó y no se entendió.
    static let notaPreguntaRepetida = "Esa pregunta ya la hiciste y Juan la oyó. Si Juan todavía no contesta, espera callada con skip_turn. Si contestó y no le entendiste, dile que no le entendiste bien y pregúntalo con otras palabras, más corto (por ejemplo, el nombre del lugar en vez de la dirección)."
    static func nota(pregunta: Bool) -> String { pregunta ? notaPreguntaRepetida : notaRepetida }
    /// ¿Es una pregunta? (el texto crudo, con sus signos)
    static func esPregunta(_ t: String) -> Bool { t.contains("?") || t.contains("¿") }
    /// Lo que va antes de la pregunta final es solo una entrada corta («Gracias.», «Perfecto, Juan.»: `entradaMaxima` palabras
    /// o menos). Si trae algo nuevo (el resultado que esperaba), la respuesta suena aunque repita la pregunta. Regla 7.
    static let entradaMaxima = 4
    static func entradaCorta(_ t: String) -> Bool {
        guard let q = preguntaFinal(t) else { return false }
        return normalizar(t).split(separator: " ").count - q.split(separator: " ").count <= entradaMaxima
    }
    /// La pregunta con que termina la respuesta (normalizada), si tiene `palabrasRepetida` o más palabras; si no, nil.
    /// «Gracias. ¿Quieres que te avise en cuanto llegue?» → «quieres que te avise en cuanto llegue». Regla 7.
    static func preguntaFinal(_ t: String) -> String? {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard x.hasSuffix("?") else { return nil }
        let cuerpo = String(x.dropLast())
        var desde = cuerpo.startIndex
        if let a = cuerpo.range(of: "¿", options: .backwards) { desde = a.upperBound }
        else if let p = cuerpo.rangeOfCharacter(from: CharacterSet(charactersIn: ".!?…"), options: .backwards) { desde = p.upperBound }
        let n = normalizar(String(cuerpo[desde...]))
        return n.split(separator: " ").count >= palabrasRepetida ? n : nil
    }
    /// ¿Juan contestó algo de verdad? Hay palabras, no solo asiente, no pide que repita y no empieza aceptando.
    static func contesto(_ t: String) -> Bool {
        let ps = normalizar(t).split(separator: " ").map(String.init)
        guard let p = ps.first else { return false }
        return !soloAsiente(t) && !pideRepetir(t) && !aceptar.contains(p)
    }

    private(set) var callados: Set<Int> = []
    private var anterior: (texto: String, t: Date)?          // la última respuesta completa (normalizada)
    private var ultimaOracion: (texto: String, t: Date)?     // la última oración que sonó en esta respuesta (normalizada)
    private var evento: Int?
    private var arrastre = ""                                 // la oración que viene de un trozo anterior de esta respuesta
    private var recientes: [(texto: String, t: Date)] = []    // lo último que dijo Alma (normalizado), para los silencios
    private(set) var trasSilencio = false                     // Juan no dijo nada desde la última respuesta de Alma
    private var porDecidir = false                            // el primer trozo de esta respuesta aún no se revisó
    private var revisarBucle = false                          // esa revisión es la de la regla 5 (8+ palabras)
    private var pidioRepetir = false                          // Juan pidió que repita lo último
    private var inicio = ""                                   // el texto de los primeros trozos de esta respuesta, hasta poder decidir (regla 4)
    private var juanContesto = false                          // Juan contestó algo y Alma todavía no responde (regla 6)
    private var pase: Int?                                    // la respuesta (event_id) que puede repetir una pregunta una vez
    private(set) var ultimaCalladaPregunta = false            // lo último que se calló era una pregunta (para la nota)
    private var preguntas: [(texto: String, t: Date)] = []    // las preguntas finales que ya sonaron (normalizadas), regla 7

    /// Un turno de Juan sin palabras (el silencio de ElevenLabs, «...»): lo que Alma ya dijo no se repite.
    mutating func silencio() { trasSilencio = true; pidioRepetir = false; juanContesto = false }
    /// Juan dijo algo: Alma puede volver a decir lo que haga falta. Si solo asintió («Eh, sí»), cuenta como silencio.
    mutating func juanHablo(_ texto: String = "") {
        trasSilencio = FiltroVoz.soloAsiente(texto)
        pidioRepetir = FiltroVoz.pideRepetir(texto)
        juanContesto = FiltroVoz.contesto(texto)
    }

    /// ¿Juan solo asintió? Todas sus palabras son de `asentir` (y hay al menos una).
    static func soloAsiente(_ t: String) -> Bool {
        let ps = normalizar(t).split(separator: " ").map(String.init)
        return !ps.isEmpty && ps.allSatisfy { asentir.contains($0) }
    }

    /// ¿Juan pidió que Alma repita lo último?
    static func pideRepetir(_ t: String) -> Bool {
        normalizar(t).range(of: "\\b(repite|repitelo|otra vez|que dijiste|no te oi|no te escuche|como dijiste|de nuevo)\\b", options: .regularExpression) != nil
    }

    /// ¿Ya lo dijo Alma hace poco? `parcial`: basta con que una de las dos empiece igual que la otra (un trozo del audio).
    /// `minimo`: lo ya dicho también debe tener al menos esas palabras (la regla 5 no calla «Claro, …» por un «Claro.» de antes).
    private func yaDicho(_ n: String, parcial: Bool, ahora: Date, minimo: Int = 0) -> Bool {
        recientes.contains { r in
            guard ahora.timeIntervalSince(r.t) < FiltroVoz.ventanaSilencio else { return false }
            if minimo > 0, r.texto.split(separator: " ").count < minimo { return false }
            return r.texto == n || (parcial && (r.texto.hasPrefix(n + " ") || n.hasPrefix(r.texto + " ")))
        }
    }

    /// La respuesta completa de Alma (agent_response). Si hay que callarla, queda callada por su número y dice por qué.
    mutating func respuesta(_ texto: String, evento e: Int?, ahora: Date = Date()) -> Motivo? {
        let n = FiltroVoz.normalizar(texto)
        var m: Motivo?
        let otraVez = FiltroVoz.esPregunta(texto) && (juanContesto || (e != nil && e == pase))   // regla 6
        if juanContesto { juanContesto = false; pase = e }
        if ComandoInterno.callar(texto) { m = .comando }
        else if !otraVez, !pidioRepetir, n.split(separator: " ").count >= FiltroVoz.palabrasRepetida, let a = anterior, a.texto == n, ahora.timeIntervalSince(a.t) < FiltroVoz.ventana { m = .repetida }
        else if trasSilencio, !n.isEmpty, yaDicho(n, parcial: false, ahora: ahora) || (n.split(separator: " ").count >= FiltroVoz.palabrasRepetida && yaDicho(n, parcial: true, ahora: ahora, minimo: FiltroVoz.palabrasRepetida)) { m = .repetida }   // tras un silencio, «lo ya dicho + algo» también (guardia #1594)
        else if !otraVez, !pidioRepetir, n.split(separator: " ").count >= FiltroVoz.palabrasBucle, yaDicho(n, parcial: false, ahora: ahora) { m = .repetida }
        let fin = FiltroVoz.preguntaFinal(texto)
        if m == nil, trasSilencio, !otraVez, !pidioRepetir, let q = fin, FiltroVoz.entradaCorta(texto), preguntas.contains(where: { $0.texto == q && ahora.timeIntervalSince($0.t) < FiltroVoz.ventanaSilencio }) { m = .repetida }   // regla 7
        if m == nil, let q = fin { preguntas.removeAll { $0.texto == q }; preguntas.append((q, ahora)); if preguntas.count > FiltroVoz.cuantasRecientes { preguntas.removeFirst() } }
        if !n.isEmpty, m != .comando {
            anterior = (n, ahora)
            if m == nil { recientes.removeAll { $0.texto == n }; recientes.append((n, ahora)); if recientes.count > FiltroVoz.cuantasRecientes { recientes.removeFirst() } }
        }
        if m == .repetida { ultimaCalladaPregunta = FiltroVoz.esPregunta(texto) }
        if m != nil, let e = e { callar(e) }
        return m
    }

    mutating func callar(_ e: Int) {
        callados.insert(e)
        if callados.count > 200, let menor = callados.min() { callados.remove(menor) }
    }

    func callado(_ e: Int?) -> Bool { e.map { callados.contains($0) } ?? false }

    /// ElevenLabs cortó a Alma: lo que viene después no cuenta como repetido.
    mutating func corte() { anterior = nil; ultimaOracion = nil; arrastre = "" }

    /// Un trozo de audio con su texto por letra: los tramos (ms, inicio..<fin) que no deben sonar. `nil` = todo el trozo.
    mutating func trozo(evento e: Int?, letras: [Letra], ahora: Date = Date()) -> [Range<Int>]? {
        if e != evento { evento = e; arrastre = ""; inicio = ""; ultimaOracion = nil; porDecidir = trasSilencio || !pidioRepetir; revisarBucle = !trasSilencio; if juanContesto || (e != nil && e == pase) { juanContesto = false; pase = e; porDecidir = false } }   // regla 6: lo decide respuesta()   // respuesta nueva: la oración anterior no cuenta
        guard !letras.isEmpty else { return [] }
        let todo = letras.map { $0.c }.joined()
        // Tras un silencio, el primer trozo que empieza igual a algo que Alma ya dijo calla toda la respuesta. Si Juan habló
        // (regla 5), solo si ese trozo y lo ya dicho tienen 8+ palabras.
        // Guardia #1594: el primer trozo puede traer una o dos palabras («Te entie»): se junta con los siguientes hasta tener
        // las palabras que pide la regla, sin la palabra cortada; lo que ya sonó son como mucho esas palabras.
        if porDecidir {
            inicio += todo
            let minimo = revisarBucle ? FiltroVoz.palabrasBucle : FiltroVoz.palabrasRepetida
            let n = FiltroVoz.palabrasCompletas(inicio)      // sin la última palabra si el trozo la corta a la mitad
            if n.split(separator: " ").count >= minimo || inicio.count > 160 {
                porDecidir = false
                if n.split(separator: " ").count >= minimo, yaDicho(n, parcial: true, ahora: ahora, minimo: minimo) {
                    ultimaCalladaPregunta = FiltroVoz.esPregunta(inicio)
                    if let e = e { callar(e) }
                    arrastre = ""; return nil
                }
            }
        }
        // Todo el trozo es un comando («skip_turn», «Claro. skip_turn»): no suena nada.
        if ComandoInterno.callar(todo) { arrastre = ""; return nil }
        var cortes: [Range<Int>] = []
        var desde = 0                       // índice donde empieza la oración en curso dentro de este trozo
        var venia = !arrastre.isEmpty       // la oración en curso empezó en otro trozo: no se puede quitar entera
        var texto = arrastre
        for (i, l) in letras.enumerated() {
            texto += l.c
            let fin = FiltroVoz.cierra(l.c) && (i + 1 == letras.count || letras[i + 1].c.trimmingCharacters(in: .whitespaces).isEmpty)
            guard fin else { continue }
            if let r = cerrarOracion(texto, letras: letras, desde: desde, hasta: i, venia: venia, ahora: ahora) { cortes.append(r) }
            texto = ""; desde = i + 1; venia = false
        }
        // Lo que queda sin punto al final: si es solo un comando y empezó aquí, se quita; si no, sigue en el próximo trozo.
        let resto = texto
        if !resto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let q = ComandoInterno.quitar(resto)
            if q.habia, q.palabras.isEmpty, !venia, desde < letras.count {
                cortes.append(FiltroVoz.tramo(letras, desde, letras.count - 1)); arrastre = ""
            } else { arrastre = resto }
        } else { arrastre = "" }
        return FiltroVoz.unir(cortes)
    }

    private mutating func cerrarOracion(_ texto: String, letras: [Letra], desde: Int, hasta: Int, venia: Bool, ahora: Date) -> Range<Int>? {
        let q = ComandoInterno.quitar(texto)
        if q.habia, q.palabras.isEmpty { return venia ? nil : FiltroVoz.tramo(letras, desde, hasta) }   // la oración es solo un comando
        let n = FiltroVoz.normalizar(texto)
        guard !n.isEmpty else { return nil }
        let igual = ultimaOracion.map { $0.texto == n && ahora.timeIntervalSince($0.t) < FiltroVoz.ventana } ?? false
        ultimaOracion = (n, ahora)
        return igual && !venia ? FiltroVoz.tramo(letras, desde, hasta) : nil
    }

    /// El tramo de audio de las letras `a...b` (con el espacio que las separa de lo anterior).
    private static func tramo(_ letras: [Letra], _ a: Int, _ b: Int) -> Range<Int> {
        let ini = letras[a].inicio, fin = max(ini, letras[b].inicio + letras[b].dura)
        return ini..<fin
    }

    private static func unir(_ r: [Range<Int>]) -> [Range<Int>] {
        var out: [Range<Int>] = []
        for x in r.sorted(by: { $0.lowerBound < $1.lowerBound }) where !x.isEmpty {
            if let u = out.last, x.lowerBound <= u.upperBound { out[out.count - 1] = u.lowerBound..<max(u.upperBound, x.upperBound) }
            else { out.append(x) }
        }
        return out
    }

    private static func cierra(_ c: String) -> Bool { [".", "!", "?", "…"].contains(c) }

    /// Sin acentos, en minúsculas, solo letras y números separados por un espacio. Sin las marcas de tono («[friendly]»),
    /// que vienen en el texto pero no en el audio.
    /// El texto normalizado sin la última palabra si el trozo termina a media palabra (los trozos de audio cortan donde sea).
    static func palabrasCompletas(_ t: String) -> String {
        let n = normalizar(t)
        guard let u = t.unicodeScalars.last, CharacterSet.alphanumerics.contains(u) else { return n }
        var ps = n.split(separator: " "); if !ps.isEmpty { ps.removeLast() }
        return ps.joined(separator: " ")
    }

    static func normalizar(_ t: String) -> String {
        let sinMarcas = t.replacingOccurrences(of: "\\[[^\\]]*\\]", with: " ", options: .regularExpression)
        let s = sinMarcas.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
        return s.split(separator: " ").joined(separator: " ")
    }

    /// Las letras del `alignment` de ElevenLabs (acepta las dos formas de las claves).
    static func letras(_ a: Any?) -> [Letra] {
        guard let d = a as? [String: Any] else { return [] }
        let cs = (d["chars"] as? [Any])?.map { "\($0)" } ?? []
        let ini = ((d["char_start_times_ms"] ?? d["charStartTimesMs"]) as? [Any])?.map { ($0 as? NSNumber)?.intValue ?? 0 } ?? []
        let du = ((d["char_durations_ms"] ?? d["charDurationsMs"]) as? [Any])?.map { ($0 as? NSNumber)?.intValue ?? 0 } ?? []
        guard !cs.isEmpty, cs.count == ini.count, cs.count == du.count else { return [] }
        return cs.indices.map { Letra(c: cs[$0], inicio: ini[$0], dura: du[$0]) }
    }

    /// Quita del audio PCM de 16 bits los tramos en ms (con `hz` muestras por segundo).
    static func recortar(_ pcm: Data, hz: Double, quitar: [Range<Int>]) -> Data {
        guard !quitar.isEmpty, hz > 0 else { return pcm }
        let n = pcm.count / 2
        var out = Data(); out.reserveCapacity(pcm.count)
        var pos = 0
        for r in quitar {
            let a = min(n, max(pos, Int(Double(r.lowerBound) * hz / 1000))), b = min(n, max(a, Int(Double(r.upperBound) * hz / 1000)))
            if a > pos { out.append(pcm.subdata(in: (pos * 2)..<(a * 2))) }
            pos = b
        }
        if pos < n { out.append(pcm.subdata(in: (pos * 2)..<(n * 2))) }
        return out
    }
}
