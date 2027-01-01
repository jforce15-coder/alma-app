import Foundation

/// La vibración del menú (Juan, 31-dic-2026: «se tiene que sentir el tic, tic, tic… vibración con el celular leve. Y al
/// seleccionarlo también»). La página del Hub la pide por el puente:
///   { accion: "tactil", que: "prepara" }           el dedo tocó la rueda: el iPhone se alista
///   { accion: "tactil", que: "muesca" }            una opción cruzó el centro: un tic suave
///   { accion: "tactil", que: "elige" }             se eligió: un golpe firme
///   { accion: "tactil", que: "ajuste", on: bool }  el ajuste de Alma (encendido de fábrica), guardado en este iPhone
/// Aquí se decide qué se siente, sin tocar el iPhone; los golpes los da Tactil.swift. Probado en Pruebas/Tactil.
enum TactilReglas {
    static let accion = "tactil"
    /// Dónde se guarda el ajuste de Alma.
    static let clave = "tactil_menu"

    enum Pedido: Equatable { case prepara, muesca, elige, ajuste(Bool) }
    enum Accion: Equatable { case nada, preparar, muesca, elige }

    static func pedido(_ d: [String: Any]) -> Pedido? {
        switch d["que"] as? String {
        case "prepara": return .prepara
        case "muesca": return .muesca
        case "elige": return .elige
        case "ajuste": return (d["on"] as? Bool).map { .ajuste($0) }
        default: return nil
        }
    }

    /// ¿Quién puede pedirla? Solo una página del Hub, la principal (nunca un marco de adentro), la que está a la vista y con la
    /// app abierta. Una página ajena del Navegador, una pestaña de atrás o un banco de prueba no hacen vibrar el iPhone.
    static func deja(host: String, principal: Bool, aLaVista: Bool, abierta: Bool) -> Bool {
        host.lowercased() == "hub.spacioam.com" && principal && aLaVista && abierta
    }

    /// Entre dos muescas, al menos esto: como mucho 24 por segundo. Más seguido se siente como un zumbido.
    static let entreMuescas: TimeInterval = 1.0 / 24
    /// Entre dos «elige»: un toque doble no golpea dos veces.
    static let entreEliges: TimeInterval = 0.15
    /// Justo después de elegir, una muesca no ensucia el golpe firme.
    static let trasElegir: TimeInterval = 0.08
    /// Muescas seguidas sin que el dedo vuelva a tocar («prepara»). Una vuelta del menú son 13: si pasa de aquí, la página se
    /// quedó pidiendo sola, y calla hasta el próximo toque.
    static let maxSeguidas = 120
    /// Sin pedidos por este tiempo, los generadores se sueltan y el iPhone descansa.
    static let descanso: TimeInterval = 2
    /// Alistar otra vez no sirve si acaba de alistarse (Apple: «prepare» repetido sin golpe termina por no hacer nada).
    static let entrePrepara: TimeInterval = 1

    /// Lleva la cuenta entre un pedido y el siguiente. `ahora` es un reloj que no salta (el del sistema desde que prendió).
    struct Ritmo {
        private var muesca = -Double.infinity, elige = -Double.infinity, prepara = -Double.infinity
        private var seguidas = 0
        init() {}

        mutating func decide(_ p: Pedido, ahora: TimeInterval, encendida: Bool) -> Accion {
            if case .ajuste = p { return .nada }
            guard encendida else { return .nada }
            switch p {
            case .prepara:
                seguidas = 0
                guard ahora - max(prepara, muesca, elige) >= TactilReglas.entrePrepara else { return .nada }
                prepara = ahora
                return .preparar
            case .muesca:
                guard ahora - muesca >= TactilReglas.entreMuescas - 1e-6, ahora - elige >= TactilReglas.trasElegir,
                      seguidas < TactilReglas.maxSeguidas else { return .nada }
                muesca = ahora; seguidas += 1
                return .muesca
            case .elige:
                guard ahora - elige >= TactilReglas.entreEliges else { return .nada }
                elige = ahora; seguidas = 0
                return .elige
            case .ajuste: return .nada
            }
        }
    }
}
