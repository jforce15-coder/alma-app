// Sonidos de Alma: cuándo suena cada uno y cuándo calla (lógica pura, solo Foundation).
// Hub specs/2026-12-18-sonidos-de-alma (Juan, 18-dic-2026; familia C · Madera tibia, elegida en su banco).
// Decisión 154 del Hub (Sonidos de Alma: una puerta, sistema en la app, callan en llamada).
// Los WAV viven en Alma/Recursos/Sonidos y los genera tools/sonidos-de-alma.py del Hub (--app); no se editan a mano.
// La puerta es VozNativa.sonar: inicio y fin suenan como siempre (dentro del audio de la llamada); los de barra suenan como
// sonido del sistema (respetan el modo silencio y no tocan la sesión de audio) y pasan por decidir().
import Foundation

enum SonidosReglas {
    /// Los nueve momentos del mapa. Lo que no está aquí no suena.
    enum Momento: String, CaseIterable {
        case inicio = "alma-inicio", fin = "alma-fin"
        case islaAbre = "alma-isla-abre", islaCierra = "alma-isla-cierra"
        case arribaCrece = "alma-arriba-crece", arribaEncoge = "alma-arriba-encoge"
        case abajoAbre = "alma-abajo-abre", abajoCierra = "alma-abajo-cierra"
        case clave = "alma-clave"
        /// Los de la isla, las barras y el botón clave (todos menos la campana de la llamada).
        var esBarra: Bool { self != .inicio && self != .fin }
    }

    /// Lo que pasa en la app cuando alguien pide un sonido.
    struct Estado: Equatable {
        var enLlamada: Bool
        var conferencia: Bool
        var soloTexto: Bool
        init(enLlamada: Bool = false, conferencia: Bool = false, soloTexto: Bool = false) {
            self.enLlamada = enLlamada; self.conferencia = conferencia; self.soloTexto = soloTexto
        }
    }

    enum Decision: Equatable { case suena, calla(String) }

    /// El mismo sonido no se repite antes de esto (como hoy VozNativa.sonido).
    static let mismo: TimeInterval = 2.5
    /// Dos de barra nunca encimados.
    static let entreBarras: TimeInterval = 0.25
    /// Uno de barra calla si la campana de la llamada sonó hace menos de esto.
    static let trasLlamada: TimeInterval = 0.8
    /// Un sonido de barra dura menos que esto (R-02 del spec; lo cuida «Probar Sonidos de Alma»).
    static let duracionMaxBarra: TimeInterval = 0.30

    static func decidir(_ m: Momento, ahora: Date, ultimo: [Momento: Date], estado: Estado) -> Decision {
        if let t = ultimo[m], ahora.timeIntervalSince(t) < mismo { return .calla("repetido") }
        guard m.esBarra else { return .suena }   // inicio y fin: solo la regla de 2,5 s, como hoy
        // Decisión 154 (Sonidos de Alma): en conferencia, en solo texto y en llamada viva los de barra callan.
        if estado.conferencia { return .calla("conferencia") }
        if estado.soloTexto { return .calla("solo texto") }
        if estado.enLlamada { return .calla("llamada") }
        for (o, t) in ultimo where o != m {
            let d = ahora.timeIntervalSince(t)
            guard d >= 0 else { continue }
            if o.esBarra, d < entreBarras { return .calla("encimado") }
            if !o.esBarra, d < trasLlamada { return .calla("campana") }
        }
        return .suena
    }

    /// El momento de un nombre («alma-isla-abre» o «isla-abre»); nil si no es uno de los nueve.
    static func momento(_ nombre: String) -> Momento? {
        let n = nombre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return Momento(rawValue: n) ?? Momento(rawValue: "alma-" + n)
    }
}
