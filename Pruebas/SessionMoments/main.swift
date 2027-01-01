// Pruebas de las Sessions de Moments (Moments/SessionMomentsReglas.swift; Juan, 1-ene-2027): agrupar por salida (pausa de 60 min,
// medianoche, otra zona horaria), corregir a mano, el nombre, escoger para el video y la receta Editorial.
//   swiftc Moments/CamaraReglas.swift Alma/RecopiladoReglas.swift Alma/MomentsGuardadoReglas.swift Moments/SessionMomentsReglas.swift Pruebas/SessionMoments/main.swift -o /tmp/session-moments && /tmp/session-moments
// Las corre el robot en cada PR (testflight.yml, «Probar las Sessions de Moments»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CamaraReglas
typealias S = SessionMomentsReglas

let gt = TimeZone(identifier: "America/Guatemala")!, es = TimeZone(identifier: "Europe/Madrid")!
func hora(_ texto: String, _ z: TimeZone = gt) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = z
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: texto)!
}
func m(_ texto: String, _ z: TimeZone = gt, zona: String? = nil) -> S.Grabado { S.Grabado(id: UUID(), creado: hora(texto, z), duracion: 5, zona: zona) }
func ids(_ s: S.Session) -> [UUID] { s.moments.map(\.id) }

// MARK: - Agrupar

let a1 = m("2026-03-05 16:00"), a2 = m("2026-03-05 16:20"), a3 = m("2026-03-05 17:20")   // 60 min justos: sigue
let b1 = m("2026-03-05 18:21"), b2 = m("2026-03-05 18:30")                               // 61 min: otra
let dia = [b2, b1, a3, a2, a1]   // como llega: el más nuevo primero
var ses = S.agrupar(dia)
revisa(ses.map(ids) == [[b1.id, b2.id], [a1.id, a2.id, a3.id]], "una pausa de más de 60 min abre otra Session; la más nueva primero y sus Moments en orden")
revisa(S.pausa == 3600 && S.agrupar([]).isEmpty, "la pausa es una sola constante; sin Moments no hay Sessions")
revisa(S.agrupar([m("2026-03-06 00:20"), m("2026-03-05 23:50")]).count == 1, "cruzar la medianoche no parte la salida")
let vuelo = [m("2026-03-05 23:30", es, zona: "Europe/Madrid"), m("2026-03-05 16:00", gt, zona: "America/Guatemala")]
revisa(S.agrupar(vuelo).count == 1, "cambiar de zona horaria tampoco: cuenta el instante (16:00 en Guatemala y 23:30 en Madrid son 30 min)")
let t0 = hora("2026-03-05 10:00"), ig1 = S.Grabado(id: UUID(), creado: t0, duracion: 5), ig2 = S.Grabado(id: UUID(), creado: t0, duracion: 5)
revisa(ids(S.agrupar([ig2, ig1])[0]) == [ig1.id, ig2.id], "con la misma hora, quedan en el orden en que se grabaron")

// MARK: - Corregir a mano

