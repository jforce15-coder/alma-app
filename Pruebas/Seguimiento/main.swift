// Pruebas del seguimiento con la cámara (Alma/SeguimientoReglas.swift).
//   swiftc Alma/SeguimientoReglas.swift Pruebas/Seguimiento/main.swift -o /tmp/seguimiento && /tmp/seguimiento
// Las corre el robot en cada PR (testflight.yml, «Probar el seguimiento»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double?, _ b: Double, _ e: Double = 0.01) -> Bool { a.map { abs($0 - b) <= e } ?? false }
typealias R = Seguimiento.Recuadro
let campo = (ancho: 50.0, alto: 64.0)

/// Un recuadro de 0,3 x 0,4 con el centro en (cx, cy).
func caja(_ cx: Double, _ cy: Double, _ w: Double = 0.3, _ h: Double = 0.4) -> R { R(x: cx - w / 2, y: cy - h / 2, ancho: w, alto: h) }

// MARK: - El recuadro

revisa(cerca(caja(0.5, 0.5).centroX, 0.5) && cerca(caja(0.7, 0.2).centroY, 0.2), "el centro del recuadro")
revisa(!R(x: .nan, y: 0, ancho: 0.2, alto: 0.2).valido && !R(x: 0, y: 0, ancho: 0, alto: 0.2).valido, "un recuadro sin datos o vacío no vale")
revisa(cerca(Seguimiento.iou(caja(0.5, 0.5), caja(0.5, 0.5)), 1), "el mismo recuadro: se encima del todo")
revisa(Seguimiento.iou(caja(0.2, 0.5), caja(0.8, 0.5)) == 0, "lejos: no se enciman")

// MARK: - Elegir a la persona

let chica = caja(0.15, 0.5, 0.1, 0.15), grande = caja(0.55, 0.5, 0.35, 0.5)
revisa(Seguimiento.elegir([chica, grande], anterior: nil) == grande, "la primera vez: la más grande y al medio (la de enfrente)")
let ladoGrande = caja(0.95, 0.5, 0.36, 0.5), medio = caja(0.5, 0.5, 0.32, 0.45)
revisa(Seguimiento.elegir([ladoGrande, medio], anterior: nil) == medio, "parecidas: gana la del medio")
let otra = caja(0.2, 0.5)
revisa(Seguimiento.elegir([otra, caja(0.62, 0.5)], anterior: caja(0.6, 0.5)) == caja(0.62, 0.5), "después: la que se parece a la de antes, no otra persona")
revisa(Seguimiento.elegir([caja(0.1, 0.1, 0.1, 0.1)], anterior: caja(0.8, 0.8, 0.1, 0.1)) == nil, "nadie se parece: nil (sigue el rastreador, no salta)")
revisa(Seguimiento.elegir([], anterior: nil) == nil, "sin candidatos: nadie")

// MARK: - Orientación y campo

revisa(Seguimiento.orientacion(.vertical) == 5 && Seguimiento.orientacion(.verticalAlReves) == 7, "vertical: leftMirrored; al revés: rightMirrored")
revisa(Seguimiento.orientacion(.horizontalIzquierda) == 4 && Seguimiento.orientacion(.horizontalDerecha) == 2, "horizontal: downMirrored y upMirrored")
let cv = Seguimiento.campo(fovSensor: 60, largo: 640, corto: 480, vertical: true)
revisa(cerca(cv.alto, 60) && cv.ancho < 60 && cv.ancho > 40, "vertical: el alto es el campo del sensor y el ancho el lado corto")
let ch = Seguimiento.campo(fovSensor: 60, largo: 640, corto: 480, vertical: false)
revisa(cerca(ch.ancho, 60) && cerca(ch.alto, cv.ancho), "horizontal: al revés")
revisa(cerca(Seguimiento.campo(fovSensor: .nan, largo: 0, corto: 0, vertical: false).ancho, 60), "sin datos del sensor: 60° de fábrica")
let e = Seguimiento.error(caja(0.7, 0.4), campo: campo)
revisa(cerca(e.rumbo, 10) && cerca(e.altura, -6.4), "el error en grados: a la derecha de la imagen (en espejo) = girar a la izquierda; abajo = bajar")

