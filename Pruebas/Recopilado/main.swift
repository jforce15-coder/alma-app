// Pruebas del Recopilado (Moments, R1; Alma/RecopiladoReglas.swift; Juan, 16-dic-2026): solo Moments, el más nuevo primero, el
// orden en que se tocan, quitar renumera, mínimo y máximo, el nombre y el rollo que se arma (sin tocar los de origen).
//   swiftc Moments/CamaraReglas.swift Alma/RecopiladoReglas.swift Pruebas/Recopilado/main.swift -o /tmp/recopilado && /tmp/recopilado
// Las corre el robot en cada PR (testflight.yml, «Probar el Recopilado»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CamaraReglas
typealias Q = RecopiladoReglas

let base = Date(timeIntervalSince1970: 1_797_000_000)
func moment(_ s: Double) -> C.Toma { C.tomaMoment(archivo: "moment-\(UUID().uuidString).mov", duracion: s) }

// Rollo 1 (viejo): una foto, un video y dos Moments. Rollo 2 (nuevo): un Moment. Rollo 3: sin Moments.
var r1 = C.Rollo(numero: 1, creado: base)
let foto = C.nuevaToma(tipo: .foto, archivo: "f.jpg", duracion: 0, mood: .nostalgia)
let video = C.nuevaToma(tipo: .video, archivo: "v.mov", duracion: 12, mood: .nostalgia)
let m1a = moment(3), m1b = moment(4)
r1.tomas = [foto, m1a, video, m1b]
var r2 = C.Rollo(numero: 2, creado: base.addingTimeInterval(3600))
let m2 = moment(2.5)
r2.tomas = [m2]
var r3 = C.Rollo(numero: 3, creado: base.addingTimeInterval(7200))
r3.tomas = [C.nuevaToma(tipo: .video, archivo: "w.mov", duracion: 8, mood: .calma)]
let rollos = [r1, r2, r3]

// MARK: - Solo Moments, el más nuevo primero

let todos = Q.elegibles(rollos)
revisa(todos.count == 3, "solo los Moments: ni fotos ni videos de siempre")
revisa(todos.allSatisfy { $0.toma.momento == true }, "cada elegible es un Moment")
revisa(todos.map(\.id) == [m2.id, m1b.id, m1a.id], "el más nuevo primero (sin fecha de archivo: el rollo más nuevo y la toma de más abajo)")
revisa(todos.first?.rollo.id == r2.id && todos.first?.creado == r2.creado, "cada Moment sabe su rollo y, sin fecha, toma la del rollo")
let fechas: [UUID: Date] = [m1a.id: base.addingTimeInterval(9000), m2.id: base.addingTimeInterval(100), m1b.id: base.addingTimeInterval(50)]
let porFecha = Q.elegibles(rollos) { _, t in fechas[t.id] }
revisa(porFecha.map(\.id) == [m1a.id, m2.id, m1b.id], "con la fecha del archivo, manda la fecha en que se grabó")
revisa(Q.elegibles([]).isEmpty && Q.elegibles([r3]).isEmpty, "sin Moments, la cuadrícula queda vacía")

// MARK: - Tocar: orden, quitar renumera, máximo

var e: [UUID] = []
e = Q.alternar(e, m1a.id); e = Q.alternar(e, m2.id); e = Q.alternar(e, m1b.id)
revisa(e == [m1a.id, m2.id, m1b.id], "se agregan en el orden en que se tocan")
revisa(Q.numero(e, m1a.id) == 1 && Q.numero(e, m2.id) == 2 && Q.numero(e, m1b.id) == 3, "cada escogido muestra 1, 2 y 3")
e = Q.alternar(e, m2.id)
revisa(e == [m1a.id, m1b.id] && Q.numero(e, m1b.id) == 2 && Q.numero(e, m2.id) == nil, "tocar otra vez el 2 lo quita y el 3 pasa a ser 2")
var lleno = (0..<Q.maximo).map { _ in UUID() }
let extra = UUID()
revisa(Q.alternar(lleno, extra) == lleno, "con 20 escogidos no entra otro")
lleno = Q.alternar(lleno, lleno[0])
revisa(lleno.count == Q.maximo - 1, "con 20, quitar uno sí se puede")

// MARK: - Mínimo y máximo

revisa(Q.minimo == 2 && Q.maximo == 20, "de 2 a 20 Moments")
revisa(!Q.puedeArmar([]) && !Q.puedeArmar([m1a.id]), "con 0 o 1 no se arma")
revisa(Q.puedeArmar([m1a.id, m2.id]), "con 2 se arma")
revisa(Q.puedeArmar((0..<20).map { _ in UUID() }) && !Q.puedeArmar((0..<21).map { _ in UUID() }), "con 20 sí, con 21 no")

