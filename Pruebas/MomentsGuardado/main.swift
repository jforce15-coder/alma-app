// Pruebas de los Moments que se guardan solos (Alma/MomentsGuardadoReglas.swift; Juan, 1-ene-2027): qué falta en Fotos, sin
// repetir; qué se hace y cuándo; lo apartado que no se pierde; y lo que se dice.
//   swiftc Moments/CamaraReglas.swift Alma/RecopiladoReglas.swift Alma/MomentsGuardadoReglas.swift Pruebas/MomentsGuardado/main.swift -o /tmp/mg && /tmp/mg
// Las corre el robot en cada PR (testflight.yml, «Probar que los Moments se guardan solos»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CamaraReglas
typealias G = MomentsGuardadoReglas

let hoy = Date(timeIntervalSince1970: 1_798_800_000)
func hace(_ horas: Double) -> Date { hoy.addingTimeInterval(-horas * 3600) }
func moment() -> C.Toma { C.tomaMoment(archivo: "moment-\(UUID().uuidString).mov", duracion: 5) }

// MARK: - Qué falta en Fotos

var viejo = C.Rollo(numero: 1, creado: hace(300))
var nuevo = C.Rollo(numero: 2, creado: hace(1))
let a = moment(), b = moment(), c = moment()
viejo.tomas = [a, C.nuevaToma(tipo: .foto, archivo: "f.jpg", duracion: 0, mood: .calma), b]
nuevo.tomas = [C.nuevaToma(tipo: .video, archivo: "v.mov", duracion: 9, mood: .calma), c]
let falta0 = G.faltan([viejo, nuevo])
revisa(falta0.map(\.id) == [c.id, b.id, a.id], "faltan solo los Moments (ni fotos ni videos), el más nuevo primero")

viejo.tomas[2].enFotos = "XYZ/L0/001"
revisa(G.faltan([viejo, nuevo]).map(\.id) == [c.id, a.id], "el que ya está en Fotos no se vuelve a copiar")
revisa(G.faltan([]).isEmpty, "sin rollos no falta nada")

// Un Recopilado lleva la misma toma: ni se copia dos veces ni se olvida que ya está.
let enRec = viejo.tomas[2]
let rec = RecopiladoReglas.armar([.init(rollo: viejo, toma: enRec, creado: hoy), .init(rollo: nuevo, toma: c, creado: hoy)], numero: 3, creado: hoy)
revisa(G.faltan([viejo, nuevo, rec]).filter { $0.id == c.id }.count == 1, "un Moment que también está en un Recopilado se copia una sola vez")
revisa(!G.faltan([rec]).contains { $0.id == b.id }, "aunque se borre su rollo, el Recopilado recuerda que ya está en Fotos")
var soloRec = rec
soloRec.tomas[1].enFotos = "ABC"
revisa(!G.faltan([nuevo, soloRec]).contains { $0.id == c.id }, "basta con que una de sus copias lo recuerde")

// Un rollo escrito por una versión de antes abre igual, y el campo nuevo se guarda y se lee.
let deAntes = String(data: try! JSONEncoder().encode(nuevo), encoding: .utf8)!
revisa(!deAntes.contains("enFotos"), "una toma que no está en Fotos no escribe el campo: es igual a la de antes")
revisa(try! JSONDecoder().decode(C.Rollo.self, from: Data(deAntes.utf8)) == nuevo, "un rollo de antes abre sin perder nada")
revisa(try! JSONDecoder().decode(C.Rollo.self, from: JSONEncoder().encode(viejo)) == viejo, "lo que recuerda la toma se guarda y se lee")

// MARK: - Qué se hace y cuándo

let reciente = G.Trabajo.copiar(.init(rollo: nuevo, toma: c, creado: hace(1)))
let antiguo = G.Trabajo.copiar(.init(rollo: viejo, toma: a, creado: hace(300)))
let apartado = G.PorGuardar(rollo: nuevo.id, fecha: hace(300), fps: 240)
let perdido = G.Trabajo.guardar(apartado)
func con(_ f: (inout G.Ahora) -> Void) -> G.Ahora { var x = G.Ahora(); f(&x); return x }
func puede(_ t: G.Trabajo, _ x: G.Ahora) -> Bool { G.puede(t, x, hoy: hoy) }

revisa([reciente, antiguo, perdido].allSatisfy { puede($0, G.Ahora()) }, "con todo en calma se puede todo")
for (nombre, x) in [("grabando o revisando", con { $0.ocupada = true }), ("con la app al fondo", con { $0.alFrente = false }), ("sin espacio", con { $0.hayEspacio = false })] {
    revisa(![reciente, antiguo, perdido].contains { puede($0, x) }, nombre + " no se hace nada")
}
let viva = con { $0.camaraViva = true }
revisa(puede(reciente, viva) && !puede(antiguo, viva), "con la cámara a la vista se copia el reciente; los de antes esperan")
revisa(puede(perdido, viva), "lo que se podría perder no espera")
for (nombre, x) in [("apagado", con { $0.encendido = false }), ("sin permiso", con { $0.permiso = .no }), ("sin que iOS haya preguntado", con { $0.permiso = .sinPreguntar }), ("con el teléfono caliente", con { $0.caliente = true })] {
    revisa(!puede(reciente, x) && puede(perdido, x), nombre + ": nada va a Fotos, y lo grabado igual entra a su rollo")
}

