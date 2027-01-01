import Foundation

/// La cuenta de ahora frente a la regla de Health (SaludCuentaReglas): por aquí pasan todas las entradas.
enum SaludCuenta {
    /// El administrador principal con sesión, o nil (sin sesión, con una cerrada o con otra cuenta).
    static var quien: String? { SaludCuentaReglas.quien(sesion: Llave.leer("voz_sesion"), cerrada: LoDeHoy.yo() == nil) }
    static var puede: Bool { quien != nil }

    /// Llegó otra sesión o se cerró: lo que estaba abierto de Health se cierra, y la página sabe si Health sale en el menú.
    static func cambio(desde antes: String?) {
        guard !SaludCuentaReglas.sigue(antes, quien), antes != nil || puede else { return }
        Task { @MainActor in
            if antes != nil {
                NotificationCenter.default.post(name: .cerrarSalud, object: nil)
                EscenaSalud.shared.corta()
                CuerpoPropioModelo.shared.descarta(); CuerpoPropioModelo.shared.suelta()   // una figura recién traída no queda para la otra cuenta
            }
            VozNativa.shared.avisaEstado()
        }
    }
}

extension Notification.Name {
    static let cerrarSalud = Notification.Name("alma.salud.cerrar")
}
