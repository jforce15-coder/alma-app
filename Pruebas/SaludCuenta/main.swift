import Foundation

// Health es solo de Juan, también en la app (Alma/Health/SaludCuentaReglas.swift). Cuentas de mentira.
typealias R = SaludCuentaReglas
var fallas = 0
func vale(_ ok: Bool, _ que: String) { if !ok { fallas += 1 }; print((ok ? "✓ " : "✗ ") + que) }
func sesion(_ j: [String: Any]) -> String {
    let b = try! JSONSerialization.data(withJSONObject: j).base64EncodedString()
    return b.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") + ".firma"
}
let ahora = Date(timeIntervalSince1970: 1_800_000_000), ms = 1_800_000_000_000
func de(_ correo: String, _ apps: [String: Any], exp: Any? = ms + 60_000) -> String {
    var j: [String: Any] = ["p": ["email": correo, "nombre": "Ñandú ¿?", "apps": apps]]
    j["exp"] = exp
    return sesion(j)
}
let juan = de("Uno@Ejemplo.com", ["hub": "admin_principal", "epi": "supervisor"])

vale(R.quien(sesion: juan, ahora: ahora) == "uno@ejemplo.com", "el principal con sesión entra")
vale(R.quien(sesion: sesion(["e": "uno@ejemplo.com", "apps": ["hub": "admin_principal"], "exp": ms + 1]), ahora: ahora) == "uno@ejemplo.com", "también con la forma de antes")
for rol in ["admin_secundario", "admin", "socio", "supervisor", "contador", "no_admin_principal", "ADMIN_PRINCIPAL ", ""] {
    vale(R.quien(sesion: de("dos@ejemplo.com", ["hub": rol]), ahora: ahora) == nil, "con el rol «\(rol)» no")
}
vale(R.quien(sesion: de("dos@ejemplo.com", ["hub": ["admin_principal"]]), ahora: ahora) == nil && R.quien(sesion: de("dos@ejemplo.com", ["admin_principal": "socio"]), ahora: ahora) == nil, "el rol es el valor, no el nombre ni una lista")
vale(R.quien(sesion: sesion(["p": ["email": "dos@ejemplo.com", "nombre": "admin_principal"], "exp": ms + 1]), ahora: ahora) == nil, "sin permisos no")
vale(R.quien(sesion: de("", ["hub": "admin_principal"]), ahora: ahora) == nil, "sin correo no")
vale(R.quien(sesion: juan, cerrada: true, ahora: ahora) == nil, "con la sesión cerrada no, aunque siga guardada")
let sinFirma = String(juan.dropLast(6))
vale([nil, "", ".", "...", "no es una sesión.x", sinFirma, sinFirma + "."].allSatisfy { R.quien(sesion: $0, ahora: ahora) == nil }, "sin sesión, rota o sin firma no")
let rolJuan = ["hub": "admin_principal"]
vale(R.quien(sesion: de("uno@ejemplo.com", rolJuan, exp: ms + 1), ahora: ahora) != nil, "hasta el último milisegundo vale")
vale([ms, ms - 1, 0, -1].allSatisfy { R.quien(sesion: de("uno@ejemplo.com", rolJuan, exp: $0), ahora: ahora) == nil }, "con la sesión vencida no, aunque siga guardada")
vale([nil, "\(ms + 60_000)", "nunca", [ms + 60_000]].allSatisfy { (e: Any?) in R.quien(sesion: de("uno@ejemplo.com", rolJuan, exp: e), ahora: ahora) == nil }, "sin fecha, o con una que no es un número, tampoco")
vale(R.sigue("uno@ejemplo.com", "uno@ejemplo.com"), "la misma sesión, mandada otra vez, no cierra nada")
vale(!R.sigue("uno@ejemplo.com", nil) && !R.sigue("uno@ejemplo.com", "otro@ejemplo.com") && !R.sigue(nil, nil), "si la cuenta cambia, sale o pierde el rol, se cierra")
print(fallas == 0 ? "Cuenta de Health: todo bien" : "Cuenta de Health: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
