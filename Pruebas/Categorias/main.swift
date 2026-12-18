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

// T2 · Piezas, pertenencia, filtros y vista
func foto(_ id: String, _ d: Date?, _ t: O.TipoFoto, captura: Bool = false) -> O.Foto {
    var x = O.Foto(id: id, fecha: d, bytes: 1); x.tipoGuardado = t; x.caras = 0; x.esCaptura = captura; return x
}
let hoy = dia(2026, 12, 16)
let fotos = [foto("p1", dia(2026, 12, 1), .paisajes), foto("p2", dia(2024, 3, 16), .paisajes), foto("f1", dia(2026, 5, 2), .personas),
             foto("c1", dia(2026, 12, 10), .otros, captura: true), foto("s1", nil, .comida)]
var e = C.meter(fotos, en: C.Estado(), todas: true)
revisa(e.categorias.map { $0.id } == C.deFabricaTodas.map { $0.id }, "al meter, las categorías de fábrica están todas")
revisa(e.piezas.count == 5 && e.piezas.values.allSatisfy { $0.quien == .alma && $0.en.count == 1 }, "cada foto nueva entra a una categoría con «Alma lo agrupó»")
revisa(e.piezas["p1"]?.en == ["fab-paisajes"] && e.piezas["c1"]?.en == ["fab-capturas"] && e.piezas["c1"]?.clase == .captura, "a su categoría de fábrica (la captura, a Capturas)")
revisa(C.vistaDeFabrica == .lista && C.vista(nil) == .lista && C.vista("raro") == .lista && C.vista("pilas") == .pilas, "la vista de fábrica es Lista; Pilas se recuerda")
var fEsteAnio = C.Filtro(); fEsteAnio.fecha = .esteAnio; fEsteAnio.categorias = ["fab-paisajes"]
let gs = C.grupos(e, fEsteAnio, hoy: hoy)
revisa(gs.count == 1 && gs[0].categoria.id == "fab-paisajes" && gs[0].total == 1 && gs[0].muestra.map { $0.id } == ["p1"], "los filtros se combinan: este año ∧ Paisajes deja solo el paisaje de 2026")
var fAnio = C.Filtro(); fAnio.fecha = .anio(2024)
revisa(C.grupos(e, fAnio, hoy: hoy).map { $0.id } == ["fab-paisajes"], "elegir un año: solo lo de ese año")
var fMes = C.Filtro(); fMes.fecha = .esteMes
revisa(Set(C.grupos(e, fMes, hoy: hoy).map { $0.id }) == ["fab-paisajes", "fab-capturas"], "este mes: lo de diciembre de 2026")
revisa(!C.pasa(nil, .esteAnio, hoy: hoy) && C.pasa(nil, .todo, hoy: hoy), "sin fecha solo sale con «Todo»")
let todos = C.grupos(e, C.Filtro(), hoy: hoy)
revisa(todos.map { $0.id } == ["fab-capturas", "fab-comida", "fab-personas", "fab-paisajes"], "sin filtro: las que tienen piezas, en su orden; las de fábrica vacías no salen")
let pais = todos.first { $0.id == "fab-paisajes" }!
revisa(pais.total == 2 && pais.fotos == 2 && pais.archivos == 0 && C.cuantas(pais) == "2 fotos" && C.fechas(pais) == "mar 2024 – dic 2026", "el resumen cuenta bien y dice de qué fecha a qué fecha")
revisa(C.cuantasPiezas(e, C.Filtro(), hoy: hoy) == 5 && C.textoPiezas(5) == "5 piezas" && C.textoPiezas(1) == "1 pieza", "cuántas piezas")
revisa(C.anios(e) == [2026, 2024], "los años para elegir, del más nuevo al más viejo")
revisa(C.textoFecha(.todo) == "Todo" && C.textoFecha(.anio(2025)) == "2025" && C.textoCategorias([], e) == "Todas" && C.textoCategorias(["fab-comida"], e) == "Comida", "los textos de los filtros")
revisa(C.titulo(e.piezas["p2"]!) == "Foto · 16 mar 2024" && C.fechaTexto(nil) == "Sin fecha", "el título de una foto: su clase y su fecha")
revisa(C.textoPieza(e.piezas["p2"]!, en: C.deFabrica(.paisajes)) == "Alma lo agrupó en «Paisajes». Sigue en Fotos, en tu teléfono.", "la tarjeta dice quién la puso, dónde y que sigue en su lugar")
// R-01: lo que Tú moviste nunca cambia; lo de Alma sigue a lo que ve Vision.
var e2 = e
e2.piezas["p1"]!.quien = .tu; e2.piezas["p1"]!.en = ["fab-comida"]
let otraVez = C.meter([foto("p1", dia(2026, 12, 1), .paisajes), foto("f1", dia(2026, 5, 2), .casa)], en: e2, todas: false)
revisa(otraVez.piezas["p1"]?.en == ["fab-comida"] && otraVez.piezas["p1"]?.quien == .tu, "una pieza con «Tú lo moviste» no cambia al volver a ordenar")
revisa(otraVez.piezas["f1"]?.en == ["fab-casa"], "la que agrupó Alma se acomoda si Vision la ve mejor")
revisa(otraVez.piezas.count == 5, "con acceso limitado no sale ninguna")
revisa(C.meter([fotos[0]], en: e, todas: true).piezas.keys.sorted() == ["p1"], "con acceso completo, la foto que ya no está en el teléfono sale")
var e3 = e; e3.desvios["fab-paisajes"] = "u-viajes"
revisa(C.categoriaDe(fotos[0], en: e3) == "u-viajes", "lo juntado manda: una foto de Paisajes va a donde se juntó")
// Archivos
let ea = C.moverArchivos([("notas.pdf", "Documentos/2026-02-03 · notas.pdf"), ("pago.pdf", "Facturas/2025-01-05 · pago.pdf"), ("x.png", "Para revisar · eliminar/Capturas/x.png")], en: e)
revisa(ea.piezas["Documentos/2026-02-03 · notas.pdf"]?.en == ["fab-documentos"] && ea.piezas["Documentos/2026-02-03 · notas.pdf"]?.clase == .archivo, "un archivo en Documentos es pieza de Documentos")
revisa(ea.piezas["Facturas/2025-01-05 · pago.pdf"]?.en == ["fab-arc-facturas"] && ea.categorias.contains { $0.nombre == "Facturas" }, "uno en Facturas, de la categoría Facturas (nace la primera vez)")
revisa(ea.piezas["Para revisar · eliminar/Capturas/x.png"] == nil, "lo de «Para revisar» no es pieza")
revisa(C.fechaDeNombre("Facturas/2025-01-05 · pago.pdf") == dia(2025, 1, 5) && C.fechaDeNombre("pago.pdf") == nil, "la fecha sale del nombre claro")
let vuelta = C.moverArchivos([("Documentos/2026-02-03 · notas.pdf", "notas.pdf")], en: ea)
revisa(vuelta.piezas["notas.pdf"]?.en == ["fab-documentos"] && vuelta.piezas["Documentos/2026-02-03 · notas.pdf"] == nil, "al deshacer, la pieza vuelve a su ruta y sigue en su categoría")
let alb = C.albumes(ea)
revisa(alb.allSatisfy { a in a.ids.allSatisfy { ea.piezas[$0]?.clase != .archivo } } && alb.first { $0.id == "fab-paisajes" }?.ids == ["p1", "p2"], "los álbumes solo llevan fotos, de la más nueva a la más vieja")
let codigo = try! JSONEncoder().encode(ea)
revisa((try? JSONDecoder().decode(C.Estado.self, from: codigo)) == ea, "lo guardado vuelve igual")

