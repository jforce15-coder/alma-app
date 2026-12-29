import Foundation
import ImageIO
import SwiftUI
import UIKit
import Vision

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

// MARK: - La Carpeta del grupo (T18): clasifica con la configuración de Ordenar (una sola regla) y la cámara manda un Moment

extension ClubsEnAlma {
    /// Una foto: el Vision de Ordenar (PedidosVision: tipo, caras y, si hay caras o parece papel, el texto) sobre una imagen de
    /// OrdenarReglas.ladoTexto px, en el teléfono y fuera del hilo principal. Lo que contesta va en el hilo principal.
    func clasificar(foto datos: Data, nombre: String, _ listo: @escaping (ClubsClase) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let c = ClubsEnAlma.mirar(datos, nombre: nombre)
            DispatchQueue.main.async { listo(c) }
        }
    }

    /// Un archivo: la categoría de Ordenar por su nombre (contrato, factura) y su tipo (OrdenarReglas.categoria).
    func clasificar(archivo nombre: String, _ listo: @escaping (ClubsClase) -> Void) {
        let cat = OrdenarReglas.categoria(OrdenarReglas.Archivo(ruta: nombre, bytes: 0, fecha: nil))
        listo(ClubsClase(tipo: .archivo, caras: 0, palabras: 0, captura: false, categoria: cat.rawValue, nombreCategoria: cat.carpeta))
    }

    /// La cámara del grupo manda un Moment: Clubs se cierra y la Cámara abre en Moments (ContentView, .clubsPideMoment); se
    /// comparte al grupo con «Compartir en un grupo» (T5).
    func grabarMoment(_ listo: @escaping (String?) -> Void) {
        NotificationCenter.default.post(name: .clubsPideMoment, object: nil)
        listo(nil)
    }

    /// Lo que Vision ve de la foto, dicho como lo dice Ordenar. Si no se puede mirar: la de fábrica (nunca al collage).
    static func mirar(_ datos: Data, nombre: String) -> ClubsClase {
        typealias R = OrdenarReglas
        let fabrica = ClubsCarpetaReglas.claseDeFabrica(foto: true)
        let op: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                   kCGImageSourceThumbnailMaxPixelSize: R.ladoTexto]
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(fuente, 0, op as CFDictionary) else { return fabrica }
        let props = CGImageSourceCopyPropertiesAtIndex(fuente, 0, nil) as? [CFString: Any] ?? [:]
        let ancho = props[kCGImagePropertyPixelWidth] as? Int ?? cg.width
        let alto = props[kCGImagePropertyPixelHeight] as? Int ?? cg.height
        let deCamara = (props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFMake] != nil
        // Captura: el nombre lo dice (como en Ordenar), o no viene de una cámara y no tiene medidas de cámara.
        let porNombre = R.categoria(R.Archivo(ruta: nombre, bytes: 0, fecha: nil)) == .capturas
        let captura = porNombre || (!deCamara && !R.medidasDeCamara(ancho: ancho, alto: alto))
        let pedidos = PedidosVision()
        let mano = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? mano.perform([pedidos.clasificar, pedidos.caras])) != nil, let obs = pedidos.clasificar.results else { return fabrica }
        let et = obs.prefix(12).map { R.EtiquetaVision($0.identifier, Double($0.confidence)) }
        let caras = pedidos.caras.results?.count ?? 0
        let tipo = captura ? R.TipoFoto.capturas : R.tipo(etiquetas: Array(et))
        var palabras = 0
        if caras > 0 || R.leerTexto(esCaptura: captura, tipo: tipo),
           (try? mano.perform([pedidos.texto])) != nil, let leido = pedidos.texto.results {
            palabras = R.palabrasLeidas(leido.compactMap { $0.topCandidates(1).first?.string }).count
        }
        return ClubsClase(tipo: .foto, caras: caras, palabras: palabras, captura: captura, categoria: tipo.rawValue,
                          nombreCategoria: tipo.categoria)
    }
}

// MARK: - Tu foto (Hub specs/2026-12-17-foto-que-habla, T1 y T3)

extension ClubsEnAlma {
    /// Tu foto de Clubs (o la general), la que ya está abierta en memoria.
    func miFoto() -> UIImage? { FotoHablaAlmacen.abierta(escenario: "clubs")?.imagen }

    /// Tu foto que habla con tu voz (`nivel`, la envolvente de tu nota en este instante), dibujada en el instante `ahora` del
    /// bucle único de Clubs (R-06). Sin mapa, nil: Clubs muestra tu foto quieta. Apagada («Mi foto habla», H8) o con «Reducir
    /// movimiento», la vista la deja quieta.
    func miFotoQueHabla(ahora: Date, nivel: Double) -> AnyView? {
        guard let a = FotoHablaAlmacen.abierta(escenario: "clubs"), let mapa = a.mapa else { return nil }
        return AnyView(FotoHablaVista(imagen: a.imagen, mapa: mapa, hablando: true, nivel: { _ in nivel }, reloj: ahora,
                                      encendida: FotoHablaAlmacen.encendida))
    }

    /// La Hoja «Tu foto», abierta en Clubs.
    func hojaMiFoto(_ alCambiar: @escaping () -> Void) -> AnyView? {
        AnyView(FotoHablaHoja(escenario: "clubs", alCambiar: alCambiar))
    }
}

extension Notification.Name {
    /// El menú de Alma («Clubs») o alma://clubs: ContentView abre Clubs a pantalla completa.
    static let abrirClubs = Notification.Name("alma.clubs.abrir")
    /// La cámara del grupo pidió un Moment (T18): ContentView cierra Clubs y abre la Cámara en Moments.
    static let clubsPideMoment = Notification.Name("alma.clubs.moment")
}
