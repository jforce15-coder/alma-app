import Foundation

// Tarjeta de cada turno (Hub tarjetaturno.js; Juan, 24-nov-2026: «No estamos alcanzando la finalidad de tener una especie
// de Jarvis… mostrar información SIEMPRE, relevante a la conversación»). La lógica pura (sin red ni iOS), para probarla
// sola (Pruebas/TarjetaTurno). Antes la app pedía la tarjeta solo cuando contestaba la secretaria (2 de cada 80 turnos
// salía algo). Ahora, con cada respuesta de Alma (ElevenLabs o la voz local), pide al Hub la acción vozTurno con lo que
// Alma dijo y lo último que dijo Juan; el Hub arma el tablero sin IA (o deja el que está) y la app lo pinta igual.
//   · Solo con Alma: con Claudio se ve su panel.
//   · Una respuesta de menos de `minPalabras` palabras («Listo.», «¿Algo más?») no pide nada.
//   · La misma respuesta dos veces (el filtro de la voz la repite) no se vuelve a pedir.
struct TurnoTarjeta {
    static let minPalabras = 3, largoAlma = 2000, largoYo = 600
    private(set) var yo = ""
    private(set) var ultima = ""

    /// Lo último que dijo Juan (lo que llegó como user_transcript).
    mutating func juan(_ t: String) {
        let x = TurnoTarjeta.limpio(t)
        if !x.isEmpty { yo = String(x.prefix(TurnoTarjeta.largoYo)) }
    }
    /// Alma terminó una respuesta: el cuerpo de vozTurno ({ alma, yo }) o nil si no toca pedir.
    mutating func alma(_ t: String, conClaudio: Bool) -> [String: String]? {
        guard !conClaudio else { return nil }
        let x = TurnoTarjeta.limpio(t)
        guard x.split(whereSeparator: { $0.isWhitespace }).count >= TurnoTarjeta.minPalabras, x != ultima else { return nil }
        ultima = x
        return ["alma": String(x.prefix(TurnoTarjeta.largoAlma)), "yo": yo]
    }
    /// Empezó otra llamada: nada de la anterior.
    mutating func empezar() { yo = ""; ultima = "" }

    static func limpio(_ t: String) -> String {
        t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}
