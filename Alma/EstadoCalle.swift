import Foundation

/// La lógica pura del encendido del Modo calle y de las notificaciones habladas fuera de él (Juan, 6-nov-2026, TestFlight
/// 148: «la app arranca con el Modo calle encendido y no se puede apagar»). Sin iOS: se prueba sola en Pruebas/EstadoCalle.
///   · Al abrir la app el Modo calle queda como Juan lo dejó: apagado de fábrica; encendido solo si él lo encendió (Ajustes,
///     Siri o un atajo) y no lo apagó después. La prueba («Probar el Modo calle») nunca cuenta como dejarlo encendido.
///   · Una notificación hablada con la app abierta o en conferencia no es el Modo calle: la página no pinta el botón del
///     caminante ni la línea «Modo calle · …» por ella (antes se veía como si el Modo calle se hubiera encendido solo).
///   · Apagar el Modo calle apaga de verdad: también lo que el micrófono hacía por un aviso o por el botón, y la fila de
///     avisos de esta vuelta (quedan como notificación y en Pendientes).
///   · La voz de un aviso: primero la que llegó con el aviso (vozAvisos ya la trae), luego la que se pide aparte, y la del
///     iPhone solo si no hay red o el Hub no mandó audio; el porqué queda en el diagnóstico. Si el Hub tarda pero hay
///     internet, se pide otra vez antes de la voz del iPhone (#509).
enum EstadoCalle {
    /// UserDefaults: true si Juan dejó el Modo calle encendido.
    static let clave = "calle_encendido"

    /// Quién lo enciende o lo apaga.
    enum Origen { case ajustes, siri, enlace, conferencia, prueba, falla }

    /// ¿Se enciende al abrir la app? Solo si quedó guardado encendido.
    static func alAbrir(guardado: Bool?) -> Bool { guardado == true }

    /// Lo que se guarda (nil: no se toca lo guardado). La prueba no cuenta; si no pudo encender, queda apagado (así no
    /// insiste con el mismo error cada vez que se abre la app).
    static func guardar(_ origen: Origen, on: Bool) -> Bool? {
        switch origen {
        case .prueba: return nil
        case .falla: return false
        default: return on
        }
    }

    /// La fase que ve la página. Sin el Modo calle, un aviso hablado (app abierta o conferencia) se ve «quieta».
    static func faseParaPagina(_ fase: String, encendido: Bool, aviso: Bool) -> String {
        (!encendido && aviso) ? "quieta" : fase
    }

    /// Qué detiene «apagar».
    struct Apagar: Equatable {
        var modo = false        // el detector, el micrófono del Modo calle y su audio de fondo
        var temporal = false    // el micrófono abierto por un aviso o por el botón del caminante
        var aviso = false       // la voz del aviso que se está diciendo y la fila de esta vuelta
    }
    static func apagar(encendido: Bool, temporal: Bool, aviso: Bool) -> Apagar {
        Apagar(modo: encendido, temporal: temporal, aviso: aviso || encendido)
    }

    /// Cómo suena un aviso.
    enum VozAviso: Equatable {
        case conElAviso          // el audio de ElevenLabs llegó con el aviso: suena ya
        case pedirAviso          // se pide al Hub la frase y su audio (avisoHablar)
        case soloFrase           // el Hub ya dio la frase pero no el audio: se pide la voz aparte (calleVoz)
    }
    static func vozAviso(audio: Bool, hablar: String, vozMotivo: String?, hubSinAviso: Bool) -> VozAviso {
        if audio { return .conElAviso }
        if hubSinAviso { return .soloFrase }
        if !hablar.isEmpty && vozMotivo != nil { return .soloFrase }   // el Hub ya intentó la voz con el aviso
        return .pedirAviso
    }

    /// Cuánto se espera al Hub por la voz de un aviso (#509, 13-nov-2026: «a veces sale la voz del iPhone»). Antes 12 s
    /// (avisoHablar) y 8 s (calleVoz): el Hub arma la frase, lee Pendientes y llama a ElevenLabs, y se pasaba. Un aviso no
    /// tiene prisa: nadie espera una respuesta.
    static let esperaAviso: TimeInterval = 30
    static let esperaVozAviso: TimeInterval = 20

