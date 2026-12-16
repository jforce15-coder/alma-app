// Pruebas de la isla con Alma en segundo plano (Alma/IslaFondoReglas.swift; Juan, 16-dic-2026): a la izquierda Alma viva, a
// la derecha Los 4, en fila y juntos descansando y girando en un círculo del tamaño de la roca cuando trabajan; qué va en la
// compacta, la mínima, la expandida y la pantalla bloqueada; los relojes del sistema que la mueven solos (el aro de Alma y la
// estela de Los 4) y cada cuánto la cambia la app. Corren solas, sin iOS:
//   swiftc Alma/ActividadReglas.swift Alma/IslaFondoReglas.swift Pruebas/IslaFondo/main.swift -o /tmp/islafondo && /tmp/islafondo
// Las corre el robot en cada PR (testflight.yml, «Probar la isla en segundo plano»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = IslaFondoReglas
typealias A = ActividadReglas
let t0 = Date(timeIntervalSince1970: 1_797_000_000)
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.01) -> Bool { abs(a - b) <= e }

func agente(_ rol: String, trabajando: Bool = false, paso: String = "") -> A.Agente {
    A.Agente(rol: rol, nombre: rol.prefix(1).uppercased() + rol.dropFirst(), color: 0, activo: trabajando, trabajando: trabajando, paso: paso)
}
let quietos = ["coordinador", "buscador", "navegador", "revisor"].map { agente($0) }
var trabajan = quietos
trabajan[2] = agente("navegador", trabajando: true, paso: "Busca hoteles en Antigua")

// Reposo o trabajando, y su forma
do {
    revisa(F.modo(quietos) == .reposo && F.forma(.reposo) == .fila, "descansando: los 4 en fila")
    revisa(F.modo(trabajan) == .trabajando && F.forma(.trabajando) == .circulo, "uno trabaja: los 4 en círculo")
    var activo = quietos; activo[1] = A.Agente(rol: "buscador", nombre: "Buscador", color: 0, activo: true, trabajando: false)
    revisa(F.modo(activo) == .reposo, "con un encargo abierto pero sin trabajar (entre paso y paso), descansan")
}

// Qué va en cada presentación
do {
    for p in [F.Presentacion.compacta, .expandida, .bloqueada] {
        revisa(F.piezas(p, .reposo) == (.alma, .los4) && F.piezas(p, .trabajando) == (.alma, .los4), "\(p.rawValue): Alma a la izquierda, Los 4 a la derecha")
    }
    revisa(F.piezas(.minima, .trabajando) == (nil, .los4), "mínima trabajando: Los 4 girando")
    revisa(F.piezas(.minima, .reposo) == (.alma, nil), "mínima descansando: Alma viva")
    revisa(A.dato(.fondo) == .los4 && A.icono(.fondo) == "almaViva", "la Actividad fondo: Alma viva a la izquierda y Los 4 a la derecha")
    revisa(!A.Tipo.fondo.dePagina, "solo la pone la app (una página no puede)")
}

// Dónde va cada uno: la fila juntos, el círculo del tamaño de la roca
do {
    for p in F.Presentacion.allCases {
        let d = F.diametroRoca(p), h = F.alto(p)
        let fila = (0 ..< 4).map { F.posicion($0, .fila, p) }
        let rf = F.radio(.fila, p)
        let pasos = zip(fila, fila.dropFirst()).map { $0.1.x - $0.0.x }
        revisa(fila.allSatisfy { $0.y == 0 } && pasos.allSatisfy { cerca($0, pasos[0]) && $0 > 2 * rf }, "\(p.rawValue): la fila, juntos a la misma distancia y sin tocarse (nunca 2 y 2)")
        revisa(cerca(fila.map { $0.x }.reduce(0, +), 0), "\(p.rawValue): la fila centrada en su caja")
        if p != .minima {
            revisa(fila.allSatisfy { abs($0.x) + rf <= F.ancho(p) / 2 + 0.01 } && 2 * rf <= h, "\(p.rawValue): la fila cabe en su caja")
        }
        let circ = (0 ..< 4).map { F.posicion($0, .circulo, p) }
        let rc = F.radio(.circulo, p)
        revisa(circ.allSatisfy { cerca(($0.x * $0.x + $0.y * $0.y).squareRoot() + rc, d / 2, 0.05) }, "\(p.rawValue): el círculo del tamaño de la roca (\(d) pt), cada uno entero adentro")
        revisa(cerca(circ.map { $0.x }.reduce(0, +), 0) && cerca(circ.map { $0.y }.reduce(0, +), 0), "\(p.rawValue): gira en su mismo lugar (el centro de la caja)")
        revisa(d <= F.ancho(p) + 0.01 && d <= max(F.alto(p), F.ladoAlma(p)) + 0.01, "\(p.rawValue): el círculo no se sale de la caja")
    }
    revisa(F.posicion(0, .circulo, .compacta).y < 0 && F.posicion(1, .circulo, .compacta).x > 0, "el Coordinador arriba y los demás en el sentido del reloj")
    revisa(F.ancho(.compacta) <= 44, "la compacta no se ensancha de más (\(F.ancho(.compacta)) pt)")
    revisa(F.diametroRoca(.compacta) == F.ladoAlma(.compacta) * F.rocaEnLado, "el círculo mide lo mismo que la roca que dibuja la isla")
    revisa(F.posicion(-3, .fila, .compacta) == F.posicion(0, .fila, .compacta) && F.posicion(9, .fila, .compacta) == F.posicion(3, .fila, .compacta), "fuera de 0…3 no se sale")
}

