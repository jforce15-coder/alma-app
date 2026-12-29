import SwiftUI

/// Pedazos, la app aparte que mide el modelo grande por pedazos en el iPhone, el iPad y la computadora (Juan, 27-dic-2026:
/// «Sí, constrúyela»; las reglas: PedazosReglas). Es solo una herramienta de medir: nada de Alma adentro (sin sesión, sin
/// llaves, sin red, sin datos del negocio). Del Núcleo común usa el tema y la roca. En la computadora corre como app de iPad
/// en una Mac con chip de Apple.
@main
struct PedazosApp: App {
    @StateObject private var estado = PedazosEstado()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            PedazosVista().environmentObject(estado)
        }
        .onChange(of: fase) { _, nueva in
            switch nueva {
            case .active: estado.revisar()
            case .background: estado.alIrseAtras()
            default: break
            }
        }
    }
}
