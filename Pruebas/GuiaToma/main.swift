// Pruebas de la Guía de la toma (Alma/GuiaTomaReglas.swift; Juan, 1-ene-2027: eligió A · Línea viva): lo que Alma
// encuentra (simetría, reflejo, capas y, de las referencias de composición, marco, líneas guía, tercios y primer plano), la
// meta y sus rayas, la claridad, la dirección (VoiceOver), el giro de la rejilla, lo visible, la calma y lo que se guarda.
//   swiftc -O Alma/GuiaTomaReglas.swift Moments/MomentsConsejoReglas.swift Moments/MomentoImagenReglas.swift Moments/MomentsReglas.swift Moments/GuiasCamaraReglas.swift Moments/MomentsMarcasReglas.swift Pruebas/GuiaToma/main.swift -o /tmp/toma && /tmp/toma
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
// Ruido sin forma, crudo y suavizado (como una foto sin composición), acostado y de pie, con 60 semillas: ninguna guía.
func suavizada(_ r: [Double], _ cc: Int) -> [Double] {
    let ff = r.count / cc
    return (0 ..< r.count).map { k in
        let i = k % cc, j = k / cc
        var t = 0.0, n = 0.0
        for dj in -1 ... 1 { for di in -1 ... 1 where (0 ..< cc).contains(i + di) && (0 ..< ff).contains(j + dj) { t += r[(j + dj) * cc + i + di]; n += 1 } }
        return t / n
    }
}
var falsas = 0
for semilla in 0 ..< 60 {
    let crudo = rejilla { ruido($0, $1, 100 + semilla) }
    let dePie = T.girar(crudo, columnas: c, angulo: 90)
    for (r, cc) in [(crudo, c), (suavizada(crudo, c), c), (dePie.valores, dePie.columnas), (suavizada(dePie.valores, dePie.columnas), dePie.columnas)] {
        if T.analizar(r, columnas: cc) != nil { falsas += 1 }
    }
}
revisa(falsas <= 2, "ruido sin forma (240 rejillas): casi nunca guía (\(falsas))")
let oscuro = rejilla { 0.02 + 0.02 * ruido($0, $1, 11) }
revisa(T.analizar(oscuro, columnas: c) == nil, "de noche con grano: nada que guiar")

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
revisa(T.flecha(.simetria, ejePantalla: s40?.eje ?? 0, meta: 0.5) == .izquierda, "eje a la izquierda: gira a la izquierda")
revisa(T.flecha(.simetria, ejePantalla: 0.6, meta: 0.5) == .derecha, "eje a la derecha: gira a la derecha")
// Con ruido y un lado con más luz (la ventana a un lado) sigue siendo simetría.
let conLuz = rejilla { i, j in
    let d = i < 16 ? 15 - i : i - 16
    return 0.1 + 0.6 * ruido(d, j, 3) + 0.1 * ruido(i, j, 21) + (i >= 16 ? 0.12 : 0)
}
let sl = T.analizar(conLuz, columnas: c)
revisa(sl?.tipo == .simetria && cerca(sl?.eje ?? 0, 0.5, 0.04), "simetría con grano y un lado más claro (\(String(describing: sl)))")

// 4) Reflejo: arriba con forma, abajo su espejo más oscuro, eje en 13/24.
let ejeR = 13
let refl = rejilla { i, j in
    if j < ejeR { return 0.2 + 0.7 * ruido(i, ejeR - 1 - j, 5) }
    return 0.8 * (0.2 + 0.7 * ruido(i, j - ejeR, 5))
}
let r55 = T.analizar(refl, columnas: c)
revisa(r55?.tipo == .reflejo && cerca(r55?.eje ?? 0, 13.0 / 24, 0.03), "reflejo: eje ~0,54 (\(String(describing: r55)))")
revisa(T.flecha(.reflejo, ejePantalla: r55?.eje ?? 0, meta: T.meta(.reflejo, eje: r55?.eje ?? 0)) == .abajo, "reflejo bajo el centro: inclina abajo")

// Reflejo de pie (la rejilla ya girada, 24 × 32), con el eje en 18/32.
let cp = 24, fp = 32
let reflPie: [Double] = (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in
    j < 18 ? 0.2 + 0.7 * ruido(i, 17 - j, 8) : 0.85 * (0.2 + 0.7 * ruido(i, j - 18, 8))
} }
let rp = T.analizar(reflPie, columnas: cp)
revisa(rp?.tipo == .reflejo && cerca(rp?.eje ?? 0, 18.0 / 32, 0.03), "reflejo de pie: eje ~0,56 (\(String(describing: rp)))")

