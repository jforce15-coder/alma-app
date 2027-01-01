import Foundation

/// La cuenta de ahora frente a la regla de Health (SaludCuentaReglas): por aquí pasan todas las entradas.
enum SaludCuenta {
    /// El administrador principal con sesión, o nil (sin sesión, con una cerrada o con otra cuenta).
    // Solo en la rama de capturas: la cuenta de mentira que cambia a los 12 s.
    nonisolated(unsafe) static var falsa: String? = "uno@ejemplo.com"
    static var quien: String? { if ProcessInfo.processInfo.environment["CAPTURA"] != nil { return falsa }; return SaludCuentaReglas.quien(sesion: Llave.leer("voz_sesion"), cerrada: LoDeHoy.yo() == nil) }
    static var puede: Bool { quien != nil }

    /// Llegó otra sesión o se cerró: lo que estaba abierto de Health se cierra, y la página sabe si Health sale en el menú.
    static func cambio(desde antes: String?) {
        guard !SaludCuentaReglas.sigue(antes, quien), antes != nil || puede else { return }
        Task { @MainActor in
            if antes != nil {
                CuerpoPropioModelo.shared.cierra()
                NotificationCenter.default.post(name: .cerrarSalud, object: nil)
                EscenaSalud.shared.corta()
            }
            VozNativa.shared.avisaEstado()
        }
    }
}

extension Notification.Name {
    static let cerrarSalud = Notification.Name("alma.salud.cerrar")
}
