import SwiftUI

/// Find by ALMA, la app aparte del navegador (Hub: Decisión 065 y specs/2026-12-17-alma-navegador; las reglas: FindReglas).
/// Juan eligió «A · Funcionalidad primero» (20-dic-2026): gratis, sin anuncios, y se mide el uso desde el día uno.
///   · Nada de Alma: sin sesión, sin llaves, sin roles, sin datos del negocio, sin Los 4, sin voz ni llamada.
///   · Navegador por defecto: el permiso de Apple (com.apple.developer.web-browser) y los enlaces http/https entrantes se
///     prenden en su robot (find-by-alma.yml) con la variable FIND_NAVEGADOR_POR_DEFECTO, cuando Apple lo dé. Mientras,
///     la app ya sabe recibirlos (onOpenURL → FindReglas.entrante).
@main
struct FindApp: App {
    @StateObject private var nav = FindNavegador()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            FindVista()
                .environmentObject(nav)
                .onOpenURL { nav.abrirEntrante($0) }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { a in
                    if let u = a.webpageURL { nav.abrirEntrante(u) }
                }
        }
        .onChange(of: fase) { _, nueva in
            if nueva == .active { nav.alActivar() }
        }
    }
}
