import Foundation

/// LA PUERTA A CLUBS (Hub Decisión 065; glosario: «la interfaz chica por la que un Módulo se enlaza a Clubs»). Un módulo solo
/// conoce este protocolo y la puerta abierta (PuertasAClubs.abierta): si no hay Clubs en la app, es nil y el módulo funciona
/// completo sin ella. A Clubs llega solo lo que la persona decide compartir.
///   · compartir(moment:titulo:): Moments, después de escoger un Moment, «Compartir en un grupo» (T5). El Moment se COPIA
///     a la carpeta privada de Clubs (el de Moments se queda donde estaba) y sale en tu circulito del grupo. Devuelve el
///     nombre del grupo donde quedó.
/// Nunca al revés: lo del grupo no sale por aquí hacia Moments, Fotos ni otra app (spec A.10).
protocol PuertaAClubs: AnyObject {
    func compartir(moment archivo: URL, titulo: String?) throws -> String
}

/// La puerta abierta: dentro de Alma, la de Clubs (que vive en la misma app); en una app sin Clubs no existe este archivo.
enum PuertasAClubs {
    static let abierta: PuertaAClubs? = ClubsPuerta.compartida
}

/// La Puerta de Clubs en la fase 1: lo compartido va al grupo de ejemplo (el único) y vive en el teléfono, en
/// Application Support/Clubs/Moments, con protección completa (cifrado mientras el teléfono está bloqueado) y fuera de la
/// copia de seguridad; lo que ya no está vigente (24 h) se borra. Las fotos y los videos nunca salen del teléfono. En la
/// fase 2 el servidor de verdad lo sube al grupo que la persona elija (ClubsServidorNube).
final class ClubsPuerta: PuertaAClubs {
    typealias R = ClubsMomentsGrupoReglas
    static let compartida = ClubsPuerta()

    /// La carpeta de Clubs (Application Support/Clubs) y la de los Moments compartidos.
    let raiz: URL
    var carpeta: URL { raiz.appendingPathComponent("Moments", isDirectory: true) }
    private var indice: URL { carpeta.appendingPathComponent("compartidos.json") }

    init(raiz: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        self.raiz = raiz ?? base.appendingPathComponent("Clubs", isDirectory: true)
    }

    enum Fallo: Error { case sinArchivo }

    func compartir(moment archivo: URL, titulo: String?) throws -> String {
        guard FileManager.default.fileExists(atPath: archivo.path) else { throw Fallo.sinArchivo }
        let dir = try carpetaLista()
        let id = UUID().uuidString
        let nombre = R.nombreArchivo(id: id, extension: archivo.pathExtension)
        let destino = dir.appendingPathComponent(nombre)
        try FileManager.default.copyItem(at: archivo, to: destino)
        try proteger(destino)
        let t = (titulo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nuevo = R.Compartido(id: id, titulo: t.isEmpty ? R.tituloDeFabrica : t, creado: Date(), archivo: nombre)
        let (lista, borrar) = R.agregar(nuevo, a: leer(), ahora: Date())
        try guardar(lista)
        borrar.forEach { try? FileManager.default.removeItem(at: dir.appendingPathComponent($0)) }
        return ClubsServidorEjemplo.nombreGrupo
    }

    /// Lo que compartiste y sigue vigente, como Moments del grupo de `yo` (lo vencido se borra del teléfono).
    func moments(de yo: String, ahora: Date = Date()) -> [ClubsMoment] {
        let lista = leer()
        let (quedan, borrar) = R.podar(lista, ahora: ahora)
        if !borrar.isEmpty {
            borrar.forEach { try? FileManager.default.removeItem(at: carpeta.appendingPathComponent($0)) }
            try? guardar(quedan)
        }
        return R.comoMoments(quedan, de: yo, carpeta: carpeta.path, ahora: ahora)
            .filter { m in m.archivo.map { FileManager.default.fileExists(atPath: $0) } ?? false }
    }

    // MARK: - En el teléfono

    private func leer() -> [R.Compartido] {
        guard let d = try? Data(contentsOf: indice) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        return (try? dec.decode([R.Compartido].self, from: d)) ?? []
    }

    private func guardar(_ lista: [R.Compartido]) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        let d = try enc.encode(lista)
        try d.write(to: indice, options: [.atomic, .completeFileProtection])
        try proteger(indice)
    }

    /// Application Support/Clubs/Moments, creada, con protección completa y fuera de la copia de seguridad (también Clubs).
    @discardableResult
    func carpetaLista() throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: carpeta, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        try proteger(raiz)
        try proteger(carpeta)
        return carpeta
    }

    /// Protección completa y fuera de la copia de seguridad (iCloud o la computadora).
    private func proteger(_ u: URL) throws {
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: u.path)
        var url = u
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try url.setResourceValues(v)
    }
}
