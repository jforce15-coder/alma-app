import BackgroundTasks
import Foundation
import Photos
import UserNotifications

/// El Ritmo de Ordenar (Carpeta de archivos · B · Ordenar todo; Juan, 14-dic-2026: «cada cierto tiempo debería ordenar solo,
/// o salir una notificación para que el usuario la toque y ordene»). La lógica pura es CarpetaReglas.swift; aquí va lo del
/// iPhone, con el mismo motor de Ordenar el teléfono (OrdenarFotos, OrdenarArchivos): aquí no se ordena de otra manera.
///   · Lo que pinta la Carpeta (estado): cuántas fotos hay desde el último orden, cuántos archivos sueltos en la carpeta
///     elegida y cuántas fotos esperan en «Para revisar». Solo números; ningún nombre sale de aquí.
///   · El aviso de respaldo (UNCalendarNotificationTrigger, lo único con hora fiable): a las 9:00 del día que toca, con
///     Ordenar · Mañana. Se cancela y se vuelve a programar cada vez que ordena.
///   · El extra de noche (BGProcessingTask, solo con el iPhone cargando; iOS decide la hora): con un ritmo (nunca con «Solo
///     avísame») ordena sola lo nuevo y a las 9:00 avisa qué hizo. Nunca borra: esto no llama a nada que borre (hay un check).
/// El ritmo, el último orden y lo marcado viven solo en este iPhone (UserDefaults).
@MainActor
final class OrdenarRitmo {
    static let shared = OrdenarRitmo()
    typealias C = CarpetaReglas
    private let d = UserDefaults.standard

    var ritmo: C.Ritmo { C.ritmo(d.string(forKey: C.claveRitmo)) }
    var ritmoElegido: Bool { d.string(forKey: C.claveRitmo) != nil }
    var ultimo: Date? { d.object(forKey: C.claveUltimo) as? Date }
    var ultimoFotos: Date? { d.object(forKey: C.claveUltimoFotos) as? Date }
    var incluirFotos: Bool { d.object(forKey: C.claveFotos) as? Bool ?? true }
    var incluirArchivos: Bool { d.object(forKey: C.claveArchivos) as? Bool ?? true }

    // MARK: - Lo que cambia la Carpeta

    func poner(ritmo r: C.Ritmo) {
        d.set(r.rawValue, forKey: C.claveRitmo)
        d.removeObject(forKey: C.clavePospuesto)
        programar(pedirPermiso: true)
    }

    func poner(fotos: Bool, archivos: Bool) {
        d.set(fotos, forKey: C.claveFotos)
        d.set(archivos, forKey: C.claveArchivos)
    }

    /// Lo llaman OrdenarFotos y OrdenarArchivos al terminar de ordenar (con el botón, desde la Carpeta, un aviso o de noche).
    func ordenado(fotos: Bool) {
        let ahora = Date()
        d.set(ahora, forKey: C.claveUltimo)
        if fotos { d.set(ahora, forKey: C.claveUltimoFotos) }
        d.removeObject(forKey: C.clavePospuesto)
        programar()
    }

    // MARK: - El aviso de respaldo y la tarea de noche

