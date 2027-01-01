// Pruebas de las tres formas del aviso (Alma/AvisoFormaReglas.swift; Hub Decisión 103; Juan, 17-dic-2026): C (solo el
// número) en una reunión, una llamada o el modo conferencia; B (el banner que cuelga de la isla) para la decisión que sale
// sola; A (la isla crece) solo al tocar; lo informativo nunca sale solo. Es la misma tabla que .github/notif-ajustes.js
// (bloque 13) revisa en js/sa-destino.js. Fuera de la app: el aviso en la isla con la forma B, en la Actividad viva, y la
// notificación de siempre si no hay ninguna. Corren solas, sin iOS:
//   swiftc Alma/AvisoFormaReglas.swift Alma/ActividadReglas.swift Alma/IslaFondoReglas.swift Alma/ProgresoReglas.swift Pruebas/AvisoForma/main.swift -o /tmp/avisoforma && /tmp/avisoforma
// Las corre el robot en cada PR (testflight.yml, «Probar las tres formas del aviso»).
import Foundation
#if canImport(AppKit)
import AppKit
#endif

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = AvisoFormaReglas
typealias A = ActividadReglas
let t0 = Date(timeIntervalSince1970: 1_797_000_000)
let libre = F.Momento(), conf = F.Momento(conferencia: true), llamada = F.Momento(llamada: true), reunion = F.Momento(reunion: true)

// Dentro de la app: la misma tabla que forma() en js/sa-destino.js
do {
    revisa(F.forma(hay: true, decide: true, sola: true, momento: libre) == .banner, "una decisión que sale sola, en cualquier pantalla: B (el banner)")
    revisa(F.forma(hay: true, decide: true, sola: true, momento: conf) == .pildora, "en el modo conferencia: C (solo el número)")
    revisa(F.forma(hay: true, decide: true, sola: true, momento: llamada) == .pildora, "en una llamada: C")
    revisa(F.forma(hay: true, decide: true, sola: true, momento: reunion) == .pildora, "en una pantalla de reunión: C")
    revisa(F.forma(hay: true, decide: false, sola: true, momento: libre) == .pildora, "lo informativo nunca es banner")
    revisa(F.forma(hay: true, decide: false, momento: libre) == .pildora, "lo informativo: el número")
    revisa(F.forma(hay: true, decide: true, tocado: true, momento: libre) == .isla, "tocar: A (la isla crece)")
    revisa(F.forma(hay: true, decide: true, tocado: true, momento: conf) == .isla, "en una reunión, tocar el número también abre A")
    revisa(F.forma(hay: true, decide: false, tocado: true, momento: libre) == .isla, "lo informativo, al tocarlo: A")
    revisa(F.forma(hay: false, decide: false, tocado: true, momento: libre) == .pildora, "sin mensaje no hay nada que abrir")
    revisa(F.forma(hay: true, decide: true, sola: false, momento: libre) == .pildora, "una decisión que abreSola no dejó salir (ya vista o callada): el número")
    revisa(F.noMolestar(conf) && F.noMolestar(llamada) && F.noMolestar(reunion) && !F.noMolestar(libre), "no molestar = reunión, llamada o conferencia")
}

// Fuera de la app: la isla del iPhone
do {
    revisa(F.forma(hay: true, decide: true, momento: libre, appAbierta: false, actividadViva: true) == .banner, "fuera, una decisión: B en la isla")
    revisa(F.forma(hay: true, decide: false, momento: libre, appAbierta: false, actividadViva: true) == .banner, "fuera, todo mensaje de Alma va con el mismo banner (Juan: «este mismo estilo»)")
    revisa(F.forma(hay: true, decide: true, momento: conf, appAbierta: false, actividadViva: true) == .pildora, "fuera, en una reunión: solo el número")
    revisa(F.forma(hay: true, decide: true, momento: libre, appAbierta: false, actividadViva: false) == .sistema, "fuera, sin Actividad viva: la notificación de siempre")
    revisa(F.forma(hay: true, decide: true, tocado: true, momento: libre, appAbierta: false, actividadViva: true) == .banner, "fuera no hay toque: tocar abre la app (ahí, A)")
    revisa(F.donde(vivas: [.encargo, .fondo, .progreso]) == .fondo, "va con Alma en segundo plano (ahí Alma está viva)")
    revisa(F.donde(vivas: [.musica, .encargo]) == .encargo && F.donde(vivas: []) == nil, "si no, en la que más importa; sin ninguna, en ninguna")
}

