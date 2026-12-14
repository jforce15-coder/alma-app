import Foundation
import Photos
import UIKit
import Vision

/// Ordenar el teléfono · Fotos (OrdenarVista.swift; Juan, 14-dic-2026). Todo pasa en el teléfono: PhotoKit lee cada foto
/// (fecha, tamaño, si es captura, ráfaga, selfie, Live) y Vision mira una miniatura para saber de qué es. Nada sale del
/// teléfono: ni fotos, ni etiquetas, ni números. La lógica (tipo, año, qué sobra, espacio) es OrdenarReglas.swift.
///   0) Ordenar (C · Río, Juan 14-dic-2026): un solo botón que hace 1 y 2 de una vez, con una sola barra (avance), Pausar
///      y la Actividad en vivo de limpieza en la isla (IslaActividades.ordenar) mientras trabaja.
///   1) Analizar: no cambia nada. Cuenta y pesa por tipo y por año, y arma lo sugerido para eliminar.
///   2) Ordenar: carpetas de álbumes «Alma · Por año» y «Alma · Por tipo» y el álbum «Alma · Para revisar · eliminar».
///      Agregar a un álbum no ocupa espacio ni mueve el original.
///   3) Mover a eliminados: SOLO con el toque de Juan en la confirmación de la pantalla, y además iOS pide la suya
///      (PHAssetChangeRequest.deleteAssets). Va a «Eliminado» 30 días. Es el único lugar de la app que borra fotos (hay un
///      check en testflight.yml, «Probar Ordenar el teléfono»).
@MainActor
final class OrdenarFotos: ObservableObject {
    static let shared = OrdenarFotos()
    typealias R = OrdenarReglas

    enum Paso: Equatable {
        case inicio, sinPermiso
        case leyendo(Int, Int)      // hechas, total
        case mirando(Int, Int)      // Vision: hechas, total
        case listo
        case ordenando(Int, Int)
        case ordenado
        case fallo(String)

        var trabajando: Bool {
            switch self {
            case .leyendo, .mirando, .ordenando: return true
            default: return false
            }
        }
    }

    @Published private(set) var paso: Paso = .inicio { didSet { marcarAvance() } }
    /// Acceso limitado: Alma solo ve las fotos que Juan eligió.
    @Published private(set) var limitado = false
    @Published private(set) var resumen = R.Resumen()
    @Published private(set) var sugerencias: [R.Sugerencia] = []
    /// Las que Juan quitó del plan para guardarlas.
    @Published var guardar: Set<String> = []
    @Published private(set) var aviso: String?
    /// Ordenar de una vez (C · Río): la barra de las tres fases (0…1, solo sube), cuántas fotos son, si está en pausa y lo
    /// que se movió a Eliminado (la pantalla pasa al recordatorio de vaciarlo).
    @Published private(set) var avance = 0.0
    @Published private(set) var totalFotos = 0
    @Published private(set) var pausado = false
    @Published private(set) var eliminadas = 0
    @Published private(set) var bytesEliminados: Int64 = 0
    /// Sube cada vez que cambian las fotos o lo sugerido (el río vuelve a repartir).
    @Published private(set) var version = 0
    private(set) var fotos: [R.Foto] = []
    private var conMirar = false
    private var conIsla = false
    private var islaAntes: Double?
    private var islaUltima: Date?
    typealias Rio = OrdenarRioReglas
    private var tarea: Task<Void, Never>?
    /// Task.detached no hereda la cancelación: el trabajo largo mira esta bandera.
    private var parar = BanderaParar()

    var liberable: Int64 { R.bytes(sugerencias, sin: guardar) }
    var aEliminar: [String] { sugerencias.map { $0.id }.filter { !guardar.contains($0) } }
    var analizado: Bool { !fotos.isEmpty }

    // MARK: - Analizar (no cambia nada)

