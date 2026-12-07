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

// Lo que se entrega y lo que Alma dice
do {
    var plan = M.Plan(); plan.nombre = "Prueba"; plan.urls = ["a", "b"]
    let h = M.Hallazgo(url: "https://www.sitio.example/order-details?orderId=7", id: "7", fecha: "2026-11-03", monto: "68.90", direccion: "Edificio Prueba 101", texto: "t", nota: "")
    let a = M.archivo(plan, [h], cuando: "2026-12-07T00:00:00Z")
    let o = (try? JSONSerialization.jsonObject(with: Data(a.utf8))) as? [String: Any]
    let p = (o?["pedidos"] as? [[String: String]])?.first
    revisa(o?["macro"] as? String == "recorrido" && p?["orderId"] == "7" && p?["orderUrl"]?.contains("orderId=7") == true && p?["direccion"] == "Edificio Prueba 101", "el archivo lleva cada pedido con su enlace")
    revisa(M.resumen(plan, hechas: 1, incompletas: 0, estado: .corriendo).contains("1 de 2"), "Alma dice por dónde va")
    revisa(M.resumen(plan, hechas: 2, incompletas: 1, estado: .terminada).contains("1 con algún dato"), "y cuántas quedaron por revisar")
    revisa(M.resumen(plan, hechas: 1, incompletas: 0, estado: .teToca).contains("te toca a ti"), "y cuando espera a Juan")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
