import CryptoKit
import Foundation
import UIKit

/// Lo de hoy en el teléfono (Hub Decisión 173): pide la acción `hojita` al Hub, la guarda cifrada y la entrega a quien contesta
/// sin señal (AccionesLocales). Las reglas (qué se guarda, qué se borra, qué se dice) viven en LoDeHoyReglas.swift.
/// Lo obligatorio del contrato (Hub docs/specs/hojita-sin-internet.md, sección 1):
/// · En la red: una sesión propia, efímera, sin caché; ni el pedido ni la respuesta se registran en ningún lado.
/// · En el disco: un archivo cifrado (AES-GCM) con protección completa, fuera de iCloud y de la copia de seguridad; su llave en el
///   Llavero, solo en este equipo y con el teléfono desbloqueado.
/// · Se borra al cerrar sesión, con otro usuario, con `session`, `rol` o `apagado`, y a las 72 h sin refrescarse.
/// Los accesos (wifi y códigos) no pasan por aquí: van en otra caja, con Face ID (sección 2 del contrato).
final class LoDeHoy {
    static let shared = LoDeHoy()
    typealias R = LoDeHoyReglas

    private var copia: R.Copia?
    private var cargada = false
    private var ultimo: Date?
    private var esperarHasta: Date?
    /// `apagado: true` del Hub: no se vuelve a pedir hasta abrir la app otra vez.
    private var apagado = false
    private var solo: [String] = []
    private var enVuelo = false
    private var observadores: [NSObjectProtocol] = []

