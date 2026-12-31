import Foundation

// Ninguna pantalla sin salida (Alma/SalidaReglas.swift; Juan, 31-dic-2026). La corre testflight.yml, «Probar la salida».
typealias S = SalidaReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { if !ok { fallos += 1; print("  FALLA  " + que) } else { print("  ok     " + que) } }

let ini = "https://hub.spacioam.com/alma/inicio.html", hub = "https://hub.spacioam.com/", goo = "https://www.google.com/", noCarga = "https://no-carga.ejemplo.com/entrar"

// MARK: - Todas las combinaciones

let direcciones = ["", "about:blank", "no es una dirección", ini, ini + "?ver=noti:1", hub, "https://hub.spacioam.com/index.html", "https://hub.spacioam.com/health/",
                   "https://hub.spacioam.com/alma/progreso.html", "https://hub.spacioam.com/alma/prueba.html?id=pv:1", "https://hub.spacioam.com/no-existe",
                   "https://hola.spacioam.com/", "https://spacioam.com/", goo, noCarga, "http://ejemplo.com/a?b=1#c"]
let si_no = [false, true]
/// `f` con cada pantalla posible. El motivo cuenta como «hay o no hay»: que los demás dan lo mismo se revisa aparte.
func recorre(_ f: (S.Pantalla) -> Void) {
    for dir in direcciones { for deAlma in si_no { for m in [nil, S.Motivo.tarda, S.Motivo.seCayo] as [S.Motivo?] { for casita in si_no {
        for bits in 0..<256 {
            let b = { (i: Int) -> Bool in (bits & (1 << i)) != 0 }
            f(S.Pantalla(direccion: dir, deAlma: deAlma, motivo: m, casita: casita, video: b(0), campo: b(1), escribiendo: b(2),
                         teclado: b(3), cuadro: b(4), panel: b(5), privada: b(6), prestada: b(7)))
        }
    }}}}
}

/// ¿Esa vía está de verdad en la pantalla? Se comprueba aparte de quien la eligió.
func seVe(_ v: S.Via, _ p: S.Pantalla) -> Bool {
    switch v {
    case .yaEsta: return p.deAlma && PestanasReglas.esInicio(p.direccion)
    case .barra: return S.barra(p) && !S.llena(p)
    case .flota: return S.flota(p)
    case .panel: return S.navega(p) && p.panel
    case .isla: return S.navega(p) && !S.llena(p) && p.teclado   // con el teclado arriba, la isla sigue a la vista
    case .laPagina: return p.casita && p.deAlma && !S.navega(p)
    case .unToque: return p.cuadro && S.barra(p)
    case .orillas: return S.llena(p)
    }
}
var cuantas = 0
var mal: [String: (n: Int, primera: S.Pantalla)] = [:]
func pide(_ ok: Bool, _ que: String, _ p: S.Pantalla) { if !ok { mal[que] = ((mal[que]?.n ?? 0) + 1, mal[que]?.primera ?? p) } }
let reglas = ["toda pantalla tiene cómo volver al inicio", "en una pestaña de navegar, siempre se ven las pestañas y se puede abrir otra",
              "sin teclado arriba, la barra del navegador nunca se quita (ni con un cursor puesto por la página)",
              "una página que no abrió nunca se queda con toda la pantalla", "la salida de una página de Spacio AM es el control chico, nunca la barra con la dirección",
              "en el inicio no se pone nada encima"]
recorre { p in
    cuantas += 1
    let navega = S.navega(p), barra = S.barra(p), flota = S.flota(p), via = S.alInicio(p), aLista = S.aPestanas(p)
    pide(via.map { seVe($0, p) } ?? false, reglas[0], p)
    if !p.deAlma { pide(aLista.map { seVe($0, p) && $0 != .yaEsta && $0 != .laPagina } ?? false, reglas[1], p) }
    if navega && !p.teclado { pide(barra, reglas[2], p) }
    if navega && !p.teclado && p.motivo != nil { pide(via != .orillas, reglas[3], p) }
    if flota { pide(!navega && !PantallaPropiaReglas.conBarra(direccion: p.direccion, pedida: false), reglas[4], p) }
    if p.deAlma && PestanasReglas.esInicio(p.direccion) { pide(!flota && !barra, reglas[5], p) }
}
revisa(cuantas == direcciones.count * 2 * 3 * 2 * 256, "se recorrieron \(cuantas) pantallas")
for r in reglas { revisa(mal[r] == nil, r + (mal[r].map { " (\($0.n) no; la primera: \($0.primera))" } ?? "")) }
for m in S.Motivo.allCases {
    revisa([hub, noCarga].allSatisfy { u in si_no.allSatisfy { a in
        S.alInicio(S.Pantalla(direccion: u, deAlma: a, motivo: m)) == S.alInicio(S.Pantalla(direccion: u, deAlma: a, motivo: .tarda))
    } }, "con «\(m.rawValue)» se sale igual")
}

