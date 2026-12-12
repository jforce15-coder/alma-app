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
    let ht = M.hallazgoTarjeta(url: "https://www.pedidosya.com.gt/order-details?orderId=9", texto: "Pedido cancelado\n3 nov 2026\nTotal Q 50.00", tarjeta: "Cancelado 3 de nov Q 50.00", numero: 1, abrio: true, hoy: hoy)
    revisa(ht.datos["estado"] == "cancelado" && ht.nota.lowercased().contains("cancelado"), "por tarjetas, el cancelado también queda marcado")
    revisa(M.paraHoja([ht]).isEmpty, "un pedido cancelado no va a la hoja de gastos")
}

// Listas sin enlaces: el recorrido por tarjetas (PedidosYa «Mis pedidos», 7-dic-2026). Datos inventados.
do {
    var plan = M.Plan(); plan.tarjeta = "de nov"; plan.cuantas = 12; plan.lista = "https://www.sitio.example/my-orders"
    revisa(M.total(plan) == 12 && M.resumen(plan, hechas: 3, incompletas: 0, estado: .corriendo).contains("3 de 12"), "por tarjetas, el total es el de las tarjetas contadas")
    var enlaces = M.Plan(); enlaces.urls = ["a", "b"]
    revisa(M.total(enlaces) == 2, "por enlaces, el total sigue siendo el de los enlaces")
    // 7-dic-2026: «No quiero que me dé texto, quiero que las escriba en la hoja». Datos inventados.
    let ped = M.Hallazgo(url: "https://www.pedidosya.com.gt/order-details?orderId=1000000001&origin=myOrders", id: "1000000001", fecha: "2026-11-03", monto: "99.50", direccion: "Calle 1 2-03 Depto. 12", texto: "TODO EL TEXTO", nota: "")
    let otra = M.Hallazgo(url: "https://www.sitio.example/pagina?orderId=5", id: "5", fecha: "2026-11-03", monto: "1.00", direccion: "", texto: "", nota: "")
    let enLista = M.Hallazgo(url: "https://www.pedidosya.com.gt/my-orders", id: "", fecha: "", monto: "", direccion: "", texto: "", nota: "no abrió")
    let aHoja = M.paraHoja([ped, otra, enLista])
    revisa(aHoja.count == 1 && aHoja[0]["orderId"] == "1000000001" && aHoja[0]["monto"] == "99.50" && aHoja[0]["direccion"] == "Calle 1 2-03 Depto. 12" && aHoja[0]["texto"] == nil && aHoja[0].count == 5 && M.paraHoja([otra, enLista]).isEmpty, "a la hoja van solo los pedidos de PedidosYa, sin el texto de la página")
    revisa(M.esPedido("https://www.pedidosya.com.gt/order-details?orderId=1") && !M.esPedido("http://www.pedidosya.com.gt/order-details?orderId=1") && !M.esPedido("https://www.pedidosya.com.gt/my-orders") && !M.esPedido("https://www.sitio.example/pedidosya?orderId=1") && !M.esPedido("https://pedidosya.falso.example/x?orderId=1"), "un pedido es una página https de PedidosYa con su número")
    revisa(M.fraseHoja(ok: true, frase: "En la hoja: 6 pedidos nuevos.", error: nil, sinRed: false) == "En la hoja: 6 pedidos nuevos." && M.fraseHoja(ok: false, frase: nil, error: nil, sinRed: true).contains("sin red") && M.fraseHoja(ok: false, frase: nil, error: "session", sinRed: false).contains("sesión") && M.fraseHoja(ok: false, frase: nil, error: "La hoja está ocupada.", sinRed: false).contains("ocupada"), "la franja dice cómo quedó la hoja o por qué no se pudo")
    // 7-dic-2026: contó 6 tarjetas al empezar y paró ahí, aunque la lista cargaba muchas más al bajar.
    var corto = M.Plan(); corto.tarjeta = ""; corto.cuantas = 6; corto.topeTarjetas = M.maximo
    revisa(M.sigue(corto, hechas: 6) && M.sigue(corto, hechas: 40) && !M.sigue(corto, hechas: M.maximo), "por tarjetas no para en las contadas al empezar: sigue hasta el tope")
    var viejo = M.Plan(); viejo.tarjeta = ""; viejo.cuantas = 6
    revisa(M.sigue(viejo, hechas: 5) && !M.sigue(viejo, hechas: 6), "un recorrido guardado sin tope termina en las contadas")
    revisa(M.sigue(enlaces, hechas: 1) && !M.sigue(enlaces, hechas: 2), "por enlaces termina en el último enlace")
    revisa(M.cuantasVistas(hay: 26, hechas: 6, tope: M.maximo) == 26 && M.cuantasVistas(hay: 900, hechas: 6, tope: M.maximo) == M.maximo && M.cuantasVistas(hay: 3, hechas: 6, tope: 150) == 6, "el total crece con la lista, sin pasar del tope ni bajar de lo hecho")
    // «Solo hizo 16 y esos no son ni la mitad» (7-dic-2026): la lista quita lo de arriba; se baja mientras se mueva, se repasa UNA vez desde arriba y luego fin.
    let tf1 = M.trasFalta(movio: true, quieta: 3, repasada: false, bajadas: 10)
    revisa(tf1.0 == .bajar && tf1.quieta == 0 && !tf1.repasada, "mientras la página se mueva, sigue bajando")
    let tf2 = M.trasFalta(movio: false, quieta: 0, repasada: false, bajadas: 10)
    revisa(tf2.0 == .bajar && tf2.quieta == 1 && !tf2.repasada && M.trasFalta(movio: false, quieta: M.esperasQuieta - 2, repasada: false, bajadas: 10).0 == .bajar, "quieta, espera unas vueltas (algo puede estar cargando)")
    let tf3 = M.trasFalta(movio: false, quieta: M.esperasQuieta - 1, repasada: false, bajadas: 10)
    revisa(tf3.0 == .desdeArriba && tf3.quieta == 0 && tf3.repasada, "quieta del todo: repasa UNA vez desde arriba (la página pudo saltarse tarjetas)")
    revisa(M.trasFalta(movio: false, quieta: M.esperasQuieta - 1, repasada: true, bajadas: 10).0 == .terminar && M.trasFalta(movio: true, quieta: 0, repasada: false, bajadas: M.maxBajadas).0 == .terminar, "ya repasada y sin nuevas, o demasiadas bajadas: termina")
    // «Terminó 2026 y empezó a buscar en 2025» (8-dic-2026): pasado el bloque del filtro, no se baja más.
    let tc1 = M.trasFalta(movio: true, quieta: 2, repasada: false, bajadas: 10, corte: true)
    revisa(tc1.0 == .desdeArriba && tc1.repasada && tc1.quieta == 0, "al pasar el bloque del mes no baja más: repasa UNA vez desde arriba")
    revisa(M.trasFalta(movio: true, quieta: 0, repasada: true, bajadas: 10, corte: true).0 == .terminar, "repasada y de nuevo en el corte: termina (no sigue al año anterior)")
    // Lista simulada del más nuevo al más viejo: dic, nov (este año), oct, sep, nov (año anterior). Sin el corte llegaba al otro noviembre.
    let lista = (1...3).map { "\($0) de dic" } + (1...6).map { "\($0) de nov" } + (1...4).map { "\($0) de oct" } + (1...4).map { "\($0) de sep" } + (1...6).map { "\($0) de nov" }
    var hechasL: [Int] = [], q = 0, rep = false, i = 0, fin = false, vueltasL = 0
    while vueltasL < 500 {
        vueltasL += 1
        if i < lista.count, lista[i].hasSuffix("de nov"), !hechasL.contains(i) { hechasL.append(i); q = 0; rep = false; continue }
        // tocar_nueva: sin nuevas a la vista; corte si arriba ya hubo de noviembre y aquí vienen al menos dos que no
        let corte = hechasL.contains { $0 < i } && i + 2 < lista.count && !lista[i].hasSuffix("de nov") && !lista[i + 1].hasSuffix("de nov")
        let paso = M.trasFalta(movio: i < lista.count - 1, quieta: q, repasada: rep, bajadas: vueltasL, corte: corte)
        q = paso.quieta; rep = paso.repasada
        if paso.0 == .terminar { fin = true; break }
        if paso.0 == .desdeArriba { i = 0 } else { i = min(i + 1, lista.count - 1) }
    }
    revisa(fin && hechasL == Array(3..<9), "recorre solo el noviembre más reciente (6 tarjetas) y termina antes del noviembre del año anterior")
    revisa(M.anioExplicito("Entregado 30 de nov de 2025 Tienda Q 80.10") == 2025 && M.anioExplicito("nov. 2024") == 2024 && M.anioExplicito("30/11/2025") == 2025 && M.anioExplicito("2025-11-30") == 2025, "lee el año junto a una fecha")
    revisa(M.anioExplicito("Entregado 30 de nov Tienda Q 2025.50 pedido 120254") == nil, "un monto o un número de pedido no es un año")
    revisa(M.anioRecorrido(filtro: "de nov", primera: nil, hoy: 2026) == nil && M.anioRecorrido(filtro: "de nov", primera: "entregado 30 de nov tienda", hoy: 2026) == 2026, "atado al año de hoy cuando la tarjeta no lo dice (y nada antes de la primera)")
    revisa(M.anioRecorrido(filtro: "de nov", primera: "entregado 30 de nov de 2025", hoy: 2026) == 2025 && M.anioRecorrido(filtro: "nov 2024", primera: "30 de nov de 2025", hoy: 2026) == 2024, "o al año de la primera tarjeta, y el del filtro manda")
    var conClaves = M.Plan(); conClaves.tarjeta = "de nov"; conClaves.claves = ["entregado 30 de nov tienda a"]
    let guardado = try! JSONDecoder().decode(M.Plan.self, from: JSONEncoder().encode(conClaves))
    revisa(guardado.claves == conClaves.claves, "las tarjetas ya tocadas se guardan con el recorrido (sobrevive a una pausa)")
    revisa(M.mismaPagina("https://www.sitio.example/my-orders/", "https://www.sitio.example/my-orders#x") && !M.mismaPagina("https://www.sitio.example/order-details?orderId=1", "https://www.sitio.example/my-orders") && !M.mismaPagina("", ""), "sabe si sigue en la lista o entró a un pedido")
    revisa(M.filtroTarjetas(" Todas ") == "" && M.filtroTarjetas("*") == "" && M.filtroTarjetas(" de nov ") == "de nov", "«todas» o «*» es sin filtro")
    let tarjeta = "Entregado lun 30 de nov Tienda de Prueba - Z10 Q 99.50 Ahorraste Q 5 Opinar Repetir"
    let pagina = """
    Ayuda
    Entregado
    lun 30 de nov
    ·
    02:15 pm
    Tienda de Prueba - Z10 20 Avenida
    Tu pedido
    Paño De Prueba 1 Unidad
    Q 40.00
    1x
    Tu pago
    Productos
    Q 94.50
    Envío gratis
    Q 0
    Tarifa de servicio
    Q 5
    Total
    Q 99.50
    Medios de pago
    Tarjeta de prueba **** 0000
    Q 99.50
    Detalles sobre la entrega
    Tipo de entrega
    Delivery
    Dirección
    Edificio Prueba Depto. 5F
    """
    let h = M.hallazgoTarjeta(url: "https://www.sitio.example/order-details?orderId=2000000001&origin=myOrders", texto: pagina, tarjeta: tarjeta, numero: 1, abrio: true, hoy: hoy)
    revisa(h.id == "2000000001" && h.fecha == "2026-11-30" && h.monto == "99.50" && h.direccion.contains("Edificio Prueba Depto. 5F") && h.nota.isEmpty, "de la página del pedido salen fecha, total y dirección: \(h.fecha) · \(h.monto) · \(h.direccion)")
    let sinFecha = M.hallazgoTarjeta(url: "https://www.sitio.example/order-details?orderId=2", texto: "Total\nQ 10.00\nDirección\nEdificio Prueba 2", tarjeta: tarjeta, numero: 2, abrio: true, hoy: hoy)
    revisa(sinFecha.fecha == "2026-11-30" && sinFecha.nota.isEmpty, "si la página no trae la fecha, vale la de la tarjeta")
    let cerrada = M.hallazgoTarjeta(url: "https://www.sitio.example/my-orders", texto: pagina, tarjeta: tarjeta, numero: 3, abrio: false, hoy: hoy)
    revisa(cerrada.id == "tarjeta 3" && cerrada.fecha == "2026-11-30" && cerrada.monto == "99.50" && cerrada.direccion.isEmpty && cerrada.nota.contains("no abrió"), "si al tocarla no abrió, queda lo de la lista y se dice")
    let app = M.hallazgoTarjeta(url: "https://www.sitio.example/my-orders", texto: "", tarjeta: tarjeta, numero: 4, abrio: false, hoy: hoy, motivo: "quiso abrir su app")
    revisa(app.nota == "quiso abrir su app", "y si fue por otra cosa (su app, un aviso), lleva ese motivo")
    let r = M.receta(plan, lista: "https://www.sitio.example/my-orders", sitio: "www.sitio.example")
    revisa(r.tarjeta == "de nov" && M.guardar(r, en: []).count == 1, "una macro de tarjetas se guarda aunque no tenga filtro de enlaces")
    let vieja = try? JSONDecoder().decode(M.Receta.self, from: Data(#"{"nombre":"Vieja","sitio":"sitio.example","lista":"","filtro":"order-details","toques":[],"datos":[],"cuidados":""}"#.utf8))
    revisa(vieja?.tarjeta == nil && vieja?.filtro == "order-details", "las macros guardadas antes se siguen leyendo")
}

// Guía de pasos: un formulario que Juan enseñó (Hub #1444)
do {
    let g = M.guia(nombre: " Transferencia del banco ", pasos: ["toqué «Transferir»", " ", "toqué «Terceros»"], lista: "https://banco.example/inicio", sitio: "www.banco.example")
    revisa(g?.nombre == "Transferencia del banco" && g?.pasos?.count == 2 && g?.sitio == "banco.example" && g?.esGuia == true, "la guía guarda los pasos de Juan con su nombre")
    revisa(g.map { M.guardar($0, en: []).count } == 1, "una guía se guarda aunque no tenga lista ni tarjetas")
    revisa(M.guia(nombre: "", pasos: ["a"], lista: "", sitio: "") == nil && M.guia(nombre: "X", pasos: [], lista: "", sitio: "") == nil, "sin nombre o sin pasos no hay guía")
    let vieja = try? JSONDecoder().decode(M.Receta.self, from: Data(#"{"nombre":"Vieja","sitio":"s","lista":"","filtro":"order-details","toques":[],"datos":[],"cuidados":""}"#.utf8))
    revisa(vieja?.esGuia == false, "una macro de antes no es guía")
}

// Mejora continua (Hub specs/2026-12-08-mejora-continua, T2): al Hub va solo la forma de la Macro guardada
do {
    let pasos = ["tocó «Transferir»", "tocó «Terceros»", "tocó «Cuenta 1234567890»", "tocó «Ana Prueba ana@correo.example»", "tocó «Monto Q 1,250.00»",
                 "tocó «Continuar» (abre https://www.banco.example/transferir/paso2?token=zzz&cuenta=9876543210)", "tocó «Revisar»", "tocó «Atrás»", "tocó «Revisar»"]
    let g = M.guia(nombre: "Transferencia de prueba", pasos: pasos, lista: "https://www.banco.example/inicio?sesion=abc123#arriba", sitio: "www.banco.example")!
    let f = M.paraHub(g, leccion: [])
    revisa(f.tipo == "guia" && f.pasos.count == 9 && f.sitio == "banco.example" && f.nombre == "Transferencia de prueba", "la guía va con sus 9 pasos, su sitio y su nombre")
    revisa(f.lista == "/inicio", "la lista va como su ruta: sin el sitio, la consulta ni el fragmento (\(f.lista))")
    revisa(f.pasos[5] == "tocó «Continuar» (abre /transferir/paso2)", "los enlaces de la lección quedan como su ruta: \(f.pasos[5])")
    let json = String(data: try! JSONEncoder().encode(f), encoding: .utf8) ?? ""
    for prohibido in ["1234567890", "9876543210", "1,250", "ana@correo", "Ana Prueba", "token=", "sesion=", "abc123", "arriba"] {
        revisa(!json.contains(prohibido), "no sale «\(prohibido)» (números largos, montos, correos, nombres y consultas)")
    }
    revisa(M.limpio("Pedido 12 · Q83.80 · GTQ 216,30 · 5555 1234 · x@y.example", 120) == "Pedido 12 · (monto) · (monto) · # · (correo)", "limpio quita montos, teléfonos y correos y deja los números cortos")
    revisa(M.limpio("tocó «María José Prueba» y «Ver detalle»", 120, nombres: true) == "tocó «(nombre)» y «Ver detalle»", "en lo que Juan tocó, dos palabras con mayúscula seguidas son un nombre")
    var plan = M.Plan(); plan.nombre = "Pedidos de noviembre"; plan.filtro = "order-details"; plan.toques = ["Dirección de entrega"]
    plan.datos = [M.Campo(nombre: "monto", etiqueta: "Total")]; plan.cuidados = "No toques Repetir pedido; el total de Q 99.50 es de ejemplo"
    let r = M.receta(plan, lista: "https://www.tienda.example/my-orders?page=2", sitio: "www.tienda.example")
    let fr = M.paraHub(r, leccion: ["tocó «Pedido 1» (abre https://www.tienda.example/order-details?orderId=2000000001)"])
    revisa(fr.tipo == "recorrido" && fr.filtro == "order-details" && fr.toques == ["Dirección de entrega"] && fr.lista == "/my-orders", "el recorrido va con su filtro, sus toques y la ruta de su lista")
    revisa(fr.pasos == ["tocó «Pedido 1» (abre /order-details)"] && fr.cuidados.contains("(monto)") && !fr.cuidados.contains("99.50"), "la lección sin el número del pedido y los cuidados sin montos")
    let campos = Mirror(reflecting: fr).children.compactMap { $0.label }
    revisa(campos == ["nombre", "sitio", "tipo", "lista", "filtro", "tarjeta", "toques", "datos", "cuidados", "pasos"], "la forma no tiene lugar para urls, hallazgos ni lo escrito")
}

// Mejora continua (T3): cada corrida deja su recibo, solo conteos
do {
    var plan = M.Plan(); plan.nombre = "Pedidos de noviembre"; plan.toques = ["Dirección de entrega"]
    plan.urls = (1...24).map { "https://www.tienda.example/order-details?orderId=20000000\($0 + 10)" }
    let buenos = (1...24).map { M.Hallazgo(url: plan.urls[$0 - 1], id: "20000000\($0 + 10)", fecha: "2026-11-03", monto: "99.50", direccion: "Calle Prueba 1", texto: "TEXTO DE LA PÁGINA") }
    let ini = Date(timeIntervalSince1970: 1_000_000), fin = ini.addingTimeInterval(600)
    let r = M.reciboCorrida(plan, buenos, sitio: M.sitioDe(plan), inicio: ini, fin: fin, esperoJuan: 0, como: .termino)
    revisa(r.paginas == 24 && r.total == 24 && r.completas == 24 && r.incompletas == 0 && r.noAbrio == 0 && r.ms == 600_000 && r.fin == "terminó" && r.pasos == 2,
           "el recibo cuenta 24 de 24, 0 incompletas, 10 min y terminó")
    revisa(r.sitio == "tienda.example" && r.nombre == "Pedidos de noviembre" && r.modo == "enlaces" && r.version == "original", "lleva el nombre y el sitio de la Macro para encontrarla")
    let json = String(data: try! JSONEncoder().encode(r), encoding: .utf8) ?? ""
    revisa(!json.contains("http") && !json.contains("99.50") && !json.contains("Calle") && !json.contains("TEXTO") && !json.contains("2000000011"), "el recibo no lleva enlaces, montos, direcciones ni textos")
    var mixtos = Array(buenos.prefix(3)); mixtos[1].nota = "No encontré el monto; revisa el enlace."
    mixtos.append(M.hallazgoTarjeta(url: "https://www.tienda.example/my-orders", texto: "", tarjeta: "Pedido · 30 de nov", numero: 4, abrio: false, hoy: hoy))
    var pt = M.Plan(); pt.nombre = "Tarjetas"; pt.tarjeta = "de nov"; pt.cuantas = 10; pt.lista = "https://m.tienda.example/my-orders"
    let rp = M.reciboCorrida(pt, mixtos, sitio: M.sitioDe(pt), inicio: ini, fin: ini, esperoJuan: 2, como: .paro)
    revisa(rp.paginas == 4 && rp.total == 10 && rp.completas == 2 && rp.incompletas == 1 && rp.noAbrio == 1 && rp.esperoJuan == 2 && rp.fin == "paró" && rp.modo == "tarjetas" && rp.sitio == "tienda.example",
           "una corrida parada cuenta completas, incompletas, las que no abrieron y las esperas")
    revisa(M.reciboCorrida(pt, [], sitio: "tienda.example", inicio: fin, fin: ini, esperoJuan: -1, como: .termino).fin == "falló", "sin ninguna página leída, la corrida falló (y nada sale negativo)")
}

// Mejora continua (T5): la directa reemplaza a la original solo con «Funcionó» y una corrida igual o mejor (R-04)
do {
    var orig = M.Receta(nombre: "Pedidos de diciembre", sitio: "tienda.example", lista: "https://www.tienda.example/my-orders?page=2", filtro: "order-details",
                        toques: ["Ver detalle", "Dirección de entrega"], datos: [M.Campo(nombre: "monto", etiqueta: "Total")], cuidados: "No toques Repetir pedido")
    var f = M.paraHub(orig, leccion: ["abrió la lista", "tocó «Ver detalle»", "tocó «Dirección de entrega»"])
    f.toques = ["Dirección de entrega"]; f.pasos = ["abrió la lista", "tocó «Dirección de entrega»"]
    let d = M.directa(orig, f)
    revisa(d?.toques == ["Dirección de entrega"] && d?.lista == orig.lista && d?.filtro == "order-details" && d?.datos == orig.datos && d?.cuidados == orig.cuidados && d?.candidata == nil,
           "la directa es la original sin el toque que sobraba: misma lista, filtro, datos y cuidados")
    var mas = f; mas.toques = ["Dirección de entrega", "Pagar"]
    var otro = f; otro.sitio = "otro.example"
    var sinDato = f; sinDato.datos = []
    revisa(M.directa(orig, mas) == nil && M.directa(orig, otro) == nil && M.directa(orig, sinDato) == nil, "nunca agrega un toque, cambia de sitio ni deja de leer un dato: no hay directa")
    var tj = orig; tj.tarjeta = "de dic"
    var aEnlaces = M.paraHub(tj, leccion: []); aEnlaces.tarjeta = nil
    var otraTarjeta = aEnlaces; otraTarjeta.tarjeta = "Comprar otra vez"
    revisa(M.directa(tj, aEnlaces)?.tarjeta == nil && M.directa(tj, otraTarjeta) == nil, "de tarjetas puede pasar a enlaces (con su filtro), nunca a otra tarjeta")
    var otraLista = f; otraLista.lista = "/orders"
    revisa(M.directa(orig, otraLista)?.lista == "https://www.tienda.example/orders", "otra lista va en el mismo sitio, sin la consulta")

    orig.candidata = f
    let bien = M.CorridaCorta(completas: 20, total: 20, pasos: 3, fin: "terminó")
    func dec(_ decision: String = "aplicar", prueba: String = "funciono", o: M.CorridaCorta? = M.CorridaCorta(completas: 20, total: 20, pasos: 3, fin: "terminó"),
             x: M.CorridaCorta? = M.CorridaCorta(completas: 20, total: 20, pasos: 2, fin: "terminó")) -> M.Decision {
        M.Decision(id: "pedidos de diciembre·tienda.example", nombre: "Pedidos de diciembre", sitio: "tienda.example", decision: decision, motivo: "", ts: 1,
                   forma: f, prueba: prueba, original: o, directa: x)
    }
    revisa(M.reemplaza(orig, dec())?.toques == ["Dirección de entrega"], "con «Funcionó» y una corrida igual o mejor, reemplaza")
    revisa(M.reemplaza(orig, dec(prueba: "fallo")) == nil && M.reemplaza(orig, dec(prueba: "")) == nil, "sin «Funcionó» no reemplaza")
    revisa(M.reemplaza(orig, dec(x: nil)) == nil && M.reemplaza(orig, dec(o: nil)) == nil, "sin la corrida de las dos versiones no reemplaza")
    revisa(M.reemplaza(orig, dec(x: M.CorridaCorta(completas: 19, total: 20, pasos: 2, fin: "terminó"))) == nil, "con menos completas que la original no reemplaza")
    revisa(M.reemplaza(orig, dec(x: M.CorridaCorta(completas: 20, total: 20, pasos: 4, fin: "terminó"))) == nil
           && M.reemplaza(orig, dec(x: M.CorridaCorta(completas: 20, total: 20, pasos: 2, fin: "falló"))) == nil, "con más pasos o una corrida que falló no reemplaza")
    revisa(M.reemplaza(orig, dec(x: M.CorridaCorta(completas: 20, total: 20, pasos: 3, fin: "terminó"))) != nil, "igual también vale: no salió peor")
    revisa(M.reemplaza(M.sinCandidata(orig), dec()) == nil && M.reemplaza(orig, dec("descartar")) == nil, "sin su directa a prueba, o sin la decisión «aplicar», no reemplaza")
    let guia = M.guia(nombre: "Transferencia de prueba", pasos: ["tocó «Menú»", "tocó «Atrás»", "tocó «Menú»", "tocó «Transferir»"], lista: "", sitio: "banco.example")!
    var gf = M.paraHub(guia, leccion: []); gf.pasos = ["tocó «Menú»", "tocó «Transferir»"]
    var gc = guia; gc.candidata = gf
    func gdec(_ decision: String = "aplicar", prueba: String = "funciono") -> M.Decision {
        M.Decision(nombre: guia.nombre, sitio: "banco.example", decision: decision, forma: gf, prueba: prueba, original: nil, directa: nil)
    }
    revisa(M.directa(guia, gf)?.pasos == ["tocó «Menú»", "tocó «Transferir»"] && M.reemplaza(gc, gdec())?.pasos == ["tocó «Menú»", "tocó «Transferir»"],
           "Guía de pasos + «Funcionó»: su directa reemplaza a la original sin corrida (no corre sola; Juan, 8-dic-2026)")
    revisa(M.reemplaza(gc, gdec(prueba: "")) == nil && M.reemplaza(guia, gdec()) == nil, "una guía sin «Funcionó», o sin su directa a prueba, no se reemplaza")
    let gNo = M.mejoras([gc], respaldos: [], M.Mejoras(ok: true, candidatas: [], decisiones: [gdec("descartar", prueba: "fallo")]), ahora: Date(timeIntervalSince1970: 2_000_000_000))
    revisa(gNo.recetas == [guia] && gNo.respaldos.isEmpty, "Guía de pasos + «No»: descartada, la original sigue")
    let gAp = M.mejoras([gc], respaldos: [], M.Mejoras(ok: true, candidatas: [], decisiones: [gdec()]), ahora: Date(timeIntervalSince1970: 2_000_000_000))
    revisa(gAp.recetas.first?.pasos == ["tocó «Menú»", "tocó «Transferir»"] && gAp.recetas.first?.esGuia == true && gAp.respaldos.first?.original == guia
           && M.deshacer(guia.id, recetas: gAp.recetas, respaldos: gAp.respaldos, ahora: Date(timeIntervalSince1970: 2_000_000_000 + 29 * 86400))?.recetas == [guia],
           "la guía aplicada sigue siendo guía (no corre sola) y su original queda 30 días para Deshacer, igual que las Macros")
    revisa(M.reemplaza(orig, M.Decision(nombre: orig.nombre, sitio: "tienda.example", decision: "aplicar", forma: f, prueba: "funciono", original: nil, directa: nil)) == nil,
           "Macro que corre sola + «Funcionó» sin corrida: no reemplaza (su regla no cambia)")

    // Lo que llega del Hub al abrir el navegador
    let ahora = Date(timeIntervalSince1970: 2_000_000_000)
    let base = M.sinCandidata(orig)
    let llega = M.mejoras([base], respaldos: [], M.Mejoras(ok: true, candidatas: [M.Candidata(nombre: "Pedidos de diciembre", sitio: "tienda.example", forma: f)], decisiones: []), ahora: ahora)
    revisa(llega.recetas.first?.candidata == f && llega.recetas.first?.toques == orig.toques && llega.respaldos.isEmpty, "la directa a prueba llega como candidata y la original sigue igual")
    revisa(M.guardar(base, en: llega.recetas).first?.candidata == f, "repetir y volver a guardar la misma Macro no borra su directa a prueba")
    let ap = M.mejoras(llega.recetas, respaldos: [], M.Mejoras(ok: true, candidatas: [], decisiones: [dec()]), ahora: ahora)
    revisa(ap.recetas.first?.toques == ["Dirección de entrega"] && ap.recetas.first?.candidata == nil && ap.respaldos.count == 1 && ap.respaldos[0].original == base
           && ap.respaldos[0].hasta == ahora.addingTimeInterval(30 * 86400), "al aplicar, la directa toma su lugar y la original queda aparte 30 días")
    let otraVez = M.mejoras(ap.recetas, respaldos: ap.respaldos, M.Mejoras(ok: true, candidatas: [], decisiones: [dec()]), ahora: ahora.addingTimeInterval(60))
    revisa(otraVez.recetas == ap.recetas && otraVez.respaldos == ap.respaldos, "la misma decisión otra vez no cambia nada (ni pisa la original guardada)")
    let no = M.mejoras(llega.recetas, respaldos: [], M.Mejoras(ok: true, candidatas: [], decisiones: [dec("descartar", prueba: "fallo")]), ahora: ahora)
    revisa(no.recetas == [base] && no.respaldos.isEmpty, "con «No», la directa se descarta y la original sigue")
    let sinFun = M.mejoras(llega.recetas, respaldos: [], M.Mejoras(ok: true, candidatas: [M.Candidata(nombre: "Pedidos de diciembre", sitio: "tienda.example", forma: f)],
                                                                   decisiones: [dec(prueba: "a medias")]), ahora: ahora)
    revisa(sinFun.recetas.first?.toques == orig.toques && sinFun.recetas.first?.candidata == f, "una decisión «aplicar» sin «Funcionó» no reemplaza: sigue a prueba")

    // Deshacer en 30 días
    let des = M.deshacer(base.id, recetas: ap.recetas, respaldos: ap.respaldos, ahora: ahora.addingTimeInterval(29 * 86400))
    revisa(des?.recetas == [base] && des?.respaldos.isEmpty == true && des?.hubId == "pedidos de diciembre·tienda.example", "Deshacer antes de 30 días vuelve a la original")
    revisa(M.deshacer(base.id, recetas: ap.recetas, respaldos: ap.respaldos, ahora: ahora.addingTimeInterval(31 * 86400)) == nil
           && M.vigentes(ap.respaldos, ahora: ahora.addingTimeInterval(31 * 86400)).isEmpty, "después de 30 días ya no hay Deshacer: la original se va")
    let delHub = M.mejoras(ap.recetas, respaldos: ap.respaldos, M.Mejoras(ok: true, candidatas: [], decisiones: [dec(), M.Decision(nombre: "Pedidos de diciembre", sitio: "tienda.example",
                                                                                                                                     decision: "deshacer", ts: 2)]), ahora: ahora)
    revisa(delHub.recetas == [base] && delHub.respaldos.isEmpty, "si el Hub dice «deshacer», vuelve la original")

    // Lo que manda el Hub se lee tal cual (macroMejoras)
    let json = #"{"ok":true,"candidatas":[{"id":"pedidos de diciembre·tienda.example","nombre":"Pedidos de diciembre","sitio":"tienda.example","tipo":"recorrido","forma":{"nombre":"Pedidos de diciembre","sitio":"tienda.example","tipo":"recorrido","lista":"/my-orders","filtro":"order-details","tarjeta":null,"toques":["Dirección de entrega"],"datos":[{"nombre":"monto","etiqueta":"Total"}],"cuidados":"No toques Repetir pedido","pasos":["abrió la lista"]},"que_logra":"Leer los pedidos","pasos_antes":3,"pasos_despues":1,"motivo":"falta que la pruebes"}],"decisiones":[{"id":"x·tienda.example","nombre":"X","sitio":"tienda.example","decision":"descartar","motivo":"no funcionó","ts":1765000000000,"forma":null,"prueba":"fallo","original":null,"directa":{"completas":3,"total":4,"pasos":2,"fin":"terminó"}}]}"#
    let m = try? JSONDecoder().decode(M.Mejoras.self, from: Data(json.utf8))
    revisa(m?.candidatas?.first?.forma?.toques == ["Dirección de entrega"] && m?.decisiones?.first?.decision == "descartar" && m?.decisiones?.first?.directa?.completas == 3,
           "la respuesta de macroMejoras del Hub se lee: candidatas con su forma y decisiones con su evidencia")
    let viejas = #"[{"nombre":"Vieja","sitio":"tienda.example","lista":"","filtro":"order","toques":[],"datos":[],"cuidados":""}]"#
    revisa((try? JSONDecoder().decode([M.Receta].self, from: Data(viejas.utf8)))?.first?.candidata == nil, "las Macros guardadas antes (sin candidata) se siguen leyendo")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
