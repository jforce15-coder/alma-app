// Pruebas de las tres formas del aviso (Alma/AvisoFormaReglas.swift; Hub Decisión 103; Juan, 17-dic-2026): C (solo el
// número) en una reunión, una llamada o el modo conferencia; B (el banner que cuelga de la isla) para la decisión que sale
// sola; A (la isla crece) solo al tocar; lo informativo nunca sale solo. Es la misma tabla que .github/notif-ajustes.js
// (bloque 13) revisa en js/sa-destino.js. Fuera de la app: el aviso en la isla con la forma B, en la Actividad viva, y la
// notificación de siempre si no hay ninguna. Corren solas, sin iOS:
//   swiftc Alma/AvisoFormaReglas.swift Alma/ActividadReglas.swift Alma/IslaFondoReglas.swift Alma/ProgresoReglas.swift Pruebas/AvisoForma/main.swift -o /tmp/avisoforma && /tmp/avisoforma
// Las corre el robot en cada PR (testflight.yml, «Probar las tres formas del aviso»).
import Foundation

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
    let p = F.aviso(id: "x", titulo: "t", linea: "", decide: true, los4: true, rol: nil, momento: conf, cuantos: 3, ahora: t0)
    revisa(p.pildora && F.corto(p) == "3", "en una reunión, la isla solo dice el número")
    revisa(F.corto(a) == "Decide", "la pastilla compacta: «Decide» a un lado, Alma viva al otro")
    revisa(IslaFondoReglas.holguraSensor >= 4, "la pastilla compacta deja margen hacia la camara: la ultima letra no queda bajo la isla")
    revisa(F.vigente(a, ahora: t0.addingTimeInterval(60)) && !F.vigente(a, ahora: t0.addingTimeInterval(F.dura + 1)), "se queda " + String(Int(F.dura / 60)) + " min y se va")
    let e = A.Estado(titulo: "Alma", linea: "", color: A.coral)
    revisa(F.conAviso(e, a, ahora: t0).aviso == a && F.conAviso(e, a, ahora: t0.addingTimeInterval(F.dura + 1)).aviso == nil, "la Actividad lo lleva mientras esté vigente")
    var conTodo = e; conTodo.aviso = a
    revisa(A.bytes(conTodo, tipo: .fondo) < A.bytesMax, "con el aviso, la Actividad sigue debajo de 4 KB")
}

// Hub Decisión 117: a la isla del iPhone solo va lo que pide algo
do {
    revisa(F.vaEnIsla(decide: true, isla: ""), "una decisión va a la isla")
    revisa(F.vaEnIsla(decide: false, isla: "accion"), "lo que pide algo (huésped escalado) va a la isla")
    revisa(!F.vaEnIsla(decide: false, isla: "progreso") && !F.vaEnIsla(decide: false, isla: ""), "«Cambio listo» y lo que solo se lee no van a la isla")
}

if fallos > 0 { print("✗ \(fallos) fallaron"); exit(1) }
print("Todo bien.")
