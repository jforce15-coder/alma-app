import Foundation
import GameController

/// El teclado físico del iPad (el Magic Keyboard, el Smart Keyboard o uno por Bluetooth): la página del inicio lo usa para el
/// Modo tableta o el Modo escritorio (TecladoReglas.swift). Se mira al abrir y con los avisos de GameController al conectar
/// y desconectar; cada cambio sale como Teclado.cambio (el Puente se lo cuenta a la página).
final class Teclado {
    static let shared = Teclado()
    static let cambio = Notification.Name("alma.teclado.cambio")
    private(set) var conectado: Bool

    private init() {
        conectado = TecladoReglas.conectado(.alAbrir, hayTeclado: GCKeyboard.coalesced != nil)
        let nc = NotificationCenter.default
        nc.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.poner(TecladoReglas.conectado(.conecto, hayTeclado: true))
        }
        nc.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.poner(TecladoReglas.conectado(.desconecto, hayTeclado: GCKeyboard.coalesced != nil))
        }
    }

    private func poner(_ ahora: Bool) {
        guard TecladoReglas.avisar(antes: conectado, ahora: ahora) else { return }
        conectado = ahora
        NotificationCenter.default.post(name: Teclado.cambio, object: ahora)
    }
}
