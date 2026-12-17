// Pruebas de Jam Studio como App aparte (JamStudio/JamReglas.swift, Juan 16-dic-2026; Hub: Decisión 065).
//   swiftc JamStudio/JamReglas.swift Pruebas/Jam/main.swift -o /tmp/jam && /tmp/jam
// Las corre el robot en cada PR (testflight.yml, «Probar Jam Studio»). En la Mac, además, WebKit de verdad lee la lista.
import Foundation
#if canImport(WebKit)
import WebKit
#endif

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func es(_ s: String) -> Bool { JamReglas.esJam(URL(string: s)!) }
func pasa(_ s: String, principal: Bool = true) -> Bool { JamReglas.navegacion(URL(string: s), principal: principal) == .sigue }
let jam = "https://hub.spacioam.com/alma/musica-estudio.html"

// MARK: - La única dirección

revisa(JamReglas.pagina.absoluteString == jam, "la Cáscara abre la página de Jam Studio del Hub")
revisa(es(jam), "esa página es Jam Studio")
revisa(es("https://HUB.spacioam.com:443/alma/musica-estudio.html"), "dominio en mayúsculas y puerto 443")
revisa(es(jam + "#favoritos"), "con ancla, sigue siendo la página")
revisa(!es("http://hub.spacioam.com/alma/musica-estudio.html"), "sin https: no")
revisa(!es("https://evil.com/alma/musica-estudio.html"), "otro dominio, nunca")
revisa(!es("https://hub.spacioam.com.evil.com/alma/musica-estudio.html"), "un dominio que empieza igual: no")
revisa(!es("https://hub.spacioam.com@evil.com/alma/musica-estudio.html"), "con usuario (dominio disfrazado): no")
revisa(!es("https://hub.spacioam.com:8443/alma/musica-estudio.html"), "otro puerto: no")
revisa(!es("https://hub.spacioam.com/alma/inicio.html"), "el inicio de Alma: no (la app aparte no es Alma)")
revisa(!es("https://hub.spacioam.com/alma/musica-estudio.html/otra"), "una ruta más larga: no")
revisa(!es("https://hub.spacioam.com/alma/"), "la carpeta de Alma: no")
revisa(!es("https://hub.spacioam.com/sala/"), "la Sala: no")
revisa(!es(jam + "?s=abc"), "con parámetros: no (la dirección no se arma con nada de afuera)")
revisa(!es("https://hub.spacioam.com/alma/%2e%2e/alma/musica-estudio.html"), "una ruta con vueltas: no")

// MARK: - Nada de otras páginas

revisa(pasa(jam), "la página de Jam Studio se queda")
revisa(pasa("about:blank"), "la página vacía sigue (así se suelta el micrófono al cerrar)")
revisa(pasa("about:srcdoc", principal: false), "un marco vacío de la propia página, también")
revisa(!pasa("https://hub.spacioam.com/alma/inicio.html"), "«Volver a Música» (el inicio de Alma) no se abre")
revisa(!pasa("https://hub.spacioam.com/sala/?s=abc"), "la Sala no se abre aquí")
revisa(!pasa("https://www.apple.com/"), "otro sitio no se abre")
revisa(!pasa(jam, principal: false), "ni la propia página dentro de un marco")
revisa(!pasa("https://evil.com/", principal: false), "un marco de otro sitio, tampoco")
revisa(!pasa("blob:https://hub.spacioam.com/1234"), "un archivo (blob:) no reemplaza la página")
revisa(!pasa("data:text/html,hola"), "data: no reemplaza la página")
revisa(!pasa("alma://abrir?u=https%3A%2F%2Fevil.com"), "alma:// no existe en la app aparte")
revisa(!pasa("tel:+50255550100"), "ni llamadas ni otras apps")
revisa(JamReglas.navegacion(nil, principal: true) == .nada, "sin dirección: nada")

// MARK: - El micrófono, solo para Jam Studio

func mic(_ protocolo: String, _ host: String, principal: Bool = true, _ medio: JamReglas.Medio = .microfono) -> Bool {
    JamReglas.concedeMicrofono(protocolo: protocolo, host: host, principal: principal, medio: medio)
}
revisa(mic("https", "hub.spacioam.com"), "el micrófono, para la página de Jam Studio")
revisa(mic("HTTPS", "HUB.spacioam.com"), "sin importar mayúsculas")
revisa(!mic("https", "hub.spacioam.com", .camara), "la cámara, nunca")
revisa(!mic("https", "hub.spacioam.com", .ambos), "cámara y micrófono juntos, tampoco")
revisa(!mic("https", "hub.spacioam.com", principal: false), "un marco de adentro no recibe el micrófono")
revisa(!mic("http", "hub.spacioam.com"), "sin https: no")
revisa(!mic("https", "evil.com"), "otro sitio: no")
revisa(!mic("https", "sub.hub.spacioam.com"), "un subdominio: no")
revisa(!mic("https", ""), "sin dominio: no")

