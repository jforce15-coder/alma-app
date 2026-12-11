// Pruebas del nivelador: la calibración del estabilizador (Alma/NiveladorReglas.swift).
//   swiftc Alma/DiagnosticoAnilloPuro.swift Alma/EstabilizadorReglas.swift Alma/NiveladorReglas.swift Pruebas/Nivelador/main.swift -o /tmp/nivelador && /tmp/nivelador
// Las corre el robot en cada PR (testflight.yml, «Probar el nivelador»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double?, _ b: Double, _ e: Double = 0.01) -> Bool { a.map { abs($0 - b) <= e } ?? false }
let rad = Double.pi / 180
/// La gravedad del iPhone con la pantalla girada `g` grados (+ = el lado derecho abajo) y echado `p` grados hacia atrás.
func gravedad(_ g: Double, p: Double = 0) -> (Double, Double, Double) {
    (sin(g * rad) * cos(p * rad), -cos(g * rad) * cos(p * rad), -sin(p * rad))
}

// MARK: - Los ángulos

let v = Nivelador.angulos(gx: 0, gy: -1, gz: 0)
revisa(cerca(v?.roll, 0) && cerca(v?.pitch, 0) && v?.lado == 0, "vertical y derecho: roll 0, pitch 0")
let g3 = gravedad(3)
revisa(cerca(Nivelador.angulos(gx: g3.0, gy: g3.1, gz: g3.2)?.roll, 3), "girado 3° con el lado derecho abajo: roll +3")
let gm2 = gravedad(-2)
revisa(cerca(Nivelador.angulos(gx: gm2.0, gy: gm2.1, gz: gm2.2)?.roll, -2), "al revés: roll −2")
let h = Nivelador.angulos(gx: 1, gy: 0, gz: 0), h2 = Nivelador.angulos(gx: -1, gy: 0, gz: 0)
revisa(h?.lado == 1 && cerca(h?.roll, 0) && h2?.lado == -1 && cerca(h2?.roll, 0), "horizontal a los dos lados: el nivel es el del lado más cercano")
let g93 = gravedad(93)
revisa(Nivelador.angulos(gx: g93.0, gy: g93.1, gz: g93.2)?.lado == 1 && cerca(Nivelador.angulos(gx: g93.0, gy: g93.1, gz: g93.2)?.roll, 3), "horizontal y 3° de más: roll +3")
let p30 = gravedad(0, p: 30), p50 = gravedad(0, p: 50)
revisa(cerca(Nivelador.angulos(gx: p30.0, gy: p30.1, gz: p30.2)?.pitch, 30), "echado 30° hacia atrás: pitch +30")
revisa(Nivelador.angulos(gx: p50.0, gy: p50.1, gz: p50.2) == nil && Nivelador.angulos(gx: 0, gy: 0, gz: -1) == nil, "casi acostado o plano: no hay horizonte")
revisa(Nivelador.angulos(gx: .nan, gy: -1, gz: 0) == nil, "un número roto no da ángulos")

// MARK: - El subibaja

revisa(cerca(Nivelador.inclinacion(3), 6) && cerca(Nivelador.inclinacion(30), Nivelador.inclinaMax) && cerca(Nivelador.inclinacion(-30), -Nivelador.inclinaMax), "la tabla se inclina el doble, con tope")
revisa(cerca(Nivelador.posicion(4), 0.5) && cerca(Nivelador.posicion(-20), -1) && cerca(Nivelador.posicion(0), 0), "la roca rueda hacia el lado que quedó abajo y en 0 queda al medio")

// MARK: - El medidor

/// Le da al medidor `seg` segundos de lecturas a 10 por segundo, girado `g` grados, con esa sacudida. → cuántas veces avisó.
func dar(_ m: inout Nivelador.Medidor, _ g: Double, seg: Double, desde t0: Double, sacudida: Double = 0.01, p: Double = 0) -> Int {
    var avisos = 0, i = 0
    while Double(i) * 0.1 <= seg + 1e-9 {
        let x = gravedad(g, p: p)
        if m.medir(gx: x.0, gy: x.1, gz: x.2, sacudida: sacudida, t: t0 + Double(i) * 0.1) { avisos += 1 }
        i += 1
    }
    return avisos
}

var m = Nivelador.Medidor()
revisa(dar(&m, 3, seg: 3, desde: 0) == 0 && m.estado == .inclinado && !m.nivelado, "a 3° no se nivela nunca")
revisa(Nivelador.consejo(m).contains("izquierda"), "con el lado derecho abajo, el consejo dice girarlo a la izquierda: " + Nivelador.consejo(m))
m = Nivelador.Medidor()
revisa(dar(&m, 0.5, seg: 0.6, desde: 0) == 0 && m.estado == .casi && m.progreso(t: 0.6) > 0.4, "a 0,5° y quieto: cuenta, todavía no")
revisa(dar(&m, 0.5, seg: 1, desde: 0.7) == 1 && m.nivelado && m.progreso(t: 9) == 1, "a 0,5° y quieto 1 s: nivelado, y avisa una sola vez")
revisa(dar(&m, 1.2, seg: 1, desde: 1.8) == 0 && m.nivelado, "nivelado, a 1,2° sigue nivelado (sale pasado 1,5°)")
revisa(dar(&m, 2.5, seg: 1, desde: 2.9) == 0 && m.estado == .inclinado, "a 2,5° deja de estar nivelado")

