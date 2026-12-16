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

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
