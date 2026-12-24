// Pruebas de la Transición de página (Alma/TransicionReglas.swift): el círculo a pantalla completa solo hacia el inicio, qué se
// ve en una vista nueva mientras su página no pinta y cuándo se quita, y el tono de cada página. Corren solas, sin iOS, desde la raíz del repo:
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
    // Entre páginas, nunca a pantalla completa (Juan, 24-dic-2026)
    let inicio = u("https://hub.spacioam.com/alma/inicio.html"), lista = u("https://hub.spacioam.com/alma/lista.html")
    let fuera = u("https://www.airbnb.com/users/profile"), otra = u("https://www.airbnb.com/hosting")
    func tapa(_ d: URL?, _ h: URL, alma: Bool = true) -> Bool { T.tapar(desde: d, hacia: h, esInicio: h.path == inicio.path, pestanaAlma: alma) }
    for alma in [true, false] {
        let donde = alma ? "la de Alma" : "una de navegar"
        revisa(!tapa(fuera, otra, alma: alma), "de una página de fuera a otra no se tapa (pestaña: \(donde))")
        revisa(!tapa(fuera, fuera, alma: alma), "recargar una página no se tapa (pestaña: \(donde))")
        revisa(!tapa(nil, fuera, alma: alma), "una pestaña nueva o que despierta no se tapa (pestaña: \(donde))")
    }
    revisa(!tapa(inicio, fuera) && !tapa(inicio, lista), "salir del inicio no se tapa")
    revisa(!tapa(lista, u("https://hub.spacioam.com/alma/cocina.html")), "entre páginas de Spacio AM no se tapa")
    revisa(!tapa(fuera, inicio, alma: false), "el inicio abierto en una pestaña de navegar no se tapa")
    // La apertura y volver al inicio siguen como estaban
    revisa(tapa(nil, inicio), "abrir la app en el inicio se tapa")
    revisa(tapa(lista, inicio) && tapa(fuera, inicio), "volver al inicio (cuando hay que cargarlo) se tapa")
    revisa(!tapa(inicio, u("https://hub.spacioam.com/alma/inicio.html#ajustes")), "solo cambia el fragmento: no se tapa")
    revisa(!tapa(lista, u("https://hub.spacioam.com/alma/inicio.html#sa_portal=bc")), "sa-nav ya anima (sa_portal): no se tapa dos veces")
    revisa(!T.tapar(desde: lista, hacia: u("tel:123"), esInicio: true, pestanaAlma: true), "un teléfono no se tapa")
}

do {
    revisa(T.previa(yaPinto: true, deslizando: true, conMiniatura: true) == nil, "una pestaña que ya tiene su página no lleva nada encima")
    revisa(T.previa(yaPinto: false, deslizando: false, conMiniatura: false) == .anterior, "vista nueva: sigue la página anterior, nunca en blanco")
    revisa(T.previa(yaPinto: false, deslizando: false, conMiniatura: false, desdeInicio: true) == nil, "«Navegación» abre en el acto: la foto del inicio no se queda encima")
    revisa(T.previa(yaPinto: false, deslizando: false, conMiniatura: true, desdeInicio: true) == .suya, "y con miniatura, la suya")
    revisa(T.previa(yaPinto: false, deslizando: false, conMiniatura: true) == .suya, "la que despierta enseña su miniatura")
    revisa(T.previa(yaPinto: false, deslizando: true, conMiniatura: false) == .tarjeta && T.previa(yaPinto: false, deslizando: true, conMiniatura: true) == .suya,
           "al deslizar se queda la tarjeta que entró: la página anterior no reaparece")
    revisa(T.previa(yaPinto: false, deslizando: false, conMiniatura: false, laAbrioLaPagina: true) == nil, "la pestaña que abrió una página no enseña a esa página bajo el nombre de otra")
    revisa(T.entroMaximo > T.pintaMaximo && T.entroMaximo <= 4 && T.previaMaximo <= 8, "el aparato quita la previa aunque la página no conteste")
    revisa(!T.previaSeVa(.entro), "que la página nueva entre no basta: todavía está en blanco")
    revisa(!T.previaSeVa(.paro(entro: true)), "terminó de cargar pero no ha dibujado: espera")
    revisa(T.previaSeVa(.pinto), "ya dibujó: se quita")
    revisa(T.previaSeVa(.paro(entro: false)), "falló, se canceló o era una descarga: se quita")
    revisa(T.previaSeVa(.seFue), "otra pestaña u otra vista: se quita")
    revisa(!T.previaSeVa(.sinRespuesta(cargando: true)) && T.previaSeVa(.sinRespuesta(cargando: false)), "sin respuesta: espera solo si otra dirección va en camino")
    revisa(T.pintaMaximo > 0 && T.pintaMaximo <= 3, "una página vacía no deja la previa puesta más de 3 s")
    revisa(T.jsPinto.contains("first-contentful-paint") && T.jsPinto.contains("tope"), "se pregunta por el primer dibujo, con tope")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