// 5) Capas: cielo claro arriba, suelo oscuro desde la mitad.
let horizonte = rejilla { i, j in (j < 12 ? 0.85 : 0.2) + 0.02 * ruido(i, j, 9) }
let cap = T.analizar(horizonte, columnas: c)
revisa(cap?.tipo == .capas && cerca(cap?.eje ?? 0, 0.5, 0.02) && cap?.capas.first == cap?.eje, "capas: el horizonte en 0,5 (\(String(describing: cap)))")
revisa(cerca(T.meta(.capas, eje: 0.5), 1.0 / 3) && cerca(T.meta(.capas, eje: 0.6), 2.0 / 3) && cerca(T.meta(.capas, eje: 0.2), 1.0 / 3), "capas: al tercio más cercano (en 0,5, el de arriba)")
revisa(T.flecha(.capas, ejePantalla: 0.5, meta: 1.0 / 3) == .abajo && T.flecha(.capas, ejePantalla: 0.5, meta: 2.0 / 3) == .arriba, "capas: inclina hacia la meta")
// Horizontes de verdad: poco contraste (0,2) y suave (repartido en 3 filas), de pie.
let suave: [Double] = (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in
    let t = max(0, min(1, Double(j - 19) / 3))   // de la fila 19 a la 22
    return 0.6 - 0.2 * t + 0.03 * ruido(i, j, 13)
} }
let cs = T.analizar(suave, columnas: cp)
revisa(cs?.tipo == .capas && (cs?.eje ?? 0) > 0.6 && (cs?.eje ?? 1) < 0.7, "un horizonte suave de 0,2 sí es capas (\(String(describing: cs)))")
let bajo = rejilla { i, j in (j < 8 ? 0.55 : 0.35) + 0.03 * ruido(i, j, 14) }
revisa(T.analizar(bajo, columnas: c)?.tipo == .capas, "un horizonte neto de 0,2 también")
let rayas = rejilla { i, _ in i % 8 < 4 ? 0.8 : 0.2 }
revisa(T.analizar(rayas, columnas: c)?.tipo != .reflejo, "rayas de arriba abajo no son reflejo")
revisa(T.analizar(horizonte, columnas: c)?.tipo != .simetria, "un horizonte no es simetría")

// 6) Alineada: lista.
revisa(T.flecha(.simetria, ejePantalla: 0.52, meta: 0.5) == .lista && T.flecha(.capas, ejePantalla: 0.35, meta: 1.0 / 3) == .lista, "a menos de 0,03: lista")
// Con la mano que tiembla no parpadea: ya lista, sale solo pasado 0,05.
revisa(T.flecha(.simetria, ejePantalla: 0.535, meta: 0.5) == .derecha && T.flecha(.simetria, ejePantalla: 0.535, meta: 0.5, estaba: .lista) == .lista, "ya lista, 0,035 sigue lista")
revisa(T.flecha(.simetria, ejePantalla: 0.56, meta: 0.5, estaba: .lista) == .derecha, "pasado 0,05 deja de estar lista")
var f0: T.Flecha? = nil, cambios = 0
for (k, x) in [0.528, 0.532, 0.528, 0.533, 0.527, 0.534].enumerated() {
    let fl = T.flecha(.reflejo, ejePantalla: x, meta: 0.5, estaba: f0)
    if k > 0, fl != f0 { cambios += 1 }
    f0 = fl
}
revisa(cambios == 0, "el eje que oscila en 0,03 no hace toques seguidos")
// La meta de capas no salta en la mitad.
revisa(cerca(T.meta(.capas, eje: 0.52, antes: 1.0 / 3), 1.0 / 3) && cerca(T.meta(.capas, eje: 0.48, antes: 2.0 / 3), 2.0 / 3), "cerca de la mitad, la meta de capas se queda")
revisa(cerca(T.meta(.capas, eje: 0.7, antes: 1.0 / 3), 2.0 / 3), "lejos de la mitad, va al tercio más cercano")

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
e = T.seguir(e, nil, ahora: 3.3); revisa(e.tipo == nil && e == T.Estado(), "sin lectura más de 1,5 s: se va")
// Dos orillas que se turnan: la línea no queda en medio de la nada.
var ec = T.Estado(tipo: .capas, eje: 0.3, capas: [0.3], visto: 10)
for (k, y) in [0.7, 0.3, 0.7, 0.3].enumerated() { ec = T.seguir(ec, T.Lectura(tipo: .capas, eje: y, fuerza: 0.9, capas: [y]), ahora: 10.25 + 0.25 * Double(k)) }
revisa(cerca(ec.eje, 0.3, 0.01), "una orilla lejana que va y viene no mueve la línea (\(ec.eje))")
for k in 0 ..< 4 { ec = T.seguir(ec, T.Lectura(tipo: .capas, eje: 0.7, fuerza: 0.9, capas: [0.7]), ahora: 11.5 + 0.25 * Double(k)) }
revisa(cerca(ec.eje, 0.7, 0.01), "la otra orilla seguida 0,75 s: la línea pasa allá, sin promediar")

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

