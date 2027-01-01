// Pruebas de Los 4 te ayudan mientras navegas (Alma/Los4SenalanReglas.swift): cada uno con su función, uno a la vez, cada
// cosa una sola vez por página, el recuadro sigue a la página y nada de lo escrito sale del sondeo.
//   swiftc Alma/SesionesReglas.swift Alma/AlmaEnIslaReglas.swift Alma/LosCuatroIslaReglas.swift Alma/NavegadorReglas.swift Alma/DireccionReglas.swift Alma/LlavesReglas.swift Alma/MundoReglas.swift Alma/Los4SenalanReglas.swift Pruebas/Los4Senalan/main.swift -o /tmp/los4senalan && /tmp/los4senalan
// Las corre el robot en cada PR (testflight.yml, «Probar Los 4 te ayudan al navegar»). El sondeo, en un navegador de verdad:
//   node Pruebas/Los4Senalan/pagina.mjs
import CoreGraphics
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = Los4SenalanReglas

// 1 · cada uno con su función (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor), los 4 distintos
revisa(S.Ayuda.clave.quien == 3 && S.Ayuda.falta.quien == 0 && S.Ayuda.sigue.quien == 2 && S.Ayuda.busca.quien == 1, "cada función tiene a su dueño")
revisa(Set(S.Ayuda.allCases.map { $0.quien }).count == 4, "una función por cada uno de Los 4")

// 2 · leer el sondeo
let json = """
{"a":[{"k":"busca","s":"","x":10,"y":20,"w":200,"h":30},{"k":"clave","s":"clave","x":10,"y":300,"w":250,"h":40},
{"k":"sigue","s":"","x":10,"y":400,"w":120,"h":44},{"k":"clave","s":"codigo","x":10,"y":500,"w":250,"h":40},
{"k":"otra","x":1,"y":1,"w":50,"h":50},{"k":"falta","x":"no","y":1,"w":50,"h":50},{"k":"falta","x":1,"y":1,"w":2,"h":50}]}
"""
let m = S.marcas(json)
revisa(m.count == 4, "lo que no se entiende (tipo raro, números malos, muy chico) se ignora")
revisa(S.marcas(nil).isEmpty && S.marcas("hola").isEmpty && S.marcas("{\"a\":5}").isEmpty, "sin sondeo, nadie sale")

// 2b · números que no son de una página de verdad: se descartan y nada se cae
func una(_ x: String, _ y: String, _ w: String = "50", _ h: String = "50") -> [S.Marca] {
    S.marcas("{\"a\":[{\"k\":\"busca\",\"x\":\(x),\"y\":\(y),\"w\":\(w),\"h\":\(h)}]}")
}
for n in ["1e27", "-1e27", "1e308", "1000001", "-1000001"] {
    revisa(una(n, "1").isEmpty && una("1", n).isEmpty, "x o y de \(n): se descarta")
}
revisa(una("1", "1", "1e27").isEmpty && una("1", "1", "50", "1e27").isEmpty && una("1", "1", "20001").isEmpty && una("1", "1", "50", "20001").isEmpty, "ancho o alto de más de 20.000: se descarta")
revisa(una("1000000", "-1000000", "20000", "20000").count == 1, "en el límite, todavía cuenta")
let enormes = [1e27, -1e27, .infinity, .nan].map { S.Marca(ayuda: .busca, detalle: "", x: $0, y: $0, w: 9, h: 9).llave }
revisa(enormes.count == 4 && S.turno([S.Marca(ayuda: .busca, detalle: "", x: 1e27, y: -1e27, w: 9, h: 9)], vistas: [], pedido: false).count == 1, "la llave de una cosa nunca se cae, aunque el número sea enorme")

