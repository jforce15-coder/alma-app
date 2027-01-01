import CryptoKit
import SwiftUI

/// Dónde vive la figura propia: solo en este aparato, cifrada con el bloqueo del iPhone y fuera de la copia de iCloud. Son tres
/// archivos: la que se ve, la anterior y la que se acaba de traer (todavía sin aceptar). Nada de aquí usa la red ni el Hub: lo
/// cuida «Probar la figura propia» (testflight.yml). Es privado a este archivo: nadie más en la app puede leer el cuerpo.
private enum CuerpoPropioGuardado {
    typealias R = CuerpoPropioReglas
    enum Lugar: String { case figura, anterior, nueva, paso }
    static var raiz: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CuerpoPropio", isDirectory: true) }
    static func url(_ l: Lugar) -> URL { raiz.appendingPathComponent(l.rawValue + "." + R.extensionArchivo) }
    static func hay(_ l: Lugar) -> Bool { FileManager.default.fileExists(atPath: url(l).path) }

    private static func preparaRaiz() throws {
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var r = raiz, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try r.setResourceValues(v)
    }
    static func huella(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    /// Lee y revisa lo guardado. Va entero a la memoria a propósito: un archivo cifrado y mapeado se vuelve ilegible al bloquear.
    static func abre(_ l: Lugar) throws -> CuerpoPropioLeida {
        guard let d = FileManager.default.contents(atPath: url(l).path) else { throw R.Fallo.rota }
        let f = try R.lee(d, huella: huella)
        guard let p = f.piezas["foto"] else { throw R.Fallo.rota }
        return CuerpoPropioLeida(figura: f, datos: d, foto: try foto(d.subdata(in: p.desde..<(p.desde + p.largo))))
    }
    /// La foto con que se ve al instante, al tamaño de la pantalla. Es la única que sale de aquí, y ya pasó por la regla de la ropa.
    private static func foto(_ d: Data) throws -> UIImage {
        guard let s = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2_600,
                                                                 kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              let rgb = CGColorSpace(name: CGColorSpace.sRGB) else { throw R.Fallo.rota }
        let a = i.width, h = i.height, orden = CGImageAlphaInfo.noneSkipLast.rawValue
        var px = [UInt8](repeating: 0, count: a * h * 4)
        let pintada = px.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: a, height: h, bitsPerComponent: 8, bytesPerRow: a * 4, space: rgb, bitmapInfo: orden) else { return false }
            c.draw(i, in: CGRect(x: 0, y: 0, width: a, height: h))
            return true
        }
        guard pintada else { throw R.Fallo.rota }
        if try R.cuida(&px, ancho: a, alto: h) == .entero { return UIImage(cgImage: i) }
        guard let p = CGDataProvider(data: Data(px) as CFData),
              let solo = CGImage(width: a, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: a * 4, space: rgb, bitmapInfo: CGBitmapInfo(rawValue: orden),
                                 provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { throw R.Fallo.rota }
        return UIImage(cgImage: solo)
    }

    /// Trae el archivo a «nueva», ya revisado y cifrado. El original no se toca.
    static func trae(_ origen: URL) throws -> CuerpoPropioLeida {
        let permiso = origen.startAccessingSecurityScopedResource()
        defer { if permiso { origen.stopAccessingSecurityScopedResource() } }
        var fallo: NSError?, r: Result<Data, Error> = .failure(R.Fallo.rota)
        // Si está en iCloud, esto espera a que baje.
        NSFileCoordinator().coordinate(readingItemAt: origen, options: .withoutChanges, error: &fallo) { u in r = Result { try junta(u) } }
        let d = try r.get()
        _ = try R.lee(d, huella: huella)
        if let libre = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           libre < Int64(d.count) + 100_000_000 { throw R.Fallo.sinEspacio }
        do {
            try preparaRaiz()
            borra(.nueva)
            try d.write(to: url(.nueva), options: [.atomic, .completeFileProtection])
        } catch { throw R.Fallo.noSeGuardo }
#if !targetEnvironment(simulator)
        guard (try? FileManager.default.attributesOfItem(atPath: url(.nueva).path)[.protectionKey]) as? FileProtectionType == .complete else { borra(.nueva); throw R.Fallo.noSeGuardo }
#endif
        do { return try abre(.nueva) } catch { borra(.nueva); throw error }   // la que no se puede enseñar no se queda
    }
    /// Por pedazos y con tope: lo que diga el sistema sobre el tamaño no basta.
    private static func junta(_ u: URL) throws -> Data {
        guard (try u.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { throw R.Fallo.noEsFigura }
        let lee = try FileHandle(forReadingFrom: u)
        defer { try? lee.close() }
        var d = Data()
        while let p = try lee.read(upToCount: 1 << 20), !p.isEmpty {
            d.append(p)
            guard d.count <= R.maxArchivo else { throw R.Fallo.muyPesada }
        }
        return d
    }

    /// Lo nuevo pasa a ser la figura y la que había queda de anterior. Si algo falla, todo queda como estaba.
    static func acepta() throws {
        let f = FileManager.default
        repara()
        do {
            if hay(.figura) {
                if hay(.anterior) { try f.removeItem(at: url(.anterior)) }
                try f.moveItem(at: url(.figura), to: url(.anterior))
            }
            do { try f.moveItem(at: url(.nueva), to: url(.figura)) } catch { try? f.moveItem(at: url(.anterior), to: url(.figura)); throw error }
        } catch { throw R.Fallo.noSeGuardo }
    }
    /// La figura y la anterior se cambian de lugar; hacerlo dos veces deja todo como estaba.
    static func cambia() {
        let f = FileManager.default
        repara()
        if hay(.figura) { try? f.moveItem(at: url(.figura), to: url(.paso)) }
        if hay(.anterior), !hay(.figura) { try? f.moveItem(at: url(.anterior), to: url(.figura)) }
        repara()
    }
    /// Si el cambio se cortó a la mitad, la que iba de paso vuelve a un lugar libre: nunca se pierde.
    static func repara() {
        guard hay(.paso) else { return }
        for l in [Lugar.anterior, .figura] where !hay(l) { try? FileManager.default.moveItem(at: url(.paso), to: url(l)); return }
    }
    static func borra(_ l: Lugar) { try? FileManager.default.removeItem(at: url(l)) }
    /// Borra todo y dice si de verdad ya no está.
    static func borraTodo() -> Bool {
        try? FileManager.default.removeItem(at: raiz)
        return !FileManager.default.fileExists(atPath: raiz.path)
    }
}

/// Una figura revisada y lista para verse: sus datos y su foto, solo en memoria.
final class CuerpoPropioLeida: Identifiable, Sendable {
    let figura: CuerpoPropioReglas.Figura, datos: Data, foto: UIImage
    var id: String { figura.id }
    init(figura: CuerpoPropioReglas.Figura, datos: Data, foto: UIImage) { self.figura = figura; self.datos = datos; self.foto = foto }
}

/// La figura propia en Health: cuál se ve, la que se está trayendo y lo que la persona decide. Una sola para toda la app, porque
/// el archivo puede llegar («Compartir → Alma») antes de que Health esté abierta.
@MainActor final class CuerpoPropioModelo: ObservableObject {
    static let shared = CuerpoPropioModelo()
    /// Nace al abrir la app (AlmaApp): la que se trajo y nadie aceptó, porque la app se cerró antes, no espera a que alguien entre a Health.
    private init() { CuerpoPropioGuardado.borra(.nueva) }

