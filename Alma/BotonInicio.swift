import SwiftUI

/// El botón Inicio (Juan, 24-dic-2026: «deberíamos tener siempre un botón para regresar a la pantalla de inicio», el mismo en
/// todas las páginas y en la misma posición). Uno solo para toda la app: la casita, del lado izquierdo. En el navegador, la
/// primera de la barra de abajo, también con la barra encogida; en una página propia, arriba a la izquierda, donde las del
/// Hub ponen la suya.
struct BotonInicio: View {
    static let simbolo = "house", nombre = "Inicio de Alma"
    /// Encima de una página: lleva su fondo para verse sobre cualquier color.
    var flota = false
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Image(systemName: Self.simbolo)
                .font(.system(size: flota ? 15 : 18, weight: .medium))
                .foregroundStyle(flota ? Color.white : Color.almaTinta)
                .frame(width: flota ? 36 : 44, height: flota ? 36 : 44)
                .background { if flota { Circle().fill(Color.black.opacity(0.45)) } }
                .overlay { if flota { Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5) } }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.nombre)
    }
}
