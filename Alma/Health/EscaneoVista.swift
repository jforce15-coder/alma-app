import AVFoundation
import SceneKit
import SwiftUI
import UniformTypeIdentifiers
#if !targetEnvironment(simulator)
import RealityKit
#endif

/// Un 3D guardado o por aceptar: dónde está, de dónde salió, qué parte es y si viene en metros (los escaneos de este aparato).
private struct FiguraFuente: Equatable { let url: URL, origen: FiguraOrigen, parte: EscaneoParte, enMetros: Bool }

/// La cara guardada, leída para sumarle una toma o quitarle la última: sus tomas en orden y los moldes que se pueden usar.
private struct CaraLeida {
    /// De qué cuenta es: si cambia a la mitad, no se guarda nada.
    let raiz: URL
    var tomas: [(n: Int, url: URL, toma: CaraToma)] = [], nombres: [FiguraEstandar] = [], moldes: [CaraMolde] = []
    /// El 3D de antes de las tomas, si de verdad es una cabeza: entra como base (la toma 0) y no se cuenta como toma.
    var vieja: CaraToma?
    var base: EscaneoCaraReglas.Base { EscaneoCaraReglas.Base(moldes: moldes, tomas: (vieja.map { [$0] } ?? []) + tomas.map(\.toma)) }
}