// MARK: - El control: zona muerta, límite, suavizado

var c = Seguimiento.Control()
var t = 0.0
var o = c.paso(caja(0.55, 0.5), campo: campo, t: t)   // 2,5° fuera: dentro de la zona muerta
revisa(o == nil && !c.corrigiendo, "dentro de la zona muerta: no gira")
t += 0.1
o = c.paso(caja(0.7, 0.5), campo: campo, t: t)         // 10° fuera
revisa(c.corrigiendo && o != nil && (o?.yaw ?? 0) > 0 && (o?.yaw ?? 0) < Seguimiento.kNormal * 10, "fuera de la zona: gira, suave (el suavizado no salta a todo de una)")
var antes = o?.yaw ?? 0
var crece = true
for _ in 0..<6 { t += 0.1; if let x = c.paso(caja(0.7, 0.5), campo: campo, t: t) { crece = crece && x.yaw >= antes - 1e-9; antes = x.yaw } }
revisa(crece && cerca(antes, Seguimiento.kNormal * 10, 1.0), "se acerca a k × error (\(antes)°/s)")
var c2 = Seguimiento.Control()
var tope = 0.0, topeSport = 0.0
for i in 0..<40 {
    guard let x = c2.paso(caja(0.98, 0.98), campo: campo, t: Double(i) * 0.1) else { continue }
    let v = (x.yaw * x.yaw + x.pitch * x.pitch).squareRoot()
    if c2.sport { topeSport = max(topeSport, v) } else { tope = max(tope, v) }
}
revisa(tope <= Seguimiento.velMaxNormal + 0.1 && tope > 30, "lejísimos: nunca más rápido que \(Seguimiento.velMaxNormal)°/s (\(tope))")
revisa(topeSport <= Seguimiento.velMaxSport + 0.2, "en Sport, nunca más rápido que \(Seguimiento.velMaxSport)°/s (\(topeSport))")
// ya está al medio: se calma bajo la zona de salida y manda «quieto»
var ultima: Seguimiento.Orden?
for _ in 0..<15 { t += 0.1; if let x = c.paso(caja(0.51, 0.5), campo: campo, t: t) { ultima = x } }
revisa(!c.corrigiendo && ultima == Seguimiento.Orden(yaw: 0, pitch: 0), "al medio: deja de girar y manda quieto una vez")
t += 0.1
revisa(c.paso(caja(0.51, 0.5), campo: campo, t: t) == nil, "quieto: no repite órdenes (no gasta Bluetooth)")
// no más de 10 órdenes por segundo
var c3 = Seguimiento.Control()
var n = 0
for i in 0..<100 { if c3.paso(caja(0.8, 0.5 + 0.2 * sin(Double(i) / 5)), campo: campo, t: Double(i) * 0.01) != nil { n += 1 } }
revisa(n <= 13 && n >= 9, "unas 10 órdenes por segundo, no más (\(n))")
// girando parejo, repite la orden cada ~0,3 s aunque no cambie
var c4 = Seguimiento.Control()
var veces: [Double] = []
for i in 0..<40 { if c4.paso(caja(0.8, 0.5), campo: campo, t: Double(i) * 0.1) != nil { veces.append(Double(i) * 0.1) } }
let tarde = veces.filter { $0 > 2 }
revisa(tarde.count >= 4 && tarde.count <= 8, "girando parejo: repite cada ~\(Seguimiento.reenviar) s (\(tarde.count) en 2 s)")

// MARK: - Los signos: los de la calibración y el que aprende

