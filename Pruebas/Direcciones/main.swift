// Prueba de lógica de las direcciones más limpias para los agentes (Alma/DireccionReglas.swift). Sin iOS ni red; todo inventado.
import Foundation
typealias R = DireccionReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }
func l(_ u: String) -> String { R.limpia(u, marca: "X") }
func es(_ u: String, _ e: String, _ que: String) { let r = l(u); revisa(r == e, que + (r == e ? "" : ": \(r)")) }
let azar = "q7Zk2LmP9xRt4VbN8sWd3Hf6"

// Lo normal se queda igual
for u in ["https://sitio.example/", "https://sitio.example/buscar?q=apartamento+zona+14&entrada=2026-12-24&salida=2026-12-28&huespedes=2",
          "https://sitio.example/pedidos/123456?orderId=111-1234567-1234567&page=3", "https://sitio.example/rooms/1234567890123456789?adults=2#fotos",
          "https://sitio.example/articulo/como-recuperar-fotos-borradas-en-el-telefono-sin-computadora", "https://sitio.example/login/ayuda", "https://sitio.example/es/set-password/",
          "https://sitio.example/mapa?lat=14.5999&lng=-90.5133&zoom=12", "https://sitio.example/tienda?postal_code=01014&country_code=GT&keyword=silla", "https://sitio.example/#/reservas/88?mes=12",
          "https://sitio.example/buscar?q=%C2%BFcu%C3%A1nto%20cuesta%20el%20bus%20al%20aeropuerto%3F", "about:blank", "", "mailto:hola@sitio.example"] { es(u, u, "igual: " + String(u.prefix(70))) }

// Usuario, parámetros, fragmento y ruta
es("https://ana:abc@sitio.example:8443/x?a=1", "https://sitio.example:8443/x?a=1", "sin usuario ni clave")
for n in ["token", "access_token", "accessToken", "id-token", "code", "key", "api_key", "apikey", "auth", "session", "sessionid", "sid", "sig", "signature", "X-Amz-Signature", "password", "pwd", "jwt", "otp", "verification_code", "client_secret", "c%6Fde"] {
    es("https://sitio.example/a?q=sol&\(n)=ab12&page=2", "https://sitio.example/a?q=sol&\(n)=X&page=2", "por su nombre: " + n)
}
es("https://sitio.example/a?z=\(azar)&q=sol", "https://sitio.example/a?z=X&q=sol", "por su valor al azar")
es("https://sitio.example/a?z=eyJhbGciOiJub25l.eyJhIjoxfQ.x", "https://sitio.example/a?z=X", "por su forma conocida")
es("https://sitio.example/a#access_token=ab12&state=3", "https://sitio.example/a#access_token=X&state=3", "en el fragmento")
es("https://sitio.example/#/entrar?token=ab12&x=1", "https://sitio.example/#/entrar?token=X&x=1", "en la ruta del fragmento")
es("https://sitio.example/reset/\(azar)", "https://sitio.example/reset/X", "en la ruta, al azar")
es("https://sitio.example/reset-password/ab12cd?lang=es", "https://sitio.example/reset-password/X?lang=es", "en la ruta, tras restablecer")
es("https://sitio.example/login/Ab12Cd34/ok", "https://sitio.example/login/X/ok", "en la ruta, tras entrar")
es("https://sitio.example/v;jsessionid=ab12?q=1", "https://sitio.example/v;jsessionid=X?q=1", "en la ruta, con punto y coma")
let adentro = l("https://sitio.example/ir?volver=https%3A%2F%2Fana%3Aabc%40otro.example%2Fa%3Ftoken%3Dab12%26q%3Dsol")
revisa(!adentro.contains("ab12") && !adentro.contains("abc") && adentro.removingPercentEncoding == "https://sitio.example/ir?volver=https://otro.example/a?token=X&q=sol", "una dirección dentro de otra")

// Ida y vuelta en el aparato
let lib = Libreta()
let u1 = "https://sitio.example/entrar?token=uno", u2 = "https://sitio.example/entrar?token=dos"
let c1 = lib.limpia(u1), c2 = lib.limpia(u2)
revisa(c1 != c2 && !c1.contains("uno") && c1 == lib.limpia(u1), "dos enlaces parecidos no se confunden, y cada uno es siempre el mismo")
revisa(lib.completa(c1) == u1 && lib.completa(c2) == u2, "de la limpia se vuelve a la completa")
revisa(lib.completa(String(c1.dropFirst(8))) == u1, "también sin https://")
revisa(lib.limpia(c1) == c1, "una ya limpia no cambia")
revisa(lib.completa(c1.replacingOccurrences(of: "sitio.example", with: "otro.example")) == nil, "la marca en otro sitio no vale")
revisa(lib.completa("https://otro.example/?x=" + R.prefijo + "1") == nil && lib.completa(R.prefijo + "1") == nil, "ni suelta")
revisa(lib.completa("https://sitio.example/a?q=1") == "https://sitio.example/a?q=1" && lib.completa("restaurantes cerca") == "restaurantes cerca", "lo que no tiene marca pasa igual")
let texto = lib.texto("Entra aquí: \(u1). O en sitio.example/reset/\(azar), y mira https://sitio.example/ayuda (gratis).")
revisa(texto == "Entra aquí: \(c1). O en sitio.example/reset/\(R.prefijo)3, y mira https://sitio.example/ayuda (gratis).", "dentro de un texto, sin tocar la frase: " + texto)
let o = lib.salida(["ok": true, "n": 3, "url": u1, "enlaces": [["texto": "", "url": u2], ["url": "https://sitio.example/"]], "l": [u1, "hola"]]) as? [String: Any] ?? [:]
let j = String(data: try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]), encoding: .utf8)!
revisa(!j.contains("=uno") && !j.contains("=dos") && j.contains("\"ok\":true") && j.contains("\"n\":3") && j.contains("hola"), "en listas y objetos, y lo demás igual")
for i in 0..<(Libreta.tope + 5) { _ = lib.limpia("https://sitio.example/a?token=t\(i)") }
revisa(lib.completa(c1) == nil && lib.completa(lib.limpia("https://sitio.example/a?token=t9")) == "https://sitio.example/a?token=t9", "solo recuerda las últimas")

print(fallos == 0 ? "OK: direcciones" : "FALLARON \(fallos)"); exit(fallos == 0 ? 0 : 1)
