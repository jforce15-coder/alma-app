import SwiftUI

/// El botón de grabar del Grupo privado (cascarón de T1: solo deja su lugar abajo). T3 pone el botón como Moments (mantener
/// y soltar manda; un toque deja grabando y otro manda; tope en ClubsGrabarReglas.tope), la cámara con voz (su única sesión de
/// cámara, en ClubsGrabador.swift), «Solo audio», la foto y el texto.
struct ClubsGrabarVista: View {
    @ObservedObject var estado: ClubsGrupoEstado

    var body: some View {
        Color.clear.frame(height: 24)
    }
}