var cs = Seguimiento.Control(signoRumbo: -1, signoAltura: 1)
var oSig: Seguimiento.Orden?
for i in 0..<3 { oSig = cs.paso(caja(0.7, 0.7), campo: campo, t: Double(i) * 0.1) ?? oSig }
revisa((oSig?.yaw ?? 0) < 0 && (oSig?.pitch ?? 0) > 0, "usa los signos de la calibración (yaw al revés)")
// Un eje que va al revés: la pantalla gira para el otro lado y el sujeto se aleja; el control lo nota y da vuelta el signo.
var cr = Seguimiento.Control()
var rumboPantalla = 0.0
let sujeto = 12.0
var tt = 0.0
var yawMandado = 0.0
for _ in 0..<40 {
    tt += 0.1
    rumboPantalla += -yawMandado * 0.1            // el estabilizador de verdad responde al revés
    let err = sujeto - rumboPantalla
    if let x = cr.paso(caja(0.5 + err / campo.ancho, 0.5), campo: campo, t: tt) { yawMandado = x.yaw }
}
revisa(cr.vueltas >= 1 && cr.signoRumbo == -1, "aprende que el yaw va al revés (vueltas \(cr.vueltas))")
revisa(abs(sujeto - rumboPantalla) < Seguimiento.zonaEntra + 1, "y termina mirando al sujeto (falta \(String(format: "%.1f", sujeto - rumboPantalla))°)")
// Con el signo bien, no lo da vuelta.
var cb = Seguimiento.Control()
var rp = 0.0
var ym = 0.0
for i in 0..<40 {
    rp += ym * 0.1
    if let x = cb.paso(caja(0.5 + (15 - rp) / campo.ancho, 0.5), campo: campo, t: Double(i + 1) * 0.1) { ym = x.yaw }
}
revisa(cb.vueltas == 0 && abs(15 - rp) < Seguimiento.zonaEntra, "con el signo bien: no lo cambia y llega")

// MARK: - Sport solo

// El mundo de mentira: el sujeto camina a 40°/s alrededor y la pantalla gira con lo que se manda.
var cp = Seguimiento.Control()
var tp = 0.0, angulo = 0.0, pantalla = 0.0, yawP = 0.0
func pasoMundo(_ mueve: Double) {
    tp += 0.1; angulo += mueve; pantalla += yawP * 0.1
    if let y = cp.paso(caja(0.5 + (angulo - pantalla) / campo.ancho, 0.5), campo: campo, t: tp) { yawP = y.yaw }
}
for _ in 0..<15 { pasoMundo(4) }
revisa(cp.sport, "el sujeto se mueve rápido (40°/s): pasa a Sport (\(String(format: "%.0f", cp.velSujeto))°/s)")
for _ in 0..<10 { pasoMundo(0) }
revisa(cp.sport, "un momento quieto no lo saca de Sport (histéresis)")
for _ in 0..<30 { pasoMundo(0) }
revisa(!cp.sport && abs(angulo - pantalla) < Seguimiento.zonaEntra, "calmo más de \(Seguimiento.sportSaleTras) s: vuelve a normal, mirando al sujeto")
var cn = Seguimiento.Control()
for i in 0..<30 { _ = cn.paso(caja(0.5 + 0.004 * Double(i), 0.5), campo: campo, t: Double(i) * 0.1) }
revisa(!cn.sport, "despacio: nunca Sport")

// MARK: - Perder a la persona y volver al centro

