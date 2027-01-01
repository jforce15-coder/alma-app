import UIKit

/// La vibración del menú: los golpes que decide TactilReglas. Los dos generadores se guardan y se vuelven a alistar después de
/// cada golpe (así el siguiente llega sin retraso) y se sueltan solos tras TactilReglas.descanso sin pedidos.
///   · Los da UIFeedbackGenerator: la app avisa y iOS decide si vibra (según Apple, solo con la vibración del sistema encendida,
///     la app al frente y un aparato que pueda). Por eso no se pregunta el aparato, y aquí no van CHHapticEngine ni AudioServices.
///   · No toca la sesión de audio. Con el micrófono abierto (una llamada, la escucha del inicio) iOS calla las vibraciones de
///     fábrica, y así se queda: permitirlas cambia la sesión que comparte toda la app.
/// Todo en el hilo principal, donde llega el puente.
final class Tactil {
    static let shared = Tactil()
    private var ritmo = TactilReglas.Ritmo()
    private var suave: UISelectionFeedbackGenerator?
    private var firme: UIImpactFeedbackGenerator?
    private var descansa: DispatchWorkItem?

    /// El ajuste de Alma: encendido de fábrica.
    var encendida: Bool { UserDefaults.standard.object(forKey: TactilReglas.clave) as? Bool ?? true }

    func recibir(_ p: TactilReglas.Pedido) {
        if case .ajuste(let on) = p { UserDefaults.standard.set(on, forKey: TactilReglas.clave); if !on { soltar() }; return }
        switch ritmo.decide(p, ahora: ProcessInfo.processInfo.systemUptime, encendida: encendida) {
        case .nada: return
        case .preparar: alistar()
        case .muesca:
            alistar(golpe: false)
            suave?.selectionChanged(); suave?.prepare()
        case .elige:
            alistar(golpe: false)
            firme?.impactOccurred(intensity: 0.8)
        }
        descansarLuego()
    }

    /// Crea los generadores la primera vez. `golpe: false`: ya viene el golpe, alistarlos en ese instante no ayuda.
    private func alistar(golpe: Bool = true) {
        if suave == nil { suave = UISelectionFeedbackGenerator() }
        if firme == nil { firme = UIImpactFeedbackGenerator(style: .rigid) }
        if golpe { suave?.prepare(); firme?.prepare() }
    }

    private func descansarLuego() {
        descansa?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.soltar() }
        descansa = w
        DispatchQueue.main.asyncAfter(deadline: .now() + TactilReglas.descanso, execute: w)
    }

    private func soltar() { descansa?.cancel(); descansa = nil; suave = nil; firme = nil }
}
