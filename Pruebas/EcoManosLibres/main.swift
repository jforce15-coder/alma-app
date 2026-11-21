// Pruebas de la guardia del eco con manos libres (Alma/EcoManosLibres.swift, Hub #907 parte 2).
//   swiftc Alma/EcoManosLibres.swift Pruebas/EcoManosLibres/main.swift -o /tmp/eco-manos-libres && /tmp/eco-manos-libres
// Las corre el robot en cada PR (testflight.yml, «Probar el eco con manos libres»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias E = EcoManosLibres

// MARK: - ¿Es manos libres?
revisa(E.esManosLibres(entrada: "BluetoothHFP", salida: "BluetoothHFP"), "el manos libres Bluetooth (HFP) cuenta")
revisa(E.esManosLibres(entrada: "BuiltInMic", salida: "CarAudio"), "CarPlay cuenta")
revisa(!E.esManosLibres(entrada: "BuiltInMic", salida: "Speaker"), "la bocina del iPhone no es manos libres")
revisa(!E.esManosLibres(entrada: "BuiltInMic", salida: "BluetoothA2DPOutput"), "audífonos en alta calidad (micrófono del iPhone) no son manos libres")

// MARK: - El umbral
revisa(E.umbral(sinEco: false, enBocina: false, manosLibres: false, piso: 0.05) == 0.045, "sin manos libres y con eco: el umbral de siempre (0,045), sin importar el ruido")
revisa(E.umbral(sinEco: true, enBocina: false, manosLibres: false, piso: 0.05) == 0.12, "sin cancelación de eco: 0,12 como antes")
revisa(E.umbral(sinEco: false, enBocina: false, manosLibres: true, piso: 0.01) == 0.12, "manos libres en silencio: 0,12")
revisa(abs(E.umbral(sinEco: false, enBocina: false, manosLibres: true, piso: 0.05) - 0.2) < 0.0001, "manos libres con ruido del carro: 4 veces el ruido")

// MARK: - La colita del eco
revisa(E.colitaEco(manosLibres: true) == 0.6 && E.colitaEco(manosLibres: false) == 0, "con manos libres el eco se espera 0,6 s más; sin él, nada")

// MARK: - El ruido del carro
var p = E.pisoInicial
for _ in 0..<100 { p = E.piso(p, rms: 0.03, dt: 0.128) }
revisa(abs(p - 0.03) < 0.003, "aprende el ruido parejo del carro")
let antesVoz = p
p = E.piso(p, rms: 0.3, dt: 0.128)
revisa(p < antesVoz + 0.01, "una voz fuerte no sube el ruido de golpe")
for _ in 0..<500 { p = E.piso(p, rms: 0.5, dt: 0.128) }
revisa(p <= E.pisoTope, "el ruido aprendido tiene tope (el umbral nunca pasa de 0,24)")
for _ in 0..<10 { p = E.piso(p, rms: 0.005, dt: 0.128) }
revisa(p < 0.02, "al bajar el ruido, el piso baja rápido")

// MARK: - La voz que sigue fuerte
let calla = E.pasa(fuerte: false, suena: false, manosLibres: true, seguido: 0.2, dt: 0.128)
revisa(calla.pasa && calla.seguido == 0, "Alma calla: pasa todo")
let eco = E.pasa(fuerte: false, suena: true, manosLibres: true, seguido: 0.2, dt: 0.128)
revisa(!eco.pasa && eco.seguido == 0, "Alma suena y el micrófono está bajo el umbral: silencio")
let sinML = E.pasa(fuerte: true, suena: true, manosLibres: false, seguido: 0, dt: 0.043)
revisa(sinML.pasa, "sin manos libres, una voz fuerte pasa al momento, como antes")
let golpe = E.pasa(fuerte: true, suena: true, manosLibres: true, seguido: 0, dt: 0.128)
revisa(!golpe.pasa, "con manos libres, un golpe corto (un bache, un clic) no pasa")
let sigue = E.pasa(fuerte: true, suena: true, manosLibres: true, seguido: golpe.seguido, dt: 0.128)
revisa(sigue.pasa, "Juan sigue hablando fuerte 0,25 s: pasa y puede interrumpir a Alma")
let corta = E.pasa(fuerte: false, suena: true, manosLibres: true, seguido: golpe.seguido, dt: 0.128)
let otra = E.pasa(fuerte: true, suena: true, manosLibres: true, seguido: corta.seguido, dt: 0.128)
revisa(!otra.pasa, "dos golpes separados no se suman")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
