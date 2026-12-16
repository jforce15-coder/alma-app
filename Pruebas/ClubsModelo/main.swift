// Pruebas del modelo de Clubs y del grupo de ejemplo (Clubs/ClubsModelo.swift, Clubs/ClubsServidorEjemplo.swift; Hub Decisión
// 067): 18 personas inventadas y dibujadas, nada de correos ni teléfonos, las notas en orden y con su envolvente, mandar y
// borrar, la reunión del martes y la carpeta privada que se borra al cerrar.
//   swiftc Clubs/ClubsModelo.swift Clubs/ClubsServidor.swift Clubs/ClubsServidorEjemplo.swift Clubs/ClubsGrabarReglas.swift
//     Clubs/ClubsReunionReglas.swift Pruebas/ClubsModelo/main.swift -o /tmp/clubs-modelo && /tmp/clubs-modelo
// Las corre el robot en cada PR (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

let ahora = Date(timeIntervalSince1970: 1_797_000_000)
let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("clubs-prueba-\(UUID().uuidString)", isDirectory: true)
let e = ClubsServidorEjemplo(ahora: ahora, carpeta: carpeta)
let g = e.grupo

// MARK: - Las personas: inventadas, dibujadas, una sola soy yo y un anfitrión
revisa(g.personas.count == 18, "el grupo de ejemplo tiene 18 personas")
revisa(g.esEjemplo && e.esEjemplo && g.nombre == "Boxeo de los martes", "es el grupo de ejemplo «Boxeo de los martes»")
revisa(g.personas.filter { $0.soyYo }.count == 1, "una sola persona soy yo")
revisa(g.persona(g.anfitrion)?.esAnfitrion == true && g.personas.filter { $0.esAnfitrion }.count == 1, "un solo anfitrión, el del grupo")
revisa(Set(g.personas.map { $0.id }).count == g.personas.count, "cada persona con su id")
revisa((g.personas + e.porEntrar).allSatisfy { ClubsServidorEjemplo.nombresInventados.contains($0.nombre) }, "todo nombre está en la lista inventada")
revisa(g.personas.allSatisfy { $0.cara != nil }, "todas las caras son dibujadas")
revisa(e.porEntrar.count == 3 && Set(e.porEntrar.map { $0.id }).isDisjoint(with: g.personas.map { $0.id }), "tres personas inventadas pueden entrar")

// MARK: - Nada de correos ni teléfonos en el ejemplo
let telefono = try! NSRegularExpression(pattern: "\\d[\\d\\s().-]{6,}\\d")
func limpio(_ s: String) -> Bool {
    !s.contains("@") && telefono.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) == nil
}
let textos = g.personas.flatMap { [$0.id, $0.nombre] } + e.notas.map { $0.texto } + e.listaMoments.map { $0.titulo }
    + e.resumenLineas + [e.laReunion?.lugar ?? "", e.laReunion?.titulo ?? "", g.nombre]
revisa(textos.allSatisfy(limpio), "ningún correo ni teléfono en el ejemplo")
revisa(!limpio("Llámame al 5555 1234") && !limpio("ana@correo.com"), "la revisión sí atrapa un teléfono y un correo")

// MARK: - Las notas: en orden, de personas del grupo, con su duración y su envolvente
let h = e.historiasAhora(desde: nil)
revisa(h.count == 15, "15 notas en las historias del grupo")
revisa(zip(h, h.dropFirst()).allSatisfy { $0.creada < $1.creada }, "en orden de tiempo, lo más viejo primero")
revisa(h.allSatisfy { g.persona($0.de) != nil }, "cada nota es de una persona del grupo")
revisa(Set(h.map { $0.tipo }) == Set(ClubsTipoNota.allCases), "hay video, voz, foto, texto y Moment")
revisa(h.allSatisfy { $0.duracion >= 0 && $0.duracion <= ClubsGrabarReglas.tope }, "ninguna dura más que el tope de grabar")
revisa(h.filter { $0.tipo.suena }.allSatisfy { n in
    n.duracion > 1 && n.envolvente.count == Int((n.duracion * Double(ClubsModelo.envolventePorSegundo)).rounded())
}, "lo que suena trae su envolvente a 20 por segundo")
revisa(h.allSatisfy { n in n.envolvente.allSatisfy { $0 >= 0 && $0 <= 1 } }, "la envolvente va de 0 a 1")
revisa(h.filter { !$0.tipo.suena }.allSatisfy { $0.envolvente.isEmpty && $0.duracion == 0 }, "foto, texto y Moment no suenan")
revisa(h.filter { !$0.vista }.count == 5 && e.fichasAhora().first?.nuevas == 5, "5 nuevas, y la lista de grupos lo dice")
revisa(e.historiasAhora(desde: ahora.addingTimeInterval(-60 * 60)).map { $0.de } == ["emilio"], "con «desde», solo lo de después")