    func analizar() {
        tarea?.cancel(); parar.on = true
        parar = BanderaParar()
        aviso = nil
        tarea = Task { await self.correrAnalisis() }
    }

    func cancelar() {
        tarea?.cancel(); tarea = nil; parar.on = true
        pausado = false
        paso = fotos.isEmpty ? .inicio : .listo
        terminaIsla()
    }

    // MARK: - Ordenar de una vez (C · Río): analizar y armar los álbumes con un solo botón

    /// `isla: false` (de noche, OrdenarRitmo): iOS no deja empezar la Actividad en vivo en segundo plano.
    func ordenarTodo(isla: Bool = true) {
        guard !paso.trabajando else { return }
        tarea?.cancel(); parar.on = true
        parar = BanderaParar()
        aviso = nil
        eliminadas = 0; bytesEliminados = 0
        avance = 0; totalFotos = 0; conMirar = false; pausado = false
        conIsla = isla; islaAntes = nil; islaUltima = nil
        tarea = Task {
            await self.correrAnalisis()
            guard !Task.isCancelled else { return }
            if self.paso == .listo && self.analizado { await self.correrOrdenar() }
            guard !Task.isCancelled else { return }
            self.terminaIsla()
        }
    }

    /// De noche (OrdenarRitmo, Carpeta de archivos · Ritmo): lo mismo que el botón Ordenar, sin la isla y sin pedir permiso
    /// (OrdenarRitmo solo la llama con el permiso ya dado). Nunca borra: solo analiza y arma los álbumes. true si terminó.
    func ordenarSola() async -> Bool {
        ordenarTodo(isla: false)
        await tarea?.value
        return paso == .ordenado
    }

    /// Pausar: el trabajo largo espera (BanderaParar.esperar) hasta Seguir. La isla dice «En pausa».
    func pausar() {
        guard paso.trabajando, !pausado else { return }
        parar.pausa = true; pausado = true
        contarIsla(forzar: true)
    }

    func seguir() {
        guard pausado else { return }
        parar.pausa = false; pausado = false
        contarIsla(forzar: true)
    }

    /// La barra de las tres fases (OrdenarRioReglas.avance): solo sube.
    private func marcarAvance() {
        let a: Double
        switch paso {
        case .leyendo(let h, let t):
            if t > 0 { totalFotos = t }
            a = Rio.avance(.leyendo, hechos: h, total: t, conMirar: conMirar)
        case .mirando(let h, let t):
            conMirar = true
            a = Rio.avance(.mirando, hechos: h, total: t, conMirar: true)
        case .ordenando(let h, let t):
            a = Rio.avance(.armando, hechos: h, total: t, conMirar: conMirar)
        case .ordenado:
            a = 1
        default:
            return
        }
        if a > avance { avance = a }
        contarIsla()
    }

    /// La Actividad en vivo de limpieza (Los 4 · n de m y la barra), sin pasarse de lo que iOS deja (islaToca).
    private func contarIsla(forzar: Bool = false) {
        guard conIsla, paso.trabajando, totalFotos > 0 else { return }
        let ahora = Date()
        guard forzar || Rio.islaToca(antes: islaAntes, ahora: avance, ultima: islaUltima, reloj: ahora) else { return }
        islaAntes = avance; islaUltima = ahora
        IslaActividades.shared.ordenar(hechos: Rio.hechos(avance: avance, total: totalFotos), total: totalFotos, pausado: pausado)
    }

    /// Al terminar (o al parar), la isla se quita.
    private func terminaIsla() {
        guard conIsla else { return }
        conIsla = false
        IslaActividades.shared.ordenarTermina()
    }

