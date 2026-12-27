// Pruebas de Los 4 te ayudan mientras navegas (Alma/Los4SenalanReglas.swift): cada uno con su función, uno a la vez, cada
// cosa una sola vez por página, el recuadro sigue a la página y nada de lo escrito sale del sondeo.
//   swiftc Alma/SesionesReglas.swift Alma/AlmaEnIslaReglas.swift Alma/LosCuatroIslaReglas.swift Alma/Los4SenalanReglas.swift Pruebas/Los4Senalan/main.swift -o /tmp/los4senalan && /tmp/los4senalan
// Las corre el robot en cada PR (testflight.yml, «Probar Los 4 te ayudan al navegar»).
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

// 3b · sin candado, ni la contraseña ni el botón de seguir (una página falsa no recibe el respaldo de Alma)
revisa(S.seguras(m, segura: false).allSatisfy { $0.ayuda != .clave && $0.ayuda != .sigue } && S.seguras(m, segura: false).count == 1, "sin https: solo la búsqueda")
revisa(S.seguras(m, segura: true) == m, "con https: todo")

// 4 · las frases: cortas, de tú, y lo delicado lo escribe Juan
revisa(S.frase(m[1]) == "Aquí va tu contraseña. La escribes tú.", "la contraseña la escribes tú")
revisa(S.frase(m[3]).contains("código") && S.frase(m[3]).contains("tú"), "el código también")
revisa(S.Ayuda.allCases.allSatisfy { a in S.frase(S.Marca(ayuda: a, detalle: "", x: 0, y: 0, w: 9, h: 9)).count <= 40 }, "todas caben en una línea")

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
revisa(S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: false, pasos: false, pregunta: false), "navegando, se ven")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: true, panel: false, video: false, pasos: false, pregunta: false), "con la frase de la isla, no")
revisa(!S.filaVisible(navega: true, enInicio: true, propia: false, frase: false, panel: false, video: false, pasos: false, pregunta: false), "en el inicio, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: true, frase: false, panel: false, video: false, pasos: false, pregunta: false), "en una pantalla de Spacio AM, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: true, pasos: false, pregunta: false), "con un video a pantalla completa, no")
revisa(!S.filaVisible(navega: true, enInicio: false, propia: false, frase: false, panel: false, video: false, pasos: true, pregunta: false), "con los Pasos del pedido, no (ya trabajan)")

// 9 · el sondeo no saca nada de lo escrito: solo tipo, detalle y recuadro
let sale = S.sondeo.components(separatedBy: "out.push(").dropFirst().map { $0.prefix(while: { $0 != ")" }) }
revisa(sale.count == 1 && sale[0].contains("{k:k,s:sub||'',x:r.left+scrollX,y:r.top+scrollY,w:r.width,h:r.height}"), "lo único que devuelve es tipo, detalle y recuadro")
revisa(!S.sondeo.contains("postMessage") && !S.sondeo.contains("fetch(") && !S.sondeo.contains("XMLHttpRequest"), "el sondeo no manda nada a ningún lado")
revisa(!S.sondeo.contains(".value,") && !S.sondeo.contains("value:"), "nunca devuelve lo escrito en un campo")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
