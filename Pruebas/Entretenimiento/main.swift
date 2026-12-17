// Pruebas de los cuadros de Entretenimiento (Alma/EntretenimientoReglas.swift; Juan, 17-dic-2026): qué hace la app con cada
// uno. Las corre el robot en cada PR (testflight.yml, «Probar Entretenimiento»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias E = EntretenimientoReglas

revisa(E.hacer("xbox") == .xbox, "Xbox abre su pantalla")
revisa(E.hacer("moments") == .moments, "Moments abre Clubs")
revisa(E.hacer("NETFLIX") != nil, "no importan las mayúsculas")
revisa(E.hacer("otra") == nil && E.hacer("") == nil, "lo que no es un cuadro, nada")
if case .falta(let t)? = E.hacer("iptv") { revisa(t.contains("IPTV"), "IPTV dice qué falta") } else { revisa(false, "IPTV dice qué falta") }
for s in ["netflix", "disneyplus", "rightnow"] {
    if case .abrir(let app, let siNo)? = E.hacer(s) {
        revisa(app.scheme == "https" && siNo.scheme == "https", s + ": enlaces seguros")
        revisa(!app.absoluteString.contains("@") && app.query == nil, s + ": sin cuenta ni datos en el enlace")
    } else { revisa(false, s + " abre su app") }
}
if case .abrir(_, let siNo)? = E.hacer("netflix") { revisa(siNo.host == "apps.apple.com", "sin la app de Netflix, la App Store") }
if case .abrir(_, let siNo)? = E.hacer("disneyplus") { revisa(siNo.host == "apps.apple.com", "sin la app de Disney+, la App Store") }
revisa(E.Servicio.allCases.count == 6, "son los seis cuadros del pedido")

// El buscador: solo el dominio del servicio, https, sin cuenta ni puerto
revisa(E.busqueda("netflix", "https://www.netflix.com/search?q=Mi%20pel%C3%ADcula") != nil, "buscador: Netflix con su búsqueda abre")
revisa(E.busqueda("disneyplus", "https://www.disneyplus.com/search?q=Mi%20pel%C3%ADcula") != nil, "buscador: Disney+ con su búsqueda abre")
revisa(E.busqueda("rightnow", "https://app.rightnowmedia.org/") != nil, "buscador: RightNow su biblioteca")
revisa(E.busqueda("netflix", "https://www.disneyplus.com/search?q=x") == nil, "buscador: el enlace de otro servicio no")
revisa(E.busqueda("netflix", "http://www.netflix.com/search?q=x") == nil, "buscador: sin https no")
revisa(E.busqueda("netflix", "https://www.netflix.com.otro.io/search?q=x") == nil, "buscador: un dominio parecido no")
revisa(E.busqueda("netflix", "https://alguien@www.netflix.com/") == nil, "buscador: con cuenta en el enlace no")
revisa(E.busqueda("netflix", "https://www.netflix.com:8443/") == nil, "buscador: con puerto no")
revisa(E.busqueda("xbox", "https://www.xbox.com/es-ES/play") == nil && E.busqueda("iptv", "https://x.com") == nil, "buscador: Xbox e IPTV no van por aquí")
revisa(E.busqueda("netflix", "") == nil, "buscador: sin enlace, lo del cuadro")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Entretenimiento: todo bien")
