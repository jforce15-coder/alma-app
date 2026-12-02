import Foundation

/// La voz gratis de Claudio local y Maricarmen (Juan, 18-nov-2026: «Claudio de iPhone, me gusta la gratis. De momento
/// implementémosla mientras desarrollamos la voz de Claudio más conversacional. La de Maricarmen, implementemos también
/// temporalmente la que tú me diste»). TEMPORAL, para probar en vivo mientras se hace la voz definitiva.
/// · El modelo: Pocket TTS de Kyutai en español (6 capas), en la versión ONNX de KevinAHM (CC-BY-4.0). Se baja la primera
///   vez desde Hugging Face (y el modelo principal, recuantizado, desde una versión de alma-app), en una versión fija y con
///   la suma de comprobación de cada archivo (como Kokoro).
/// · Las voces: «Alma (gratis)», «Claudio (gratis)» y «Maricarmen (gratis)» son clones de las voces diseñadas para cada
///   uno con Qwen3-TTS VoiceDesign (alma_B, claudio_A y maricarmen_A). Lo que sale de clonarlas (las embeddings del
///   codificador de Pocket, con el BOS delante) va dentro de la app (Recursos/Voces): el teléfono no clona nada.
/// · Kokoro sigue de respaldo: si la voz gratis falla, esa frase y las que siguen van con Kokoro (y si tarda, con la voz
///   del iPhone, como siempre).
/// Lógica pura, con sus pruebas en Pruebas/VozPocket: el tokenizador (SentencePiece unigram, leído del tokenizer.model),
/// cómo se prepara el texto y los números del modelo. Lo que toca iOS y onnxruntime: VozPocket.swift.
enum VozPocketReglas {

    // MARK: - El modelo (se baja la primera vez; no va dentro de la app)

    static let revision = "58a6d00cf13d239b6748cb0769f35c580a8f606c"
    static let base = "https://huggingface.co/KevinAHM/pocket-tts-onnx/resolve/\(revision)/onnx/spanish/"

    struct Archivo: Equatable {
        let nombre: String
        let bytes: Int
        let sha256: String
        /// De dónde se baja: Hugging Face (KevinAHM, versión fija) o, el modelo principal, la versión «voz-gratis-1» de
        /// alma-app (la arma el robot modelo-voz-gratis.yml desde el fp32 de KevinAHM).
        var desde: String? = nil
        var url: String { desde ?? (VozPocketReglas.base + nombre) }
    }
    static let version = "https://github.com/jforce15-coder/alma-app/releases/download/voz-gratis-1/"

    /// Lo que se baja (~130 MB): el modelo principal en 8 bits por bloques (el de 8 bits de KevinAHM cortaba frases), el del
    /// flujo y el decodificador de audio en 8 bits, la tabla del texto, el tokenizador y bundle.json (los estados del
    /// modelo). El codificador de voz no hace falta.
    static let principal = "pocket_es_flow_lm_main_q8.onnx"
    static let archivos: [Archivo] = [
        Archivo(nombre: principal, bytes: 80_911_240, sha256: "590bcb3eaa52c546ecf7e3411cde9756504cd6d3a0b3d10b8fc3d81c50776915", desde: version + principal),
        Archivo(nombre: "flow_lm_flow_int8.onnx", bytes: 9_962_530, sha256: "4cc630a8fc1d28e3b432349e492f5f81696aab88b1067b5282b15427fde19efe"),
        Archivo(nombre: "mimi_decoder_int8.onnx", bytes: 22_684_077, sha256: "309efd11b65c58cd176e554d09241f3e2c9aaabd8cbf74b8f01bdd3ec8f7d8e5"),
        Archivo(nombre: "text_conditioner.onnx", bytes: 16_388_344, sha256: "836ad5231fffe6d8fd23c8340d6d91676f466cd35057afd06b7db6ab69baae11"),
        Archivo(nombre: "tokenizer.model", bytes: 60_895, sha256: "aac2b96478e3e3068712bd5c45dc196f84b7341ea72587c33a2094957f0c1b0c"),
        Archivo(nombre: "bundle.json", bytes: 24_365, sha256: "c9f18b5fc326c2a99f645588b79ef27ef3c9c6c3066f8df73bccb7f7c1f855b3"),
    ]
    static var bytesTotales: Int { archivos.reduce(0) { $0 + $1.bytes } }
    /// «130 MB», para la pantalla.
    static var megas: Int { Int((Double(bytesTotales) / 1_000_000).rounded()) }

    static let hz = 24000
    static let muestrasPorCuadro = 1920          // 80 ms de audio por cuadro (12,5 por segundo)
    static let cuadrosPorSegundo = 12.5
    static let latente = 32
    static let condicion = 1024
    static let temperatura: Float = 0.7
    /// El modelo avisa que terminó cuando eos_logit pasa de esto.
    static let umbralFin: Float = -4.0
    /// Hasta cuántos tokens lee el modelo de una vez (eran 50, lo de KevinAHM: una oración de Alma de 160-180 letras, de 46
    /// a 57 tokens, se partía en dos y la segunda parte sonaba a otra lectura). Ver «La oración entera» más abajo.
    static let maxTokensPorTrozo = 80
    /// El aviso de fin no vale antes de un cuadro por token (~80 ms por token; una frase dura más): con el modelo en 8 bits
    /// a veces avisa de fin al empezar y la frase salía cortada (medido: 2 de 12 frases de Claudio sin esto).
    static func finValido(paso: Int, tokens: Int) -> Bool { paso >= tokens }

