import SwiftUI

/// La tarjeta de la Reunión del grupo (cascarón de T1: todavía no muestra nada). T6 pone el día, la hora y el lugar con
/// «Guíame con el Mapa» (la Ventanilla: guiar(lugar:)) y «Agregar a mi calendario»; sale según ClubsReunionReglas.sale.
struct ClubsReunionVista: View {
    @ObservedObject var estado: ClubsGrupoEstado

    var body: some View {
        EmptyView()
    }
}
