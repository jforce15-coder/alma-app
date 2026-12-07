// Pruebas de la lógica pura de la Macro del Navegador de Alma (Alma/MacroReglas.swift). Corren solas, sin iOS:
//   swiftc Alma/MacroReglas.swift Pruebas/Macro/main.swift -o /tmp/macro && /tmp/macro
// Las corre el robot en cada PR (testflight.yml, «Probar la Macro del navegador»). Los datos son inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias M = MacroReglas
let hoy = (anio: 2026, mes: 12)

// Qué páginas se abren
do {
    let enlaces = [
        "https://www.sitio.example/order-details?orderId=1000000001&origin=myOrders",
        "https://www.sitio.example/ayuda",
        "https://www.sitio.example/order-details?orderId=1000000002&origin=myOrders",
        "https://www.sitio.example/order-details?orderId=1000000001&origin=otro",
        "https://otro.example/order-details?orderId=1000000003",
        "javascript:alert(1)//order-details",
    ]
    let u = M.elegir(enlaces, filtro: "order-details", sitio: "sitio.example")
    revisa(u.count == 2, "solo las páginas con el filtro, del mismo sitio y sin repetir el pedido")
    revisa(u.first?.contains("1000000001") == true && u.last?.contains("1000000002") == true, "en el orden de la página")
    revisa(M.elegir(enlaces, filtro: "", sitio: "sitio.example").isEmpty, "sin filtro no se abre nada")
    revisa(M.elegir(enlaces, filtro: "Order-Details", sitio: "m.sitio.example").count == 2, "el filtro no distingue mayúsculas y «m.» es el mismo sitio")
    revisa(M.elegir(enlaces, filtro: "order-details", sitio: "sitio.example", tope: 1).count == 1, "respeta el tope de páginas")
    revisa(M.idPagina("https://www.sitio.example/order-details?orderId=1000000001&origin=myOrders") == "1000000001", "el número del pedido sale de la dirección")
    revisa(M.idPagina("https://www.sitio.example/pedidos/123456789/detalle") == "123456789", "o de la ruta")
    revisa(M.idPagina("https://www.sitio.example/ayuda") == "", "sin número, vacío")
    revisa(M.toques("Dirección de entrega, Ver detalle") == ["Dirección de entrega", "Ver detalle"], "los toques van separados por coma")
    revisa(M.toques("a,b,c,d,e").count == 3 && M.toques("  ").isEmpty, "como mucho tres toques por página")
}

// Ritmo
do {
    revisa(M.pausaEntre(azar: 0) == 5 && M.pausaEntre(azar: 1) == 11 && M.pausaEntre(azar: 9) == 11, "entre páginas, de 5 a 11 segundos")
    revisa(M.pausaToque(azar: 0) >= 0.8 && M.pausaToque(azar: 1) <= 1.8, "antes de cada toque, de 0,8 a 1,8 segundos")
    revisa(M.falta(1, toques: 1) == "menos de 2 min" && M.falta(100, toques: 1) == "unos 25 min", "lo que falta se dice en minutos")
}

