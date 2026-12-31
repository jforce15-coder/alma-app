// Pruebas de Descubre en Clubs (Clubs/ClubsDescubreReglas.swift): la revista por categorías que Juan eligió (C · Revista),
// la portada que cambia cada 3 h y pasa por todos, la búsqueda sin acentos, el filtro y los clubes de ejemplo inventados.
// Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias D = ClubsDescubreReglas

func club(_ id: String, _ cat: ClubsCategoria, notas: Int, personas: Int = 10, nombre: String? = nil, lugar: String? = nil) -> ClubsClub {
    ClubsClub(id: id, nombre: nombre ?? id, categoria: cat, lema: "Lema de \(id).", personas: personas, notasSemana: notas, lugar: lugar, esEjemplo: true)
}

// MARK: - Las secciones

let clubs = [
    club("b1", .bodySkills, notas: 3), club("b2", .bodySkills, notas: 9), club("b3", .bodySkills, notas: 9, personas: 20),
    club("n1", .negocio, notas: 1), club("m1", .moments, notas: 5)
]
let s = D.secciones(clubs)
revisa(s.map(\.categoria) == [.bodySkills, .moments, .negocio], "las secciones van en el orden de la revista y sin las vacías")
revisa(s.first?.principal.id == "b3", "a lo ancho va el más vivo (más notas; a igual, más personas)")
revisa(s.first?.resto.map(\.id) == ["b2", "b1"], "debajo, los demás del más vivo al menos")
revisa(s.first?.cuantos == 3, "la sección cuenta todos sus clubes")
revisa(D.secciones(clubs, categoria: .moments).map(\.categoria) == [.moments], "con una categoría elegida, solo su sección")
revisa(D.secciones([]).isEmpty, "sin clubes, sin secciones")
let cats = D.categorias(clubs)
revisa(cats.map(\.categoria) == [.bodySkills, .moments, .negocio] && cats.map(\.cuantos) == [3, 1, 1], "los botones de categoría dicen cuántos tiene cada una")

// MARK: - Buscar

let conAcento = [club("x", .musica, notas: 2, nombre: "Jam del domingo"), club("y", .cocina, notas: 1, nombre: "Pan en casa", lugar: "En línea")]
revisa(D.filtrar(conAcento, categoria: nil, busqueda: "MUSICA").map(\.id) == ["x"], "«MUSICA» encuentra la categoría Música (sin acentos ni mayúsculas)")
revisa(D.filtrar(conAcento, categoria: nil, busqueda: "linea pan").map(\.id) == ["y"], "todas las palabras tienen que estar (nombre o lugar)")
revisa(D.filtrar(conAcento, categoria: nil, busqueda: "  ").count == 2, "una búsqueda vacía no filtra")
revisa(D.filtrar(conAcento, categoria: .cocina, busqueda: "jam").isEmpty, "categoría y búsqueda se suman")
revisa(D.vacio(busqueda: "") == "Todavía no hay clubes abiertos." && D.vacio(busqueda: " zz ") == "Ningún club con «zz».", "lo que dice sin resultados")

// MARK: - La portada

let tres = [club("c", .musica, notas: 0), club("a", .musica, notas: 0), club("b", .musica, notas: 0)]
let base = Date(timeIntervalSince1970: 0)
var vistas: [String] = []
for k in 0..<6 { vistas.append(D.portada(tres, ahora: base.addingTimeInterval(Double(k) * 3 * 3600 + 60))?.id ?? "-") }
revisa(vistas == ["a", "b", "c", "a", "b", "c"], "la portada cambia cada 3 h y pasa por todos antes de repetir")
revisa(D.portada(tres, ahora: base.addingTimeInterval(3600))?.id == D.portada(tres, ahora: base.addingTimeInterval(7000))?.id, "dentro de las mismas 3 h no cambia")
revisa(D.portada([], ahora: base) == nil, "sin clubes, sin portada")
revisa(D.portada(tres, ahora: Date(timeIntervalSince1970: -1)) != nil, "una hora rara no la rompe")

// MARK: - Las líneas

revisa(D.personas(1) == "1 persona" && D.personas(42) == "42 personas", "personas en singular y plural")
revisa(D.linea(club("l", .moments, notas: 1, personas: 2, lugar: "En línea")) == "2 personas · En línea · 1 nota esta semana", "la línea chica")
revisa(D.linea(club("l", .moments, notas: 0, personas: 5)) == "5 personas", "sin lugar ni notas, solo personas")
revisa(D.etiqueta(club("l", .moments, notas: 0)).hasSuffix("Ejemplo."), "VoiceOver dice que es de ejemplo")

// MARK: - Los clubes de ejemplo

let ej = ClubsServidorEjemplo.clubsEjemplo
revisa(ej.count >= 10 && ej.allSatisfy(\.esEjemplo), "los clubes de ejemplo van marcados «Ejemplo»")
revisa(Set(ej.map(\.id)).count == ej.count, "cada club de ejemplo tiene su id")
revisa(Set(ej.map(\.categoria)) == Set(ClubsCategoria.allCases), "hay clubes de ejemplo en todas las categorías")
revisa(ClubsCategoria.allCases.allSatisfy { cat in ej.filter { $0.categoria == cat }.count >= 2 }, "cada categoría tiene al menos dos (una a lo ancho y otra debajo)")
let texto = ej.map { [$0.nombre, $0.lema, $0.lugar ?? ""].joined(separator: " ") }.joined(separator: " ")
revisa(texto.range(of: "@") == nil && texto.range(of: #"\d{7,}"#, options: .regularExpression) == nil, "nada de correos ni teléfonos en los clubes de ejemplo")
revisa(!ClubsServidorEjemplo.nombresInventados.contains { n in n != "Tú" && ej.contains { $0.nombre.contains(n) } }, "ningún club de ejemplo lleva el nombre de una persona")

// MARK: - El servidor de ejemplo

let servidor = ClubsServidorEjemplo(carpeta: FileManager.default.temporaryDirectory.appendingPathComponent("clubs-descubre-\(UUID().uuidString)"))
func falloDe(_ id: String) -> ClubsFallo? {
    do { try servidor.pedirEntrarAhora(club: id); return nil } catch let f as ClubsFallo { return f } catch { return nil }
}
let fallo = falloDe(ej[0].id)
let falloNoExiste = falloDe("no-existe")
revisa(fallo == .soloConServidor, "pedir entrar en el ejemplo dice que llega con el servidor (fase 2)")
revisa(falloNoExiste == .noExiste, "pedir entrar a un club que no existe dice que no está")
servidor.cerrar()
revisa(D.aviso(.soloConServidor).contains("servidor") && D.aviso(.noExiste) == "Ese club ya no está en Descubre.", "la ficha dice por qué no se pudo entrar")

if fallos > 0 { print("\n\(fallos) fallaron"); exit(1) }
print("\nTodo bien")
