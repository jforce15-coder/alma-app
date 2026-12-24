// Qué es una llave y qué no (Alma/LlavesReglas.swift). Los mismos casos corren en la página: Pruebas/Navegador/pagina.mjs.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }
typealias L = LlavesReglas

let ruta = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("casos.json")
let casos = (try! JSONSerialization.jsonObject(with: Data(contentsOf: ruta))) as! [String: Any]
func lista(_ k: String) -> [(que: String, texto: String)] { (casos[k] as! [[String]]).map { ($0[0], $0.dropFirst().joined()) } }

for c in lista("si") {
    revisa(L.hay(c.texto), "pausa: " + c.que)
    let t = L.tapar(c.texto)
    revisa(t.contains(L.tapada) && !L.hay(t), "tapada del todo: " + c.que)
}
for c in lista("no") { revisa(!L.hay(c.texto) && L.tapar(c.texto) == c.texto, "no pausa ni cambia: " + c.que) }
revisa(!L.hay("") && L.tapar("Hola, ¿cómo estás?") == "Hola, ¿cómo estás?", "un texto corto queda igual")
let dos = lista("si")[2].texto + " y 🌋 " + lista("si")[18].texto
revisa(L.tapar(dos).components(separatedBy: L.tapada).count == 3 && L.tapar(dos).contains("🌋"), "dos llaves en un texto: las dos tapadas y lo demás en su lugar")
revisa(!L.js.contains("__FORMAS__") && L.js.contains("whsec_") && !L.js.contains("__DESPUES__"), "la página recibe la misma lista")

// «Mejorar»: o va entero o no va.
typealias M = MejoraCampoReglas
let nada = NavegadorReglas.Senales(), hexa = "9f8e7d6c5b4a3921" + "0f1e2d3c4b5a6978"
func m(_ e: String, _ t: String, _ s: NavegadorReglas.Senales?, _ alma: Bool = false) -> String? { M.noEnvia(etiqueta: e, texto: t, ahora: s, deAlma: alma) }
revisa(m("Mensaje", "Hola, llego a las 3", nada) == nil, "mejorar: un texto normal va")
revisa(m("API key", hexa, nada) == M.fraseLlave && m("API key", hexa, nil, true) == M.fraseLlave, "mejorar: la etiqueta la nombra, no va, tampoco en el inicio de Alma")
for c in lista("si") { revisa(m("Nota", c.texto, nada) == M.fraseLlave, "mejorar: no va: " + c.que) }
revisa(m("Pedido", hexa, nada) == nil, "mejorar: un número de pedido va")
revisa(m("Mensaje", "Hola", NavegadorReglas.Senales(llave: true)) == M.fraseLlave, "mejorar: con una llave en la página, nada va")
revisa(m("Mensaje", "Hola", nil) == M.fraseSinComprobar && m("Mensaje", "Hola", nil, true) == nil, "mejorar: el detector no contestó en una página: no va; en el inicio de Alma, sí")

print(fallos == 0 ? "OK: LlavesReglas" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
