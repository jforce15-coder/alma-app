import Foundation
import LocalAuthentication
import Security
import UIKit

/// Tu tarjeta en este iPhone (Hub: Decisión 071, enmienda del 22-dic-2026). Vive SOLO en el llavero de este aparato:
/// · la tarjeta completa pide el toque en «Llenar» (SiLlenar) y Face ID en CADA lectura, no va a iCloud ni a respaldos, se borra si se quita el código de
///   bloqueo y se invalida si cambia la cara registrada (biometryCurrentSet: quien solo sabe el código no la puede usar);
/// · aparte, un resumen (marca, últimos 4, vencimiento) para pintar la pantalla sin pedir nada.
/// Al Hub solo le llega «hay tarjeta en este aparato» (SesionesAgentes.latir). No la escribas en ningún registro, archivo ni
/// UserDefaults, y no la leas fuera de PestanaAgente.llenarTarjeta: lo revisa «Probar tu tarjeta en este iPhone».
final class TarjetaTelefono: ObservableObject {
    static let shared = TarjetaTelefono()
    static let cambio = Notification.Name("alma.tarjetaTelefono.cambio")
    typealias R = TarjetaTelefonoReglas

    @Published private var guardada: R.Resumen?
    /// La tarjeta de quien tiene la sesión abierta en Alma (R.deQuien). Con otra cuenta, aquí «no hay».
    var resumen: R.Resumen? { R.deQuien(guardada, cuenta: Self.cuenta) }
    /// Hay una, pero la agregó otra cuenta: no se enseña, no se usa y no se abre su hoja.
    var ajena: Bool { guardada != nil && resumen == nil }
    private static var cuenta: String? { R.cuenta(sesion: Llave.leer("voz_sesion")) }

    /// ¿Se puede usar? (hay una y no venció)
    var sirve: Bool { resumen.map { TarjetaReglas.vigente(mes: $0.mes, anio: $0.anio) } ?? false }