var aj = S.Ajustes()
aj = S.nombrar(ses[1], "  Camino   al río ", aj)
revisa(S.agrupar(dia, aj)[1].nombre == "Camino al río" && S.agrupar(dia, aj)[0].nombre == nil, "el nombre a mano, limpio, solo en su Session")
aj = S.conVideo(ses[1], UUID(), aj)
revisa(S.agrupar(dia, aj)[1].video != nil, "la Session recuerda su video")
aj = S.unir(ses[0], con: S.agrupar(dia, aj)[1], aj)
ses = S.agrupar(dia, aj)
revisa(ses.count == 1 && ses[0].moments.count == 5 && ses[0].nombre == "Camino al río" && ses[0].video == nil, "unir junta las dos, con el nombre de la que lo tenía; el video de antes ya no es el suyo")
let c1 = m("2026-03-05 18:45")
revisa(S.agrupar([c1] + dia, aj).count == 1 && S.agrupar([c1] + dia, aj)[0].nombre == "Camino al río", "un Moment nuevo entra a su Session sin perder lo corregido")
revisa(!S.puedeSeparar(ses[0], desde: a1.id) && S.separar(ses[0], desde: a1.id, aj) == aj, "en el primero no hay nada que separar")
aj = S.separar(ses[0], desde: a2.id, aj)
ses = S.agrupar(dia, aj)
revisa(ses.map(ids) == [[a2.id, a3.id, b1.id, b2.id], [a1.id]], "separar parte justo en ese Moment")
revisa(ses[0].nombre == nil && ses[1].nombre == "Camino al río", "y el nombre se queda con la primera parte")
aj = S.unir(ses[0], con: ses[1], aj)
revisa(S.agrupar(dia, aj).count == 1, "se puede volver a unir")
aj = S.Ajustes()
aj = S.quitar(a2.id, S.quitar(a1.id, aj))
ses = S.agrupar(dia, aj)
revisa(ids(ses[1]) == [a3.id] && ses[1].id == a1.id && S.sueltos(dia, aj).map(\.id) == [a2.id, a1.id], "quitar lo saca de la Session, no de los Moments")
let largo = [m("2026-03-05 11:40"), m("2026-03-05 10:50"), m("2026-03-05 10:00")]
revisa(S.agrupar(largo, S.quitar(largo[1].id, aj)).count == 1, "quitar el de en medio no parte la salida en dos")
revisa(S.agrupar(dia, S.unir(ses[0], con: ses[1], aj)).map(ids) == [[a3.id, b1.id, b2.id]], "unir con una Session que tiene quitados no los trae de vuelta")
aj = S.devolver(a2.id, S.quitar(a3.id, aj))
revisa(ids(S.agrupar(dia, aj)[1]) == [a2.id], "y se puede devolver")
revisa(S.agrupar(dia, S.quitar(a2.id, aj)).count == 1, "una Session sin Moments no sale")
let guardado = try! JSONDecoder().decode(S.Ajustes.self, from: JSONEncoder().encode(aj))
revisa(guardado == aj && (try! JSONDecoder().decode(S.Ajustes.self, from: Data("{}".utf8))) == S.Ajustes(), "lo corregido se guarda y se lee igual; un archivo sin campos abre vacío")
revisa(S.agrupar(dia, S.nombrar(ses[0], String(repeating: "río ", count: 40), aj))[0].nombre!.count <= S.nombreMaximo, "un nombre larguísimo se corta")
revisa(S.agrupar(dia, S.nombrar(ses[0], "  ", S.nombrar(ses[0], "Mar", aj)))[0].nombre == nil, "vacío, vuelve al de fábrica")

// MARK: - Cómo se llama

func una(_ x: S.Grabado...) -> S.Session { S.agrupar(x.reversed())[0] }
let tarde = una(m("2026-12-31 17:10", zona: "America/Guatemala"), m("2026-12-31 17:50", zona: "America/Guatemala"), m("2026-12-31 18:32", zona: "America/Guatemala"))
revisa(S.titulo(tarde, ahora: hora("2026-12-31 20:00"), aqui: gt) == "Hoy por la tarde", "«Hoy por la tarde»")
revisa(S.titulo(tarde, ahora: hora("2027-01-01 08:00"), aqui: gt) == "Ayer por la tarde", "«Ayer por la tarde», también al cambiar de año")
revisa(S.titulo(tarde, ahora: hora("2027-01-02 08:00"), aqui: gt) == "Jueves 31 de diciembre · tarde", "«Jueves 31 de diciembre · tarde» después")
revisa(S.titulo(tarde, ahora: hora("2027-12-30 08:00"), aqui: gt) == "Jueves 31 de diciembre de 2026 · tarde", "casi un año después, con su año")
revisa(S.titulo(tarde, ahora: hora("2027-01-01 15:00", es), aqui: es) == "Ayer por la tarde" && S.detalle(tarde, aqui: es).hasSuffix("17:10"), "mirada desde otro país, dice la hora de allá")
revisa(S.detalle(tarde, aqui: gt) == "3 Moments · 1 h 22 min · 17:10", "cuántos, cuánto duró y a qué hora")
revisa(S.detalle(una(m("2026-12-31 07:05")), aqui: gt) == "1 Moment · 7:05", "con uno solo no hay duración")
revisa(S.titulo(una(m("2026-12-31 05:59")), ahora: hora("2026-12-31 20:00"), aqui: gt) == "Hoy de madrugada" && S.parte(hora: 6).nombre == "mañana" && S.parte(hora: 12).nombre == "tarde" && S.parte(hora: 20).nombre == "noche", "madrugada, mañana, tarde y noche")

let p = S.portada(tarde, aqui: gt)
revisa(p.plantilla == .editorial && p.grande == "Jueves" && p.cursiva == "por la tarde" && p.chica == "31 DE DICIEMBRE", "la portada nunca dice «ayer»: el video se queda")
var conNombre = tarde
conNombre.nombre = "Camino al río"
let pn = S.portada(conNombre, aqui: gt)
revisa(pn.grande == "Camino" && pn.cursiva == "al río" && pn.chica == "JUEVES 31 DE DICIEMBRE" && C.firma(pn) == "Camino al río", "con nombre: dos ideas, la fecha y la firma")
revisa(S.dosIdeas("Atardecer") == ("Atardecer", "") && S.dosIdeas("Tarde larga") == ("Tarde larga", "") && S.dosIdeas("Un día muy largo") == ("Un día", "muy largo"), "sin palabra de enlace: entero o a la mitad")