// T3 · Cambiar a mano: una sola puerta (aplicar), con deshacer y los álbumes al día
func cambia(_ c: C.Cambio, _ en: C.Estado, _ id: String = "u-1") -> C.Resultado? { try? C.aplicar(c, a: en, nuevoId: id) }
func rechazo(_ c: C.Cambio, _ en: C.Estado) -> C.Rechazo? {
    do { _ = try C.aplicar(c, a: en, nuevoId: "u-x"); return nil } catch let r as C.Rechazo { return r } catch { return nil }
}
let mv = cambia(.mover(pieza: "p1", de: "fab-paisajes", a: "fab-personas"), e)!
revisa(mv.estado.piezas["p1"]?.en == ["fab-personas"] && mv.estado.piezas["p1"]?.quien == .tu, "mover la saca de la de antes y pone «Tú lo moviste»")
revisa(mv.aviso == "La moviste a «Personas y familia». Dice «Tú lo moviste» y Alma ya no la cambia.", "el aviso de mover")
revisa(mv.fotos == [.agregar(categoria: "fab-personas", ids: ["p1"]), .quitar(categoria: "fab-paisajes", ids: ["p1"])], "en Fotos: entra al álbum nuevo y sale del viejo (nunca se borra)")
let reordena = C.meter(fotos, en: mv.estado, todas: true)
revisa(reordena.piezas["p1"]?.en == ["fab-personas"], "al volver a ordenar, Alma no la regresa")
let des = C.deshacer(mv.paso, en: mv.estado)
revisa(des.estado == e, "deshacer deja todo como antes")
revisa(des.fotos == [.agregar(categoria: "fab-paisajes", ids: ["p1"]), .quitar(categoria: "fab-personas", ids: ["p1"])], "y sus álbumes también")
revisa(rechazo(.mover(pieza: "p1", de: "fab-paisajes", a: "fab-paisajes"), e) == .mismaCategoria && rechazo(.mover(pieza: "zz", de: "fab-paisajes", a: "fab-comida"), e) == .noExiste, "mover a la misma o una pieza que no está: no")
let nueva = cambia(.crearVacia(nombre: "  Ideas   de cocina "), e, "u-cocina")!
revisa(nueva.estado.categorias.last == C.Categoria(id: "u-cocina", nombre: "Ideas de cocina", deFabrica: false) && nueva.fotos.isEmpty, "crear una vacía (el nombre limpio, sin tocar Fotos)")
revisa(C.grupos(nueva.estado, C.Filtro(), hoy: hoy).contains { $0.id == "u-cocina" && $0.total == 0 }, "una vacía tuya sí se ve (para llenarla)")
revisa(rechazo(.crearVacia(nombre: "   "), e) == .nombreVacio && rechazo(.crearVacia(nombre: "paisajes"), e) == .nombreRepetido && rechazo(.crearVacia(nombre: String(repeating: "a", count: 41)), e) == .nombreLargo,
       "un nombre vacío, repetido (sin mirar mayúsculas ni acentos) o largo: no")
