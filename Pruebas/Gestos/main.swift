// Pruebas de los Gestos con la mano (Alma/GestosReglas.swift), con puntos de la mano inventados.
//   swiftc Alma/GestosReglas.swift Pruebas/Gestos/main.swift -o /tmp/gestos && /tmp/gestos
// Las corre el robot en cada PR (testflight.yml, «Probar gestos»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias G = Gestos
typealias Forma = [G.Punto: (Double, Double)]

// MARK: - Manos inventadas (en palmas, con la muñeca en 0,0 y los dedos hacia arriba)

let base: Forma = [.muneca: (0, 0), .indiceBase: (-0.35, 0.95), .medioBase: (0, 1.0), .anularBase: (0.3, 0.95), .meniqueBase: (0.55, 0.8),
                   .medioPIP: (0, 1.5), .medioPunta: (0, 1.95), .anularPIP: (0.36, 1.4), .anularPunta: (0.42, 1.78),
                   .meniquePIP: (0.68, 1.15), .meniquePunta: (0.8, 1.45)]
func con(_ f: Forma, _ cambios: Forma) -> Forma { f.merging(cambios) { _, b in b } }
/// La palma a la cámara: los cinco dedos estirados.
let abierta = con(base, [.indicePIP: (-0.42, 1.4), .indicePunta: (-0.5, 1.8), .pulgarIP: (-0.75, 0.55), .pulgarPunta: (-0.95, 0.75)])
/// Pellizco claro: la punta del índice tocando la del pulgar (los otros tres estirados, como un «ok»).
let pellizco = con(base, [.indicePIP: (-0.45, 1.35), .indicePunta: (-0.55, 1.15), .pulgarIP: (-0.7, 0.75), .pulgarPunta: (-0.6, 1.1)])
/// Casi pellizco: los dedos cerca pero no juntos (0,36 palmas): ni entra ni suelta (histéresis).
let casi = con(pellizco, [.pulgarPunta: (-0.85, 0.95)])
/// Los dedos ya separados (0,57 palmas), con el índice todavía doblado: suelta el pellizco, pero no es mano abierta.
let separada = con(pellizco, [.pulgarPunta: (-0.95, 0.75)])
/// Un puño: el pulgar sobre el índice doblado. Las puntas cerca, pero no es pellizco.
let puno = con(base, [.indicePIP: (-0.4, 1.2), .indicePunta: (-0.3, 0.7), .pulgarIP: (-0.5, 0.6), .pulgarPunta: (-0.25, 0.75),
                      .medioPIP: (0, 1.2), .medioPunta: (0.05, 0.7), .anularPIP: (0.3, 1.15), .anularPunta: (0.3, 0.7),
                      .meniquePIP: (0.5, 1.0), .meniquePunta: (0.45, 0.65)])

/// La mano en la imagen: muñeca en (cx, cy), palma de `l` altos de imagen.
func mano(_ f: Forma, cx: Double = 0.5, cy: Double = 0.3, l: Double = 0.2, aspecto: Double = 1, conf: Double = 0.9,
          punto: Double = 0.9, quitar: G.Punto? = nil, tapado: G.Punto? = nil) -> G.Mano {
    var p: [G.Punto: G.P] = [:]
    for (k, v) in f where k != quitar {
        p[k] = G.P(x: cx + v.0 * l / aspecto, y: cy + v.1 * l, confianza: k == tapado ? 0.15 : punto)
    }
    return G.Mano(puntos: p, confianza: conf, aspecto: aspecto)
}
func cerca(_ a: Double?, _ b: Double, _ e: Double = 0.02) -> Bool { a.map { abs($0 - b) <= e } ?? false }

// MARK: - La mano: entera, con confianza, ni lejos ni pegada

revisa(G.valida(mano(abierta)) && G.valida(mano(pellizco)), "una mano entera y clara cuenta")
revisa(cerca(G.palma(mano(pellizco)), 0.2), "la palma mide lo que debe (muñeca → base del medio)")
revisa(cerca(G.palma(mano(pellizco, aspecto: 288.0 / 352.0)), 0.2), "con la imagen más angosta que alta, la palma mide lo mismo (en altos)")
revisa(!G.valida(mano(pellizco, l: 0.03)), "mano lejos: no cuenta")
revisa(!G.valida(mano(pellizco, tapado: .indicePunta)), "mano tapada (un dedo con confianza baja): no cuenta")
revisa(!G.valida(mano(pellizco, quitar: .pulgarPunta)), "mano sin un punto: no cuenta")
revisa(!G.valida(mano(pellizco, cy: 0.0)), "mano cortada por el borde de la imagen: no cuenta")
revisa(!G.valida(mano(pellizco, conf: 0.3)), "mano con confianza baja: no cuenta")
revisa(!G.valida(mano(abierta, cy: 0.05, l: 0.95)), "mano pegada a la cámara: no cuenta")

