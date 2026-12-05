import Foundation

/// Modo conversación y Modo instrucción (Juan, 5-dic-2026: «A veces el usuario no necesita una conversación, solo dar una
/// instrucción… Alma ya no responde: escucha, transcribe y ejecuta. Las respuestas y notificaciones se siguen dando…
/// Tiene que ser silencio. Pero el sonido del inicio de la llamada de Alma tiene que seguir»).
///   · El ajuste es por usuario y vive en el Hub (apps-script/vozmodo.js, Ajustes › Voz y modos › «Cómo trabaja Alma»); la
///     página se lo pasa a la app por el puente «modoVoz» y aquí queda una copia (UserDefaults `clave`).
///   · En instrucción, al despertar a Alma (el botón del caminante, «Alma» en el Modo calle) suena el inicio, la roca pierde
///     la cara y muestra el micrófono (`cara`), se mueve con tu voz y pasa al cuadrado al oír voz o a los `cuadroSeg`.
///     Al terminar de oír: el sonido de fin y una vibración ligera. Alma no habla: lo dicho va a «calle» con instruccion
///     (`cuerpo`) y lo que conteste llega como notificación (`respuesta`, `textoAviso`) y queda en el chat.
///   · En la conferencia y el Modo Inicio («Alma, …» con la app abierta): con pedido, va directo como instrucción y se sigue
///     escuchando; solo «Alma», la conferencia espera la frase que sigue y el Modo Inicio pasa al botón (`despertar`).
///   · Las llamadas de teléfono (ElevenLabs) no cambian: este ajuste no las toca.
/// Lógica pura, sin iOS (Pruebas/ModoVoz/main.swift; paso «Probar el Modo instrucción» de testflight.yml).
enum ModoVoz: String { case conversacion, instruccion }

enum ModoVozReglas {
    /// La copia local del ajuste del Hub.
    static let clave = "modo_voz"
    /// A los cuántos segundos el micrófono pasa al cuadrado aunque no hables (o antes, al oír tu voz).
    static let cuadroSeg: TimeInterval = 0.8
    /// Desde qué nivel cuenta como voz (las unidades de la llamada: rms × 6, como VozNativa.nivel).
    static let voz = 0.15
    /// Cuánto espera la conferencia la frase que sigue a un «Alma» solo.
    static let esperaFrase: TimeInterval = 8

    /// Lo que manda el Hub o la página: «instruccion» (con o sin acento, en mayúsculas) o, cualquier otra cosa, conversación.
    static func desde(_ v: Any?) -> ModoVoz {
        let t = String(describing: v ?? "").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return t == "instruccion" ? .instruccion : .conversacion
    }

    /// El nivel de tu voz para la roca (0…1), en las unidades de la llamada.
    static func nivel(rms: Float) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        return min(1, Double(rms) * 6)
    }
    static func oyoVoz(_ nivel: Double) -> Bool { nivel > voz }

    /// ¿Ya es el cuadrado de detener? Al oír voz o a los `cuadroSeg`.
    static func cuadro(lleva: TimeInterval, oyoVoz: Bool) -> Bool { oyoVoz || lleva >= cuadroSeg }

    /// La cara de la roca para la página (AlmaCalle.evento → e.instr → SANav.rocaInstruccion): «microfono», «cuadrado» o
    /// "" (su cara de siempre). Solo en instrucción y mientras oye.
    static func cara(modo: ModoVoz, fase: String, cuadro: Bool) -> String {
        guard modo == .instruccion, fase == "oyendo" else { return "" }
        return cuadro ? "cuadrado" : "microfono"
    }

    /// El cuerpo de «calle»: en instrucción, con instruccion y sin audio (el Hub no pide la voz de ElevenLabs).
    static func cuerpo(_ b: [String: Any], modo: ModoVoz) -> [String: Any] {
        guard modo == .instruccion else { return b }
        var x = b; x["instruccion"] = true; x["sin_audio"] = true
        return x
    }

    /// Qué hacer con la respuesta del Hub.
    enum Respuesta: Equatable { case decir, llamada, avisar(String) }
    static func respuesta(modo: ModoVoz, hablar: String, conversar: Bool) -> Respuesta {
        guard modo == .instruccion else { return conversar ? .llamada : .decir }
        return .avisar(textoAviso(hablar: hablar, conversar: conversar))
    }

    /// El texto de la notificación: lo que contestó Alma; si no dijo nada, «Listo.»; si quería conversarlo y no dijo qué,
    /// que la busques en el chat (nunca abre la llamada sola).
    static func textoAviso(hablar: String, conversar: Bool) -> String {
        let t = hablar.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        return conversar ? "Tengo una pregunta sobre lo que me pediste. Te espero en el chat." : "Listo."
    }

    /// La conferencia o el Modo Inicio oyeron «Alma, …».
    enum Despertar: Equatable { case conversar, mandar(String), escuchar }
    static func despertar(modo: ModoVoz, pide: String) -> Despertar {
        guard modo == .instruccion else { return .conversar }
        let p = pide.trimmingCharacters(in: .whitespacesAndNewlines)
        return p.isEmpty ? .escuchar : .mandar(p)
    }
}
