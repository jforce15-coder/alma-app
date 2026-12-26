import CryptoKit
import UIKit

/// Un solo orden (MundoReglas), guardado en este teléfono. La ÚNICA que lee y escribe sus archivos: Application Support/Mundos,
/// fuera del respaldo de iCloud y protegidos con el código del iPhone (bloqueado, no se pueden leer: son las páginas que la
/// persona visitó). Nada sale del teléfono: ni al Hub ni a la conversación con Alma.
///  · Cada cuenta tiene su archivo, con la huella de su correo en el nombre (nunca el correo). Sin cuenta no se guarda ni se
///    enseña nada, y salir de la cuenta no borra lo suyo.
///  · Todo corre en su propia cola, fuera del hilo de la pantalla. Se llama desde el hilo principal: ahí se mira de quién es, y
///    ese dueño va con el pedido aunque la cuenta cambie mientras espera. Lo enseña MundosVista.
final class MundosGuardados {
    static let shared = MundosGuardados()
    typealias M = MundoReglas
    typealias Listo = (M.Tablero?, M.Rechazo?) -> Void

    /// Entró o salió una cuenta: la pantalla que esté abierta vuelve a preguntar.
    static let cuentaNueva = Notification.Name("MundosGuardados.cuentaNueva")
    static func cambioLaCuenta() {
        DispatchQueue.main.async {
            // La página vuelve a mandar la misma sesión muchas veces: solo avisa si de verdad es otra persona.
            let ahora = yo()
            guard ahora != ultimaCuenta else { return }
            ultimaCuenta = ahora
            NotificationCenter.default.post(name: cuentaNueva, object: nil)
        }
    }
    private static var ultimaCuenta: String?

    private let cola = DispatchQueue(label: "alma.mundos", qos: .utility)
    /// De quién es `estado`.
    private var de: String?
    /// nil: todavía no se leyó, o no se pudo (teléfono bloqueado). Sin haber leído, nunca se escribe encima.
    private var estado: M.Estado?
    /// Hay cambios que todavía no están en el archivo.
    private var sucio = false
    private var porEscribir = false
    /// Lo privado que apareció cuando no se podía leer: se quita en cuanto se pueda. Solo en memoria.
    private var porOlvidar: [String: [(M.Estado) -> M.Estado]] = [:]