    /// Sin caché ni cookies, y nada en disco (contrato, «En la red, obligatorio»).
    private lazy var red: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 30
        return URLSession(configuration: c)
    }()

    /// Al abrir la app: borra el Llavero viejo si es la primera vez tras instalar, y pide al volver al frente.
    func empezar() {
        guard observadores.isEmpty else { return }
        let d = UserDefaults.standard
        if !d.bool(forKey: "lodehoy_instalada") { Self.borrarLlave(); d.set(true, forKey: "lodehoy_instalada") }   // iOS conserva el Llavero al borrar la app
        let nc = NotificationCenter.default
        observadores.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.actualizar() })
        // Al bloquear, lo leído sale de la memoria; vuelve del archivo al desbloquear.
        observadores.append(nc.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main) { [weak self] _ in
            self?.copia = nil; self?.cargada = false
        })
    }

    // MARK: - Lo que pide AccionesLocales

    /// La respuesta a una pregunta sin señal. Con el teléfono bloqueado, el archivo no se puede abrir: se dice.
    func contestar(_ p: R.Pregunta) -> String {
        guard UIApplication.shared.isProtectedDataAvailable else { return "Para eso, desbloquea el teléfono." }
        cargar()
        // De otro usuario, sin sesión o vencida: no se lee nunca.
        if let c = copia, c.quien != Self.yo() || R.vencida(c, ahora: Date()) { borrar(); return R.sinCopia }
        return R.contestar(p, copia: copia, ahora: Date(), cal: .current)
    }

    /// Cuáles de estas partes hay guardadas de este usuario y de cuándo es la más vieja de ellas (Ajustes › «Qué puede este equipo»).
    /// Solo mira; nil: nada que se pueda leer ahora.
    func guardado(de cuales: [String]) -> (partes: [String], desde: Date)? {
        guard UIApplication.shared.isProtectedDataAvailable else { return nil }
        cargar()
        guard let c = copia, c.quien == Self.yo(), !R.vencida(c, ahora: Date()), let desde = cuales.compactMap({ c.partes[$0]?.hechoA }).min() else { return nil }
        return (cuales.filter { c.partes[$0] != nil }, desde)
    }

    // MARK: - Pedir

    /// Pide lo de hoy si toca (cada 30 min al volver al frente; `aMano`, ya). Nunca con la app en segundo plano.
    func actualizar(aMano: Bool = false) {
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        cargar()
        let quien = Self.yo()
        // Antes de todo lo demás: otro usuario, sin sesión, o pasó su tiempo.
        if let c = copia, c.quien != quien || R.vencida(c, ahora: Date()) { borrar() }
        guard !enVuelo, UIApplication.shared.applicationState == .active, let quien,
              let url = Llave.leer("voz_url").flatMap({ URL(string: $0) }), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion") else { return }
        guard R.tocaPedir(ultimo: ultimo, ahora: Date(), aMano: aMano, esperarHasta: esperarHasta, apagado: apagado) else { return }
        guard let cuerpo = try? JSONSerialization.data(withJSONObject: R.pedido(token: token, sesion: sesion, copia: copia, solo: solo)) else { return }
        var r = URLRequest(url: url); r.httpMethod = "POST"; r.httpBody = cuerpo
        r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        enVuelo = true; ultimo = Date()
        red.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
            let bytes = data?.count ?? 0
            DispatchQueue.main.async { self?.recibir(j, bytes: bytes, quien: quien) }
        }.resume()
    }

    private func recibir(_ j: [String: Any]?, bytes: Int, quien: String) {
        enVuelo = false
        // La sesión cambió mientras tanto: esta respuesta es de otro, y lo guardado tampoco es de quien está ahora.
        guard Self.yo() == quien else { if copia.map({ $0.quien != Self.yo() }) ?? true { borrar() }; return }
        switch R.recibir(j, bytes: bytes, vieja: copia, quien: quien, ahora: Date()) {
        case .guardar(let c, let falta):
            esperarHasta = nil; solo = falta
            if guardar(c) { copia = c; cargada = true }
        case .conservar(let min):
            esperarHasta = min.map { Date().addingTimeInterval($0 * 60) }
        case .borrar:
            borrar()
        case .apagado:
            borrar(); apagado = true
        }
    }

    // MARK: - El archivo cifrado

    private static var archivo: URL? {
        guard var c = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("LoDeHoy", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? c.setResourceValues(v)
        return c.appendingPathComponent("copia.bin")
    }

    private func cargar() {
        if cargada { return }
        guard let u = Self.archivo else { return }
        guard FileManager.default.fileExists(atPath: u.path) else { cargada = true; return }
        guard let d = try? Data(contentsOf: u), let llave = Self.llave(crear: false),
              let caja = try? AES.GCM.SealedBox(combined: d), let claro = try? AES.GCM.open(caja, using: llave),
              let c = try? Self.decodificador.decode(R.Copia.self, from: claro) else {
            // Sin llave o dañado: no se puede leer nunca más. Se borra (no hay nada que conservar).
            if UIApplication.shared.isProtectedDataAvailable { borrar() }
            return
        }
        copia = c; cargada = true
    }

    @discardableResult
    private func guardar(_ c: R.Copia) -> Bool {
        guard let u = Self.archivo, let llave = Self.llave(crear: true), let claro = try? Self.codificador.encode(c),
              let caja = try? AES.GCM.seal(claro, using: llave), let d = caja.combined else { return false }
        do {
            try d.write(to: u, options: [.atomic, .completeFileProtection])
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            var x = u; try? x.setResourceValues(v)
            return true
        } catch { return false }
    }

    /// Borra la copia, su llave y lo que hay en memoria. Lo llaman cerrar sesión, `session`, `rol`, `apagado` y el vencimiento.
    func borrar() {
        copia = nil; cargada = true; solo = []
        if let u = Self.archivo { try? FileManager.default.removeItem(at: u) }
        Self.borrarLlave()
    }

    /// Cerrar sesión desde la página: borra, y con esa misma sesión (sigue en el Llavero y el Hub no la anula) no se vuelve a pedir.
    /// Se recuerda solo su huella; una sesión nueva (`configurar`) vuelve a pedir.
    func salir() {
        if let s = Llave.leer("voz_sesion") { UserDefaults.standard.set(Self.huella(s), forKey: Self.claveSalio) }
        borrar(); ultimo = nil; esperarHasta = nil
    }

    private static let claveSalio = "lodehoy_salio"
    private static func huella(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    /// El usuario de ahora (correo en minúsculas), o nil sin sesión o con la sesión con la que cerró.
    static func yo() -> String? {
        guard let s = Llave.leer("voz_sesion"), UserDefaults.standard.string(forKey: claveSalio) != huella(s),
              let e = ModoCalle.correoDeSesion()?.lowercased(), !e.isEmpty else { return nil }
        return e
    }

    /// La huella de la cuenta de ahora para guardar algo suyo en este teléfono sin escribir su correo (el escaneo). nil sin cuenta.
    static func quien(para: String) -> String? { yo().map { huella(para + ":" + $0) } }

    private static let codificador: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; return e }()
    private static let decodificador: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()

    // MARK: - La llave, en el Llavero

    private static let servicio = "com.spacioam.alma.lodehoy"

    private static func llave(crear: Bool) -> SymmetricKey? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: "llave",
                                kSecAttrSynchronizable as String: false, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data, d.count == 32 { return SymmetricKey(data: d) }
        guard crear else { return nil }
        let nueva = SymmetricKey(size: .bits256)
        let d = nueva.withUnsafeBytes { Data($0) }
        borrarLlave()
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: "llave",
                                  kSecAttrSynchronizable as String: false, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                  kSecValueData as String: d]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? nueva : nil
    }

    private static func borrarLlave() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrSynchronizable as String: false]
        SecItemDelete(q as CFDictionary)
    }
}
