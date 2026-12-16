import Foundation

/// CLUBS DENTRO DE ALMA (Hub Decisiones 065 y 067). Clubs es un Módulo en su carpeta (Clubs/): no conoce nada de Alma y le
/// pide lo que necesita por su Ventanilla (Clubs/ClubsVentanilla.swift). Aquí Alma la contesta con lo suyo:
///   · volverA: «‹ ALMA» cierra Clubs y vuelve al inicio.
///   · puedoSonar: si hay una llamada con Alma (o una de teléfono: VozNativa.enLlamadaAhora) o la pantalla se está grabando
///     (ClubsPantalla.seGraba), las notas no suenan; la cuenta es ClubsColaReglas.puedeSonar (T4).
///   · tomarAudio / soltarAudio (T3 al grabar, T4 al oír): el audio de la app con SesionAudio y su Quien de Clubs (.clubs),
///     grabar y oír a la vez, con la música de otras apps más baja; en una llamada con Alma, no (la nota espera).
///   · guiar(lugar:listo:) (T6): la Guía de camino hacia el lugar de la Reunión del grupo, por la misma entrada que usa
///     Alma en la llamada (GuiaCamino.herramienta, guiar_camino). La ruta la arma el Hub (acción guiaCamino): necesita red y
///     sesión de Alma, como siempre. Si el Hub pregunta el medio y no hay uno recordado, va caminando (medioDeFabrica; en la
///     pantalla de la guía se cambia con el selector). Al empezar, ContentView cierra Clubs y sube el mapa.
///   · quienSoy y el pase (fase 2): por ahora, los de fábrica de la Ventanilla.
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

    /// El medio cuando el Hub lo pregunta y no recuerda uno (desde Clubs no hay a quién preguntarle en voz).
    static let medioDeFabrica = "caminando"

    func guiar(lugar: String, _ listo: @escaping (String?) -> Void) {
        let guia = GuiaCamino.shared
        let yaGuiaba = guia.activa   // con una guía en curso, GuiaCamino no vuelve a subir el mapa: lo pide Clubs
        func pedir(_ p: [String: Any], otraVez: Bool) {
            guia.herramienta(p) { texto, error in
                let j = texto.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                if !error, (j["necesita_modo"] as? Bool) == true, !otraVez {
                    pedir(["destino": lugar, "modo": ClubsEnAlma.medioDeFabrica], otraVez: true); return
                }
                guard !error, (j["ok"] as? Bool) == true else {
                    listo("No pude armar el camino a \(lugar). Revisa la ubicación y la conexión, y prueba otra vez."); return
                }
                if yaGuiaba { NotificationCenter.default.post(name: .abrirGuiaCamino, object: nil) }
                listo(nil)
            }
        }
        pedir(["destino": lugar], otraVez: false)
    }
}

extension Notification.Name {
    /// El menú de Alma («Clubs») o alma://clubs: ContentView abre Clubs a pantalla completa.
    static let abrirClubs = Notification.Name("alma.clubs.abrir")
}
