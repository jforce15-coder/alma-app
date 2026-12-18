// Pruebas del estilo del mapa (Alma/EstiloMapaReglas.swift) y su tema por fase del día (Decisión 118 del Hub): los valores del banco que eligió Juan (7-dic-2026: negro,
// brillo suave), las mezclas, el contraste de la ruta azul y el estilo de Google. Corren solas, sin iOS:
//   swiftc Alma/FaseDiaReglas.swift Alma/EstiloMapaReglas.swift Pruebas/EstiloMapa/main.swift -o /tmp/estilo-mapa && /tmp/estilo-mapa
// Las corre el robot en cada PR (testflight.yml, «Probar estilo del mapa»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func h(_ c: ColorMapa) -> String { String(format: "%06X", c.hex) }

typealias E = EstiloMapa

// De día, en Guatemala, al mediodía: el tema es la versión E.
do {
    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Guatemala")!
    let mediodia = c.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    E.refrescar(mediodia, lat: 14.63, lon: -90.51)
    revisa(E.fase == .dia, "al mediodía la fase es día")
    revisa(E.tema == E.dia && E.tema.base == 0x2E2D2C && E.tema.fondo == 0xF2F1EF && E.tema.linea == 0.16, "de día el tema es la versión E (base 2E2D2C, fondo F2F1EF, línea 0,16)")
    revisa(E.brillo == E.suave && E.brillo.spec == 0.16 && E.brillo.rim == 0.12, "el brillo es suave (spec 0,16 · rim 0,12)")
    revisa(E.base.hex == 0x2E2D2C && E.fondo.hex == 0xF2F1EF, "base y fondo")
}

do {
    let ciudad = [E.suelo, E.acera, E.ciclo, E.edificio, E.gris, E.camion, E.persona, E.poste, E.tierra, E.miniFondo]
    revisa(ciudad.allSatisfy { $0 == E.base }, "suelo, acera, ciclovía, edificios, carros, camión, personas y postes son la base")
    revisa(E.calle.hex == 0x2C2B2A, "la calle es la base 5 % hacia negro (\(h(E.calle)))")
    revisa(E.linea.hex == 0x4F4F4E, "las líneas son la base 16 % hacia blanco (\(h(E.linea)))")
    revisa(E.vidrio.hex == 0x626365, "el vidrio es la base 35 % hacia C3C6D0 (\(h(E.vidrio)))")
    revisa(ColorMapa(0x000000).mezcla(.blanco, 0.5).hex == 0x808080, "la mezcla va en línea recta")
}

do {
    revisa(E.blanco.hex == 0xF8F6F3 && E.coral.hex == 0xE07A5F, "tu medio sigue blanco con el coral de Alma")
    revisa(E.azul.hex == 0x3D6FE0, "tu ruta sigue azul")
    revisa(E.verde.hex == 0x5CC28A && E.ambar.hex == 0xF2B84B && E.rojo.hex == 0xE3675B, "los semáforos no cambian")
}

do {
    let sobreCalle = ColorMapa.contraste(E.azul, E.calle), sobreBase = ColorMapa.contraste(E.azul, E.base)
    revisa(sobreCalle >= 3, "la ruta azul se lee sobre la calle (\(String(format: "%.2f", sobreCalle)) ≥ 3)")
    revisa(sobreBase >= 2.9, "y sobre la base (\(String(format: "%.2f", sobreBase)))")
    revisa(ColorMapa.contraste(E.halo, E.base) >= 7, "el borde blanco de la ruta 2D resalta sobre la ciudad")
    revisa(ColorMapa.contraste(E.meta, E.base) >= 3, "la meta se ve sobre la ciudad")
    revisa(ColorMapa.contraste(E.blanco, E.base) >= 7, "tu medio blanco resalta sobre la ciudad")
    revisa(ColorMapa.contraste(E.linea, E.base) > 1.3 && ColorMapa.contraste(E.linea, E.base) < 2.5, "las líneas se notan pero no gritan")
    revisa(E.oscuro, "una ciudad oscura: el mapa de Apple va en modo oscuro")
}