// MARK: - Codable con versión
let json = try! JSONEncoder().encode(g)
let vuelta = try! JSONDecoder().decode(ClubsGrupo.self, from: json)
revisa(vuelta == g && vuelta.version == ClubsModelo.version, "el grupo va y vuelve igual (Codable, con versión)")
let notasVuelta = try! JSONDecoder().decode([ClubsNota].self, from: try! JSONEncoder().encode(h))
revisa(notasVuelta == h, "las notas van y vuelven igual")

// MARK: - Mandar y borrar
let mia = e.mandarAhora(ClubsNota(id: "x", de: "tomas", tipo: .voz, creada: .distantPast, duracion: 44, envolvente: [], texto: "Voy",
                                  archivo: nil, dibujo: nil, vista: false), ahora: ahora)
revisa(mia.de == "tu" && mia.vista && mia.creada == ahora && mia.id != "x", "mi nota entra como mía, ya oída y con id nuevo")
revisa(mia.duracion == ClubsGrabarReglas.tope, "una nota nunca pasa del tope de 30 s")
revisa(e.historiasAhora(desde: nil).last == mia, "mi nota queda al final de las historias")
var cayo: ClubsFallo?
do { try e.borrarAhora("n01") } catch let f as ClubsFallo { cayo = f } catch {}
revisa(cayo == .noTeToca, "no puedo borrar la nota de otro (no soy el anfitrión)")
cayo = nil
do { try e.borrarAhora(mia.id) } catch let f as ClubsFallo { cayo = f } catch {}
revisa(cayo == nil && !e.notas.contains(mia), "sí puedo borrar mi nota")
cayo = nil
do { try e.borrarAhora("no-existe") } catch let f as ClubsFallo { cayo = f } catch {}
revisa(cayo == .noExiste, "borrar lo que no está dice que no está")
e.marcarOidasAhora(["n11", "n12"])
revisa(e.fichasAhora().first?.nuevas == 3, "marcar oídas baja las nuevas")
e.marcarVistoAhora("m01")
revisa(e.listaMoments.first { $0.id == "m01" }?.visto == true, "marcar un Moment como visto")

// MARK: - La reunión del martes a las 7:00 pm, en el gimnasio del parque
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: ClubsReunionReglas.zonaDeFabrica)!
if let r = e.laReunion {
    let partes = cal.dateComponents([.weekday, .hour, .minute], from: r.cuando)
    revisa(r.cuando > ahora && r.cuando.timeIntervalSince(ahora) <= 7 * 86400, "la reunión es en los próximos 7 días")
    revisa(partes.weekday == 3 && partes.hour == 19 && partes.minute == 0, "es un martes a las 7:00 pm (zona de fábrica)")
    revisa(r.lugar == "Gimnasio del parque" && r.zona == "Europe/Madrid", "en el gimnasio del parque, con su zona")
} else {
    revisa(false, "el ejemplo trae una reunión")
}

// MARK: - Iniciales y la carpeta privada
revisa(ClubsModelo.iniciales("Tomás") == "T" && ClubsModelo.iniciales("Ana  María López") == "AM" && ClubsModelo.iniciales("") == "",
       "las iniciales: una o dos letras")
let c = try! e.carpetaLista()
try! Data("hola".utf8).write(to: c.appendingPathComponent("nota.m4a"))
revisa((try? c.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) == true, "la carpeta del ejemplo no va a la copia de iCloud")
e.cerrar()
revisa(!FileManager.default.fileExists(atPath: carpeta.path), "al cerrar, lo grabado en el ejemplo se borra")
revisa(ClubsFallo.soloConServidor.texto.contains("ejemplo"), "invitar y entrar esperan al servidor y lo dicen")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