// 3 · el turno: lo delicado primero, uno por función, como mucho 2 solos, sin la búsqueda si hay algo más
let t = S.turno(m, vistas: [], pedido: false)
revisa(t.map { $0.ayuda } == [.clave, .sigue], "salen solos: la contraseña y luego dónde seguir (tope 2, sin búsqueda)")
revisa(t.first?.detalle == "clave", "de dos claves, la primera de la página")
let vistas = Set(t.map { $0.llave })
let luego = S.turno(m, vistas: vistas, pedido: false)
revisa(luego.map { $0.ayuda } == [.clave] && luego[0].detalle == "codigo", "lo ya señalado en esta página no se repite: sigue el código que faltaba")
revisa(S.turno(m, vistas: vistas, pedido: true).map { $0.ayuda } == [.clave, .sigue, .busca], "tocar la fila: señalan todo otra vez, sin tope")
let soloBusca = S.marcas("{\"a\":[{\"k\":\"busca\",\"x\":0,\"y\":0,\"w\":100,\"h\":30}]}")
revisa(S.turno(soloBusca, vistas: [], pedido: false).map { $0.ayuda } == [.busca], "si solo hay búsqueda, el Buscador la señala")
var corrida = m[0]; corrida.x += 1; corrida.y -= 2
revisa(corrida.llave == m[0].llave, "un reacomodo de unos puntos es la misma cosa")

revisa(S.turno(m, vistas: [], pedido: false, ya: 1).count == 1 && S.turno(m, vistas: [], pedido: false, ya: 2).isEmpty && S.turno(m, vistas: [], pedido: false, ya: 9).isEmpty, "el tope de 2 es por página, aunque la fila se esconda y vuelva")
revisa(S.turno(m, vistas: [], pedido: true, ya: 9).count == 3, "tocar la fila no tiene tope")
// antes de salir se vuelve a mirar: lo que ya no está (o se fue a otro lado) se omite
var movida = m[1]; movida.y += 20
var lejos = m[1]; lejos.y += 200
revisa(S.sigueAhi(m[1], en: [m[0], movida]) == movida, "sigue ahí: sale, con su recuadro de ahora")
revisa(S.sigueAhi(m[1], en: []) == nil && S.sigueAhi(m[1], en: [lejos]) == nil && S.sigueAhi(m[1], en: [m[0], m[2], m[3]]) == nil, "ya no está, o ahora es otra cosa: se omite")

// 3b · qué se puede señalar en cada página
func seguras(_ segura: Bool, _ sitio: String = "ejemplo.com", privada: Bool = false, tarjeta: Bool = false) -> [S.Ayuda] {
    S.seguras(m, segura: segura, sitio: sitio, privada: privada, tarjeta: tarjeta).map { $0.ayuda }
}
revisa(seguras(false) == [.busca], "sin https: solo la búsqueda")
revisa(seguras(true, "") == [.busca], "sin un sitio claro: solo la búsqueda")
revisa(seguras(true) == m.map { $0.ayuda }, "con https: todo")
revisa(seguras(true, privada: true) == [.busca, .clave, .clave], "en una página de banco, pago o cuenta: el botón de seguir no")
revisa(seguras(true, tarjeta: true) == [.busca, .clave, .clave], "con un campo de tarjeta: el botón de seguir no")
revisa(MundoReglas.esPrivada(host: "www.banrural.com.gt", ruta: "/", titulo: "") && MundoReglas.esPrivada(host: "tienda.com", ruta: "/checkout", titulo: "") && !MundoReglas.esPrivada(host: "ejemplo.com", ruta: "/registro", titulo: "Registro"), "banco y pago son páginas privadas; un registro cualquiera no")
revisa(S.hayTarjeta("{\"a\":[],\"t\":true}") && !S.hayTarjeta("{\"a\":[],\"t\":false}"), "la página dice si pide una tarjeta")
revisa(S.hayTarjeta(nil) && S.hayTarjeta("hola") && S.hayTarjeta("{\"a\":[]}") && S.hayTarjeta("{\"t\":false,\"a\":[{\"k\":\"clave\",\"s\":\"tarjeta\",\"x\":1,\"y\":1,\"w\":50,\"h\":50}]}"), "si no se entiende, cuenta como que sí")