    // MARK: - Los silencios (Voz local conversacional, 24-nov-2026)

    /// Un cuadro de 80 ms más bajo que esto es silencio.
    static let rmsSilencio: Float = 0.01
    /// Un silencio a media oración suena como mucho 3 cuadros (0,24 s, una pausa de coma): el modelo a veces se queda
    /// callado segundos, y con la voz más grave y pausada callaba ~0,5 s en cada coma (2-3 por oración: sonaba a que paraba
    /// y volvía a leer). Medido el 25-nov-2026 (Whisper, 18 tomas): las pausas a media oración de 0,43 s a 0,26 s. Los
    /// silencios de más de 0,24 s son casi siempre silencio puro (el modelo se queda parado: 0,75 s de media), no
    /// respiración; lo que se oye está en su primer cuadro (lo que se apaga) y en el último (lo que lleva a la palabra), y
    /// esos dos son los que suenan.
    static let maxCuadrosCallado = 3
    /// Con el aviso de fin ya visto (aunque fuera antes de tiempo), 10 cuadros callado (0,8 s): ya terminó la frase.
    static let cuadrosParaTerminar = 10

    /// Lo que suena de un audio recién decodificado, por cuadros de 80 ms: un silencio largo después de haber hablado suena
    /// sus primeros `cabezaCallado` cuadros y el último antes de la voz (`maxCuadrosCallado` en total, 0,24 s); el del
    /// inicio de la oración, solo su último cuadro. Cada corte va con fundido (ver «Pulir cada oración»). `p.callado`
    /// (cuadros seguidos en silencio después de hablar) sigue de una llamada a la otra (la misma oración).
    static func recortar(_ a: [Float], _ p: inout Pulido) -> [Float] {
        let nf = muestras(segundosUnion)
        var out: [Float] = []
        out.reserveCapacity(a.count + muestrasPorCuadro)
        var i = 0
        while i < a.count {
            let f = min(a.count, i + muestrasPorCuadro)
            var c = Array(a[i..<f])
            i = f
            if rms(c) < rmsSilencio {
                if p.hablo {
                    p.callado += 1
                    if p.callado <= cabezaCallado {
                        // El último de la cabeza se apaga: si la pausa sigue, lo de en medio no suena y no hay golpe.
                        if p.callado == cabezaCallado { bajar(&c, muestras: nf) }
                        out += c
                        continue
                    }
                }
                p.pendiente = c   // el último cuadro callado antes de la voz (el anterior ya no suena)
            } else {
                if var q = p.pendiente { subir(&q, muestras: nf); out += q }
                else if p.hablo && p.callado >= cabezaCallado { subir(&c, muestras: nf) }
                p.pendiente = nil
                p.hablo = true
                p.callado = 0
                out += c
            }
        }
        return out
    }

    // MARK: - Pulir cada oración: sin saltos ni bajones (Juan, 25-nov-2026)

    /// Juan, tras oír «varias oraciones, un tono»: «que no haya saltos de voz ni bajadas demasiado bruscas: nivelar esos
    /// niveles… no suena orgánico». Medido (53 oraciones con la voz más grave y pausada, el mismo modelo que la app): el
    /// modelo empieza cada oración fuerte y la termina 5,3 dB más baja (hasta 11 dB) y 2,6 semitonos más grave; entra a todo
    /// volumen en 6 ms; y los silencios largos a media oración se cortaban en seco. Nada de limitador ni compresor: la app
    /// no tenía ninguno y no se agrega. Lo que suena de cada audio recién decodificado (pulir):
    /// · Los silencios, con `recortar` (0,24 s como mucho, como antes) y un fundido de `segundosUnion` en cada corte.
    /// · Cada oración entra y sale con un fundido de `segundosOracion` (se guardan sus últimos 20 ms hasta saber si sigue).
    /// · El nivel: una ganancia lenta, por bloques de 10 ms, lleva la voz hacia `nivelObjetivo`, corrigiendo `fraccionNivel`
    ///   de la diferencia (entre −`maxBaja` y +`maxSube` dB; nunca deja un pico sobre `picoMax`). Sigue a la voz despacio
    ///   (`tauSube`, `tauBaja`): las sílabas quedan como son. Tras una pausa de `pausaReinicio` arranca con el nivel de lo que
    ///   viene (lo mira en el audio ya decodificado): el cambio cae en el silencio, no en la voz. Medido: la caída dentro de
    ///   la oración de 5,3 a 3,1 dB y el salto entre oraciones de 1,3 a 0,9 dB; las sílabas casi igual (11,8 → 11,4 dB).
    struct Pulido {
        var callado = 0, hablo = false
        var pendiente: [Float]? = nil
        var empezo = false
        var cola: [Float] = []
        var nivel: Float? = nil          // dB, el de la voz que va sonando
        var ganancia: Float = 0          // dB, la del último bloque
        var bloquesCallado = Int.max / 2 // bloques de 10 ms seguidos en silencio
    }
    static let cabezaCallado = maxCuadrosCallado - 1
    static let segundosUnion = 0.010, segundosOracion = 0.020
    static let nivelObjetivo: Float = -26.5, fraccionNivel: Float = 0.6, maxSube: Float = 6, maxBaja: Float = 4, picoMax: Float = 0.9
    static let tauSube: Float = 0.25, tauBaja: Float = 0.4, segundosMira = 0.15, pausaReinicio = 0.15

