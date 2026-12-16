import Foundation
import Photos
import Vision

/// «Importar todas las coincidencias» (T5 de «Ordenar por categorías»; Juan, 16-dic-2026). Con las fotos de ejemplo de una
/// categoría, Alma busca en el teléfono las parecidas y las trae: calcula la huella de imagen de cada ejemplo y de cada
/// candidata (VNGenerateImageFeaturePrintRequest sobre la miniatura de 299 px, sin internet) y las compara en el aparato
/// (computeDistance). Solo sobre las candidatas que da el índice de fotos (CoincidenciasReglas.candidatas) y varias a la vez
/// (OrdenarReglas.tareasMirar); se puede parar. Las huellas de los ejemplos se guardan solo en memoria mientras dura la
/// importación (R-04); las de las candidatas no se guardan nunca. Lo encontrado entra por la única puerta de cambios
/// (CategoriasGuardadas.cambiar → CategoriasReglas.aplicar) y su álbum se pone al día: solo se agrega o se quita de un
/// álbum, nunca se borra una foto ni un álbum. Nada sale del teléfono. La lógica es CoincidenciasReglas.
/// Los 4 no se dibujan aquí: el avance es una línea de texto (T6 los conecta con la entrada única de su pieza).
@MainActor
final class CoincidenciasFotos: ObservableObject {
    static let shared = CoincidenciasFotos()
    typealias R = CoincidenciasReglas
    typealias C = CategoriasReglas
    typealias O = OrdenarReglas

    /// La categoría que se está importando (o la última que se importó, para dejar su texto final).
    @Published private(set) var categoria: String?
    @Published private(set) var trabajando = false
    /// «Miré 1 200 de 3 400 · traje 48» mientras trabaja; al final, «Listo: …» o «Paraste: …».
    @Published private(set) var texto: String?
    private var parar = BanderaParar()

    /// Lo que salió de una búsqueda.
    struct Hallazgo {
        var piezas: [C.Pieza] = []
        var miradas = 0
        var total = 0
        var parada = false
        var sinEjemplos = false
    }

    func importar(_ cat: String) {
        guard !trabajando else { return }
        let e = CategoriasGuardadas.shared.estado
        let ejemplos = R.ejemplos(de: cat, e)
        categoria = cat
        guard R.puedeImportar(ejemplos.count) else { texto = R.textoEjemplos(ejemplos.count); return }
        let ya = Set(e.piezas.values.filter { $0.en.contains(cat) }.map { $0.id })
        let noVan = e.noVan[cat] ?? []
        let conocidas = OrdenarFotos.shared.fotos
        parar = BanderaParar()
        let b = parar
        trabajando = true
        texto = "Mirando tus fotos de ejemplo…"
        Task {
            let st = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard st == .authorized || st == .limited else {
                self.trabajando = false
                self.texto = "Para traer las parecidas, Alma necesita ver tus fotos (Ajustes › Alma › Fotos)."
                return
            }
            let h = await Task.detached(priority: .userInitiated) {
                CoincidenciasFotos.buscar(ejemplos: ejemplos, conocidas: conocidas, ya: ya, noVan: noVan, parar: b) { m, t, n in
                    Task { @MainActor in CoincidenciasFotos.shared.avance(m, t, n) }
                }
            }.value
            self.trabajando = false
            if h.sinEjemplos {
                self.texto = "No pude ver tus fotos de ejemplo en el teléfono (¿están solo en iCloud?). Prueba con otras."
                return
            }
            var traidas = h.piezas.count
            if !h.piezas.isEmpty, let error = CategoriasGuardadas.shared.cambiar(.importar(categoria: cat, piezas: h.piezas)) {
                traidas = 0
                if error != C.Rechazo.nadaNuevo.texto { self.texto = error; return }
            }
            self.texto = R.textoFin(miradas: h.miradas, total: h.total, traidas: traidas, parada: h.parada)
        }
    }

    /// Parar: lo que ya encontró se trae igual (y se puede deshacer).
    func detener() { parar.on = true }

    func olvidarTexto() { if !trabajando { texto = nil } }

    private func avance(_ miradas: Int, _ total: Int, _ traidas: Int) {
        guard trabajando else { return }
        texto = R.textoAvance(miradas: miradas, total: total, traidas: traidas)
    }

    // MARK: - Fuera del hilo principal

    /// Busca las parecidas: huellas de los ejemplos, el corte (CoincidenciasReglas.umbral) y la huella de cada candidata
    /// contra cada ejemplo, varias a la vez. Si nadie leyó las fotos antes en esta sesión, las lee (OrdenarFotos.leer).
    nonisolated static func buscar(ejemplos ids: [String], conocidas: [O.Foto], ya: Set<String>, noVan: Set<String>,
                                   parar: BanderaParar, progreso: @escaping (Int, Int, Int) -> Void) -> Hallazgo {
        var fotos = conocidas
        if fotos.isEmpty { fotos = OrdenarFotos.leer(parar: parar) { _, _ in } }
        var porId: [String: O.Foto] = [:]
        for f in fotos { porId[f.id] = f }
        let ejemplosF = ids.map { porId[$0] ?? O.Foto(id: $0, fecha: nil, bytes: 0) }
        let candidatas = R.candidatas(ejemplos: ejemplosF, fotos: fotos, ya: ya, noVan: noVan)

        // 1) Las huellas de los ejemplos (solo en memoria) y el corte con las distancias entre ellos.
        let gestor = PHImageManager.default()
        let op = opciones()
        let pedido = pedidoHuella()
        var huellas: [VNFeaturePrintObservation] = []
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: OrdenarFotos.todas()).enumerateObjects { a, _, _ in
            if let h = huella(a, gestor: gestor, op: op, pedido: pedido) { huellas.append(h) }
        }
        guard huellas.count >= R.minimoEjemplos else { return Hallazgo(sinEjemplos: true) }
        var entre: [Double] = []
        for i in huellas.indices {
            for j in huellas.indices where j > i { if let d = distancia(huellas[i], huellas[j]) { entre.append(d) } }
        }
        let corte = R.umbral(entre)
        let muestras = huellas

