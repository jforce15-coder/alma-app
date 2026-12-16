// Pruebas de «Importar todas las coincidencias» (Alma/CoincidenciasReglas.swift; T5 de «Ordenar por categorías», Juan,
// 16-dic-2026). Distancias y fotos inventadas: nada de Juan.
//   swiftc Alma/OrdenarReglas.swift Alma/CategoriasReglas.swift Alma/CoincidenciasReglas.swift Pruebas/Coincidencias/main.swift -o /tmp/coincidencias && /tmp/coincidencias
// Las corre el robot en cada PR (testflight.yml, «Probar Coincidencias»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias K = CoincidenciasReglas
typealias O = OrdenarReglas
typealias C = CategoriasReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return O.calendario.date(from: c)!
}
func casi(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
func foto(_ id: String, _ d: Date?, _ t: O.TipoFoto, etiquetas: [(String, Double)] = [], video: Bool = false) -> O.Foto {
    var x = O.Foto(id: id, fecha: d, bytes: 1); x.tipoGuardado = t; x.caras = 0; x.esVideo = video
    x.etiquetas = etiquetas.map { O.EtiquetaVision($0.0, $0.1) }
    return x
}

// El corte y la coincidencia (distancias inventadas)
revisa(K.coincide(0.3, umbral: 0.5) && !K.coincide(0.7, umbral: 0.5), "una de 0,3 entra con corte 0,5 y una de 0,7 no")
revisa(K.coincide(0.5, umbral: 0.5), "justo en el corte, entra")
revisa(casi(K.umbral([0.2, 0.4, 0.45]), 0.5), "el corte es la mediana de las distancias entre ejemplos × 1,25")
revisa(casi(K.umbral([0.9, 0.8, 1.0]), K.tope) && K.tope == 0.6, "nunca más que el tope (no trae de todo)")
revisa(casi(K.umbral([0.05, 0.1, 0.08]), K.piso) && K.piso == 0.3, "nunca menos que el piso (ejemplos casi iguales igual traen la misma cocina)")
revisa(casi(K.umbral([]), K.tope), "sin distancias entre ejemplos, el tope")
revisa(K.mediana([3, 1, 2, 4]) == 2.5 && K.mediana([]) == nil, "la mediana")
revisa(K.porParecido(["a": 0.4, "b": 0.1, "c": 0.4]) == ["b", "a", "c"], "lo encontrado, de lo más parecido a lo menos")

// El botón: desde 3 fotos de ejemplo (la pantalla pide 5)
revisa(!K.puedeImportar(0) && !K.puedeImportar(2) && K.puedeImportar(3) && K.minimoEjemplos == 3, "con menos de 3 ejemplos no hay botón")
revisa(K.textoEjemplos(0) == "Mete 5 fotos de ejemplo" && K.textoEjemplos(2) == "Mete 5 fotos de ejemplo (llevas 2)", "lo que pide una categoría sin ejemplos")

// Las candidatas (con el índice de fotos: tipo y etiquetas)
let ejemplos = [foto("e1", dia(2026, 1, 1), .casa, etiquetas: [("kitchen", 0.9)]),
                foto("e2", dia(2025, 1, 1), .casa, etiquetas: [("kitchen", 0.8), ("interior_room", 0.6)]),
                foto("e3", dia(2024, 1, 1), .casa, etiquetas: [("kitchen", 0.7)])]
let pocas = ejemplos + [foto("v1", dia(2026, 6, 1), .videos, video: true), foto("ya1", dia(2026, 5, 1), .casa), foto("nv1", dia(2026, 4, 1), .casa),
                        foto("cv", dia(2019, 1, 1), .casa), foto("pl", dia(2026, 2, 1), .paisajes)]
let c1 = K.candidatas(ejemplos: ejemplos, fotos: pocas, ya: ["ya1"], noVan: ["nv1"])
revisa(!c1.contains("v1"), "los videos nunca son candidatos")
revisa(!c1.contains("ya1"), "lo que ya está en la categoría no se repite")
revisa(!c1.contains("nv1"), "lo que el usuario quitó antes nunca vuelve")
revisa(!c1.contains("e1") && !c1.contains("e2") && !c1.contains("e3"), "los ejemplos no se comparan consigo mismos")
revisa(c1 == ["pl", "cv"], "con pocas candidatas se comparan todas, de la más nueva a la más vieja")
var muchas: [O.Foto] = []
for i in 0..<250 { muchas.append(foto("k\(i)", dia(2020, 1, 1).addingTimeInterval(Double(i) * 3600), .casa)) }
for i in 0..<250 { muchas.append(foto("m\(i)", dia(2020, 1, 1), .paisajes, etiquetas: [("mountain", 0.9)])) }
muchas.append(foto("pk", dia(2021, 1, 1), .paisajes, etiquetas: [("kitchen", 0.7)]))
let c2 = K.candidatas(ejemplos: ejemplos, fotos: muchas, ya: [], noVan: [])
revisa(c2.count == 251 && c2.first == "pk" && !c2.contains("m0"), "con muchas: solo las del mismo tipo o con una etiqueta principal en común")
revisa(K.principales(foto("x", nil, .otros, etiquetas: [("a", 0.9), ("b", 0.2), ("c", 0.5), ("d", 0.4)])) == ["a", "c"], "las etiquetas principales: las 2 con más confianza que cuentan")

// Los ejemplos de una categoría: los más nuevos, sin videos, archivos ni lo que trajo Alma
var est = C.Estado()
est.categorias = [C.Categoria(id: "u-c", nombre: "Cocina de prueba", deFabrica: false)]
for i in 0..<15 { est.piezas["f\(i)"] = C.Pieza(id: "f\(i)", clase: .foto, fecha: dia(2026, 1, 1 + i), quien: .tu, en: ["u-c"]) }
est.piezas["vid"] = C.Pieza(id: "vid", clase: .video, fecha: dia(2026, 2, 1), quien: .tu, en: ["u-c"])
est.piezas["doc"] = C.Pieza(id: "Documentos/x.pdf", clase: .archivo, fecha: dia(2026, 2, 2), quien: .tu, en: ["u-c"])
est.piezas["tr"] = C.Pieza(id: "tr", clase: .foto, fecha: dia(2026, 3, 1), quien: .importada, en: ["u-c"])
est.traidas["u-c"] = ["tr"]
let ejs = K.ejemplos(de: "u-c", est)
revisa(ejs.count == K.maxEjemplos && K.maxEjemplos == 12 && ejs.first == "f14", "como mucho 12 ejemplos, los más nuevos")
revisa(!ejs.contains("vid") && !ejs.contains("Documentos/x.pdf") && !ejs.contains("tr"), "sin videos, archivos ni lo que trajo Alma")

// Los textos del avance
revisa(K.textoAvance(miradas: 1200, total: 3400, traidas: 48) == "Miré 1\u{00A0}200 de 3\u{00A0}400 · traje 48", "la línea del avance")
revisa(K.textoFin(miradas: 3400, total: 3400, traidas: 48, parada: false) == "Listo: miré 3\u{00A0}400 y traje 48. Quita las que no van.", "al terminar")
revisa(K.textoFin(miradas: 1200, total: 3400, traidas: 1, parada: true) == "Paraste: miré 1\u{00A0}200 de 3\u{00A0}400 y traje 1.", "al parar")
revisa(K.textoFin(miradas: 10, total: 10, traidas: 0, parada: false) == "Listo: miré 10 y no encontré ninguna parecida.", "sin parecidas")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
