import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Photos
import UIKit

/// El video de un rollo (Cámara de Alma, rebanada 1; tiempos y números en CamaraReglas.swift). Uno solo para la vista previa y
/// para el archivo final, así lo que se ve es lo que sale:
///   · AVMutableComposition: las tomas una tras otra con su recorte; cada foto ocupa 2,5 s sobre un «lienzo negro» de 1 s
///     estirado (un video chico que la app hace una vez), así toda la línea tiene cuadros y nada queda sin pintar.
///   · Sonido: solo la voz encima (si hay). El sonido de las tomas nunca entra (Juan: «todos los videos sin sonido a menos que
///     le agreguemos alguno»).
///   · Un compositor propio (CompositorCamara) pinta cada cuadro en Core Image: encuadre vertical 1080 × 1920, el acercamiento
///     suave de las fotos, el look con su grano y, en capas, el gancho (0 a 6 s), los subtítulos palabra por palabra y el título.
///     AVVideoCompositionCoreAnimationTool no sirve en la vista previa (AVPlayer): por eso los textos también van en Core Image.
///   · Exportar: 1080 × 1920 a 30 cuadros (.mp4), guardar en Fotos (permiso de solo agregar) y compartir.
enum CamaraVideo {
    typealias R = CamaraReglas

    enum Falla: LocalizedError {
        case vacio, exportar(String), fotos

        var errorDescription: String? {
            switch self {
            case .vacio: return "El rollo no tiene tomas."
            case .exportar(let t): return "No pude armar el video: " + t
            case .fotos: return "Sin permiso para guardar en Fotos. Puedes darlo en Ajustes › Alma › Fotos."
            }
        }
    }

    struct Armado {
        let composicion: AVMutableComposition
        let video: AVMutableVideoComposition
        let duracion: Double
    }

    // MARK: - Armar

    @MainActor
    static func armar(_ r: R.Rollo) async throws -> Armado {
        let tramos = R.linea(r.tomas)
        guard !tramos.isEmpty else { throw Falla.vacio }
        let total = tramos.last!.hasta
        let comp = AVMutableComposition()
        guard let pista = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Falla.exportar("sin pista de video") }
        let plan = PlanCamara.armar(r, total: total)
        let escala: CMTimeScale = 600
        var infos: [InstruccionCamara.Fuente] = []

        for tr in tramos {
            let toma = r.tomas[tr.indice]
            let u = RollosCamara.archivo(r, toma.archivo)
            let inicio = pista.segments.isEmpty ? CMTime.zero : pista.timeRange.end
            switch tr.tipo {
            case .video:
                let a = AVURLAsset(url: u)
                guard let fuente = try await a.loadTracks(withMediaType: .video).first else { continue }
                let (tf, rango) = try await fuente.load(.preferredTransform, .timeRange)
                let pide = CMTimeRange(start: CMTime(seconds: tr.fuenteInicio, preferredTimescale: escala),
                                       duration: CMTime(seconds: tr.duracion, preferredTimescale: escala))
                let cabe = pide.intersection(rango)
                guard cabe.duration.seconds > 0.05 else { continue }
                try pista.insertTimeRange(cabe, of: fuente, at: inicio)
                let g = R.giro(a: Double(tf.a), b: Double(tf.b), c: Double(tf.c), d: Double(tf.d))
                infos.append(.video(g))
            case .foto:
                let lienzo = try await lienzoNegro()
                let a = AVURLAsset(url: lienzo)
                guard let fuente = try await a.loadTracks(withMediaType: .video).first else { continue }
                let rango = try await fuente.load(.timeRange)
                try pista.insertTimeRange(rango, of: fuente, at: inicio)
                pista.scaleTimeRange(CMTimeRange(start: inicio, duration: rango.duration),
                                     toDuration: CMTime(seconds: tr.duracion, preferredTimescale: escala))
                infos.append(.foto(u))
            }
        }

        // Los tiempos de cada instrucción salen de los tramos que de verdad quedaron en la pista (sin huecos ni encimados).
        let tramosPista = pista.segments.filter { !$0.isEmpty }.map(\.timeMapping.target)
        guard !tramosPista.isEmpty, tramosPista.count == infos.count else { throw Falla.exportar("las tomas no se pudieron leer") }
        let instrucciones: [InstruccionCamara] = zip(tramosPista, infos).map { InstruccionCamara(rango: $0.0, pista: pista.trackID, fuente: $0.1, plan: plan) }
        let fin = pista.timeRange.end

