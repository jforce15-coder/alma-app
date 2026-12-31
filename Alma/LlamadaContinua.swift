import Foundation

/// Conversación continua (Juan, 16-nov-2026: «cada vez que hablo con Alma, se corta en automático»). En el Modo calle y en
/// conferencia Alma no se despide y NO cuelga: responde y se queda escuchando, y Juan sigue sin volver a decir «Alma». La
/// app cierra sola la conversación de ElevenLabs (cada minuto abierto gasta créditos) tras un silencio real, sin despedida ni
/// mensaje de error, y vuelve a escuchar «Alma» en el teléfono; al nombrarla otra vez, lleva de contexto lo que se hablaba.
/// Antes («Sin despedidas», Hub #576) la ficha le pedía colgar con end_call apenas respondía: eso era el corte.
///   · Conferencia: `silencio` s sin que nadie hable después de que Alma habló (45 de fábrica; `conferencia_silencio_s` en la
///     ficha del Hub) o `tope` s sin que Alma hable, aunque sigan hablando entre ellos (60; `conferencia_tope_s`), en una
///     pausa de 8 s; y si esa pausa no llega (una reunión), a los `tope` + 30 s en una pausa de 3 s (tope duro).
///   · Modo calle: los segundos del sueño de siempre (SuenoCalle; `calle_silencio_s`, `calle_tope_s`).
///   · Una llamada normal (la roca, el anillo) no la cierra el silencio; si su conexión se cae, la app la vuelve a abrir
///     sola con lo último que se dijo, y si Claudio no conecta vuelve Alma y lo dice en una frase.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/LlamadaContinua.
enum LlamadaContinua {
    /// Lo que la ficha le dice a Alma en el Modo calle y en conferencia. El Hub (voz.js) habla de «CONVERSACIÓN CONTINUA
    /// (lo dice la ficha)»: con estas dos palabras Alma sabe que la app cierra sola tras un silencio y que ella no cuelga por él.
    /// Despedida única (Juan, 23-nov-2026: «se despide una sola vez, después silencio y debe desconectar», en todos los
    /// modos): si Juan cierra la plática, Alma se despide una vez con end_call en el mismo turno (DespedidaUnica).
    static let regla = "CONVERSACIÓN CONTINUA: no te despidas por tu cuenta ni digas «aquí sigo». Cuando ya respondiste, quédate escuchando en silencio: Juan puede seguir hablándote sin volver a decir «Alma». Si lo que oyes no es para ti (hablan entre ellos, ruido) o nadie dice nada, usa skip_turn y no contestes; nunca uses end_call por un silencio ni después de responder. Solo si Juan se despide o dice que es todo, despídete UNA sola vez, corto, y usa end_call en ese mismo turno; después, nada más. Si lo dejas trabajando en segundo plano, di solo una frase corta y nueva cada vez de que lo haces y le avisas (como «Entendido, te aviso» o «Me encargo y te cuento»; nunca la misma seguida) y sigue escuchando: cuando esté, tú le avisas. La app cierra sola tras un silencio, sin que digas nada."

    // MARK: - Cuándo cierra sola la app

    /// 16-nov-2026 (23:43, Juan): con 30 s y el silencio contado desde lo último ESCRITO, la app cerraba mientras Juan
    /// explicaba un pedido largo. Ahora el silencio es silencio de verdad (nadie suena) y como mínimo 45 s.
    static let silencioConferencia: TimeInterval = 45
    static let silencioConferenciaMinimo: TimeInterval = 45
    /// En conferencia, la voz sin nada escrito cuenta como alguien hablando hasta 3 min (luego es ruido de fondo), y el tope
    /// sin que Alma hable solo cierra en una pausa de 8 s (no en la que se hace al pensar a media frase).
    static let ruidoConferencia: TimeInterval = 180
    static let pausaConferencia: TimeInterval = 8
    static let topeConferencia: TimeInterval = 60
    /// 17-nov-2026 (Juan: «al finalizar la conversación con Alma debe colgar y regresar al modo conferencia en escucha»): en
    /// una reunión la gente sigue hablando entre ella y la pausa de 8 s no llegaba nunca: la llamada quedaba abierta sin fin.
    /// Ahora, `margenDuro` s después del tope (90 s sin que Alma hable ni trabaje, de fábrica), cierra en una pausa de 3 s
    /// aunque sigan hablando. La conferencia sigue escuchando y, si vuelven a decir «Alma», ella sabe de qué iban.
    static let margenDuro: TimeInterval = 30
    /// Guardia 20-nov-2026: Juan dictando una instrucción larga (SuenoCalle.dictando) no es ruido hasta 6 min, y el tope
    /// duro no lo corta si se detiene a pensar unos segundos. Pasado esto, cierra igual (cada minuto gasta créditos).
    static let ruidoDictado: TimeInterval = 360

    /// Un número de la ficha del Hub, entre sus límites; si no viene (un Hub de antes), el de fábrica.
    static func segundos(_ valor: Double?, fabrica: TimeInterval, desde: TimeInterval, hasta: TimeInterval) -> TimeInterval {
        guard let v = valor, v > 0 else { return fabrica }
        return Swift.min(hasta, Swift.max(desde, v))
    }

    struct Tiempos: Equatable {
        let silencio: TimeInterval
        let tope: TimeInterval
        /// Voz sin nada escrito en este tiempo: ruido (no alguien hablando). Y la pausa que tiene que haber para el tope.
        var ruido: TimeInterval = SuenoCalle.soloRuido
        var pausa: TimeInterval = SuenoCalle.oyendo
        /// Tope duro (solo conferencia): sin que Alma hable en tanto tiempo, cierra en la primera pausa corta aunque hablen.
        var duro: TimeInterval? = nil
        /// Mientras Juan dicta (solo conferencia): la voz sin nada escrito cuenta como Juan hasta esto y no hay tope duro.
        var dictado: TimeInterval? = nil
    }

