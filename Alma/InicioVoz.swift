import Foundation

/// El orden al empezar una llamada con ElevenLabs (lógica pura, con sus pruebas en Pruebas/InicioVoz).
/// Juan, 6-nov-2026 (conv_1801m6q42bpzegvbj2ke5wjwa839, modo conferencia): Alma lo trató como un huésped («Número no
/// identificado»). La app sí arma las mismas variables que en la llamada normal (quien_llama, audiencia…), pero en la
/// conferencia lo que dijo con «Alma» (user_message) salía en cuanto ElevenLabs contestaba, ANTES de la ficha
/// (conversation_initiation_client_data, que espera la ventana del saludo): ElevenLabs empezó la conversación con lo de
/// fábrica y la ficha que llegó después ya no contó («Unrecognized message type received from client»).
/// Regla: antes de la ficha no sale nada de la conversación (texto, contexto, audio); solo la ficha y el pong.
enum InicioVoz {
    enum Paso: Equatable { case mandar, esperar }
    static let ficha = "conversation_initiation_client_data"
    /// `tipo`: el «type» del mensaje (o «user_audio_chunk» para el audio).
    static func decidir(tipo: String, inicioEnviado: Bool) -> Paso {
        if inicioEnviado || tipo == ficha || tipo == "pong" { return .mandar }
        return .esperar
    }
    /// Guardia 30-nov-2026 (Hub #1069): Juan abrió Alma con música sonando, la ficha del Hub tardó 11 s y para entonces la
    /// app ya estaba en segundo plano: iOS no deja abrir el micrófono desde ahí («Abre Alma una vez para dejar el micrófono
    /// listo»). Regla: si hay que pedir la ficha al Hub y la app todavía está a la vista (no en segundo plano), el micrófono
    /// se abre ya, antes de pedirla; lo que digas mientras tanto espera a la ficha (decidir). Si ya está abierto, sin permiso
    /// del micrófono o en segundo plano, se deja como antes: lo abre conectar al llegar la ficha.
    static func microAntesDeFicha(enSegundoPlano: Bool, motorAndando: Bool, permiso: Bool) -> Bool {
        !enSegundoPlano && !motorAndando && permiso
    }
    /// Guardia 2-dic-2026 (Hub pedido pc1796204803789): la ficha del Hub tardó 16 s; sonó el saludo grabado y después
    /// silencio, y Juan colgó a los 5 s. Regla: si a los `sigoConectandoTras` s la ficha no llegó y la llamada sigue
    /// conectando, Alma dice una vez «Sigo conectando» con su voz (SaludosGrabados.elegirConecta). No encima de otra frase grabada
    /// (espera a que termine) ni si Juan ya está hablando (no se va a colgar y no se le pisa).
    static let sigoConectandoTras: TimeInterval = 4
    static func sigoConectando(segundos: TimeInterval, conectando: Bool, fichaLlego: Bool, yaSono: Bool, otraSuena: Bool, juanHabla: Bool) -> Bool {
        conectando && !fichaLlego && !yaSono && !otraSuena && !juanHabla && segundos >= sigoConectandoTras
    }
    /// El paso de la ficha: los segundos que vio la app y, si el Hub mandó sus tiempos, cuánto tardó él. La diferencia es el
    /// arranque en frío de Apps Script o la red (en el Hub, voz_traza «ficha_app» trae cada paso).
    static func pasoFicha(segundos: Int, hubMs: Double?) -> String {
        guard let ms = hubMs, ms >= 0 else { return "Ficha lista en \(segundos) s" }
        return "Ficha lista en \(segundos) s (Hub \(String(format: "%.1f", ms / 1000)) s)"
    }
    /// El tipo de un mensaje para el socket.
    static func tipo(_ o: [String: Any]) -> String {
        if let t = o["type"] as? String { return t }
        return o["user_audio_chunk"] != nil ? "user_audio_chunk" : ""
    }
}
