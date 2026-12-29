// Pruebas de las pestañas como Safari y de Alma como navegador por defecto (Alma/PestanasReglas.swift, Juan 17-dic-2026).
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Alma/PestanasReglas.swift Pruebas/Pestanas/main.swift -o /tmp/pestanas && /tmp/pestanas
// Las corre el robot en cada PR (testflight.yml, «Probar las pestañas»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = PestanasReglas
let tope = NavegadorReglas.pestanasTope

// MARK: - Deslizar la barra

revisa(R.vecina(actual: 1, cuantas: 3, dx: -50, deNavegarTope: tope) == .ir(2), "dedo a la izquierda: entra la de la derecha")
revisa(R.vecina(actual: 2, cuantas: 3, dx: 50, deNavegarTope: tope) == .ir(1), "dedo a la derecha: entra la de la izquierda")
revisa(R.vecina(actual: 1, cuantas: 2, dx: 40, deNavegarTope: tope) == .ir(0), "de la primera de navegar se llega a la de Alma")
revisa(R.vecina(actual: 0, cuantas: 3, dx: 40, deNavegarTope: tope) == .quedarse, "antes de la de Alma no hay nada")
revisa(R.vecina(actual: 2, cuantas: 3, dx: -40, deNavegarTope: tope) == .nueva, "más allá de la última, una pestaña nueva (como Safari)")
revisa(R.vecina(actual: 0, cuantas: 1, dx: -40, deNavegarTope: tope) == .nueva, "solo con la de Alma, deslizar abre la primera de navegar")
revisa(R.vecina(actual: tope, cuantas: tope + 1, dx: -40, deNavegarTope: tope) == .quedarse, "con el tope lleno no se abre otra")
revisa(R.vecina(actual: 1, cuantas: 3, dx: 0, deNavegarTope: tope) == .quedarse, "sin moverse, nada")
revisa(R.vecina(actual: 5, cuantas: 3, dx: -40, deNavegarTope: tope) == .quedarse, "un índice que no existe no rompe")

revisa(R.alSoltar(actual: 1, cuantas: 3, dx: -150, velocidad: 0, ancho: 390, deNavegarTope: tope) == .ir(2), "un tercio del ancho cambia")
revisa(R.alSoltar(actual: 1, cuantas: 3, dx: -100, velocidad: -100, ancho: 390, deNavegarTope: tope) == .quedarse, "poco y lento vuelve con su resorte")
revisa(R.alSoltar(actual: 1, cuantas: 3, dx: -40, velocidad: -900, ancho: 390, deNavegarTope: tope) == .ir(2), "un tirón corto también cambia")
revisa(R.alSoltar(actual: 1, cuantas: 3, dx: -40, velocidad: 900, ancho: 390, deNavegarTope: tope) == .quedarse, "un tirón hacia el otro lado no cambia")
revisa(R.alSoltar(actual: 2, cuantas: 3, dx: -200, velocidad: 0, ancho: 390, deNavegarTope: tope) == .nueva, "soltar más allá de la última abre una nueva")
revisa(R.alSoltar(actual: 0, cuantas: 3, dx: 300, velocidad: 2000, ancho: 390, deNavegarTope: tope) == .quedarse, "sin vecina nunca cambia")

revisa(R.desplazo(dx: -120, hayVecina: true) == -120, "con vecina la página sigue al dedo")
revisa(abs(R.desplazo(dx: 120, hayVecina: false)) <= 30, "sin vecina, resistencia del borde (un cuarto)")
revisa(R.esDeLado(dx: 60, dy: 10), "de lado es de las pestañas")
revisa(!R.esDeLado(dx: 20, dy: 40), "de arriba abajo no")
revisa(!R.esDeLado(dx: 6, dy: 0), "un temblor del dedo no")

// MARK: - Cuadrícula y fila