// MARK: - Sus recursos y nada más

let carga = JamReglas.cargaRecurso
revisa(carga(jam), "la página")
revisa(carga("https://hub.spacioam.com/js/sa-pedal.js?v=2026-12-13-pedal-medio"), "el pedal")
revisa(carga("https://hub.spacioam.com/js/sa-microfono.js?v=2026-12-13-esfera"), "el micrófono de las páginas")
revisa(carga("https://hub.spacioam.com/js/estudio-escucha.js?v=2026-12-14-escuchar"), "Escuchar")
revisa(carga("https://hub.spacioam.com/js/sa-hora.js?v=2026-12-05-12h"), "la hora")
revisa(carga("https://hub.spacioam.com/ds/tokens/fonts.css"), "las letras del Hub")
revisa(carga("https://hub.spacioam.com/ds/fonts/Valky-Regular.otf"), "la letra Valky")
revisa(carga("https://hub.spacioam.com/assets/icons/favicon-32.png"), "el ícono de la página")
revisa(carga("https://fonts.googleapis.com/css2?family=Montserrat:wght@400;500;600;700&display=swap"), "la hoja de Montserrat")
revisa(carga("https://fonts.gstatic.com/s/montserrat/v29/abc.woff2"), "el archivo de Montserrat")
revisa(carga("blob:https://hub.spacioam.com/1234") && carga("data:audio/wav;base64,AAAA"), "lo que nace en la página (blob:, data:) no va por la red")
// Lo de Alma no se carga nunca en la app aparte
revisa(!carga("https://hub.spacioam.com/js/sa-sesion.js"), "la sesión compartida de Alma: no")
revisa(!carga("https://hub.spacioam.com/js/sa-nav.js?v=2026-12-16-bajo-obturador"), "el menú y la roca de Alma: no")
revisa(!carga("https://hub.spacioam.com/js/alma-actividad.js?v=2026-12-14-actividades"), "las Actividades en vivo de Alma: no")
revisa(!carga("https://HUB.SPACIOAM.COM/JS/SA-NAV.JS"), "tampoco en mayúsculas")
revisa(!carga("https://hub.spacioam.com/js/../js/sa-nav.js"), "ni dando vueltas en la ruta")
// Sin sesión ni datos del negocio: nada de Apps Script ni de otras páginas
revisa(!carga("https://script.google.com/macros/s/abc/exec"), "Apps Script (el Hub, el login): no")
revisa(!carga("https://script.googleusercontent.com/macros/echo?x=1"), "ni su respuesta")
revisa(!carga("https://docs.google.com/spreadsheets/d/abc/gviz/tq"), "las hojas: no")
revisa(!carga("https://hub.spacioam.com/alma/inicio.html"), "el inicio de Alma: no")
revisa(!carga("https://hub.spacioam.com/"), "la raíz del Hub: no")
revisa(!carga("https://hub.spacioam.com/sala/"), "la Sala: no")
revisa(!carga("https://hub.spacioam.com/js/../alma/inicio.html"), "una ruta con vueltas hacia otra página: no")
revisa(!carga("https://hub.spacioam.com.evil.com/js/x.js"), "un dominio que empieza igual: no")
revisa(!carga("https://hub.spacioam.com@evil.com/js/x.js"), "un dominio disfrazado con usuario: no")
revisa(!carga("http://hub.spacioam.com/js/sa-pedal.js"), "sin https: no")
revisa(!carga("https://evil.com/js/sa-pedal.js"), "otro sitio: no")
revisa(!carga("https://fonts.googleapis.com/icon?family=x"), "de las letras de Google, solo la hoja css2")
revisa(!carga("https://www.google-analytics.com/collect"), "ningún medidor")
revisa(!carga("https://api.elevenlabs.io/v1/x") && !carga("https://api.openai.com/v1/x"), "ningún servicio de pago")
revisa(!carga("wss://hub.spacioam.com/x") && !carga("ws://evil.com/x"), "ningún socket")
revisa(!carga("no es una dirección"), "lo que no es una dirección: no")

// MARK: - La lista como la pide WebKit

let json = JamReglas.contenidoJSON
let lista = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] ?? []
revisa(lista.count == JamReglas.contenido.count && !lista.isEmpty, "la lista es JSON válido, con una entrada por regla")
var iguales = true
for (i, e) in lista.enumerated() where i < JamReglas.contenido.count {
    let filtro = (e["trigger"] as? [String: Any])?["url-filter"] as? String
    let tipo = (e["action"] as? [String: Any])?["type"] as? String
    let r = JamReglas.contenido[i]
    if filtro != r.filtro || tipo != (r.deja ? "ignore-previous-rules" : "block") { iguales = false }
}
revisa(iguales, "cada entrada lleva su filtro tal cual y «block» o «ignore-previous-rules»")
revisa(JamReglas.contenido.first == JamReglas.Regla(filtro: "^https?://", deja: false), "la primera regla cierra toda la red")
revisa(JamReglas.contenido.allSatisfy { !$0.filtro.contains("|") && !$0.filtro.contains("{") && $0.filtro.hasPrefix("^") },
       "los filtros son de los que acepta WebKit (sin «|» ni llaves) y empiezan en el principio de la dirección")