    /// Un audio recién decodificado de la oración → lo que suena ya (sin sus últimos `segundosOracion`, que esperan al
    /// siguiente o a `cerrar`).
    static func pulir(_ a: [Float], _ p: inout Pulido) -> [Float] {
        let r = recortar(a, &p)
        var b = nivelar(r, &p)
        if !p.empezo && !b.isEmpty { subir(&b, muestras: muestras(segundosOracion)); p.empezo = true }
        let n = muestras(segundosOracion)
        var todo = p.cola + b
        guard todo.count > n else { p.cola = todo; return [] }
        p.cola = Array(todo[(todo.count - n)...])
        todo.removeLast(n)
        return todo
    }

    /// Terminó la oración: lo que quedaba, con fundido de salida.
    static func cerrar(_ p: inout Pulido) -> [Float] {
        var c = p.cola
        p.cola = []
        bajar(&c, muestras: muestras(segundosOracion))
        return c
    }

    /// La ganancia lenta (ver «Pulir cada oración»). Por bloques de 10 ms; dentro de cada bloque la ganancia pasa de la del
    /// bloque anterior a la nueva poco a poco (sin escalones). `hz` y `objetivo`: los de la voz gratis; la voz de Alma en la
    /// llamada (NivelLlamadaReglas, Hub #1160) usa esta misma función con los suyos.
    static func nivelar(_ a: [Float], _ p: inout Pulido, hz: Int = VozPocketReglas.hz, objetivo: Float = VozPocketReglas.nivelObjetivo) -> [Float] {
        let B = Swift.max(1, hz / 100), nb = (a.count + B - 1) / B
        guard nb > 0 else { return a }
        var L = [Float](repeating: -120, count: nb)
        for k in 0..<nb {
            let s = k * B, e = Swift.min(a.count, s + B)
            var m: Float = 0
            for j in s..<e { m += a[j] * a[j] }
            L[k] = 10 * log10(m / Float(e - s) + 1e-12)
        }
        let umbral = 20 * log10(rmsSilencio)
        let mira = Swift.max(1, Int((segundosMira * 100).rounded())), reinicio = Int((pausaReinicio * 100).rounded())
        var out = a
        for k in 0..<nb {
            var g0 = p.ganancia, salto = false
            if L[k] >= umbral {
                if p.nivel == nil || p.bloquesCallado >= reinicio {
                    let sig = (k..<Swift.min(nb, k + mira)).map { L[$0] }.filter { $0 >= umbral }
                    p.nivel = sig.reduce(0, +) / Float(sig.count)
                    salto = true
                } else if let nv = p.nivel {
                    let tau = L[k] > nv ? tauSube : tauBaja
                    p.nivel = nv + (L[k] - nv) * (1 - exp(-0.01 / tau))
                }
                p.bloquesCallado = 0
            } else {
                p.bloquesCallado += 1
            }
            var gd: Float = p.nivel.map { Swift.max(-maxBaja, Swift.min(maxSube, fraccionNivel * (objetivo - $0))) } ?? 0
            let s = k * B, e = Swift.min(a.count, s + B)
            var pico: Float = 0
            for j in s..<e { pico = Swift.max(pico, abs(a[j])) }
            if salto { g0 = gd }   // tras una pausa: el cambio ya pasó en el silencio
            if pico > 0 { let tope = 20 * log10(picoMax / pico); gd = Swift.min(gd, tope); g0 = Swift.min(g0, tope) }
            let l0 = pow(10, g0 / 20), l1 = pow(10, gd / 20), n = Float(e - s)
            for j in s..<e { out[j] = a[j] * (l0 + (l1 - l0) * Float(j - s) / n) }
            p.ganancia = gd
        }
        return out
    }

    static func muestras(_ segundos: Double) -> Int { Int((Double(hz) * segundos).rounded()) }
    static func rms(_ a: [Float]) -> Float {
        guard !a.isEmpty else { return 0 }
        var e: Float = 0
        for x in a { e += x * x }
        return (e / Float(a.count)).squareRoot()
    }
    /// Fundido de entrada (medio coseno, de 0 a 1) en las primeras `n` muestras; de salida, en las últimas.
    static func subir(_ a: inout [Float], muestras n: Int) {
        let n = Swift.min(n, a.count)
        guard n > 1 else { return }
        for i in 0..<n { a[i] *= Float(0.5 - 0.5 * cos(Double.pi * Double(i) / Double(n - 1))) }
    }
    static func bajar(_ a: inout [Float], muestras n: Int) {
        let n = Swift.min(n, a.count)
        guard n > 1 else { return }
        let o = a.count - n
        for i in 0..<n { a[o + i] *= Float(0.5 + 0.5 * cos(Double.pi * Double(i) / Double(n - 1))) }
    }

    /// ¿Ya terminó la frase? El modelo avisó el fin (aunque fuera antes de que valiera) y lleva 0,8 s callado: lo que sigue
    /// sería silencio hasta el tope (se oían 5-6 s de nada).
    static func yaTermino(eosVisto: Bool, fin: Int?, callado: Int) -> Bool { fin == nil && eosVisto && callado >= cuadrosParaTerminar }

    // MARK: - Las voces

