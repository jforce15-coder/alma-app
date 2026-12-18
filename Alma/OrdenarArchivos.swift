import CryptoKit
import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ordenar el teléfono · Archivos (OrdenarVista.swift; Juan, 14-dic-2026). Juan elige una carpeta en el selector de Archivos
/// (el mismo que se abre al subir un archivo en una página: iCloud Drive, En mi iPhone o la que quiera) y Alma le propone
/// una carpeta por categoría (sin año) con nombres claros («AAAA-MM-DD · nombre»). Lo repetido o viejo va a «Para revisar · eliminar»: Juan decide.
/// NADA SE BORRA: aquí solo se mueve y se renombra, con NSFileCoordinator (iCloud), y lo último se puede deshacer. Hay un
/// check en testflight.yml («Probar Ordenar el teléfono») que no deja borrar archivos en este archivo. Ningún nombre ni
/// contenido sale del teléfono. La lógica es OrdenarReglas.swift.
@MainActor
final class OrdenarArchivos: ObservableObject {
    static let shared = OrdenarArchivos()
    typealias R = OrdenarReglas

    enum Paso: Equatable {
        case inicio, analizando, listo, ordenando(Int, Int), ordenado, fallo(String)
        var trabajando: Bool {
            switch self {
            case .analizando, .ordenando: return true
            default: return false
            }
        }
    }

    @Published private(set) var paso: Paso = .inicio
    @Published private(set) var carpetaNombre: String?
    @Published private(set) var plan: [R.Movimiento] = []
    @Published private(set) var revisados = 0
    /// Archivos de iCloud que no están bajados al teléfono: no se tocan.
    @Published private(set) var enNube = 0
    @Published private(set) var aviso: String?
    @Published var incluirSubcarpetas = false
    /// Lo que se movió la última vez (para «Deshacer»).
    @Published private(set) var hechos: [Hecho] = []
    private let claveMarcador = "ordenar_carpeta_marcador"
    private var parar = BanderaParar()

    struct Hecho: Equatable { var desde: String; var hasta: String }

    var aOrdenar: [R.Movimiento] { plan.filter { $0.motivo == nil } }
    var aRevisar: [R.Movimiento] { plan.filter { $0.motivo != nil } }
    var bytesRevisar: Int64 { aRevisar.reduce(0) { $0 + $1.bytes } }

    init() { carpetaNombre = carpeta()?.lastPathComponent }

    // MARK: - La carpeta (marcador para volver a abrirla sin preguntar)

