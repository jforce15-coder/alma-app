import SwiftUI

/// Lo de adentro de cada signo vital de la portada: su nombre, su cifra y su hora; o qué falta. El toque y la frase de VoiceOver
/// los pone la portada (SaludVista).
struct SignoVitalDentro: View {
    let s: SignosVitalesReglas.Signo
    /// Latidos por minuto medidos hace poco: con ellos late el punto del pulso. Sin ellos queda quieto.
    var latido: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                if s.dato == .ritmo { PuntoLatido(porMinuto: latido).id(latido.map { Int($0.rounded()) }) }
                Text(s.nombre).font(Tipo.sans(12, .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Tinta.suave)
            switch s.estado {
            case .cifra(let valor, let unidad, let cuando):
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(valor).font(Tipo.serif(30, .medium)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                    if !unidad.isEmpty { Text(unidad).font(Tipo.sans(12)).foregroundStyle(Tinta.suave).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Text(cuando).font(Tipo.sans(11)).foregroundStyle(Tinta.suave).lineLimit(1).minimumScaleFactor(0.7)
            case .falta(let texto, let accion):
                Spacer(minLength: 2)
                (Text(texto) + (accion == .nada ? Text("") : Text(" ") + Text(Image(systemName: "chevron.right")).font(.system(size: 9, weight: .semibold))))
                    .font(Tipo.sans(13, .medium)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
        }
    }
}

/// El punto del pulso: late al ritmo medido. Quieto sin una lectura de ahora o con «Reducir movimiento».
private struct PuntoLatido: View {
    let porMinuto: Double?
    @State private var grande = false
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        Circle().fill(Tinta.peach).frame(width: 6, height: 6).scaleEffect(grande ? 1.5 : 1)
            .onAppear {
                guard let n = porMinuto, n > 0, !quieto else { return }
                withAnimation(.easeInOut(duration: 30 / n).repeatForever(autoreverses: true)) { grande = true }
            }
            .accessibilityHidden(true)
    }
}
