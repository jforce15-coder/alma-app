import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// El revelado de la Cámara: el look del rollo como **receta** sobre la toma guardada sin color encima (Juan, 24-dic-2026:
/// «que todavía se pueda seguir editando»). Un solo lugar para la revisión del Moment, el visor de la toma, la miniatura y el
/// video final: lo que se ve es lo que sale. Los números viven en CineReglas y CamaraReglas (lógica pura); aquí, Core Image.
///   · Cine: un cubo de color hecho con la luz medida de esa toma (CineReglas.receta), uno solo para toda la toma.
///   · Los demás looks: calidez, saturación y contraste, como siempre. En un Moment neutro va primero la luz cálida de Moments
///     (los de antes ya la traen).
///   · Encima, el retoque a mano (color, detalle, luces), la viñeta y el grano.
enum ReveladoCamara {
    typealias R = CamaraReglas

    /// Lo que se le hace a una toma, ya listo para cada cuadro.
    struct Plan: Sendable {
        let ajuste: R.AjusteLook
        let cine: Bool
        /// Un Moment guardado sin color: los looks que no son Cine le ponen primero su luz cálida.
        let calida: Bool
        let cubo: Data?
        let nitidez: Double
        let suavidad: Double
    }

    static func plan(look: R.Look, retoque: R.Retoque?, medida: R.MedidaLuz?, neutro: Bool) -> Plan {
        let q = retoque ?? R.Retoque()
        let cine = look == .cine
        var cubo: Data?
        if cine || q.color != 0 || q.luces != 0 {
            let c = CineReglas.cubo(cine ? CineReglas.receta(medida ?? .neutra) : nil, q)
            cubo = c.withUnsafeBufferPointer { Data(buffer: $0) }
        }
        return Plan(ajuste: look.ajuste, cine: cine, calida: neutro && !cine, cubo: cubo,
                    nitidez: CineReglas.nitidez(q), suavidad: CineReglas.suavidad(q))
    }

    /// Un cuadro, revelado. `cuadro` mueve el grano; `marco` es el tamaño final de la imagen.
    static func aplicar(_ i: CIImage, _ p: Plan, marco: CGRect, cuadro: Int) -> CIImage {
        var img = p.calida ? MomentoImagen.calida(i) : i
        if !p.cine { img = clasico(img, p.ajuste) }
        if let datos = p.cubo, let espacio = CGColorSpace(name: CGColorSpace.sRGB) {
            let f = CIFilter.colorCubeWithColorSpace()
            f.inputImage = img
            f.cubeDimension = Float(CineReglas.lado)
            f.cubeData = datos
            f.colorSpace = espacio
            img = f.outputImage ?? img
        }
        if p.nitidez > 0.001 {
            let f = CIFilter.sharpenLuminance()
            f.inputImage = img
            f.sharpness = Float(p.nitidez)
            f.radius = 1.6
            img = f.outputImage ?? img
        }
        if p.suavidad > 0.001 {
            img = img.clampedToExtent().applyingGaussianBlur(sigma: p.suavidad).cropped(to: marco)
        }
        img = vineta(img, p.ajuste, marco: marco)
        return grano(img, p.ajuste, marco: marco, cuadro: cuadro).cropped(to: marco)
    }

    /// Calidez y negros levantados (matriz de color), saturación y contraste.
    private static func clasico(_ i: CIImage, _ a: R.AjusteLook) -> CIImage {
        let c = CGFloat(a.calidez), f = CGFloat(a.desvanecido) * 0.08
        let m = CIFilter.colorMatrix()
        m.inputImage = i
        m.rVector = CIVector(x: (1 + 0.10 * c) * (1 - f), y: 0, z: 0, w: 0)
        m.gVector = CIVector(x: 0, y: (1 + 0.02 * c) * (1 - f), z: 0, w: 0)
        m.bVector = CIVector(x: 0, y: 0, z: (1 - 0.14 * c) * (1 - f), w: 0)
        m.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        m.biasVector = CIVector(x: f, y: f, z: f * 0.9, w: 0)
        let img = cafe(m.outputImage ?? i, a.cafe)
        let cc = CIFilter.colorControls()
        cc.inputImage = img
        cc.saturation = Float(a.saturacion)
        cc.contrast = Float(a.contraste)
        cc.brightness = Float(a.brillo)
        return cc.outputImage ?? img
    }

    /// Las sombras a café y lo blanco a crema (Look Editorial).
    private static func cafe(_ i: CIImage, _ k: Double) -> CIImage {
        guard k > 0 else { return i }
        let s = R.cafeSombra, l = R.cafeLuz
        let m = CIFilter.colorMatrix()
        m.inputImage = i
        m.rVector = CIVector(x: 1 + (l.r - s.r - 1) * k, y: 0, z: 0, w: 0)
        m.gVector = CIVector(x: 0, y: 1 + (l.g - s.g - 1) * k, z: 0, w: 0)
        m.bVector = CIVector(x: 0, y: 0, z: 1 + (l.b - s.b - 1) * k, w: 0)
        m.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        m.biasVector = CIVector(x: s.r * k, y: s.g * k, z: s.b * k, w: 0)
        return m.outputImage ?? i
    }

