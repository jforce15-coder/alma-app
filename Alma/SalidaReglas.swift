import Foundation

/// Ninguna pantalla sin salida (Juan, 31-dic-2026: «El navegador se quedó atorado… hay pantallas como el Hub… donde no permite
/// volver a la pantalla de inicio de ninguna forma, ni abrir nuevas pestañas»). La garantía: en toda pantalla que no sea el
/// inicio hay siempre una forma de volver al inicio y, en una pestaña de navegar, de ver las pestañas y abrir otra. No depende
/// de que la página conteste ni de que haya cargado: la pone la app.
///
/// Lo que la rompía: la app daba por hecho que una página de Spacio AM con la roca ya traía salida (la raíz del Hub trae la roca
/// y no la casita), que una dirección vacía era el inicio, que un cursor en un campo era un teclado abierto (escondía la barra) y
/// que la última pestaña siempre servía. ContentView, Navegador y PestanasVista dibujan con estas mismas funciones.
/// Lógica pura: Pruebas/Salida recorre todas las combinaciones y falla si alguna se queda sin salida.
enum SalidaReglas {

    // MARK: - Por qué una pestaña no abrió

    enum Motivo: String, CaseIterable {
        /// Pasó `tarda` y todavía no llega nada (sigue cargando: si llega, el aviso se va solo).
        case tarda
        case sinInternet, fallo, detenida
        /// iOS cerró su proceso y volver a abrirla lo repetiría (ProcesoMuertoReglas).
        case seCayo
        /// Falló las últimas veces: no se vuelve a cargar sola.
        case variasVeces
        /// Una descarga, u otra app que quiso abrir.
        case noEsPagina
        case noSegura
        /// Sin haber abierto, manda al inicio de Alma: tocar el Navegador devolvía al inicio una y otra vez.
        case alInicio
    }
    /// Cuánto se espera una página que no ha mostrado nada, antes de decirlo (s).
    static let tarda = 8.0

    static func titulo(_ sitio: String, _ m: Motivo) -> String {
        let s = sitio.isEmpty ? "Esta página" : sitio
        return m == .tarda ? s + " todavía no abre" : s + " no abrió"
    }
    static func texto(_ m: Motivo) -> String {
        switch m {
        case .tarda: return "Sigo esperando. Puede ser la página o el internet."
        case .sinInternet: return "No hay internet en este momento."
        case .fallo: return "Puede ser la página o el internet. No se perdió."
        case .detenida: return "Se detuvo antes de abrir."
        case .seCayo: return "Se cerró sola. Puede que pese mucho para el teléfono."
        case .variasVeces: return "Tampoco abrió las últimas veces, así que no la volví a cargar sola."
        case .noEsPagina: return "No es una página que se pueda ver aquí: es un archivo o quiso abrir otra app."
        case .noSegura: return "No parece segura y la detuve."
        case .alInicio: return "Esa página manda de vuelta al inicio de Alma."
        }
    }
    static func motivo(dominio: String, codigo: Int) -> Motivo {
        if dominio == "WebKitErrorDomain", codigo == 102 { return .noEsPagina }
        if dominio == NSURLErrorDomain, codigo == NSURLErrorCancelled { return .detenida }
        if dominio == NSURLErrorDomain, codigo == NSURLErrorNotConnectedToInternet { return .sinInternet }
        return .fallo
    }
    /// Una pestaña que todavía no abrió y va sola hacia el inicio: se queda y lo dice. Un enlace que tocó Juan sí va.
    static func rebota(vacia: Bool, tocado: Bool) -> Bool { vacia && !tocado }

    // MARK: - Las veces que falló (se guardan con las pestañas, por dirección)

    static let maximo = 2
    /// ¿Se carga sola al abrirla? Con dos fallas seguidas, no: espera «Probar otra vez».
    static func cargaSola(_ fallas: Int?) -> Bool { (fallas ?? 0) < maximo }
    /// Se cuenta al empezar, por si la app se cierra con la página trabada; al entrar se borra.
    static func suma(_ f: [String: Int], _ url: String) -> [String: Int] {
        var f = f; f[url] = min(maximo, (f[url] ?? 0) + 1); return f
    }
    /// Sin internet no es culpa de la página: esa vez no cuenta.
    static func resta(_ f: [String: Int], _ url: String) -> [String: Int] {
        var f = f; let n = (f[url] ?? 0) - 1; f[url] = n > 0 ? n : nil; return f
    }
    static func soloAbiertas(_ f: [String: Int], _ urls: [String]) -> [String: Int] { f.filter { urls.contains($0.key) } }

    // MARK: - El botón Navegador

    enum AlNavegador: Equatable {
        case ir(Int)
        /// La que tocaba no abrió: la lista de pestañas, con su aviso arriba.
        case lista(Int)
        case nueva
    }
    /// urls y motivos: las de navegar, en orden. Siempre lleva a algo que se puede usar.
    static func alNavegador(_ urls: [String], motivos: [Motivo?], ultima: Int?) -> AlNavegador {
        guard let i = PestanasReglas.paraNavegar(urls, ultima: ultima) else { return .nueva }
        return motivos.indices.contains(i - 1) && motivos[i - 1] != nil ? .lista(i) : .ir(i)
    }

    // MARK: - Qué hay en la pantalla