// El aviso: corto, sin datos privados, con Los 4 cuando es suyo, y vence
do {
    let a = F.aviso(id: "av:q2:1797000000", titulo: "Un huésped más esta noche", linea: "Llama al +502 5555 1234 o escribe a nadie@x.com",
                    decide: true, los4: false, rol: 2, momento: libre, cuantos: 1, ahora: t0)
    revisa(a.de == "Decisión" && a.decide && !a.pildora, "una decisión: «Decisión», como el banner B")
    revisa(!a.linea.contains("5555") && !a.linea.contains("@"), "sin teléfonos ni correos (la pantalla bloqueada la ve cualquiera)")
    revisa(a.los4 && a.rol == 2, "con el rol de uno de Los 4, salen Los 4 con el suyo resaltado")
    revisa(F.aviso(id: "x", titulo: "", linea: "", decide: false, los4: false, rol: 9, momento: libre, cuantos: 0, ahora: t0).rol == nil, "un rol fuera de 0…3 no cuenta")
    revisa(a.ruta == "/alma/inicio.html?ver=noti:av:q2:1797000000" && A.destino(URL(string: F.enlace(a))!) == .pagina(a.ruta), "tocarlo abre ESE mensaje en el inicio (la forma A)")
    revisa(F.ruta(id: "av:<script>") == nil && F.ruta(id: "") == nil, "un id raro no se vuelve enlace")
    revisa(a.entra && a.entraHasta == t0.addingTimeInterval(F.entraS), "entra \(Int(F.entraS)) s")
    let p = F.aviso(id: "x", titulo: "t", linea: "", decide: true, los4: true, rol: nil, momento: conf, cuantos: 3, ahora: t0)
    revisa(p.pildora && !p.entra, "en una reunión, la isla solo dice el número")
    revisa(F.vigente(a, ahora: t0.addingTimeInterval(60)) && !F.vigente(a, ahora: t0.addingTimeInterval(F.dura + 1)), "se queda " + String(Int(F.dura / 60)) + " min y se va")
    let e = A.Estado(titulo: "Alma", linea: "", color: A.coral)
    revisa(F.conAviso(e, a, ahora: t0).aviso == a && F.conAviso(e, a, ahora: t0.addingTimeInterval(F.dura + 1)).aviso == nil, "la Actividad lo lleva mientras esté vigente")
    var conTodo = e; conTodo.aviso = a
    revisa(A.bytes(conTodo, tipo: .fondo) < A.bytesMax, "con el aviso, la Actividad sigue debajo de 4 KB")
}