// Todo junto: de los bytes del sensor (acostado) a la lectura de pie. Una puerta clara en el sensor a lo largo de y = 0,4
// (de pie queda vertical, en la x de pantalla = 1 − 0,4 = 0,6).
let sw = 320, sh = 240
let puerta: [UInt8] = (0 ..< sw * sh).map { k in
    let x = k % sw, y = k / sw
    let d = abs(Double(y) + 0.5 - 0.4 * Double(sh)) / Double(sh)   // la distancia al eje, en el sensor
    return UInt8(40 + (d < 0.08 ? 160 : 0) + Int(30 * ruido(x / 10, Int(d * 40), 17)))
}
let rPuerta = puerta.withUnsafeBytes { T.rejilla($0, ancho: sw, alto: sh, fila: sw) }
let gPuerta = T.girar(rPuerta, columnas: T.columnas, angulo: 90)
let lPuerta = T.analizar(gPuerta.valores, columnas: gPuerta.columnas)
revisa(lPuerta?.tipo == .simetria && cerca(lPuerta?.eje ?? 0, 0.6, 0.04), "del sensor a la pantalla: la puerta cae en x 0,6 (\(String(describing: lPuerta)))")

// 10) La rejilla de luz de los bytes.
let bw = 256, bh = 192
let bytes: [UInt8] = (0 ..< bw * bh).map { $0 % bw < bw / 2 ? 255 : 0 }
let rj = bytes.withUnsafeBytes { T.rejilla($0, ancho: bw, alto: bh, fila: bw) }
revisa(rj.count == c * f && (0 ..< f).allSatisfy { j in cerca(rj[j * c], 1, 0.01) && cerca(rj[j * c + c - 1], 0, 0.01) && cerca(rj[j * c + 15], 1, 0.01) && cerca(rj[j * c + 16], 0, 0.01) },
       "rejilla: la mitad izquierda en blanco, la derecha en negro")
revisa([UInt8]().withUnsafeBytes { T.rejilla($0, ancho: 64, alto: 48, fila: 64) }.isEmpty, "sin datos, vacía")
revisa(T.paso(ancho: 3840, alto: 2160) >= 15 && T.paso(ancho: 1920, alto: 1080) >= 7 && T.paso(ancho: 64, alto: 48) == 2, "el paso crece con el cuadro y nunca deja celdas sin mirar")
let chica: [UInt8] = [UInt8](repeating: 200, count: 64 * 48)
revisa(chica.withUnsafeBytes { T.rejilla($0, ancho: 64, alto: 48, fila: 64) }.allSatisfy { cerca($0, 200.0 / 255, 0.001) }, "aun con celdas chicas, ninguna queda sin mirar")