// MARK: - Cómo era: la misma vuelta encuentra las pantallas sin salida (si esto deja de fallar, la prueba no sirve)

/// Antes: el ✕ solo si la página decía que no traía la roca; la barra se iba con un campo activo; vacía o Health eran «el inicio».
func antesSalia(_ p: S.Pantalla, conRoca: Bool) -> Bool {
    let ruta = URL(string: p.direccion)?.path ?? ""
    let enInicio = p.direccion.isEmpty || PestanasReglas.esInicio(p.direccion) || (p.direccion.contains("hub.spacioam.com") && ruta.hasPrefix("/health"))
    if S.esElInicio(direccion: p.direccion, deAlma: p.deAlma) { return true }
    if PantallaPropiaReglas.navega(direccion: p.direccion, enInicio: enInicio) { return p.cuadro || !(p.campo || p.escribiendo) || p.teclado || p.panel }
    return p.casita || (!enInicio && !conRoca)
}
revisa(!antesSalia(S.Pantalla(direccion: hub), conRoca: true), "antes: la raíz del Hub, con la roca y sin casita, no tenía salida")
revisa(!antesSalia(S.Pantalla(direccion: ""), conRoca: true), "antes: una página de Spacio AM que no cargó (dirección vacía) no tenía salida")
revisa(!antesSalia(S.Pantalla(direccion: noCarga, deAlma: false, campo: true), conRoca: false), "antes: un cursor puesto por la página, sin teclado, quitaba la barra")
revisa(S.alInicio(S.Pantalla(direccion: hub)) == .flota && S.alInicio(S.Pantalla(direccion: "")) == .flota, "ahora: las dos llevan la casita y las pestañas")
revisa(S.alInicio(S.Pantalla(direccion: noCarga, deAlma: false, campo: true)) == .barra, "ahora: la barra se queda")
revisa(S.alInicio(S.Pantalla(direccion: noCarga, deAlma: false, campo: true, teclado: true)) == .isla, "con el teclado arriba, la barra se aparta y queda la isla")
revisa(S.alInicio(S.Pantalla(direccion: "https://hub.spacioam.com/alma/progreso.html", casita: true)) == .laPagina, "una página con su casita: no se pone otra encima")
revisa(S.flota(S.Pantalla(direccion: "https://hub.spacioam.com/alma/progreso.html", deAlma: false, casita: true)), "en una pestaña de navegar sí, aunque traiga la suya: la de la página no lleva a las pestañas")
revisa(S.flota(S.Pantalla(direccion: "https://hub.spacioam.com/health/")), "Health que no contesta también")

// MARK: - La casita de la página

revisa(S.casita(contesto: false, hace: 0.2) && !S.casita(contesto: false, hace: S.gracia) && S.casita(contesto: true, hace: 60), "un momento para mostrar la suya; si no la dice, la pone la app")
revisa(S.gracia <= 2 && S.otraVez(hace: 0) < S.gracia && S.otraVez(hace: 30) >= 5, "pregunta seguido al entrar y después cada tanto")
revisa(S.jsCasita.contains(".sa-inicio") && !S.jsCasita.contains("sa-nav"), "traer la roca no es traer salida")

// MARK: - El botón Navegador

let urls = [goo, noCarga]
revisa(S.alNavegador(urls, motivos: [nil, nil], ultima: 2) == .ir(2), "la última que se usó")
for m in S.Motivo.allCases { revisa(S.alNavegador(urls, motivos: [nil, m], ultima: 2) == .lista(2), "la última no abrió (\(m.rawValue)): la lista, con su aviso") }
revisa(S.alNavegador(urls, motivos: [.fallo, nil], ultima: 2) == .ir(2), "si la que falló es otra, no estorba")
revisa(S.alNavegador([], motivos: [], ultima: nil) == .nueva && S.alNavegador([ini], motivos: [nil], ultima: 1) == .nueva, "sin ninguna de afuera: una con Google")
revisa(S.alNavegador(urls, motivos: [], ultima: 2) == .ir(2), "sin motivos no rompe")

