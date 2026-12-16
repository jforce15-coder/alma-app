import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Los rollos de la Cámara de Alma (lógica en CamaraReglas.swift). Cada rollo es una carpeta privada dentro de la app
/// (Application Support/Camara/Rollos/<id>/ con rollo.json, sus tomas y la voz): nunca va a la nube ni al respaldo de iCloud
/// (isExcludedFromBackup) y nada sale del teléfono. Solo el video final va al carrete o a compartir (CamaraVideo.swift).
/// Importar usa el selector de fotos del sistema (PhotosPicker): no pide permiso para leer todo el carrete y las tomas se copian
/// al rollo, así quedan aunque se borren del carrete.
@MainActor
final class RollosCamara: ObservableObject {
    static let shared = RollosCamara()
    typealias R = CamaraReglas

    @Published private(set) var rollos: [R.Rollo] = []
    /// «Importando 2 de 5…» mientras se copian las tomas.
    @Published var importando: String?

    private init() { cargar() }

    // MARK: - Carpetas

    nonisolated static var raiz: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Camara/Rollos", isDirectory: true)
    }

    nonisolated static func carpeta(_ id: UUID) -> URL { raiz.appendingPathComponent(id.uuidString, isDirectory: true) }

    nonisolated static func archivo(_ r: R.Rollo, _ nombre: String) -> URL { carpeta(r.id).appendingPathComponent(nombre) }

    /// La carpeta existe y queda fuera del respaldo de iCloud (las tomas son privadas, solo en este teléfono).
    nonisolated private static func asegurar(_ u: URL) {
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        var w = u
        try? w.setResourceValues(v)
    }

    // MARK: - Leer y guardar

    private func cargar() {
        let fm = FileManager.default
        Self.asegurar(Self.raiz)
        let dirs = (try? fm.contentsOfDirectory(at: Self.raiz, includingPropertiesForKeys: nil)) ?? []
        let dec = JSONDecoder()
        let leidos = dirs.compactMap { d -> R.Rollo? in
            guard let data = try? Data(contentsOf: d.appendingPathComponent("rollo.json")) else { return nil }
            return try? dec.decode(R.Rollo.self, from: data)
        }
        // Los rollos vacíos que quedaron de antes (la lista vieja con «Nuevo rollo») no se acumulan (Juan, 14-dic-2026).
        for r in leidos where R.vacio(r) { try? fm.removeItem(at: Self.carpeta(r.id)) }
        rollos = leidos.filter { !R.vacio($0) }.sorted { $0.numero > $1.numero }
    }

    private func escribir(_ r: R.Rollo) {
        let d = Self.carpeta(r.id)
        Self.asegurar(Self.raiz)
        Self.asegurar(d)
        if let data = try? JSONEncoder().encode(r) {
            try? data.write(to: d.appendingPathComponent("rollo.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func rollo(_ id: UUID) -> R.Rollo? { rollos.first { $0.id == id } }

    /// Guarda un cambio del rollo (orden, recorte, mood, look, gancho, voz, título). Un rollo nuevo se escribe en el teléfono
    /// recién con su primera toma (CamaraReglas.seEscribe); antes vive solo en memoria.
    func guardar(_ r: R.Rollo) {
        guard let i = rollos.firstIndex(where: { $0.id == r.id }) else { return }
        rollos[i] = r
        guard R.seEscribe(r, nuevo: nuevos.contains(r.id)) else { return }
        nuevos.remove(r.id)
        escribir(r)
    }

    func cambiar(_ id: UUID, _ f: (inout R.Rollo) -> Void) {
        guard var r = rollo(id) else { return }
        f(&r)
        guardar(r)
    }

    // MARK: - Nuevo, soltar, borrar

    /// Los rollos nuevos que todavía no tienen tomas: viven solo en memoria (no se escriben) hasta su primera toma.
    private var nuevos: Set<UUID> = []

    /// Un rollo nuevo para la Cámara que se abre (o para «Rollo nuevo» en el chip): en memoria, sin escribir nada todavía.
    func nuevo() -> R.Rollo {
        let r = R.Rollo(numero: R.siguienteNumero(rollos.map(\.numero)), creado: Date())
        rollos.insert(r, at: 0)
        nuevos.insert(r.id)
        return r
    }

    /// ¿Es el rollo nuevo de esta vez (sin tomas todavía)?
    func esNuevo(_ id: UUID) -> Bool { nuevos.contains(id) }

    /// Al salir de la Cámara o cambiar de rollo: si quedó vacío, no se queda (ni en la lista ni en el teléfono).
    func soltarSiVacio(_ id: UUID) {
        guard let r = rollo(id), R.vacio(r) else { return }
        borrar(id)
    }

    func borrar(_ id: UUID) {
        rollos.removeAll { $0.id == id }
        nuevos.remove(id)
        try? FileManager.default.removeItem(at: Self.carpeta(id))
    }

    func borrarToma(_ rolloId: UUID, _ tomaId: UUID) {
        guard var r = rollo(rolloId), let t = r.tomas.first(where: { $0.id == tomaId }) else { return }
        r.tomas.removeAll { $0.id == tomaId }
        try? FileManager.default.removeItem(at: Self.archivo(r, t.archivo))
        guardar(r)
    }

    /// Quita la voz del rollo (y su audio).
    func quitarVoz(_ rolloId: UUID) {
        guard var r = rollo(rolloId), let v = r.voz else { return }
        try? FileManager.default.removeItem(at: Self.archivo(r, v.archivo))
        r.voz = nil
        guardar(r)
    }

    // MARK: - Importar del carrete

    /// Copia al rollo las fotos y los videos elegidos en el selector del sistema, en el orden en que se eligieron.
    func importar(_ items: [PhotosPickerItem], a rolloId: UUID) async {
        guard let r0 = rollo(rolloId) else { return }
        let dir = Self.carpeta(r0.id)
        Self.asegurar(dir)
        var nuevas: [R.Toma] = []
        for (k, item) in items.enumerated() {
            importando = items.count > 1 ? "Importando \(k + 1) de \(items.count)…" : "Importando…"
            let id = UUID()
            let esVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) || $0.conforms(to: .video) }
            if esVideo {
                guard let v = try? await item.loadTransferable(type: VideoImportado.self) else { continue }
                let nombre = "toma-\(id.uuidString).\(v.url.pathExtension.isEmpty ? "mov" : v.url.pathExtension.lowercased())"
                let destino = dir.appendingPathComponent(nombre)
                do { try FileManager.default.moveItem(at: v.url, to: destino) } catch { continue }
                let dur = (try? await AVURLAsset(url: destino).load(.duration).seconds) ?? 0
                guard dur.isFinite, dur > 0 else { try? FileManager.default.removeItem(at: destino); continue }
                nuevas.append(R.nuevaToma(id: id, tipo: .video, archivo: nombre, duracion: dur, mood: rollo(rolloId)?.mood ?? .nostalgia))
            } else {
                guard let data = try? await item.loadTransferable(type: Data.self), UIImage(data: data) != nil else { continue }
                let ext = item.supportedContentTypes.first(where: { $0.conforms(to: .image) })?.preferredFilenameExtension ?? "jpg"
                let nombre = "toma-\(id.uuidString).\(ext)"
                guard (try? data.write(to: dir.appendingPathComponent(nombre), options: .atomic)) != nil else { continue }
                nuevas.append(R.nuevaToma(id: id, tipo: .foto, archivo: nombre, duracion: 0, mood: .nostalgia))
            }
        }
        importando = nil
        guard !nuevas.isEmpty else { return }
        cambiar(rolloId) { $0.tomas.append(contentsOf: nuevas) }
    }

    // MARK: - Lo que graba la cámara en vivo (rebanada 2, CamaraEnVivo.swift)

    /// Una foto, un video o un Moment recién hecho entra como toma al rollo abierto, igual que las importadas: el archivo se
    /// mueve a la carpeta del rollo (privada, fuera del respaldo de iCloud). Un video toma la ventana del Mood; un Moment entra
    /// entero (CamaraReglas.tomaMoment). Devuelve la toma, o nil si el archivo no sirvió (y entonces se borra).
    @discardableResult
    func agregar(_ origen: URL, tipo: R.TipoToma, momento: Bool = false, a rolloId: UUID) async -> R.Toma? {
        guard let r0 = rollo(rolloId) else { try? FileManager.default.removeItem(at: origen); return nil }
        let dir = Self.carpeta(r0.id)
        Self.asegurar(dir)
        let id = UUID()
        let ext = origen.pathExtension.isEmpty ? (tipo == .foto ? "jpg" : "mov") : origen.pathExtension.lowercased()
        let nombre = (momento ? "moment-" : "toma-") + id.uuidString + "." + ext
        let destino = dir.appendingPathComponent(nombre)
        do { try FileManager.default.moveItem(at: origen, to: destino) } catch { try? FileManager.default.removeItem(at: origen); return nil }
        let toma: R.Toma
        if tipo == .foto {
            guard let src = CGImageSourceCreateWithURL(destino as CFURL, nil), CGImageSourceGetCount(src) > 0 else { try? FileManager.default.removeItem(at: destino); return nil }
            toma = R.nuevaToma(id: id, tipo: .foto, archivo: nombre, duracion: 0, mood: r0.mood)
        } else {
            let dur = (try? await AVURLAsset(url: destino).load(.duration).seconds) ?? 0
            guard dur.isFinite, dur > 0 else { try? FileManager.default.removeItem(at: destino); return nil }
            toma = momento ? R.tomaMoment(id: id, archivo: nombre, duracion: dur)
                           : R.nuevaToma(id: id, tipo: .video, archivo: nombre, duracion: dur, mood: rollo(rolloId)?.mood ?? r0.mood)
        }
        guard rollo(rolloId) != nil else { try? FileManager.default.removeItem(at: destino); return nil }
        cambiar(rolloId) { $0.tomas.append(toma) }
        return toma
    }

    // MARK: - Recopilado (RecopiladoReglas.swift)

    /// Arma un Recopilado: un rollo nuevo con los Moments escogidos, en ese orden, que se edita como cualquier rollo. Cada archivo
    /// se enlaza (enlace duro: no ocupa más espacio) y, si no se puede, se copia. Los Moments de origen no se mueven ni se
    /// borran; borrar uno de los dos rollos no toca el archivo del otro. Devuelve nil si quedaron menos de dos.
    func recopilar(_ elegidos: [RecopiladoReglas.Elegible]) async -> R.Rollo? {
        guard RecopiladoReglas.puedeArmar(elegidos.map(\.id)) else { return nil }
        let id = UUID()
        let dir = Self.carpeta(id)
        Self.asegurar(Self.raiz)
        Self.asegurar(dir)
        let pares = elegidos.map { (Self.archivo($0.rollo, $0.toma.archivo), dir.appendingPathComponent($0.toma.archivo)) }
        // Enlazar o copiar fuera del hilo de la pantalla (copiar un video puede tardar).
        let listos: [Bool] = await Task.detached(priority: .userInitiated) { () -> [Bool] in
            let fm = FileManager.default
            return pares.map { par -> Bool in
                let (origen, destino) = par
                if (try? fm.linkItem(at: origen, to: destino)) != nil { return true }
                return (try? fm.copyItem(at: origen, to: destino)) != nil
            }
        }.value
        let quedan = zip(elegidos, listos).filter { $0.1 }.map { $0.0 }
        guard RecopiladoReglas.puedeArmar(quedan.map(\.id)) else {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
        let r = RecopiladoReglas.armar(quedan, id: id, numero: R.siguienteNumero(rollos.map(\.numero)), creado: Date())
        rollos.insert(r, at: 0)
        escribir(r)
        return r
    }

    /// Cuándo se grabó una toma: la fecha de su archivo (para poner el Moment más nuevo primero al escoger).
    nonisolated static func fecha(_ r: R.Rollo, _ t: R.Toma) -> Date? {
        let a = try? FileManager.default.attributesOfItem(atPath: archivo(r, t.archivo).path)
        return (a?[.creationDate] as? Date) ?? (a?[.modificationDate] as? Date)
    }

    // MARK: - Miniaturas

    private var miniaturas: [String: UIImage] = [:]

    /// La miniatura de una toma (del cuadro de inicio del recorte, en un video). Se guarda en memoria mientras la app vive.
    func miniatura(_ r: R.Rollo, _ t: R.Toma) async -> UIImage? {
        let clave = t.id.uuidString + (t.tipo == .video ? "-\(Int(t.inicio * 10))" : "")
        if let m = miniaturas[clave] { return m }
        let u = Self.archivo(r, t.archivo)
        let img: UIImage?
        if t.tipo == .foto {
            img = await Task.detached(priority: .utility) { CamaraImagen.reducida(u, lado: 360).map { UIImage(cgImage: $0) } }.value
        } else {
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
            g.appliesPreferredTrackTransform = true
            g.maximumSize = CGSize(width: 360, height: 360)
            let cg = try? await g.image(at: CMTime(seconds: t.inicio, preferredTimescale: 600)).image
            img = cg.map { UIImage(cgImage: $0) }
        }
        if let img { miniaturas[clave] = img }
        return img
    }
}

/// Un video que llega del selector de fotos: se copia antes de que iOS borre su archivo temporal.
struct VideoImportado: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { v in SentTransferredFile(v.url) } importing: { recibido in
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString).\(recibido.file.pathExtension)")
            try FileManager.default.copyItem(at: recibido.file, to: tmp)
            return VideoImportado(url: tmp)
        }
    }
}

/// Leer fotos sin cargarlas enteras en memoria (una foto del iPhone pesa 12 MP o más): ya derechas según su orientación.
enum CamaraImagen {
    static func reducida(_ u: URL, lado: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
        let op: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: lado,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, op as CFDictionary)
    }
}
