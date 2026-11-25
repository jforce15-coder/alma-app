import Foundation

/// Voz local conversacional (Juan, 24-nov-2026: «Con la voz local estamos usando la voz del iPhone y por eso se escucha
/// completamente robótica… Quiero una voz local conversacional»). Lógica pura, con sus pruebas en Pruebas/VozNeural; lo que
/// toca iOS está en HablaPorFrases y VocesLocales (VozKokoro.swift).
/// Lo que pasaba (pasos de la app del 24-nov-2026): la voz gratis (Pocket) sí estaba en el teléfono y sí habló, pero cuando
/// dos frases tardaron un poco más en armarse que en sonar (1,6 s de voz en 2,5 s), el resto de la conversación se fue a la
/// voz del iPhone; si una frase pasaba el límite de espera, igual. Y Kokoro, su respaldo, nunca se bajaba solo.
/// Ahora (la voz neural es lo normal; la del iPhone, la excepción):
/// · Cadena por frase: la voz gratis (Pocket) → Kokoro → la voz del iPhone. La del iPhone solo si las neurales fallan de
///   verdad (error, o ningún audio en varios segundos) y solo para esa frase: la siguiente vuelve a intentar la neural.
/// · Un motor que falla `maxFallos` veces en la misma conversación ya no se intenta en ella (no hace esperar cada frase).
/// · Lenta no es falla: si el teléfono va lento (calor, otra app), la frase se junta entera antes de sonar (una pausa entre
///   frases en vez de huecos a media palabra), con la misma voz neural.
/// · El texto se dice como se habla (horas, números, dinero y siglas con palabras) y entre frases hay una pausa según el signo.
enum VozNeuralReglas {

    enum Motor: String, CaseIterable { case pocket, kokoro, iphone }

    // MARK: - Qué motor dice cada frase

    /// Tras estas fallas (error o sin audio) en una conversación, ese motor ya no se intenta en ella.
    static let maxFallos = 2

    /// El motor de la próxima frase: el primero de la cadena que no se dio por perdido en esta conversación; si no queda
    /// ninguno neural, la voz del iPhone. La voz del iPhone nunca va antes que una neural lista.
    static func motor(cadena: [Motor], fallos: [Motor: Int]) -> Motor {
        cadena.first { $0 != .iphone && (fallos[$0] ?? 0) < maxFallos } ?? .iphone
    }

    /// Falló `m` con esta frase: la misma frase con el siguiente de la cadena (y la voz del iPhone si no queda otro).
    static func siguiente(despuesDe m: Motor, cadena: [Motor], fallos: [Motor: Int]) -> Motor {
        guard let i = cadena.firstIndex(of: m) else { return .iphone }
        return cadena[(i + 1)...].first { $0 != .iphone && (fallos[$0] ?? 0) < maxFallos } ?? .iphone
    }

    /// ¿Se usa la voz del iPhone? Solo sin ninguna neural en la cadena o con todas perdidas en esta conversación.
    static func usaIphone(cadena: [Motor], fallos: [Motor: Int]) -> Bool { motor(cadena: cadena, fallos: fallos) == .iphone }

    // MARK: - Trabada (no lenta)

    /// Cuánto se espera un trozo de audio antes de dar la frase por trabada: el primero de la frase, 6 s (12 s si el modelo
    /// aún no estaba abierto: la primera vez lo abre); los siguientes, 4 s entre trozo y trozo.
    static func sinAudio(primerTrozo: Bool, fria: Bool) -> Double { primerTrozo ? (fria ? 12 : 6) : 4 }

    // MARK: - Lenta: juntar la frase antes de sonar

    /// Cuánto tarda en armarse un segundo de voz (media móvil: 0,5 la de antes + 0,5 la nueva). Frases de menos de 0,3 s de
    /// voz no cuentan (el «sí» o el «ajá» no dicen nada del teléfono).
    static func ritmo(_ antes: Double?, segundos: Double, audio: Double) -> Double? {
        guard audio >= 0.3, segundos >= 0 else { return antes }
        let r = segundos / audio
        guard let a = antes else { return r }
        return a * 0.5 + r * 0.5
    }

    /// ¿Se junta la frase entera antes de sonar? Sí si se arma más lento que 0,9 s por segundo de voz (se oirían huecos a
    /// media palabra); se suelta otra vez por debajo de 0,7 (con margen, para no ir y venir).
    static func juntar(ritmo: Double?, antes: Bool) -> Bool {
        guard let r = ritmo else { return antes }
        return antes ? r > 0.7 : r > 0.9
    }

