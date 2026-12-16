// Pruebas de las órbitas del Grupo privado (Clubs/ClubsOrbitasReglas.swift; T2, Hub Decisión 067): la 1ª son las últimas
// 5 que hablaron; una nueva entra a la 1ª y sale a las 48 h o tras 5 personas; la 2ª y la 3ª por notas en 14 días; nunca más
// de 5 en la 1ª ni de 6 en la 2ª, salvo nuevos (supuesto S3). También el grupo de ejemplo y su «Simular», los lugares sin
// cruces (método húngaro), la geometría del banco y el resorte del viaje. Las corre el robot en cada PR (testflight.yml,
// «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 1e-9) -> Bool { abs(a - b) <= e }

typealias O = ClubsOrbitasReglas

// MARK: - Los números (S3)

revisa(O.orbitas == 3 && O.capacidad == [5, 6], "tres órbitas: 5 en la 1ª, 6 en la 2ª y el resto en la 3ª")
revisa((0..<5).allSatisfy { O.orbita(lugar: $0) == 1 }, "los lugares 0 a 4 van a la 1ª")
revisa((5..<11).allSatisfy { O.orbita(lugar: $0) == 2 }, "los lugares 5 a 10 van a la 2ª")
revisa((11..<30).allSatisfy { O.orbita(lugar: $0) == 3 }, "del 11 en adelante, la 3ª")
revisa(O.nuevoHoras == 48 && O.nuevoTrasPersonas == 5 && O.diasActividad == 14, "nuevo: 48 h o 5 personas; actividad: 14 días (S3)")

// MARK: - El orden

let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
let hace30 = t0.addingTimeInterval(-30 * 86400)
func persona(_ id: String, entro: Date = hace30, yo: Bool = false) -> ClubsPersona {
    ClubsPersona(id: id, nombre: id.uppercased(), color: 0x3E3F3F, cara: nil, entro: entro, esAnfitrion: false, soyYo: yo)
}
var serie = 0
func nota(_ de: String, haceMin m: Double) -> ClubsNota {
    serie += 1
    return ClubsNota(id: "n\(serie)", de: de, tipo: .voz, creada: t0.addingTimeInterval(-m * 60), duracion: 2, envolvente: [],
                     texto: "hola", archivo: nil, dibujo: nil, vista: true)
}
func orden(_ ps: [ClubsPersona], _ ns: [ClubsNota], ahora: Date = t0) -> [[String]] {
    O.orden(O.actividad(personas: ps, notas: ns, ahora: ahora))
}

let doce = (0..<12).map { persona("p\($0)") }
var notas12 = (0..<7).map { nota("p\($0)", haceMin: Double($0 + 1) * 10) }      // p0 hace 10 min … p6 hace 70 min
notas12 += (0..<4).map { _ in nota("p7", haceMin: 2 * 1440) }                     // p7: 4 notas hace 2 días
notas12 += (0..<10).map { _ in nota("p11", haceMin: 20 * 1440) }                  // p11: 10 notas, pero hace 20 días
let o12 = orden(doce, notas12)
revisa(o12[0] == ["p0", "p1", "p2", "p3", "p4"], "la 1ª son las últimas 5 que hablaron, la más reciente primero")
revisa(o12[1].first == "p7", "la 2ª empieza por quien más notas mandó en 14 días")
revisa(o12[1] == ["p7", "p5", "p6", "p11", "p8", "p9"], "los empates van por la más reciente; quien nunca habló, al final")
revisa(o12[2] == ["p10"], "la 3ª, el resto")
revisa(o12[1].firstIndex(of: "p11")! > o12[1].firstIndex(of: "p6")!, "las notas de hace más de 14 días no cuentan")

// quien habla sube a la 1ª y empuja al último de la 1ª a la 2ª
let o12b = orden(doce, notas12 + [nota("p10", haceMin: 1)])
revisa(o12b[0] == ["p10", "p0", "p1", "p2", "p3"], "quien habla sube a la 1ª (primero)")
revisa(o12b[1].contains("p4") && !o12b[0].contains("p4"), "y el último de la 1ª baja a la 2ª")

