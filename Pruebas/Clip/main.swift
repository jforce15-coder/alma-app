// Pruebas del App Clip de la Sala (Alma/ClipReglas.swift, Juan 15-dic-2026).
//   swiftc Alma/SalaReglas.swift Alma/ClipReglas.swift Pruebas/Clip/main.swift -o /tmp/clip && /tmp/clip
// Las corre el robot en cada PR (testflight.yml, «Probar el App Clip»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func sala(_ s: String?) -> String { ClipReglas.sala(s.flatMap { URL(string: $0) }).absoluteString }
let nueva = "https://hub.spacioam.com/sala/"

// MARK: - La dirección con que lo abren

revisa(sala("https://hub.spacioam.com/sala/?s=abc-defg-hij") == "https://hub.spacioam.com/sala/?s=abc-defg-hij",
       "el enlace de la Sala abre esa sala")
revisa(sala("https://hub.spacioam.com/sala?s=ABC-defg-hij&utm=x") == "https://hub.spacioam.com/sala/?s=abc-defg-hij",
       "se arma de nuevo: solo el código, en minúsculas, sin lo demás")
revisa(sala("https://hub.spacioam.com/sala/index.html?s=abc&rol=control") == "https://hub.spacioam.com/sala/?s=abc&rol=control",
       "el control del iPad también")
revisa(sala("https://appclip.apple.com/id?p=com.spacioam.alma.Clip&s=abc-defg-hij") == "https://hub.spacioam.com/sala/?s=abc-defg-hij",
       "el enlace por defecto de Apple (iOS 17+) con su sala")
revisa(sala("https://appclip.apple.com/id?p=com.spacioam.alma.Clip") == nueva, "el de Apple sin sala: una sala nueva")
revisa(sala("https://appclip.apple.com/id?p=com.otra.app.Clip&s=abc") == nueva, "el de Apple de otro Clip: no se toma su código")
revisa(sala(nil) == nueva, "sin dirección: una sala nueva, como la web")
revisa(sala("https://hub.spacioam.com/alma/inicio.html") == nueva, "otra página del Hub: una sala nueva (el Clip solo es la Sala)")
revisa(sala("https://evil.com/sala/?s=abc") == nueva, "otro dominio: nunca se carga, una sala nueva del Hub")
revisa(sala("http://hub.spacioam.com/sala/?s=abc") == nueva, "sin https: no")
revisa(sala("https://hub.spacioam.com/sala/?s=%3Cscript%3E") == "https://hub.spacioam.com/sala/?s=script", "el código se limpia como en la página")
revisa(ClipReglas.sala(URL(string: "https://hub.spacioam.com/sala/?s=abc")).host == "hub.spacioam.com", "siempre hub.spacioam.com")

// MARK: - «Obtener Alma»

revisa(!ClipReglas.muestraObtener(.abriendo), "mientras abre, no")
revisa(!ClipReglas.muestraObtener(.enSala), "en la Sala (entrada o llamada), nunca")
revisa(ClipReglas.muestraObtener(.salio), "solo al salir de la llamada")

// MARK: - Mínimo: sin los SDK pesados

revisa(ClipReglas.traePesado(["/usr/lib/libSystem.B.dylib", "/System/Library/Frameworks/WebKit.framework/WebKit"]) == nil,
       "WebKit y lo del sistema, sí")
revisa(ClipReglas.traePesado(["@rpath/OneSignalFramework.framework/OneSignalFramework"]) == "OneSignal", "OneSignal, no")
revisa(ClipReglas.traePesado(["@rpath/GoogleMaps.framework/GoogleMaps"]) == "GoogleMaps", "Google Maps, no")
revisa(ClipReglas.traePesado(["@rpath/SpotifyiOS.framework/SpotifyiOS"]) == "SpotifyiOS", "Spotify, no")
revisa(ClipReglas.traePesado(["@rpath/onnxruntime.framework/onnxruntime"]) == "onnxruntime", "onnxruntime, no")
revisa(ClipReglas.traePesado(["sherpa-onnx.framework"]) == "sherpa-onnx", "sherpa-onnx, no")
revisa(ClipReglas.topeMB <= 15, "el tope deja abrirlo desde enlaces, QR y NFC (15 MB)")

// MARK: - Identificadores (los mismos de project.yml y del Hub)

revisa(ClipReglas.bundleClip == "com.spacioam.alma.Clip" && ClipReglas.bundleClip.hasPrefix(ClipReglas.bundleApp + "."),
       "el Clip lleva el identificador de la app más .Clip (Apple lo exige)")
revisa(ClipReglas.equipo == "P873UDT96V", "el equipo de Apple de la app")

print(fallos == 0 ? "OK: App Clip" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