    struct Pantalla: Equatable {
        var direccion = ""
        /// La pestaña de Alma (la 0); si no, una de navegar.
        var deAlma = true
        var motivo: Motivo?
        /// La página contestó que trae su propia salida a la vista (jsCasita).
        var casita = false
        /// Corre un video que pide toda la pantalla (VideoCompletoReglas).
        var video = false
        /// El cursor está en un campo de la página · se escribe en un campo de la app · el teclado de la pantalla está arriba.
        var campo = false, escribiendo = false, teclado = false
        /// El cuadro de la barra de abajo, abierto · el panel de la isla, abierto.
        var cuadro = false, panel = false
        var privada = false, prestada = false
    }

    /// El inicio de verdad: su página, en la pestaña de Alma. Health, una dirección vacía o cualquier cosa en una pestaña de
    /// navegar no lo son: necesitan salida.
    static func esElInicio(direccion: String, deAlma: Bool) -> Bool { deAlma && PestanasReglas.esInicio(direccion) }
    private static func enCasa(_ p: Pantalla) -> Bool { esElInicio(direccion: p.direccion, deAlma: p.deAlma) }

    static func navega(_ p: Pantalla) -> Bool { PantallaPropiaReglas.navega(direccion: p.direccion, enInicio: enCasa(p)) }
    /// ¿Se quitan las barras por un video? Nunca con algo pendiente ni con una página que no abrió.
    static func llena(_ p: Pantalla) -> Bool {
        p.video && navega(p) && p.motivo == nil && !p.privada && !p.prestada && !p.campo && !p.escribiendo && !p.teclado && !p.cuadro && !p.panel
    }
    /// La barra de abajo del navegador. Se aparta solo si el teclado está arriba de verdad: muchas páginas ponen solas el cursor
    /// en un campo (entrar, buscar) y iOS no abre el teclado; ahí la barra se queda.
    static func barra(_ p: Pantalla) -> Bool { navega(p) && (p.cuadro || !((p.campo || p.escribiendo) && p.teclado)) }
    /// El control chico, arriba a la izquierda, en una página de Spacio AM (ahí nunca va la barra con la dirección; Juan,
    /// 12-dic-2026): la casita y las pestañas. En una pestaña de navegar, siempre; en la de Alma, si la página no trae la suya.
    static func flota(_ p: Pantalla) -> Bool { !enCasa(p) && !navega(p) && !(p.deAlma && p.casita && p.motivo == nil) }

    /// Por dónde se sale.
    enum Via: Equatable {
        case yaEsta          // el inicio
        case barra, flota, panel
        case isla            // con el teclado arriba: la isla se toca y su panel trae Inicio y Pestañas
        case laPagina        // la casita de la propia página, que contestó que la tiene
        case unToque         // escribiendo en el cuadro de abajo: su × (o tocar afuera) devuelve la barra
        case orillas         // un video a pantalla completa: tocar una orilla devuelve las barras
    }
    static func alInicio(_ p: Pantalla) -> Via? {
        if enCasa(p) { return .yaEsta }
        if flota(p) { return .flota }
        guard navega(p) else { return p.casita ? .laPagina : nil }
        if llena(p) { return .orillas }
        if p.panel { return .panel }
        if p.cuadro { return .unToque }
        return barra(p) ? .barra : .isla
    }
    /// Ver las pestañas y abrir otra. En la pestaña de Alma con su casita, desde el inicio (el botón Navegador).
    static func aPestanas(_ p: Pantalla) -> Via? { alInicio(p) }

    // MARK: - La casita de la página

    /// ¿La página trae su salida? La casita del Hub (.sa-inicio, .github/boton-inicio.js; la esconde solo
    /// debajo de una hoja suya, que trae su ✕), el «Salir de la prueba» o el enlace de
    /// una prueba que ya no está. Que traiga la roca no cuenta: la raíz del Hub la trae y no tiene cómo volver.
    static let jsCasita = "(function(){var v=document.getElementById('pp-ini');return !!document.querySelector('.sa-inicio,.sap-atras')||!!(v&&v.getClientRects().length)})()"
    /// Lo que se le da a la página para mostrar la suya antes de poner la de la app (s): así no parpadea al entrar.
    static let gracia = 1.5
    static func casita(contesto: Bool, hace: Double) -> Bool { contesto || hace < gracia }
    /// Cuánto falta para volver a preguntar: seguido al entrar; después, cada tanto, por si la página se traba.
    static func otraVez(hace: Double) -> Double { hace < 4 ? 0.4 : 5 }

    // MARK: - Avisos que una página repite

    /// alert() en bucle deja la app detrás de un aviso que nunca se acaba. Al tercero seguido del mismo sitio, el aviso trae cómo
    /// callarla; callada, se le contesta sola que no, hasta que cambie de sitio.
    struct Dialogos: Equatable {
        enum Que: Equatable { case mostrar, conCallar, callada }
        static let seguidos = 3, ventana = 20.0
        private(set) var sitio = "", callada = false
        private var veces: [Double] = []
        mutating func llega(_ s: String, ahora: Double) -> Que {
            if s != sitio { self = Dialogos(); sitio = s }
            if callada { return .callada }
            veces = veces.filter { ahora - $0 < Dialogos.ventana } + [ahora]
            return veces.count >= Dialogos.seguidos ? .conCallar : .mostrar
        }
        mutating func callar() { callada = true }
    }
}
