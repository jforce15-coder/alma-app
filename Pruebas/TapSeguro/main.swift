// Pruebas de la regla de formatos para poner la escucha del micrófono (Alma/TapSeguroReglas.swift).
//   swiftc Alma/TapSeguroReglas.swift Pruebas/TapSeguro/main.swift -o /tmp/tap-seguro && /tmp/tap-seguro
// Las corre el robot en cada PR (testflight.yml, «Probar la escucha segura del micrófono»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TapSeguroReglas

revisa(R.sePuede(frecuencia: 48000, canales: 1, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 48000), "todo coincide: se pone la escucha")
revisa(R.sePuede(frecuencia: 16000, canales: 1, frecuenciaNodo: 16000, canalesNodo: 1, frecuenciaMicrofono: 16000), "manos libres del carro (16 kHz) leído de nuevo: se pone")
revisa(R.sePuede(frecuencia: 44100, canales: 2, frecuenciaNodo: 44100, canalesNodo: 2, frecuenciaMicrofono: nil), "otro nodo (no el micrófono) con su formato: se pone")
revisa(!R.sePuede(frecuencia: 48000, canales: 1, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 16000), "formato viejo (48 kHz) con el micrófono ya en 16 kHz: no se pone (cerraba la app)")
revisa(!R.sePuede(frecuencia: 48000, canales: 1, frecuenciaNodo: 24000, canalesNodo: 1, frecuenciaMicrofono: 24000), "WhatsApp cambió la ruta después de leer el formato: no se pone")
revisa(!R.sePuede(frecuencia: 48000, canales: 2, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 48000), "los canales ya no coinciden: no se pone")
revisa(!R.sePuede(frecuencia: 0, canales: 1, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 48000), "formato pedido de 0 Hz: no se pone")
revisa(!R.sePuede(frecuencia: 48000, canales: 0, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 48000), "sin canales: no se pone")
revisa(!R.sePuede(frecuencia: 48000, canales: 1, frecuenciaNodo: 0, canalesNodo: 0, frecuenciaMicrofono: 48000), "el nodo sin formato (en pleno cambio): no se pone")
revisa(!R.sePuede(frecuencia: 48000, canales: 1, frecuenciaNodo: 48000, canalesNodo: 1, frecuenciaMicrofono: 0), "el micrófono todavía sin formato: no se pone")
revisa(R.espera >= 0.3 && R.espera <= 0.5, "el reintento espera entre 0,3 y 0,5 s")
revisa(R.esperaTras(fallos: 1) == R.espera, "primer fallo: se reintenta rápido")
revisa(R.esperaTras(fallos: 2) == 2 && R.esperaTras(fallos: 9) == 2, "si sigue sin poder: cada 2 s, sin girar en vacío")

if fallos > 0 { print("\(fallos) prueba(s) fallaron"); exit(1) }
print("Todas las pruebas de la escucha segura pasaron")