// MARK: - Por qué no abrió

revisa(S.motivo(dominio: NSURLErrorDomain, codigo: NSURLErrorNotConnectedToInternet) == .sinInternet, "sin internet")
revisa(S.motivo(dominio: NSURLErrorDomain, codigo: NSURLErrorTimedOut) == .fallo && S.motivo(dominio: "WebKitErrorDomain", codigo: 102) == .noEsPagina
       && S.motivo(dominio: NSURLErrorDomain, codigo: NSURLErrorCancelled) == .detenida, "tardó, era un archivo o se detuvo")
for m in S.Motivo.allCases {
    let t = S.titulo("ejemplo.com", m), x = S.texto(m)
    revisa(t.hasPrefix("ejemplo.com ") && x.hasSuffix(".") && x.count <= 80, "«\(t)»: \(x)")
}
revisa(S.titulo("", .fallo) == "Esta página no abrió", "sin sitio, también se entiende")
revisa(S.rebota(vacia: true, tocado: false) && !S.rebota(vacia: true, tocado: true) && !S.rebota(vacia: false, tocado: false), "solo se queda la que manda al inicio sin haber abierto")
revisa(S.tarda >= 5 && S.tarda <= 10, "unos segundos")

// MARK: - Las veces que falló

var f = S.suma([:], noCarga)
revisa(S.cargaSola(nil) && S.cargaSola(f[noCarga]), "una falla: se intenta otra vez")
f = S.suma(f, noCarga)
revisa(!S.cargaSola(f[noCarga]) && S.cargaSola(f[goo]), "dos seguidas: no se carga sola; las demás, sí")
revisa(S.suma(f, noCarga)[noCarga] == S.maximo, "no crece sin fin")
revisa(S.resta(S.suma([:], noCarga), noCarga).isEmpty && S.resta([:], noCarga).isEmpty, "sin internet no cuenta")
revisa(S.soloAbiertas(f, [goo]).isEmpty && S.soloAbiertas(f, [noCarga]) == f, "de una pestaña cerrada no se guarda nada")

// MARK: - Avisos en bucle

var d = S.Dialogos()
revisa(d.llega("a.com", ahora: 0) == .mostrar && d.llega("a.com", ahora: 1) == .mostrar && d.llega("a.com", ahora: 2) == .conCallar, "al tercero seguido trae cómo callarla")
d.callar()
revisa(d.llega("a.com", ahora: 3) == .callada && d.llega("a.com", ahora: 900) == .callada, "callada, no vuelve a tapar la pantalla")
revisa(d.llega("b.com", ahora: 901) == .mostrar, "otro sitio sí puede avisar")
var lento = S.Dialogos()
revisa((0..<6).allSatisfy { lento.llega("a.com", ahora: Double($0) * 30) == .mostrar }, "avisos de vez en cuando: como siempre")

// MARK: - En el código: se dibuja con estas mismas reglas

func lee(_ a: String) -> String { (try? String(contentsOfFile: a, encoding: .utf8)) ?? "" }   // corre desde la raíz del repo
let vista = lee("Alma/ContentView.swift"), nav = lee("Alma/Navegador.swift"), isla = lee("Alma/NavegadorIsla.swift")
revisa(vista.contains("var conAbajo: Bool { SalidaReglas.barra(salida) }"), "la barra de abajo")
revisa(vista.contains("if SalidaReglas.flota(salida) {") && vista.contains("BotonPestanas(flota: true)"), "el control chico, con la casita y las pestañas")
revisa(vista.contains("NoAbrioAqui {") && lee("Alma/PestanasVista.swift").contains("NoAbrioEnLista {"), "el aviso, en la pestaña y en la lista")
revisa(isla.contains("accion(\"Pestañas\"") && isla.contains("accion(\"Inicio\""), "el panel de la isla lleva a los dos")
revisa(nav.contains("switch SalidaReglas.alNavegador(") && nav.contains("guard actual == 0 else { return false }"), "el botón Navegador, y ninguna pestaña de navegar cuenta como el inicio")

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nLa salida: todo bien")