// MARK: - Qué hace la mano

revisa(G.forma(mano(pellizco), enPellizco: false) == .pellizco, "pellizco claro: pellizco")
revisa(G.forma(mano(pellizco, l: 0.08), enPellizco: false) == .pellizco, "el mismo pellizco con la mano más lejos: igual (se mide en palmas)")
revisa(G.forma(mano(casi), enPellizco: false) == .otra, "casi pellizco: no empieza")
revisa(G.forma(mano(casi), enPellizco: true) == .pellizco, "casi pellizco mientras ya pellizcas: sigue (histéresis)")
revisa(G.forma(mano(separada), enPellizco: true) == .separada, "los dedos separados mientras pellizcas: soltando")
revisa(G.forma(mano(separada), enPellizco: false) == .otra, "los dedos separados con el índice doblado: nada")
revisa(G.forma(mano(abierta), enPellizco: false) == .abierta, "la palma con los cinco dedos estirados: mano abierta")
revisa(G.forma(mano(abierta, aspecto: 288.0 / 352.0), enPellizco: false) == .abierta, "mano abierta también con la imagen angosta")
revisa(G.forma(mano(puno), enPellizco: false) == .otra, "un puño (el pulgar sobre el índice doblado): no es pellizco")

// MARK: - Cuál mano cuenta

let izq = mano(pellizco, cx: 0.3), der = mano(abierta, cx: 0.75)
revisa(G.elegir([izq, der], anterior: nil) == nil, "dos manos sin una que se venía siguiendo: ninguna")
revisa(G.elegir([izq, der], anterior: izq.puntos[.muneca]) == izq, "dos manos: la que se venía siguiendo")
revisa(G.elegir([izq, mano(abierta, cx: 0.75, l: 0.03)], anterior: nil) == izq, "una mano clara y otra lejos al fondo: la clara")
revisa(G.elegir([], anterior: nil) == nil, "sin manos: ninguna")

// MARK: - En el tiempo (Vision 6 veces por segundo)

let dt = 1.0 / 6
func correr(_ d: inout G.Detector, _ manos: [G.Mano], desde: Double, hasta: Double) -> [(Double, G.Evento)] {
    var r: [(Double, G.Evento)] = []
    var i = 0
    while true {
        let t = desde + Double(i) * dt
        if t > hasta + 1e-9 { break }
        if let e = d.paso(manos, t: t) { r.append((t, e)) }
        i += 1
    }
    return r
}
/// Un solo evento `e`, en el primer cuadro desde `a` (Vision mira cada `dt`).
func uno(_ ev: [(Double, G.Evento)], _ e: G.Evento, desde a: Double) -> Bool {
    guard ev.count == 1, ev[0].1 == e else { return false }
    let t: Double = ev[0].0
    return t >= a - 1e-9 && t < a + dt
}

var d = G.Detector()
var ev = correr(&d, [mano(pellizco)], desde: 0, hasta: dt * 2)
revisa(uno(ev, .empieza, desde: dt * 2), "pellizco estable 0,25 s: empieza (al tercer cuadro, no antes)")
revisa(d.pellizcando, "y queda pellizcando")
ev = correr(&d, [mano(casi)], desde: 0.5, hasta: 1.5)
revisa(ev.isEmpty && d.pellizcando, "los dedos se aflojan un poco (casi pellizco): sigue escuchando")
ev = correr(&d, [mano(separada)], desde: 1.6, hasta: 1.6)
ev += correr(&d, [mano(pellizco)], desde: 1.6 + dt, hasta: 2.2)
revisa(ev.isEmpty && d.pellizcando, "se separan un instante y vuelven: no suelta")
ev = correr(&d, [mano(separada)], desde: 2.5, hasta: 3.0)
revisa(uno(ev, .suelta, desde: 2.8), "separados 0,3 s: suelta (y se manda)")
revisa(!d.pellizcando, "y ya no pellizca")

