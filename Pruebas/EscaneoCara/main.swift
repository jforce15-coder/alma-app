import Foundation

// La toma: de la profundidad a la malla, el anillo, las frases y la compuerta.
let una = CaraSuma.junta([tomas[0]], molde: molde)
// MARK: La toma, de la profundidad a la malla
// Una cámara inventada mira a esa persona desde doce ángulos. En la escena hay además unos hombros que no giran con la cabeza.
let lente = CaraLente(fx: 240, fy: 240, cx: 159.5, cy: 119.5, ancho: 320, alto: 240)
let caraArkit = CaraMallaReglas.solo(FiguraMalla(puntos: yo.puntos, indices: molde.forma.indices)) { let p = molde.forma.puntos[Int($0)]; return p.z > 0 && p.y > -0.10 && p.y < 0.07 }
let hombros = FiguraMalla(puntos: [V3(-0.25, -0.13, 0), V3(0.25, -0.13, 0), V3(0.25, -0.4, 0.02), V3(-0.25, -0.4, 0.02)], indices: [0, 1, 2, 0, 2, 3])
func cuadro(_ gx: Float, _ gy: Float, mueveTelefono: Bool, _ a: inout Azar) -> (f: CaraProfundidad, verdad: CaraPose, dicha: CaraPose) {
    // La cara delante de la cámara, a 32 cm. Si se mueve el teléfono, los hombros giran con ella; si se mueve la cabeza, no.
    let giro = CaraPose.paso(giro: V3(gx, 0, 0)).despues(de: CaraPose.paso(giro: V3(0, gy, 0))), verdad = CaraPose(x: giro.x, y: giro.y, z: giro.z, t: V3(0.01, 0, -0.38))
    var d = CaraProfundidad.de(malla: yo.puntos, triangulos: yo.indices.map { Int($0) }, lente: lente, caraACamara: verdad)
    let h = CaraProfundidad.de(malla: hombros.puntos, triangulos: hombros.indices.map { Int($0) }, lente: lente, caraACamara: mueveTelefono ? verdad : CaraPose(t: verdad.t))
    for i in d.indices {
        if h[i] > 0, d[i] == 0 || h[i] < d[i] { d[i] = h[i] }
        if d[i] > 0 { d[i] += a.n() * 0.0006 }
        if a.u() < 0.02 { d[i] = .nan }
    }
    // ARKit se equivoca un poco.
    let dicha = CaraPose.paso(giro: V3(a.n(), a.n(), a.n()) * 0.01, mueve: V3(a.n(), a.n(), a.n()) * 0.0015)
    return (f: CaraProfundidad(lente: lente, d: d), verdad: verdad, dicha: verdad.despues(de: dicha))
}
func escanea(mueveTelefono: Bool, afina: Bool = true) -> FiguraMalla? {
    guard let caja = CaraCaja(cara: caraArkit.puntos) else { return nil }
    var v = CaraVolumen(caja, paso: 0.003), a = Azar(s: 4242)
    for k in 0..<30 {
        let t = Double(k - 6) / 24 * 2 * Double.pi, giro = k < 6 ? (x: Float(0), y: Float(0)) : (x: Float(0.27 * cos(t)), y: Float(0.6 * sin(t)))
        var c = cuadro(giro.x, giro.y, mueveTelefono: mueveTelefono, &a)
        c.f.limpiaBordes()
        guard let s = c.f.completa(malla: caraArkit.puntos, triangulos: caraArkit.indices.map { Int($0) }, caraACamara: c.dicha), s < 0.006 else { return nil }
        v.suma(c.f, caraACamara: afina && k > 1 ? v.alinea(c.f, caraACamara: c.dicha) : c.dicha)
    }
    let m = CaraMallaReglas.principal(v.malla())
    guard m.suelto < 0.05 else { return nil }
    let lisa = CaraMallaReglas.alisa(m.malla)
    confianzas = CaraMallaReglas.confianza(lisa, lisa.puntos.map { v.confianza($0) })
    return lisa
}
var confianzas: [UInt8] = []
/// Cuánto se aparta la malla de la persona, ya puesta encima: aquí cuenta la forma, no dónde quedó.
func aparta(_ m: FiguraMalla) -> Float {
    let l = CaraSuma.Lista(CaraToma(forma: m, confianza: confianzas, finos: [], calidad: 1))
    guard let a = CaraSuma.acomoda(l, a: yo.puntos, normales: yo.normales(), molde: molde, desde: CaraLugar(), tamano: 0.99...1.01, radio: 0.012), a.cubre > 0.9 else { return 99 }
    return a.separa * 1000
}
for telefono in [false, true] {
    let quien = telefono ? "moviendo el teléfono" : "girando la cabeza"
    guard let m = escanea(mueveTelefono: telefono) else { vale(false, quien + ": sale una malla"); continue }
    let e = aparta(m), y = m.puntos.map(\.y), x = m.puntos.map(\.x)
    print("  \(quien): \(m.puntos.count) puntos, se aparta \(e) mm")
    vale(e < 1.2, quien + ": la malla tiene la forma de la cara, a menos de 1,2 mm")
    vale((y.min() ?? -1) > (caraArkit.puntos.map(\.y).min() ?? 0) - 0.012 && (x.max() ?? 1) < 0.12, quien + ": los hombros quedan fuera")
    let oreja: Float = x.min() ?? 0, otra: Float = x.max() ?? 0
    vale(otra - oreja > 0.13, quien + ": llega de oreja a oreja")
    let n = m.normales(), afuera = m.puntos.indices.filter { m.puntos[$0].z > 0.03 }
    let miran = afuera.filter { n[$0].z > 0 }.count
    vale(!afuera.isEmpty && miran * 10 > afuera.count * 9, quien + ": la superficie mira hacia afuera")
    let t = CaraToma(forma: m, confianza: confianzas, finos: [], calidad: 0.8)
    vale(sirve(CaraSuma.revisa(t, molde: molde, base: nil)) == nil && sirve(CaraSuma.revisa(t, molde: molde, base: una)) == nil, quien + ": pasa la compuerta y se suma a las demás")
}
if let con = escanea(mueveTelefono: false), let sin = escanea(mueveTelefono: false, afina: false) { vale(aparta(con) < aparta(sin), "corregir a ARKit contra lo ya visto acerca la malla (\(aparta(sin)) → \(aparta(con)) mm)") }
var sola = CaraProfundidad(lente: lente, d: [Float](repeating: 0, count: 320 * 240))
vale(sola.completa(malla: caraArkit.puntos, triangulos: caraArkit.indices.map { Int($0) }, caraACamara: CaraPose(t: V3(0, 0, -0.38))) == nil && sola.d.contains { $0 > 0 }, "sin profundidad, la malla de ARKit presta la suya")
var corrida = CaraProfundidad(lente: lente, d: [Float](repeating: 0.6, count: 320 * 240))
let lejosDe = corrida.completa(malla: caraArkit.puntos, triangulos: caraArkit.indices.map { Int($0) }, caraACamara: CaraPose(t: V3(0, 0, -0.38)))
vale((lejosDe ?? 0) > 0.1 && corrida.d.allSatisfy { $0 == 0 || $0 < 0.5 }, "una profundidad que no cae en la cara no se usa")
vale(CaraCaja(cara: []) == nil && CaraCaja(cara: [V3](repeating: V3(0, 0, 0), count: 500)) == nil && CaraCaja(cara: caraArkit.puntos + [V3(.nan, 0, 0)]) == nil, "sin una cara creíble no hay caja")

