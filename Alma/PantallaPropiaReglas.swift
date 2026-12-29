import Foundation

/// Las páginas de Spacio AM se ven como pantallas de la app, no como una web app (Juan, 12-dic-2026: «nunca se tiene que
/// ver, a menos de que estemos navegando, la barra de navegación donde se pone el URL. Siempre se tiene que ver Alma en el
/// app como si fuese nativo»). Antes la decidía una lista fija (Navegador.pantallasCompletas: el inicio y Health) y cada
/// página nueva del Hub (la Cocina, Música, Los 4, Agentes, la raíz) salía con la barra, la pestañita y el ✕. Ahora no hay
/// lista: toda página de Spacio AM (spacioam.com y *.spacioam.com, NavegadorReglas.esDeSpacio) es pantalla propia.
/// La barra sale solo en sitios de fuera, o cuando Juan la pide deslizando desde arriba (la franja de la hora).
/// `enInicio` sigue siendo solo el inicio (roca al centro, chat, voz, macros): esto decide únicamente el cromo.
/// Lógica pura: la prueba Pruebas/PantallaPropia (testflight.yml, «Probar las pantallas propias»).
enum PantallaPropiaReglas {

    /// ¿La dirección es una pantalla propia de la app (sin barra de dirección, sin pestañita)? La dirección vacía (la app
    /// todavía abriendo) también: así la barra no aparece un instante al arrancar. Lo que no es http/https (about:blank)
    /// no es de Spacio AM: lleva barra para poder escribir una dirección.
    static func propia(_ direccion: String) -> Bool {
        let d = direccion.trimmingCharacters(in: .whitespacesAndNewlines)
        if d.isEmpty { return true }
        guard let u = URL(string: d), let s = u.scheme?.lowercased(), s == "http" || s == "https" else { return false }
        return NavegadorReglas.esDeSpacio(u.host)
    }

    /// ¿Se ve el cromo de navegador (la barra o, escondida, su pestañita)? Fuera de Spacio AM, o si Juan la pidió.
    static func conBarra(direccion: String, pedida: Bool) -> Bool { pedida || !propia(direccion) }

    /// El ✕ (cerrar y volver al inicio) también es cromo: en el inicio nunca; en una pantalla propia, solo si la página no
    /// trae su roca (nunca una pantalla sin salida: las que la traen tienen su «‹ Volver» y la roca); fuera, tampoco (se sale
    /// desde la isla: navega).
    static func conCerrar(enInicio: Bool, propia: Bool, sinRoca: Bool) -> Bool { !enInicio && propia && sinRoca }

    /// El navegador con Alma en la isla (NavegadorIsla): toda página de fuera, también en blanco. Sus controles van abajo y
    /// arriba en la isla; nada flota encima de la página.
    static func navega(direccion: String, enInicio: Bool) -> Bool { !enInicio && !propia(direccion) }

    /// Hasta arriba, con la hora encima (Juan, 16-dic-2026: «Cuando estamos en las pruebas no aparece la pantalla completa...
    /// la batería y señal aparecen de otro fondo»). Fuera del inicio la página queda debajo de la hora y esa franja muestra
    /// el fondo de la app, no el de la página: varias páginas del Hub no manejan safe-area-inset-top. Llegan hasta arriba
    /// solo el inicio (enInicio) y las rutas de esta lista, que pintan su fondo hasta el borde y ya respetan la zona segura
    /// con env(safe-area-inset-top) (alma/prueba.html y el armazón js/sa-prueba.js). Una ruta nueva entra aquí solo si
    /// cumple eso. Con la barra a la vista (pedida o sitio de fuera), nunca.
    static let rutasHastaArriba = ["/alma/prueba.html"]
    static let hostHub = "hub.spacioam.com"
    static func hastaArriba(direccion: String, enInicio: Bool, pedida: Bool) -> Bool {
        if conBarra(direccion: direccion, pedida: pedida) { return false }
        if enInicio { return true }
        guard let u = URL(string: direccion.trimmingCharacters(in: .whitespacesAndNewlines)), u.host?.lowercased() == hostHub else { return false }
        return rutasHastaArriba.contains { NavegadorReglas.mismaRuta($0, u.path) }
    }

    /// ¿Cambió de página? (otro sitio u otra ruta; un #ancla o un ?parámetro no cuentan). La barra pedida se va al cambiar.
    static func otraPagina(_ a: String, _ b: String) -> Bool {
        let ua = URL(string: a), ub = URL(string: b)
        if ua?.host?.lowercased() != ub?.host?.lowercased() { return true }
        return !NavegadorReglas.mismaRuta(ua?.path ?? "", ub?.path ?? "")
    }
}