    struct Voz: Equatable {
        let id: String        // también el nombre del archivo en Recursos/Voces (.bin, float32, filas de 1024)
        let nombre: String
        let personaje: VozKokoroReglas.Personaje
    }
    static let claudio = Voz(id: "claudio_gratis", nombre: "Claudio (gratis)", personaje: .claudio)
    static let maricarmen = Voz(id: "maricarmen_gratis", nombre: "Maricarmen (gratis)", personaje: .maricarmen)
    /// Alma con su propia voz gratis (Voz local conversacional, 24-nov-2026): clon de «alma_B», la voz de Alma diseñada con
    /// Qwen3-TTS VoiceDesign (Apache-2.0; nada de ElevenLabs): mujer joven guatemalteca, cálida y con sonrisa, distinta de
    /// la de Maricarmen (de Madrid). Medida con Whisper entre tres candidatas: la que menos palabras perdió (12 %).
    static let alma = Voz(id: "alma_gratis", nombre: "Alma (gratis)", personaje: .alma)

    // MARK: - La voz de Alma (Juan, 24-nov-2026)

    /// Juan: «La primera versión de Alma me gusta. No la más aguda ni la más grave. Déjalas como opciones para que el
    /// usuario pueda seleccionar la voz de su preferencia, pero la neutral es la base». Las tres son clones de las voces de
    /// Alma diseñadas con Qwen3-TTS VoiceDesign (alma_A, alma_B y alma_C; nada de ElevenLabs), hechos igual que alma_gratis.
    /// Cada usuario elige la suya en Ajustes → Voces locales → Alma. Juan, 25-nov-2026, tras oír las tres con la voz más
    /// serena (#195): «grave con arreglo». Quien no elige queda con la más grave y pausada, la que menos varía de tono
    /// (−20 %) y menos palabras pierde (7 %).
    enum VarianteAlma: String, CaseIterable, Equatable {
        case grave = "C", neutral = "B", aguda = "A"
        var nombre: String {
            switch self {
            case .grave: return "Más grave y pausada (recomendada)"
            case .neutral: return "Neutral"
            case .aguda: return "Más aguda"
            }
        }
    }
    static let almaAguda = Voz(id: "alma_gratis_aguda", nombre: "Alma (gratis, más aguda)", personaje: .alma)
    static let almaGrave = Voz(id: "alma_gratis_grave", nombre: "Alma (gratis, más grave y pausada)", personaje: .alma)
    /// Dónde se guarda la elegida (en este teléfono, de quien lo usa).
    static let claveVarianteAlma = "voz_alma_variante"
    /// La de fábrica (Juan, 25-nov-2026): la más grave y pausada.
    static let varianteDeFabrica: VarianteAlma = .grave
    /// Lo guardado → la variante. Nada guardado o algo que no se entiende: la de fábrica.
    static func varianteAlma(_ guardado: String?) -> VarianteAlma { guardado.flatMap { VarianteAlma(rawValue: $0) } ?? varianteDeFabrica }
    static func vozAlma(_ v: VarianteAlma) -> Voz { v == .aguda ? almaAguda : v == .grave ? almaGrave : alma }
    static var vocesAlma: [Voz] { VarianteAlma.allCases.map { vozAlma($0) } }

    /// La voz gratis de cada personaje; la de Alma, la variante elegida.
    static func voz(_ p: VozKokoroReglas.Personaje, variante: VarianteAlma) -> Voz {
        p == .claudio ? claudio : p == .alma ? vozAlma(variante) : maricarmen
    }
    /// La voz gratis de cada personaje, con la variante de Alma que guardó quien usa el teléfono (toda la voz local de Alma
    /// pasa por aquí: llamada, respaldo, Modo calle, Guía de camino, «Probar» y el precalentado).
    static func voz(_ p: VozKokoroReglas.Personaje) -> Voz {
        voz(p, variante: varianteAlma(UserDefaults.standard.string(forKey: claveVarianteAlma)))
    }

    /// Las embeddings de una voz: float32 en filas de 1024 (la primera es el BOS). Otro tamaño o algo que no sea número: nil.
    static func embeddings(_ d: Data) -> [Float]? {
        guard d.count > 0, d.count % (condicion * 4) == 0 else { return nil }
        var f = [Float](repeating: 0, count: d.count / 4)
        _ = f.withUnsafeMutableBytes { d.copyBytes(to: $0) }
        return f.allSatisfy { $0.isFinite } ? f : nil
    }

    static let credito = "Voz gratis: Pocket TTS de Kyutai, en ONNX de KevinAHM (CC-BY 4.0)."

    // MARK: - El texto

    /// Como el modelo lo espera (pocket_tts_onnx.py, _prepare_text_prompt): sin saltos de línea, con mayúscula al inicio y
    /// punto final si termina en letra o número. `despues`: cuántos cuadros más se generan tras el aviso de fin (frases
    /// de hasta 4 palabras, 3 + 2; las demás, 1 + 2).
    static func preparar(_ texto: String) -> (texto: String, despues: Int) { prepararTrozo(texto, primero: true, ultimo: true) }

    /// Cuántos cuadros como mucho para `tokens` tokens (3 tokens por segundo más 2 s de margen).
    static func maxCuadros(tokens: Int) -> Int {
        Int(((Double(tokens) / 3.0 + 2.0) * cuadrosPorSegundo).rounded(.up))
    }

