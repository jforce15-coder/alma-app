import Foundation

/// El anillo que deja de responder (Juan, 16-nov-2026). Lógica pura, sin iOS: se prueba sola en Pruebas/AnilloVuelve.
/// «Alma con el anillo» funciona porque la app es la que está «Reproduciendo» (audio en silencio en bucle): los toques del
/// anillo llegan como reproducir/pausar. Si otra app de audio o una llamada se lo quita, nada lo recuperaba hasta abrir la app.
///   · Al terminar la interrupción (o si iOS la da por terminada al cambiar la salida de audio), la app vuelve a quedar lista.
///   · Si una interrupción no termina sola en 30 s (Spotify sigue sonando y nunca avisa), se intenta; durante una llamada de
///     teléfono se espera otros 30 s (no se avisa nada a media llamada).
///   · Música de otra app sonando (Juan, 17-nov-2026: «que no haya conflictos en la reproducción»): el anillo no le quita el
///     audio, ni a los 30 s ni al abrir la app; espera a que la música pare y vuelve solo. Mientras suena, el toque del anillo
///     pausa la música (iOS se lo da a la app que suena) y con eso el anillo vuelve a Alma.
///   · Si no se puede (con el teléfono bloqueado iOS no deja abrir el micrófono otra vez, u otra app no suelta el audio), una
///     notificación: «Abre Alma para que el anillo vuelva a funcionar». Una sola vez hasta que vuelva a funcionar.
///   · Si el micrófono no se deja abrir al quedar lista (-3), los cambios de ruta esperan 30 s y, tras 3 fallos, hasta abrir la app (guardia 8-dic-2026).
///   · Los pasos de la voz (voz_pasos) van al Hub con los avisos (vozAvisos), sin datos personales, para el diagnóstico.
enum AnilloVuelve {
    enum Evento: Equatable {
        case interrupcionTermino
        case interrupcionSinFin        // empezó hace 30 s y iOS no avisó que terminó
        case ruta(motivo: UInt)        // AVAudioSession.RouteChangeReason
    }
    enum Que: Equatable { case nada, quedarLista, esperar }

    /// Motivos de cambio de ruta que pueden dejar al anillo sin audio: audífonos nuevos o que se van, otra app que cambia
    /// la categoría del audio, iOS que despierta o reacomoda la salida. (1 nuevo · 2 se fue · 3 categoría · 4 override ·
    /// 6 despertó · 7 sin ruta para la categoría · 8 configuración.) El cambio que hace la propia app no cuenta: se mira si algo se rompió.
    static let motivosRuta: Set<UInt> = [1, 2, 3, 4, 6, 7, 8]
    static let esperaSinFin: TimeInterval = 30
    static let texto = "Abre Alma para que el anillo vuelva a funcionar."

    /// ¿Se vuelve a quedar lista? Solo con el modo anillo, sin llamada de Alma; en una ruta, solo si algo se rompió (el
    /// micrófono o el audio en silencio se detuvieron). `telefono`: hay una llamada de teléfono en curso. `otraSuena`: otra app
    /// está sonando (Spotify): tomar el audio la pausaría, así que se espera.
    ///
    /// `appActiva` (Juan, 24-nov-2026: «el audio sí funciona al inicio pero se corta»): si la interrupción no avisa que terminó
    /// y la app está en segundo plano, ya no se toma el audio. Con el teléfono bloqueado iOS no deja abrir el micrófono (el
    /// registro lo decía cada vez: «Esperando a que abras Alma para dejar el micrófono listo» y «El anillo no pudo volver
    /// solo»), así que tomarlo no servía para el anillo y, si la música seguía sonando sin que iOS lo dijera, la pausaba. Se
    /// espera: el anillo vuelve cuando iOS avisa que terminó, al cambiar la salida o al abrir la app.
    static func decidir(_ e: Evento, modoAnillo: Bool, enLlamada: Bool, microfono: Bool, silencio: Bool, telefono: Bool = false, otraSuena: Bool = false,
                        appActiva: Bool = true) -> Que {
        guard modoAnillo, !enLlamada else { return .nada }
        switch e {
        case .interrupcionTermino: return .quedarLista
        case .interrupcionSinFin: return telefono || otraSuena || !appActiva ? .esperar : .quedarLista
        case .ruta(let m):
            // Guardia 2-dic-2026 (bucle cada 5 s en el registro: «Cambió la salida de audio: el anillo vuelve» + «Esperando a
            // que abras Alma para dejar el micrófono listo»): en segundo plano iOS no deja abrir el micrófono, y quedarLista()
            // vuelve a poner la sesión de audio, lo que provoca otro cambio de ruta. Si el audio en silencio sigue sonando, la
            // app sigue siendo la que está «Reproduciendo»: no se toca nada; el micrófono vuelve al abrir la app.
            if !appActiva && silencio { return .nada }
            return motivosRuta.contains(m) && (!microfono || !silencio) && !otraSuena ? .quedarLista : .nada
        }
    }

