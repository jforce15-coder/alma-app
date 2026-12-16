// La prueba de verdad de que Clubs es un Módulo (Hub Decisiones 065 y 067): «Probar Clubs» compila la carpeta Clubs/ SOLO con
// el Núcleo común y esta Ventanilla de prueba (swiftc -typecheck con el SDK del iPhone). Si Clubs usa algo de Alma o de otro
// módulo, no compila: pídelo por la Ventanilla (Clubs/ClubsVentanilla.swift) o bájalo al Núcleo común. No se corre: solo
// se compila.
import SwiftUI

final class VentanillaDePrueba: ClubsVentanilla {
    var volverA: String? { "PRUEBA" }
    func puedoSonar() -> Bool { false }
}

@MainActor
func probarModulo() -> some View {
    let v = VentanillaDePrueba()
    let vacia = ClubsVentanillaVacia()
    _ = vacia.puedoSonar()
    return ClubsVista(ventanilla: v, servidor: ClubsServidorEjemplo())
}
