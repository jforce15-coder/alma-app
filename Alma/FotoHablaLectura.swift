import Foundation
import CoreGraphics
import CoreVideo
import Vision

/// La Lectura de la foto (Hub specs/2026-12-17-foto-que-habla, T2): Apple Vision en el teléfono, sin red, arma el
/// `FotoHablaReglas.Mapa` de una foto de perfil:
///   · caras, su giro y su calidad (VNDetectFaceRectanglesRequest + VNDetectFaceCaptureQualityRequest);
///   · ojos y labios por fuera y por dentro (VNDetectFaceLandmarksRequest);
///   · la figura recortada del fondo (VNGenerateForegroundInstanceMaskRequest) → la silueta en puntos;
///   · el esqueleto de palitos con sus uniones (VNDetectHumanBodyPoseRequest);
///   · si hay mascota (VNRecognizeAnimalsRequest) o letras (VNRecognizeTextRequest, nivel rápido).
/// Se guardan solo puntos entre 0 y 1 con el origen arriba a la izquierda (Vision los da abajo a la izquierda: se voltean
/// aquí, en un solo lugar). Nada sale del teléfono: esta lectura no tiene red (lo cuida «Probar Foto que habla»).
enum FotoHablaLectura {

    /// Lee la foto. Tarda unas décimas: llámalo fuera del hilo principal. Lo que Vision no logra queda vacío (nunca falla).
    static func leer(_ imagen: CGImage, orientacion: CGImagePropertyOrientation = .up) -> FotoHablaReglas.Mapa {
        typealias R = FotoHablaReglas
        var mapa = R.Mapa(anchoPx: imagen.width, altoPx: imagen.height)
        let manejador = VNImageRequestHandler(cgImage: imagen, orientation: orientacion, options: [:])

        let marcas = VNDetectFaceLandmarksRequest()
        let calidad = VNDetectFaceCaptureQualityRequest()
        let cuerpo = VNDetectHumanBodyPoseRequest()
        let animales = VNRecognizeAnimalsRequest()
        let texto = VNRecognizeTextRequest()
        texto.recognitionLevel = .fast
        texto.usesLanguageCorrection = false
        try? manejador.perform([marcas, cuerpo, animales, texto])

        let caras = (marcas.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        if !caras.isEmpty {
            calidad.inputFaceObservations = caras
            try? manejador.perform([calidad])
        }
        let calidades = calidad.results ?? []
        mapa.caras = caras.enumerated().map { i, c in
            cara(c, calidad: calidades.indices.contains(i) ? calidades[i].faceCaptureQuality.map(Double.init) : nil)
        }
        if let pose = (cuerpo.results ?? []).first { mapa.cuerpo = uniones(pose) }
        mapa.hayMascota = !(animales.results ?? []).isEmpty
        mapa.hayTexto = !(texto.results ?? []).isEmpty
        mapa.silueta = silueta(manejador)
        return R.limpiar(mapa)
    }

    /// Vision: origen abajo a la izquierda → el nuestro, arriba a la izquierda.
    static func punto(_ p: CGPoint) -> FotoHablaReglas.Punto { .init(Double(p.x), 1 - Double(p.y)) }

    /// Los puntos de una región de la cara, en coordenadas de la foto entera.
    private static func region(_ r: VNFaceLandmarkRegion2D?, en caja: CGRect) -> [FotoHablaReglas.Punto] {
        guard let r else { return [] }
        return r.normalizedPoints.map { p in
            punto(CGPoint(x: caja.minX + CGFloat(p.x) * caja.width, y: caja.minY + CGFloat(p.y) * caja.height))
        }
    }

    /// Un ojo se ve abierto si su alto es al menos el 12 % de su ancho (con lentes de sol Vision no lo encuentra o lo aplasta).
    static func abierto(_ ojo: [FotoHablaReglas.Punto]) -> Bool {
        guard ojo.count >= 4, let x0 = ojo.map(\.x).min(), let x1 = ojo.map(\.x).max(),
              let y0 = ojo.map(\.y).min(), let y1 = ojo.map(\.y).max(), x1 > x0 else { return false }
        return (y1 - y0) / (x1 - x0) >= 0.12
    }

    private static func cara(_ c: VNFaceObservation, calidad: Double?) -> FotoHablaReglas.Cara {
        let b = c.boundingBox
        let caja = FotoHablaReglas.Caja(x: Double(b.minX), y: 1 - Double(b.maxY), ancho: Double(b.width), alto: Double(b.height))
        var k = FotoHablaReglas.Cara(caja: caja, giro: c.yaw?.doubleValue ?? 0, calidad: calidad)
        let m = c.landmarks
        k.ojoIzquierdo = region(m?.leftEye, en: b)
        k.ojoDerecho = region(m?.rightEye, en: b)
        k.labiosFuera = region(m?.outerLips, en: b)
        k.labiosDentro = region(m?.innerLips, en: b)
        k.ojosVisibles = abierto(k.ojoIzquierdo) || abierto(k.ojoDerecho)
        return k
    }

    private static let nombres: [(VNHumanBodyPoseObservation.JointName, FotoHablaReglas.Union)] = [
        (.nose, .nariz), (.neck, .cuello), (.leftShoulder, .hombroIzquierdo), (.rightShoulder, .hombroDerecho),
        (.leftElbow, .codoIzquierdo), (.rightElbow, .codoDerecho), (.leftWrist, .munecaIzquierda), (.rightWrist, .munecaDerecha),
        (.leftHip, .caderaIzquierda), (.rightHip, .caderaDerecha), (.leftKnee, .rodillaIzquierda), (.rightKnee, .rodillaDerecha),
        (.leftAnkle, .tobilloIzquierdo), (.rightAnkle, .tobilloDerecho), (.root, .raiz)
    ]

    private static func uniones(_ pose: VNHumanBodyPoseObservation) -> [FotoHablaReglas.Union: FotoHablaReglas.Punto] {
        guard let todos = try? pose.recognizedPoints(.all) else { return [:] }
        var r: [FotoHablaReglas.Union: FotoHablaReglas.Punto] = [:]
        for (vision, nuestra) in nombres {
            if let p = todos[vision], Double(p.confidence) >= FotoHablaReglas.minConfianzaUnion { r[nuestra] = punto(p.location) }
        }
        return r
    }

    /// La silueta: la máscara de la figura (iOS 17) recorrida por filas; en cada fila, el primer y el último píxel de la
    /// figura. Baja por la izquierda y sube por la derecha. Sin figura, vacía.
    private static func silueta(_ manejador: VNImageRequestHandler) -> [FotoHablaReglas.Punto] {
        let pedido = VNGenerateForegroundInstanceMaskRequest()
        guard (try? manejador.perform([pedido])) != nil, let obs = pedido.results?.first,
              let mascara = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: manejador) else { return [] }
        return bordes(mascara, filas: FotoHablaReglas.maxPuntosSilueta / 2)
    }

    private static func bordes(_ pb: CVPixelBuffer, filas: Int) -> [FotoHablaReglas.Punto] {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb), filas > 0,
              CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_OneComponent32Float else { return [] }
        let ancho = CVPixelBufferGetWidth(pb), alto = CVPixelBufferGetHeight(pb), paso = CVPixelBufferGetBytesPerRow(pb)
        guard ancho > 1, alto > 1 else { return [] }
        var izq: [FotoHablaReglas.Punto] = [], der: [FotoHablaReglas.Punto] = []
        for f in 0..<filas {
            let y = min(alto - 1, f * alto / filas)
            let fila = (base + y * paso).assumingMemoryBound(to: Float32.self)
            var a = -1, b = -1
            for x in 0..<ancho where fila[x] > 0.5 { if a < 0 { a = x }; b = x }
            guard a >= 0 else { continue }
            let yy = Double(y) / Double(alto - 1)
            izq.append(.init(Double(a) / Double(ancho - 1), yy))
            der.append(.init(Double(b) / Double(ancho - 1), yy))
        }
        return izq + der.reversed()
    }
}
