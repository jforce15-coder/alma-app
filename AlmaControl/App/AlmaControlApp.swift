#if canImport(CellUseRuntime)
import SwiftUI

@main struct AlmaControlApp: App {
    @State private var motor = MandoMotor()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            MandoVista(motor: motor)
                #if targetEnvironment(simulator)
                .task { motor.escena(ProcessInfo.processInfo.environment["ALMA_CONTROL_ESCENA"] ?? "") }
                #endif
        }
        .onChange(of: fase) { _, nueva in if nueva == .active { motor.volvioAlFrente() } }
    }
}
#endif