// 11) Lo guardado de antes (sin «toma») se lee con la guía encendida y conserva lo elegido.
let viejo = Data(#"{"cuadricula":"cine","nivel":false,"datos":true,"histograma":true}"#.utf8)
let gv = GuiasCamaraReglas.leer(viejo)
revisa(gv.toma && gv.cuadricula == .cine && !gv.nivel && gv.histograma, "Guías de antes: toma encendida y lo de Juan igual")
var ga = GuiasCamaraReglas.Guias(); ga.toma = false
revisa(!GuiasCamaraReglas.leer(GuiasCamaraReglas.guardar(ga)).toma, "apagada se guarda apagada")

// 12) A · Línea viva: en el visor solo el nombre de la composición, sin la acción ni «lista» (eso lo oye VoiceOver).
for t in T.Tipo.allCases {
    let et = t.nombre
    let soloNombre: Bool = !et.contains("·") && et.lowercased() == String(et.prefix(1)).lowercased() + String(et.dropFirst())
    let cabe: Bool = !et.isEmpty && et.count <= 12 && et != et.lowercased()
    revisa(soloNombre && cabe, "«\(et)» es solo el nombre y cabe (\(et.count) ≤ 12)")
    for fl in T.Flecha.allCases {
        let v = T.voz(t, fl), hace: [T.Flecha: String] = [.izquierda: "gira a la izquierda", .derecha: "gira a la derecha", .arriba: "inclina arriba", .abajo: "inclina abajo", .lista: "lista"]
        revisa(v == "Guía de la toma: \(t.dicho), \(hace[fl] ?? "?")", "VoiceOver sí dice hacia dónde: «\(v)»")
    }
}
revisa(Set(T.Tipo.allCases.map(\.nombre)).count == T.Tipo.allCases.count, "cada composición tiene su palabra")
// Las rayas de la meta: dicen a dónde llevar la línea, sin flecha.
revisa(T.rayas(.simetria, meta: 0.5) == T.Rayas(x: [0.5]) && T.rayas(.reflejo, meta: 0.5) == T.Rayas(y: [0.5]) && T.rayas(.capas, meta: 1.0 / 3) == T.Rayas(y: [1.0 / 3]),
       "simetría: la raya del centro de arriba abajo; reflejo y capas, a lo ancho")
let pr = T.Punto(x: 0.2, y: 0.4)
revisa(T.rayas(.marco, pr, meta: T.metaPunto(.marco, pr)) == T.Rayas(x: [0.5], y: [0.5]), "marco: se cruzan en el centro")
for p in [T.Punto(x: 0.1, y: 0.9), T.Punto(x: 0.48, y: 0.52), T.Punto(x: 0.9, y: 0.2)] {
    for t in [T.Tipo.marco, .lineas, .tercios, .primerPlano] {
        let m = T.metaPunto(t, p), ra = T.rayas(t, p, meta: m)
        let enX: Bool = ra.x.contains(m.x) || (t == .primerPlano && m.x == p.x)
        revisa(ra.y.contains(m.y) && enX, "\(t.nombre): las rayas pasan por la meta")
    }
}
revisa(T.rayas(.tercios, pr, meta: T.metaPunto(.tercios, pr)) == T.Rayas(x: [1.0 / 3, 2.0 / 3], y: [1.0 / 3, 2.0 / 3]), "tercios: las cuatro")
revisa(T.rayas(.primerPlano, T.Punto(x: 0.5, y: 0.5), meta: T.metaPunto(.primerPlano, T.Punto(x: 0.5, y: 0.5))) == T.Rayas(y: [1.0 / 3]), "primer plano al centro: solo el tercio de arriba")
// La línea se aclara al acercarse y nunca se pierde.
let claras = stride(from: 0.0, through: 1, by: 0.01).map { T.claridad(falta: $0, lista: false) }
let baja: Bool = zip(claras, claras.dropFirst()).allSatisfy { $0.0 >= $0.1 }
revisa(baja && claras.allSatisfy { $0 >= T.claridadMin && $0 <= 1 }, "más cerca, más clara; siempre entre \(T.claridadMin) y 1")
let lejana0 = T.claridad(falta: 0.5, lista: false), media0 = T.claridad(falta: 0.14, lista: false)
revisa(T.claridadMin >= 0.6 && lejana0 == T.claridadMin && media0 < 0.9 && T.claridad(falta: 0.04, lista: true) == 1,
       "lejos se lee igual; lista, clara del todo")
revisa(T.voz(.simetria, .izquierda) == "Guía de la toma: simetría, gira a la izquierda", "VoiceOver lo dice simple")

// 13) Referencias de composición: marco (encuadre dentro de encuadre). De pie (24 × 32): una puerta clara en una pared
// oscura, de 10 × 20 celdas (~40 % × 60 %), al centro.
func conPuerta(_ i0: Int, _ j0: Int, ancho: Int = 10, alto: Int = 20, semilla: Int = 31) -> [Double] {
    (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in
        ((i0 ..< i0 + ancho).contains(i) && (j0 ..< j0 + alto).contains(j) ? 0.8 : 0.2) + 0.03 * ruido(i, j, semilla)
    } }
}
let pm = T.analizar(conPuerta(7, 6), columnas: cp)
revisa(pm?.tipo == .marco && (pm?.punto).map { cerca($0.x, 0.5, 0.03) && cerca($0.y, 0.5, 0.03) } == true, "una puerta al centro: marco, punto ~(0,5; 0,5) (\(String(describing: pm)))")
revisa((pm?.caja).map { cerca($0.ancho, 10.0 / 24, 0.05) && cerca($0.alto, 20.0 / 32, 0.05) } == true, "marco: la caja es la puerta")
revisa(pm.flatMap { $0.punto }.map { T.flecha($0, meta: T.metaPunto(.marco, $0)) } == .lista, "marco al centro: lista")
let pmI = T.analizar(conPuerta(3, 6), columnas: cp)
revisa(pmI?.tipo == .marco && pmI.flatMap { $0.punto }.map { T.flecha($0, meta: T.metaPunto(.marco, $0)) } == .izquierda, "la puerta corrida a la izquierda: a la izquierda (\(String(describing: pmI)))")
let ventana = (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in   // una ventana oscura en una pared clara también
    ((5 ..< 19).contains(i) && (4 ..< 18).contains(j) ? 0.15 : 0.7) + 0.03 * ruido(i, j, 33)
} }
revisa(T.analizar(ventana, columnas: cp)?.tipo == .marco, "un marco oscuro en una pared clara también")
revisa(T.analizar(horizonte, columnas: c)?.tipo != .marco && T.analizar(suave, columnas: cp)?.tipo != .marco && T.analizar(bajo, columnas: c)?.tipo != .marco, "solo capas nunca es marco")
let tres = (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in   // tres lados (sin el de abajo): no es marco
    ((7 ..< 17).contains(i) && j >= 6 ? 0.8 : 0.2) + 0.03 * ruido(i, j, 34)
} }
revisa(T.analizar(tres, columnas: cp)?.tipo != .marco, "tres lados no son marco")