m = Nivelador.Medidor()
revisa(dar(&m, 0.2, seg: 3, desde: 0, sacudida: 0.2) == 0 && !m.nivelado, "con sacudidas no cuenta como quieto")
m = Nivelador.Medidor()
var avisos = 0
for i in 0..<40 {
    let x = gravedad(i % 2 == 0 ? 0.9 : -0.9)
    if m.medir(gx: x.0, gy: x.1, gz: x.2, sacudida: 0.01, t: Double(i) * 0.1) { avisos += 1 }
}
revisa(avisos == 0 && !m.nivelado, "moviéndose de un lado al otro (aunque dentro de ±1°) no se nivela")

m = Nivelador.Medidor()
_ = dar(&m, 0.3, seg: 1.5, desde: 0, sacudida: 0.02)
revisa(m.nivelado && cerca(m.ruido, 0.02, 0.001), "el ruido quieto del acelerómetro queda medido (0,02 g)")
let hx = Nivelador.angulos(gx: 1, gy: 0, gz: 0)
_ = m.medir(gx: 1, gy: 0, gz: 0, sacudida: 0.01, t: 2)
revisa(m.lado == 1 && cerca(m.roll, hx?.roll ?? 99) && !m.nivelado, "al girar a horizontal empieza de nuevo, sin arrastrar el promedio")
_ = m.medir(gx: 0, gy: 0, gz: -1, sacudida: 0, t: 2.1)
revisa(m.estado == .acostado && m.roll == nil && Nivelador.consejo(m).hasPrefix("Levanta"), "acostado: pide levantarlo")

// MARK: - Aceptar y guardar

let osmo = Estab.Actitud(pitch: 2.5, roll: -1, yaw: 90, cuaternion: true)
var sinNivel = Nivelador.Medidor()
_ = dar(&sinNivel, 3, seg: 2, desde: 0)
revisa(Nivelador.calibrar(sinNivel, estabilizador: osmo, fecha: 1) == nil, "sin nivelar, Aceptar no guarda nada")
var ok = Nivelador.Medidor()
_ = dar(&ok, 0.5, seg: 1.5, desde: 0)
let c = Nivelador.calibrar(ok, estabilizador: osmo, fecha: 1_800_000_000)
revisa(cerca(c?.roll, 0.5) && cerca(c?.pitch, 0) && c?.lado == 0, "guarda el roll y el pitch del iPhone")
revisa(cerca(c?.estabPitch, 2.5) && cerca(c?.estabRoll, -1.5), "guarda el error de cero del estabilizador contra el iPhone (pitch +2,5, roll −1,5)")
revisa(Nivelador.calibrar(ok, estabilizador: nil, fecha: 1).map { $0.estabPitch == nil && $0.estabRoll == nil } == true, "sin estabilizador conectado: solo el iPhone")
let loco = Estab.Actitud(pitch: 40, roll: 120, yaw: 0, cuaternion: true)
revisa(Nivelador.calibrar(ok, estabilizador: loco, fecha: 1).map { $0.estabPitch == nil && $0.estabRoll == nil } == true, "una lectura del estabilizador muy lejos es otro marco: no se guarda")
var echado = Nivelador.Medidor()
_ = dar(&echado, 0.2, seg: 1.5, desde: 0, p: 12)
let ce = Nivelador.calibrar(echado, estabilizador: osmo, fecha: 1)
revisa(ce != nil && ce?.estabPitch == nil && ce?.estabRoll != nil, "con el iPhone echado 12°: el pitch del estabilizador no se compara, el roll sí")

// MARK: - Lo que usan las reglas del estabilizador

let dormido = Estab.Actitud(pitch: -22, roll: 0, yaw: 90, cuaternion: true)
var cal = Nivelador.Calibracion(roll: 0, pitch: 0, lado: 0, estabPitch: 6, estabRoll: nil, ruido: 0.02, fecha: 1)
revisa(Estab.despierto(dormido) == true && Estab.despierto(Nivelador.corregida(dormido, cal)) == false, "con su cero corregido (+6°), −22° de pitch ya es dormido (−28°)")
revisa(Nivelador.corregida(dormido, nil) == dormido, "sin calibración, la actitud es la misma")
revisa(Nivelador.corregida(dormido, cal).yaw == dormido.yaw, "el yaw no se toca (dice vertical u horizontal)")
revisa(cerca(Nivelador.sinRuido(0.03, cal), 0.01) && cerca(Nivelador.sinRuido(0.03, nil), 0.03) && Nivelador.sinRuido(0.01, cal) == 0, "el Sport descuenta el ruido quieto")
cal.ruido = 0.5
revisa(cerca(Nivelador.sinRuido(0.4, cal), 0.4 - Nivelador.ruidoMax), "el ruido descontado tiene tope: nunca tapa un movimiento de verdad")
revisa(Nivelador.ruidoMax < Estab.Sport.sale, "el tope del ruido es menor que la salida de Sport")

let datos = c.flatMap(Nivelador.codificar)
revisa(c != nil && Nivelador.leer(datos) == c, "se guarda y se lee igual")
revisa(Nivelador.leer(nil) == nil && Nivelador.leer(Data("hola".utf8)) == nil, "sin datos o con basura: sin calibración")
revisa(Nivelador.resumen(nil) == "Sin calibrar" && Nivelador.resumen(c).contains("estabilizador"), "el resumen: " + Nivelador.resumen(c))
revisa(Nivelador.grados(-1.25) == "1,2°" || Nivelador.grados(-1.25) == "1,3°", "los grados con coma: " + Nivelador.grados(-1.25))

print(fallos == 0 ? "Todo bien" : "\(fallos) fallaron")
exit(fallos == 0 ? 0 : 1)