// MARK: - Escoger para el video

func salida(_ minutos: [Double]) -> S.Session {
    S.agrupar(minutos.map { S.Grabado(id: UUID(), creado: t0.addingTimeInterval($0 * 60), duracion: 5) })[0]
}
let corta = salida([0, 5, 20, 40])
revisa(S.elegir(corta).ids == ids(corta) && S.aviso(S.elegir(corta)) == nil, "si caben, entran todos, en su orden, y no hay nada que avisar")
let larga = salida((0 ..< 40).map { Double($0) * 3 }), el = S.elegir(larga)
let lugares = el.ids.map { ids(larga).firstIndex(of: $0)! }
revisa(el.ids.count == S.maximo && lugares == lugares.sorted() && Set(lugares).count == S.maximo, "de 40 escoge 15 distintos, en su orden")
revisa(lugares.first == 0 && lugares.last == 39 && zip(lugares, lugares.dropFirst()).allSatisfy { $1 - $0 <= 4 }, "repartidos por toda la salida, con el primero y el último")
revisa(S.aviso(el) == "Usé 15 de 40 Moments, repartidos por toda la salida.", "y lo dice")
let rafaga = salida((0 ..< 30).map { Double($0) * 0.1 } + [30, 60, 90, 120])
revisa(S.elegir(rafaga).ids.suffix(4) == ids(rafaga).suffix(4), "una ráfaga no deja fuera lo que pasó después")
revisa(S.repartir(larga.moments, 2).map(\.id) == [larga.moments[0].id, larga.moments[39].id] && S.repartir(salida((0 ..< 16).map { Double($0) }).moments, 15).count == 15, "también con 2 y con uno de más")

let gris = [Double](repeating: 0.5, count: 192), otra = [Double](repeating: 0.7, count: 192)
var casi = gris; casi[0] = 0.9
revisa(S.parecidas(gris, casi) && !S.parecidas(gris, otra) && !S.parecidas([], []) && !S.parecidas(gris, [0.5]), "casi iguales sí; distintas, vacías o sin medir, no")
let trio = salida([0, 1, 2, 30])
let h = Dictionary(uniqueKeysWithValues: zip(ids(trio), [gris, casi, otra, otra]))
let et = S.elegir(trio, huellas: h)
revisa(et.ids == [ids(trio)[0], ids(trio)[2], ids(trio)[3]] && et.parecidos == 1, "dos casi iguales seguidas: queda una; lejos en el tiempo no se comparan")
revisa(S.aviso(et) == "Usé 3 de 4 Moments. Uno quedó fuera por ser casi igual a otro.", "y también lo dice")
revisa(S.aviso(et, sinLeer: 1) == "Usé 2 de 4 Moments. Uno quedó fuera por ser casi igual a otro. Uno no se pudo leer.", "si un archivo no se pudo leer, lo dice")
revisa(S.porMirar(trio) == Set(ids(trio).prefix(3)), "solo se miran los que se grabaron casi seguidos")
let gemelas = salida([0, 1, 2])
revisa(S.elegir(gemelas, huellas: Dictionary(uniqueKeysWithValues: ids(gemelas).map { ($0, gris) })).ids == [ids(gemelas)[0], ids(gemelas)[2]], "si todas se parecen, quedan la primera y la última")

// MARK: - La receta

func video(_ n: Int, _ segundos: Double = 5) -> C.Rollo {
    var r = C.Rollo(numero: 1, creado: t0)
    r.tomas = (0 ..< n).map { _ in C.tomaMoment(archivo: "m.mov", duracion: segundos) }
    return S.vestir(r, titulo: p)
}
func dura(_ r: C.Rollo) -> Double { C.linea(r.tomas, fundido: r.fundido ?? 0).last?.hasta ?? 0 }
revisa((1 ... S.maximo).allSatisfy { dura(video($0)) <= S.videoMaximo + 0.001 }, "nunca pasa de 45 s, de 1 a 15 Moments")
revisa(dura(video(15)) > 38 && video(15).tomas.allSatisfy { $0.fin - $0.inicio >= 2.8 }, "con 15, ritmo tranquilo: cada uno se ve casi 3 s o más")
revisa(video(20, 0.4).tomas.allSatisfy { $0.inicio >= 0 && $0.fin <= 0.4 + 0.001 && $0.fin > $0.inicio }, "un Moment cortito no se sale de su tiempo")
let v = video(6)
revisa(v.look == .editorial && v.fundido == 0.6 && v.titulo == p && v.voz == nil && C.textoGancho(v.gancho).isEmpty, "Look y plantilla Editorial, fundidos, sin gancho y mudo")
revisa(v.tomas.allSatisfy { abs(($0.inicio + $0.fin) / 2 - 2.5) < 0.001 }, "de cada Moment, el centro")
let leido = try! JSONDecoder().decode(C.Rollo.self, from: JSONEncoder().encode(v))
revisa(leido == v, "se guarda y se lee igual, con su fundido")