    /// Vuelve a programar todo desde cero (al abrir la app, al cambiar el ritmo y al terminar de ordenar).
    func programar(pedirPermiso: Bool = false) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [C.idAviso])
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: C.tareaNoche)
        guard C.activo(ultimo: ultimo, elegido: ritmoElegido) else { return }
        let ahora = Date(), r = ritmo
        let cuando = C.proximoAviso(ultimo: ultimo, ritmo: r, ahora: ahora, pospuesto: d.object(forKey: C.clavePospuesto) as? Date)
        OrdenarRitmo.avisar(id: C.idAviso, en: cuando, C.avisoRespaldo(ritmo: r), pedir: pedirPermiso)
        guard r.ordenaSola else { return }
        let q = BGProcessingTaskRequest(identifier: C.tareaNoche)
        q.requiresExternalPower = true
        q.requiresNetworkConnectivity = false
        q.earliestBeginDate = C.inicioNoche(ultimo: ultimo, ritmo: r, ahora: ahora)
        do { try BGTaskScheduler.shared.submit(q) } catch { print("Ordenar de noche: iOS no aceptó la tarea: \(error)") }
    }

    /// «Mañana» en el aviso: vuelve mañana a las 9:00 (y la noche de hoy sigue pedida, si hay ritmo).
    func posponer() {
        d.set(C.manana(Date()), forKey: C.clavePospuesto)
        programar()
    }

    /// El aviso con su hora (9:00). Sin permiso de notificaciones no se pide solo: se pide cuando Juan elige un ritmo.
    nonisolated static func avisar(id: String, en fecha: Date?, _ a: C.Aviso, pedir: Bool) {
        let c = UNUserNotificationCenter.current()
        let armar = {
            let n = UNMutableNotificationContent()
            n.title = a.titulo; n.body = a.cuerpo
            n.sound = .default
            n.categoryIdentifier = C.categoria
            n.threadIdentifier = "alma.ordenar"
            n.userInfo = ["ordenar": id]
            var trigger: UNNotificationTrigger?
            if let f = fecha {
                let partes = C.calendario.dateComponents([.year, .month, .day, .hour, .minute], from: f)
                trigger = UNCalendarNotificationTrigger(dateMatching: partes, repeats: false)
            }
            c.add(UNNotificationRequest(identifier: id, content: n, trigger: trigger))
        }
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: armar()
            case .notDetermined:
                guard pedir else { return }
                c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { armar() } }
            default: break
            }
        }
    }

    /// La categoría de los avisos de Ordenar: «Ordenar» abre la app ordenando; «Mañana» lo pospone sin abrirla.
    nonisolated static func categoria() -> UNNotificationCategory {
        UNNotificationCategory(identifier: C.categoria,
                               actions: [UNNotificationAction(identifier: C.accionOrdenar, title: "Ordenar", options: [.foreground]),
                                         UNNotificationAction(identifier: C.accionManana, title: "Mañana", options: [])],
                               intentIdentifiers: [], options: [])
    }

    /// Un toque en un aviso de Ordenar (Notificaciones.didReceive).
    func respuesta(id: String, accion: String) {
        switch C.respuesta(id: id, accion: accion) {
        case .nada: break
        case .manana: posponer()
        case .ordenar: abrir(.todo(fotos: incluirFotos, archivos: incluirArchivos))
        case .revisar: abrir(.revisar)
        }
    }

    /// Abre Ordenar el teléfono (OrdenarVista) ya arrancado. Con la app recién abierta, la pantalla tarda un momento.
    func abrir(_ p: C.Pedido) {
        guard let a = C.arranque(p, hayCarpeta: OrdenarArchivos.shared.carpeta() != nil) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(name: .abrirOrdenar, object: nil, userInfo: ["arranque": a])
        }
    }

    /// La tarea de noche se registra al arrancar la app (AlmaDelegado), antes de que termine de abrir.
    nonisolated static func registrar() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: CarpetaReglas.tareaNoche, using: nil) { t in
            guard let p = t as? BGProcessingTask else { t.setTaskCompleted(success: false); return }
            Task { @MainActor in await OrdenarRitmo.shared.deNoche(p) }
        }
    }

    /// De noche, con el iPhone cargando: ordena lo nuevo con el mismo motor, sin la isla (iOS no deja empezarla en segundo
    /// plano) y sin pedir permisos. Si iOS la corta (el iPhone se usa), para y el aviso de respaldo sigue en pie.
    func deNoche(_ t: BGProcessingTask) async {
        let ahora = Date()
        guard C.tocaOrdenarSola(ultimo: ultimo, elegido: ritmoElegido, ritmo: ritmo, ahora: ahora) else {
            programar(); t.setTaskCompleted(success: true); return
        }
        t.expirationHandler = {
            Task { @MainActor in OrdenarFotos.shared.cancelar(); OrdenarArchivos.shared.cancelar() }
        }
        var nf = 0, na = 0, rev = 0, hizo = false
        let permiso = OrdenarRitmo.permisoFotos()
        if incluirFotos && (permiso == .si || permiso == .limitado) {
            let desde = ultimoFotos
            let nuevas = await Task.detached(priority: .utility) { OrdenarRitmo.contarFotos(desde: desde) }.value
            if await OrdenarFotos.shared.ordenarSola() { nf = nuevas; rev += OrdenarFotos.shared.aEliminar.count; hizo = true }
        }
        if incluirArchivos, OrdenarArchivos.shared.carpeta() != nil, let r = await OrdenarArchivos.shared.ordenarSolo() {
            na = r.movidos; rev += r.revisar; hizo = true
        }
        if hizo {
            OrdenarRitmo.avisar(id: C.idAnoche, en: C.siguiente(C.horaAviso, desde: Date()), C.avisoAnoche(fotos: nf, archivos: na, revisar: rev), pedir: false)
        }
        programar()
        t.setTaskCompleted(success: hizo)
    }

    // MARK: - Lo que pinta la Carpeta (solo números)

    /// AlmaOrdenar.evento: cada fuente con lo nuevo, el ritmo y lo que espera en Para revisar.
    func estado() async -> [String: Any] {
        let desde = ultimoFotos, raiz = OrdenarArchivos.shared.carpeta(), nombre = OrdenarArchivos.shared.carpetaNombre
        let fotos = await Task.detached(priority: .utility) { () -> (C.Permiso, Int, Int) in
            let p = OrdenarRitmo.permisoFotos()
            guard p == .si || p == .limitado else { return (p, 0, 0) }
            return (p, OrdenarRitmo.contarFotos(desde: desde), OrdenarRitmo.contarRevisar())
        }.value
        var archivos = 0
        if let r = raiz { archivos = await Task.detached(priority: .utility) { OrdenarRitmo.contarArchivos(r) }.value }
        let ahora = Date()
        let activo = C.activo(ultimo: ultimo, elegido: ritmoElegido)
        let e = C.Estado(permiso: fotos.0, fotosNuevas: fotos.1, desde: desde, revisar: fotos.2, archivosNuevos: archivos,
                         carpeta: raiz == nil ? nil : nombre, ritmo: ritmo, incluirFotos: incluirFotos, incluirArchivos: incluirArchivos,
                         trabajando: OrdenarFotos.shared.paso.trabajando || OrdenarArchivos.shared.paso.trabajando,
                         proximo: activo ? C.proximoAviso(ultimo: ultimo, ritmo: ritmo, ahora: ahora, pospuesto: d.object(forKey: C.clavePospuesto) as? Date) : nil)
        return C.paraPagina(e, hoy: ahora)
    }

    nonisolated static func permisoFotos() -> C.Permiso {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: return .si
        case .limited: return .limitado
        case .notDetermined: return .sinPreguntar
        default: return .no
        }
    }

    /// Las fotos y videos del carrete desde el último orden (una ráfaga cuenta una vez). Solo cuenta: no mira ninguna.
    nonisolated static func contarFotos(desde: Date?) -> Int {
        let op = PHFetchOptions()
        if let f = desde { op.predicate = NSPredicate(format: "creationDate > %@", f as NSDate) }
        return PHAsset.fetchAssets(with: op).count
    }

    /// Lo que espera en el álbum «Alma · Para revisar · eliminar».
    nonisolated static func contarRevisar() -> Int {
        var n = 0
        PHCollectionList.fetchTopLevelUserCollections(with: nil).enumerateObjects { c, _, alto in
            if let a = c as? PHAssetCollection, a.localizedTitle == OrdenarReglas.albumParaRevisar {
                n = PHAsset.fetchAssets(in: a, options: nil).count; alto.pointee = true
            }
        }
        return n
    }

    /// Los archivos sueltos en la carpeta elegida (lo que Ordenar movería a Categoría/Año). Solo cuenta.
    nonisolated static func contarArchivos(_ raiz: URL) -> Int {
        guard raiz.startAccessingSecurityScopedResource() else { return 0 }
        defer { raiz.stopAccessingSecurityScopedResource() }
        let l = (try? FileManager.default.contentsOfDirectory(at: raiz, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []
        return l.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }.count
    }
}
