import Foundation

/// El vínculo de la llamada con el Hub (vozWebVincular): sin él, el Hub no sabe que la llamada es de Juan.
/// Guardia del 8-dic-2026 (Hub #1485): el POST se perdió mientras Google tardaba en cargar el Hub, la app lo mandaba una
/// sola vez y Alma no reconoció a Juan. Ahora: 3 intentos (ya, a los 2 s y a los 5 s) solo si el Hub no contestó.
enum VinculoReglas {
    static let esperas: [TimeInterval] = [2, 5]   // 3 intentos en total
    static let plazo: TimeInterval = 20           // tope de cada intento

    private static func json(_ data: Data?) -> [String: Any]? {
        guard let d = data else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    /// ¿Vale la respuesta? Solo un JSON con ok == true.
    static func llego(status: Int?, data: Data?) -> Bool {
        guard status == nil || status == 200, let j = json(data) else { return false }
        return (j["ok"] as? Bool) == true
    }

    /// La espera antes del siguiente intento, o nil si no se reintenta. No se reintenta si llegó, si el Hub contestó JSON
    /// con ok == false (sesión mala: reintentar no sirve) o si se acabaron los intentos. `intento` empieza en 0.
    static func reintentar(status: Int?, data: Data?, intento: Int) -> TimeInterval? {
        if llego(status: status, data: data) { return nil }
        if (status == nil || status == 200), let j = json(data), (j["ok"] as? Bool) == false { return nil }
        return intento >= 0 && intento < esperas.count ? esperas[intento] : nil
    }
}
