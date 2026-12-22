// Pruebas de la isla con señal y batería (Alma/IslaAparatoReglas.swift; Hub Decisión 155): la señal de 0 a 3 con los mismos
// números que el Hub (AlmaIslaReglas.senalNivel), la batería en por ciento entero y solo se manda lo que cambia.
//   swiftc Alma/IslaAparatoReglas.swift Pruebas/IslaAparato/main.swift -o /tmp/islaaparato && /tmp/islaaparato
// Las corre el robot en cada PR (testflight.yml, «Probar la isla con batería y señal»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = IslaAparatoReglas

revisa(R.senalNivel(hayRed: false, conCortes: false, limitada: false, recienVolvio: false) == 0, "sin red: 0")
revisa(R.senalNivel(hayRed: true, conCortes: true, limitada: false, recienVolvio: true) == 1 && R.senalNivel(hayRed: true, conCortes: false, limitada: true, recienVolvio: false) == 1, "con cortes o limitada: 1")
revisa(R.senalNivel(hayRed: true, conCortes: false, limitada: false, recienVolvio: true) == 2, "recién volvió el internet: 2")
revisa(R.senalNivel(hayRed: true, conCortes: false, limitada: false, recienVolvio: false) == 3, "buena: 3 (también con datos del celular: no son «limitada»)")

let t0 = Date(timeIntervalSince1970: 1_000_000)
revisa(R.reciente(t0, ahora: t0.addingTimeInterval(59), dura: R.corteSeg) && !R.reciente(t0, ahora: t0.addingTimeInterval(61), dura: R.corteSeg) && !R.reciente(nil, ahora: t0, dura: 60), "un corte cuenta un minuto")
revisa(abs((R.faltan(t0, ahora: t0.addingTimeInterval(2), dura: R.estableSeg) ?? -1) - 18) < 0.001 && R.faltan(t0, ahora: t0.addingTimeInterval(21), dura: R.estableSeg) == nil && R.estableSeg == 20, "un solo reloj: cuánto falta para que la señal quede estable (20 s, como RespaldoReglas.estable)")

revisa(R.bateria(-1) == nil && R.bateria(.nan) == nil && R.bateria(0.844) == 84 && R.bateria(1) == 100 && R.bateria(0.005) == 1, "la batería en por ciento entero; sin dato, nil")
let p = R.paquete(nivel: 0.84, cargando: false, senal: 3)
revisa(p != nil && (p!.dic["bateria"] as? Int) == 84 && (p!.dic["cargando"] as? Bool) == false && (p!.dic["senal"] as? Int) == 3, "el paquete para AlmaIsla.aparato: { bateria, cargando, senal }")
revisa(R.paquete(nivel: -1, cargando: true, senal: 3) == nil, "sin batería no se manda nada (nunca una pila vacía)")
revisa(R.paquete(nivel: 0.5, cargando: false, senal: 9)?.senal == 3, "el nivel nunca pasa de 3")
let q = R.paquete(nivel: 0.841, cargando: false, senal: 3)
revisa(!R.debeMandar(p, q) && R.debeMandar(p, q, forzar: true) && R.debeMandar(nil, p) && R.debeMandar(p, R.paquete(nivel: 0.84, cargando: true, senal: 3)) && !R.debeMandar(p, nil), "solo se manda si cambia lo que se ve (o si la página lo pide)")
revisa(R.funcion == "AlmaIsla.aparato", "la función de la página es AlmaIsla.aparato (Hub js/alma-isla.js)")

if fallos > 0 { print("Fallaron \(fallos)"); exit(1) }
print("La isla con señal y batería: todo bien")