// MARK: El color
let gris = CaraFoto(lente: lente, caraACamara: CaraPose(t: V3(0, 0, -0.38)), profundidad: CaraProfundidad(lente: lente, d: CaraProfundidad.de(malla: yo.puntos, triangulos: yo.indices.map { Int($0) }, lente: lente, caraACamara: CaraPose(t: V3(0, 0, -0.38)))),
                    brillo: (0..<(320 * 240)).map { $0 % 320 < 160 ? 100 : 200 }, tinte: [UInt8](repeating: 128, count: 160 * 120 * 2))
if let c = gris.color(10, 10) { vale(abs(c.x - 100 / 255) < 0.02 && abs(c.x - c.y) < 0.02 && abs(c.y - c.z) < 0.02, "sin tinte, el color es gris") } else { vale(false, "hay color") }
let roja = CaraFoto(lente: lente, caraACamara: gris.caraACamara, profundidad: gris.profundidad, brillo: [UInt8](repeating: 76, count: 320 * 240), tinte: (0..<(160 * 120 * 2)).map { $0 % 2 == 0 ? 85 : 255 })
if let c = roja.color(50, 50) { vale(c.x > 0.95 && c.y < 0.05 && c.z < 0.05, "el rojo de la cámara es rojo") } else { vale(false, "hay rojo") }
let pintada = CaraMallaReglas.pinta(yo, fotos: [gris])
let puntaI = yo.puntos.indices.filter { abs(yo.puntos[$0].x) < 0.05 && yo.puntos[$0].z > 0.04 }, atras = yo.puntos.indices.filter { yo.puntos[$0].z < -0.08 }
vale(puntaI.allSatisfy { pintada[$0].w == 0 || abs(yo.puntos[$0].x) < 0.004 || (yo.puntos[$0].x > 0) == (pintada[$0].x > 150) }, "cada lado de la cara toma el color de su lado en la foto")
vale(!atras.isEmpty && atras.allSatisfy { pintada[$0].w == 0 }, "la nuca, que nadie vio, no inventa color")
// MARK: Partir sin rendijas
let plano = FiguraMalla(puntos: [V3(0, 0, 0), V3(1, 0, 0), V3(1, 1, 0), V3(0, 1, 0)], indices: [0, 1, 2, 0, 2, 3])
func area(_ m: FiguraMalla) -> Float { stride(from: 0, to: m.indices.count, by: 3).reduce(Float(0)) { s, t in let a = m.puntos[Int(m.indices[t])]; return s + CaraCuenta.cruz(m.puntos[Int(m.indices[t + 1])] - a, m.puntos[Int(m.indices[t + 2])] - a).z / 2 } }
let casos: [(UInt32, UInt32) -> Bool] = [{ _, _ in true }, { a, b in a == 0 && b == 1 }, { a, b in a == 0 && b == 2 }, { a, b in b == 2 }, { a, _ in a == 0 }, { _, b in b == 3 }, { _, _ in false }]
vale(casos.allSatisfy { let p = CaraMallaReglas.parte(plano, si: $0); return abs(area(p) - 1) < 1e-5 && CaraMallaReglas.borde(p).count == p.puntos.count - (p.puntos.contains(V3(0.5, 0.5, 0)) ? 1 : 0) }, "partir solo unos lados no cambia la forma ni deja rendijas")

