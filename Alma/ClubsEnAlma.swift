import Foundation

/// CLUBS DENTRO DE ALMA (Hub Decisiones 065 y 067). Clubs es un Módulo en su carpeta (Clubs/): no conoce nada de Alma y le
/// pide lo que necesita por su Ventanilla (Clubs/ClubsVentanilla.swift). Aquí Alma la contesta con lo suyo:
///   · volverA: «‹ ALMA» cierra Clubs y vuelve al inicio.
///   · puedoSonar: si hay una llamada con Alma (o una de teléfono: VozNativa.enLlamadaAhora) o la pantalla se está grabando
///     (ClubsPantalla.seGraba), las notas no suenan; la cuenta es ClubsColaReglas.puedeSonar (T4).
///   · tomarAudio / soltarAudio (T3 al grabar, T4 al oír): el audio de la app con SesionAudio y su Quien de Clubs (.clubs),
///     grabar y oír a la vez, con la música de otras apps más baja; en una llamada con Alma, no (la nota espera).
///   · guiar(lugar:) (T6, con la Guía de camino), quienSoy y el pase (fase 2): por ahora, los de fábrica de la Ventanilla.
/// Cómo se abre: el menú de Alma (Hub js/alma-tablero.js, «Clubs», solo si la app avisa clubs en su estado: VozNativa) manda
/// { accion: "clubs" } (Puente.swift), o alma://clubs (AlmaApp.swift). Las dos avisan .abrirClubs y ContentView pone
/// ClubsVista a pantalla completa con esta Ventanilla.
final class ClubsEnAlma: ClubsVentanilla {
    static let shared = ClubsEnAlma()

    var volverA: String? { "ALMA" }

    func puedoSonar() -> Bool {
        ClubsColaReglas.puedeSonar(enLlamada: VozNativa.enLlamadaAhora, pantallaGrabada: ClubsPantalla.seGraba)
    }

    func tomarAudio(_ listo: @escaping (Bool) -> Void) {
        guard !VozNativa.enLlamadaAhora else { listo(false); return }
        SesionAudio.tomar(.clubs, .playAndRecord, opciones: [.defaultToSpeaker, .allowBluetoothA2DP, .duckOthers])
        listo(true)
    }

    func soltarAudio() { SesionAudio.soltar(.clubs) }
}

extension Notification.Name {
    /// El menú de Alma («Clubs») o alma://clubs: ContentView abre Clubs a pantalla completa.
    static let abrirClubs = Notification.Name("alma.clubs.abrir")
}