let ren = cambia(.renombrar(categoria: "fab-paisajes", nombre: "Viajes"), e)!
revisa(C.nombre("fab-paisajes", ren.estado) == "Viajes" && ren.fotos == [.renombrar(categoria: "fab-paisajes", nombre: "Viajes")], "renombrar cambia el nombre y el título de su álbum (el id no cambia)")
revisa(rechazo(.renombrar(categoria: "fab-paisajes", nombre: "Comida"), e) == .nombreRepetido && cambia(.renombrar(categoria: "fab-paisajes", nombre: "PAISAJES"), e) != nil, "renombrar a otra que ya existe: no; a sí misma con otras letras: sí")
revisa(C.deshacer(ren.paso, en: ren.estado).estado == e, "deshacer un renombre")
let jun = cambia(.juntar("fab-paisajes", en: "fab-personas"), e)!
revisa(C.grupos(jun.estado, C.Filtro(), hoy: hoy).first { $0.id == "fab-personas" }?.total == 3, "juntar suma bien (1 + 2)")
revisa(!C.visibles(jun.estado).contains { $0.id == "fab-paisajes" } && jun.estado.piezas.values.filter { $0.en.contains("fab-paisajes") }.isEmpty, "la que sobra queda vacía y no se muestra (su álbum se queda)")
revisa(C.categoriaDe(fotos[0], en: jun.estado) == "fab-personas", "lo nuevo que iría a la juntada va a la otra")
revisa(jun.fotos == [.agregar(categoria: "fab-personas", ids: ["p1", "p2"]), .quitar(categoria: "fab-paisajes", ids: ["p1", "p2"])], "en Fotos: las fotos pasan al álbum de la otra")
revisa(jun.aviso == "Juntaste «Paisajes» en «Personas y familia»: ahora son 3 piezas.", "el aviso de juntar")
revisa(C.deshacer(jun.paso, en: jun.estado).estado == e, "juntar y deshacer: vuelven a ser dos, como antes")
var conArchivo = ea
let mvA = cambia(.mover(pieza: "Documentos/2026-02-03 · notas.pdf", de: "fab-documentos", a: "fab-comida"), conArchivo)!
revisa(mvA.fotos.isEmpty && mvA.estado.piezas["Documentos/2026-02-03 · notas.pdf"]?.en == ["fab-comida"], "un archivo se mueve de categoría sin tocar Fotos")
conArchivo = mvA.estado
revisa(C.topeDeshacer == 20 && C.largoNombre == 40, "se pueden deshacer los últimos 20 cambios; nombres de hasta 40 letras")

// T4 · Buscar con palabras y crear una categoría con lo encontrado (P1 · A: siguen también en la suya)
let vistas: [String: O.Vista] = [
    "p1": O.Vista(tipo: .paisajes, etiquetas: [O.EtiquetaVision("beach", 0.9), O.EtiquetaVision("sky", 0.7)]),
    "p2": O.Vista(tipo: .paisajes, etiquetas: [O.EtiquetaVision("mountain", 0.8)]),
    "c1": O.Vista(tipo: .documentos, etiquetas: [O.EtiquetaVision("document", 0.9)], palabras: ["recibo", "luz", "energia", "total"]),
    "s1": O.Vista(tipo: .casa, etiquetas: [O.EtiquetaVision("kitchen", 0.8), O.EtiquetaVision("beach", 0.1)]),
]
revisa(C.buscar("Recibo de luz", en: e, vistas: vistas) == ["c1"], "«Recibo de luz» encuentra el documento con esas palabras y no la foto de playa")
revisa(C.buscar("recibo de agua", en: e, vistas: vistas).isEmpty, "cada palabra de la búsqueda tiene que estar")
revisa(C.buscar("cocina", en: e, vistas: vistas) == ["s1"], "«cocina» encuentra la etiqueta kitchen (venga de la categoría que venga)")
revisa(C.buscar("playa", en: e, vistas: vistas) == ["p1"] && C.buscar("playas", en: e, vistas: vistas) == ["p1"], "«playa» y «playas» encuentran la playa (una etiqueta con poca confianza no cuenta)")
revisa(C.buscar("energía", en: e, vistas: vistas) == ["c1"] && C.buscar("ENERGIA", en: e, vistas: vistas) == ["c1"] && C.buscar("Recibó", en: e, vistas: vistas) == ["c1"],
       "con y sin acentos (y mayúsculas) da lo mismo")
revisa(C.buscar("beach", en: e, vistas: vistas) == ["p1"], "si alguien escribe en inglés, la etiqueta tal cual")
revisa(C.buscar("paisajes", en: e, vistas: vistas) == ["p1", "p2"], "el nombre de la categoría también, de la más nueva a la más vieja")
revisa(C.buscar("de la", en: e, vistas: vistas).isEmpty && C.buscar("  ", en: e, vistas: vistas).isEmpty, "sin palabras que busquen, nada")
revisa(C.buscar("notas", en: ea, vistas: [:]) == ["Documentos/2026-02-03 · notas.pdf"], "un archivo se encuentra por su nombre")
revisa(C.textoEncontradas(0) == "Nada con esas palabras" && C.textoEncontradas(1) == "1 encontrada" && C.textoEncontradas(12) == "12 encontradas", "cuántas encontró")
let cc = cambia(.crearCon(nombre: " playa ", piezas: ["p1", "p1", "zz"]), e, "u-playa")!
revisa(cc.estado.categorias.last == C.Categoria(id: "u-playa", nombre: "Playa", deFabrica: false), "nace «Playa»: el nombre es la búsqueda, con mayúscula")
revisa(cc.estado.piezas["p1"]?.en == ["fab-paisajes", "u-playa"] && cc.estado.piezas["p1"]?.quien == .tu, "P1 · A: la pieza sigue también en su categoría de antes")
revisa(cc.aviso == "Creaste «Playa» con 1 pieza. Siguen también en su categoría de antes.", "el aviso de crear con lo encontrado")
revisa(cc.fotos == [.agregar(categoria: "u-playa", ids: ["p1"])], "en Fotos solo se agrega al álbum nuevo (no sale del viejo)")
revisa(C.meter(fotos, en: cc.estado, todas: true).piezas["p1"]?.en == ["fab-paisajes", "u-playa"], "al volver a ordenar, Alma no la saca de la nueva")
revisa(C.deshacer(cc.paso, en: cc.estado).estado == e, "deshacer crear con lo encontrado")
revisa(rechazo(.crearCon(nombre: "nada", piezas: ["zz"]), e) == .nadaEncontrado && rechazo(.crearCon(nombre: "comida", piezas: ["p1"]), e) == .nombreRepetido,
       "sin piezas o con un nombre que ya existe: no")