// 14) Líneas guía: un pasillo (techo, paredes y suelo que se juntan en el punto de fuga (0,33; 0,4)).
func pasillo(_ fx: Double, _ fy: Double, semilla: Int = 41) -> [Double] {
    let vx = fx * Double(cp), vy = fy * Double(fp)
    let esquinas = [(0.0, 0.0), (Double(cp), 0.0), (Double(cp), Double(fp)), (0.0, Double(fp))].map { atan2($0.1 - vy, $0.0 - vx) }
    let luces = [0.7, 0.45, 0.25, 0.55]   // techo, pared derecha, suelo, pared izquierda
    return (0 ..< fp).flatMap { j in (0 ..< cp).map { i -> Double in
        let a = atan2(Double(j) + 0.5 - vy, Double(i) + 0.5 - vx)
        // El sector entre la esquina k y la k+1 (en el sentido de las agujas).
        var k = 3
        for n in 0 ..< 4 {
            let a0 = esquinas[n], a1 = esquinas[(n + 1) % 4]
            let dentro = a0 <= a1 ? (a >= a0 && a < a1) : (a >= a0 || a < a1)
            if dentro { k = n; break }
        }
        return luces[k] + 0.02 * ruido(i, j, semilla)
    } }
}
let lp = T.analizar(pasillo(0.33, 0.4), columnas: cp)
revisa(lp?.tipo == .lineas && (lp?.punto).map { $0.distancia(T.Punto(x: 0.33, y: 0.4)) <= 0.06 } == true, "un pasillo: líneas guía, el punto de fuga a ≤ 0,06 (2 celdas) (\(String(describing: lp)))")
revisa((lp?.rayos.count ?? 0) >= 2, "líneas: con sus rayos (\(lp?.rayos.count ?? 0))")
revisa(lp.flatMap { $0.punto }.map { T.metaPunto(.lineas, $0) } == T.Punto(x: 1.0 / 3, y: 1.0 / 3), "líneas: la meta es la esquina de tercios más cercana")
let lc = T.analizar(pasillo(0.5, 0.5, semilla: 42), columnas: cp)
// Al centro, un pasillo también es simetría: cualquiera de las dos dice que ya está.
let listaLc = lc.map { l in l.punto.map { T.flecha($0, meta: T.metaPunto(.lineas, $0)) } ?? T.flecha(l.tipo, ejePantalla: l.eje, meta: 0.5) }
revisa((lc?.tipo == .lineas || lc?.tipo == .simetria) && listaLc == .lista, "el pasillo al centro: lista (\(String(describing: lc)))")
for (x, y) in [(0.4, 0.6), (0.6, 0.3), (0.33, 0.33)] {
    let l = T.analizar(pasillo(x, y, semilla: 43), columnas: cp)
    revisa(l?.tipo == .lineas && (l?.punto).map { $0.distancia(T.Punto(x: x, y: y)) <= 0.06 } == true, "pasillo con fuga en (\(x); \(y)): líneas (\(String(describing: l?.punto)))")
}
revisa(T.analizar(conPuerta(7, 6), columnas: cp)?.tipo != .lineas && T.analizar(horizonte, columnas: c)?.tipo != .lineas, "una puerta o un horizonte no son líneas guía")

