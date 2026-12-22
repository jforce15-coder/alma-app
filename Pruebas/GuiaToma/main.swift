// Pruebas de la Guía de la toma (Alma/GuiaTomaReglas.swift; Juan, 18-dic-2026: eligió B · Guía con flecha): lo que Alma
// encuentra (simetría, reflejo, capas), la meta, la flecha, el giro de la rejilla, lo visible, la calma y lo que se guarda.
//   swiftc Alma/GuiaTomaReglas.swift Alma/MomentsConsejoReglas.swift Alma/GuiasCamaraReglas.swift Pruebas/GuiaToma/main.swift -o /tmp/toma && /tmp/toma
// Las corre el robot en cada PR (testflight.yml, «Probar la guía de la toma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias T = GuiaTomaReglas

// Un ruido fijo (el mismo en cada corrida), de 0 a 1.
func ruido(_ a: Int, _ b: Int, _ s: Int = 7) -> Double {
    var h = UInt64(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663 ^ s &* 83_492_791)
    h = (h ^ (h >> 13)) &* 0x5bd1e995
    h ^= h >> 15
    return Double(h % 1000) / 999
}
let c = 32, f = 24
func rejilla(_ v: (Int, Int) -> Double) -> [Double] { (0 ..< f).flatMap { j in (0 ..< c).map { i in v(i, j) } } }

// 1) Plana: nada que guiar. Y ruido sin forma tampoco.
revisa(T.analizar([Double](repeating: 0.5, count: c * f), columnas: c) == nil, "imagen plana: nada que guiar")
let sinForma = T.analizar(rejilla { ruido($0, $1) }, columnas: c)
revisa(sinForma == nil, "ruido sin forma: nada que guiar (salió \(String(describing: sinForma)))")

// 2) Simetría centrada.
func simetrica(_ eje: Int) -> [Double] {
    rejilla { i, j in
        let d = i < eje ? eje - 1 - i : i - eje   // la distancia en celdas desde el eje
        return 0.15 + 0.7 * ruido(d, j, 3)
    }
}
let s50 = T.analizar(simetrica(16), columnas: c)
revisa(s50?.tipo == .simetria && cerca(s50?.eje ?? 0, 0.5, 0.02) && (s50?.fuerza ?? 0) >= 0.8, "simetría al centro: eje 0,5 y fuerte (\(String(describing: s50)))")

// 3) La misma, corrida a la izquierda: eje ~0,4 y la flecha a la izquierda.
let s40 = T.analizar(simetrica(13), columnas: c)
revisa(s40?.tipo == .simetria && cerca(s40?.eje ?? 0, 13.0 / 32, 0.02), "simetría corrida: eje ~0,4 (\(String(describing: s40)))")
revisa(T.flecha(.simetria, ejePantalla: s40?.eje ?? 0, meta: 0.5) == .izquierda, "eje a la izquierda: ve a la izquierda")
revisa(T.flecha(.simetria, ejePantalla: 0.6, meta: 0.5) == .derecha, "eje a la derecha: ve a la derecha")

// 4) Reflejo: arriba con forma, abajo su espejo más oscuro, eje en 13/24.
let ejeR = 13
let refl = rejilla { i, j in
    if j < ejeR { return 0.2 + 0.7 * ruido(i, ejeR - 1 - j, 5) }
    return 0.8 * (0.2 + 0.7 * ruido(i, j - ejeR, 5))
}
let r55 = T.analizar(refl, columnas: c)
revisa(r55?.tipo == .reflejo && cerca(r55?.eje ?? 0, 13.0 / 24, 0.03), "reflejo: eje ~0,54 (\(String(describing: r55)))")
revisa(T.flecha(.reflejo, ejePantalla: r55?.eje ?? 0, meta: T.meta(.reflejo, eje: r55?.eje ?? 0)) == .abajo, "reflejo bajo el centro: inclina abajo")

// 5) Capas: cielo claro arriba, suelo oscuro desde la mitad.
let horizonte = rejilla { i, j in (j < 12 ? 0.85 : 0.2) + 0.02 * ruido(i, j, 9) }
let cap = T.analizar(horizonte, columnas: c)
revisa(cap?.tipo == .capas && cerca(cap?.eje ?? 0, 0.5, 0.02) && cap?.capas.first == cap?.eje, "capas: el horizonte en 0,5 (\(String(describing: cap)))")
revisa(cerca(T.meta(.capas, eje: 0.5), 1.0 / 3) && cerca(T.meta(.capas, eje: 0.6), 2.0 / 3) && cerca(T.meta(.capas, eje: 0.2), 1.0 / 3), "capas: al tercio más cercano (en 0,5, el de arriba)")
revisa(T.flecha(.capas, ejePantalla: 0.5, meta: 1.0 / 3) == .abajo && T.flecha(.capas, ejePantalla: 0.5, meta: 2.0 / 3) == .arriba, "capas: inclina hacia la meta")
let rayas = rejilla { i, _ in i % 8 < 4 ? 0.8 : 0.2 }
revisa(T.analizar(rayas, columnas: c)?.tipo != .reflejo, "rayas de arriba abajo no son reflejo")
revisa(T.analizar(horizonte, columnas: c)?.tipo != .simetria, "un horizonte no es simetría")

// 6) Alineada: lista.
revisa(T.flecha(.simetria, ejePantalla: 0.52, meta: 0.5) == .lista && T.flecha(.capas, ejePantalla: 0.35, meta: 1.0 / 3) == .lista, "a menos de 0,03: lista")

