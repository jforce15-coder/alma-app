import Foundation
import PDFKit
import Photos
import SwiftUI
import UIKit
import Vision

/// Buscar en mi teléfono (Juan, 31-dic-2026). Cuando él le pide a Alma algo que está en sus Fotos o en sus Archivos, el Hub deja
/// un pedido; la app, abierta y al frente, lo toma, busca AQUÍ, le muestra lo que encontró (BuscarTelefonoVista.swift) y le
/// manda a Alma solo lo que encaja (BuscarTelefonoHub.swift, la única salida). Aquí solo se lee: nada se borra, se mueve ni se
/// guarda, y lo leído no pasa al índice de Ordenar. No se baja nada de iCloud. Decisión 260 del Hub
/// (docs/decisiones/260-alma-busca-en-tu-telefono.md); la lógica es BuscarTelefonoReglas.swift.
/// La avisan los dos caminos de siempre: la señal de la página (Puente.swift, temporizador › sincronizar) y el latido
/// (Companero.swift, vivoTelefono), que también corre al abrir la app desde el aviso.
@MainActor
final class BuscarTelefono: ObservableObject {
    static let shared = BuscarTelefono()
    typealias R = BuscarTelefonoReglas

    enum Paso: Equatable { case nada, buscando, leyendo, listo, fallo(String) }
    struct Hallazgo: Identifiable, Equatable {
        var id: String
        var clase: R.Clase
        var fecha: Date?
        var nombre: String
        var salio: Bool
        var usada = false
    }

    @Published private(set) var paso: Paso = .nada
    @Published private(set) var que: [String] = []
    @Published private(set) var hallazgos: [Hallazgo] = []
    @Published private(set) var noPude: [R.NoPude] = []
    @Published private(set) var respuesta = ""
    private var parar = BanderaParar()
    private var preguntando = false
    private var pedidoId = ""
    private var fondo = UIBackgroundTaskIdentifier.invalid

    private func soltarFondo() {
        guard fondo != .invalid else { return }
        UIApplication.shared.endBackgroundTask(fondo); fondo = .invalid
    }

    var trabajando: Bool { paso == .buscando || paso == .leyendo }

    /// ¿Juan pidió algo? Pregunta al Hub y, si hay un pedido, busca. Se puede llamar de más: sin pedido no pasa nada.
    func revisar() {
        guard R.puedeEmpezar(alFrente: UIApplication.shared.applicationState == .active,
                             iPhone: UIDevice.current.userInterfaceIdiom == .phone, buscando: trabajando || preguntando) else { return }
        preguntando = true
        Task {
            let j = await BuscarTelefonoHub.pedir(["que": "tomar"], segundos: 10)
            preguntando = false
            guard let p = R.pedido(j, ahora: Date()), !trabajando else { return }
            await buscar(p)
        }
    }

    /// «No buscar»: se corta aquí, no sale nada y el Hub olvida el pedido. Si Alma ya lo está leyendo, solo se cierra la hoja
    /// (su respuesta queda en el chat).
    func cancelar() {
        guard trabajando else { return }
        let id = pedidoId, yaSalio = paso == .leyendo
        parar.on = true
        limpiar()
        guard !yaSalio else { return }
        Task { _ = await BuscarTelefonoHub.pedir(["que": "soltar", "id": id], segundos: 10) }
    }

    /// Al cerrar la hoja: lo encontrado se olvida.
    func limpiar() { paso = .nada; que = []; hallazgos = []; noPude = []; respuesta = ""; pedidoId = "" }