// nunca más de 5 en la 1ª ni de 6 en la 2ª; nadie se pierde ni se repite
let treinta = (0..<30).map { persona("q\($0)") }
var notas30: [ClubsNota] = []
for i in 0..<30 where i % 3 != 0 { for k in 0..<(i % 4) { notas30.append(nota("q\(i)", haceMin: Double(i * 97 + k * 13))) } }
let o30 = orden(treinta, notas30)
revisa(o30[0].count == 5 && o30[1].count == 6 && o30[2].count == 19, "con 30: 5, 6 y 19")
let todos30 = o30.flatMap { $0 }
revisa(Set(todos30) == Set(treinta.map(\.id)) && todos30.count == 30, "cada persona está una sola vez")
revisa(orden([], []) == [[], [], []], "un grupo vacío no se rompe")
let tres = orden((0..<3).map { persona("r\($0)") }, [nota("r2", haceMin: 5)])
revisa(tres[0] == ["r2", "r0", "r1"] && tres[1].isEmpty && tres[2].isEmpty, "con 3 personas, todas en la 1ª (quien habló primero)")
let pocos = orden(doce, [nota("p9", haceMin: 5), nota("p3", haceMin: 9)])
revisa(pocos[0].count == 5 && Array(pocos[0].prefix(2)) == ["p9", "p3"], "si hablaron menos de 5, la 1ª se completa con los demás")

// MARK: - Los nuevos (S3)

func esNuevo(entroHaceHoras h: Double, hablaron: [String], conMinutos m: Double = 10) -> Bool {
    let p = persona("n", entro: t0.addingTimeInterval(-h * 3600))
    return O.esNuevo(p, notas: hablaron.map { nota($0, haceMin: m) }, ahora: t0)
}
revisa(esNuevo(entroHaceHoras: 1, hablaron: []), "quien entró hace 1 hora es nuevo")
revisa(esNuevo(entroHaceHoras: 47, hablaron: []) && !esNuevo(entroHaceHoras: 49, hablaron: []), "a las 48 horas deja de ser nuevo")
revisa(esNuevo(entroHaceHoras: 1, hablaron: ["a", "b", "c", "d"]), "con 4 personas que hablaron después, sigue nuevo")
revisa(!esNuevo(entroHaceHoras: 1, hablaron: ["a", "b", "c", "d", "e"]), "con 5 personas que hablaron después, deja de ser nuevo")
revisa(esNuevo(entroHaceHoras: 1, hablaron: ["a", "a", "a", "b", "b", "n", "n"]), "cuentan personas distintas, no notas, y no las suyas")
revisa(esNuevo(entroHaceHoras: 3, hablaron: ["a", "b", "c", "d", "e"], conMinutos: 200), "lo que se habló antes de que entrara no cuenta")

let conNuevo = doce + [persona("nuevo", entro: t0.addingTimeInterval(-600))]
let oN = orden(conNuevo, notas12)
revisa(oN[0] == ["nuevo", "p0", "p1", "p2", "p3"], "un nuevo entra a la 1ª (primero) y empuja al último a la 2ª")
revisa(oN[1].contains("p4"), "el último de la 1ª queda en la 2ª")
let oViejo = orden(conNuevo, notas12, ahora: t0.addingTimeInterval(49 * 3600))
revisa(!oViejo[0].contains("nuevo"), "a las 48 h el nuevo se acomoda según cuánto habla")
let sieteNuevos = doce + (0..<7).map { persona("m\($0)", entro: t0.addingTimeInterval(Double(-60 * ($0 + 1)))) }
let o7 = orden(sieteNuevos, notas12)
revisa(o7[0] == (0..<7).map { "m\($0)" }, "con 7 nuevos, los 7 en la 1ª (el más reciente primero): la única vez que pasa de 5")
revisa(o7[1].count == 6, "y la 2ª sigue con 6")
revisa(O.etiquetaNuevo("Mara") == "Nueva" && O.etiquetaNuevo("Inés") == "Nueva" && O.etiquetaNuevo("Gael") == "Nuevo", "«Nueva» o «Nuevo», como el banco")

// MARK: - El grupo de ejemplo y su «Simular»

