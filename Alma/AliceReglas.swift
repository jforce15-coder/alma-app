import Foundation

/// Modo Alice (Hub #988; Juan, 23-nov-2026): la traducción en vivo al oído. Lógica pura, sin iOS: se prueba sola en
/// Pruebas/ModoAlice (con AudioCalle.swift, por las opciones de audio). Lo que toca iOS está en ModoAlice.swift y la
/// pantalla en ModoAliceVista.swift.
///   · Idiomas: los seis de Alice (es, en, fr, pt, it, de). «Te lo digo en» (destino) viene en español; «Oigo» (lo que habla
///     la otra persona) en inglés. Nunca los dos iguales.
///   · Cortador (el chunker de Alice): mientras hablan, corta frases estables (deja 2 palabras inestables) en la puntuación,
///     antes de una conjunción, a las 10 palabras o a los ~2,4 s con 3 palabras o más. Lo que queda sale al cerrar.
///   · Filtro de eco (el de Alice): lo que se oye y se parece ≥ 50 % a lo que Alma dijo en 30 s se descarta, igual que una
///     frase repetida en 10 s; ya traducida, si se parece ≥ 70 % a lo que Alma dijo, tampoco se dice.
///   · Voz: «Voz de Alma» (ElevenLabs por el Hub) encendida de fábrica; apagada (o sin red, o si ElevenLabs no puede), la voz
///     gratis: la local en español (Pocket) y la del iPhone en los demás idiomas. Cuando exista la voz oficial local de Alma
///     (`almaLocal`), esa reemplaza a la gratis.
///   · Audio: hablar y escuchar sin el modo manos libres (allowBluetooth): los audífonos quedan como salida en alta calidad y
///     se oye por el micrófono del iPhone.
enum AliceReglas {
    // MARK: - Idiomas

    struct Idioma: Equatable {
        let codigo: String      // es, en…
        let nativo: String      // Español, English… (los botones de idioma)
        let nombre: String      // español, inglés… (en frases: «oigo inglés»)
        let local: String       // el dictado del iPhone y la voz del iPhone (es-MX, en-US…)
    }
    static let idiomas: [Idioma] = [
        Idioma(codigo: "es", nativo: "Español", nombre: "español", local: "es-MX"),
        Idioma(codigo: "en", nativo: "English", nombre: "inglés", local: "en-US"),
        Idioma(codigo: "fr", nativo: "Français", nombre: "francés", local: "fr-FR"),
        Idioma(codigo: "pt", nativo: "Português", nombre: "portugués", local: "pt-BR"),
        Idioma(codigo: "it", nativo: "Italiano", nombre: "italiano", local: "it-IT"),
        Idioma(codigo: "de", nativo: "Deutsch", nombre: "alemán", local: "de-DE")
    ]
    static func idioma(_ c: String?) -> Idioma? {
        guard let c = c?.lowercased(), !c.isEmpty else { return nil }
        return idiomas.first { $0.codigo == c }
    }

    static let claveDestino = "alice_destino", claveOigo = "alice_oigo", claveDetectar = "alice_detectar", claveVozAlma = "alice_voz_alma"

    /// «Te lo digo en»: español de fábrica.
    static func destino(_ guardado: String?) -> String { idioma(guardado)?.codigo ?? "es" }
    /// «Oigo»: inglés de fábrica; nunca el mismo que el destino (si coinciden, el otro entre español e inglés).
    static func oigo(_ guardado: String?, destino: String) -> String {
        let o = idioma(guardado)?.codigo ?? "en"
        if o != destino { return o }
        return destino == "en" ? "es" : "en"
    }
    /// «Voz de Alma»: encendida de fábrica (Juan, 23-nov-2026).
    static func vozAlma(_ guardado: Bool?) -> Bool { guardado ?? true }
    /// «Detectar solo» (Scribe, cobra por minuto): apagado de fábrica.
    static func detectar(_ guardado: Bool?) -> Bool { guardado ?? false }

