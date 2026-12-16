import AVFoundation
import CoreImage

/// La imagen del Moment sin parpadeo (Moments v3, T1; Juan, 16-dic-2026: «Debemos corregir el flickering del slomotion»;
/// lógica pura en MomentoImagenReglas.swift). Todo pasa en el teléfono: nada de la toma sale de él.
///   · `luces`: lee la toma una vez (AVAssetReader, solo el plano de brillo) y mide la luz media de cada cuadro.
///   · `composicion`: el videoComposition del Moment. Cada cuadro sale con su ganancia de luz (el latido de las bombillas,
///     borrado) y a 30 cuadros fijos por segundo (nada de partes a 240 y partes a 30). Va igual en la revisión y al guardar.
///   · `tira`: los cuadros chicos de la toma para el tiempo detenido bajo el dedo (así no se busca cuadro por cuadro en el
///     archivo de 240 mientras el dedo arrastra, que es lo que hacía saltar la imagen).
enum MomentoImagen {
    typealias I = MomentoImagenReglas
    typealias M = MomentsReglas

    /// La luz de cada cuadro de una toma: su segundo (desde el principio de la toma) y su luz media (de 0 a 1).
    struct Luces {
        var tiempos: [Double] = []
        var valores: [Double] = []
        var fps: Double = 0
    }

    /// Mide la luz de cada cuadro de la toma, fuera del hilo principal. nil si no se pudo leer: el Moment sale igual, sin
    /// corregir la luz.
    static func luces(_ u: URL) async -> Luces? {
        let a = AVURLAsset(url: u)
        guard let pista = try? await a.loadTracks(withMediaType: .video).first,
              let cargado = try? await pista.load(.timeRange, .nominalFrameRate) else { return nil }
        let (rango, cuadros) = cargado
        let inicio = rango.start.seconds.isFinite ? rango.start.seconds : 0
        return await Task.detached(priority: .userInitiated) {
            MomentoImagen.leer(a, pista: pista, inicio: inicio, fps: Double(cuadros))
        }.value
    }

    private static func leer(_ a: AVAsset, pista: AVAssetTrack, inicio: Double, fps: Double) -> Luces? {
        guard let lector = try? AVAssetReader(asset: a) else { return nil }
        let salida = AVAssetReaderTrackOutput(track: pista, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        salida.alwaysCopiesSampleData = false
        guard lector.canAdd(salida) else { return nil }
        lector.add(salida)
        guard lector.startReading() else { return nil }
        var medidas: [(Double, Double)] = []
        while let muestra = salida.copyNextSampleBuffer() {
            guard let px = CMSampleBufferGetImageBuffer(muestra) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(muestra).seconds - inicio
            guard t.isFinite else { continue }
            CVPixelBufferLockBaseAddress(px, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddressOfPlane(px, 0) else { continue }
            let ancho = CVPixelBufferGetWidthOfPlane(px, 0), alto = CVPixelBufferGetHeightOfPlane(px, 0)
            let fila = CVPixelBufferGetBytesPerRowOfPlane(px, 0)
            let bytes = UnsafeRawBufferPointer(start: base, count: fila * alto)
            medidas.append((t, I.luzMedia(bytes, ancho: ancho, alto: alto, fila: fila)))
        }
        guard lector.status == .completed, medidas.count > 2 else { return nil }
        medidas.sort { $0.0 < $1.0 }
        var l = Luces()
        l.tiempos = medidas.map { $0.0 }
        l.valores = medidas.map { $0.1 }
        let tramo = (l.tiempos.last ?? 0) - (l.tiempos.first ?? 0)
        l.fps = fps > 1 ? fps : (tramo > 0 ? Double(medidas.count - 1) / tramo : 0)
        return l
    }

    /// El videoComposition del Moment: cada cuadro con su ganancia de luz y 30 cuadros fijos por segundo. `fuente` dice, para
    /// cada segundo del Moment, de qué segundo de la toma viene (MomentsReglas.tiempoGrabado). Sin medida de luz, solo fija
    /// los 30 cuadros.
    static func composicion(_ comp: AVAsset, luces: Luces?, fuente: @escaping (Double) -> Double) -> AVMutableVideoComposition {
        let tiempos = luces?.tiempos ?? [], fps = luces?.fps ?? 0
        let ganancias = I.ganancias(luces: luces?.valores ?? [], fps: fps)
        let vc = AVMutableVideoComposition(asset: comp) { pedido in
            let img = pedido.sourceImage
            let g = I.gananciaLineal(I.ganancia(en: fuente(pedido.compositionTime.seconds), tiempos: tiempos, ganancias: ganancias, fps: fps))
            guard abs(g - 1) > 0.002 else { pedido.finish(with: img, context: nil); return }
            let k = CGFloat(g)
            let pareja = img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
            ]).cropped(to: img.extent)
            pedido.finish(with: pareja, context: nil)
        }
        vc.frameDuration = CMTime(value: 1, timescale: CMTimeScale(M.cuadrosSalida))
        return vc
    }

    /// La tira de cuadros chicos de la toma (MomentsReglas.tiemposTira), en orden y sin huecos (un cuadro que no salió toma
    /// el de al lado). Vacía si no salió ninguno.
    static func tira(_ u: URL, duracion: Double) async -> [CGImage] {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: M.tiraLado, height: M.tiraLado)
        g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 120)
        g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 120)
        var cuadros: [CGImage?] = []
        for t in M.tiemposTira(duracion: duracion) {
            if Task.isCancelled { return [] }
            cuadros.append(try? await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image)
        }
        guard let primero = cuadros.first(where: { $0 != nil }) ?? nil else { return [] }
        var ultimo = primero
        return cuadros.map { (c: CGImage?) -> CGImage in
            if let c { ultimo = c }
            return ultimo
        }
    }
}