    private func buscar(_ p: R.Pedido) async {
        let b = BanderaParar()
        parar = b
        limpiar()
        pedidoId = p.id; que = p.que; paso = .buscando
        NotificationCenter.default.post(name: .abrirBuscarTelefono, object: nil)
        // Si sale de la app a media búsqueda, iOS le da un rato para terminar; si no alcanza, el pedido se retoma al volver.
        fondo = UIApplication.shared.beginBackgroundTask(withName: "buscar en mi teléfono") { [weak self] in
            b.on = true
            MainActor.assumeIsolated { self?.soltarFondo() }   // iOS la llama en el hilo principal
        }
        defer { soltarFondo() }

        var no = Set<R.NoPude>(), cosas: [(c: R.Candidata, cosa: R.Cosa)] = []
        if p.enFotos {
            let st = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            if st == .limited { no.insert(.fotosLimitado) }
            if st == .authorized || st == .limited {
                let r = await Task.detached(priority: .userInitiated) { BuscarTelefono.enFotos(p, parar: b) }.value
                cosas += r.cosas; no.formUnion(r.noPude)
            } else { no.insert(.fotosSinPermiso) }
        }
        if p.enArchivos, !b.on {
            let raices = CarpetasBuscar.shared.todas()
            if raices.isEmpty { no.insert(.archivosSinCarpeta) } else {
                if CarpetasBuscar.shared.perdidas { no.insert(.archivosSinPermiso) }
                let r = await Task.detached(priority: .userInitiated) { BuscarTelefono.enArchivos(p, raices: raices, parar: b) }.value
                cosas += r.cosas; no.formUnion(r.noPude)
            }
        }
        guard !b.on else { if pedidoId == p.id { limpiar() }; return }

        var porId: [String: R.Cosa] = [:]
        for x in cosas { porId[x.cosa.id] = x.cosa }
        let orden = R.ordenar(cosas.map { $0.c }).compactMap { porId[$0.id] }
        let e = R.entrega(p, orden, noPude: no)
        let muestra = Set(e.salen + e.quedan), salen = Set(e.salen)
        hallazgos = orden.filter { muestra.contains($0.id) }.map { Hallazgo(id: $0.id, clase: $0.clase, fecha: $0.fecha, nombre: $0.nombre, salio: salen.contains($0.id)) }
        noPude = R.NoPude.allCases.filter(no.contains)
        paso = .leyendo
        let j = await BuscarTelefonoHub.pedir(e.cuerpo, segundos: 75)
        guard pedidoId == p.id, !b.on else { return }
        guard let r = R.respuesta(j, salen: e.salen) else {
            paso = .fallo("No pude terminar de contestarte. Mira en el chat si ya llegó la respuesta; si no, pídemelo otra vez.")
            return
        }
        for i in hallazgos.indices { hallazgos[i].usada = r.usadas.contains(hallazgos[i].id) }
        respuesta = r.texto
        paso = .listo
    }

    // MARK: - Fotos (fuera del hilo principal; solo lee)

    typealias Vuelta = (cosas: [(c: BuscarTelefonoReglas.Candidata, cosa: BuscarTelefonoReglas.Cosa)], noPude: Set<BuscarTelefonoReglas.NoPude>)