// 4 · las frases: cortas, de tú, y lo delicado lo escribe Juan
revisa(S.frase(m[1], sitio: "ejemplo.com") == "Contraseña para ejemplo.com. La escribes tú.", "la contraseña: para qué sitio, y la escribes tú")
revisa(S.frase(m[3], sitio: "ejemplo.com") == "Código para ejemplo.com. Lo escribes tú.", "el código también")
revisa(S.frase(S.Marca(ayuda: .clave, detalle: "tarjeta", x: 0, y: 0, w: 9, h: 9), sitio: "ejemplo.com") == "Tarjeta para ejemplo.com. La escribes tú.", "la tarjeta también")
revisa(S.Ayuda.allCases.filter { $0 != .clave }.allSatisfy { a in S.frase(S.Marca(ayuda: a, detalle: "", x: 0, y: 0, w: 9, h: 9), sitio: "ejemplo.com").count <= 40 }, "las demás caben en una línea")
revisa(S.sitio("entrar.Ejemplo.com") == "ejemplo.com" && S.sitio("www.tienda.com.gt") == "tienda.com.gt" && S.sitio("otro.github.io") == "otro.github.io", "el sitio de verdad: su dominio")
revisa(S.sitio("ejemplo.com.entrar.sitio-raro.net") == "sitio-raro.net", "lo que cuenta es el final, no como empieza")
revisa(["algo.web.core.windows.net", "x.s3.amazonaws.com", "Sites.google.com", "x.firebaseapp.com"].allSatisfy { S.sitio($0).isEmpty }
    && S.sitio("accounts.google.com") == "google.com" && S.sitio("aws.amazon.com") == "amazon.com", "donde cada quien publica lo suyo: sin sitio claro")
revisa([nil, "", "localhost", "192.168.1.1", "[::1]", "ejеmplo.com"].allSatisfy { S.sitio($0).isEmpty }, "sin un dominio claro, vacío")
let pantalla = CGRect(x: 0, y: 59, width: 390, height: 650)
let largo = S.frase(m[1], sitio: String(repeating: "a", count: 60) + ".sitio-raro.net")
revisa(largo.contains(".sitio-raro.net. La escribes") && !largo.contains("…"), "un sitio largo va completo")
let una1 = S.fraseMedida("Aquí sigues.", en: pantalla), varias = S.fraseMedida(largo, en: pantalla)
revisa(una1.height == 26 && una1.width < 150, "una frase corta, en un renglón")
revisa(varias.width <= 300 && varias.height >= 26 + 17 * 3, "una larga, en los renglones que haga falta")
revisa(S.fraseMedida(largo, en: CGRect(x: 0, y: 0, width: 200, height: 600)).width <= 184, "y nunca más ancha que la pantalla")
let altaArriba = S.frasePunto(CGRect(x: 100, y: 110, width: 100, height: 40), ancho: 300, alto: 77, en: pantalla)
revisa(altaArriba.y - 38.5 >= 150, "una frase alta que no cabe encima va debajo, sin tapar la cosa")

// 5 · el recuadro sigue a la página: documento × zoom − lo que se movió
let r = S.enVista(m[1], zoom: 2, corrido: CGPoint(x: 0, y: 100))
revisa(r == CGRect(x: 20, y: 500, width: 500, height: 80), "zoom 2 y la página corrida 100 hacia arriba")
revisa(S.enVista(m[1], zoom: .nan, corrido: .zero) == CGRect(x: 10, y: 300, width: 250, height: 40), "un zoom raro cuenta como 1")
let visible = CGRect(x: 0, y: 59, width: 390, height: 650)
revisa(S.seVe(CGRect(x: 10, y: 300, width: 250, height: 40), en: visible), "se ve")
revisa(!S.seVe(CGRect(x: 10, y: 50, width: 250, height: 12), en: visible), "debajo de la isla no se señala")
revisa(!S.seVe(CGRect(x: 10, y: 900, width: 250, height: 40), en: visible), "fuera de la pantalla no se señala")
let rec = S.recuadro(CGRect(x: 10, y: 300, width: 250, height: 40), en: visible)
revisa(rec == CGRect(x: 5, y: 295, width: 260, height: 50), "el recuadro lleva su aire alrededor")
revisa(visible.insetBy(dx: 2, dy: 2).contains(S.recuadro(CGRect(x: -20, y: 60, width: 500, height: 40), en: visible)), "y nunca se sale de lo visible")

