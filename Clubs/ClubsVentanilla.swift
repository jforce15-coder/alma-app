import Foundation
import SwiftUI
import UIKit

/// LA VENTANILLA DE CLUBS (Hub Decisiones 065 y 067): la lista corta de preguntas y pedidos que Clubs le hace a la app donde
/// está, en vez de meter la mano en lo suyo. Dentro de Alma la contesta Alma/ClubsEnAlma.swift con todo lo de Alma (la
/// llamada, quién tiene el audio, la Guía de camino); el día que Clubs sea app aparte, la contesta esa app con lo mínimo.
/// Todo tiene un valor de fábrica que no hace nada (ClubsVentanillaVacia): así Clubs se compila solo con el Núcleo común.
///   · volverA: el nombre del botón para salir de Clubs («‹ ALMA»); nil = no hay a dónde volver (la app aparte).
///   · puedoSonar: la única forma de no sonar (T4): con una llamada con Alma (supuesto S11 del spec) o con la pantalla
///     grabándose, las notas no suenan. Los motivos se juntan en ClubsColaReglas.puedeSonar; uno nuevo entra ahí.
///   · tomarAudio / soltarAudio: pedir y soltar el audio para que suene una nota (dentro de Alma, quien tiene el audio).
///   · guiar(lugar:listo:): llévame a la Reunión del grupo (dentro de Alma, la Guía de camino, T6). listo(nil) = la guía
///     empezó; listo(texto) = por qué no (una línea para el aviso del grupo).
///   · quienSoy: el nombre y el color de quien usa Clubs.
///   · pase: el pase para hablar con el servidor de Clubs (fase 2; hoy, nil).
///   · avisar: un aviso corto de una línea (dentro de Alma, la isla).
///   · clasificar(foto:) / clasificar(archivo:): qué es una pieza de la Carpeta del grupo (T18). Dentro de Alma, con la
///     configuración de Ordenar (OrdenarReglas y su Vision: caras, texto, tipo): una sola regla. De fábrica, sin Vision ni
///     Ordenar (ClubsCarpetaReglas.claseDeFabrica): nada va al collage.
///   · miFoto / miFotoQueHabla / hojaMiFoto (Hub specs/2026-12-17-foto-que-habla, T1 y T3): tu foto de perfil de Clubs, la
///     misma moviendo la boca con tu voz (solo la tuya y solo con lo que tú grabaste: R-01; quién es «tú» lo decide
///     ClubsCentroReglas.hablaMiFoto) y la hoja para ponerla. Dentro de Alma, la Foto que habla con el estilo que Juan eligió;
///     de fábrica, nil: la cara de siempre y sin botón.
///   · grabarMoment: la cámara del grupo manda un Moment (T18, lo destacado): dentro de Alma abre la Cámara en Moments y se
///     comparte al grupo con «Compartir en un grupo» (T5). listo(nil) = se abrió; listo(texto) = por qué no.
protocol ClubsVentanilla: AnyObject {
    var volverA: String? { get }
    func puedoSonar() -> Bool
    func tomarAudio(_ listo: @escaping (Bool) -> Void)
    func soltarAudio()
    func guiar(lugar: String, _ listo: @escaping (String?) -> Void)
    func quienSoy() -> ClubsYo?
    func pase(_ listo: @escaping (String?) -> Void)
    func avisar(_ texto: String)
    func clasificar(foto datos: Data, nombre: String, _ listo: @escaping (ClubsClase) -> Void)
    func clasificar(archivo nombre: String, _ listo: @escaping (ClubsClase) -> Void)
    func grabarMoment(_ listo: @escaping (String?) -> Void)
    func miFoto() -> UIImage?
    func miFotoQueHabla(ahora: Date, nivel: Double) -> AnyView?
    func hojaMiFoto(_ alCambiar: @escaping () -> Void) -> AnyView?
}

extension ClubsVentanilla {
    var volverA: String? { nil }
    func puedoSonar() -> Bool { ClubsColaReglas.puedeSonar(enLlamada: false, pantallaGrabada: ClubsPantalla.seGraba) }
    func tomarAudio(_ listo: @escaping (Bool) -> Void) { listo(true) }
    func soltarAudio() {}
    func guiar(lugar: String, _ listo: @escaping (String?) -> Void) { listo("Aquí no hay Mapa para guiarte.") }
    func quienSoy() -> ClubsYo? { nil }
    func pase(_ listo: @escaping (String?) -> Void) { listo(nil) }
    func avisar(_ texto: String) {}
    func clasificar(foto datos: Data, nombre: String, _ listo: @escaping (ClubsClase) -> Void) {
        listo(ClubsCarpetaReglas.claseDeFabrica(foto: true))
    }
    func clasificar(archivo nombre: String, _ listo: @escaping (ClubsClase) -> Void) {
        listo(ClubsCarpetaReglas.claseDeFabrica(archivo: nombre))
    }
    func grabarMoment(_ listo: @escaping (String?) -> Void) { listo("Aquí no hay Cámara de Moments. Manda una foto.") }
    func miFoto() -> UIImage? { nil }
    func miFotoQueHabla(ahora: Date, nivel: Double) -> AnyView? { nil }
    func hojaMiFoto(_ alCambiar: @escaping () -> Void) -> AnyView? { nil }
}

/// Tu foto de perfil de Clubs, para la cara que lleva «soyYo» (ClubsCaraVista). La pone ClubsVista con lo que da la Ventanilla.
private struct ClubsMiFotoClave: EnvironmentKey {
    static let defaultValue: UIImage? = nil
}

extension EnvironmentValues {
    var clubsMiFoto: UIImage? {
        get { self[ClubsMiFotoClave.self] }
        set { self[ClubsMiFotoClave.self] = newValue }
    }
}

/// La Ventanilla de fábrica: no hace nada (la prueba del módulo y la app aparte de mañana).
final class ClubsVentanillaVacia: ClubsVentanilla {
    init() {}
}
