import Foundation

/// La cuenta de ahora frente a la regla de Health (SaludCuentaReglas): por aquí pasan todas las entradas.
enum SaludCuenta {
    /// El administrador principal con sesión, o nil (sin sesión, con una cerrada o vencida, o con otra cuenta).
    static var quien: String? { SaludCuentaReglas.quien(sesion: Llave.leer("voz_sesion"), cerrada: LoDeHoy.yo() == nil) }
    static var puede: Bool { quien != nil }

    /// Llegó otra sesión o se cerró: lo que estaba abierto de Health se cierra, y la página sabe si Health sale en el menú.
    static func cambio(desde antes: String?) {
        guard !SaludCuentaReglas.sigue(antes, quien) else { return }
        let avisa = antes != nil || puede
        Task { @MainActor in
            // También con `antes` en nil: la sesión pudo vencer con Health abierto.
            CuerpoPropioModelo.shared.cierra()
            AnilloAlma.shared.cambioLaCuenta()
            NotificationCenter.default.post(name: .cerrarSalud, object: nil)
            EscenaSalud.shared.corta()
            if avisa { VozNativa.shared.avisaEstado() }
        }
    }
}

extension Notification.Name {
    static let cerrarSalud = Notification.Name("alma.salud.cerrar")
}