// MARK: - Fundidos, portada y firma

let l = C.linea(v.tomas, fundido: 0.6), secos = C.linea(v.tomas)
revisa(zip(l, l.dropFirst()).allSatisfy { abs($0.hasta - $1.desde - 0.6) < 0.001 } && abs(secos.last!.hasta - l.last!.hasta - 3) < 0.001, "cada toma se encima 0,6 s con la siguiente")
revisa(zip(secos, secos.dropFirst()).allSatisfy { $0.hasta == $1.desde }, "sin fundido, cortes secos como siempre")
let cortitas = C.linea([0.9, 0.9, 0.9].map { C.tomaMoment(archivo: "m.mov", duracion: $0) }, fundido: 0.6)
revisa(cortitas[0].hasta <= cortitas[2].desde + 0.001, "una toma nunca se funde con dos a la vez")
if let a = C.tramoPortada(total: 30, conGancho: false), let b = C.tramoFirma(total: 30, finGancho: nil) {
    revisa(a.inicio == 0 && abs(a.fin - 3.2) < 0.001 && abs(b.inicio - 27.6) < 0.001 && b.fin == 30, "portada al empezar y firma en los últimos 2,4 s")
    revisa(C.opacidadPortada(0, inicio: a.inicio, fin: a.fin) == 0 && C.opacidadPortada(1.6, inicio: a.inicio, fin: a.fin) == 1 && C.opacidadPortada(3.2, inicio: a.inicio, fin: a.fin) == 0, "la portada entra y sale suave")
    revisa(C.opacidadFirma(27, inicio: b.inicio, fin: b.fin) == 0 && C.opacidadFirma(30, inicio: b.inicio, fin: b.fin) == 1, "la firma entra y se queda")
} else { revisa(false, "un video de 30 s lleva portada y firma") }
if let a = C.tramoPortada(total: 5, conGancho: false), let b = C.tramoFirma(total: 5, finGancho: nil) { revisa(a.fin <= b.inicio, "con un solo Moment no se enciman") } else { revisa(false, "con un solo Moment no se enciman") }
revisa(C.tramoPortada(total: 30, conGancho: true) == nil && C.tramoFirma(total: 6, finGancho: 6) == nil, "el gancho manda: un solo texto por pantalla")
revisa(C.cafeSombra.r > C.cafeSombra.g && C.cafeSombra.g > C.cafeSombra.b && C.cafeSombra.b > 0 && C.cafeLuz.r > C.cafeLuz.b && C.cafeLuz.r < 1, "lo negro queda café y lo blanco, crema")
revisa(C.Look.allCases.filter { $0.ajuste.cafe > 0 } == [.editorial], "solo el Look Editorial tiñe de café")

// MARK: - El video es un Recopilado: no cuenta como Moments nuevos ni los copia otra vez a Fotos

typealias Q = RecopiladoReglas
var origen = C.Rollo(numero: 1, creado: t0)
origen.tomas = (0 ..< 3).map { C.tomaMoment(archivo: "m\($0).mov", duracion: 5) }
func hecho(_ r: C.Rollo) -> C.Rollo { S.vestir(Q.armar(r.tomas.map { Q.Elegible(rollo: r, toma: $0, creado: t0) }, numero: 2, creado: t0), titulo: p) }
let suVideo = hecho(origen)
revisa(suVideo.recopilado == true && suVideo.tomas.map(\.id) == origen.tomas.map(\.id), "el video es un Recopilado con las mismas tomas")
let conVideo = Q.elegibles([suVideo, origen])
revisa(conVideo.count == 3 && conVideo.allSatisfy { $0.rollo.id == origen.id && $0.toma.fin == 5 }, "en Tus Moments siguen siendo tres, los de origen y enteros")
revisa(MomentsGuardadoReglas.faltan([suVideo, origen]).count == 3, "a Fotos va cada uno una sola vez")
origen.tomas = origen.tomas.map { var x = $0; x.enFotos = "ya"; return x }
revisa(MomentsGuardadoReglas.faltan([suVideo, origen]).isEmpty, "si ya están en Fotos, el video no los manda otra vez")
revisa(MomentsGuardadoReglas.faltan([hecho(origen)]).isEmpty, "ni aunque se borre su rollo de origen")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