d = G.Detector()
ev = correr(&d, [mano(casi)], desde: 0, hasta: 3)
revisa(ev.isEmpty, "casi pellizco todo el rato: nunca empieza")
d = G.Detector()
ev = correr(&d, [mano(pellizco)], desde: 0, hasta: dt)
ev += correr(&d, [mano(puno)], desde: dt * 2, hasta: 1)
revisa(ev.isEmpty, "un pellizco de 0,17 s (un roce): no empieza")
d = G.Detector()
ev = correr(&d, [mano(puno)], desde: 0, hasta: 3)
revisa(ev.isEmpty, "un puño sostenido: nada")
d = G.Detector()
ev = correr(&d, [mano(pellizco, l: 0.03)], desde: 0, hasta: 3)
revisa(ev.isEmpty, "pellizco con la mano lejos: nada")
d = G.Detector()
ev = correr(&d, [mano(pellizco, tapado: .pulgarPunta)], desde: 0, hasta: 3)
revisa(ev.isEmpty, "pellizco con la mano tapada: nada")
d = G.Detector()
ev = correr(&d, [mano(pellizco, cx: 0.3), mano(pellizco, cx: 0.75)], desde: 0, hasta: 3)
revisa(ev.isEmpty, "dos manos pellizcando a la vez: nada")

// Pellizcando, aparece otra mano: sigue la tuya.
d = G.Detector()
_ = correr(&d, [mano(pellizco, cx: 0.3)], desde: 0, hasta: 0.5)
ev = correr(&d, [mano(pellizco, cx: 0.3), mano(abierta, cx: 0.75)], desde: 0.5 + dt, hasta: 2)
revisa(ev.isEmpty && d.pellizcando, "pellizcando, entra otra mano: sigue con la tuya")
// La mano se va de la imagen: suelta a los 0,6 s.
ev = correr(&d, [], desde: 2 + dt, hasta: 3.5)
revisa(uno(ev, .suelta, desde: 2 + dt + 0.6), "pellizcando, la mano sale de la imagen: suelta a los 0,6 s")

// Mano abierta: calla una vez por gesto.
d = G.Detector()
ev = correr(&d, [mano(abierta)], desde: 0, hasta: 3)
revisa(uno(ev, .callar, desde: 0.6), "mano abierta 0,6 s: Alma se calla (una sola vez aunque la sostengas)")
ev = correr(&d, [mano(puno)], desde: 3 + dt, hasta: 3.5)
ev += correr(&d, [mano(abierta)], desde: 3.5 + dt, hasta: 4.5)
revisa(ev.count == 1 && ev[0].1 == .callar, "se cierra y se vuelve a abrir: calla otra vez")
d = G.Detector()
ev = correr(&d, [mano(abierta)], desde: 0, hasta: 0.4)
ev += correr(&d, [mano(puno)], desde: 0.4 + dt, hasta: 0.6)
ev += correr(&d, [mano(abierta)], desde: 0.6 + dt, hasta: 1.0)
revisa(ev.isEmpty, "abierta 0,4 s, cerrada y abierta otro poco: no calla (no llegó a 0,6 s seguidos)")

// Al soltar el pellizco la mano queda abierta: no calla a Alma justo cuando va a responder.
d = G.Detector()
_ = correr(&d, [mano(pellizco)], desde: 0, hasta: 1)
ev = correr(&d, [mano(abierta)], desde: 1 + dt, hasta: 4)
revisa(ev.count == 1 && ev[0].1 == .suelta, "soltar el pellizco abriendo la mano: suelta y no calla")
ev = correr(&d, [], desde: 4 + dt, hasta: 4.5)
ev += correr(&d, [mano(abierta)], desde: 4.5 + dt, hasta: 5.5)
revisa(ev.count == 1 && ev[0].1 == .callar, "la mano se va y vuelve abierta: ahí sí calla")

// Un hueco de cámara (pausa): lo que se venía viendo ya no vale.
d = G.Detector()
_ = d.paso([mano(pellizco)], t: 0)
_ = d.paso([mano(pellizco)], t: dt)
revisa(d.paso([mano(pellizco)], t: 2) == nil && !d.pellizcando, "tras un hueco de 2 s el pellizco empieza a contar de nuevo")
// Apagar a media escucha: se olvida (lo dicho no se manda).
d = G.Detector()
_ = correr(&d, [mano(pellizco)], desde: 0, hasta: 0.5)
revisa(d.reiniciar() && !d.pellizcando, "apagar mientras pellizcas: avisa que se estaba pellizcando y se olvida")
// Un pellizco eterno se suelta solo.
d = G.Detector()
ev = correr(&d, [mano(pellizco)], desde: 0, hasta: G.pellizcoMax + 0.5)
revisa(ev.count == 2 && ev[1].1 == .suelta, "un pellizco de más de \(Int(G.pellizcoMax)) s se suelta solo")

// MARK: - Cuándo están activos