    /// ¿La app cierra sola esta llamada, y con qué segundos? nil: una llamada normal (no la cierra el silencio).
    /// La que abrió un aviso en conferencia (Alma abre) usa los segundos cortos del sueño hasta que Juan conteste: si nadie
    /// contesta el aviso, no se queda abierta medio minuto.
    /// Con Claudio nunca: la app no cierra por silencio una llamada con Claudio (Juan le explica pedidos largos; 16-nov-2026).
    static func tiempos(calle: Bool, conferencia: Bool, porAviso: Bool, juanHablo: Bool, claudio: Bool = false, deCalle: Tiempos, deConferencia: Tiempos) -> Tiempos? {
        if claudio { return nil }
        if calle { return deCalle }
        if conferencia { return porAviso && !juanHablo ? deCalle : deConferencia }
        return porAviso ? deCalle : nil
    }

    /// El paso que queda en el registro cuando la app cierra sola (o algo corta el audio): dice el modo y el porqué.
    /// `hablando`: sonaba alguien al cerrar (guardia 20-nov-2026: así se ve en la guardia si se cortó a Juan a media frase).
    static func pasoCierre(_ motivo: String, calle: Bool, conferencia: Bool, hablando: Bool = false) -> String {
        let m = hablando ? motivo + ", cerró con Juan hablando" : motivo
        if calle { return "Modo calle: cuelga (" + m + ") y vuelve a esperar «Alma»" }
        if conferencia { return "Conferencia: la llamada se cierra sola (" + m + ") y vuelve a escuchar «Alma»" }
        return "Alma abre: cuelga (" + m + ") y vuelve a escuchar"
    }

    /// Lo que se habló en la llamada pasa al contexto de la conferencia: si vuelven a decir «Alma», ella sabe de qué iban.
    static func contexto(_ reciente: [String], charla: [String], maximo: Int = 8) -> [String] {
        var todo = reciente
        for l in charla {
            let linea = "[con Alma] " + String(l.prefix(220))   // una respuesta larga no llena la ficha de la próxima llamada
            if !todo.contains(linea) { todo.append(linea) }
        }
        return Array(todo.suffix(maximo))
    }

    // MARK: - Si la conexión se cae

    enum TrasCorte: Equatable {
        /// Se vuelve a abrir la conversación de Alma sin colgar la llamada (el micrófono sigue).
        case reabrir
        /// Claudio no conectó o se cayó: vuelve Alma y lo dice en una frase.
        case volverConAlma
        /// Modo calle o conferencia: se cierra sin error y se vuelve a escuchar «Alma».
        case colgar
        /// No hay cómo seguir: se dice por qué y la llamada termina.
        case fallar
    }

    /// Una conexión de menos de esto que se cae no se reabre (algo la rechaza: reabrirla sería un bucle).
    static let minimoConectada: TimeInterval = 3
    /// Cuántas veces se reabre sola una misma llamada.
    static let maxReabrir = 2

    /// La conexión de la llamada se cayó (falló el socket, ElevenLabs cerró sin colgar o no contestó a tiempo): ¿qué sigue?
    /// `conectada`: cuánto llevaba conectada (nil si no llegó a conectar). `reabiertas`: las veces que ya se reabrió.
    /// `buscando`: Alma esperaba una herramienta (la secretaria) cuando se cortó. Guardia 19-nov-2026: Juan preguntó, Alma dijo
    /// «Déjame revisar…» y la llamada se cayó; tuvo que volver a llamar y repetirlo. Así se reabre sola también en el Modo
    /// calle y en conferencia (sin esto se cerraba y Juan se quedaba sin respuesta).
    /// `esperando`: Juan acababa de pedir algo y Alma todavía no le respondía (`juanEspera`). Juan, 19-nov-2026: en conferencia
    /// pidió algo, la conexión se cayó a los 11 s y la app colgó; Alma nunca contestó y tuvo que volver a abrir.
    /// `interrumpida`: la conexión se cayó mientras iOS tenía el audio interrumpido y el audio ya volvió (guardia 20-nov-2026):
    /// Juan no colgó ni se calló; otra app tomó el audio un momento. Se reabre también en conferencia y en el Modo calle.
    /// `cambio`: se cayó justo después de que el teléfono cambió de red o de salida de audio (`corteDeCambio`): Juan no colgó.
    /// `encargo`: hay un encargo en espera que sostiene la llamada (Decisión 054 del Hub): Juan espera su resultado. Guardia
    /// 30-dic-2026 (Hub #2402, conv_4801mb36bfgkfs48pmjes4wvfmkq): la secretaria devolvió «en proceso», el socket se cayó
    /// (NSPOSIXErrorDomain 57, app en segundo plano) y la conferencia colgó sola con Juan esperando; el resultado llegó al chat
    /// 94 s después. Ahora se reabre la misma conversación y el resultado entra a la llamada como siempre.
    static func trasCorte(claudio: Bool, calle: Bool, conferencia: Bool, conectada: TimeInterval?, reabiertas: Int, sinCreditos: Bool, buscando: Bool = false, esperando: Bool = false, interrumpida: Bool = false, cambio: Bool = false, encargo: Bool = false) -> TrasCorte {
        if sinCreditos { return .fallar }                                    // sin créditos no hay con quién volver
        if claudio { return reabiertas < maxReabrir ? .volverConAlma : .fallar }
        guard let c = conectada else { return .fallar }                      // Alma nunca contestó: se dice por qué
        if (calle || conferencia) && !buscando && !esperando && !interrumpida && !cambio && !encargo { return .colgar }
        return c >= minimoConectada && reabiertas < maxReabrir ? .reabrir : .fallar
    }