    func elegida(_ u: URL) {
        let acceso = u.startAccessingSecurityScopedResource()
        defer { if acceso { u.stopAccessingSecurityScopedResource() } }
        if let d = try? u.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(d, forKey: claveMarcador)
        }
        carpetaNombre = u.lastPathComponent
        plan = []; hechos = []; aviso = nil; paso = .inicio
        analizar()
    }

    func carpeta() -> URL? {
        guard let d = UserDefaults.standard.data(forKey: claveMarcador) else { return nil }
        var vieja = false
        guard let u = try? URL(resolvingBookmarkData: d, options: [], relativeTo: nil, bookmarkDataIsStale: &vieja) else { return nil }
        if vieja, u.startAccessingSecurityScopedResource() {
            if let n = try? u.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) { UserDefaults.standard.set(n, forKey: claveMarcador) }
            u.stopAccessingSecurityScopedResource()
        }
        return u
    }

    // MARK: - Analizar (no cambia nada)

    func analizar() {
        guard let raiz = carpeta(), !paso.trabajando else { return }
        aviso = nil; paso = .analizando
        parar.on = true; parar = BanderaParar()
        let b = parar, sub = incluirSubcarpetas
        Task {
            let r = await Task.detached(priority: .userInitiated) { OrdenarArchivos.leer(raiz, subcarpetas: sub, parar: b) }.value
            guard !b.on else { return }
            switch r {
            case .failure(let e): self.paso = .fallo(e.localizedDescription)
            case .success(let l):
                self.plan = R.plan(l.archivos, hoy: Date(), forma: OrdenarFotos.shared.forma)
                self.revisados = l.archivos.count
                self.enNube = l.enNube
                self.paso = .listo
            }
        }
    }

    func cancelar() { parar.on = true; paso = plan.isEmpty ? .inicio : .listo }

    struct Lectura { var archivos: [R.Archivo]; var enNube: Int }

    enum Fallo: LocalizedError {
        case sinAcceso, noSeMovio(String)
        var errorDescription: String? {
            switch self {
            case .sinAcceso: return "Alma ya no tiene permiso para esa carpeta. Elígela otra vez."
            case .noSeMovio(let n): return "No pude mover «\(n)»."
            }
        }
    }

    nonisolated static func leer(_ raiz: URL, subcarpetas: Bool, parar: BanderaParar) -> Result<Lectura, Error> {
        guard raiz.startAccessingSecurityScopedResource() else { return .failure(Fallo.sinAcceso) }
        defer { raiz.stopAccessingSecurityScopedResource() }
        let claves: [URLResourceKey] = [.isRegularFileKey, .isPackageKey, .isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey,
                                        .ubiquitousItemDownloadingStatusKey]
        // Sin «Incluir subcarpetas» se leen los archivos sueltos y lo que está en las carpetas de Alma (OrdenarReglas.esRutaDeAlma):
        // así, si el usuario cambia de sistema (Por categorías → Por año), lo ya ordenado se reorganiza igual (Juan, 18-dic-2026).
        // Las carpetas que armó la persona no se abren.
        let opciones: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
        let base = raiz.resolvingSymlinksInPath().path
        guard let e = FileManager.default.enumerator(at: raiz, includingPropertiesForKeys: claves, options: opciones) else { return .failure(Fallo.sinAcceso) }
        var archivos: [R.Archivo] = [], urls: [String: URL] = [:], nube = 0, local = Set<String>()
        for case let u as URL in e {
            if parar.on { break }
            let nombre = u.lastPathComponent
            if nombre.hasPrefix(".") {
                if nombre.hasSuffix(".icloud") { nube += 1 } else { e.skipDescendants() }   // iCloud sin bajar: no se toca; lo oculto, tampoco
                continue
            }
            guard let v = try? u.resourceValues(forKeys: Set(claves)) else { continue }
            let p = u.resolvingSymlinksInPath().path
            guard p.hasPrefix(base + "/") else { continue }
            let rel = String(p.dropFirst(base.count + 1))
            if v.isDirectory == true && v.isPackage != true {
                if !subcarpetas && !R.esRutaDeAlma(rel) { e.skipDescendants() }
                continue
            }
            guard v.isRegularFile == true || v.isPackage == true else { continue }
            let bajado = v.ubiquitousItemDownloadingStatus == nil || v.ubiquitousItemDownloadingStatus == .current
            if !bajado { nube += 1 }
            // La fecha del archivo: la de creación si es más vieja que la de cambio (un archivo copiado guarda la original).
            let fecha = [v.creationDate, v.contentModificationDate].compactMap { $0 }.min()
            archivos.append(R.Archivo(ruta: rel, bytes: Int64(v.fileSize ?? 0), fecha: fecha))
            urls[rel] = u
            if bajado && v.isRegularFile == true { local.insert(rel) }
        }
        // La huella solo de los posibles repetidos (mismo tamaño y tipo), bajados y de menos de 500 MB.
        let candidatos = R.candidatosRepetidos(archivos)
        for i in archivos.indices where candidatos.contains(archivos[i].ruta) && local.contains(archivos[i].ruta) && archivos[i].bytes < 500_000_000 {
            if parar.on { break }
            if let u = urls[archivos[i].ruta] { archivos[i].huella = huella(u) }
        }
        return .success(Lectura(archivos: archivos, enNube: nube))
    }

    nonisolated static func huella(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var sha = SHA256()
        while true {
            let d = autoreleasepool { (try? h.read(upToCount: 1 << 20)) ?? nil }
            guard let d, !d.isEmpty else { break }
            sha.update(data: d)
        }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Ordenar (mover y renombrar; nunca borrar)

    func ordenar() {
        guard carpeta() != nil, !plan.isEmpty, !paso.trabajando else { return }
        paso = .ordenando(0, plan.count)
        Task { _ = await self.moverPlan() }
    }

    struct Resultado: Equatable { var movidos: Int; var revisar: Int }

    /// «Ordenar ahora» de la Carpeta de archivos y el orden de noche (OrdenarRitmo): mira la carpeta y la ordena de una vez,
    /// sin el diálogo (Juan ya tocó Ordenar o eligió un ritmo). Igual que ordenar(): solo mueve y renombra, nunca borra y lo
    /// último se puede deshacer. nil si no hay carpeta, ya estaba trabajando, no pudo leerla o lo pararon.
    func ordenarSolo() async -> Resultado? {
        guard let raiz = carpeta(), !paso.trabajando else { return nil }
        aviso = nil; paso = .analizando
        parar.on = true; parar = BanderaParar()
        let b = parar, sub = incluirSubcarpetas
        let r = await Task.detached(priority: .utility) { OrdenarArchivos.leer(raiz, subcarpetas: sub, parar: b) }.value
        guard !b.on else { return nil }
        switch r {
        case .failure(let e):
            paso = .fallo(e.localizedDescription)
            return nil
        case .success(let l):
            plan = R.plan(l.archivos, hoy: Date(), forma: OrdenarFotos.shared.forma)
            revisados = l.archivos.count
            enNube = l.enNube
        }
        if plan.isEmpty {
            paso = .listo
            OrdenarRitmo.shared.ordenado(fotos: false)
            return Resultado(movidos: 0, revisar: 0)
        }
        paso = .ordenando(0, plan.count)
        return await moverPlan()
    }

    /// Mueve el plan (lo llaman ordenar() y ordenarSolo()). Solo moveItem, con NSFileCoordinator: nunca borra.
    private func moverPlan() async -> Resultado? {
        guard let raiz = carpeta(), !plan.isEmpty else { paso = plan.isEmpty ? .inicio : .listo; return nil }
        let p = plan
        aviso = nil
        let r = await Task.detached(priority: .userInitiated) {
            OrdenarArchivos.mover(p.map { ($0.desde, $0.hasta) }, raiz: raiz) { h, t in
                Task { @MainActor in OrdenarArchivos.shared.avanza(.ordenando(h, t)) }
            }
        }.value
        hechos = r.hechos.map { Hecho(desde: $0.0, hasta: $0.1) }
        CategoriasGuardadas.shared.archivosMovidos(r.hechos)   // cada archivo, pieza de su categoría (Ordenar por categorías)
        plan = []
        paso = .ordenado
        let movidos = Set(r.hechos.map { $0.0 })
        let rev = p.filter { $0.motivo != nil && movidos.contains($0.desde) }.count
        var t = "Listo: moví \(r.hechos.count) archivo\(r.hechos.count == 1 ? "" : "s")."
        if rev > 0 { t += " \(rev) quedaron en «\(R.paraRevisar)»: míralos en Archivos y borra tú lo que ya no sirva." }
        if r.fallos > 0 { t += " \(r.fallos) no se pudieron mover (siguen donde estaban)." }
        aviso = t
        OrdenarRitmo.shared.ordenado(fotos: false)   // el Ritmo cuenta desde aquí y el aviso de respaldo se corre
        return Resultado(movidos: r.hechos.count, revisar: rev)
    }

    /// Devuelve todo a su lugar (lo que se movió la última vez).
    func deshacer() {
        guard let raiz = carpeta(), !hechos.isEmpty, !paso.trabajando else { return }
        let vuelta = hechos.reversed().map { ($0.hasta, $0.desde) }
        paso = .ordenando(0, vuelta.count)
        Task {
            let r = await Task.detached(priority: .userInitiated) {
                OrdenarArchivos.mover(vuelta, raiz: raiz) { h, t in Task { @MainActor in OrdenarArchivos.shared.avanza(.ordenando(h, t)) } }
            }.value
            self.hechos = []
            CategoriasGuardadas.shared.archivosMovidos(r.hechos)   // las piezas vuelven a su ruta de antes
            self.paso = .inicio
            self.aviso = r.fallos == 0 ? "Deshecho: todo volvió a su lugar." : "Volvieron \(r.hechos.count); \(r.fallos) no pudieron volver."
        }
    }

    private func avanza(_ p: Paso) { if paso.trabajando { paso = p } }

    /// Mueve cada archivo (rutas relativas a `raiz`) con NSFileCoordinator, creando las carpetas que falten. Si el destino ya
    /// existe, usa «nombre (2)»: nunca pisa nada. Solo moveItem: aquí no se borra.
    nonisolated static func mover(_ lista: [(String, String)], raiz: URL, progreso: @escaping (Int, Int) -> Void) -> (hechos: [(String, String)], fallos: Int) {
        guard raiz.startAccessingSecurityScopedResource() else { return ([], lista.count) }
        defer { raiz.stopAccessingSecurityScopedResource() }
        let fm = FileManager.default
        let coord = NSFileCoordinator(filePresenter: nil)
        var hechos: [(String, String)] = [], fallos = 0
        for (i, (de, a)) in lista.enumerated() {
            let destinoRel = R.libre(a) { fm.fileExists(atPath: raiz.appendingPathComponent($0).path) }
            let desde = raiz.appendingPathComponent(de), hasta = raiz.appendingPathComponent(destinoRel)
            var ok = false
            do {
                try fm.createDirectory(at: hasta.deletingLastPathComponent(), withIntermediateDirectories: true)
                var errorC: NSError?
                coord.coordinate(writingItemAt: desde, options: .forMoving, writingItemAt: hasta, options: .forReplacing, error: &errorC) { d, h in
                    do {
                        coord.item(at: d, willMoveTo: h)
                        try fm.moveItem(at: d, to: h)
                        coord.item(at: d, didMoveTo: h)
                        ok = true
                    } catch {}
                }
            } catch {}
            if ok { hechos.append((de, destinoRel)) } else { fallos += 1 }
            if i % 20 == 0 { progreso(i, lista.count) }
        }
        progreso(lista.count, lista.count)
        return (hechos, fallos)
    }
}

/// El selector de carpetas de Archivos (iCloud Drive, En mi iPhone…), el mismo que se abre al subir un archivo en una página.
struct SelectorCarpeta: UIViewControllerRepresentable {
    let elegida: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        p.allowsMultipleSelection = false
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinador { Coordinador(elegida) }

    final class Coordinador: NSObject, UIDocumentPickerDelegate {
        let elegida: (URL) -> Void
        init(_ e: @escaping (URL) -> Void) { elegida = e }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let u = urls.first { elegida(u) }
        }
    }
}
