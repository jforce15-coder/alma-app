// Pruebas de Ordenar por categorías (Alma/CategoriasReglas.swift; Juan, 16-dic-2026). Datos inventados: nada de Juan.
//   swiftc Alma/OrdenarReglas.swift Alma/CategoriasReglas.swift Pruebas/Categorias/main.swift -o /tmp/categorias && /tmp/categorias
// Las corre el robot en cada PR (testflight.yml, «Probar Categorías»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CategoriasReglas
typealias O = OrdenarReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return O.calendario.date(from: c)!
}

// T1 · Las categorías de fábrica (supuesto S6) y la forma Por categorías
revisa(C.deFabricaTodas.map { $0.nombre } == ["Capturas", "Videos", "Documentos", "Casa y diseño", "Comida", "Personas y familia", "Paisajes", "Otros"],
       "las categorías de fábrica, en su orden")
revisa(C.deFabricaTodas.allSatisfy { $0.deFabrica }, "todas dicen que las armó Alma")
revisa(Set(C.deFabricaTodas.map { $0.id }).count == O.TipoFoto.allCases.count, "cada una con su id, sin repetir")
revisa(C.deFabrica(.casa).id == "fab-casa" && C.deFabrica(.casa).nombre == "Casa y diseño", "el id no depende del nombre (se puede renombrar)")
revisa(O.formaDeFabrica == .categorias, "Por categorías es la forma de fábrica")
var f = O.Foto(id: "x", fecha: dia(2024, 3, 16), bytes: 1); f.tipoGuardado = .paisajes; f.caras = 0
revisa(O.rutas(f, forma: .categorias) == [["Alma · Categorías", C.deFabrica(.paisajes).nombre]], "la ruta de una foto es «Alma · Categorías» › su categoría de fábrica")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
