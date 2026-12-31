// Pruebas de la vibración del menú (Alma/TactilReglas.swift): qué se acepta, quién la pide, el tope por segundo, el golpe al
// elegir, el ajuste de Alma y el freno si una página se queda pidiendo sola.
//   swiftc Alma/TactilReglas.swift Pruebas/Tactil/main.swift -o /tmp/tactil && /tmp/tactil
// Las corre el robot en cada PR (testflight.yml, «Probar la vibración del menú»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TactilReglas

// 1 · el mensaje
revisa(T.pedido(["que": "prepara"]) == .prepara && T.pedido(["que": "muesca"]) == .muesca && T.pedido(["que": "elige"]) == .elige, "los tres pedidos de la rueda")
revisa(T.pedido(["que": "ajuste", "on": false]) == .ajuste(false) && T.pedido(["que": "ajuste"]) == nil, "el ajuste trae su valor, o no cambia nada")
revisa(T.pedido([:]) == nil && T.pedido(["que": "MUESCA"]) == nil && T.pedido(["que": 1]) == nil, "lo que no conoce no vibra")

// 2 · quién la pide
revisa(T.deja(host: "Hub.Spacioam.com", principal: true, aLaVista: true, abierta: true), "la página del Hub a la vista, sí")
for ajena in ["", "example.com", "hub.spacioam.com.example.com", "otra.spacioam.com", "xhub.spacioam.com"] {
    revisa(!T.deja(host: ajena, principal: true, aLaVista: true, abierta: true), "una página ajena no: «\(ajena)»")
}
revisa(!T.deja(host: "hub.spacioam.com", principal: false, aLaVista: true, abierta: true), "un marco de adentro no")
revisa(!T.deja(host: "hub.spacioam.com", principal: true, aLaVista: false, abierta: true), "una pestaña de atrás no")
revisa(!T.deja(host: "hub.spacioam.com", principal: true, aLaVista: true, abierta: false), "con la app cerrada o en segundo plano no")

/// Pide `n` veces lo mismo, una cada `cada` segundos, y cuenta los golpes que salieron.
func golpes(_ r: inout T.Ritmo, _ p: T.Pedido, _ n: Int, cada: Double, desde: Double = 100) -> [Double] {
    (0..<n).compactMap { let t = desde + Double($0) * cada; return r.decide(p, ahora: t, encendida: true) == .nada ? nil : t }
}

// 3 · el tope por segundo
var r = T.Ritmo()
revisa(golpes(&r, .muesca, 13, cada: 0.1).count == 13, "una vuelta tranquila del menú: un tic por opción")
r = T.Ritmo()
let rapido = golpes(&r, .muesca, 1000, cada: 0.001)
revisa(rapido.count <= 24 && rapido.count >= 20, "mil pedidos en un segundo: como mucho 24 (\(rapido.count))")
revisa(zip(rapido, rapido.dropFirst()).allSatisfy { $1 - $0 >= T.entreMuescas - 1e-6 }, "nunca dos más juntos que el tope")

// 4 · elegir
r = T.Ritmo()
revisa(r.decide(.muesca, ahora: 10, encendida: true) == .muesca && r.decide(.elige, ahora: 10.001, encendida: true) == .elige, "elegir golpea aunque acabe de pasar una muesca")
revisa(r.decide(.muesca, ahora: 10.05, encendida: true) == .nada && r.decide(.muesca, ahora: 10.1, encendida: true) == .muesca, "una muesca pegada no ensucia el golpe firme")
revisa(r.decide(.elige, ahora: 10.12, encendida: true) == .nada && r.decide(.elige, ahora: 10.2, encendida: true) == .elige, "un toque doble no golpea dos veces")

// 5 · alistar
r = T.Ritmo()
revisa(r.decide(.prepara, ahora: 5, encendida: true) == .preparar && r.decide(.prepara, ahora: 5.5, encendida: true) == .nada, "alistar otra vez enseguida no hace nada")
revisa(r.decide(.prepara, ahora: 6, encendida: true) == .preparar, "al segundo, sí")
revisa(T.descanso > T.entrePrepara && T.descanso <= 5, "se apaga solo a los pocos segundos")

// 6 · una página que se queda pidiendo sola
r = T.Ritmo()
revisa(golpes(&r, .muesca, 2000, cada: 0.05).count == T.maxSeguidas, "sin que el dedo toque, calla tras \(T.maxSeguidas)")
_ = r.decide(.prepara, ahora: 300, encendida: true)
revisa(r.decide(.muesca, ahora: 300.1, encendida: true) == .muesca, "el próximo toque la despierta")

// 7 · el ajuste de Alma
r = T.Ritmo()
revisa([T.Pedido.prepara, .muesca, .elige].allSatisfy { r.decide($0, ahora: 50, encendida: false) == .nada }, "apagada: nada, ni alistar")
revisa(r.decide(.muesca, ahora: 50.001, encendida: true) == .muesca, "lo pedido apagada no gasta el turno")
revisa(r.decide(.ajuste(true), ahora: 60, encendida: true) == .nada, "cambiar el ajuste no golpea")

print(fallos == 0 ? "\nTodo bien: la vibración del menú." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