    /// Guardia 5-dic-2026 (en el carro, Modo calle, pidiendo una ruta): la salida pasó al Bluetooth del carro y 46 s después
    /// el socket de la voz se cayó («NSPOSIXErrorDomain 57»: socket no conectado). Juan no colgó ni se calló: al subir al
    /// carro el teléfono cambia de salida de audio y suele soltar el Wi-Fi de la casa. La app colgaba la conversación (Modo
    /// calle) o la pasaba a la voz de respaldo, y Alma tardaba 17 s en contestar. Un corte que llega hasta `rutaCorte` s
    /// después de un cambio de salida, o hasta `redCorte` s después de un cambio de red (Wi-Fi ↔ datos, o se fue y volvió),
    /// es «de cambio»: se reabre la misma conversación con ElevenLabs y no cuenta como señal mala.
    static let rutaCorte: TimeInterval = 90, redCorte: TimeInterval = 30
    static func corteDeCambio(desdeRuta: TimeInterval?, desdeRed: TimeInterval?) -> Bool {
        if let r = desdeRuta, r >= 0, r <= rutaCorte { return true }
        if let n = desdeRed, n >= 0, n <= redCorte { return true }
        return false
    }

    // MARK: - Si iOS interrumpe el audio a media llamada

    /// Guardia 20-nov-2026: Juan iba en la calle con la Guía de camino y la llamada en conferencia (en pausa); otra app tomó
    /// el audio un momento (iOS, motivo 0, con la app en segundo plano) y la app colgó en el acto: ElevenLabs lo vio como un
    /// corte (1006, porque iOS suspendió la app antes de que saliera el cierre). Ahora, en conferencia y en el Modo calle, la
    /// llamada espera hasta `esperaInterrupcion` s a que iOS devuelva el audio y sigue la misma conversación; si no vuelve,
    /// cuelga con un cierre limpio (1000) y con tiempo para que salga.
    static let esperaInterrupcion: TimeInterval = 10
    /// Tiempo que se le pide a iOS para que el aviso de cierre salga antes de que suspenda la app (en segundo plano).
    static let tiempoCierre: TimeInterval = 3

    /// ¿Se espera a que vuelva el audio en vez de colgar? Solo en una llamada que la app cierra sola (conferencia, Modo
    /// calle, la que abrió un aviso). No con una llamada de teléfono (Juan va a hablar por teléfono: se cuelga como antes) ni
    /// cuando iOS suspendió la app (motivo 1, appWasSuspended: no hay a qué volver).
    /// Guardia 18-dic-2026 (Hub #1877 parte 2): en una llamada normal (la roca, el anillo), con la app a la vista, iOS
    /// interrumpió el audio (motivo 0) pegado a un cambio de salida y la app colgó en el acto sin que Juan se despidiera.
    /// Ahora también espera la llamada normal si la app está a la vista o si la interrupción vino pegada a un cambio de ruta
    /// (`pegadaARuta`, la misma regla de volverAlCambiarRuta). En segundo plano y sin cambio de ruta, cuelga como antes.
    static func esperaTrasInterrupcion(continua: Bool, motivo: UInt?, telefono: Bool, aLaVista: Bool = false, pegadaARuta: Bool = false) -> Bool {
        guard !telefono, motivo != 1 else { return false }
        return continua || aLaVista || pegadaARuta
    }

    /// Guardia 2-dic-2026 (en el carro): al conectarse el teléfono al manos libres del carro (Bluetooth), iOS interrumpió el
    /// audio de la conferencia 2 s después del cambio de ruta y nunca avisó que terminó: a los 10 s la llamada se cerró sola
    /// sin que Juan se despidiera. Si la interrupción vino pegada a un cambio de ruta (`rutaInterrupcion` s antes o después) y
    /// no hay llamada de teléfono, al vencer la espera se intenta volver UNA vez (tomar el audio y abrir el micrófono, como
    /// cuando iOS sí avisa); si no se puede, se cuelga como antes.
    static let rutaInterrupcion: TimeInterval = 3
    static func volverAlCambiarRuta(cambioRuta: Date?, interrumpida: Date, telefono: Bool) -> Bool {
        guard !telefono, let c = cambioRuta else { return false }
        return abs(interrumpida.timeIntervalSince(c)) <= rutaInterrupcion
    }

    /// Al vencer la espera sin que iOS avise que terminó: ¿se intenta tomar el audio UNA vez antes de colgar? Con cambio de
    /// ruta (como antes) y, en una llamada normal, también si la app estaba a la vista (guardia 18-dic-2026). Nunca con
    /// una llamada de teléfono.
    static func intentaVolverAlVencer(continua: Bool, aLaVista: Bool, pegadaARuta: Bool, telefono: Bool) -> Bool {
        guard !telefono else { return false }
        return pegadaARuta || (!continua && aLaVista)
    }

    /// Guardia 18-dic-2026: el paso de la interrupción se cortaba a 140 caracteres y no decía quién tenía el audio. Va en un
    /// paso aparte: qué pieza de Alma lo pidió por última vez (SesionAudio) y si otra app suena.
    static func notaAudio(ultimo: String?, hace: TimeInterval?, otraSuena: Bool, callarOtras: Bool) -> String {
        var t = "Audio al interrumpir · lo pidió " + String((ultimo ?? "?").prefix(40))
        if let h = hace { t += String(format: " hace %.0f s", max(0, h)) }
        t += otraSuena ? " · otra app suena" : " · ninguna otra app suena"
        if callarOtras { t += " · iOS pide callar lo secundario" }
        return String(t.prefix(120))
    }