    private func correrAnalisis() async {
        let st = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard st == .authorized || st == .limited else { paso = .sinPermiso; return }
        limitado = st == .limited
        paso = .leyendo(0, 0)
        let b = parar
        let leidas = await Task.detached(priority: .userInitiated) {
            OrdenarFotos.leer(parar: b) { h, t in Task { @MainActor in OrdenarFotos.shared.avanza(.leyendo(h, t)) } }
        }.value
        guard !Task.isCancelled else { return }
        fotos = leidas
        if !leidas.isEmpty { totalFotos = leidas.count }
        guardar = guardar.intersection(Set(leidas.map { $0.id }))
        recalcular()
        // Vision: solo las fotos que no son captura, video ni selfie y que no tienen tipo de un análisis anterior.
        let porMirar = leidas.filter { !$0.esCaptura && !$0.esVideo && !$0.esSelfie && $0.tipoGuardado == nil }.map { $0.id }
        if !porMirar.isEmpty {
            paso = .mirando(0, porMirar.count)
            let vistos = await Task.detached(priority: .utility) {
                OrdenarFotos.mirar(porMirar, parar: b) { h, t in Task { @MainActor in OrdenarFotos.shared.avanza(.mirando(h, t)) } }
            }.value
            guard !Task.isCancelled else { return }
            for i in fotos.indices { if let t = vistos[fotos[i].id] { fotos[i].tipoGuardado = t } }
            OrdenarFotos.guardarTipos(fotos)
            recalcular()
        }
        paso = .listo
    }

    private func avanza(_ p: Paso) { if paso.trabajando && !Task.isCancelled { paso = p } }

    private func recalcular() {
        resumen = R.resumen(fotos)
        sugerencias = R.sugerencias(fotos, hoy: Date())
        version += 1
    }

    func sugerencia(_ id: String) -> R.Sugerencia? { sugerencias.first { $0.id == id } }

    func alternar(_ id: String) {
        if guardar.contains(id) { guardar.remove(id) } else { guardar.insert(id) }
    }

    // MARK: - Ordenar en álbumes (no borra nada)

    func ordenar() {
        guard analizado, !paso.trabajando else { return }
        tarea = Task { await self.correrOrdenar() }
    }

    private func correrOrdenar() async {
        guard analizado else { return }
        let fs = fotos, revisar = aEliminar, quitar = Array(guardar), b = parar
        aviso = nil
        paso = .ordenando(0, fs.count)
        do {
            try await Task.detached(priority: .userInitiated) {
                try OrdenarFotos.armarAlbumes(fs, revisar: revisar, quitarDeRevisar: quitar, parar: b) { h, t in
                    Task { @MainActor in OrdenarFotos.shared.avanza(.ordenando(h, t)) }
                }
            }.value
            guard !Task.isCancelled else { return }
            paso = .ordenado
            OrdenarRitmo.shared.ordenado(fotos: true)   // el Ritmo cuenta desde aquí y el aviso de respaldo se corre
            aviso = "Listo: en Fotos › Álbumes están las carpetas «\(R.carpetaPorAnio)» y «\(R.carpetaPorTipo)» y el álbum «\(R.albumParaRevisar)». Tus fotos siguen en su lugar: un álbum no ocupa espacio."
        } catch {
            guard !Task.isCancelled, !b.on else { return }
            paso = .fallo("No pude armar los álbumes: \(error.localizedDescription)")
        }
    }

    // MARK: - Mover a eliminados (solo con el sí de Juan; iOS confirma otra vez)

