import SwiftUI

/// La hoja con los Moments de una persona del grupo (cascarón de T1: todavía no se abre). T5 la llena: sus Moments vigentes
/// sin sonido, uno tras otro, mientras la nota del grupo sigue sonando (ClubsMomentsGrupoReglas).
struct ClubsMomentsGrupoVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    let persona: ClubsPersona

    var body: some View {
        EmptyView()
    }
}
