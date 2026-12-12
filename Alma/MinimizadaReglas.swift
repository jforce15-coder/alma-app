import Foundation

/// Alma minimizada (Juan, 10-dic-2026: «si se minimiza, deberíamos dejar el micrófono habilitado… ponerlo en modo conferencia…
/// el output debería usarse el de la aplicación que se esté viendo (Facebook, YouTube, TikTok) como principal. Alma puede dar
/// notificaciones encima, breves, sin interrumpir el video. Si hay silencio, continúa el silencio, nada de sigues ahí. Si el
/// usuario habla, no es necesario que diga Alma»; eligió la opción A: el video baja un momento mientras Alma habla).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Minimizada. La usa VozNativa (y ModoCalle para los avisos).
///   · Cuándo: una llamada viva con Alma, la app fuera de la vista y otra app sonando (un video, música). No aplica a la
///     llamada del Modo calle ni a la de la conferencia (ya tienen lo suyo). Se queda así hasta que la app vuelve a la vista
///     o la llamada termina (un video en pausa un momento no la cambia de ida y vuelta).
///   · Cómo se porta: como en conferencia. Sin «¿sigues ahí?» (la app lo calla), Alma sabe que lo que oye puede ser el
///     video y se queda callada con skip_turn salvo que vaya para ella o sea un aviso; los avisos se dicen dentro de la
///     llamada, como en conferencia. La música de espera no suena encima del video.
///   · Los cortes de su voz (la causa): el cancelador de eco del iPhone solo quita la voz de Alma, no la del video. Mientras
///     Alma hablaba, el video pasaba el filtro del micrófono (umbral 0,045, el de Juan hablándole) y ElevenLabs lo tomaba como
///     Juan interrumpiendo: mandaba «interruption» y la app callaba a Alma a media frase. Minimizada, mientras Alma habla (o
///     está por hablar) solo pasa una voz muy fuerte y seguida; lo demás va como silencio.
///   · El video baja solo mientras habla Alma: la sesión de audio se cambia solo entre turnos completos (nunca a media
///     frase): baja las otras apps justo antes de que suene Alma y las sube tras un silencio. Bajarlas nunca pausa nada
///     (sin «pausar lo hablado»). Con la sesión que no se mezcla (la del anillo) no se toca nada.
enum MinimizadaReglas {
    // MARK: - ¿Está minimizada?

    /// ¿Entra en «minimizada»? Llamada viva, la app fuera de la vista, otra app sonando, y no es del Modo calle ni de la
    /// conferencia.
    static func entra(appActiva: Bool, hablando: Bool, calle: Bool, conferencia: Bool, otraSuena: Bool) -> Bool {
        hablando && !appActiva && !calle && !conferencia && otraSuena
    }
    /// ¿Sale? Al volver la app a la vista o al terminar la llamada (no porque el video se pause un momento).
    static func sale(appActiva: Bool, hablando: Bool) -> Bool { appActiva || !hablando }

    // MARK: - Lo que se le dice a Alma (contextual_update)

    static let notaEntra = "APP MINIMIZADA: Juan dejó la app de Alma en segundo plano y está viendo o escuchando otra app (un video, música). Lo que oyes puede ser el audio de esa app y no Juan. No preguntes si sigue ahí ni digas frases para ver si está: el silencio es normal. Quédate callada con skip_turn, salvo que lo que oigas vaya para ti (Juan te pregunta o te pide algo, o sigue el tema que hablaban, aunque no diga «Alma») o sea un aviso de la app. Si contestas, en una o dos frases cortas."
    static let notaSale = "APP A LA VISTA: Juan volvió a la app de Alma. Sigue la conversación como siempre."

    // MARK: - El micrófono mientras Alma habla (la causa de los cortes)

    /// Nivel crudo del micrófono (RMS) que tiene que pasar una voz para cortar a Alma minimizada (el de Juan con la app a la
    /// vista es 0,045; sin cancelación de eco, 0,12).
    static let umbral: Float = 0.2
    /// Y tiene que seguir fuerte este rato (un golpe o un grito del video no la corta).
    static let sostenido: TimeInterval = 0.5
    /// Después de su última voz, el video vuelve a subir: este rato más todavía se filtra.
    static let colita: TimeInterval = 0.5
    /// Llegó su texto: su audio puede venir detrás (ElevenLabs ya decidió hablar).
    static let antesDeSonar: TimeInterval = 2
    /// La app le pasó un aviso: Alma lo dice en un momento.
    static let trasAviso: TimeInterval = 4