// 6 · la frase: encima si cabe, si no debajo, siempre dentro
let arriba = S.frasePunto(CGRect(x: 100, y: 300, width: 100, height: 40), ancho: 200, en: visible)
revisa(arriba.y < 300, "con lugar, la frase va encima")
let abajo = S.frasePunto(CGRect(x: 100, y: 62, width: 100, height: 40), ancho: 200, en: visible)
revisa(abajo.y > 102, "pegado arriba, la frase va debajo")
let orilla = S.frasePunto(CGRect(x: 0, y: 300, width: 20, height: 40), ancho: 200, en: visible)
revisa(orilla.x - 100 >= 0, "en la orilla, la frase no se sale de la pantalla")

// 7 · dónde viven: la fila debajo de la isla, juntos (LosCuatroIslaReglas.casa .debajo), y el que sale vuelve a ella
let ap = AlmaEnIslaReglas.aparato(ancho: 393, alto: 852, arriba: 59)!
let casas = (0 ..< 4).map { LosCuatroIslaReglas.casa($0, .isla(ap), lado: .debajo) }
revisa(Set(casas.map { $0.y }).count == 1 && casas.allSatisfy { $0.y > Double(ap.isla.maxY) }, "los 4 en una sola fila, debajo de la isla")
revisa(zip(casas, casas.dropFirst()).allSatisfy { $1.x - $0.x < 25 }, "juntos, nunca separados")
let destino = S.puesto(rec)
let llego = LosCuatroIslaReglas.salir(3, .isla(ap), a: destino, t: 99, lado: .debajo)
revisa(abs(llego.pos.x - destino.x) < 0.01 && abs(llego.pos.y - destino.y) < 0.01, "el Revisor llega a la esquina del recuadro")
let volvio = LosCuatroIslaReglas.volver(3, .isla(ap), desde: destino, t: 99, lado: .debajo)
revisa(abs(volvio.pos.x - casas[3].x) < 0.01 && abs(volvio.pos.y - casas[3].y) < 0.01, "y vuelve a su lugar en la fila")

// 8 · cuándo se ve la fila: o Los 4 o el texto, ni en el inicio ni en las pantallas de Spacio AM
revisa(S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: false, pasos: false, pregunta: false, privada: false), "navegando, se ven")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: true, panel: false, video: false, pasos: false, pregunta: false, privada: false), "con la frase de la isla, no")
revisa(!S.filaVisible(navega: true, enInicio: true, propia: false, frase: false, panel: false, video: false, pasos: false, pregunta: false, privada: false), "en el inicio, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: true, frase: false, panel: false, video: false, pasos: false, pregunta: false, privada: false), "en una pantalla de Spacio AM, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: true, pasos: false, pregunta: false, privada: false), "con un video a pantalla completa, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: false, pasos: true, pregunta: false, privada: false), "con los Pasos del pedido, no (ya trabajan)")

revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: false, pasos: false, pregunta: false, privada: true), "con la pausa de privacidad, no (habla «Te toca a ti»)")

