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

    /// Los Moments recién grabados que todavía no están en su rollo (MomentsGuardado.swift), junto a los rollos.
    nonisolated static var porGuardar: URL { raiz.deletingLastPathComponent().appendingPathComponent("PorGuardar", isDirectory: true) }

    /// Las carpetas de rollos que no se pudieron leer (revivir), enteras y fuera de la lista: nada se escribe encima ni se borra.
    nonisolated static var sinLeer: URL { raiz.deletingLastPathComponent().appendingPathComponent("RollosSinLeer", isDirectory: true) }

    nonisolated static func carpeta(_ id: UUID) -> URL { raiz.appendingPathComponent(id.uuidString, isDirectory: true) }

    nonisolated static func archivo(_ r: R.Rollo, _ nombre: String) -> URL { carpeta(r.id).appendingPathComponent(nombre) }

    /// La carpeta existe y queda fuera del respaldo de iCloud (las tomas son privadas, solo en este teléfono).
    nonisolated static func asegurar(_ u: URL) {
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

    /// Escribe el rollo en el teléfono y dice si se pudo.
    @discardableResult
    private func escribir(_ r: R.Rollo) -> Bool {
        let d = Self.carpeta(r.id)
        Self.asegurar(Self.raiz)
        Self.asegurar(d)
        guard let data = try? JSONEncoder().encode(r) else { return false }
        return (try? data.write(to: d.appendingPathComponent("rollo.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    /// ¿La toma quedó en el teléfono (su archivo y su rollo escrito)? Si el rollo no alcanzó a escribirse, lo intenta otra vez.
    func quedoEscrita(_ tomaId: UUID, en rolloId: UUID) -> Bool {
        guard let r = rollo(rolloId), let t = r.tomas.first(where: { $0.id == tomaId }) else { return false }
        func quedo() -> Bool {
            let data = try? Data(contentsOf: Self.carpeta(rolloId).appendingPathComponent("rollo.json"))
            return MomentsGuardadoReglas.quedo(t, escrito: data.flatMap { try? JSONDecoder().decode(R.Rollo.self, from: $0) },
                                               hayArchivo: FileManager.default.fileExists(atPath: Self.archivo(r, t.archivo).path))
        }
        return quedo() || (guardar(r) && quedo())
    }

    /// Quita lo que dejó en la carpeta del rollo un intento que se cortó antes de anotar la toma. Si ya está anotada, no toca nada.
    func barrerRestos(_ tomaId: UUID, en rolloId: UUID) {
        guard rollo(rolloId)?.tomas.contains(where: { $0.id == tomaId }) != true else { return }
        let dir = Self.carpeta(rolloId), fm = FileManager.default
        for n in MomentsGuardadoReglas.restos(tomaId, en: (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []) {
            try? fm.removeItem(at: dir.appendingPathComponent(n))
        }
    }

    func rollo(_ id: UUID) -> R.Rollo? { rollos.first { $0.id == id } }

    /// Guarda un cambio del rollo (orden, recorte, mood, look, gancho, voz, título). Un rollo nuevo se escribe en el teléfono
    /// recién con su primera toma (CamaraReglas.seEscribe); antes vive solo en memoria. Dice si quedó escrito.
    @discardableResult
    func guardar(_ r: R.Rollo) -> Bool {
        guard let i = rollos.firstIndex(where: { $0.id == r.id }) else { return false }
        rollos[i] = r
        guard R.seEscribe(r, nuevo: nuevos.contains(r.id)), escribir(r) else { return false }
        nuevos.remove(r.id)
        return true
    }

    @discardableResult
    func cambiar(_ id: UUID, _ f: (inout R.Rollo) -> Void) -> Bool {
        guard var r = rollo(id) else { return false }
        f(&r)
        return guardar(r)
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

    /// El rollo al que va un Moment apartado: si ya no está (era nuevo y la app se cerró antes de su primera toma), se hace otra
    /// vez con su mismo id, así todos los de ese día quedan juntos. Como todo rollo nuevo, se escribe con su primera toma.
    /// Si en el teléfono hay uno escrito con ese id, sigue ese; si no se puede leer, su carpeta se aparta entera. false: no se
    /// pudo apartar, y entonces no se toca nada.
    func revivir(_ id: UUID, creado: Date, look: R.Look?, retoque: R.Retoque?) -> Bool {
        guard rollo(id) == nil else { return true }
        let fm = FileManager.default, dir = Self.carpeta(id), escrito = dir.appendingPathComponent("rollo.json")
        switch MomentsGuardadoReglas.alRevivir(id, hayEscrito: fm.fileExists(atPath: escrito.path), datos: try? Data(contentsOf: escrito)) {
        case .nuevo: break
        case .seguir(let r):
            rollos.insert(r, at: rollos.firstIndex { $0.numero < r.numero } ?? rollos.endIndex)
            return true
        case .apartar:
            Self.asegurar(Self.sinLeer)
            let aparte = Self.sinLeer.appendingPathComponent(id.uuidString + "-" + UUID().uuidString, isDirectory: true)
            guard (try? fm.moveItem(at: dir, to: aparte)) != nil else { return false }
        }
        var r = R.Rollo(id: id, numero: R.siguienteNumero(rollos.map(\.numero)), creado: creado)
        if let look { r.look = look }
        r.retoque = retoque
        rollos.insert(r, at: 0)
        nuevos.insert(id)
        return true
    }

    /// El Moment ya está en Fotos: lo recuerda su toma en todos los rollos donde está (el suyo y los Recopilados).
    func enFotos(_ tomaId: UUID, _ identificador: String) {
        for r in rollos where r.tomas.contains(where: { $0.id == tomaId }) {
            cambiar(r.id) { r in
                for i in r.tomas.indices where r.tomas[i].id == tomaId { r.tomas[i].enFotos = identificador }
            }
        }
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
        if let b = t.base { try? FileManager.default.removeItem(at: Self.archivo(r, b.archivo)) }
        if let raw = t.raw { try? FileManager.default.removeItem(at: Self.archivo(r, raw)) }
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
    /// entero (CamaraReglas.tomaMoment). Devuelve la toma, o nil si el archivo no sirvió (y entonces se borra). `fecha`: cuándo se
    /// grabó, si no fue ahora (queda como la fecha del archivo; la lee `fecha(_:_:)`).
    @discardableResult
    func agregar(_ origen: URL, tipo: R.TipoToma, momento: Bool = false, a rolloId: UUID, id: UUID = UUID(), fecha: Date? = nil) async -> R.Toma? {
        guard let r0 = rollo(rolloId) else { try? FileManager.default.removeItem(at: origen); return nil }
        // Ya entró (un segundo intento del mismo Moment): no se repite.
        if let ya = r0.tomas.first(where: { $0.id == id }) { try? FileManager.default.removeItem(at: origen); return ya }
        let dir = Self.carpeta(r0.id)
        Self.asegurar(dir)
        let ext = origen.pathExtension.isEmpty ? (tipo == .foto ? "jpg" : "mov") : origen.pathExtension.lowercased()
        let nombre = (momento ? "moment-" : "toma-") + id.uuidString + "." + ext
        let destino = dir.appendingPathComponent(nombre)
        // Lo que dejó un intento que se cortó antes de anotarse en el rollo.
        barrerRestos(id, en: rolloId)
        do { try FileManager.default.moveItem(at: origen, to: destino) } catch { try? FileManager.default.removeItem(at: origen); return nil }
        if let fecha { try? FileManager.default.setAttributes([.creationDate: fecha], ofItemAtPath: destino.path) }
        var toma: R.Toma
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
        if momento { toma.zona = TimeZone.current.identifier }
        cambiar(rolloId) { $0.tomas.append(toma) }
        return toma
    }

    /// El RAW de una foto recién agregada queda a su lado, en el rollo.
    func guardarRaw(_ origen: URL, _ rolloId: UUID, _ tomaId: UUID) {
        let nombre = "raw-" + tomaId.uuidString + ".dng"
        guard let r = rollo(rolloId), r.tomas.contains(where: { $0.id == tomaId }),
              (try? FileManager.default.moveItem(at: origen, to: Self.archivo(r, nombre))) != nil else {
            try? FileManager.default.removeItem(at: origen)
            return
        }
        cambiar(rolloId) { r in
            if let i = r.tomas.firstIndex(where: { $0.id == tomaId }) { r.tomas[i].raw = nombre }
        }
    }

    /// El Moment recién agregado se guardó sin color encima: queda su luz medida y, si cupo, su grabación base al lado.
    func neutro(_ rolloId: UUID, _ tomaId: UUID, medida: R.MedidaLuz?, base: (url: URL, base: R.Base)?) {
        guard let r = rollo(rolloId), r.tomas.contains(where: { $0.id == tomaId }) else {
            if let base { try? FileManager.default.removeItem(at: base.url) }
            return
        }
        var b = base?.base
        if let base {
            b?.archivo = "base-" + tomaId.uuidString + ".mov"
            try? FileManager.default.removeItem(at: Self.archivo(r, b?.archivo ?? ""))   // la de un intento anterior
            do { try FileManager.default.moveItem(at: base.url, to: Self.archivo(r, b?.archivo ?? "")) } catch {
                try? FileManager.default.removeItem(at: base.url)
                b = nil
            }
        }
        cambiar(rolloId) { r in
            guard let i = r.tomas.firstIndex(where: { $0.id == tomaId }) else { return }
            r.tomas[i].neutro = true
            r.tomas[i].medida = medida
            r.tomas[i].base = b
        }
    }

    /// ¿Cabe otra grabación base de `nueva` bytes? Suma las de todos los rollos y mira lo libre del teléfono.
    static func cabeBase(_ nueva: Int64) -> Bool {
        let fm = FileManager.default
        var usado: Int64 = 0
        if let e = fm.enumerator(at: raiz, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let u as URL in e where u.lastPathComponent.hasPrefix("base-") {
                usado += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
        }
        return R.cabeBase(usado: usado, nueva: nueva, libre: libre() ?? 0)
    }

    /// Lo libre en el teléfono, en bytes (nil si no se pudo leer).
    nonisolated static func libre() -> Int64? {
        (try? raiz.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }

    // MARK: - Recopilado (RecopiladoReglas.swift)

    /// Arma un Recopilado: un rollo nuevo con los Moments escogidos, en ese orden, que se edita como cualquier rollo. Cada archivo
    /// se enlaza (enlace duro: no ocupa más espacio) y, si no se puede, se copia. Los Moments de origen no se mueven ni se
    /// borran; borrar uno de los dos rollos no toca el archivo del otro. Devuelve nil si quedaron menos de `minimo` o si el rollo no
    /// quedó escrito en el teléfono (tras dos intentos): entonces no sale en la lista y no se borra nada. `vestir` le pone la
    /// receta antes de guardarlo (el video de una Session: SessionMomentsReglas.vestir).
    func recopilar(_ elegidos: [RecopiladoReglas.Elegible], minimo: Int = RecopiladoReglas.minimo, vestir: (R.Rollo) -> R.Rollo = { $0 }) async -> R.Rollo? {
        guard RecopiladoReglas.puedeArmar(elegidos.map(\.id), minimo: minimo) else { return nil }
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
        let quedan = zip(elegidos, listos).filter { $0.1 }.map { par -> RecopiladoReglas.Elegible in
            // La toma de ahora: pudo llegar a Fotos después de que se abrió la cuadrícula, y el Recopilado lo recuerda.
            let e = par.0
            let hoy = rollo(e.rollo.id)?.tomas.first { $0.id == e.id } ?? e.toma
            return RecopiladoReglas.Elegible(rollo: e.rollo, toma: hoy, creado: e.creado)
        }
        guard RecopiladoReglas.puedeArmar(quedan.map(\.id), minimo: minimo) else {
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
        let r = vestir(RecopiladoReglas.armar(quedan, id: id, numero: R.siguienteNumero(rollos.map(\.numero)), creado: Date()))
        guard escribir(r) || escribir(r) else { return nil }
        rollos.insert(r, at: 0)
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
        // Un Moment sin color encima se ve con el look del rollo, como en el video.
        let revelado = ReveladoCamara.plan(r, t)
        let clave = t.id.uuidString + (t.tipo == .video ? "-\(Int(t.inicio * 10))" : "") + (revelado == nil ? "" : "-\(r.look.rawValue)-\(r.retoque.map { "\($0)" } ?? "")")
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
            img = cg.map { x in UIImage(cgImage: revelado.map { ReveladoCamara.imagen(x, $0) } ?? x) }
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
