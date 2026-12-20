import Foundation

/// Encargo en espera (Hub, guardia del 13-dic-2026, parte 6; Decisión 054 (encargo en espera) del Hub,
/// docs/decisiones/054-encargo-en-espera.md). En la llamada de las 22:27 UTC del 12-dic la secretaria contestó
/// «TARDA MÁS DE LO NORMAL», Juan dijo «me quedo esperando» y a cada silencio de ElevenLabs («...», cada 11 s) Alma dijo
/// cuatro veces «Sigo en eso, ya casi tengo la respuesta completa». El resultado nunca entró a la llamada normal (solo en
/// calle o conferencia) y Juan colgó a los 150 s.
/// Mientras la llamada espera un encargo: Alma calla el relleno tras un silencio desde la primera vez, y el resultado de
/// ese encargo se dice dentro de la llamada aunque no sea conferencia. Lógica pura (Pruebas/EncargoEspera).
enum EncargoEsperaReglas {
    /// Como mucho 10 min: después ya no se espera dentro de la llamada (queda la notificación).
    static let dura: TimeInterval = 600
    /// Guardia 13-dic-2026 (ronda de las 21:45 UTC): con el encargo en espera Alma calla (skip_turn) y ese silencio hacía que
    /// el tope de la conferencia o del Modo calle colgara antes de que entrara el resultado. Mientras espera, la vigía no
    /// cuelga por silencio ni por tope, hasta `sostiene` s (5 min, no los 10 de `dura`: cada minuto abierto gasta créditos).
    /// Pasado eso vuelve la regla normal y el resultado llega como aviso. Decisión 054 (encargo en espera).
    static let sostiene: TimeInterval = 300
    /// ¿La llamada se sostiene abierta por el encargo? (desde el inicio de la espera, menos de `sostiene` s)
    static func sostieneLlamada(desde: Date?, ahora: Date) -> Bool {
        guard let d = desde else { return false }
        let s = ahora.timeIntervalSince(d)
        return s >= 0 && s < sostiene
    }
    /// Lo que la app le dice a Alma (contextual_update) al empezar la espera. Guardia 18-dic-2026 (Hub #1951): tras la nota, a
    /// cada «vale» de Juan Alma ofrecía «¿Quieres que te avise en cuanto llegue…?» (tres veces): el asentir no pide nada.
    static let nota = "ENCARGO EN ESPERA: lo que pidió Juan sigue por detrás y la app te pasará el resultado en esta llamada. Hasta entonces, a cada silencio («...») usa skip_turn sin hablar. Nunca digas «sigo en eso», «ya casi» ni «casi tengo la respuesta»: no sabes cuánto falta. Si Juan solo asiente («vale», «está bien», «gracias»), contesta una sola vez muy corto («Va») o usa skip_turn. Nunca le preguntes «¿quieres que te avise?»: la app ya le avisa sola. Si Juan habla de otra cosa, atiéndelo normal."
    /// Frases de relleno (ya normalizadas: sin acentos ni signos, en minúsculas).
    static let rellenos = ["sigo en eso", "ya casi", "casi tengo", "casi lo tengo", "sigo trabajando", "sigo aqui", "sigo revisando",
                           "un momento mas", "ya mero", "todavia lo estoy", "en eso estoy", "dame un momento", "aun no me responde",
                           "todavia no me responde"]
    /// Una respuesta con información nueva es más larga que esto (en palabras).
    static let palabrasRelleno = 18

    static func activa(desde: Date?, ahora: Date) -> Bool {
        guard let d = desde else { return false }
        let s = ahora.timeIntervalSince(d)
        return s >= 0 && s < dura
    }

    /// ¿Es solo relleno de espera («Sigo en eso, ya casi…»), sin nada nuevo?
    static func esRelleno(_ t: String) -> Bool {
        let n = FiltroVoz.normalizar(t)
        guard !n.isEmpty, n.split(separator: " ").count < palabrasRelleno else { return false }
        let conEspacios = " " + n + " "
        return rellenos.contains { conEspacios.contains(" " + $0 + " ") }
    }

    /// Callar la respuesta: hay encargo en espera, Juan no habló desde la última respuesta y es relleno.
    static func callar(_ t: String, enEspera: Bool, trasSilencio: Bool) -> Bool { enEspera && trasSilencio && esRelleno(t) }

    /// Un aviso entra a la llamada solo por el encargo en espera si es un resultado (los demás siguen la regla de Juan
    /// del 25-nov-2026: solo en calle o conferencia).
    static func puedeDecirResultado(enEspera: Bool, resultado: Bool, llamadaConAlma: Bool) -> Bool { enEspera && resultado && llamadaConAlma }
}
