// Pruebas de la pantalla Sala (Alma/SalaReglas.swift, Juan 15-dic-2026: la Sala de Alma a pantalla completa en la app).
//   swiftc Alma/SalaReglas.swift Pruebas/Sala/main.swift -o /tmp/sala && /tmp/sala
// Las corre el robot en cada PR (testflight.yml, «Probar Sala»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func abre(_ s: String) -> String? { SalaReglas.desdeEnlace(URL(string: s)!)?.absoluteString }

// MARK: - El código de la sala (igual que sala/index.html)

revisa(SalaReglas.codigo("abc-defg-hij") == "abc-defg-hij", "un código normal queda igual")
revisa(SalaReglas.codigo("ABC-Defg-HIJ") == "abc-defg-hij", "en minúsculas")
revisa(SalaReglas.codigo("--abc_<script>-") == "abcscript", "solo letras, números y guiones, sin guiones en las orillas")
revisa(SalaReglas.codigo(String(repeating: "a", count: 60))?.count == 40, "hasta 40")
revisa(SalaReglas.codigo("") == nil && SalaReglas.codigo(nil) == nil && SalaReglas.codigo("---") == nil, "vacío: nil (una sala nueva)")

// MARK: - La dirección

revisa(SalaReglas.direccion(codigo: "abc-defg-hij").absoluteString == "https://hub.spacioam.com/sala/?s=abc-defg-hij", "con código: la sala de esa reunión")
revisa(SalaReglas.direccion(codigo: nil).absoluteString == "https://hub.spacioam.com/sala/", "sin código: una sala nueva, como la web")
revisa(SalaReglas.direccion(codigo: "abc", control: true).absoluteString == "https://hub.spacioam.com/sala/?s=abc&rol=control", "el control del iPad")
revisa(SalaReglas.direccion(codigo: nil, control: true).absoluteString == "https://hub.spacioam.com/sala/", "control sin sala: la entrada (no hay a qué unirse)")

// MARK: - Lo que abre la pantalla

revisa(abre("alma://sala?s=abc-defg-hij") == "https://hub.spacioam.com/sala/?s=abc-defg-hij", "alma://sala?s=… abre esa sala")
revisa(abre("alma://sala") == "https://hub.spacioam.com/sala/", "alma://sala abre una sala nueva")
revisa(abre("alma://SALA?s=abc&rol=control") == "https://hub.spacioam.com/sala/?s=abc&rol=control", "alma://sala con rol=control")
revisa(abre("https://hub.spacioam.com/sala/?s=abc-defg-hij") == "https://hub.spacioam.com/sala/?s=abc-defg-hij", "el enlace de la sala del Hub")
revisa(abre("https://hub.spacioam.com/sala/index.html?s=abc&ps=evil.com:9000") == "https://hub.spacioam.com/sala/?s=abc", "con index.html; ?ps= (otro servidor) no pasa")
revisa(abre("https://hub.spacioam.com/sala") == "https://hub.spacioam.com/sala/", "/sala sin la barra")
revisa(abre("https://HUB.spacioam.com:443/sala/?s=x1") == "https://hub.spacioam.com/sala/?s=x1", "dominio en mayúsculas y puerto 443")
revisa(abre("alma://abrir?u=https%3A%2F%2Fhub.spacioam.com%2Fsala%2F%3Fs%3Dabc") == "https://hub.spacioam.com/sala/?s=abc", "Compartir de iOS (alma://abrir?u=…) con un enlace de sala")

// MARK: - Lo que no es la Sala (sigue su camino de siempre)

revisa(abre("https://evil.com/sala/?s=abc") == nil, "otro dominio, nunca")
revisa(abre("https://hub.spacioam.com.evil.com/sala/") == nil, "un dominio que solo empieza igual, nunca")
revisa(abre("http://hub.spacioam.com/sala/?s=abc") == nil, "sin https, nunca")
revisa(abre("https://user:pw@hub.spacioam.com/sala/") == nil, "con usuario, nunca")
revisa(abre("https://hub.spacioam.com:8443/sala/") == nil, "otro puerto, nunca")
revisa(abre("https://hub.spacioam.com/salario/") == nil && abre("https://hub.spacioam.com/sala/../alma/") == nil && abre("https://hub.spacioam.com/alma/inicio.html") == nil, "otra ruta del Hub sigue en la app como siempre")
revisa(abre("alma://camara") == nil && abre("alma://abrir?u=https%3A%2F%2Fgithub.com") == nil && abre("alma://abrir?u=javascript%3Aalert(1)") == nil, "otros alma:// y otros enlaces, no")

// MARK: - Cámara y micrófono: solo la Sala del Hub

revisa(SalaReglas.concedeMedios(protocolo: "https", host: "hub.spacioam.com", principal: true), "la Sala del Hub: sí")
revisa(!SalaReglas.concedeMedios(protocolo: "https", host: "hub.spacioam.com", principal: false), "un marco de adentro (Canva) aunque diga el Hub: no")
revisa(!SalaReglas.concedeMedios(protocolo: "https", host: "www.canva.com", principal: true), "otro sitio: no")
revisa(!SalaReglas.concedeMedios(protocolo: "http", host: "hub.spacioam.com", principal: true), "sin https: no")
revisa(!SalaReglas.concedeMedios(protocolo: "https", host: "hub.spacioam.com.evil.com", principal: true), "un dominio parecido: no")

// MARK: - Navegar dentro de la pantalla

revisa(SalaReglas.navegacion(URL(string: "https://hub.spacioam.com/sala/?s=abc"), principal: true) == .sigue, "la Sala (también al salir y volver a la entrada) se queda")
revisa(SalaReglas.navegacion(URL(string: "https://www.canva.com/design/x/view"), principal: false) == .sigue, "el marco de Canva sigue")
revisa(SalaReglas.navegacion(URL(string: "https://drive.google.com/file/d/x/view"), principal: true) == .fuera, "otra página: fuera (Safari u otra app)")
revisa(SalaReglas.navegacion(URL(string: "about:blank"), principal: true) == .sigue, "about:blank sigue")

// MARK: - Lo que manda la página

revisa(SalaReglas.mensaje(["que": "salir"]) == .salir, "«salir» cierra la pantalla")
revisa(SalaReglas.mensaje(["que": "fase", "fase": "sala"]) == .enLlamada, "en la llamada: sin botón de la app")
revisa(SalaReglas.mensaje(["que": "fase", "fase": "entrada"]) == .entrada, "en la entrada: con el botón de cerrar")
revisa(SalaReglas.mensaje("salir") == .otro && SalaReglas.mensaje(["x": 1]) == .otro, "lo demás no hace nada")
revisa(SalaReglas.agente == "AlmaSala" && SalaReglas.mensajes == "sala", "el agente y el mensaje que la página del Hub espera (sala/index.html: AlmaSala y messageHandlers.sala)")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Sala: todo bien")