// MARK: - Duración y nombre

let escogidos = Q.enOrden([m2.id, m1a.id, UUID()], de: todos)
revisa(escogidos.map(\.id) == [m2.id, m1a.id], "en el orden en que se tocaron; lo que ya no existe se salta")
revisa(abs(Q.duracion(escogidos) - 5.5) < 0.0001, "dura la suma de los Moments enteros (2,5 + 3 = 5,5 s)")
revisa(Q.nombre(numero: 3) == "Recopilado 03" && Q.nombre(numero: 12) == "Recopilado 12", "se llama «Recopilado 03»")
revisa(C.nombre(3) == "Rollo 03", "un rollo de siempre sigue llamándose «Rollo 03»")

// MARK: - El rollo que se arma

let hecho = Q.armar(escogidos, numero: 4, creado: base.addingTimeInterval(10_000))
revisa(hecho.recopilado == true && C.nombre(hecho) == "Recopilado 04", "el rollo nuevo está marcado como Recopilado y se llama así")
revisa(C.chip(hecho, nuevo: false) == "Recopilado 04", "el chip de la cámara también dice «Recopilado 04»")
revisa(hecho.tomas.map(\.id) == [m2.id, m1a.id] && hecho.tomas.map(\.archivo) == [m2.archivo, m1a.archivo], "los Moments, en ese orden y con su archivo")
revisa(hecho.tomas.allSatisfy { $0.momento == true && $0.inicio == 0 && $0.fin == $0.duracion }, "cada Moment entra entero (como tomaMoment)")
revisa(hecho.id != r1.id && hecho.id != r2.id, "es otro rollo")
revisa(r1.tomas.count == 4 && r2.tomas == [m2] && r1.recopilado == nil, "los rollos de origen no cambian")
revisa(C.nombre(r1) == "Rollo 01", "un rollo de siempre no es Recopilado")

// Un Moment que ya está en un Recopilado sale una sola vez, el de su rollo de origen.
let conHecho = Q.elegibles(rollos + [hecho])
revisa(conHecho.count == 3 && Set(conHecho.map(\.id)).count == 3, "el mismo Moment no sale dos veces")
revisa(conHecho.first { $0.id == m2.id }?.rollo.id == r2.id, "gana el rollo de origen")
revisa(Q.elegibles([hecho]).map(\.id) == [m1a.id, m2.id], "si el de origen se borró, sigue en el Recopilado")

// MARK: - Guardar y leer (decodeIfPresent)

let datos = try! JSONEncoder().encode(hecho)
let leido = try! JSONDecoder().decode(C.Rollo.self, from: datos)
revisa(leido == hecho && leido.recopilado == true, "el Recopilado se guarda y se lee igual")
let viejo = try! JSONEncoder().encode(r1)
revisa(!String(data: viejo, encoding: .utf8)!.contains("recopilado"), "un rollo de siempre no escribe el campo")
let json = #"{"id":"6F1C2B8E-0D7A-4B1E-9C3D-2A5E8F7B1C00","numero":7}"#
let antes = try! JSONDecoder().decode(C.Rollo.self, from: Data(json.utf8))
revisa(antes.recopilado == nil && C.nombre(antes) == "Rollo 07", "un rollo de una versión vieja abre como rollo de siempre")

// Un Moment sin color encima lo sigue diciendo en el Recopilado, con su luz; su grabación base se queda en su rollo.
var neutra = C.tomaMoment(archivo: "moment-n.mov", duracion: 5)
neutra.neutro = true
neutra.medida = C.MedidaLuz(luz: 0.3, tinte: -0.2)
neutra.base = C.Base(archivo: "base-n.mov", inicio: 0.7, fps: 240, zoom: 1, isoRelativo: 0, escala: 1)
var rolloN = C.Rollo(numero: 50, creado: Date(timeIntervalSince1970: 0))
rolloN.tomas = [neutra]
let recN = RecopiladoReglas.armar([RecopiladoReglas.Elegible(rollo: rolloN, toma: neutra, creado: rolloN.creado)], id: UUID(), numero: 51, creado: Date(timeIntervalSince1970: 0))
revisa(recN.tomas.first?.neutro == true && recN.tomas.first?.medida == neutra.medida && recN.tomas.first?.base == nil, "un Moment neutro conserva su receta en el Recopilado")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
