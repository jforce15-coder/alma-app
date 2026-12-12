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
    revisa(P.conCerrar(enInicio: false, propia: false, sinRoca: false), "sitio de fuera: el ✕ como siempre")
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

// En el código: la barra ya no depende de la lista fija del inicio
do {
    let vista = (try? String(contentsOfFile: "Alma/ContentView.swift", encoding: .utf8)) ?? ""   // corre desde la raíz del repo
    revisa(vista.contains("PantallaPropiaReglas.conBarra(direccion: nav.direccion, pedida: nav.barraPedida)"), "ContentView decide la barra con PantallaPropiaReglas.conBarra")
    revisa(vista.contains("PantallaPropiaReglas.conCerrar(enInicio: nav.enInicio, propia: nav.pantallaPropia, sinRoca: nav.webSinRoca)"), "ContentView decide el ✕ con PantallaPropiaReglas.conCerrar")
    revisa(!vista.contains("limpio: Bool { nav.enInicio"), "el modo limpio ya no sale de enInicio (la lista fija)")
}

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nTodo bien")
