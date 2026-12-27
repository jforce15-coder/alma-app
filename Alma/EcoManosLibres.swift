import Foundation

/// Guardia «la llamada no abre», parte 2 (Hub #907; Juan, 21-nov-2026): con el manos libres del carro (Bluetooth HFP) o
/// CarPlay, ElevenLabs cortaba a Alma 8 veces en dos llamadas («oyó voz») sin que Juan dijera nada: 5 a 9,6 s de su voz no
/// sonaban. El micrófono del manos libres oye la bocina del carro (eco que llega tarde y con el eco de la cabina) y el ruido
/// del camino; la cancelación de eco del iPhone no lo resta bien, y el filtro de la app dejaba pasar todo lo que sonara más
/// que 0,045 (el umbral del iPhone con su cancelación de eco), así que ElevenLabs lo tomaba como Juan interrumpiendo.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/EcoManosLibres. La usa VozNativa.microfono().
///   · Mientras suena Alma por el manos libres: el umbral es el de «sin eco» (0,12) o 4 veces el ruido del carro (lo que sea
///     mayor), el eco se espera 0,6 s más después de su última voz, y solo pasa una voz que siga fuerte 0,25 s seguidos
///     (un golpe o un bache no la cortan; Juan hablándole sí: pierde ese cuarto de segundo, no la frase).
///   · El ruido del carro se aprende cuando Alma calla: baja rápido y sube despacio, con tope (una voz no lo sube de golpe).
///   · Sin manos libres (bocina del iPhone, audífonos con cable, AirPods en A2DP) todo queda igual que antes.
///   · No toca los turnos ni nada de ElevenLabs (regla de Juan): solo lo que la app manda como silencio mientras Alma habla.
enum EcoManosLibres {
    /// Tipos de puerto de iOS (AVAudioSession.Port.rawValue) que son un manos libres: el micrófono está en el carro o en los
    /// audífonos y oye su propia bocina.
    static let puertos: Set<String> = ["BluetoothHFP", "CarAudio"]

    /// ¿La llamada va por un manos libres? Basta con que la entrada o la salida lo sea.
    static func esManosLibres(entrada: String, salida: String) -> Bool { puertos.contains(entrada) || puertos.contains(salida) }

    /// Umbrales del nivel crudo del micrófono (RMS) mientras suena Alma.
    static let umbralConEco: Float = 0.045
    static let umbralSinEco: Float = 0.12
    /// Con manos libres, la voz de Juan tiene que sonar al menos 4 veces más que el ruido del carro.
    static let vecesPiso: Float = 4

    /// El umbral mientras suena Alma (o el coro). Sin manos libres es el de siempre.
    static func umbral(sinEco: Bool, enBocina: Bool, manosLibres: Bool, piso: Float) -> Float {
        let base = sinEco || enBocina || manosLibres ? umbralSinEco : umbralConEco
        return manosLibres ? max(base, piso * vecesPiso) : base
    }

    /// Cuánto más se espera el eco después de la última voz de Alma (el Bluetooth y la cabina la atrasan).
    static let colita: TimeInterval = 0.6
    static func colitaEco(manosLibres: Bool) -> TimeInterval { manosLibres ? colita : 0 }

    // MARK: - El ruido del carro

    static let pisoInicial: Float = 0.01
    /// Tope del ruido aprendido: así el umbral nunca pasa de 0,24 (una voz normal en el carro sigue pasando).
    static let pisoTope: Float = 0.06
    /// Baja rápido (en ~0,5 s) y sube despacio (en ~5 s): sigue el ruido de fondo, no la voz.
    static func piso(_ antes: Float, rms: Float, dt: TimeInterval) -> Float {
        let tau: Double = rms < antes ? 0.5 : 5
        let a = Float(min(1, max(0, dt / tau)))
        return min(pisoTope, max(0.001, antes + (rms - antes) * a))
    }

    // MARK: - ¿Juan habla? (para que la app no cierre la llamada a media frase)

    /// Guardia 5-dic-2026 (Hub #1178, parte 3): en conferencia, Alma abrió para un aviso y Juan le preguntó algo por el
    /// manos libres (Bluetooth HFP); su voz sonaba por debajo de 0,02 en el micrófono del carro, la app no la tomó como voz
    /// y a los 6 s de silencio (los del aviso) cerró la llamada mientras Juan hablaba. Este es el nivel desde el que el
    /// micrófono cuenta como alguien hablando (solo para no cerrar la llamada; no cambia lo que va a ElevenLabs).
    /// Sin manos libres: 0,02 como siempre. Con manos libres: el doble del ruido aprendido, entre 0,008 y 0,02 (nunca
    /// más alto que antes; el ruido del camino sin palabras igual deja de contar a los `soloRuido` s, SuenoCalle).
    static let vozNormal: Float = 0.02
    static let vozManosLibres: Float = 0.008
    static let vecesPisoVoz: Float = 2
    static func umbralVoz(manosLibres: Bool, piso: Float) -> Float {
        manosLibres ? min(vozNormal, max(vozManosLibres, piso * vecesPisoVoz)) : vozNormal
    }

