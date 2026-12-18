// Pruebas de Ordenar el teléfono · Los 4 trabajando (Alma/OrdenarEscenaReglas.swift; Juan, 15-dic-2026). Datos inventados.
//   swiftc Alma/OrdenarReglas.swift Alma/ActividadReglas.swift Alma/OrdenarRioReglas.swift Alma/SesionesReglas.swift \
//     Alma/AlmaEnIslaReglas.swift Alma/LosCuatroIslaReglas.swift Alma/OrdenarEscenaReglas.swift \
//     Pruebas/OrdenarEscena/main.swift -o /tmp/ordenar-escena
// Las corre el robot en cada PR (testflight.yml, «Probar Ordenar escena»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias O = OrdenarReglas
typealias E = OrdenarEscenaReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return O.calendario.date(from: c)!
}
func foto(_ id: String, _ f: Date?, _ t: O.TipoFoto, favorita: Bool = false) -> O.Foto {
    var x = O.Foto(id: id, fecha: f, bytes: 3_000_000, ancho: 4032, alto: 3024)
    if t == .capturas { x.esCaptura = true } else { x.tipoGuardado = t }
    x.caras = 0   // ya la miró Vision (Limpieza segura)
    x.esFavorita = favorita
    return x
}

// Los 4 y su oficio
do {
    revisa(E.Oficio.clasifica.nombre == "Buscador" && E.Oficio.carpetas.nombre == "Coordinador" && E.Oficio.envia.nombre == "Navegador" && E.Oficio.cuida.nombre == "Revisor", "cada oficio con su nombre de Los 4")
    revisa(E.Oficio.allCases.map { $0.indice } == [1, 0, 2, 3], "con su número de Los 4 (el de LosCuatroIsla: 0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor)")
    revisa(E.Oficio.allCases.allSatisfy { SesionesReglas.Rol.allCases[$0.indice] == $0.rol }, "su número es el de su rol")
    revisa(Set(E.Oficio.allCases.map { $0.rol }).count == 4, "uno por cada uno de Los 4")
    revisa(E.quien(.leer) == .clasifica && E.quien(.mirar) == .clasifica, "leer y mirar: el Buscador")
    revisa(E.quien(.crearCarpeta) == .carpetas, "crear carpetas: el Coordinador")
    revisa(E.quien(.llenarAlbum) == .envia, "llenar los álbumes: el Navegador")
    revisa(E.quien(.cuidar) == .cuida && E.quien(.apartar) == .cuida, "cuidar y apartar: el Revisor")
    revisa(E.quien(.listo) == nil, "listo: nadie (todos a la isla)")
    revisa(E.trabajan(.leyendo) == [.clasifica] && E.trabajan(.armando).contains(.envia) && E.trabajan(nil).isEmpty, "lo resaltado sigue la fase de verdad")
    revisa(!E.afuera(llamado: true, trabajando: false, ocupado: false) && E.afuera(llamado: true, trabajando: false, ocupado: true), "en pausa vuelven a la isla cuando sueltan lo que llevan")
    revisa(!E.afuera(llamado: false, trabajando: true, ocupado: false), "nadie sale de la isla sin que Alma lo llame")
    revisa(E.parpadeo(trabaja: true) < 3 && E.parpadeo(trabaja: false) < 3, "nunca más de 3 destellos por segundo")
}

// Lo que pesa: partículas y miniaturas
do {
    revisa(E.cuantasNacen(vivas: 100, pedidas: 40) == 20 && E.cuantasNacen(vivas: 130, pedidas: 10) == 0 && E.cuantasNacen(vivas: 0, pedidas: 24) == 24, "nunca más de \(E.maxParticulas) puntos de luz")
    var vivas = 0
    for k in 0..<200 { vivas = min(E.maxParticulas, vivas + E.cuantasNacen(vivas: vivas, pedidas: E.particulas(real: E.esReal(k)))) }
    revisa(vivas <= E.maxParticulas, "ni con muchas obras seguidas")
    revisa(E.pixelesPedidos(lado: E.ladoMiniatura) <= E.maxPixeles && E.maxPixeles <= 160, "una miniatura nunca pide más de 160 px (\(Int(E.pixelesPedidos(lado: E.ladoMiniatura))))")
    revisa(E.pixelesPedidos(lado: E.ladoCarrete) <= 48 && E.rolloMax <= 30, "el carrete pide miniaturas de 48 px como mucho y solo las que caben")
    revisa(E.maxMiniaturas <= 5, "como mucho 5 miniaturas a la vez")
    var guardadas: [String] = []
    for k in 0..<60 where E.esReal(k) { guardadas = E.guardar(guardadas, nueva: "f\(k)") }
    revisa(guardadas.count == E.maxMiniaturas && guardadas.last == "f54", "se guardan las últimas 5 y se suelta la más vieja")
    let reales = (0..<60).filter { E.esReal($0) }.count
    revisa(reales == 12 && E.esReal(0) && E.esReal(1) && E.esReal(2) && !E.esReal(3) && E.esReal(6), "fotos de verdad: las 3 primeras y una cada 6 (12 de 60)")
}

