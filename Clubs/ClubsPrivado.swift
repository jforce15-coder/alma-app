import SwiftUI

/// LA CAPA PRIVADA DE CLUBS (spec A.10; la llena T12). Todo lo del grupo que se abre encima (una hoja, una pantalla completa,
/// los Moments de una persona) va dentro de ClubsPrivado { … }, así lo que no debe salir del grupo (capturas, grabar la
/// pantalla, duplicarla) se cuida en un solo lugar. Hoy solo pasa el contenido tal cual.
struct ClubsPrivado<Contenido: View>: View {
    private let contenido: Contenido

    init(@ViewBuilder contenido: () -> Contenido) {
        self.contenido = contenido()
    }

    var body: some View {
        contenido
    }
}