// T5 · Fotos de ejemplo, «Importar todas las coincidencias» y quitar (P1 · A, supuesto S7)
let cocina = cambia(.crearVacia(nombre: "Cocina de prueba"), e, "u-cocina")!.estado
let ej = cambia(.meterEjemplos(categoria: "u-cocina", piezas: [C.Pieza(id: "p1", clase: .foto, fecha: nil), C.Pieza(id: "n1", clase: .foto, fecha: dia(2023, 6, 1))]), cocina)!
revisa(ej.estado.piezas["p1"]?.en == ["fab-paisajes", "u-cocina"] && ej.estado.piezas["n1"]?.en == ["u-cocina"], "las fotos de ejemplo entran y siguen también en la suya")
revisa(ej.estado.piezas["p1"]?.fecha == dia(2026, 12, 1) && ej.estado.piezas["n1"]?.quien == .tu, "una pieza que ya estaba guarda su fecha; las de ejemplo son tuyas")
revisa(C.ejemplos(de: "u-cocina", ej.estado) == ["p1", "n1"], "los ejemplos, de la más nueva a la más vieja")
revisa(ej.aviso == "Metiste 2 fotos en «Cocina de prueba». Siguen también en su categoría de antes.", "el aviso de los ejemplos")
revisa(C.deshacer(ej.paso, en: ej.estado).estado == cocina, "deshacer los ejemplos (la pieza nueva sale)")
revisa(rechazo(.meterEjemplos(categoria: "u-cocina", piezas: [C.Pieza(id: "p1", clase: .foto, fecha: nil)]), ej.estado) == .mismaCategoria, "meter otra vez la misma: ya está ahí")
let traer = [C.Pieza(id: "p2", clase: .foto, fecha: dia(2024, 3, 16)), C.Pieza(id: "f1", clase: .foto, fecha: nil),
             C.Pieza(id: "x9", clase: .foto, fecha: dia(2022, 1, 1)), C.Pieza(id: "p1", clase: .foto, fecha: nil), C.Pieza(id: "x9", clase: .foto, fecha: nil)]
let imp = cambia(.importar(categoria: "u-cocina", piezas: traer), ej.estado)!
revisa(imp.estado.piezas["p2"]?.en == ["fab-paisajes", "u-cocina"] && imp.estado.piezas["p2"]?.quien == .importada, "P1 · A: la importada sigue también en su categoría de antes")
revisa(imp.estado.piezas["x9"]?.en == ["u-cocina"] && imp.estado.traidas["u-cocina"] == ["p2", "f1", "x9"], "una que no estaba entra solo aquí; lo traído se anota una vez")
revisa(imp.estado.piezas["p1"]?.quien == .tu, "lo que ya estaba (un ejemplo) no se repite ni cambia")
revisa(C.quienEn(imp.estado.piezas["p2"]!, "u-cocina", imp.estado) == .importada && C.quienEn(imp.estado.piezas["p2"]!, "fab-paisajes", imp.estado) == .alma,
       "«Alma la trajo» solo donde la trajo; en la suya sigue «Alma lo agrupó»")
revisa(C.textoPieza(imp.estado.piezas["p2"]!, en: nil, quien: .importada) == "Alma la trajo. Sigue en Fotos, en tu teléfono.", "la tarjeta dice «Alma la trajo»")
revisa(imp.fotos == [.agregar(categoria: "u-cocina", ids: ["f1", "p2", "x9"])], "en Fotos solo se agrega al álbum de la categoría")
revisa(imp.aviso == "Alma trajo 3 piezas a «Cocina de prueba». Siguen también en su categoría de antes. Quita las que no van.", "el aviso de importar")
revisa(C.meter(fotos, en: imp.estado, todas: false).piezas["p2"]?.en == ["fab-paisajes", "u-cocina"], "al volver a ordenar, lo traído se queda")
revisa(C.deshacer(imp.paso, en: imp.estado).estado == ej.estado, "deshacer la importación: todo como antes (la que no estaba sale)")
let q1 = cambia(.quitarTraidas(categoria: "u-cocina", piezas: ["p2"]), imp.estado)!
revisa(q1.estado.piezas["p2"]?.en == ["fab-paisajes"] && q1.estado.piezas["p2"]?.quien == .alma, "quitar la saca solo de aquí y en la suya vuelve a ser de Alma")
revisa(q1.estado.noVan["u-cocina"] == ["p2"] && q1.fotos == [.quitar(categoria: "u-cocina", ids: ["p2"])], "queda «no va» y en Fotos sale del álbum (la foto no se toca)")
revisa(q1.aviso == "La quitaste de «Cocina de prueba». Alma no la vuelve a traer.", "el aviso de quitar una")
revisa(rechazo(.importar(categoria: "u-cocina", piezas: traer), q1.estado) == .nadaNuevo, "lo quitado nunca vuelve (y lo ya traído no se repite)")
let otra = cambia(.importar(categoria: "u-cocina", piezas: traer + [C.Pieza(id: "z1", clase: .foto, fecha: nil)]), q1.estado)!
revisa(otra.estado.traidas["u-cocina"] == ["f1", "x9", "z1"] && otra.estado.piezas["p2"]?.en == ["fab-paisajes"], "importar otra vez solo trae lo nuevo")
let qt = cambia(.quitarTraidas(categoria: "u-cocina", piezas: C.traidas(de: "u-cocina", q1.estado)), q1.estado)!
revisa(qt.estado.traidas["u-cocina"] == nil && qt.estado.noVan["u-cocina"] == ["p2", "f1", "x9"], "quitar todas las que trajo")
revisa(qt.estado.piezas["x9"]?.en == [] && qt.estado.piezas["x9"]?.quien == .alma, "la que solo estaba aquí queda sin categoría y de Alma (al ordenar entra a la suya): nada se borra")
revisa(qt.aviso == "Quitaste 2 de «Cocina de prueba». Alma no las vuelve a traer.", "el aviso de quitar todas")
revisa(C.deshacer(qt.paso, en: qt.estado).estado == q1.estado, "deshacer quitar")
revisa(rechazo(.quitarTraidas(categoria: "u-cocina", piezas: ["p1"]), imp.estado) == .noExiste, "solo se quita lo que Alma trajo")
revisa(cambia(.mover(pieza: "p2", de: "u-cocina", a: "fab-comida"), imp.estado)!.estado.traidas["u-cocina"] == ["f1", "x9"], "moverla a mano la saca de lo traído")
revisa(cambia(.juntar("u-cocina", en: "fab-casa"), imp.estado)!.estado.traidas["fab-casa"] == ["p2", "f1", "x9"], "juntar lleva lo traído a la otra")
let viejoJSON = "{\"categorias\":[],\"piezas\":{},\"desvios\":{},\"albumes\":{}}"
let leidoViejo = try? JSONDecoder().decode(C.Estado.self, from: viejoJSON.data(using: .utf8)!)
revisa(leidoViejo != nil && leidoViejo!.traidas.isEmpty && leidoViejo!.noVan.isEmpty, "lo guardado antes de T5 se sigue leyendo")
let codImp = try! JSONEncoder().encode(qt.estado)
revisa((try? JSONDecoder().decode(C.Estado.self, from: codImp)) == qt.estado, "lo traído y lo que no va se guardan y vuelven igual")

