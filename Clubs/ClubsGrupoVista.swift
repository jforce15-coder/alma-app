import SwiftUI

/// LA PANTALLA DEL GRUPO PRIVADO (banco v2 que Juan aprobó; Hub Decisión 067). De arriba abajo: la cabecera (‹ CLUBS, el
/// nombre y «Ejemplo»), Resumen y Últimas 10 (ClubsColaVista, T4), la escena con las tres órbitas (ClubsOrbitasVista, T2) y el
/// centro (ClubsCentroVista, T2 y T4), la Reunión del grupo (ClubsReunionVista, T6) y el botón de grabar (ClubsGrabarVista,
/// T3); los Moments de una persona salen en una hoja (ClubsMomentsGrupoVista, T5). En T1 cada pieza es su cascarón: el centro
/// dice cuántas nuevas hay y las órbitas son sus tres anillos vacíos.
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
        VStack(spacing: 0) {
            ClubsCabecera(volver: "CLUBS", titulo: estado.grupo.nombre, etiqueta: estado.grupo.esEjemplo ? "Ejemplo" : nil,
                          detalle: "Grupo privado · \(estado.grupo.personas.count) personas", tintas: t) { volver() }
            ClubsColaVista(estado: estado)
            GeometryReader { g in
                let lado = min(g.size.width, g.size.height)
                ZStack {
                    ClubsOrbitasVista(estado: estado, lado: lado)
                    ClubsCentroVista(estado: estado, lado: lado)
                    ClubsGrabarCentro(control: estado.grabar, yo: estado.grupo.yo, lado: lado)
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            ClubsReunionVista(estado: estado)
            ClubsGrabarVista(estado: estado)
            if let a = estado.aviso {
                Text(a)
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(t.suave)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
        }
        .background(Tema.color(fondo).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $estado.momentsDe) { p in ClubsMomentsGrupoVista(estado: estado, persona: p) }
        .task { await estado.cargar() }
    }
}
