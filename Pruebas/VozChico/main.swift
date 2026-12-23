// Pruebas del Hub chico de la voz (Alma/VozChicoReglas.swift; Juan eligió «Hub voz A», 24-nov-2026).
//   swiftc Alma/VozFluidaReglas.swift Alma/RespaldoReglas.swift Alma/VozChicoReglas.swift Pruebas/VozChico/main.swift -o /tmp/voz-chico && /tmp/voz-chico
// Las corre el robot en cada PR (testflight.yml, «Probar el Hub chico de la voz»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = VozChicoReglas
let hub = URL(string: "https://script.google.com/macros/s/HubGrandeHubGrandeHubGrande/exec")!
let chico = "https://script.google.com/macros/s/ChicoChicoChicoChicoChico/exec"

// La URL: la manda el Hub en «chico»; "" la borra (VOZ_CHICO_ON = 0)
revisa(C.urlDe(["ok": true, "hablar": "Hola"]) == nil, "si el Hub no dice nada de «chico», se queda la que había")
revisa(C.urlDe(["chico": ""]) == "", "chico vacío: se borra (volver atrás al instante)")
revisa(C.urlDe(["chico": " " + chico + " "]) == chico, "una /exec de Apps Script se guarda")
revisa(C.urlDe(["chico": "https://malo.example.com/exec"]) == nil && C.urlDe(["chico": "http://script.google.com/macros/s/x/exec"]) == nil, "una dirección rara no se guarda")
revisa(C.urlDe(nil) == nil, "sin respuesta del Hub, nada cambia")

// ¿A dónde va primero?
revisa(C.primero(guardada: chico, hibrida: false, hub: hub)?.absoluteString == chico, "con la URL del chico, primero el chico")
revisa(C.primero(guardada: nil, hibrida: false, hub: hub) == nil, "sin URL, directo al Hub grande (como hoy)")
revisa(C.primero(guardada: chico, hibrida: true, hub: hub) == nil, "con la voz híbrida, directo al Hub (su audio lo pone el Hub)")
revisa(C.primero(guardada: hub.absoluteString, hibrida: false, hub: hub) == nil, "si es la misma dirección del Hub, no se pide dos veces")
revisa(C.primero(guardada: "basura", hibrida: false, hub: hub) == nil, "una URL guardada rara no se usa")
revisa(C.espera <= 3 && C.espera > 0.5, "si el chico tarda más de 3 s, sigue el Hub grande")

// ¿Sirve lo que contestó el chico? Si no: caída al Hub grande
revisa(C.sirve(["ok": true, "hablar": "Te escucho bien.", "por_guardar": true, "ms": ["via": "chico · sin IA"]]), "una respuesta con hablar sirve")
revisa(C.sirve(["ok": true, "pasar": true, "puente": "Claro, ya lo hago.", "por": "hacer"]), "un pasar con su puente sirve (la app dice el puente y pide la secretaria)")
revisa(!C.sirve(["ok": true, "hub": true, "por": "instantánea"]), "hub: true (instantánea, sesión, apagado…) → al Hub grande")
revisa(!C.sirve(["ok": false, "error": "falta el texto", "hablar": "No te escuché bien."]), "un error → al Hub grande")
revisa(!C.sirve(["ok": true]), "una respuesta vacía → al Hub grande")
revisa(!C.sirve(nil), "sin respuesta (sin red, tardó, HTML de Google) → al Hub grande")
revisa(C.porQue(nil, tardo: true).contains("3 s") && C.porQue(["ok": true, "hub": true, "por": "sesión"], tardo: false).contains("sesión"), "el registro de pasos dice por qué siguió el Hub")

// ya_rapida: el chico ya probó el modelo rápido; la secretaria no lo repite
let p = VozFluidaReglas.rapida(["ok": true, "pasar": true, "puente": "Déjame revisar.", "por": "pidió el completo", "ya_rapida": "pidió el completo"])
revisa(p?.pasar == true && p?.yaRapida == "pidió el completo", "lee ya_rapida del chico")
revisa(VozFluidaReglas.rapida(["ok": true, "pasar": true, "puente": "Déjame revisar."])?.yaRapida == "", "sin ya_rapida (el Hub grande), vacío como antes")
let pc = RespaldoReglas.pedido(token: "t", sesion: "s", texto: "¿Cuánto facturamos?", yaRapida: "pidió el completo")
revisa(pc["action"] as? String == "calle" && pc["ya_rapida"] as? String == "pidió el completo", "la secretaria recibe ya_rapida")
revisa(RespaldoReglas.pedido(token: "t", sesion: "s", texto: "hola")["ya_rapida"] == nil, "sin ya_rapida, el pedido de siempre")
revisa(RespaldoReglas.pedido(token: "t", sesion: "s", texto: "hola", guardado: true)["guardado"] as? Bool == true && RespaldoReglas.pedido(token: "t", sesion: "s", texto: "hola")["guardado"] == nil, "guardado: solo si se pide")
// El pedido al chico es el mismo de la respuesta rápida (calleRapida con la sesión)
let pr = VozFluidaReglas.pedidoRapido(token: "t", sesion: "s", texto: "¿Cómo va todo?")
revisa(pr["action"] as? String == "calleRapida" && pr["session"] as? String == "s" && pr["guardar_aparte"] as? Bool == true, "al chico va el mismo pedido calleRapida (guardar aparte: lo guarda el Hub grande)")

print(fallos == 0 ? "OK" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
