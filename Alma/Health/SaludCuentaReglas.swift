import Foundation

/// Health es solo de Juan, también en la app. Una sola regla para todas las entradas (el menú del inicio, Ajustes › Health, un
/// archivo «.almafigura», las lecturas del anillo y lo que pide la página de Health): la cuenta sale de la sesión firmada que la app ya guarda. Sin una
/// sesión, con una cerrada o vencida, o con otro rol, Health no abre ni contesta. Solo Foundation (Pruebas/SaludCuenta).
enum SaludCuentaReglas {
    static let rol = "admin_principal"

    /// El correo del administrador principal con sesión, o nil. `cerrada`: es la sesión con la que ya salió de Alma. La fecha en que vence
    /// (`exp`, en milisegundos) la firma el login en todas; sin ella, o ya pasada, no vale, igual que en el Hub.
    static func quien(sesion: String?, cerrada: Bool = false, ahora: Date = Date()) -> String? {
        guard !cerrada, let s = sesion, let i = s.lastIndex(of: "."), s.index(after: i) < s.endIndex else { return nil }
        var b = String(s[..<i]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        guard let vence = j["exp"] as? Double, vence > ahora.timeIntervalSince1970 * 1000 else { return nil }
        let p = j["p"] as? [String: Any] ?? [:]
        let apps = p["apps"] as? [String: Any] ?? j["apps"] as? [String: Any] ?? [:]
        guard apps.values.contains(where: { $0 as? String == rol }) else { return nil }
        let correo = (p["email"] as? String ?? j["e"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return correo.isEmpty ? nil : correo
    }
    /// Lo que está abierto sigue solo si es la misma persona que lo abrió.
    static func sigue(_ antes: String?, _ ahora: String?) -> Bool { ahora != nil && antes == ahora }
}
