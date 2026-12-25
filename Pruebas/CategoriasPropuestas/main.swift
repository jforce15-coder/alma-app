// Pruebas de Más categorías propuestas (Alma/CategoriasPropuestasReglas.swift). Fotos y lugares inventados: nada de nadie.
//   swiftc Alma/OrdenarReglas.swift Alma/CategoriasReglas.swift Alma/CategoriasPropuestasReglas.swift \
//     Pruebas/CategoriasPropuestas/main.swift -o /tmp/categoriaspropuestas && /tmp/categoriaspropuestas
// Las corre el robot en cada PR (testflight.yml, «Probar Categorías propuestas»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CategoriasReglas
typealias O = OrdenarReglas
typealias P = CategoriasPropuestasReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
let base: Date = {
    var c = DateComponents(); c.year = 2025; c.month = 2; c.day = 1; c.hour = 12
    return O.calendario.date(from: c)!
}()
/// El día `n` desde el 1 de febrero de 2025, al mediodía.
func dia(_ n: Int) -> Date { base.addingTimeInterval(Double(n) * 86_400) }
func foto(_ id: String, _ d: Date?, _ t: O.TipoFoto = .otros, _ l: O.Lugar? = nil) -> O.Foto {
    var x = O.Foto(id: id, fecha: d, bytes: 1)
    x.tipoGuardado = t; x.caras = 0; x.lugar = l
    return x
}
/// `n` fotos seguidas: la i, el día desde + i * cada.
func tanda(_ p: String, _ n: Int, desde: Int, cada: Int = 1, _ t: O.TipoFoto, _ l: O.Lugar?) -> [O.Foto] {
    var r: [O.Foto] = []
    for i in 0 ..< n { r.append(foto(p + String(i), dia(desde + i * cada), t, l)) }
    return r
}
let casa = O.Lugar(lat: 10, lng: 10)
let cerca = O.Lugar(lat: 10.3, lng: 10.3)      // unos 47 km
let lejos = O.Lugar(lat: 20, lng: 30)
let otraCasa = O.Lugar(lat: 40, lng: -20)

revisa(abs(P.km(O.Lugar(lat: 0, lng: 0), O.Lugar(lat: 0, lng: 1)) - 111.2) < 0.2 && P.km(casa, casa) == 0, "la distancia sale bien")
revisa(P.km(casa, cerca) < P.kmLejos && P.km(casa, lejos) > P.kmLejos, "cerca y lejos de casa")

// Viajes: 30 días en casa, un viaje de 3 días y de vuelta.
let enCasa = tanda("c", 30, desde: 0, .casa, casa)
let viaje = tanda("v", 3, desde: 30, .paisajes, lejos) + tanda("vv", 3, desde: 30, .paisajes, lejos)
let vuelta = [foto("z1", dia(34), .casa, casa)]
let todo = enCasa + viaje + vuelta
revisa(P.deViaje(todo) == Set(viaje.map { $0.id }), "el viaje son sus fotos seguidas lejos de casa")
revisa(P.deViaje(todo.reversed()) == P.deViaje(todo), "da igual en qué orden lleguen")
revisa(P.deViaje(enCasa + tanda("e", 6, desde: 30, cada: 0, .paisajes, lejos)).isEmpty, "una excursión de un solo día no es un viaje")
revisa(P.deViaje(enCasa + tanda("e", 6, desde: 30, .paisajes, cerca)).isEmpty, "cerca de casa no es un viaje")
revisa(P.deViaje(enCasa + tanda("e", 4, desde: 30, .paisajes, lejos)).isEmpty, "con menos de 5 fotos no")
revisa(P.deViaje(enCasa + tanda("e", 6, desde: 30, cada: 5, .paisajes, lejos)).isEmpty, "días sueltos y separados no hacen un viaje")
revisa(P.deViaje(viaje).isEmpty, "si no se sabe dónde es casa, no se propone nada")
revisa(P.deViaje(enCasa + tanda("s", 6, desde: 30, .paisajes, nil)).isEmpty, "sin lugar no hay viaje")
var conPapeles = viaje
conPapeles.append(foto("papel", dia(31), .documentos, lejos))
var cap = foto("cap", dia(31), .otros, lejos); cap.esCaptura = true
conPapeles.append(cap)
revisa(P.deViaje(enCasa + conPapeles) == Set(viaje.map { $0.id }), "un papel o una captura del viaje no entran en Viajes")
let dosCasas = tanda("a", 60, desde: 0, .casa, casa) + tanda("b", 50, desde: 60, .casa, otraCasa)
revisa(P.deViaje(dosCasas).isEmpty, "quien vive entre dos lugares: ninguno es un viaje")
revisa(P.deViaje(dosCasas + tanda("w", 6, desde: 110, .paisajes, lejos)).count == 6, "y desde ahí, un viaje sí")

