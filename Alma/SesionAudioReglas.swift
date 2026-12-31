import Foundation

/// Un solo administrador del audio de la app (Juan, 24-nov-2026: «el audio sí funciona al inicio pero se corta»). Lógica pura,
/// sin iOS: se prueba sola en Pruebas/SesionAudio. La usa SesionAudio.swift, por donde pasa TODO cambio de la sesión de audio de
/// la app: la llamada, el anillo, el Modo calle, un aviso, la conferencia y la escucha del inicio, el Modo Alice, la Guía de
/// camino, las voces de prueba, el Modo compañero, la voz encima de la Cámara de Alma, el sonido del Moment al grabar (se mezcla
/// encima de la música, MomentoSonido.swift) y las notas de Clubs (grabar y oír, por su Ventanilla: Alma/ClubsEnAlma.swift).
/// Antes cada uno tocaba iOS por su cuenta y nadie sabía quién había pausado la música: el registro solo decía «Cambió la
/// salida de audio (motivo 3)».
///   · Quién pide qué: cada uno pide sus opciones (las de AudioCalle) y queda anotado quién tomó el audio.
///   · La guardia de la música: si la música suena y la llamada pide el audio que NO se mezcla (pasa con «Alma con el anillo»):
///       - la música baja en vez de pausarse, como en la llamada normal;
///       - salvo que Juan eligió que la llamada la pause («Bajar la música cuando Alma hable» apagado): con Spotify en la app,
///         Alma la pausa ella misma (así sabe que fue ella y la retoma al terminar); sin Spotify en la app, la pausa iOS.
///     Los demás no se tocan: el anillo ya espera a que la música pare (AnilloVuelve) y el Modo Alice traduce al oído.
///   · Al soltar el audio siempre se avisa a las otras apps (notifyOthersOnDeactivation): sin ese aviso Spotify no sabe que
///     puede seguir. Antes, el segundo intento de abrir el micrófono de la llamada (rutaDeFabrica) soltaba sin avisar.
///   · El registro: una línea cuando alguien toma el audio que no se mezcla con música sonando (eso la pausa), cuando la
///     guardia actúa y cuando el audio pasa de mezclarse a no mezclarse (o al revés). Así el próximo corte dice quién fue.
enum SesionAudioReglas {
    enum Quien: String, CaseIterable {
        case llamada, anillo, calle, aviso, escucha, alice, guia, prueba, companero, camara, moment, clubs, navegador, transporte, huella, coach, miVoz

        var texto: String {
            switch self {
            case .llamada: return "la llamada"
            case .anillo: return "el anillo"
            case .calle: return "el Modo calle"
            case .aviso: return "un aviso"
            case .escucha: return "la escucha (inicio, conferencia)"
            case .alice: return "el Modo Alice"
            case .guia: return "la Guía de camino"
            case .prueba: return "una voz de prueba"
            case .companero: return "el Modo compañero"
            case .camara: return "la voz de la Cámara de Alma"
            case .moment: return "el sonido del Moment"
            case .clubs: return "las notas de Clubs"
            case .navegador: return "la navegación por voz"
            case .transporte: return "el lo-fi del transporte"
            case .huella: return "la huella de Voice ID"
            case .miVoz: return "el micrófono de la app"   // Mi voz no anota (anota): este nombre no se escribe en el registro
            case .coach: return "una voz de Alma"   // neutro a propósito: este nombre va al registro, que puede llegar al Hub
            }
        }
    }

    /// ¿Estas opciones dejan sonar a las otras apps? Mezclar, bajarlas o pausar solo lo hablado (un podcast) las dejan; sin
    /// ninguna de las tres, iOS pausa la música de Spotify.
    static func mezcla(_ o: Set<OpcionAudio>) -> Bool {
        o.contains(.mezclar) || o.contains(.bajarOtras) || o.contains(.pausarHablado)
    }

    /// Lo que hace la guardia con un pedido.
    enum Guardia: Equatable {
        case igual            // se pone lo que se pidió
        case bajar            // se pidió el audio que no se mezcla con música sonando: la música baja, no se pausa
        case pausarSpotify    // Juan eligió que la llamada pause la música: Alma pausa Spotify (y la retoma al terminar)
    }