    private static func vineta(_ i: CIImage, _ a: R.AjusteLook, marco: CGRect) -> CIImage {
        guard a.vineta > 0 else { return i }
        let v = CIFilter.vignetteEffect()
        v.inputImage = i
        v.center = CGPoint(x: marco.midX, y: marco.midY)
        v.radius = Float(max(marco.width, marco.height) * 0.62)
        v.intensity = Float(a.vineta * 0.55)
        v.falloff = 0.6
        return v.outputImage ?? i
    }

    /// El grano, que cambia en cada cuadro.
    private static func grano(_ i: CIImage, _ a: R.AjusteLook, marco: CGRect, cuadro: Int) -> CIImage {
        guard a.grano > 0, let ruido = CIFilter.randomGenerator().outputImage else { return i }
        let g = CGFloat(a.grano)
        let dx = CGFloat((cuadro * 137) % 997), dy = CGFloat((cuadro * 71) % 991)
        let gris = CIFilter.colorMatrix()
        gris.inputImage = ruido.transformed(by: CGAffineTransform(translationX: dx, y: dy).scaledBy(x: 1.4, y: 1.4)).cropped(to: marco)
        gris.rVector = CIVector(x: 0, y: g, z: 0, w: 0)
        gris.gVector = CIVector(x: 0, y: g, z: 0, w: 0)
        gris.bVector = CIVector(x: 0, y: g, z: 0, w: 0)
        gris.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        gris.biasVector = CIVector(x: -g / 2, y: -g / 2, z: -g / 2, w: 0)
        guard let grano = gris.outputImage else { return i }
        let suma = CIFilter.additionCompositing()
        suma.inputImage = grano
        suma.backgroundImage = i
        return suma.outputImage ?? i
    }

    // MARK: - Medir la luz de una toma

    /// La luz de una foto o de un video: hasta 5 cuadros chicos entre `desde` y `hasta` (segundos). Todo en el teléfono.
    static func medir(_ u: URL, tipo: R.TipoToma, desde: Double = 0, hasta: Double = 0) async -> R.MedidaLuz {
        if tipo == .foto {
            return await Task.detached(priority: .userInitiated) {
                CamaraImagen.reducida(u, lado: 48).map { CineReglas.medir(puntos($0)) } ?? .neutra
            }.value
        }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
        g.maximumSize = CGSize(width: 48, height: 48)
        g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 4)
        g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 4)
        var px: [UInt8] = []
        for k in 0 ..< 5 {
            let t = desde + (hasta - desde) * (Double(k) + 0.5) / 5
            if let img = try? await g.image(at: CMTime(seconds: max(0, t), preferredTimescale: 600)).image { px += puntos(img) }
        }
        return CineReglas.medir(px)
    }

    /// Los puntos de una imagen chica: 32 × 32, 4 bytes cada uno, en sRGB.
    private static func puntos(_ img: CGImage) -> [UInt8] {
        let n = 32
        var px = [UInt8](repeating: 0, count: n * n * 4)
        px.withUnsafeMutableBytes { b in
            guard let espacio = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                      space: espacio, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            ctx.interpolationQuality = .low
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        return px
    }

    // MARK: - Una toma sola (el visor y la miniatura)

    /// El look de un Moment neutro para el visor de la toma (sin él se vería sin color). nil: la toma se ve tal cual, como siempre.
    @MainActor
    static func plan(_ r: R.Rollo, _ t: R.Toma) -> Plan? {
        guard t.neutro == true else { return nil }
        return plan(look: r.look, retoque: r.retoque, medida: t.medida, neutro: true)
    }

    static func video(_ a: AVAsset, _ p: Plan) async -> AVVideoComposition? {
        let vc = try? await AVMutableVideoComposition.videoComposition(with: a, applyingCIFiltersWithHandler: { pedido in
            let i = pedido.sourceImage
            let n = Int(pedido.compositionTime.seconds * Double(R.cuadros))
            pedido.finish(with: aplicar(i, p, marco: i.extent, cuadro: n), context: nil)
        })
        if let vc { color709(vc) }
        return vc
    }

    private static let contexto = CIContext(options: [.cacheIntermediates: false])

    static func imagen(_ img: CGImage, _ p: Plan) -> CGImage {
        let i = CIImage(cgImage: img)
        return contexto.createCGImage(aplicar(i, p, marco: i.extent, cuadro: 0), from: i.extent) ?? img
    }

    /// El color de todo lo que arma la Cámara: el de siempre en video (Rec. 709), dicho en el archivo y en la vista previa, para
    /// que se vean igual en cualquier pantalla. Una toma HDR del carrete se pasa a este color al leerla.
    static func color709(_ px: CVPixelBuffer) {
        CVBufferSetAttachment(px, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(px, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(px, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    }

    static func color709(_ vc: AVMutableVideoComposition) {
        vc.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        vc.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        vc.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    }
}
