import ActivityKit
import AppIntents
import Foundation

/// El intent de los controles de Alma en el Centro de control (ControlesReglas.swift). Va en la app y en la extensión
/// IslaAlma (project.yml): Apple pide que un intent que abre la app esté en los dos lados. La extensión solo lo usa para
/// armar el botón; al tocarlo, iOS abre la app (openAppWhenRun) y lo corre ahí, donde ControlesAbre hace lo de su ficha.
/// En la extensión (bandera ISLA_ALMA de project.yml) no se toca nada de la app.
/// No sale en la app Atajos (isDiscoverable = false): para Siri y Atajos ya están los de AtajosDeAlma (IntentsAlma.swift).
struct ControlAlmaIntent: AppIntent {
    static var title: LocalizedStringResource = "Control de Alma"
    static var description = IntentDescription("Abre Alma en lo que pide el control del Centro de control.")
    static var openAppWhenRun: Bool = true
    static var isDiscoverable: Bool = false

    @Parameter(title: "Control")
    var id: String?

    init() {}
    init(_ c: ControlesReglas.Control) { id = c.rawValue }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ISLA_ALMA
        ControlesAbre.pedir(id: id)
        #endif
        return .result()
    }
}

/// «Parar» en la isla y en la pantalla bloqueada mientras Alma usa el iPhone por ti (Alma/MandoEnAlma.swift). iOS lo corre en
/// la app sin abrirla (LiveActivityIntent), aunque el teléfono esté bloqueado: parar nunca pide permiso.
struct MandoPararIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Parar a Alma"
    static var isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ISLA_ALMA
        MandoEnAlma.shared.parar()
        #endif
        return .result()
    }
}
