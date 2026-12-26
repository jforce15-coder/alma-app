import UIKit

/// La Ventanilla entre Alma y el módulo Alma Control (Hub Decisión 065). Va compilada en los dos lados: Alma pide iOS 17 y el
/// módulo iOS 27, así que Alma no lo enlaza; lo carga al abrirlo (Alma/MandoEnAlma.swift) y se hablan con estos dos protocolos.
@MainActor @objc(MandoVentanilla) protocol MandoVentanilla: NSObjectProtocol {
    /// Cada paso, para la isla. Si `espera`, falta el sí de la persona. → true si la isla ya lo dice (y no hace falta notificación).
    @objc func mandoDice(_ paso: String, hechos: Int, espera: Bool) -> Bool
    /// Terminó o paró: la isla se quita.
    @objc func mandoTermina()
    /// La persona cerró la pantalla.
    @objc func mandoCierra()
}

/// Lo que Alma le pide al módulo.
@MainActor @objc(MandoFuncion) protocol MandoFuncion: NSObjectProtocol {
    @objc func pantalla(_ ventanilla: any MandoVentanilla) -> UIViewController
    @objc func parar()
}
