// Pruebas de Find by ALMA, la app aparte del navegador (FindByAlma/FindReglas.swift; Juan, 20-dic-2026: «A · Funcionalidad
// primero»).
//   swiftc Alma/NavegadorReglas.swift Alma/PestanasReglas.swift Alma/SitioSeguroReglas.swift FindByAlma/FindReglas.swift Pruebas/Find/main.swift -o /tmp/find && /tmp/find
// Las corre el robot en cada PR (testflight.yml, «Probar Find by ALMA»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = FindReglas

// MARK: - La barra

revisa(F.destino("https://ejemplo.com/a?b=1")?.absoluteString == "https://ejemplo.com/a?b=1", "una dirección completa va tal cual")
revisa(F.destino("ejemplo.com")?.absoluteString == "https://ejemplo.com", "sin https:// se le pone")
revisa(F.destino("  sat.gob.gt  ")?.absoluteString == "https://sat.gob.gt", "los espacios de las orillas no cuentan")
revisa(F.destino("clima en antigua")?.absoluteString.hasPrefix(F.buscador + "?q=clima") == true, "con espacios es una búsqueda")
revisa(F.destino("hola")?.absoluteString.hasPrefix(F.buscador + "?q=hola") == true, "una palabra sola es una búsqueda")
revisa(F.destino("") == nil && F.destino("   ") == nil, "vacío no abre nada")
revisa(F.destino(".com")?.host == "www.google.com", "un punto suelto no es una dirección")
revisa(F.esBusqueda("pasaporte guatemala"), "una búsqueda cuenta como búsqueda")
revisa(!F.esBusqueda("ejemplo.com") && !F.esBusqueda("https://ejemplo.com"), "una dirección no cuenta como búsqueda")
revisa(F.enBarra("https://www.ejemplo.com/a/b") == "ejemplo.com", "la barra quieta muestra el sitio sin www")

// MARK: - Un enlace que llega (navegador por defecto)

revisa(F.entrante(URL(string: "https://ejemplo.com/x")!)?.absoluteString == "https://ejemplo.com/x", "un enlace web va directo a su dirección, sin cambiarla")
revisa(F.entrante(URL(string: "https://hub.spacioam.com/alma/")!)?.absoluteString == "https://hub.spacioam.com/alma/", "una página de Spacio AM también abre aquí (no hay pestaña de Alma)")
revisa(F.entrante(URL(string: "javascript:alert(1)")!) == nil, "javascript: no entra")
revisa(F.entrante(URL(string: "file:///etc/hosts")!) == nil, "file: no entra")
revisa(F.entrante(URL(string: "alma://abrir")!) == nil, "alma:// no es de Find")

// MARK: - Pestañas (todas de navegar)

revisa(F.tope == NavegadorReglas.pestanasTope, "caben las mismas que en el Navegador de Alma")
revisa(F.vecina(actual: 0, cuantas: 2, dx: -40) == .ir(1), "dedo a la izquierda: la de la derecha")
revisa(F.vecina(actual: 0, cuantas: 2, dx: 40) == .quedarse, "antes de la primera no hay nada")
revisa(F.vecina(actual: 0, cuantas: 1, dx: -40) == .nueva, "con una sola, deslizar abre otra")
revisa(F.vecina(actual: F.tope - 1, cuantas: F.tope, dx: -40) == .quedarse, "con el tope lleno no se abre otra")
revisa(F.vecina(actual: F.tope - 2, cuantas: F.tope - 1, dx: -40) == .nueva, "con una menos que el tope, sí")
revisa(F.alSoltar(actual: 0, cuantas: 3, dx: -150, velocidad: 0, ancho: 390) == .ir(1), "un tercio del ancho cambia")
revisa(F.alSoltar(actual: 0, cuantas: 3, dx: -60, velocidad: -100, ancho: 390) == .quedarse, "poco y lento se queda")

revisa(F.alCerrar(0, cuantas: 3) == 0, "al cerrar la primera, la de la derecha queda en su lugar")
revisa(F.alCerrar(2, cuantas: 3) == 1, "al cerrar la última, la de la izquierda")
revisa(F.alCerrar(1, cuantas: 3) == 1, "al cerrar una del medio, la de la derecha")
revisa(F.alCerrar(0, cuantas: 1) == nil, "al cerrar la única, se abre una en blanco")
revisa(F.alCerrar(5, cuantas: 3) == nil, "un índice que no existe no rompe")
revisa(F.cierraDeslizando(indice: 0, dx: -200, velocidad: 0, ancho: 160), "la primera también se cierra deslizando")
revisa(!F.cierraDeslizando(indice: 0, dx: -20, velocidad: 0, ancho: 160), "un toquecito no la cierra")
revisa(!F.cierraDeslizando(indice: 1, dx: 200, velocidad: 0, ancho: 160), "hacia la derecha no se cierra")

