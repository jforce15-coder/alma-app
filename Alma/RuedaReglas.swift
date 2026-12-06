import Foundation

/// La rueda de la roca (Hub #1209 T6; docs/specs/roca-lenguaje-corporal.md §1 del Hub): fuera de una llamada, mantener
/// presionada la roca (sa-nav.js, la misma en las páginas y en la capa del navegador) abre la rueda para elegir Alma, Claudio,
/// Maricarmen, Creator o Mover. Mover lo hace la página; lo demás llega a la app por el puente de siempre:
///   páginas del Hub → «alma» { accion: "rueda", que }   ·   la roca del navegador → «almaRoca» { tipo: "rueda", que }
/// y la app lo abre directo (Claudio y Maricarmen sin pasar por Alma). La página ya decidió qué opciones ve cada persona
/// (Claudio, Maricarmen y Creator solo el administrador principal); el Hub vuelve a revisarlo al dar la conversación de Claudio.
/// Y al revés: cuando la llamada es con Claudio, la app se lo dice a la roca (data-voz-agente) para que viaje como Claudio.
/// Lógica pura: la prueba Pruebas/Rueda.
enum RuedaReglas {
    /// Lo que la app sabe abrir desde la rueda (Mover no llega: lo hace la roca en la página).
    enum Destino: String, CaseIterable { case alma, claudio, maricarmen, creator }

    /// Lo que mandó la página → a qué se va. nil: «mover», vacío o algo que la app no conoce (no se hace nada).
    static func destino(_ que: Any?) -> Destino? {
        guard let s = que as? String else { return nil }
        return Destino(rawValue: s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    enum Accion: Equatable { case llamada(Destino), creator, nada(String) }

    /// Qué hace la app. Las llamadas solo se abren sin otra en curso (estado «lista» o «apagada» de VozNativa): en una llamada
    /// la rueda no sale, y si llegara igual, no se abre una segunda. El Modo Creator se abre siempre (la llamada sigue abajo).
    static func accion(_ d: Destino, estado: String) -> Accion {
        if d == .creator { return .creator }
        guard estado == "lista" || estado == "apagada" else { return .nada("Ya hay una llamada: la rueda no abre otra") }
        return .llamada(d)
    }

    /// ¿Se abrió la llamada? Las voces locales (Claudio local, Maricarmen, la de respaldo) contestan en el mismo instante: la
    /// llamada pasa directo a «hablando», sin quedarse en «conectando». Guardia 6-dic-2026 (Hub #1400): contar solo
    /// «conectando» daba por fallida la llamada con Claudio que sí sonó, mostraba «ya hay otra llamada» y la dejaba como Alma.
    static func abrio(estado: String) -> Bool { estado == "conectando" || estado == "hablando" }

    /// Llegó del Hub la conversación de Claudio que pidió la rueda: qué hace la app con ella.
    enum AlLlegar: Equatable { case abrir, yaConClaudio, otraLlamada }
    /// Si mientras tanto ya se abrió con Claudio (doble toque, o el Modo calle se adelantó), no es un error: solo se anota.
    /// Con otra llamada (con Alma) sí se dice en la pantalla.
    static func alLlegar(estado: String, conClaudio: Bool) -> AlLlegar {
        guard abrio(estado: estado) else { return .abrir }
        return conClaudio ? .yaConClaudio : .otraLlamada
    }

    /// Un segundo toque a Claudio mientras su pedido al Hub va en camino no pide otro (dos respuestas = dos intentos de abrir).
    /// `desde`: cuándo salió el pedido (nil: ninguno en camino). Pasado `esperaPedido` (más que el tiempo del pedido), se
    /// vuelve a poder pedir aunque la respuesta nunca llegara.
    static let esperaPedido: TimeInterval = 20
    static func pedidoEnCamino(desde: Date?, ahora: Date) -> Bool {
        guard let d = desde else { return false }
        let t = ahora.timeIntervalSince(d)
        return t >= 0 && t < esperaPedido
    }

    /// Lo que se dice en el registro de la llamada al abrirla desde la rueda.
    static func paso(_ d: Destino) -> String {
        switch d {
        case .alma: return "Rueda de la roca: abro la llamada con Alma"
        case .claudio: return "Rueda de la roca: pido la conversación de Claudio (directo, sin pasar por Alma)"
        case .maricarmen: return "Rueda de la roca: abro la llamada directo con Maricarmen"
        case .creator: return "Rueda de la roca: abro el Modo Creator"
        }
    }

    /// El JavaScript que le dice a la roca de una página con quién es la llamada (SANav.rocaAgente marca o quita
    /// data-voz-agente="claudio", lo mismo que lee viajeConClaudio). Sin la roca en la página, no hace nada.
    static func jsAgente(claudio: Bool) -> String {
        "window.SANav && SANav.rocaAgente && SANav.rocaAgente(\"" + (claudio ? "claudio" : "alma") + "\")"
    }

    /// Solo las páginas del Hub reciben lo que pasa en la llamada (Puente.responder) y con quién es (jsAgente): si el
    /// Navegador ya está en otra página, nada le llega (revisión de seguridad, Hub #1209 T6). Exacto: ni subdominios ni http.
    static func esHub(_ url: URL?) -> Bool {
        guard let u = url, u.scheme?.lowercased() == "https" else { return false }
        return u.host?.lowercased() == "hub.spacioam.com"
    }
}