    private init() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { [weak self] _ in self?.ponerAlDia() }
        nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.ponerAlDia() }
        // Al bloquear, lo leído sale de la memoria (si ya está en el archivo); vuelve al desbloquear.
        nc.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.cola.async { if !self.sucio || self.escribir() { self.estado = nil } }
        }
    }

    // MARK: - Lo que avisa el Navegador

    /// La persona abrió esta página (`sello`: la prueba, MundoReglas.Rastro). `buscador`: el sitio es un buscador.
    func visito(_ url: String, titulo: String, buscador: Bool, sello: M.DeLaPersona) {
        let ahora = Date()
        guard let quien = Self.yo() else { return }
        cola.async { [self] in
            guard let antes = leido(quien) else { return }
            poner(M.pagina(url, titulo: titulo, buscador: buscador, fecha: ahora, sello: sello).map { M.meter($0, en: antes) } ?? antes)
        }
    }

    /// El detector vio algo privado en esta página.
    func aparecioPrivado(_ s: NavegadorReglas.Senales, en url: String, titulo: String) {
        guard let quien = Self.yo() else { return }
        cola.async { [self] in
            let quitar = { M.aparecioPrivado(s, url: url, titulo: titulo, en: $0) }
            guard let antes = leido(quien) else { porOlvidar[quien, default: []].append(quitar); return }
            poner(quitar(antes))
        }
    }

    private func poner(_ e: M.Estado) {
        guard e != estado else { return }
        estado = e; sucio = true
        escribirLuego()
    }

    // MARK: - Lo que pide la pantalla (MundosVista). Contesta en el hilo de la pantalla.

    func mirar(_ listo: @escaping Listo) { aMano({ $0 }, listo) }
    /// Un cambio hecho a mano. Con un Rechazo de MundoReglas, nada cambió.
    func aplicar(_ c: M.Cambio, _ listo: @escaping Listo) { aMano({ try M.aplicar(c, a: $0) }, listo) }
    func quitarPagina(_ url: String, _ listo: @escaping Listo) { aMano({ M.olvidarPagina(url, en: $0) }, listo) }
    func permitir(_ si: Bool, _ listo: @escaping Listo) { aMano({ var e = $0; e.permiso = si ? .si : .no; return e }, listo) }
    /// Ya vio la pregunta en la cuadrícula: ahí no sale otra vez.
    func invitada() { aMano({ var e = $0; e.invitada = true; return e }, { _, _ in }) }
    /// También la copia que se apartó por ilegible: borrar es borrar.
    func borrarPaginas(_ listo: @escaping Listo) { aMano({ M.olvidarPaginas($0) }, conLaAparte: true, listo) }

    /// Lo que ella toca se escribe en seguida, y si no se pudo se le dice.
    private func aMano(_ cambio: @escaping (M.Estado) throws -> M.Estado, conLaAparte: Bool = false, _ listo: @escaping Listo) {
        guard let quien = Self.yo() else { listo(nil, .sinCuenta); return }
        cola.async(qos: .userInitiated) { [self] in
            var r: M.Rechazo?
            if let antes = leido(quien) {
                do {
                    let e = try cambio(antes)
                    if e != antes { estado = e; sucio = true; if !escribir() { r = .noSeGuardo } }
                    if conLaAparte, !quitarLaAparte(quien) { r = .noSeGuardo }
                } catch { r = error as? M.Rechazo ?? .noExiste }
            } else { r = .noSeLeyo }
            let t = r == .noSeLeyo ? nil : estado.map { M.Tablero($0) }
            DispatchQueue.main.async {
                // La cuenta cambió mientras tanto: lo de otra persona no se enseña.
                if Self.yo() == quien { listo(t, r) } else { listo(nil, .sinCuenta) }
            }
        }
    }

    // MARK: - De quién es

    /// La huella del correo de la cuenta de ahora, o nil si nadie entró o si ya salió (LoDeHoy.yo).
    private static func yo() -> String? {
        LoDeHoy.yo().map { SHA256.hash(data: Data(("mundos:" + $0).utf8)).map { String(format: "%02x", $0) }.joined() }
    }

    /// Lo de esta cuenta, leído si hace falta. nil: no se pudo leer.
    private func leido(_ quien: String) -> M.Estado? {
        if de != quien {
            guard !sucio || escribir() else { return nil }   // primero, lo de la cuenta de antes a su archivo
            estado = nil; de = quien
        }
        if estado == nil, let e = leer(quien) {
            estado = e
            let l = porOlvidar.removeValue(forKey: quien) ?? []
            poner(l.reduce(e) { $1($0) })
        }
        return estado
    }

    /// Lo que quedó sin escribir y lo que quedó sin quitar.
    private func ponerAlDia() {
        let quien = Self.yo()
        cola.async { [self] in
            if sucio { escribir() }
            if let quien, porOlvidar[quien] != nil { _ = leido(quien) }
        }
    }

    // MARK: - El archivo

    private lazy var carpeta: URL? = {
        guard var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Mundos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? dir.setResourceValues(rv)
        return dir
    }()
    private func archivo(_ quien: String) -> URL? { carpeta?.appendingPathComponent("mundos-" + quien + ".json") }
    private func aparte(_ quien: String) -> URL? { carpeta?.appendingPathComponent("mundos-" + quien + "-ilegible.json") }

    private func quitarLaAparte(_ quien: String) -> Bool {
        guard let u = aparte(quien), FileManager.default.fileExists(atPath: u.path) else { return true }
        return (try? FileManager.default.removeItem(at: u)) != nil
    }

    private func leer(_ quien: String) -> M.Estado? {
        guard let u = archivo(quien), let a = aparte(quien) else { return nil }
        guard FileManager.default.fileExists(atPath: u.path) else { return M.Estado() }
        guard let d = try? Data(contentsOf: u) else { return nil }   // bloqueado: se intenta la próxima vez
        if let e = try? JSONDecoder().decode(M.Estado.self, from: d) { return e }
        // No se entiende: se aparta, no se borra, y se empieza de nuevo (sin guardar páginas, hasta que ella diga que sí).
        guard quitarLaAparte(quien), (try? FileManager.default.moveItem(at: u, to: a)) != nil else { return nil }
        return M.Estado()
    }

    /// Junta los cambios de unos segundos en una sola escritura.
    private func escribirLuego() {
        guard !porEscribir else { return }
        porEscribir = true
        cola.asyncAfter(deadline: .now() + 2) { [self] in
            porEscribir = false
            if sucio { escribir() }
        }
    }

    /// ¿Se pudo? Si no (se bloqueó el teléfono, no hay espacio), queda en memoria y se intenta otra vez al desbloquear o con el próximo cambio.
    @discardableResult private func escribir() -> Bool {
        guard let quien = de, let e = estado, var u = archivo(quien), let d = try? JSONEncoder().encode(e) else { return false }
        do { try d.write(to: u, options: [.atomic, .completeFileProtection]) } catch { return false }
        // Escribir de una vez reemplaza el archivo: se vuelve a marcar fuera del respaldo.
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? u.setResourceValues(rv)
        sucio = false
        return true
    }
}