/// Dónde vive un escaneo: solo en este teléfono, cifrado con el bloqueo del iPhone y fuera de la copia de iCloud.
/// Nada de esta pantalla usa la red ni el Hub: lo cuida «Probar el escaneo» (testflight.yml). Es privado a este archivo a
/// propósito: el compilador no deja que otra parte de la app lea el cuerpo de nadie.
private enum EscaneoGuardado {
    static var base: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Escaneo", isDirectory: true) }
    /// La huella de la cuenta de ahora (nunca el correo), o nil si nadie entró.
    static var dueno: String? { LoDeHoy.quien(para: "escaneo") }
    /// Lo de esta cuenta y nada más (EscaneoDuenoReglas). Sin cuenta es una carpeta que nunca se crea: no hay nada que enseñar.
    static var raiz: URL { base.appendingPathComponent(EscaneoDuenoReglas.carpeta(dueno), isDirectory: true) }
    static func carpeta(_ p: EscaneoParte, enCurso: Bool = false) -> URL { raiz.appendingPathComponent(EscaneoReglas.carpeta(p, enCurso: enCurso), isDirectory: true) }
    /// La figura de la persona (lo que trajo o el último escaneo que aceptó), la que se está trayendo y la anterior.
    static func carpeta(_ nombre: String) -> URL { raiz.appendingPathComponent(nombre, isDirectory: true) }
    private static let cifrado: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]

    static func modelo(_ p: EscaneoParte) -> URL? { (p == .cara ? cara : nil) ?? modelo(en: carpeta(p)) }
    /// La cara hecha con tomas (EscaneoCaraReglas). Si no hay, vale la que se haya escaneado antes.
    static var cara: URL? {
        let u = carpeta(.cara).appendingPathComponent(CaraSuma.archivo)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    /// Solo mira si el archivo está: no lo abre.
    static func modelo(en c: URL) -> URL? {
        FiguraTipo.allCases.map { c.appendingPathComponent(FiguraReglas.archivo($0)) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
    /// El avatar estándar que se eligió en este aparato (no es de nadie, sirve para todos), o nil si todavía no elige.
    static var estandar: FiguraEstandar? { FiguraEstandar.lee(FileManager.default.contents(atPath: base.appendingPathComponent(FiguraReglas.elegido).path)) }
    static func guarda(_ e: FiguraEstandar) {
        guard (try? preparaBase()) != nil else { return }
        FileManager.default.createFile(atPath: base.appendingPathComponent(FiguraReglas.elegido).path, contents: e.guardado, attributes: [.protectionKey: FileProtectionType.complete])
    }
    /// La malla de un avatar estándar: viene con la app y no es de nadie.
    static func fuente(_ e: FiguraEstandar) -> FiguraFuente? {
        Bundle.main.url(forResource: e.recurso, withExtension: "malla").map { FiguraFuente(url: $0, origen: .estandar, parte: .cuerpo, enMetros: true) }
    }
    /// Lo que puede abrir la portada, en orden (FiguraReglas.candidatas).
    static func fuentes(_ e: FiguraEstandar?) -> [FiguraFuente] {
        let figura = modelo(en: carpeta(FiguraReglas.carpeta)), escaneo = modelo(.cuerpo)
        return FiguraReglas.candidatas(hayFigura: figura != nil, hayEscaneo: escaneo != nil, hayEstandar: e != nil).compactMap { o -> FiguraFuente? in
            if o == .estandar { return e.flatMap { fuente($0) } }
            return (o == .figura ? figura : escaneo).map { FiguraFuente(url: $0, origen: o, parte: .cuerpo, enMetros: o == .escaneo) }
        }
    }
    static var hayFigura: Bool { modelo(en: carpeta(FiguraReglas.carpeta)) != nil }
    static var hayAnterior: Bool { modelo(en: carpeta(FiguraReglas.carpetaAnterior)) != nil }
    static var hayAlgo: Bool { hayFigura || hayAnterior || EscaneoParte.allCases.contains { modelo($0) != nil } }

    /// La carpeta de los escaneos, cifrada y fuera de la copia de iCloud (con todo lo que lleva dentro).
    private static func preparaBase() throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: cifrado)
        var r = base, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try r.setResourceValues(v)
    }
    /// La de esta cuenta. Sin cuenta no se guarda nada.
    private static func preparaRaiz() throws {
        guard let d = dueno else { throw FiguraFallo.sinCuenta }
        try preparaBase()
        try FileManager.default.createDirectory(at: base.appendingPathComponent(EscaneoDuenoReglas.carpeta(d), isDirectory: true), withIntermediateDirectories: true, attributes: cifrado)
    }
    /// El 3D de antes de que cada cuenta tuviera su carpeta se aparta, sin perderse. true = se movió algo.
    static func aparta() -> Bool {
        guard !EscaneoDuenoReglas.sueltas(base).isEmpty, (try? preparaBase()) != nil else { return false }
        return EscaneoDuenoReglas.aparta(base)
    }
    static var hayPorTomar: Bool { !EscaneoDuenoReglas.porTomar(base, huella: dueno).isEmpty }
    static func toma() -> Bool {
        guard (try? preparaRaiz()) != nil else { return false }
        let bien = EscaneoDuenoReglas.toma(base, huella: dueno)
        repara()   // la figura que iba de paso, ya en su cuenta
        return bien
    }
    static var hayDeAntes: Bool { !EscaneoDuenoReglas.porBorrar(base).isEmpty }
    /// Borra lo apartado, y dice si de verdad ya no está.
    static func borraDeAntes() -> Bool {
        EscaneoDuenoReglas.porBorrar(base).forEach { try? FileManager.default.removeItem(at: $0) }
        return !hayDeAntes
    }
    /// Deja esa carpeta vacía, dentro de la raíz.
    private static func vacia(_ u: URL) throws {
        let f = FileManager.default
        try? f.removeItem(at: u)
        try preparaRaiz()
        try f.createDirectory(at: u, withIntermediateDirectories: true, attributes: cifrado)
    }
    static func nueva(_ p: EscaneoParte) throws -> URL {
        let f = FileManager.default, u = carpeta(p, enCurso: true)
        try vacia(u)
        for n in ["Fotos", "Puntos"] { try f.createDirectory(at: u.appendingPathComponent(n, isDirectory: true), withIntermediateDirectories: true, attributes: cifrado) }
        return u
    }

    /// Trae el archivo que la persona eligió en Archivos a su carpeta, todavía sin aceptar. Se lee por pedazos y con tope, y se
    /// revisa antes de abrirlo. El original no se toca.
    static func trae(_ origen: URL) throws -> FiguraFuente {
        let permiso = origen.startAccessingSecurityScopedResource()
        defer { if permiso { origen.stopAccessingSecurityScopedResource() } }
        var fallo: NSError?, r: Result<FiguraFuente, Error> = .failure(FiguraFallo.roto)
        // Si está en iCloud, esto espera a que baje.
        NSFileCoordinator().coordinate(readingItemAt: origen, options: .withoutChanges, error: &fallo) { u in r = Result { try entra(u, nombre: origen.lastPathComponent) } }
        return try r.get()
    }
    private static func entra(_ u: URL, nombre: String) throws -> FiguraFuente {
        let v = try u.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard v.isRegularFile == true, let peso = v.fileSize else { throw FiguraFallo.noEsTresD }
        let lee = try FileHandle(forReadingFrom: u)
        defer { try? lee.close() }
        guard let t = FiguraReglas.tipo(nombre: nombre, cabeza: [UInt8](try lee.read(upToCount: 512) ?? Data())) else { throw FiguraFallo.noEsTresD }
        let tope = FiguraReglas.tope(t)
        guard peso <= tope else { throw FiguraFallo.muyPesado }
        if let libre, libre < Int64(peso) + 200_000_000 { throw FiguraFallo.sinEspacio }
        let c = carpeta(FiguraReglas.carpetaNueva), m = c.appendingPathComponent(FiguraReglas.archivo(t))
        try Task.checkCancellation()
        try vacia(c)
        guard FileManager.default.createFile(atPath: m.path, contents: nil, attributes: cifrado) else { throw FiguraFallo.noSeGuardo }
        let pone = try FileHandle(forWritingTo: m)
        defer { try? pone.close() }
        try lee.seek(toOffset: 0)
        var van = 0
        while try autoreleasepool(invoking: { () throws -> Bool in
            try Task.checkCancellation()
            guard let d = try lee.read(upToCount: 1 << 20), !d.isEmpty else { return false }
            van += d.count
            guard van <= tope else { throw FiguraFallo.muyPesado }
            try pone.write(contentsOf: d)
            return true
        }) {}
        if t == .usdz {
            let mira = try FileHandle(forReadingFrom: m)
            defer { try? mira.close() }
            let sano = FiguraReglas.usdzSano(tamano: van) { desde, cuantos in
                guard desde >= 0, cuantos > 0, (try? mira.seek(toOffset: UInt64(desde))) != nil, let d = try? mira.read(upToCount: cuantos) else { return nil }
                return [UInt8](d)
            }
            guard sano else { throw FiguraFallo.roto }
        }
        return FiguraFuente(url: m, origen: .figura, parte: .cuerpo, enMetros: false)
    }

    /// Lo nuevo queda en su lugar solo cuando la persona lo vio y lo aceptó. Las fotos se borran ahí mismo: ya no hacen falta.
    /// Un cuerpo pasa a ser su figura, y la que tenía queda de anterior; en una cara, la carpeta nueva ya trae las tomas de antes.
    static func acepta(_ n: FiguraFuente) throws {
        // Si la cuenta cambió mientras se miraba, esto ya no es de quien está.
        guard n.url.path.hasPrefix(raiz.path + "/") else { throw FiguraFallo.noSeGuardo }
        let f = FileManager.default, m = n.url, nuevo = m.deletingLastPathComponent(), final = n.parte == .cara ? carpeta(.cara) : carpeta(FiguraReglas.carpeta), anterior = carpeta(FiguraReglas.carpetaAnterior)
        for n in ["Fotos", "Puntos"] {
            let u = nuevo.appendingPathComponent(n, isDirectory: true)
            if f.fileExists(atPath: u.path) { try f.removeItem(at: u) }
        }
        // Se pone y se lee de vuelta: si el modelo no queda cifrado, no se guarda.
        try f.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: m.path)
#if !targetEnvironment(simulator)
        guard try f.attributesOfItem(atPath: m.path)[.protectionKey] as? FileProtectionType == .complete else { throw CocoaError(.fileWriteNoPermission) }
#endif
        if n.parte == .cara { for x in try f.contentsOfDirectory(at: nuevo, includingPropertiesForKeys: nil) { try f.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: x.path) } }
        guard f.fileExists(atPath: final.path) else { return try f.moveItem(at: nuevo, to: final) }
        if n.parte == .cara { _ = try f.replaceItemAt(final, withItemAt: nuevo); return }
        if f.fileExists(atPath: anterior.path) { try f.removeItem(at: anterior) }
        try f.moveItem(at: final, to: anterior)
        do { try f.moveItem(at: nuevo, to: final) } catch { try? f.moveItem(at: anterior, to: final); throw error }
    }
    /// La figura y la anterior se cambian de lugar. Sin anterior, la figura se guarda aparte y la portada vuelve a lo que
    /// había antes (el escaneo o el avatar estándar). Hacerlo dos veces deja todo como estaba.
    static func cambia() -> Bool {
        let f = FileManager.default, a = carpeta(FiguraReglas.carpeta), b = carpeta(FiguraReglas.carpetaAnterior), paso = carpeta(FiguraReglas.carpetaCambio)
        repara()
        do {
            if f.fileExists(atPath: a.path) { try f.moveItem(at: a, to: paso) }
            if f.fileExists(atPath: b.path) { try f.moveItem(at: b, to: a) }
        } catch { repara(); return false }
        repara()
        return !f.fileExists(atPath: paso.path)
    }
    /// Si el cambio se cortó a la mitad (la app se cerró), la figura que iba de paso vuelve a un lugar libre: nunca se pierde.
    static func repara() {
        let f = FileManager.default, paso = carpeta(FiguraReglas.carpetaCambio)
        guard f.fileExists(atPath: paso.path) else { return }
        for n in [FiguraReglas.carpetaAnterior, FiguraReglas.carpeta] where !f.fileExists(atPath: carpeta(n).path) { try? f.moveItem(at: paso, to: carpeta(n)); return }
    }
    /// Borra la figura, la anterior y la que iba de paso, y dice si de verdad ya no están.
    static func borraFigura() -> Bool {
        let us = [FiguraReglas.carpeta, FiguraReglas.carpetaAnterior, FiguraReglas.carpetaCambio].map { carpeta($0) }
        us.forEach { try? FileManager.default.removeItem(at: $0) }
        return !us.contains { FileManager.default.fileExists(atPath: $0.path) }
    }
    // MARK: La cara: una base a la que se suman tomas (Juan, 31-dic-2026)

    private static func archivosToma() throws -> [(n: Int, url: URL)] {
        let c = carpeta(.cara)
        guard FileManager.default.fileExists(atPath: c.path) else { return [] }
        let us = try FileManager.default.contentsOfDirectory(at: c, includingPropertiesForKeys: nil)
        return us.compactMap { u in CaraSuma.numero(u.lastPathComponent).map { (n: $0, url: u) } }.sorted { $0.n < $1.n }
    }
    /// Cuántas tomas lleva (la base de antes, la 0, no cuenta) y qué se anotó.
    static var tomasCara: Int { ((try? archivosToma()) ?? []).filter { $0.n > 0 }.count }
    static var resumenCara: EscaneoCaraReglas.Resumen? { EscaneoCaraReglas.Resumen.lee(FileManager.default.contents(atPath: carpeta(.cara).appendingPathComponent(EscaneoCaraReglas.Resumen.archivo).path)) }

    /// Lee las tomas y los moldes. Tarda un momento: va fuera del hilo principal. Todas o ninguna: si una no se puede leer,
    /// falla antes de tocar nada (CaraSuma.leeTomas).
    static func leeCara() throws -> CaraLeida {
        var r = CaraLeida(raiz: raiz)
        // El molde queda fijo desde la primera toma: así lo que ninguna vio no cambia solo.
        let suyo = resumenCara.flatMap { FiguraEstandar.lee(Data($0.molde.utf8)) } ?? estandar
        for e in suyo.map({ [$0] }) ?? FiguraEstandar.allCases {
            guard let u = fuente(e)?.url, let d = FileManager.default.contents(atPath: u.path), let c = try? d.withUnsafeBytes({ try FiguraReglas.malla($0) }), let m = CaraMolde(cuerpo: c) else { continue }
            r.nombres.append(e); r.moldes.append(m)
        }
        let us = try archivosToma(), ts = try CaraSuma.leeTomas(us.map { (n: $0.n, datos: FileManager.default.contents(atPath: $0.url.path)) })
        r.tomas = zip(us, ts).map { (n: $0.n, url: $0.url, toma: $1.toma) }
        // La cara ya sumada siempre tiene sus tomas al lado.
        guard cara == nil || r.tomas.contains(where: { $0.n > 0 }) else { throw FiguraFallo.noSeLeyo }
        if r.tomas.isEmpty, let m = r.moldes.first, let u = modelo(en: carpeta(.cara)), let e = try? SCNScene(url: u, options: nil) { r.vieja = CaraSuma.antigua(FiguraEscena.puntos(e.rootNode, muestra: 40_000), molde: m) }
        return r
    }
    private static func pone(_ d: Data, _ u: URL) throws {
        guard FileManager.default.createFile(atPath: u.path, contents: d, attributes: [.protectionKey: FileProtectionType.complete]) else { throw FiguraFallo.noSeGuardo }
    }
    /// Arma la carpeta por aceptar: las tomas que se quedan (las mismas, enlazadas), la cara ya sumada y su nota. Lo guardado no
    /// se toca. El 3D de antes de las tomas también se queda: si se deshacen todas, vuelve a verse.
    private static func carpetaCara(_ quedan: [(n: Int, url: URL, toma: CaraToma)], _ malla: CaraMalla, molde: FiguraEstandar, falta: CaraZona?, en r: URL) throws -> URL {
        guard r == raiz else { throw FiguraFallo.noSeGuardo }   // la cuenta cambió a la mitad
        let f = FileManager.default, u = carpeta(.cara, enCurso: true)
        try vacia(u)
        for t in quedan { try f.linkItem(at: t.url, to: u.appendingPathComponent(CaraSuma.archivoToma(t.n))) }
        if let v = modelo(en: carpeta(.cara)) { try f.linkItem(at: v, to: u.appendingPathComponent(v.lastPathComponent)) }
        try pone(EscaneoCaraReglas.Resumen(molde: molde.rawValue, falta: falta).guardado, u.appendingPathComponent(EscaneoCaraReglas.Resumen.archivo))
        let m = u.appendingPathComponent(CaraSuma.archivo)
        try pone(CaraSuma.guarda(malla), m)
        return m
    }
    /// La cara con la toma nueva sumada, sin aceptar todavía. `tomas`: cuántas llevaría.
    static func nuevaCara(_ h: EscaneoCaraReglas.Hecha, _ l: CaraLeida) throws -> (url: URL, tomas: Int) {
        guard l.nombres.indices.contains(h.molde) else { throw FiguraFallo.noSeGuardo }
        var quedan = l.tomas
        if let i = CaraSuma.sobra(quedan.map(\.toma)) { quedan.remove(at: i) }
        let m = try carpetaCara(quedan, h.malla, molde: l.nombres[h.molde], falta: h.falta, en: l.raiz), u = m.deletingLastPathComponent()
        if let v = l.vieja { try pone(CaraSuma.guarda(v), u.appendingPathComponent(CaraSuma.archivoToma(0))) }
        try pone(CaraSuma.guarda(h.toma), u.appendingPathComponent(CaraSuma.archivoToma((l.tomas.map(\.n).max() ?? 0) + 1)))
        return (url: m, tomas: quedan.filter { $0.n > 0 }.count + 1)
    }
    /// Quita la última toma y vuelve a sumar las demás: queda exactamente lo de antes. Sin más tomas, vuelve el 3D de antes (si
    /// había) o nada. Tarda un momento: va fuera del hilo principal.
    static func deshaceCara() throws {
        let f = FileManager.default, final = carpeta(.cara), l = try leeCara(), quedan = Array(l.tomas.dropLast())
        guard l.tomas.contains(where: { $0.n > 0 }), l.raiz == raiz else { throw FiguraFallo.noSeLeyo }
        guard quedan.contains(where: { $0.n > 0 }) else {
            if modelo(en: final) == nil { return try f.removeItem(at: final) }
            for u in l.tomas.map(\.url) + [CaraSuma.archivo, EscaneoCaraReglas.Resumen.archivo].map({ final.appendingPathComponent($0) }) where f.fileExists(atPath: u.path) { try f.removeItem(at: u) }
            return
        }
        guard let m = l.moldes.first, let e = l.nombres.first, let j = CaraSuma.junta(quedan.map(\.toma), molde: m) else { throw FiguraFallo.noSeGuardo }
        let nuevo = try carpetaCara(quedan, CaraSuma.viste(j, molde: m), molde: e, falta: CaraSuma.falta(CaraSuma.zonas(j, molde: m)), en: l.raiz).deletingLastPathComponent()
        guard final == carpeta(.cara) else { throw FiguraFallo.noSeGuardo }
        _ = try f.replaceItemAt(final, withItemAt: nuevo)
    }

    /// Dónde puede haber quedado algo a medias: en cualquier cuenta de este aparato, o donde se guardaba antes de que hubiera dueños.
    private static var todas: [URL] { [base] + EscaneoDuenoReglas.deTodos(base) }
    static func borraNueva() { todas.forEach { try? FileManager.default.removeItem(at: $0.appendingPathComponent(FiguraReglas.carpetaNueva, isDirectory: true)) } }
    /// Borra lo guardado y lo que haya quedado a medias (o solo una de las dos cosas: EscaneoReglas.carpetasQueBorra), y dice
    /// si de verdad ya no está. Lo guardado, solo el de esta cuenta; lo que quedó a medias, el de cualquiera.
    @discardableResult static func borra(_ p: EscaneoParte, soloEnCurso: Bool = false, soloGuardado: Bool = false) -> Bool {
        let f = FileManager.default
        let us = EscaneoReglas.carpetasQueBorra(p, soloEnCurso: soloEnCurso, soloGuardado: soloGuardado).flatMap { n in (soloEnCurso ? todas : [raiz]).map { $0.appendingPathComponent(n, isDirectory: true) } }
        us.forEach { try? f.removeItem(at: $0) }
        return !us.contains { f.fileExists(atPath: $0.path) }
    }
    static var libre: Int64? { (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage }
}

@MainActor final class EscaneoModelo: ObservableObject {
    enum Paso: Equatable { case inicio, preparar, camara, cara, armando(Double), trayendo, revisar, listo, falla(String) }
    @Published var paso: Paso = .inicio
    @Published var parte: EscaneoParte = .cuerpo
    @Published var fotos = 0
    @Published var vueltas = 0
    @Published var avisos: Set<EscaneoAviso> = []
    private var tareas: [Task<Void, Never>] = []