// El ruido nunca da marco ni líneas (las mismas 240 rejillas de arriba).
var nuevasFalsas = 0
for semilla in 0 ..< 60 {
    let crudo = rejilla { ruido($0, $1, 100 + semilla) }
    let dePie = T.girar(crudo, columnas: c, angulo: 90)
    for (r, cc) in [(crudo, c), (suavizada(crudo, c), c), (dePie.valores, dePie.columnas), (suavizada(dePie.valores, dePie.columnas), dePie.columnas)] {
        let t = T.analizar(r, columnas: cc)?.tipo
        if t == .marco || t == .lineas { nuevasFalsas += 1 }
    }
}
revisa(nuevasFalsas == 0, "ruido sin forma: nunca marco ni líneas (\(nuevasFalsas))")

// 15) Tercios y primer plano, con las cajas que Alma ya marca.
typealias MR = MomentsMarcasReglas
let lejana = MR.Caja(x: 0.15, y: 0.25, ancho: 0.1, alto: 0.25, tipo: .persona)   // ojos en (0,2; 0,3)
let tc = T.deSujeto([lejana])
revisa(tc?.tipo == .tercios && (tc?.punto).map { cerca($0.x, 0.2) && cerca($0.y, 0.3) } == true, "persona chica: tercios, en sus ojos (\(String(describing: tc)))")
let mt = T.metaPunto(.tercios, tc?.punto ?? T.Punto(x: 0, y: 0))
revisa(mt == T.Punto(x: 1.0 / 3, y: 1.0 / 3) && T.flecha(tc!.punto!, meta: mt) == .izquierda, "tercios: meta (1/3; 1/3) y la flecha a la izquierda")
let grande = MR.Caja(x: 0.1, y: 0.1, ancho: 0.75, alto: 0.6, tipo: .persona)   // 45 %
let pp = T.deSujeto([grande])
revisa(pp?.tipo == .primerPlano && pp?.caja != nil && cerca(T.metaPunto(.primerPlano, pp!.punto!).y, 1.0 / 3), "persona que llena: primer plano, ojos al tercio de arriba")
revisa(cerca(T.metaPunto(.primerPlano, T.Punto(x: 0.1, y: 0.2)).x, 1.0 / 3) && cerca(T.metaPunto(.primerPlano, T.Punto(x: 0.5, y: 0.2)).x, 0.5), "primer plano: la x entre los dos tercios")
revisa(T.deSujeto([MR.Caja(x: 0.4, y: 0.4, ancho: 0.1, alto: 0.1, tipo: .persona)]) == nil && T.deSujeto([]) == nil, "una caja de 1 % (o ninguna): nada")
let conObjeto = T.deSujeto([MR.Caja(x: 0.5, y: 0.3, ancho: 0.4, alto: 0.5, tipo: .objeto), lejana])
revisa(conObjeto?.tipo == .tercios && cerca(conObjeto?.punto?.x ?? 0, 0.2), "la persona gana a un objeto más grande")
let objeto = T.deSujeto([MR.Caja(x: 0.5, y: 0.5, ancho: 0.2, alto: 0.2, tipo: .objeto)])
revisa(objeto?.tipo == .tercios && cerca(objeto?.punto?.y ?? 0, 0.6) && cerca(objeto?.fuerza ?? 0, 0.7), "un objeto: su centro, con menos fuerza")
revisa(T.deSujeto([MR.Caja(x: 0.4, y: 0.1, ancho: 0.2, alto: 0.7, tipo: .persona)])?.tipo == .primerPlano, "alta aunque angosta: primer plano")