    // MARK: - Sin huecos: cuándo empieza a sonar la oración (Juan, 25-nov-2026)

    /// Juan: «se escucha el corte y después vuelve a leer». La voz gratis entrega el audio en bloques de 6 cuadros (0,48 s)
    /// mientras lo arma. Si suena apenas llega, hay huecos: tras el primer pedacito (0,16 s) el bloque siguiente tarda
    /// `ritmo` × 0,48 s en armarse; y si el teléfono arma más lento que lo que dura la voz (ritmo > 1), la cola se vacía a
    /// media oración. Ahora la oración se junta hasta que lo que queda por sonar (`enCola`, lo de la oración anterior) más lo
    /// juntado alcanza para no cortarse: (ritmo − 1) × lo que falta de la oración + un bloque, con 15 % de margen. Con un
    /// teléfono rápido es medio bloque más de espera al empezar; con uno lento, la oración entera. La siguiente oración se
    /// arma mientras suena la actual (así casi siempre entra al instante).
    static func soltar(enCola: Double, junto: Double, falta: Double, ritmo: Double) -> Bool {
        let r = ritmo * margenRitmo
        return enCola + junto >= Swift.max(0, r - 1) * falta + r * segundosBloque + respiroBloque
    }
    static let margenRitmo = 1.15, segundosBloque = 0.48, respiroBloque = 0.1
    /// El ritmo para decidir: el de este teléfono (lo último medido, guardado) o, si aún no hay, `ritmoSinMedir`; y si esta
    /// oración ya va más lenta (con al menos 1 s de voz), ese.
    static func ritmoParaSoltar(guardado: Double?, segundos: Double, audio: Double) -> Double {
        let r = guardado ?? ritmoSinMedir
        return audio >= 1 && segundos > 0 ? Swift.max(r, segundos / audio) : r
    }
    static let ritmoSinMedir = 0.9
    /// Cuánto dura una oración dicha por la voz gratis, por sus letras (medido con la de Alma más grave y pausada: 160-170
    /// letras ≈ 10 s; se redondea hacia arriba para no quedarse corto).
    static func duracion(_ frase: String) -> Double { Double(frase.count) * segundosPorLetra }
    static let segundosPorLetra = 0.065
    /// Una oración de la voz local llega hasta estas letras sin partirse (la típica de Alma, de hasta ~180, entra entera).
    static let maxOracion = 240
    /// Dónde se guarda el último ritmo medido de la voz gratis en este teléfono (para la primera oración de la llamada).
    static let claveRitmo = "voz_gratis_ritmo"

    // MARK: - Frases cortas, con la siguiente

    /// Una frase de menos de `minPalabras` palabras va junto con la siguiente (o con la anterior, si es la última), si juntas
    /// no pasan de `max` letras; si terminaba en punto o exclamación, se une con una coma («¡Hola, Juan!» + «¿Cómo vas?» →
    /// «Hola, Juan, ¿Cómo vas?»). La voz gratis se oye mejor con contexto: sola, «¡Hola, Juan!» o «¿Lo uno?» salían comidas;
    /// y con un punto en medio se quedaba callada segundos. Medido con Whisper (24-nov-2026, 54 tomas): de 18-27 % de
    /// palabras mal a 7-14 %. Las preguntas conservan su signo.
    static func unirCortas(_ frases: [String], minPalabras: Int = 5, max: Int = 180) -> [String] {
        let palabras = { (f: String) in f.split(whereSeparator: { $0.isWhitespace }).count }
        var out: [String] = []
        for f in frases {
            if let u = out.last, palabras(u) < minPalabras, u.count + 1 + f.count <= max { out[out.count - 1] = conComa(u) + " " + f }
            else { out.append(f) }
        }
        if out.count > 1, let u = out.last, palabras(u) < minPalabras, out[out.count - 2].count + 1 + u.count <= max {
            out.removeLast(); out[out.count - 1] = conComa(out[out.count - 1]) + " " + u
        }
        return out
    }

    /// «¡Hola, Juan!» → «Hola, Juan,» · «Listo.» → «Listo,» · «¿Cómo vas?» igual (la pregunta conserva su tono).
    static func conComa(_ f: String) -> String {
        guard let u = f.last, u == "." || u == "!" else { return f }
        var t = String(f.dropLast())
        if u == "!", t.hasPrefix("¡") { t.removeFirst() }
        return t + ","
    }

