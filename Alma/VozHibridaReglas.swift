import Foundation

/// Voz híbrida (Hub #1012; Juan eligió «Híbrida B», 24-nov-2026): «oír lo hacemos nosotros, pensar lo hace el Hub (todas
/// las herramientas siguen) y ElevenLabs solo pone la VOZ de Alma». Lógica pura, con sus pruebas en Pruebas/VozHibrida. Lo
/// que toca iOS está en ClaudioLocal (la misma conversación de la Voz local fluida, con `hibrida`) y en VozNativa.
/// Medido antes (Hub vozhibrida.js): el agente completo ~990 créditos por minuto en la app; la híbrida ~170 (solo las letras
/// que dice Alma, 0,5 créditos por letra).
///   · Oír: el dictado del iPhone (gratis). Pensar: calleRapida y, si hace falta, la acción calle (la secretaria).
///   · Hablar: con `voz_hibrida` el Hub agrega a la respuesta su audio con la voz de Alma de ElevenLabs (PCM 24 kHz, la misma
///     salida que la voz local). Las frases fijas (espera y puentes) se piden una vez (acción vozHibrida) y quedan guardadas.
///   · Respaldo: una frase sin audio la dice la voz local; si el Hub dice que pare (sin créditos, apagada), el resto de la
///     llamada sigue en voz local (una sola voz, sin ir y venir).
///   · Interruptor: VOZ_HIBRIDA_ON en el Hub (apagado de fábrica hasta pasar la compuerta) y el ajuste de cada quien en
///     Ajustes → Voz y modos → Voces locales → Voz híbrida: automática (lo que diga el Hub) · encendida · apagada.
enum VozHibridaReglas {

    // MARK: - El interruptor

    enum Ajuste: String, CaseIterable { case auto, on, off
        var nombre: String { self == .auto ? "Automática" : self == .on ? "Encendida" : "Apagada" }
    }
    static let claveAjuste = "voz_hibrida_ajuste"
    static func ajuste(_ guardado: String?) -> Ajuste { guardado.flatMap(Ajuste.init(rawValue:)) ?? .auto }

    /// Lo que dice la ficha de la voz (Hub vozHibridaFicha_): `on` con el ajuste automático y `permitida` (se puede encender a mano).
    struct Ficha: Equatable { let on: Bool; let permitida: Bool; let hz: Int; let por: String }
    static func ficha(_ f: [String: Any]?) -> Ficha? {
        guard let v = f?["voz_hibrida"] as? [String: Any] else { return nil }   // un Hub viejo: nada de híbrida
        return Ficha(on: (v["on"] as? Bool) == true, permitida: (v["permitida"] as? Bool) == true,
                     hz: (v["hz"] as? NSNumber)?.intValue ?? hz, por: v["por"] as? String ?? "")
    }
    /// ¿Esta llamada de Alma va híbrida? Sin la ficha, sin créditos o con otro formato de voz: no (el agente o la voz local de siempre).
    static func usar(_ f: Ficha?, ajuste: Ajuste, eleven: Bool?) -> Bool {
        guard let f, f.permitida, f.hz == hz, eleven != false else { return false }
        switch ajuste {
        case .off: return false
        case .on: return true
        case .auto: return f.on
        }
    }
    /// La marca chica del diagnóstico (los pasos): nunca se dice.
    static func aviso(_ f: Ficha?, ajuste: Ajuste) -> String {
        "híbrida · " + (ajuste == .auto ? (f?.por ?? "") : "ajuste " + ajuste.nombre.lowercased())
    }

    // MARK: - Los pedidos al Hub

    /// La voz de Alma de ElevenLabs llega en PCM 16 bits a 24 kHz: la misma salida que la voz local (ClaudioLocalReglas.hzIphone).
    static let hz = 24000
    /// El id de la conversación híbrida (el Hub la cuenta aparte de la voz local y del agente).
    static let prefijoConv = "conv_hibrida_"
    static func esConv(_ id: String?) -> Bool { (id ?? "").hasPrefix(prefijoConv) }