revisa(JamReglas.contenido.filter { $0.deja }.allSatisfy { $0.filtro.hasPrefix("^https://") },
       "todo lo que entra es por https y con el dominio escrito")
revisa(!JamReglas.contenidoID.isEmpty, "la lista tiene nombre")

#if canImport(WebKit)
// WebKit de verdad lee la lista (en la Mac del robot): si no la acepta, la Cáscara no abriría la página.
final class Lectura: @unchecked Sendable { var lista = false; var acepto = false; var motivo = "" }
let lectura = Lectura()
let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("jam-reglas-" + String(ProcessInfo.processInfo.processIdentifier))
WKContentRuleListStore(url: carpeta).compileContentRuleList(forIdentifier: JamReglas.contenidoID, encodedContentRuleList: json) { reglas, error in
    lectura.acepto = reglas != nil
    lectura.motivo = error.map { String(describing: $0) } ?? ""
    lectura.lista = true
}
let tope = Date().addingTimeInterval(30)
while !lectura.lista && Date() < tope {
    _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.1))
    Thread.sleep(forTimeInterval: 0.01)
}
revisa(lectura.lista, "WebKit contestó sobre la lista (en menos de 30 s)")
revisa(lectura.acepto, "WebKit acepta la lista de la Cáscara" + (lectura.motivo.isEmpty ? "" : ": " + lectura.motivo))
try? FileManager.default.removeItem(at: carpeta)
#endif

// MARK: - Identificadores (los mismos de project.yml)

revisa(JamReglas.bundle == "com.spacioam.jamstudio", "el identificador propio de la app aparte")
revisa(!JamReglas.bundle.hasPrefix("com.spacioam.alma"), "no es hijo del de Alma (no es una extensión ni un App Clip)")
revisa(JamReglas.equipo == "P873UDT96V", "el equipo de Apple, el mismo de Alma")
revisa(JamReglas.nombre == "Jam Studio", "el nombre bajo el ícono")
revisa(JamReglas.agente == "JamStudioApp", "la marca que lee la página del Hub")

print(fallos == 0 ? "OK: Jam Studio" : "FALLAN \(fallos)")

// MARK: - El ícono que rota (Juan, 16-dic-2026: ícono A; «me gustan todas… las pondría en rotación»)

let dia: TimeInterval = 24 * 3600
let ini = JamReglas.inicioRotacion
revisa(JamReglas.instrumento(en: ini) == .trompeta, "la rotación empieza con la trompeta (la semana del 14-dic-2026)")
revisa(JamReglas.instrumento(en: ini.addingTimeInterval(6 * dia + 3600 * 23)) == .trompeta, "toda la semana es el mismo instrumento")
revisa(JamReglas.instrumento(en: ini.addingTimeInterval(7 * dia)) == .saxofon, "la semana siguiente, el saxofón")
revisa(JamReglas.instrumento(en: ini.addingTimeInterval(14 * dia)) == .piano, "y luego el piano")
revisa(JamReglas.instrumento(en: ini.addingTimeInterval(21 * dia)) == .trompeta, "y vuelve a la trompeta")
revisa(JamReglas.instrumento(en: ini.addingTimeInterval(-dia)) == .trompeta, "antes del inicio, la trompeta (el principal)")
var vistos = Set<String>()
for k in 0 ..< 9 { vistos.insert(JamReglas.instrumento(en: ini.addingTimeInterval(Double(k) * 7 * dia + dia)).rawValue) }
revisa(vistos.count == 3, "en tres semanas salen los tres instrumentos")
revisa(JamReglas.Instrumento.trompeta.icono == nil, "la trompeta es el ícono principal (AppIcon)")
revisa(JamReglas.iconosAlternos == ["AppIconSaxofon", "AppIconPiano"], "los alternos son el saxofón y el piano")
revisa(JamReglas.cambiaIcono(actual: nil, en: ini) == nil, "si ya tiene el de la semana, no se cambia (iOS avisaría de gusto)")
if let c = JamReglas.cambiaIcono(actual: nil, en: ini.addingTimeInterval(8 * dia)) { revisa(c == "AppIconSaxofon", "si toca el saxofón y tiene la trompeta, cambia al saxofón") } else { revisa(false, "si toca el saxofón y tiene la trompeta, cambia") }
if let c = JamReglas.cambiaIcono(actual: "AppIconPiano", en: ini) { revisa(c == nil, "si toca la trompeta y tiene el piano, vuelve al principal") } else { revisa(false, "si toca la trompeta y tiene el piano, vuelve") }

exit(fallos == 0 ? 0 : 1)
