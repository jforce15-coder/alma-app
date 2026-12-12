import Foundation

/// Solo texto en la llamada (Juan, 2-dic-2026: «Cuando estamos en llamada y entramos al chat deberíamos de poder silenciar la
/// voz y continuar solo con texto, o viceversa»). Lógica pura, con sus pruebas en Pruebas/SoloTexto. Lo que toca iOS:
/// VozNativa (soloTexto, ponerSoloTexto), ContentView (el botón sobre el chat) y Puente («solotexto» desde la página).
/// · Con voz (como siempre): Alma habla y te oye.
/// · Solo texto: la llamada sigue, pero la voz de Alma no suena (su respuesta se lee en el chat y en la pantalla de la
///   llamada) y el micrófono no le manda nada (Alma no escucha: le escribes). Tampoco suena el coro de espera ni la voz en
///   el iPad o la bocina. La app no cuelga sola por silencio mientras escribes.
/// · Es otra cosa que el «modo chat» de la roca (sinvoz, Hub #561): ahí la voz sigue sonando a propósito.
/// · Cada llamada empieza con voz.
enum SoloTextoReglas {

    enum Modo: String { case conVoz = "voz", soloTexto = "texto" }

    /// Cada llamada empieza así.
    static let alEmpezar: Modo = .conVoz

    static func alternar(_ m: Modo) -> Modo { m == .conVoz ? .soloTexto : .conVoz }

    /// El botón dice lo que hace al tocarlo.
    static func boton(_ m: Modo) -> String { m == .conVoz ? "Solo texto" : "Con voz" }
    /// Su ícono (SF Symbols): lo que pasa al tocarlo.
    static func icono(_ m: Modo) -> String { m == .conVoz ? "speaker.slash" : "speaker.wave.2" }
    /// Para VoiceOver.
    static func accesible(_ m: Modo) -> String {
        m == .conVoz ? "Seguir solo con texto: Alma deja de hablar y de escuchar" : "Volver a la voz: Alma habla y te escucha"
    }

    /// ¿Se ve el botón? Solo con una llamada en curso (conectando o hablando).
    static func disponible(estado: String) -> Bool { estado == "hablando" || estado == "conectando" }

    /// ¿Suena la voz de Alma (y su coro, y en el iPad o la bocina)?
    static func suena(_ m: Modo) -> Bool { m == .conVoz }

    /// ¿Va tu voz a Alma? No en solo texto, ni con el micrófono en pausa, ni con la llamada en pausa.
    static func mandaMicrofono(_ m: Modo, mudo: Bool, pausada: Bool) -> Bool { m == .conVoz && !mudo && !pausada }

    /// ¿El vigía de la llamada espera voz del micrófono? Solo cuando se la manda a Alma: en solo texto, con el micrófono en
    /// pausa o con la llamada en pausa calla a propósito; no es un micrófono muerto (no se reabre ni se anota «Voz enviada»).
    /// Guardia 7-dic-2026: en solo texto la app reabría el micrófono cada 4 s.
    static func vigilaMicrofono(_ m: Modo, mudo: Bool, pausada: Bool) -> Bool { mandaMicrofono(m, mudo: mudo, pausada: pausada) }

    /// ¿La app puede colgar sola por silencio? No mientras escribes (modo chat de la roca o solo texto) ni con el micrófono en pausa.
    static func cuelgaPorSilencio(_ m: Modo, enChat: Bool, mudo: Bool) -> Bool { m == .conVoz && !enChat && !mudo }

    /// Lo que se le dice al agente al cambiar (contextual_update): que no espere voz ni pregunte si sigues ahí.
    static func aviso(_ m: Modo) -> String {
        m == .soloTexto
            ? "SOLO TEXTO: Juan sigue la llamada escribiendo y lee tus respuestas en pantalla; tu voz no suena y no te llega su voz. Responde corto y claro, como siempre. No preguntes si sigue ahí ni cuelgues por silencio: espera lo que escriba."
            : "CON VOZ: Juan volvió a la voz; ya te oye y le hablas como siempre."
    }

    /// El paso del diagnóstico.
    static func paso(_ m: Modo) -> String {
        m == .soloTexto ? "Solo texto: la voz de Alma calla y el micrófono no le manda nada" : "Con voz otra vez: Alma habla y escucha"
    }

    /// Para la página (AlmaVoz.evento y el estado): si va solo texto.
    static func evento(_ m: Modo) -> [String: Any] { ["tipo": "soloTexto", "on": m == .soloTexto] }

    /// Lo que pide la página por el puente: { que: "solotexto", on: true|false } (sin `on`, alterna).
    static func pedido(_ d: [String: Any], ahora: Modo) -> Modo {
        guard let on = d["on"] as? Bool else { return alternar(ahora) }
        return on ? .soloTexto : .conVoz
    }
}