    private static let servicio = "com.spacioam.alma.tarjeta-de-pago"
    /// El llavero sobrevive a borrar la app; esta marca no. Sin ella, la tarjeta es de una instalación anterior y se borra.
    private static let marcaInstalada = "alma.tarjetaTelefono.puesta"
    private static func base(_ cuenta: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: cuenta,
         kSecAttrSynchronizable as String: false]
    }

    private init() {
        revisar()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.revisar() }
    }

    /// El resumen solo vale si la tarjeta sigue en el llavero. Con el teléfono bloqueado no se sabe: no se toca nada.
    private func revisar() {
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        guard UserDefaults.standard.bool(forKey: Self.marcaInstalada), Self.existe() else {
            if guardada != nil || Self.leerResumen() != nil || Self.existe() { borrar() }
            return
        }
        let r = Self.leerResumen()
        if r != guardada { poner(r) }
    }

    private func poner(_ r: R.Resumen?) {
        guardada = r
        // En la vuelta siguiente: el Puente contesta leyendo `shared`, que durante init todavía no existe.
        DispatchQueue.main.async { NotificationCenter.default.post(name: Self.cambio, object: nil) }
    }

    /// ¿Este aparato usa la cara (Face ID) o la huella (Touch ID)? Solo para nombrarlo bien.
    static var conCara: Bool { biometria.cara }
    /// Cómo está Face ID (o Touch ID) para Alma ahora: listo, sin activar, sin permiso o bloqueado (R.estado).
    static var estado: R.Estado { biometria.estado }
    private static var biometria: (cara: Bool, estado: R.Estado) {
        let c = LAContext()
        var e: NSError?
        let si = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e)
        return (c.biometryType != .touchID, R.estado(error: si ? nil : (e?.code ?? 0), tiene: c.biometryType != .none))
    }

    /// Guarda (o cambia) la tarjeta después de Face ID. Contesta en el hilo de la pantalla: nil si quedó; si no, la frase.
    func guardarConCara(_ t: TarjetaReglas.Tarjeta, _ fin: @escaping (String?) -> Void) {
        if let no = R.falta(Self.estado, cara: Self.conCara) { fin(no); return }
        let c = LAContext()
        c.localizedFallbackTitle = ""
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: R.motivoGuardar) { ok, _ in
            DispatchQueue.main.async { fin(ok ? self.guardar(t) : R.falta(Self.estado, cara: Self.conCara) ?? R.noGuardoCara) }
        }
    }

    private func guardar(_ t: TarjetaReglas.Tarjeta) -> String? {
        if let no = R.falta(Self.estado, cara: Self.conCara) { return no }
        guard let dueno = Self.cuenta else { return R.noGuardo }
        let r = R.resumen(t, dueno: dueno)
        guard let datos = try? JSONEncoder().encode(t), let corto = try? JSONEncoder().encode(r),
              let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return R.noGuardo }
        borrar()
        var q = Self.base("tarjeta"); q[kSecValueData as String] = datos; q[kSecAttrAccessControl as String] = ac
        var q2 = Self.base("resumen"); q2[kSecValueData as String] = corto; q2[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess, SecItemAdd(q2 as CFDictionary, nil) == errSecSuccess else { borrar(); return R.noGuardo }
        UserDefaults.standard.set(true, forKey: Self.marcaInstalada)
        poner(r)
        return nil
    }

    func borrar() {
        SecItemDelete(Self.base("tarjeta") as CFDictionary)
        SecItemDelete(Self.base("resumen") as CFDictionary)
        UserDefaults.standard.removeObject(forKey: Self.marcaInstalada)
        poner(nil)
    }

    /// La tarjeta, después del toque en «Llenar» (`si` solo lo crea la hoja y aquí se gasta: sirve para una lectura) y de Face ID.
    /// Contesta una sola vez, en el hilo de la pantalla: la tarjeta, o el motivo y cómo quedó Face ID (nil: no se llegó a
    /// preguntar o la tarjeta ya no vale). Pasado el tope, Face ID se cierra solo.
    func leer(_ si: R.SiLlenar, _ fin: @escaping (TarjetaReglas.Tarjeta?, String?, R.Toque?) -> Void) {
        guard let permiso = si.gastar() else { fin(nil, R.noConfirmo, nil); return }
        guard resumen != nil else { fin(nil, R.noHay, nil); return }
        let c = LAContext()
        c.localizedReason = R.motivo(permiso)
        c.localizedFallbackTitle = ""
        c.localizedCancelTitle = "No llenar"
        let salio = Date(), tope = DispatchWorkItem { c.invalidate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + R.topeFaceID, execute: tope)
        DispatchQueue.global(qos: .userInitiated).async {
            var q = Self.base("tarjeta")
            q[kSecUseAuthenticationContext as String] = c; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
            var r: CFTypeRef?
            let s = SecItemCopyMatching(q as CFDictionary, &r)
            let t = s == errSecSuccess ? (r as? Data).flatMap { try? JSONDecoder().decode(TarjetaReglas.Tarjeta.self, from: $0) } : nil
            DispatchQueue.main.async {
                tope.cancel()
                c.invalidate()
                if let t { fin(t, nil, nil); return }
                if s == errSecItemNotFound || s == errSecSuccess { self.borrar(); fin(nil, R.cambioFaceID, nil); return }
                fin(nil, R.noConfirmo, R.toqueFaceID(status: s, seCerro: Date().timeIntervalSince(salio) >= R.topeFaceID))
            }
        }
    }

    /// ¿Está? Sin pedir Face ID: si existe, el llavero contesta «necesita autenticación».
    private static func existe() -> Bool {
        let c = LAContext(); c.interactionNotAllowed = true
        var q = base("tarjeta"); q[kSecUseAuthenticationContext as String] = c; q[kSecReturnData as String] = false
        let s = SecItemCopyMatching(q as CFDictionary, nil)
        return s == errSecSuccess || s == errSecInteractionNotAllowed
    }
    private static func leerResumen() -> R.Resumen? {
        var q = base("resumen"); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return try? JSONDecoder().decode(R.Resumen.self, from: d)
    }
}
