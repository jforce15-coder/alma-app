import Foundation

/// Un solo orden (MundoReglas), guardado en este teléfono. La ÚNICA que lee y escribe mundos.json: Application Support/Mundos,
/// fuera del respaldo de iCloud y cifrado mientras el teléfono está bloqueado (protección completa: son las páginas que la
/// persona visitó). Nada sale del teléfono: ni al Hub ni a la conversación con Alma.
/// Todo corre en su propia cola, fuera del hilo de la pantalla. Lo enseña MundosVista.
final class MundosGuardados {
    static let shared = MundosGuardados()
    typealias M = MundoReglas

    private let cola = DispatchQueue(label: "alma.mundos", qos: .utility)
    /// nil: todavía no se leyó, o no se pudo (teléfono bloqueado). Sin haber leído, nunca se escribe encima.
    private var estado: M.Estado?
    private var porEscribir = false

    /// La persona abrió esta página (`sello`: la prueba, MundoReglas.Rastro). `buscador`: el sitio es un buscador.
    func visito(_ url: String, titulo: String, buscador: Bool, sello: M.DeLaPersona) {
        let ahora = Date()
        cambiar { e in
            M.pagina(url, titulo: titulo, buscador: buscador, fecha: ahora, sello: sello).map { M.meter($0, en: e) } ?? e
        }
    }

    /// En esta página apareció algo privado (contraseña, código, tarjeta o llave): deja de estar guardada.
    func olvidar(_ url: String) {
        cambiar { M.olvidarPagina(url, en: $0) }
    }

    // MARK: - Lo que pide la pantalla (MundosVista)

    /// Lo guardado, ya repartido. nil: no se pudo leer (teléfono bloqueado). Contesta en el hilo de la pantalla.
    func mirar(_ listo: @escaping (M.Tablero?) -> Void) {
        cola.async(qos: .userInitiated) { [self] in
            if estado == nil { estado = leer() }
            contestar(nil, listo: { t, _ in listo(t) })
        }
    }

    /// Un cambio hecho a mano. Con un Rechazo, nada cambió.
    func aplicar(_ c: M.Cambio, listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        aMano({ try M.aplicar(c, a: $0) }, listo: listo)
    }

    func quitarPagina(_ url: String, listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        aMano({ M.olvidarPagina(url, en: $0) }, listo: listo)
    }

    func borrarPaginas(listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        // También la copia que se apartó por ilegible: borrar es borrar.
        cola.async(qos: .userInitiated) { [self] in if let u = ilegible { try? FileManager.default.removeItem(at: u) } }
        aMano({ M.olvidarPaginas($0) }, listo: listo)
    }

    func apagar(_ si: Bool, listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        aMano({ var e = $0; e.apagado = si; return e }, listo: listo)
    }

    /// Lo que ella toca se escribe en seguida: no espera a juntarse con otros cambios.
    private func aMano(_ cambio: @escaping (M.Estado) throws -> M.Estado, listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        cola.async(qos: .userInitiated) { [self] in
            guard let antes = estado ?? leer() else { contestar(nil, listo: listo); return }
            do {
                let e = try cambio(antes)
                estado = e
                if e != antes { escribir() }
                contestar(nil, listo: listo)
            } catch {
                estado = antes
                contestar(error as? M.Rechazo ?? .noExiste, listo: listo)
            }
        }
    }

    private func contestar(_ r: M.Rechazo?, listo: @escaping (M.Tablero?, M.Rechazo?) -> Void) {
        let t = estado.map { M.Tablero($0) }
        DispatchQueue.main.async { listo(t, r) }
    }

    private func cambiar(_ cambio: @escaping (M.Estado) -> M.Estado) {
        cola.async { [self] in
            guard let antes = estado ?? leer() else { return }
            let e = cambio(antes)
            estado = e
            if e != antes { escribirLuego() }
        }
    }

    // MARK: - El archivo

    private lazy var archivo: URL? = {
        guard var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Mundos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? dir.setResourceValues(rv)
        return dir.appendingPathComponent("mundos.json")
    }()

    private var ilegible: URL? { archivo?.deletingLastPathComponent().appendingPathComponent("mundos-ilegible.json") }

    private func leer() -> M.Estado? {
        guard let u = archivo else { return nil }
        guard FileManager.default.fileExists(atPath: u.path) else { return M.Estado() }
        guard let d = try? Data(contentsOf: u) else { return nil }   // bloqueado: se intenta en la próxima página
        if let e = try? JSONDecoder().decode(M.Estado.self, from: d) { return e }
        // No se entiende: se aparta, no se borra, y se empieza de nuevo.
        guard let aparte = ilegible else { return nil }
        try? FileManager.default.removeItem(at: aparte)
        guard (try? FileManager.default.moveItem(at: u, to: aparte)) != nil else { return nil }
        return M.Estado()
    }

    /// Junta los cambios de unos segundos en una sola escritura. Si no se pudo (se bloqueó el teléfono), va con el próximo cambio.
    private func escribirLuego() {
        guard !porEscribir else { return }
        porEscribir = true
        cola.asyncAfter(deadline: .now() + 2) { [self] in
            porEscribir = false
            escribir()
        }
    }

    private func escribir() {
        guard let e = estado, var u = archivo, let d = try? JSONEncoder().encode(e) else { return }
        try? d.write(to: u, options: [.atomic, .completeFileProtection])
        // Escribir de una vez reemplaza el archivo: se vuelve a marcar fuera del respaldo.
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? u.setResourceValues(rv)
    }
}
