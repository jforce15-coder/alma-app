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
          "https://sitio.example/buscar?q=%C2%BFcu%C3%A1nto%20cuesta%20el%20bus%20al%20aeropuerto%3F",
          "https://sitio.example/a?booking=555-123-4567&monto=1.234.567&zip=01014-1234&anios=2025-2026&mobile=1&email=true&c=100%25", "https://sitio.example/@hola/nota", "/ayuda/pagos?page=2", "about:blank", ""] { es(u, u, "igual: " + String(u.prefix(70))) }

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

// Relativas
es("/checkout?token=ab12&x=1", "/checkout?token=X&x=1", "una relativa")
es("checkout?token=ab12", "checkout?token=X", "una relativa sin barra")
es("/reset/ab12cd", "/reset/X", "una relativa con lo suyo en la ruta")

// Envueltas varias veces, y lo que aparece al abrirlas
func envuelta(_ t: String, _ n: Int) -> String { (0..<n).reduce(t) { s, _ in s.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! } }
for n in 1...6 {
    let r = l("https://sitio.example/a?z=" + envuelta("https://otro.example/b?token=ab12&q=sol", n))
    revisa(!r.contains("ab12") && r.contains("z="), "envuelta \(n) veces")
    revisa(!l("https://sitio.example/a?" + envuelta("t", n).replacingOccurrences(of: "t", with: "%74") + "oken=ab12").contains("ab12"), "el nombre envuelto \(n) veces")
}
es("https://sitio.example/a?z=" + envuelta("sol?", 9), "https://sitio.example/a?z=X", "demasiadas vueltas: no se adivina")
es("https://sitio.example/a?z=" + envuelta("sol?", 3), "https://sitio.example/a?z=" + envuelta("sol?", 3), "unas pocas vueltas de algo normal se quedan")
for (u, que) in [("https://sitio.example/a?z=x%26token%3Dab12", "un & escondido"), ("https://sitio.example/a?z=token%3Dab12", "un = escondido"), ("https://sitio.example/a?token%3Dab12", "sin nombre"),
                 ("https://sitio.example/a?z=1;token=ab12", "con punto y coma"), ("https://sitio.example/a?z=%7B%22token%22%3A%22ab12%22%7D", "un objeto"), ("https://sitio.example/a?z=%zz%26token%3Dab12", "un % mal escrito"),
                 ("https://sitio.example/ir/https://ana:ab12@otro.example/b", "una dirección en la ruta, con usuario"), ("https://sitio.example/ir/https://ana:ab12@local/b", "igual, sin punto en el sitio"), ("https://sitio.example/ir/https:/otro.example/reset/ab12", "con una sola barra"),
                 ("https://sitio.example/ir/https%3A%2F%2Fotro.example%2Fb%3Ftoken%3Dab12", "una dirección envuelta en la ruta"), ("https://sitio.example/ir/x%3Ftoken%3Dab12", "un ? envuelto en la ruta"), ("https://sitio.example/v%3Bjsessionid%3Dab12", "un ; envuelto en la ruta")] {
    let r = l(u); revisa(!r.contains("ab12") && r.hasPrefix("https://sitio.example/"), que + ": " + r)
}

// Correo y teléfono
for v in ["email=nadie", "correo=nadie%40ejemplo.test", "z=nadie%40ejemplo.test", "z=nadie%2540ejemplo.test", "phone=600111222", "contactPhone=600111222", "tel=5550-1234", "z=%2B34600111222", "z=+34600111222", "z=600-111-222", "z=5550%201234"] {
    let n = String(v.prefix { $0 != "=" }); es("https://sitio.example/a?q=sol&" + v, "https://sitio.example/a?q=sol&" + n + "=X", "tapado: " + v)
}
es("https://sitio.example/baja/nadie%40ejemplo.test/ok", "https://sitio.example/baja/X/ok", "un correo en la ruta")
es("mailto:nadie@ejemplo.test", "mailto:X", "un correo como enlace"); es("tel:+34600111222", "tel:X", "un teléfono como enlace")

// «\\» antes de @
for u in ["https://bueno.example\\@otro.example/a", "https://otro.example\\a@bueno.example/", "https://bueno.example/\\@otro.example"] {
    es(u, "https://X", "no se sabe a dónde va"); revisa(Libreta().completa(u) == nil, "y no se abre")
    let b = Libreta(); revisa(b.completa(b.limpia(u)) == nil, "ni con su marca")
}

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
revisa(lib.texto("Abrir «Pagar» (/checkout?token=ab12&x=1)") == "Abrir «Pagar» (/checkout?token=\(R.prefijo)0&x=1)" && lib.completa("/checkout?token=\(R.prefijo)0&x=1") == nil, "una relativa en un texto, que no se abre suelta")
revisa(!lib.texto("mira https://sitio.example/v/q7Zk2LmP…").contains("q7Zk") && !lib.texto("/checkout/ir?z=q7Zk2L…").contains("q7Zk"), "una que llegó cortada no deja medio valor")
revisa(lib.texto("el 24/12/2026, 50/50 y/o 3/4 km/h") == "el 24/12/2026, 50/50 y/o 3/4 km/h", "una fecha o una barra no es una dirección")
let o = lib.salida(["ok": true, "n": 3, "url": u1, "enlaces": [["texto": "", "url": u2], ["url": "https://sitio.example/"]], "l": [u1, "hola"]]) as? [String: Any] ?? [:]
let j = String(data: try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]), encoding: .utf8)!
revisa(!j.contains("=uno") && !j.contains("=dos") && j.contains("\"ok\":true") && j.contains("\"n\":3") && j.contains("hola"), "en listas y objetos, y lo demás igual")
for i in 0..<(Libreta.tope + 5) { _ = lib.limpia("https://sitio.example/a?token=t\(i)") }
revisa(lib.completa(c1) == nil && lib.completa(lib.limpia("https://sitio.example/a?token=t9")) == "https://sitio.example/a?token=t9", "solo recuerda las últimas")

// Una llave en lo que sale (LlavesReglas): tapada, esté donde esté. Inventada y por partes.
let inventada = "sk-" + "proj-Q7rT2mXz9LpW4vNc8KdY1sHb"
let sale = Direcciones.salida(["texto": "Tu llave: \(inventada)", "elementos": ["1 · \(inventada)", "2 · Copiar"], "fila": ["nota": inventada], "n": 3])
let js = String(data: try! JSONSerialization.data(withJSONObject: sale), encoding: .utf8)!
revisa(!js.contains("Q7rT2mXz") && js.contains("llave tapada") && js.contains("2 · Copiar") && (sale["n"] as? Int) == 3, "una llave en lo que sale va tapada; lo demás, igual")
revisa(!Direcciones.texto("Aviso: \(inventada)").contains("Q7rT2mXz") && Direcciones.texto("Pedido 112-4839201-5537264") == "Pedido 112-4839201-5537264", "en un texto suelto también")

print(fallos == 0 ? "OK: direcciones" : "FALLARON \(fallos)"); exit(fallos == 0 ? 0 : 1)