    /// La llama SOLO el botón de confirmación de OrdenarVista. iOS muestra su propia pregunta antes de mover nada.
    func moverAEliminados() {
        let ids = aEliminar, b = liberable
        guard !ids.isEmpty, !paso.trabajando else { return }
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(PHAsset.fetchAssets(withLocalIdentifiers: ids, options: OrdenarFotos.todas()))
                }
                let fuera = Set(ids)
                self.fotos.removeAll { fuera.contains($0.id) }
                self.guardar.subtract(fuera)
                self.recalcular()
                self.eliminadas = ids.count; self.bytesEliminados = b
                self.aviso = R.avisoEliminado(cantidad: ids.count, bytes: b)
            } catch {
                // Juan dijo «No permitir» en la pregunta de iOS (o iOS no pudo): no se movió nada.
                self.aviso = "No se movió nada a Eliminado."
            }
        }
    }

    // MARK: - Lectura (fuera del hilo principal)

    nonisolated static func todas() -> PHFetchOptions {
        let o = PHFetchOptions()
        o.includeAllBurstAssets = true
        return o
    }

    nonisolated static func leer(parar: BanderaParar, progreso: @escaping (Int, Int) -> Void) -> [R.Foto] {
        let op = todas()
        op.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let todos = PHAsset.fetchAssets(with: op)
        var selfies = Set<String>()
        PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumSelfPortraits, options: nil).enumerateObjects { c, _, _ in
            PHAsset.fetchAssets(in: c, options: OrdenarFotos.todas()).enumerateObjects { a, _, _ in selfies.insert(a.localIdentifier) }
        }
        let tipos = leerTipos()
        let total = todos.count
        var r: [R.Foto] = []
        r.reserveCapacity(total)
        progreso(0, total)
        todos.enumerateObjects { a, i, alto in
            if !parar.esperar() { alto.pointee = true; return }
            var f = R.Foto(id: a.localIdentifier, fecha: a.creationDate, bytes: bytes(a), ancho: a.pixelWidth, alto: a.pixelHeight)
            f.esVideo = a.mediaType == .video
            f.duracion = a.duration
            f.esCaptura = a.mediaSubtypes.contains(.photoScreenshot)
            f.esLive = a.mediaSubtypes.contains(.photoLive)
            f.esFavorita = a.isFavorite
            f.esSelfie = selfies.contains(a.localIdentifier)
            if let b = a.burstIdentifier {
                f.rafaga = b
                // Se queda la que Juan eligió o la que Fotos muestra de la ráfaga (mejor guardar de más que de menos).
                f.elegidaRafaga = a.burstSelectionTypes.contains(.userPick) || a.representsBurst
            }
            if let t = tipos[a.localIdentifier] { f.tipoGuardado = t }
            r.append(f)
            if i % 250 == 0 { progreso(i, total) }
        }
        progreso(total, total)
        return r
    }

    /// Lo que ocupa una foto o un video en la fototeca: la suma de sus recursos (original, editado, el video de una Live).
    /// PhotoKit no da el tamaño por API pública; «fileSize» de PHAssetResource se lee solo si existe. Si no, se estima por
    /// píxeles (foto) o duración (video), para que la cuenta nunca diga 0.
    nonisolated static func bytes(_ a: PHAsset) -> Int64 {
        let sel = NSSelectorFromString("fileSize")
        var total: Int64 = 0
        for rec in PHAssetResource.assetResources(for: a) where rec.responds(to: sel) {
            if let n = rec.value(forKey: "fileSize") as? NSNumber { total += n.int64Value }
        }
        if total > 0 { return total }
        if a.mediaType == .video { return Int64(max(1, a.duration) * 1_000_000) }
        return Int64(Double(a.pixelWidth * a.pixelHeight) * 0.25)
    }

    /// Vision en el teléfono (VNClassifyImageRequest) sobre una miniatura chica de cada foto. Sin internet: una foto que solo
    /// está en iCloud sin miniatura en el teléfono queda como «Otros». Devuelve el tipo por foto.
    nonisolated static func mirar(_ ids: [String], parar: BanderaParar, progreso: @escaping (Int, Int) -> Void) -> [String: R.TipoFoto] {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: todas())
        let gestor = PHImageManager.default()
        let op = PHImageRequestOptions()
        op.isSynchronous = true
        op.deliveryMode = .fastFormat
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        var r: [String: R.TipoFoto] = [:]
        let total = assets.count
        assets.enumerateObjects { a, i, alto in
            if !parar.esperar() { alto.pointee = true; return }
            autoreleasepool {
                var imagen: CGImage?
                gestor.requestImage(for: a, targetSize: CGSize(width: 360, height: 360), contentMode: .aspectFit, options: op) { im, _ in
                    imagen = im?.cgImage
                }
                guard let cg = imagen else { r[a.localIdentifier] = .otros; return }
                let pedido = VNClassifyImageRequest()
                let mano = VNImageRequestHandler(cgImage: cg, options: [:])
                if (try? mano.perform([pedido])) != nil, let obs = pedido.results {
                    let et = obs.prefix(12).filter { Double($0.confidence) >= R.confianzaMinima }.map { R.EtiquetaVision($0.identifier, Double($0.confidence)) }
                    r[a.localIdentifier] = R.tipo(etiquetas: Array(et))
                } else {
                    r[a.localIdentifier] = .otros
                }
            }
            if i % 50 == 0 { progreso(i, total) }
        }
        progreso(total, total)
        return r
    }

    // MARK: - Lo que Vision ya vio (solo en este teléfono, en Caches; no va a iCloud ni al Hub)

    nonisolated private static var archivoTipos: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("ordenar-tipos.json")
    }

    nonisolated static func leerTipos() -> [String: R.TipoFoto] {
        guard let u = archivoTipos, let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([String: R.TipoFoto].self, from: d) else { return [:] }
        return m
    }

    nonisolated static func guardarTipos(_ fotos: [R.Foto]) {
        var m: [String: R.TipoFoto] = [:]
        for f in fotos { if let t = f.tipoGuardado { m[f.id] = t } }
        guard let u = archivoTipos, let d = try? JSONEncoder().encode(m) else { return }
        try? d.write(to: u, options: [.atomic, .completeFileProtection])
    }

    // MARK: - Álbumes

    enum Fallo: LocalizedError {
        case noSeCreo(String)
        var errorDescription: String? {
            switch self { case .noSeCreo(let t): return "Fotos no creó «\(t)»." }
        }
    }

    nonisolated static func armarAlbumes(_ fotos: [R.Foto], revisar: [String], quitarDeRevisar: [String], parar: BanderaParar,
                                         progreso: @escaping (Int, Int) -> Void) throws {
        var porAnio: [String: [String]] = [:], porTipo: [R.TipoFoto: [String]] = [:]
        for f in fotos {
            porAnio[R.album(anio: f.fecha), default: []].append(f.id)
            porTipo[R.tipo(f), default: []].append(f.id)
        }
        let total = fotos.count * 2 + revisar.count
        var hechas = 0
        let anios = try carpeta(R.carpetaPorAnio)
        let tipos = try carpeta(R.carpetaPorTipo)
        for a in porAnio.keys.sorted(by: >) {
            guard parar.esperar() else { throw CancellationError() }
            try agregar(porAnio[a]!, a: try album(a, en: anios))
            hechas += porAnio[a]!.count; progreso(hechas, total)
        }
        for t in R.TipoFoto.allCases {
            guard let ids = porTipo[t], !ids.isEmpty else { continue }
            guard parar.esperar() else { throw CancellationError() }
            try agregar(ids, a: try album(t.album, en: tipos))
            hechas += ids.count; progreso(hechas, total)
        }
        let rev = try album(R.albumParaRevisar, en: nil)
        try agregar(revisar, a: rev)
        if !quitarDeRevisar.isEmpty {
            let fuera = PHAsset.fetchAssets(withLocalIdentifiers: quitarDeRevisar, options: todas())
            try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: rev)?.removeAssets(fuera) }
        }
        progreso(total, total)
    }

    /// La carpeta de álbumes con ese título (la busca; si no está, la crea).
    nonisolated private static func carpeta(_ titulo: String) throws -> PHCollectionList {
        var hallada: PHCollectionList?
        PHCollectionList.fetchTopLevelUserCollections(with: nil).enumerateObjects { c, _, alto in
            if let l = c as? PHCollectionList, l.localizedTitle == titulo { hallada = l; alto.pointee = true }
        }
        if let l = hallada { return l }
        var id: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            id = PHCollectionListChangeRequest.creationRequestForCollectionList(withTitle: titulo).placeholderForCreatedCollectionList.localIdentifier
        }
        guard let id, let l = PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [id], options: nil).firstObject else { throw Fallo.noSeCreo(titulo) }
        return l
    }

    /// El álbum con ese título dentro de la carpeta (o suelto si `en` es nil); si no está, lo crea ahí.
    nonisolated private static func album(_ titulo: String, en lista: PHCollectionList?) throws -> PHAssetCollection {
        let hijos: PHFetchResult<PHCollection> = lista.map { PHCollection.fetchCollections(in: $0, options: nil) } ?? PHCollectionList.fetchTopLevelUserCollections(with: nil)
        var hallado: PHAssetCollection?
        hijos.enumerateObjects { c, _, alto in
            if let a = c as? PHAssetCollection, a.localizedTitle == titulo { hallado = a; alto.pointee = true }
        }
        if let a = hallado { return a }
        var id: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let ph = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: titulo).placeholderForCreatedAssetCollection
            id = ph.localIdentifier
            if let l = lista { PHCollectionListChangeRequest(for: l)?.addChildCollections([ph] as NSArray) }
        }
        guard let id, let a = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject else { throw Fallo.noSeCreo(titulo) }
        return a
    }

    /// Agrega las fotos que faltan en el álbum, de 400 en 400 (agregar no copia ni mueve la foto).
    nonisolated private static func agregar(_ ids: [String], a album: PHAssetCollection) throws {
        var ya = Set<String>()
        PHAsset.fetchAssets(in: album, options: todas()).enumerateObjects { a, _, _ in ya.insert(a.localIdentifier) }
        let faltan = ids.filter { !ya.contains($0) }
        var i = 0
        while i < faltan.count {
            let parte = Array(faltan[i..<min(i + 400, faltan.count)])
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: parte, options: todas())
            try PHPhotoLibrary.shared().performChangesAndWait { PHAssetCollectionChangeRequest(for: album)?.addAssets(assets) }
            i += 400
        }
    }
}