    nonisolated private static func enFotos(_ p: R.Pedido, parar: BanderaParar) -> Vuelta {
        let op = PHFetchOptions()
        op.includeHiddenAssets = false   // lo oculto no se mira
        op.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var filtros = [NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)]
        if let d = p.desde { filtros.append(NSPredicate(format: "creationDate >= %@", d as NSDate)) }
        if let h = p.antesDe { filtros.append(NSPredicate(format: "creationDate < %@", h as NSDate)) }
        op.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: filtros)
        let indice = OrdenarFotos.leerIndice()
        var fotos: [R.Foto] = [], conCaras = Set<String>()
        PHAsset.fetchAssets(with: op).enumerateObjects { a, _, alto in
            if parar.on { alto.pointee = true; return }
            let v = indice[a.localIdentifier]
            if (v?.caras ?? 0) > 0 { conCaras.insert(a.localIdentifier) }
            fotos.append(R.Foto(id: a.localIdentifier, fecha: a.creationDate, captura: a.mediaSubtypes.contains(.photoScreenshot),
                                documento: v?.tipo == .documentos, indice: v.map { ($0.palabras ?? []) + $0.etiquetas.map { $0.id } }))
        }
        let t = R.turno(fotos, p)
        var no = Set<R.NoPude>(); if t.recorte { no.insert(.fotosTiempo) }
        let ficha = Dictionary(fotos.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        var assets: [String: PHAsset] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: t.ids, options: nil).enumerateObjects { a, _, _ in assets[a.localIdentifier] = a }

        // 1) Por encima: leer rápido cada una y quedarse con las que encajan.
        let fin = Date().addingTimeInterval(R.segundosFotos)
        var pasan: [R.Candidata] = []
        for id in t.ids {
            if parar.on { return ([], []) }
            if Date() > fin { no.insert(.fotosTiempo); break }
            guard let a = assets[id], let f = ficha[id] else { continue }
            autoreleasepool {
                guard let im = imagen(a, lado: R.ladoLeer) else { no.insert(.fotosNube); return }
                let l = R.Leido(leer(im, bien: false) + (f.indice ?? []))
                guard R.encaja(p, l) else { return }
                let clase: R.Clase = f.captura ? .captura : (f.documento || l.palabras.count >= 25) ? .documento : .foto
                pasan.append(R.Candidata(id: id, puntos: R.puntos(p, l), fecha: f.fecha, clase: clase))
            }
        }
        // 2) En grande, con sus números, solo las que quedaron. Lo leído no se guarda.
        var salida: [(c: R.Candidata, cosa: R.Cosa)] = []
        for c in R.ordenar(pasan).prefix(R.maxReleer) {
            if parar.on { return ([], []) }
            guard let a = assets[c.id] else { continue }
            autoreleasepool {
                guard let im = imagen(a, lado: R.ladoReleer) else { no.insert(.fotosNube); return }
                let texto = leer(im, bien: true)
                var d = c
                d.puntos = max(c.puntos, R.puntos(p, R.Leido(texto + (ficha[c.id]?.indice ?? []))))
                let gente = conCaras.contains(c.id) ? true : hayPersonas(im)
                salida.append((d, R.Cosa(id: c.id, clase: c.clase, fecha: c.fecha, texto: texto.joined(separator: "\n"),
                                         imagen: gente == false ? reducida(im) : nil, personas: gente)))
            }
        }
        return (salida, no)
    }

    /// La foto que ya está en el teléfono, sin bajar nada. nil: está en iCloud (o solo hay una miniatura borrosa).
    nonisolated private static func imagen(_ a: PHAsset, lado: Double) -> CGImage? {
        let op = PHImageRequestOptions()
        op.isSynchronous = true
        op.deliveryMode = .highQualityFormat
        op.resizeMode = .fast
        op.isNetworkAccessAllowed = false
        var r: CGImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: lado, height: lado), contentMode: .aspectFit, options: op) { im, _ in
            guard let im else { return }
            r = derecha(im, lado: lado)
        }
        guard let r, Double(max(r.width, r.height)) >= min(600, Double(max(a.pixelWidth, a.pixelHeight)) * 0.9) else { return nil }
        return r
    }

    /// Pintada de nuevo, derecha y del tamaño pedido: así tampoco lleva la ubicación ni los datos de la cámara.
    nonisolated private static func derecha(_ im: UIImage, lado: Double) -> CGImage? {
        let w = Double(im.size.width * im.scale), h = Double(im.size.height * im.scale)
        guard w > 0, h > 0 else { return nil }
        let k = min(1, lado / max(w, h)), t = CGSize(width: max(1, (w * k).rounded()), height: max(1, (h * k).rounded()))
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: t, format: f).image { c in
            UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: t))
            im.draw(in: CGRect(origin: .zero, size: t))
        }.cgImage
    }

    /// Lo que sube: 1600 px y menos de 740 KB.
    nonisolated private static func reducida(_ cg: CGImage) -> Data? {
        guard let chica = derecha(UIImage(cgImage: cg), lado: R.ladoSube) else { return nil }
        for q in [0.6, 0.45, 0.3] {
            if let d = UIImage(cgImage: chica).jpegData(compressionQuality: q), d.count <= R.bytesImagen { return d }
        }
        return nil
    }

    nonisolated private static func leer(_ cg: CGImage, bien: Bool) -> [String] {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = bien ? .accurate : .fast
        r.recognitionLanguages = ["es-ES", "en-US"]
        r.usesLanguageCorrection = false   // los montos, tal como están
        guard (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])) != nil else { return [] }
        return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    /// true: hay alguien; false: no; nil: no se pudo saber (y entonces no sale del teléfono).
    nonisolated private static func hayPersonas(_ cg: CGImage) -> Bool? {
        let caras = VNDetectFaceRectanglesRequest(), cuerpos = VNDetectHumanRectanglesRequest()
        guard (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([caras, cuerpos])) != nil,
              let a = caras.results, let b = cuerpos.results else { return nil }
        return !a.isEmpty || !b.isEmpty
    }

    // MARK: - Archivos (solo en las carpetas que él eligió; solo lee)

    nonisolated private static func enArchivos(_ p: R.Pedido, raices: [URL], parar: BanderaParar) -> Vuelta {
        var no = Set<R.NoPude>(), lista: [(u: URL, fecha: Date?, bytes: Int64, puntos: Int)] = [], vistas = Set<String>()
        let abiertas = raices.filter { $0.startAccessingSecurityScopedResource() }
        defer { abiertas.forEach { $0.stopAccessingSecurityScopedResource() } }
        if abiertas.count < raices.count { no.insert(.archivosSinPermiso) }
        let claves: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey, .ubiquitousItemDownloadingStatusKey]
        let fin = Date().addingTimeInterval(R.segundosArchivos)
        var n = 0
        for raiz in abiertas {
            let base = raiz.resolvingSymlinksInPath().path
            guard let e = FileManager.default.enumerator(at: raiz, includingPropertiesForKeys: Array(claves), options: [.skipsPackageDescendants]) else { continue }
            for case let u as URL in e {
                if parar.on { return ([], []) }
                n += 1
                if n > R.maxArchivos || Date() > fin { no.insert(.archivosTiempo); break }
                let nombre = u.lastPathComponent
                if nombre.hasPrefix(".") {
                    if let real = R.nombreDeNube(nombre) { if R.lector(real) != .ninguno { no.insert(.archivosNube) } } else { e.skipDescendants() }
                    continue
                }
                let real = u.resolvingSymlinksInPath().path
                guard real.hasPrefix(base + "/"), vistas.insert(real).inserted, let v = try? u.resourceValues(forKeys: claves), v.isRegularFile == true else { continue }
                let fechas = [v.creationDate, v.contentModificationDate].compactMap { $0 }
                guard fechas.isEmpty || fechas.contains(where: { R.enFechas($0, p) }) else { continue }
                let puntos = R.puntos(p, R.Leido([nombre]))
                let bajado = v.ubiquitousItemDownloadingStatus == nil || v.ubiquitousItemDownloadingStatus == .current
                guard R.lector(nombre) != .ninguno else { if puntos >= R.minimo { no.insert(.archivosTipo) }; continue }
                guard bajado else { no.insert(.archivosNube); continue }
                lista.append((u, fechas.max(), Int64(v.fileSize ?? 0), puntos))
            }
        }
        lista.sort { a, b in a.puntos != b.puntos ? a.puntos > b.puntos : (a.fecha ?? .distantPast) > (b.fecha ?? .distantPast) }
        if lista.count > R.maxAbrir { no.insert(.archivosTiempo) }
        let finAbrir = Date().addingTimeInterval(R.segundosArchivos)
        var salida: [(c: R.Candidata, cosa: R.Cosa)] = []
        for x in lista.prefix(R.maxAbrir) {
            if parar.on { return ([], []) }
            if Date() > finAbrir { no.insert(.archivosTiempo); break }
            guard x.bytes <= R.bytesArchivo else { if x.puntos >= R.minimo { no.insert(.archivosTipo) }; continue }
            autoreleasepool {
                guard let l = abrir(x.u) else { if x.puntos >= R.minimo { no.insert(.archivosTipo) }; return }
                let leido = R.Leido(l.textos + [x.u.lastPathComponent])
                guard R.encaja(p, leido) else { return }
                let id = "archivo:" + x.u.path
                // Un PDF o un texto que ya se lee va solo con sus letras; escaneado o foto, con su imagen si no hay nadie en ella.
                var gente: Bool? = false
                if let im = l.imagen { gente = hayPersonas(im) }
                salida.append((R.Candidata(id: id, puntos: R.puntos(p, leido), fecha: x.fecha, clase: .archivo),
                               R.Cosa(id: id, clase: .archivo, fecha: x.fecha, nombre: x.u.lastPathComponent, texto: l.textos.joined(separator: "\n"),
                                      imagen: gente == false ? l.imagen.flatMap(reducida) : nil, personas: gente)))
            }
        }
        return (salida, no)
    }

    /// Las letras de un archivo y, si es una foto o un PDF escaneado, su primera página como imagen.
    nonisolated private static func abrir(_ u: URL) -> (textos: [String], imagen: CGImage?)? {
        switch R.lector(u.lastPathComponent) {
        case .texto:
            guard let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { return nil }
            return ([String(decoding: d.prefix(60_000), as: UTF8.self)], nil)
        case .imagen:
            guard let im = UIImage(contentsOfFile: u.path), let cg = derecha(im, lado: R.ladoReleer) else { return nil }
            return (leer(cg, bien: true), cg)
        case .pdf:
            guard let doc = PDFDocument(url: u), !doc.isLocked, let primera = doc.page(at: 0) else { return nil }
            let t = (0..<min(5, doc.pageCount)).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
            if t.filter({ $0.isLetter || $0.isNumber }).count >= 30 { return ([t], nil) }
            let caja = primera.bounds(for: .mediaBox), k = R.ladoReleer / Double(max(caja.width, caja.height, 1))
            let mini = primera.thumbnail(of: CGSize(width: Double(caja.width) * k, height: Double(caja.height) * k), for: .mediaBox)
            guard let cg = derecha(mini, lado: R.ladoReleer) else { return nil }
            return (leer(cg, bien: true), cg)
        case .ninguno: return nil
        }
    }
}