// Lo que se saca de cada página
do {
    revisa(M.numero("Total Q 1,234.50") == "1234.50", "Q 1,234.50")
    revisa(M.numero("Q83.8") == "83.80", "Q83.8")
    revisa(M.numero("GTQ 216,30") == "216.30", "coma decimal")
    revisa(M.numero("3 productos") == nil && M.numero("porque 3") == nil, "sin moneda no es un monto")
    let pagina = """
    Pedido #1000000001
    Entregado el 3 de noviembre de 2026
    Supermercado Prueba
    2 x Jabón Q 30.00
    Subtotal
    Q 60.00
    Envío Q 8.90
    Total
    Q 68.90
    Dirección de entrega
    Edificio Prueba Depto. 101
    Zona 0, Ciudad
    Método de pago
    """
    let h = M.hallazgo(url: "https://www.sitio.example/order-details?orderId=1000000001", texto: pagina, hoy: hoy)
    revisa(h.monto == "68.90", "el total, no el subtotal ni el envío (queda \(h.monto))")
    revisa(h.fecha == "2026-11-03", "la fecha con el mes en letras (queda \(h.fecha))")
    revisa(h.direccion == "Edificio Prueba Depto. 101, Zona 0, Ciudad", "la dirección son los renglones que siguen a su título (queda \(h.direccion))")
    revisa(h.id == "1000000001" && h.nota.isEmpty, "completo: sin nota")
    revisa(M.monto("Total: Q 99.00\nTotal ahorrado Q 5.00\nTotal a pagar Q 94.00") == "94.00", "con varios totales, el último")
    revisa(M.fecha("Pedido del 05/10/2026 a las 10:00", hoy: hoy) == "2026-10-05", "día/mes/año")
    revisa(M.fecha("2026-10-31T10:00", hoy: hoy) == "2026-10-31", "año-mes-día")
    revisa(M.fecha("31 oct", hoy: hoy) == "2026-10-31", "sin año: este año si el mes ya pasó")
    revisa(M.fecha("15 dic", hoy: (anio: 2027, mes: 1)) == "2026-12-15", "sin año y con el mes por venir: el año pasado")
    revisa(M.fecha("2 marcas de jabón", hoy: hoy) == "", "«2 marcas» no es una fecha")
    revisa(M.direccion("Dirección: Edificio Prueba 202") == "Edificio Prueba 202", "la dirección en el mismo renglón")
    revisa(M.direccion("Sin nada de eso") == "", "sin dirección, vacío")
    let vacio = M.hallazgo(url: "https://www.sitio.example/x", texto: "Inicia sesión", hoy: hoy)
    revisa(vacio.nota.contains("la fecha") && vacio.nota.contains("el monto") && vacio.nota.contains("la dirección"), "lo que falta queda en la nota")
    revisa(M.hallazgo(url: "u", texto: String(repeating: "a", count: 9000), hoy: hoy).texto.count == M.textoMaximo, "el texto guardado se recorta")
}

// Lo que Juan enseña (el botón Macro)
do {
    let c = M.campos("fecha: Entregado el; monto: Total a pagar; dirección: Dirección de entrega; mal; : vacío")
    revisa(c.count == 3 && c[0] == M.Campo(nombre: "fecha", etiqueta: "Entregado el") && c[2].etiqueta == "Dirección de entrega", "los datos que enseñó, con el texto que los anuncia")
    revisa(M.campos("").isEmpty, "sin datos enseñados, ninguno")
    let pagina = "Pedido\nEntregado el 7 de noviembre de 2026\nTotal Q 10.00\nTotal a pagar: Q 94.50\nDirección de entrega\nEdificio Prueba Depto. 303\nZona 0"
    revisa(M.valor(pagina, etiqueta: "Total a pagar") == "Q 94.50", "el dato en el mismo renglón de su etiqueta")
    revisa(M.valor(pagina, etiqueta: "direccion de entrega") == "Edificio Prueba Depto. 303, Zona 0", "o en los renglones que siguen, sin importar acentos")
    revisa(M.valor(pagina, etiqueta: "No está") == "", "si la etiqueta no está, vacío")
    let h = M.hallazgo(url: "https://www.sitio.example/order-details?orderId=9", texto: pagina, hoy: hoy, datos: c)
    revisa(h.monto == "94.50" && h.fecha == "2026-11-07" && h.direccion.hasPrefix("Edificio Prueba Depto. 303"), "lo enseñado manda: el total a pagar, no el primer total (queda \(h.monto))")
    revisa(h.datos["dirección"]?.contains("303") == true && h.nota.isEmpty, "y queda guardado con su nombre")
    revisa(M.paso(texto: "Ver detalle", enlace: "https://www.sitio.example/o?orderId=9") == "tocó «Ver detalle» (abre https://www.sitio.example/o?orderId=9)", "cada toque de Juan se le cuenta a Alma")
    revisa(M.paso(texto: " ", enlace: "") == "tocó algo sin texto", "aunque no tenga texto")
    revisa(M.fichaEnsenar.contains("NO toques") && M.fichaEnsenar.contains("accion: empezar"), "mientras Juan enseña, Alma mira y al final empieza")
}

