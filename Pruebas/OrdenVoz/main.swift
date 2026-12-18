// Pruebas de las Órdenes de voz de Ordenar (Alma/OrdenVozReglas.swift; Hub specs/2026-12-17-ordenar-por-carpetas, T1).
// Frases inventadas con las de Juan del pedido (17-dic-2026); nada de fotos ni datos reales.
//   swiftc Alma/OrdenarReglas.swift Alma/CategoriasReglas.swift Alma/OrdenVozReglas.swift Pruebas/OrdenVoz/main.swift -o /tmp/ordenvoz && /tmp/ordenvoz
// Las corre el robot en cada PR (testflight.yml, «Probar Órdenes de voz»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias V = OrdenVozReglas
typealias C = CategoriasReglas

// Un teléfono de ejemplo: las de fábrica, más «Trabajo» y «Spacio AM» creadas por el usuario.
var e = C.Estado()
C.asegurarFabrica(&e)
e.categorias.append(C.Categoria(id: "u-trabajo", nombre: "Trabajo", deFabrica: false))
e.categorias.append(C.Categoria(id: "u-spacio", nombre: "Spacio AM", deFabrica: false))
func oye(_ s: String, _ p: V.Pendiente? = nil) -> V.Orden { V.entender(s, e, pendiente: p) }

// Renombrar
revisa(oye("A Comida llámala Restaurantes") == .cambio(.renombrar(categoria: "fab-comida", nombre: "Restaurantes")), "«a Comida llámala Restaurantes»")
revisa(oye("La carpeta de trabajo le quiero llamar Spacio AM, cámbiale el nombre") == .cambio(.renombrar(categoria: "u-trabajo", nombre: "Spacio AM")),
       "la frase de Juan: «la carpeta de trabajo le quiero llamar Spacio AM, cámbiale el nombre»")
revisa(oye("la carpeta de trabajo le quiero llamar Spacio AM cámbiale el nombre") == .cambio(.renombrar(categoria: "u-trabajo", nombre: "Spacio AM")),
       "también sin la coma del dictado")
revisa(oye("Cámbiale el nombre a comida por restaurantes") == .cambio(.renombrar(categoria: "fab-comida", nombre: "Restaurantes")), "«cámbiale el nombre a Comida por Restaurantes»")
revisa(oye("renombra Paisajes a Viajes por favor") == .cambio(.renombrar(categoria: "fab-paisajes", nombre: "Viajes")), "«renombra Paisajes a Viajes por favor»")
revisa(oye("ponle de nombre Hogar a casa y diseño") != .cambio(.renombrar(categoria: "fab-casa", nombre: "Hogar a casa y diseño")), "no se inventa un nombre raro sin la categoría antes")
revisa(oye("Casa y diseño ponle Hogar") == .cambio(.renombrar(categoria: "fab-casa", nombre: "Hogar")), "«Casa y diseño, ponle Hogar»")

// Dividir por años
revisa(oye("Las fotos de mi familia las quiero dividir por años") == .cambio(.dividirPorAnios(categoria: "fab-personas")),
       "la frase de Juan: «las fotos de mi familia las quiero dividir por años»")
revisa(oye("divide Personas y familia por año") == .cambio(.dividirPorAnios(categoria: "fab-personas")), "«divide Personas y familia por año»")
revisa(oye("separa los videos por años") == .cambio(.dividirPorAnios(categoria: "fab-videos")), "«separa los videos por años» (singular o plural da igual)")

// Dividir en N
revisa(oye("divide Spacio AM en Grow, Epi, Casa y Web") == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Grow", "Epi", "Casa", "Web"])),
       "«divide Spacio AM en Grow, Epi, Casa y Web»")
revisa(oye("divide Spacio AM en grow epi casa y web") == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Grow", "Epi", "Casa", "Web"])),
       "sin comas del dictado: un nombre por palabra")
revisa(oye("divide Paisajes en Casa del lago y Playa") == .cambio(.dividirEn(categoria: "fab-paisajes", nombres: ["Casa del lago", "Playa"])),
       "un nombre de varias palabras («Casa del lago»)")
let p4 = V.Pendiente(categoria: "u-spacio", partes: 4)
revisa(oye("Spacio AM lo quiero dividir en 4 carpetas según cada uno de los proyectos") == .cambio(.dividirSola(categoria: "u-spacio", partes: 4)),
       "la frase de Juan: «Spacio AM lo quiero dividir en 4 carpetas…» → Alma divide sola y pone los nombres (Juan, 18-dic-2026)")
revisa(oye("divide spacio am en cuatro") == .cambio(.dividirSola(categoria: "u-spacio", partes: 4)), "«en cuatro» también")
revisa(oye("Divide Paisajes en 3") == .cambio(.dividirSola(categoria: "fab-paisajes", partes: 3)), "la frase de Juan: «divide esta categoría en 3», sin nombres")
revisa(oye("divide Paisajes") == .cambio(.dividirSola(categoria: "fab-paisajes", partes: 0)) && oye("divide Paisajes en varias partes") == .cambio(.dividirSola(categoria: "fab-paisajes", partes: 0)),
       "sin número ni nombres: Alma elige cuántas")
revisa(oye("divide Spacio AM en 3: trabajo, familia y viajes") == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Trabajo", "Familia", "Viajes"])),
       "la frase de Juan: «divídela en 3: trabajo, familia y viajes» → exactamente esas")