// 16) Elegir entre la luz y el sujeto.
let luzFuerte = T.Lectura(tipo: .simetria, eje: 0.5, fuerza: 0.95)
revisa(T.elegir(luzFuerte, tc)?.tipo == .simetria && T.elegir(T.Lectura(tipo: .capas, eje: 0.4, fuerza: 0.7), tc)?.tipo == .tercios, "gana la más fuerte")
revisa(T.elegir(T.Lectura(tipo: .marco, eje: 0.5, fuerza: 0.8), tc)?.tipo == .tercios, "a igual fuerza, el sujeto (tercios antes que marco)")
revisa(T.elegir(T.Lectura(tipo: .capas, eje: 0.4, fuerza: 0.3), nil) == nil && T.elegir(nil, nil) == nil, "bajo el umbral, nada")
revisa(T.Tipo.allCases.map(\.orden).sorted() == Array(0 ..< T.Tipo.allCases.count), "cada tipo con su lugar en el desempate")

// 17) La meta no salta entre esquinas, y la flecha 2D.
let enMedio = T.Punto(x: 0.5, y: 0.34)
revisa(T.metaPunto(.tercios, enMedio, antes: T.Punto(x: 2.0 / 3, y: 1.0 / 3)) == T.Punto(x: 2.0 / 3, y: 1.0 / 3)
       && T.metaPunto(.tercios, T.Punto(x: 0.47, y: 0.34), antes: T.Punto(x: 2.0 / 3, y: 1.0 / 3)) == T.Punto(x: 2.0 / 3, y: 1.0 / 3), "en medio de dos esquinas, la meta se queda")
revisa(T.metaPunto(.tercios, T.Punto(x: 0.3, y: 0.34), antes: T.Punto(x: 2.0 / 3, y: 1.0 / 3)) == T.Punto(x: 1.0 / 3, y: 1.0 / 3), "bastante más cerca de otra: cambia")
let m3 = T.Punto(x: 1.0 / 3, y: 1.0 / 3)
revisa(T.flecha(T.Punto(x: 0.35, y: 0.32), meta: m3) == .lista, "a menos de 0,03 en los dos ejes: lista")
revisa(T.flecha(T.Punto(x: 0.375, y: 0.33), meta: m3) == .derecha && T.flecha(T.Punto(x: 0.375, y: 0.33), meta: m3, estaba: .lista) == .lista, "ya lista, sale solo pasado 0,05")
revisa(T.flecha(T.Punto(x: 0.33, y: 0.5), meta: m3) == .abajo && T.flecha(T.Punto(x: 0.33, y: 0.2), meta: m3) == .arriba, "punto debajo: inclina abajo; arriba: inclina arriba")
revisa(T.flecha(T.Punto(x: 0.2, y: 0.45), meta: m3, estaba: .izquierda) == .izquierda && T.flecha(T.Punto(x: 0.2, y: 0.45), meta: m3, estaba: .abajo) == .abajo, "el eje de antes se queda mientras el otro no falte 1,5 veces más")
revisa(T.flecha(T.Punto(x: 0.25, y: 0.6), meta: m3, estaba: .izquierda) == .abajo, "si el otro falta mucho más, cambia de eje")

// 18) La calma con punto.
let lT = T.Lectura(tipo: .tercios, eje: 0.2, fuerza: 0.8, punto: T.Punto(x: 0.2, y: 0.3))
var ep = T.Estado()
ep = T.seguir(ep, lT, ahora: 0); revisa(ep.tipo == nil, "tercios: no aparece al primer cuadro")
ep = T.seguir(ep, lT, ahora: 0.5); revisa(ep.tipo == .tercios && ep.punto == T.Punto(x: 0.2, y: 0.3), "aparece a los 0,5 s, en su punto")
ep = T.seguir(ep, T.Lectura(tipo: .tercios, eje: 0.3, fuerza: 0.8, punto: T.Punto(x: 0.3, y: 0.3)), ahora: 0.75)
revisa(cerca(ep.punto?.x ?? 0, 0.25) && cerca(ep.eje, 0.25), "el punto se acerca a la mitad (y el eje con él)")
ep = T.seguir(ep, T.Lectura(tipo: .tercios, eje: 0.8, fuerza: 0.8, punto: T.Punto(x: 0.8, y: 0.7)), ahora: 1.0)
revisa(cerca(ep.punto?.x ?? 0, 0.25), "un brinco lejos no se promedia")
let lPP = T.Lectura(tipo: .primerPlano, eje: 0.5, fuerza: 0.85, punto: T.Punto(x: 0.5, y: 0.3), caja: T.Rect(x: 0.2, y: 0.1, ancho: 0.6, alto: 0.6))
var eq = T.Estado(tipo: .primerPlano, eje: 0.5, visto: 5, punto: T.Punto(x: 0.5, y: 0.3), caja: T.Rect(x: 0.2, y: 0.1, ancho: 0.6, alto: 0.6))
eq = T.seguir(eq, T.Lectura(tipo: .primerPlano, eje: 0.5, fuerza: 0.85, punto: T.Punto(x: 0.5, y: 0.3), caja: T.Rect(x: 0.2, y: 0.1, ancho: 0.8, alto: 0.6)), ahora: 5.25)
revisa(cerca(eq.caja?.ancho ?? 0, 0.7), "la caja del sujeto también se suaviza")
eq = T.seguir(eq, nil, ahora: 6.8); revisa(eq == T.Estado(), "sin lectura más de 1,5 s: se va, sin punto ni caja")
_ = lPP

