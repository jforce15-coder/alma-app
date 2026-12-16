import Foundation

/// LO QUE DICES EN UNA NOTA, ESCRITO EN TU TELÉFONO (Clubs T3; supuesto S10 del spec: la nota viaja con su texto). Lógica pura,
/// sin iOS: se prueba sola en Pruebas/ClubsTranscribir («Probar Clubs»). La usa ClubsGrabador.swift, que escucha la voz mientras
/// grabas (SFSpeechAudioBufferRecognitionRequest con requiresOnDeviceRecognition = true).
///   · Solo en el teléfono: si el teléfono no sabe transcribir sin internet, o no hay permiso, la nota va sin texto. La voz
///     nunca se manda a un servidor para escribirla.
///   · En español de México, como el resto de la app (la Cámara de Alma, Claudio).
///   · Al soltar, espera un momento el texto final; si no llega, se queda con lo último que entendió.
enum ClubsTranscribirReglas {
    /// El idioma de la transcripción.
    static let idioma = "es-MX"
    /// Cuánto espera el texto final al soltar (segundos).
    static let esperaFinal: Double = 1.5
    /// Lo más largo de un texto transcrito (30 s de voz, unas 80 palabras, caben de sobra).
    static let largo = 1000

    /// ¿Se transcribe? Solo con permiso y si el teléfono puede hacerlo sin internet.
    static func transcribe(permiso: Bool, enElTelefono: Bool) -> Bool { permiso && enElTelefono }

    /// El texto como se guarda: sin espacios de más, con la primera letra en mayúscula y sin pasar del largo.
    static func limpiar(_ s: String) -> String {
        let limpio = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard let primera = limpio.first else { return "" }
        let r = String(primera).uppercased() + limpio.dropFirst()
        return String(r.prefix(largo))
    }

    /// Entre el texto final y el último parcial, el que vale: el final si llegó y dice algo; si no, el parcial.
    static func elegir(definitivo: String?, parcial: String) -> String {
        if let f = definitivo, !limpiar(f).isEmpty { return limpiar(f) }
        return limpiar(parcial)
    }
}
