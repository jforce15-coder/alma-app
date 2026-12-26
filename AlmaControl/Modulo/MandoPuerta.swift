#if canImport(CellUseRuntime)
import SwiftUI
import UIKit

/// Por aquí entra Alma (Alma/MandoEnAlma.swift la busca por su nombre después de cargar el módulo).
@MainActor @objc(MandoPuerta) public final class MandoPuerta: NSObject, MandoFuncion {
    private lazy var motor = MandoMotor()

    @objc func pantalla(_ ventanilla: any MandoVentanilla) -> UIViewController {
        motor.ventanilla = ventanilla
        #if targetEnvironment(simulator)
        motor.escena(ProcessInfo.processInfo.environment["ALMA_CONTROL_ESCENA"] ?? "")
        #endif
        return UIHostingController(rootView: MandoVista(motor: motor))
    }

    @objc func parar() { motor.parar() }
}
#endif