    /// Fotos a medias de un escaneo que se cortó (la app se cerró a la fuerza). Corre al arrancar Alma, cuando Alma vuelve al
    /// frente, al abrir esta pantalla y unos segundos después de soltar un escaneo; nunca mientras hay uno en curso.
    static func limpiaRestos() {
        guard !despierta, !porRevisar else { return }
        EscaneoParte.allCases.forEach { EscaneoGuardado.borra($0, soloEnCurso: true) }
        EscaneoGuardado.borraNueva()
        EscaneoGuardado.repara()
        // El 3D de antes de que cada cuenta tuviera lo suyo se aparta. Al arrancar corre un instante después, con la app ya
        // lista, y con el teléfono bloqueado espera.
        Task { @MainActor in
            guard UIApplication.shared.isProtectedDataAvailable, !despierta, !porRevisar, EscaneoGuardado.aparta() else { return }
            NotificationCenter.default.post(name: cambioDeLugar, object: nil)
        }
    }
    static let cambioDeLugar = Notification.Name("alma.escaneo.cambioDeLugar")
    /// La cámara de Apple puede seguir escribiendo un momento después de cancelar: la limpieza se repite sola un poco más tarde.
    private static func repasa() {
        for s in EscaneoReglas.repasos {
            Task {
                try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
                EscaneoModelo.limpiaRestos()
            }
        }
    }
    func borrar() {
        guard !ocupado(.listo) else { return }
        paso = EscaneoGuardado.borra(parte) ? .inicio : .falla(EscaneoReglas.noSeBorro)
    }
    /// En el iPad puede haber un escaneo abierto en otra ventana: mientras alguien lo hace o lo mira, lo guardado no se borra ni se
    /// deshace, porque «Usar esta» lo volvería a poner. Se dice, y nada cambia.
    private func ocupado(_ vuelve: Paso) -> Bool {
        guard Self.despierta || Self.porRevisar else { return false }
        otraVez = vuelve; paso = .falla(EscaneoReglas.otraVentana)
        return true
    }
    /// De quién era la cuenta al abrir esta pantalla.
    let dueno = EscaneoGuardado.dueno
    var cambioLaCuenta: Bool { EscaneoGuardado.dueno != dueno }
    /// ¿Eres tú? Sin sí, nada cambia. Al volver se mira otra vez que nadie más esté escaneando y que siga la misma cuenta.
    private func confirma(_ motivo: String) async -> Bool {
        guard !ocupado(.inicio) else { return false }
        switch await EscaneoEresTu.confirma(motivo) {
        case .si: return !cambioLaCuenta && paso == .inicio && !ocupado(.inicio)
        case .no: return false
        case .sinCodigo: otraVez = .inicio; paso = .falla(EscaneoDuenoReglas.sinCodigo); return false
        }
    }
    /// La persona dijo que el 3D de antes es suyo.
    func toma() async -> Bool {
        guard await confirma(EscaneoDuenoReglas.motivoTomar) else { return false }
        let bien = EscaneoGuardado.toma()
        if !bien { otraVez = .inicio; paso = .falla(FiguraFallo.noSeGuardo.texto) }
        return bien
    }
    private func sinCuenta() -> Bool {
        guard dueno == nil else { return false }
        otraVez = .inicio; paso = .falla(FiguraFallo.sinCuenta.texto)
        return true
    }

    func elegir(_ p: EscaneoParte) { guard !sinCuenta() else { return }; parte = p; paso = EscaneoGuardado.modelo(p) == nil ? .preparar : .listo }
    /// Borra todo lo que hay de la persona: su figura, la anterior y los escaneos. No toca un escaneo que otra ventana tenga a medias.
    func borrarTodo() -> Bool {
        guard !ocupado(.inicio) else { return false }
        var bien = EscaneoGuardado.borraFigura()
        for p in EscaneoParte.allCases where !EscaneoGuardado.borra(p, soloGuardado: true) { bien = false }
        if !bien { otraVez = .inicio; paso = .falla(EscaneoReglas.noSeBorro) }
        return bien
    }
    /// Borra el 3D de antes y, si se pidió, también todo lo de esta cuenta.
    func borraDeAntes(yLoMio: Bool) async -> Bool {
        guard await confirma(EscaneoDuenoReglas.motivoBorrar) else { return false }
        guard EscaneoGuardado.borraDeAntes() else { otraVez = .inicio; paso = .falla(EscaneoReglas.noSeBorro); return false }
        return yLoMio ? borrarTodo() : true
    }
    func recupera() -> Bool {
        let bien = EscaneoGuardado.cambia()
        if !bien { otraVez = .inicio; paso = .falla(FiguraFallo.noSeGuardo.texto) }
        return bien
    }

    // MARK: Lo nuevo, antes de aceptarlo

    /// Lo recién escaneado o recién traído, mientras la persona lo mira y decide. Lo guardado no se toca hasta que dice que sí.
    fileprivate private(set) var nueva: FiguraFuente?
    /// A dónde lleva «Probar otra vez».
    private(set) var otraVez: Paso = .preparar
    /// Hay algo por aceptar en alguna ventana: la limpieza espera.
    static private(set) var porRevisar = false
    private var espera = false

    fileprivate func propone(_ f: FiguraFuente) { nueva = f; espera = true; Self.porRevisar = true; paso = .revisar }
    /// Sin aceptar: lo nuevo se borra y lo guardado queda como estaba.
    private func dejaNueva() {
        guard espera else { return }
        espera = false; Self.porRevisar = false; nueva = nil
        Self.limpiaRestos()
    }
    func descarta() {
        let eraEscaneo = nueva?.origen == .escaneo
        dejaNueva()
        paso = eraEscaneo ? .preparar : .inicio
    }
    /// true = ya es su figura, y se vuelve a Health a verla.
    func usa() -> Bool {
        guard let n = nueva else { return false }
        do { try EscaneoGuardado.acepta(n) } catch {
            dejaNueva()
            otraVez = .inicio; paso = .falla(FiguraFallo.noSeGuardo.texto)
            return false
        }
        dejaNueva()
        guard n.parte == .cara else { return true }
        paso = .listo
        return false
    }
    func trae(_ u: URL) {
        guard !sinCuenta() else { return }
        otraVez = .inicio
        guard !Self.despierta, !Self.porRevisar else { paso = .falla("Ya hay un 3D abierto en otra ventana."); return }
        espera = true; Self.porRevisar = true; paso = .trayendo
        tareas = [Task { [weak self] in
            let lee = Task.detached(priority: .userInitiated) { Result { try EscaneoGuardado.trae(u) } }
            let r = await withTaskCancellationHandler { await lee.value } onCancel: { lee.cancel() }
            // Cerró la pantalla mientras se traía: lo que alcanzó a llegar se borra.
            guard let self, !Task.isCancelled else { return EscaneoModelo.limpiaRestos() }
            switch r {
            case .success(let f): self.propone(f)
            case .failure(let e): self.dejaNueva(); self.paso = .falla((e as? FiguraFallo ?? .roto).texto)
            }
        }]
    }

    /// Mientras escanea o arma, la pantalla no se apaga. Al soltarla queda como estaba (una llamada o la guía pueden pedirla).
    static private(set) var despierta = false
    private var antes = false, mia = false
    private func despierto(_ v: Bool) {
        guard v != mia else { return }
        mia = v
        if v { antes = UIApplication.shared.isIdleTimerDisabled }
        Self.despierta = v
        UIApplication.shared.isIdleTimerDisabled = v || antes
        if !v { Self.repasa() }
    }
    private func suelta() { tareas.forEach { $0.cancel() }; tareas = []; cara = nil }

    // MARK: Escanear mi cara (Juan, 31-dic-2026)

    /// La base a la que se suma la toma, ya leída (nil = todavía se está leyendo).
    @Published fileprivate private(set) var cara: CaraLeida?
    /// Lo que se dice al revisar: cuántas tomas llevaría y qué falta mejorar.
    private(set) var carasVan = 0, caraFalta: CaraZona?

    /// El permiso, el espacio y la base; después, la toma (EscaneoRostroVista).
    func empiezaCara() {
        otraVez = .preparar
        guard !Self.despierta, !Self.porRevisar else { paso = .falla("Ya hay un escaneo abierto en otra ventana."); return }
        despierto(true)
        paso = .cara
        tareas = [Task { [weak self] in
            var permiso = AVCaptureDevice.authorizationStatus(for: .video)
            if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
            guard let self, !Task.isCancelled, self.mia else { return }   // cerró la pantalla mientras iOS preguntaba
            if let f = EscaneoCaraReglas.freno(conTrueDepth: EscaneoCaraAparato.sirve, camaraNegada: permiso != .authorized, libre: EscaneoGuardado.libre) { return self.falla(f) }
            let r = await Task.detached(priority: .userInitiated) { autoreleasepool { Result { try EscaneoGuardado.leeCara() } } }.value
            guard !Task.isCancelled, self.mia else { return }
            guard let l = try? r.get() else { return self.falla(FiguraFallo.noSeLeyo.texto) }
            guard !l.moldes.isEmpty else { return self.falla("No se pudo preparar el escaneo. Prueba otra vez.") }
            self.cara = l
        }]
    }
    /// La toma ya se sumó en la memoria: se deja lista para verla. Lo guardado no cambia hasta «Usar esta».
    func llegaCara(_ h: EscaneoCaraReglas.Hecha) {
        guard mia, let l = cara else { return }
        tareas = [Task { [weak self] in
            let r = await Task.detached(priority: .userInitiated) { Result { try EscaneoGuardado.nuevaCara(h, l) } }.value
            // Cerró la pantalla mientras se guardaba: lo que alcanzó a escribirse se borra.
            guard let self, !Task.isCancelled, self.mia else { return EscaneoModelo.limpiaRestos() }
            switch r {
            case .success(let n):
                self.carasVan = n.tomas; self.caraFalta = h.falta; self.cara = nil
                self.propone(FiguraFuente(url: n.url, origen: .escaneo, parte: .cara, enMetros: true))
                self.despierto(false)
            case .failure: self.falla(FiguraFallo.noSeGuardo.texto)
            }
        }]
    }
    /// Quita la última toma. Mientras vuelve a sumar las demás, la limpieza espera.
    func deshaceToma() {
        guard !ocupado(.listo) else { return }
        otraVez = .listo
        despierto(true)
        paso = .armando(0)
        tareas = [Task { [weak self] in
            let r = await Task.detached(priority: .userInitiated) { autoreleasepool { Result { try EscaneoGuardado.deshaceCara() } } }.value
            guard let self, !Task.isCancelled, self.mia else { return EscaneoModelo.limpiaRestos() }
            if case .failure(let e) = r { return self.falla(e as? FiguraFallo == .noSeLeyo ? FiguraFallo.noSeLeyo.texto : "No se pudo deshacer. Tu 3D sigue igual.") }
            self.despierto(false)
            self.paso = EscaneoGuardado.modelo(.cara) == nil ? .inicio : .listo
        }]
    }
    private func falla(_ t: String) { suelta(); if mia { EscaneoGuardado.borra(parte, soloEnCurso: true) }; despierto(false); paso = .falla(t) }

#if targetEnvironment(simulator)
    static var conLidar: Bool { false }
    func empezar() { falla(EscaneoReglas.freno(conLidar: false, camaraNegada: false, libre: nil) ?? "") }
    func salir() { suelta(); despierto(false); dejaNueva() }
#else
    static var conLidar: Bool { ObjectCaptureSession.isSupported && PhotogrammetrySession.isSupported }
    @Published private(set) var sesion: ObjectCaptureSession?
    @Published private(set) var estado: ObjectCaptureSession.CaptureState = .initializing
    private var armado: PhotogrammetrySession?

