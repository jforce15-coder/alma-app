// Pruebas de elegir qué se graba (Alma/ElegirSujetoReglas.swift; Juan, 24-dic-2026): la escena, quién mira a la cámara, el toque
// contra el zoom, el rastro de lo elegido y las tomas que le sirven.
//   swiftc Alma/ElegirSujetoReglas.swift Alma/GuiaMovimientoReglas.swift Alma/GuiaTomaReglas.swift Moments/MomentsConsejoReglas.swift Moments/MomentoImagenReglas.swift Moments/MomentsReglas.swift Moments/MomentsMarcasReglas.swift Pruebas/ElegirSujeto/main.swift -o /tmp/sujeto && /tmp/sujeto
// Las corre el robot en cada PR (testflight.yml, «Probar elegir qué se graba»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias E = ElegirSujetoReglas
typealias K = MomentsMarcasReglas
func per(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> K.Caja { K.Caja(x: x, y: y, ancho: w, alto: h, tipo: .persona) }
func cara(_ p: K.Caja, giro: Double?, alto: Double? = 0) -> E.Cara {
    let c = K.Caja(x: p.centroX - 0.05, y: p.y + 0.03, ancho: 0.1, alto: 0.08, tipo: .persona)
    return E.Cara(caja: c, giro: giro.map { $0 * .pi / 180 }, inclinacion: alto.map { $0 * .pi / 180 })
}
typealias Cuadro = (personas: [K.Caja], caras: [E.Cara], otras: [K.Caja], etiquetas: [String: Double])
/// Mira la escena 2 veces por segundo, como la app.
func mira(_ s: Double = 5, desde: E.Visto = .init(), t0: Double = 100, _ f: (Double) -> Cuadro) -> (v: E.Visto, cambios: [E.Escena], fin: Double) {
    var v = desde, cambios: [E.Escena] = []
    var t = 0.0
    while t <= s {
        let q = f(t), antes = v.escena
        v = E.ver(v, personas: q.personas, caras: q.caras, otras: q.otras, etiquetas: q.etiquetas, ahora: t0 + t)
        if v.escena != antes { cambios.append(v.escena) }
        t += 0.5
    }
    return (v, cambios, t0 + t - 0.5)
}

// 1) Las escenas
let ana = per(0.3, 0.2, 0.4, 0.75)
let retrato = mira { _ in ([ana], [cara(ana, giro: 5)], [], ["people": 0.9]) }
revisa(retrato.v.escena == .persona && retrato.cambios.count == 1, "retrato: una persona, y no cambia")
revisa(E.paraMarcar(retrato.v, otras: [], ahora: retrato.fin).first?.nombre == "Te mira", "y mira a la cámara")

let a = per(0.12, 0.25, 0.32, 0.7), b = per(0.5, 0.22, 0.34, 0.74)
let parejaMira = mira { _ in ([a, b], [cara(a, giro: 3), cara(b, giro: -8)], [], [:]) }
revisa(parejaMira.v.escena == .dos && parejaMira.v.personas.allSatisfy { $0.mira == .mira }, "dos juntas que miran a la cámara")
let parejaNo = mira { _ in ([a, b], [cara(a, giro: 55), cara(b, giro: -60)], [], [:]) }
revisa(parejaNo.v.escena == .dos && parejaNo.v.personas.allSatisfy { $0.mira == .noMira }, "dos que se miran entre ellas: ninguna mira a la cámara")
let deEspaldas = mira { _ in ([a, b], [cara(a, giro: 3)], [], [:]) }
revisa(E.paraMarcar(deEspaldas.v, otras: [], ahora: deEspaldas.fin).map { $0.nombre }.contains("Persona"), "una sin cara a la vista: no se dice nada de su mirada")
let lejos1 = per(0.02, 0.3, 0.12, 0.5), lejos2 = per(0.85, 0.1, 0.14, 0.8)
revisa(mira { _ in ([lejos1, lejos2], [], [], [:]) }.v.escena == .persona, "dos personas cada una en su orilla no van juntas")

let fila = (0 ..< 5).map { per(0.05 + 0.18 * Double($0), 0.3, 0.16, 0.5) }
let grupo = mira { _ in (fila, [], [], [:]) }
revisa(grupo.v.escena == .grupo && E.Escena.grupo.conjunto == "Todos", "cinco personas juntas: un grupo")

/// Gente chica que cruza la plaza.
func gente(_ t: Double) -> [K.Caja] {
    (0 ..< 6).map { k in
        let va = (0.15 * Double(k) + 0.06 * t * (k % 2 == 0 ? 1 : -1)).truncatingRemainder(dividingBy: 1)
        return per(va < 0 ? va + 1 : va, 0.5, 0.04, 0.12)
    }
}
let plaza = mira(8) { t in (gente(t), [], [], ["street": 0.7]) }
revisa(plaza.v.escena == .lugarConGente && plaza.cambios.count == 1, "plaza con gente cruzando: el lugar, sin saltar de uno a otro")
revisa(E.paraMarcar(plaza.v, otras: [], ahora: plaza.fin).isEmpty, "y nadie de los que cruzan se marca como sujeto")
let conQuieto = mira(6) { t in (gente(t) + [per(0.4, 0.35, 0.16, 0.42)], [], [], ["street": 0.7]) }
revisa(conQuieto.v.escena == .persona, "la misma plaza con alguien quieto cerca: esa persona")
let pasaCerca = mira(4) { t in (gente(t) + (t < 1.5 ? [per(0.1 + 0.5 * t, 0.2, 0.25, 0.6)] : []), [], [], ["street": 0.7]) }
revisa(pasaCerca.cambios == [.lugarConGente], "alguien grande que cruza de paso no se vuelve el sujeto")
let cruzaLento = mira(4) { t in (gente(t) + [per(0.05 + 0.16 * t, 0.2, 0.22, 0.6)], [], [], ["street": 0.7]) }
revisa(cruzaLento.cambios == [.lugarConGente] && cruzaLento.v.personas.filter { $0.caja.alto > 0.5 }.count == 1, "ni si tarda 4 segundos en cruzar todo el cuadro")
revisa(mira { t in ([per(0.1 + 0.15 * t, 0.2, 0.2, 0.6)], [], [], [:]) }.v.escena == .persona, "sola y moviéndose (baila, corre): es ella")

let plato = K.Caja(x: 0.2, y: 0.4, ancho: 0.6, alto: 0.4, tipo: .objeto)
revisa(mira { _ in ([], [], [plato], ["food": 0.8, "table": 0.6]) }.v.escena == .comida, "un plato de comida")
revisa(mira { _ in ([], [], [plato], [:]) }.v.escena == .cosa && mira { _ in ([], [], [], [:]) }.v.escena == .nada, "una cosa; y nada claro")
revisa(mira { _ in ([], [], [K.Caja(x: 0.3, y: 0.5, ancho: 0.3, alto: 0.3, tipo: .animal)], ["street": 0.5]) }.v.escena == .animal, "un animal en la calle: el animal")
revisa(mira { _ in ([], [], [plato], ["cityscape": 0.7]) }.v.escena == .lugar, "una vista de la ciudad: el lugar")
let titila = mira(8) { t in (Int(t * 2) % 2 == 0 ? [ana] : [ana, per(0.02, 0.3, 0.25, 0.6)], [], [], [:]) }
revisa(titila.cambios.count <= 2, "una segunda persona que aparece y desaparece no hace saltar la escena (\(titila.cambios.count))")

// 2) La mirada
revisa(E.mirada(cara(ana, giro: 0)) == .mira && E.mirada(cara(ana, giro: 40)) == .noMira && E.mirada(cara(ana, giro: 25)) == .noSeSabe, "de frente, de lado y en medio")
revisa(E.mirada(cara(ana, giro: 0, alto: 40)) == .noMira, "viendo hacia abajo (el celular, el plato) no mira a la cámara")
revisa(E.mirada(cara(ana, giro: nil)) == .noSeSabe && E.mirada(cara(ana, giro: 0, alto: nil)) == .noSeSabe, "sin los dos giros no se afirma")
var chica = cara(ana, giro: 0); chica.caja.ancho = 0.02
revisa(E.mirada(chica) == .noSeSabe, "una cara muy chica: no se sabe")
let parpadea = mira(6) { t in ([ana], [cara(ana, giro: Int(t * 2) % 2 == 0 ? 0 : 40)], [], [:]) }
revisa(parpadea.v.personas.first?.mira == .noSeSabe, "una lectura suelta no cambia lo que se dice")

// 3) El toque contra el zoom
revisa(E.esToque(zoomo: false, dx: 2, dy: 3, dura: 0.12), "un toque con el dedo que tiembla es un toque")
revisa(!E.esToque(zoomo: false, dx: 0, dy: 20, dura: 0.2) && E.esZoom(dx: 0, dy: 20), "deslizar es zoom")
revisa(!E.esToque(zoomo: true, dx: 0, dy: 0, dura: 0.4), "ir y volver con el dedo (zoom que regresa) no elige nada")
revisa(!E.esToque(zoomo: false, dx: 0, dy: 0, dura: 1), "dejar el dedo no es un toque")

let img = (ancho: 1080.0, alto: 1920.0), vis = (ancho: 393.0, alto: 640.0)
let velita = K.Caja(x: 0.5, y: 0.5, ancho: 0.03, alto: 0.03, tipo: .objeto, nombre: "Vela")
let rp = K.aPantalla(velita, imagen: img, vista: vis)
revisa(E.tocado(x: rp.x - 14, y: rp.y - 10, cajas: [velita, ana], imagen: img, vista: vis).nombre == "Vela", "una cosa chica se toca en 44 pt, y gana a la grande de atrás")
let ra = K.aPantalla(ana, imagen: img, vista: vis)
revisa(E.tocado(x: ra.x + 20, y: ra.y + 20, cajas: [velita, ana], imagen: img, vista: vis) == ana, "tocar a la persona la elige")
let suelto = E.tocado(x: 40, y: 600, cajas: [velita, ana], imagen: img, vista: vis)
let rs = K.aPantalla(suelto, imagen: img, vista: vis)
revisa(suelto.tipo == .objeto && suelto.nombre == nil && rs.x <= 40 && rs.x + rs.ancho >= 40 && rs.y <= 600 && rs.y + rs.alto >= 600, "donde no hay nada reconocido, se elige ese punto")
let ida = E.aImagen(x: ra.x, y: ra.y, imagen: img, vista: vis)
revisa(cerca(ida.x, ana.x) && cerca(ida.y, ana.y), "de la pantalla a la imagen y de vuelta")

func toca(_ el: E.Elegido?, _ c: K.Caja, _ cs: [K.Caja]) -> K.Caja? {
    let r = K.aPantalla(c, imagen: img, vista: vis)
    return E.alTocar(el, x: r.x + r.ancho / 2, y: r.y + r.alto / 2, cajas: cs, imagen: img, vista: vis)
}
let conAna = E.Elegido(que: .uno, caja: ana, escena: .persona, bien: 0)
let gorro = K.Caja(x: 0.45, y: 0.55, ancho: 0.1, alto: 0.06, tipo: .objeto, nombre: "Libro")
revisa(toca(nil, ana, [ana]) == ana && toca(conAna, ana, [ana]) == nil, "tocar elige y tocar lo mismo otra vez lo suelta")
revisa(toca(conAna, ana, []) == nil, "también si en ese cuadro no se reconoció")
revisa(toca(conAna, gorro, [ana, gorro]) == gorro, "tocar lo que la persona tiene en la mano elige eso")
let ab = E.Elegido(que: .juntos(cuantos: 2), caja: E.juntar([a, b])!.caja, escena: .dos, bien: 0)
revisa(toca(ab, a, [a, b]) == a, "con los dos elegidos, tocar a una la elige sola")
let deLejos = E.paraTocar(plaza.v, otras: [], ahora: plaza.fin)
revisa(!deLejos.isEmpty && deLejos.allSatisfy { $0.tipo == .persona }, "quien va de paso no se marca, pero se puede tocar")
let sobre = plaza.v.personas.first { $0.visto == plaza.fin }!.caja
revisa(E.paraMarcar(plaza.v, otras: [K.Caja(x: sobre.x, y: sobre.y, ancho: sobre.ancho, alto: sobre.alto, tipo: .objeto)], ahora: plaza.fin).isEmpty, "ni se marca como si fuera una cosa")

// 4) El rastro
revisa(!E.tocaSeguir(ahora: 1, ultimo: nil, hay: true, activo: true, grabando: true) && !E.tocaSeguir(ahora: 1, ultimo: nil, hay: false, activo: true, grabando: false) && !E.tocaSeguir(ahora: 1, ultimo: nil, hay: true, activo: false, grabando: false), "grabando, sin nada elegido o con algo encima no se sigue ningún cuadro")
let seguidos = (0 ..< 240).reduce(into: (n: 0, u: Double?.none)) { r, k in
    let t = Double(k) / 240
    if E.tocaSeguir(ahora: t, ultimo: r.u, hay: true, activo: true, grabando: false) { r.n += 1; r.u = t }
}.n
revisa((5 ... 6).contains(seguidos), "de 240 cuadros por segundo se miran 6 (\(seguidos))")
var e = E.Elegido(que: .uno, caja: ana, escena: .persona, bien: 10)
for k in 1 ... 12 {
    var c = ana; c.x += 0.02 * Double(k); c.confianza = 0.9
    e = E.rastrear(e, c, ahora: 10 + Double(k) / 6) ?? e
}
revisa(e.caja.x > ana.x + 0.18 && e.caja.nombre == ana.nombre && e.bien == 12, "la marca sigue a la persona que camina")
revisa(E.rastrear(e, nil, ahora: 13) == e, "un tropiezo corto no la suelta")
revisa(E.rastrear(e, nil, ahora: 13.6) == nil, "sin verla 1,5 s: se perdió")
var dudosa = ana; dudosa.confianza = 0.1
revisa(E.rastrear(e, dudosa, ahora: 13.6) == nil, "un rastro que duda tampoco la sostiene")
var movida = ana; movida.x += 0.05; movida.nombre = "Te mira"
let co = E.corregir(E.Elegido(que: .uno, caja: ana, escena: .persona, bien: 10), .init(), cajas: [movida, b], ahora: 11)
revisa(co?.corrigio == true && co?.elegido.caja.x == movida.x, "lo que Alma reconoce corrige el rastro")
let otraCosa = E.corregir(E.Elegido(que: .uno, caja: per(0, 0, 0.1, 0.2), escena: .persona, bien: 10), .init(), cajas: [b], ahora: 11)
revisa(otraCosa?.corrigio == false, "nunca salta a otra persona")
let j = E.juntar([a, b])!
let losDos = E.Elegido(que: .juntos(cuantos: 2), caja: j.caja, escena: .dos, bien: parejaMira.fin, separados: j.separados)
let sigueDos = E.corregir(losDos, parejaMira.v, cajas: [], ahora: parejaMira.fin)
revisa(sigueDos != nil && cerca(j.caja.x, 0.12) && cerca(j.caja.x + j.caja.ancho, 0.84) && cerca(j.separados, 0.39, 0.01), "los dos juntos: una caja que los abraza")
revisa(E.corregir(losDos, .init(), cajas: [], ahora: parejaMira.fin + 4) == nil, "si se van, se perdieron")
let lugar = E.Elegido(que: .lugar, caja: K.Caja(x: 0, y: 0, ancho: 1, alto: 1, tipo: .objeto), escena: .lugar, bien: 0)
revisa(E.rastrear(lugar, nil, ahora: 999) == lugar, "el lugar no se pierde")

// 5) Las tomas
typealias G = GuiaMovimientoReglas
func uno(_ t: K.Tipo, _ es: E.Escena) -> E.Elegido { E.Elegido(que: .uno, caja: K.Caja(x: 0.3, y: 0.3, ancho: 0.3, alto: 0.3, tipo: t), escena: es, bien: 0) }
revisa(E.tomas(uno(.persona, .persona)) == [.acercar, .alrededor, .tercios], "persona: acercarte, medio giro y retrato")
revisa(E.tomas(losDos).first == .delUnoAlOtro && E.tomas(lugar) == [.paneo, .alCielo] && E.tomas(uno(.objeto, .comida)) == [.detalle, .alrededor], "los dos, el lugar y la comida, cada quien las suyas")
let todos = E.Elegido(que: .juntos(cuantos: 5), caja: ana, escena: .grupo, bien: 0)
revisa(E.tomas(todos).first == .abrir, "grupo: que entren todos")
for x in [uno(.persona, .persona), uno(.animal, .animal), uno(.objeto, .cosa), uno(.objeto, .lugar), losDos, todos, lugar] {
    let ts = E.tomas(x)
    revisa((2 ... 3).contains(ts.count), "de 2 a 3 tomas (\(ts.count))")
    for t in ts {
        for dePie in [true, false] {
            let m = E.movimiento(t, x, dePie: dePie, visible: 0.9)
            let r = G.recorrido(m, vista: dePie ? vis : (640, 360), zoom: 1)
            let et = G.etiqueta(m, nil), voz = G.voz(m, nil)
            let cabe: Bool = !et.isEmpty && et.count <= GuiaTomaReglas.maxLetras && et == et.uppercased()
            let lento: Bool = r.grados / G.dura <= 12
            revisa(cabe && lento && voz.hasPrefix("Guía de movimiento"), "\(t): «\(et)», \(Int(r.grados))° sin prisa")
        }
    }
}
let vuelta = G.recorrido(E.movimiento(.alrededor, uno(.persona, .persona), dePie: true, visible: 1), vista: vis, zoom: 2)
revisa(vuelta.grados == E.gradosAlrededor && vuelta.movimiento.rumbo == .izquierda, "caminar a la derecha alrededor es girar a la izquierda, igual con zoom")
let paso = G.recorrido(E.movimiento(.acercar, uno(.persona, .persona), dePie: true, visible: 1), vista: vis, zoom: 1)
let firme = G.recorrido(.init(rumbo: .quieto, parte: 0), vista: vis, zoom: 1)
revisa(paso.margen > 2 * firme.margen, "caminando, el margen es más ancho que quieto")

// 6) Lo que se dice y el enfoque
let fDos = E.foco(losDos, parejaMira.v, ahora: parejaMira.fin)!, fAna = E.foco(conAna, .init(), ahora: 0)!
revisa(fDos.x > b.x && fDos.x < b.x + b.ancho && fAna.y < ana.centroY && E.foco(lugar, .init(), ahora: 0) == nil, "enfoca la cara, nunca el hueco entre los dos, y el lugar queda en automático")
revisa(E.nombre(losDos) == "Los dos" && E.nombre(todos) == "Todos" && E.nombre(uno(.objeto, .cosa)) == "Esto" && E.nombre(lugar) == "El lugar", "cómo se llama lo elegido")
revisa([E.Mirada.mira, .noMira, .noSeSabe].allSatisfy { E.nombre($0).count <= K.maxLetras }, "la mirada cabe en la marca")
revisa(E.tocaEnfocar(antes: nil, x: 0.5, y: 0.5, ahora: 0) && !E.tocaEnfocar(antes: (0.5, 0.5, 0), x: 0.51, y: 0.5, ahora: 5) && !E.tocaEnfocar(antes: (0.5, 0.5, 0), x: 0.8, y: 0.5, ahora: 0.3) && E.tocaEnfocar(antes: (0.5, 0.5, 0), x: 0.8, y: 0.5, ahora: 1), "el enfoque sigue al sujeto sin temblar")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