    /// ¿Alma suena o está por sonar? `textoAlma`: su último texto; `aviso`: el último aviso que la app le pasó.
    static func almaVa(ahora: Date, finVozAlma: Date, textoAlma: Date, aviso: Date) -> Bool {
        if ahora < finVozAlma.addingTimeInterval(colita) { return true }
        let t = ahora.timeIntervalSince(textoAlma)
        if t >= 0 && t < antesDeSonar { return true }
        let a = ahora.timeIntervalSince(aviso)
        return a >= 0 && a < trasAviso
    }

    /// Lo que se decide por cada trozo del micrófono minimizada: si pasa a ElevenLabs y cuánto lleva seguido sonando fuerte.
    /// `almaVa`: Alma suena o está por sonar (almaVa). Con Alma callada pasa todo, como siempre.
    static func pasa(rms: Float, almaVa: Bool, seguido: TimeInterval, dt: TimeInterval) -> (pasa: Bool, seguido: TimeInterval) {
        guard almaVa else { return (true, 0) }
        guard rms >= umbral else { return (false, 0) }
        let s = seguido + dt
        return (s >= sostenido, s)
    }

    // MARK: - El video baja solo mientras habla Alma

    /// Alma lleva este silencio: las otras apps vuelven a su volumen.
    static let subirTras: TimeInterval = 1.5
    /// Entre un cambio de la sesión y el siguiente, al menos esto (subir no rebota; bajar no espera: Alma va a hablar).
    static let entreCambios: TimeInterval = 1

    /// ¿Se puede bajar y subir las otras apps con esta sesión? Solo si la llamada ya se mezcla con ellas (o las baja). La del
    /// anillo no se mezcla: no se toca (el anillo necesita ese audio).
    static func puedeTocar(_ o: Set<OpcionAudio>) -> Bool {
        o.contains(.mezclar) || o.contains(.bajarOtras) || o.contains(.pausarHablado)
    }

    /// ¿Bajar las otras apps? true: bajarlas; false: a su volumen; nil: no se cambia ahora. `original`: lo que puso la llamada
    /// al abrir (la llamada normal las baja). Con la app a la vista vuelve lo de la llamada, pero nunca mientras Alma suena.
    static func bajarOtras(minimizada: Bool, almaVa: Bool, silencioAlma: TimeInterval, original: Bool) -> Bool? {
        if minimizada {
            if almaVa { return true }
            return silencioAlma >= subirTras ? false : nil
        }
        return almaVa ? nil : original
    }

    /// ¿Se aplica el cambio ahora? Solo si es distinto de lo que hay; subir espera `entreCambios` desde el último.
    static func aplicar(quiere: Bool?, bajando: Bool, ultimoCambio: Date, ahora: Date) -> Bool {
        guard let q = quiere, q != bajando else { return false }
        return q || ahora.timeIntervalSince(ultimoCambio) >= entreCambios
    }

    /// Las opciones de la llamada minimizada: las mismas de la llamada, mezclando (a su volumen) o bajándolas. Nunca pausa
    /// lo hablado (un podcast o un video siguen).
    static func opciones(_ base: Set<OpcionAudio>, bajar: Bool) -> Set<OpcionAudio> {
        var r = base
        r.remove(.mezclar); r.remove(.bajarOtras); r.remove(.pausarHablado)
        r.insert(bajar ? .bajarOtras : .mezclar)
        return r
    }

    // MARK: - Avisos y música de espera

    /// Minimizada cuenta como conferencia para los avisos: Alma los dice dentro de la llamada, cortos.
    static func comoConferencia(conferencia: Bool, minimizada: Bool) -> Bool { conferencia || minimizada }
    /// La voz que cuenta para esperar el silencio del aviso: minimizada, el micrófono oye el video (no a Juan), así que no
    /// cuenta; sí cuentan los turnos de Juan que esperan respuesta y el fin de la voz de Alma.
    static func vozParaAviso(minimizada: Bool, vozJuan: Date?) -> Date? { minimizada ? nil : vozJuan }
    /// La música de espera no suena encima del video.
    static func coroPermitido(_ permitido: Bool, minimizada: Bool) -> Bool { permitido && !minimizada }
}