    /// Guardia 20-nov-2026 (Maricarmen): por qué una interrupción colgó en el acto, para el registro ("" si se espera).
    /// La espera vale igual con ElevenLabs y con la voz local (voz de respaldo, Maricarmen, Claudio local): las dos van
    /// con la llamada en estado «hablando».
    static func porQueNoEspera(hablando: Bool, continua: Bool, motivo: UInt?, telefono: Bool, aLaVista: Bool = false, pegadaARuta: Bool = false) -> String {
        if !hablando { return "la llamada todavía no estaba conectada" }
        if !continua && !aLaVista && !pegadaARuta { return "llamada normal en segundo plano y sin cambio de salida" }
        if telefono { return "hay una llamada de teléfono" }
        if motivo == 1 { return "iOS suspendió la app" }
        return ""
    }

    /// Con la voz local la frase que se dijo mientras iOS tenía el audio no sonó (VozNativa la tira): al volver el audio se
    /// repite si empezó durante la interrupción o todavía sonaba cuando empezó. Una frase que ya había terminado, no.
    static func repetirTrasInterrupcion(empezoDecir: Date?, finVoz: Date?, interrumpida: Date) -> Bool {
        guard let e = empezoDecir else { return false }
        return e >= interrumpida || (finVoz ?? .distantFuture) > interrumpida
    }

    /// La conexión se cayó mientras el audio estaba interrumpido y la llamada se reabrió: Alma no saluda con frase fija.
    static let pedidoTrasInterrupcion = "(Otra app tomó el audio un momento y la llamada se reabrió. Si me estabas respondiendo algo, termínalo en una frase corta; si no, no digas nada y sigue escuchando.)"

    /// ElevenLabs cierra la conversación a los 15 min (max_duration_seconds 900) con un cierre normal, igual que cuando Alma
    /// cuelga. Si la llamada llevaba ese tiempo, no colgó ella: se vuelve a abrir.
    static let duracionMaxima: TimeInterval = 900
    static func cerroPorDuracion(conectada: TimeInterval) -> Bool { conectada >= duracionMaxima - 20 }

    /// Guardia 20-nov-2026: cuando Alma cuelga (end_call), el error de la escucha («El socket no está conectado», 57) a veces
    /// llega ANTES que el aviso de cierre. Si el socket ya trae su código de cierre (1000 u otro), no es un corte: se decide
    /// con la misma regla del cierre (colgó, 15 min o Claudio al empezar). Solo sin código (0) es un corte de verdad.
    static func cierreVistoAlEscuchar(codigo: Int) -> Bool { codigo != 0 }

    /// Claudio «colgó» a los pocos segundos de entrar y sin que Juan le dijera nada: no es una despedida, algo cerró su
    /// conversación al empezar (una protección, un permiso). Se trata como un corte: vuelve Alma y lo dice.
    static let claudioRecienEntro: TimeInterval = 10
    static func cierreAlEmpezar(claudio: Bool, conectada: TimeInterval, juanHablo: Bool) -> Bool {
        claudio && conectada < claudioRecienEntro && !juanHablo
    }

    /// El reloj de «no contestó en 12 s» es de UN intento de conexión: el de un intento anterior (otra llamada, o el
    /// agente de antes de cambiar a Claudio) no puede cortar la conexión de ahora. Guardia (Hub #907): el reloj también
    /// lleva su llamada; si Juan colgó mientras conectaba y volvió a llamar antes de 4 s, el reloj viejo ya no es de esta.
    static func vencio(intentoDelReloj: Int, intentoActual: Int, llamadaDelReloj: Date, llamadaActual: Date, conectando: Bool) -> Bool {
        conectando && intentoDelReloj == intentoActual && llamadaDelReloj == llamadaActual
    }

    /// Lo primero que dice Alma al reabrir: así Juan sabe qué pasó, en una frase.
    static let fraseTrasCorte = "Perdón, se cortó un momento. Sigue, te escucho."
    static func fraseSinClaudio(conectado: Bool) -> String {
        conectado ? "Se cortó la llamada con Claudio. Sigo yo contigo: ¿qué necesitas?" : "No pude pasarte con Claudio. Sigo yo contigo: ¿qué necesitas?"
    }

    /// Se cortó mientras Alma buscaba algo: Alma no saluda con una frase fija (después se quedaría callada esperando a Juan);
    /// la app le manda este turno y ella dice en corto que se cortó y lo busca otra vez, sin que Juan lo repita.
    /// ¿Juan quedó esperando? Dijo algo (de 2 palabras o más) hace menos de `esperaMaxima` s y la voz todavía no le respondía.
    /// Más viejo que eso ya no es «lo que acaba de pedir» (en conferencia, la charla que no es para Alma también llega).
    static let esperaMaxima: TimeInterval = 45
    static func juanEspera(juan: Date?, voz: Date?, palabras: Int, ahora: Date) -> Bool {
        guard palabras >= 2, let e = esperaSinRespuesta(juan: juan, voz: voz, ahora: ahora) else { return false }
        return e <= esperaMaxima
    }

    /// Se cortó con Juan esperando respuesta: igual que al buscar, sin frase fija; Alma atiende lo último que le pidió. Si lo
    /// último no era para ella (conferencia), se queda callada.
    static let pedidoTrasCorteEsperando = "(Se cortó la llamada justo después de lo último que dije y no alcanzaste a responder. Si era un pedido o una pregunta para ti, dime en una frase corta que se cortó y atiéndelo ahora, sin preguntarme de nuevo: lo último que se dijo está en tu ficha. Si no era para ti, no digas nada y sigue escuchando.)"

    // MARK: - Se cortó mientras Juan hablaba (guardia 16-dic-2026, Hub #1526, parte 4)

