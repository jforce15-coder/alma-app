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

    /// Por qué no llegó un intento (guardia 29-dic-2026, Hub #2357): el registro decía solo «El Hub no contestó el vínculo»
    /// y no se sabía si fue el Hub lento (plazo agotado), la red (la app cambió de wifi a datos) o una respuesta rota.
    /// `codigoRed`: el código de URLError del intento (nil si no hubo error de red). Corto: va en el paso y al Hub.
    static let codigosSinRed: Set<Int> = [-1009, -1005, -1020, -1018, -1003, -1004, -1006]
    static func causa(codigoRed: Int?, status: Int?, data: Data?) -> String {
        if let c = codigoRed {
            if c == -1001 { return "plazo agotado (\(Int(plazo)) s)" }
            return codigosSinRed.contains(c) ? "sin red (\(c))" : "error de red (\(c))"
        }
        if let s = status, s != 200 { return "HTTP \(s)" }
        guard let d = data, !d.isEmpty else { return "respuesta vacía" }
        guard let j = json(d) else { return "respuesta que no era JSON" }
        return (j["ok"] as? Bool) == false ? "el Hub dijo que no" : "JSON sin ok"
    }

    /// El cuerpo del intento siguiente: el mismo, con el número de intento y la causa del anterior, para que la fila
    /// «vincular» de voz_traza en el Hub diga qué pasó antes. nil si el cuerpo no era JSON (se manda el de antes).
    static func cuerpo(_ body: Data?, intento: Int, causaAnterior: String) -> Data? {
        guard let b = body, var j = (try? JSONSerialization.jsonObject(with: b)) as? [String: Any] else { return nil }
        j["intento"] = intento + 1; j["causa_antes"] = String(causaAnterior.prefix(60))
        return try? JSONSerialization.data(withJSONObject: j)
    }

    /// El paso cuando sí llegó: solo si llegó tras un reintento o si tardó más de `lento` s (lo de siempre no se anota).
    static let lento: TimeInterval = 8
    static func notaLlego(intento: Int, segundos: TimeInterval) -> String? {
        guard intento > 0 || segundos > lento else { return nil }
        return "El vínculo llegó al Hub en el intento \(intento + 1) (\(String(format: "%.1f", segundos)) s)"
    }
}
