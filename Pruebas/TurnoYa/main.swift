import Foundation

// El turno al momento (Hub Decisión 079): uno a la vez, 3 repeticiones, y se corta sin sesión o en segundo plano.
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { if !ok { fallos += 1; print("FALLA: " + que) } }

// 1 · la señal
do {
    var t = TurnoYa()
    revisa(t.llego(false, puede: true) == .nada && !t.ocupado, "sin turno no se pide nada")
    revisa(t.llego(true, puede: true) == .pedir(vuelta: 1), "con turno se pide ya")
    revisa(t.contesto(vuelta: 1, reintenta: nil, puede: true) == .nada && !t.ocupado, "sin respuesta no se repite")
    revisa(t.llego(true, puede: true) == .pedir(vuelta: 2), "la señal siguiente vuelve a pedir, sin límite por minuto")
    revisa(t.contesto(vuelta: 2, reintenta: 0, puede: true) == .nada, "reintenta_s 0: nada")
}
// 2 · nunca dos a la vez
do {
    var t = TurnoYa()
    _ = t.llego(true, puede: true)
    revisa(t.llego(true, puede: true) == .nada && t.llego(true, puede: true) == .nada, "con uno en camino no sale otro")
    revisa(t.contesto(vuelta: 1, reintenta: 0, puede: true) == .pedir(vuelta: 2), "al terminar, lo anotado se pide una vez")
    revisa(t.contesto(vuelta: 2, reintenta: 0, puede: true) == .nada, "y solo una vez")
}
// 3 · repetir, máximo 3 veces
do {
    var t = TurnoYa()
    _ = t.llego(true, puede: true)
    var veces = 0
    while case .repetir(let en, let v) = t.contesto(vuelta: 1, reintenta: 5, puede: true) {
        veces += 1
        revisa(en == 5 && v == 1, "a los segundos que dijo el Hub")
        revisa(t.llego(true, puede: true) == .nada, "esperando la repetición tampoco sale otro")
        revisa(t.toca(vuelta: v, puede: true), "llegada la hora, se pide")
        if veces > 9 { break }
    }
    revisa(veces == 3, "se repite 3 veces como mucho (\(veces))")
    revisa(!t.ocupado, "después de las 3 queda libre y no insiste")
    revisa(TurnoYa.espera(0.1) == 1 && TurnoYa.espera(9_999) == 30, "la espera va de 1 a 30 s")
}
// 4 · se corta
do {
    var t = TurnoYa()
    revisa(t.llego(true, puede: false) == .nada && !t.ocupado, "sin sesión o al fondo no se pide")
    guard case .pedir(let v) = t.llego(true, puede: true) else { fatalError("no pidió") }
    _ = t.contesto(vuelta: v, reintenta: 5, puede: true)
    revisa(!t.toca(vuelta: v, puede: false) && !t.ocupado, "se cerró la sesión mientras esperaba: no se pide")
    guard case .pedir(let v2) = t.llego(true, puede: true) else { fatalError("no pidió") }
    t.cortar()
    revisa(!t.toca(vuelta: v2, puede: true), "al fondo se corta la repetición, aunque la app vuelva antes")
    guard case .pedir(let v3) = t.llego(true, puede: true) else { fatalError("no pidió") }
    revisa(t.contesto(vuelta: v2, reintenta: 5, puede: true) == .nada && t.ocupado && v3 != v2, "la respuesta de un pedido cortado no toca al nuevo")
    _ = t.llego(true, puede: true)
    revisa(t.contesto(vuelta: v3, reintenta: 0, puede: false) == .nada && !t.ocupado && !t.otro, "al fondo tampoco sale lo anotado")
}
// 5 · lo que se lee de la respuesta
revisa(TurnoYa.turno(["ok": true, "turno": true]) && !TurnoYa.turno(["ok": true]) && !TurnoYa.turno(nil), "un Hub de antes no trae turno: nada cambia")
revisa(!TurnoYa.turno(["ok": false, "turno": true]), "si el Hub dijo que no, no hay turno")
revisa(TurnoYa.reintenta(["reintenta_s": 5]) == 5 && TurnoYa.reintenta([:]) == nil, "reintenta_s")

print(fallos == 0 ? "OK: el turno al momento" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