// 19) Que se vea (Juan, 24-dic-2026: «ya no lo veo»): cada composición con su umbral, y la que ya se ve aguanta una floja.
let pasilloSuave = pasillo(0.33, 0.4).enumerated().map { k, v in 0.5 * v + 0.2 * ruido(k % cp / 4, k / cp / 4, 51) }
let ls = T.analizar(pasilloSuave, columnas: cp)
revisa(ls?.tipo == .lineas && (ls?.fuerza ?? 1) < 0.95 && cerca(T.calibrada(0.25), T.umbral) && cerca(T.calibrada(1), 1) && T.calibrada(0.2) < T.umbral, "un pasillo con muebles, más flojo, ahora también guía (\(String(describing: ls)))")
let floja = T.Lectura(tipo: .simetria, eje: 0.41, fuerza: 0.52)
revisa(T.elegir(floja, nil) == floja && T.elegir(T.Lectura(tipo: .simetria, eje: 0.41, fuerza: 0.4), nil) == nil, "la floja llega a la calma; la muy floja, no")
var es = T.Estado()
for k in 0 ..< 6 { es = T.seguir(es, floja, ahora: 0.25 * Double(k)) }
revisa(es.tipo == nil, "una floja sola nunca enciende la guía")
es = T.Estado(tipo: .simetria, eje: 0.4, visto: 0)
for k in 1 ... 12 { es = T.seguir(es, floja, ahora: 0.25 * Double(k)) }
revisa(es.tipo == .simetria && cerca(es.eje, 0.41, 0.005), "la que ya se ve aguanta lecturas flojas en su lugar")
revisa(T.seguir(T.Estado(tipo: .simetria, eje: 0.7, visto: 0), floja, ahora: 2).tipo == nil, "una floja en otro lugar no la sostiene")
// Un cuadro de 10 bits (dos bytes por punto, el alto segundo) da la misma rejilla que el de 8.
var diez = [UInt8](repeating: 0, count: 2 * sw * sh)
for k in 0 ..< sw * sh { diez[2 * k] = UInt8(k % 4 * 64); diez[2 * k + 1] = puerta[k] }
let r10 = diez.withUnsafeBytes { T.rejilla($0, ancho: sw, alto: sh, fila: 2 * sw) }
revisa(r10.count == rPuerta.count && zip(r10, rPuerta).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(r10.count) < 0.02, "10 bits: la misma rejilla")

// 20) VoiceOver y el tiempo.
revisa(T.voz(.lineas, .lista) == "Guía de la toma: líneas guía, lista" && T.voz(.primerPlano, .arriba) == "Guía de la toma: primer plano, inclina arriba", "VoiceOver dice líneas guía y primer plano")
let conMarco = conPuerta(7, 6)
let t0 = Date()
for _ in 0 ..< 100 { _ = T.analizar(conMarco, columnas: cp) }
let dt = Date().timeIntervalSince(t0)
// Compilada con -O, como la app (testflight.yml): unos 0,2 ms por lectura en Linux; hay una cada 250 ms. Sin -O sale ~40 veces
// más lento en la Mac Intel y no dice nada de la app.
revisa(dt < 0.5, "100 lecturas con marco y líneas en \(Int(dt * 1000)) ms")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