// La forma chica (Juan, 24-dic-2026: «Ya nunca se miran los 4… el texto no sale completo, se mira cortado»)
do {
    let e0 = A.Estado(titulo: "Alma", linea: "", color: A.coral)
    func con(_ a: A.Aviso?) -> A.Estado { var x = e0; x.aviso = a; return x }
    func av(_ d: Bool, los4: Bool = false, m: F.Momento = libre, n: Int = 1, entra: Bool = true) -> A.Aviso {
        F.aviso(id: "x", titulo: String(repeating: "Un título larguísimo ", count: 9), linea: "", decide: d, los4: los4, rol: nil, momento: m, cuantos: n, entra: entra, ahora: t0)
    }
    revisa(F.chica(con(nil)) == .reposo(pendientes: 0), "sin avisos: Los 4 solos")
    revisa(F.chica(con(av(true))) == .aviso(.decide) && F.chica(con(av(false, los4: true))) == .aviso(.teToca) && F.chica(con(av(false))) == .aviso(.paraTi), "un aviso que entra: una palabra, por largo que sea su título")
    revisa(F.chica(con(F.yaEntro(av(true, n: 3)))) == .reposo(pendientes: 3), "después: Los 4 con el número")
    revisa(F.chica(con(av(true, m: conf, n: 2))) == .reposo(pendientes: 2), "en una reunión no entra: solo el número")
    var toca = e0; toca.teToca = true
    revisa(F.chica(toca) == .reposo(pendientes: 1), "«Te toca» sin aviso: Los 4 con un 1")
    for n in [1, 9, 40] { revisa(IslaFondoReglas.ancho(.compacta) * F.escalaLos4(pendientes: n) + F.aireNumero + F.circuloNumero <= F.ladoChico + 0.001, "Los 4 y su número (\(F.numero(n))) caben en un lado") }
    revisa(IslaFondoReglas.ancho(.compacta) <= F.ladoChico && F.numero(0).isEmpty && F.numero(10) == "9+", "Los 4 solos también caben")
    // con la app dormida, la isla vuelve a pintarse sola
    let a = av(true)
    revisa(F.seVeHasta(a) == a.entraHasta && F.seVeHasta(F.yaEntro(a)) == a.hasta, "iOS la repinta cuando el aviso deja de entrar y cuando se va")
    revisa(F.enLaIsla(con(a), vieja: false, ahora: t0).aviso?.entra == true && F.enLaIsla(con(a), vieja: true, ahora: t0.addingTimeInterval(F.entraS)).aviso?.entra == false, "a los \(Int(F.entraS)) s vuelven Los 4 aunque la app no despierte")
    revisa(F.enLaIsla(con(F.yaEntro(a)), vieja: true, ahora: a.hasta).aviso == nil, "a su hora se va solo: ninguno se queda pegado")
    var r = a; r.reservado = true
    revisa(F.bloqueado(a) == a && F.bloqueado(r).titulo == F.sinDecir && F.bloqueado(r).linea.isEmpty && F.bloqueado(r).ruta == a.ruta, "«solo desbloqueado»: la pantalla bloqueada no dice de qué es")
    // la forma media: entero o cortado entre palabras
    revisa(a.titulo.count <= F.tituloMax && a.titulo.hasSuffix("largo…") == false && !a.titulo.contains("largu…"), "el título largo se corta entre palabras")
    revisa(F.entero("La reserva de esta noche necesita tu respuesta", max: F.tituloMax) == "La reserva de esta noche necesita tu respuesta", "un título de 46 letras sale entero (antes se cortaba a 28)")
}

// Cuándo entra: lo urgente siempre, los iguales se juntan, los seguidos suman
do {
    func llega(_ p: F.Pendientes, _ id: String, _ t: String, urgente: Bool = false, m: F.Momento = libre, _ s: TimeInterval) -> (pendientes: F.Pendientes, entra: Bool) {
        F.llega(p, id: id, texto: t, urgente: urgente, momento: m, ahora: t0.addingTimeInterval(s))
    }
    let a = llega(.init(), "av:q2:1797000000", "Una", 0)
    revisa(a.entra && a.pendientes.lista.count == 1, "el primero entra")
    let b = llega(a.pendientes, "av:q2:1797000900", "Una, otra vez", 1200)
    revisa(!b.entra && b.pendientes.lista.count == 1, "el mismo aviso más tarde no entra ni suma")
    let c = llega(a.pendientes, "av:q9:1797000060", "Otra", 60)
    revisa(!c.entra && c.pendientes.lista.count == 2, "otro al minuto: suma sin entrar")
    revisa(llega(c.pendientes, "av:q3:1797000070", "Urgente", urgente: true, 70).entra, "lo urgente entra siempre")
    revisa(!llega(c.pendientes, "av:q3:1797000070", "Urgente", urgente: true, m: conf, 70).entra, "menos en no molestar")
    revisa(llega(c.pendientes, "av:q4:1797000700", "Nueva", F.entreEntradas).entra, "pasado el rato, entra otra vez")
    revisa(F.urgente(nivel: "time-sensitive") && !F.urgente(nivel: "active") && !F.urgente(nivel: ""), "urgente es lo que el push marca así")
}