// 8b · con la pausa de privacidad: la fila se esconde y solo el Revisor sale, a marcar ese campo
func quien(_ privada: String?, frase: Bool = false, panel: Bool = false, video: Bool = false, pasos: Bool = false, pregunta: Bool = false, inicio: Bool = false, propia: Bool = false, navega: Bool = true) -> S.Presencia {
    S.presencia(navega: navega, enInicio: inicio, propia: propia, frase: frase, panel: panel, video: video, pasos: pasos, pregunta: pregunta, privada: privada)
}
revisa(quien(nil) == .fila, "sin pausa: los 4 en su fila")
for k in ["clave", "codigo", "tarjeta"] { revisa(quien(k) == .solo(k), "con «\(k)»: solo el Revisor, sin esperar el «Listo»") }
revisa(["captcha", "llave", "otra", ""].allSatisfy { quien($0) == .nadie }, "con un captcha, una llave u otra cosa: nadie")
for p in [nil, "clave", "codigo", "tarjeta"] as [String?] {
    revisa([quien(p, frase: true), quien(p, panel: true), quien(p, video: true), quien(p, pasos: true), quien(p, pregunta: true), quien(p, inicio: true), quien(p, propia: true), quien(p, navega: false)].allSatisfy { $0 == .nadie }, "escondida por la frase, el panel, un video, los Pasos, la Pregunta o la pantalla: nadie (\(p ?? "sin pausa"))")
}
revisa(S.delMotivo(m, "clave", ya: []) == [m[1]] && S.delMotivo(m, "codigo", ya: []) == [m[3]], "marca el campo de ese motivo y ninguno más")
revisa(S.delMotivo(m, "tarjeta", ya: []).isEmpty && S.delMotivo([m[0], m[2]], "clave", ya: []).isEmpty, "si ese campo no está, no sale")
revisa(S.delMotivo(m, "clave", ya: ["clave"]).isEmpty && S.delMotivo(m, "codigo", ya: ["clave"]) == [m[3]], "una sola vez por motivo en la página")
revisa(S.Ayuda.allCases.allSatisfy { a in [true, false].allSatisfy { !S.seDice(S.Marca(ayuda: a, detalle: "clave", x: 0, y: 0, w: 9, h: 9), .solo("clave"), pedido: $0) } }, "con «Te toca a ti» no se dice nada por VoiceOver")
revisa(S.seDice(m[0], .fila, pedido: false) && S.seDice(m[1], .fila, pedido: true) && !S.seDice(m[1], .fila, pedido: false), "sin el aviso, la frase se dice; la de la contraseña, si tocaron la fila")
let bajo = S.bajoAviso(visible, abajo: 140)!
revisa(bajo.minY == 156 && bajo.maxY == visible.maxY && bajo.width == visible.width, "lo que marca queda debajo del aviso")
revisa(!S.seVe(CGRect(x: 10, y: 110, width: 250, height: 40), en: bajo), "un campo tapado por el aviso no se marca")
let pegado = CGRect(x: 10, y: 150, width: 250, height: 40), suRec = S.recuadro(pegado, en: bajo)
revisa(suRec.minY >= 156 && S.frasePunto(suRec, ancho: 300, alto: 43, en: bajo).y - 21.5 >= 156, "ni el recuadro ni la frase tocan el aviso")
revisa(S.bajoAviso(visible, abajo: 0) == nil && S.bajoAviso(visible, abajo: .nan) == nil && S.bajoAviso(visible, abajo: 5000) == nil, "sin saber dónde termina el aviso, o sin lugar debajo, nada")
revisa(S.sondeoClave != S.sondeo && S.sondeoClave.contains("SOLO=true") && !S.sondeoClave.contains("SOLO=false"), "el Revisor solo mira la página con su propio sondeo")

// 9 · el sondeo no saca nada de lo escrito: solo tipo, detalle y recuadro
let sale = S.sondeo.components(separatedBy: "out.push(").dropFirst().map { $0.prefix(while: { $0 != ")" }) }
revisa(sale.count == 1 && sale[0].contains("{k:k,s:sub||'',x:r.left+scrollX,y:r.top+scrollY,w:r.width,h:r.height}"), "lo único que devuelve es tipo, detalle y recuadro")
revisa(!S.sondeo.contains("postMessage") && !S.sondeo.contains("fetch(") && !S.sondeo.contains("XMLHttpRequest"), "el sondeo no manda nada a ningún lado")
revisa(!S.sondeo.contains(".value,") && !S.sondeo.contains("value:"), "nunca devuelve lo escrito en un campo")

