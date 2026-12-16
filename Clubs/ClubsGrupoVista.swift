import SwiftUI

/// LA PANTALLA DEL GRUPO PRIVADO (banco v2 que Juan aprobó; Hub Decisión 067). De arriba abajo: la cabecera (‹ CLUBS, el
/// nombre y «Ejemplo»), Resumen y Últimas 10 (ClubsColaVista, T4), la escena con las tres órbitas (ClubsOrbitasVista, T2) y el
/// centro (ClubsCentroVista, T2 y T4), la Reunión del grupo (ClubsReunionVista, T6) y el botón de grabar (ClubsGrabarVista,
/// T3; mientras grabas, ClubsGrabarEncima pone tu cámara sobre el centro). Los Moments de una persona salen en una hoja
/// sólida encima del grupo y DENTRO de él (ClubsHojaMoments, T5; nunca una .sheet, que sería otra presentación fuera de la
/// Capa privada), y la nota que suena sigue sonando. La escena (ClubsEscena, T2) lleva el único bucle de animación de Clubs;
/// en el grupo de ejemplo, «Simular» arriba a la derecha (ClubsSimular). Todo va dentro de la Capa privada (ClubsPrivado,
/// T12): capturas y grabaciones salen en negro, se tapa al grabar la pantalla y en el selector de apps, y una captura deja su
/// línea en las historias (ClubsLineaCaptura). La hoja de Moments trae su propia ClubsPrivado, y la Carpeta del grupo
/// (ClubsHojaCarpeta, T18: el botón Carpeta al lado de la Cámara o el abanico detrás de una persona) también.
struct ClubsGrupoVista: View {
    @StateObject private var estado: ClubsGrupoEstado
    @Environment(\.dismiss) private var volver
    @Environment(\.colorScheme) private var esquema

    init(grupo: ClubsGrupo, servidor: ClubsServidor, ventanilla: ClubsVentanilla) {
        _estado = StateObject(wrappedValue: ClubsGrupoEstado(grupo: grupo, servidor: servidor, ventanilla: ventanilla))
    }

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        ClubsPrivado(alCapturar: { [estado] in estado.capturaron() }) {
            VStack(spacing: 0) {
                ClubsCabecera(volver: "CLUBS", titulo: estado.grupo.nombre, etiqueta: estado.grupo.esEjemplo ? "Ejemplo" : nil,
                              detalle: "Grupo privado · \(estado.grupo.personas.count) personas", tintas: t) { volver() }
                    .overlay(alignment: .topTrailing) { ClubsSimular(estado: estado).padding(.top, 10).padding(.trailing, 20) }
                ClubsColaVista(estado: estado)
                ClubsEscena(estado: estado, mov: estado.movimiento)
                    .overlay { ClubsGrabarEncima(control: estado.grabar, yo: estado.grupo.yo) }
                ClubsReunionVista(estado: estado)
                ClubsGrabarVista(estado: estado)
                if let c = estado.capturas.last {
                    ClubsLineaCaptura(captura: c, grupo: estado.grupo, tintas: t)
                }
                if let a = estado.aviso {
                    Text(a)
                        .font(Tema.letra(TemaReglas.nota))
                        .foregroundStyle(t.suave)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                }
            }
        }
        .background(Tema.color(fondo).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .overlay { ClubsHojaMoments(estado: estado) }
        .overlay { ClubsHojaCarpeta(estado: estado) }
        .task { await estado.cargar() }
    }
}
