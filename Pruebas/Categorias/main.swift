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

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
