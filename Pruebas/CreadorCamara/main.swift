// Pruebas del Modo creador de la Cámara (Moments/CreadorCamaraReglas.swift; Juan, 14-dic-2026): el cuarto tipo «Creador», la
// página que abre, los segundos de los cuadros clave (los mismos que la página) y lo que la app le pasa (solo JPEG, con tope).
//   swiftc Moments/CreadorCamaraReglas.swift Pruebas/CreadorCamara/main.swift -o /tmp/creador && /tmp/creador
// Las corre el robot en cada PR (testflight.yml, «Probar el Modo creador de la Cámara»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CreadorCamaraReglas

revisa(C.nombre == "Creador", "el cuarto tipo se llama «Creador»")
revisa(C.direccion.absoluteString == "https://hub.spacioam.com/alma/creador.html?app=1", "abre alma/creador.html con app=1 (sin el volver de la página)")
revisa(C.segundosClave(0) == [0], "una foto: un cuadro en el segundo 0")
revisa(C.segundosClave(24) == [2, 6, 10, 14, 18, 22], "un video de 24 s: 6 cuadros al centro de cada tramo")
revisa(C.segundosClave(10) == [1.7, 5, 8.3], "un video de 10 s: 3 cuadros")
revisa(C.segundosClave(2) == [1], "un video de 2 s: 1 cuadro")
revisa(C.segundosClave(600).count == 6, "nunca más de 6 cuadros por video")
revisa(C.lado == 384 && C.calidad == 0.6, "cuadros chicos: 384 px, JPEG al 60 %")

let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]), png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2])
let un = C.Material(tipo: "video", nombre: "toma 1", dur: 12, cuadros: [C.Cuadro(s: 2, jpeg: jpeg), C.Cuadro(s: 6, jpeg: png)])
let j = C.json([un])
let l = (try? JSONSerialization.jsonObject(with: Data(j.utf8))) as? [[String: Any]] ?? []
let fotos = l.first?["fotos"] as? [[String: Any]] ?? []
revisa(l.count == 1 && fotos.count == 1 && (fotos.first?["b64"] as? String)?.hasPrefix("data:image/jpeg;base64,") == true, "solo viajan cuadros JPEG (un PNG se queda fuera)")
revisa((l.first?["dur"] as? Double) == 12 && (fotos.first?["s"] as? Double) == 2, "cada cuadro lleva su segundo y el video su duración")
let muchos = (0..<12).map { C.Material(tipo: "video", nombre: "t\($0)", dur: 40, cuadros: (0..<9).map { C.Cuadro(s: Double($0), jpeg: jpeg) }) }
let lm = (try? JSONSerialization.jsonObject(with: Data(C.json(muchos).utf8))) as? [[String: Any]] ?? []
revisa(lm.count == 8 && ((lm.first?["fotos"] as? [Any])?.count ?? 0) == 6, "como mucho 8 materiales y 6 cuadros cada uno")
revisa(C.json([C.Material(tipo: "foto", nombre: "x", dur: 9, cuadros: [])]) == "[]", "sin cuadros no se pasa nada")
revisa(C.nombreToma(3, video: true) == "toma 3" && C.nombreToma(1, video: false) == "foto 1", "los nombres de las tomas")

if fallos > 0 { print("\(fallos) prueba(s) fallaron"); exit(1) }
print("Modo creador de la Cámara: todo bien")
