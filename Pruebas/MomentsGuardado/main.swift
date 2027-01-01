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
for (nombre, x) in [("apagado", con { $0.encendido = false }), ("sin permiso", con { $0.permiso = .no }), ("sin que iOS haya preguntado", con { $0.permiso = .sinPreguntar }), ("con el teléfono caliente", con { $0.caliente = true }), ("sin haberlo contado", con { $0.contado = false })] {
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

// Lo apartado se quita solo si la toma quedó en el teléfono.
var guardada = c
guardada.neutro = true
var conEsa = nuevo
conEsa.tomas = [guardada]
revisa(G.quedo(guardada, escrito: conEsa, hayArchivo: true), "con su archivo y su rollo escrito, quedó")
revisa(!G.quedo(guardada, escrito: conEsa, hayArchivo: false), "sin su archivo, no quedó")
revisa(!G.quedo(guardada, escrito: nil, hayArchivo: true), "si el rollo no se pudo escribir ni leer, no quedó")
revisa(!G.quedo(guardada, escrito: viejo, hayArchivo: true), "si el rollo escrito no la trae, no quedó")
revisa(!G.quedo(guardada, escrito: nuevo, hayArchivo: true), "si el rollo escrito la trae a medias (sin su receta), no quedó")
revisa(G.quedo(guardada, escrito: try! JSONDecoder().decode(C.Rollo.self, from: JSONEncoder().encode(conEsa)), hayArchivo: true), "leída otra vez del teléfono es la misma")

revisa(G.intentos(antes: 1, armado: false, cortado: false, sinEspacio: false) == 2, "no poder armarlo cuenta como intento")
revisa([(true, false, false), (false, true, false), (false, false, true)].allSatisfy { G.intentos(antes: 1, armado: $0.0, cortado: $0.1, sinEspacio: $0.2) == 1 },
       "que no entre al rollo, que se corte o que falte espacio no cuenta: sigue siendo un Moment")

let uno = UUID(), otro = UUID()
let carpeta = ["rollo.json", "moment-\(uno.uuidString).mov", "base-\(uno.uuidString).mov", "toma-\(uno.uuidString).mov", "moment-\(otro.uuidString).mov", "raw-\(uno.uuidString).dng"]
revisa(G.restos(uno, en: carpeta) == Array(carpeta[1 ... 3]), "lo que dejó un intento cortado: solo lo de esa toma")
revisa(G.restos(UUID(), en: carpeta).isEmpty, "sin intento cortado no sobra nada")

// Guardar otra vez: sale la toma del intento anterior y entra la de ahora.
revisa(G.deOtroIntento(c.id, en: nuevo) && !G.deOtroIntento(UUID(), en: nuevo) && !G.deOtroIntento(c.id, en: nil), "reconoce la toma de un intento anterior")
var repetido = nuevo
let corta = C.tomaMoment(id: c.id, archivo: c.archivo, duracion: 3)
if G.deOtroIntento(corta.id, en: repetido) { repetido.tomas.removeAll { $0.id == corta.id } }
repetido.tomas.append(corta)
revisa(repetido.tomas.filter { $0.id == c.id } == [corta], "queda una sola, la de ahora")
revisa(!G.quedo(corta, escrito: nuevo, hayArchivo: true), "con la de antes escrita, la de ahora todavía no quedó")

// Un rollo que no está en la lista.
revisa(G.alRevivir(nuevo.id, hayEscrito: false, datos: nil) == .nuevo, "sin nada escrito, es nuevo")
revisa(G.alRevivir(nuevo.id, hayEscrito: true, datos: try! JSONEncoder().encode(nuevo)) == .seguir(nuevo), "si ahora se lee, sigue el que estaba")
revisa([nil, Data(), Data("{".utf8), try! JSONEncoder().encode(viejo)].allSatisfy { G.alRevivir(nuevo.id, hayEscrito: true, datos: $0) == .apartar }, "si no se lee o es de otro, se aparta: nunca se escribe encima")

// Lo apartado al abrir la app.
let buena = G.PorGuardar(rollo: nuevo.id, fecha: hace(3), fps: 240), sinFicha = UUID(), rota = UUID(), sinVideo = G.PorGuardar(rollo: nuevo.id, fecha: hace(3), fps: 240), rescate = UUID()
let enDisco = [buena.archivo, buena.ficha, sinFicha.uuidString + ".mov", rota.uuidString + ".mov", rota.uuidString + ".json", sinVideo.ficha, "otra.mov", UUID().uuidString + ".json"]
let leidas = G.apartados(enDisco, rescate: rescate, hoy: hoy, ficha: { n in [buena, sinVideo].first { $0.ficha == n } }, fecha: { $0.hasPrefix(sinFicha.uuidString) ? hace(5) : nil })
revisa(Set(leidas.siguen.map(\.id)) == [buena.id, sinFicha, rota] && leidas.siguen.contains(buena), "ninguna grabación queda invisible; con su ficha, tal cual")
revisa(leidas.rescatados == [sinFicha, rota], "sin ficha o con la ficha rota, se rescata")
revisa(leidas.siguen.contains(G.PorGuardar(id: sinFicha, rollo: rescate, fecha: hace(5), fps: 0)) && leidas.siguen.contains(G.PorGuardar(id: rota, rollo: rescate, fecha: hoy, fps: 0)), "con la fecha de su archivo, en un solo rollo")
revisa(leidas.sobran == [sinVideo.ficha], "solo sobra la ficha que se lee y ya no tiene su grabación")

// MARK: - Lo que se dice

func dice(_ x: G.Ahora = G.Ahora(), _ t: G.Trabajo? = nil, pg: Int = 0, faltan f: [UUID] = [], probados: Set<UUID> = [], hechas: Int = 0, atascados: Int = 0) -> String {
    let l = G.linea(G.estado(x, enCurso: t, porGuardar: pg, faltan: f, probados: probados, hechas: hechas, atascados: atascados))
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

revisa(dice(con { $0.contado = false }, faltan: tres) == "Tus Moments también se guardan en Fotos [Apagar]", "antes de la primera copia lo cuenta, con su «Apagar»")
revisa(dice(con { $0.contado = false }) == "También se guardan solos en Fotos.", "sin nada que copiar no sale el aviso")
revisa(dice(con { $0.contado = false; $0.ocupada = true }, faltan: tres) == "Falta guardar 3 Moments en Fotos.", "grabando o revisando, el aviso espera")
revisa(dice(G.Ahora(), pg: 1, atascados: 1) == "No se pudo terminar de guardar 1 Moment. La grabación sigue aquí. [Probar otra vez]", "si uno no entra a su rollo, lo dice")

revisa(G.dondeQuedan(encendido: true, permiso: .si, rollos: [nuevo]) == "EN ESTE TELÉFONO · MOMENTS, TAMBIÉN EN FOTOS", "con Fotos encendido no dice «solo»")
revisa(G.dondeQuedan(encendido: false, permiso: .si, rollos: [viejo]) == "EN ESTE TELÉFONO · MOMENTS, TAMBIÉN EN FOTOS", "apagado, pero con uno ya en Fotos, tampoco")
revisa(G.dondeQuedan(encendido: false, permiso: .si, rollos: [nuevo]) == "SOLO EN ESTE TELÉFONO" && G.dondeQuedan(encendido: true, permiso: .no, rollos: [nuevo]) == "SOLO EN ESTE TELÉFONO", "apagado o sin permiso, solo en el teléfono")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
