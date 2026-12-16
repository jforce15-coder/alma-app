// Pruebas de la Carpeta del grupo (Clubs/ClubsCarpetaReglas.swift; T18, elección de Juan del 16-dic-2026): a dónde va cada
// cosa (Fotos del grupo solo con personas, sin texto y sin ser captura), la Ventanilla de fábrica nunca manda al collage, el
// abanico (las últimas 3, lo más nuevo adelante), los filtros juntos (persona, sección, categoría, fecha), lo movido a mano,
// la vista B de fábrica, la cámara con el Moment destacado y la carpeta del ejemplo. Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias C = ClubsCarpetaReglas

let ahora = Date(timeIntervalSince1970: 1_797_000_000)
func clase(_ tipo: ClubsClase.Tipo, caras: Int = 0, palabras: Int = 0, captura: Bool = false, _ cat: String = "otros") -> ClubsClase {
    ClubsClase(tipo: tipo, caras: caras, palabras: palabras, captura: captura, categoria: cat, nombreCategoria: cat.capitalized)
}
func pieza(_ id: String, de: String, _ c: ClubsClase, dias: Double) -> ClubsPieza {
    ClubsPieza(id: id, de: de, clase: c, nombre: id, bytes: 1000, fecha: ahora.addingTimeInterval(-dias * 86400), archivo: nil,
               dibujo: nil, gente: nil, movidaAMano: false)
}

// MARK: - A dónde va
revisa(C.destino(clase(.foto, caras: 3)) == .collage, "una foto con personas va a las Fotos del grupo")
revisa(C.destino(clase(.foto, caras: 0, "comida")) == .compartido("comida"), "una foto sin personas va a Fotos compartidas")
revisa(C.destino(clase(.foto, caras: 2, palabras: C.palabrasParaTexto)) != .collage, "con personas pero con texto (un afiche) no va al collage")
revisa(C.destino(clase(.foto, caras: 2, palabras: C.palabrasParaTexto - 1)) == .collage, "unas pocas palabras (una camiseta) no la sacan del collage")
revisa(C.destino(clase(.foto, caras: 2, captura: true)) != .collage, "una captura nunca va al collage")
revisa(C.destino(clase(.foto, caras: 2, "documentos")) != .collage, "un papel fotografiado nunca va al collage")
revisa(C.destino(clase(.archivo, caras: 5)) != .collage, "un archivo nunca va al collage")

// MARK: - La Ventanilla de fábrica (sin Ordenar): de menos, nunca de más
revisa(C.destino(C.claseDeFabrica(foto: true)) != .collage, "una foto sin Vision no va al collage (no se vieron caras)")
revisa(C.claseDeFabrica(archivo: "Informe.pdf").categoria == "documentos", "un PDF es un documento")
revisa(C.claseDeFabrica(archivo: "playa.jpg").tipo == .foto, "una imagen se mira como foto")
revisa(C.claseDeFabrica(archivo: "nota.mp3").categoria == "audio", "un mp3 es audio")
revisa(C.claseDeFabrica(archivo: "todo.zip").categoria == "comprimidos", "un zip es un comprimido")
revisa(C.claseDeFabrica(archivo: "raro.qqqzz").categoria == "otros", "lo que no se conoce va a Otros")

// MARK: - El abanico y el número de cada persona
let ps = [pieza("a1", de: "ana", clase(.archivo, "documentos"), dias: 5), pieza("a2", de: "ana", clase(.foto, caras: 2), dias: 1),
          pieza("a3", de: "ana", clase(.foto, "comida"), dias: 3), pieza("a4", de: "ana", clase(.archivo, "facturas"), dias: 0.5),
          pieza("b1", de: "beto", clase(.archivo, "facturas"), dias: 40), pieza("b2", de: "beto", clase(.foto, captura: true, "capturas"), dias: 2)]
revisa(C.enAbanico == 3, "el abanico lleva las últimas 3 cosas (Juan)")
revisa(C.abanico(ps, de: "ana").map(\.id) == ["a4", "a2", "a3"], "las últimas 3 de Ana, lo más nuevo adelante")
revisa(C.abanico(ps, de: "carla").isEmpty && C.cuenta(ps, de: "carla") == nil, "quien no subió nada no lleva abanico ni número")
revisa(C.cuenta(ps, de: "ana") == 4, "el número cuenta todo lo que subió")
revisa(C.quienes(ps) == ["ana", "beto"], "la fila de caras: quien subió lo último primero")
revisa(C.anguloAbanico(0, de: 1) == 0 && C.anguloAbanico(0, de: 3) == -C.anguloAbanico(2, de: 3), "el abanico se abre parejo")