// 7) La calma.
let lS = T.Lectura(tipo: .simetria, eje: 0.4, fuerza: 0.9)
let lR = T.Lectura(tipo: .reflejo, eje: 0.6, fuerza: 0.9)
var e = T.Estado()
e = T.seguir(e, lS, ahora: 0); revisa(e.tipo == nil, "no aparece al primer cuadro")
e = T.seguir(e, lS, ahora: 0.25); revisa(e.tipo == nil, "ni a los 0,25 s")
e = T.seguir(e, lS, ahora: 0.5); revisa(e.tipo == .simetria && cerca(e.eje, 0.4), "aparece a los 0,5 s, en su eje")
e = T.seguir(e, T.Lectura(tipo: .simetria, eje: 0.5, fuerza: 0.9), ahora: 0.75); revisa(cerca(e.eje, 0.45), "el eje se acerca a la mitad")
e = T.seguir(e, lR, ahora: 1.0); revisa(e.tipo == .simetria, "una lectura suelta de otro tipo no la cambia")
e = T.seguir(e, lR, ahora: 1.5); revisa(e.tipo == .simetria, "ni medio segundo de otro tipo")
e = T.seguir(e, lR, ahora: 1.75); revisa(e.tipo == .reflejo && cerca(e.eje, 0.6), "el otro gana seguido 0,75 s: cambia")
e = T.seguir(e, nil, ahora: 2.5); revisa(e.tipo == .reflejo, "sin lectura sigue un rato")
e = T.seguir(e, nil, ahora: 2.8); revisa(e.tipo == nil && e == T.Estado(), "sin lectura más de 1 s: se va")

// 8) El giro de la rejilla: una celda brillante del sensor cae donde dice xEnPantalla.
var sensor = [Double](repeating: 0, count: c * f)
sensor[0] = 1   // arriba a la izquierda del sensor
for (a, colEsperada, filaEsperada) in [(90.0, 23, 0), (270.0, 0, 31), (180.0, 31, 23), (0.0, 0, 0)] {
    let g = T.girar(sensor, columnas: c, angulo: a)
    let k = g.valores.firstIndex(of: 1) ?? -1
    let x = MomentsConsejoReglas.xEnPantalla(x: 0.5 / Double(c), y: 0.5 / Double(f), angulo: a)
    revisa(g.columnas > 0 && k % g.columnas == colEsperada && k / g.columnas == filaEsperada && Int(x * Double(g.columnas)) == colEsperada,
           "girar \(Int(a))°: la celda cae en la columna de xEnPantalla y en su fila")
}
revisa(T.girar(sensor, columnas: c, angulo: 90).columnas == f, "de pie: las filas del sensor son las columnas")

// 9) Lo visible y la pantalla.
let v = T.visible(imagen: (3, 4), vista: (9, 19.5))
revisa(v.ancho < 1 && cerca(v.alto, 1), "imagen 3:4 en un iPhone: se recortan los lados")
revisa(cerca(T.enPantalla(0.5, visible: v.ancho), 0.5) && T.enPantalla(0.4, visible: v.ancho) < 0.4, "el centro sigue al centro; lo demás se abre")

// 10) La rejilla de luz de los bytes.
let bw = 256, bh = 192
let bytes: [UInt8] = (0 ..< bw * bh).map { $0 % bw < bw / 2 ? 255 : 0 }
let rj = bytes.withUnsafeBytes { T.rejilla($0, ancho: bw, alto: bh, fila: bw) }
revisa(rj.count == c * f && (0 ..< f).allSatisfy { j in cerca(rj[j * c], 1, 0.01) && cerca(rj[j * c + c - 1], 0, 0.01) && cerca(rj[j * c + 15], 1, 0.01) && cerca(rj[j * c + 16], 0, 0.01) },
       "rejilla: la mitad izquierda en blanco, la derecha en negro")
revisa([UInt8]().withUnsafeBytes { T.rejilla($0, ancho: 64, alto: 48, fila: 64) }.isEmpty, "sin datos, vacía")
let chica: [UInt8] = [UInt8](repeating: 200, count: 64 * 48)
revisa(chica.withUnsafeBytes { T.rejilla($0, ancho: 64, alto: 48, fila: 64) }.allSatisfy { cerca($0, 200.0 / 255, 0.001) }, "aun con celdas chicas, ninguna queda sin mirar")

// 11) Lo guardado de antes (sin «toma») se lee con la guía encendida y conserva lo elegido.
let viejo = Data(#"{"cuadricula":"cine","nivel":false,"datos":true,"histograma":true}"#.utf8)
let gv = GuiasCamaraReglas.leer(viejo)
revisa(gv.toma && gv.cuadricula == .cine && !gv.nivel && gv.histograma, "Guías de antes: toma encendida y lo de Juan igual")
var ga = GuiasCamaraReglas.Guias(); ga.toma = false
revisa(!GuiasCamaraReglas.leer(GuiasCamaraReglas.guardar(ga)).toma, "apagada se guarda apagada")

// 12) Lo que dice el visor cabe.
for t in T.Tipo.allCases { for fl in T.Flecha.allCases {
    let et = T.etiqueta(t, fl)
    revisa(et.count <= T.maxLetras && et == et.uppercased(), "«\(et)» cabe (\(et.count) ≤ \(T.maxLetras))")
} }
revisa(T.voz(.simetria, .izquierda) == "Alma guía la toma: simetría, ve a la izquierda", "VoiceOver lo dice simple")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