// Las carpetas de verdad: las de la Forma de ordenar
do {
    revisa(E.nombre(ruta: ["Alma · Por año", "2026"]) == "2026", "«Por año»: 2026")
    revisa(E.nombre(ruta: ["Alma · Por tipo en cada año", "2026", "Comida"]) == "2026 › Comida", "«Por tipo en cada año»: 2026 › Comida")
    revisa(E.nombre(ruta: ["Alma · Por año y mes", "2026", "12 · Diciembre"]) == "2026 › Diciembre", "«Por año y mes»: 2026 › Diciembre (sin el número)")
    revisa(E.nombre(ruta: ["Alma · Por tipo", "Casa y apartamentos"]) == "Casa y apartamentos", "«Por tipo»: el álbum")
    revisa(E.nombre(ruta: ["a", "b", "c", "d"]).components(separatedBy: " › ").count == 2, "nunca más de 2 niveles")
    let f = foto("x", dia(2025, 3, 2), .comida)
    revisa(E.destinos(f, forma: .anioYTipo) == ["2025", "Comida"], "«Por año y por tipo»: a sus dos carpetas")
    revisa(E.color(carpeta: "2026 › Comida") == E.color(.comida) && E.color(carpeta: "2026") == E.colorAnio, "cada carpeta con el color de su tema")
    var fotos: [O.Foto] = []
    for i in 0..<40 { fotos.append(foto("p\(i)", dia(2026, 1 + i % 12, 3), .personas)) }
    for i in 0..<20 { fotos.append(foto("c\(i)", dia(2025, 5, 3), .comida)) }
    for i in 0..<10 { fotos.append(foto("s\(i)", dia(2024, 5, 3), .capturas)) }
    for i in 0..<6 { fotos.append(foto("k\(i)", dia(2019 + i, 5, 3), .casa)) }
    let sobran: Set<String> = ["s0", "s1", "s2"]
    let p = E.plan(fotos, forma: .tipo, sobran: sobran, cupo: 6)
    revisa(p.carpetas.map { $0.nombre } == ["Personas", "Comida", "Capturas", "Casa y apartamentos"] && p.mas == 0, "«Por tipo»: sus carpetas, de más a menos fotos")
    revisa(p.carpetas.map { $0.total } == [40, 20, 10, 6], "con su número real")
    let m = E.plan(fotos, forma: .anioMes, sobran: sobran, cupo: 6)
    revisa(m.carpetas.count == 5 && m.mas > 0 && m.carpetas.reduce(0) { $0 + $1.total } + m.masTotal == fotos.count, "con más de las que caben: 5 y «+N carpetas más» con el resto")
    revisa(p.primeras.contains(40) || p.primeras.contains(where: { fotos[$0].tipoGuardado == .comida }), "al empezar sale una foto de cada carpeta")
    revisa(p.primeras.contains(where: { sobran.contains(fotos[$0].id) }), "al empezar sale una que sobra (trabaja el Revisor)")
    revisa(Set(p.primeras).count == p.primeras.count, "sin repetir")
    revisa(E.foto(plan: p, k: 0, avance: 0) == p.primeras[0] && (0..<300).allSatisfy { (E.foto(plan: p, k: $0, avance: 0.99) ?? -1) < fotos.count }, "la foto de cada obra siempre existe")
    revisa(E.foto(plan: E.Plan(), k: 3, avance: 0.5) == nil, "sin fotos: ninguna")
    revisa(E.cuida(foto("a", nil, .paisajes), sobra: false) && E.cuida(foto("b", nil, .otros, favorita: true), sobra: false), "el Revisor cuida paisajes, personas y favoritas")
    revisa(!E.cuida(foto("c", nil, .personas), sobra: true) && !E.cuida(foto("d", nil, .capturas), sobra: false), "y no lo que sobra ni una captura")
    var sinMirar = foto("e", nil, .otros)
    sinMirar.caras = nil
    revisa(!E.cuida(sinMirar, sobra: false) && O.protegida(sinMirar), "lo que Vision aún no mira está protegido, pero el Revisor no le pone anillo (no se sabe si es bonito)")
}