do {
    revisa(E.especular == ColorMapa(r: 0.16, g: 0.16, b: 0.16) && E.dureza == 22, "el reflejo del banco (0,16 con dureza 22)")
    revisa(E.rimShader.contains("#pragma body") && E.rimShader.contains("* 0.120") && E.rimShader.contains("_output.color.rgb"), "la luz de la orilla con rim 0,12")
}

do {
    let json = E.estiloGoogle
    let datos = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]]
    revisa((datos?.count ?? 0) >= 10, "el estilo de Google es JSON válido")
    let tokens = Set([E.tierra, E.manzana, E.via, E.viaPrincipal, E.viaBorde, E.agua, E.texto, E.textoBorde].map { $0.css })
    let r = try! NSRegularExpression(pattern: "#[0-9a-f]{6}")
    let usados = Set(r.matches(in: json, range: NSRange(json.startIndex..., in: json)).map { (json as NSString).substring(with: $0.range) })
    revisa(!usados.isEmpty && usados.isSubset(of: tokens), "el estilo de Google solo usa colores de la ciudad (\(usados.sorted().joined(separator: " ")))")
    revisa(json.contains(E.base.css) && json.contains("\"saturation\":-100"), "monocromo: tierra de la base y los íconos sin color")
}

// Las 5 fases: lo tuyo se sigue leyendo, el cielo empata con la niebla y la noche es toda oscura.
for f in FaseDia.allCases {
    E.fijar(f)
    let t = E.tema, n = f.rawValue
    revisa(E.paleta(f).base == E.base && E.paleta(f).calle == E.calle && E.paleta(f).fondo == E.fondo, "\(n): la paleta pura es la del estado")
    let c = ColorMapa.contraste(E.azul, E.calle)
    revisa(c >= 3, "\(n): la ruta azul sobre la calle (\(String(format: "%.2f", c)) ≥ 3)")
    revisa(ColorMapa.contraste(E.halo, E.base) >= 7, "\(n): el halo blanco sobre la ciudad ≥ 7")
    revisa(ColorMapa.contraste(E.meta, E.base) >= 3, "\(n): la meta coral sobre la ciudad ≥ 3")
    revisa(ColorMapa.contraste(E.blanco, E.base) >= 7, "\(n): tu medio blanco sobre la ciudad ≥ 7")
    revisa(E.oscuro, "\(n): el mapa de Apple va en modo oscuro")
    let json = E.estiloGoogle
    let datos = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]]
    let tokens = Set([E.tierra, E.manzana, E.via, E.viaPrincipal, E.viaBorde, E.agua, E.texto, E.textoBorde].map { $0.css })
    let r = try! NSRegularExpression(pattern: "#[0-9a-f]{6}")
    let usados = Set(r.matches(in: json, range: NSRange(json.startIndex..., in: json)).map { (json as NSString).substring(with: $0.range) })
    revisa(datos != nil && usados.isSubset(of: tokens), "\(n): el estilo de Google es JSON válido y solo con colores de la ciudad")
    revisa(t.cielo.count == t.pct.count && t.cielo.count >= 2 && t.cielo.last == t.fondo && t.pct.first == 0 && t.pct.last == 1, "\(n): el cielo termina en el horizonte (fondo)")
    revisa(E.cielo.count == t.cielo.count && E.luzEscena == t.luz && t.luz > 0 && t.luz <= 1, "\(n): cielo y luz de la escena")
}
revisa(E.paleta(.noche).fondo.luminancia < 0.05, "de noche todo oscuro (fondo \(String(format: "%.3f", E.paleta(.noche).fondo.luminancia)))")
revisa(E.paleta(.dia).fondo.luminancia > 0.8, "de día el horizonte es blanco")
revisa(E.tema(.dia).luz > E.tema(.noche).luz, "de noche la luz baja")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