let k = G.Condiciones(conectado: true, alFrente: true, ajuste: true, permiso: true, calor: 0)
revisa(G.activos(k), "estabilizador conectado, Alma a la vista y el ajuste encendido: activos")
var k2 = k; k2.conectado = false
revisa(!G.activos(k2) && G.porQueNo(k2) == "el estabilizador no está conectado", "sin estabilizador: apagados")
k2 = k; k2.alFrente = false
revisa(!G.activos(k2), "Alma al fondo: apagados (iOS no deja la cámara)")
k2 = k; k2.ajuste = false
revisa(!G.activos(k2) && G.porQueNo(k2) == "«Gestos con la mano» está apagado", "el ajuste apagado: apagados")
k2 = k; k2.permiso = false
revisa(!G.activos(k2), "sin permiso de cámara: apagados")
k2 = k; k2.permiso = nil
revisa(G.activos(k2), "el permiso sin preguntar: se pide al encender")
k2 = k; k2.calor = 2
revisa(G.activos(k2), "tibio o caliente: siguen")
k2 = k; k2.calor = 3
revisa(!G.activos(k2), "muy caliente: apagados")
revisa(G.Condiciones().ajuste, "el ajuste viene encendido de fábrica")

// MARK: - Qué hace cada gesto con la voz

revisa(G.alEmpezar(voz: "hablando", calle: false, conferencia: false) == .habloYo, "con la conversación abierta: hablo yo")
revisa(G.alEmpezar(voz: "hablando", calle: true, conferencia: true) == .habloYo, "la conversación manda aunque haya Modo calle o conferencia")
revisa(G.alEmpezar(voz: "conectando", calle: false, conferencia: false) == .nada, "la llamada se está abriendo: nada (ya te escucha)")
revisa(G.alEmpezar(voz: "lista", calle: false, conferencia: false) == .dictar, "sin conversación: escucha mientras sostienes")
revisa(G.alEmpezar(voz: "apagada", calle: false, conferencia: false) == .dictar, "con la voz apagada también")
revisa(G.alEmpezar(voz: "lista", calle: true, conferencia: false) == .botonCalle, "con el Modo calle: su botón del caminante")
revisa(G.alEmpezar(voz: "lista", calle: false, conferencia: true) == .nada, "en conferencia: nada (ella tiene el micrófono y su «Alma»)")
revisa(G.alSoltar("  ¿Qué tengo hoy?  ", instruccion: false) == .conversar("¿Qué tengo hoy?"), "al soltar: lo dicho abre la conversación")
revisa(G.alSoltar("Apaga las luces", instruccion: true) == .instruccion("Apaga las luces"), "en Modo instrucción: va como instrucción")
revisa(G.alSoltar("   ", instruccion: false) == .nada && G.alSoltar("…", instruccion: false) == .nada, "sin palabras: no se manda nada")
revisa(!G.notaCallar.isEmpty && !G.notaHabloYo.isEmpty && G.respondeAhora.hasPrefix("("), "las notas para Alma existen")

// MARK: - Gestos en la pantalla (la página decide; la app solo pasa los puntos)

let pg = G.paraPagina(mano(abierta, cx: 0.5, cy: 0.3))
revisa(pg?.count == 30, "a la página: los 15 puntos, x e y (30 números)")
revisa(cerca(pg?[0], 0.5, 0.001) && cerca(pg?[1], 0.7, 0.001), "a la página: la muñeca primero y con el origen arriba (y = 1 − y)")
revisa(G.Punto.allCases.count == 15 && G.Punto.allCases[0] == .muneca && G.Punto.allCases[3] == .indicePunta,
       "el orden es el mismo que el de la página (Hub js/sa-gestos-reglas.js, PUNTOS)")
revisa((pg ?? []).allSatisfy { v in (v * 1000).rounded() / 1000 == v } && pg != nil, "a la página: redondeados a milésimas")
revisa(G.paraPagina(mano(abierta, tapado: .indicePunta)) == nil && G.paraPagina(mano(abierta, l: 0.03)) == nil,
       "una mano tapada o muy lejos no va a la página")
let dosManos = [mano(abierta, cx: 0.3), mano(abierta, cx: 0.7)]
revisa(G.manoPagina(dosManos, anterior: nil) == nil, "dos manos sin una que se venía siguiendo: ninguna va a la página")
revisa(cerca(G.manoPagina(dosManos, anterior: G.P(x: 0.7, y: 0.3, confianza: 1))?.puntos.first, 0.7, 0.001),
       "con una que se venía siguiendo: va esa")
revisa(G.manoPagina([mano(abierta, aspecto: 288.0 / 352.0)], anterior: nil)?.aspecto == 0.818, "el aspecto de la imagen va con la mano")
revisa(G.callaConManoAbierta(pantalla: false) && !G.callaConManoAbierta(pantalla: true),
       "con Tu equipo a la vista la mano abierta entra un nivel (no calla a Alma); sin pantalla, la calla")
revisa(G.pantallaCadaCuadros == 1, "con pantalla la mano se busca en cada cuadro")

print(fallos == 0 ? "Gestos: todo bien." : "Gestos: \(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
