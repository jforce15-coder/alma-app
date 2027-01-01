import AVFoundation
import CoreImage
import ImageIO
import Photos
import UIKit

/// El video de un rollo (Cámara de Alma, rebanada 1; tiempos y números en CamaraReglas.swift). Uno solo para la vista previa y
/// para el archivo final, así lo que se ve es lo que sale:
///   · AVMutableComposition: las tomas una tras otra con su recorte; cada foto ocupa 2,5 s sobre un «lienzo negro» de 1 s
///     estirado (un video chico que la app hace una vez), así toda la línea tiene cuadros y nada queda sin pintar. Un rollo con
///     fundido (el de una Session) usa dos pistas que se turnan, y las tomas se enciman justo lo que dura el fundido.
///   · Sonido: solo la voz encima (si hay). El sonido de las tomas nunca entra (Juan: «todos los videos sin sonido a menos que
///     le agreguemos alguno»).
///   · Un compositor propio (CompositorCamara) pinta cada cuadro en Core Image: encuadre vertical 1080 × 1920, el acercamiento
///     suave de las fotos, el look con su grano y, en capas, el gancho (0 a 6 s), los subtítulos palabra por palabra y el título.
///     AVVideoCompositionCoreAnimationTool no sirve en la vista previa (AVPlayer): por eso los textos también van en Core Image.
///   · Exportar: 1080 × 1920 a 30 cuadros (.mp4), guardar en Fotos (permiso de solo agregar) y compartir. Los Moments llegan a
///     Fotos solos por la misma puerta (agregarAFotos; MomentsGuardado.swift).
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
        let fundido = r.fundido ?? 0
        let tramos = R.linea(r.tomas, fundido: fundido)
        guard !tramos.isEmpty else { throw Falla.vacio }
        let comp = AVMutableComposition()
        // Con cortes secos, una pista; con fundido, dos que se turnan (la toma 0 en la primera, la 1 en la segunda, la 2 en la primera…).
        var pistas: [AVMutableCompositionTrack] = []
        for _ in 0 ..< (fundido > 0 && tramos.count > 1 ? 2 : 1) {
            guard let p = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Falla.exportar("sin pista de video") }
            pistas.append(p)
        }
        let escala: CMTimeScale = 600
        var infos: [(CapaCamara.Fuente, ReveladoCamara.Plan)] = []
        /// Dónde terminó la última toma puesta y cuánto duró.
        var fin = CMTime.zero, largo = 0.0

        for tr in tramos {
            let toma = r.tomas[tr.indice]
            let u = RollosCamara.archivo(r, toma.archivo)
            // El look de esta toma, con su propia luz (CineReglas): cada una se adapta sola.
            var medida: R.MedidaLuz?
            if r.look == .cine { medida = await medidaDe(toma, u) }
            let revelado = ReveladoCamara.plan(look: r.look, retoque: r.retoque, medida: medida, neutro: toma.neutro == true)
            let pista = pistas[infos.count % pistas.count]
            let cruce = pistas.count > 1 && !infos.isEmpty ? R.cruce(largo, tr.duracion, fundido) : 0
            let inicio = cruce > 0 ? fin - CMTime(seconds: cruce, preferredTimescale: escala) : fin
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
                infos.append((.video(g), revelado))
            case .foto:
                let lienzo = try await lienzoNegro()
                let a = AVURLAsset(url: lienzo)
                guard let fuente = try await a.loadTracks(withMediaType: .video).first else { continue }
                let rango = try await fuente.load(.timeRange)
                try pista.insertTimeRange(rango, of: fuente, at: inicio)
                pista.scaleTimeRange(CMTimeRange(start: inicio, duration: rango.duration),
                                     toDuration: CMTime(seconds: tr.duracion, preferredTimescale: escala))
                infos.append((.foto(u), revelado))
            }
            fin = pista.timeRange.end
            largo = (fin - inicio).seconds
        }

        // Los tiempos de cada instrucción salen de los tramos que de verdad quedaron en las pistas.
        let puestos = pistas.map { p in p.segments.filter { !$0.isEmpty }.map(\.timeMapping.target) }
        guard !infos.isEmpty, puestos.indices.allSatisfy({ puestos[$0].count == (infos.count + pistas.count - 1 - $0) / pistas.count }) else { throw Falla.exportar("las tomas no se pudieron leer") }
        let capas: [CapaCamara] = infos.indices.map { k in
            let n = k % pistas.count
            return CapaCamara(rango: puestos[n][k / pistas.count], pista: pistas[n].trackID, fuente: infos[k].0, revelado: infos[k].1)
        }
        let plan = PlanCamara.armar(r, total: fin.seconds)
        // Cada toma sola y, entre dos que se enciman, un tramo con las dos: juntos cubren todo el video, sin huecos.
        var instrucciones: [InstruccionCamara] = []
        for k in capas.indices {
            let c = capas[k].rango
            let sigue = k + 1 < capas.count ? capas[k + 1] : nil
            let desde = k > 0 ? CMTimeMaximum(c.start, capas[k - 1].rango.end) : c.start
            let hasta = sigue.map { CMTimeMinimum(c.end, $0.rango.start) } ?? c.end
            if hasta > desde { instrucciones.append(InstruccionCamara(rango: CMTimeRange(start: desde, end: hasta), capas: [capas[k]], plan: plan)) }
            if let sigue, sigue.rango.start < c.end {
                instrucciones.append(InstruccionCamara(rango: CMTimeRange(start: sigue.rango.start, end: c.end), capas: [capas[k], sigue], plan: plan))
            }
        }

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
        ReveladoCamara.color709(vc)
        return Armado(composicion: comp, video: vc, duracion: fin.seconds)
    }

    /// La luz medida de cada toma que no la trae (fotos, videos y Moments de antes), para no medirla en cada armado.
    @MainActor private static var medidas: [String: R.MedidaLuz] = [:]

    @MainActor
    private static func medidaDe(_ t: R.Toma, _ u: URL) async -> R.MedidaLuz {
        if let m = t.medida { return m }
        let clave = "\(t.id.uuidString)-\(Int(t.inicio * 10))-\(Int(t.fin * 10))"
        if let m = medidas[clave] { return m }
        let m = await ReveladoCamara.medir(u, tipo: t.tipo, desde: t.inicio, hasta: t.fin)
        medidas[clave] = m
        return m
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
        let salida = FileManager.default.temporaryDirectory.appendingPathComponent("Alma-" + R.nombre(r).replacingOccurrences(of: " ", with: "-") + ".mp4")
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
        _ = try await agregarAFotos(u)
    }

    /// Lo que la persona ya dijo de Fotos, sin preguntarle nada.
    static func permisoFotos() -> MomentsGuardadoReglas.Permiso {
        let agregar = PHPhotoLibrary.authorizationStatus(for: .addOnly), todo = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if [agregar, todo].contains(where: { $0 == .authorized || $0 == .limited }) { return .si }
        return agregar == .notDetermined ? .sinPreguntar : .no
    }

    /// La única puerta de la Cámara a Fotos: agrega el video y devuelve su identificador. `fecha`: cuándo se grabó. `album`:
    /// además, en ese álbum, solo si la persona ya dio el acceso completo (Ordenar el teléfono); aquí nunca se pide. `mover`: el
    /// archivo es temporal y Fotos se lo queda en vez de copiarlo.
    static func agregarAFotos(_ u: URL, fecha: Date? = nil, album: String? = nil, mover: Bool = false) async throws -> String {
        guard let album, PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else {
            return try await ponerEnFotos(u, fecha: fecha, album: nil, mover: mover)
        }
        do { return try await ponerEnFotos(u, fecha: fecha, album: album, mover: mover) } catch {
            // Sin el álbum, antes que sin el Moment.
            return try await ponerEnFotos(u, fecha: fecha, album: nil, mover: mover)
        }
    }

    private static func ponerEnFotos(_ u: URL, fecha: Date?, album titulo: String?, mover: Bool) async throws -> String {
        final class Hecha: @unchecked Sendable { var id = "" }
        let hecha = Hecha()
        try await PHPhotoLibrary.shared().performChanges {
            let pide = PHAssetCreationRequest.forAsset()
            if let fecha { pide.creationDate = fecha }
            let como = PHAssetResourceCreationOptions()
            como.shouldMoveFile = mover
            pide.addResource(with: .video, fileURL: u, options: como)
            guard let nueva = pide.placeholderForCreatedAsset else { return }
            hecha.id = nueva.localIdentifier
            guard let titulo else { return }
            var hay: PHAssetCollection?
            PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { a, _, alto in
                if a.localizedTitle == titulo { hay = a; alto.pointee = true }
            }
            let cambio = hay.flatMap { PHAssetCollectionChangeRequest(for: $0) }
                ?? PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: titulo)
            cambio.addAssets([nueva] as NSArray)
        }
        return hecha.id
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