    func empezar() {
        otraVez = .preparar
        guard !Self.despierta, !Self.porRevisar else { paso = .falla("Ya hay un escaneo abierto en otra ventana."); return }
        despierto(true)
        Task {
            var permiso = AVCaptureDevice.authorizationStatus(for: .video)
            if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
            guard mia else { return }   // cerró la pantalla mientras iOS preguntaba
            if let f = EscaneoReglas.freno(conLidar: Self.conLidar, camaraNegada: permiso != .authorized, libre: EscaneoGuardado.libre) { return falla(f) }
            do {
                let u = try EscaneoGuardado.nueva(parte), s = ObjectCaptureSession()
                var c = ObjectCaptureSession.Configuration()
                c.checkpointDirectory = u.appendingPathComponent("Puntos", isDirectory: true)
                fotos = 0; vueltas = 0; avisos = []; estado = .initializing
                s.start(imagesDirectory: u.appendingPathComponent("Fotos", isDirectory: true), configuration: c)
                sesion = s; paso = .camara; escucha(s)
            } catch { falla("No se pudo preparar el escaneo. Prueba otra vez.") }
        }
    }

    private func escucha(_ s: ObjectCaptureSession) {
        tareas = [
            Task { [weak self] in for await e in s.stateUpdates { self?.cambia(e) } },
            Task { [weak self] in for await n in s.numberOfShotsTakenUpdates { self?.fotos = n } },
            Task { [weak self] in for await v in s.userCompletedScanPassUpdates where v { self?.vueltas += 1 } },
            Task { [weak self] in for await f in s.feedbackUpdates { self?.avisos = Set(f.compactMap(Self.aviso)) } },
            // La cámara de Apple no siempre avisa cuando cambia de estado, y la pantalla se quedaba en «Preparando la cámara…»
            // (Juan, 29-dic-2026). Cada medio segundo se mira el estado de verdad; si la cámara no arranca en
            // EscaneoReglas.esperaCamara, se dice y se ofrece probar otra vez: nunca una espera sin fin.
            Task { [weak self] in
                var t = 0.0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(EscaneoReglas.pasoVigia * 1_000_000_000))
                    guard let self, !Task.isCancelled, self.sesion === s else { return }
                    if s.state != self.estado { self.cambia(s.state) }
                    guard self.sesion === s else { return }
                    t += EscaneoReglas.pasoVigia
                    if EscaneoReglas.camaraSePego(lista: self.estado != .initializing, segundos: t) {
                        s.cancel(); self.sesion = nil; self.falla(EscaneoReglas.camaraPegada); return
                    }
                }
            }
        ]
    }

    nonisolated private static func aviso(_ f: ObjectCaptureSession.Feedback) -> EscaneoAviso? {
        switch f {
        case .environmentTooDark: return .muyOscuro
        case .environmentLowLight: return .pocaLuz
        case .movingTooFast: return .muyRapido
        case .outOfFieldOfView: return .fueraDeCuadro
        case .objectTooClose: return .muyCerca
        case .objectTooFar: return .muyLejos
        case .objectNotDetected: return .sinCaja
        default: return nil
        }
    }

    private func cambia(_ e: ObjectCaptureSession.CaptureState) {
        estado = e
        switch e {
        case .completed: sesion = nil; suelta(); arma()
        case .failed: sesion = nil; falla("La cámara se detuvo antes de terminar. Prueba otra vez.")
        default: break
        }
    }

    /// El botón de abajo: marca a la persona, empieza, otra vuelta.
    func sigue() {
        guard let s = sesion else { return }
        switch s.state {
        case .ready: _ = s.startDetecting()
        case .detecting: s.startCapturing()
        case .capturing: if s.userCompletedScanPass { s.beginNewScanPass() }
        default: break
        }
    }
    func termina() { sesion?.finish() }

    /// Arma el modelo en el propio teléfono. En iPhone Apple solo ofrece el detalle «reduced».
    private func arma() {
        paso = .armando(0)
        let p = parte, u = EscaneoGuardado.carpeta(p, enCurso: true)
        tareas = [Task { [weak self] in
            do {
                var c = PhotogrammetrySession.Configuration()
                c.checkpointDirectory = u.appendingPathComponent("Puntos", isDirectory: true)
                let s = try PhotogrammetrySession(input: u.appendingPathComponent("Fotos", isDirectory: true), configuration: c)
                self?.armado = s
                try s.process(requests: [.modelFile(url: u.appendingPathComponent(EscaneoReglas.archivo), detail: .reduced)])
                var bien = false
                salida: for try await o in s.outputs {
                    switch o {
                    case .requestProgress(_, let f): self?.paso = .armando(f)
                    case .requestComplete: bien = true
                    case .requestError(_, let e): throw e
                    case .processingComplete, .processingCancelled: break salida
                    default: break
                    }
                }
                guard let self, !Task.isCancelled else { return }
                self.armado = nil
                guard bien else { return self.falla("No alcanzó para armar el modelo. Da una vuelta más y prueba otra vez.") }
                // Primero se enseña: reemplaza a lo de antes solo si la persona lo acepta.
                self.propone(FiguraFuente(url: u.appendingPathComponent(EscaneoReglas.archivo), origen: .escaneo, parte: p, enMetros: true))
                self.despierto(false)
            } catch {
                guard !Task.isCancelled else { return }
                self?.armado = nil
                self?.falla("No se pudo armar el modelo. Con más luz y más despacio suele salir.")
            }
        }]
    }

    func salir() {
        suelta(); sesion?.cancel(); sesion = nil; armado?.cancel(); armado = nil
        if mia { EscaneoGuardado.borra(parte, soloEnCurso: true) }
        despierto(false)
        dejaNueva()
    }
#endif
}

/// Mejorar mi 3D: escanearse con este aparato (si tiene LiDAR) o traer un 3D hecho en otra app, verlo como quedaría en Health y
/// decidir si se usa. También se vuelve a la figura anterior o se borra todo.
struct EscaneoVista: View {
    @StateObject private var m = EscaneoModelo()
    @Environment(\.dismiss) private var cerrar
    @State private var borrar = false
    @State private var borrarTodo = false
    @State private var esMio = false
    @State private var traer = false
    @State private var abierta = false
    @State private var fallo: FiguraFallo?
    @State private var estandar = EscaneoGuardado.estandar
    @State private var tapada = UIScreen.main.isCaptured
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var solo = false
    @State private var deshacer = false

    private static let tipos: [UTType] = [.usdz, UTType(filenameExtension: "obj") ?? .threeDContent]
    private func vuelve() { m.salir(); Portal.shared.pasar(tono: .claro) { cerrar() } }