var cl = Seguimiento.Control()
for i in 0..<10 { _ = cl.paso(caja(0.8, 0.5), campo: campo, t: Double(i) * 0.1) }
revisa(cl.siguiendo(0.9) && cl.conSujeto(0.9), "con persona: sigue (el centro del usuario espera)")
var paro: Seguimiento.Orden?
for i in 10..<20 { if let y = cl.paso(nil, campo: campo, t: Double(i) * 0.1) { paro = y } }
revisa(paro == Seguimiento.Orden(yaw: 0, pitch: 0), "la pierde: frena y se queda quieto")
revisa(!cl.conSujeto(2.0) && cl.siguiendo(2.0), "perdida hace poco: quieto, todavía no vuelve")
revisa(!cl.siguiendo(0.9 + Seguimiento.devolverTras + 0.2), "perdida más de \(Seguimiento.devolverTras) s: vuelve el control del centro")
var cq = Seguimiento.Control()
for i in 0..<5 { _ = cq.paso(caja(0.85, 0.5), campo: campo, t: Double(i) * 0.1) }
revisa(cq.parar() == Seguimiento.Orden(yaw: 0, pitch: 0) && cq.parar() == nil, "parar: manda quieto una vez")

// MARK: - La cabeza se suma sin que el seguimiento la corrija

var cc = Seguimiento.Control()
var oc: Seguimiento.Orden?
// La cabeza subió la pantalla 2,5°: el sujeto se ve 2,5° más abajo. No es un error del seguimiento.
let cab = Seguimiento.Extra(altura: 2.5, rumbo: 0, velAltura: 10, velRumbo: 0)
for i in 0..<5 { oc = cc.paso(caja(0.5, 0.5 - 2.5 / campo.alto), campo: campo, cabeza: cab, t: Double(i) * 0.1) ?? oc }
revisa(!cc.corrigiendo && cerca(oc?.pitch, 10, 0.11) && cerca(oc?.yaw, 0), "la cabeza va por delante y el seguimiento no la corrige")
var cf = Seguimiento.Control(signoRumbo: 1, signoAltura: -1)
let of = cf.paso(nil, campo: campo, cabeza: Seguimiento.Extra(altura: 1, rumbo: 0, velAltura: 8, velRumbo: 0), t: 0)
revisa(cerca(of?.pitch, -8, 0.11), "sin persona, la cabeza igual se mueve (con el signo de la calibración)")

// MARK: - Cuándo se enciende

var k = Seguimiento.Condiciones(conectado: true, interruptor: true, alFrente: true)
revisa(Seguimiento.encender(k), "con el estabilizador y Alma a la vista: se enciende, también sin llamada (Juan, 11-dic-2026)")
k.permiso = nil
revisa(Seguimiento.encender(k), "sin preguntar el permiso todavía: se enciende (iOS pregunta)")
var k2 = k
k2 = k; k2.conectado = false
revisa(!Seguimiento.encender(k2), "sin estabilizador: apagada")
k2 = k; k2.interruptor = false
revisa(!Seguimiento.encender(k2) && Seguimiento.porQueNo(k2)?.contains("Seguirme") == true, "con «Seguirme» apagado (el iconito): apagada")
k2 = k; k2.alFrente = false
revisa(!Seguimiento.encender(k2), "Alma minimizada o bloqueado: apagada (iOS no deja la cámara)")
k2 = k; k2.bajoConsumo = true
revisa(!Seguimiento.encender(k2), "Modo de bajo consumo: apagada")
k2 = k; k2.calor = 2
revisa(!Seguimiento.encender(k2), "caliente: apagada")
k2 = k; k2.calor = 1
revisa(Seguimiento.encender(k2), "tibio: sigue")
k2 = k; k2.permiso = false
revisa(!Seguimiento.encender(k2), "sin permiso de cámara: apagada")
k2 = k; k2.pantallas = true
revisa(!Seguimiento.encender(k2), "Calibrar abierto: apagada (Calibrar mueve el estabilizador)")

// MARK: - La medida

var m = Seguimiento.Medida()
var txt: String?
for i in 0...(12 * 31) { txt = m.cuadro(t: Double(i) / 12, ms: 6) ?? txt }
revisa(txt?.contains("12 cuadros/s") == true && txt?.contains("6 ms") == true, "la medida: cuadros por segundo y ms de Vision (\(txt ?? "nada"))")

print(fallos == 0 ? "Seguimiento: todo bien." : "Seguimiento: \(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
