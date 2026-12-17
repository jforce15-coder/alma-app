// Pruebas del Mapa del Coordinador (Alma/Los4MapaReglas.swift; Hub Decisión 079): las 4 pantallas por fila, lo que
// dice cada fila, los destellos entre una vista y otra, el destello del Coordinador y el arranque rápido.
//   swiftc Alma/Los4MapaReglas.swift Pruebas/Los4Mapa/main.swift -o /tmp/mapa4 && /tmp/mapa4
// Las corre el robot en cada PR (testflight.yml, «Probar el Mapa del Coordinador»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias M = Los4MapaReglas

// 1 · ¿necesita a Juan?
revisa(M.necesita(["pide": ["que": "Pagar la cita."]]) == "Necesita tu sí: Pagar la cita", "pide su sí, sin el punto final")
revisa(M.necesita(["pausa": ["aviso": "Escribe tu código"]]) == "Te toca a ti: Escribe tu código", "una pausa: te toca a ti")
revisa(M.necesita(["espera": "pago"]) == "Necesita tu sí para pagar", "un pago espera su sí")
revisa(M.necesita(nil) == "" && M.necesita(["estado": "trabajando"]) == "", "sin nada pendiente: nada")
// Juan, 17-dic-2026: los cuatro «pedían pagar» a la vez: el Hub manda compra: null y JSONSerialization lo vuelve NSNull.
revisa(M.necesita(["estado": "libre", "compra": NSNull(), "pide": NSNull(), "pausa": NSNull()]) == "", "compra: null (NSNull) no es un pago")
revisa(M.necesita(["compra": ["que": "Lámpara.", "sitio": "tienda.test", "monto": 14, "moneda": "USD"]]) == "Necesita tu sí para pagar: Lámpara · US$ 14 · en tienda.test",
       "el pago dice qué se paga, cuánto y dónde")

// 2 · las pantallas con plan
let v1: [String: Any] = [
    "agentes": [["rol": "buscador", "estado": "trabajando", "sitio": "google.com"]],
    "mapa": ["pedido": "a", "plan": "x", "partes": [
        ["id": "p1", "rol": "buscador", "aparato": "ipad", "que": "Buscar A", "estado": "hecha"],
        ["id": "p2", "rol": "buscador", "aparato": "iphone", "que": "Buscar B", "estado": "tomada"],
        ["id": "p3", "rol": "navegador", "aparato": "safari", "que": "Abrir", "estado": "libre"]]]]
let b = M.pantallas(v1, rol: "buscador")
revisa(b.count == 4, "siempre 4 pantallas por fila")
revisa(b[0] == M.Pantalla(sitio: "iPad", titulo: "Buscar A", e: .listo, parte: "p1"), "lo hecho queda listo con su aparato")
revisa(b[1].e == .trabaja && b[1].sitio == "google.com", "la que trabaja muestra el sitio donde va")
revisa(b[2].e == .vacia && b[3].e == .vacia, "lo que falta se rellena con pantallas vacías")
revisa(M.pantallas(v1, rol: "navegador")[0].e == .cola, "una parte libre está en la cola")
revisa(M.pantallas([:], rol: "revisor").allSatisfy { $0.e == .vacia }, "sin datos: 4 vacías")

// 3 · la ventana de 4
let seis: [[String: Any]] = ["hecha", "hecha", "hecha", "tomada", "libre", "libre"].enumerated().map { k, e in
    ["id": "q\(k)", "rol": "revisor", "que": "Parte \(k)", "estado": e] }
let w = M.pantallas(["mapa": ["partes": seis]], rol: "revisor")
revisa(w.map { $0.parte } == ["q2", "q3", "q4", "q5"], "con más de 4, lo primero sin terminar a la vista y lo último hecho a su izquierda")

// 4 · sin plan: lo último que hizo y lo de ahora
let hist: [[String: Any]] = (1...5).map { ["que": "Hecho \($0)", "tipo": "Buscó"] }
let s1 = M.pantallas(["agentes": [["rol": "navegador", "estado": "trabajando", "paso": "Abriendo la página.", "hist": hist]]], rol: "navegador")
revisa(s1.map { $0.titulo } == ["Hecho 3", "Hecho 2", "Hecho 1", "Abriendo la página"], "sin plan: 3 de su historia y lo de ahora al final")
revisa(s1[3].e == .trabaja && s1[0].e == .listo, "lo de ahora trabaja, la historia está lista")