    /// conv_3601ma03fdqve5ws10qy6pzjntra: el socket se cayó con Juan a media frase. Su turno todavía no llegaba escrito
    /// (no había user_transcript), así que `juanEspera` daba false; la app reabrió (conv_1501ma03g9tre7jbpgvfysb6pgc1) con
    /// `fraseTrasCorte` y lo que Juan llevaba dicho se perdió. Ahora la app guarda la voz del turno abierto de Juan y, si se
    /// corta mientras él hablaba, se la manda otra vez a la conversación nueva como su turno, sin frase de entrada.
    enum TurnoAlCorte { case juan, alma, nadie }
    /// Segundos de voz de Juan para contar como un turno abierto: el mismo umbral que RespaldoReglas.minDicho.
    static let minVozTurno: Double = 0.25
    /// Juan «hablaba» si su última voz fue hace esto o menos.
    static let hablabaHasta: TimeInterval = 3
    /// ¿De quién era el turno al cortarse? `vozJuanSeg`: voz de Juan en su turno abierto (sin respuesta todavía).
    /// `desdeVozJuan` / `desdeVozAlma`: hace cuánto sonó cada uno (nil: no sonó; 0: suena ahora).
    static func turnoAlCorte(vozJuanSeg: Double, desdeVozJuan: TimeInterval?, desdeVozAlma: TimeInterval?) -> TurnoAlCorte {
        if vozJuanSeg >= minVozTurno, let j = desdeVozJuan, j >= 0, j <= hablabaHasta, desdeVozAlma.map({ $0 > j }) ?? true { return .juan }
        if let a = desdeVozAlma, a <= 1 { return .alma }
        return .nadie
    }
    /// Lo más que se guarda (y se reenvía) del turno abierto de Juan, en segundos; lo más viejo sale primero.
    static let maxReenvio: TimeInterval = 30
    /// Una cola larga no sale de golpe al socket nuevo: va en tandas de `tandaReenvio` pedazos cada `pausaTanda` s.
    static let tandaReenvio = 8
    static let pausaTanda: TimeInterval = 0.25
    /// Lo que la ficha de la conversación reabierta suma cuando se cortó mientras Juan hablaba.
    static let fichaJuanHablaba = "SE CORTÓ MIENTRAS JUAN TE HABLABA: lo que llevaba dicho te llega otra vez como su turno, y puede venir a medias. Sigue desde ahí: si ya se entiende el pedido, atiéndelo; si falta algo, pregunta solo lo que falta. Nunca le pidas que repita todo ni digas «dime qué necesitas»."

    /// Guardia 16-dic-2026 (Hub #1526, parte 4; conv_3601ma03fdqve5ws10qy6pzjntra): el corte (error 57) vino de un cambio de
    /// red que no quedaba en los pasos. ¿Qué cambió justo antes del corte? «red» o «salida» (la más reciente si fueron las
    /// dos), con las mismas ventanas que `corteDeCambio`; nil si ninguna.
    static func causaCambio(desdeRuta: TimeInterval?, desdeRed: TimeInterval?) -> String? {
        let ruta = desdeRuta.flatMap { $0 >= 0 && $0 <= rutaCorte ? $0 : nil }
        let red = desdeRed.flatMap { $0 >= 0 && $0 <= redCorte ? $0 : nil }
        switch (ruta, red) {
        case let (r?, n?): return n <= r ? "red" : "salida"
        case (_?, nil): return "salida"
        case (nil, _?): return "red"
        default: return nil
        }
    }
    /// La red cambió poco antes del corte (hasta `redCorte` s, la ventana de `corteDeCambio`): va en el paso del cierre.
    /// `de`: solo el tipo, como «wifi → datos».
    static func notaRed(cambio: Date?, de: String, ahora: Date) -> String {
        guard let c = cambio else { return "" }
        let hace = ahora.timeIntervalSince(c)
        guard hace >= 0, hace <= redCorte else { return "" }
        return String(format: " · la red cambió hace %.0f s", hace) + (de.isEmpty ? "" : " (" + de + ")")
    }

    // MARK: - Juan le contestó a Alma y ella no responde (guardia 20-nov-2026)