// MARK: El anillo, como registrar Face ID
var an = CaraAnillo()
vale(!an.completo && an.avance == 0 && an.siguiente(desde: nil) == 0, "empieza vacío y pide el tramo de arriba")
vale(an.anota(3) == false && an.anota(3) == true && an.anota(3) == false && an.lleno(3) && an.llenos == 1, "un tramo se llena con dos cuadros buenos, y vibra una sola vez")
vale(an.anota(-1) == false && an.anota(99) == false, "un tramo que no existe no rompe nada")
vale(an.siguiente(desde: 95) == 4 || an.siguiente(desde: 95) == 2, "la flecha va al que falta más cerca")
for t in 0..<12 { _ = an.anota(t); _ = an.anota(t) }
vale(an.completo && an.siguiente(desde: 10) == nil, "con los doce, termina")
an.vacia([5, 6]); vale(!an.completo && an.llenos == 10 && an.siguiente(desde: 0) != nil, "se puede repetir solo un tramo")
vale(CaraAnillo.tramo(0) == 0 && CaraAnillo.tramo(359) == 0 && CaraAnillo.tramo(90) == 3 && CaraAnillo.tramo(-90) == 9 && CaraAnillo.tramo(.nan) == 0, "los tramos van como las horas de un reloj")
vale((0..<72).reduce(into: [Int: Int]()) { $0[CaraAnillo.tramoDe(rayita: $1), default: 0] += 1 }.values.allSatisfy { $0 == 6 }, "cada tramo tiene seis rayitas")