// 5 · si necesita a Juan, su pantalla se marca
let v2: [String: Any] = ["agentes": [["rol": "buscador", "estado": "trabajando", "pide": ["que": "Entrar"]]],
                         "mapa": ["partes": [["id": "p1", "rol": "buscador", "que": "Buscar", "estado": "tomada"]]]]
revisa(M.pantallas(v2, rol: "buscador")[0].e == .toca, "la pantalla que trabaja pasa a «te toca»")

// 6 · lo que dice cada fila
revisa(M.ahora(nil) == "Libre", "sin agente: libre")
revisa(M.ahora(["estado": "trabajando", "paso": "Busco el sitio."]) == "Busco el sitio", "trabajando: su paso")
revisa(M.ahora(["estado": "durmiendo"]) == "Esperando" && M.ahora(["estado": "terminado"]) == "Terminó", "esperando y terminó")
revisa(M.ahora(["estado": "trabajando", "pide": [:]]) == "Necesita tu sí", "lo que necesita de Juan va primero")

// 7 · los destellos
let m0: [String: Any] = ["mapa": ["pedido": "a", "alma": [1], "partes": [
    ["id": "p1", "rol": "buscador", "estado": "libre"], ["id": "p2", "rol": "navegador", "estado": "libre"]]]]
revisa(M.envios(antes: nil, ahora: m0).map { $0.k } == ["a-c", "c-buscador", "c-navegador"], "pedido nuevo: Alma al Coordinador y el Coordinador a cada fila")
let m1: [String: Any] = ["mapa": ["pedido": "a", "alma": [1], "partes": [
    ["id": "p1", "rol": "buscador", "estado": "hecha"], ["id": "p2", "rol": "navegador", "estado": "tomada"]]]]
let e1 = M.envios(antes: m0, ahora: m1)
revisa(e1 == [M.Envio(k: "b-n", rol: "navegador"), M.Envio(k: "c-navegador", rol: "navegador")], "el Buscador termina y pasa al Navegador; el Navegador toma su parte")
revisa(M.envios(antes: m1, ahora: m1).isEmpty, "sin cambios, sin destellos")
revisa(M.envios(antes: m0, ahora: [:]).isEmpty, "sin mapa, sin destellos")

// 8 · el destello del Coordinador
revisa(M.coord([:]) == M.Coord(texto: "Libre", piensa: false, quieto: true), "sin pedido descansa")
revisa(M.coord(["mapa": ["plan": "", "coord": ["suyo": true]]]) == M.Coord(texto: "Pensando el plan", piensa: true, quieto: false), "sin plan piensa")
revisa(M.coord(["mapa": ["plan": "x"], "agentes": [["rol": "coordinador", "paso": "Plan: tres partes"]]]).texto == "Reparte el trabajo", "con plan reparte")
revisa(M.coord(["mapa": ["plan": "x"], "agentes": [["rol": "coordinador", "paso": "Le paso la búsqueda al Buscador."]]]).texto == "Le paso la búsqueda al Buscador", "su paso, sin punto")

// 9 · las decisiones
let dec: [[String: Any]] = (1...8).map { ["t": "D\($0)", "rol": "buscador", "de": $0 == 8 ? "alma" : "coordinador"] }
let vd: [String: Any] = ["mapa": ["decisiones": dec]]
revisa(M.decisiones(vd, esPad: true).count == 6, "en el iPad, las últimas 6")
let ul = M.decisiones(vd, esPad: false)
revisa(ul.count == 1 && ul[0].t == "D8" && ul[0].alma, "en el iPhone, solo la última (y se sabe si vino de Alma)")

// 10 · el arranque rápido
let t0 = Date(timeIntervalSince1970: 1_000_000)
let va: [String: Any] = ["mapa": ["arrancar": true]]
revisa(!M.arrancar(["mapa": [:]], ultimo: nil, ahora: t0), "sin la señal del Hub, no arranca")
revisa(M.arrancar(va, ultimo: nil, ahora: t0), "con la señal, la primera vez arranca")
revisa(!M.arrancar(va, ultimo: t0, ahora: t0.addingTimeInterval(30)), "no lo pide dos veces en un minuto")
revisa(M.arrancar(va, ultimo: t0, ahora: t0.addingTimeInterval(61)), "pasado el minuto, lo pide otra vez")

print(fallos == 0 ? "OK: Mapa del Coordinador" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
