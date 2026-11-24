import Foundation

/// Voz local fluida (Juan, 24-nov-2026: «después de que hablo se escucha el typing y tardan muchísimo en responder. No
/// funciona como una conversación fluida»). Lógica pura, con sus pruebas en Pruebas/VozFluida. Lo que toca iOS está en
/// ClaudioLocal.swift (la conversación local de Alma, Claudio y Maricarmen).
/// Medido antes (llamadas reales del 22 al 24-nov): Juan calla → su frase escrita ~1,1 s; el Hub (acción calle, la
/// secretaria completa) de 10 a 22 s, siempre «Esto toma un rato…»; la voz gratis ~0,3 s para su primer audio. Mientras
/// tanto sonaba un tecleo sintético (Hub #651, copiado del de ElevenLabs).
/// Ahora:
///   · Sin tecleo. Si la respuesta tarda más de `esperaPrimera`, una frase de espera corta con la misma voz local (nunca la
///     misma dos veces seguidas) y, si sigue, otra a los `esperaSegunda`. Rápido, nada.
///   · Primero la respuesta rápida del Hub (acción calleRapida, vozfluida.js: sin IA o el modelo rápido, ~1-3 s). Si hace
///     falta la secretaria, el Hub manda un puente («Claro, ya lo hago.») que se dice ya, y se pide la acción calle de siempre.
///   · Duplex A (Juan eligió A, 24-nov-2026; inspirado en PersonaPlex/Moshi, con lo que ya hay): Juan la puede interrumpir,
///     Alma piensa antes con el texto parcial del dictado y, si Juan habla largo, un «ajá» muy bajito en una pausa.
///   · Cada turno deja el tiempo de cada tramo en el Hub (acción vozLocal, evento turno: VOZ_LOCAL_TIEMPOS).
/// Metas: primera palabra ≤ 2 s tras callar Juan en lo simple; ≤ 4 s con la secretaria (contando el puente).
enum VozFluidaReglas {

    // MARK: - La frase de espera (en vez del tecleo)

    static let esperaPrimera: TimeInterval = 1.5, esperaSegunda: TimeInterval = 7
    static let frasesEspera = ["Mmm, déjame ver.", "Un momento.", "Dame un segundo.", "A ver.", "Déjame revisar.", "Ahorita te digo."]
    static let frasesSigue = ["Sigo en eso.", "Ya casi.", "Un momento más."]

    /// ¿Ya toca una frase de espera? `dichas`: cuántas sonaron en este turno (el puente del Hub cuenta como la primera).
    /// Como mucho dos por turno.
    static func tocaEspera(desde: Date, ahora: Date, dichas: Int) -> Bool {
        let t = ahora.timeIntervalSince(desde)
        switch dichas {
        case 0: return t >= esperaPrimera
        case 1: return t >= esperaSegunda
        default: return false
        }
    }

    /// La frase que toca: de la lista de su turno y distinta de la última que se dijo (en toda la llamada).
    static func fraseEspera(dichas: Int, anterior: String?, semilla: Int) -> String {
        let l = dichas == 0 ? frasesEspera : frasesSigue
        var i = ((semilla % l.count) + l.count) % l.count
        if l[i] == anterior { i = (i + 1) % l.count }
        return l[i]
    }

    // MARK: - La respuesta rápida del Hub (calleRapida)