    var body: some View {
        ZStack {
            Tinta.papel.ignoresSafeArea()
            switch m.paso {
            case .inicio: inicio
            case .preparar: preparar
            case .camara: camara
            case .cara: caraToma
            case .armando(let f): armando(f)
            case .trayendo: trayendo
            case .revisar: revisar
            case .listo: listo
            case .falla(let t): falla(t)
            }
            // La tapa cubre el escaneo y no quita la cámara: así el cuerpo no queda en la vista previa de apps ni en una grabación.
            if tapada {
                VStack(spacing: 22) {
                    RocaAlma(diametro: RocaTokens.Tam.salud)
                    Text("Tu 3D se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(16)).multilineTextAlignment(.center)
                }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
            }
            // La X va después de la tapa, o sea encima: con la pantalla grabándose también se puede salir.
            VStack {
                HStack {
                    Button { vuelve() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).background(Circle().fill(.ultraThinMaterial)).foregroundStyle(Tinta.tinta)
                    }.accessibilityLabel("Cerrar")
                    Spacer()
                }
                Spacer()
            }.padding(18)
        }
        .onAppear { EscaneoModelo.limpiaRestos() }
        .onDisappear { m.salir() }
        // Entró o salió otra cuenta: esta pantalla era de la de antes.
        .onReceive(NotificationCenter.default.publisher(for: MundosGuardados.cuentaNueva)) { _ in if m.cambioLaCuenta { vuelve() } }
        .modifier(EscaneoVigia(tapada: $tapada))
        .foregroundStyle(Tinta.tinta)
        .preferredColorScheme(.light)
        .confirmationDialog("¿Borrar este escaneo?", isPresented: $borrar, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) { m.borrar() }
            Button("Cancelar", role: .cancel) {}
        }
        .fileImporter(isPresented: $traer, allowedContentTypes: Self.tipos) { r in if case .success(let u) = r { m.trae(u) } }
    }

    /// Con la letra grande o el teléfono acostado, la hoja baja; si cabe, se queda quieta.
    private func hoja<C: View>(@ViewBuilder _ c: @escaping () -> C) -> some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { Spacer(minLength: 70); c() }
                    .padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 560, minHeight: g.size.height, alignment: .bottomLeading)
                    .frame(maxWidth: .infinity)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var inicio: some View {
        hoja {
            Text("Mejorar\nmi 3D").font(Tipo.serif(48)).accessibilityAddTraits(.isHeader)
            Text(queHay).font(Tipo.sans(16))
            if !EscaneoCaraAparato.sirve { Text(EscaneoCaraReglas.sinTrueDepth).font(Tipo.sans(16)) }
            ForEach(EscaneoParte.allCases.filter { ($0 == .cara ? EscaneoCaraAparato.sirve : EscaneoModelo.conLidar) || EscaneoGuardado.modelo($0) != nil }) { p in
                Fila(p == .cara ? "Escanear mi cara" : "Escanear mi cuerpo", detalle(p)) { flecha }
                    .boton { m.elegir(p) }
            }
            Fila("Traer un archivo", "USDZ u OBJ, por ejemplo de Polycam") { flecha }.boton { traer = true }
            Fila("Avatar estándar", EscaneoGuardado.fuentes(nil).isEmpty ? "El que se ve en tu portada" : "Se ve si no hay un 3D tuyo") {
                HStack(spacing: 6) { ForEach(FiguraEstandar.allCases) { opcion($0) } }
            }
            if let t = FiguraReglas.recuperar(hayFigura: EscaneoGuardado.hayFigura, hayAnterior: EscaneoGuardado.hayAnterior) {
                Fila(t, EscaneoGuardado.hayFigura ? "La de ahora se guarda" : "La que guardaste antes") { Image(systemName: "arrow.uturn.backward").foregroundStyle(Tinta.suave) }.boton { if m.recupera() { vuelve() } }
            }
            if EscaneoGuardado.hayPorTomar { Fila(EscaneoDuenoReglas.hayUno, "Si es tuyo, tócalo para guardarlo en tu cuenta") { flecha }.boton { esMio = true } }
            if EscaneoGuardado.hayAlgo || EscaneoGuardado.hayDeAntes { BotonClaro("Borrar mi 3D", rojo: true) { borrarTodo = true } }
            Text("Solo adultos, y con su permiso.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
        }
        .confirmationDialog("¿Ese 3D es tuyo?", isPresented: $esMio, titleVisibility: .visible) {
            Button("Sí, es mío") { Task { if await m.toma() { vuelve() } } }
            Button("No", role: .cancel) {}
        } message: { Text("Se guardó en este aparato antes de que cada cuenta tuviera el suyo. Si no es tuyo, se queda donde está.") }
        .confirmationDialog("¿Borrar tu 3D de este aparato?", isPresented: $borrarTodo, titleVisibility: .visible) {
            if EscaneoGuardado.hayAlgo { Button(EscaneoGuardado.hayDeAntes ? "Borrar solo lo mío" : "Borrar todo", role: .destructive) { if m.borrarTodo() { vuelve() } } }
            if EscaneoGuardado.hayDeAntes {
                let mio = EscaneoGuardado.hayAlgo
                Button(EscaneoDuenoReglas.botonDeAntes(hayMio: mio), role: .destructive) { Task { if await m.borraDeAntes(yLoMio: mio) { vuelve() } } }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(EscaneoDuenoReglas.alBorrar(hayMio: EscaneoGuardado.hayAlgo, hayDeAntes: EscaneoGuardado.hayDeAntes))
        }
    }
    /// Hombre o mujer: un toque y queda. Si es lo que se ve en la portada, vuelve a enseñarla.
    private func opcion(_ e: FiguraEstandar) -> some View {
        Text(e.nombre).font(Tipo.sans(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 14).frame(height: 44)
            .background(Capsule().fill(estandar == e ? Tinta.tinta : Tinta.papel)).foregroundStyle(estandar == e ? Tinta.papel : Tinta.tinta)
            .boton {
                let cambio = estandar != e
                estandar = e
                EscaneoGuardado.guarda(e)
                if cambio, EscaneoGuardado.fuentes(nil).isEmpty { vuelve() }
            }
            .accessibilityAddTraits(estandar == e ? .isSelected : [])
    }
    private var flecha: some View { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }

    private var trayendo: some View {
        VStack(spacing: 22) {
            RocaAlma(diametro: RocaTokens.Tam.salud)
            Text("Abriendo tu 3D").font(Tipo.serif(40))
            Text("Si está en iCloud, primero tiene que bajar.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave)
        }.padding(24).multilineTextAlignment(.center)
    }

    private var queHay: String {
        let trae = EscaneoModelo.conLidar || EscaneoCaraAparato.sirve ? "Escanéate, o trae un 3D hecho en otra app." : "Trae un 3D hecho en otra app."
        let falta = EscaneoModelo.conLidar ? "" : " Para escanear tu cuerpo aquí hace falta un iPhone o iPad con LiDAR."
        return "\(trae) Lo ves antes de cambiar nada, y se queda solo en este aparato.\(falta)"
    }
    private func detalle(_ p: EscaneoParte) -> String {
        let hay = EscaneoGuardado.modelo(p) != nil
        if p == .cara { return hay ? "Ya tienes una. Cada toma la mejora" : "Con la cámara de enfrente, como Face ID" }
        return hay ? "Hay uno guardado. Toca para verlo" : "Una vuelta entera, por tu cuenta o con ayuda"
    }
    /// La toma de la cara, dentro de esta pantalla: debajo de la tapa de privacidad y de la X.
    @ViewBuilder private var caraToma: some View {
        if let l = m.cara {
            EscaneoRostroVista(base: l.base, alTerminar: { m.llegaCara($0) }, alCancelar: { m.soloCancela() })
        } else {
            Text(CaraFrase.abriendo.texto).font(Tipo.serif(38)).multilineTextAlignment(.center).padding(24)
        }
    }

    /// Lo nuevo, antes de aceptarlo. El cuerpo, como se verá en Health: en silueta y entero. La cara se revisa con su color, de
    /// frente y girando un poco: en silueta no se ve si salió bien. Lo de antes no se toca hasta «Usar esta».
    private var revisar: some View {
        VStack(spacing: 0) {
            GeometryReader { g in
                ZStack {
                    if let f = m.nueva, fallo == nil {
                        if !abierta { Text("Abriendo tu 3D…").font(Tipo.sans(14)).foregroundStyle(Tinta.suave) }
                        if f.parte == .cara {
                            Modelo3D(archivo: f.url) { bien in if bien { abierta = true } else { fallo = .roto } }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Tu cara en 3D, con la toma nueva. Arrástrala para girarla")
                                .accessibilityAddTraits(.isImage)
                        } else {
                            Avatar3D(fuentes: [f], entero: true, forma: AvatarReglas.forma(ancho: Double(g.size.width), alto: Double(g.size.height)), quieto: quieto, activo: !tapada) { r in
                                switch r {
                                case .success: abierta = true
                                case .failure(let e): fallo = e
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("La figura nueva, en silueta. Arrástrala de lado para girarla; con dos dedos se acerca y se aleja")
                            .accessibilityAddTraits(.isImage)
                        }
                    }
                }.frame(width: g.size.width, height: g.size.height)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(fallo == nil ? "¿Usamos esta?" : "Casi").font(Tipo.serif(40)).accessibilityAddTraits(.isHeader)
                Text(fallo?.texto ?? (m.nueva?.parte == .cara ? EscaneoCaraReglas.seSuma(tomas: m.carasVan, falta: m.caraFalta) : "Así se verá en Health, siempre en sombra. La de ahora se guarda y puedes volver a ella."))
                    .font(Tipo.sans(16)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    if abierta, fallo == nil { Pildora("Usar esta") { if m.usa() { vuelve() } } }
                    BotonClaro(fallo != nil ? "Volver" : m.nueva?.parte == .cara ? "Repetir" : "Descartar") { m.descarta() }
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 24).frame(maxWidth: 560, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .onAppear { abierta = false; fallo = nil }
    }

    @ViewBuilder private var preparar: some View {
        if solo { modoSolo } else { preparo }
    }
    @ViewBuilder private var preparo: some View {
        if m.parte == .cara { preparoCara } else { preparoCuerpo }
    }
    /// Una sola pantalla antes de la toma: lo que hay que hacer y el botón.
    private var preparoCara: some View {
        hoja {
            Text(EscaneoCaraReglas.antes).font(Tipo.serif(44)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if EscaneoCaraAparato.sirve {
                Text("Gira la cabeza, mueve el teléfono o las dos cosas: da igual.").font(Tipo.sans(16))
                Text(EscaneoCaraReglas.queSeGuarda).font(Tipo.sans(14)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
                Pildora("Empezar") { m.empiezaCara() }.padding(.top, 8)
            } else {
                Text(EscaneoCaraReglas.sinTrueDepth).font(Tipo.sans(16))
            }
        }
    }
    private var preparoCuerpo: some View {
        hoja {
            Text(m.parte.nombre).font(Tipo.serif(44))
            ForEach(m.parte.antes.dropLast(), id: \.self) { t in
                HStack(alignment: .firstTextBaseline, spacing: 12) { Circle().fill(Tinta.peach).frame(width: 7, height: 7); Text(t).font(Tipo.sans(16)) }
            }
            caminos
        }
    }

    @ViewBuilder private var camara: some View {
#if !targetEnvironment(simulator)
        if let s = m.sesion {
            ZStack(alignment: .bottom) {
                ObjectCaptureView(session: s).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text(guia).font(Tipo.sans(16, .semibold)).multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 12).background(Capsule().fill(.ultraThinMaterial))
                    if let b = botonCamara { Pildora(b) { m.sigue() } }
                    if m.estado == .capturing, EscaneoReglas.puedeTerminar(vueltas: m.vueltas, fotos: m.fotos) { BotonClaro("Terminar") { m.termina() }.frame(maxWidth: 260) }
                }.padding(.horizontal, 24).padding(.bottom, 30)
            }
        }
#endif
    }

#if !targetEnvironment(simulator)
    private var guia: String {
        if let a = EscaneoReglas.aviso(m.avisos) { return a.texto }
        switch m.estado {
        case .ready: return "Apunta al centro de la persona."
        case .detecting: return "Mueve la caja hasta cubrirla completa."
        case .capturing: return m.vueltas == 0 ? "Camina despacio a su alrededor." : "Vuelta \(m.vueltas) de \(m.parte.vueltas). Cambia de altura."
        case .finishing: return "Guardando las fotos…"
        default: return "Preparando la cámara…"
        }
    }
    private var botonCamara: String? {
        switch m.estado {
        case .ready: return "Marcar a la persona"
        case .detecting: return "Empezar"
        case .capturing: return m.vueltas > 0 && m.vueltas < m.parte.vueltas ? "Otra vuelta" : nil
        default: return nil
        }
    }
#endif

    private func armando(_ f: Double) -> some View {
        VStack(spacing: 22) {
            RocaAlma(diametro: RocaTokens.Tam.salud)
            Text("Armando tu 3D").font(Tipo.serif(40))
            if m.parte == .cuerpo { Text(EscaneoReglas.progreso(f)).font(Tipo.sans(20, .semibold)).monospacedDigit() }
            Text(m.parte == .cara ? "Unos segundos. Deja Alma abierta." : "Tarda unos minutos. Deja Alma abierta.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave)
        }.padding(24).multilineTextAlignment(.center)
    }

    private var listo: some View {
        ZStack(alignment: .bottom) {
            if let u = EscaneoGuardado.modelo(m.parte) { Modelo3D(archivo: u).ignoresSafeArea().accessibilityLabel("Tu escaneo en 3D. Arrástralo para girarlo") }
            if m.parte == .cara { listoCara } else {
                HStack(spacing: 10) {
                    BotonClaro("Repetir") { m.paso = .preparar }
                    BotonClaro("Borrar", rojo: true) { borrar = true }
                }.padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 520)
            }
        }
    }
    /// La cara guardada: cuántas tomas lleva, qué falta mejorar, y sumar otra o deshacer la última.
    private var listoCara: some View {
        let van = EscaneoGuardado.cara == nil ? 0 : EscaneoGuardado.tomasCara
        return VStack(alignment: .leading, spacing: 12) {
            if van > 0 { Text(EscaneoCaraReglas.van(tomas: van, falta: EscaneoGuardado.resumenCara?.falta)).font(Tipo.sans(16)).fixedSize(horizontal: false, vertical: true) }
            if EscaneoCaraAparato.sirve { Pildora(van > 0 ? "Sumar otra toma" : "Mejorarla con una toma") { m.paso = .preparar } }
            HStack(spacing: 10) {
                if van > 0 { BotonClaro("Deshacer la última") { deshacer = true } }
                BotonClaro("Borrar", rojo: true) { borrar = true }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 28).frame(maxWidth: 520, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .confirmationDialog("¿Deshacer la última toma?", isPresented: $deshacer, titleVisibility: .visible) {
            Button("Deshacer", role: .destructive) { m.deshaceToma() }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Tu 3D vuelve a como estaba antes de esa toma.") }
    }

    private func falla(_ t: String) -> some View {
        hoja {
            Text("Casi").font(Tipo.serif(48))
            Text(t).font(Tipo.sans(17))
            Pildora("Probar otra vez") { m.paso = m.otraVez }.padding(.top, 8)
        }
    }
}

/// Cuándo se tapa el cuerpo, en la pantalla del escaneo y en el avatar de Health: esta ventana no está al frente, o la
/// pantalla se graba o se duplica. Mira la ventana (scenePhase), no solo la app: en el iPad, una ventana de Alma que quedó
/// atrás sigue tapada aunque otra esté al frente. Una sola cuenta (EscaneoReglas.tapada) para todos los avisos.
private struct EscaneoVigia: ViewModifier {
    @Binding var tapada: Bool
    @Environment(\.scenePhase) private var fase

    init(tapada: Binding<Bool>) { _tapada = tapada }

    private func cuenta(_ f: ScenePhase) -> Bool {
        EscaneoReglas.tapada(ventanaAlFrente: f == .active, appAlFrente: UIApplication.shared.applicationState == .active,
                             ventanas: UIApplication.shared.connectedScenes.count, grabando: UIScreen.main.isCaptured)
    }

    func body(content: Content) -> some View {
        content
            .onAppear { tapada = cuenta(fase) }
            .onChange(of: fase) { _, f in tapada = f != .active || cuenta(f) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = cuenta(fase) }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = cuenta(fase) }
    }
}

/// El modelo guardado, para girarlo y acercarlo con los dedos. Aquí sí va con su piel, y con la imagen de cine
/// (ImagenCineReglas, lugar `.body`): escenario claro, luz de ventana con su plantilla, sombra y HDR. La escena no sale de
/// esta vista: el montaje solo le suma luces, piso y pared.
private struct Modelo3D: UIViewRepresentable {
    let archivo: URL
    /// Avisa si abrió.
    var abrio: ((Bool) -> Void)?
    final class Caja { var cine: ImagenCineMontaje? }
    func makeCoordinator() -> Caja { Caja() }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        if archivo.lastPathComponent == CaraSuma.archivo { cara(v); return v }
        let e = try? SCNScene(url: archivo)
        v.scene = e
        v.backgroundColor = .clear
        v.allowsCameraControl = true
        v.antialiasingMode = .multisampling4X
        if let e {
            let cine = ImagenCineMontaje(e, lugar: .body, quieto: UIAccessibility.isReduceMotionEnabled)
            cine.viste(v)
            context.coordinator.cine = cine
            v.preferredFramesPerSecond = 30
        } else {
            v.autoenablesDefaultLighting = true
        }
        return v
    }
    /// La cara hecha con tomas: su color ya trae la luz con que se tomó, así que aquí lleva una luz pareja, sin sombras encima.
    /// Abre de frente y se mece un poco para que se vea el volumen (quieta con «Reducir movimiento»).
    private func cara(_ v: SCNView) {
        v.backgroundColor = .clear
        v.allowsCameraControl = true
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 30
        let u = archivo, avisa = abrio, quieta = UIAccessibility.isReduceMotionEnabled
        Task { @MainActor [weak v] in
            let e = await Task.detached(priority: .userInitiated) { Self.escenaCara(u, quieta: quieta) }.value
            v?.scene = e
            v?.isPlaying = !quieta
            v?.pointOfView = e?.rootNode.childNode(withName: "ojo", recursively: false)
            avisa?(e != nil)
        }
    }
    nonisolated private static func escenaCara(_ u: URL, quieta: Bool) -> SCNScene? {
        guard let d = FileManager.default.contents(atPath: u.path), let c = CaraSuma.leeCara(d) else { return nil }
        let e = SCNScene(), n = FiguraEscena.nodo(c.forma, colores: c.colores), giro = SCNNode(), ojo = SCNNode(), b = n.boundingBox
        n.position = SCNVector3(-(b.min.x + b.max.x) / 2, -(b.min.y + b.max.y) / 2, -(b.min.z + b.max.z) / 2)
        giro.addChildNode(n)
        e.rootNode.addChildNode(giro)
        let luces: [(tipo: SCNLight.LightType, fuerza: CGFloat, desde: SCNVector3)] = [(tipo: .ambient, fuerza: 780, desde: SCNVector3(0, 0, 0)), (tipo: .directional, fuerza: 320, desde: SCNVector3(0.3, 0.7, 1))]
        for (tipo, fuerza, desde) in luces {
            let l = SCNLight(), ln = SCNNode()
            l.type = tipo; l.intensity = fuerza
            ln.light = l; ln.position = desde
            e.rootNode.addChildNode(ln)
            if tipo == .directional { ln.look(at: SCNVector3(0, 0, 0)) }
        }
        let lente = SCNCamera()
        lente.fieldOfView = 26; lente.zNear = 0.02; lente.zFar = 10
        ojo.name = "ojo"; ojo.camera = lente; ojo.position = SCNVector3(0, 0, 0.85)
        e.rootNode.addChildNode(ojo)
        if !quieta {
            let va = SCNAction.rotateTo(x: 0, y: 0.45, z: 0, duration: 2.6), viene = SCNAction.rotateTo(x: 0, y: -0.45, z: 0, duration: 5.2), centro = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 2.6)
            for a in [va, viene, centro] { a.timingMode = .easeInEaseOut }
            giro.runAction(.repeatForever(.sequence([va, viene, centro])))
        }
        return e
    }
    func updateUIView(_ v: SCNView, context: Context) { context.coordinator.cine?.pon(quieto: UIAccessibility.isReduceMotionEnabled) }
    static func dismantleUIView(_ v: SCNView, coordinator: Caja) {
        coordinator.cine?.suelta()
        coordinator.cine = nil
        v.scene = nil
    }
}

/// Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md): en Health el cuerpo se ve solo como silueta, en un solo lugar.
/// Tu avatar, la portada de Health (Juan, 28-dic-2026: «la persona debería poder verse a ellos mismos», «Siempre como
/// neblina»; 29-dic-2026: «la página principal de Health… va a ser el 3D»): el cubo llena lo que le den (en la portada, la
/// pantalla entera). Siempre hay un cuerpo, en silueta (en sombra, sin piel ni textura, sobre fondo claro), saliendo de la
/// neblina y respirando con el ritmo de Alma: la figura que la persona trajo o mejoró; si no, su escaneo de cuerpo; si no, el
/// avatar estándar de hombre o de mujer que eligió la primera vez, con un toque: la portada abre siempre con un cuerpo. Una cara
/// sola o un escaneo incompleto no ocupan su lugar. Vive en este archivo a propósito: es el único que puede leer el modelo, y de
/// aquí no sale a ningún lado. Las cuentas: AvatarReglas y FiguraReglas.
struct EscaneoAvatar: View {
    @State private var estandar = EscaneoGuardado.estandar
    @State private var fuentes = EscaneoGuardado.fuentes(EscaneoGuardado.estandar)
    @State private var vuelta = 0
    @State private var seVe: FiguraOrigen?
    @State private var mejorar = false
    /// El modelo está suelto mientras «Mejorar mi 3D» está abierta y hasta saber qué quedó guardado.
    @State private var suelto = false
    /// De quién es lo que se está viendo.
    @State private var dueno = EscaneoGuardado.dueno
    /// Hay un 3D de antes por tomar: se avisa junto a «Mejorar mi 3D», donde se pregunta de quién es.
    @State private var hayUno = EscaneoGuardado.hayPorTomar
    @State private var tapada = UIScreen.main.isCaptured
    @State private var aLaVista = false
    @State private var roto = false
    @Environment(\.accessibilityReduceMotion) private var quieto
    /// Lo que la portada ocupa en cada orilla con lo suyo (la firma, los datos, «Ver más datos»): el botón del cubo
    /// se queda dentro de lo que sobra. La silueta y la neblina sí llenan todo.
    private var orillas = EdgeInsets()
    /// La portada quedó tapada por otra pantalla (Más datos): el modelo deja de dibujarse y de respirar hasta que vuelva.
    private var detenido = false

    /// El mismo cubo, dejando libres esas orillas para lo que la portada pone encima.
    func aire(_ e: EdgeInsets) -> EscaneoAvatar { var c = self; c.orillas = e; return c }
    /// El mismo cubo, detenido mientras otra pantalla lo tapa. Se puede poner varias veces (Más datos, Mi cuerpo): basta una.
    func pausa(_ si: Bool) -> EscaneoAvatar { var c = self; c.detenido = c.detenido || si; return c }

    var body: some View {
        cubo
            .onAppear { busca() }
            .onReceive(NotificationCenter.default.publisher(for: MundosGuardados.cuentaNueva)) { _ in if dueno != EscaneoGuardado.dueno { deNuevo() } }
            .onReceive(NotificationCenter.default.publisher(for: EscaneoModelo.cambioDeLugar)) { _ in deNuevo() }
            .modifier(EscaneoVigia(tapada: $tapada))
            .fullScreenCover(isPresented: $mejorar, onDismiss: { busca(); suelto = false }) { EscaneoVista() }
    }

    /// Lo que hay guardado ahora: al entrar y al volver de «Mejorar mi 3D». Si cambió la figura, el cubo se arma otra vez.
    private func busca() {
        dueno = EscaneoGuardado.dueno
        estandar = EscaneoGuardado.estandar ?? estandar
        fuentes = EscaneoGuardado.fuentes(estandar)
        hayUno = EscaneoGuardado.hayPorTomar
        if roto { roto = false; seVe = nil; vuelta += 1 }
    }
    /// Es otra cuenta, o lo guardado cambió de lugar: se suelta lo que se veía y se arma lo de ahora.
    private func deNuevo() { seVe = nil; roto = false; vuelta += 1; busca() }
    /// La persona eligió: se guarda en este aparato y se ve ahí mismo, aunque no se haya podido guardar.
    private func escoge(_ e: FiguraEstandar) { estandar = e; EscaneoGuardado.guarda(e); busca() }
    private var eligiendo: Bool { FiguraReglas.elige(candidatas: fuentes.map(\.origen), ningunaAbre: roto) }

    private var cubo: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color.white, Tinta.papel], startPoint: .top, endPoint: .bottom)
                if eligiendo {
                    Color.clear   // los dos avatares van arriba de la neblina, con sus botones
                } else if roto || fuentes.isEmpty {
                    Text("No se pudo abrir el 3D. Sal de Health y vuelve a entrar.").font(Tipo.sans(15)).multilineTextAlignment(.center)
                        .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !suelto {
                    if seVe == nil { Text("Abriendo tu 3D…").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    // Mientras «Mejorar mi 3D» está abierta el modelo se suelta: armar uno nuevo necesita toda la memoria.
                    Avatar3D(fuentes: fuentes, entero: false, forma: AvatarReglas.forma(ancho: Double(g.size.width), alto: Double(g.size.height)), quieto: quieto,
                             activo: AvatarReglas.corre(tapada: tapada, aLaVista: aLaVista && !detenido)) { r in
                        if case .success(let o) = r { seVe = o } else { roto = true }
                    }
                    .id(vuelta)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel((seVe == .estandar ? "Avatar estándar en 3D: \(estandar?.nombre ?? "")." : "Tu silueta en 3D.") + " Arrástrala de lado para girarla; con dos dedos se acerca y se aleja")
                    .accessibilityAddTraits(.isImage)
                }
                // Neblina clara: la silueta se va aclarando y se pierde hacia abajo, no se para sobre un piso.
                neblina(g.size.height)
                // La tapa cubre el cuerpo si Alma no está al frente o la pantalla se graba; el botón queda encima.
                if tapada {
                    Text("Tu 3D se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(14)).multilineTextAlignment(.center)
                        .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel)
                }
                VStack(alignment: .leading, spacing: 8) {
                    if eligiendo, !suelto, !tapada { elegir(g.size) }
                    if seVe != nil || eligiendo, let aviso = FiguraReglas.aviso(hayFigura: fuentes.contains { $0.origen == .figura }, seVe: seVe) {
                        Text(aviso).font(Tipo.sans(13)).fixedSize(horizontal: false, vertical: true)
                    }
                    if hayUno, !tapada { Text(EscaneoDuenoReglas.hayUno + ". ¿Es tuyo? Toca «Mejorar mi 3D».").font(Tipo.sans(13)).fixedSize(horizontal: false, vertical: true) }
                    HStack(spacing: 8) {
                        chico("Mejorar mi 3D") { Portal.shared.pasar(tono: .claro) { suelto = true; seVe = nil; mejorar = true } }
                            .accessibilityHint("Escanéate o trae un 3D de otra app")
                        Spacer(minLength: 0)
                    }
                }.padding(12)
                .padding(orillas)
                // El cubo no baja: con letra muy grande, su botón no crece hasta cortarse.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(maxWidth: .infinity, idealHeight: CGFloat(AvatarReglas.alto), maxHeight: .infinity)
        .foregroundStyle(Tinta.tinta)
        .environment(\.colorScheme, .light)
        .background(GeometryReader { g in
            let marco = g.frame(in: .global)
            let seVe = AvatarReglas.aLaVista(arriba: Double(marco.minY), abajo: Double(marco.maxY), pantalla: Double(UIScreen.main.bounds.height))
            Color.clear.onAppear { aLaVista = seVe }.onChange(of: seVe) { _, v in aLaVista = v }
        })
    }

    private func neblina(_ alto: CGFloat) -> some View {
        LinearGradient(stops: AvatarReglas.neblinaParadas.map { Gradient.Stop(color: Tinta.papel.opacity($0.alfa), location: CGFloat($0.en)) },
                       startPoint: .top, endPoint: .bottom)
            .frame(height: alto * CGFloat(AvatarReglas.neblina)).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// La primera vez: los dos avatares estándar, lado a lado y en silueta. Se toca uno (la figura o su nombre) y ya es la portada.
    private func elegir(_ t: CGSize) -> some View {
        VStack(spacing: 10) {
            Text("Elige tu avatar").font(Tipo.serif(t.height > 500 ? 40 : 26)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(FiguraEstandar.allCases) { e in
                    VStack(spacing: 8) {
                        GeometryReader { g in
                            ZStack(alignment: .bottom) {
                                if let f = EscaneoGuardado.fuente(e) {
                                    Avatar3D(fuentes: [f], entero: true, forma: AvatarReglas.forma(ancho: Double(g.size.width), alto: Double(g.size.height)), quieto: quieto,
                                             activo: AvatarReglas.corre(tapada: tapada, aLaVista: aLaVista && !detenido)) { _ in }
                                        .allowsHitTesting(false)
                                }
                                neblina(g.size.height)
                            }.frame(width: g.size.width, height: g.size.height)
                        }
                        Text(e.nombre).font(Tipo.sans(15, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.horizontal, 26).frame(height: 48).background(Capsule().fill(Color.white))
                    }
                    .contentShape(Rectangle())
                    .boton { escoge(e) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Avatar de \(e.nombre.lowercased())")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { escoge(e) }
                }
            }
            .frame(maxWidth: 620)
            if t.height > 500 {
                Text("Se queda en este aparato. Lo cambias cuando quieras en «Mejorar mi 3D».").font(Tipo.sans(13)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Botón chico del cubo: blanco sobre la neblina, con 44 pt de alto para el dedo.
    private func chico(_ t: String, _ accion: @escaping () -> Void) -> some View {
        Text(t.uppercased()).tracking(1.5).font(Tipo.sans(11, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(Color.white)).foregroundStyle(Tinta.tinta)
            .boton(accion)
    }
}

/// El modelo del avatar en su cubo: a altura 1 y en silueta, gira solo de lado con un dedo (con inercia), se acerca con dos
/// dedos y respira. La cámara se acomoda a la forma del cubo (de pie, acostado, iPad) para que la silueta no se
/// corte. Se lee desde su lugar (cifrado, fuera de iCloud), fuera del hilo principal, y se suelta al salir de la pantalla. La silueta se pone solo en memoria: el archivo guardado no se toca y su textura ni se dibuja.
private struct Avatar3D: UIViewRepresentable {
    /// En orden: se ve la primera que abra y sea un cuerpo entero.
    let fuentes: [FiguraFuente]
    /// Abre viéndose entero (para revisar uno nuevo) o acercado, hasta el pecho (la portada).
    let entero: Bool
    let forma: Double, quieto: Bool, activo: Bool
    /// Avisa cuál se ve ya, o por qué no se pudo abrir ninguna.
    let llego: (Result<FiguraOrigen, FiguraFallo>) -> Void

    func makeCoordinator() -> Motor { Motor(fuentes.first?.parte ?? .cuerpo, entero: entero, forma: forma) }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.autoenablesDefaultLighting = false   // la escena trae sus luces: una pareja y dos de contra
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = Motor.calmado
        context.coordinator.monta(v, fuentes: fuentes, quieto: quieto, activo: activo, llego: llego)
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) { context.coordinator.ajusta(forma: forma, quieto: quieto, activo: activo) }
    static func dismantleUIView(_ v: SCNView, coordinator: Motor) { coordinator.suelta() }

    /// Lo armado fuera del hilo principal: la escena con el modelo ya centrado, a altura 1 y en silueta, los nodos que se
    /// mueven y el giro con que abre.
    struct Armado { let escena: SCNScene, giro: SCNNode, aire: SCNNode, ojo: SCNNode, angulo: Double, origen: FiguraOrigen }

    @MainActor final class Motor: NSObject, UIGestureRecognizerDelegate {
        /// Cuadros por segundo: mientras solo respira, 30; con el dedo encima o en la inercia, 60.
        static let calmado = 30, conDedo = 60
        private let parte: EscaneoParte, entero: Bool
        private weak var vista: SCNView?
        private var giro: SCNNode?, aire: SCNNode?, ojo: SCNNode?
        /// La imagen de cine de esta escena (ImagenCineReglas). En Health no toca el cuerpo: Decisión 247 del Hub.
        private var cine: ImagenCineMontaje?
        private var angulo = 0.0, alArrastrar = 0.0, alPellizcar = 0.0, distancia: Double
        private var suelto: (angulo: Double, velocidad: Double, cuando: Double)?
        private var quieto = false, activo = true, vivo = true, ultimoToque = 0.0
        /// La forma del cubo (ancho entre alto) y si la persona ya lo acercó o lo alejó con los dedos.
        private var forma: Double, movida = false
        private var llego: ((Result<FiguraOrigen, FiguraFallo>) -> Void)?

        init(_ p: EscaneoParte, entero e: Bool, forma f: Double) {
            parte = p
            entero = e
            forma = f
            distancia = e ? AvatarReglas.lejos(p, forma: f) : AvatarReglas.distanciaInicial(p, forma: f)
            super.init()
        }

        func monta(_ v: SCNView, fuentes: [FiguraFuente], quieto q: Bool, activo a: Bool, llego: @escaping (Result<FiguraOrigen, FiguraFallo>) -> Void) {
            vista = v; quieto = q; activo = a; self.llego = llego
            let pan = UIPanGestureRecognizer(target: self, action: #selector(arrastra(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            v.addGestureRecognizer(pan)
            v.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pellizca(_:))))
            Task.detached(priority: .userInitiated) { [weak self] in
                let armado = Motor.arma(fuentes)
                await self?.llega(armado)
            }
        }

        /// La primera que abra. Si ninguna, por qué falló la última.
        nonisolated private static func arma(_ fuentes: [FiguraFuente]) -> Result<Armado, FiguraFallo> {
            var fallo = FiguraFallo.roto
            for f in fuentes {
                do { return .success(try autoreleasepool { try arma(f) }) } catch { fallo = error as? FiguraFallo ?? .roto }
            }
            return .failure(fallo)
        }
        /// Un USDZ lo abre Apple; un OBJ, FiguraReglas (solo su forma: ni materiales ni otros archivos).
        nonisolated private static func escena(_ u: URL) throws -> SCNScene {
            if u.pathExtension == FiguraTipo.usdz.rawValue {
                guard let e = try? SCNScene(url: u, options: nil) else { throw FiguraFallo.roto }
                return e
            }
            let h = try FileHandle(forReadingFrom: u)
            defer { try? h.close() }
            let d = try h.read(upToCount: FiguraReglas.tope(.obj)) ?? Data(), e = SCNScene()
            e.rootNode.addChildNode(FiguraEscena.nodo(try d.withUnsafeBytes { try FiguraReglas.malla($0) }))
            return e
        }

        /// Lee el modelo desde su carpeta, sin copiarlo a ningún lado, y lo acomoda: en silueta, centrado, con los pies en 0,
        /// altura 1 y de perfil. Un cuerpo tiene que estar entero y de pie; si viene con Z hacia arriba, se para.
        nonisolated private static func arma(_ f: FiguraFuente) throws -> Armado {
            let e = try escena(f.url)
            guard FiguraEscena.triangulos(e.rootNode) <= FiguraReglas.triangulosMaximos else { throw FiguraFallo.muyPesado }
            var caja = e.rootNode.boundingBox, gira = false
            if f.parte == .cuerpo {
                let postura = FiguraReglas.postura(ancho: Float(caja.max.x - caja.min.x), alto: Float(caja.max.y - caja.min.y), fondo: Float(caja.max.z - caja.min.z))
                guard postura != .acostada else { throw FiguraFallo.acostada }
                gira = postura == .zArriba
                let puntos = FiguraEscena.puntos(e.rootNode).map { gira ? SIMD3<Float>($0.x, $0.z, -$0.y) : $0 }
                guard puntos.isEmpty || FiguraReglas.cuerpoEntero(puntos, enMetros: f.enMetros) else { throw FiguraFallo.incompleto }
            }
            if gira { caja = (min: SCNVector3(caja.min.x, caja.min.z, -caja.max.y), max: SCNVector3(caja.max.x, caja.max.z, -caja.min.y)) }
            let alto = Double(caja.max.y - caja.min.y)
            guard alto.isFinite, alto > 0.001 else { throw FiguraFallo.roto }
            e.background.contents = nil; e.lightingEnvironment.contents = nil
            // En Health solo la silueta: el cuerpo en sombra, sin piel ni textura. Se cambia en memoria, nunca en el archivo.
            // Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md).
            let sombra = SCNMaterial()
            sombra.lightingModel = .lambert
            sombra.diffuse.contents = UIColor(white: CGFloat(AvatarReglas.silueta), alpha: 1)
            e.rootNode.enumerateHierarchy { n, _ in
                if let g = n.geometry { g.materials = [sombra] }
                // De lo que traiga el archivo solo queda la forma: ni luces, cámaras, sonidos, movimiento ni partículas.
                n.light = nil; n.camera = nil; n.physicsBody = nil
                n.removeAllAnimations(); n.removeAllActions(); n.removeAllAudioPlayers(); n.removeAllParticleSystems()
            }
            let angulo = AvatarReglas.giroInicial(ancho: Double(caja.max.x - caja.min.x), fondo: Double(caja.max.z - caja.min.z))
            let k = Float(1 / alto), cuerpo = SCNNode(), parado = SCNNode(), aire = SCNNode(), giro = SCNNode(), ojo = SCNNode()
            for n in e.rootNode.childNodes { parado.addChildNode(n) }
            if gira { parado.eulerAngles.x = -Float.pi / 2 }
            cuerpo.addChildNode(parado)
            let x: Float = -(caja.min.x + caja.max.x) / 2 * k, y: Float = -caja.min.y * k, z: Float = -(caja.min.z + caja.max.z) / 2 * k
            cuerpo.scale = SCNVector3(k, k, k)
            cuerpo.position = SCNVector3(x, y, z)
            aire.addChildNode(cuerpo)
            giro.addChildNode(aire)
            giro.eulerAngles.y = Float(angulo)
            e.rootNode.addChildNode(giro)
            // La luz: una pareja, que deja el cuerpo en su gris, y dos de contra (de atrás y de cada lado, hacia la cámara)
            // que apenas aclaran el borde. No giran con el modelo.
            let pareja = SCNLight()
            pareja.type = .ambient
            pareja.intensity = 1000
            let nodoPareja = SCNNode()
            nodoPareja.light = pareja
            e.rootNode.addChildNode(nodoPareja)
            for lado in [Float(-2), Float(2)] {
                let luz = SCNLight()
                luz.type = .directional
                luz.intensity = CGFloat(1000 * AvatarReglas.contra)
                let nodo = SCNNode()
                nodo.light = luz
                nodo.position = SCNVector3(lado, Float(1.2), Float(-2))
                e.rootNode.addChildNode(nodo)
                nodo.look(at: SCNVector3(Float(0), Float(0.6), Float(0)))
            }
            let c = SCNCamera()
            c.fieldOfView = CGFloat(AvatarReglas.lente)
            c.zNear = 0.05
            c.zFar = 30
            ojo.camera = c
            e.rootNode.addChildNode(ojo)
            return Armado(escena: e, giro: giro, aire: aire, ojo: ojo, angulo: angulo, origen: f.origen)
        }

        private func llega(_ r: Result<Armado, FiguraFallo>) {
            guard vivo, let v = vista else { return }
            guard case .success(let a) = r else {
                if case .failure(let f) = r { llego?(.failure(f)) }
                return
            }
            giro = a.giro; aire = a.aire; ojo = a.ojo; angulo = a.angulo
            // La portada (acercada, a pantalla completa) lleva su escenario; los cubos chicos van sobre la página.
            let montaje = ImagenCineMontaje(a.escena, lugar: entero ? .healthChico : .health, ojo: a.ojo, medida: ImagenCineMedida(), quieto: quieto)
            montaje.viste(v)
            cine = montaje
            encuadra()
            v.scene = a.escena
            v.pointOfView = a.ojo
            respira()
            corre()
            llego?(.success(a.origen))
        }

        func ajusta(forma f: Double, quieto q: Bool, activo a: Bool) {
            activo = a
            if f != forma {
                forma = f
                distancia = entero && !movida ? AvatarReglas.lejos(parte, forma: f) : AvatarReglas.distancia(parte, desde: distancia, movida: movida, forma: f)
                encuadra()
            }
            if q != quieto { quieto = q; respira(); cine?.pon(quieto: q) }
            corre()
        }

        /// Al salir de la pantalla se suelta todo: la escena, el modelo y los gestos.
        func suelta() {
            vivo = false
            giro?.removeAllActions()
            aire?.removeAllActions()
            cine?.suelta()
            cine = nil
            if let v = vista {
                v.gestureRecognizers?.forEach { v.removeGestureRecognizer($0) }
                v.isPlaying = false
                v.pointOfView = nil
                v.scene = nil
            }
            giro = nil; aire = nil; ojo = nil; vista = nil; llego = nil
        }

        /// Solo corre cuando se ve; con Reducir movimiento no hay nada que animar y se dibuja solo al tocarlo.
        private func corre() {
            guard let v = vista else { return }
            v.scene?.isPaused = !activo
            v.isPlaying = activo && !quieto
        }

        private func encuadra() {
            let y = Float(AvatarReglas.altura(parte, distancia: distancia, forma: forma)), z = Float(distancia)
            ojo?.position = SCNVector3(Float(0), y, z)
            cine?.neblina(camara: distancia)
        }

        private func respira() {
            guard let aire else { return }
            aire.removeAction(forKey: "respira")
            aire.scale = SCNVector3(1, 1, 1)
            if !quieto { aire.runAction(Motor.respiro(), forKey: "respira") }
        }

        /// El pulso, con el mismo reloj de la roca: las dos respiran a la vez. Corre en el hilo de SceneKit: solo toca su nodo.
        nonisolated private static func respiro() -> SCNAction {
            SCNAction.repeatForever(SCNAction.customAction(duration: AvatarReglas.ciclo) { n, _ in
                let s = Float(AvatarReglas.respira(Date.timeIntervalSinceReferenceDate, quieto: false))
                n.scale = SCNVector3(s, s, s)
            })
        }

        /// La inercia al soltar: sigue la cuenta de AvatarReglas desde el momento en que se soltó.
        nonisolated private static func inercia(desde a: Double, velocidad v: Double, cuando t0: Double) -> SCNAction {
            SCNAction.customAction(duration: AvatarReglas.inercia) { n, _ in
                n.eulerAngles.y = Float(AvatarReglas.giro(desde: a, velocidad: v, t: CACurrentMediaTime() - t0))
            }
        }

        private func anguloAhora() -> Double {
            guard let s = suelto else { return angulo }
            return AvatarReglas.giro(desde: s.angulo, velocidad: s.velocidad, t: CACurrentMediaTime() - s.cuando)
        }

        private func toca() {
            ultimoToque = CACurrentMediaTime()
            if let v = vista, v.preferredFramesPerSecond != Motor.conDedo { v.preferredFramesPerSecond = Motor.conDedo }
        }

        /// Cuando ya nadie lo toca y la inercia terminó, vuelve al ritmo calmado.
        private func luegoCalma() {
            ultimoToque = CACurrentMediaTime()
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64((AvatarReglas.inercia + 0.2) * 1_000_000_000))
                guard let self, CACurrentMediaTime() - self.ultimoToque >= AvatarReglas.inercia else { return }
                self.vista?.preferredFramesPerSecond = Motor.calmado
            }
        }

        @objc private func arrastra(_ g: UIPanGestureRecognizer) {
            guard let v = g.view, let giro else { return }
            let ancho = Double(v.bounds.width)
            switch g.state {
            case .began:
                angulo = anguloAhora()
                alArrastrar = angulo
                suelto = nil
                giro.removeAction(forKey: "inercia")
                toca()
            case .changed:
                angulo = AvatarReglas.giro(desde: alArrastrar, arrastre: Double(g.translation(in: v).x), ancho: ancho)
                giro.eulerAngles.y = Float(angulo)
                toca()
            case .ended, .cancelled, .failed:
                let vel = g.state == .ended ? AvatarReglas.velocidad(Double(g.velocity(in: v).x), ancho: ancho, quieto: quieto) : 0
                if vel != 0 {
                    let t0 = CACurrentMediaTime()
                    suelto = (angulo: angulo, velocidad: vel, cuando: t0)
                    giro.runAction(Motor.inercia(desde: angulo, velocidad: vel, cuando: t0), forKey: "inercia")
                }
                luegoCalma()
            default: break
            }
        }

        @objc private func pellizca(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                alPellizcar = distancia
                toca()
            case .changed:
                distancia = AvatarReglas.distancia(parte, desde: alPellizcar, pellizco: Double(g.scale), forma: forma)
                movida = true
                encuadra()
                toca()
            case .ended, .cancelled, .failed: luegoCalma()
            default: break
            }
        }

        /// Un dedo de lado gira el modelo; de arriba abajo no empieza, y la página sigue bajando.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return AvatarReglas.esGiro(dx: Double(v.x), dy: Double(v.y))
        }

        /// La página espera a saber si el dedo va de lado antes de moverse: así girar nunca la arrastra.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy otro: UIGestureRecognizer) -> Bool {
            g is UIPanGestureRecognizer && otro is UIPanGestureRecognizer && otro.view is UIScrollView
        }
    }
}

// MARK: Lo hago solo (Juan, 29-dic-2026)

/// «Lo hago solo»: el escaneo con la cámara de enfrente, guiado por voz (EscaneoSoloVista, EscaneoSoloReglas). Esta pantalla
/// sigue siendo la única que conoce la carpeta: le presta a la cámara de enfrente dónde dejar las fotos y, cuando están
/// todas, las arma con el mismo armado y el mismo guardado de siempre.
extension EscaneoVista {
    /// Los dos caminos: solo, con la cámara de enfrente; o con alguien que dé la vuelta con el teléfono (el de siempre).
    @ViewBuilder var caminos: some View {
        Fila("Lo hago solo", "Con la cámara de enfrente. Alma te guía con la voz.") { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }
            .boton { solo = true }
        Fila("Me ayuda alguien", m.parte.antes.last) { Image(systemName: "chevron.right").foregroundStyle(Tinta.suave) }
            .boton { m.empezar() }
    }

    var modoSolo: some View {
        EscaneoSoloVista(parte: m.parte,
                         carpeta: {
                             let u = await m.soloEmpieza()
                             if u == nil { solo = false }
                             return u
                         },
                         alTerminar: { solo = false; m.soloArma() },
                         alCancelar: { solo = false; m.soloCancela() })
    }
}

extension EscaneoModelo {
    /// Prepara el modo solo: el permiso, el espacio y la carpeta nueva. Devuelve dónde van las fotos; nil = no se pudo, y
    /// el paso ya dice por qué.
    func soloEmpieza() async -> URL? {
        otraVez = .preparar
        guard !Self.despierta, !Self.porRevisar else { paso = .falla("Ya hay un escaneo abierto en otra ventana."); return nil }
        despierto(true)
        var permiso = AVCaptureDevice.authorizationStatus(for: .video)
        if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
        guard mia else { return nil }   // cerró la pantalla mientras iOS preguntaba
        if let f = EscaneoReglas.freno(conLidar: Self.conLidar, camaraNegada: permiso != .authorized, libre: EscaneoGuardado.libre) { falla(f); return nil }
        do {
            let u = try EscaneoGuardado.nueva(parte)
            fotos = 0; vueltas = 0; avisos = []
            return u.appendingPathComponent("Fotos", isDirectory: true)
        } catch {
            falla("No se pudo preparar el escaneo. Prueba otra vez.")
            return nil
        }
    }

    /// Las fotos del modo solo ya están en su carpeta: se arma igual que siempre (al aceptar, las fotos se borran).
    func soloArma() {
#if targetEnvironment(simulator)
        falla(EscaneoReglas.freno(conLidar: false, camaraNegada: false, libre: nil) ?? "")
#else
        arma()
#endif
    }

    /// «Cancelar» en el modo solo: se borra lo que quedó a medias y se vuelve a elegir el camino.
    func soloCancela() { salir(); paso = .preparar }
}