    // MARK: - La voz que sigue fuerte

    /// Con manos libres y Alma sonando, una voz tiene que seguir fuerte este rato antes de pasar a ElevenLabs.
    static let sostenido: TimeInterval = 0.25

    /// Lo que se decide por cada trozo del micrófono: si pasa a ElevenLabs y cuánto lleva seguido sonando fuerte.
    /// `fuerte`: el trozo suena más que el umbral. `suena`: Alma (o el coro) está sonando ahora.
    static func pasa(fuerte: Bool, suena: Bool, manosLibres: Bool, seguido: TimeInterval, dt: TimeInterval) -> (pasa: Bool, seguido: TimeInterval) {
        guard suena else { return (true, 0) }        // Alma calla: pasa todo, como siempre
        guard fuerte else { return (false, 0) }      // más bajo que el umbral: es eco o ruido, va como silencio
        guard manosLibres else { return (true, 0) }  // sin manos libres: basta con sonar fuerte, como antes
        let s = seguido + dt
        return (s >= sostenido, s)
    }

    // MARK: - Pausa en el carro

    /// Guardia 11-dic-2026 (Hub #1178, parte 5): en el carro la llamada quedó en pausa sin que Juan la pidiera (un toque
    /// del Bluetooth del carro al conectarse). En pausa la app solo volvía a escuchar con voz por encima de 0,06 y por el
    /// manos libres la voz de Juan llega bajo 0,02: Alma quedó sorda y la llamada se cerró sola mientras él dictaba.
    /// Umbral para volver a escuchar en pausa: sin manos libres 0,06 como siempre; con manos libres 3 veces el ruido del
    /// carro, entre 0,012 y 0,06 (se sigue pidiendo 0,8 s seguidos de voz, en VozNativa).
    static let umbralPausaNormal: Float = 0.06
    static let vozPausaMin: Float = 0.012
    static let vecesPisoPausa: Float = 3
    static func umbralPausa(manosLibres: Bool, piso: Float) -> Float {
        manosLibres ? min(umbralPausaNormal, max(vozPausaMin, piso * vecesPisoPausa)) : umbralPausaNormal
    }

    static let toqueTrasRuta: TimeInterval = 3
    static let rutaTrasPausa: TimeInterval = 20
    /// Un toque remoto (reproducir/pausar) que llega hasta 3 s después de un cambio de salida es del aparato que se conecta, no de Juan.
    static func toqueDeRuta(ultimaRuta: Date?, ahora: Date) -> Bool {
        guard let r = ultimaRuta else { return false }
        let d = ahora.timeIntervalSince(r)
        return d >= 0 && d < toqueTrasRuta
    }
    /// Un aparato que llega (motivo 1) o se va (2). iOS también avisa «cambio de salida» por lo que hace la propia app: el modo del
    /// audio (3), la bocina a mano (4) o el micrófono y la salida reacomodados (8).
    static func rutaDeAparato(motivo: UInt) -> Bool { motivo == 1 || motivo == 2 }
    enum ToqueNotas: Equatable { case vale, repetido, deRuta }
    /// El toque del anillo que enciende o apaga las notas sin llamada: ni dos seguidos ni el que manda el carro al conectarse.
    static func toqueNotas(ultimoCambio: Date, ultimaRuta: Date?, ahora: Date) -> ToqueNotas {
        if ahora.timeIntervalSince(ultimoCambio) < 3 { return .repetido }
        return toqueDeRuta(ultimaRuta: ultimaRuta, ahora: ahora) ? .deRuta : .vale
    }
    /// La pausa vino de un toque remoto y hasta 20 s después la salida pasó a un manos libres: fue el carro conectándose; se deshace.
    static func pausaDelCarro(pausaRemotaEn: Date?, ahora: Date, manosLibres: Bool) -> Bool {
        guard manosLibres, let p = pausaRemotaEn else { return false }
        let d = ahora.timeIntervalSince(p)
        return d >= 0 && d <= rutaTrasPausa
    }

    static let sinRespuestaPausa: TimeInterval = 10
    /// Tras mandar «(Terminé de hablar…)», si Alma no sonó en 10 s, no se cuelga callada: vuelve a escuchar.
    static func pausaSinRespuesta(desdeCierre: Date, ultimoAudioAlma: Date, ahora: Date) -> Bool {
        ultimoAudioAlma <= desdeCierre && ahora.timeIntervalSince(desdeCierre) >= sinRespuestaPausa
    }
}