        // La voz encima, cortada donde termina el video. El sonido de las tomas no entra.
        if let v = r.voz {
            let a = AVURLAsset(url: RollosCamara.archivo(r, v.archivo))
            if let fuente = try? await a.loadTracks(withMediaType: .audio).first, let rango = try? await fuente.load(.timeRange),
               let audio = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let largo = CMTimeMinimum(rango.duration, fin)
                try? audio.insertTimeRange(CMTimeRange(start: rango.start, duration: largo), of: fuente, at: .zero)
            }
        }

        let vc = AVMutableVideoComposition()
        vc.customVideoCompositorClass = CompositorCamara.self
        vc.renderSize = CGSize(width: R.ancho, height: R.alto)
        vc.frameDuration = CMTime(value: 1, timescale: CMTimeScale(R.cuadros))
        vc.instructions = instrucciones
        return Armado(composicion: comp, video: vc, duracion: fin.seconds)
    }

    /// La vista previa: el mismo armado en un AVPlayerItem.
    @MainActor
    static func vistaPrevia(_ r: R.Rollo) async throws -> (AVPlayerItem, Double) {
        let a = try await armar(r)
        let item = AVPlayerItem(asset: a.composicion)
        item.videoComposition = a.video
        return (item, a.duracion)
    }

    // MARK: - Exportar, Fotos

    /// El archivo final: 1080 × 1920 a 30 cuadros, .mp4, en la carpeta temporal (se comparte o se guarda en Fotos desde ahí).
    @MainActor
    static func exportar(_ r: R.Rollo) async throws -> URL {
        let a = try await armar(r)
        guard let s = AVAssetExportSession(asset: a.composicion, presetName: AVAssetExportPresetHighestQuality) else { throw Falla.exportar("el teléfono no deja exportar") }
        s.videoComposition = a.video
        let salida = FileManager.default.temporaryDirectory.appendingPathComponent("Alma-" + R.nombre(r.numero).replacingOccurrences(of: " ", with: "-") + ".mp4")
        try? FileManager.default.removeItem(at: salida)
        if #available(iOS 18.0, *) {
            try await s.export(to: salida, as: .mp4)
        } else {
            s.outputURL = salida
            s.outputFileType = .mp4
            await s.export()
            if s.status != .completed { throw Falla.exportar(s.error?.localizedDescription ?? "se detuvo") }
        }
        return salida
    }

    /// Guarda el video en Fotos con el permiso de solo agregar (NSPhotoLibraryAddUsageDescription): no lee el carrete.
    static func guardarEnFotos(_ u: URL) async throws {
        let st = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard st == .authorized || st == .limited else { throw Falla.fotos }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: u, options: nil)
        }
    }

    // MARK: - El lienzo negro

    /// Un video negro de 1 s y 64 × 64 que se estira debajo de cada foto. Se hace una vez y queda en la app.
    static func lienzoNegro() async throws -> URL {
        let dir = RollosCamara.raiz.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appendingPathComponent("lienzo-negro.mov")
        if FileManager.default.fileExists(atPath: u.path) { return u }
        let tmp = dir.appendingPathComponent("lienzo-\(UUID().uuidString).mov")
        let w = try AVAssetWriter(outputURL: tmp, fileType: .mov)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
        ])
        entrada.expectsMediaDataInRealTime = false
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrada, sourcePixelBufferAttributes: nil)
        w.add(entrada)
        guard w.startWriting() else { throw Falla.exportar("lienzo") }
        w.startSession(atSourceTime: .zero)
        for k in 0 ..< 30 {
            while !entrada.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, 64, 64, kCVPixelFormatType_32BGRA, nil, &pb)
            guard let b = pb else { throw Falla.exportar("lienzo") }
            CVPixelBufferLockBaseAddress(b, [])
            if let base = CVPixelBufferGetBaseAddress(b) { memset(base, 0, CVPixelBufferGetBytesPerRow(b) * 64) }
            CVPixelBufferUnlockBaseAddress(b, [])
            _ = adaptador.append(b, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 30))
        }
        entrada.markAsFinished()
        w.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        await w.finishWriting()
        guard w.status == .completed else { throw Falla.exportar("lienzo") }
        try? FileManager.default.removeItem(at: u)
        try FileManager.default.moveItem(at: tmp, to: u)
        return u
    }
}

