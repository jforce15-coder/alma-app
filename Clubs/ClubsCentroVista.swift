import SwiftUI

/// El centro del Grupo privado (cascarón de T1): un círculo con cuántas notas nuevas hay (ClubsCentroReglas). T2 le pone el
/// brillo y la reacción de la roca (la cuenta de RocaPulso y RocaBrillo del Núcleo común; nunca otra roca) y T4 a quien
/// habla con su nombre.
struct ClubsCentroVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    let lado: CGFloat
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        let d = lado * ClubsTema.centro
        ZStack {
            Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro)))
            Circle().stroke(t.suave.opacity(0.35), lineWidth: 1)
            Text(estado.cargando ? " " : ClubsCentroReglas.etiqueta(nuevas: estado.nuevas))
                .font(Tema.letra(TemaReglas.subtitulo))
                .foregroundStyle(t.principal)
        }
        .frame(width: d, height: d)
        .accessibilityElement(children: .combine)
    }
}
