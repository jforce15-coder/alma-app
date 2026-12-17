import Foundation

/// Cuando Google no alcanza a correr el Hub (DEADLINE_EXCEEDED, «error occurred while reading from storage») o la red se
/// agota, una LECTURA se pide otra vez, una sola, tras una espera corta (Hub 8-dic-2026: ~1 de cada 6 pedidos; la web ya
/// lo hace en js/alma-client.js, #1486). Un envío, un pago, una orden o un latido nunca se repiten: pudieron haber corrido.
/// Lectura es solo lo que está en `lecturas` con sus llaves; todo lo demás cuenta como envío. La llamada: HubReintento.swift.
enum HubReintentoReglas {
    /// La espera antes del segundo intento (la misma de la web).
    static let espera: TimeInterval = 1.5

    /// Las lecturas: acción del Hub → las llaves que puede llevar (además de hub, action, token, session y app). La primera
    /// es su marca y tiene que venir. Una llave de más (p. ej. «pagina» en «cuatro») ya no es lectura.
    static let lecturas: [String: [String]] = [
        "cuatro": ["tareas"],              // las Tareas anteriores de Los 4 (Hub cuatrotareas.js)
        "jouleEstado": ["id", "orden"]     // quién tiene el Joule y la respuesta de su orden (Hub joule.js)
    ]
    private static let deSesion: Set<String> = ["hub", "action", "token", "session", "app"]

    /// ¿El cuerpo que va al Hub solo lee?
    static func esLectura(_ cuerpo: [String: Any]) -> Bool {
        guard let accion = cuerpo["action"] as? String, let llaves = lecturas[accion], let marca = llaves.first,
              cuerpo[marca] != nil else { return false }
        return Set(cuerpo.keys).subtracting(deSesion).isSubset(of: Set(llaves))
    }

    /// ¿Google no corrió el pedido o se agotó el tiempo? `codigo`: el del error de la red (NSURLErrorTimedOut = −1001);
    /// `http`: el código de la respuesta; `texto`: el principio de la respuesta.
    static func agotado(codigo: Int?, http: Int?, texto: String?) -> Bool {
        if codigo == NSURLErrorTimedOut || http == 504 { return true }
        guard let t = texto else { return false }
        return t.contains("DEADLINE_EXCEEDED") || t.contains("error occurred while reading from storage")
    }

    /// ¿Se pide otra vez? Solo una (intento 0 → 1) y solo si es lectura.
    static func reintentar(cuerpo: [String: Any], intento: Int, codigo: Int?, http: Int?, texto: String?) -> Bool {
        intento == 0 && esLectura(cuerpo) && agotado(codigo: codigo, http: http, texto: texto)
    }
}
