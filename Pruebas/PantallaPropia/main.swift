// Pruebas de las pantallas propias (Alma/PantallaPropiaReglas.swift): toda página de Spacio AM se ve como la app, sin barra
// de dirección, sin pestañita y sin ✕ (Juan, 12-dic-2026). Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/NavegadorReglas.swift Alma/BloqueoReglas.swift Alma/PantallaPropiaReglas.swift Pruebas/PantallaPropia/main.swift -o /tmp/pantalla-propia && /tmp/pantalla-propia
// Las corre el robot en cada PR (testflight.yml, «Probar las pantallas propias»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PantallaPropiaReglas

// Sin barra: toda página de Spacio AM, sin lista
do {
    for d in ["https://hub.spacioam.com/alma/inicio.html", "https://hub.spacioam.com/alma/cocina.html", "https://hub.spacioam.com/alma/musica-estudio.html",
              "https://hub.spacioam.com/alma/los4.html", "https://hub.spacioam.com/alma/agentes.html", "https://hub.spacioam.com/", "https://hub.spacioam.com",
              "https://hola.spacioam.com/", "https://spacioam.com/", "https://HUB.SpacioAM.com/alma/cocina?x=1#a", "http://hub.spacioam.com/health/",
              "https://una-pagina-nueva.spacioam.com/lo/que/sea.html"] {
        revisa(P.propia(d), "\(d) → sin barra")
        revisa(!P.conBarra(direccion: d, pedida: false), "\(d) → sin cromo de navegador")
    }
    revisa(P.propia("") && P.propia("  "), "dirección vacía (la app abriendo) → sin barra")
}

// Con barra: sitios de fuera
do {
    for d in ["https://www.google.com/", "https://google.com/search?q=spacioam.com", "https://pedidosya.com.gt/", "https://hub.spacioam.com.otro.com/",
              "https://spacioam.co/", "https://nospacioam.com/", "about:blank", "data:text/html,hola", "file:///tmp/a.html"] {
        revisa(!P.propia(d), "\(d) → con barra")
        revisa(P.conBarra(direccion: d, pedida: false), "\(d) → con cromo de navegador")
    }
}

// Juan la pide deslizando desde arriba: sale en cualquier pantalla
do {
    revisa(P.conBarra(direccion: "https://hub.spacioam.com/alma/cocina.html", pedida: true), "en la Cocina, deslizando desde arriba sale la barra")
    revisa(P.conBarra(direccion: "https://hub.spacioam.com/alma/inicio.html", pedida: true), "en el inicio, deslizando desde arriba sale la barra")
    revisa(P.conBarra(direccion: "https://www.google.com/", pedida: true), "fuera, la barra sigue")
}

// El ✕: nunca una pantalla sin salida
do {
    revisa(!P.conCerrar(enInicio: true, propia: true, sinRoca: false), "en el inicio no hay ✕")
    revisa(!P.conCerrar(enInicio: true, propia: true, sinRoca: true), "en el inicio no hay ✕ aunque falte la roca")
    revisa(!P.conCerrar(enInicio: false, propia: true, sinRoca: false), "página de Spacio AM con su roca: sin ✕ (tiene «‹ Volver» y la roca)")
    revisa(P.conCerrar(enInicio: false, propia: true, sinRoca: true), "página de Spacio AM sin roca: queda el ✕")
    revisa(!P.conCerrar(enInicio: false, propia: false, sinRoca: false), "sitio de fuera: sin ✕ encima de la página (se sale desde la isla)")
    revisa(P.navega(direccion: "https://es.airbnb.com/", enInicio: false) && P.navega(direccion: "about:blank", enInicio: false), "fuera o en blanco: el navegador con su isla")
    revisa(!P.navega(direccion: "https://hub.spacioam.com/alma/cocina.html", enInicio: false) && !P.navega(direccion: "", enInicio: false) && !P.navega(direccion: "https://www.google.com/", enInicio: true), "en Spacio AM y al abrir, no")
}