// Si el recorrido no empieza, Alma no insiste sola
revisa(M.noPude("No encontré enlaces.", intentos: 1) == "No encontré enlaces.", "la primera vez, solo el motivo")
revisa(M.noPude("No encontré enlaces.", intentos: 2).hasPrefix("NO LO INTENTES OTRA VEZ") && M.noPude("No encontré enlaces.", intentos: 3).contains("No encontré enlaces."), "a la segunda, que pare y se lo diga a Juan, con el motivo")
revisa(M.fichaEnsenar.contains("no insistas"), "y la ficha de enseñar se lo advierte")

// Las macros guardadas: se enseñan una vez y se repiten
do {
    var plan = M.Plan(); plan.nombre = "Pedidos del mes"; plan.filtro = "order-details"; plan.toques = ["Dirección de entrega"]
    plan.urls = ["a", "b"]; plan.datos = M.campos("monto: Total a pagar"); plan.cuidados = "Solo insumos"
    let r = M.receta(plan, lista: "https://www.sitio.example/mis-pedidos", sitio: "www.sitio.example")
    revisa(r.nombre == "Pedidos del mes" && r.sitio == "sitio.example" && r.filtro == "order-details" && r.toques == plan.toques && r.datos == plan.datos && r.cuidados == "Solo insumos", "la receta guarda lo enseñado, no las páginas")
    var sin = plan; sin.nombre = " "
    revisa(M.receta(sin, lista: "", sitio: "m.sitio.example").nombre == "Recorrido de sitio.example", "sin nombre, lleva el del sitio")
    var todas = M.guardar(r, en: [])
    var otra = r; otra.nombre = "Facturas"
    todas = M.guardar(otra, en: todas)
    var nueva = r; nueva.nombre = "PEDIDOS del més"; nueva.cuidados = "Otro"
    todas = M.guardar(nueva, en: todas)
    revisa(todas.count == 2 && todas[0].cuidados == "Otro" && todas[1].nombre == "Facturas", "la del mismo nombre reemplaza a la anterior y la más nueva va primero")
    var vacia = r; vacia.filtro = ""
    revisa(M.guardar(vacia, en: todas).count == 2, "una sin enlaces no se guarda")
    revisa(M.buscar("facturas", en: todas)?.nombre == "Facturas" && M.buscar("pedidos", en: todas)?.cuidados == "Otro", "se busca por nombre o por un pedazo")
    revisa(M.buscar("e", en: todas) == nil && M.buscar("", en: todas) == nil && M.buscar("viajes", en: todas) == nil, "si calzan varias o ninguna, no adivina")
    var muchas: [M.Receta] = []
    for i in 0..<40 { var x = r; x.nombre = "M \(i)"; muchas = M.guardar(x, en: muchas) }
    revisa(muchas.count == M.recetasMaximo && muchas[0].nombre == "M 39", "con tope: se quedan las más nuevas")
}

