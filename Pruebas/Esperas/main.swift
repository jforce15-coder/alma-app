import Foundation

// Las esperas de las pestañas de Los 4: lo que sobra se quita, y el ritmo por sitio queda igual.
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { if !ok { fallos += 1; print("FALLA: " + que) } }
typealias E = EsperasReglas
typealias R = NavegadorReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)

// 1 · la pausa antes de actuar cuenta desde la acción anterior
revisa(E.falta(1.5, desde: nil, ahora: t0) == 1.5, "la primera acción espera la pausa entera")
revisa(E.falta(1.5, desde: t0, ahora: t0.addingTimeInterval(9)) == 0, "si el agente pensó 9 s, no se suma otra pausa")
revisa(abs(E.falta(1.5, desde: t0, ahora: t0.addingTimeInterval(0.5)) - 1) < 0.001, "si vino muy seguida, espera lo que falta")
revisa(E.falta(1.5, desde: t0, ahora: t0.addingTimeInterval(-60)) == 1.5, "con el reloj movido, la pausa entera")
for azar in [0.0, 0.3, 1.0] { for paso in [0.0, 0.2, 0.7, 1.4, 5.0] {
    let p = R.pausa("tocar", azar: azar)
    revisa(paso + E.falta(p, desde: t0, ahora: t0.addingTimeInterval(paso)) >= p - 0.0001, "dos toques nunca quedan más juntos que la pausa")
} }
// El tope por sitio es el de siempre: 12 por minuto y 300 por día.
do {
    var t = R.Tope()
    for i in 0..<12 { revisa(t.pedir("ejemplo.com", ahora: t0.addingTimeInterval(Double(i))) == nil, "hasta 12 por minuto") }
    revisa(t.pedir("ejemplo.com", ahora: t0.addingTimeInterval(13)) != nil && t.porDia == 300, "la número 13 espera")
}
// 2 · después de tocar
do {
    let m = { (red: Double, dom: Double) in R.Medida(red: red, dom: dom) }
    revisa(E.yaReacciono(m(550, 400), pasado: 0.8), "bajó algo, cambió con eso y quedó quieta: se lee a los 0,8 s y no a 1 s")
    revisa(!E.yaReacciono(m(10_000, 10_000), pasado: 0.8), "no reaccionó: espera el mínimo")
    revisa(!E.yaReacciono(m(10_000, 400), pasado: 0.8), "cambió sin bajar nada: espera el mínimo")
    revisa(!E.yaReacciono(m(550, 700), pasado: 0.8), "bajó algo y no ha cambiado con eso: espera el mínimo")
    revisa(!E.yaReacciono(m(300, 350), pasado: 0.8), "la red no está quieta: espera")
    var x = m(550, 400); x.ruedas = 1
    revisa(!E.yaReacciono(x, pasado: 0.8), "con una rueda a la vista: espera")
    x = m(550, 400); x.cargando = true
    revisa(!E.yaReacciono(x, pasado: 0.8), "si está cargando: espera")
    x = m(550, 400); x.estado = "interactive"
    revisa(!E.yaReacciono(x, pasado: 0.8), "a medio armar: espera el mínimo")
}
// 3 · cada cuánto se mira
revisa(E.primeraMirada < 1 && E.otraMirada(pasado: 2, minimo: 1) == 0.2, "cada 0,2 s")
revisa(abs(0.9 + E.otraMirada(pasado: 0.9, minimo: 1) - 1) < 0.0001, "nunca se pasa del mínimo: igual o antes que hoy")

print(fallos == 0 ? "OK: las esperas de las pestañas" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
