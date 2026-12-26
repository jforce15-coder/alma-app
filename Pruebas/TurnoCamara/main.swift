// Pruebas del Turno de la cámara (Alma/TurnoCamaraReglas.swift; Juan, 26-dic-2026: Moments decía que otra parte del teléfono
// usaba la cámara y era la propia Alma).
//   swiftc Alma/TurnoCamaraReglas.swift Pruebas/TurnoCamara/main.swift -o /tmp/turno && /tmp/turno
// Las corre el robot en cada PR (testflight.yml, «Probar el turno de la cámara»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TurnoCamaraReglas

// MARK: - El motivo que da iOS

revisa(R.Motivo(1) == .fondo && R.Motivo(2) == .sonido && R.Motivo(3) == .ocupada && R.Motivo(4) == .dosApps && R.Motivo(5) == .calor, "los motivos de iOS por su número")
revisa(R.Motivo(nil) == .otro && R.Motivo(99) == .otro, "sin motivo o uno nuevo, «otro»")

// MARK: - Recuperarla sola

revisa(R.reintentar(.ocupada, intento: 0) == 0.4 && R.reintentar(.ocupada, intento: 2) == 2.0, "ocupada: lo intenta sola, cada vez con más espera")
revisa(R.reintentar(.ocupada, intento: 3) == nil && R.reintentar(.ocupada, intento: -1) == nil, "después de tres intentos ya no insiste")
revisa([R.Motivo.fondo, .dosApps, .calor].allSatisfy { R.reintentar($0, intento: 0) == nil }, "al fondo, con dos apps o caliente no insiste: iOS la devuelve")

// MARK: - Lo que se dice

revisa(R.aviso(.fondo, intento: 0) == nil, "al fondo no se avisa nada")
revisa(R.aviso(.ocupada, intento: 0)?.hasPrefix("Recuperando") == true, "mientras se arregla sola, lo dice")
revisa(R.aviso(.ocupada, intento: 3)?.contains("Toca aquí") == true, "si no pudo, se puede tocar para intentar de nuevo")
revisa(R.aviso(.ocupada, intento: 3)?.contains("motivo 3") == true, "y dice el motivo que dio iOS, para saber qué fue")
revisa(R.aviso(.calor, intento: 0)?.contains("caliente") == true, "si es por calor, no le echa la culpa a otra app")

revisa(R.sePuedeTocar(.ocupada) && !R.sePuedeTocar(.calor) && !R.sePuedeTocar(.fondo), "tocar el aviso solo cuando insistir sirve")

// MARK: - De quién es el turno

let a = UUID(), b = UUID()
var t = R.Turno()
revisa(!t.tomado, "empieza libre")
revisa(t.tomar(a) && t.tomado, "la primera Cámara lo toma")
revisa(!t.tomar(a), "tomarlo dos veces no cambia nada")
revisa(!t.tomar(b), "otra Cámara abre antes de que la primera termine de cerrar")
revisa(!t.soltar(a) && t.tomado, "la que cierra tarde no le quita el turno a la nueva")
revisa(t.soltar(b) && !t.tomado, "al cerrar la última queda libre")
revisa(!t.soltar(b), "soltar de más no hace nada")

print(fallos == 0 ? "Todo bien." : "Fallos: \(fallos)")
exit(fallos == 0 ? 0 : 1)
