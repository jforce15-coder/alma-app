import Foundation

/// Las pestañas del Navegador de Alma como las de Safari (Juan, 17-dic-2026: «las pestañas me gustaría que las manejáramos
/// como lo maneja Safari para hacer sus cambios de pestañas») y Alma como navegador por defecto.
/// Sin iOS ni WebKit: se prueban solas (Pruebas/Pestanas). Las usan Navegador.swift, PestanasVista.swift y AlmaApp.swift.
///
/// El orden es el de siempre: la 0 es la pestaña de Alma (el inicio y las apps de Spacio AM; no se cierra) y después las de
/// navegar (NavegadorReglas.pestanasTope como mucho). En el iPhone se cambia deslizando la barra de dirección; en el iPad,
/// además, con la fila de pestañas de arriba; en los dos, con la cuadrícula del botón de pestañas.
///
/// Dónde trabaja cada quien (para que las pestañas no rompan a nadie):
///  · Juan, la navegación por voz (NavegadorVoz, Decisión 084), las Manos de Alma y la Macro: la pestaña que se ve.
///  · Una página de Spacio AM que llega (conversación, prueba, control): la pestaña de Alma (Navegador.cargarEnAlma).
///  · Un enlace web que llega de otra app (Alma como navegador por defecto): una pestaña nueva, como Safari.
///  · Los 4 en sus Sesiones: sus propias pestañas de agente (SesionAgente.swift), que no salen en esta lista ni se cambian
///    con estos gestos.
enum PestanasReglas {

    // MARK: - Deslizar la barra (iPhone)

    /// A dónde lleva soltar la barra después de deslizarla.
    enum Soltar: Equatable {
        case quedarse
        case ir(Int)
        case nueva
    }

    /// Qué pestaña entra por el lado hacia donde se desliza: dedo a la izquierda (dx < 0) = la de la derecha; a la derecha
    /// = la de la izquierda. Más allá de la última entra una pestaña nueva (si cabe); antes de la de Alma, nada.
    static func vecina(actual: Int, cuantas: Int, dx: Double, deNavegarTope: Int) -> Soltar {
        guard cuantas > 0, actual >= 0, actual < cuantas, dx != 0 else { return .quedarse }
        if dx < 0 {
            if actual + 1 < cuantas { return .ir(actual + 1) }
            return cuantas - 1 < deNavegarTope ? .nueva : .quedarse
        }
        return actual > 0 ? .ir(actual - 1) : .quedarse
    }

    /// Se cambia si se deslizó más de un tercio del ancho, o rápido (un tirón) hacia el mismo lado.
    static let fraccion = 0.33
    static let tiron = 600.0   // puntos por segundo
    static func alSoltar(actual: Int, cuantas: Int, dx: Double, velocidad: Double, ancho: Double, deNavegarTope: Int) -> Soltar {
        let v = vecina(actual: actual, cuantas: cuantas, dx: dx, deNavegarTope: deNavegarTope)
        guard v != .quedarse, ancho > 0 else { return .quedarse }
        let lejos = abs(dx) >= ancho * fraccion
        let rapido = abs(velocidad) >= tiron && (velocidad < 0) == (dx < 0)
        return lejos || rapido ? v : .quedarse
    }

    /// Lo que se mueve la página con el dedo: igual al dedo si hay vecina; sin vecina, con resistencia (como el borde de
    /// Safari), nunca más de un cuarto de lo que va el dedo.
    static func desplazo(dx: Double, hayVecina: Bool) -> Double {
        hayVecina ? dx : dx * 0.25
    }

    /// ¿El gesto es para cambiar de pestaña? Solo si va más de lado que de arriba abajo (si no, es para la página o la barra).
    static func esDeLado(dx: Double, dy: Double) -> Bool {
        abs(dx) > 10 && abs(dx) > abs(dy) * 1.4
    }

    // MARK: - La cuadrícula de pestañas

    /// Cuántas columnas tiene la cuadrícula según el ancho: 2 en el teléfono, 3 en el iPad de pie, 4 en el iPad acostado.
    static func columnas(ancho: Double) -> Int {
        if ancho >= 1100 { return 4 }
        if ancho >= 700 { return 3 }
        return 2
    }