// MARK: Lo que cuenta es el ángulo, no quién se movió
let der = V3(1, 0, 0), arr = V3(0, 1, 0)
let cabeza = R.mirada(nariz: V3(Float(sin(0.5)), 0, Float(cos(0.5))), aCamara: V3(0, 0, 1), derecha: der, arriba: arr)
let tel = R.mirada(nariz: V3(0, 0, 1), aCamara: V3(Float(-sin(0.5)), 0, Float(cos(0.5))), derecha: V3(Float(cos(0.5)), 0, Float(sin(0.5))), arriba: arr)
vale(abs(cabeza.x - 28.6) < 0.2 && abs(cabeza.y) < 0.01 && abs(tel.x - cabeza.x) < 0.2 && abs(tel.y) < 0.01, "girar la cabeza o mover el teléfono da el mismo ángulo")
let quieta = R.mirada(nariz: V3(0, 0, 1), aCamara: V3(0, 0, 1), derecha: der, arriba: arr), nula = R.mirada(nariz: V3(0, 0, 0), aCamara: V3(0, 0, 0), derecha: der, arriba: arr)
vale(quieta.x == 0 && quieta.y == 0 && nula.x == 0 && nula.y == 0, "de frente es cero, y sin datos no se rompe")
func v(_ f: (inout CaraVista) -> Void = { _ in }) -> CaraVista { var x = CaraVista(sigue: true, lejos: 0.33); f(&x); return x }
let arribaT = R.apunta(v { $0.ladoY = 16 }, frente: (x: 0, y: 0)), ladoT = R.apunta(v { $0.ladoX = 16 }, frente: (x: 0, y: 0)), conBase = R.apunta(v { $0.ladoY = 26 }, frente: (x: 0, y: 10))
vale(arribaT.tramo == 0 && arribaT.llega > 1 && ladoT.tramo == 3 && ladoT.llega < 1 && R.apunta(v { $0.ladoX = -33 }, frente: (x: 0, y: 0)).tramo == 9, "hacia arriba basta poco; de lado hay que girar más, para ver las orejas")
vale(abs(conBase.llega - arribaT.llega) < 1e-9, "se mide desde como la persona sostiene el teléfono")