    /// Después de intentarlo: ¿hay que pedir que abra la app? Si el audio no se pudo tomar, si el audio en silencio no suena
    /// (sin él la app deja de estar «Reproduciendo») o si el micrófono quedó apagado con la app en segundo plano.
    /// Al abrir la app: ¿se vuelve a tomar el audio para el anillo? No si otra app está sonando (la pausaría).
    static func alAbrir(modoAnillo: Bool, otraSuena: Bool) -> Bool { modoAnillo && !otraSuena }

    /// Spotify mientras usas la app (Juan, 17-nov-2026: «la música no suena mientras uso la plataforma»). Cada vez que el
    /// anillo queda listo (al abrir la app, al encenderlo, al colgar, al salir de conferencia) tomaba el audio que no se
    /// mezcla y pausaba la música. Ahora, con música sonando:
    ///   · dejarSonar: Alma suelta su audio (micrófono y silencio) avisando a las otras apps: la música sigue y vuelve a su
    ///     volumen si estaba baja por la llamada. El anillo vuelve solo cuando la música pare (como al abrir la app).
    ///   · esperar: si otro modo usa el micrófono (conferencia, Modo calle, el Modo Inicio), no se le toca; solo se espera.
    /// Sin música, se toma como siempre.
    enum AlQuedar: Equatable { case tomar, dejarSonar, esperar }
    static func alQuedarLista(otraSuena: Bool, microfonoOcupado: Bool) -> AlQuedar {
        guard otraSuena else { return .tomar }
        return microfonoOcupado ? .esperar : .dejarSonar
    }

    /// El audio para solo escuchar (Modo Inicio, conferencia, Mejora) con el anillo encendido (Hub #793, 18-nov-2026: «tengo
    /// Spotify abierto y se pausa en cuanto entro a la app de Alma»). Antes, con «Alma con el anillo» se tomaba siempre el audio
    /// que no se mezcla, aunque el anillo no lo tuviera por haber música sonando: al abrir la app el Modo Inicio pausaba Spotify
    /// y Alma ya no lo veía como dispositivo para poner música. Ahora:
    ///   · llamada: en plena llamada no se cambian las opciones (la llamada ya baja la música, no la pausa: AudioCalle).
    ///   · anillo: el anillo y sin música sonando: el audio que no se mezcla, como antes.
    ///   · mezclar: con música sonando (o sin el anillo), el audio que se mezcla: Spotify sigue sonando.
    enum Escucha: Equatable { case llamada, anillo, mezclar }
    static func sesionEscucha(enLlamada: Bool, anilloListo: Bool, otraSuena: Bool) -> Escucha {
        if enLlamada { return .llamada }
        return anilloListo && !otraSuena ? .anillo : .mezclar
    }

    /// Guardia 20-nov-2026: con otra app dueña del audio, cada intento de volver a abrir el micrófono fallaba (2003329396),
    /// iOS reacomodaba el audio y se volvía a intentar: un bucle cada 3 s en el registro. Fuera de una llamada, después de
    /// un fallo se espera `pausaTrasFallo` s (el anillo vuelve por su cuenta cuando la otra app suelta el audio).
    /// Guardia 21-nov-2026 (la app se cerró sola con Spotify sonando): al soltar el audio por la música iOS avisa que reacomodó
    /// el audio; volver a abrir el micrófono con la sesión ya suelta cerraba la app (formato de 0 Hz). Fuera de una llamada y
    /// con música sonando no se intenta: el anillo vuelve cuando pare la música (esperarQuePareLaMusica).
    static let pausaTrasFallo: TimeInterval = 30
    static func revivirAlReacomodar(enLlamada: Bool, ultimoFallo: Date, ahora: Date, otraSuena: Bool) -> Bool {
        if enLlamada { return true }
        return !otraSuena && ahora.timeIntervalSince(ultimoFallo) >= pausaTrasFallo
    }

    /// Guardia 8-dic-2026 (bucle con la app a la vista, 14 vueltas cada 5-6 s: «Cambió la salida de audio: el anillo vuelve» →
    /// «No pude dejar listo el micrófono (-3)»). Dejar lista a Alma vuelve a poner la sesión de audio y eso provoca otro cambio
    /// de ruta; si el micrófono no se deja abrir (-3, el formato a medio cambiar, p. ej. un Bluetooth a medias), se repetía sin
    /// fin. Ahora, tras un fallo, los cambios de ruta no vuelven a intentar hasta pasados `pausaTrasFallo` (30 s), y tras
    /// `fallosSeguidosMax` fallos seguidos se deja de intentar por ruta hasta abrir la app o hasta que termine una interrupción.
    static let fallosSeguidosMax = 3
    static func intentarPorRuta(fallosSeguidos: Int, ultimoFallo: Date, ahora: Date) -> Bool {
        if fallosSeguidos <= 0 { return true }
        if fallosSeguidos >= fallosSeguidosMax { return false }
        return ahora.timeIntervalSince(ultimoFallo) >= pausaTrasFallo
    }
    /// El paso «el anillo deja de intentarlo» se anota una sola vez: justo al llegar al máximo (no uno por vuelta).
    static func anotaRendido(fallosSeguidos: Int) -> Bool { fallosSeguidos == fallosSeguidosMax }
    /// El paso del fallo con la salida, la entrada y las dos frecuencias (para saber qué ruta lo provoca). Lleva «anillo» para
    /// que cuente en los pasos del anillo (LlamadaContinua.guardar guarda como mucho 15) y no saque a los de la voz. Sin nombres
    /// de aparatos: solo el tipo de puerto (p. ej. BluetoothHFP). Cabe en PasosAnillo.largo (140) con la hora.
    static func notaFallo(codigo: Int, salida: String, entrada: String, escucha: Double, microfono: Double, intentos: Int) -> String {
        "El anillo no pudo abrir el micrófono (\(codigo)) · salida \(salida) · entrada \(entrada) · escucha \(Int(escucha)) Hz · mic \(Int(microfono)) Hz · fallo \(intentos)"
    }