    /// A un pedido (calleRapida o calle) le pide la voz de Alma. En especulativo no (pensar antes no gasta voz).
    static func conVoz(_ b: [String: Any], especulativo: Bool = false) -> [String: Any] {
        guard !especulativo else { return b }
        var x = b; x["voz_hibrida"] = true; return x
    }
    /// Las frases con su voz (el saludo y las fijas): acción vozHibrida.
    static func pedidoFrases(token: String, sesion: String, frases: [String]) -> [String: Any] {
        ["hub": 1, "action": "vozHibrida", "app": "alma", "token": token, "session": sesion,
         "frases": Array(frases.map { String($0.prefix(400)) }.filter { !$0.isEmpty }.prefix(24))]
    }
    /// Las frases que se piden una vez y se guardan: las de espera (VozFluidaReglas) y los puentes del Hub (FLUIDA_PUENTES_).
    static let puentes = ["Claro, ya lo hago.", "Perfecto, déjame hacerlo.", "Claro, en eso estoy.", "Dame un momento y lo hago.",
                          "Déjame revisar.", "A ver, déjame ver.", "Dame un segundo, lo busco.", "Ya lo reviso."]
    static func fijas(espera: [String]) -> [String] {
        var vistas = Set<String>(), out: [String] = []
        for f in espera + puentes where !f.isEmpty && !vistas.contains(clave(f)) { vistas.insert(clave(f)); out.append(f) }
        return out
    }

    /// Las frases fijas que no llegaron se piden otra vez, hasta `rondasFijas` rondas por llamada (Hub #1069, guardia 3-dic-2026:
    /// la respuesta del Hub llegaba después de los 25 s y la llamada quedaba sin frase de espera con la voz de Alma). El Hub
    /// guarda en su caché lo que ya hizo, así que la ronda siguiente llega rápido. Nada si el Hub dijo que pare.
    static let rondasFijas = 3
    /// Cuánto se espera la voz de Alma de una frase que no vino con la respuesta (el saludo, lo pensado antes). Con voz neural
    /// en el teléfono, 2,5 s y si no llega la dice ella. Sin voz neural (se está bajando), hasta 6 s: la voz del iPhone solo de
    /// último recurso (guardia 5-dic-2026: el saludo salió con la voz del iPhone mientras la voz neural iba en 10 %).
    static func esperaFrase(conNeural: Bool) -> TimeInterval { conNeural ? 2.5 : 6 }

    static func otraRonda(ronda: Int, faltan: Int, sigue: Bool) -> Bool { sigue && faltan > 0 && ronda < rondasFijas }

    // MARK: - Lo que contesta el Hub

    /// El audio de una respuesta (audio + hz 24 kHz). Otro formato, roto o vacío: nil (la frase va en voz local).
    static func audio(_ j: [String: Any]?) -> Data? {
        guard let b = j?["audio"] as? String, !b.isEmpty, (j?["hz"] as? NSNumber)?.intValue == hz,
              let a = Data(base64Encoded: b), a.count >= 2 else { return nil }
        return a.count % 2 == 0 ? a : a.dropLast()
    }
    /// ¿Sigue pidiendo la voz en esta llamada? No si el Hub dijo que pare (vozPausa o pausa: sin créditos, apagada, sin permiso).
    static func sigue(_ j: [String: Any]?) -> Bool { !((j?["vozPausa"] as? Bool) == true || (j?["pausa"] as? Bool) == true) }
    /// Las frases fijas que llegaron con su audio: clave → PCM.
    static func frases(_ j: [String: Any]?) -> [String: Data] {
        guard (j?["hz"] as? NSNumber)?.intValue == hz, let l = j?["frases"] as? [[String: Any]] else { return [:] }
        var out: [String: Data] = [:]
        for x in l {
            guard let t = x["texto"] as? String, let b = x["audio"] as? String, !b.isEmpty, let a = Data(base64Encoded: b), a.count >= 2 else { continue }
            out[clave(t)] = a.count % 2 == 0 ? a : a.dropLast()
        }
        return out
    }

    // MARK: - Guardadas en el teléfono

    /// La clave de una frase: sin mayúsculas, acentos ni signos (así «Un momento.» y «un momento» son la misma).
    static func clave(_ t: String) -> String {
        let s = t.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
        return String(s.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }).split(separator: " ").joined(separator: " ")
    }
    /// El nombre del archivo de una frase guardada: estable entre versiones (FNV-1a de 64 bits sobre la voz y la clave).
    static func archivo(_ t: String, voz: String = "alma") -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in (voz + "|" + clave(t)).utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return String(h, radix: 16) + ".pcm"
    }

    // MARK: - Medir (Hub: por día y por modelo)

    /// El fin de la llamada híbrida: minutos y cuántas despedidas dijo Alma (Despedida única: una). Sin nada de la plática.
    static func registroLlamada(token: String, sesion: String, segundos: TimeInterval, despedidas: Int) -> [String: Any] {
        ["hub": 1, "action": "vozLocal", "app": "alma", "token": token, "session": sesion, "evento": "llamada", "hibrida": true,
         "seg": Int(max(0, min(4 * 3600, segundos)).rounded()), "despedidas": max(0, min(20, despedidas))]
    }
    /// El tiempo de cada turno (VozFluidaReglas.registro) marcado como híbrido.
    static func marcarTurno(_ b: [String: Any]) -> [String: Any] { var x = b; x["hibrida"] = true; return x }
}