    // MARK: - Pausas entre frases

    /// El silencio después de una frase, según cómo termina: pregunta o exclamación, más; puntos suspensivos, lo que más;
    /// dos puntos o punto y coma, menos. Así suena a alguien que habla, no a una lista leída.
    static func pausa(_ frase: String) -> Double {
        let f = frase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = f.last(where: { !"\"”»)".contains($0) }) else { return 0 }
        switch u {
        case "?", "!": return 0.22
        case "…": return 0.3
        case ".": return 0.16
        case ":", ";": return 0.12
        default: return 0.08
        }
    }

    /// Con la voz gratis, entre oraciones un respiro más (Juan, 25-nov-2026, tras oír las pausas A, unos 0,32 s, y B, unos
    /// 0,55 s: «las dos son las mejores»; se deja en medio, unos 0,4 s). Lo que suena entre dos oraciones es la cola de una
    /// (VozPocketReglas.pulir), esta pausa y la entrada de la otra: medido (66 oraciones), de 0,31 s a unos 0,40 s de media. Kokoro y la voz del
    /// iPhone quedan igual.
    static let respiroVozGratis = 0.10
    static func pausa(_ frase: String, motor: Motor) -> Double { pausa(frase) + (motor == .pocket ? respiroVozGratis : 0) }

    /// Un silencio de `segundos` en PCM de 16 bits a `hz`.
    static func silencio(_ segundos: Double, hz: Int) -> Data {
        let n = max(0, Int(Double(hz) * segundos))
        return Data(count: n * 2)
    }

    // MARK: - El texto como se habla