revisa(oye("divide Personas y familia por meses") == .cambio(.dividirPorMeses(categoria: "fab-personas")), "«divide por meses»")
revisa(oye("divide Paisajes por lugar") == .nada(V.porLugarTodavia), "«por lugar»: todavía no, y lo dice")
revisa(oye("no dividas Personas y familia por años") == .cambio(.sinDividir(categoria: "fab-personas")), "«no la dividas por años»")
revisa(oye("deja Personas sin dividir") == .cambio(.sinDividir(categoria: "fab-personas")), "«déjala sin dividir»")
revisa(oye("mueve Comida a Paisajes") == .cambio(.moverA(categoria: "fab-comida", dentroDe: "fab-paisajes")), "«mueve Comida a Paisajes»")
revisa(V.despues(.dividirSola(categoria: "fab-paisajes", partes: 3)) == V.Pendiente(categoria: "fab-paisajes", partes: 0, renombrar: true)
       && V.despues(.dividirEn(categoria: "u-spacio", nombres: ["A", "B"]))?.renombrar == true && V.despues(.renombrar(categoria: "u-spacio", nombre: "X")) == nil,
       "tras dividir en N, Alma espera si quiere cambiar algún nombre")
revisa(oye("Grow Epi Casa y Web", p4) == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Grow", "Epi", "Casa", "Web"])), "la respuesta: los 4 nombres")
revisa(oye("Grow, Epi", p4) == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Grow", "Epi"])), "si dice menos, se divide en los que dijo")
if case .pregunta = oye("Grow", p4) {} else { revisa(false, "un solo nombre: vuelve a preguntar") }
revisa(oye("divide Spacio AM en 3: Grow, Epi y Casa") == .cambio(.dividirEn(categoria: "u-spacio", nombres: ["Grow", "Epi", "Casa"])), "«en 3: Grow, Epi y Casa»")

// Juntar y deshacer
revisa(oye("Junta Comida con Paisajes") == .cambio(.juntar("fab-comida", en: "fab-paisajes")), "«junta Comida con Paisajes»")
revisa(oye("mete los videos dentro de otros") == .cambio(.juntar("fab-videos", en: "fab-otros")), "«mete los videos dentro de Otros»")
revisa(oye("comida júntala con paisajes") == .cambio(.juntar("fab-comida", en: "fab-paisajes")), "«Comida, júntala con Paisajes»")
revisa(oye("deshaz") == .deshacer && oye("Alma, déjalo como estaba") == .deshacer, "«deshaz» y «déjalo como estaba»")

// Lo que no se entiende: Alma lo dice y no cambia nada
revisa(oye("divide Vacaciones por años") == .nada("No encontré «Vacaciones» en tus categorías."), "una categoría que no existe: lo dice")
revisa(oye("qué bonito día") == .nada(V.ayuda), "lo que no es una orden: Alma dice qué puede hacer")
revisa(oye("") == .nada(V.ayuda), "nada dicho")

// Subcategorías: «2024 de personas»
var ed = e
ed.categorias.append(C.Categoria(id: "fab-personas·2024", nombre: "2024", deFabrica: false, padre: "fab-personas", tocada: true))
revisa(V.entender("a 2024 de personas llámalo Boda", ed) == .cambio(.renombrar(categoria: "fab-personas·2024", nombre: "Boda")), "una subcategoría por su nombre y el de arriba")
revisa(V.entender("divide personas por años", ed) == .cambio(.dividirPorAnios(categoria: "fab-personas")), "a puntos iguales, la de arriba")

// Después de «Así quedó: 2024 y 2025. ¿Quieres cambiar algún nombre?» (Juan, 18-dic-2026)
var es = e
if let i = es.categorias.firstIndex(where: { $0.id == "fab-paisajes" }) { es.categorias[i].reparto = .alma }
es.categorias.append(C.Categoria(id: "ps-1", nombre: "2024", deFabrica: true, padre: "fab-paisajes"))
es.categorias.append(C.Categoria(id: "ps-2", nombre: "2025", deFabrica: true, padre: "fab-paisajes"))
let pr = V.Pendiente(categoria: "fab-paisajes", partes: 0, renombrar: true)
revisa(V.entender("a la segunda llámala Viajes", es, pendiente: pr) == .cambio(.renombrar(categoria: "ps-2", nombre: "Viajes")), "«a la segunda llámala Viajes»")
revisa(V.entender("la primera ponle Playa", es, pendiente: pr) == .cambio(.renombrar(categoria: "ps-1", nombre: "Playa")), "«la primera, ponle Playa»")
revisa(V.entender("a la última llámala Boda", es, pendiente: pr) == .cambio(.renombrar(categoria: "ps-2", nombre: "Boda")), "«la última»")
revisa(V.entender("a 2025 llámala Viajes", es, pendiente: pr) == .cambio(.renombrar(categoria: "ps-2", nombre: "Viajes")), "o por su nombre")
revisa(V.entender("No, así está bien", es, pendiente: pr) == .nada(V.asiSeQueda) && V.entender("perfecto", es, pendiente: pr) == .nada(V.asiSeQueda),
       "«no, así está bien»: no cambia nada")
revisa(V.entender("qué bonito", es, pendiente: pr) == .pregunta(V.cualCambio, pendiente: pr), "si no se entiende cuál, Alma pregunta otra vez")
revisa(V.entender("saca 2024 de paisajes", es) == .cambio(.moverA(categoria: "ps-1", dentroDe: nil)), "«saca 2024 de Paisajes» (al primer nivel)")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