// Ordenar por categorías que guías con la voz (Hub specs/2026-12-17-ordenar-por-carpetas, T1): Propuesta · Tuya, Dividir
// (por años y en N), juntar, deshacer y Mi orden. Nada se borra: las fotos siguen siendo las mismas.
let fam = [foto("a1", dia(2024, 2, 1), .personas), foto("a2", dia(2025, 7, 9), .personas), foto("a3", dia(2025, 8, 1), .personas),
           foto("a4", nil, .personas), foto("b1", dia(2026, 1, 3), .comida)]
let ef = C.meter(fam, en: C.Estado(), todas: true)
let tj0 = C.tarjetas(ef)
revisa(tj0.map { $0.id } == ["fab-comida", "fab-personas"] && tj0.allSatisfy { !$0.tuya && C.chip($0) == "Propuesta" }, "al ordenar, cada categoría es una tarjeta «Propuesta»")
revisa(C.textoTarjeta(tj0[1]) == "4 fotos · feb 2024 – ago 2025", "la tarjeta dice cuántas fotos y de qué fecha a qué fecha")
let rn = cambia(.renombrar(categoria: "fab-comida", nombre: "Restaurantes"), ef)!
revisa(C.tarjetas(rn.estado).first { $0.id == "fab-comida" }.map { $0.tuya && C.chip($0) == "Tuya" } == true, "renombrar la hace «Tuya»")
let dv = cambia(.dividirPorAnios(categoria: "fab-personas"), ef)!
revisa(dv.estado.piezas["a1"]?.en == ["fab-personas·2024"] && dv.estado.piezas["a2"]?.en == ["fab-personas·2025"] && dv.estado.piezas["a4"]?.en == ["fab-personas·sin-fecha"],
       "dividir por años: cada foto a su año; la que no tiene fecha, a «Sin fecha» dentro de su categoría (Juan, 18-dic-2026)")
revisa(C.hijas("fab-personas", dv.estado).map { $0.nombre } == ["2025", "2024", "Sin fecha"], "las subcategorías de años, de la más nueva a la más vieja, y «Sin fecha» al final")
revisa(C.nombreCompleto("fab-personas·2024", dv.estado) == "Personas y familia › 2024", "su álbum se llama «Personas y familia › 2024»")
revisa(dv.aviso == "Dividiste «Personas y familia» por años: 2024 y 2025. Las fotos nuevas caen solas en su año. Las que no tienen fecha están en «Sin fecha».", "el aviso de dividir por años")
revisa(dv.estado.piezas.count == ef.piezas.count, "dividir no borra ninguna foto")
let tdv = C.tarjetas(dv.estado).first { $0.id == "fab-personas" }!
revisa(tdv.total == 4 && tdv.arriba == 0 && tdv.hijas.map { $0.total } == [2, 1, 1] && tdv.tuya, "la tarjeta cuenta sus fotos y las de sus subcategorías")
revisa(C.textoArriba(tdv) == nil, "ninguna queda suelta arriba: las sin fecha viven en «Sin fecha»")
let nueva27 = C.meter(fam + [foto("a9", dia(2027, 1, 2), .personas)], en: dv.estado, todas: true)
revisa(nueva27.piezas["a9"]?.en == ["fab-personas·2027"] && C.hijas("fab-personas", nueva27).first?.nombre == "2027", "una foto nueva de 2027 cae sola en 2027 (la subcategoría nace)")
revisa(C.albumes(nueva27).contains { $0.nombre == "Personas y familia › 2027" && $0.ids == ["a9"] }, "y su álbum en Fotos")
// Álbumes de verdad en Fotos (Juan, 18-dic-2026: «no estamos creando nuevas carpetas ni nuevos álbumes»): anidados como en la app
let a27 = C.albumes(nueva27).first { $0.id == "fab-personas·2027" }
revisa(a27?.hoja == "2027" && a27?.ruta == [C.CarpetaFotos(id: "fab-personas", nombre: "Personas y familia")], "el álbum del año va dentro de la carpeta de su categoría: Personas y familia › 2027")
revisa(C.albumes(nueva27).filter { $0.ruta.isEmpty }.allSatisfy { C.hijas($0.id, nueva27).isEmpty }, "una categoría sin subcategorías es un álbum suelto dentro de «Alma · Categorías»")
let lug = C.lugaresFotos(nueva27)
revisa(lug["fab-personas"]?.esCarpeta == true && lug["fab-personas·2027"]?.esCarpeta == false, "la categoría dividida es carpeta; su año, álbum")
let cu = C.cuentaAlbumes(nueva27)
revisa(cu.carpetas >= 1 && cu.albumes == C.albumes(nueva27).count && cu.fotos == Set(C.albumes(nueva27).flatMap { $0.ids }).count, "antes de crear: cuántos álbumes, carpetas y fotos distintas")
revisa(C.textoCrear(nueva27).hasPrefix("Crear ") && C.textoCrear(nueva27).contains(" fotos") , "el texto de Crear álbumes")
// Mover varias de una carpeta a otra, con un solo Deshacer
let anio27 = "fab-personas·2027"
let mvv = cambia(.moverVarias(piezas: ["a9"], de: anio27, a: "fab-paisajes"), nueva27)!
revisa(mvv.estado.piezas["a9"]?.en == ["fab-paisajes"] && mvv.estado.piezas["a9"]?.quien == .tu, "mover varias las saca de la carpeta y las pone en la otra («Tú lo moviste»)")
revisa(mvv.fotos.contains(.agregar(categoria: "fab-paisajes", ids: ["a9"])) && mvv.fotos.contains(.quitar(categoria: anio27, ids: ["a9"])), "en Fotos: entran al álbum nuevo y salen del viejo (nunca se borran)")
revisa(rechazo(.moverVarias(piezas: ["a9"], de: anio27, a: anio27), nueva27) == .mismaCategoria, "a la misma carpeta: no")
revisa(rechazo(.moverVarias(piezas: ["no-existe"], de: anio27, a: "fab-paisajes"), nueva27) == .noExiste, "sin fotos que mover: no")
revisa(dv.fotos.contains(.agregar(categoria: "fab-personas·2024", ids: ["a1"])) && dv.fotos.contains(.quitar(categoria: "fab-personas", ids: ["a1", "a2", "a3", "a4"])),
       "en Fotos: entran a los álbumes de su año y salen del de arriba (nunca se borran)")
