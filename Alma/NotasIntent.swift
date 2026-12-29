import AppIntents

/// Los dos botones de la Actividad en vivo de Alma escuchando (IslaAlma, BotonesNotas; NotasReunionReglas). iOS los corre en la
/// app, sin abrirla; en la extensión (bandera ISLA_ALMA de project.yml) solo arman el botón. «Seguir» pide el iPhone
/// desbloqueado; «Terminar», no. Ninguno sale en la app Atajos ni en Siri: así «Seguir» es siempre un toque.
struct TerminarNotasIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Terminar las notas"
    static var isDiscoverable: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ISLA_ALMA
        Conferencia.shared.poner(false)
        #endif
        return .result()
    }
}

struct SeguirNotasIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Seguir tomando notas"
    static var isDiscoverable: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ISLA_ALMA
        Conferencia.shared.seguir()
        #endif
        return .result()
    }
}