    /// conv_1601…: Alma preguntó «¿qué le digo?», Juan contestó a los 8 s y ElevenLabs nunca respondió a ese turno; a los
    /// 60 s la app cerró por tope y el pedido se perdió. Ahora, si Juan le contesta a Alma (su turno llegó escrito hasta
    /// `arranqueRespuesta` s después de que ella habló o de que se abrió la llamada) y ella no responde ni usa una herramienta:
    ///   · la app no cierra por tope ni por silencio (`esperar`);
    ///   · a los `recordarTras` s le manda a Alma un recordatorio por la misma conversación (`recordar`, una sola vez);
    ///   · a los `reabrirTras` s reabre la conversación con lo último que se dijo (`reabrir`, como un corte con Juan esperando),
    ///     si aún se puede reabrir (`maxReabrir`).
    /// Pasados `esperaMaxima` s del turno, todo vuelve a lo de siempre: sin bucle y sin gastar créditos de más. En una reunión,
    /// la charla que no sigue a lo que dijo Alma no cuenta (no es una respuesta para ella).
    static let arranqueRespuesta: TimeInterval = 25
    static let recordarTras: TimeInterval = 10
    static let reabrirTras: TimeInterval = 20
    enum SinRespuesta: Equatable { case esperar, recordar, reabrir }
    /// `juan`: cuándo llegó el último turno de Juan. `respondio`: lo último que hizo Alma después (su respuesta o una
    /// herramienta). `alma`: cuándo terminó de hablar Alma (o se abrió la conversación). nil: no aplica, las reglas de siempre.
    /// Guardia 27-nov-2026 (conv_6601…): con una frase larga de Juan (61 palabras), ElevenLabs mandó la respuesta de Alma y
    /// la herramienta (la secretaria) ANTES del turno escrito de Juan. El reloj creyó que Alma no había respondido, le recordó
    /// a los 10 s y reabrió a los 20 s justo cuando llegaba la respuesta. Ahora:
    ///   · si una herramienta está corriendo (`herramienta`), Alma sí está atendiendo: nada que recordar ni reabrir;
    ///   · con un turno largo (`palabrasLargas` o más), una respuesta que llegó hasta `adelantoRespuesta` s antes del turno
    ///     escrito cuenta como respuesta a ese turno. Con un turno corto («sí», «Flor») no: ahí el orden no se cruza.
    static let adelantoRespuesta: TimeInterval = 3
    static let palabrasLargas = 8
    static func sinRespuesta(juan: Date?, respondio: Date?, alma: Date, palabras: Int, ahora: Date, recordado: Bool, puedeReabrir: Bool,
                             herramienta: Bool = false) -> SinRespuesta? {
        guard !herramienta else { return nil }
        if let j = juan, let r = respondio, r < j, palabras >= palabrasLargas, j.timeIntervalSince(r) <= adelantoRespuesta { return nil }
        guard palabras >= 1, let j = juan, alma != .distantPast, j.timeIntervalSince(alma) <= arranqueRespuesta,
              let e = esperaSinRespuesta(juan: j, voz: respondio, ahora: ahora), e < esperaMaxima else { return nil }
        if e >= reabrirTras && puedeReabrir { return .reabrir }
        if e >= recordarTras && !recordado { return .recordar }
        return .esperar
    }
    /// Lo que la app le manda a Alma (como si lo dijera Juan) a los `recordarTras` s sin respuesta.
    static let recordatorio = "(No me respondiste a lo último que te dije. Si era para ti, respóndelo ahora en corto, sin preguntarme de nuevo; si no era para ti, no digas nada y sigue escuchando.)"
    /// Guardia 7-dic-2026 (conv_8101…, conferencia): ElevenLabs manda «...» como turno de Juan cuando solo hubo silencio, y la
    /// app callaba la respuesta de Alma a ese turno («¿Sigues ahí?» o una repetida). El vigilante creía que Juan esperaba:
    /// a los 10 s mandaba el recordatorio y a los 20 s reabría la llamada sin nada pendiente. Ahora solo un turno con palabras
    /// reales arma el vigilante, y una respuesta de Alma cuenta aunque la app la calle.
    /// Turno real: tiene al menos una letra o un número y no es una nota de la app (las notas van entre paréntesis).
    static func esTurnoReal(_ texto: String) -> Bool {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("(") && t.hasSuffix(")") { return false }
        return t.contains(where: { $0.isLetter || $0.isNumber })
    }
    /// Lo que el vigilante sabe de la conversación: el último turno real de Juan y la última respuesta de Alma (suene o no).
    struct VigiaRespuesta: Equatable {
        private(set) var turnoJuan: Date?
        private(set) var palabras = 0
        private(set) var respondio: Date?
        /// Llegó un turno escrito de Juan. Solo lo arma si es real; true si lo armó.
        @discardableResult mutating func turno(_ texto: String, ahora: Date) -> Bool {
            guard LlamadaContinua.esTurnoReal(texto) else { return false }
            turnoJuan = ahora
            palabras = texto.split(whereSeparator: { $0.isWhitespace }).count
            return true
        }
        /// Alma respondió (aunque la app calle su voz: «¿Sigues ahí?» en calle o conferencia, o una respuesta repetida).
        mutating func respuesta(ahora: Date) { respondio = ahora }
    }

    static let pedidoTrasCorteBuscando = "(Se cortó la llamada mientras buscabas lo que te pedí. Dime en una frase corta que se cortó y búscalo otra vez ahora, sin preguntarme de nuevo: lo último que se dijo está en tu ficha.)"

    /// Lo que se suma al paso de un corte para saber la causa (guardia 19-nov-2026: el 1006 no dejaba ver nada): qué
    /// herramienta corría y desde hace cuánto, por dónde salía el audio (el tipo, no el nombre del aparato), si la app estaba
    /// en segundo plano y si había una llamada de teléfono.
    static func notaCorte(herramienta: String?, desde: Date?, ahora: Date, salida: String, enFondo: Bool, telefono: Bool) -> String {
        var t = ""
        if let h = herramienta, !h.isEmpty {
            t += " · herramienta " + String(h.prefix(30)) + " en curso" + (desde.map { String(format: " hace %.0f s", max(0, ahora.timeIntervalSince($0))) } ?? "")
        }
        t += " · salida " + (salida.isEmpty ? "?" : String(salida.prefix(24)))
        t += enFondo ? " · app en segundo plano" : " · app a la vista"
        if telefono { t += " · había una llamada de teléfono" }
        return t
    }

    /// Guardia Hub #907 parte 2 (21-nov-2026): una llamada se cortó con 1006 a los 125 s mientras la secretaria tardaba 28 s.
    /// Para saber si la red ya estaba muda antes del corte: cuánto llevaba ElevenLabs sin mandar nada (ni ping). Corto (menos
    /// de `redViva` s) no se anota: la red estaba viva y el corte fue de golpe.
    static let redViva: TimeInterval = 5
    static func notaSilencioRed(ultimo: Date, ahora: Date) -> String {
        if ultimo == .distantPast { return " · ElevenLabs no había mandado nada" }
        let hace = ahora.timeIntervalSince(ultimo)
        guard hace >= redViva else { return "" }
        return String(format: " · ElevenLabs llevaba %.0f s sin mandar nada (ni ping): la red ya estaba muda", hace)
    }

    /// El audio cambió de ruta poco antes del corte (Juan, 19-nov-2026: el Modo compañero pasó el micrófono al del iPhone con
    /// audífonos Bluetooth y 11 s después se cayó el socket). Si fue en los últimos `rutaReciente` s, va en el paso del corte.
    static let rutaReciente: TimeInterval = 15
    static func notaRuta(cambio: Date?, motivo: UInt, salida: String, ahora: Date) -> String {
        guard let c = cambio else { return "" }
        let hace = ahora.timeIntervalSince(c)
        guard hace >= 0, hace <= rutaReciente else { return "" }
        return String(format: " · el audio cambió de ruta hace %.0f s (motivo %d → ", hace, Int(motivo)) + (salida.isEmpty ? "?" : String(salida.prefix(24))) + ")"
    }

