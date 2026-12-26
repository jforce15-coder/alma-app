import CoreGraphics
import Foundation
import Vision

/// Los ojos: leen los textos de una foto de la pantalla, dentro del teléfono (Vision de Apple) y sin guardarla.
enum MandoOjos {
    static func leer(_ foto: CGImage) throws -> MandoPantalla {
        let pedido = VNRecognizeTextRequest()
        pedido.recognitionLevel = .accurate
        pedido.recognitionLanguages = ["es-ES", "en-US"]
        pedido.usesLanguageCorrection = false
        pedido.minimumTextHeight = 0.008
        try VNImageRequestHandler(cgImage: foto).perform([pedido])
        // Sin umbral de confianza: un texto dudoso también cuenta para reconocer una pantalla privada.
        return MandoPantalla(textos: (pedido.results ?? []).compactMap { r in
            guard let t = r.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            let c = r.boundingBox  // Vision mide desde abajo.
            return MandoTexto(texto: t, x: c.minX, y: 1 - c.maxY, ancho: c.width, alto: c.height)
        })
    }
}