let muchas = (0..<12).map { "https://s\($0).com/" } + ["javascript:x", "about:blank", "alma://abrir"]
revisa(F.paraGuardar(muchas).count == F.tope, "se guardan como mucho las que caben")
revisa(F.paraGuardar(["about:blank", "https://a.com/", "file:///x"]) == ["https://a.com/"], "solo se guardan páginas web de verdad")

revisa(F.paraGuardar(["https://a.com/entrar?code=123#t"]) == ["https://a.com/entrar"], "lo que va después del ? o del # no se guarda")

// MARK: - Lo que la página lanza

revisa(F.principalPermitido(URL(string: "https://a.com/")!) && F.principalPermitido(URL(string: "http://a.com/")!), "http y https sí")
revisa(F.principalPermitido(URL(string: "about:blank")!), "la página en blanco sí")
revisa(!F.principalPermitido(URL(string: "data:text/html,<b>hola</b>")!), "una data: no llena la pestaña (saltaría el aviso)")
revisa(!F.principalPermitido(URL(string: "blob:https://a.com/1")!) && !F.principalPermitido(URL(string: "file:///x")!), "blob: y file: tampoco")
revisa(!F.principalPermitido(URL(string: "javascript:alert(1)")!) && !F.principalPermitido(URL(string: "about:srcdoc")!), "javascript: y otros about: tampoco")
revisa(F.abreApp(esquema: "tel", tocado: true) && F.abreApp(esquema: "whatsapp", tocado: true), "tocado, abre la app del teléfono")
revisa(!F.abreApp(esquema: "whatsapp", tocado: false) && !F.abreApp(esquema: "sms", tocado: false), "sin tocar, una página no abre WhatsApp ni Mensajes")
revisa(!F.abreApp(esquema: "https", tocado: true), "lo web nunca sale a otra app")

// MARK: - Los 4 números

var m = F.Medidas()
m = F.abrio(m, hoy: "2026-12-20")
m = F.abrio(m, hoy: "2026-12-20")
revisa(m.dias == ["2026-12-20"], "abrir dos veces el mismo día cuenta un día")
m = F.busco(m, hoy: "2026-12-21")
m = F.busco(m, hoy: "2026-12-21")
m = F.busco(m, hoy: "2026-12-21")
revisa(m.dias == ["2026-12-20", "2026-12-21"], "buscar cuenta también el día")
revisa(m.busquedas["2026-12-21"] == 3, "las búsquedas se cuentan por día")
revisa(abs(F.busquedasPorDia(m, hoy: "2026-12-21") - 1.5) < 0.0001, "búsquedas por día: 3 en 2 días usados = 1,5")
revisa(F.activoEnElMes(m, hoy: "2027-01-15"), "usado hace menos de 30 días: activo este mes")
revisa(!F.activoEnElMes(m, hoy: "2027-01-25"), "más de 30 días sin usarlo: no cuenta como activo")
let recortada = F.abrio(m, hoy: "2027-02-01")
revisa(recortada.dias == ["2027-02-01"] && recortada.busquedas.isEmpty, "se guarda solo lo de los últimos 31 días")
revisa(F.busquedasPorDia(F.Medidas(), hoy: "2026-12-21") == 0, "sin días usados, 0 búsquedas por día")
revisa(m.porDefecto == nil && m.tareasLos4 == 0, "sin datos de iOS, «por defecto» queda sin saber; Los 4 aún no trabajan aquí")
var gmt = TimeZone(identifier: "America/Guatemala")!
revisa(F.dia(Date(timeIntervalSince1970: 1_798_005_600), zona: gmt) == "2026-12-23", "el día es el de la zona del teléfono")
gmt = TimeZone(identifier: "UTC")!
revisa(F.dia(Date(timeIntervalSince1970: 1_798_005_600), zona: gmt) == "2026-12-23", "y en UTC también (misma fecha a esa hora)")
let datos = try! JSONEncoder().encode(m)
revisa((try? JSONDecoder().decode(F.Medidas.self, from: datos)) == m, "las medidas se guardan y se leen iguales")
let texto = String(data: datos, encoding: .utf8) ?? ""
revisa(!texto.contains("http") && !texto.contains("q="), "las medidas no guardan direcciones ni lo buscado")

print(fallos == 0 ? "Find by ALMA: todo bien" : "Find by ALMA: \(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