// MARK: - Lo que se pinta encima (look y textos)

/// El look y los textos de un rollo, ya listos para cada cuadro. Lo comparten todas las instrucciones del video.
final class PlanCamara: @unchecked Sendable {
    typealias R = CamaraReglas

    let ajuste: R.AjusteLook
    let gancho: (imagen: CIImage, inicio: Double, fin: Double)?
    let titulo: (imagen: CIImage, inicio: Double, fin: Double)?
    let palabras: [R.Palabra]
    let lineas: [R.LineaSub]
    private var subs: [String: CIImage] = [:]
    private let candado = NSLock()

    init(ajuste: R.AjusteLook, gancho: (CIImage, Double, Double)?, titulo: (CIImage, Double, Double)?, palabras: [R.Palabra]) {
        self.ajuste = ajuste
        self.gancho = gancho.map { (imagen: $0.0, inicio: $0.1, fin: $0.2) }
        self.titulo = titulo.map { (imagen: $0.0, inicio: $0.1, fin: $0.2) }
        self.palabras = palabras
        self.lineas = R.lineas(palabras)
    }

    @MainActor
    static func armar(_ r: R.Rollo, total: Double) -> PlanCamara {
        let tg = R.textoGancho(r.gancho)
        var gancho: (CIImage, Double, Double)?
        if R.validarGancho(tg) == nil, let t = R.tramoGancho(total: total, texto: tg), let img = TextosCamara.gancho(tg) {
            gancho = (img, t.inicio, t.fin)
        }
        var titulo: (CIImage, Double, Double)?
        if R.tituloVisible(r.titulo), let t = R.tramoTitulo(total: total, finGancho: gancho?.2), let img = TextosCamara.titulo(r) {
            titulo = (img, t.inicio, t.fin)
        }
        let ps = R.palabrasEnVideo(r.voz?.palabras ?? [], total: total)
        return PlanCamara(ajuste: r.look.ajuste, gancho: gancho, titulo: titulo, palabras: ps)
    }

    /// La línea de subtítulos del segundo `t` (las palabras ya dichas a la vista; las que faltan guardan su lugar).
    func subtitulo(en t: Double) -> CIImage? {
        guard let s = R.subtitulo(en: t, lineas, palabras) else { return nil }
        let clave = "\(s.indice)-\(s.visibles)"
        candado.lock(); defer { candado.unlock() }
        if let img = subs[clave] { return img }
        let l = lineas[s.indice]
        let ws = Array(palabras[l.desde ..< min(palabras.count, l.desde + l.cuenta)]).map(\.texto)
        guard let img = TextosCamara.subtitulo(ws, visibles: s.visibles) else { return nil }
        if subs.count > 24 { subs.removeAll() }
        subs[clave] = img
        return img
    }
}

/// Los textos del video dibujados como imágenes de 1080 × 1920 (transparentes) con las letras de la app: Montserrat para el
/// gancho y los subtítulos; Cormorant Garamond (normal y cursiva) para los títulos.
enum TextosCamara {
    typealias R = CamaraReglas
    static let lienzo = CGSize(width: R.ancho, height: R.alto)
    static let ambar = UIColor(red: 0xF0 / 255, green: 0xA6 / 255, blue: 0x4A / 255, alpha: 1)

    static func serif(_ t: CGFloat, cursiva: Bool = false) -> UIFont {
        var d = UIFontDescriptor(fontAttributes: [.family: "Cormorant Garamond"])
        if cursiva, let c = d.withSymbolicTraits(.traitItalic) { d = c }
        let f = UIFont(descriptor: d, size: t)
        if f.familyName.lowercased().contains("cormorant") { return f }
        return UIFont(name: cursiva ? "Georgia-Italic" : "Georgia", size: t) ?? .systemFont(ofSize: t)
    }

    static func sans(_ t: CGFloat, _ peso: UIFont.Weight = .semibold) -> UIFont {
        let d = UIFontDescriptor(fontAttributes: [.family: "Montserrat", .traits: [UIFontDescriptor.TraitKey.weight: peso.rawValue]])
        let f = UIFont(descriptor: d, size: t)
        return f.familyName.lowercased().contains("montserrat") ? f : .systemFont(ofSize: t, weight: peso)
    }