let p2 = G.PorGuardar(rollo: nuevo.id, fecha: hace(2), fps: 240)
let falta = [G.Copia(rollo: nuevo, toma: c, creado: hace(1)), G.Copia(rollo: viejo, toma: a, creado: hace(300))]
func sigue(_ pg: [G.PorGuardar], _ f: [G.Copia], _ probados: Set<UUID> = [], _ x: G.Ahora = G.Ahora()) -> UUID? {
    G.siguiente(porGuardar: pg, faltan: f, probados: probados, x, hoy: hoy)?.id
}
revisa(sigue([p2, apartado], falta) == apartado.id, "primero lo que se podría perder, el más viejo antes")
revisa(sigue([], falta) == c.id, "después, el Moment más nuevo")
revisa(sigue([], falta, [c.id]) == a.id, "el que falló no detiene a los demás")
revisa(sigue([], falta, [c.id, a.id]) == nil, "si todos fallaron, para: nada de insistir en bucle")
revisa(sigue([], falta, [c.id], viva) == nil, "con la cámara a la vista no se adelanta uno de antes")

// MARK: - Lo apartado

var ficha = G.PorGuardar(rollo: nuevo.id, fecha: hoy, fps: 239.9, zoom: 2, isoRelativo: 0.4, escala: 2, marca: 1.5, corte: 3.2, look: .byn, retoque: C.Retoque(color: 0.2))
revisa(try! JSONDecoder().decode(G.PorGuardar.self, from: JSONEncoder().encode(ficha)) == ficha, "la ficha se guarda y se lee igual")
revisa(ficha.archivo != ficha.ficha && ficha.archivo.hasSuffix(".mov"), "la toma y su ficha son dos archivos")
revisa(!ficha.vaComoVideo, "recién grabada se arma como Moment")
ficha.intentos = G.intentosMaximos
revisa(ficha.vaComoVideo, "si no se pudo armar en 3 intentos, entra como video: no se pierde")

// MARK: - Lo que se dice

func dice(_ x: G.Ahora = G.Ahora(), _ t: G.Trabajo? = nil, pg: Int = 0, faltan f: [UUID] = [], probados: Set<UUID> = [], hechas: Int = 0) -> String {
    let l = G.linea(G.estado(x, enCurso: t, porGuardar: pg, faltan: f, probados: probados, hechas: hechas))
    return l.texto + (l.boton.map { " [" + G.texto($0) + "]" } ?? "")
}
let tres = [c.id, a.id, UUID()]
revisa(dice() == "También se guardan solos en Fotos.", "al día")
revisa(dice(G.Ahora(), reciente, faltan: tres, hechas: 2) == "Guardando en Fotos · 3 de 5", "el avance: el tercero de cinco")
revisa(dice(G.Ahora(), reciente, faltan: [c.id]) == "Guardando en Fotos…", "uno solo no lleva cuenta")
revisa(dice(G.Ahora(), perdido, pg: 1, faltan: tres) == "Terminando de guardar 1 Moment…", "lo apartado, mientras se arma")
revisa(dice(G.Ahora(), faltan: tres) == "Falta guardar 3 Moments en Fotos.", "esperando no dice que ya está")
revisa(dice(G.Ahora(), faltan: tres, probados: Set(tres)) == "No se pudo guardar 3 Moments en Fotos. [Probar otra vez]", "si fallaron, lo dice y deja insistir")
revisa(dice(con { $0.hayEspacio = false }, faltan: tres) == "Sin espacio en el teléfono para guardar 3 Moments. [Probar otra vez]", "sin espacio")
revisa(dice(con { $0.hayEspacio = false; $0.encendido = false }, pg: 1, faltan: tres) == "Sin espacio en el teléfono para guardar 1 Moment. [Probar otra vez]", "sin espacio, lo apartado también cuenta aunque Fotos esté apagado")
revisa(dice(con { $0.permiso = .no }, faltan: tres).hasSuffix("[Abrir Ajustes]"), "sin permiso, lleva a Ajustes")
revisa(dice(con { $0.permiso = .sinPreguntar }).hasSuffix("[Permitir]"), "sin haber preguntado, no dice que ya se guardan")
revisa(dice(con { $0.encendido = false; $0.permiso = .no }, faltan: tres).hasSuffix("[Encender]"), "apagado manda sobre el permiso")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