    /// Un texto en trozos de hasta `maxTokensPorTrozo` tokens para el modelo: corta en comas o punto y coma; un pedazo que
    /// aún es largo, en palabras. Nada vacío. Los trozos de una oración suenan seguidos (PocketOnnx.decir no vuelve al estado
    /// de la voz entre uno y otro).
    static func trozos(_ texto: String, cuenta: (String) -> Int) -> [String] {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return [] }
        if cuenta(t) <= maxTokensPorTrozo { return [t] }
        var pedazos: [String] = []
        var actual = ""
        for ch in t {
            actual.append(ch)
            if ch == "," || ch == ";" || ch == ":" { pedazos.append(actual); actual = "" }
        }
        if !actual.isEmpty { pedazos.append(actual) }
        var finos: [String] = []
        for p in pedazos.map({ $0.trimmingCharacters(in: .whitespaces) }) where !p.isEmpty {
            if cuenta(p) <= maxTokensPorTrozo { finos.append(p); continue }
            var linea = ""
            for w in p.split(separator: " ") {
                let prueba = linea.isEmpty ? String(w) : linea + " " + w
                if !linea.isEmpty && cuenta(prueba) > maxTokensPorTrozo { finos.append(linea); linea = String(w) } else { linea = prueba }
            }
            if !linea.isEmpty { finos.append(linea) }
        }
        var out: [String] = []
        var junto = ""
        for f in finos {
            let prueba = junto.isEmpty ? f : junto + " " + f
            if !junto.isEmpty && cuenta(prueba) > maxTokensPorTrozo { out.append(junto); junto = f } else { junto = prueba }
        }
        if !junto.isEmpty { out.append(junto) }
        return out
    }

    // MARK: - La oración entera, con un solo tono (Juan, 25-nov-2026)

    /// Juan: «Es como si estuviera leyendo: se escucha el corte y después vuelve a leer. El tono no es uno solo… Debería
    /// dividir por oraciones y que Alma lea una oración completa». Lo que pasaba: cada trozo de 50 tokens arrancaba desde el
    /// estado de la voz (el modelo y su decodificador de audio nuevos) y con mayúscula y punto propios («…la de la terraza,»
    /// + «A las ocho de la noche.»): otra lectura, con su propia entonación. Ahora la oración se lee de una vez (hasta
    /// `maxTokensPorTrozo`); si es más larga, el trozo siguiente sigue desde el estado del anterior (el mismo flujo, el
    /// mismo decodificador y el mismo ruido): solo el primero lleva mayúscula y solo el último lleva punto.
    static func prepararTrozo(_ texto: String, primero: Bool, ultimo: Bool) -> (texto: String, despues: Int) {
        var t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "  ", with: " ")
        guard let p = t.first else { return ("", 0) }
        if primero && !p.isUppercase { t = p.uppercased() + t.dropFirst() }
        // A media oración no se le pone punto (sonaría a final) y tras su aviso de fin sigue enseguida el texto que falta.
        guard ultimo else { return (t, despuesEntreTrozos) }
        if let u = t.last, u.isLetter || u.isNumber { t += "." }
        return (t, (t.split(whereSeparator: { $0.isWhitespace }).count <= 4 ? 3 : 1) + 2)
    }
    /// Tras el aviso de fin de un trozo a media oración, un cuadro (80 ms) y sigue el texto que falta.
    static let despuesEntreTrozos = 1

    /// La memoria del modelo (bundle.json: la caché de cada capa guarda 1000 posiciones: la voz, el texto y los cuadros).
    static let largoCache = 1000
    /// ¿Cabe un trozo más de `tokens` en la memoria del modelo, que ya lleva `posicion`? Si no, empieza otra vez desde la
    /// voz (solo pasa con oraciones larguísimas: la voz de Alma ocupa ~250 y una oración de 180 letras ~200).
    static func cabe(posicion: Int, tokens: Int) -> Bool { posicion + tokens + maxCuadros(tokens: tokens) <= largoCache }

    // MARK: - Para el oído: la oración larga respira (Juan, 25-nov-2026)

    /// Juan, tras oír la oración larga: «la siento rara, como que debería haber comas en esa narración para que se sienta
    /// más fluida y con micropausas». Medido (Whisper, la voz más grave y pausada): el modelo respira en la primera coma
    /// y se salta las otras (pausa de 0,25 s tras «Brunelo» y de 0,03-0,06 s en «tarde,», «cinco», «terraza,»). Lo que hace
    /// un narrador (y lo que recomienda ElevenLabs: pausas donde una persona se detendría, con la puntuación que el modelo
    /// entiende) es leer en grupos. El vocabulario de Pocket solo tiene «,», «.», «?», «¿» y «...»: «;», «:» y «—» le
    /// llegan como bytes sueltos. Medido con 12 tomas (3 oraciones largas): una coma sola hace pausa en el 54 % de los
    /// cortes; una coma doble («, ,»), en el 74 %, de 0,18 s de media, y fuera de los cortes casi nunca (1 %); «...» hace
    /// lo mismo pero vacila. `paraElOido`: la oración en grupos (`grupos`) y cada corte con coma doble; las palabras y los
    /// números quedan iguales. Las preguntas van enteras (el modelo necesita ver el «?» desde el principio).
    static let minPalabrasGrupo = 4
    /// Un pedazo se parte si pasa de estas palabras: con un corte fuerte (pero, porque, y…) · con «que» o «para» · donde sea.
    static let largoFuerte = 8, largoDebil = 12, largoMax = 14
    /// Antes de estas palabras se respira (cuanto más bajo, mejor corte).
    static let cortesGrupo: [String: Int] = ["pero": 0, "porque": 0, "aunque": 0, "sino": 0, "pues": 0, "así que": 0, "ya que": 0,
                                             "mientras": 1, "cuando": 1, "para que": 1, "donde": 2,
                                             "y": 2, "e": 2, "o": 2, "u": 2, "ni": 2, "que": 3, "para": 3]
    /// Un grupo no termina en estas (quedaría colgando: «la», «de», «y»…).
    static let palabrasDebiles: Set<String> = ["el", "la", "los", "las", "un", "una", "unos", "unas", "de", "del", "a", "al", "en",
        "con", "por", "para", "sin", "sobre", "y", "e", "o", "u", "ni", "que", "lo", "le", "les", "se", "me", "te", "nos", "mi",
        "tu", "su", "sus", "mis", "tus", "muy", "más", "tan"]
    /// «que» no abre grupo tras estas («lo que», «dice que», «más que»…).
    static let antesDeQue: Set<String> = ["lo", "es", "más", "menos", "ya", "así", "hasta", "dice", "creo", "pienso", "parece",
                                          "pidió", "quieres", "sea", "hay", "tengo", "tienes", "tiene"]
    /// Los números ya van con palabras (FonemasES): «treinta y cinco», «once cero cuatro» o «las tres y media» no se parten.
    static let palabrasNumero: Set<String> = Set(("cero uno una un dos tres cuatro cinco seis siete ocho nueve diez once doce trece "
        + "catorce quince dieciséis diecisiete dieciocho diecinueve veinte veintiuno veintiuna veintidós veintitrés veinticuatro "
        + "veinticinco veintiséis veintisiete veintiocho veintinueve treinta cuarenta cincuenta sesenta setenta ochenta noventa "
        + "cien ciento doscientos doscientas trescientos trescientas cuatrocientos cuatrocientas quinientos quinientas seiscientos "
        + "seiscientas setecientos setecientas ochocientos ochocientas novecientos novecientas mil millón millones media cuarto")
        .split(separator: " ").map(String.init))
    /// Frases de entrada: llevan coma detrás («Si quieres le escribo…» → «Si quieres, le escribo…»).
    static let entradas = ["además", "por cierto", "sin embargo", "por eso", "mientras tanto", "por ejemplo", "de hecho",
                           "en cambio", "por lo tanto", "finalmente", "por último", "al final", "en resumen", "eso sí", "o sea",
                           "es decir", "bueno", "claro", "mira", "oye", "si quieres", "si te parece", "si prefieres",
                           "si puedes", "por ahora"]

    /// El texto que lee Pocket: la oración en grupos y cada corte con coma doble; «;», «:» y «—» → «,». Nada más cambia.
    static func paraElOido(_ frase: String) -> String {
        let t = frase.trimmingCharacters(in: .whitespacesAndNewlines)
        let gs = t.contains("?") || t.contains("¿") ? [t] : grupos(t)
        var out: [String] = []
        for (k, g0) in gs.enumerated() {
            var g = g0.replacingOccurrences(of: #"\s*[;:—–]\s*"#, with: ", ", options: .regularExpression)
                .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            while g.hasSuffix(",") { g.removeLast(); g = g.trimmingCharacters(in: .whitespaces) }
            out.append(k + 1 < gs.count ? g + ", ," : g)
        }
        return out.joined(separator: " ")
    }

    /// Los grupos de una oración (como respira un narrador): corta en sus comas, punto y coma y dos puntos; un pedazo largo
    /// sin comas, antes de pero, porque, aunque, cuando, «y» o «que» (o, si no hay, cerca de la mitad, cada 10 a 14
    /// palabras); un grupo de menos de `minPalabrasGrupo` palabras va con el siguiente. Solo agrega comas.
    static func grupos(_ frase: String) -> [String] {
        let t = conEntrada(frase.trimmingCharacters(in: .whitespacesAndNewlines))
        var piezas: [String] = [], actual = ""
        let cs = Array(t)
        for (k, ch) in cs.enumerated() {
            actual.append(ch)
            if ",;:".contains(ch) && (k + 1 == cs.count || cs[k + 1] == " ") {
                piezas.append(actual.trimmingCharacters(in: .whitespaces)); actual = ""
            }
        }
        let resto = actual.trimmingCharacters(in: .whitespaces)
        if !resto.isEmpty { piezas.append(resto) }
        let finos = piezas.enumerated().flatMap { partir($0.element, sigue: $0.offset + 1 < piezas.count) }
        var out: [String] = []
        for p in finos {
            if let u = out.last, palabras(u).count < minPalabrasGrupo { out[out.count - 1] = u + " " + p } else { out.append(p) }
        }
        if out.count > 1, let u = out.last, palabras(u).count < minPalabrasGrupo { out.removeLast(); out[out.count - 1] += " " + u }
        return out
    }

    static func palabras(_ s: String) -> [String] { s.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
    /// La palabra sin signos, en minúsculas.
    static func limpia(_ s: String) -> String { String(s.lowercased().filter { $0.isLetter || $0.isNumber }) }
    private static func terminaEnLetra(_ s: String) -> Bool { s.last.map { $0.isLetter || $0.isNumber } ?? false }

    static func conEntrada(_ t: String) -> String {
        var w = palabras(t)
        for e in entradas.sorted(by: { palabras($0).count > palabras($1).count }) {
            let n = palabras(e).count
            guard w.count >= n + 3, w[..<n].map(limpia) == palabras(e), terminaEnLetra(w[n - 1]) else { continue }
            w[n - 1] += ","
            return w.joined(separator: " ")
        }
        return t
    }

    /// Dónde se puede cortar un pedazo: (prioridad, distancia a la mitad, posición). Si el pedazo sigue (viene otro
    /// detrás), a la derecha bastan 2 palabras: se juntan con lo que sigue.
    static func cortes(_ w: [String], sigue: Bool) -> [(prioridad: Int, distancia: Double, i: Int)] {
        let hasta = w.count - (sigue ? 2 : minPalabrasGrupo)
        guard hasta >= minPalabrasGrupo else { return [] }
        var out: [(prioridad: Int, distancia: Double, i: Int)] = []
        for i in minPalabrasGrupo...hasta {
            let a = limpia(w[i - 1]), b = limpia(w[i]), c = i + 1 < w.count ? limpia(w[i + 1]) : ""
            guard terminaEnLetra(w[i - 1]), !palabrasDebiles.contains(a) else { continue }
            if palabrasNumero.contains(a) && (palabrasNumero.contains(b) || (b == "y" && palabrasNumero.contains(c))) { continue }
            if b == "y" && (c == "media" || c == "cuarto") { continue }
            if b == "que" && antesDeQue.contains(a) { continue }
            guard let p = cortesGrupo[b + " " + c] ?? cortesGrupo[b] else { continue }
            out.append((p, abs(Double(i) - Double(w.count) / 2), i))
        }
        return out.sorted { ($0.prioridad, $0.distancia, $0.i) < ($1.prioridad, $1.distancia, $1.i) }
    }

    static func partir(_ t: String, sigue: Bool) -> [String] {
        let w = palabras(t)
        guard w.count > largoFuerte else { return [t] }
        let i: Int
        if let c = cortes(w, sigue: sigue).first(where: { w.count > ($0.prioridad <= 2 ? largoFuerte : largoDebil) }) { i = c.i }
        else {
            guard w.count > largoMax else { return [t] }
            let ok = (minPalabrasGrupo...(w.count - minPalabrasGrupo)).filter { i in
                terminaEnLetra(w[i - 1]) && !palabrasDebiles.contains(limpia(w[i - 1]))
                    && !(palabrasNumero.contains(limpia(w[i - 1])) && palabrasNumero.contains(limpia(w[i])))
            }
            guard let m = ok.min(by: { abs(Double($0) - Double(w.count) / 2) < abs(Double($1) - Double(w.count) / 2) }) else { return [t] }
            i = m
        }
        return partir(w[..<i].joined(separator: " ") + ",", sigue: true) + partir(w[i...].joined(separator: " "), sigue: sigue)
    }

    // MARK: - Los estados del modelo (bundle.json)

    struct Estado: Equatable {
        let entrada: String, salida: String
        let tipo: String           // float32, int64 o bool
        let forma: [Int]
        let relleno: String        // nan, ones, zeros o empty
        let indice: Int
    }

    /// Los estados del modelo principal y del decodificador, en el orden de sus salidas. Si bundle.json no trae lo
    /// esperado: nil.
    static func estados(_ json: Data) -> (flujo: [Estado], mimi: [Estado])? {
        guard let d = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              (d["sample_rate"] as? NSNumber)?.intValue == hz,
              (d["latent_dim"] as? NSNumber)?.intValue == latente,
              (d["conditioning_dim"] as? NSNumber)?.intValue == condicion else { return nil }
        func lista(_ k: String) -> [Estado]? {
            guard let a = d[k] as? [[String: Any]], !a.isEmpty else { return nil }
            var out: [Estado] = []
            for e in a {
                guard let i = e["input_name"] as? String, let o = e["output_name"] as? String, let t = e["dtype"] as? String,
                      ["float32", "int64", "bool"].contains(t), let f = e["shape"] as? [NSNumber], let r = e["fill"] as? String,
                      let n = (e["index"] as? NSNumber)?.intValue else { return nil }
                out.append(Estado(entrada: i, salida: o, tipo: t, forma: f.map { $0.intValue }, relleno: r, indice: n))
            }
            out.sort { $0.indice < $1.indice }
            return out.enumerated().allSatisfy({ $0.offset == $0.element.indice }) ? out : nil
        }
        guard let f = lista("flow_lm_state_manifest"), let m = lista("mimi_state_manifest") else { return nil }
        return (f, m)
    }

    // MARK: - El ruido (normal, con media 0 y varianza = temperatura)

    /// `n` números normales (Box-Muller) con desviación √temperatura.
    static func ruido<G: RandomNumberGenerator>(_ n: Int, temperatura: Float = temperatura, usando g: inout G) -> [Float] {
        let s = temperatura > 0 ? temperatura.squareRoot() : 0
        guard s > 0 else { return [Float](repeating: 0, count: n) }
        var out: [Float] = []
        out.reserveCapacity(n + 1)
        while out.count < n {
            let u1 = Float.random(in: Float.ulpOfOne...1, using: &g), u2 = Float.random(in: 0..<1, using: &g)
            let r = (-2 * log(u1)).squareRoot()
            out.append(r * cos(2 * .pi * u2) * s)
            out.append(r * sin(2 * .pi * u2) * s)
        }
        return Array(out.prefix(n))
    }
}

// MARK: - El tokenizador (SentencePiece unigram, leído del tokenizer.model)

/// Lo mismo que sentencepiece.Encode con el tokenizador de Pocket en español: normalización «identity», «▁» delante y en
/// cada espacio, el camino de mayor puntaje (Viterbi) y, para lo que no está en el vocabulario, sus bytes (<0xNN>).
struct TokenizadorPocket {
    private var piezas: [String: (id: Int64, puntaje: Float)] = [:]
    private var bytes: [UInt8: Int64] = [:]
    private var largoMax = 1
    private var puntajeDesconocido: Float = -10
    let cuantas: Int

    /// Lee el archivo .model (protobuf ModelProto: el campo 1 son las piezas con su texto, puntaje y tipo). nil si no sirve.
    init?(modelo d: Data) {
        let b = [UInt8](d)
        var i = 0, n = 0
        var minimo = Float.greatestFiniteMagnitude
        func varint(_ b: [UInt8], _ i: inout Int) -> UInt64? {
            var r: UInt64 = 0, s: UInt64 = 0
            while i < b.count {
                let c = b[i]; i += 1
                r |= UInt64(c & 0x7f) << s
                if c < 0x80 { return r }
                s += 7
                if s > 63 { return nil }
            }
            return nil
        }
        while i < b.count {
            guard let k = varint(b, &i) else { return nil }
            let campo = k >> 3, tipo = k & 7
            switch tipo {
            case 0: guard varint(b, &i) != nil else { return nil }
            case 1: i += 8
            case 5: i += 4
            case 2:
                guard let largo = varint(b, &i), i + Int(largo) <= b.count else { return nil }
                let fin = i + Int(largo)
                if campo == 1 {
                    var j = i
                    var texto = "", puntaje: Float = 0, clase: UInt64 = 1
                    while j < fin {
                        guard let kk = varint(b, &j) else { return nil }
                        let cc = kk >> 3, tt = kk & 7
                        switch tt {
                        case 2:
                            guard let m = varint(b, &j), j + Int(m) <= fin else { return nil }
                            if cc == 1 { texto = String(decoding: b[j..<(j + Int(m))], as: UTF8.self) }
                            j += Int(m)
                        case 5:
                            guard j + 4 <= fin else { return nil }
                            if cc == 2 {
                                let bits = UInt32(b[j]) | UInt32(b[j + 1]) << 8 | UInt32(b[j + 2]) << 16 | UInt32(b[j + 3]) << 24
                                puntaje = Float(bitPattern: bits)
                            }
                            j += 4
                        case 0:
                            guard let v = varint(b, &j) else { return nil }
                            if cc == 3 { clase = v }
                        case 1: j += 8
                        default: return nil
                        }
                    }
                    let id = Int64(n)
                    switch clase {
                    case 1, 4:   // normal y definida por el usuario (esa con puntaje 0)
                        piezas[texto] = (id, clase == 4 ? 0 : puntaje)
                        largoMax = max(largoMax, texto.unicodeScalars.count)
                        if clase == 1 { minimo = min(minimo, puntaje) }
                    case 6:      // <0xNN>
                        if texto.count == 6, texto.hasPrefix("<0x"), let v = UInt8(texto.dropFirst(3).prefix(2), radix: 16) { bytes[v] = id }
                    default: break
                    }
                    n += 1
                }
                i = fin
            default: return nil
            }
            if i > b.count { return nil }
        }
        guard n > 0, !piezas.isEmpty, bytes.count == 256 else { return nil }
        cuantas = n
        puntajeDesconocido = minimo - 10
    }

    func codificar(_ texto: String) -> [Int64] {
        guard !texto.isEmpty else { return [] }
        let t = Array(("▁" + texto.replacingOccurrences(of: " ", with: "▁")).unicodeScalars)
        let n = t.count
        var mejor = [Float](repeating: -.greatestFiniteMagnitude, count: n + 1)
        var desde = [Int](repeating: -1, count: n + 1)
        var pieza = [Int64](repeating: -1, count: n + 1)   // -1: un carácter desconocido (va en bytes)
        mejor[0] = 0
        for i in 0..<n where mejor[i] > -.greatestFiniteMagnitude {
            var unoEncontrado = false
            var s = String.UnicodeScalarView()
            for l in 1...min(largoMax, n - i) {
                s.append(t[i + l - 1])
                guard let p = piezas[String(s)] else { continue }
                if l == 1 { unoEncontrado = true }
                let v = mejor[i] + p.puntaje
                if v > mejor[i + l] { mejor[i + l] = v; desde[i + l] = i; pieza[i + l] = p.id }
            }
            if !unoEncontrado {
                let v = mejor[i] + puntajeDesconocido
                if v > mejor[i + 1] { mejor[i + 1] = v; desde[i + 1] = i; pieza[i + 1] = -1 }
            }
        }
        var grupos: [[Int64]] = []
        var j = n
        while j > 0 {
            let i = desde[j]
            guard i >= 0 else { return [] }
            if pieza[j] >= 0 { grupos.append([pieza[j]]) } else {
                var s = String.UnicodeScalarView(); s.append(contentsOf: t[i..<j])
                grupos.append(Array(String(s).utf8).compactMap { bytes[$0] })
            }
            j = i
        }
        return grupos.reversed().flatMap { $0 }
    }
}