    static func pedidoRapido(token: String, sesion: String, texto: String, especulativo: Bool = false, puenteAnterior: String = "") -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "calleRapida", "app": "alma", "token": token, "session": sesion,
                                "texto": String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1500))]
        if especulativo { b["especulativo"] = true }
        if !puenteAnterior.isEmpty { b["puente_anterior"] = puenteAnterior }
        return b
    }
    /// Lo pensado antes se usó: que quede en el Chat con Alma (en especulativo el Hub no guarda nada).
    static func pedidoGuardar(token: String, sesion: String, texto: String, hablar: String) -> [String: Any] {
        ["hub": 1, "action": "calleRapida", "app": "alma", "token": token, "session": sesion,
         "guardar": ["texto": String(texto.prefix(1500)), "hablar": String(hablar.prefix(600))]]
    }

    /// audio: con la voz híbrida (VozHibridaReglas), la respuesta ya dicha con la voz de Alma (PCM 16 bits, 24 kHz).
    struct Rapida: Equatable { let hablar: String; let pasar: Bool; let puente: String; let via: String; var audio: Data? = nil }
    /// nil: no sirve (un Hub viejo sin la acción, error, sin frase): se pide la acción calle de siempre sin puente.
    static func rapida(_ j: [String: Any]?) -> Rapida? {
        guard let j, (j["ok"] as? Bool) == true else { return nil }
        let via = ((j["ms"] as? [String: Any])?["via"] as? String) ?? ""
        let limpio = { (k: String) in (j[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        if (j["pasar"] as? Bool) == true { return Rapida(hablar: "", pasar: true, puente: String(limpio("puente").prefix(80)), via: via) }
        let h = limpio("hablar")
        var audio: Data? = nil
        if let b = j["audio"] as? String, (j["hz"] as? NSNumber)?.intValue == 24000, let a = Data(base64Encoded: b), a.count >= 2 { audio = a.count % 2 == 0 ? a : a.dropLast() }
        return h.isEmpty ? nil : Rapida(hablar: h, pasar: false, puente: "", via: via.isEmpty ? "rapida" : via, audio: audio)
    }

    // MARK: - Duplex A · pensar antes (con el texto parcial del dictado)

    /// Con el texto parcial quieto `estableTras` y al menos `palabrasEspecular` palabras, se pide la respuesta rápida en
    /// especulativo (el Hub solo lee y no guarda nada). Una vez por texto.
    static let estableTras: TimeInterval = 0.4, palabrasEspecular = 3
    static func especular(texto: String, ultimoCambio: Date, ahora: Date, yaPedido: String?) -> Bool {
        let n = normal(texto)
        guard palabras(n).count >= palabrasEspecular, n != normal(yaPedido ?? "") else { return false }
        return ahora.timeIntervalSince(ultimoCambio) >= estableTras
    }
    /// ¿Lo pensado antes sirve para la frase final? Solo si dice lo mismo (sin mayúsculas, acentos ni signos). Si cambió, se tira.
    static func coincide(_ especulado: String?, _ final: String) -> Bool {
        guard let e = especulado else { return false }
        let a = normal(e)
        return !a.isEmpty && a == normal(final)
    }

    // MARK: - Duplex A · interrumpir

    /// Mientras Alma habla el micrófono sigue (VozNativa ya deja pasar solo lo que suena más fuerte que su eco). Juan la
    /// interrumpe de verdad si hay voz seguida `vozParaCortar` Y el dictado ya escribió `palabrasParaCortar` palabras que no
    /// son el eco de lo que ella dice. Entonces Alma se calla al instante (se tira lo que faltaba por sonar) y lo escucha.
    static let vozParaCortar: TimeInterval = 0.25, palabrasParaCortar = 2, parecidoEco = 0.6
    static func interrumpe(vozSeguida: TimeInterval, parcial: String, diciendo: String) -> Bool {
        guard vozSeguida >= vozParaCortar else { return false }
        let p = palabras(normal(parcial))
        guard p.count >= palabrasParaCortar else { return false }
        return !esEco(p, diciendo: diciendo)
    }
    /// Lo que oyó el dictado es casi todo palabras de lo que Alma está diciendo: es su eco, no Juan.
    static func esEco(_ oidas: [String], diciendo: String) -> Bool {
        let d = Set(palabras(normal(diciendo)))
        guard !d.isEmpty, !oidas.isEmpty else { return false }
        return Double(oidas.filter { d.contains($0) }.count) / Double(oidas.count) >= parecidoEco
    }
    /// La voz seguida: suma mientras hay voz; un silencio corto (< 0,15 s) no la corta, uno más largo la vuelve a cero.
    static func vozSeguida(_ antes: TimeInterval, esVoz: Bool, dt: TimeInterval, silencio: TimeInterval) -> TimeInterval {
        if esVoz { return antes + dt }
        return silencio < 0.15 ? antes : 0
    }

    // MARK: - Duplex A · el «ajá»

    /// Si Juan lleva hablando `ajaTras` o más, en una pausa natural (entre `ajaPausaMin` y `ajaPausaMax` de silencio: antes
    /// de que se cierre su turno), un «ajá» muy bajito con la misma voz. Como mucho uno cada `ajaCada`; nunca encima de su
    /// voz (solo en la pausa) y con el interruptor de Ajustes → Voces locales.
    static let ajaTras: TimeInterval = 8, ajaCada: TimeInterval = 8, ajaPausaMin: TimeInterval = 0.3, ajaPausaMax: TimeInterval = 0.55
    static let ajaVolumen: Float = 0.35
    static let ajas = ["Ajá.", "Mm."]
    static func tocaAja(encendido: Bool, hablaDesde: Date?, ultimaVoz: Date?, ultimoAja: Date?, ahora: Date) -> Bool {
        guard encendido, let d = hablaDesde, let v = ultimaVoz, v.timeIntervalSince(d) >= ajaTras else { return false }
        let pausa = ahora.timeIntervalSince(v)
        guard pausa >= ajaPausaMin && pausa <= ajaPausaMax else { return false }
        if let u = ultimoAja, ahora.timeIntervalSince(u) < ajaCada { return false }
        return true
    }
    /// El audio más bajito (PCM 16 bits): el «ajá» no tapa nada.
    static func bajar(_ pcm: Data, a v: Float) -> Data {
        let n = pcm.count / 2
        var m = [Int16](repeating: 0, count: n)
        _ = m.withUnsafeMutableBytes { pcm.copyBytes(to: $0, count: n * 2) }
        for i in m.indices { m[i] = Int16(max(-32767, min(32767, (Float(Int16(littleEndian: m[i])) * v).rounded()))).littleEndian }
        return m.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: - El tiempo de cada tramo

    struct Tramos: Equatable {
        /// Juan calló → su frase escrita · la respuesta rápida · la acción calle (o claudioLocal) · la frase → su primer audio ·
        /// Juan calló → la primera palabra de la respuesta · cuándo sonó la frase de espera (desde que calló).
        var dictado: Double?, rapida: Double?, completo: Double?, sintesis: Double?, total: Double?, espera: Double?
        var via = "", especulativo = false, interrumpida = false
    }
    static func linea(_ t: Tramos) -> String {
        var p: [String] = []
        let f = { (n: String, x: Double?) in if let x { p.append(n + String(format: " %.1f s", x)) } }
        f("dictado", t.dictado); f("Hub rápido", t.rapida); f("Hub completo", t.completo); f("voz", t.sintesis)
        var s = "Turno · " + p.joined(separator: " · ")
        if let x = t.total { s += String(format: " → primera palabra %.1f s", x) + (enMeta(t) ? "" : " (sobre la meta)") }
        if let e = t.espera { s += String(format: " · espera a los %.1f s", e) }
        if !t.via.isEmpty { s += " · " + t.via }
        if t.especulativo { s += " · pensado antes" }
        if t.interrumpida { s += " · interrumpida" }
        return s
    }
    /// Primera palabra ≤ 2 s sin la secretaria; ≤ 4 s con ella.
    static func enMeta(_ t: Tramos) -> Bool {
        guard let x = t.total else { return false }
        return x <= (t.completo != nil ? 4 : 2)
    }
    /// Lo que va al Hub (acción vozLocal, evento turno): solo números, nada de la plática.
    static func registro(token: String, sesion: String, modo: String, _ t: Tramos) -> [String: Any] {
        var tr: [String: Any] = [:]
        let f = { (n: String, x: Double?) in if let x { tr[n] = (x * 100).rounded() / 100 } }
        f("dictado", t.dictado); f("rapida", t.rapida); f("completo", t.completo); f("sintesis", t.sintesis); f("total", t.total); f("espera", t.espera)
        if !t.via.isEmpty { tr["via"] = String(t.via.prefix(30)) }
        if t.especulativo { tr["especulativo"] = true }
        if t.interrumpida { tr["interrumpida"] = true }
        return ["hub": 1, "action": "vozLocal", "app": "alma", "token": token, "session": sesion, "evento": "turno", "modo": modo, "tramos": tr]
    }

    // MARK: - Texto

    static func normal(_ t: String) -> String {
        let s = t.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
        let solo = s.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(solo).split(separator: " ").joined(separator: " ")
    }
    static func palabras(_ n: String) -> [String] { n.split(separator: " ").map(String.init) }
}

/// Punto de enchufe para un motor full-duplex en español (Duplex A, Juan 24-nov-2026). Hoy la voz local es por turnos con
/// trucos de duplex (interrumpir, pensar antes, el «ajá»). Un motor que oye y habla a la vez (como PersonaPlex o Moshi,
/// cuando haya uno en español que corra en el iPhone o en un servidor propio) entra así, en ClaudioLocal, en lugar del
/// dictado + Hub + HablaPorFrases, sin tocar VozNativa (que sigue hablando el idioma del socket de ElevenLabs):
///   · `oir` recibe el micrófono SIEMPRE (también mientras el motor habla; la cancelación de eco ya viene de VozNativa).
///   · `alAudio` entrega su voz en PCM 16 bits a `hz` (ClaudioLocal la emite como «audio»); `alTexto` lo que se dijo
///     (para el chat y el halo) y `alCortado` cuando Juan lo interrumpió (ClaudioLocal emite «interruption»).
///   · Las herramientas siguen en el Hub: el motor pide `alPedido` con el texto y espera `responder` (lo que dice el Hub).
protocol MotorDuplex: AnyObject {
    var nombre: String { get }
    var alAudio: ((Data) -> Void)? { get set }
    var alTexto: ((_ deJuan: Bool, _ texto: String, _ final: Bool) -> Void)? { get set }
    var alCortado: (() -> Void)? { get set }
    var alPedido: ((String) -> Void)? { get set }
    func empezar(contexto: String, hz: Int)
    func oir(_ pcm16k: Data)
    func responder(_ texto: String)
    func parar()
}