// Los 4 en la forma chica: el avance se ve en su animación
do {
    let ag = (0 ..< 4).map { A.Agente(rol: ["coordinador", "buscador", "navegador", "revisor"][$0], nombre: "N", color: 1, activo: $0 == 2, trabajando: $0 == 2) }
    let e1 = A.encargo(ag, teToca: nil, hechos: 1)!, e2 = A.encargo(ag, teToca: nil, hechos: 2)!, tt = A.encargo(ag, teToca: (rol: "navegador", frase: "f"), hechos: 2)!
    revisa(F.los4(.encargo, e1).modo == .trabajando && F.los4(.encargo, e2).giro - F.los4(.encargo, e1).giro == IslaFondoReglas.pasoGiro, "cada paso hecho los gira un cuarto de vuelta")
    revisa(F.los4(.encargo, tt).encendidos == [false, false, true, false] && F.los4(.encargo, tt).modo == .reposo, "«Te toca»: en fila, con el que te necesita encendido")
    revisa(F.donde(vivas: [.notas]) == nil && F.donde(vivas: [.notas, .musica]) == .musica, "un mensaje nunca tapa «Tomando notas»")
    revisa(F.donde(vivas: [.mando]) == nil && F.donde(vivas: [.mando, .musica]) == .musica, "ni el Parar de Alma usando el iPhone")
    revisa(A.Tipo.allCases.allSatisfy { F.los4($0, e1).encendidos.count == 4 }, "siempre son 4")
    revisa(F.conLos4(.fondo) && F.conLos4(.encargo) && F.conLos4(.progreso) && !F.conLos4(.musica) && !F.conLos4(.llamada), "la música y la llamada llevan su dato")
}

// Un día cargado: 14 horas, 40 avisos que piden algo (uno de cada cuatro repite, 3 urgentes). Cuánto se ven Los 4.
do {
    let dia = 14 * 3600, avisos = (0 ..< 40).map { i in (s: i * dia / 40 + (i * 7919) % 900, id: "av:q\(i % 4 == 3 ? i - 1 : i):\(1_797_000_000 + i)", urgente: i % 13 == 5) }
    var p = F.Pendientes(), hastaAntes = -1, hastaAhora = -1, antes = 0, ahora = 0, i = 0
    for s in 0 ..< dia {
        while i < avisos.count, avisos[i].s <= s {
            hastaAntes = s + 30 * 60   // la regla de antes: 30 min en la forma chica, y cada uno empezaba de nuevo
            let l = F.llega(p, id: avisos[i].id, texto: avisos[i].id, urgente: avisos[i].urgente, momento: libre, ahora: t0.addingTimeInterval(TimeInterval(s)))
            p = l.pendientes
            if l.entra { hastaAhora = s + Int(F.entraS) }
            i += 1
        }
        if s >= hastaAntes { antes += 1 }
        if s >= hastaAhora { ahora += 1 }
    }
    let pct: (Int) -> Double = { Double($0) * 100 / Double(dia) }
    print(String(format: "  Los 4 a la vista: antes %.1f %%, ahora %.1f %%", pct(antes), pct(ahora)))
    revisa(pct(antes) < 15 && pct(ahora) > 98, "en un día cargado, Los 4 se ven casi todo el tiempo")
    revisa(p.lista.count == 30, "y no se pierde ninguno: quedan los 30 distintos en el número")
}

#if canImport(AppKit)
do {   // en la Mac: con la letra del iPhone, ninguna palabra sale cortada
    let letra = NSFont.systemFont(ofSize: CGFloat(F.letraPalabra), weight: .semibold), cifra = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(F.letraNumero), weight: .bold)
    for x in F.Palabra.allCases {
        let w = Double((x.rawValue as NSString).size(withAttributes: [.font: letra]).width)
        revisa(w <= F.palabraMax && F.palabraMax <= F.ladoChico, String(format: "«%@» mide %.1f pt y cabe entera", x.rawValue, w))
    }
    revisa(Double(("9+" as NSString).size(withAttributes: [.font: cifra]).width) <= F.circuloNumero, "«9+» cabe en su círculo")
}
#endif

// Hub Decisión 117: a la isla del iPhone solo va lo que pide algo
do {
    revisa(F.vaEnIsla(decide: true, isla: ""), "una decisión va a la isla")
    revisa(F.vaEnIsla(decide: false, isla: "accion"), "lo que pide algo (huésped escalado) va a la isla")
    revisa(!F.vaEnIsla(decide: false, isla: "progreso") && !F.vaEnIsla(decide: false, isla: ""), "«Cambio listo» y lo que solo se lee no van a la isla")
}

if fallos > 0 { print("✗ \(fallos) fallaron"); exit(1) }
print("Todo bien.")