    /// ¿Puede hablar la voz del iPhone? (Juan, 14-nov-2026: «debe sonar únicamente la voz de ElevenLabs, siempre, y que no
    /// se solapen»). En los avisos nunca: si no llegó la voz de Alma, suena la señal de Alma y el aviso queda en la notificación.
    static func vozIphone(donde: String) -> Bool { donde != "aviso" }

    /// La notificación de un aviso que Alma va a decir en voz alta va callada: sin sonido y pasiva, para que Siri no la lea
    /// con la voz del iPhone («Anunciar notificaciones» con AirPods o CarPlay) encima de la voz de Alma (Juan, 14-nov-2026).
    /// En una llamada también (Juan, 27-nov-2026: «las notificaciones no deben cortar la llamada»; MomentoAviso.enLlamada):
    /// `enLlamada` no tiene valor de fábrica, así nadie arma una notificación sin decir si hay una llamada abierta.
    static func notificacionCallada(seDice: Bool, enLlamada: Bool) -> Bool { seDice || enLlamada }

    /// ¿Se vuelve a pedir la voz al Hub? Solo si hay internet (tardó, pero el Hub siguió y dejó el audio en su caché) y
    /// quedan intentos. Sin internet, de una vez lo de respaldo (en un aviso, la señal de Alma; nunca la voz del iPhone).
    static func reintentarVoz(sinRed: Bool, quedan: Int) -> Bool { !sinRed && quedan > 0 }

    /// La voz de Alma que se sabe que falla (Juan, 16-nov-2026: la llave sin el permiso «Text to Speech»): el Hub lo dice con
    /// `vozPausa` (en «calle») o `pausa` (en «calleVoz»). Entonces, por `pausaVoz` s, la app no la vuelve a pedir con calleVoz
    /// (otra vuelta al Hub de 2 a 4 s antes de hablar): habla de una vez con la voz de respaldo y el motivo queda anotado.
    static let pausaVoz = 300.0
    static func pausarVoz(_ j: [String: Any]?) -> Bool { (j?["vozPausa"] as? Bool) == true || (j?["pausa"] as? Bool) == true }
    static func vozEnPausa(hasta: Date, ahora: Date) -> Bool { ahora < hasta }

    /// El cronómetro que trae la respuesta del Hub (`ms`, calle.js), en una línea para el diagnóstico:
    /// «Hub: 6,2 s (IA 4,1 s en 1 vuelta · voz 0,8 s · rapido)». nil si no vino.
    static func cronometro(_ ms: [String: Any]?) -> String? {
        guard let ms, let total = (ms["total"] as? NSNumber)?.doubleValue else { return nil }
        let s = { (v: Double) in String(format: "%.1f s", v / 1000).replacingOccurrences(of: ".", with: ",") }
        var partes: [String] = []
        if let ia = (ms["ia"] as? NSNumber)?.doubleValue, ia > 0 {
            let n = (ms["vueltas"] as? NSNumber)?.intValue ?? 0
            partes.append("IA " + s(ia) + (n > 0 ? " en \(n) " + (n == 1 ? "vuelta" : "vueltas") : ""))
        }
        if let h = (ms["herr"] as? NSNumber)?.doubleValue, h > 0 { partes.append("herramientas " + s(h)) }
        if let r = (ms["resto"] as? NSNumber)?.doubleValue, r > 0 { partes.append("hojas y lo demás " + s(r)) }
        if let v = (ms["voz"] as? NSNumber)?.doubleValue, v > 0 { partes.append("voz " + s(v)) }
        if let via = ms["via"] as? String, !via.isEmpty { partes.append(via) }
        return "Hub: " + s(total) + (partes.isEmpty ? "" : " (" + partes.joined(separator: " · ") + ")")
    }

    /// Los errores de URLSession que son «no hay internet» (no «tardó»): sin red, sin datos, avión, el host no se encuentra.
    static func esSinRed(_ codigo: Int) -> Bool {
        [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
         NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed, NSURLErrorCannotConnectToHost, NSURLErrorCallIsActive].contains(codigo)
    }
}