// Lo que se entrega y lo que Alma dice
do {
    var plan = M.Plan(); plan.nombre = "Prueba"; plan.urls = ["a", "b"]; plan.cuidados = "Solo insumos"
    var h = M.Hallazgo(url: "https://www.sitio.example/order-details?orderId=7", id: "7", fecha: "2026-11-03", monto: "68.90", direccion: "Edificio Prueba 101", texto: "t", nota: "")
    h.datos = ["tienda": "Prueba"]
    let a = M.archivo(plan, [h], cuando: "2026-12-07T00:00:00Z")
    let o = (try? JSONSerialization.jsonObject(with: Data(a.utf8))) as? [String: Any]
    let p = (o?["pedidos"] as? [[String: String]])?.first
    revisa(o?["macro"] as? String == "recorrido" && p?["orderId"] == "7" && p?["orderUrl"]?.contains("orderId=7") == true && p?["direccion"] == "Edificio Prueba 101", "el archivo lleva cada pedido con su enlace")
    revisa(o?["cuidados"] as? String == "Solo insumos" && p?["dato tienda"] == "Prueba", "y lo que Juan enseñó: sus cuidados y sus datos")
    revisa(M.resumen(plan, hechas: 1, incompletas: 0, estado: .corriendo).contains("1 de 2"), "Alma dice por dónde va")
    revisa(M.resumen(plan, hechas: 2, incompletas: 1, estado: .terminada).contains("1 con algún dato"), "y cuántas quedaron por revisar")
    revisa(M.resumen(plan, hechas: 1, incompletas: 0, estado: .teToca).contains("te toca a ti"), "y cuando espera a Juan")
}

// Lo que Juan enseñó con el botón
do {
    let lista = "https://www.sitio.example/orders"
    revisa(M.filtroDe(["https://www.sitio.example/order-details?orderId=1000000001&origin=myOrders"], lista: lista) == "/order-details?orderId=", "Listo saca el pedazo de dirección de los pedidos que Juan abrió")
    revisa(M.filtroDe(["https://www.sitio.example/pedidos/123456789/detalle", "https://www.sitio.example/pedidos/987654321/detalle"], lista: lista) == "/pedidos/", "con varios, lo que comparten")
    revisa(M.filtroDe([], lista: lista) == "", "sin pedidos abiertos no hay filtro")
    revisa(M.filtroDe([lista, lista + "/"], lista: lista) == "", "la lista sola no cuenta")
    revisa(M.filtroDe(["https://www.sitio.example/ayuda"], lista: lista) == "", "una página sin número no cuenta")
    revisa(M.toquesDe(["Ver detalle", "Ver detalle", "Volver", "", "Dirección de entrega", "Ayuda", "Otro"]) == ["Ver detalle", "Dirección de entrega", "Ayuda"], "lo que tocó dentro, sin repetir ni «volver», como mucho 3")
    revisa(M.cancelado("Pedido cancelado\nTotal Q 50.00"), "«Pedido cancelado» es cancelado")
    revisa(!M.cancelado("Cancelar pedido\nEntregado"), "el botón «Cancelar pedido» no cuenta")
    revisa(M.cancelado("Estado\nCancelado"), "«Cancelado» solo en su renglón también")
    let h = M.hallazgo(url: "https://www.sitio.example/order-details?orderId=9", texto: "Pedido cancelado\n3 nov 2026\nTotal Q 50.00", hoy: hoy)
    revisa(h.datos["estado"] == "cancelado" && h.nota.lowercased().contains("cancelado"), "una página cancelada queda marcada")
    var plan = M.Plan(); plan.urls = ["a"]
    let o = (try? JSONSerialization.jsonObject(with: Data(M.archivo(plan, [h], cuando: "x").utf8))) as? [String: Any]
    revisa((o?["pedidos"] as? [[String: String]])?.first?["cancelado"] == "sí", "y el archivo lo dice para que Mi la deje fuera")
    revisa(M.nombrePorDefecto(sitio: "www.pedidosya.com.gt", hoy: (2026, 12)) == "Pedidos de noviembre", "sin nombre: «Pedidos de» el mes anterior")
    revisa(M.nombrePorDefecto(sitio: "www.pedidosya.com.gt", hoy: (2027, 1)) == "Pedidos de diciembre", "en enero, diciembre")
    revisa(M.nombrePorDefecto(sitio: "sitio.example", hoy: hoy) == "", "en otro sitio, vacío")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
