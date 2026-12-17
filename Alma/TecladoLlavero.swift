import Foundation
import Security

/// El llavero compartido entre la app y el Teclado de Alma (keychain-access-groups de los dos en project.yml; el grupo en
/// TecladoAlmaReglas.grupoLlavero). Aquí viven solo tres cosas: la dirección del Hub, la Ficha del teclado (con su
/// vencimiento) y la medida (números). Nunca un texto escrito ni la sesión del Hub. Solo en este aparato
/// (AfterFirstUnlockThisDeviceOnly: no va a iCloud ni a una copia en otro iPad).
/// Lo compilan la app (TecladoFicha.swift) y la extensión (TecladoAlma).
enum TecladoLlavero {
    private static func base(_ clave: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: TecladoAlmaReglas.servicioLlavero,
         kSecAttrAccount as String: clave,
         kSecAttrAccessGroup as String: TecladoAlmaReglas.grupoLlavero]
    }

    @discardableResult
    static func guardar(_ clave: String, _ valor: String) -> Bool {
        let q = base(clave)
        let datos = Data(valor.utf8)
        let cambio: [String: Any] = [kSecValueData as String: datos]
        if SecItemUpdate(q as CFDictionary, cambio as CFDictionary) == errSecSuccess { return true }
        var nuevo = q
        nuevo[kSecValueData as String] = datos
        nuevo[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(nuevo as CFDictionary, nil) == errSecSuccess
    }

    static func leer(_ clave: String) -> String? {
        var q = base(clave)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func borrar(_ clave: String) { SecItemDelete(base(clave) as CFDictionary) }

    static func medida() -> TecladoAlmaReglas.Medida {
        guard let s = leer("medida"), let m = try? JSONDecoder().decode(TecladoAlmaReglas.Medida.self, from: Data(s.utf8)) else { return TecladoAlmaReglas.Medida() }
        return m
    }

    static func guardarMedida(_ m: TecladoAlmaReglas.Medida) {
        guard let d = try? JSONEncoder().encode(m), let s = String(data: d, encoding: .utf8) else { return }
        guardar("medida", s)
    }
}
