import Foundation

/// Lo que se ocultó en cada sitio del Navegador de Alma (OcultarReglas) y la sal de este aparato para sus huellas. Un archivo
/// propio: fuera de la copia de iCloud y con protección completa (con el teléfono bloqueado no se puede leer).
final class Ocultos {
    static let shared = Ocultos()
    private struct Guardado: Codable { var sal: String; var sitios: [OcultarReglas.Sitio] }
    /// nil: todavía no se pudo leer (teléfono bloqueado). Nunca se escribe encima de lo que no se leyó.
    private var guardado: Guardado?

    var sitios: [OcultarReglas.Sitio] { leido()?.sitios ?? [] }
    /// Vacía mientras no se pueda leer: así la página no deja señalar.
    var sal: String { leido()?.sal ?? "" }

    @discardableResult
    func guardar(_ l: [OcultarReglas.Sitio]) -> Bool {
        guard var g = leido(), let u = Ocultos.archivo else { return false }
        g.sitios = l
        guard let d = try? JSONEncoder().encode(g), (try? d.write(to: u, options: [.atomic, .completeFileProtection])) != nil else { return false }
        guardado = g
        return true
    }

    private func leido() -> Guardado? {
        if let g = guardado { return g }
        guard let u = Ocultos.archivo else { return nil }
        if FileManager.default.fileExists(atPath: u.path) {
            guard let d = try? Data(contentsOf: u) else { return nil }
            if let g = try? JSONDecoder().decode(Guardado.self, from: d), !g.sal.isEmpty { guardado = g; return g }
        }
        guardado = Guardado(sal: (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: ""), sitios: [])
        return guardado
    }

    /// La carpeta es la que queda fuera de la copia: el archivo se reemplaza entero en cada cambio y perdería la marca.
    private static var archivo: URL? {
        guard var c = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Ocultos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        guard (try? c.setResourceValues(v)) != nil else { return nil }
        return c.appendingPathComponent("ocultos.json")
    }
}
