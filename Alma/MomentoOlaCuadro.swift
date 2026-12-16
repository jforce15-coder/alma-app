import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO

/// El cuadro de la cámara para los colores de la **ola de partículas** del Moment (MomentoOla.metal, MomentoEfectos). Juan,
/// 16-dic-2026: «como si partimos la imagen en partículas… copiar los colores de la imagen». La vista previa de la cámara es una
/// capa de UIKit que SwiftUI no puede leer: por eso CamaraEnVivo le pasa aquí, desde su salida de cuadros, uno cada
/// 1/`MomentoEfectosReglas.Ola.cuadrosPorSegundo` s, y SOLO mientras hay efecto (MomentoEfectosReglas.Ola.tocaCuadro).
///   · El cuadro se gira como la vista previa (el mismo ángulo de MomentsConsejoReglas.orientacion), se achica (lado largo
///     de `lado` píxeles) y se guarda solo el último, en memoria. Nunca se escribe ni sale del teléfono, y no toca la grabación.
///   · Se toma en la cola de los cuadros y se lee en el hilo principal: un candado.
final class CuadroOla: @unchecked Sendable {
    typealias O = MomentoEfectosReglas.Ola
    /// El lado largo del cuadro achicado (sobra para partículas de 2,5 puntos en el teléfono).
    static let lado = 360.0

    private let candado = NSLock()
    private var activo = false
    private var ultimo: Double?
    private var angulo = 90.0
    private var imagen: CGImage?
    private lazy var contexto = CIContext(options: [.cacheIntermediates: false])

    /// Al empezar y al terminar el efecto (hilo principal). Apagado, se suelta el cuadro.
    func encender(_ si: Bool) {
        candado.lock()
        activo = si
        ultimo = nil
        if !si { imagen = nil }
        candado.unlock()
    }

    /// El ángulo de la vista previa (grados), cuando gira el teléfono.
    func girar(_ a: Double) {
        candado.lock()
        angulo = a
        candado.unlock()
    }

    /// ¿Toca tomar otro cuadro? (en la cola de los cuadros).
    func toca(_ ahora: Double) -> Bool {
        candado.lock()
        defer { candado.unlock() }
        guard O.tocaCuadro(ahora: ahora, ultimo: ultimo, activo: activo) else { return false }
        ultimo = ahora
        return true
    }

    /// Toma el cuadro: girado como la vista previa y achicado (en la cola de los cuadros).
    func tomar(_ pb: CVPixelBuffer) {
        candado.lock()
        let a = angulo
        candado.unlock()
        let orientacion = CGImagePropertyOrientation(rawValue: MomentsConsejoReglas.orientacion(a)) ?? .right
        var ci = CIImage(cvPixelBuffer: pb).oriented(orientacion)
        let largo = max(ci.extent.width, ci.extent.height)
        guard largo > 0 else { return }
        let k = min(1, Self.lado / largo)
        ci = ci.transformed(by: CGAffineTransform(scaleX: k, y: k))
        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        guard let cg = contexto.createCGImage(ci, from: ci.extent) else { return }
        candado.lock()
        if activo { imagen = cg }
        candado.unlock()
    }

    /// El último cuadro (hilo principal); nil sin efecto o si la cámara no da cuadros.
    func actual() -> CGImage? {
        candado.lock()
        defer { candado.unlock() }
        return imagen
    }
}
