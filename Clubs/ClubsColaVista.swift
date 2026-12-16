import SwiftUI

/// Arriba del Grupo privado, a la derecha: «Últimas 10» (T4), que suena de la décima más reciente a la última y, mientras
/// suena, dice «Parar». La cola y el orden: ClubsColaReglas; quien suena: ClubsReproductor. El Resumen del grupo llega con su
/// ticket (con el ejemplo y, en la fase 2, con Alma: T10).
struct ClubsColaVista: View {
    @ObservedObject var estado: ClubsGrupoEstado

    var body: some View {
        ClubsUltimas10(estado: estado, rep: estado.reproductor)
    }
}

/// La pastilla «Últimas 10» ↔ «Parar».
struct ClubsUltimas10: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @ObservedObject var rep: ClubsReproductor
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let t = Tema.tintas(sobre: ClubsTema.fondo(esquema == .dark))
        let suenan = rep.sonando && rep.cola?.modo == .ultimas
        let hay = !estado.notas.isEmpty
        HStack {
            Spacer(minLength: 0)
            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                rep.tocarUltimas()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: suenan ? "stop.fill" : "play.fill").font(.system(size: 11, weight: .semibold))
                    Text(suenan ? "Parar" : "Últimas \(ClubsColaReglas.ultimas)")
                        .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                }
                .foregroundStyle(t.principal)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .overlay(Capsule().stroke(t.suave.opacity(suenan ? 0.9 : 0.4), lineWidth: suenan ? 1.5 : 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(estado.cargando || !hay)
            .opacity(hay ? 1 : 0.4)
            .accessibilityLabel(suenan ? "Parar" : "Escuchar las últimas \(ClubsColaReglas.ultimas)")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
}
