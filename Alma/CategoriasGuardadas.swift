import Foundation

/// Las categorías de Ordenar el teléfono guardadas en este iPhone (Juan, 16-dic-2026). La ÚNICA que lee y escribe
/// categorias.json: Application Support/Ordenar, fuera del respaldo de iCloud (isExcludedFromBackup) y con protección hasta
/// el primer desbloqueo (de noche, con el iPhone bloqueado, el orden sola también la usa). Solo ids de PhotoKit, rutas
/// relativas, fechas y nombres de categorías: ninguna foto. Nada sale del teléfono. La lógica es CategoriasReglas; la vista
/// (CategoriasVista) solo lee `estado` y pide cambios por aquí.
@MainActor
final class CategoriasGuardadas: ObservableObject {
    static let shared = CategoriasGuardadas()
    typealias C = CategoriasReglas

    @Published private(set) var estado: C.Estado

    private init() {
        var e = Self.leer() ?? C.Estado()
        C.asegurarFabrica(&e)
        estado = e
    }

    /// Al terminar de ordenar las fotos (OrdenarFotos): lo nuevo entra a su categoría (CategoriasReglas.meter).
    func meter(_ fotos: [OrdenarReglas.Foto], todas: Bool) {
        poner(C.meter(fotos, en: estado, todas: todas))
    }

    /// Lo que OrdenarArchivos movió (o devolvió al deshacer): las piezas de archivo siguen a su ruta nueva.
    func archivosMovidos(_ pares: [(String, String)]) {
        guard !pares.isEmpty else { return }
        poner(C.moverArchivos(pares, en: estado))
    }

    /// Los álbumes que hay que armar en «Alma · Categorías»: cada categoría con sus fotos (los archivos no van a Fotos).
    func albumesParaFotos() -> [C.AlbumCategoria] { C.albumes(estado) }

    /// Los identificadores de los álbumes que OrdenarFotos encontró o creó.
    func albumesArmados(_ ids: [String: String]) {
        guard !ids.isEmpty else { return }
        var e = estado
        e.albumes.merge(ids) { $1 }
        poner(e)
    }

    private func poner(_ e: C.Estado) {
        guard e != estado else { return }
        estado = e
        let copia = e
        Self.cola.async { Self.guardar(copia) }
    }

    // MARK: - El archivo (solo en este teléfono)

    nonisolated private static let cola = DispatchQueue(label: "alma.ordenar.categorias", qos: .utility)

    nonisolated private static var archivo: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        var dir = base.appendingPathComponent("Ordenar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? dir.setResourceValues(rv)
        return dir.appendingPathComponent("categorias.json")
    }

    nonisolated private static func leer() -> C.Estado? {
        guard let u = archivo, let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(C.Estado.self, from: d)
    }

    /// Cada escritura vuelve a marcar el archivo fuera del respaldo (escribir de una vez lo reemplaza).
    nonisolated private static func guardar(_ e: C.Estado) {
        guard var u = archivo, let d = try? JSONEncoder().encode(e) else { return }
        try? d.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? u.setResourceValues(rv)
    }
}
