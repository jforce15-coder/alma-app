import Foundation

/// El latido del socket (guardia 10-dic-2026, conv_7301m9g1vbtzefeabgy3rzgbnwrp cerrada con 1002 y
/// conv_9001m9g28p7dfne8m1htn8pcgtth con 1006 tras skip_turn): si la app lleva `cada` s sin mandarle audio a ElevenLabs
/// (micrófono en mudo o pausa, solo texto, iOS con el audio, motor reabriéndose), manda un trocito de silencio para que no
/// cierre la conversación con «No user message received for a long period of time». Lógica pura.
enum LatidoSocketReglas {
    static let cada: TimeInterval = 2
    static let trozoMs = 200

    static func latir(ahora: Date, ultimoEnvio: Date, hablando: Bool, fichaMandada: Bool) -> Bool {
        hablando && fichaMandada && ahora.timeIntervalSince(ultimoEnvio) >= cada
    }

    /// PCM 16 kHz, 16 bits, mono (el formatoEntrada de VozNativa): ceros.
    static func silencio(ms: Int = trozoMs) -> Data { Data(count: 16000 * max(20, ms) / 1000 * 2) }

    /// Lo que se suma a la nota de un cierre: si el micrófono llevaba rato sin mandar audio.
    static func nota(ultimoEnvio: Date, ahora: Date) -> String {
        if ultimoEnvio == .distantPast { return " · la app no había mandado audio" }
        let h = ahora.timeIntervalSince(ultimoEnvio)
        return h >= cada ? String(format: " · la app llevaba %.0f s sin mandar audio", h) : ""
    }
}