revisa(R.columnas(ancho: 390) == 2, "teléfono: 2 columnas")
revisa(R.columnas(ancho: 820) == 3, "iPad de pie: 3 columnas")
revisa(R.columnas(ancho: 1180) == 4, "iPad acostado: 4 columnas")
revisa(!R.cierraDeslizando(indice: 0, dx: -400, velocidad: -2000, ancho: 170), "la de Alma no se cierra deslizando")
revisa(R.cierraDeslizando(indice: 2, dx: -80, velocidad: 0, ancho: 170), "dos quintos a la izquierda cierra la tarjeta")
revisa(!R.cierraDeslizando(indice: 2, dx: -40, velocidad: -100, ancho: 170), "poco no cierra")
revisa(!R.cierraDeslizando(indice: 2, dx: 120, velocidad: 0, ancho: 170), "a la derecha no cierra")
revisa(R.cierraDeslizando(indice: 2, dx: -30, velocidad: -900, ancho: 170), "un tirón a la izquierda cierra")
revisa(R.anchoEnFila(disponible: 900, cuantas: 3) == 260, "pocas pestañas: 260 como mucho")
revisa(R.anchoEnFila(disponible: 900, cuantas: 9) == 120, "muchas: 120 como poco (la fila se desliza)")
let medio = R.anchoEnFila(disponible: 900, cuantas: 5)
revisa(medio > 120 && medio < 260, "en medio se reparten")

// MARK: - Enlaces que llegan (navegador por defecto)

func ent(_ s: String) -> R.Entrante? { R.entrante(URL(string: s)!) }
revisa(ent("https://www.wikipedia.org/wiki/Guatemala") == .nueva(URL(string: "https://www.wikipedia.org/wiki/Guatemala")!), "un enlace web abre una pestaña nueva en esa dirección exacta")
revisa(ent("http://example.com/a?b=1#c") == .nueva(URL(string: "http://example.com/a?b=1#c")!), "http también, con su consulta y su ancla")
revisa(ent("https://hub.spacioam.com/alma/proyectos.html") == .enAlma(URL(string: "https://hub.spacioam.com/alma/proyectos.html")!), "una página de Spacio AM va a la pestaña de Alma")
revisa(ent("https://mi.spacioam.com/") == .enAlma(URL(string: "https://mi.spacioam.com/")!), "otra app de Spacio AM también")
revisa(ent("https://spacioam.com.evil.com/") == .nueva(URL(string: "https://spacioam.com.evil.com/")!), "un sitio que solo empieza igual no es de Spacio AM")
revisa(ent("javascript:alert(1)") == nil, "javascript: nunca")
revisa(ent("data:text/html,hola") == nil, "data: nunca")
revisa(ent("file:///etc/hosts") == nil, "file: nunca")
revisa(ent("alma://abrir?u=x") == nil, "alma:// va por su propio camino")
revisa(ent("https:///sin-sitio") == nil, "sin sitio, no")

// MARK: - Memoria

revisa(R.retomar(guardada: 2, deNavegar: 3) == 2, "se retoma la última que se usó")
revisa(R.retomar(guardada: 7, deNavegar: 3) == 3, "si ya no existe, la última de la lista")
revisa(R.retomar(guardada: nil, deNavegar: 2) == 2, "sin memoria, la última")
revisa(R.retomar(guardada: 1, deNavegar: 0) == nil, "sin pestañas de navegar, ninguna")

// MARK: - El inicio nunca vive en una pestaña de navegar (Juan, 24-dic-2026)

let ini = "https://hub.spacioam.com/alma/inicio.html", goo = "https://www.google.com/", air = "https://www.airbnb.com/hosting"
revisa(R.esInicio(ini) && R.esInicio("https://hub.spacioam.com/alma/inicio?ver=noti:1") && !R.esInicio("https://hub.spacioam.com/alma/progreso.html") && !R.esInicio(goo), "se reconoce el inicio, con o sin encargo")
revisa(R.restaurar([goo, ini, air], ultima: 3).urls == [goo, air] && R.restaurar([goo, ini, air], ultima: 3).ultima == 2, "al abrir la app, el inicio guardado se quita y la última sigue siendo la misma")
revisa(R.restaurar([goo, ini], ultima: 2).ultima == nil && R.restaurar([ini], ultima: 1).urls.isEmpty, "si la última era el inicio, ya no se retoma")
revisa(R.restaurar([goo, air], ultima: 1).ultima == 1 && R.restaurar([goo], ultima: 9).ultima == nil, "lo que estaba bien no cambia; un número que no existe no rompe")
revisa(R.paraNavegar([goo, air], ultima: 1) == 1, "«Navegación» vuelve a la última que se usó")
revisa(R.paraNavegar([goo, air, "https://hub.spacioam.com/"], ultima: 3) == 2, "si la última es de Spacio AM, abre la más reciente de afuera")
revisa(R.paraNavegar([ini], ultima: 1) == nil && R.paraNavegar([], ultima: nil) == nil, "sin ninguna de afuera, una nueva con Google")
revisa(R.paraNavegar([goo, air], ultima: nil) == 2, "sin memoria, la más reciente")

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nPestañas: todo bien")