// El giro: un cuarto de vuelta cada paso, nunca para atrás, y en fila en una vuelta entera
do {
    revisa(F.giro(.trabajando, desde: t0, ahora: t0, base: 0) == 0, "empieza donde estaba")
    revisa(F.giro(.trabajando, desde: t0, ahora: t0.addingTimeInterval(F.cadaGiro * 3 + 0.5), base: 0) == 270, "3 pasos: tres cuartos de vuelta")
    revisa(F.giro(.trabajando, desde: t0, ahora: t0.addingTimeInterval(F.cadaGiro - 0.1), base: 720) == 720, "entre paso y paso no se mueve (lo mueve la isla al llegar el cambio)")
    revisa(F.giro(.reposo, desde: nil, ahora: t0, base: 450) == 720, "al descansar terminan su vuelta (450 → 720): la fila no gira para atrás")
    revisa(F.giro(.reposo, desde: nil, ahora: t0, base: 720) == 720, "ya en vuelta entera, se quedan")
    revisa(F.giro(.trabajando, desde: t0, ahora: t0.addingTimeInterval(F.cadaGiro), base: 450) == 810, "vuelven a trabajar desde la vuelta entera")
    revisa(F.giro(.trabajando, desde: t0, ahora: t0.addingTimeInterval(-50), base: 0) == 0, "con la hora para atrás no gira al revés")
    revisa(F.giro(.reposo, desde: nil, ahora: t0, base: .nan) == 0 && F.giro(.reposo, desde: nil, ahora: t0, base: -90) == 0, "sin números raros")
    var g = 0.0, ok = true
    for s in 0 ..< 40 { let n = F.giro(.trabajando, desde: t0, ahora: t0.addingTimeInterval(Double(s)), base: 0); ok = ok && n >= g; g = n }
    revisa(ok, "el giro nunca baja")
    revisa(F.vuelta == F.cadaGiro * 4, "una vuelta entera en 4 pasos (\(F.vuelta) s)")
}

// La estela y el aro: relojes del sistema que avanzan solos
do {
    let e = F.estela(desde: t0, ahora: t0.addingTimeInterval(F.vuelta + 1))
    revisa(e.lowerBound == t0.addingTimeInterval(F.vuelta) && e.upperBound == t0.addingTimeInterval(2 * F.vuelta), "la estela: una vuelta entera por vuelta del círculo, empezando con el primer paso")
    let a0 = F.aro(desde: t0, ahora: t0.addingTimeInterval(1))
    let a1 = F.aro(desde: t0, ahora: t0.addingTimeInterval(F.aroPeriodo + 1))
    revisa(!a0.vacia && a1.vacia && a0.rango.upperBound == a1.rango.lowerBound, "el aro de Alma se llena en una vuelta y se vacía en la siguiente (nunca salta)")
    revisa(F.escalaAlma(vuelta: a0.vuelta) != F.escalaAlma(vuelta: a1.vuelta) && F.escalaAlma(vuelta: 0) <= 1 + F.respira, "Alma respira un poco en cada vuelta")
    let raro = F.aro(desde: t0, ahora: t0.addingTimeInterval(-30))
    revisa(raro.rango.lowerBound <= raro.rango.upperBound && raro.vuelta == 0, "con la hora para atrás, el rango nunca queda al revés")
}

