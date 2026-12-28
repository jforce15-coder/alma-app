// Pruebas de Aprender piano en la app (Alma/AprenderReglas.swift; Hub Decisión 229). Corren solas, sin iOS:
//   swiftc Alma/AprenderReglas.swift Pruebas/Aprender/main.swift -o /tmp/aprender && /tmp/aprender
// Las corre el robot en cada PR (testflight.yml, «Probar Aprender»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = AprenderReglas
typealias T = AprenderReglas.Tecla

let clase = URL(string: "https://hub.spacioam.com/alma/musica-aprender.html?lugar=pared")!
revisa(R.esPagina(clase) && !R.esPared(clase), "la clase es la clase")
revisa(R.esPared(R.direccionPared) && !R.esPagina(R.direccionPared), "la pared es la pared, y no manda como la clase")
for mala in ["http://hub.spacioam.com/alma/musica-aprender.html", "https://hub.spacioam.com.malo.com/alma/musica-aprender.html",
             "https://hub.spacioam.com/alma/inicio.html", "https://malo.com/alma/musica-aprender.html?pared=1"] {
    let u = URL(string: mala)
    revisa(!R.esPagina(u) && !R.esPared(u), "no es de la clase: \(mala)")
}
revisa(!R.esPagina(nil) && !R.esPared(nil), "sin dirección no hay clase")

revisa(R.pedido(["que": "hola"]) == .hola && R.pedido(["que": "adios"]) == .adios && R.pedido(["que": "midi"]) == .midi, "hola, adios y midi")
revisa(R.pedido(["que": "despierta", "on": true]) == .despierta(true) && R.pedido(["que": "despierta"]) == .despierta(false), "despierta solo con on")
revisa(R.pedido(["que": "pared", "estado": "{\"gi\":3}"]) == .pared("{\"gi\":3}"), "el estado de la clase pasa")
revisa(R.pedido(["que": "pared", "estado": "alert(1)"]) == nil && R.pedido(["que": "pared", "estado": "[1]"]) == nil && R.pedido(["que": "pared"]) == nil, "lo que no es un estado, no")
let enorme = "{\"a\":\"" + String(repeating: "x", count: R.topeEstado) + "\"}"
revisa(R.pedido(["que": "pared", "estado": enorme]) == nil, "un estado enorme, tampoco")
revisa(R.pedido(["que": "otra"]) == nil && R.pedido([:]) == nil, "lo desconocido no hace nada")

let js = R.js("conectado", ["Piano \"); alert(1); (\""]) ?? ""
revisa(js.contains("\\\"); alert(1)") && js.contains("Aprender.conectado.apply(null, ["), "un nombre raro viaja como dato, no como código")

revisa(R.teclas([0x90, 60, 80]) == [T(nota: 60, fuerza: 80)], "se toca el Do central")
revisa(R.teclas([0x80, 60, 64]) == [T(nota: 60, fuerza: 0)] && R.teclas([0x90, 60, 0]) == [T(nota: 60, fuerza: 0)], "se suelta, de las dos formas")
revisa(R.teclas([0x93, 60, 80, 64, 81, 67, 82]).map(\.nota) == [60, 64, 67], "un acorde con el estado repetido, en cualquier canal")
revisa(R.teclas([0x90, 60, 0xF8, 80, 0xFE]) == [T(nota: 60, fuerza: 80)], "los latidos en medio no estorban")
revisa(R.teclas([0xB0, 64, 127, 0xC0, 5, 0x90, 62, 70]) == [T(nota: 62, fuerza: 70)], "el pedal y el sonido elegido no son teclas")
revisa(R.teclas([0xF0, 1, 2, 60, 0xF7, 60, 80]).isEmpty, "un sysex no es una tecla")
revisa(R.teclas([0x90, 10, 80, 0x90, 120, 80]).isEmpty && R.teclas([0x90, 60]).isEmpty && R.teclas([]).isEmpty, "fuera de las 88 o a medias, nada")

revisa(R.esPiano(nombre: "USB-MIDI", desconectado: false) && !R.esPiano(nombre: "USB-MIDI", desconectado: true), "un piano conectado sí, uno que ya se fue no")
revisa(!R.esPiano(nombre: "Network Session 1", desconectado: false) && !R.esPiano(nombre: "Session 1", desconectado: false), "la sesión de red de iOS no es un piano")

print(fallos == 0 ? "Aprender: todo bien" : "Aprender: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