// MARK: Una frase a la vez
vale(R.estorbo(v(), girando: false) == nil && R.estorbo(CaraVista(), girando: false) == .sinCara, "bien puesta no se dice nada; sin cara, se pide")
vale(R.estorbo(v { $0.luz = 0.05 }, girando: false) == .pocaLuz && R.estorbo(v { $0.luz = .nan }, girando: false) == .pocaLuz, "sin luz se dice primero")
vale(R.estorbo(v { $0.lejos = 0.15 }, girando: false) == .alejate && R.estorbo(v { $0.lejos = 0.6 }, girando: false) == .acercate && R.estorbo(v { $0.x = 0.6 }, girando: false) == .alCentro, "lejos, cerca y corrida: cada una con su frase")
vale(R.estorbo(v { $0.x = 0.6 }, girando: true) == nil && R.estorbo(v { $0.lejos = 0.48 }, girando: true) == nil, "girando se perdona más")
vale(R.frase(v { $0.prisa = 200 }, llega: 1, tramoLleno: false, quietoHace: 0, llenos: 3) == .masDespacio && R.frase(v(), llega: 0.7, tramoLleno: false, quietoHace: 0, llenos: 3) == .unPocoMas && R.frase(v(), llega: 0.7, tramoLleno: false, quietoHace: 5, llenos: 3) == .falta && R.frase(v(), llega: 0, tramoLleno: false, quietoHace: 9, llenos: 0) == .gira, "despacio, un poco más, y si se atora, la flecha")
vale(CaraFrase.allCases.allSatisfy { $0.texto.split(separator: " ").count <= 6 }, "todas las frases son cortas")
vale(R.calidad(v()) > R.calidad(v { $0.lejos = 0.45 }) && R.calidad(v()) > R.calidad(v { $0.prisa = 60 }) && R.calidad(v()) > R.calidad(v { $0.luz = 0.15 }) && R.calidad(v { $0.lejos = .nan }) == 0, "un cuadro vale menos de lejos, movido u oscuro")
vale(R.puedeTerminar(llenos: 6, pasaron: 20) && !R.puedeTerminar(llenos: 5, pasaron: 50) && !R.puedeTerminar(llenos: 11, pasaron: 3) && R.topeSinSalida < 30, "si el anillo se atora, se puede terminar con lo que hay antes de 30 segundos")
vale([R.topeAbrir, R.topeEncuadre, R.topeFrente, R.topeGiro].allSatisfy { $0 > 0 && $0 <= 60 }, "nada espera para siempre")
vale(R.freno(conTrueDepth: false, camaraNegada: true, libre: 0) == R.sinTrueDepth && R.freno(conTrueDepth: true, camaraNegada: true, libre: nil)?.contains("Ajustes") == true && R.freno(conTrueDepth: true, camaraNegada: false, libre: 5)?.contains("espacio") == true && R.freno(conTrueDepth: true, camaraNegada: false, libre: nil) == nil, "sin la cámara de Face ID, sin permiso o sin espacio, se dice y no se ofrece")

// MARK: La compuerta
let bien = Dictionary(uniqueKeysWithValues: CaraZona.allCases.map { ($0, 0.95) })
let buena = R.Medida(ancho: 0.17, alto: 0.21, fondo: 0.14, suelto: 0.01, zonas: bien, esCara: true)
func con(_ f: (inout R.Medida) -> Void) -> R.Compuerta { var m = buena; f(&m); return R.compuerta(m) }
vale(R.compuerta(buena) == .pasa, "una cara completa pasa")
vale(con { $0.zonas[.izquierda] = 0.2 } == .falta(.izquierda), "si a un lado le faltó, dice cuál y deja repetir ese tramo")
vale(con { $0.zonas[.centro] = 0.3 } == .no(.rota, .centro) && con { $0.suelto = 0.4 } == .no(.rota, nil) && con { $0.esCara = false } == .no(.noEsCara, nil), "sin el centro, en pedazos o sin forma de cara, no se ofrece usarla")
vale(con { $0.alto = 0.45 } == .no(.noEsCara, nil) && con { $0.ancho = 0.06 } == .no(.noEsCara, nil) && con { $0.fondo = .nan } == .no(.rota, nil), "un bulto con otras medidas (cuello y hombro) no pasa")
var desde = [V3?](repeating: nil, count: 12); for t in 0..<12 { let a = Double(t) * Double.pi / 6; desde[t] = V3(Float(-sin(a) * 0.6), Float(-cos(a) * 0.3), 0.8) }
vale(R.repite(.izquierda, desde: desde) == [8, 9, 10] && R.repite(.frente, desde: desde) == [5, 6, 7] && R.repite(.centro, desde: desde).count == 12 && R.repite(.derecha, desde: [V3?](repeating: nil, count: 12)).count == 12, "para completar un lado se repiten solo los tramos que lo ven")
vale(R.seSuma(tomas: 3, falta: .derecha).contains("3 tomas") && R.seSuma(tomas: 3, falta: .derecha).contains("lado derecho") && !R.seSuma(tomas: 2, falta: nil).lowercased().contains("reemplaza") && R.van(tomas: 1, falta: nil).contains("1 toma."), "los textos dicen que se suma, cuántas van y qué falta")

termina("Escaneo de la cara")
