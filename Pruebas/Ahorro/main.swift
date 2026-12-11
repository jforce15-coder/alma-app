// Pruebas del vidrio con ahorro de energía (Alma/AhorroReglas.swift; Hub, Decisión 033).
//   swiftc Alma/AhorroReglas.swift Pruebas/Ahorro/main.swift -o /tmp/ahorro && /tmp/ahorro
// Las corre el robot en cada PR (testflight.yml, «Probar el vidrio con ahorro de energía»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let A = AhorroReglas.self

// El atributo es el que lee sa-nav.js
revisa(A.atributo == "data-ahorro", "el atributo es data-ahorro, el que lee vidrioMomento en el Hub")

// Qué páginas se marcan
revisa(A.paraSpacio("hub.spacioam.com"), "el Hub se marca")
revisa(A.paraSpacio("spacioam.com"), "spacioam.com se marca")
revisa(A.paraSpacio("HUB.SpacioAM.com"), "sin importar mayúsculas")
revisa(!A.paraSpacio("otrospacioam.com"), "un dominio que solo termina igual no se marca")
revisa(!A.paraSpacio("www.google.com"), "una página de afuera no se marca")
revisa(!A.paraSpacio(nil), "sin dirección no se marca")
revisa(!A.paraSpacio(""), "dirección vacía no se marca")

// El JavaScript
let pone = A.js(activo: true), quita = A.js(activo: false)
revisa(pone.contains("setAttribute('data-ahorro','1')"), "en bajo consumo pone data-ahorro=\"1\"")
revisa(!pone.contains("removeAttribute"), "en bajo consumo no quita nada")
revisa(quita.contains("removeAttribute('data-ahorro')"), "al salir del bajo consumo quita la marca")
revisa(!quita.contains("setAttribute"), "al salir no pone nada")
revisa(pone.contains("document.documentElement") && pone.contains("try{"), "toca solo <html> y no rompe la página si falla")
revisa(A.jsPara(host: "hub.spacioam.com", activo: true) == pone, "en el Hub corre el que pone")
revisa(A.jsPara(host: "hub.spacioam.com", activo: false) == quita, "en el Hub corre el que quita")
revisa(A.jsPara(host: "www.google.com", activo: true) == nil, "afuera no corre nada")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