let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("clubs-orbitas-\(getpid())", isDirectory: true)
let ej = ClubsServidorEjemplo(ahora: t0, carpeta: carpeta)
let oE = orden(ej.grupo.personas, ej.historiasAhora(desde: nil))
revisa(oE[0] == ["emilio", "tomas", "santi", "abril", "vera"], "ejemplo: en la 1ª, las 5 que hablaron más recién")
revisa(oE[1] == ["lucia", "nico", "marta", "joel", "ivan", "paula"], "ejemplo: en la 2ª, Lucía (2 notas) y luego por la más reciente")
revisa(oE[2].count == 7 && oE[2].first == "tu", "ejemplo: en la 3ª, quienes no han hablado (tú incluido)")
let mara = ej.entrarAhora(ahora: t0)
revisa(mara?.nombre == "Mara" && ej.grupo.personas.count == 19, "«Entra alguien nuevo»: entra Mara (19 personas)")
let oM = orden(ej.grupo.personas, ej.historiasAhora(desde: nil))
revisa(oM[0] == ["mara", "emilio", "tomas", "santi", "abril"], "Mara llega a la 1ª y Vera baja a la 2ª")
var fuera: Set<String> = ["tu", "mara"]
let callado = O.callado(oM, excluir: fuera, vez: 0)
revisa(callado != nil && oM[2].contains(callado!) && !fuera.contains(callado!), "«Habla alguien callado»: alguien de la 3ª que no eres tú ni un nuevo")
_ = ej.hablaAhora(callado!, ahora: t0.addingTimeInterval(60))
let oH = orden(ej.grupo.personas, ej.historiasAhora(desde: nil), ahora: t0.addingTimeInterval(61))
revisa(oH[0] == ["mara", callado!, "emilio", "tomas", "santi"], "quien habló sube a la 1ª (detrás de la nueva) y Abril baja a la 2ª")
revisa(oH[1].contains("abril"), "Abril queda en la 2ª")
revisa(ej.historiasAhora(desde: nil).last?.vista == false, "la nota simulada llega sin oír («N nuevas» sube)")
for (i, id) in ["hugo", "elsa", "teo", "noa"].enumerated() { _ = ej.hablaAhora(id, ahora: t0.addingTimeInterval(Double(120 + i))) }
let oF = orden(ej.grupo.personas, ej.historiasAhora(desde: nil), ahora: t0.addingTimeInterval(200))
revisa(callado == "paula" && !O.esNuevo(ej.grupo.persona("mara")!, notas: ej.historiasAhora(desde: nil), ahora: t0.addingTimeInterval(200)),
       "tras 5 personas que hablaron, Mara deja de ser nueva")
revisa(!oF[0].contains("mara") || oF[0].first != "mara", "y ya no va primero por ser nueva")
revisa(oF[0].count == 5 && oF[1].count == 6, "y las órbitas siguen con 5 y 6")
_ = ej.entrarAhora(); _ = ej.entrarAhora()
revisa(ej.entrarAhora() == nil && ej.grupo.personas.count == 21, "cuando ya entraron todas las inventadas, no entra nadie más")
fuera = Set(ej.grupo.personas.map(\.id))
revisa(O.callado(oF, excluir: fuera, vez: 3) == nil, "sin nadie callado, no simula")
revisa(O.callado([["a"], ["b", "c"], []], excluir: [], vez: 1) == "c", "si la 3ª está vacía, alguien de la 2ª")
ej.cerrar()

// MARK: - Los lugares sin cruces (método húngaro)

var semilla: UInt64 = 42
func azar() -> Double { semilla = semilla &* 6364136223846793005 &+ 1442695040888963407; return Double(semilla >> 11) / Double(1 << 53) }
func permutaciones(_ n: Int) -> [[Int]] {
    if n == 0 { return [[]] }
    return permutaciones(n - 1).flatMap { p in (0...p.count).map { i in var q = p; q.insert(n - 1, at: i); return q } }
}
var exacto = true
for n in [1, 2, 3, 5, 6] {
    let perms = permutaciones(n)
    for _ in 0..<20 {
        let C = (0..<n).map { _ in (0..<n).map { _ in (azar() * 100).rounded() } }
        let r = O.hungaro(C)
        let suma = (0..<n).reduce(0.0) { $0 + C[$1][r[$1]] }
        let mejor = perms.map { p in (0..<n).reduce(0.0) { $0 + C[$1][p[$1]] } }.min()!
        if Set(r).count != n || !cerca(suma, mejor) { exacto = false }
    }
}
revisa(exacto, "el húngaro da siempre el reparto más corto (contra todas las permutaciones)")
revisa(O.hungaro([]) == [], "sin personas, nada")

