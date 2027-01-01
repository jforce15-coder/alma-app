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
        /// La luz de cada zona de cada cuadro (`zonas[cuadro][zona]`, MomentoImagenReglas.lucesZonas; Juan, 18-dic-2026:
        /// «el flickering en las luces en la noche»): las franjas del sensor y cada lámpara con su latido. Vacío si no se midió.
        var zonas: [[Double]] = []
        /// El tamaño del plano medido (para orientar la rejilla de zonas igual que el cuadro).
        var ancho = 0
        var alto = 0
    }

    /// Mide la luz de cada cuadro de la toma, fuera del hilo principal. nil si no se pudo leer: el Moment sale igual, sin
    /// corregir la luz.
    static func luces(_ u: URL) async -> Luces? {
        let a = AVURLAsset(url: u)
        guard let pista = try? await a.loadTracks(withMediaType: .video).first,
              let cargado = try? await pista.load(.timeRange, .nominalFrameRate) else { return nil }
        let (rango, cuadros) = cargado
        let inicio = rango.start.seconds.isFinite ? rango.start.seconds : 0
        let lee = Task.detached(priority: .userInitiated) {
            MomentoImagen.leer(a, pista: pista, inicio: inicio, fps: Double(cuadros))
        }
        return await withTaskCancellationHandler { await lee.value } onCancel: { lee.cancel() }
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
        var medidas: [(Double, Double, [Double])] = []
        var anchoPlano = 0, altoPlano = 0
        while let muestra = salida.copyNextSampleBuffer() {
            if Task.isCancelled { lector.cancelReading(); return nil }
            guard let px = CMSampleBufferGetImageBuffer(muestra) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(muestra).seconds - inicio
            guard t.isFinite else { continue }
            CVPixelBufferLockBaseAddress(px, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddressOfPlane(px, 0) else { continue }
            let ancho = CVPixelBufferGetWidthOfPlane(px, 0), alto = CVPixelBufferGetHeightOfPlane(px, 0)
            let fila = CVPixelBufferGetBytesPerRowOfPlane(px, 0)
            let bytes = UnsafeRawBufferPointer(start: base, count: fila * alto)
            anchoPlano = ancho; altoPlano = alto
            medidas.append((t, I.luzMedia(bytes, ancho: ancho, alto: alto, fila: fila),
                            I.lucesZonas(bytes, ancho: ancho, alto: alto, fila: fila, paso: 8)))
        }
        guard lector.status == .completed, medidas.count > 2 else { return nil }
        medidas.sort { $0.0 < $1.0 }
        var l = Luces()
        l.tiempos = medidas.map { $0.0 }
        l.valores = medidas.map { $0.1 }
        l.zonas = medidas.map { $0.2 }
        l.ancho = anchoPlano
        l.alto = altoPlano
        let tramo = (l.tiempos.last ?? 0) - (l.tiempos.first ?? 0)
        l.fps = fps > 1 ? fps : (tramo > 0 ? Double(medidas.count - 1) / tramo : 0)
        return l
    }

    /// El videoComposition del Moment: cada cuadro con su ganancia de luz, la imagen propia (vecinos, nitidez, curva cálida)
    /// y 30 cuadros fijos por segundo. `fuente` dice, para cada segundo del Moment, de qué segundo de la toma viene
    /// (MomentsReglas.tiempoGrabado). `toma` es el zoom y la luz con que se grabó y `giro` el giro de la toma. Sin medida de
    /// luz no se empareja la luz; lo demás va igual.
    /// `acabado` es el color del final (el look del rollo, ReveladoCamara): en la revisión se ve y en lo que va al rollo no se
    /// quema (se puede seguir editando).
    static func composicion(_ comp: AVAsset, luces: Luces?, toma: I.Toma, giro: I.Giro?, fuente: @escaping (Double) -> Double,
                            acabado: @escaping @Sendable (CIImage, Int) -> CIImage) -> AVMutableVideoComposition {
        let tiempos = luces?.tiempos ?? [], fps = luces?.fps ?? 0
        let ganancias = I.ganancias(luces: luces?.valores ?? [], fps: fps)
        // La ganancia por zonas (de noche, las franjas que suben y cada lámpara con su latido). Sin zonas, la de todo el cuadro.
        let zonas = luces.map { $0.zonas.count == tiempos.count && !$0.zonas.isEmpty ? I.gananciasZonas($0.zonas, fps: fps) : [] } ?? []
        let plano = (ancho: Double(luces?.ancho ?? 0), alto: Double(luces?.alto ?? 0))
        let pesos = I.pesos(zoom: toma.zoomEfectivo, fps: fps, isoRelativo: toma.isoRelativo)
        let afilar = I.nitidez(zoom: toma.zoomEfectivo, isoRelativo: toma.isoRelativo)
        let vecinos = Vecinos(cuantos: pesos.count - 1)
        let paso = 1 / M.cuadrosSalida
        let vc = AVMutableVideoComposition(asset: comp) { pedido in
            var img = pedido.sourceImage
            let extent0 = img.extent
            let ahora0 = pedido.compositionTime.seconds
            // 1. La luz pareja por zonas, sobre el cuadro tal como llega (la rejilla se midió en ese mismo plano).
            var porZonas = false
            if !zonas.isEmpty, let i = I.indice(en: fuente(ahora0), tiempos: tiempos, fps: fps), i < zonas.count,
               let mapa = MomentoImagen.mapaZonas(zonas[i], marco: extent0, plano: plano, giro: giro) {
                img = mapa.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: img]).cropped(to: extent0)
                porZonas = true
            }
            // El giro: si el cuadro llega sin girar (con la toma de lado), se gira aquí; si ya llega girado, no se toca.
            if let giro, I.hayQueGirar(ancho: Double(extent0.width), alto: Double(extent0.height), giro) {
                img = img.oriented(forExifOrientation: I.orientacion(giro))
                img = img.transformed(by: CGAffineTransform(translationX: -img.extent.minX, y: -img.extent.minY))
            }
            let marco = img.extent
            let ahora = pedido.compositionTime.seconds
            // 1. La luz pareja (el latido de las bombillas, borrado; T1), si no fue por zonas.
            if !porZonas {
                let g = I.gananciaLineal(I.ganancia(en: fuente(ahora), tiempos: tiempos, ganancias: ganancias, fps: fps))
                if abs(g - 1) > 0.002 { img = MomentoImagen.escalar(img, CGFloat(g), alfa: false) }
            }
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
            // 4. El look del rollo (nada en el Moment que se guarda neutro).
            img = acabado(img.cropped(to: marco), Int((ahora * M.cuadrosSalida).rounded()))
            pedido.finish(with: img.cropped(to: marco), context: nil)
        }
        // 30 cuadros fijos y nada más: sin esto el teléfono puede tomar el paso de la pista grabada (los cuadros de 240) y el
        // Moment pierde su paso parejo.
        vc.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
        vc.frameDuration = CMTime(value: 1, timescale: CMTimeScale(M.cuadrosSalida))
        ReveladoCamara.color709(vc)
        return vc
    }

    /// La rejilla de ganancias de un cuadro (MomentoImagenReglas.gananciasZonas, en brillo) como imagen del tamaño del cuadro:
    /// una imagen chica de columnas × filas, estirada con muestreo bilineal (sin bloques), con la ganancia lineal en R, G y B.
    /// Si el cuadro llega girado respecto del plano medido, la rejilla se gira igual. nil si no cuadra.
    private static func mapaZonas(_ g: [Double], marco: CGRect, plano: (ancho: Double, alto: Double), giro: I.Giro?) -> CIImage? {
        let cols = I.columnas, filas = I.filas
        guard g.count == cols * filas, marco.width > 0, marco.height > 0 else { return nil }
        var px = [Float](repeating: 1, count: cols * filas * 4)
        for z in 0 ..< g.count {
            let v = Float(I.gananciaLineal(g[z]))
            px[z * 4] = v; px[z * 4 + 1] = v; px[z * 4 + 2] = v
        }
        let datos = px.withUnsafeBufferPointer { Data(buffer: $0) }
        var mapa = CIImage(bitmapData: datos, bytesPerRow: cols * 16, size: CGSize(width: cols, height: filas), format: .RGBAf, colorSpace: nil)
        // Llega girado (el plano medido tiene el ancho y el alto cambiados): la rejilla se gira con la toma.
        let mismo = abs(Double(marco.width) - plano.ancho) <= 1 && abs(Double(marco.height) - plano.alto) <= 1
        if !mismo, let giro, I.orientacion(giro) != 1 {
            mapa = mapa.oriented(forExifOrientation: I.orientacion(giro))
            mapa = mapa.transformed(by: CGAffineTransform(translationX: -mapa.extent.minX, y: -mapa.extent.minY))
        }
        let e = mapa.extent
        return mapa.samplingLinear().clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: marco.width / e.width, y: marco.height / e.height)
                .concatenating(CGAffineTransform(translationX: marco.minX, y: marco.minY)))
            .cropped(to: marco)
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
    static func calida(_ img: CIImage) -> CIImage {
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
