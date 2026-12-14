import Foundation

/// La Cámara de Alma desde la pantalla de inicio del iPhone (Juan, 14-dic-2026: «Tenemos que tenerla ya disponible en el
/// iPhone en la pantalla de inicio»). Dos caminos sin extensión nueva, y los dos llegan al mismo lugar que alma://camara:
///   · La **acción rápida**: dejar apretado el ícono de Alma → «Cámara» (UIApplicationShortcutItems en project.yml; la
///     escena la recibe en AccionRapida.swift).
///   · El **atajo de la app** «Abrir la Cámara de Alma» (IntentsAlma.swift, AbrirCamaraAlma): sale en Siri («Cámara de
///     Alma»), en la app Atajos (de ahí se pone como ícono propio en la pantalla de inicio) y en el Botón de Acción.
/// El **Modo Alice desde el botón de Acción** (Juan, 14-dic-2026: «cuando lo apachemos se activa el modo Alice»): el atajo
/// de la app «Modo Alice» (IntentsAlma.swift, ModoAliceAlma) se elige en Ajustes › Botón de Acción › Atajo, y también sale
/// en Siri («Traduce con Alma»). Abre lo mismo que alma://alice: la pantalla del Modo Alice, que lo enciende al aparecer.
/// Aquí se decide qué abre cada acción rápida y cuándo se abre (con la app recién abierta, se espera a que esté lista).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/AccionRapida (testflight.yml, «Probar las entradas rápidas (Cámara y Modo Alice)»).
enum AccionRapidaReglas {
    /// Lo que se abre desde fuera de la app. El valor es el mismo host de su enlace (alma://camara).
    enum Destino: String, Equatable, CaseIterable {
        case camara
        /// El Modo Alice (la traducción en vivo al oído): se abre su pantalla y se enciende (alma://alice).
        case alice
    }

    /// El tipo de la acción rápida «Cámara» (UIApplicationShortcutItemType en project.yml; hay un check que los compara).
    static let tipoCamara = "com.spacioam.alma.camara"

    /// Con la app recién abierta, la pantalla de inicio necesita este tiempo (segundos desde que se conectó la ventana)
    /// para poder poner la Cámara (o el Modo Alice) encima.
    static let listaTras: Double = 1.0

    /// Qué abre una acción rápida, o nil si no es de Alma (o es de una versión vieja): nil = no se hace nada.
    static func destino(tipo: String) -> Destino? {
        switch tipo.trimmingCharacters(in: .whitespacesAndNewlines) {
        case tipoCamara: return .camara
        default: return nil
        }
    }

    /// El enlace que hace lo mismo (el de .onOpenURL en AlmaApp.swift).
    static func enlace(_ d: Destino) -> String { "alma://" + d.rawValue }

    /// Cuándo se abre: con la app aún sin estar a la vista (o sin ventana), se espera a que lo esté; a la vista, en cuántos
    /// segundos (0 si la ventana ya lleva su tiempo; si se acaba de conectar, lo que le falta para estar lista).
    enum Momento: Equatable {
        case alActivarse
        case en(Double)
    }

    static func momento(activa: Bool, segundosDesdeVentana: Double?) -> Momento {
        guard activa, let t = segundosDesdeVentana, t >= 0 else { return .alActivarse }
        return .en(max(0, listaTras - t))
    }

    /// Al ponerse a la vista con algo pendiente: sin saber cuándo se conectó la ventana, se espera el tiempo completo.
    static func esperaAlActivarse(segundosDesdeVentana: Double?) -> Double {
        guard let t = segundosDesdeVentana, t >= 0 else { return listaTras }
        return max(0, listaTras - t)
    }
}