// MARK: - Los filtros juntos
var f = C.Filtro()
revisa(f.persona == nil && f.seccion == .archivos && f.categoria == nil && f.dias == nil, "de fábrica: todos, Archivos, sin categoría, todo el tiempo")
revisa(C.collage(ps, f, ahora: ahora).map(\.id) == ["a2"], "el collage solo tiene las fotos con personas")
revisa(C.compartido(ps, f, ahora: ahora).map(\.id) == ["a4", "a1", "b1"], "Archivos de todos, lo más nuevo primero")
f.persona = "ana"
revisa(C.compartido(ps, f, ahora: ahora).map(\.id) == ["a4", "a1"], "filtrado a una persona")
f.categoria = "facturas"
revisa(C.compartido(ps, f, ahora: ahora).map(\.id) == ["a4"], "persona y categoría juntas")
f = C.Filtro(persona: nil, seccion: .archivos, categoria: nil, dias: 31)
revisa(C.compartido(ps, f, ahora: ahora).map(\.id) == ["a4", "a1"], "«Este mes» deja fuera lo de hace 40 días")
f = C.Filtro(persona: nil, seccion: .fotos, categoria: nil, dias: nil)
revisa(C.compartido(ps, f, ahora: ahora).map(\.id) == ["b2", "a3"], "Fotos compartidas: las fotos que no van al collage")
revisa(C.cuantas(ps, .archivos, f, ahora: ahora) == 3 && C.cuantas(ps, .fotos, f, ahora: ahora) == 2, "cuántas en cada sección")
revisa(C.categorias(ps, C.Filtro(), ahora: ahora).map(\.clave) == ["documentos", "facturas"], "las categorías en el orden de Ordenar")
revisa(C.categorias(ps, C.Filtro(), ahora: ahora).first(where: { $0.clave == "facturas" })?.cuantas == 2, "con cuántas tiene cada una")

// MARK: - Movida a mano
let movida = C.mover(ps[0], a: "contratos", nombre: "Contratos")
revisa(movida.movidaAMano && movida.clase.categoria == "contratos", "moverla a mano la cambia y la marca")
revisa(C.reclasificar(movida, con: clase(.archivo, "facturas")).clase.categoria == "contratos", "Alma ya no cambia lo movido a mano")
revisa(C.reclasificar(ps[0], con: clase(.archivo, "facturas")).clase.categoria == "facturas", "lo no movido sí se reclasifica")

// MARK: - Cómo se ve
revisa(C.icono(ps[1]) == "person.2.fill" && C.icono(ps[0]) == "doc.text", "iconito según su tipo")
revisa(C.miniatura(ps[2]) && !C.miniatura(ps[0]), "miniatura si es foto, iconito si es archivo")
revisa(C.tamano(820_000) == "820 KB" && C.tamano(1_200_000) == "1,2 MB" && C.tamano(25_000_000) == "25 MB", "el tamaño en una línea")
revisa(C.aviso(clase(.foto, caras: 2)).contains("Fotos del grupo"), "el aviso dice a dónde fue")
revisa(C.aviso(clase(.foto, caras: 2, palabras: 9, "documentos")).contains("Fotos compartidas"), "y por qué no fue al collage")

// MARK: - Vistas y cámara (la elección de Juan)
revisa(C.vistaDeFabrica == .lista, "la carpeta abre en la vista B (lista)")
revisa(C.otra(.lista) == .visual && C.otra(.visual) == .lista, "y se cambia a la vista A (en círculos) y de vuelta")
revisa(C.destacada == .moment && C.opcionesCamara.first == .moment && C.opcionesCamara.contains(.foto),
       "la cámara manda Moments (destacado, primero) y fotos aparte")

// MARK: - La carpeta del ejemplo
let semilla = ClubsServidorEjemplo.carpetaSemilla(ahora: ahora)
revisa(semilla.filter { C.esDelGrupo($0) }.count == 9, "el ejemplo trae 9 fotos del grupo")
revisa(C.deSeccion(semilla, .fotos).count == 8, "8 fotos compartidas")
revisa(C.deSeccion(semilla, .archivos).count == 9, "9 archivos")
revisa(Set(semilla.map(\.id)).count == semilla.count, "sin ids repetidos")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