        // 2) Cada candidata contra cada ejemplo, varias a la vez y de la más nueva a la más vieja.
        var porAsset: [String: PHAsset] = [:]
        porAsset.reserveCapacity(candidatas.count)
        PHAsset.fetchAssets(withLocalIdentifiers: candidatas, options: OrdenarFotos.todas()).enumerateObjects { a, _, _ in
            porAsset[a.localIdentifier] = a
        }
        let lista = candidatas.compactMap { porAsset[$0] }
        let total = lista.count
        let reparto = Reparto<Double>()
        let cuenta = CuentaCoincidencias()
        progreso(0, total, 0)
        DispatchQueue.concurrentPerform(iterations: O.tareasMirar(nucleos: ProcessInfo.processInfo.activeProcessorCount)) { _ in
            // Cada tarea con su pedido de Vision y sus opciones (nunca compartidos).
            let gestor = PHImageManager.default()
            let op = opciones()
            let pedido = pedidoHuella()
            while parar.esperar() {
                let i = reparto.siguiente()
                guard i < total else { break }
                let a = lista[i]
                let d: Double? = autoreleasepool(invoking: { () -> Double? in
                    guard let h = huella(a, gestor: gestor, op: op, pedido: pedido) else { return nil }
                    return muestras.compactMap { distancia(h, $0) }.min()
                })
                let entra = d.map { R.coincide($0, umbral: corte) } ?? false
                let (hechas, _) = reparto.anotar(a.localIdentifier, entra ? d : nil)
                let traidas = cuenta.sumar(entra)
                if hechas % 25 == 0 { progreso(hechas, total, traidas) }
            }
        }
        let encontradas = reparto.todo
        let piezas = R.porParecido(encontradas).compactMap { id in porAsset[id].map { pieza($0) } }
        return Hallazgo(piezas: piezas, miradas: cuenta.miradas, total: total, parada: parar.on)
    }

    /// Las piezas de unas fotos de la fototeca (para las fotos de ejemplo que se eligen con el selector de Fotos). Si una no
    /// se puede leer (acceso limitado), va igual como foto sin fecha.
    nonisolated static func piezas(_ ids: [String]) -> [C.Pieza] {
        var porId: [String: C.Pieza] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: OrdenarFotos.todas()).enumerateObjects { a, _, _ in
            porId[a.localIdentifier] = pieza(a)
        }
        return ids.map { porId[$0] ?? C.Pieza(id: $0, clase: .foto, fecha: nil) }
    }

    nonisolated static func pieza(_ a: PHAsset) -> C.Pieza {
        let clase: C.Clase = a.mediaType == .video ? .video : a.mediaSubtypes.contains(.photoScreenshot) ? .captura : .foto
        return C.Pieza(id: a.localIdentifier, clase: clase, fecha: a.creationDate)
    }

    nonisolated private static func opciones() -> PHImageRequestOptions {
        let op = PHImageRequestOptions()
        op.isSynchronous = true
        op.deliveryMode = .fastFormat
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        return op
    }

    /// Huellas de la revisión 2 (iOS 17): distancias normalizadas, las que espera CoincidenciasReglas.umbral.
    nonisolated private static func pedidoHuella() -> VNGenerateImageFeaturePrintRequest {
        let p = VNGenerateImageFeaturePrintRequest()
        p.revision = VNGenerateImageFeaturePrintRequestRevision2
        return p
    }

    /// La huella de una foto con su miniatura (sin internet: si solo está en iCloud, nil y no se compara).
    nonisolated private static func huella(_ a: PHAsset, gestor: PHImageManager, op: PHImageRequestOptions,
                                           pedido: VNGenerateImageFeaturePrintRequest) -> VNFeaturePrintObservation? {
        var imagen: CGImage?
        gestor.requestImage(for: a, targetSize: CGSize(width: R.ladoHuella, height: R.ladoHuella), contentMode: .aspectFit, options: op) { im, _ in
            imagen = im?.cgImage
        }
        guard let cg = imagen else { return nil }
        guard (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([pedido])) != nil else { return nil }
        return pedido.results?.first
    }

    nonisolated private static func distancia(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Double? {
        var d: Float = 0
        guard (try? a.computeDistance(&d, to: b)) != nil else { return nil }
        return Double(d)
    }
}

/// Cuántas fotos se miraron y cuántas se trajeron, contadas por varias tareas a la vez (un candado).
final class CuentaCoincidencias: @unchecked Sendable {
    private let candado = NSLock()
    private var m = 0
    private var t = 0

    /// Anota una mirada (y si se trae) y devuelve cuántas van trayendo.
    func sumar(_ trae: Bool) -> Int {
        candado.lock(); defer { candado.unlock() }
        m += 1
        if trae { t += 1 }
        return t
    }

    var miradas: Int {
        candado.lock(); defer { candado.unlock() }
        return m
    }
}