// Fotos artísticas y Personas
var bonita = foto("bonita", dia(1), .paisajes); bonita.estetica = O.notaBonita
revisa(P.esArtistica(bonita), "con nota de bonita es artística")
var papel = bonita; papel.tipoGuardado = .documentos
var util = bonita; util.utilitaria = true
var sosa = bonita; sosa.estetica = O.notaBonita - 0.1
var sinNota = bonita; sinNota.estetica = nil
revisa(!P.esArtistica(papel) && !P.esArtistica(util) && !P.esArtistica(sosa) && !P.esArtistica(sinNota), "un papel, una utilitaria, una sosa o una sin nota: no")
var gente = foto("gente", dia(2), .paisajes); gente.caras = 3
var pasaporte = foto("pasaporte", dia(2), .documentos); pasaporte.caras = 1
var sinMirar = foto("sinmirar", dia(2), .paisajes); sinMirar.caras = nil
var retrato = foto("retrato", dia(2), .personas); retrato.caras = 1
revisa(P.conPersonas(gente) && !P.conPersonas(pasaporte) && !P.conPersonas(sinMirar) && !P.conPersonas(retrato), "con caras se suma a Personas; un documento, una sin mirar o una que ya está ahí, no")

// Meter: se suma sin sacarla de la suya, por años y sin pisar lo del usuario
func mete(_ fs: [O.Foto], _ e: C.Estado = C.Estado()) -> C.Estado {
    C.porDefecto(C.meter(fs, en: e, todas: true, ademas: P.ademas(fs), propuestas: P.todas))
}
let e = mete(todo + [bonita, gente])
revisa(e.piezas["v0"]?.en == ["fab-paisajes·2025", "fab-viajes·2025"], "la foto del viaje sigue en Paisajes y también está en Viajes, en su año")
revisa(e.piezas["gente"]?.en == ["fab-paisajes·2025", "fab-personas·2025"] && e.piezas["bonita"]?.en == ["fab-paisajes·2025", "fab-artisticas·2025"], "la de caras y la artística, igual")
revisa(e.piezas["c1"]?.en == ["fab-casa·2025"], "las demás, solo en la suya")
let ids = e.categorias.map { $0.id }
revisa(ids.firstIndex(of: "fab-viajes")! < ids.firstIndex(of: "fab-otros")! && C.tarjetas(e).first { $0.id == "fab-viajes" }.map { C.chip($0) } == "Propuesta", "Viajes sale como Propuesta, antes de Otros")
revisa(mete(todo + [bonita, gente], e) == e, "ordenar otra vez lo mismo no cambia nada")
revisa(!mete(enCasa).categorias.contains { $0.id == "fab-viajes" || $0.id == "fab-artisticas" }, "sin fotos para ellas, no nacen")
let suya = try! C.aplicar(.crearVacia(nombre: "viajes"), a: mete(enCasa), nuevoId: "u-v").estado
let conSuya = mete(todo, suya)
revisa(!conSuya.categorias.contains { $0.id == "fab-viajes" } && conSuya.piezas["v0"]?.en == ["fab-paisajes·2025"], "si ya tienes una que se llama Viajes, Alma no hace otra ni la llena")
let movida = try! C.aplicar(.mover(pieza: "v0", de: "fab-viajes·2025", a: "fab-comida"), a: e, nuevoId: "u-x").estado
revisa(mete(todo + [bonita, gente], movida).piezas["v0"]?.en == ["fab-paisajes·2025", "fab-comida·2025"], "la que Tú moviste no vuelve a Viajes")
let junta = try! C.aplicar(.juntar("fab-viajes", en: "fab-paisajes"), a: C.meter(todo, en: C.Estado(), todas: true, ademas: P.ademas(todo), propuestas: P.todas), nuevoId: "u-y").estado
let nuevas = todo + [foto("v9", dia(32), .comida, lejos)]
revisa(C.meter(nuevas, en: junta, todas: true, ademas: P.ademas(nuevas), propuestas: P.todas).piezas["v9"]?.en == ["fab-comida", "fab-paisajes"], "si juntaste Viajes en otra, lo nuevo del viaje va a esa")
let ren = try! C.aplicar(.renombrar(categoria: "fab-viajes", nombre: "Mis paseos"), a: e, nuevoId: "u-z").estado
revisa(mete(todo + [bonita, gente], ren).categorias.filter { $0.id == "fab-viajes" }.map { $0.nombre } == ["Mis paseos"], "renombrada, sigue siendo la misma")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Todo bien")
