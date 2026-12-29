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
    /// Los últimos cambios a mano, para deshacer (tope CategoriasReglas.topeDeshacer). Solo en memoria.
    @Published private(set) var historial: [C.Paso] = []
    /// El aviso corto del último cambio («La moviste a «Bancos»…»), con Deshacer.
    @Published private(set) var aviso: String?

    private init() {
        var e = Self.leer() ?? C.Estado()
        C.asegurarFabrica(&e)
        estado = e
    }

    /// Al terminar de ordenar las fotos (OrdenarFotos): lo nuevo entra a su categoría (CategoriasReglas.meter).
    func meter(_ fotos: [OrdenarReglas.Foto], todas: Bool) {
        indice = nil   // Vision acaba de mirar: buscar vuelve a leer el índice
        // Juan, 18-dic-2026: por defecto, categoría › año (CategoriasReglas.porDefecto).
        // T2 (Juan, 17-dic-2026): además se suman Viajes, Fotos artísticas y Personas (CategoriasPropuestasReglas).
        poner(C.porDefecto(C.meter(fotos, en: estado, todas: todas,
                                   ademas: CategoriasPropuestasReglas.ademas(fotos), propuestas: CategoriasPropuestasReglas.todas)))
    }

    // MARK: - Buscar con palabras (T4)

    /// El índice de fotos (lo que vio Vision y lo leído de capturas y documentos), solo en este teléfono: se lee una vez fuera
    /// del hilo principal y otra vez después de ordenar.
    private var indice: [String: OrdenarReglas.Vista]?

    func indiceParaBuscar() async -> [String: OrdenarReglas.Vista] {
        if let i = indice { return i }
        let i = await Task.detached(priority: .userInitiated) { OrdenarFotos.leerIndice() }.value
        indice = i
        return i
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

    /// «Quitar los álbumes de Alma» (OrdenarFotos): ya no hay álbumes que seguir; las categorías se quedan.
    func albumesQuitados() {
        var e = estado
        e.albumes = [:]
        poner(e)
    }

    // MARK: - Cambiar a mano (T3): la única puerta es CategoriasReglas.aplicar

    /// Aplica un cambio a mano. nil si se pudo; si no, el texto de por qué no (nombre vacío, repetido…).
    @discardableResult func cambiar(_ c: C.Cambio) -> String? {
        do {
            let r = try C.aplicar(c, a: estado, nuevoId: "u-" + UUID().uuidString)
            historial.append(r.paso)
            if historial.count > C.topeDeshacer { historial.removeFirst(historial.count - C.topeDeshacer) }
            poner(r.estado)
            aviso = r.aviso
            alDia(r.fotos)
            return nil
        } catch let x as C.Rechazo {
            return x.texto
        } catch {
            return error.localizedDescription
        }
    }

    /// Deshace el último cambio a mano (y sus álbumes en Fotos).
    func deshacer() {
        guard let p = historial.popLast() else { return }
        let r = C.deshacer(p, en: estado)
        poner(r.estado)
        aviso = "Deshecho: quedó como antes."
        alDia(r.fotos)
    }

    func quitarAviso() { aviso = nil }

    /// Los álbumes de «Alma · Categorías» al día con el cambio (agregar, quitar o renombrar; nunca borrar). Solo si los
    /// álbumes ya se armaron alguna vez (Ordenar Por categorías); si no, se arman al ordenar.
    private func alDia(_ acciones: [C.AccionFotos]) {
        guard !acciones.isEmpty, !estado.albumes.isEmpty else { return }
        // cada álbum en su carpeta de ahora y con su nombre (Alma · Categorías › Personas y familia › 2024)
        let lugares = C.lugaresFotos(estado)
        let guardados = estado.albumes
        Task {
            let ids = await OrdenarFotos.shared.categoriasEnFotos(acciones, lugares: lugares, guardados: guardados)
            self.albumesArmados(ids)
        }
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
