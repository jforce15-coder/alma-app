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
/// **Grabar un Moment** (Camino › Capture a moment, Juan 22-dic-2026: «un atajo para grabar un Moment al instante»): la
/// acción rápida del ícono «Grabar un Moment» y el atajo de la app GrabarMomentAlma (Siri, Atajos, Botón de Acción) abren la
/// Cámara en Moments y graban como un toque: 5 s solos con el conteo. Es lo mismo que alma://camara?tipo=moments&grabar=1.
/// El control «Moment» del Centro de control queda igual: abre lista para grabar, sin grabar sola.
/// Aquí se decide qué abre cada acción rápida y cuándo se abre (con la app recién abierta, se espera a que esté lista).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/AccionRapida (testflight.yml, «Probar las entradas rápidas (Cámara, Moment y Modo Alice)»).
enum AccionRapidaReglas {
    /// Lo que se abre desde fuera de la app. El valor es el mismo host de su enlace (alma://camara).
    enum Destino: String, Equatable, CaseIterable {
        case camara
        /// El Modo Alice (la traducción en vivo al oído): se abre su pantalla y se enciende (alma://alice).
        case alice
        /// Grabar un Moment al instante: la Cámara en Moments, que graba sola como un toque (alma://camara?tipo=moments&grabar=1).
        case moment
    }

    /// El tipo de la acción rápida «Cámara» (UIApplicationShortcutItemType en project.yml; hay un check que los compara).
    static let tipoCamara = "com.spacioam.alma.camara"
    /// El tipo de la acción rápida «Grabar un Moment» (también en project.yml; el mismo check).
    static let tipoMoment = "com.spacioam.alma.moment"

    /// Hasta cuántos segundos después del pedido la Cámara graba sola. Si tarda más en quedar lista (el permiso de la cámara,
    /// una app lenta), no graba sola: queda lista para grabar, como el control «Moment». Así nunca graba a destiempo.
    static let grabarHasta: Double = 8

    /// Si la Cámara todavía graba sola, `segundosDesdePedido` después del pedido (nil o un reloj raro: no).
    static func grabarAun(segundosDesdePedido s: Double?) -> Bool {
        guard let s else { return false }
        return s >= 0 && s <= grabarHasta
    }

    /// Si el enlace pide grabar al abrir: alma://camara con grabar=1, si o true (sin importar mayúsculas).
    static func pideGrabar(_ u: URL) -> Bool {
        guard u.host?.lowercased() == "camara",
              let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems else { return false }
        return items.contains { $0.name.lowercased() == "grabar" && ["1", "si", "sí", "true"].contains(($0.value ?? "").lowercased()) }
    }

    /// Con la app recién abierta, la pantalla de inicio necesita este tiempo (segundos desde que se conectó la ventana)
    /// para poder poner la Cámara (o el Modo Alice) encima.
    static let listaTras: Double = 1.0

    /// Qué abre una acción rápida, o nil si no es de Alma (o es de una versión vieja): nil = no se hace nada.
    static func destino(tipo: String) -> Destino? {
        switch tipo.trimmingCharacters(in: .whitespacesAndNewlines) {
        case tipoCamara: return .camara
        case tipoMoment: return .moment
        default: return nil
        }
    }

    /// El enlace que hace lo mismo (el de .onOpenURL en AlmaApp.swift). Grabar un Moment no tiene host propio: es la Cámara
    /// en Moments con grabar=1.
    static func enlace(_ d: Destino) -> String {
        switch d {
        case .moment: return "alma://camara?tipo=moments&grabar=1"
        default: return "alma://" + d.rawValue
        }
    }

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