// La barra pedida se va al cambiar de página, no con un #ancla o un ?parámetro
do {
    let cocina = "https://hub.spacioam.com/alma/cocina.html"
    revisa(!P.otraPagina(cocina, cocina + "#paso-3"), "un #ancla es la misma página")
    revisa(!P.otraPagina(cocina, "https://hub.spacioam.com/alma/cocina?receta=1"), "con o sin «.html» y con ?parámetro es la misma página")
    revisa(P.otraPagina(cocina, "https://hub.spacioam.com/alma/los4.html"), "otra ruta es otra página")
    revisa(P.otraPagina(cocina, "https://www.google.com/"), "otro sitio es otra página")
    revisa(P.otraPagina("", cocina), "de vacía a una página es otra página")
}

// Hasta arriba con la hora encima (Juan, 16-dic-2026: en las pruebas la batería y la señal salían sobre otro fondo)
do {
    let prueba = "https://hub.spacioam.com/alma/prueba.html?id=pjabc123"
    revisa(P.hastaArriba(direccion: prueba, enInicio: false, pedida: false), "la prueba llega hasta arriba")
    revisa(P.hastaArriba(direccion: "https://HUB.spacioam.com/alma/prueba.html#x", enInicio: false, pedida: false), "la prueba, con mayúsculas y #ancla, también")
    revisa(P.hastaArriba(direccion: "https://hub.spacioam.com/alma/inicio.html?prueba=pv:1", enInicio: true, pedida: false), "el inicio (con ?prueba=) llega hasta arriba")
    revisa(P.hastaArriba(direccion: "", enInicio: true, pedida: false), "la app abriendo (inicio) llega hasta arriba, como antes")
    revisa(!P.hastaArriba(direccion: prueba, enInicio: false, pedida: true), "con la barra pedida, la prueba queda bajo la hora")
    revisa(!P.hastaArriba(direccion: "https://hub.spacioam.com/alma/inicio.html", enInicio: true, pedida: true), "con la barra pedida, el inicio tampoco")
    for d in ["https://hub.spacioam.com/alma/cocina.html", "https://hub.spacioam.com/alma/los4.html", "https://hub.spacioam.com/",
              "https://hola.spacioam.com/alma/prueba.html", "https://www.google.com/alma/prueba.html", "https://hub.spacioam.com/alma/prueba-vieja.html"] {
        revisa(!P.hastaArriba(direccion: d, enInicio: false, pedida: false), "\(d) → bajo la hora, como estaba")
    }
    revisa(P.rutasHastaArriba == ["/alma/prueba.html"], "la lista de rutas hasta arriba es corta y explícita")
}

// En el código: la barra ya no depende de la lista fija del inicio
do {
    let vista = (try? String(contentsOfFile: "Alma/ContentView.swift", encoding: .utf8)) ?? ""   // corre desde la raíz del repo
    revisa(vista.contains("PantallaPropiaReglas.conBarra(direccion: nav.direccion, pedida: nav.barraPedida)"), "ContentView decide la barra con PantallaPropiaReglas.conBarra")
    revisa(vista.contains("PantallaPropiaReglas.conCerrar(enInicio: nav.enInicio, propia: nav.pantallaPropia, sinRoca: nav.webSinRoca)"), "ContentView decide el ✕ con PantallaPropiaReglas.conCerrar")
    revisa(!vista.contains("limpio: Bool { nav.enInicio"), "el modo limpio ya no sale de enInicio (la lista fija)")
    revisa(vista.contains("PantallaPropiaReglas.hastaArriba(direccion: nav.direccion, enInicio: nav.enInicio, pedida: nav.barraPedida)"), "ContentView decide hasta arriba con PantallaPropiaReglas.hastaArriba")
    revisa(!vista.contains("nav.enInicio && limpio"), "hasta arriba ya no es solo el inicio (la vista no lo decide sola)")
}

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nTodo bien")
