// Pruebas del reintento al Hub (Alma/HubReintentoReglas.swift): una lectura se pide otra vez, una sola, si Google no la corrió
// (DEADLINE_EXCEEDED) o se agotó el tiempo; un envío, un pago, una orden o un latido nunca se repiten.
//   swiftc Alma/HubReintentoReglas.swift Pruebas/HubReintento/main.swift -o /tmp/hubreintento && /tmp/hubreintento
// Las corre el robot en cada PR (testflight.yml, «Probar el reintento al Hub»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = HubReintentoReglas
let sesion: [String: Any] = ["hub": 1, "token": "t", "session": "s", "app": "alma"]
func cuerpo(_ c: [String: Any]) -> [String: Any] { var d = sesion; for (k, v) in c { d[k] = v }; return d }
let google = "<html>Google Apps Script: Exception: DEADLINE_EXCEEDED</html>"

// 1 · qué es lectura
revisa(R.esLectura(cuerpo(["action": "cuatro", "tareas": 1])), "las Tareas anteriores de Los 4: lectura")
revisa(R.esLectura(cuerpo(["action": "jouleEstado", "id": "a"])), "quién tiene el Joule: lectura")
revisa(R.esLectura(cuerpo(["action": "jouleEstado", "id": "a", "orden": "o1"])), "la respuesta de la orden del Joule: lectura")
revisa(!R.esLectura(cuerpo(["action": "cuatro", "pagina": ["modo": "tarea", "que": "x"]])), "pedirle una tarea a Los 4: envío")
revisa(!R.esLectura(cuerpo(["action": "cuatro", "tareas": 1, "pagina": ["modo": "tarea"]])), "una llave de más (pagina): ya no es lectura")
revisa(!R.esLectura(cuerpo(["action": "cuatro", "arrancar": 1])), "arrancar a Los 4: envío")
revisa(!R.esLectura(cuerpo(["action": "sesiones", "op": "latido"])), "el latido de Los 4: no se repite")
revisa(!R.esLectura(cuerpo(["action": "sesiones", "op": "compra", "si": true])), "aprobar una compra: nunca se repite")
revisa(!R.esLectura(cuerpo(["action": "jouleOrden", "id": "a", "orden": "o1"])), "una orden al Joule: envío")
revisa(!R.esLectura(cuerpo(["action": "opEnviar", "texto": "hola"])), "un mensaje: envío")
revisa(!R.esLectura(cuerpo(["action": "jouleEstado"])), "sin su marca (id) no cuenta como lectura")
revisa(!R.esLectura([:]), "sin acción: envío")

// 2 · cuándo Google no lo corrió
revisa(R.agotado(codigo: nil, http: 200, texto: google), "la página de DEADLINE_EXCEEDED")
revisa(R.agotado(codigo: nil, http: 200, texto: "An error occurred while reading from storage"), "«reading from storage»")
revisa(R.agotado(codigo: NSURLErrorTimedOut, http: nil, texto: nil), "se agotó el tiempo de la red")
revisa(R.agotado(codigo: nil, http: 504, texto: nil), "HTTP 504")
revisa(!R.agotado(codigo: nil, http: 200, texto: "{\"ok\":true}"), "una respuesta buena: no")
revisa(!R.agotado(codigo: NSURLErrorNotConnectedToInternet, http: nil, texto: nil), "sin internet: no (no ayuda repetir)")
revisa(!R.agotado(codigo: nil, http: 500, texto: "{\"ok\":false,\"error\":\"x\"}"), "otro error del Hub: no (pudo haber corrido)")

// 3 · se repite una sola vez y solo la lectura
let tareas = cuerpo(["action": "cuatro", "tareas": 1])
revisa(R.reintentar(cuerpo: tareas, intento: 0, codigo: nil, http: 200, texto: google), "la lectura se repite la primera vez")
revisa(!R.reintentar(cuerpo: tareas, intento: 1, codigo: nil, http: 200, texto: google), "una sola vez: el segundo intento no se repite")
revisa(!R.reintentar(cuerpo: cuerpo(["action": "sesiones", "op": "compra", "si": true]), intento: 0, codigo: NSURLErrorTimedOut, http: nil, texto: nil),
       "una compra con el tiempo agotado no se repite")
revisa(!R.reintentar(cuerpo: cuerpo(["action": "opEnviar", "texto": "hola"]), intento: 0, codigo: nil, http: 200, texto: google),
       "un mensaje con DEADLINE_EXCEEDED no se repite")
revisa(R.espera > 0 && R.espera <= 3, "la espera es corta (\(R.espera) s)")

print(fallos == 0 ? "Reintento al Hub: todo bien" : "Reintento al Hub: \(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