    /// Guardia 29-dic-2026 (Hub #2357): con el Bluetooth del carro, abrir el micrófono por manos libres (BluetoothHFP) falló con
    /// 2003329396 («what», error sin detalle) con y sin la cancelación de eco, y el anillo se quedó sin micrófono casi 6 min,
    /// hasta abrir la app: la ruta del carro tarda unos segundos en quedar lista. Ahora, si la salida o la entrada es manos
    /// libres, se reintenta a los 3, 8 y 15 s (unos 26 s en total) antes de rendirse. Estos reintentos no cuentan como fallos
    /// por ruta (fallosSeguidosMax): si no alcanzan, todo sigue como antes. Solo el tipo de puerto, nunca el nombre del aparato.
    static let puertoManosLibres = "BluetoothHFP"
    static let esperasManosLibres: [TimeInterval] = [3, 8, 15]
    static func reintentoManosLibres(salida: String, entrada: String, hechos: Int) -> TimeInterval? {
        guard salida == puertoManosLibres || entrada == puertoManosLibres else { return nil }
        return hechos >= 0 && hechos < esperasManosLibres.count ? esperasManosLibres[hechos] : nil
    }

    /// ¿Se puede poner la escucha del micrófono con este formato? (guardia 23-nov-2026: en llamada con el Bluetooth del carro,
    /// iOS cambió la ruta a manos libres y la app se cerró al reabrir el micrófono). Poner la escucha con un formato de 0 Hz,
    /// sin canales, o con una frecuencia distinta a la que da el micrófono de verdad (el viejo, de antes del cambio) lanza una
    /// excepción que Swift no atrapa y cierra la app. Si no coincide, mejor un error normal y otro intento en un momento.
    static func escuchaSegura(frecuencia: Double, canales: UInt32, frecuenciaMicrofono: Double) -> Bool {
        guard frecuencia > 0, canales > 0, frecuenciaMicrofono > 0 else { return false }
        return abs(frecuencia - frecuenciaMicrofono) < 1
    }

    static func avisar(activo: Bool, silencio: Bool, microfono: Bool, appActiva: Bool, yaAvisado: Bool) -> Bool {
        guard !appActiva, !yaAvisado else { return false }
        return !activo || !silencio || !microfono
    }
}

/// Los pasos de la voz que van al Hub (diagnóstico del anillo, ALMA_ANILLO con origen «app»): solo lo nuevo desde el último
/// envío y sin datos personales (el texto de un aviso, lo que Alma puso en el chat, lo que va entre «», correos).
enum PasosAnillo {
    static let maximo = 30
    static let largo = 140
    /// Pasos que llevan texto de Juan o de un aviso después de los dos puntos: se queda solo el inicio.
    static let conTexto = ["Aviso: ", "Alma lo puso en el chat: ", "Panel de Claudio: "]

    /// Lo nuevo de `pasos` después del último enviado (si ya no está en la lista, todo). Van por tandas de `maximo`,
    /// empezando por lo más viejo: lo que no cabe en esta vuelta va en la siguiente (antes se mandaban solo los últimos 14 y
    /// el principio de una llamada larga, donde está el porqué de un corte, se perdía).
    static func nuevos(_ pasos: [String], ultimoEnviado: String?) -> [String] {
        guard let u = ultimoEnviado, let i = pasos.lastIndex(of: u) else { return Array(pasos.prefix(maximo)) }
        return Array(pasos[pasos.index(after: i)...].prefix(maximo))
    }

    static func limpiar(_ pasos: [String]) -> [String] {
        pasos.suffix(maximo).map { linea in
            var s = linea
            for p in conTexto { if let r = s.range(of: p) { s = String(s[..<r.upperBound]) + "…"; break } }
            s = s.replacingOccurrences(of: "«[^»]*»", with: "«…»", options: .regularExpression)
            s = s.replacingOccurrences(of: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", with: "(correo)", options: .regularExpression)
            s = s.replacingOccurrences(of: "https?://\\S+", with: "(enlace)", options: .regularExpression)
            return String(s.prefix(largo))
        }.filter { !$0.isEmpty }
    }
}