revisa(S.sondeo.components(separatedBy: "return ").filter { $0.hasPrefix("JSON.stringify(") }.allSatisfy { $0.hasPrefix("JSON.stringify({a:out.slice(0,16),t:conTarjeta});") }, "y si hay un campo de tarjeta (sí o no)")
revisa(!["enviar", "confirmar", "aceptar", "confirm", "submit"].contains { S.sondeo.contains("|" + $0 + "|") || S.sondeo.contains("|" + $0 + ")") }, "enviar, confirmar y aceptar no son «seguir»")

// 10 · en una página de entrar: un paso a la vez, un momento, y nunca con Juan escribiendo (Los4EntradaReglas)
typealias N = Los4EntradaReglas
let entra = { (paso: String, y: Int, cursor: Bool) in "{\"a\":[{\"k\":\"clave\",\"s\":\"\(paso)\",\"x\":16,\"y\":\(y),\"w\":350,\"h\":56}],\"e\":true,\"f\":\(cursor),\"t\":false}" }
let vu = N.vista(entra("usuario", 120, false)), vc = N.vista(entra("clave", 200, false)), vb = N.vista(entra("entrar", 280, false))
revisa(vu.es && vu.marca?.entrada == true && vu.marca?.detalle == "usuario" && !vu.cursor && N.vista(entra("clave", 1, true)).cursor, "lee el paso, su recuadro y si hay un cursor")
revisa(!N.vista(nil).es && !N.vista("{}").es && N.vista("{\"a\":[],\"e\":true}").marca == nil && N.vista(entra("olvidaste", 1, false)).marca == nil, "lo que no es un paso de entrar no se señala")
revisa(N.toca(vu, escribe: false, ya: [], pedido: false) == vu.marca && N.toca(vu, escribe: false, ya: ["usuario"], pedido: false) == nil && N.toca(vu, escribe: false, ya: ["usuario"], pedido: true) != nil, "cada paso, una vez por página; si toca la fila, otra vez")
revisa(N.toca(vc, escribe: false, ya: ["usuario"], pedido: false)?.detalle == "clave" && N.toca(vb, escribe: false, ya: ["usuario", "clave"], pedido: false)?.detalle == "entrar", "después del usuario, la contraseña; después, el botón")
revisa(N.toca(vu, escribe: true, ya: [], pedido: true) == nil && N.sigue(vu.marca!, vu, escribe: true) == nil, "en cuanto pone el cursor, se quita")
revisa(N.sigue(vu.marca!, N.vista(entra("usuario", 480, false)), escribe: false)?.y == 480, "si la página se acomodó, el recuadro va con el campo")
revisa(N.sigue(vu.marca!, vc, escribe: false) == nil && N.sigue(vu.marca!, N.vista("{\"a\":[],\"e\":true}"), escribe: false) == nil && N.sigue(vu.marca!, N.Vista(), escribe: false) == nil, "si ya lo llenó, no se ve o la página es otra, se quita")
revisa(S.frase(vu.marca!, sitio: "ejemplo.com") == "Llena aquí tu usuario o correo de ejemplo.com." && S.frase(vc.marca!, sitio: "ejemplo.com") == "Llena aquí tu contraseña de ejemplo.com." && S.frase(vb.marca!, sitio: "ejemplo.com") == "Toca aquí para entrar.", "dice qué va ahí")
revisa(S.frase(S.Marca(ayuda: .clave, detalle: "clave", x: 0, y: 0, w: 9, h: 9), sitio: "ejemplo.com") == "Contraseña para ejemplo.com. La escribes tú.", "fuera de una página de entrar, la frase de siempre")
revisa(!N.sondeo.contains("postMessage") && !N.sondeo.contains("fetch(") && !N.sondeo.contains(".value.length") && !N.sondeo.contains(".focus("), "su sondeo no manda nada, no cuenta lo escrito ni mueve el cursor")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