// Cada cuánto la cambia la app (lo justo: nada de bucles)
do {
    revisa(F.cada(.trabajando) == F.cadaGiro && F.cada(.reposo) == F.aroPeriodo, "trabajando, un cambio por paso; descansando, uno por vuelta del aro")
    revisa(F.cadaGiro >= 2 && F.aroPeriodo >= 8, "nunca más de un cambio cada 2 s (iOS anima cada cambio en hasta 2 s)")
    revisa(3600 / F.cadaGiro <= 1800 && 3600 / F.aroPeriodo <= 400, "como mucho \(Int(3600 / F.cadaGiro)) cambios por hora trabajando y \(Int(3600 / F.aroPeriodo)) descansando")
    let p1 = F.proxima(.reposo, aroDesde: t0, giroDesde: nil, ahora: t0.addingTimeInterval(3))
    revisa(p1 == t0.addingTimeInterval(F.aroPeriodo), "descansando: la próxima vuelta del aro")
    let p2 = F.proxima(.trabajando, aroDesde: t0, giroDesde: t0.addingTimeInterval(1), ahora: t0.addingTimeInterval(2))
    revisa(p2 == t0.addingTimeInterval(1 + F.cadaGiro), "trabajando: el próximo paso del giro")
    let p3 = F.proxima(.reposo, aroDesde: t0, giroDesde: nil, ahora: t0.addingTimeInterval(F.aroPeriodo))
    revisa(p3 > t0.addingTimeInterval(F.aroPeriodo), "justo en el borde, la próxima es la siguiente (nunca ahora mismo)")
    revisa(A.cadaCuanto(.fondo) < F.cadaGiro, "ActividadReglas deja pasar cada paso del giro")
}

// Lo que va a la isla
do {
    let r = F.estado(quietos, aroDesde: t0, giroDesde: nil, giroBase: 0, ahora: t0.addingTimeInterval(4))
    revisa(r.titulo == "Alma" && r.linea == "Contigo en segundo plano" && r.color == A.coral, "descansando: «Alma · Contigo en segundo plano»")
    revisa(r.fondo?.modo == .reposo && r.fondo?.estelaDesde == nil && r.fondo?.trabajan == [false, false, false, false], "descansando: sin estela, nadie trabaja")
    revisa(r.enlace.contains("tipo=fondo") && A.destino(URL(string: r.enlace)!) == .app, "el toque vuelve a Alma")
    let w = F.estado(trabajan, aroDesde: t0, giroDesde: t0, giroBase: 0, ahora: t0.addingTimeInterval(F.cadaGiro * 2 + 0.2))
    revisa(w.titulo == "Los 4 trabajan" && w.linea == "Navegador · Busca hoteles en Antigua", "trabajando: quién y su paso")
    revisa(w.giro == 180 && w.fondo?.estelaDesde == t0 && w.fondo?.trabajan == [false, false, true, false], "trabajando: medio giro tras 2 pasos, con su estela")
    revisa(A.destino(URL(string: w.enlace)!) == .sesiones, "trabajando, el toque abre Los 4")
    var privado = trabajan; privado[2].paso = "Escribe a juan@ejemplo.com el código 482913"
    let pv = F.estado(privado, aroDesde: t0, giroDesde: t0, giroBase: 0, ahora: t0)
    revisa(!pv.linea.contains("@") && !pv.linea.contains("482913"), "la pantalla bloqueada no muestra correos ni códigos")
    revisa(A.bytes(w, tipo: .fondo) < A.bytesMax / 2, "cabe de sobra en los 4 KB de Apple (\(A.bytes(w, tipo: .fondo)) bytes)")
    let ida = try! JSONDecoder().decode(A.Estado.self, from: JSONEncoder().encode(w))
    revisa(ida == w, "va y vuelve igual (Codable)")
    var viejo = A.Estado(titulo: "x", linea: "y", color: 1); viejo.fondo = nil
    let sinFondo = String(data: try! JSONEncoder().encode(viejo), encoding: .utf8) ?? ""
    revisa(!sinFondo.contains("fondo"), "las demás Actividades no llevan nada de esto")
}

// Cuándo vive, cuánto se queda y qué va primero
do {
    revisa(F.empezar(audioActivo: true, yaViva: false) && !F.empezar(audioActivo: false, yaViva: false) && !F.empezar(audioActivo: true, yaViva: true), "se empieza al irse si el audio mantiene viva a Alma, una sola")
    revisa(F.quitar(appActiva: true, audioActivo: true) && F.quitar(appActiva: false, audioActivo: false) && !F.quitar(appActiva: false, audioActivo: true), "se quita al volver o al soltar el audio")
    revisa(A.relevancia(.fondo, teToca: false) > A.relevancia(.llamada, teToca: false) && A.relevancia(.fondo, teToca: false) > A.relevancia(.encargo, teToca: false), "en la isla, Alma viva y Los 4 antes que la llamada y el encargo")
    revisa(A.relevancia(.fondo, teToca: false) < A.relevancia(.moment, teToca: false) && A.relevancia(.fondo, teToca: false) < A.relevancia(.encargo, teToca: true), "«Te toca» y la cuenta del Moment le ganan")
    revisa(A.quedaTrasTerminar(.fondo) == 0, "al volver se va enseguida")
    revisa(A.vence(.fondo, ahora: t0, fin: nil).map { $0.timeIntervalSince(t0) <= 300 } == true, "sin la app que la cambie se ve vieja pronto")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