revisa(C.deshacer(dv.paso, en: dv.estado).estado == ef, "deshacer la división: todo como antes")
revisa(rechazo(.dividirPorAnios(categoria: "fab-personas"), dv.estado) == .yaDividida, "dividir otra vez la misma: no")
revisa(rechazo(.dividirPorAnios(categoria: "fab-capturas"), ef) == .nadaQueDividir, "sin fotos con fecha no hay años que hacer")
let ren2 = cambia(.renombrar(categoria: "fab-personas", nombre: "Familia"), dv.estado)!
revisa(ren2.fotos.contains(.renombrar(categoria: "fab-personas·2024", nombre: "Familia › 2024")), "renombrar la de arriba renombra los álbumes de sus subcategorías")
let dn = cambia(.dividirEn(categoria: "fab-comida", nombres: ["grow", "Epi", " Casa ", "epi"]), ef, "u-sp")!
revisa(C.hijas("fab-comida", dn.estado).map { $0.nombre } == ["Grow", "Epi", "Casa"] && C.hijas("fab-comida", dn.estado).allSatisfy { $0.padre == "fab-comida" && C.esTuya($0) },
       "dividir en N: nacen con esos nombres (con mayúscula y sin repetir)")
revisa(dn.estado.piezas["b1"]?.en == ["fab-comida"] && dn.fotos.isEmpty, "nacen vacías: las fotos se quedan arriba hasta moverlas (S3)")
revisa(C.textoArriba(C.tarjetas(dn.estado).first { $0.id == "fab-comida" }!) == "1 sin repartir", "la tarjeta dice cuántas faltan por repartir")
revisa(dn.aviso == "Así quedó: Grow, Epi y Casa. ¿Quieres cambiar algún nombre?", "al dividir con sus nombres, Alma pregunta si quiere cambiar alguno (Juan, 18-dic-2026)")
revisa(rechazo(.dividirEn(categoria: "fab-comida", nombres: ["Solo"]), ef) == .pocasPartes, "dividir en una sola: no")
revisa(rechazo(.dividirEn(categoria: "fab-comida", nombres: (1...13).map { "P\($0)" }), ef) == .muchasPartes, "más de 12 partes: no")
let dvn = cambia(.dividirEn(categoria: "fab-personas", nombres: ["Boda", "Viajes"]), dv.estado)
revisa(dvn.map { C.hijas("fab-personas", $0.estado).map { $0.nombre } == ["Boda", "Viajes"] && $0.estado.piezas["a1"]?.en == ["fab-personas"] } == true,
       "si pide otra división, la de años se quita y queda la que pidió (las fotos vuelven arriba)")
revisa(rechazo(.dividirEn(categoria: "fab-comida", nombres: ["A", "B"]), dn.estado) == .yaDividida, "una dividida con nombres no se divide otra vez")
revisa(cambia(.crearVacia(nombre: "Grow"), dn.estado) != nil, "una subcategoría puede llamarse como otra de arriba")
revisa(C.deshacer(dn.paso, en: dn.estado).estado == ef, "deshacer dividir en N")
let jv = cambia(.juntar("fab-comida", en: "fab-personas"), dv.estado)!
revisa(jv.estado.piezas["b1"]?.en == ["fab-personas·2026"], "juntar en una dividida por años: cada foto va a su año")
revisa(rechazo(.juntar("fab-personas", en: "fab-personas·2024"), dv.estado) == .mismaCategoria, "juntar una categoría en su propia subcategoría: no")
let mo = C.miOrden(dn.estado)
revisa(mo.first { $0.nombre == "Comida" }.map { $0.regla == "nombres" && !$0.propuesta && $0.sub.map { $0.nombre } == ["Grow", "Epi", "Casa"] } == true,
       "Mi orden: nombres, reglas y subcategorías")
