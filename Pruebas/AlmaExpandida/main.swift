import Foundation

// Alma expandida (Decisión 227 del Hub): el gesto de dos dedos, el lugar de los ojos y el Cuadrito. Los mismos casos que
// .github/alma-expandida.js del Hub.
typealias R = AlmaExpandidaReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }

let W = 390.0, H = 844.0, b = R.Chica(d: 180, x: 195, y: 330), L = log(R.llena(W, H) / b.d)
let oR = Double(RocaTokens.Ojos.r), oY = Double(RocaTokens.Ojos.y)

/// Abre o junta de s0 a s1 en `dura` segundos y suelta. ve: el tamaño con que empieza.
func gesto(_ s0: Double, _ s1: Double, _ dura: Double, ve: Double = 1, pausa: Bool = true) -> (queda: Bool, g: R.Gesto, golpes: Int) {
    var g = R.empieza(s0: s0, ve: ve, L: L), golpes = 0, t = 0.0
    let n = max(2, Int(dura / 0.016))
    for i in 0...n { t = dura * Double(i) / Double(n); R.mueve(&g, s: s0 + (s1 - s0) * Double(i) / Double(n), t: t); if g.golpe { golpes += 1 } }
    if pausa { for i in 1...12 { R.mueve(&g, s: s1, t: t + Double(i) * 0.016) } }
    return (R.suelta(g), g, golpes)
}

// MARK: - El gesto
revisa(!gesto(100, 150, 0.4).queda, "antes de la raya, vuelve")
revisa(gesto(100, 230, 0.4).queda, "pasada la raya, se expande")
revisa(gesto(100, 230, 0.4).golpes == 1, "un solo toquecito al cruzar la raya")
do {
    var g = R.empieza(s0: 100, ve: 1, L: L), t = 0.0
    for s in stride(from: 100.0, through: 230, by: 5) { t += 0.016; R.mueve(&g, s: s, t: t) }
    revisa(g.arm, "armada con los dedos abiertos")
    for s in stride(from: 230.0, through: 120, by: -5) { t += 0.016; R.mueve(&g, s: s, t: t) }
    revisa(!g.arm && !R.suelta(g), "arrepentirse sin soltar vuelve")
}
do {
    var g = R.empieza(s0: 100, ve: 1, L: L), cambios = 0, t = 0.0
    for s in [160.0, 189, 191, 189, 191, 189, 191, 188, 192] { t += 0.016; R.mueve(&g, s: s, t: t); if g.golpe { cambios += 1 } }
    revisa(cambios <= 1, "no tiembla sobre la raya")
}
revisa(gesto(100, 165, 0.09, pausa: false).queda, "un tirón corto y rápido abre")
revisa(!gesto(100, 112, 0.04, pausa: false).queda, "un roce rápido no abre")
let llena = R.llena(W, H) / b.d
revisa(gesto(280, 260, 0.3, ve: llena).queda, "llena: juntar poquito se queda")
revisa(!gesto(280, 90, 0.3, ve: llena).queda, "llena: juntar de verdad vuelve")
for ve in [1.0, 1.1, 1.3] {
    var g = R.empieza(s0: 120, ve: ve, L: L); R.mueve(&g, s: 120, t: 0)
    revisa(abs(exp(g.q * L) - ve) / ve < 0.01, "agarrarla a media animación (\(ve)) no salta")
}

// MARK: - Lanzar a Alma (los casos de .github/alma-lanzar.js del Hub)
func dedo(_ puntos: [(Double, Double, Double)], arriba: Bool = true, abajo: Bool = true, y: Double = 330, pausa: Bool = true) -> (s: Int, g: R.Lanza) {
    var g = R.lanza(H: 844, y: y), t = 0.0, a = (0.0, 0.0)
    for p in puntos {
        let n = max(2, Int(p.2 / 0.016))
        for i in 1...n { t += p.2 / Double(n); R.lanzaMueve(&g, dx: a.0 + (p.0 - a.0) * Double(i) / Double(n), dy: a.1 + (p.1 - a.1) * Double(i) / Double(n), t: t, siArriba: arriba, siAbajo: abajo) }
        a = (p.0, p.1)
    }
    if pausa { for _ in 0..<12 { t += 0.016; R.lanzaMueve(&g, dx: a.0, dy: a.1, t: t, siArriba: arriba, siAbajo: abajo) } }
    return (R.lanzaSuelta(g), g)
}
revisa(dedo([(0, -50, 0.2)]).s == 0 && dedo([(0, 50, 0.2)]).s == 0, "lanzar corto rebota")
revisa(dedo([(0, -160, 0.3)]).s == -1 && dedo([(4, 160, 0.3)]).s == 1, "lanzar largo: arriba voz, abajo texto")
revisa(dedo([(0, 60, 0.08)], pausa: false).s == 1 && dedo([(0, 22, 0.04)], pausa: false).s == 0, "un tirón cuenta; un roce, no")
do { let r = dedo([(0, 60, 0.08)], pausa: false); revisa(R.lanzaSuelta(r.g, t: r.g.t! + 0.02) == 1 && R.lanzaSuelta(r.g, t: r.g.t! + 0.3) == 0, "si el dedo se para antes de soltar, ya no es un tirón") }
revisa(dedo([(0, 160, 0.3), (0, 10, 0.25)]).s == 0 && dedo([(0, -160, 0.3), (0, 160, 0.5)]).s == 1, "un dedo que cambia de idea: manda donde suelta")
revisa(dedo([(0, 130, 0.3), (190, 130, 0.3)]).s == 0 && dedo([(60, 8, 0.15), (60, 170, 0.3)]).s == 0, "de lado no es un lanzamiento")
do { let r = dedo([(0, -200, 0.3)], arriba: false); revisa(r.s == 0 && abs(r.g.y) <= 22, "en la llamada, hacia arriba cede poquito y rebota") }
revisa(dedo([(0, 200, 0.3)], arriba: false).s == 1, "en la llamada, hacia abajo escribe")