    /// `musica`: la música de otra app suena (iOS o Spotify en la app). `eligioPausar`: Juan apagó «Bajar la música cuando Alma
    /// hable» en el modo de esta llamada. `spotifyConectado`: Spotify en la app está conectado (puede pausarlo Alma).
    static func guardia(_ q: Quien, pide o: Set<OpcionAudio>, musica: Bool, eligioPausar: Bool, spotifyConectado: Bool) -> Guardia {
        guard q == .llamada, musica, !mezcla(o) else { return .igual }
        if eligioPausar { return spotifyConectado ? .pausarSpotify : .igual }
        return .bajar
    }

    /// Las opciones que de verdad se ponen.
    static func aplicar(_ g: Guardia, _ o: Set<OpcionAudio>) -> Set<OpcionAudio> {
        guard g == .bajar else { return o }
        var r = o
        r.remove(.mezclar); r.insert(.bajarOtras); r.insert(.pausarHablado)
        return r
    }

    /// La línea del registro (nil: nada que anotar). `antes`: si el audio de la app se mezclaba (nil: no tenía puesto el de
    /// hablar y escuchar, o no se sabe).
    static func texto(_ q: Quien, antes: Bool?, pone o: Set<OpcionAudio>, guardia g: Guardia, musica: Bool) -> String? {
        guard anota(q) else { return nil }
        switch g {
        case .bajar: return "Audio · " + q.texto + " pedía el audio que pausa la música: la música baja en vez de pausarse"
        case .pausarSpotify: return "Audio · " + q.texto + ": Alma pausa Spotify (lo elegiste en Ajustes) y lo retoma al terminar"
        case .igual: break
        }
        let ahora = mezcla(o)
        if !ahora && musica { return "Audio · " + q.texto + " tomó el audio que no se mezcla con música sonando: iOS la pausa" }
        guard let antes, antes != ahora else { return nil }
        return "Audio · " + q.texto + (ahora ? ": el audio se mezcla (la música de otras apps sigue)" : ": el audio ya no se mezcla")
    }

    // MARK: - Nadie suelta el audio a media llamada (guardia 16-dic-2026, Hub #1526 parte 4)

    /// ¿Puede `quien` soltar el audio ahora? Con una llamada de Alma andando (o conectando), solo la llamada. Soltar es
    /// setActive(false): a media llamada apaga el motor y deja la salida en 0 Hz, el camino que ya cerró la app el 21-nov.
    /// Antes cualquiera (la guía, la cámara, la navegación por voz, el Moment, Clubs) lo hacía sin mirar.
    static func puedeSoltar(_ quien: Quien, llamadaAlma: Bool) -> Bool { !llamadaAlma || quien == .llamada }

    /// La línea de quien quiso soltar el audio a media llamada y no pudo (nil: no anota).
    static func textoNoSuelta(_ q: Quien) -> String? {
        anota(q) ? q.texto + " quiso soltar el audio a media llamada: no lo suelto" : nil
    }

    // MARK: - Quien no anota (Mi voz)

    /// ¿`q` deja líneas en el registro de la voz? Mi voz no: toma el audio y no se anota nada, ni de ella ni de la música.
    static func anota(_ q: Quien) -> Bool { q != .miVoz }

    /// Quién tomó el audio por última vez, en palabras (nil: no anota).
    static func textoUltimo(_ q: Quien, mezcla: Bool) -> String? {
        anota(q) ? q.texto + (mezcla ? " (se mezcla)" : " (no se mezcla)") : nil
    }

    /// Lo que SesionAudio lleva de quien no anota.
    ///   · `ahora`: tiene el audio. Mientras, tampoco se anotan los cambios de la música (SpotifyReglas.textoCambio) ni
    ///     «La música vuelve» pide nada (VigiaMusica).
    ///   · `antes`: fue el último en poner la sesión. El que la pone después no anota el cambio de mezcla.
    struct Callado: Equatable {
        private(set) var ahora = false
        private(set) var antes = false

        /// `q` pone la sesión. Devuelve si el anterior era de los que no anotan.
        @discardableResult
        mutating func puso(_ q: Quien) -> Bool {
            let era = antes
            antes = !SesionAudioReglas.anota(q)
            ahora = antes
            return era
        }

        /// `q` terminó con el audio, sin soltarlo.
        mutating func termino(_ q: Quien) {
            if !SesionAudioReglas.anota(q) { ahora = false }
        }
    }
}
