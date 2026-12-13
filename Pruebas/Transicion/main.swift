// Pruebas de la Transición de página (Alma/TransicionReglas.swift): sobre negro si la pantalla siguiente es oscura, sobre
// blanco si es clara, y qué navegaciones se tapan. Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Alma/TransicionReglas.swift Pruebas/Transicion/main.swift -o /tmp/transicion && /tmp/transicion
// Las corre el robot en cada PR (testflight.yml, «Probar las transiciones entre páginas»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TransicionReglas
func u(_ s: String) -> URL { URL(string: s)! }

do {
    revisa(T.tono(color: "#0B0A09") == .oscuro, "la cocina (#0B0A09) es oscura")
    revisa(T.tono(color: "#FAF8F6") == .claro, "#FAF8F6 es clara")
    revisa(T.tono(color: "#FFF") == .claro && T.tono(color: "#000") == .oscuro, "#FFF clara y #000 oscura")
    revisa(T.tono(color: "#B9ABAE") == .claro, "el lila del inicio es claro")
    revisa(T.tono(color: "#0E0D1A") == .oscuro, "el cielo de noche es oscuro")
    revisa(T.tono(color: "rgb(11, 10, 9)") == .oscuro, "rgb(11, 10, 9) es oscura")
    revisa(T.tono(color: "rgba(255, 255, 255, 1)") == .claro, "rgba blanco es clara")
    revisa(T.tono(color: "rgba(0, 0, 0, 0)") == nil && T.tono(color: "transparent") == nil, "transparente no dice nada")
    revisa(T.tono(color: "basura") == nil && T.tono(color: "#12") == nil, "lo que no se entiende no dice nada")
}

do {
    revisa(T.clave(u("https://hub.spacioam.com/alma/lista.html")) == T.clave(u("https://hub.spacioam.com/alma/lista")), "con o sin «.html» es la misma página")
    revisa(T.clave(u("https://HUB.spacioam.com/alma/lista")) == "hub.spacioam.com/alma/lista", "el host en minúsculas")
    revisa(T.clave(u("tel:123")) == nil, "un teléfono no tiene clave")
}

do {
    var l = T.aprender([], clave: "a", tono: .claro)
    l = T.aprender(l, clave: "b", tono: .oscuro)
    l = T.aprender(l, clave: "a", tono: .oscuro)
    revisa(l == ["b=oscuro", "a=oscuro"], "la misma página se reemplaza (sin duplicar) y queda al final")
    var t = ["a=claro", "b=claro", "c=claro"]
    t = T.aprender(t, clave: "d", tono: .oscuro, tope: 3)
    revisa(t == ["b=claro", "c=claro", "d=oscuro"], "al pasar el tope se va la más vieja")
    revisa(T.buscar(t, clave: "d") == .oscuro && T.buscar(t, clave: "a") == nil, "buscar encuentra lo aprendido")
    revisa(T.buscar(["ab=claro"], clave: "a") == nil, "una clave no confunde a otra que empieza igual")
}

do {
    revisa(T.destino(clave: "x", aprendidos: [], esInicio: true, cielo: "#0E0D1A") == .oscuro, "el inicio de noche va sobre negro")
    revisa(T.destino(clave: "x", aprendidos: ["x=oscuro"], esInicio: false, cielo: nil) == .oscuro, "una página aprendida oscura va sobre negro")
    revisa(T.destino(clave: "y", aprendidos: ["x=oscuro"], esInicio: false, cielo: nil) == .claro, "una página nunca vista va sobre blanco")
    revisa(T.destino(clave: "x", aprendidos: ["x=oscuro"], esInicio: true, cielo: "rara") == .oscuro, "inicio sin cielo entendible usa lo aprendido")
}

do {
    let lista = u("https://hub.spacioam.com/alma/lista.html")
    revisa(T.tapar(desde: lista, hacia: u("https://hub.spacioam.com/alma/cocina.html")), "Spacio → Spacio se tapa")
    revisa(!T.tapar(desde: lista, hacia: u("https://hub.spacioam.com/alma/lista.html#arriba")), "solo cambia el fragmento: no se tapa")
    revisa(!T.tapar(desde: lista, hacia: u("https://epi.spacioam.com/#sa_portal=bc")), "sa-nav ya anima (sa_portal): no se tapa dos veces")
    revisa(!T.tapar(desde: lista, hacia: u("tel:123")), "un teléfono no se tapa")
    revisa(T.tapar(desde: u("https://google.com/"), hacia: lista), "de afuera hacia el Hub se tapa")
    revisa(T.tapar(desde: u("https://hub.spacioam.com/alma/lista?x=1"), hacia: u("https://hub.spacioam.com/alma/lista?x=2")), "otra búsqueda se tapa")
    revisa(T.tapar(desde: nil, hacia: lista), "la primera página se tapa")
    revisa(T.tapar(desde: lista, hacia: lista), "recargar la misma página se tapa")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