// MARK: - La piedra y los ojos
let p0 = R.pose(b, W: W, H: H, q: 0, con: 0, ojoR: oR, ojoY: oY)
revisa(abs(p0.d - b.d) < 1e-6 && abs(p0.ojos - 1) < 1e-6 && abs(p0.sube) < 1e-6 && p0.x == b.x && p0.y == b.y, "en 0 es la roca de siempre, con sus ojos de siempre")
for (w, h, n) in [(390.0, 844.0, "iPhone"), (844, 390, "iPhone acostado"), (820, 1180, "iPad"), (1180, 820, "iPad acostado"), (320, 568, "chico")] {
    let c = R.Chica(d: 180, x: w / 2, y: h * 0.4), p = R.pose(c, W: w, H: h, q: 1, con: 0, ojoR: oR, ojoY: oY), q = R.pose(c, W: w, H: h, q: 1, con: 1, ojoR: oR, ojoY: oY)
    let sep = Double(RocaTokens.Ojos.x) * p.od / (2 * oR) * 2
    revisa(p.d >= (w * w + h * h).squareRoot() && abs(p.x - w / 2) < 1 && abs(p.y - h / 2) < 1, n + ": llena tapa las esquinas")
    revisa(sep / 2 + p.od / 2 < w / 2 && q.oy - q.od / 2 > 0, n + ": los dos ojos caben enteros")
    revisa(q.oy < p.oy, n + ": con el Cuadrito, los ojos suben")
}
var antes = 0.0, crece = true
for i in 0...100 { let p = R.pose(b, W: W, H: H, q: Double(i) / 100, con: 0, ojoR: oR, ojoY: oY); if p.d < antes { crece = false }; antes = p.d }
revisa(crece, "crece siempre, sin ir para atrás")
revisa(stride(from: 0.0, through: 1, by: 0.01).allSatisfy { R.halo($0) == 0 || R.borde($0) == 0 }, "nunca se ven el halo y el brillo del borde a la vez")

// MARK: - El resorte
var s = R.Resorte(), pico = 0.0; s.ve(a: 1, RocaTokens.Expandida.abre)
for _ in 0..<120 { s.paso(1.0 / 60); pico = max(pico, s.x) }
revisa(s.quieto && abs(s.x - 1) < 0.004 && pico < 1.03, "abre y queda quieta, sin pasarse")
s.pon(0.2); s.ve(a: 0, RocaTokens.Expandida.rebota); var hondo = 0.0
for _ in 0..<120 { s.paso(1.0 / 60); hondo = min(hondo, s.x) }
revisa(hondo < -0.005 && hondo > -0.06 && s.quieto, "al volver rebota un poquito y para")

// MARK: - En la llamada se queda llena (los casos de .github/alma-expandida.js del Hub)
revisa(R.Motivo.allCases.filter { R.sale($0, llamada: true) } == [.persona, .ver], "con la llamada viva solo la sacan la persona o pedir ver más")
revisa(R.sale(.fin, llamada: false) && !R.sale(.llega, llamada: false) && R.margen >= 2 && R.margen <= 5, "el fin la cierra, pasado el margen; lo que llega solo, nunca")
for (casos, que) in [(["Muéstrame más información", "enséñamelo", "ver más", "dame más detalles", "Ponlo en la pantalla", "¿Puedo verla?", "muéstrame la tarjeta"], R.Pide.ya),
                     (["Enséñame las fotos del apartamento", "Alma, muéstrame las llegadas de hoy", "quiero ver los correos", "No, muéstrame otra"], .algo),
                     (["A ver, dime cómo va el día", "quiero ver si llueve", "quiero ver a mi mamá", "no me muestres nada", "no quiero ver eso", "la muestra de voz", "hola", ""], .no)] {
    for t in casos { revisa(R.pideVer(t) == que, "pide ver (\(que)): " + t) }
}

// MARK: - El Cuadrito
revisa(R.cuadro(clase: .mensaje, grande: "un texto privado", chico: "Ana", calle: true)?.grande == "Te escribió Ana", "en la calle, de un mensaje solo se ve de quién es")
revisa(R.cuadro(clase: .dato, grande: "  ", calle: false) == nil, "vacío no sale")
let giro = R.cuadro(clase: .giro, giro: "derecha", grande: "100 m", chico: "a la derecha", calle: true)!
revisa(R.dura(giro) == RocaTokens.Expandida.cuadritoMin && R.peso(giro) == 3, "el giro dura lo mínimo y manda sobre los demás")
let largo = R.cuadro(clase: .traduccion, grande: String(repeating: "palabra ", count: 40), calle: true)!
revisa(largo.grande.count <= 64 && R.dura(largo) <= RocaTokens.Expandida.cuadritoMax, "lo largo se corta y nunca pasa del máximo")
let g = R.giroPagina(giro: "derecha", faltan: "", que: "Llegar")
revisa(g["grande"] as? String == "Llegar" && g["chico"] as? String == "", "sin distancia, el giro dice qué hacer")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
