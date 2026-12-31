import Foundation
import LocalAuthentication

/// Antes de tomar o de borrar el 3D de antes, que no tiene dueño (EscaneoDuenoReglas): Face ID o, si no está o no pasa, el código
/// del aparato. iOS hace la pregunta; aquí solo llega sí o no.
enum EscaneoEresTu {
    enum Respuesta { case si, no, sinCodigo }

    @MainActor static func confirma(_ motivo: String) async -> Respuesta {
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .sinCodigo }
        return (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo)) == true ? .si : .no
    }
}