    /// Una tarjeta se cierra deslizándola a la izquierda más de dos quintos de su ancho (o con un tirón). La de Alma, nunca.
    static func cierraDeslizando(indice: Int, dx: Double, velocidad: Double, ancho: Double) -> Bool {
        guard indice > 0, ancho > 0, dx < 0 else { return false }
        return -dx >= ancho * 0.4 || velocidad <= -tiron
    }

    // MARK: - La fila de pestañas (iPad)

    /// El ancho de cada pestaña de la fila de arriba: se reparten el espacio entre 120 y 260 puntos; si no caben, la fila
    /// se desliza.
    static func anchoEnFila(disponible: Double, cuantas: Int) -> Double {
        guard cuantas > 0 else { return 260 }
        return min(260, max(120, (disponible - Double(cuantas - 1) * 6) / Double(cuantas)))
    }

    // MARK: - Alma como navegador por defecto

    /// Lo que pasa con un enlace que llega de otra app (iOS se lo manda al navegador por defecto, o lo abre Compartir).
    enum Entrante: Equatable {
        case enAlma(URL)    // una página de Spacio AM: en la pestaña de Alma
        case nueva(URL)     // cualquier otra página web: en una pestaña nueva, directo a esa dirección
    }

    /// Solo páginas web de verdad (http o https con su sitio). Lo demás (javascript:, data:, file:, alma://, sin sitio) no
    /// va por aquí: alma:// tiene su camino y lo demás se ignora. Va directo a la dirección pedida, sin cambiarla.
    static func entrante(_ u: URL) -> Entrante? {
        guard let s = u.scheme?.lowercased(), s == "http" || s == "https",
              let h = u.host, !h.isEmpty else { return nil }
        return NavegadorReglas.esDeSpacio(h) ? .enAlma(u) : .nueva(u)
    }

    // MARK: - Memoria

    /// Al volver a abrir la app: cuál pestaña de navegar se retoma con el botón Navegador (la última que se usó), contando
    /// desde 1. Si lo guardado ya no existe, la última de la lista; sin ninguna, nil.
    static func retomar(guardada: Int?, deNavegar: Int) -> Int? {
        guard deNavegar > 0 else { return nil }
        if let g = guardada, g >= 1, g <= deNavegar { return g }
        return deNavegar
    }

    // MARK: - El inicio nunca vive en una pestaña de navegar

    /// Una pestaña de navegar que quedó en el inicio lo cargaba otra vez al tocar «Navegación»: parecía que el botón no hacía
    /// nada y que la entrada se repetía, y volvía así al abrir la app (Juan, 24-dic-2026). El inicio va siempre en la de Alma.
    static func esInicio(_ url: String) -> Bool {
        guard let u = URL(string: url), u.host?.lowercased() == "hub.spacioam.com" else { return false }
        return NavegadorReglas.mismaRuta("/alma/inicio.html", u.path)
    }

    /// Lo guardado sin los inicios, y cuál era la última (desde 1) ya con la lista limpia.
    static func restaurar(_ guardadas: [String], ultima: Int?) -> (urls: [String], ultima: Int?) {
        let urls = guardadas.filter { !esInicio($0) }
        guard let u = ultima, u >= 1, u <= guardadas.count, !esInicio(guardadas[u - 1]) else { return (urls, nil) }
        return (urls, guardadas.prefix(u).filter { !esInicio($0) }.count)
    }

    /// Qué pestaña abre «Navegación» (desde 1; urls: las de navegar, en orden): la última que se usó y, si es de Spacio AM,
    /// la más reciente de la lista que sea de afuera. nil: una nueva con Google.
    static func paraNavegar(_ urls: [String], ultima: Int?) -> Int? {
        let afuera = { (i: Int) in !NavegadorReglas.esDeSpacio(URL(string: urls[i - 1])?.host) }
        if let u = ultima, u >= 1, u <= urls.count, afuera(u) { return u }
        return urls.indices.map { $0 + 1 }.last(where: afuera)
    }
}