/// La miniatura de una foto en la cuadrícula de «Revisar antes de eliminar» (solo en el teléfono, sin internet).
final class MiniaturasFotos {
    static let shared = MiniaturasFotos()
    private let gestor = PHCachingImageManager()

    func pedir(_ id: String, lado: CGFloat, _ listo: @escaping (UIImage?) -> Void) {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: OrdenarFotos.todas()).firstObject else { listo(nil); return }
        let op = PHImageRequestOptions()
        op.deliveryMode = .opportunistic
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        gestor.requestImage(for: a, targetSize: CGSize(width: lado * 3, height: lado * 3), contentMode: .aspectFill, options: op) { im, _ in
            DispatchQueue.main.async { listo(im) }
        }
    }
}

/// Para cortar un trabajo largo fuera del hilo principal (Task.detached no hereda la cancelación). Lo usa también OrdenarArchivos.
final class BanderaParar: @unchecked Sendable {
    private let candado = NSLock()
    private var valor = false
    private var quieta = false
    var on: Bool {
        get { candado.lock(); defer { candado.unlock() }; return valor }
        set { candado.lock(); valor = newValue; candado.unlock() }
    }
    /// Pausar (Ordenar de una vez): el trabajo largo espera en `esperar()` hasta que se quite.
    var pausa: Bool {
        get { candado.lock(); defer { candado.unlock() }; return quieta }
        set { candado.lock(); quieta = newValue; candado.unlock() }
    }

    /// Espera mientras está en pausa (fuera del hilo principal). false: hay que parar.
    func esperar() -> Bool {
        while pausa && !on { Thread.sleep(forTimeInterval: 0.2) }
        return !on
    }
}