// Dónde está cada cosa (iPhone y iPad)
do {
    let casos: [(Double, Double, LosCuatroIslaReglas.Lugar)] = [
        (390, 434, LosCuatroIslaReglas.lugar(ancho: 390, alto: 844, arriba: 59)),
        (820, 750, LosCuatroIslaReglas.lugar(ancho: 820, alto: 1180, arriba: 24)),
        (320, 380, LosCuatroIslaReglas.lugar(ancho: 320, alto: 568, arriba: 20))]
    for (w, h, lugar) in casos {
        let g = E.Geometria(ancho: w, alto: h, origen: E.P(0, 148), lugar: lugar)
        let n = "\(Int(w))×\(Int(h))"
        revisa(g.columnas == (w >= 600 ? 4 : 3) && g.filas == (h >= 420 ? 2 : 1) && g.cupo == g.columnas * g.filas, "\(n): \(g.columnas) × \(g.filas) carpetas")
        revisa((0..<g.cupo).allSatisfy { let s = g.casilla($0); return s.x - 30 * g.esc > 0 && s.x + 30 * g.esc < w }, "\(n): las carpetas caben a lo ancho")
        revisa(g.casilla(g.cupo - 1).y + 52 < g.alma.y - g.radio + 1, "\(n): las carpetas no tapan a Alma")
        revisa(g.mesa.y - g.lado / 2 > g.carreteY + g.carreteAlto, "\(n): la mesa queda bajo el carrete")
        revisa(g.alma.y + g.radio <= h && g.alma.x == w / 2, "\(n): Alma abajo al centro, entera")
        revisa(E.Oficio.allCases.allSatisfy { g.casa($0).y < 0 }, "\(n): su casa (la isla) está arriba de la escena")
        revisa(E.Oficio.allCases.allSatisfy { g.casa($0) == g.enEscena(LosCuatroIslaReglas.casaReposo($0.indice, lugar)) }, "\(n): la casa es la de LosCuatroIslaReglas (afuera, la fila de los semáforos: Hub Decisión 087)")
    }
}

// Moverse con peso
do {
    var m = E.Movil(x: 0, y: 0)
    var maxX = 0.0
    for _ in 0..<120 { E.resorte(&m, hacia: E.P(100, 0), dt: 1.0 / 60); maxX = max(maxX, m.x) }
    revisa(abs(m.x - 100) < 1 && maxX < 100.5, "el resorte llega en 2 s sin pasarse (amortiguado)")
    var n = E.Movil(x: 0, y: 0)
    E.resorte(&n, hacia: E.P(100, 0), dt: 5)
    revisa(n.x < 30, "volver del fondo no da un salto (\(Int(n.x)) de 100)")
    // Salen de la isla, trabajan y vuelven a ella (LosCuatroIslaReglas.salir / volver).
    let g = E.Geometria(ancho: 390, alto: 434, origen: E.P(0, 148), lugar: LosCuatroIslaReglas.lugar(ancho: 390, alto: 844, arriba: 59))
    var dd = E.Destello()
    E.mover(&dd, .clasifica, afuera: false, hacia: g.mesa, g: g, dt: 1.0 / 60)
    revisa(dd.enCasa && dd.pos == g.casa(.clasifica) && dd.escala == LosCuatroIslaReglas.Num.reposo, "descansa en su casa de la isla, chiquito y a la vista")
    var yMin = 0.0, modos: [E.Destello.Modo] = []
    for _ in 0..<150 {
        E.mover(&dd, .clasifica, afuera: true, hacia: g.mesa, g: g, dt: 1.0 / 60)
        yMin = min(yMin, dd.pos.y)
        if modos.last != dd.modo { modos.append(dd.modo) }
    }
    revisa(modos == [.sale, .trabaja] && abs(dd.pos.x - g.mesa.x) < 1 && abs(dd.pos.y - g.mesa.y) < 1 && dd.escala == 1, "al llamarlo sale de la isla y llega a la mesa")
    revisa(yMin < 0, "sale desde arriba (la isla), no de en medio de la pantalla")
    for _ in 0..<120 { E.mover(&dd, .clasifica, afuera: false, hacia: g.mesa, g: g, dt: 1.0 / 60) }
    revisa(dd.enCasa && dd.pos == g.casa(.clasifica), "al terminar vuelve a la isla")
    revisa(E.necesarios(.leyendo) == [.clasifica] && E.necesarios(.armando).count == 4 && E.necesarios(nil).isEmpty, "leyendo sale solo el Buscador; después, los cuatro")
    revisa(E.salidaCompleta < E.cadencia * 1.5, "esperar a que salgan no se nota (\(E.salidaCompleta) s)")
    let s = E.P(100, 100), pts = E.contorno(s, esc: 1)
    revisa(E.punto(contorno: pts, 0) == pts[0] && E.punto(contorno: pts, 1) == pts[pts.count - 1], "el trazo de la carpeta empieza y termina en su esquina")
}