    /// Horas a lo natural («a las 15:30» → «a las tres y media de la tarde»; «13:00» → «la una de la tarde»), luego lo de
    /// FonemasES.normalizar (números, dinero, porcentajes, siglas) y sin emojis. Lo que no es hora queda igual.
    static func texto(_ t: String) -> String {
        var s = sereno(quitarEmojis(t))
        s = cambiar(s, #"\b(a\s+)?(las?\s+)?(\d{1,2}):(\d{2})(\s*(?:h|hrs?|horas)\b)?"#) { g in
            guard let h = Int(g[3]), let m = Int(g[4]), h < 24, m < 60 else { return g[0] }
            let (dicha, una) = hora(h, m)
            let art = g[2].isEmpty && g[1].isEmpty ? "" : (una ? "la " : "las ")
            return g[1] + art + dicha
        }
        s = FonemasES.normalizar(s)
        return s.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Sereno: que la voz no actúe (Juan, 25-nov-2026)

    /// Juan: «sobre todo con voz local, la voz es demasiado dramatizada». La voz gratis lee los signos como actuación: los
    /// «¡…!» los dice gritados, una palabra en MAYÚSCULAS la enfatiza y los «…» la vuelven teatral. Antes de la voz neural
    /// (las [notas] y el markdown ya los quita ClaudioLocalReglas.paraDecir): sin «¡», «!» → «.», «?!» → «?», «…» → «.», y
    /// una palabra gritada (5 letras o más, o «NO», «YA», «MUY»…) en minúsculas. Las siglas cortas («PR», «PDF») quedan:
    /// FonemasES las deletrea. Las preguntas conservan su signo.
    static func sereno(_ t: String) -> String {
        var s = t.replacingOccurrences(of: "¡", with: "")
        for (patron, por) in [(#"\?\s*!+|!+\s*\?"#, "?"), (#"\?{2,}"#, "?"), (#"!+"#, "."), (#"\.{3,}|…"#, ".")] {
            s = s.replacingOccurrences(of: patron, with: por, options: .regularExpression)
        }
        s = cambiar(s, #"\b[A-ZÁÉÍÓÚÑÜ]{2,}\b"#, opciones: []) { g in
            let p = g[0].lowercased()
            return g[0].count >= 5 || gritadas.contains(p) ? p : g[0]
        }
        for (patron, por) in [(#"\.(\s*\.)+"#, "."), (#"\s+([,.?])"#, "$1"), (#"\s{2,}"#, " ")] {
            s = s.replacingOccurrences(of: patron, with: por, options: .regularExpression)
        }
        return s.trimmingCharacters(in: .whitespaces)
    }
    /// Palabras cortas que en mayúsculas son un grito, no una sigla (las mismas que FonemasES no deletrea).
    static let gritadas: Set<String> = ["no", "sí", "si", "ya", "hoy", "muy", "más", "mas", "fin", "uno", "dos", "son", "hay"]

    /// La entrada suave (Juan, 25-nov-2026: «el ingreso de la nueva voz tiene que ser más suave»): el primer trozo de lo que
    /// dice sube de volumen en `segundos` (medio coseno, de 0 a 1), sin golpe. PCM de 16 bits; lo demás queda igual.
    static let segundosFundido = 0.15
    static func fundido(_ d: Data, hz: Int, segundos: Double = segundosFundido) -> Data {
        let total = d.count / 2, n = min(total, Int(Double(hz) * segundos))
        guard n > 1 else { return d }
        var m = [Int16](repeating: 0, count: total)
        _ = m.withUnsafeMutableBytes { d.copyBytes(to: $0, count: total * 2) }
        for i in 0..<n {
            let g = 0.5 - 0.5 * cos(Double.pi * Double(i) / Double(n - 1))
            m[i] = Int16((Double(Int16(littleEndian: m[i])) * g).rounded()).littleEndian
        }
        var out = m.withUnsafeBytes { Data($0) }
        if d.count % 2 == 1, let u = d.last { out.append(u) }
        return out
    }

    /// Una hora de reloj con palabras, en 12 horas y con la parte del día. `una`: es «la una» (artículo en singular).
    static func hora(_ h: Int, _ m: Int) -> (String, Bool) {
        let h12 = h % 12 == 0 ? 12 : h % 12
        let parte = h == 0 || h == 12 && m == 0 ? (h == 0 ? " de la noche" : " del mediodía")
            : h < 12 ? " de la mañana" : h < 20 ? " de la tarde" : " de la noche"
        let minutos: String
        switch m {
        case 0: minutos = ""
        case 15: minutos = " y cuarto"
        case 30: minutos = " y media"
        case 45: minutos = " y cuarenta y cinco"
        default: minutos = " y " + FonemasES.numero(m)
        }
        return ((h12 == 1 ? "una" : FonemasES.numero(h12)) + minutos + parte, h12 == 1)
    }

    /// Sin emojis ni pictogramas (la voz los leería raro o se trabaría): quedan letras, números y signos.
    static func quitarEmojis(_ t: String) -> String {
        String(String.UnicodeScalarView(t.unicodeScalars.filter { u in
            !(u.properties.isEmojiPresentation || (u.properties.isEmoji && u.value > 0x238C) || u.value == 0xFE0F || u.value == 0x200D)
        }))
    }

    private static func cambiar(_ s: String, _ patron: String, opciones: NSRegularExpression.Options = [.caseInsensitive], _ por: ([String]) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: patron, options: opciones) else { return s }
        let ns = s as NSString
        var out = "", desde = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: desde, length: m.range.location - desde))
            let g = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
            out += por(g)
            desde = m.range.location + m.range.length
        }
        return out + ns.substring(from: desde)
    }

    // MARK: - Asegurar la voz en el teléfono

    /// Cuándo se vuelve a intentar bajar la voz neural si falló: 30 s, 2 min, 10 min y luego cada 30 min (mientras la app
    /// está abierta; al volver a abrirla, de nuevo).
    static func reintento(_ intentos: Int) -> Double {
        switch intentos { case ..<1: return 0; case 1: return 30; case 2: return 120; case 3: return 600; default: return 1800 }
    }

    /// ¿Se baja ya la voz gratis? Siempre que falte (Wi-Fi o datos: sin ella Alma suena robótica); Kokoro, su respaldo, solo
    /// con Wi-Fi.
    static func bajarGratis(lista: Bool, bajando: Bool) -> Bool { !lista && !bajando }
    static func bajarKokoro(listo: Bool, bajando: Bool, wifi: Bool) -> Bool { !listo && !bajando && wifi }

    // MARK: - Aviso en Pendientes

    /// Lo que va al Hub cuando una frase la dice la voz del iPhone (acción vozLocal, evento «iphone»): solo el motivo, nunca
    /// la frase. Una vez por conversación.
    static func motivoIphone(cadenaVacia: Bool, gratisBajando: Double?, ultimoError: String?) -> String {
        if cadenaVacia {
            if let f = gratisBajando { return String(format: "la voz neural aún se está bajando (%ld %%)", Int(f * 100)) }
            return "la voz neural no está en el teléfono"
        }
        return "la voz neural falló: " + String((ultimoError ?? "sin audio").prefix(80))
    }
}
