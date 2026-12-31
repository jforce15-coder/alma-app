import Foundation

/// EL SERVIDOR DE CLUBS, DETRÁS DE UNA INTERFAZ (Hub Decisión 067). La pantalla solo conoce este protocolo:
///   · Fase 1 (hoy): ClubsServidorEjemplo, el grupo de ejemplo que vive en el teléfono (personas dibujadas, nombres
///     inventados). Lo que grabas ahí se queda en tu teléfono y se borra al salir del ejemplo.
///   · Fase 2 (espera las respuestas de Juan: dónde se guarda, quién entra, cómo avisa): ClubsServidorNube, el único archivo de
///     Clubs con red. La pantalla no cambia: solo cambia lo que devuelve ClubsServidores.elegido().
/// Todo es async y puede fallar (la fase 2 va por la red); el de ejemplo contesta al instante.
protocol ClubsServidor: AnyObject {
    /// ¿Es el grupo de ejemplo? (la pantalla lo marca «Ejemplo»).
    var esEjemplo: Bool { get }
    /// Mis grupos, con cuántas notas nuevas tiene cada uno (lo nuevo primero).
    func grupos() async throws -> [ClubsFicha]
    /// Las historias del grupo en orden de tiempo (lo más viejo primero); con `desde`, solo lo creado después.
    func historias(grupo: String, desde: Date?) async throws -> [ClubsNota]
    /// Manda una nota mía al grupo; devuelve la nota como quedó guardada.
    func mandar(nota: ClubsNota, grupo: String) async throws -> ClubsNota
    /// Borra una nota (la mía, o cualquiera si soy el anfitrión).
    func borrar(nota: String, grupo: String) async throws
    /// Marca notas como oídas.
    func marcarOidas(_ notas: [String], grupo: String) async throws
    /// Los Moments que las personas compartieron al grupo.
    func moments(grupo: String) async throws -> [ClubsMoment]
    /// Marca un Moment como visto.
    func marcarVisto(moment: String, grupo: String) async throws
    /// La Reunión del grupo acordada, si hay una.
    func reunion(grupo: String) async throws -> ClubsReunion?
    /// El enlace para invitar a alguien (solo el anfitrión).
    func invitar(grupo: String) async throws -> URL
    /// Entrar a un grupo con su enlace.
    func unirse(enlace: URL) async throws -> ClubsGrupo
    /// Salir de un grupo; con `borrarLoMio`, también mis notas.
    func salir(grupo: String, borrarLoMio: Bool) async throws
    /// Sacar a una persona (solo el anfitrión).
    func sacar(persona: String, grupo: String) async throws
    /// El Resumen del grupo desde una fecha (la última visita).
    func resumen(grupo: String, desde: Date?) async throws -> ClubsResumen
    /// La Carpeta del grupo (T18): las fotos y los archivos que subieron las personas, ya clasificados.
    func carpeta(grupo: String) async throws -> [ClubsPieza]
    /// Sube una pieza mía (con sus datos; nil en lo dibujado); devuelve la pieza como quedó guardada.
    func subir(pieza: ClubsPieza, datos: Data?, grupo: String) async throws -> ClubsPieza
    /// Borra una pieza (la mía, o cualquiera si soy el anfitrión).
    func borrar(pieza: String, grupo: String) async throws
    /// Descubre: los clubes abiertos que se pueden conocer (nunca un Grupo privado).
    func descubre() async throws -> [ClubsClub]
    /// Pedir entrar a un club de Descubre (fase 2: el de ejemplo contesta soloConServidor).
    func pedirEntrar(club: String) async throws
    /// La carpeta privada (protegida y fuera de iCloud: ClubsDisco) donde queda lo que grabas antes de mandarlo (T3). En la
    /// fase 1 no sale de ahí: el de ejemplo la borra al cerrar.
    func carpetaLista() throws -> URL
    /// Al cerrar Clubs: el de ejemplo borra lo que grabaste en él.
    func cerrar()
}

/// Lo que un servidor contesta cuando algo no se puede.
enum ClubsFallo: Error, Equatable {
    /// El grupo, la nota o la persona no existe.
    case noExiste
    /// No te toca (borrar lo de otro sin ser el anfitrión, por ejemplo).
    case noTeToca
    /// Necesita el servidor de verdad (invitar, entrar con un enlace): llega en la fase 2.
    case soloConServidor

    var texto: String {
        switch self {
        case .noExiste: return "Eso ya no está en el grupo."
        case .noTeToca: return "Eso solo lo puede hacer el anfitrión del grupo."
        case .soloConServidor: return "Eso llega cuando Clubs tenga su servidor. Por ahora es un grupo de ejemplo."
        }
    }
}

/// Donde Clubs guarda en el teléfono (T12, supuesto S12): Application Support/Clubs, con protección completa del iPhone (con
/// el teléfono bloqueado no se lee) y fuera de la copia de seguridad (iCloud o la computadora). Lo que se crea dentro de una
/// carpeta protegida nace con su protección.
enum ClubsDisco {
    /// Application Support/Clubs.
    static var raiz: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Clubs", isDirectory: true)
    }

    /// Crea la carpeta (y las de arriba) y la protege; si está dentro de Clubs, también Clubs.
    static func preparar(_ carpeta: URL) throws {
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let r = raiz.standardizedFileURL.path
        if carpeta.standardizedFileURL.path.hasPrefix(r + "/") { try proteger(raiz) }
        try proteger(carpeta)
    }

    /// Protección completa (en el iPhone) y fuera de la copia de seguridad.
    static func proteger(_ u: URL) throws {
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: u.path)
        #endif
        var url = u
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try url.setResourceValues(v)
    }
}

/// Qué servidor usa Clubs. Fase 1: siempre el de ejemplo.
enum ClubsServidores {
    static func elegido() -> ClubsServidor { ClubsServidorEjemplo() }
}