    /// Un código de idioma de quien lo detectó (NLLanguageRecognizer: "en", "pt"…; Scribe puede mandar "eng", "spa"…) →
    /// uno de los seis, o nil.
    static func codigo(_ x: String?) -> String? {
        guard let x = x?.lowercased().trimmingCharacters(in: .whitespaces), !x.isEmpty else { return nil }
        let tres = ["spa": "es", "eng": "en", "fra": "fr", "fre": "fr", "por": "pt", "ita": "it", "deu": "de", "ger": "de"]
        if let c = tres[x] { return c }
        let dos = String(x.prefix(2))
        let sigue = x.count == 2 || x.dropFirst(2).first == "-" || x.dropFirst(2).first == "_"
        return sigue && idioma(dos) != nil ? dos : nil
    }

    /// ¿Lo que se oyó está en el idioma de Juan? (él mismo hablando, o alguien que ya habla su idioma): se muestra en gris
    /// y no se dice. Solo con un idioma detectado con seguridad.
    static func esPropio(detectado: String?, destino: String) -> Bool { codigo(detectado) == destino }

    // MARK: - Palabras

    /// Sin mayúsculas, sin acentos y sin puntuación, en palabras.
    static func palabrasLlanas(_ t: String) -> [String] {
        let llano = t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        let solo = llano.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(solo).split(separator: " ").map(String.init)
    }
    /// Las palabras como vienen (con su puntuación).
    static func palabras(_ t: String) -> [String] { t.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init) }

    // MARK: - Cortador (el chunker de Alice)

    /// Antes de estas palabras se puede cortar (and, but, so, because… en los seis idiomas).
    static let conjunciones: Set<String> = [
        "and", "but", "so", "because", "then", "or", "while", "although", "however",
        "y", "pero", "porque", "entonces", "aunque", "mientras", "pues",
        "et", "mais", "donc", "parce", "car", "puis", "alors", "ou",
        "mas", "porem", "entao", "enquanto",
        "ma", "quindi", "perche", "poi", "allora", "mentre", "oppure",
        "und", "aber", "also", "weil", "dann", "oder", "denn", "doch"
    ]
    static func esConjuncion(_ p: String) -> Bool { palabrasLlanas(p).first.map { conjunciones.contains($0) } ?? false }

    /// Fin de frase fuerte (. ! ? …) o débil (, ; :).
    static func finFuerte(_ p: String) -> Bool { p.last.map { ".!?…。".contains($0) } ?? false }
    static func finDebil(_ p: String) -> Bool { p.last.map { ",;:".contains($0) } ?? false }

    struct Cortador {
        var inestables = 2, maxPalabras = 10, minPalabras = 3
        var espera: TimeInterval = 2.4
        /// Palabras de lo que va de esta frase ya entregadas.
        private(set) var hechas = 0
        private(set) var ultimoCorte: Date

        init(_ ahora: Date = Date()) { ultimoCorte = ahora }

        /// Empieza otra vez (otro reconocimiento o lo que sigue tras un cierre).
        mutating func reiniciar(_ ahora: Date) { hechas = 0; ultimoCorte = ahora }

        /// Lo que va de la frase (el texto entero, como lo da el dictado o Scribe) → las frases que ya se pueden traducir.
        mutating func parcial(_ texto: String, ahora: Date) -> [String] {
            let w = AliceReglas.palabras(texto)
            let estables = w.count - inestables
            var salida: [String] = []
            while estables - hechas >= 1 {
                var corte: Int?
                for i in hechas..<estables {
                    let n = i - hechas + 1
                    if AliceReglas.finFuerte(w[i]) || (AliceReglas.finDebil(w[i]) && n >= 2) { corte = i + 1; break }
                    if i + 1 < w.count, n >= minPalabras, AliceReglas.esConjuncion(w[i + 1]) { corte = i + 1; break }
                    if n >= maxPalabras { corte = i + 1; break }
                }
                if corte == nil, estables - hechas >= minPalabras, ahora.timeIntervalSince(ultimoCorte) >= espera { corte = estables }
                guard let c = corte else { break }
                salida.append(w[hechas..<c].joined(separator: " "))
                hechas = c; ultimoCorte = ahora
            }
            return salida
        }

        /// Terminó la frase (pausa, el dictado la cerró o Scribe la confirmó): sale lo que queda y se empieza de cero.
        mutating func cerrar(_ texto: String, ahora: Date) -> String? {
            let w = AliceReglas.palabras(texto)
            defer { reiniciar(ahora) }
            guard w.count > hechas else { return nil }
            let r = w[hechas...].joined(separator: " ").trimmingCharacters(in: .whitespaces)
            return r.isEmpty ? nil : r
        }
    }

    // MARK: - Filtro de eco

    struct FiltroEco {
        static let ventanaDicho: TimeInterval = 30, ventanaRepetido: TimeInterval = 10
        static let umbralOido = 0.5, umbralTraducido = 0.7
        private var dichos: [(t: Date, palabras: [String])] = []
        private var oidos: [(t: Date, llano: String)] = []

        init() {}

        /// Alma dijo esto (ya traducido).
        mutating func dijo(_ texto: String, ahora: Date) {
            limpiar(ahora)
            let p = AliceReglas.palabrasLlanas(texto)
            if !p.isEmpty { dichos.append((ahora, p)) }
        }

        /// Qué parte de las palabras de `p` está en lo que Alma dijo hace poco (0…1).
        func solape(_ p: [String], ahora: Date) -> Double {
            guard !p.isEmpty else { return 0 }
            let recientes = Set(dichos.filter { ahora.timeIntervalSince($0.t) <= FiltroEco.ventanaDicho }.flatMap { $0.palabras })
            guard !recientes.isEmpty else { return 0 }
            return Double(p.filter { recientes.contains($0) }.count) / Double(p.count)
        }

        /// Antes de traducir: ¿es el eco de Alma o una frase repetida? Si no, queda anotada como oída.
        mutating func descartarOido(_ texto: String, ahora: Date) -> Bool {
            limpiar(ahora)
            let p = AliceReglas.palabrasLlanas(texto)
            guard !p.isEmpty else { return true }
            let llano = p.joined(separator: " ")
            if oidos.contains(where: { $0.llano == llano && ahora.timeIntervalSince($0.t) <= FiltroEco.ventanaRepetido }) { return true }
            if solape(p, ahora: ahora) >= FiltroEco.umbralOido { return true }
            oidos.append((ahora, llano))
            return false
        }

        /// Ya traducida: ¿se parece demasiado a lo que Alma acaba de decir?
        func descartarTraducido(_ texto: String, ahora: Date) -> Bool {
            let p = AliceReglas.palabrasLlanas(texto)
            guard !p.isEmpty else { return true }
            return solape(p, ahora: ahora) >= FiltroEco.umbralTraducido
        }

        private mutating func limpiar(_ ahora: Date) {
            dichos.removeAll { ahora.timeIntervalSince($0.t) > FiltroEco.ventanaDicho }
            oidos.removeAll { ahora.timeIntervalSince($0.t) > FiltroEco.ventanaRepetido }
        }
    }

    // MARK: - Voz

    enum Voz: String, Equatable {
        case alma        // la voz de Alma de ElevenLabs (por el Hub)
        case almaLocal   // la voz oficial local de Alma, cuando exista (el punto de enchufe)
        case pocket      // la voz gratis en español (Pocket TTS, en el teléfono)
        case iphone      // la voz del iPhone (AVSpeechSynthesizer), en el idioma de la frase
    }

    /// La voz de una frase. `almaPausada`: el Hub dijo que ElevenLabs no puede un rato (sin créditos, sin llave).
    static func voz(idioma: String, vozAlma: Bool, sinRed: Bool, almaPausada: Bool, pocketListo: Bool, almaLocalLista: Bool) -> Voz {
        if vozAlma && !sinRed && !almaPausada { return .alma }
        return gratis(idioma: idioma, pocketListo: pocketListo, almaLocalLista: almaLocalLista)
    }
    /// La voz gratis: la oficial local de Alma cuando exista; si no, Pocket en español y la del iPhone en los demás.
    static func gratis(idioma: String, pocketListo: Bool, almaLocalLista: Bool) -> Voz {
        if almaLocalLista { return .almaLocal }
        if idioma == "es" && pocketListo { return .pocket }
        return .iphone
    }
    /// Si la de ElevenLabs no mandó audio para esta frase: la gratis, sin cortar.
    static func respaldo(de v: Voz, idioma: String, pocketListo: Bool, almaLocalLista: Bool) -> Voz {
        switch v {
        case .alma: return gratis(idioma: idioma, pocketListo: pocketListo, almaLocalLista: almaLocalLista)
        case .almaLocal, .pocket: return .iphone
        case .iphone: return .iphone
        }
    }
    /// Minutos sin pedir la voz de Alma después de que el Hub dijo «pausa» (créditos, llave, permiso).
    static let pausaAlma: TimeInterval = 600

    /// Ponerse al día (Alice): con frases esperando, Alma habla más rápido, hasta 1,4×.
    static func ritmo(enCola n: Int) -> Float {
        switch n {
        case ..<2: return 1.0
        case 2: return 1.1
        case 3: return 1.2
        case 4: return 1.3
        default: return 1.4
        }
    }

    // MARK: - Audio

    /// La sesión del Modo Alice: hablar y escuchar, a la bocina si no hay audífonos, con los audífonos Bluetooth en alta
    /// calidad (A2DP). Nunca `.manosLibres` (HFP): obligaría a usar el micrófono del audífono y bajaría el sonido a llamada.
    /// No se mezcla: mientras traduce, la música de otras apps se pausa (que no tape la traducción).
    static let opciones: Set<OpcionAudio> = [.parlante, .audifonos]
    /// El micrófono que se pide a iOS (AVAudioSession.Port.builtInMic).
    static let microfono = "MicrophoneBuiltIn"

    struct Puerto: Equatable { let tipo: String; let nombre: String }

    /// El nombre corto de un puerto para el indicador «Oye: iPhone → Habla: AirPods» (sin el nombre de la persona: «AirPods
    /// de Juan» → «AirPods»).
    static func corto(_ p: Puerto?, dispositivo: String) -> String {
        guard let p else { return "—" }
        switch p.tipo {
        case "MicrophoneBuiltIn": return dispositivo
        case "Speaker": return "Bocina"
        case "Receiver": return "Auricular"
        case "Headphones", "MicrophoneWired": return "Audífonos"
        case "CarAudio": return "Carro"
        default: break
        }
        let n = p.nombre.trimmingCharacters(in: .whitespaces)
        let l = n.lowercased()
        for marca in ["AirPods Pro", "AirPods Max", "AirPods", "Beats", "Galaxy Buds", "Pixel Buds"] where l.contains(marca.lowercased()) { return marca }
        var base = n
        for sep in [" de ", "’s ", "'s "] { if let r = base.range(of: sep) { base = String(base[..<r.lowerBound]) } }
        base = base.trimmingCharacters(in: .whitespaces)
        if base.isEmpty { return p.tipo.hasPrefix("Bluetooth") ? "Audífonos" : "Otro" }
        return String(base.prefix(18))
    }

    /// ¿La salida bajó a calidad de llamada (HFP)? Entonces la pantalla lo dice: el micrófono del audífono tomó la ruta.
    static func calidadLlamada(salida: Puerto?) -> Bool { salida?.tipo == "BluetoothHFP" }

    /// ¿Se oye por el micrófono del teléfono?
    static func oyeTelefono(entrada: Puerto?) -> Bool { entrada?.tipo == microfono }

    // MARK: - Lo que se ve

    /// La línea de C: «Oigo francés. Guarda el teléfono: sigo aunque lo bloquees.»
    static func lineaSoloOido(oigo: String, detectar: Bool) -> String {
        let quien = detectar ? "Detecto el idioma solo" : "Oigo " + (idioma(oigo)?.nombre ?? oigo)
        return quien + ". Guarda el teléfono: sigo aunque lo bloquees."
    }
}