// Una obra: quién hace qué, en orden
do {
    let g = E.Geometria(ancho: 390, alto: 434)
    var fotos: [O.Foto] = []
    for i in 0..<10 { fotos.append(foto("p\(i)", dia(2026, 2, 3), .personas)) }
    fotos.append(foto("s", dia(2024, 2, 3), .capturas))
    let p = E.plan(fotos, forma: .anioYTipo, sobran: ["s"], cupo: g.cupo)
    func correr(_ o: inout E.Obra) -> (sucesos: [E.Suceso], quienes: Set<Int>) {
        var ev: [E.Suceso] = [], quienes = Set<Int>()
        while !o.termino {
            var obj: [E.Oficio: E.P] = [:]
            ev += E.avanzar(&o, dt: 1.0 / 60, g: g, plan: p, objetivos: &obj)
            for k in obj.keys { quienes.insert(k.rawValue) }
        }
        return (ev, quienes)
    }
    var a = E.obra(k: 0, f: fotos[0], forma: .anioYTipo, fase: .mirando, sobra: false, motivo: nil, plan: p, creadas: [], reservadas: [], g: g)
    revisa(a.real && a.cuida && a.destinos == ["2026", "Personas"] && a.nuevas == ["2026", "Personas"], "una foto de personas: se cuida y va a sus dos carpetas nuevas")
    let ra = correr(&a)
    revisa(ra.sucesos == [.lee, .manda(.carpetas), .manda(.cuida), .manda(.envia), .creada("2026"), .llega("2026"), .creada("Personas"), .llega("Personas")],
           "lee, Alma manda al Coordinador y al Revisor, luego al Navegador; las carpetas se crean y se llenan: \(ra.sucesos)")
    revisa(ra.quienes == Set(E.Oficio.allCases.map { $0.rawValue }), "en una obra trabajan los cuatro")
    var b = E.obra(k: 1, f: fotos[10], forma: .anioYTipo, fase: .armando, sobra: true, motivo: .capturaVieja, plan: p, creadas: ["2026", "Personas"], reservadas: [], g: g)
    revisa(b.sobra && !b.cuida && b.etiqueta == "Captura vieja" && b.color == E.colorSobra, "lo que sobra: «Captura vieja», en gris")
    let rb = correr(&b)
    revisa(rb.sucesos == [.lee, .manda(.cuida), .aparta], "lo que sobra lo aparta el Revisor a «Para revisar» (no se destruye): \(rb.sucesos)")
    revisa(!rb.quienes.contains(E.Oficio.envia.rawValue), "el Navegador no lleva lo que sobra")
    var c = E.obra(k: 2, f: fotos[1], forma: .anioYTipo, fase: .leyendo, sobra: false, motivo: nil, plan: p, creadas: [], reservadas: [], g: g)
    let rc = correr(&c)
    revisa(rc.sucesos == [.lee, .aAlma] && rc.quienes == [E.Oficio.clasifica.rawValue], "mientras lee: solo el Buscador, y lo leído va a Alma")
    var d = E.obra(k: 3, f: nil, forma: .tipo, fase: .leyendo, sobra: false, motivo: nil, plan: E.Plan(), creadas: [], reservadas: [], g: g)
    revisa(!d.real && d.id == nil, "sin fotos leídas todavía: solo luz, ninguna miniatura")
    revisa(correr(&d).sucesos == [.lee, .aAlma], "y va a Alma")
    var e = E.obra(k: 4, f: fotos[2], forma: .anioYTipo, fase: .armando, sobra: false, motivo: nil, plan: p, creadas: ["2026"], reservadas: ["Personas"], g: g)
    revisa(e.nuevas.isEmpty, "una carpeta ya hecha o que otra obra está creando no se crea dos veces")
    revisa(!correr(&e).sucesos.contains(.manda(.carpetas)), "y no se le manda")
    revisa(E.mandaEnviar + E.tEnvia + E.tGemela <= E.vida && E.cadencia >= E.empiezaLee + E.tLee - E.tBusca, "los tiempos alcanzan: una obra termina y el Buscador nunca está en dos lugares")
}

// Los puntos de luz
do {
    let g = E.Geometria(ancho: 390, alto: 434)
    var q = E.particula(0, de: 24, en: g, color: 0xF07C8C, a: 0.3, b: 0.9, c: 0.1)
    var pasos = 0
    while E.mover(&q, hacia: g.mesa, dt: 1.0 / 60) && pasos < 600 { pasos += 1 }
    revisa(pasos < 70, "cada punto llega a la luz y se apaga en menos de 1,2 s (\(pasos) cuadros)")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