revisa(mo.first { $0.nombre == "Capturas" }?.propuesta == true, "lo que nadie tocó sigue como propuesta de Alma")
let moJSON = String(data: try! JSONEncoder().encode(mo), encoding: .utf8)!
revisa(!moJSON.contains("b1") && !moJSON.contains("a1") && !moJSON.contains("fab-"), "Mi orden no lleva ids de fotos ni de categorías: solo nombres y reglas")
let viejaCat = "{\"categorias\":[{\"id\":\"fab-comida\",\"nombre\":\"Comida\",\"deFabrica\":true}],\"piezas\":{}}"
let leidaCat = try? JSONDecoder().decode(C.Estado.self, from: viejaCat.data(using: .utf8)!)
revisa(leidaCat?.categorias.first.map { $0.padre == nil && $0.reparto == nil && !C.esTuya($0) } == true, "lo guardado antes de las subcategorías se sigue leyendo")
let codDv = try! JSONEncoder().encode(dv.estado)
revisa((try? JSONDecoder().decode(C.Estado.self, from: codDv)) == dv.estado, "las subcategorías se guardan y vuelven igual")

// Juan, 18-dic-2026: por defecto categoría › año (las sin fecha en «Sin fecha»), salvo que pida otra cosa; «divide en 3» sin
// nombres: Alma reparte y pone los nombres; con nombres, esos tal cual; al terminar pregunta; y se recorre como carpetas.
let ed0 = C.porDefecto(C.meter(fam, en: C.Estado(), todas: true))
revisa(ed0.categorias.first { $0.id == "fab-personas" }?.reparto == .anios && ed0.categorias.first { $0.id == "fab-comida" }?.reparto == .anios,
       "por defecto: primero la categoría y dentro, por años")
revisa(C.hijas("fab-personas", ed0).map { $0.nombre } == ["2025", "2024", "Sin fecha"] && ed0.piezas["a4"]?.en == ["fab-personas·sin-fecha"],
       "por defecto: categoría › año, y las sin fecha en «Sin fecha» dentro de su categoría")
revisa(C.hijas("fab-personas", ed0).allSatisfy { !C.esTuya($0) } && C.tarjetas(ed0).allSatisfy { C.chip($0) == "Propuesta" },
       "la división de fábrica sigue siendo Propuesta")
revisa(ed0.categorias.first { $0.id == "fab-capturas" }?.reparto == nil, "una categoría sin fotos no se divide")
revisa(C.porDefecto(C.meter(fam, en: ed0, todas: true)) == ed0, "ordenar otra vez no cambia nada")
let conMia = cambia(.crearVacia(nombre: "Mía"), ed0, "u-mia")!.estado
revisa(C.porDefecto(conMia).categorias.first { $0.id == "u-mia" }?.reparto == nil, "las categorías del usuario no se dividen solas")
let sd = cambia(.sinDividir(categoria: "fab-personas"), ed0)!
revisa(sd.estado.piezas["a1"]?.en == ["fab-personas"] && sd.estado.piezas["a4"]?.en == ["fab-personas"] && C.hijas("fab-personas", sd.estado).isEmpty,
       "«no la dividas por años»: sus fotos quedan juntas")
revisa(sd.aviso == "Listo: «Personas y familia» ya no se divide por años. Sus fotos quedaron juntas.", "el aviso de no dividir")
revisa(C.porDefecto(C.meter(fam, en: sd.estado, todas: true)).piezas["a1"]?.en == ["fab-personas"], "y la división por años no vuelve sola al ordenar")
revisa(C.deshacer(sd.paso, en: sd.estado).estado == ed0, "deshacer «no dividir»")
revisa(rechazo(.sinDividir(categoria: "fab-personas"), sd.estado) == .yaSinDividir, "no dividir una que no está dividida: lo dice")
let pm = cambia(.dividirPorMeses(categoria: "fab-personas"), ed0)!
revisa(pm.estado.piezas["a2"]?.en == ["fab-personas·2025-07"] && C.hijas("fab-personas", pm.estado).map { $0.nombre } == ["Ago 2025", "Jul 2025", "Feb 2024", "Sin fecha"],
       "«divide por meses» cambia la división interna de fábrica")
revisa(pm.aviso == "Dividiste «Personas y familia» por meses: 3 meses. Las fotos nuevas caen solas en su mes. Las que no tienen fecha están en «Sin fecha».",
       "el aviso de dividir por meses")
revisa(!pm.estado.categorias.contains { $0.id == "fab-personas·2024" }, "las subcategorías de años salen al cambiar a meses")
revisa(C.meter(fam + [foto("a7", dia(2025, 7, 20), .personas)], en: pm.estado, todas: true).piezas["a7"]?.en == ["fab-personas·2025-07"], "una foto nueva cae en su mes")
revisa(rechazo(.dividirPorAnios(categoria: "fab-personas"), ed0) == .yaDividida, "dividir por años la que ya está por años: no")

// «divide en N» sin nombres: Alma decide
let sola = cambia(.dividirSola(categoria: "fab-personas", partes: 2), ed0, "u-s")!
revisa(C.hijas("fab-personas", sola.estado).map { $0.nombre } == ["2024", "2025", "Sin fecha"], "Alma divide sola con su criterio y pone los nombres")
revisa(sola.estado.piezas["a1"]?.en == ["u-s-1"] && sola.estado.piezas["a3"]?.en == ["u-s-2"] && sola.estado.piezas["a4"]?.en == ["fab-personas·sin-fecha"],
       "cada foto a su parte; las sin fecha siguen en «Sin fecha»")
