import Foundation
import Security

/// Las notas que esperan entre «Compartir» y la app (CompartirReglas), en el llavero compartido. Solo en este aparato (no va a
/// iCloud ni a una copia en otro). Cada una se borra cuando la página del inicio contesta que ya la guardó.
/// Lo compilan la app (Puente) y la extensión (CompartirAlma).
enum CompartirLlavero {
    private static func base() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: CompartirReglas.servicioLlavero,
         kSecAttrAccessGroup as String: CompartirReglas.grupoLlavero]
    }

    static func guardar(_ texto: String) -> Bool {
        var q = base()
        q[kSecAttrAccount as String] = CompartirReglas.nuevoId()
        q[kSecValueData as String] = Data(texto.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func pendientes() -> [String] {
        var q = base()
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let l = r as? [[String: Any]] else { return [] }
        return l.compactMap { $0[kSecAttrAccount as String] as? String }.filter(CompartirReglas.esId)
    }

    static func leer(_ id: String) -> String? {
        var q = base()
        q[kSecAttrAccount as String] = id
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func borrar(_ id: String) {
        var q = base()
        q[kSecAttrAccount as String] = id
        SecItemDelete(q as CFDictionary)
    }
}