    @Published private(set) var figura: CuerpoPropioLeida?
    /// Todavía no se sabe si hay figura: la portada espera un instante en vez de enseñar otro cuerpo y cambiarlo.
    @Published private(set) var buscando = CuerpoPropioGuardado.hay(.figura)
    /// La que se acaba de traer: se enseña antes de reemplazar nada.
    @Published var nueva: CuerpoPropioLeida?
    @Published private(set) var trayendo = false
    @Published var aviso: String?
    /// Cuántas veces el visor se cerró solo por falta de memoria: a la segunda, se queda la foto.
    @Published var caidas = 0

    /// Si la persona ya salió de Health, lo que se estaba abriendo no se queda en memoria.
    private var adentro = false
    /// El traslado en curso y su número: si la cuenta cambia mientras tanto, lo que llegue ya no es de nadie y se borra.
    private var viaje: Task<Void, Never>?, turno = 0

    var hayFigura: Bool { CuerpoPropioGuardado.hay(.figura) }
    var hayAnterior: Bool { CuerpoPropioGuardado.hay(.anterior) }

    /// Al entrar a Health.
    func busca() {
        adentro = true
        guard figura == nil else { return }
        CuerpoPropioGuardado.repara()
        if nueva == nil, !trayendo { CuerpoPropioGuardado.borra(.nueva) }
        guard hayFigura else { buscando = false; return }
        buscando = true
        Task {
            let r = await Task.detached(priority: .userInitiated) { Result { try CuerpoPropioGuardado.abre(.figura) } }.value
            guard adentro, figura == nil else { return }
            buscando = false
            switch r {
            case .success(let f): figura = f
            case .failure: aviso = "Tu figura no se pudo abrir ahora. Sigue guardada: sal de Health y vuelve a entrar."
            }
        }
    }
    /// Al salir de Health: nada del cuerpo se queda en memoria.
    func suelta() { adentro = false; figura = nil; caidas = 0; buscando = hayFigura }

    /// Llegó un archivo, de «Compartir → Alma» o de «Traer un archivo». `copia` es la que iOS dejó dentro de la app: se borra.
    func trae(_ u: URL) {
        guard !trayendo else { return }
        trayendo = true; nueva = nil
        let antes = viaje, mio = turno
        viaje = Task {
            await antes?.value   // uno que se canceló termina de borrar lo suyo antes de que empiece otro
            let r = await Task.detached(priority: .userInitiated) { () -> Result<CuerpoPropioLeida, Error> in
                defer { if u.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: u) } }
                return Result { try CuerpoPropioGuardado.trae(u) }
            }.value
            guard mio == turno else { CuerpoPropioGuardado.borra(.nueva); return }
            // iOS no enseña una pantalla mientras otra se está bajando: se espera a que Health quede libre.
            try? await Task.sleep(for: .seconds(0.9))
            guard mio == turno else { return }
            trayendo = false
            switch r {
            case .success(let f): nueva = f
            case .failure(let e): aviso = (e as? CuerpoPropioReglas.Fallo ?? .rota).texto
            }
        }
    }
    func usa() {
        guard nueva != nil else { return }
        do { try CuerpoPropioGuardado.acepta() } catch { aviso = CuerpoPropioReglas.Fallo.noSeGuardo.texto; descarta(); return }
        figura = nueva; nueva = nil; caidas = 0
    }
    func descarta() { nueva = nil; CuerpoPropioGuardado.borra(.nueva) }
    /// La cuenta cambió o se cerró (SaludCuenta): lo que se estaba trayendo se cancela y se borra, y nada del cuerpo queda en memoria.
    func cierra() { turno += 1; trayendo = false; aviso = nil; descarta(); suelta() }
    func recupera() { CuerpoPropioGuardado.cambia(); suelta(); busca() }
    func borraTodo() {
        if CuerpoPropioGuardado.borraTodo() { suelta() } else { aviso = "No se pudo borrar. Prueba otra vez." }
    }
}
