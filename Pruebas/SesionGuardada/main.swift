// Pruebas del login una vez en las pestañas de agente (Alma/SesionGuardadaReglas.swift; Juan, 13-dic-2026).
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/SesionGuardadaReglas.swift Pruebas/SesionGuardada/main.swift -o /tmp/sesionguardada && /tmp/sesionguardada
// Las corre el robot en cada PR (testflight.yml, «Probar el login una vez»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias G = SesionGuardadaReglas

let ahora = Date(timeIntervalSince1970: 1_800_000_000)
let dia: TimeInterval = 24 * 3600
let sitio = URL(string: "https://www.example.com/login")!

/// Una cookie como la deja el sitio (Set-Cookie), con datos de mentira.
func cookie(_ cabecera: String) -> G.Cookie {
    HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": cabecera], for: sitio).first?.properties ?? [:]
}

// La cookie de sesión del login (sin fecha) se vuelve a guardar con fecha, igual en todo lo demás
do {
    let c = cookie("_sesion=valor-de-prueba; Domain=.example.com; Path=/; Secure; HttpOnly; SameSite=Lax")
    revisa(G.deSesion(c), "una cookie sin Expires ni Max-Age es de sesión")
    let n = G.durable(c, alargadas: [], ahora: ahora)
    revisa(n != nil, "la de sesión se vuelve a guardar")
    revisa((n?[.expires] as? Date) == ahora.addingTimeInterval(30 * dia), "con vencimiento a 30 días")
    let h = n.flatMap { HTTPCookie(properties: $0) }
    revisa(h != nil, "sigue siendo una cookie válida")
    revisa(h?.isSessionOnly == false, "ya no es de sesión: sobrevive a cerrar la app (llaves: \((h?.properties ?? [:]).keys.map { $0.rawValue }.sorted()))")
    revisa(h?.name == "_sesion" && h?.value == "valor-de-prueba", "mismo nombre y valor")
    revisa(h?.domain == ".example.com" && h?.path == "/", "mismo dominio y ruta")
    revisa(h?.isSecure == true && h?.isHTTPOnly == true, "sigue secure y httpOnly")
    revisa(h?.sameSitePolicy == HTTPCookie(properties: c)?.sameSitePolicy, "sigue con su SameSite")
}

// Una de sesión de versión 1 (Discard) tampoco se queda de sesión
do {
    var c = cookie("v1=x; Path=/cuenta")
    c[.version] = "1"; c[.discard] = "TRUE"
    let h = G.durable(c, alargadas: [], ahora: ahora).flatMap { HTTPCookie(properties: $0) }
    revisa(h?.isSessionOnly == false && h?.path == "/cuenta" && h?.domain == "www.example.com", "versión 1: guardada con fecha, con su ruta y su dominio de host")
}

// Las que traen la fecha del sitio no se tocan
do {
    let c = cookie("pref=es; Domain=.example.com; Path=/; Max-Age=3600")
    revisa(!G.deSesion(c) && G.durable(c, alargadas: [], ahora: ahora) == nil, "con Max-Age del sitio: no se toca")
    var e = cookie("x=1; Path=/"); e[.expires] = ahora.addingTimeInterval(3 * dia)
    revisa(G.durable(e, alargadas: [], ahora: ahora) == nil, "con fecha del sitio (aunque venza pronto) y no alargada por la app: no se toca")
}

// Una que la app alargó se renueva mientras la app se use
do {
    var c = cookie("_sesion=v; Domain=.example.com; Path=/; Secure")
    c[.expires] = ahora.addingTimeInterval(5 * dia)
    let k: Set<String> = [G.clave(c)]
    revisa(k == [".example.com|/|_sesion"], "la clave es dominio, ruta y nombre (nunca el valor)")
    revisa((G.durable(c, alargadas: k, ahora: ahora)?[.expires] as? Date) == ahora.addingTimeInterval(30 * dia), "alargada y le quedan 5 días: se renueva a 30")
    c[.expires] = ahora.addingTimeInterval(20 * dia)
    revisa(G.durable(c, alargadas: k, ahora: ahora) == nil, "alargada y le quedan 20 días: todavía no")
    c[.expires] = ahora.addingTimeInterval(-dia)
    revisa(G.durable(c, alargadas: k, ahora: ahora) == nil, "ya vencida (el sitio la borró): no vuelve")
}

// Cookies incompletas: no se tocan
do {
    revisa(G.durable([.name: "a", .value: "b"], alargadas: [], ahora: ahora) == nil, "sin dominio: no")
    revisa(G.durable([.name: "", .value: "b", .domain: "example.com"], alargadas: [], ahora: ahora) == nil, "sin nombre: no")
}

// Lo que se recuerda de las alargadas
do {
    revisa(G.quedan(["a|/|x", "b|/|y"], presentes: ["a|/|x", "c|/|z"]) == ["a|/|x"], "se olvidan las que ya no están en el almacén")
    let muchas = Set((0..<3000).map { "d\($0)|/|n" })
    revisa(G.quedan(muchas, presentes: muchas).count == G.recordarMax, "tiene tope")
}

print(fallos == 0 ? "OK: login una vez" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
