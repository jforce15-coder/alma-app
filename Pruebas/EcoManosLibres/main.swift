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

// MARK: - Pausa en el carro (Hub #1178 parte 5)
revisa(E.umbralPausa(manosLibres: false, piso: 0.05) == 0.06, "sin manos libres: en pausa sigue 0,06")
revisa(E.umbralPausa(manosLibres: true, piso: 0.002) == 0.012, "manos libres en silencio: mínimo 0,012")
revisa(abs(E.umbralPausa(manosLibres: true, piso: 0.006) - 0.018) < 0.0001, "manos libres: 3 veces el ruido del carro")
revisa(E.umbralPausa(manosLibres: true, piso: 0.06) == 0.06, "manos libres: nunca más de 0,06")
revisa(0.018 > E.umbralPausa(manosLibres: true, piso: 0.005) && !(Float(0.018) > 0.06), "11-dic: la voz de Juan (0,018) en el carro retoma la pausa; con 0,06 no")
let t0 = Date(timeIntervalSince1970: 1_000_000)
revisa(!E.toqueDeRuta(ultimaRuta: nil, ahora: t0), "sin cambio de salida: el toque cuenta")
revisa(E.toqueDeRuta(ultimaRuta: t0.addingTimeInterval(-1), ahora: t0), "toque 1 s tras cambiar la salida: se ignora")
revisa(!E.toqueDeRuta(ultimaRuta: t0.addingTimeInterval(-5), ahora: t0), "toque 5 s tras cambiar la salida: cuenta")
revisa(!E.toqueDeRuta(ultimaRuta: t0.addingTimeInterval(2), ahora: t0), "cambio de salida en el futuro: el toque cuenta")
revisa(E.pausaDelCarro(pausaRemotaEn: t0.addingTimeInterval(-16), ahora: t0, manosLibres: true), "11-dic: pausa 01:24:12 y carro 01:24:28: se deshace")
revisa(!E.pausaDelCarro(pausaRemotaEn: t0.addingTimeInterval(-25), ahora: t0, manosLibres: true), "pausa de hace 25 s: se queda")
revisa(!E.pausaDelCarro(pausaRemotaEn: t0.addingTimeInterval(-5), ahora: t0, manosLibres: false), "sin manos libres: se queda")
revisa(!E.pausaDelCarro(pausaRemotaEn: nil, ahora: t0, manosLibres: true), "pausa del botón de la pantalla: se queda")
revisa(E.pausaSinRespuesta(desdeCierre: t0.addingTimeInterval(-10), ultimoAudioAlma: t0.addingTimeInterval(-30), ahora: t0), "Alma no respondió en 10 s: vuelve a escuchar")
revisa(!E.pausaSinRespuesta(desdeCierre: t0.addingTimeInterval(-5), ultimoAudioAlma: t0.addingTimeInterval(-30), ahora: t0), "a los 5 s: todavía espera")
revisa(!E.pausaSinRespuesta(desdeCierre: t0.addingTimeInterval(-12), ultimoAudioAlma: t0.addingTimeInterval(-8), ahora: t0), "Alma sí respondió: cierra como siempre")

// Las notas de una reunión con el anillo: el carro que se conecta no las enciende
revisa(E.toqueNotas(ultimoCambio: .distantPast, ultimaRuta: t0.addingTimeInterval(-1), ahora: t0) == .deRuta, "reproducir 1 s después de conectarse el carro: no enciende las notas")
revisa(E.toqueNotas(ultimoCambio: .distantPast, ultimaRuta: nil, ahora: t0) == .vale && E.toqueNotas(ultimoCambio: .distantPast, ultimaRuta: t0.addingTimeInterval(-4), ahora: t0) == .vale, "el toque de Juan sí")
revisa(E.toqueNotas(ultimoCambio: t0.addingTimeInterval(-1), ultimaRuta: nil, ahora: t0) == .repetido, "dos toques seguidos cuentan como uno")
revisa(E.rutaDeAparato(motivo: 1) && E.rutaDeAparato(motivo: 2), "un aparato que llega o se va sí es un cambio de aparato")
revisa(![3, 4, 8].contains { E.rutaDeAparato(motivo: $0) }, "lo que cambia la propia app (el modo, la bocina, el micrófono) no es un aparato")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