/// Las carpetas de Archivos donde Alma puede buscar: iOS solo da las que él elige. Se eligen una vez (la de iCloud Drive o
/// varias) y se recuerdan en este teléfono con el permiso de iOS; la de Ordenar cuenta también.
@MainActor
final class CarpetasBuscar: ObservableObject {
    static let shared = CarpetasBuscar()
    private let clave = "buscar_telefono_carpetas"
    @Published private(set) var nombres: [String] = []
    /// Una carpeta elegida que iOS ya no abre (se movió o se quitó): hay que elegirla otra vez.
    private(set) var perdidas = false

    init() { _ = propias() }

    private var marcadores: [Data] {
        get { UserDefaults.standard.array(forKey: clave) as? [Data] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: clave) }
    }
    private func abrir(_ d: Data) -> URL? {
        var vieja = false
        return try? URL(resolvingBookmarkData: d, options: [], relativeTo: nil, bookmarkDataIsStale: &vieja)
    }
    private func propias() -> [URL] {
        let l = marcadores.map(abrir)
        perdidas = l.contains { $0 == nil }
        nombres = l.map { $0?.lastPathComponent ?? "Carpeta que hay que elegir otra vez" }
        return l.compactMap { $0 }
    }
    func todas() -> [URL] {
        var ya = Set<String>()
        return (propias() + [OrdenarArchivos.shared.carpeta()].compactMap { $0 }).filter { ya.insert($0.standardizedFileURL.path).inserted }
    }
    func sumar(_ u: URL) {
        let acceso = u.startAccessingSecurityScopedResource()
        defer { if acceso { u.stopAccessingSecurityScopedResource() } }
        guard let d = try? u.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        let ruta = u.standardizedFileURL.path
        var l = marcadores.filter { abrir($0).map { $0.standardizedFileURL.path != ruta } ?? false }   // la misma no se repite y una perdida se cambia
        l.append(d)
        marcadores = Array(l.suffix(BuscarTelefonoReglas.maxCarpetas))
        _ = propias()
    }
    /// Alma deja de poder buscar ahí. La carpeta y sus archivos no se tocan.
    func quitar(_ i: Int) {
        guard marcadores.indices.contains(i) else { return }
        marcadores.remove(at: i)
        _ = propias()
    }
}