    private static func sombra(_ blur: CGFloat = 18, _ alfa: CGFloat = 0.55, color: UIColor = .black) -> NSShadow {
        let s = NSShadow()
        s.shadowColor = color.withAlphaComponent(alfa)
        s.shadowBlurRadius = blur
        s.shadowOffset = CGSize(width: 0, height: 2)
        return s
    }

    private static func attrs(_ f: UIFont, _ color: UIColor = .white, alin: NSTextAlignment = .center, kern: CGFloat = 0,
                              sombra s: NSShadow? = nil) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = alin
        p.lineBreakMode = .byWordWrapping
        var a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: color, .paragraphStyle: p, .shadow: s ?? sombra()]
        if kern != 0 { a[.kern] = kern }
        return a
    }

    private static func imagen(_ dibujar: (CGContext) -> Void) -> CIImage? {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: lienzo, format: fmt).image { c in dibujar(c.cgContext) }
        return img.cgImage.map { CIImage(cgImage: $0) }
    }

    /// Dibuja `s` centrado en x, con su alto real, empezando en `y` (o terminando en `y` si `hastaY`). Devuelve el alto.
    @discardableResult
    private static func centrado(_ s: NSAttributedString, y: CGFloat, ancho: CGFloat = 940, hastaY: Bool = false) -> CGFloat {
        let r = s.boundingRect(with: CGSize(width: ancho, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let alto = ceil(r.height)
        let y0 = hastaY ? y - alto : y
        s.draw(with: CGRect(x: (lienzo.width - ancho) / 2, y: y0, width: ancho, height: alto), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return alto
    }

    /// Una fuente que entra en `ancho` en una línea (la palabra enorme del Cartel).
    private static func cabe(_ texto: String, _ base: CGFloat, ancho: CGFloat, cursiva: Bool = false) -> UIFont {
        var t = base
        while t > 40 {
            let f = serif(t, cursiva: cursiva)
            if (texto as NSString).size(withAttributes: [.font: f]).width <= ancho { return f }
            t -= 10
        }
        return serif(t, cursiva: cursiva)
    }

    /// El gancho: arriba (en el tercio de arriba), letras grandes y claras.
    static func gancho(_ texto: String) -> CIImage? {
        imagen { _ in
            _ = centrado(NSAttributedString(string: texto, attributes: attrs(sans(66, .semibold), sombra: sombra(22, 0.6))), y: 360, ancho: 900)
        }
    }

    /// Una línea de subtítulos, abajo. Las palabras que todavía no se dicen van transparentes (guardan su lugar).
    static func subtitulo(_ ws: [String], visibles: Int) -> CIImage? {
        imagen { _ in
            let s = NSMutableAttributedString()
            for (k, w) in ws.enumerated() {
                let a = attrs(sans(56, .semibold), k < visibles ? .white : .clear, sombra: k < visibles ? sombra(14, 0.7) : NSShadow())
                s.append(NSAttributedString(string: (k == 0 ? "" : " ") + w, attributes: a))
            }
            centrado(s, y: 1640, ancho: 960, hastaY: true)
        }
    }

    /// El título según su plantilla.
    static func titulo(_ r: R.Rollo) -> CIImage? {
        let t = r.titulo
        let chica = t.chica.trimmingCharacters(in: .whitespaces).isEmpty ? R.lineaChica(numero: r.numero, fecha: r.creado) : t.chica.uppercased()
        switch t.plantilla {
        case .sinTitulo:
            return nil
        case .postal:
            // Palabra grande en serif + palabra en cursiva + una línea chica (videos de referencia de Juan).
            return imagen { _ in
                var y: CGFloat = 700
                if !t.grande.isEmpty { y += centrado(NSAttributedString(string: t.grande, attributes: attrs(cabe(t.grande, 200, ancho: 980))), y: y) - 40 }
                if !t.cursiva.isEmpty { y += centrado(NSAttributedString(string: t.cursiva, attributes: attrs(serif(118, cursiva: true))), y: y) + 18 }
                centrado(NSAttributedString(string: chica, attributes: attrs(sans(30, .medium), kern: 9)), y: y)
            }
        case .cartel:
            // Cursiva chica + palabra enorme + línea de lugar.
            return imagen { _ in
                var y: CGFloat = 620
                if !t.cursiva.isEmpty { y += centrado(NSAttributedString(string: t.cursiva, attributes: attrs(serif(72, cursiva: true))), y: y) - 10 }
                if !t.grande.isEmpty { y += centrado(NSAttributedString(string: t.grande.uppercased(), attributes: attrs(cabe(t.grande.uppercased(), 330, ancho: 1000))), y: y) }
                centrado(NSAttributedString(string: chica, attributes: attrs(sans(30, .medium), kern: 11)), y: y + 10)
            }
        case .diario:
            // Una línea, como escrita a mano, en el tercio de abajo.
            return imagen { _ in
                let s = NSAttributedString(string: t.cursiva, attributes: attrs(serif(86, cursiva: true), alin: .left))
                s.draw(with: CGRect(x: 80, y: 1300, width: 920, height: 300), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
        case .fecha:
            // El sello de rollo, abajo a la derecha, como la fecha de las cámaras de película.
            return imagen { _ in
                let sello = R.sello(numero: r.numero, fecha: r.creado)
                let f = UIFont.monospacedSystemFont(ofSize: 44, weight: .semibold)
                let s = NSAttributedString(string: sello, attributes: attrs(f, ambar, alin: .right, kern: 2, sombra: sombra(16, 0.8, color: ambar)))
                s.draw(with: CGRect(x: 60, y: 1740, width: 960, height: 70), options: [.usesLineFragmentOrigin], context: nil)
            }
        }
    }
}

// MARK: - El compositor

/// Una toma en la línea del video: de qué pista sale, cómo viene girada (video) o qué foto pinta.
final class InstruccionCamara: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    enum Fuente { case video(CamaraReglas.Giro), foto(URL) }

    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    let pista: CMPersistentTrackID
    let fuente: Fuente
    let plan: PlanCamara
    private var foto: CIImage?
    private let candado = NSLock()

    init(rango: CMTimeRange, pista: CMPersistentTrackID, fuente: Fuente, plan: PlanCamara) {
        timeRange = rango
        self.pista = pista
        self.fuente = fuente
        self.plan = plan
        if case .video = fuente { requiredSourceTrackIDs = [NSNumber(value: pista)] } else { requiredSourceTrackIDs = [] }
    }

    /// La foto, leída una vez y reducida (lado largo de 2400 px: alcanza para 1080 × 1920 con el acercamiento).
    func imagenFoto() -> CIImage? {
        guard case .foto(let u) = fuente else { return nil }
        candado.lock(); defer { candado.unlock() }
        if foto == nil, let cg = CamaraImagen.reducida(u, lado: 2400) { foto = CIImage(cgImage: cg) }
        return foto
    }
}

/// Pinta cada cuadro: encuadre, acercamiento de las fotos, look con grano y los textos (gancho, subtítulos, título).
final class CompositorCamara: NSObject, AVVideoCompositing, @unchecked Sendable {
    typealias R = CamaraReglas

    private let cola = DispatchQueue(label: "alma.camara.compositor")
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private let lienzo = CGRect(x: 0, y: 0, width: R.ancho, height: R.alto)

    let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA]]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA]]

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ pedido: AVAsynchronousVideoCompositionRequest) {
        cola.async {
            autoreleasepool {
                guard let ins = pedido.videoCompositionInstruction as? InstruccionCamara, let salida = pedido.renderContext.newPixelBuffer() else {
                    pedido.finish(with: NSError(domain: "alma.camara", code: 1)); return
                }
                let img = self.cuadro(pedido, ins)
                let tam = pedido.renderContext.size
                let final = tam.width == self.lienzo.width && tam.height == self.lienzo.height ? img
                    : img.transformed(by: CGAffineTransform(scaleX: tam.width / self.lienzo.width, y: tam.height / self.lienzo.height))
                self.ci.render(final, to: salida, bounds: CGRect(origin: .zero, size: tam), colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
                pedido.finish(withComposedVideoFrame: salida)
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}

    private func cuadro(_ p: AVAsynchronousVideoCompositionRequest, _ ins: InstruccionCamara) -> CIImage {
        let t = p.compositionTime.seconds
        let local = max(0, t - ins.timeRange.start.seconds)
        let negro = CIImage(color: .black).cropped(to: lienzo)
        var base = negro
        switch ins.fuente {
        case .video(let g):
            if let px = p.sourceFrame(byTrackID: ins.pista) { base = encuadrar(CIImage(cvPixelBuffer: px).oriented(orientacion(g)), zoom: 1) }
        case .foto:
            if let f = ins.imagenFoto() { base = encuadrar(f, zoom: R.zoomFoto(t: local, duracion: ins.timeRange.duration.seconds)) }
        }
        var img = look(base.composited(over: negro), ins.plan.ajuste, cuadro: Int(t * Double(R.cuadros)))
        let plan = ins.plan
        if let g = plan.gancho, t >= g.inicio, t < g.fin { img = g.imagen.composited(over: img) }
        if let s = plan.subtitulo(en: t) { img = s.composited(over: img) }
        if let ti = plan.titulo, t >= ti.inicio, t < ti.fin { img = ti.imagen.composited(over: img) }
        return img.cropped(to: lienzo)
    }

    private func orientacion(_ g: R.Giro) -> CGImagePropertyOrientation {
        switch g {
        case .arriba: return .up
        case .derecha: return .right
        case .izquierda: return .left
        case .abajo: return .down
        }
    }

    /// Llena el cuadro vertical sin bandas (CamaraReglas.llenar), con el acercamiento `zoom` desde el centro.
    private func encuadrar(_ i: CIImage, zoom: Double) -> CIImage {
        let e0 = i.extent
        let img = i.transformed(by: CGAffineTransform(translationX: -e0.minX, y: -e0.minY))
        let l = R.llenar(w: Double(e0.width), h: Double(e0.height))
        let e = l.escala * zoom
        let dx = (Double(R.ancho) - Double(e0.width) * e) / 2
        let dy = (Double(R.alto) - Double(e0.height) * e) / 2
        return img.transformed(by: CGAffineTransform(scaleX: e, y: e).concatenating(CGAffineTransform(translationX: dx, y: dy))).cropped(to: lienzo)
    }

    /// El look: calidez y negros levantados (matriz de color), saturación y contraste, viñeta y grano que cambia en cada cuadro.
    private func look(_ i: CIImage, _ a: R.AjusteLook, cuadro: Int) -> CIImage {
        let c = CGFloat(a.calidez), f = CGFloat(a.desvanecido) * 0.08
        let m = CIFilter.colorMatrix()
        m.inputImage = i
        m.rVector = CIVector(x: (1 + 0.10 * c) * (1 - f), y: 0, z: 0, w: 0)
        m.gVector = CIVector(x: 0, y: (1 + 0.02 * c) * (1 - f), z: 0, w: 0)
        m.bVector = CIVector(x: 0, y: 0, z: (1 - 0.14 * c) * (1 - f), w: 0)
        m.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        m.biasVector = CIVector(x: f, y: f, z: f * 0.9, w: 0)
        var img = m.outputImage ?? i

        let cc = CIFilter.colorControls()
        cc.inputImage = img
        cc.saturation = Float(a.saturacion)
        cc.contrast = Float(a.contraste)
        cc.brightness = Float(a.brillo)
        img = cc.outputImage ?? img

        if a.vineta > 0 {
            let v = CIFilter.vignetteEffect()
            v.inputImage = img
            v.center = CGPoint(x: lienzo.midX, y: lienzo.midY)
            v.radius = Float(lienzo.height * 0.62)
            v.intensity = Float(a.vineta * 0.55)
            v.falloff = 0.6
            img = v.outputImage ?? img
        }

        if a.grano > 0, let ruido = CIFilter.randomGenerator().outputImage {
            let g = CGFloat(a.grano)
            let dx = CGFloat((cuadro * 137) % 997), dy = CGFloat((cuadro * 71) % 991)
            let gris = CIFilter.colorMatrix()
            gris.inputImage = ruido.transformed(by: CGAffineTransform(translationX: dx, y: dy).scaledBy(x: 1.4, y: 1.4)).cropped(to: lienzo)
            gris.rVector = CIVector(x: 0, y: g, z: 0, w: 0)
            gris.gVector = CIVector(x: 0, y: g, z: 0, w: 0)
            gris.bVector = CIVector(x: 0, y: g, z: 0, w: 0)
            gris.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            gris.biasVector = CIVector(x: -g / 2, y: -g / 2, z: -g / 2, w: 0)
            if let grano = gris.outputImage {
                let suma = CIFilter.additionCompositing()
                suma.inputImage = grano
                suma.backgroundImage = img
                img = suma.outputImage ?? img
            }
        }
        return img.cropped(to: lienzo)
    }
}