let h5 = O.huecos(O.geometria(ancho: 390, alto: 300), orbita: 0, cuantos: 5)
revisa(O.metas(huecos: h5, desde: [Double](repeating: .nan, count: 5)) == h5, "al abrir, cada uno a su lugar en orden")
let corridos = h5.map { $0 + 0.2 }
let m5 = O.metas(huecos: h5, desde: corridos)
revisa(zip(m5, h5).allSatisfy { cerca($0, $1, 1e-9) }, "si todos se corrieron un poco, cada uno vuelve a su lugar más cercano (nadie cruza)")
let girados = Array(corridos[2...] + corridos[..<2]).map { $0 + 4 * Double.pi }
let mg = O.metas(huecos: h5, desde: girados)
revisa(zip(mg, girados).allSatisfy { abs($0 - $1) <= Double.pi + 1e-9 }, "nunca da la vuelta entera: la meta queda a menos de media vuelta")
revisa(zip(mg, girados).allSatisfy { abs($0 - $1) < 0.25 }, "con las vueltas de más, igual va al lugar de al lado")
revisa(cerca(O.envuelve(3 * Double.pi), Double.pi) || cerca(O.envuelve(3 * Double.pi), -Double.pi), "envuelve lleva a −π…π")
revisa((0..<50).allSatisfy { i in let a = O.envuelve(Double(i) * 1.7 - 40); return a >= -Double.pi && a <= Double.pi }, "envuelve siempre en −π…π")

// MARK: - La geometría del banco

var cabe = true, orden3 = true, centroLibre = true, finita = true
for (W, H) in [(390.0, 300.0), (360.0, 260.0), (390.0, 420.0), (300.0, 520.0), (820.0, 600.0), (1180.0, 760.0), (320.0, 220.0)] {
    let g = O.geometria(ancho: W, alto: H)
    if !(g.o[0].p > g.o[1].p && g.o[1].p > g.o[2].p) { orden3 = false }
    if !(g.o[0].ry < g.o[1].ry && g.o[0].rx < g.o[1].rx && g.o[1].rx <= g.o[2].rx + 1e-9 && g.o[2].rx < g.o[3].rx) { orden3 = false }
    if g.o[0].ry - g.o[0].p / 2 < g.centro / 2 - 1e-9 || g.o[0].rx - g.o[0].p / 2 < g.centro / 2 - 1e-9 { centroLibre = false }
    for (k, n) in [(0, 5), (1, 6), (2, 7), (2, 9)] {
        for th in O.huecos(g, orbita: k, cuantos: n) {
            let pt = O.punto(g.o[k], th)
            if abs(pt.x) + g.o[k].p / 2 > W / 2 + 0.5 || abs(pt.y) + g.o[k].p / 2 > H / 2 + 0.5 { cabe = false }
        }
    }
    if !(g.u >= 0.55 && g.u <= 2.3 && g.centro.isFinite && g.centro > 0) { finita = false }
}
revisa(cabe, "todas las caras caben en la escena (teléfono, iPad, vertical y apaisado)")
revisa(orden3, "las órbitas crecen hacia afuera y las caras se achican")
revisa(centroLibre, "las caras de la 1ª no tapan el círculo del centro")
revisa(finita, "la escala queda entre 0,55 y 2,3")
let rara = O.geometria(ancho: .nan, alto: 0)
revisa(rara.centro.isFinite && rara.o.count == 4 && rara.o.allSatisfy { $0.rx.isFinite && $0.ry.isFinite }, "un tamaño inválido no rompe nada")
let gT = O.geometria(ancho: 390, alto: 300)
revisa(gT.lados > 0, "en el teléfono la 3ª órbita va a los lados (como la captura del banco)")
let h7 = O.huecos(gT, orbita: 2, cuantos: 7)
revisa(h7.count == 7 && h7.prefix(4).allSatisfy { abs($0) <= gT.lados } && h7.suffix(3).allSatisfy { abs(O.envuelve($0 - Double.pi)) <= gT.lados },
       "la 3ª a los lados: 4 a la derecha y 3 a la izquierda")