// MARK: - Lo que se pinta encima (textos)

/// Los textos de un rollo, ya listos para cada cuadro. Lo comparten todas las instrucciones del video.
final class PlanCamara: @unchecked Sendable {
    typealias R = CamaraReglas

    let gancho: (imagen: CIImage, inicio: Double, fin: Double)?
    let titulo: (imagen: CIImage, inicio: Double, fin: Double)?
    /// La portada y la firma de la plantilla Editorial (EditorialCamara.swift): entran y salen suave.
    let portada: (imagen: CIImage, inicio: Double, fin: Double)?
    let firma: (imagen: CIImage, inicio: Double, fin: Double)?
    let palabras: [R.Palabra]
    let lineas: [R.LineaSub]
    private var subs: [String: CIImage] = [:]
    private let candado = NSLock()

    init(gancho: (CIImage, Double, Double)?, titulo: (CIImage, Double, Double)?, portada: (CIImage, Double, Double)?,
         firma: (CIImage, Double, Double)?, palabras: [R.Palabra]) {
        self.portada = portada.map { (imagen: $0.0, inicio: $0.1, fin: $0.2) }
        self.firma = firma.map { (imagen: $0.0, inicio: $0.1, fin: $0.2) }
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
        var titulo: (CIImage, Double, Double)?, portada: (CIImage, Double, Double)?, firma: (CIImage, Double, Double)?
        if r.titulo.plantilla == .editorial {
            if R.tituloVisible(r.titulo) {
                if let t = R.tramoPortada(total: total, conGancho: gancho != nil), let img = EditorialCamara.portada(r) { portada = (img, t.inicio, t.fin) }
                if let t = R.tramoFirma(total: total, finGancho: gancho?.2), let img = EditorialCamara.firma(r) { firma = (img, t.inicio, t.fin) }
            }
        } else if R.tituloVisible(r.titulo), let t = R.tramoTitulo(total: total, finGancho: gancho?.2), let img = TextosCamara.titulo(r) {
            titulo = (img, t.inicio, t.fin)
        }
        let ps = R.palabrasEnVideo(r.voz?.palabras ?? [], total: total)
        return PlanCamara(gancho: gancho, titulo: titulo, portada: portada, firma: firma, palabras: ps)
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

    static func imagen(_ dibujar: (CGContext) -> Void) -> CIImage? {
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
        case .sinTitulo, .editorial:   // la Editorial pinta su portada y su firma aparte (EditorialCamara)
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

/// Una toma puesta en la línea del video: de qué pista sale, cómo viene girada (video) o qué foto pinta, y todo su tiempo.
final class CapaCamara: @unchecked Sendable {
    enum Fuente { case video(CamaraReglas.Giro), foto(URL) }

    let rango: CMTimeRange
    let pista: CMPersistentTrackID
    let fuente: Fuente
    let revelado: ReveladoCamara.Plan
    private var foto: CIImage?
    private let candado = NSLock()

    init(rango: CMTimeRange, pista: CMPersistentTrackID, fuente: Fuente, revelado: ReveladoCamara.Plan) {
        self.rango = rango
        self.pista = pista
        self.fuente = fuente
        self.revelado = revelado
    }

    /// La foto, leída una vez y reducida (lado largo de 2400 px: alcanza para 1080 × 1920 con el acercamiento).
    func imagenFoto() -> CIImage? {
        guard case .foto(let u) = fuente else { return nil }
        candado.lock(); defer { candado.unlock() }
        if foto == nil, let cg = CamaraImagen.reducida(u, lado: 2400) { foto = CIImage(cgImage: cg) }
        return foto
    }
}

/// Un tramo del video: una toma, o dos mientras una se funde en la otra.
final class InstruccionCamara: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    let capas: [CapaCamara]
    let plan: PlanCamara

    init(rango: CMTimeRange, capas: [CapaCamara], plan: PlanCamara) {
        timeRange = rango
        self.capas = capas
        self.plan = plan
        requiredSourceTrackIDs = capas.compactMap { c -> NSValue? in
            if case .video = c.fuente { return NSNumber(value: c.pista) }
            return nil
        }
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
                // El cuadro se escribe en el mismo color en que se va a leer (Rec. 709): sin esto los tonos medios se corrían.
                ReveladoCamara.color709(salida)
                let espacio = CIImage(cvPixelBuffer: salida).colorSpace ?? CGColorSpace(name: CGColorSpace.itur_709)
                self.ci.render(final, to: salida, bounds: CGRect(origin: .zero, size: tam), colorSpace: espacio)
                pedido.finish(withComposedVideoFrame: salida)
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}

    private func cuadro(_ p: AVAsynchronousVideoCompositionRequest, _ ins: InstruccionCamara) -> CIImage {
        let t = p.compositionTime.seconds
        var img = CIImage(color: .black).cropped(to: lienzo)
        for (k, c) in ins.capas.enumerated() {
            let toma = revelar(p, c, t)
            // La segunda capa es la toma que entra: se funde encima de la que sale.
            let mezcla = k == 0 ? 1 : R.suave((t - ins.timeRange.start.seconds) / max(0.01, ins.timeRange.duration.seconds))
            img = mezcla >= 1 ? toma : EditorialCamara.alfa(toma, mezcla).composited(over: img)
        }
        let plan = ins.plan
        if let g = plan.gancho, t >= g.inicio, t < g.fin { img = g.imagen.composited(over: img) }
        if let s = plan.subtitulo(en: t) { img = s.composited(over: img) }
        if let ti = plan.titulo, t >= ti.inicio, t < ti.fin { img = ti.imagen.composited(over: img) }
        if let po = plan.portada, t < po.fin { img = EditorialCamara.alfa(po.imagen, R.opacidadPortada(t, inicio: po.inicio, fin: po.fin)).composited(over: img) }
        if let f = plan.firma, t >= f.inicio { img = EditorialCamara.alfa(f.imagen, R.opacidadFirma(t, inicio: f.inicio, fin: f.fin)).composited(over: img) }
        return img.cropped(to: lienzo)
    }

    /// Una toma encuadrada y con su look, en el segundo `t` del video.
    private func revelar(_ p: AVAsynchronousVideoCompositionRequest, _ c: CapaCamara, _ t: Double) -> CIImage {
        let negro = CIImage(color: .black).cropped(to: lienzo)
        var base = negro
        switch c.fuente {
        case .video(let g):
            if let px = p.sourceFrame(byTrackID: c.pista) { base = encuadrar(CIImage(cvPixelBuffer: px).oriented(orientacion(g)), zoom: 1) }
        case .foto:
            if let f = c.imagenFoto() { base = encuadrar(f, zoom: R.zoomFoto(t: max(0, t - c.rango.start.seconds), duracion: c.rango.duration.seconds)) }
        }
        return ReveladoCamara.aplicar(base.composited(over: negro), c.revelado, marco: lienzo, cuadro: Int(t * Double(R.cuadros)))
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
}