    /// «Voz enviada» cada 10 s: lo normal (casi 10 s de 10) no se anota; con eso se llenaba el registro del Hub y se perdía
    /// el cierre de la llamada. Solo se anota cuando el micrófono mandó poco (ahí sí dice algo).
    static let vozNormal: Double = 9
    static func anotaVozEnviada(_ segundos: Double) -> Bool { segundos < vozNormal }

    /// La última señal de vida de la llamada (cada 10 s, en el teléfono): si iOS cierra la app o la app falla a media
    /// llamada no queda ningún paso del cierre (ElevenLabs solo ve un 1006). Al abrir otra vez, este paso dice dónde iba.
    /// `cerroJuan`: iOS avisó que la app se iba a cerrar (willTerminate) con la llamada abierta: es Juan que la quitó de las
    /// apps abiertas, no un fallo (guardia 5-dic-2026: antes no se podía saber si fue un fallo o si la cerró por no oír nada).
    static func pasoAppCerrada(ultimoPaso: String?, latido: String?, cerroJuan: Bool = false) -> String {
        var t = cerroJuan ? "Cerraste la app a media llamada (la quitaste de las apps abiertas), sin tocar Terminar: no fue un fallo"
                          : "La app se cerró a media llamada (iOS la terminó o falló), sin que tocaras Terminar"
        if let l = latido, !l.isEmpty { t += " · última señal: " + String(l.prefix(120)) }
        if let p = ultimoPaso, !p.isEmpty { t += " · último paso: " + String(p.prefix(80)) }
        return t
    }

    /// La ficha de la conversación reabierta: lo último que se dijo va al final de quien_llama, para seguir donde iban.
    /// `juanHablaba` (guardia 16-dic-2026, Hub #1526, parte 4): se cortó a media frase de Juan y su voz se reenvía.
    static func ficha(_ quienLlama: String, frase: String, charla: [String], porClaudio: Bool, juanHablaba: Bool = false) -> String {
        let que = porClaudio ? "NO SE PUDO SEGUIR CON CLAUDIO y volviste tú" : "SE CORTÓ LA CONEXIÓN un momento y la app la volvió a abrir"
        let dijo = frase.isEmpty ? ". Lo que sigue te llega como un turno de Juan." : ": ya le dijiste «" + frase + "»."
        var t = quienLlama + "\n\n" + que + dijo + " No saludes ni te presentes otra vez; sigue exactamente donde iban."
        if juanHablaba { t += " " + fichaJuanHablaba }
        if !charla.isEmpty { t += " LO ÚLTIMO QUE SE DIJO:\n" + charla.suffix(6).joined(separator: "\n") }
        return t
    }

    // MARK: - El saludo se oye entero (Juan, 16-nov-2026: «sale el subtítulo pero no la voz»)