let h6 = O.huecos(gT, orbita: 1, cuantos: 6)
revisa(h6.count == 6 && zip(h6, h6.dropFirst()).allSatisfy { cerca($1 - $0, Double.pi / 3) }, "la 2ª repartida parejo")
revisa(cerca(h5[0], -Double.pi / 2), "la 1ª empieza arriba")
revisa(O.huecos(gT, orbita: 0, cuantos: 0).isEmpty, "sin nadie, sin lugares")
revisa(O.guia(gT, orbita: 2).count == 2 && O.guia(gT, orbita: 0).count == 1 && O.guia(gT, orbita: 0)[0].count == 49, "las guías: la 3ª en dos tramos")
func igual(_ a: O.Orbita, _ b: O.Orbita) -> Bool { cerca(a.rx, b.rx, 1e-9) && cerca(a.ry, b.ry, 1e-9) && cerca(a.p, b.p, 1e-9) && cerca(a.e, b.e, 1e-9) }
revisa(igual(O.radios(gT, 1), gT.o[0]) && igual(O.radios(gT, 2), gT.o[1]) && igual(O.radios(gT, 4), gT.o[3]), "la órbita continua pasa por cada órbita")
let medio = O.radios(gT, 1.5)
revisa(medio.ry > gT.o[0].ry && medio.ry < gT.o[1].ry && medio.p < gT.o[0].p && medio.p > gT.o[1].p, "entre dos órbitas cambian el radio y el tamaño a la vez")
revisa(igual(O.radios(gT, 0), gT.o[0]) && igual(O.radios(gT, 9), gT.o[3]) && igual(O.radios(gT, .nan), gT.o[2]), "fuera de 1…4 se queda en la orilla")
let circ = O.Orbita(rx: 10, ry: 20, p: 5, e: 1)
revisa(cerca(O.punto(circ, 0).x, 10) && cerca(O.punto(circ, -Double.pi / 2).y, -20) && cerca(O.punto(circ, Double.pi).x, -10),
       "el punto: 0 a la derecha, −π/2 arriba")

// MARK: - El resorte del viaje

var rv = O.Resorte.seguir(3, eps: 0.002)
rv.a(1)
var pasos = 0, menor = 3.0
while rv.paso(1.0 / 60) && pasos < 600 { pasos += 1; menor = min(menor, rv.x) }
revisa(rv.enReposo && rv.x == 1 && pasos < 180, "llega a su órbita en menos de 3 s y se queda justo ahí")
revisa(menor > 1 - 0.2, "rebota poco (seguir: 0,5 s · 0,8)")
var ri = O.Resorte.seguir(0, eps: 0.001)
ri.a(1)
for _ in 0..<10 { ri.paso(1.0 / 60) }
let antes = ri.x, vel = ri.v
ri.a(-1)
revisa(ri.x == antes && ri.v == vel && vel > 0, "se puede interrumpir: cambia de meta sin saltar y con su velocidad")
for _ in 0..<600 { ri.paso(1.0 / 60) }
revisa(ri.enReposo && ri.x == -1, "y llega a la nueva meta")
var rp = O.Resorte.seguir(2, eps: 0.002)
rp.a(5); rp.pon(1)
revisa(rp.enReposo && rp.x == 1 && !rp.paso(1.0 / 60), "pon: ya está ahí, sin viaje («Reducir movimiento»)")
var rn = O.Resorte.seguir(0, eps: 0.002)
rn.a(1); rn.paso(.nan); rn.paso(.infinity); rn.a(.nan)
revisa(rn.x.isFinite && rn.meta == 1, "un reloj o una meta inválida no lo rompen")
var th = O.Resorte.seguir(0, eps: 0.0015), ro = O.Resorte.seguir(3, eps: 0.002)
th.a(1.2); ro.a(1)
var curva = false
for _ in 0..<30 { th.paso(1.0 / 60); ro.paso(1.0 / 60); if th.x > 0.1 && th.x < 1.1 && ro.x > 1.1 && ro.x < 2.9 { curva = true } }
revisa(curva, "ángulo y órbita viajan a la vez: el camino es una curva")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