revisa(sola.aviso == "Así quedó: 2024 y 2025. ¿Quieres cambiar algún nombre?", "y al terminar pregunta si quiere cambiar algún nombre")
revisa(C.hijas("fab-personas", sola.estado).filter { $0.id.hasPrefix("u-s-") }.allSatisfy { !C.esTuya($0) }, "lo que Alma armó sale como Propuesta")
revisa(C.meter(fam + [foto("a8", dia(2025, 12, 1), .personas)], en: sola.estado, todas: true).piezas["a8"]?.en == ["u-s-2"], "una foto nueva cae en la parte de su fecha")
revisa(C.meter(fam, en: sola.estado, todas: true).piezas["a1"]?.en == ["u-s-1"], "ordenar otra vez no deshace lo que Alma dividió")
revisa(C.deshacer(sola.paso, en: sola.estado).estado == ed0, "deshacer «divide en 2»")
revisa(rechazo(.dividirSola(categoria: "fab-personas", partes: 5), ed0) == .pocosMomentos(3), "más partes que días con fotos: lo dice")
revisa(rechazo(.dividirSola(categoria: "fab-personas", partes: 1), ed0) == .pocasPartes, "en una sola parte: no")
let ren3 = cambia(.renombrar(categoria: "u-s-2", nombre: "Viajes"), sola.estado)!
revisa(C.esTuya(ren3.estado.categorias.first { $0.id == "u-s-2" }!) && ren3.fotos.contains(.renombrar(categoria: "u-s-2", nombre: "Personas y familia › Viajes")),
       "cambiar el nombre después: pasa a Tuya y su álbum también")
var viajes: [String: Date] = [:]
for d in 1 ... 5 { viajes["m\(d)"] = dia(2024, 3, d) }
for d in 10 ... 12 { viajes["j\(d)"] = dia(2024, 7, d) }
for d in 20 ... 24 { viajes["d\(d)"] = dia(2024, 12, d) }
let tv = C.repartoSolo(viajes, partes: 3)
revisa(tv?.map { $0.nombre } == ["Mar 2024", "Jul 2024", "Dic 2024"] && tv?.map { $0.ids.count } == [5, 3, 5], "corta en los saltos largos: los momentos de la vida")
var parejo: [String: Date] = [:]
for d in 1 ... 9 { parejo["q\(d)"] = dia(2024, 3, d) }
let tp = C.repartoSolo(parejo, partes: 3)
revisa(tp?.map { $0.nombre } == ["1 – 3 mar 2024", "4 – 6 mar 2024", "7 – 9 mar 2024"], "sin saltos claros, partes parejas; si los meses se repiten, los días")
revisa(C.repartoSolo(parejo, partes: 10) == nil, "nunca corta un día por la mitad")
revisa(C.nombreTramo(dia(2023, 11, 2), dia(2024, 2, 9), dias: false) == "Nov 2023 – feb 2024" && C.nombreTramo(dia(2019, 1, 2), dia(2021, 12, 9), dias: false) == "2019 – 2021",
       "los nombres de los tramos")

// Mover y recorrer como carpetas
let mueve1 = cambia(.moverA(categoria: "u-sp-1", dentroDe: nil), dn.estado)!
revisa(mueve1.estado.categorias.first { $0.id == "u-sp-1" }?.padre == nil && mueve1.fotos.contains(.renombrar(categoria: "u-sp-1", nombre: "Grow")),
       "mover al primer nivel (y su álbum se renombra)")
revisa(mueve1.aviso == "«Grow» quedó en el primer nivel. Su álbum en Fotos también.", "el aviso de mover al primer nivel")
let mueve2 = cambia(.moverA(categoria: "u-sp-2", dentroDe: "u-sp-1"), mueve1.estado)!
revisa(C.nombreCompleto("u-sp-2", mueve2.estado) == "Grow › Epi" && mueve2.aviso == "Moviste «Epi» a «Grow». Su álbum en Fotos también.", "mover dentro de otra")
let mueve3 = cambia(.moverA(categoria: "u-sp-3", dentroDe: nil), mueve2.estado)!
revisa(mueve3.estado.categorias.first { $0.id == "fab-comida" }?.reparto == nil, "si se queda sin subcategorías, se puede volver a dividir")
revisa(rechazo(.moverA(categoria: "u-sp-1", dentroDe: "u-sp-2"), mueve2.estado) == .dentroDeSiMisma, "dentro de una suya: no")
revisa(rechazo(.moverA(categoria: "u-sp-1", dentroDe: "fab-personas"), C.porDefecto(mueve1.estado)) == .noCabe, "dentro de una que se reparte por años: no")
revisa(rechazo(.moverA(categoria: "u-sp-2", dentroDe: "fab-comida"), dn.estado) == .mismaCategoria, "a donde ya está: ya está ahí")
revisa(C.deshacer(mueve2.paso, en: mueve2.estado).estado == mueve1.estado, "deshacer mover")
revisa(!C.destinosMover("u-sp-1", mueve2.estado).contains { $0.id == "u-sp-1" || $0.id == "u-sp-2" }, "a dónde mover: nunca ella ni una suya")
let ar = C.arbol(sola.estado)
let iP = ar.firstIndex { $0.id == "fab-personas" }!
revisa(ar[iP].nivel == 0 && ar[iP + 1 ... iP + 3].map { "\($0.categoria.nombre)/\($0.nivel)" } == ["2024/1", "2025/1", "Sin fecha/1"], "el árbol: la categoría y debajo sus subcategorías")
revisa(C.textoRama(ar[iP]) == "4 fotos · feb 2024 – ago 2025" && C.textoRama(ar[iP + 1]) == "1 foto · feb 2024" && C.textoRama(ar[iP + 3]) == "1 foto",
       "cada carpeta dice cuántas fotos y de cuándo, sin mostrarlas")
revisa(!ar.contains { $0.id == "fab-capturas" }, "las de fábrica vacías no salen en el árbol")
let viejoCat2 = "{\"categorias\":[{\"id\":\"fab-personas\",\"nombre\":\"Personas y familia\",\"deFabrica\":true,\"reparto\":\"anios\"}],\"piezas\":{}}"
revisa((try? JSONDecoder().decode(C.Estado.self, from: viejoCat2.data(using: .utf8)!))?.categorias.first?.sinAnios == nil, "lo guardado antes se sigue leyendo")
let codSola = try! JSONEncoder().encode(sola.estado)
revisa((try? JSONDecoder().decode(C.Estado.self, from: codSola)) == sola.estado, "los tramos de Alma se guardan y vuelven igual")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
