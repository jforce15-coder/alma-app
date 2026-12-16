import AVFoundation
import CoreImage

/// La imagen del Moment sin parpadeo (Moments v3, T1; Juan, 16-dic-2026: «Debemos corregir el flickering del slomotion»;
/// lógica pura en MomentoImagenReglas.swift). Todo pasa en el teléfono: nada de la toma sale de él.
///   · `luces`: lee la toma una vez (AVAssetReader, solo el plano de brillo) y mide la luz media de cada cuadro.
///   · `composicion`: el videoComposition del Moment. Cada cuadro sale con su ganancia de luz (el latido de las bombillas,
///     borrado) y a 30 cuadros fijos por segundo (nada de partes a 240 y partes a 30). Va igual en la revisión y al guardar.
///   · `tira`: los cuadros chicos de la toma para el tiempo detenido bajo el dedo (así no se busca cuadro por cuadro en el
///     archivo de 240 mientras el dedo arrastra, que es lo que hacía saltar la imagen).
///   · Imagen propia (T7; Juan, 16-dic-2026: «nuestro propio picture enhancement para zoom… luz Fuji… de noche adaptarse
///     inmediatamente»): en el mismo videoComposition, después de emparejar la luz, cada cuadro se junta con los grabados
///     justo antes (menos ruido, salvo donde algo se mueve), se afila según el zoom de la toma y pasa por la curva cálida.
///     El giro de la toma se respeta: si el cuadro llega sin girar, se gira aquí (MomentoImagenReglas.hayQueGirar).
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

    /// El videoComposition del Moment: cada cuadro con su ganancia de luz, la imagen propia (vecinos, nitidez, curva cálida)
    /// y 30 cuadros fijos por segundo. `fuente` dice, para cada segundo del Moment, de qué segundo de la toma viene
    /// (MomentsReglas.tiempoGrabado). `toma` es el zoom y la luz con que se grabó y `giro` el giro de la toma. Sin medida de
    /// luz no se empareja la luz; lo demás va igual.
    static func composicion(_ comp: AVAsset, luces: Luces?, toma: I.Toma, giro: I.Giro?, fuente: @escaping (Double) -> Double) -> AVMutableVideoComposition {
        let tiempos = luces?.tiempos ?? [], fps = luces?.fps ?? 0
        let ganancias = I.ganancias(luces: luces?.valores ?? [], fps: fps)
        let pesos = I.pesos(zoom: toma.zoom, fps: fps, isoRelativo: toma.isoRelativo)
        let afilar = I.nitidez(zoom: toma.zoom, isoRelativo: toma.isoRelativo)
        let vecinos = Vecinos(cuantos: pesos.count - 1)
        let paso = 1 / M.cuadrosSalida
        let vc = AVMutableVideoComposition(asset: comp) { pedido in
            var img = pedido.sourceImage
            let extent0 = img.extent
            // El giro: si el cuadro llega sin girar (con la toma de lado), se gira aquí; si ya llega girado, no se toca.
            if let giro, I.hayQueGirar(ancho: Double(extent0.width), alto: Double(extent0.height), giro) {
                img = img.oriented(forExifOrientation: I.orientacion(giro))
                img = img.transformed(by: CGAffineTransform(translationX: -img.extent.minX, y: -img.extent.minY))
            }
            let marco = img.extent
            let ahora = pedido.compositionTime.seconds
            // 1. La luz pareja (el latido de las bombillas, borrado; T1).
            let g = I.gananciaLineal(I.ganancia(en: fuente(ahora), tiempos: tiempos, ganancias: ganancias, fps: fps))
            if abs(g - 1) > 0.002 { img = MomentoImagen.escalar(img, CGFloat(g), alfa: false) }
            // 2. Menos ruido: se junta con los cuadros grabados justo antes, salvo donde algo se movió.
            if pesos.count > 1 {
                let anteriores = vecinos.tomar(ahora: ahora, paso: paso)
                vecinos.guardar(img, en: ahora)
                img = MomentoImagen.juntar(img, anteriores, pesos: pesos)
            }
            // 3. Nitidez según el zoom con que se grabó (solo el brillo).
            if afilar.cantidad > 0.001 {
                img = img.applyingFilter("CISharpenLuminance", parameters: [
                    "inputSharpness": afilar.cantidad,
                    "inputRadius": afilar.radio,
                ])
            }
            // 4. La luz cálida y suave de Moments, en el brillo que se ve.
            img = MomentoImagen.calida(img)
            pedido.finish(with: img.cropped(to: marco), context: nil)
        }
        vc.frameDuration = CMTime(value: 1, timescale: CMTimeScale(M.cuadrosSalida))
        return vc
    }

    /// Cada canal por `k` (y el alfa también, si `alfa`: para sumar imágenes con pesos que suman 1).
    private static func escalar(_ img: CIImage, _ k: CGFloat, alfa: Bool) -> CIImage {
        img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alfa ? k : 1),
        ])
    }

    /// El cuadro junto con sus vecinos (MomentoImagenReglas.pesos). Donde un vecino cambió mucho (algo se movió) entra el
    /// cuadro mismo en su lugar (MomentoImagenReglas.mascara): así no quedan fantasmas. Un vecino que falta pone su peso en el
    /// cuadro.
    private static func juntar(_ img: CIImage, _ anteriores: [CIImage?], pesos: [Double]) -> CIImage {
        let marco = img.extent
        let p = I.coeficientesMascara()
        let k = CGFloat(p.peso), b = CGFloat(p.sesgo)
        let visto = img.applyingFilter("CILinearToSRGBToneCurve")
        var propio = pesos[0]
        var partes: [CIImage] = []
        for (j, ant) in anteriores.enumerated() where j + 1 < pesos.count {
            guard let ant else { propio += pesos[j + 1]; continue }
            let dif = ant.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CIDifferenceBlendMode", parameters: [kCIInputBackgroundImageKey: visto])
            let mascara = dif.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: k, y: k, z: k, w: 0),
                "inputGVector": CIVector(x: k, y: k, z: k, w: 0),
                "inputBVector": CIVector(x: k, y: k, z: k, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: b, y: b, z: b, w: 1),
            ]).applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
            let quieto = ant.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: img,
                kCIInputMaskImageKey: mascara,
            ]).cropped(to: marco)
            partes.append(escalar(quieto, CGFloat(pesos[j + 1]), alfa: true))
        }
        guard !partes.isEmpty else { return img }
        var suma = escalar(img, CGFloat(propio), alfa: true)
        for x in partes {
            suma = x.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: suma])
        }
        return suma.cropped(to: marco)
    }

    /// La curva cálida (MomentoImagenReglas.curvaRojo/Verde/Azul) en el brillo que se ve: Core Image filtra en luz lineal,
    /// así que se pasa a la curva del video, se aplica y se vuelve.
    private static func calida(_ img: CIImage) -> CIImage {
        func v(_ k: [Double]) -> CIVector { CIVector(x: CGFloat(k[0]), y: CGFloat(k[1]), z: CGFloat(k[2]), w: CGFloat(k[3])) }
        return img.applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": v(I.coeficientes(I.curvaRojo)),
                "inputGreenCoefficients": v(I.coeficientes(I.curvaVerde)),
                "inputBlueCoefficients": v(I.coeficientes(I.curvaAzul)),
                "inputAlphaCoefficients": CIVector(x: 0, y: 1, z: 0, w: 0),
            ])
            .applyingFilter("CISRGBToneCurveToLinear")
    }

    /// Los últimos cuadros que pasaron por el filtro (ya con la luz pareja), con su segundo del Moment, para juntarlos con el
    /// siguiente. El filtro puede llamarse desde cualquier hilo: todo bajo candado. Solo sirven si son los de justo antes
    /// (MomentoImagenReglas.esVecino): al saltar el bucle o al buscar no se junta nada.
    private final class Vecinos: @unchecked Sendable {
        private let candado = NSLock()
        private var guardados: [(t: Double, img: CIImage)] = []
        let cuantos: Int
        init(cuantos: Int) { self.cuantos = max(0, cuantos) }

        /// Los vecinos 1…cuantos del cuadro de `ahora` (nil el que no está o no es justo el de antes).
        func tomar(ahora: Double, paso: Double) -> [CIImage?] {
            candado.lock(); defer { candado.unlock() }
            return (0 ..< cuantos).map { k in
                guardados.first(where: { I.esVecino(guardado: $0.t, ahora: ahora, j: k + 1, paso: paso) })?.img
            }
        }

        func guardar(_ img: CIImage, en t: Double) {
            candado.lock(); defer { candado.unlock() }
            guardados.insert((t, img), at: 0)
            if guardados.count > cuantos { guardados.removeLast(guardados.count - cuantos) }
        }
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