    /// Al despertar con «Alma» (Modo Inicio, conferencia), lo que el micrófono guardó mientras conectaba (el «Alma», la
    /// señal, la reunión) llegaba a ElevenLabs junto con el saludo: lo tomaba como que Juan interrumpía y cortaba la voz al
    /// instante (el subtítulo sí salía completo). Mientras suena el saludo no se manda lo del micrófono (va silencio) y lo
    /// guardado se tira; después, todo como siempre. Como mucho `topeSaludo` s, por si el audio no llega.
    static let topeSaludo: TimeInterval = 8
    static let colaSaludo: TimeInterval = 0.3
    /// ¿Se protege este primer mensaje? Solo un saludo de Alma (no vacío: si Juan ya hablaba, Alma lo escucha).
    static func protegeSaludo(primero: String) -> Bool { !primero.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// ¿Sigue protegido? Hasta que el saludo terminó de sonar (y un respiro), o el tope desde que se pidió.
    static func saludoSigue(desde: Date, ahora: Date, sono: Bool, finVoz: Date) -> Bool {
        if ahora.timeIntervalSince(desde) >= topeSaludo { return false }
        if !sono { return true }
        return ahora < finVoz.addingTimeInterval(colaSaludo)
    }

    // MARK: - La voz de Alma se oye (Juan, 16-nov-2026: «todo el audio previo estaba en mute y el saludo no se escuchó»)

    /// El volumen de la voz de Alma en la llamada: siempre entero. El micrófono en pausa y el modo chat ya no lo bajan
    /// (antes el mudo la dejaba en 0 y Alma hablaba sin que se oyera).
    static let volumenVoz: Float = 1
    /// ¿Se pasa la voz al parlante? Solo si sale por el auricular de oreja (AVAudioSession.Port.builtInReceiver, «Receiver»):
    /// con la cancelación de eco iOS a veces la deja ahí y, lejos de la cara, suena como en mudo. Audífonos, Bluetooth,
    /// CarPlay o el parlante no se tocan.
    static func aParlante(salida: String) -> Bool { salida == "Receiver" }
    /// El volumen del teléfono casi en cero (menos de 10 %): se avisa en el registro.
    static func volumenBajo(_ v: Float) -> Bool { v < 0.1 }
    /// Volumen casi en cero en la llamada (guardia 5-dic-2026: la voz salía al 5 % y solo quedaba en el registro): un aviso en
    /// pantalla mientras siga bajo (se quita solo al subirlo) y una vibración, una vez por llamada.
    static func avisoVolumen(volumen: Float, enLlamada: Bool) -> Bool { enLlamada && volumenBajo(volumen) }
    static func vibrarVolumen(aviso: Bool, yaVibro: Bool) -> Bool { aviso && !yaVibro }
    static let textoVolumenBajo = "Sube el volumen para oír a Alma"

    // MARK: - El registro de pasos (para saber por qué se cortó)

    /// Cuántos pasos se guardan en el teléfono para el Hub. Antes la lista se borraba al empezar cada llamada: si la
    /// siguiente empezaba antes de la vuelta de avisos (45 s), los pasos de la que se cortó se perdían.
    static let pasosGuardados = 60
    /// Guardia del 18-nov-2026: los pasos del anillo (música que suena o para, toques, el audio del anillo) se repiten mucho y
    /// empujaban fuera los de la voz: de dos llamadas cortadas ya no quedaba nada. Ahora los del anillo guardan como mucho
    /// `anilloGuardados` (los más nuevos) y nunca sacan a los de la voz.
    static let anilloGuardados = 15
    static func esPasoAnillo(_ linea: String) -> Bool {
        let n = linea.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        return n.contains("anillo") || n.contains("toque repetido") || n.contains("musica de otra app") || n.contains("spotify")
    }
    static func guardar(_ lista: [String], _ paso: String) -> [String] {
        var l = lista + [paso]
        var anillo = l.filter { esPasoAnillo($0) }.count
        while anillo > anilloGuardados, let i = l.firstIndex(where: { esPasoAnillo($0) }) { l.remove(at: i); anillo -= 1 }
        return Array(l.suffix(pasosGuardados))
    }

    /// El último turno de Juan quedó sin respuesta de la voz: cuántos segundos lleva esperando (nil si contestó o no habló).
    /// Va en el paso del cierre: así se ve si la llamada se cayó con Juan esperando (guardia 18-nov: 40 s hablando y nada).
    static func esperaSinRespuesta(juan: Date?, voz: Date?, ahora: Date) -> TimeInterval? {
        guard let j = juan else { return nil }
        if let v = voz, v >= j { return nil }
        return max(0, ahora.timeIntervalSince(j))
    }
    /// El texto que se suma al paso del cierre (vacío si no hay nada que decir).
    static func notaCierre(juan: Date?, voz: Date?, ahora: Date, palabras: Int) -> String {
        guard let e = esperaSinRespuesta(juan: juan, voz: voz, ahora: ahora) else { return "" }
        return String(format: " · el último turno de Juan (%d palabras) quedó sin respuesta hace %.0f s", palabras, e)
    }

    // MARK: - Sin «¿sigues ahí?» (Juan, 17-nov-2026)

    /// «En modo conferencia y modo calle, eliminar completamente la pregunta de si Juan sigue ahí. Si hay silencio o ruido,
    /// quedarse en silencio esperando el llamado sin insistir.» La ficha ya se lo prohíbe, pero ElevenLabs le da un turno a
    /// Alma tras unos segundos de silencio y a veces lo usa para preguntarlo. La app lo calla: si lo que Alma va a decir es
    /// solo esa pregunta (una frase corta), su voz no suena y la llamada sigue escuchando hasta que Juan hable.
    /// Si la pregunta va pegada a una respuesta de verdad (más de `palabrasMaximas` palabras), se deja: no se pierde lo que respondió.
    static let palabrasMaximas = 12
    static let preguntasDeSilencio = ["sigues ahi", "siguen ahi", "sigue ahi", "seguis ahi", "sigues ahi juan", "estas ahi", "estan ahi",
                                      "esta ahi", "sigues conmigo", "siguen conmigo", "sigues en linea", "todavia estas", "aun estas",
                                      "me escuchas", "me oyes", "me escuchan", "me oyen", "hay alguien", "se corto", "se cayo",
                                      "sigues por ahi", "estas por ahi", "estas ocupado", "puedes hablar",
                                      // Las 10 formas que Alma alterna (Juan, 10-dic-2026; Hub voz.js VOZ_PRESENCIA_)
                                      "todo bien por ahi", "te perdi", "estas conmigo", "andas por ahi", "me oyes bien"]
    static func esPreguntaDeSilencio(_ texto: String) -> Bool {
        let n = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
        let palabras = n.split(separator: " ").map(String.init)
        guard !palabras.isEmpty, palabras.count <= palabrasMaximas else { return false }
        let junto = " " + palabras.joined(separator: " ") + " "
        if preguntasDeSilencio.contains(where: { junto.contains(" " + $0 + " ") }) { return true }
        // Solo «¿Hola?» o «¿Juan?» (con o sin «Alma aquí»): también es preguntar si sigue ahí.
        let resto = palabras.filter { !["hola", "juan", "oye", "alma", "aqui", "estoy", "eh", "mm", "este"].contains($0) }
        return resto.isEmpty && (palabras.contains("hola") || palabras.contains("juan")) && texto.contains("?")
    }

    // MARK: - Los pasos salen a media llamada (guardia 16-dic-2026, Hub #1526 parte 4)

    /// Cada cuánto salen los pasos al Hub con la llamada abierta (cada vuelta es una llamada al Apps Script).
    static let pasosEnLlamadaCada: TimeInterval = 20
    /// ¿Mandar ya los pasos nuevos al Hub? Una llamada se cortó a los 36 s y el Hub no supo nada: los pasos solo salían con
    /// vozAvisos, que no pregunta a media llamada, y la app se cerró antes de colgar. Ahora salen al conectar y con cada aviso
    /// de la guía (`forzar`, con 3 s de respiro para no repetir) y cada 20 s. Solo con la llamada abierta.
    static func mandarPasosEnLlamada(hablando: Bool, ultimoEnvio: Date, ahora: Date, forzar: Bool) -> Bool {
        guard hablando else { return false }
        let pasado = ahora.timeIntervalSince(ultimoEnvio)
        return forzar ? pasado > 3 : pasado >= pasosEnLlamadaCada
    }
}
