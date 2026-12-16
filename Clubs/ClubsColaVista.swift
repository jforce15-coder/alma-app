import SwiftUI

/// Resumen y Últimas 10, arriba del Grupo privado (cascarón de T1: todavía no muestra nada). T4 pone «Últimas 10» y la
/// cola (ClubsColaReglas); el Resumen del grupo con el ejemplo y, en la fase 2, con Alma (T10).
struct ClubsColaVista: View {
    @ObservedObject var estado: ClubsGrupoEstado

    var body: some View {
        EmptyView()
    }
}
