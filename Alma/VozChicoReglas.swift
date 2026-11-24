import Foundation

/// Hub chico de la voz (Juan eligió «Hub voz A», 24-nov-2026; Hub-Spacioam voz-chico/ y apps-script/vozchico.js).
/// Llegar al Hub (4,1 MB de código) costaba 3,1-4,4 s antes de empezar la respuesta rápida. El Hub chico es un Apps
/// Script aparte que arranca en menos de 1 s: la app le pide primero la respuesta rápida (calleRapida, el mismo pedido)
/// y, si no contesta en `espera`, falla o dice { hub: true } (una pregunta instantánea, una sesión que no puede revisar,
/// apagado…), la pide al Hub grande como siempre. La voz híbrida va directo al Hub (su audio lo pone el Hub).
/// La URL la manda el Hub en el campo «chico» de sus respuestas (calleRapida y el turno de vozLocal): "" = no usarlo
/// (VOZ_CHICO_ON = 0 en el Hub, para volver atrás al instante). Lógica pura, con sus pruebas en Pruebas/VozChico.
enum VozChicoReglas {
    /// Dónde se guarda la URL (preferencias: no es una llave).
    static let clave = "voz_chico_url"
    /// Lo que se espera al Hub chico; pasado esto, la respuesta rápida se pide al Hub grande.
    static let espera: TimeInterval = 3

    /// Una /exec de Apps Script.
    static func valida(_ u: String) -> Bool {
        u.hasPrefix("https://script.google.com/macros/s/") && u.hasSuffix("/exec") && u.count < 300 && !u.contains(" ")
    }

    /// Lo que dijo el Hub de la URL del chico: nil = no dijo nada (queda la que hay); "" = no usarlo (se borra); o la URL.
    static func urlDe(_ j: [String: Any]?) -> String? {
        guard let j, let v = j["chico"] as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "" }
        return valida(t) ? t : nil
    }

    /// ¿A dónde va primero la respuesta rápida? La URL del chico, o nil (directo al Hub grande): sin URL, con la voz
    /// híbrida o si es la misma dirección del Hub.
    static func primero(guardada: String?, hibrida: Bool, hub: URL) -> URL? {
        guard !hibrida, let u = guardada, valida(u), u != hub.absoluteString else { return nil }
        return URL(string: u)
    }

    /// ¿Sirve lo que contestó el chico? Solo una respuesta rápida de verdad (hablar o pasar con su puente). Si no: al Hub.
    static func sirve(_ j: [String: Any]?) -> Bool {
        guard let j, (j["ok"] as? Bool) == true, (j["hub"] as? Bool) != true else { return false }
        return VozFluidaReglas.rapida(j) != nil
    }

    /// Por qué no sirvió (para el registro de pasos): sin respuesta, tardó, lo mandó al Hub o algo raro.
    static func porQue(_ j: [String: Any]?, tardo: Bool) -> String {
        guard let j else { return tardo ? "no contestó en \(Int(espera)) s" : "sin respuesta" }
        if (j["hub"] as? Bool) == true { return "lo pasa al Hub (" + String((j["por"] as? String ?? "").prefix(40)) + ")" }
        return "respuesta que no sirve"
    }
}
