import Foundation

// Health es solo de Juan, también en la app (Alma/Health/SaludCuentaReglas.swift). Cuentas de mentira.
typealias R = SaludCuentaReglas
var fallas = 0
func vale(_ ok: Bool, _ que: String) { if !ok { fallas += 1 }; print((ok ? "✓ " : "✗ ") + que) }
func sesion(_ j: [String: Any]) -> String {
    let b = try! JSONSerialization.data(withJSONObject: j).base64EncodedString()
    return b.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") + ".firma"
}
func de(_ correo: String, _ apps: [String: Any]) -> String { sesion(["p": ["email": correo, "nombre": "Ñandú ¿?", "apps": apps]]) }
let juan = de("Uno@Ejemplo.com", ["hub": "admin_principal", "epi": "supervisor"])

vale(R.quien(sesion: juan) == "uno@ejemplo.com", "el principal con sesión entra")
vale(R.quien(sesion: sesion(["e": "uno@ejemplo.com", "apps": ["hub": "admin_principal"]])) == "uno@ejemplo.com", "también con la forma de antes")
for rol in ["admin_secundario", "admin", "socio", "supervisor", "contador", "no_admin_principal", "ADMIN_PRINCIPAL ", ""] {
    vale(R.quien(sesion: de("dos@ejemplo.com", ["hub": rol])) == nil, "con el rol «\(rol)» no")
}
vale(R.quien(sesion: de("dos@ejemplo.com", ["hub": ["admin_principal"]])) == nil && R.quien(sesion: de("dos@ejemplo.com", ["admin_principal": "socio"])) == nil, "el rol es el valor, no el nombre ni una lista")
vale(R.quien(sesion: sesion(["p": ["email": "dos@ejemplo.com", "nombre": "admin_principal"]])) == nil, "sin permisos no")
vale(R.quien(sesion: de("", ["hub": "admin_principal"])) == nil, "sin correo no")
vale(R.quien(sesion: juan, cerrada: true) == nil, "con la sesión cerrada no, aunque siga guardada")
let sinFirma = String(juan.dropLast(6))
vale([nil, "", ".", "...", "no es una sesión.x", sinFirma, sinFirma + "."].allSatisfy { R.quien(sesion: $0) == nil }, "sin sesión, rota o sin firma no")
vale(R.sigue("uno@ejemplo.com", "uno@ejemplo.com"), "la misma sesión, mandada otra vez, no cierra nada")
vale(!R.sigue("uno@ejemplo.com", nil) && !R.sigue("uno@ejemplo.com", "otro@ejemplo.com") && !R.sigue(nil, nil), "si la cuenta cambia, sale o pierde el rol, se cierra")
print(fallas == 0 ? "Cuenta de Health: todo bien" : "Cuenta de Health: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
