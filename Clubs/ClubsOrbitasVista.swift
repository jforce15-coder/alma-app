import SwiftUI

/// Las tres órbitas del Grupo privado (cascarón de T1): sus tres anillos vacíos. T2 pone a cada persona en su lugar
/// (ClubsOrbitasReglas) y la hace viajar con resortes cuando habla.
struct ClubsOrbitasVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    let lado: CGFloat
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let t = Tema.tintas(sobre: ClubsTema.fondo(esquema == .dark))
        ZStack {
            ForEach(ClubsTema.orbitas, id: \.self) { r in
                Circle()
                    .stroke(t.suave.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
                    .frame(width: lado * r * 2, height: lado * r * 2)
            }
        }
        .accessibilityHidden(true)
    }
}
