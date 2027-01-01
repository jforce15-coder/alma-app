import AVFoundation
import AudioToolbox
import CallKit
import Foundation
import MediaPlayer
import Security
import UIKit
import UserNotifications

/// Alma por voz dentro de la app, también con el teléfono bloqueado.
/// · «Alma con el anillo» encendido: la app queda lista en segundo plano como la app de audio del teléfono
///   (un audio en silencio la mantiene viva y en «Reproduciendo»). El anillo en modo Music manda su toque como el botón
///   de unos audífonos → doble toque: Alma escucha y responde · otro doble toque: pausa · otro: retoma.
/// · La voz es el mismo agente de ElevenLabs del Hub (websocket con la URL firmada del Hub). La ficha (quién eres, saludo y
///   contexto reciente) se pide al Hub con tu sesión, igual que la voz de las web apps, y la llamada se liga a tu chat.
/// · Más rápido: la ficha y la URL firmada quedan pedidas de antemano (cada 9 min); al doble toque suena la señal
///   enseguida y lo que dices se guarda mientras conecta.
/// · Pausa: dos toques mientras hablan pausan (Alma espera). Otros dos la retoman. Si no se retoma en 25 s, lo dicho se
///   toma como enviado: Alma responde y la conversación se cierra sola. Con el manos libres del carro, hablar en pausa la
///   retoma desde 3 veces el ruido del carro; un toque pegado a un cambio de salida no pausa, y si Alma no responde tras
///   la pausa larga vuelve a escuchar en vez de colgar (Hub #1178, parte 5).
/// · Si un pedido tarda más de lo que la llamada aguanta, Alma lo sigue en segundo plano y cuelga (end_call). Al colgar así,
///   la app queda lista para el anillo mientras Alma trabaja: dos toques y vuelves a hablar (y queda «Alma con el anillo»).
/// · Avisos: cada 45 s pregunta al Hub si terminó algo que necesita algo de ti y lo muestra como notificación. Alma no lo
///   dice sola: al volver a hablarle empieza por el tema por retomar más importante (lo elige el Hub).
/// · Alma abre (Hub #509 T4, AlmaAbre.swift): en Modo calle o conferencia, el resultado de uno de tus pedidos recientes
///   abre la conversación con la frase del aviso como primer mensaje; el sueño la cuelga si no contestas.
/// · El anillo (Juan, 16-nov-2026): un pitido al encender o apagar la conferencia; si otra app o una llamada le quita el audio,
///   al terminar vuelve a quedar lista (o pide abrir la app, AnilloVuelve.swift); los pasos van al Hub con los avisos.
/// · La música (AudioCalle.swift): la llamada que abre el Modo calle (o la conferencia, con su interruptor) baja la música de
///   las otras apps en vez de pausarla.
/// · Conversación continua (Juan, 16-nov-2026; LlamadaContinua.swift): en el Modo calle y en conferencia Alma no se despide
///   ni cuelga; la app cierra sola tras un silencio y vuelve a escuchar «Alma». Si la conexión de una llamada normal se cae,
///   se vuelve a abrir sola; si Claudio no conecta, vuelve Alma y lo dice. Cada fin de llamada deja su porqué en los pasos.
/// · Claudio local (Hub #629, ClaudioLocal.swift): con el Hub que lo trae, Claudio va sin ElevenLabs (dictado y voz del
///   iPhone, el Hub contesta con su mismo prompt): las sesiones largas de trabajo no gastan créditos de voz.
/// · Voz de respaldo (Hub #657, RespaldoReglas.swift): con problemas de conexión Alma sigue la llamada sin ElevenLabs (dictado
///   y voz de mujer del iPhone; el Hub contesta por la acción calle). Vuelve sola a su voz cuando la señal está estable.
/// · Respaldo de voz local (Juan, 23-nov-2026; RespaldoReglas.swift): sin créditos de ElevenLabs (lo dice la ficha del Hub,
///   elevenlabs_disponible) o si ElevenLabs no conecta al empezar (créditos, error 3000, o 4 s sin contestar), Alma sigue en
///   esa misma llamada, en todos los modos, con la misma conversación local y su voz local del teléfono (la voz gratis; la
///   del iPhone solo si la local no carga). Avisa «Voz local: sin créditos de ElevenLabs» y lo anota en el Hub (vozLocal).
/// · Saludos grabados (Hub #724, SaludosGrabados.swift): pasada la señal, Alma saluda al instante con una frase ya grabada con
///   su voz (guardada en el teléfono) mientras ElevenLabs conecta, y ElevenLabs no saluda otra vez. Si la llamada termina
///   porque no conectó, Alma dice el Aviso de volver a llamar con su voz.
final class VozNativa: NSObject, ObservableObject, URLSessionWebSocketDelegate {
    static let shared = VozNativa()

    enum Estado: String { case apagada, lista, conectando, hablando }
    @Published private(set) var estado: Estado = .apagada { didSet { avisar(); if estado != .hablando { nivel = 0; pensandoLocal = nil }; DispatchQueue.main.async { EscuchaInicio.shared.evaluar() }
        if estado != oldValue { Companero.shared.estado(estado == .hablando ? "hablando" : estado == .conectando ? "conectando" : "fin") }   // modo compañero (Hub #607)
        // Colgó (Juan, 27-nov-2026): lo que llegó durante la llamada esperó; se pide ya para decirlo en el primer silencio.
        if (oldValue == .hablando || oldValue == .conectando) && (estado == .lista || estado == .apagada) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.buscarAvisosTrasLlamada() } }
        // Se abrió una llamada (Juan, 3-dic-2026): el aviso que el Modo calle estaba diciendo aparte se calla y espera a decirse
        // dentro de la llamada (o al colgar).
        if (oldValue == .lista || oldValue == .apagada) && (estado == .conectando || estado == .hablando) {
            DispatchQueue.main.async { ModoCalle.shared.llamadaAbierta() } } } }
    /// Para la pantalla de la llamada: cuánto suena la voz (0…1), quién habla y lo último que se dijo.
    @Published private(set) var nivel: CGFloat = 0 { didSet { nivelAPagina() } }
    @Published private(set) var almaHabla = false
    /// Con la voz local (ClaudioLocal, evento «pensando»): «Pensando…» mientras espera la respuesta y «Sigo en eso…» pasados
    /// 8 s (Juan, 24-nov-2026: «no saber si Alma está trabajando o se quedó frenada»). nil: no está esperando.
    @Published private(set) var pensandoLocal: VozFluidaReglas.Pantalla?
    /// Hablar con Claudio (Hub #550, AgenteVoz.swift): con quién se habla ahora. Con Claudio: otro agente, otra voz y el halo
    /// todo naranja (la página lo pinta con el evento «agente»; LlamadaVista, con este valor).
    @Published private(set) var agente: AgenteVoz = .alma { didSet { if agente != oldValue { emitir(["tipo": "agente", "agente": agente.rawValue]) } } }
    private var cambiando = false   // pidiendo la conversación del otro agente
    // Guardia 11-dic-2026 (Hub #1543): lo que Juan dice mientras la app cambia a Claudio va a Claudio como su primer turno,
    // y Alma calla en vez de empezar una frase que reconectar() cortaría a la mitad.
    private var dichoEnCambio: [String] = []
    private var callarEnCambio = false
    private var volviendo = false   // la conversación que conecta es Alma que vuelve de Claudio: cierra en una frase
    private var juanDijo: Date?      // la última vez que Juan dijo algo (para no colgar sobre él tras la vuelta de Claudio)
    // Guardia 18-nov-2026: el último turno de Juan que llegó a ElevenLabs, cuántas palabras traía y la última respuesta de la
    // voz. Con eso el paso del cierre dice si la llamada se cayó con Juan esperando (LlamadaContinua.notaCierre).
    /// El vigilante de «Alma no respondió a Juan» (LlamadaContinua.VigiaRespuesta, guardia 7-dic-2026).
    private var vigiaRespuesta = LlamadaContinua.VigiaRespuesta()
    private var turnoJuan: Date? { vigiaRespuesta.turnoJuan }
    private var palabrasTurnoJuan: Int { vigiaRespuesta.palabras }
    private var respuestaVoz: Date? { vigiaRespuesta.respondio }
    /// El último aparato que se conectó o se fue, también sin llamada (cambioRuta es solo de la llamada).
    private var rutaAparato: Date?
    // Juan, 19-nov-2026: el último cambio de ruta del audio en la llamada (cuándo, motivo y el tipo de salida), para el paso del corte.
    private var cambioRuta: (cuando: Date, motivo: UInt, salida: String)?
    struct Linea: Identifiable { let id: Int; let alma: Bool; let texto: String }
    /// El volumen del teléfono casi en cero en la llamada (guardia 5-dic-2026): el aviso en pantalla (AvisoVolumenVista)
    /// mientras siga bajo; se quita solo al subirlo. Vibra una vez por llamada (LlamadaContinua.avisoVolumen).
    @Published private(set) var volumenBajo = false
    private var vigiaVolumen: NSKeyValueObservation?
    private var vibroVolumen = false
    @Published private(set) var lineas: [Linea] = []
    /// ¿Lo último que dijo la persona fue pedir ver algo? (Alma expandida, Hub Decisión 227).
    var pideVer: AlmaExpandidaReglas.Pide { AlmaExpandidaReglas.pideVer(lineas.last(where: { !$0.alma })?.texto ?? "") }
    private var campanas: [String: AVAudioPlayer] = [:]
    private var finHabla: DispatchWorkItem?
    private var contador = 0
    private func linea(_ alma: Bool, _ t: String) { contador += 1; lineas = Array((lineas + [Linea(id: contador, alma: alma, texto: t)]).suffix(6)) }
    /// El karaoke (KaraokeReglas, Juan, 2-dic-2026, eligió B): las palabras de la respuesta que suena, cada una con su momento.
    /// `karaokeLlamada`: en esta llamada el texto de Alma sale por el karaoke (ElevenLabs manda el tiempo de cada letra).
    @Published private(set) var karaoke: [KaraokeReglas.Palabra] = []
    @Published private(set) var karaokeLlamada = false
    /// Con ElevenLabs el texto de Alma sale solo por el karaoke (a tiempo con su voz); la voz local, como siempre.
    var conKaraoke: Bool { local == nil }
    private var karaokeLetras: [KaraokeReglas.LetraEnReloj] = []
    private var karaokeEvento: Int?
    /// Un trozo de audio con sus letras: cada letra va al reloj desde que empieza a sonar el trozo (`base`); la página del
    /// inicio recibe las palabras con su momento en ms desde 1970 (el mismo reloj del teléfono).
    private func karaokeTrozo(_ letras: [FiltroVoz.Letra], evento: Int?, base: Date, quitar: [Range<Int>]) {
        guard !letras.isEmpty else { return }
        if evento != karaokeEvento { karaokeEvento = evento; karaokeLetras = [] }
        let ls = letras.map { KaraokeReglas.Letra(c: $0.c, inicio: $0.inicio, dura: $0.dura) }
        karaokeLetras += KaraokeReglas.enReloj(ls, base: base.timeIntervalSinceReferenceDate, quitar: quitar)
        karaoke = KaraokeReglas.palabras(karaokeLetras); karaokeLlamada = true
        let a1970 = Date.timeIntervalBetween1970AndReferenceDate
        emitir(["tipo": "karaoke", "evento": evento ?? 0, "palabras": karaoke.map { ["t": $0.texto, "a": Int(($0.ini + a1970) * 1000), "b": Int(($0.fin + a1970) * 1000)] }])
    }
    private func karaokeVaciar(_ llamada: Bool = false) {
        karaoke = []; karaokeLetras = []; karaokeEvento = nil
        if llamada { karaokeLlamada = false }
        emitir(["tipo": "karaoke", "evento": -1, "palabras": [[String: Any]]()])
    }
    var alEvento: (([String: Any]) -> Void)?

    private var modoAnillo: Bool { UserDefaults.standard.bool(forKey: "voz_modo_anillo") }
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    /// Coro de espera (Juan, 17-nov-2026; CoroTrabajo.swift): si una herramienta pasa de 2,5 s, el tecleo de ElevenLabs se
    /// baja y suena el coro, en el mismo motor que su voz (la cancelación de eco lo resta del micrófono).
    private let coro = CoroTrabajo()
    /// Poner una voz (Hub #779; PonerVoz.swift): las voces locales o un audio por enlace, en la misma salida que la voz.
    private let ponerVoz = PonerVoz()
    private var vozJuanCoro = Date.distantPast   // la última vez que el micrófono oyó a Juan (el coro baja 6 dB)
    private var textoAlmaCoro = Date.distantPast  // la última vez que Alma dijo algo (texto): el coro baja 10 dB
    private var finVozPalabras = Date.distantPast  // cuándo termina de sonar el último trozo con palabras (el tecleo no trae letras)
    private var conLetras = false                  // esta llamada trae las letras de cada trozo (si no, se usa el texto)
    private var formatoSalida = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private let formatoEntrada = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var convertidor: AVAudioConverter?
    private var ws: URLSessionWebSocketTask?
    /// Claudio local (Hub #629, ClaudioLocal.swift): Claudio sin ElevenLabs. Habla como el socket: lo que se le «manda» va a
    /// él y lo que contesta entra por mensaje(_:), así el resto de la llamada no cambia.
    private var local: ClaudioLocal?
    /// Voz de respaldo (Hub #657): los cortes recientes de la voz, el reloj que mira si volvió la señal y el último intento de volver.
    private var cortesRed: [Date] = []
    private var relojRespaldo: Timer?
    private var intentoVolver: Date?
    /// Respaldo de voz local (RespaldoReglas, 23-nov-2026): por qué Alma va con su voz local en esta llamada (nil: no va),
    /// el modo en que entró (para el registro), si esta conexión con ElevenLabs es la prueba ligera del Hub (o la primera
    /// tras un fallo: al conectar se avisa) y si ya volvió una vez a ElevenLabs tras un fallo que no fue por créditos.
    private var causaLocal: RespaldoReglas.Causa?
    private var modoLocal = "llamada"
    private var probandoEleven = false
    private var volvioOtra = false
    /// El último fallo de ElevenLabs por créditos en este teléfono (RespaldoReglas.memoriaFallo).
    private var falloCreditos: Date? {
        get { UserDefaults.standard.object(forKey: "voz_eleven_fallo_creditos") as? Date }
        set { if let n = newValue { UserDefaults.standard.set(n, forKey: "voz_eleven_fallo_creditos") } else { UserDefaults.standard.removeObject(forKey: "voz_eleven_fallo_creditos") } }
    }
    /// Despedida única también con la voz local de Alma (no con Claudio local ni con Maricarmen).
    private var despideAlma: Bool { agente == .alma && (local == nil || local?.modo == .respaldo) }
    /// Alma sin ElevenLabs por el Chat con Alma: la voz de respaldo o Maricarmen, su alter ego (Hub #666).
    private var enRespaldo: Bool { local?.modo == .respaldo || local?.modo == .maricarmen }
    /// Solo en una llamada normal con Alma: el Modo calle y la conferencia tienen su propio camino sin ElevenLabs.
    private var puedeRespaldo: Bool { agente == .alma && !desdeCalle && conferencia == nil }
    /// Maricarmen (Hub #679): también en la llamada que abre el Modo calle (la pidió Juan; no es la voz de respaldo).
    /// Y en la que abre el modo conferencia (Hub #840, Juan: «que la active para modo conferencia también»): sigue con ella
    /// sin colgar y, como cualquier llamada de la conferencia, la app la cierra sola tras el silencio y vuelve a escuchar «Alma».
    private var puedeMaricarmen: Bool { agente == .alma }
    private var sesionURL: URLSession?
    private var silencio: AVAudioPlayer?
    private var ultimoToque = Date.distantPast
    private var motorListo = false
    private var formatoMono: AVAudioFormat?
    private var sinEco = false
    /// Guardia Hub #907 parte 2 (EcoManosLibres.swift): la llamada va por un manos libres (Bluetooth HFP o el carro). Lo pone
    /// el hilo principal al conectar y al cambiar la ruta; lo lee el micrófono. El ruido del carro y la voz que sigue fuerte
    /// solo los toca el hilo del micrófono.
    private var manosLibres = false
    private var pisoCarro = EcoManosLibres.pisoInicial, fuerteSeguido: TimeInterval = 0
    /// Cuándo llegó el último mensaje de ElevenLabs: si el socket se cae (1006), el registro dice cuánto llevaba callado.
    private var ultimoDeEleven = Date.distantPast
    /// Hasta cuándo suena la voz de Alma (lo que ya está en cola en el parlante, no solo lo que llegó).
    private var finVozAlma = Date.distantPast
    /// Guardia 14-dic-2026: desde el último turno de Juan, cuánto micrófono pasó a ElevenLabs y cuánto fue como silencio
    /// (Alma sonando, eco, saludo o señal), y el nivel más alto. Va en el paso de un turno vacío («...»).
    private var micAbierto = 0.0, micCallado = 0.0
    private var micPico: Float = 0
    private var vozEnviada = 0.0          // segundos de tu voz mandados a Alma en este tramo
    private var ultimaVoz = Date.distantPast
    private var ultimoEnvioAudio = Date.distantPast   // el último audio que salió al socket (LatidoSocketReglas)
    private var latidoAnotado = false
    private var vigia: Timer?   // si la cancelación de eco falló una vez, ya no se intenta
    private var sono = false
    /// Calle y conferencia (Juan, 17-nov-2026): Alma iba a preguntar «¿sigues ahí?» (LlamadaContinua.esPreguntaDeSilencio).
    /// Su voz no suena hasta que Juan hable o Alma diga otra cosa; la llamada sigue escuchando en silencio.
    private var sinVozPregunta = false
    /// Y minimizada (Juan, 10-dic-2026; MinimizadaReglas): con la app al fondo y otra app sonando, como en conferencia.
    private var sinSiguesAhi: Bool { desdeCalle || conferencia != nil || minimizada }
    /// Alma minimizada (Juan, 10-dic-2026; MinimizadaReglas.swift): llamada viva, la app al fondo y otra app sonando (un
    /// video, música). Alma se porta como en conferencia hasta que la app vuelve a la vista o la llamada termina. La lee
    /// ModoCalle (los avisos se dicen dentro de la llamada) y el hilo del micrófono (el video no corta a Alma).
    private(set) var minimizada = false
    /// Mientras la llamada sigue con la app al fondo (o falta devolver la sesión de la llamada): cada 0,5 s se mira si entra
    /// en minimizada y si el video baja o sube.
    private var relojMinimizada: Timer?
    /// Las opciones que de verdad puso la llamada al abrir el micrófono (para bajar y subir solo el video, y volver a ellas).
    private var opcionesLlamada: AVAudioSession.CategoryOptions?
    /// Lo que la app puso por su cuenta: true bajando las otras apps, false a su volumen; nil: lo de la llamada.
    private var bajandoOtras: Bool?
    /// Cuándo se bajaron o subieron las otras apps por última vez (y cuándo la app le pasó a Alma un aviso).
    private var cambioOtras = Date.distantPast, avisoEnLlamadaEn = Date.distantPast
    /// Filtro de la voz (Hub pc1795362470439, FiltroVoz.swift): las respuestas calladas por su número (`event_id`) y los
    /// pedazos de audio que no suenan (comandos, frases repetidas). Una respuesta callada no se vuelve a encender con lo que
    /// pase alrededor (antes, cualquier voz de fondo o el resultado de una herramienta dejaba sonar su audio).
    private var filtro = FiltroVoz()
    /// El número de la respuesta cuyo audio está sonando (para cortar solo esa, no la anterior).
    private var eventoSonando: Int?
    /// Calla la respuesta `evento`: su audio no suena, y si ya estaba sonando se corta. Sin número, como antes: hasta lo próximo.
    private func callarRespuesta(_ evento: Int?) {
        if let e = evento {
            filtro.callar(e)
            guard eventoSonando == e else { return }
        } else { sinVozPregunta = true }
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
    }
    /// Cuándo se le dijo a Alma por última vez que ya había dicho lo que iba a repetir.
    private var ultimaNotaRepetida = Date.distantPast
    /// La app calló una repetición: se lo dice a Alma para que no la vuelva a intentar (Juan, 10-dic-2026, conv de las
    /// 11:27 UTC: la misma oferta 5 veces). Una nota cada 20 s como mucho.
    /// Si era una pregunta, la nota le da salida (guardia 14-dic-2026).
    private func avisarRepetida(pregunta: Bool = false) {
        let ahora = Date()
        guard ahora.timeIntervalSince(ultimaNotaRepetida) >= 20 else { return }
        ultimaNotaRepetida = ahora
        mandar(["type": "contextual_update", "text": FiltroVoz.nota(pregunta: pregunta)])
        paso("Le dije a Alma que ya lo había dicho (contextual_update)")
    }
    private func callarPregunta(evento: Int?) {
        callarRespuesta(evento)
        paso("Alma iba a preguntar si sigues ahí: no suena (calle, conferencia o minimizada)")
        mandar(["type": "contextual_update", "text": "No preguntes si Juan sigue ahí ni insistas: en este modo el silencio y el ruido son normales. Quédate en silencio con skip_turn hasta que te llamen."])
    }
    /// Comandos internos (Juan, 20-nov-2026: «no estés diciendo skip turn»): si Alma iba a decir solo el nombre de una
    /// herramienta («skip turn», «end call», «nivel weebo dos»), su voz no suena, en cualquier llamada (ComandoInterno).
    private func callarComando(evento: Int?) {
        callarRespuesta(evento)
        paso("Alma iba a decir un comando interno en voz alta: no suena")
        mandar(["type": "contextual_update", "text": "Nunca digas en voz alta el nombre de una herramienta ni un comando (como «skip turn» o «end call»): úsala en silencio, sin decir nada."])
    }
    // ficha pedida de antemano (la URL firmada de ElevenLabs dura ~15 min; se usa si tiene menos de 9)
    private var fichaLista: (j: [String: Any], t: Date)?
    private var pidiendoFicha = false
    private var precarga: Timer?
    private var colaVoz: [String] = []      // lo que dices mientras conecta
    /* Se cortó mientras Juan hablaba (guardia 16-dic-2026, Hub #1526, parte 4; conv_3601ma03fdqve5ws10qy6pzjntra y
       conv_1501ma03g9tre7jbpgvfysb6pgc1): el socket se cayó con Juan a media frase y lo que llevaba dicho se perdía. La voz
       ya mandada del turno abierto de Juan (desde su primera voz, sin los pedazos de silencio) se guarda aquí, hasta
       LlamadaContinua.maxReenvio s; si se corta mientras él habla, va a la conversación nueva como su turno. */
    private var vozTurnoAbierto: [(chunk: String, seg: Double)] = []
    private var vozTurnoLargo: Double = 0   // segundos guardados en vozTurnoAbierto
    private var vozTurnoSeg: Double = 0     // de esos, cuánto fue voz de Juan (LlamadaContinua.turnoAlCorte)
    /// La última vez que el micrófono oyó a Juan sin que sonara Alma (propia: no cambia ultimaActividad).
    private var ultimaVozJuanMic: Date?
    /// Cuántos pedazos caben en colaVoz: 80 (~10 s); al reabrir con la voz de Juan, más (LlamadaContinua.maxReenvio).
    private static let topeColaBase = 80
    private var topeCola = VozNativa.topeColaBase
    /// La cola larga sale en tandas (LlamadaContinua.tandaReenvio): mientras, lo nuevo del micrófono va detrás, en orden.
    private var reenviando = false
    /// El saludo se oye entero (LlamadaContinua.saludoSigue): desde cuándo se protege (nil: no hay saludo que proteger).
    private var saludoDesde: Date?
    /// ¿Ya se mandó conversation_initiation_client_data? Antes de eso no va ningún audio al socket (ElevenLabs espera la
    /// ficha primero): tu voz se guarda en colaVoz y se manda justo después (el saludo se decide hasta 1.4 s tarde).
    private var inicioEnviado = false
    /// Lo que se quiso mandar antes de la ficha (InicioVoz): sale en orden justo después de ella.
    private var antesDeFicha: [[String: Any]] = []
    // pausa: Alma espera; si no se retoma en 25 s, responde a lo dicho y se cierra
    @Published private(set) var pausada = false
    private var pausaT: DispatchWorkItem?
    private var cerrarTrasRespuesta = false
    private var desdeCierre = Date.distantPast
    private var ultimoAudioAlma = Date.distantPast
    // avisos al oído
    private var avisosT: Timer?
    private var avisoDuerme: NSObjectProtocol?
    /// Lista para el anillo «un rato» sin tener el modo anillo: mientras Alma trabaja en segundo plano o hay temas por retomar.
    private var unRato = false
    /// ¿Se queda lista «un rato» sin el modo anillo? Apagado: tomaría el audio que no se mezcla con el anillo apagado.
    static let listaUnRato = false
    private var trabajando = 0, porRetomar = 0
    private var ultimaNovedad = Date.distantPast
    /// La conversación la abrió la roca del inicio (no el anillo): Alma saluda y no lleva las reglas del modo anillo.
    private var desdePantalla = false
    /// Modo conferencia (Conferencia.swift): la llamada la abrió alguien diciendo «Alma, …» en una reunión. Con la señal, sin
    /// saludo; lo último que se dijo va de contexto y lo que le pidieron, como primer mensaje.
    private var conferencia: String?
    /// Alma abre la conversación (Hub #509 T4, AlmaAbre.swift): la abrió un aviso con el resultado de un pedido reciente.
    /// Alma habla primero con su frase, el contexto del Hub va en la ficha y el sueño cuelga si Juan no contesta.
    private var porAviso: (datos: AlmaAbre.Datos, id: String)?
    /// Llamada larga: pasados unos minutos, al terminar de responder Alma se despide y la llamada pasa al modo conferencia
    /// (escucha en silencio hasta que la vuelvan a llamar con «Alma»).
    private var aConferencia = false, relojLargo: Timer?, vigiaLargo: Timer?, ultimaActividad = Date()
    /// Alma espera una herramienta (la secretaria tarda de 15 a 57 s): ese silencio no es una pausa larga.
    private var herramienta = false {
        didSet { if herramienta && !oldValue { herramientaDesde = Date() } else if !herramienta && oldValue { herramientaDesde = nil; finHerramienta = Date() } }
    }
    /// Cuál herramienta corre (para el paso de un corte; guardia 19-nov-2026). Solo cuenta mientras `herramienta` es true.
    private var herramientaNombre = ""
    private var herramientaDesde: Date?, finHerramienta = Date.distantPast
    /// Modo conferencia: la secretaria espera hasta 45 s (el Hub lo sabe por vozWebVincular). Si una herramienta pasa de
    /// `tras` segundos, la app dice una vez «Sigo en eso, ya casi» con la voz de Alma (el audio PCM llega del Hub al vincular,
    /// en el mismo formato de la llamada). Sin audio no se dice nada: queda el tecleo de siempre. Variedad (Juan, 2-dic-2026):
    /// si el Hub manda varias (`esperas`), suena una distinta de la anterior (SaludosGrabadosReglas.esperas y otra).
    private var espera: (lista: [SaludosGrabadosReglas.Espera], hz: Double, tras: Double)?
    private var ultimaEsperaConf: String?
    private var relojEspera: Timer?
    /// T: desde cuándo una llamada «larga» deja de rendir (lo calcula el Hub con los datos de las llamadas y lo manda en la
    /// ficha como `conferencia_tras`, en segundos). Pasado T la llamada sigue igual; solo cambia la primera pausa larga.
    private var segundosLargo: Double = 240
    /// Hub #1444 (7-dic-2026): la llamada pasó a conferencia mientras Juan escribía su contraseña. Con la pausa de privacidad
    /// del navegador o con Juan enseñando una Macro, el silencio es de él: la llamada larga no cuenta ni corta.
    private var juanOcupado: Bool { ManosAlma.shared.nav?.privada != nil || Macro.shared.ensenando }
    /// Las despedidas para la pausa larga, en vez de «¿sigues ahí?»; rotan para no repetir siempre la misma.
    static let despedidas = ["Estaré aquí; si necesitas algo más, solo llámame.", "Aquí sigo. Cuando me necesites, solo di «Alma».",
                             "Te dejo seguir; si se te ofrece algo, me llamas.", "Quedo atenta; dime «Alma» cuando quieras.",
                             "Sigo cerca. Si necesitas algo, solo llámame."]
    private func despedida() -> String {
        let i = UserDefaults.standard.integer(forKey: "voz_despedida_i"); UserDefaults.standard.set(i + 1, forKey: "voz_despedida_i")
        return VozNativa.despedidas[i % VozNativa.despedidas.count]
    }
    /// El saludo al abrirla con tres toques a la roca del navegador (hablarSobrePantalla). Antes «Hola, ahora lo veo»: Alma
    /// lo decía sin tener la captura y después fingía verla (Hub #908). Ahora dice que va a mirar (PantallaVista).
    static let saludoPantalla = PantallaVista.saludo
    /// Saludo variado (#410, decisión de Juan): una frase natural y completa que cambia cada vez, nunca la misma dos veces
    /// seguidas. Vienen en la ficha del Hub (`saludos`, con su nombre); si no, estas.
    static let saludosBase = ["Hola, cuéntame.", "Aquí estoy, ¿qué necesitas?", "Dime, ¿en qué te ayudo?", "Hola, ¿cómo vamos?",
                              "Te escucho.", "Hola, aquí contigo. ¿Qué se te ofrece?", "¿Qué tal? Cuéntame.", "Aquí estoy. ¿Por dónde empezamos?"]
    static func saludoVariado(_ ficha: [String: Any]) -> String {
        let deFicha = ((ficha["saludos"] as? [Any]) ?? []).compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let lista = deFicha.isEmpty ? saludosBase : deFicha
        let d = UserDefaults.standard, ultimo = d.string(forKey: "voz_saludo_ultimo") ?? ""
        let opciones = lista.count > 1 ? lista.filter { $0 != ultimo } : lista
        let s = opciones.randomElement() ?? lista[0]
        d.set(s, forKey: "voz_saludo_ultimo")
        return s
    }
    private var textoInicial: String?
    private var alOir = false
    /// Micrófono en mudo (el botón del micrófono): no se manda nada de lo que oyes.
    private var mudo = false
    /// Solo texto (SoloTextoReglas; Juan, 2-dic-2026): la llamada sigue por escrito. La voz de Alma no suena (se lee en el
    /// chat y en la pantalla de la llamada) y el micrófono no le manda nada. Cada llamada empieza con voz.
    @Published private(set) var modoTexto: SoloTextoReglas.Modo = SoloTextoReglas.alEmpezar
    /// La llamada que se pidió en silencio (Puente «hablar» con silencio: true; Juan, 18-dic-2026): empieza en silencio y sin
    /// saludo grabado. Se borra al terminar la llamada.
    var silencioAlEmpezar = false
    private var callada: Bool { silencioAlEmpezar || !SoloTextoReglas.suena(modoTexto) }
    /// Nivel parejo en la llamada (NivelLlamadaReglas; Hub #1160 y #1161): el estado de esta llamada y si el Hub no lo apagó
    /// (ficha `nivel_llamada: false`).
    private var nivelLlamada = NivelLlamadaReglas.Estado(), nivelEncendido = true
    /// Cuántas veces ElevenLabs cortó la voz de Alma en esta llamada (para el registro).
    private var cortesVoz = 0
    /// La última vez que la voz que llegaba volvió a abrir el audio apagado (una vez cada 2 s como mucho).
    private var revividoPorVoz = Date.distantPast
    private var nivelT = Date.distantPast
    /// Nivel de la voz de Alma en ventanas de 50 ms, con la hora en que suena cada una (la roca late con lo que se oye ahora).
    private var ventanasAlma: [(inicio: Date, nivel: CGFloat)] = []
    private var relojAlma: Timer?
    private var inicioLlamada = Date.distantPast
    /// Cuándo Alma quedó conectada: un toque que llega justo al conectar (el mismo gesto, o iOS al tomar el audio) no la pausa.
    private var conectadaDesde = Date.distantPast
    /// Cuánto llevas hablando con la conversación en pausa: si hablas, Alma vuelve a escucharte sola.
    private var vozEnPausa = 0.0
    /// La pausa vino de un toque remoto (anillo, audífonos o el Bluetooth del carro), no del botón de la pantalla.
    private var pausaRemotaEn: Date?
    private var ultimoSonido: [String: Date] = [:]
    /// Sonidos de Alma: cuándo sonó cada momento (SonidosReglas) y los sonidos del sistema ya creados.
    private var ultimoMomento: [SonidosReglas.Momento: Date] = [:]
    private var idsSistema: [String: SystemSoundID] = [:]
    /// La llamada la abre el Modo calle (ModoCalle.swift) con el teléfono bloqueado: el micrófono del Modo calle acaba de
    /// soltarse y la sesión sigue activa, así que se intenta abrir el de la llamada aunque la app esté en segundo plano.
    var desdeCalle = false
    /// Sueño del Modo calle (SuenoCalle.swift): en una llamada que abrió el Modo calle, la app cuelga sola tras un silencio de
    /// Juan, si dice «espera» o «es todo», a los 45 s sin que Alma hable o si algo corta el audio. Los segundos vienen en la
    /// ficha del Hub (calle_silencio_s, calle_tope_s). Las llamadas fuera del Modo calle no cambian.
    private var vigiaCalle: Timer?, motivoCalle: SuenoCalle.Motivo?
    private var calleSilencio = SuenoCalle.silencioDeFabrica, calleTope = SuenoCalle.topeDeFabrica
    /// Conversación continua (LlamadaContinua.swift): en una llamada del modo conferencia Alma no cuelga; la app la cierra
    /// sola tras estos segundos (conferencia_silencio_s y conferencia_tope_s en la ficha del Hub) y vuelve a escuchar «Alma».
    private var confSilencio = LlamadaContinua.silencioConferencia, confTope = LlamadaContinua.topeConferencia
    /// ¿La app cierra sola esta llamada, y con qué segundos? (Modo calle, conferencia o la que abrió un aviso.)
    private var tiemposCierre: LlamadaContinua.Tiempos? {
        LlamadaContinua.tiempos(calle: desdeCalle, conferencia: conferencia != nil, porAviso: porAviso != nil, juanHablo: vozJuanCalle != .distantPast, claudio: agente == .claudio,
                                deCalle: .init(silencio: calleSilencio, tope: calleTope),
                                deConferencia: .init(silencio: confSilencio, tope: confTope, ruido: LlamadaContinua.ruidoConferencia, pausa: LlamadaContinua.pausaConferencia,
                                                     duro: confTope + LlamadaContinua.margenDuro, dictado: LlamadaContinua.ruidoDictado))
    }
    /// Cada intento de conexión lleva su número: el reloj de «no contestó» de un intento anterior no corta el de ahora.
    private var intentoConexion = 0
    /// Las veces que esta llamada se reabrió sola (tras un corte, o con Alma si Claudio no conectó).
    private var reabiertas = 0
    /// Guardia 20-nov-2026 (LlamadaContinua.esperaInterrupcion): desde cuándo iOS tiene interrumpido el audio de una llamada
    /// en conferencia o en el Modo calle (nil: nada). Mientras, la llamada sigue abierta esperando que vuelva.
    private var interrumpidaDesde: Date?
    /// La conexión se cayó durante la interrupción: qué pasó (se decide cuando vuelve el audio).
    private var corteEnInterrupcion: String?
    /// La interrupción en curso empezó con la app a la vista y/o pegada a un cambio de ruta (para decidir al vencer la espera;
    /// guardia 18-dic-2026, LlamadaContinua.intentaVolverAlVencer).
    private var interrupcionALaVista = false, interrupcionConRuta = false
    /// El tiempo que se le pide a iOS en segundo plano mientras se espera el audio o sale el aviso de cierre.
    private var tareaFondo = UIBackgroundTaskIdentifier.invalid
    /// El último fallo al volver a abrir el micrófono (AnilloVuelve.revivirAlReacomodar: sin bucle fuera de una llamada).
    private var falloMicrofono = Date.distantPast
    /// La conversación que conecta es una reapertura: la frase con la que Alma abre y lo último que se dijo.
    private var reabierta: (frase: String, charla: [String], porClaudio: Bool, juanHablaba: Bool)?
    /// Por qué termina la llamada (queda en el paso «Llamada terminada»).
    private var motivoFin: String?
    private var vozJuanCalle = Date.distantPast
    /// El último sonido de Juan (o de alguien) y desde cuándo suena casi sin parar (SuenoCalle.dictando: Juan dictando).
    private var sonidoCalle = Date.distantPast {
        didSet { if sonidoCalle != .distantPast, sonidoCalle.timeIntervalSince(oldValue) >= SuenoCalle.huecoDictado { sonidoDesdeCalle = sonidoCalle } }
    }
    private var sonidoDesdeCalle = Date.distantPast
    /// Cómo terminó la última llamada (el Modo calle lo suma a su uso): segundos conectada a ElevenLabs y si colgó el sueño.
    var ultimaLlamada: (seg: Double, motivo: SuenoCalle.Motivo?) = (0, nil)
    /// Tres toques a la roca del navegador (hablarSobrePantalla): la página que se ve («título» (dirección)). La lectura de la
    /// captura llega después; si la llamada aún conecta, espera aquí y se manda al conectar.
    private var pantalla: String?
    private var vistaPendiente: String?
    /// «Mostrar en el chat» (herramienta de cliente mostrar_en_chat): lo que Alma pone en pantalla durante la llamada.
    /// ContentView abre el chat con esto y la llamada sigue; al cerrar ese chat se cuelga y la app vuelve al inicio.
    struct Mostrado: Equatable { let id: Int; let titulo: String; let contenido: String }
    @Published private(set) var mostrado: Mostrado?
    /// Tarjeta de la llamada (#446 T2, TarjetaLlamada.swift): lo que el Hub armó con lo que la secretaria trajo (una reserva,
    /// una conversación, un apartamento o un edificio). La pintan LlamadaVista y la roca del inicio (AlmaVoz.evento «tarjeta»).
    /// Tablero bento (Hub #508): se queda mientras dure la llamada y lo reemplaza la próxima tarjeta (ya no se encoge a los 20 s).
    @Published private(set) var tarjeta: TarjetaVoz?
    @Published private(set) var tarjetaVista: ReglasTarjeta.Vista = .nada
    private var reglasTarjeta = ReglasTarjeta()
    /// Tarjeta de cada turno (Hub tarjetaturno.js, 24-nov-2026): con cada respuesta de Alma, su tablero (TarjetaTurno.swift).
    private var turnoTarjeta = TurnoTarjeta()
    /// GIF de la broma (Hub, 16-nov-2026): uno cada 60 s y 4 por llamada, solo con Juan y la pantalla a la vista (GifBroma.swift).
    private var reglasGif = ReglasGif()
    /// La conversación de ElevenLabs de esta llamada (para pedir su tarjeta y decir si Juan ve la pantalla).
    private var idLlamada: String?
    /// Panel de Claudio (Hub #550, apps-script/claudiopanel.js): la conversación de Claudio de esta llamada (para pedir su panel).
    private var idClaudio: String?
    private var avisoPantalla: [NSObjectProtocol] = []
    /// Medidor de personalidad (#410): en qué nivel de Modo Weebo va Alma en esta llamada (lo cuenta ella con la herramienta
    /// de cliente nivel_weebo) y cuánto se adapta a Juan (viene en la ficha del Hub). Solo con el administrador principal.
    @Published private(set) var weebo: Int?
    /// +1 subió · −1 bajó · 0 sin cambio reciente (la flecha ▲/▼ se ve unos segundos).
    @Published private(set) var weeboCambio = 0
    @Published private(set) var adaptacion: Int?
    private var adaptTope = 60, weeboModo = "auto"
    private var flechaT: DispatchWorkItem?
    /// Saludo variado: cuánto de tu voz se oyó mientras conectaba (si ya hablabas, Alma no saluda y escucha).
    private var vozAlConectar = 0.0
    /// La señal de la llamada (alma-inicio) suena fuerte ~1 s: lo que el micrófono oye en ese rato no es Juan.
    static let finSenal = 1.0
    /// Desde el toque hasta decidir si Alma saluda: la señal más 0.4 s para ver si Juan ya empezó a hablar.
    static let ventanaSaludo = 1.4
    /// Saludos grabados (Hub #724): si ya se decidió en esta llamada, si sonó uno (ElevenLabs entonces no saluda) y hasta
    /// cuándo suena (lo del micrófono va como silencio, para que su eco no llegue como si Juan hablara).
    private var grabadoDecidido = false, grabadoSono = false, finGrabado = Date.distantPast
    /// Sigo conectando (InicioVoz.sigoConectando, guardia 2-dic-2026): si la ficha ya llegó y si la frase ya sonó en esta llamada.
    private var fichaLlego = false, conectaSono = false
    /// El tema por retomar de la ficha de esta llamada (si lo hay): tras el saludo grabado es lo único que dice la voz que entra.
    private var retomarLlamada: String?
    /// Un solo saludo (SaludosGrabadosReglas.yaSaludo): sonó el grabado y en la llamada todavía no se dijo nada.
    private var yaSaludo: Bool { SaludosGrabadosReglas.yaSaludo(sono: grabadoSono, dichas: lineas.count) }
    /// El Aviso de volver a llamar está sonando: al terminar la llamada no se corta ni suena la despedida encima.
    private var avisoSonando = false

    /// Pasada la señal: si Alma abriría con el Saludo variado y hay saludos guardados, suena uno al instante (sin esperar a
    /// la ficha ni a ElevenLabs). Una sola vez por llamada; lo llaman el reloj de hablar() y el de conectar(), el primero.
    private func decidirGrabado() {
        guard !grabadoDecidido else { return }
        grabadoDecidido = true
        guard estado == .conectando, !inicioEnviado else { return }
        let l = SaludosGrabadosReglas.Llamada(alma: agente == .alma && !volviendo, reabierta: reabierta != nil, porAviso: porAviso != nil, pantalla: pantalla != nil,
                                              conferencia: conferencia != nil || alOir, conPedido: !(textoInicial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                              juanHabla: vozAlConectar >= 0.25, sinRed: enRespaldo || !Senal.shared.hayRed)
        guard !callada, SaludosGrabadosReglas.toca(l), let u = SaludosGrabados.shared.elegirSaludo(), let a = try? AVAudioPlayer(contentsOf: u) else { return }
        campanas["grabado"]?.stop(); campanas["grabado"] = a
        a.volume = 1; a.play()
        grabadoSono = true; finGrabado = Date().addingTimeInterval(a.duration + 0.3); colaVoz = []
        paso(String(format: "Saludo grabado (%.1f s): Alma saluda mientras conecta", a.duration))
    }

    /// Sigo conectando (guardia 2-dic-2026, Hub pedido pc1796204803789): a los 4 s sin ficha del Hub, Alma lo dice una vez con
    /// su voz para que Juan no cuelgue. Si suena el saludo grabado, espera a que termine (hasta 12 s desde que empezó).
    private func sigoConectando(_ llamada: Date) {
        guard inicioLlamada == llamada else { return }
        let otra = Date() < finGrabado || avisoSonando, seg = Date().timeIntervalSince(llamada)
        if otra, estado == .conectando, !fichaLlego, !conectaSono, seg < 12 {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.2, finGrabado.timeIntervalSinceNow + 0.2)) { [weak self] in self?.sigoConectando(llamada) }
            return
        }
        guard agente == .alma, !callada, InicioVoz.sigoConectando(segundos: seg, conectando: estado == .conectando, fichaLlego: fichaLlego, yaSono: conectaSono,
                                                         otraSuena: otra, juanHabla: vozAlConectar >= 0.25),
              let u = SaludosGrabados.shared.elegirConecta(), let a = try? AVAudioPlayer(contentsOf: u) else { return }
        conectaSono = true
        campanas["grabado"]?.stop(); campanas["grabado"] = a
        a.volume = 1; a.play()
        finGrabado = Date().addingTimeInterval(a.duration + 0.3)   // su eco no llega como si Juan hablara
        paso(String(format: "Sigo conectando: la ficha pasa de %.0f s", seg))
    }

    /// Aviso de volver a llamar (Hub #724): la llamada no conectó o se cayó sin cómo seguir. Alma lo dice con su voz.
    private func avisoVolverALlamar() {
        guard let u = SaludosGrabados.shared.aviso, let a = try? AVAudioPlayer(contentsOf: u) else { return }
        campanas["grabado"]?.stop(); campanas["grabado"] = a
        a.volume = 1; a.play(); avisoSonando = true
        paso("Aviso de volver a llamar")
        DispatchQueue.main.asyncAfter(deadline: .now() + a.duration + 0.5) { [weak self] in self?.avisoSonando = false }
    }

    // MARK: - Lo que pide la página

    /// Datos para pedir la ficha al Hub: dirección del Apps Script, llave de la app y la sesión firmada.
    func configurar(url: String, token: String, sesion: String) {
        Llave.guardar("voz_url", url); Llave.guardar("voz_token", token); Llave.guardar("voz_sesion", sesion)
        SaludosGrabados.shared.actualizar()   // Saludos grabados (Hub #724): los que falten, en segundo plano
        LoDeHoy.shared.actualizar()   // Lo de hoy (Hub Decisión 173): con otro usuario borra la copia; si toca, pide la nueva
        MundosGuardados.cambioLaCuenta()   // Tus mundos: cada cuenta tiene los suyos
        TecladoFicha.alDia()   // Teclado de Alma (Hub specs/2026-12-17-alma-teclado T1): la ficha del teclado y su medida
    }

    func ponerModoAnillo(_ on: Bool) {
        VigiaMusica.tomo("al cambiar «Alma con el anillo»")
        UserDefaults.standard.set(on, forKey: "voz_modo_anillo")
        if on {
            // El permiso del micrófono se pide ahora, con la app abierta: con el teléfono bloqueado iOS no puede preguntar.
            AVAudioSession.sharedInstance().requestRecordPermission { _ in }
            prepararMandos(); quedarLista()
        } else { terminar(); apagar() }
    }

    func arrancarSiHaceFalta() {
        let d = UserDefaults.standard
        let cerroJuan = d.bool(forKey: "voz_cerro_juan"); d.removeObject(forKey: "voz_cerro_juan")
        if d.bool(forKey: "voz_abierta") {   // la app se cerró a media conversación (iOS la volvió a abrir por el anillo)
            d.set((cerroJuan ? "Cerraste la app a media llamada en el paso: " : "Alma se cerró sola en el paso: ") + (d.string(forKey: "voz_paso") ?? "?"), forKey: "voz_ultimo_error"); d.set(false, forKey: "voz_abierta")
            // Guardia 19-nov-2026: también va al registro del Hub (antes solo quedaba en Ajustes y no se veía por qué se cortó).
            paso(LlamadaContinua.pasoAppCerrada(ultimoPaso: d.string(forKey: "voz_paso"), latido: d.string(forKey: "voz_latido"), cerroJuan: cerroJuan))
            // Guardia 21-nov-2026: la marca llegaba al Hub con la primera vuelta de avisos (45 s o más); ahora se manda ya.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.mandarPasosYa() }
        }
        prepararMandos()
        // ¿Juan la quitó de las apps abiertas a media llamada? iOS avisa antes de cerrarla (un fallo no avisa): al abrir, el
        // paso del cierre dice cuál fue (guardia 5-dic-2026).
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            let d = UserDefaults.standard
            if d.bool(forKey: "voz_abierta") { d.set(true, forKey: "voz_cerro_juan"); d.synchronize() }
        }
        UNUserNotificationCenter.current().delegate = Notificaciones.shared; Notificaciones.shared.registrarCategorias()
        // De arranque, el audio de la app se mezcla (Juan, 17-nov-2026): sin esto iOS usa el que calla a las otras apps y la
        // primera señal o sonido de Alma pausaba Spotify. Solo se elige la categoría; no se toma el audio.
        if !modoAnillo { _ = try? SesionAudio.poner(.escucha, opciones: VozNativa.opcionesEscucha) }
        if modoAnillo { quedarLista() }
        empezarAvisos()
        VigiaMusica.shared.empezar()   // La música vuelve (Hub #822): si Alma pausa Spotify, al terminar sigue sola
        SpotifyAlma.shared.arrancar()   // Spotify en la app (SpotifyAlma.swift): sin Client ID no hace nada
    }

    /// Lo que se suma al paso de un cierre: si el último turno de Juan quedó sin respuesta (guardia 18-nov-2026).
    private func cierreNota() -> String {
        LlamadaContinua.notaCierre(juan: turnoJuan, voz: respuestaVoz, ahora: Date(), palabras: palabrasTurnoJuan) + corteNota()
            + LlamadaContinua.notaSilencioRed(ultimo: ultimoDeEleven, ahora: Date())
            + LatidoSocketReglas.nota(ultimoEnvio: ultimoEnvioAudio, ahora: Date())
            + LlamadaContinua.notaRed(cambio: Senal.shared.cambioRed, de: Senal.shared.textoCambioRed, ahora: Date())   // Hub #1526, parte 4
    }
    /// Lo que se suma a un corte para saber la causa (guardia 19-nov-2026): herramienta en curso, salida del audio (el tipo,
    /// no el nombre), si la app estaba en segundo plano y si había una llamada de teléfono.
    private func corteNota() -> String {
        LlamadaContinua.notaCorte(herramienta: herramienta ? herramientaNombre : nil, desde: herramientaDesde, ahora: Date(),
                                  salida: AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType.rawValue ?? "",
                                  enFondo: UIApplication.shared.applicationState != .active,
                                  telefono: CXCallObserver().calls.contains { !$0.hasEnded })
            + LlamadaContinua.notaRuta(cambio: cambioRuta?.cuando, motivo: cambioRuta?.motivo ?? 0, salida: cambioRuta?.salida ?? "", ahora: Date())
    }

    /// Para otras piezas de la llamada (AudioLlamada): un paso más en el mismo registro.
    func anotar(_ t: String) { paso(t) }

    /// Lo último que hizo la voz (se ve en Ajustes y ayuda a saber dónde se queda).
    private func paso(_ t: String) {
        let d = UserDefaults.standard; d.set(t, forKey: "voz_paso")
        var lista = d.stringArray(forKey: "voz_pasos") ?? []
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let linea = f.string(from: Date()) + " " + t
        lista.append(linea); d.set(Array(lista.suffix(14)), forKey: "voz_pasos")
        // El registro que va al Hub no se borra al empezar otra llamada (así se perdían los pasos de la que se cortó).
        d.set(LlamadaContinua.guardar(d.stringArray(forKey: "voz_pasos_hub") ?? [], linea), forKey: "voz_pasos_hub")
        emitir(["tipo": "paso", "texto": t])
    }

    /// Doble toque del anillo: enciende o apaga el modo conferencia (ya no abre una llamada propia). Si Alma está
    /// hablando (por ejemplo, la despertaron en la reunión), el doble toque sigue pausando o retomando, como siempre.
    private var ultimoCambioConf = Date.distantPast
    private func toqueAnillo() {
        if estado == .hablando || estado == .conectando {
            // Guardia 11-dic-2026 (Hub #1178, parte 5): el Bluetooth del carro, al conectarse, manda reproducir/pausar.
            if estado == .hablando, EcoManosLibres.toqueDeRuta(ultimaRuta: cambioRuta?.cuando, ahora: Date()) {
                paso("Toque ignorado: llegó pegado a un cambio de salida (el aparato que se conecta)"); return
            }
            alternar(porToque: true); return
        }
        // Un mismo gesto puede llegar dos veces (o iOS manda «reproducir» al tomar el audio): no se prende y apaga de golpe.
        // Y el Bluetooth del carro manda reproducir al conectarse: eso no enciende ni apaga las notas.
        switch EcoManosLibres.toqueNotas(ultimoCambio: ultimoCambioConf, ultimaRuta: rutaAparato, ahora: Date()) {
        case .vale: break
        case .repetido: paso("Toque repetido ignorado: el modo conferencia acaba de cambiar"); return
        case .deRuta: paso("Toque ignorado: llegó pegado a un cambio de salida (el aparato que se conecta)"); return
        }
        ultimoCambioConf = Date()
        let c = Conferencia.shared, enciende = !c.activa && !c.porEncender
        paso(enciende ? "El anillo encendió el modo conferencia" : "El anillo apagó el modo conferencia")
        // Un pitido corto (Juan, 16-nov-2026): con el teléfono en la bolsa no había cómo saber si se encendió o se apagó.
        sonido(enciende ? "alma-inicio" : "alma-fin")
        c.anillo(enciende)
    }
    /// ¿El micrófono queda listo para el anillo? Al apagar el modo conferencia no se suelta el audio (con el teléfono
    /// bloqueado iOS no deja volver a tomarlo) y Alma queda lista otra vez.
    var anilloListo: Bool { modoAnillo || unRato }
    func listaTrasConferencia() { if modoAnillo || unRato { quedarLista() } }

    /// Un solo micrófono a la vez. Con «Alma con el anillo» (o lista «un rato») el micrófono de la voz queda abierto, con
    /// cancelación de eco; si el Modo Inicio o el modo conferencia abrieran otro, iOS deja mudo a uno de los dos y Alma no
    /// oye «Alma». Por eso, mientras está lista, la voz le pasa lo que oye a quien escucha (EscuchaInicio o Conferencia).
    private let candadoOyente = NSLock()
    private var oyente: (id: String, f: (AVAudioPCMBuffer) -> Void)?
    func ponerOyente(_ id: String, _ f: @escaping (AVAudioPCMBuffer) -> Void) { candadoOyente.lock(); oyente = (id, f); candadoOyente.unlock() }
    func quitarOyente(_ id: String) { candadoOyente.lock(); if oyente?.id == id { oyente = nil }; candadoOyente.unlock() }
    /// ¿El micrófono de la voz está abierto y libre (sin llamada)? Entonces se escucha por él.
    var microfonoListo: Bool { estado == .lista && engine.isRunning && formatoMono != nil }
    var formatoOyente: AVAudioFormat? { formatoMono }
    /// Lo último de la llamada (para que el modo conferencia sepa de qué se hablaba).
    var charlaReciente: [String] { lineas.map { ($0.alma ? "Alma: " : "Juan: ") + $0.texto } }
    private func darAOyente(_ buf: AVAudioPCMBuffer) {
        candadoOyente.lock(); let o = oyente; candadoOyente.unlock()
        guard let o, let mf = formatoMono, let src = buf.floatChannelData,
              let mono = AVAudioPCMBuffer(pcmFormat: mf, frameCapacity: buf.frameLength), let dst = mono.floatChannelData else { return }
        mono.frameLength = buf.frameLength
        dst[0].update(from: src[0], count: Int(buf.frameLength))   // primer canal, como lo que se manda a Alma
        o.f(mono)
    }

    /// Botón de la página (y el anillo durante una llamada): habla o pausa.
    func alternar(porToque: Bool = false) {
        // Un mismo gesto del anillo puede llegar dos veces: como botón de audífonos (aquí) y como toque en la pantalla (la
        // roca de la página abre la voz). En los primeros segundos de una llamada, otro toque no la cuelga ni la pausa.
        if (estado == .hablando || estado == .conectando) && (Date().timeIntervalSince(inicioLlamada) < 4 || Date().timeIntervalSince(conectadaDesde) < 4) {
            paso("Toque repetido ignorado: la llamada acaba de empezar"); return
        }
        switch estado {
        case .hablando: if cerrarTrasRespuesta { motivoFin = "un toque después de la pausa larga"; terminar() } else if pausada { reanudar() } else { pausar(remota: porToque) }
        case .conectando: motivoFin = "un toque mientras conectaba"; terminar()
        case .lista, .apagada: guard companeroDeja(porVoz: false) else { return }; desdePantalla = false; hablar()
        }
    }
    /// Una sola llamada (Juan, 17-nov-2026; UnaLlamada en ColaVivo.swift): con el Modo compañero encendido aquí, por voz no
    /// se abre nunca y a mano tampoco mientras la llamada siga en el otro dispositivo; en el iPad, nunca (19-nov-2026).
    /// false = aquí no se abre.
    private func companeroDeja(porVoz: Bool) -> Bool {
        guard let m = Companero.shared.noDeja(porVoz: porVoz) else { return true }
        paso(m)
        if !porVoz { emitir(["tipo": "companero", "mensaje": m, "ipad": m == UnaLlamada.enIPad]); avisar() }   // la página sigue mostrando la del otro
        return false
    }

    /// La roca del inicio (sa-nav en la página): la misma conversación que el anillo, abierta desde la pantalla.
    func hablarDesdePantalla() {
        guard estado == .lista || estado == .apagada else { avisar(); return }
        guard companeroDeja(porVoz: false) else { return }
        desdePantalla = true; hablar()
    }
    /// «Inicio con escucha activa» (EscuchaInicio.swift): dijiste «Alma, …» en el inicio. Sin saludo: lo que pediste es el
    /// primer mensaje y Alma responde a eso.
    func hablarAlOir(_ texto: String) {
        guard estado == .lista || estado == .apagada, companeroDeja(porVoz: true) else { return }
        desdePantalla = true; alOir = true; textoInicial = texto; hablar()
    }
    /// Tres toques a la roca del navegador: Alma solo por voz (sin el chat), sobre lo que se ve. La página (título y dirección)
    /// va en la ficha de la llamada; la captura la lee el Hub (almaFoto, la misma del chat) y llega como contexto en unos
    /// segundos. Con la llamada ya abierta, la captura nueva va como contexto («mira esto ahora»).
    /// Con `privada` (pausa de privacidad del navegador) no hay captura y Alma sabe que esa pantalla es solo de Juan.
    /// `lectura`: el texto de la página (LecturaPagina) cuando basta; entonces no se manda la captura a la IA.
    func hablarSobrePantalla(captura: String?, lectura: String? = nil, titulo: String, direccion: String, privada: Bool = false) {
        let lectura = lectura.map(Direcciones.texto), direccion = Direcciones.limpia(direccion), titulo = Direcciones.texto(titulo)
        var donde = titulo.isEmpty ? direccion : "«" + titulo + "»" + (direccion.isEmpty ? "" : " (" + direccion + ")")
        if privada { donde += " — PANTALLA PRIVADA (contraseña, código, tarjeta o «soy humano»): no te llega captura y no la pidas; dile «te toca a ti» si pregunta por eso" }
        if estado == .hablando || estado == .conectando {
            if let lectura { verPantalla(PantallaVista.leidaPagina(lectura, aviso: "Juan te muestra otra pantalla: " + donde + "."), paso: "Página leída sin captura") }
            else if let captura { describir(captura, aviso: "Juan te muestra otra pantalla: " + donde + ".") }
            else if !privada { sinCaptura() }
            return
        }
        guard companeroDeja(porVoz: false) else { return }
        // Sin el permiso del micrófono (nunca se preguntó), se pide ahora con la app abierta y después se llama.
        if AVAudioSession.sharedInstance().recordPermission == .undetermined {
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] ok in
                DispatchQueue.main.async { if ok { self?.hablarSobrePantalla(captura: captura, lectura: lectura, titulo: titulo, direccion: direccion, privada: privada) } }
            }
            return
        }
        desdePantalla = true; pantalla = donde
        hablar()
        guard estado == .conectando else { pantalla = nil; return }
        if let lectura { verPantalla(PantallaVista.leidaPagina(lectura, aviso: nil), paso: "Página leída sin captura") }
        else if let captura { describir(captura, aviso: nil) } else if !privada { sinCaptura() }
    }
    /// La app no pudo tomar la captura (sin pausa de privacidad): Alma lo sabe y no espera una lectura que nunca llega.
    private func sinCaptura() { verPantalla(PantallaVista.sinLectura("la app no pudo tomar la captura"), paso: "No pude tomar la captura") }
    /// Lo que Alma sabe de la pantalla: con la llamada abierta va como contexto; si todavía conecta, espera en vistaPendiente.
    private func verPantalla(_ t: String, paso p: String) {
        paso(p)
        if estado == .hablando { mandar(["type": "contextual_update", "text": t]) } else { vistaPendiente = t }
    }
    /// Lo que se ve en una página del Hub que abrió la llamada sin salir de ella (la Cocina, Hub js/alma-cocina.js;
    /// CocinaReglas): va a Alma como contexto por el mismo camino que la lectura de la página (verPantalla) y, con
    /// `quedarse`, la pantalla de la llamada se baja para que la página siga a la vista. Sin llamada no hace nada.
    func contextoPagina(_ crudo: Any?, quedarse: Bool) {
        guard estado == .hablando || estado == .conectando else { return }
        if quedarse { NotificationCenter.default.post(name: .manosAlma, object: nil) }
        if let t = CocinaReglas.contexto(crudo) { verPantalla(t, paso: "Alma sabe lo que se ve en la página") }
    }
    /// Pausa de privacidad del navegador (NavegadorReglas): con la llamada abierta, Alma sabe que ya no ve esa página y cuándo
    /// vuelve a verla. Solo el motivo, nunca nada de la pantalla.
    func avisarPrivacidad(_ m: NavegadorReglas.Motivo?) {
        guard estado == .hablando else { return }
        mandar(["type": "contextual_update", "text": m?.paraAlma
            ?? "FIN DE LA PAUSA DE PRIVACIDAD: Juan terminó lo privado; puedes volver a leer la página si hace falta."])
    }
    /// Guía de camino (Hub #946): el paso o la llegada que confirmó el GPS, como contexto para Alma (solo con la llamada abierta).
    func avisarGuia(_ t: String) {
        guard estado == .hablando else { return }
        paso("La guía le avisa a Alma un paso del GPS")
        mandar(["type": "contextual_update", "text": t])
        mandarPasosEnLlamada(forzar: true)
    }
    /// La Macro (Macro.swift): lo que Juan toca mientras le enseña el recorrido a Alma, como contexto (solo con la llamada abierta).
    func avisarMacro(_ t: String) {
        guard estado == .hablando else { return }
        paso("La macro le cuenta a Alma un toque de Juan")
        mandar(["type": "contextual_update", "text": t])
    }
    /// ¿Ya tiene cómo pedir la ficha al Hub? (la guarda el inicio la primera vez que se abre la app con sesión)
    var puedeHablar: Bool { Llave.leer("voz_url") != nil && Llave.leer("voz_token") != nil && Llave.leer("voz_sesion") != nil }
    func hablarDesdeConferencia(contexto: String, texto: String) {
        guard estado == .lista || estado == .apagada, companeroDeja(porVoz: true) else { return }
        desdePantalla = true; conferencia = contexto; textoInicial = texto; hablar()
    }
    /// Alma abre la conversación por un aviso (Modo calle o conferencia; Hub #509 T4). `conferencia`: lo último que se dijo,
    /// si la abre el modo conferencia. false si no pudo empezar (ya hay una llamada o falta la sesión).
    @discardableResult
    func hablarPorAviso(_ d: AlmaAbre.Datos, id: String, conferencia ctx: String?) -> Bool {
        guard estado == .lista || estado == .apagada, companeroDeja(porVoz: true) else { return false }
        desdePantalla = true; conferencia = ctx; textoInicial = nil; porAviso = (d, id)
        paso("Alma abre la conversación por un aviso")
        hablar()
        if estado != .conectando { porAviso = nil; conferencia = nil; return false }
        return true
    }
    /// Modo calle (Hub #550; Juan, 16-nov-2026): dijo «quiero hablar con Claudio». ModoCalle ya pidió su conversación al Hub
    /// (vozClaudio, solo el administrador principal); aquí se abre directo con Claudio, sin pasar por Alma: su voz, su saludo
    /// y el halo naranja. Al colgar vuelve Alma (terminar). false si no pudo empezar (ya hay una llamada o falta la sesión).
    @discardableResult
    func hablarConClaudio(ficha: [String: Any]) -> Bool {
        guard estado == .lista || estado == .apagada, ficha["signed_url"] is String, ClaudioLocal.falta(ficha) == nil, companeroDeja(porVoz: true) else { return false }
        desdePantalla = true; textoInicial = nil; conferencia = nil; porAviso = nil
        agente = .claudio
        fichaLista = (ficha, Date())   // hablar() la usa en vez de pedir la de Alma
        paso("Modo calle: abro la llamada con Claudio")
        hablar()
        if !RuedaReglas.abrio(estado: estado.rawValue) { fichaLista = nil; agente = .alma; return false }   // Claudio local ya está «hablando»
        return true
    }
    /// La rueda de la roca (Hub #1209 T6, RuedaReglas.swift): elegiste Claudio. Se pide su conversación al Hub (vozClaudio,
    /// solo el administrador principal, como en el Modo calle) y se abre directo con él, sin pasar por Alma. Si no está listo
    /// o el Hub no contesta, se dice en la página y no se abre nada.
    func hablarConClaudioDesdeRueda() {
        guard estado == .lista || estado == .apagada else { avisar(); return }
        if RuedaReglas.pedidoEnCamino(desde: pidiendoClaudio, ahora: Date()) { paso("Rueda de la roca: otro toque a Claudio mientras su pedido va al Hub; no pido otro"); return }
        guard companeroDeja(porVoz: false) else { return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            emitir(["tipo": "error", "mensaje": "Abre Alma una vez con tu sesión para que pueda hablar con Claudio."]); return
        }
        paso(RuedaReglas.paso(.claudio))
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.timeoutInterval = 15
        r.httpBody = try? JSONSerialization.data(withJSONObject: AgenteVoz.pedido(.claudio, token: token, sesion: sesion, motivo: "lo eligió en la rueda de la roca"))
        pidiendoClaudio = Date()
        URLSession.shared.dataTask(with: r) { [weak self] data, _, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self else { return }
                self.pidiendoClaudio = nil
                switch AgenteVoz.enCalle(j) {
                case .abrir:
                    guard let j else { return }
                    // Guardia 6-dic-2026 (Hub #1400): si Claudio ya está en la llamada, no es un error en pantalla.
                    switch RuedaReglas.alLlegar(estado: self.estado.rawValue, conClaudio: self.agente == .claudio) {
                    case .yaConClaudio: self.paso("Pedido doble: Claudio ya está en la llamada")
                    case .otraLlamada:
                        self.paso("No pude abrir la llamada con Claudio: ya hay otra llamada")
                        self.emitir(["tipo": "error", "mensaje": "No pude abrir la llamada con Claudio: ya hay otra llamada"])
                    case .abrir:
                        if !self.hablarConClaudio(ficha: j) {
                            let m = ClaudioLocal.falta(j) ?? "no se abrió (mira el registro de la llamada)"
                            self.paso("No pude abrir la llamada con Claudio: " + m); self.emitir(["tipo": "error", "mensaje": "No pude abrir la llamada con Claudio: " + m])
                        }
                    }
                case .comoPedido:
                    self.paso("El Hub no da la conversación de Claudio a esta sesión")
                    self.emitir(["tipo": "error", "mensaje": "Claudio solo está para el administrador principal."])
                case .decir(let frase):
                    self.paso("No pude pasar con Claudio: " + ((j?["error"] as? String) ?? err?.localizedDescription ?? "sin respuesta del Hub"))
                    self.emitir(["tipo": "error", "mensaje": frase])
                }
            }
        }.resume()
    }
    /// La rueda de la roca: elegiste Maricarmen. La llamada se abre sin pedir la ficha (la de respaldo) y, apenas se abre el
    /// micrófono, sigue directo Maricarmen con la voz local (pasarAMaricarmen), sin pasar por Alma ni por ElevenLabs.
    func hablarConMaricarmen() {
        guard estado == .lista || estado == .apagada else { avisar(); return }
        guard companeroDeja(porVoz: false) else { return }
        paso(RuedaReglas.paso(.maricarmen))
        desdePantalla = true; textoInicial = nil; conferencia = nil; porAviso = nil
        directoMaricarmen = true
        fichaLista = (VozNativa.fichaRespaldo, Date())   // hablar() no pide la ficha de Alma
        hablar()   // con la ficha lista, conectar corre aquí mismo
        directoMaricarmen = false   // nunca queda para la próxima llamada (p. ej. si faltó el permiso del micrófono)
        if estado != .conectando { fichaLista = nil }
    }
    /// La llamada que se está abriendo va directo a Maricarmen (la rueda de la roca): conectar la pasa al abrir el micrófono.
    private var directoMaricarmen = false
    /// Cuándo salió el pedido de Claudio de la rueda al Hub (nil: ninguno en camino; RuedaReglas.pedidoEnCamino).
    private var pidiendoClaudio: Date?
    /// Lo que escribes en el chat de la roca, durante la conversación.
    func escribir(_ t: String) {
        guard estado == .hablando, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        turnoPersona.dijoPersona(t, ahora: Date())
        mandar(["type": "user_message", "text": t])
    }
    /// Lo último que dijo la persona en la llamada: abrir_app y correr_atajo solo corren si ella lo pidió (AbrirAppReglas.loPidio).
    private var turnoPersona = AbrirAppReglas.Turno()
    private var enChat = false
    /// Micrófono en pausa (el botón o un toque del anillo): solo deja de mandar tu voz. La de Alma sigue sonando, como en la
    /// web (Juan, 16-nov-2026: «todo el audio previo estaba en mute»; antes el mudo también la dejaba en volumen 0).
    func silenciar(_ on: Bool, motivo: String = "") {
        mudo = on; player.volume = LlamadaContinua.volumenVoz
        let m = motivo.isEmpty ? "" : " (" + String(motivo.prefix(60)) + ")"   // qué firma del anillo lo puso (Hub #1550)
        if estado == .hablando || estado == .conectando { paso((on ? "Micrófono en pausa (la voz de Alma se sigue oyendo)" : "Micrófono abierto otra vez") + m) }
    }
    // MARK: - Gestos con la mano (Juan, 12-dic-2026; GestosReglas.swift, GestosMano.swift)

    /// Mientras dura el pellizco de «hablo yo» (nil: no hay) y si Alma alcanzó a responder en ese rato (esa respuesta no sonó).
    private var habloYoDesde: Date?
    private var habloYoCallo = false

    /// Mano abierta (y el empiezo de «hablo yo»): Alma se calla ya. Lo que suena se corta como cuando la interrumpes (el resto
    /// de esa respuesta no suena, llegue cuando llegue); la conversación sigue abierta y te escucha. true: había algo que callar.
    @discardableResult
    func callarPorGesto(avisar: Bool = true) -> Bool {
        guard estado == .hablando else { return false }
        if let l = local {
            let callo = l.callarPorGesto()
            if callo && avisar { paso("Gesto: mano abierta · Alma se calla") }
            return callo
        }
        guard almaHabla || Date() < finVozAlma || coro.audible else { return false }
        if let e = eventoSonando { callarRespuesta(e) }
        else { player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte() }
        karaokeVaciar()
        coro.corta()
        if avisar {
            paso("Gesto: mano abierta · Alma se calla")
            mandar(["type": "contextual_update", "text": Gestos.notaCallar])
        }
        return true
    }

    /// El pellizco sostenido con la conversación abierta: «hablo yo». Al empezar, Alma se calla y el micrófono se abre si
    /// estaba en pausa o en mudo; lo que responda mientras sigue el pellizco no suena. Al soltar, si alcanzó a responder, se le
    /// pide que responda ahora a lo dicho; si no, la conversación sigue sola (ElevenLabs cierra tu turno cuando callas).
    func habloYo(_ on: Bool) {
        guard estado == .hablando else { habloYoDesde = nil; habloYoCallo = false; return }
        if on {
            guard habloYoDesde == nil else { return }
            if pausada { reanudar() }
            if mudo { silenciar(false, motivo: "gesto de hablo yo") }
            let callo = callarPorGesto(avisar: false)
            habloYoDesde = Date(); habloYoCallo = false
            paso("Gesto: hablo yo (pellizco)" + (callo ? " · Alma se calla y te escucha" : " · te escucho"))
            if local == nil { mandar(["type": "contextual_update", "text": Gestos.notaHabloYo]) }
        } else {
            guard let d = habloYoDesde else { return }
            habloYoDesde = nil
            paso(String(format: "Gesto: soltaste el pellizco (%.1f s)", Date().timeIntervalSince(d)))
            if habloYoCallo, local == nil {
                habloYoCallo = false
                mandar(["type": "user_message", "text": Gestos.respondeAhora])
            }
        }
    }

    /// Modo chat de la roca: Alma sigue oyendo (el micrófono sigue), su respuesta se ve escrita en la página y también
    /// suena con su voz (Hub #561: antes se callaba). enChat solo evita que la llamada se cuelgue sola mientras escribes.
    func sinVoz(_ on: Bool) { enChat = on; player.volume = LlamadaContinua.volumenVoz }
    /// Solo texto o con voz (el botón sobre el chat o la página con «solotexto»): solo con una llamada en curso. Al pasar a
    /// texto, lo que sonaba se corta y el coro calla; Alma lo sabe para no preguntar si sigues ahí.
    func ponerSoloTexto(_ m: SoloTextoReglas.Modo) {
        guard SoloTextoReglas.disponible(estado: estado.rawValue), m != modoTexto else { emitir(SoloTextoReglas.evento(modoTexto)); return }
        modoTexto = m
        if SoloTextoReglas.suena(m) {
            coro.permitido = MinimizadaReglas.coroPermitido(local == nil && estado == .hablando, minimizada: minimizada)
        } else {
            coro.permitido = false
            campanas["grabado"]?.stop()
            player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        }
        if estado == .hablando { mandar(["type": "contextual_update", "text": SoloTextoReglas.aviso(m)]) }
        paso(SoloTextoReglas.paso(m))
        emitir(SoloTextoReglas.evento(m))
    }
    func alternarSoloTexto() { ponerSoloTexto(SoloTextoReglas.alternar(modoTexto)) }

    /// Cuánto suena la voz, para que la roca de la página lata con ella (unas 10 veces por segundo).
    private func nivelAPagina() {
        guard estado == .hablando, Date().timeIntervalSince(nivelT) > 0.045 else { return }
        nivelT = Date(); emitir(["tipo": "nivel", "v": Double(nivel), "alma": almaHabla])
    }

    /// «Terminar» en la pantalla: cierra la conversación (el doble toque, en cambio, pausa).
    func colgar() { if estado == .hablando || estado == .conectando { motivoFin = "tocaste Terminar"; terminar() } }
    /// Alma no puede tomar notas y hablar a la vez: cuelga y, con el micrófono ya libre, la app toma (o termina) las notas.
    private func colgarParaNotas(_ p: NotasReunionReglas.Pide, van: Int = 0) {
        if van == 0 { aConferencia = false; motivoFin = "pediste " + (p == .empezar ? "notas de la reunión" : "terminar las notas"); terminar() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            if self.estado != .lista, self.estado != .apagada, van < 10 { self.colgarParaNotas(p, van: van + 1); return }
            // Si la llamada no terminó de colgar, o entró otra, pedirPorVoz no enciende y lo dice.
            if p == .empezar { Conferencia.shared.pedirPorVoz() } else { Conferencia.shared.poner(false) }
        }
    }
    /// «Toma notas de esta reunión» en la llamada, con Voice ID guardada: solo si fue la voz de Juan. El veredicto puede llegar un
    /// momento después del texto: se espera poco más de un segundo. Si no es su voz, la llamada sigue y Alma dice cómo pedirlo.
    private func notasEnLlamada(_ turno: VozIDReglas.Tramos.Turno, van: Int = 0) {
        let v = VozID.shared
        if NotasReunionReglas.vozVale(huella: v.tieneHuella, nuevos: v.veredictos(turno.nuevos), previos: v.veredictos(turno.previos)) {
            colgarParaNotas(.empezar); return
        }
        guard van < 3 else {
            paso("Pidieron notas de la reunión, pero Voice ID no reconoció la voz")
            mandar(["type": "contextual_update", "text": "Las notas de la reunión no se encendieron. Díselo así: " + NotasReunionReglas.otraVoz])
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.estado == .hablando else { return }
            self.notasEnLlamada(turno, van: van + 1)
        }
    }
    /// «Terminar» en el otro dispositivo (Modo compañero, Hub vivoColgar): la misma salida que tocar Terminar aquí.
    func colgarDesdeCompanero() { if estado == .hablando || estado == .conectando { motivoFin = "la terminaste desde el Modo compañero"; terminar() } }
    /// Una sola voz (Juan, 19-nov-2026: «solo debería haber un agente por voz activo; si está activado el teléfono,
    /// por default el agente del teléfono»): el Hub (vivoPublicar) avisó que la llamada sigue en el iPhone. Esta se cierra
    /// sin pasar al modo conferencia y la página muestra la del teléfono (Modo compañero) o dice dónde sigue.
    func cederAlTelefono(_ otra: String) {
        guard estado == .hablando || estado == .conectando else { return }
        let m = "Una sola voz: la llamada sigue en tu " + (otra.isEmpty ? "iPhone" : otra)
        emitir(["tipo": "companero", "mensaje": m])
        aConferencia = false; motivoFin = m; terminar()
    }

    var resumen: [String: Any] {
        var r: [String: Any] = ["tipo": "estado", "estado": estado.rawValue, "modoAnillo": modoAnillo, "pausada": pausada, "ultimoError": UserDefaults.standard.string(forKey: "voz_ultimo_error") ?? "",
                                "pasos": UserDefaults.standard.stringArray(forKey: "voz_pasos") ?? [],
                                "microfono": AVAudioSession.sharedInstance().recordPermission == .granted ? "si" : AVAudioSession.sharedInstance().recordPermission == .denied ? "no" : "sin preguntar",
                                "agente": agente.rawValue, "diagBle": true, "estabilizador": true, "estabWear": true, "dispositivos": true, "tarjetas": true, "vocesLocales": true, "vozId": true, "ordenar": true, "ordenarCarpeta": true, "camara": true, "contexto": true, "clubs": true, "entretenimiento": true, "alice": true, "aliceEnLinea": true, "spotify": true,
                                "wearables": WearablesReglas.resumenWeb(WearablesModelo.shared.lista),
                                "karaoke": local == nil, "soloTexto": modoTexto == .soloTexto, "soloTextoDisponible": true]   // Ajustes → Wearables: una tarjeta por wearable con su batería   // la app sabe abrir el Diagnóstico del anillo (Bluetooth) y las Tarjetas de clubes (TarjetasClub.swift)
        r["miVoz"] = true   // la app sabe abrir Mi voz, la primera grabación guiada (MiVoz.swift)
        r["tactil"] = true; r["tactilOn"] = Tactil.shared.encendida   // la app sabe la vibración del menú (Tactil.swift), y su ajuste
        // la página que se abre a media llamada (o se recarga) pinta los chips con esto
        if estado == .hablando || estado == .conectando, let p = personalidad { r["personalidad"] = p }
        if estado == .hablando || estado == .conectando, let t = tarjeta, tarjetaVista != .nada { r["tarjeta"] = t.crudo; r["tarjetaVista"] = tarjetaVista.rawValue }
        return r
    }
    /// Lo que se cuenta a la página: Ajustes → Personalidad de Alma muestra «en la llamada: 2» (los chips en la llamada ya no
    /// existen: Juan, 6-nov-2026). nil = no hay medidores (no es el principal).
    private var personalidad: [String: Any]? {
        guard weebo != nil || adaptacion != nil else { return nil }
        return ["weebo": weebo.map { $0 as Any } ?? NSNull(), "cambio": weeboCambio, "adapt": adaptacion.map { $0 as Any } ?? NSNull(),
                "tope": adaptTope, "modo": weeboModo]
    }
    /// El GIF a la página del inicio (AlmaVoz.evento «gif», js/alma-gif.js del Hub): la ÚNICA función que lo emite, para la
    /// broma del agente de ElevenLabs (mostrar_gif) y para el GIF de la emoción de la voz híbrida y la voz local (ClaudioLocal,
    /// evento «gif»; Juan, 5-dic-2026). Pasa por ReglasGif (principal, pantalla a la vista, con Alma); la pausa larga (5 min
    /// ancho, 10 teléfono) es la de la página.
    private func mostrarGif(_ crudo: Any?, emocion: String, principal: Bool) {
        guard let idea = reglasGif.pedir(crudo, principal: principal, pantalla: pantallaVisible, conAlma: agente == .alma) else { return }
        paso("Alma muestra un GIF (" + emocion + "): " + idea); emitir(["tipo": "gif", "idea": idea, "emocion": emocion])
    }
    private func emitirPersonalidad() {
        guard var p = personalidad else { return }
        p["tipo"] = "personalidad"; emitir(p)
    }
    /// Nuevo nivel de Modo Weebo: la flecha ▲/▼ se ve unos segundos y se va.
    private func ponerWeebo(_ n: Int) {
        if let w = weebo, w != n { weeboCambio = n > w ? 1 : -1 } else if weebo == nil { weeboCambio = 0 }
        weebo = n
        flechaT?.cancel()
        if weeboCambio != 0 {
            let w = DispatchWorkItem { [weak self] in self?.weeboCambio = 0 }
            flechaT = w; DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w)
        }
    }
    /// Juan cambió el Modo Weebo en la hoja de la llamada (alma/inicio.html): Alma se entera ya, sin esperar a otra llamada.
    func ajustarWeebo(modo: String, nivel: Int) {
        guard estado == .hablando || estado == .conectando else { return }
        let n = max(0, min(3, nivel))
        weeboModo = modo == "fijo" ? "fijo" : "auto"
        if weeboModo == "fijo" { ponerWeebo(n) }
        paso(weeboModo == "fijo" ? "Juan fijó el Modo Weebo en \(n)" : "Juan dejó el Modo Weebo en automático")
        guard estado == .hablando else { return }
        mandar(["type": "contextual_update", "text": weeboModo == "fijo"
            ? "MODO WEEBO FIJO: Juan acaba de poner el techo de tu Modo Weebo en el nivel \(n). Es tu techo, no tu punto de partida: subes por grados solo si la charla lo abre (con un problema o una urgencia, vuelve a tu centro). No lo comentes."
            : "MODO WEEBO AUTOMÁTICO: Juan dejó tu Modo Weebo en automático: vuelve a medirlo tú. No lo comentes."])
    }
    /// La sesión del anillo (y de la llamada con el anillo): no se mezcla, así que pausa la música o los videos de otras apps.
    /// La llamada sin el anillo baja la música en vez de pausarla (AudioCalle).
    static let opciones: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
    /// La sesión para solo escuchar (Modo Inicio, conferencia, Mejora): se mezcla con las otras apps (TikTok, Facebook, la voz
    /// de Claude siguen sonando). Sin `.allowBluetooth` (manos libres): así los audífonos siguen en alta calidad para la otra
    /// app y se escucha por el micrófono del teléfono.
    static let opcionesEscucha: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP]

    /// Abre el audio para solo escuchar, sin quitarle el sonido a las otras apps. Si quedó la sesión de la llamada (que no se
    /// mezcla), primero se suelta avisando a las otras apps, para que retomen solas lo que sonaba.
    /// Con «Alma con el anillo» (o lista «un rato») no se toca: esa sesión tiene que seguir para el anillo con el teléfono bloqueado.
    /// Salvo con música sonando: ahí el anillo no tiene el audio y se mezcla (AnilloVuelve.sesionEscucha).
    static func sesionEscucha() {
        let s = AVAudioSession.sharedInstance()
        let v = VozNativa.shared
        VigiaMusica.tomo("al abrir el audio para escuchar")
        // Con música sonando el anillo no tiene el audio: tomar el que no se mezcla pausaba Spotify al abrir la app (Hub #793).
        switch AnilloVuelve.sesionEscucha(enLlamada: v.estado == .hablando || v.estado == .conectando, anilloListo: v.anilloListo, otraSuena: otraAppSuena) {
        case .llamada:   // la llamada ya puso sus opciones (baja la música, no la pausa): no se cambian
            if s.category != .playAndRecord { _ = try? SesionAudio.poner(.llamada, opciones: opciones) }
            try? SesionAudio.activar(.llamada); return
        case .anillo:
            SesionAudio.tomar(.anillo, opciones: opciones); return
        case .mezclar: break
        }
        // También si quedó bajando la música (AudioCalle): soltar avisando es lo que les devuelve el volumen. Eso, solo con la
        // app a la vista: con el teléfono bloqueado iOS no deja volver a abrir el micrófono.
        let o = s.categoryOptions, bajando = o.contains(.duckOthers)
        if s.category == .playAndRecord && (!o.contains(.mixWithOthers) || bajando) && (!bajando || UIApplication.shared.applicationState == .active) {
            SesionAudio.soltar(.escucha)
        }
        SesionAudio.tomar(.escucha, opciones: opcionesEscucha)
    }

    /// Otra app (Spotify, Música, un video) está sonando con su audio propio. Tomar el audio que no se mezcla la pausaría.
    static var otraAppSuena: Bool { SesionAudio.otraAppSuena }

    /// Suelta el audio cuando ya nadie lo usa (ni llamada, ni anillo, ni Modo Inicio, ni conferencia, ni Mejora), avisando a las
    /// otras apps para que sigan con lo suyo. Espera un momento y vuelve a mirar: así no corta un sonido que está terminando ni
    /// suelta el audio justo cuando otro modo lo va a tomar.
    static func soltarAudio() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let v = VozNativa.shared
            guard !v.anilloListo, v.estado == .apagada, !Conferencia.shared.activa, !EscuchaInicio.shared.escuchando, !ModoAlice.shared.activo, !GestosMano.shared.dictando,
                  !ModoCalle.shared.ocupaMicrofono, !GrabaHuella.activa, !MiVozGraba.activa, MejoraCampo.shared.estado == .apagada, !v.campanas.values.contains(where: { $0.isPlaying }) else { return }
            VigiaMusica.tomo("al soltar el audio")
            SesionAudio.soltar(.escucha)
            // Queda la sesión que se mezcla: un sonido suelto (la señal de la voz de las páginas) ya no pausa a las otras apps.
            _ = try? SesionAudio.poner(.escucha, opciones: opcionesEscucha)
        }
    }

    // MARK: - Estar lista (audio en silencio + mandos de la pantalla de bloqueo)

    /// false si no pudo tomar el audio (otra app o una llamada lo tiene): el anillo no responde hasta que vuelva (AnilloVuelve).
    @discardableResult
    private func quedarLista() -> Bool {
        guard estado != .hablando, estado != .conectando else { return true }
        // Con música de otra app sonando no se toma el audio que no se mezcla: la pausaría (AnilloVuelve.alQuedarLista).
        let ocupado = Conferencia.shared.activa || ModoCalle.shared.ocupaMicrofono || EscuchaInicio.shared.escuchando
        switch AnilloVuelve.alQuedarLista(otraSuena: VozNativa.otraAppSuena, microfonoOcupado: ocupado) {
        case .tomar: break
        case .dejarSonar:
            dejarSonarLaMusica(); esperarQuePareLaMusica(); return false
        case .esperar:
            esperarQuePareLaMusica(); return false
        }
        var activo = true
        do {
            VigiaMusica.tomo("al dejar lista a Alma para el anillo")
            // Desde que queda lista ya es «hablar y escuchar»: con la pantalla bloqueada iOS no deja cambiar a micrófono después.
            try SesionAudio.poner(.anillo, opciones: VozNativa.opciones)
            try SesionAudio.activar(.anillo)
        } catch { activo = false; paso("No pude tomar el audio para el anillo (\((error as NSError).code))") }
        if silencio == nil, let wav = VozNativa.wavSilencio() { silencio = try? AVAudioPlayer(data: wav); silencio?.numberOfLoops = -1; silencio?.volume = 0.01 }
        silencio?.play()
        estado = .lista
        encenderMicrofono()
        precargarSiToca()
        if precarga == nil { precarga = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.precargarSiToca() } }
        empezarAvisos()
        return activo
    }

    // MARK: - El anillo que vuelve (AnilloVuelve.swift)

    /// Hay música sonando y nadie más usa el micrófono: Alma suelta su audio (el silencio, el micrófono del anillo y la
    /// sesión que no se mezcla o que baja a las otras) avisando a las otras apps, para que la música siga a su volumen.
    private func dejarSonarLaMusica() {
        silencio?.stop()
        engine.inputNode.removeTap(onBus: 0); player.stop(); if engine.isRunning { engine.stop() }
        let o = AVAudioSession.sharedInstance().categoryOptions
        if !o.contains(.mixWithOthers) || o.contains(.duckOthers) { SesionAudio.soltar(.anillo) }
        _ = try? SesionAudio.poner(.escucha, opciones: VozNativa.opcionesEscucha)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
    /// El anillo espera a que la música pare (se vuelve a mirar cada 30 s) y entonces vuelve solo.
    private func esperarQuePareLaMusica() {
        paso("Hay música sonando: no la pauso; el anillo vuelve cuando pare")
        if anilloCortadoDesde == nil { let d = Date(); anilloCortadoDesde = d; revisarAnilloCortado(d) }
    }

    /// Desde cuándo otra app o una llamada le quitó el audio al anillo (nil: nada lo interrumpe).
    private var anilloCortadoDesde: Date?
    /// Ya se pidió abrir la app: una sola vez hasta que el anillo vuelva a funcionar.
    private var anilloAvisado = false
    private var ultimoIntentoAnillo = Date.distantPast
    /// Fallos seguidos al dejar listo el micrófono del anillo (AnilloVuelve.intentarPorRuta: sin bucle tras un -3, guardia 8-dic-2026).
    private var fallosAnillo = 0
    /// Reintentos del micrófono por manos libres del carro (AnilloVuelve.reintentoManosLibres; guardia 29-dic-2026, Hub #2357).
    private var reintentosManosLibres = 0
    private var enReintentoManosLibres = false
    /// La última vez que se anotó que el anillo espera en segundo plano (una vez cada 5 min como mucho).
    private var notaEsperaFondo = Date.distantPast

    /// Otra app o una llamada tomó el audio con Alma lista para el anillo: si en 30 s iOS no avisa que terminó, se intenta igual.
    private func anilloCortado() {
        guard modoAnillo || unRato, estado == .lista || estado == .apagada else { return }
        let desde = Date(); anilloCortadoDesde = desde
        paso("Otra app o una llamada tomó el audio: el anillo espera a que lo suelte")
        revisarAnilloCortado(desde)
    }
    private func revisarAnilloCortado(_ desde: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + AnilloVuelve.esperaSinFin) { [weak self] in
            guard let self, self.anilloCortadoDesde == desde else { return }
            self.anilloVuelve(.interrupcionSinFin)
        }
    }

    /// Vuelve a quedar lista para el anillo si hace falta; si no puede, pide (una vez) abrir la app.
    private func anilloVuelve(_ e: AnilloVuelve.Evento) {
        if case .ruta = e, Date().timeIntervalSince(ultimoIntentoAnillo) < 5 { return }   // el cambio de ruta que provoca quedarLista
        // Guardia 8-dic-2026: tras un fallo del micrófono, un cambio de ruta no vuelve a intentar hasta 30 s; tras 3, hasta abrir Alma.
        if case .ruta = e, !AnilloVuelve.intentarPorRuta(fallosSeguidos: fallosAnillo, ultimoFallo: falloMicrofono, ahora: Date()) { return }
        if e == .interrupcionTermino { fallosAnillo = 0 }   // terminó una interrupción: se vuelve a intentar desde cero
        let telefono = CXCallObserver().calls.contains { !$0.hasEnded }
        let suenaOtra = VozNativa.otraAppSuena
        let activa = UIApplication.shared.applicationState == .active
        let que = AnilloVuelve.decidir(e, modoAnillo: modoAnillo || unRato, enLlamada: estado == .hablando || estado == .conectando,
                                       microfono: engine.isRunning, silencio: silencio?.isPlaying == true, telefono: telefono, otraSuena: suenaOtra,
                                       appActiva: activa)
        switch que {
        case .nada: return
        case .esperar:   // llamada de teléfono, música de otra app o la app en segundo plano: no se le quita el audio; se vuelve a mirar en 30 s
            if suenaOtra && e == .interrupcionSinFin { paso("Otra app está sonando: el anillo espera sin pausarla") }
            else if !activa && e == .interrupcionSinFin && Date().timeIntervalSince(notaEsperaFondo) > 300 {
                notaEsperaFondo = Date()
                paso("La interrupción sigue y Alma está en segundo plano: no tomo el audio (pausaría la música); el anillo vuelve al terminar o al abrir Alma")
            }
            if let d = anilloCortadoDesde { revisarAnilloCortado(d) }; return
        case .quedarLista: break
        }
        ultimoIntentoAnillo = Date()
        paso(e == .interrupcionTermino ? "Terminó la interrupción: el anillo vuelve" : e == .interrupcionSinFin ? "La interrupción no avisó que terminó: el anillo intenta volver" : "Cambió la salida de audio: el anillo vuelve")
        let activo = quedarLista()
        if !activo && VozNativa.otraAppSuena { return }   // volvió la música: el anillo sigue esperando (sin aviso de «Abre Alma»)
        let suena = silencio?.isPlaying == true, mic = engine.isRunning
        if activo && suena && mic {
            anilloCortadoDesde = nil; anilloAvisado = false
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [VozNativa.idAvisoAnillo])
            return
        }
        if AnilloVuelve.avisar(activo: activo, silencio: suena, microfono: mic, appActiva: UIApplication.shared.applicationState == .active, yaAvisado: anilloAvisado) {
            anilloAvisado = true
            paso("El anillo no pudo volver solo: aviso para abrir Alma")
            Notificaciones.shared.mostrar(id: VozNativa.idAvisoAnillo, texto: AnilloVuelve.texto)
        }
    }
    static let idAvisoAnillo = "alma.anillo.vuelve"

    /// iOS no deja *empezar* a usar el micrófono con el teléfono bloqueado; sí deja seguir usándolo.
    /// Por eso, con «Alma con el anillo», el micrófono queda abierto desde que la app está a la vista (no se manda nada
    /// hasta el doble toque) y sigue listo al bloquear.
    private func encenderMicrofono() {
        if engine.isRunning { infoBloqueo("Dos toques del anillo: modo conferencia"); return }
        if !enReintentoManosLibres { reintentosManosLibres = 0 }   // un intento nuevo (no un reintento): sus reintentos desde cero
        guard UIApplication.shared.applicationState != .background else {
            paso("Esperando a que abras Alma para dejar el micrófono listo")
            infoBloqueo("Abre Alma una vez para dejarla lista"); return
        }
        do { try prepararMotor(); microfonoAnilloListo(); return }
        catch where (error as NSError).code == -3 {
            // Guardia 8-dic-2026: el formato del micrófono a medio cambiar. Se suelta lo viejo y se reinicia el motor (engine.reset)
            // para que tome el formato nuevo, y se intenta una vez más en el acto.
            engine.inputNode.removeTap(onBus: 0); player.stop(); if engine.isRunning { engine.stop() }; engine.reset()
            do { try prepararMotor(); microfonoAnilloListo(); return } catch { falloMicrofonoAnillo(error) }
        }
        catch { falloMicrofonoAnillo(error) }
    }

    private func microfonoAnilloListo() {
        fallosAnillo = 0; reintentosManosLibres = 0
        if enReintentoManosLibres, anilloAvisado {   // volvió solo tras el reintento por manos libres: el aviso de «Abre Alma» ya no aplica
            anilloAvisado = false; UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [VozNativa.idAvisoAnillo])
        }
        paso("Micrófono listo para el anillo"); infoBloqueo("Dos toques del anillo: modo conferencia")
    }
    /// Un fallo al dejar listo el micrófono del anillo: se anota (con la ruta y las frecuencias) y frena los reintentos por ruta.
    private func falloMicrofonoAnillo(_ error: Error) {
        falloMicrofono = Date(); if !enReintentoManosLibres { fallosAnillo += 1 }   // los reintentos por manos libres no cuentan como fallos por ruta
        let ruta = AVAudioSession.sharedInstance().currentRoute
        let salida = ruta.outputs.first?.portType.rawValue ?? "?", entrada = ruta.inputs.first?.portType.rawValue ?? "?"
        let escucha = engine.inputNode.outputFormat(forBus: 0).sampleRate, mic = engine.inputNode.inputFormat(forBus: 0).sampleRate
        paso(AnilloVuelve.notaFallo(codigo: (error as NSError).code, salida: salida, entrada: entrada, escucha: escucha, microfono: mic, intentos: fallosAnillo))
        // Guardia 29-dic-2026 (Hub #2357): con manos libres del carro la ruta tarda en quedar lista: se reintenta a los 3, 8 y 15 s.
        if let espera = AnilloVuelve.reintentoManosLibres(salida: salida, entrada: entrada, hechos: reintentosManosLibres) {
            reintentosManosLibres += 1
            paso("Anillo: manos libres del carro, reintento el micrófono en \(Int(espera)) s (\(reintentosManosLibres) de \(AnilloVuelve.esperasManosLibres.count))")
            DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
                guard let self, self.modoAnillo || self.unRato, self.estado == .lista, !self.engine.isRunning else { return }
                self.enReintentoManosLibres = true; defer { self.enReintentoManosLibres = false }
                self.encenderMicrofono()
            }
            return
        }
        if AnilloVuelve.anotaRendido(fallosSeguidos: fallosAnillo) { paso("El anillo deja de intentarlo con los cambios de salida hasta que abras Alma") }
        infoBloqueo("Abre Alma para dejarla lista")
    }

    private func apagar() {
        precarga?.invalidate(); precarga = nil; fichaLista = nil; unRato = false
        silencio?.stop()
        engine.inputNode.removeTap(onBus: 0); player.stop(); if engine.isRunning { engine.stop() }
        // Sin anillo no queda nada que no se mezcle: se suelta el audio en cuanto nadie más escucha (las otras apps siguen).
        VozNativa.soltarAudio()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        estado = .apagada
    }

    private var mandosListos = false
    private func prepararMandos() {
        guard !mandosListos else { return }; mandosListos = true
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let t = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            guard t == AVAudioSession.InterruptionType.began.rawValue else {
                // Terminó a media llamada (conferencia, Modo calle): la misma conversación sigue (guardia 20-nov-2026).
                if self.interrumpidaDesde != nil { self.volverTrasInterrupcion(); return }
                // Terminó (Spotify se pausó, colgaste el teléfono): el anillo vuelve a quedar listo (AnilloVuelve).
                self.anilloVuelve(.interrupcionTermino); return
            }
            guard self.estado == .hablando || self.estado == .conectando else { self.anilloCortado(); return }
            // Modo calle: otra llamada o Siri cortan sin error ni reintento; el Modo calle vuelve a esperar cuando regrese el micrófono.
            // Conferencia (conversación continua): igual, sin error; al terminar la interrupción vuelve a escuchar «Alma».
            // Guardia 19-nov-2026: el motivo de iOS y lo demás (llamada de teléfono, herramienta en curso) quedan en el registro.
            let motivoN = n.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt
            let motivo = motivoN.map { " (motivo \($0))" } ?? ""
            self.paso("iOS interrumpió el audio de la llamada" + motivo + self.corteNota())
            // Guardia 18-dic-2026: quién tenía el audio, en un paso aparte (el de arriba se corta a 140 caracteres).
            let u = SesionAudio.ultimo
            self.paso(LlamadaContinua.notaAudio(ultimo: u.flatMap { SesionAudioReglas.textoUltimo($0.quien, mezcla: $0.mezcla) },
                                                hace: u.map { Date().timeIntervalSince($0.cuando) },
                                                otraSuena: SesionAudio.otraAppSuena,
                                                callarOtras: AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint))
            // Guardia 20-nov-2026: en conferencia y en el Modo calle no se cuelga en el acto (la Guía de camino en la calle,
            // otra app que suena un momento): se espera unos segundos a que iOS devuelva el audio y sigue la misma conversación.
            let telefono = CXCallObserver().calls.contains { !$0.hasEnded }
            // Guardia 18-dic-2026: la llamada normal también espera con la app a la vista o pegada a un cambio de salida.
            let aLaVista = UIApplication.shared.applicationState == .active
            let conRuta = LlamadaContinua.volverAlCambiarRuta(cambioRuta: self.cambioRuta?.cuando, interrumpida: Date(), telefono: telefono)
            if self.estado == .hablando, LlamadaContinua.esperaTrasInterrupcion(continua: self.tiemposCierre != nil, motivo: motivoN, telefono: telefono, aLaVista: aLaVista, pegadaARuta: conRuta) {
                self.interrupcionALaVista = aLaVista; self.interrupcionConRuta = conRuta
                self.esperarInterrupcion(); return
            }
            let porQue = LlamadaContinua.porQueNoEspera(hablando: self.estado == .hablando, continua: self.tiemposCierre != nil, motivo: motivoN, telefono: telefono, aLaVista: aLaVista, pegadaARuta: conRuta)
            if self.tiemposCierre != nil { self.paso("Otra app o una llamada tomó el audio" + (porQue.isEmpty ? "" : " (no espero: " + porQue + ")")); self.pedirTiempoFondo(); self.colgarCalle(.corte) } else {
                if !porQue.isEmpty { self.paso("No espero a que vuelva el audio: " + porQue) }
                self.fallo("Otra app o una llamada tomó el audio.")
            }
        }
        // Al abrir la app (o al volver a ella) el micrófono queda listo otra vez.
        // Guardia 2-dic-2026: al salir de la app se deja una ficha fresca: si llama desde el anillo, la pantalla bloqueada o
        // el atajo en los próximos 9 min, no espera al Hub (la ficha de 16 s del 2-dic).
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.precargarSiToca(alSalir: true)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.buscarAvisos()
            self.precargarSiToca()   // al abrir la app ya se pide la ficha: si la llaman, no espera al Hub
            // Guardia 2-dic-2026: con la app abierta también se renueva sola (cada minuto se revisa; se pide pasados 8 min).
            if self.precarga == nil { self.precarga = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.precargarSiToca() } }
            guard self.modoAnillo || self.unRato, self.estado == .lista || self.estado == .apagada else { return }
            self.fallosAnillo = 0   // abriste Alma: el anillo vuelve a intentar desde cero (guardia 8-dic-2026)
            // Con música de otra app sonando no se toma el audio (la pausaría): el anillo espera a que pare (AnilloVuelve).
            guard AnilloVuelve.alAbrir(modoAnillo: true, otraSuena: VozNativa.otraAppSuena) else {
                self.paso("Abriste Alma con música sonando: no la pauso; el anillo vuelve cuando pare")
                if self.anilloCortadoDesde == nil { let d = Date(); self.anilloCortadoDesde = d; self.revisarAnilloCortado(d) }
                return
            }
            if self.quedarLista() {   // con la app a la vista el anillo vuelve: el aviso de «Abre Alma» ya no hace falta
                self.anilloCortadoDesde = nil; self.anilloAvisado = false
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [VozNativa.idAvisoAnillo])
            }
        }
        // Si iOS reinicia el audio (cambio de audífonos, por ejemplo), se vuelve a encender.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self else { return }
            // También en plena llamada sin el anillo: si iOS apagó el audio, la voz de Alma no sonaba hasta el próximo arreglo.
            let enLlamada = self.estado == .hablando || self.estado == .conectando
            guard self.modoAnillo || (enLlamada && !self.engine.isRunning) else { return }
            guard self.interrumpidaDesde == nil else { return }   // iOS tiene el audio: se vuelve a abrir cuando lo devuelva
            // Sin llamada y con otra app dueña del audio, abrirlo falla y iOS vuelve a avisar: sin bucle (guardia 20-nov-2026).
            // Con música sonando y sin llamada, el audio ya se soltó para la música: abrirlo cerraba la app (guardia 21-nov-2026).
            guard AnilloVuelve.revivirAlReacomodar(enLlamada: enLlamada, ultimoFallo: self.falloMicrofono, ahora: Date(), otraSuena: VozNativa.otraAppSuena) else { return }
            // Cuánta voz de Alma esperaba sonar cuando iOS apagó el audio (con audífonos, un cambio de ruta justo al empezar a hablar).
            let porSonar = max(0, self.finVozAlma.timeIntervalSinceNow)
            self.paso("iOS reacomodó el audio" + (self.engine.isRunning ? "" : " y apagó el micrófono") + (porSonar > 0.3 ? String(format: " con %.1f s de la voz de Alma por sonar", porSonar) : ""))
            self.revivirMicrofono()
        }
        // Guardia 16-dic-2026 (Hub #1526, parte 4): el cambio de red (wifi → datos) queda en los pasos de la llamada.
        NotificationCenter.default.addObserver(forName: Senal.cambioTipo, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.estado == .hablando else { return }
            self.paso("Cambió la red (" + Senal.shared.textoCambioRed + ")")
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let r = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt else { return }
            if EcoManosLibres.rutaDeAparato(motivo: r) { self.rutaAparato = Date() }
            if self.estado == .lista {   // lista para el anillo: un momento después se mira si el micrófono o el silencio se cayeron
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.anilloVuelve(.ruta(motivo: r)) }
                return
            }
            // El tipo de salida (no su nombre: «AirPods de …» lleva un nombre y estos pasos van al Hub).
            let salida = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType.rawValue ?? "?"
            // Mientras conecta también queda en el registro (Juan, 4-dic-2026, con audífonos: «los primeros segundos de cuando
            // Alma habla no se escuchan»): el paso de los audífonos a manos libres al abrir la llamada no se veía.
            if self.estado == .conectando { self.paso("Mientras conecta, cambió la salida de audio (motivo \(r)) → \(salida)"); return }
            guard self.estado == .hablando else { return }
            self.paso("Cambió la salida de audio (motivo \(r)) → \(salida)")
            self.cambioRuta = (Date(), r, salida)
            self.revisarManosLibres()
            // La pausa que vino de un toque remoto y enseguida la salida pasó al manos libres: fue el carro conectándose.
            if self.pausada, !self.cerrarTrasRespuesta, EcoManosLibres.pausaDelCarro(pausaRemotaEn: self.pausaRemotaEn, ahora: Date(), manosLibres: self.manosLibres) {
                self.paso("La pausa llegó pegada a la conexión del carro: Alma sigue escuchando"); self.reanudar()
            }
            if LlamadaContinua.aParlante(salida: salida) { self.asegurarSalida("Cambió la salida") }   // al auricular de oreja: de vuelta al parlante
            AudioLlamada.shared.rutaCambio(motivo: r)   // se conectaron o quitaron audífonos: vuelve lo que eligió Juan (un aparato nuevo le gana a la bocina fija)
            // Modo calle: se desconectaron los audífonos: cuelga sin reintentar y el Modo calle vuelve a esperar «Alma».
            if self.desdeCalle && r == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self.colgarCalle(.corte) }
        }
        let c = MPRemoteCommandCenter.shared()
        // El anillo (modo Music) llega como reproducir/pausar. Un doble toque puede llegar como dos avisos: se cuentan como uno.
        let toque: (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] _ in
            guard let self else { return .commandFailed }
            if Date().timeIntervalSince(self.ultimoToque) < 0.9 { return .success }
            self.ultimoToque = Date()
            // Modo Alice (Hub #988): reproducir/pausar de los audífonos o de la pantalla de bloqueo pausa o sigue la traducción.
            if ModoAlice.shared.activo { DispatchQueue.main.async { ModoAlice.shared.alternarPausa() }; return .success }
            DispatchQueue.main.async {
                // Lista «un rato» (sin el modo anillo): el toque del anillo enciende «Alma con el anillo» y habla.
                if !self.modoAnillo && self.unRato { UserDefaults.standard.set(true, forKey: "voz_modo_anillo"); self.unRato = false; self.paso("El anillo encendió «Alma con el anillo»") }
                self.toqueAnillo()
            }
            return .success
        }
        c.togglePlayPauseCommand.isEnabled = true; c.togglePlayPauseCommand.addTarget(handler: toque)
        c.playCommand.isEnabled = true; c.playCommand.addTarget(handler: toque)
        c.pauseCommand.isEnabled = true; c.pauseCommand.addTarget(handler: toque)
    }

    private func infoBloqueo(_ texto: String) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = PortadaAlma.con([MPMediaItemPropertyTitle: "Alma", MPMediaItemPropertyArtist: texto,
                                                                           MPNowPlayingInfoPropertyPlaybackRate: estado == .hablando ? 1.0 : 0.0])
    }

    // MARK: - Hablar

    private func hablar() {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            emitir(["tipo": "error", "mensaje": "Abre Alma una vez con tu sesión para que pueda hablar con el teléfono bloqueado."]); return
        }
        UserDefaults.standard.set([String](), forKey: "voz_pasos"); UserDefaults.standard.set(true, forKey: "voz_abierta"); lineas = []
        inicioLlamada = Date()
        coro.nuevaLlamada(); conLetras = false; finVozPalabras = .distantPast   // la música de espera: una canción por llamada
        intentoConexion += 1   // Guardia (Hub #907): el reloj de «no contestó» de la llamada anterior ya no es de esta
        // Un solo micrófono: el Modo Inicio se calla ya (con la ficha pedida de antemano, la llamada abre el suyo enseguida).
        EscuchaInicio.shared.detener()
        VozID.shared.nuevaLlamada()   // antes de abrir el micrófono: lo que digas mientras conecta ya es de esta llamada
        estado = .conectando; colaVoz = []; vaciarTurnoAbierto(); ultimaVozJuanMic = nil; topeCola = VozNativa.topeColaBase; reenviando = false; saludoDesde = nil; pausada = false; pausaRemotaEn = nil; cerrarTrasRespuesta = false; vozAlConectar = 0; inicioEnviado = false; antesDeFicha = []
        mudo = false; enChat = false; player.volume = LlamadaContinua.volumenVoz; cortesVoz = 0   // cada llamada empieza oyéndose
        modoTexto = SoloTextoReglas.empezar(enSilencio: silencioAlEmpezar); nivelLlamada = NivelLlamadaReglas.Estado()   // con voz (o en silencio, si se pidió así) y con el nivel de nuevo
        if modoTexto != SoloTextoReglas.alEmpezar { emitir(SoloTextoReglas.evento(modoTexto)) }
        ultimaLlamada = (0, nil); motivoCalle = nil; reabiertas = 0; reabierta = nil; motivoFin = nil
        weebo = nil; weeboCambio = 0; adaptacion = nil; flechaT?.cancel(); reglasGif.reiniciar()
        idLlamada = nil; idClaudio = nil; reglasTarjeta.terminar(); publicarTarjeta()
        grabadoDecidido = false; grabadoSono = false; finGrabado = .distantPast; avisoSonando = false; campanas["grabado"]?.stop(); retomarLlamada = nil
        let llamadaGrabado = inicioLlamada   // Saludos grabados (Hub #724): pasada la señal, aunque la ficha todavía no llegue
        DispatchQueue.main.asyncAfter(deadline: .now() + VozNativa.ventanaSaludo) { [weak self] in
            guard let self, self.inicioLlamada == llamadaGrabado else { return }
            self.decidirGrabado()
        }
        fichaLlego = false; conectaSono = false
        DispatchQueue.main.asyncAfter(deadline: .now() + InicioVoz.sigoConectandoTras) { [weak self] in self?.sigoConectando(llamadaGrabado) }
        sonido("alma-inicio", llamada: true)   // el segundo beep: el de la llamada a Alma, suena siempre (también en conferencia): lo que digas se guarda mientras conecta
        infoBloqueo("Te escucho…")
        cortesRed = []; intentoVolver = nil; causaLocal = nil; probandoEleven = false; volvioOtra = false
        if puedeRespaldo && !Senal.shared.hayRed {   // sin internet: ni se pide la ficha
            paso("Sin internet: Alma va con la voz de respaldo"); conectar(agente: "", ficha: VozNativa.fichaRespaldo); return
        }
        if let f = fichaLista, Date().timeIntervalSince(f.t) < 540 {
            fichaLista = nil; paso("Ficha lista de antemano"); conectar(agente: f.j["agent_id"] as? String ?? "", ficha: f.j); return
        }
        paso("Pidiendo tu ficha al Hub" + (UIApplication.shared.applicationState == .active ? "" : " (en segundo plano)"))
        // Guardia 30-nov-2026 (Hub #1069): la ficha tardó 11 s y la app ya estaba en segundo plano al llegar; iOS no dejó abrir
        // el micrófono. Con la app a la vista, se abre ya: lo que digas espera a la ficha (InicioVoz.decidir). Si falla aquí,
        // conectar lo intenta como siempre al llegar la ficha.
        microAntesDeFicha = false
        if InicioVoz.microAntesDeFicha(enSegundoPlano: UIApplication.shared.applicationState == .background, motorAndando: engine.isRunning,
                                       permiso: AVAudioSession.sharedInstance().recordPermission == .granted) {
            do { try abrirMicrofonoLlamada(); microAntesDeFicha = true; paso("Micrófono abierto mientras llega la ficha (la app aún está a la vista)") }
            catch { paso("El micrófono no abrió antes de la ficha (\((error as NSError).code)); lo intento al llegar la ficha") }
        }
        pedirFicha(u, token: token, sesion: sesion, intento: 1)
    }

    /// Pide la ficha de inicio al Hub. Guardia (Hub #976): si el Hub tardó más de 20 s o contestó algo que no es la ficha
    /// (ocupado, p. ej. mientras se publica) y hay internet, se pide una vez más con más paciencia antes de terminar la llamada
    /// (RespaldoReglas.reintentarFicha). Sin internet sigue como siempre: la voz de respaldo, si la llamada la permite.
    private func pedirFicha(_ u: URL, token: String, sesion: String, intento: Int) {
        let llamada = inicioLlamada
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.timeoutInterval = intento == 1 ? RespaldoReglas.esperaFicha : RespaldoReglas.esperaReintentoFicha   // con poca señal no se espera el minuto de iOS
        r.httpBody = try? JSONSerialization.data(withJSONObject: AgenteVoz.pedido(.alma, token: token, sesion: sesion))   // con «claudio»: esta app sabe pasar a Claudio
        let desde = Date()
        URLSession.shared.dataTask(with: r) { [weak self] data, resp, err in
            guard let self else { return }
            let segundos = Int(Date().timeIntervalSince(desde).rounded())
            guard let d = data, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["ok"] as? Bool) == true,
                  let agente = j["agent_id"] as? String else {
                let respuesta = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                let por = err?.localizedDescription ?? (respuesta?["error"] as? String) ?? "sin respuesta del Hub"
                let codigo = err.map { ($0 as NSError).code }
                let deRed = data == nil && codigo.map { RespaldoReglas.esDeRed($0) } == true
                DispatchQueue.main.async {
                    guard self.estado == .conectando, self.inicioLlamada == llamada else { return }   // ya colgó o es otra llamada
                    if RespaldoReglas.reintentarFicha(codigo: codigo, hubRaro: data != nil && respuesta == nil, intento: intento,
                                                      hayRed: Senal.shared.hayRed, hayRespaldo: self.puedeRespaldo) {
                        self.paso("La ficha no llegó en \(segundos) s (\(por)): la pido otra vez al Hub")
                        self.pedirFicha(u, token: token, sesion: sesion, intento: intento + 1); return
                    }
                    if deRed, self.puedeRespaldo {   // la red no alcanzó: Alma sigue con la voz de respaldo
                        self.paso("La ficha no llegó (\(por)): Alma va con la voz de respaldo"); self.conectar(agente: "", ficha: VozNativa.fichaRespaldo); return
                    }
                    self.fallo("No pude pedir tu ficha: \(por)" + (intento > 1 ? " (dos intentos)" : ""), conexion: true)
                }; return
            }
            DispatchQueue.main.async {
                guard self.inicioLlamada == llamada else { return }
                self.paso(InicioVoz.pasoFicha(segundos: segundos, hubMs: (j["tiempos"] as? [String: Any])?["total"] as? Double) + (intento > 1 ? " (segundo intento)" : "") + (j["signed_url"] != nil ? " (URL firmada)" : ""))
                self.conectar(agente: agente, ficha: j)
            }
        }.resume()
    }

    private func conectar(agente: String, ficha: [String: Any]) {
        fichaLlego = true
        guard estado == .conectando else { return }
        retomarLlamada = (ficha["retomar"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        coro.permitido = false   // llegó la conversación nueva: termina la espera (también la del cambio de agente)
        do {
            let s = AVAudioSession.sharedInstance()
            guard s.recordPermission == .granted else { fallo("Falta el permiso del micrófono: Ajustes del iPhone → Alma → Micrófono."); return }
            if !engine.isRunning {
                guard UIApplication.shared.applicationState != .background || desdeCalle else {
                    fallo("Abre Alma una vez para dejar el micrófono listo; después funciona bloqueado."); return
                }
                try abrirMicrofonoLlamada()
            } else if !microAntesDeFicha { AudioLlamada.shared.empezo() }   // abierto antes de la ficha: AudioLlamada ya empezó
            microAntesDeFicha = false
            paso("Micrófono abierto · conectando la voz")
        } catch { directoMaricarmen = false; fallo(AudioCalle.textoFallo(pasoMicrofono, codigo: (error as NSError).code)); return }
        // La rueda de la roca (Hub #1209 T6): directo con Maricarmen, sin Alma ni ElevenLabs.
        if directoMaricarmen {
            directoMaricarmen = false
            pasarAMaricarmen()
            if local == nil { fallo(MaricarmenReglas.noLista) }
            return
        }
        // Voz de respaldo (Hub #657): sin señal, Alma va sin ElevenLabs desde el principio.
        if self.agente == .alma, (ficha["respaldo"] as? Bool) == true {
            if !arrancarRespaldo(frase: RespaldoReglas.fraseAlEmpezar) { fallo("No hay internet y la voz de respaldo no está lista: falta el permiso del dictado (Ajustes del iPhone → Alma → Reconocimiento de voz).", conexion: true) }
            return
        }
        // Respaldo de voz local (RespaldoReglas, 23-nov-2026): si el Hub ya sabe que no hay créditos de ElevenLabs (o este
        // teléfono acaba de fallar por eso), Alma empieza directo con su voz local, en cualquier modo, sin perder segundos.
        if self.agente == .alma {
            let disponible = ficha["elevenlabs_disponible"] as? Bool, probar = (ficha["elevenlabs_probar"] as? Bool) == true
            probandoEleven = probar || falloCreditos != nil
            if RespaldoReglas.motorAlEmpezar(disponible: disponible, probar: probar, falloLocal: falloCreditos, ahora: Date()) == .local {
                let por = (ficha["elevenlabs_motivo"] as? String) ?? "este teléfono falló por créditos hace poco"
                paso("ElevenLabs sin créditos (" + String(por.prefix(90)) + "): Alma empieza con su voz local")
                if !arrancarLocal(.creditos, conectada: false, detalle: "el Hub dice que no hay créditos") {
                    fallo("No hay créditos de ElevenLabs y la voz local no está lista: falta el permiso del dictado (Ajustes del iPhone → Alma → Reconocimiento de voz).", conexion: true)
                }
                return
            }
            if probar { paso("Prueba ligera: intento ElevenLabs una vez (el Hub lo deja cada 6 h sin créditos)") }
            // Voz híbrida (Hub #1012, VozHibridaReglas): oye el iPhone, piensa el Hub y ElevenLabs solo pone la voz de Alma.
            // Apagada de fábrica (VOZ_HIBRIDA_ON en el Hub); cada quien la enciende o apaga en Ajustes → Voces locales.
            let fh = VozHibridaReglas.ficha(ficha), aj = VozHibridaReglas.ajuste(UserDefaults.standard.string(forKey: VozHibridaReglas.claveAjuste))
            if !probar, VozHibridaReglas.usar(fh, ajuste: aj, eleven: disponible) {
                if arrancarHibrida(ficha, aviso: VozHibridaReglas.aviso(fh, ajuste: aj)) { return }
                paso("La voz híbrida no está lista (falta el permiso del dictado): sigue el agente de ElevenLabs")
            }
        }
        // Claudio local (Hub #629): Claudio va sin ElevenLabs (sin créditos de voz). Juan, 19-nov-2026: «Claudio y Maricarmen
        // solo deben trabajar con voz local»: si Claudio local no está listo, ya no se abre su agente de ElevenLabs.
        if self.agente == .claudio {
            if let l = ClaudioLocal(ficha: ficha) {
                local = l
                l.paso = { [weak self] t in self?.paso(t) }
                l.pasosYa = { [weak self] in self?.mandarPasosYa() }
                if let t = AgenteVoz.dichoAlCambiar(dichoEnCambio) { l.turnoPendiente = t }
                dichoEnCambio = []
                l.conVoz = { [weak self] in self.map { SoloTextoReglas.suena($0.modoTexto) } ?? true }   // en solo texto, su texto sale al momento (ClaudioLocalReglas.textoAlMomento)
                l.alEvento = { [weak self, weak l] ev in
                    guard let self, let l, self.local === l else { return }   // uno viejo (ya volvió Alma o colgó) no cuenta
                    self.mensaje(ev)
                }
                inicioEnviado = true; saludoDesde = nil; colaVoz = []
                l.empezar()
                mandarPasosYa()   // Hub #1543: «Claudio local · …» sube al momento, no a los 45 s
                return
            }
            fallo(ClaudioLocal.falta(ficha) ?? "Claudio local no está listo, y Claudio solo habla con voz local."); return
        }
        // Saludos grabados (Hub #724): la ficha trae su versión; si cambió o faltan, se bajan después, sin estorbar la llamada.
        if let v = ficha["saludos_grabados"] as? String { DispatchQueue.main.asyncAfter(deadline: .now() + 30) { SaludosGrabados.shared.actualizar(versionHub: v) } }
        let firmada = (ficha["signed_url"] as? String).flatMap { URL(string: $0) }
        guard let u = firmada ?? URL(string: "wss://api.elevenlabs.io/v1/convai/conversation?agent_id=\(agente)") else { return }
        var pedido = URLRequest(url: u); pedido.setValue("https://hub.spacioam.com", forHTTPHeaderField: "Origin")
        let sesion = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        sesionURL = sesion
        let t = sesion.webSocketTask(with: pedido); ws = t; t.resume()
        // Si en 12 s no contestó, se avisa (y no queda «Conectando…» para siempre). El reloj es de ESTE intento: el de una
        // llamada anterior (o del agente de antes de cambiar) ya no puede cortar la conexión de ahora.
        intentoConexion += 1
        let intento = intentoConexion, quien = self.agente.nombre, llamadaDelReloj = inicioLlamada
        // Respaldo de voz local: con Alma se espera 4 s (RespaldoReglas.esperaLocal) y sigue su voz local en esa llamada.
        let esperaConexion: TimeInterval = self.agente == .alma ? RespaldoReglas.esperaLocal : 12
        DispatchQueue.main.asyncAfter(deadline: .now() + esperaConexion) { [weak self] in
            guard let self, LlamadaContinua.vencio(intentoDelReloj: intento, intentoActual: self.intentoConexion, llamadaDelReloj: llamadaDelReloj, llamadaActual: self.inicioLlamada, conectando: self.estado == .conectando) else { return }
            self.corte(quien + String(format: " no contestó en %.0f s", esperaConexion) + (Senal.shared.hayRed ? "" : ". Revisa tu internet."))
        }
        var dv = ficha["dynamic_variables"] as? [String: Any] ?? [:]
        segundosLargo = (ficha["conferencia_tras"] as? NSNumber).map { max(30, $0.doubleValue) } ?? 240
        nivelEncendido = NivelLlamadaReglas.encendido(ficha)   // Nivel parejo en la llamada: el Hub lo puede apagar
        calleSilencio = (ficha["calle_silencio_s"] as? NSNumber).map { min(30, max(3, $0.doubleValue)) } ?? SuenoCalle.silencioDeFabrica
        calleTope = (ficha["calle_tope_s"] as? NSNumber).map { min(180, max(15, $0.doubleValue)) } ?? SuenoCalle.topeDeFabrica
        confSilencio = LlamadaContinua.segundos((ficha["conferencia_silencio_s"] as? NSNumber)?.doubleValue, fabrica: LlamadaContinua.silencioConferencia, desde: LlamadaContinua.silencioConferenciaMinimo, hasta: 120)
        confTope = LlamadaContinua.segundos((ficha["conferencia_tope_s"] as? NSNumber)?.doubleValue, fabrica: LlamadaContinua.topeConferencia, desde: 20, hasta: 300)
        // Medidores de la llamada (solo vienen con el administrador principal): el nivel de partida y la adaptación.
        weebo = (ficha["weebo_nivel"] as? NSNumber)?.intValue; weeboCambio = 0
        adaptacion = (ficha["adapt_nivel"] as? NSNumber)?.intValue
        adaptTope = (ficha["adapt_tope"] as? NSNumber)?.intValue ?? 60
        weeboModo = (ficha["weebo_modo"] as? String) ?? "auto"
        // Hay un tema por retomar (lo eligió el Hub, el más importante): Alma empieza por él en lugar de solo escuchar.
        let retomar = (ficha["retomar"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        // La despertaron solo con «Alma» (el anillo, o «Alma» en la conferencia o el Modo Inicio, sin pedido): saluda con el
        // saludo variado. Si ya dijeron el pedido junto con «Alma», no saluda: va directo a eso.
        let sinPedido = (textoInicial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let esAlma = self.agente == .alma   // Claudio (Hub #550) no lleva los modos de Alma: su ficha la arma el Hub
        if esAlma && !desdePantalla {
            let empieza: String = retomar == nil ? "Ya sonó la señal y ya saludaste (o Juan ya empezó a hablar): NO saludes otra vez ni hables más. Escucha." : "Empiezas tú con el tema por retomar (ya está en tu primer mensaje); después escucha."
            dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\nMODO ANILLO: Juan te habla desde su anillo, casi siempre con el teléfono bloqueado (solo voz, sin pantalla). " + empieza + " Habla en tramos, con pausas, como quien piensa en voz alta: mientras no haya pedido algo concreto o su idea quede a medias, usa skip_turn y sigue escuchando; junta todo lo que dijo como un solo mensaje. Responde solo cuando ya pidió algo claro o terminó de hablar. Respuestas cortas, claras y cálidas."
        }
        if esAlma, let cf = conferencia {
            // Alma abre (Hub #509 T4): esta vez nadie la nombró; abrió ella para contar un resultado (ALMA ABRE, al final).
            let quien = porAviso != nil ? " Esta vez abriste tú la conversación para contarle un resultado (ALMA ABRE, al final): no saludes ni te presentes." :
                " Alguien te nombró («Alma, …»): responde solo eso, corto y claro, sin saludar ni presentarte." + (sinPedido ? " Solo dijeron «Alma»: ya contestaste con un saludo corto; escucha lo que te piden." : "")
            let reglas = " Si en LO ÚLTIMO QUE SE DIJO hay una línea «[Alma te avisó] …», le acabas de avisar que algo ya quedó listo y Juan te contestó: dale ese resultado en corto (búscalo con tus herramientas si hace falta), sin volver a preguntar si quiere verlo. " + RespuestaAviso.regla + " " + LlamadaContinua.regla
            dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\nMODO CONFERENCIA: Juan está en una reunión y tú la escuchas en silencio." + quien + reglas + " En este modo hay silencios largos y es normal: NUNCA preguntes si siguen ahí ni insistas. LO ÚLTIMO QUE SE DIJO:\n" + cf
        }
        if esAlma && desdeCalle {
            let calle = "\n\nMODO CALLE: Juan va caminando, con el teléfono bloqueado y audífonos; hay ruido y gente alrededor. Responde en una o dos frases cortas. Si lo que oyes no va dirigido a ti, usa skip_turn y no contestes. " + LlamadaContinua.regla
            dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + calle + " Nunca preguntes si sigue ahí: si se queda callado, la app cierra sola y él te vuelve a llamar con «Alma»."
        }
        // Manos de Alma (navegador): qué tiene abierto el navegador de la app (las reglas están en el Hub, voz.js).
        let manos = ManosAlma.shared.ficha
        if esAlma && !manos.isEmpty { dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\n" + manos }
        // Guía de camino (GuiaCamino.swift): si va una guía, Alma lo sabe (y puede pararla).
        let guia = GuiaCamino.shared.ficha
        if esAlma && !guia.isEmpty { dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\n" + guia }
        // El anillo (AnilloAlma.swift): «ANILLO DE JUAN …» solo si hay uno guardado; así Alma sabe que puede usar sus herramientas.
        if esAlma, let fa = AnilloAlma.shared.ficha { dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\n" + fa }
        // Alma abre (Hub #509 T4): qué pedido es y qué falta, para seguir la conversación si Juan contesta.
        if esAlma, let pa = porAviso { dv["quien_llama"] = AlmaAbre.ficha((dv["quien_llama"] as? String) ?? "", pa.datos) }
        // Reapertura (LlamadaContinua.swift): tras un corte, o con Alma porque Claudio no conectó. Lo último que se dijo va en
        // la ficha y Alma abre con una frase que dice qué pasó.
        let reab = reabierta; reabierta = nil
        if esAlma, let r = reab { dv["quien_llama"] = LlamadaContinua.ficha((dv["quien_llama"] as? String) ?? "", frase: r.frase, charla: r.charla, porClaudio: r.porClaudio, juanHablaba: r.juanHablaba) }
        if esAlma, let pt = pantalla {
            dv["quien_llama"] = ((dv["quien_llama"] as? String) ?? "") + "\n\n" + PantallaVista.ficha(pt)   // sin lectura no ve nada (#908)
        }
        // Saludo variado (#410): sin tema por retomar, Alma abre con una frase natural y completa que cambia cada vez (antes
        // «Dime, Juan», que sonaba cortado). Tres toques en el navegador (pantalla): «Hola, déjame mirarlo».
        // Sin pisar a Juan: el primer mensaje se decide pasada la señal (ventanaSaludo); si para entonces Juan ya está
        // hablando, va vacío y Alma solo escucha (ElevenLabs espera a que hable). Si ya dijeron el pedido con «Alma», tampoco.
        let tema = (ficha["saludo_tema"] as? Bool) == true
        let enPantalla = pantalla != nil, enConferencia = conferencia != nil || alOir
        let fm = ficha["first_message"] as? String ?? "", idioma = ficha["language"] as? String ?? ""
        let deRoca = desdePantalla, llamada = inicioLlamada, dvListas = dv, abre = porAviso?.datos
        let cambio: AgenteVoz? = self.agente == .claudio || volviendo ? self.agente : nil   // Hablar con Claudio: el saludo de quien entra
        let cierreVuelta = ficha["vuelta"] as? String ?? "", cuelgaVuelta = (ficha["cerrar_tras_vuelta"] as? Bool) == true   // Alma vuelve de Claudio y cierra
        let espera = max(0, VozNativa.ventanaSaludo - Date().timeIntervalSince(inicioLlamada))
        escuchar()
        DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
            guard let self, self.inicioLlamada == llamada, self.estado == .conectando || self.estado == .hablando, !self.inicioEnviado, self.ws != nil else { return }
            if self.estado == .conectando { self.decidirGrabado() }   // si el reloj de hablar() todavía no lo hizo
            let primero: String
            if let r = reab, self.agente == .alma {   // con lo dicho al conectar guardado (3-dic-2026), sin frase: Alma lo escucha
                primero = RespaldoReglas.fraseConDicho(r.frase, dicho: RespaldoReglas.hayDicho(self.colaVoz.compactMap { Data(base64Encoded: $0) })); self.volviendo = false
            }
            else if let cambio {
                primero = AgenteVoz.primerMensaje(cambio, ficha: fm, cierre: cierreVuelta); self.volviendo = false
                if cambio == .alma, cuelgaVuelta, !cierreVuelta.isEmpty { self.cerrarTrasVuelta() }   // Alma cerró: cuelga si Juan no sigue
            }
            else if let abre {   // Alma abre (Hub #509 T4): habla primero con la frase del aviso; Juan no la llamó, el ruido no la calla
                primero = AlmaAbre.primerMensaje(abre, deSiempre: "")
            }
            else if self.vozAlConectar >= 0.25 {   // Juan ya habla: primer mensaje vacío, Alma lo escucha
                self.paso(String(format: "Ya hablabas al conectar (%.1f s): Alma no saluda y te escucha", self.vozAlConectar))
                primero = ""
            }
            else if enPantalla { primero = VozNativa.saludoPantalla }
            else if self.yaSaludo { primero = SaludosGrabadosReglas.primerMensaje(retomar: retomar); self.paso("Ya saludó el saludo grabado: ElevenLabs no saluda otra vez") }
            else if enConferencia { primero = sinPedido ? VozNativa.saludoVariado(ficha) : "" }
            else if deRoca { primero = retomar ?? (tema && !fm.isEmpty ? fm : VozNativa.saludoVariado(ficha)) }   // un tema por retomar o la llamada reciente siguen primero
            else { primero = retomar ?? VozNativa.saludoVariado(ficha) }
            var agent: [String: Any] = ["first_message": primero]
            if !idioma.isEmpty { agent["language"] = idioma }
            /* Coro de espera (CoroTrabajo.swift): la conversación nueva empieza sin herramientas en curso (también corta la
               espera del cambio de agente) y suena con cualquier agente de ElevenLabs; con la voz local, no. */
            self.coro.corta(); self.coro.permitido = MinimizadaReglas.coroPermitido(self.local == nil && SoloTextoReglas.suena(self.modoTexto), minimizada: self.minimizada)
            self.mandar(["type": "conversation_initiation_client_data", "dynamic_variables": dvListas, "conversation_config_override": ["agent": agent]])
            self.inicioEnviado = true
            // Alma saluda: lo que el micrófono guardó mientras conectaba (el «Alma», la señal, la reunión) no va; si no, ElevenLabs
            // lo toma como que Juan la interrumpe y el saludo no se oye (solo sale el subtítulo).
            if LlamadaContinua.protegeSaludo(primero: primero) { self.saludoDesde = Date(); self.colaVoz = []; self.paso("Alma saluda: el micrófono espera a que termine") }
            // Lo que esperaba a la ficha (lo que dijo con «Alma» en la conferencia, la captura): sale ahora, detrás de ella.
            let pendiente = self.antesDeFicha; self.antesDeFicha = []; pendiente.forEach { self.mandar($0) }
            // Si ElevenLabs ya contestó (no debería antes de la ficha), lo dicho mientras tanto se manda ahora, detrás de la ficha.
            if self.estado == .hablando { self.mandarCola() }
        }
    }

    /// El micrófono de la llamada, con la música que baja o se pausa según el modo y un segundo intento (guardia Hub #907).
    private func abrirMicrofonoLlamada() throws {
        // Desde el Modo calle (o la conferencia, con su interruptor) la música de las otras apps baja, no se pausa (AudioCalle).
        let donde: AudioCalle.Donde = desdeCalle ? .calle : conferencia != nil ? .conferencia : .nada
        let baja = AudioCalle.baja(donde, calle: AudioCalle.bajaCalleAhora, conferencia: AudioCalle.bajaConferenciaAhora)
        let o = AudioCalle.opciones(.llamada, donde: donde, baja: baja,
                                    anillo: AudioCalle.llamadaConAnillo(anilloListo: anilloListo, otraSuena: VozNativa.otraAppSuena)).map(AudioCalle.ios) ?? VozNativa.opciones
        VigiaMusica.tomo("al abrir la llamada")
        paso("Abriendo el micrófono" + (o.contains(.duckOthers) ? " (la música baja, no se pausa)" : ""))
        // SesionAudio: con música sonando, si Juan no eligió que la llamada la pause, la baja aunque se pida la del anillo.
        do { try abrirMicrofono(o, conRutaElegida: true, eligioPausar: !baja) }
        catch {
            // Guardia (Hub #907): con música sonando, bajarla (duckOthers) a veces no deja abrir el micrófono (-1 sin
            // formato de entrada, -66680 dispositivo inválido). Una sola vez más: mezclando y con la ruta de fábrica.
            guard let otra = AudioCalle.reintento(AudioCalle.desde(ios: o)).map(AudioCalle.ios) else { throw error }
            paso(AudioCalle.textoReintento(pasoMicrofono, codigo: (error as NSError).code))
            rutaDeFabrica()
            try abrirMicrofono(otra, conRutaElegida: false)
            paso("Micrófono abierto al segundo intento: la música sigue a su volumen y el audio va por la ruta de fábrica")
        }
    }

    /// Guardia 30-nov-2026 (Hub #1069, InicioVoz.microAntesDeFicha): el micrófono se abrió antes de pedir la ficha, con la app a la vista.
    private var microAntesDeFicha = false

    /// La llamada de iOS que se está haciendo al abrir el micrófono de la llamada (para decir cuál falló).
    private var pasoMicrofono = AudioCalle.PasoMicrofono.categoria

    /// Las tres llamadas para abrir el micrófono de la llamada, anotando cuál va. `conRutaElegida`: el micrófono y la salida
    /// que eligió Juan (AudioLlamada); en el segundo intento de la guardia no se piden: queda la ruta de fábrica de iOS.
    private func abrirMicrofono(_ o: AVAudioSession.CategoryOptions, conRutaElegida: Bool, eligioPausar: Bool = false) throws {
        pasoMicrofono = .categoria
        opcionesLlamada = try SesionAudio.poner(.llamada, opciones: o, eligioPausar: eligioPausar)   // minimizada vuelve a estas
        bajandoOtras = nil
        pasoMicrofono = .activar
        try SesionAudio.activar(.llamada)
        if conRutaElegida { AudioLlamada.shared.empezo() }   // el micrófono y la salida que eligió Juan (con Modo compañero, el del teléfono)
        pasoMicrofono = .motor
        try prepararMotor()
    }

    /// Antes del segundo intento: se suelta lo que pidió AudioLlamada (micrófono, bocina, bocina de Google), el motor y el audio,
    /// para que iOS vuelva a elegir una entrada que sí existe.
    private func rutaDeFabrica() {
        let s = AVAudioSession.sharedInstance()
        AudioLlamada.shared.termino()
        try? s.setPreferredInput(nil)
        try? s.overrideOutputAudioPort(.none)
        engine.inputNode.removeTap(onBus: 0); if engine.isRunning { engine.stop() }; engine.reset()
        SesionAudio.soltar(.llamada)   // avisando a las otras apps (antes se soltaba sin avisar y Spotify no sabía que podía seguir)
    }

    /// Abre el micrófono. Primero con cancelación de eco; si iOS la rechaza (error «what»), sin ella: así Alma igual escucha.
    private func prepararMotor() throws {
        if !motorListo {
            engine.attach(player); engine.attach(coro.nodo); motorListo = true
            // Alma habla de verdad (no solo el tecleo, que también llega como su voz): suena y dijo algo hace poco.
            // Música de espera (Juan, 4-dic-2026): entra cuando terminó de sonar lo último que Alma dijo con palabras.
            // Sin letras en los trozos, como antes: suena y dijo algo hace poco.
            coro.finVoz = { [weak self] in
                guard let self else { return .distantPast }
                if self.local != nil { return self.finVozAlma }   // voz local: mientras trabaja no teclea, así que lo que suena son palabras
                if self.conLetras { return self.finVozPalabras }
                return self.almaHabla && Date().timeIntervalSince(self.textoAlmaCoro) < 8 ? Date().addingTimeInterval(0.3) : .distantPast
            }
            coro.tecleo = { [weak self] v in self?.player.volume = v }
            coro.normal = LlamadaContinua.volumenVoz
            coro.juanHabla = { [weak self] in Date().timeIntervalSince(self?.vozJuanCoro ?? .distantPast) < 0.35 }
        }
        let huboEco = !sinEco
        if !sinEco {
            do { try armarMotor(eco: true); return }
            catch {
                // El micrófono está cambiando de ruta: no es culpa del eco; se reintenta en un momento con el eco puesto.
                if (error as NSError).code == -3 { engine.inputNode.removeTap(onBus: 0); if engine.isRunning { engine.stop() }; throw error }
                paso("La cancelación de eco falló (\((error as NSError).code)); abro el micrófono sin ella")
                engine.inputNode.removeTap(onBus: 0); engine.stop(); engine.reset()
                sinEco = true
            }
        }
        do { try armarMotor(eco: false) }
        catch {
            // Tampoco sin el eco: el problema era el micrófono, no el eco. Que la próxima vez lo vuelva a intentar con él
            // (antes un -1 sin micrófono dejaba la cancelación de eco apagada hasta cerrar la app) (Hub #907).
            if huboEco { sinEco = false }
            throw error
        }
    }

    private func armarMotor(eco: Bool) throws {
        if engine.inputNode.isVoiceProcessingEnabled != eco { try engine.inputNode.setVoiceProcessingEnabled(eco) }
        // La cancelación de eco baja el volumen de las otras apps; se deja en lo mínimo (iOS 17+, el mínimo de la app).
        if eco { engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min) }
        // Con la sesión de audio suelta la salida queda en 0 Hz y conectar a ella cierra la app (una excepción que Swift no
        // atrapa): mejor un error normal, que ya sabe manejar quien llama (guardia 21-nov-2026).
        let fOut = engine.outputNode.outputFormat(forBus: 0)
        guard fOut.sampleRate > 0, fOut.channelCount > 0 else {
            throw NSError(domain: "Alma", code: -2, userInfo: [NSLocalizedDescriptionKey: "la salida de audio no está disponible"])
        }
        engine.connect(player, to: engine.mainMixerNode, format: formatoSalida)
        if let fc = coro.formato { engine.connect(coro.nodo, to: engine.mainMixerNode, format: fc) }
        let fIn = engine.inputNode.outputFormat(forBus: 0)
        // Tras un cambio de ruta (el Bluetooth del carro a manos libres) la escucha con un formato que no es el del micrófono
        // de ahora cerraba la app (guardia 23-nov-2026): se compara con el del micrófono y, si no coincide, un error normal.
        guard AnilloVuelve.escuchaSegura(frecuencia: fIn.sampleRate, canales: fIn.channelCount, frecuenciaMicrofono: engine.inputNode.inputFormat(forBus: 0).sampleRate) else {
            throw NSError(domain: "Alma", code: -3, userInfo: [NSLocalizedDescriptionKey: "el micrófono está cambiando de ruta"])
        }
        guard fIn.sampleRate > 0, fIn.channelCount > 0, let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: fIn.sampleRate, channels: 1, interleaved: false) else {
            throw NSError(domain: "Alma", code: -1, userInfo: [NSLocalizedDescriptionKey: "el micrófono no está disponible"])
        }
        formatoMono = mono
        convertidor = AVAudioConverter(from: mono, to: formatoEntrada)
        // La limpieza de tu voz (LimpiezaVoz.swift): una nueva cada vez que se abre el micrófono, para aprender el ruido de
        // donde estás ahora. Vive dentro de la escucha (solo la toca el hilo del audio).
        let limpieza = LimpiezaVoz(frecuencia: fIn.sampleRate)
        paso("Limpieza de voz encendida: graves fuera, ruido de fondo abajo y volumen automático")
        // Si iOS cambia la ruta justo ahora (WhatsApp toma el audio), un -3: quien llama lo intenta otra vez en un momento.
        guard TapSeguro.instalar(en: engine.inputNode, buffer: 2048, formato: fIn, bloque: { [weak self] buf, _ in self?.microfono(buf, limpieza: limpieza) }) else {
            paso("El micrófono está cambiando de ruta: " + TapSeguro.motivo)
            throw NSError(domain: "Alma", code: -3, userInfo: [NSLocalizedDescriptionKey: "el micrófono está cambiando de ruta"])
        }
        if !engine.isRunning { engine.prepare(); try engine.start() }
        player.play()
    }

    private func microfono(_ buf: AVAudioPCMBuffer, limpieza: LimpiezaVoz) {
        if estado == .lista { darAOyente(buf); return }   // sin llamada: lo oye el Modo Inicio o el modo conferencia
        /* En pausa no se manda tu voz; pero si le hablas (más fuerte que el eco y por casi un segundo), Alma vuelve a escuchar
           sola: una pausa que no pediste (un toque de más) ya no la deja muda. Con el manos libres del carro el umbral baja
           con el ruido aprendido (que en pausa también se aprende), y tu voz cuenta como sonido para que la vigía no cierre
           por silencio (Hub #1178, parte 5; EcoManosLibres.umbralPausa). */
        if pausada, estado == .hablando, let s = buf.floatChannelData {
            var e: Float = 0; for i in 0..<Int(buf.frameLength) { e += s[0][i] * s[0][i] }
            let rms = sqrt(e / Float(max(1, buf.frameLength))), dur = Double(buf.frameLength) / buf.format.sampleRate
            let ml = manosLibres
            let callaAlma = Date() >= finVozAlma.addingTimeInterval(0.35 + EcoManosLibres.colitaEco(manosLibres: ml))
            if callaAlma { pisoCarro = EcoManosLibres.piso(pisoCarro, rms: rms, dt: dur) }
            let umbral = EcoManosLibres.umbralPausa(manosLibres: ml, piso: pisoCarro)
            vozEnPausa = rms > umbral && callaAlma ? vozEnPausa + dur : max(0, vozEnPausa - dur)
            if rms > EcoManosLibres.umbralVoz(manosLibres: ml, piso: pisoCarro) && callaAlma {
                DispatchQueue.main.async { self.ultimaActividad = Date(); self.sonidoCalle = Date() }
            }
            if vozEnPausa > 0.8 {
                vozEnPausa = 0
                DispatchQueue.main.async { if self.pausada && self.estado == .hablando { self.paso("Hablaste en pausa: Alma vuelve a escuchar"); self.reanudar() } }
            }
            return
        }
        guard estado == .hablando || estado == .conectando, SoloTextoReglas.mandaMicrofono(modoTexto, mudo: mudo, pausada: pausada), let conv = convertidor, let mf = formatoMono, let src = buf.floatChannelData,
              let mono = AVAudioPCMBuffer(pcmFormat: mf, frameCapacity: buf.frameLength), let dst = mono.floatChannelData else { return }
        mono.frameLength = buf.frameLength
        dst[0].update(from: src[0], count: Int(buf.frameLength))   // primer canal
        var e: Float = 0; for i in 0..<Int(buf.frameLength) { e += src[0][i] * src[0][i] }
        let rmsTu = sqrt(e / Float(max(1, buf.frameLength)))
        /* Que Alma no se escuche a sí misma: mientras suena su voz, el parlante entra al micrófono y ella lo toma como si
           Juan la interrumpiera (se corta a media frase y repite «te iba diciendo…»). Mientras suena, solo pasa lo que
           suena más fuerte que su eco (Juan hablándole de verdad); lo demás se manda como silencio. Sin cancelación de
           eco el eco es más fuerte, así que el umbral sube. */
        // En una bocina de Google (BocinasGoogle.swift) la voz llega unos segundos tarde y la cancelación de eco no la ve.
        let enBocina = BocinasGoogle.shared.sonando
        let suenaAlma = Date() < finVozAlma.addingTimeInterval(0.35 + max(BocinasGoogleReglas.colitaEco(enBocina: enBocina), EcoManosLibres.colitaEco(manosLibres: manosLibres)))
        // El saludo se oye entero: mientras suena (o todavía no llega), lo del micrófono va como silencio.
        let saludando = (saludoDesde.map { LlamadaContinua.saludoSigue(desde: $0, ahora: Date(), sono: sono, finVoz: finVozAlma) } ?? false) || Date() < finGrabado   // también el saludo grabado (Hub #724)
        /* La señal de la llamada (alma-inicio, ~1 s fuerte) suena por el parlante mientras conecta: si llegaba a ElevenLabs
           como voz, lo tomaba como que Juan interrumpía y cortaba el saludo («Dime, Ju…»). Solo pasa lo que suena más fuerte. */
        let desdeToque = Date().timeIntervalSince(inicioLlamada), suenaSenal = desdeToque >= 0 && desdeToque < VozNativa.finSenal
        /* Tu voz, limpia (Juan, 17-nov-2026): sin graves, con el ruido de fondo abajo y a volumen parejo aunque hables bajito.
           Las decisiones de arriba y de abajo usan el nivel crudo del micrófono (rmsTu), como antes. Mientras suena Alma o la
           señal no aprende (su eco no es tu voz ni tu ruido). */
        // El coro de «Alma está trabajando» cuenta como el eco de su voz: no se aprende como ruido y solo pasa lo que suena más fuerte.
        let suenaCoro = coro.audible
        let aprende = !suenaAlma && !suenaSenal && !saludando && !suenaCoro
        limpieza.limpiar(dst[0], cuenta: Int(buf.frameLength), aprender: aprende)
        // Manos libres (EcoManosLibres): umbral más alto, sobre el ruido del carro, y la voz tiene que seguir fuerte 0,25 s.
        let dtBuf = Double(buf.frameLength) / buf.format.sampleRate, ml = manosLibres
        if aprende { pisoCarro = EcoManosLibres.piso(pisoCarro, rms: rmsTu, dt: dtBuf) }
        let umbralEco = EcoManosLibres.umbral(sinEco: sinEco, enBocina: enBocina, manosLibres: ml, piso: pisoCarro)
        let umbralVoz = EcoManosLibres.umbralVoz(manosLibres: ml, piso: pisoCarro)   // desde cuándo el micrófono es alguien hablando
        /* Minimizada (Juan, 10-dic-2026; MinimizadaReglas): la causa de los cortes. El cancelador de eco solo quita la voz
           de Alma, no la del video: el video pasaba el umbral de siempre y ElevenLabs lo tomaba como Juan interrumpiendo
           («interruption»: la app callaba a Alma a media frase). Mientras Alma suena o está por sonar, solo pasa una voz muy
           fuerte y seguida (medio segundo); lo demás va como silencio. Con Alma callada pasa todo, como siempre. */
        let almaVaMin = minimizada && MinimizadaReglas.almaVa(ahora: Date(), finVozAlma: finVozAlma, textoAlma: textoAlmaCoro, aviso: avisoEnLlamadaEn)
        let decide = almaVaMin ? MinimizadaReglas.pasa(rms: rmsTu, almaVa: true, seguido: fuerteSeguido, dt: dtBuf)
                               : EcoManosLibres.pasa(fuerte: rmsTu >= umbralEco, suena: suenaAlma || suenaCoro, manosLibres: ml, seguido: fuerteSeguido, dt: dtBuf)
        fuerteSeguido = decide.seguido
        let comoSilencio = saludando || !decide.pasa || (suenaSenal && rmsTu < (sinEco ? 0.15 : 0.08))
        if comoSilencio { for i in 0..<Int(buf.frameLength) { dst[0][i] = 0 } }
        let cap = AVAudioFrameCount(Double(buf.frameLength) * 16000 / buf.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: formatoEntrada, frameCapacity: cap) else { return }
        var dado = false
        conv.convert(to: out, error: nil) { _, st in
            if dado { st.pointee = .noDataNow; return nil }
            dado = true; st.pointee = .haveData; return mono
        }
        guard out.frameLength > 0, let p = out.int16ChannelData else { return }
        // Voice ID (VozID.swift, Hub #2011): se juzga tu voz con Alma callada; lo dicho encima de ella, de la señal o del coro
        // se oye cortado. La cola del eco no cuenta como «encima»: contestar enseguida es normal.
        // Decisión 151 del Hub (docs/decisiones/151-voice-id-solo-para-lo-que-actua.md).
        let sobreAlma = suenaCoro || suenaSenal || Date() < finVozAlma.addingTimeInterval(enBocina ? BocinasGoogleReglas.retraso : 0)
        VozID.shared.oir(p[0], Int(out.frameLength), comoSilencio ? .nada : sobreAlma ? .encima : suenaAlma ? .cola : .limpia)
        let datos = Data(bytes: p[0], count: Int(out.frameLength) * 2)
        let seg = Double(out.frameLength) / 16000
        let vozJuan = rmsTu > umbralVoz && !suenaAlma
        DispatchQueue.main.async {
            if self.estado == .conectando || !self.inicioEnviado {   // sin la ficha mandada, nada de audio al socket: se guarda
                if self.colaVoz.count < self.topeCola { self.colaVoz.append(datos.base64EncodedString()) }
                // ¿Juan ya habla? (para no saludarlo encima). Durante la señal solo cuenta una voz claramente más fuerte.
                if self.estado == .conectando && !saludando && rmsTu > (suenaSenal ? 0.15 : 0.04) { self.vozAlConectar += seg }
                return
            }
            let b64 = datos.base64EncodedString()
            if self.reenviando {   // la voz de Juan de antes del corte sigue saliendo en tandas: esto va detrás, en orden
                if self.colaVoz.count < self.topeCola { self.colaVoz.append(b64) }
            } else {
                self.vozEnviada += seg; self.ultimaVoz = Date(); self.ultimoEnvioAudio = Date(); self.mandar(["user_audio_chunk": b64])
                if !comoSilencio { self.guardarTurno(b64, seg: seg, voz: vozJuan) }   // Hub #1526, parte 4
            }
            if vozJuan { self.ultimaVozJuanMic = Date() }
            if comoSilencio { self.micCallado += seg } else { self.micAbierto += seg }; self.micPico = max(self.micPico, rmsTu)
            if !self.almaHabla { self.nivel = min(1, CGFloat(rmsTu) * 9) }
            // Juan hablando (también bajito, con el micrófono de unos audífonos): cuenta como voz para no cortarlo a media frase.
            // Con el manos libres del carro la voz llega más baja: el umbral baja con el ruido aprendido (EcoManosLibres.umbralVoz).
            if rmsTu > umbralVoz && !suenaAlma { self.ultimaActividad = Date(); self.sonidoCalle = Date() }   // Juan hablando también cuenta (no es pausa larga)
            if rmsTu > (suenaCoro ? 0.045 : 0.03) && !suenaAlma { self.vozJuanCoro = Date() }   // el coro baja 6 dB mientras Juan habla
        }
    }

    /// Cada socket escucha lo suyo. El socket de antes de cambiar de agente (Hablar con Claudio) se cierra a propósito y su
    /// escucha termina con «El socket no está conectado»: ese error no es de la conversación nueva y no la corta (16-nov-2026:
    /// así se caía el paso a Claudio justo al conectar). Lo mismo con los mensajes que lleguen tarde del socket viejo.
    private func escuchar() {
        guard let tarea = ws else { return }
        tarea.receive { [weak self] r in
            guard let self else { return }
            guard AgenteVoz.esSocketActual(tarea, self.ws) else { return }
            switch r {
            case .success(let m):
                var texto: String?
                if case .string(let s) = m { texto = s } else if case .data(let d) = m { texto = String(data: d, encoding: .utf8) }
                if let t = texto, let d = t.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                    DispatchQueue.main.async { if AgenteVoz.esSocketActual(tarea, self.ws) { self.ultimoDeEleven = Date(); self.mensaje(j) } }
                }
                self.escuchar()
            case .failure(let e):
                DispatchQueue.main.async {
                    guard AgenteVoz.esSocketActual(tarea, self.ws) else { return }   // el socket viejo: no es la llamada de ahora
                    // Guardia 18-nov-2026: el corte anormal (1006) llega por aquí: el código del error y si Juan esperaba.
                    let ne = e as NSError
                    self.paso("Socket caído: \(ne.domain) \(ne.code)" + (tarea.closeCode.rawValue != 0 ? " · cierre \(tarea.closeCode.rawValue)" : "") + self.cierreNota())
                    // Guardia 20-nov-2026: si el socket ya trae su código de cierre (Alma colgó con end_call), es un cierre,
                    // no un corte: sigue la regla del cierre y no se reabre la conversación.
                    if LlamadaContinua.cierreVistoAlEscuchar(codigo: tarea.closeCode.rawValue) {
                        self.cerrado(tarea, code: tarea.closeCode, reason: tarea.closeReason); return
                    }
                    // El saludo del socket contestó 402 o 429 (sin créditos o cuota): Respaldo de voz local.
                    let http = (tarea.response as? HTTPURLResponse)?.statusCode ?? 0
                    if http == 402 || http == 429 { self.corte("ElevenLabs contestó \(http) al conectar", sinCreditos: true); return }
                    self.corte("La voz se cortó: \(e.localizedDescription)")
                }
            }
        }
    }

    private func mensaje(_ j: [String: Any]) {
        switch j["type"] as? String ?? "" {
        case "conversation_initiation_metadata":
            let ev = j["conversation_initiation_metadata_event"] as? [String: Any] ?? [:]
            if let f = ev["agent_output_audio_format"] as? String, f.hasPrefix("pcm_"), let hz = Double(f.dropFirst(4)), hz != formatoSalida.sampleRate,
               let nuevo = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: hz, channels: 1, interleaved: false) {
                // Guardia 16-dic-2026 (Hub #1526 parte 4): reconectar con la salida en 0 Hz, o un connect que falla, es una
                // excepción ObjC que cierra la app. Se intenta solo con la salida viva y atrapando la excepción; formatoSalida
                // cambia SOLO si conectó, así el reproductor y los trozos de voz siempre coinciden (scheduleBuffer con otro
                // formato también cierra la app). Si no se pudo, la voz suena a otra velocidad, pero la llamada sigue.
                let fOut = engine.outputNode.outputFormat(forBus: 0)
                var m: NSString?
                if AudioLlamadaReglas.cambiarFormatoSalida(salidaHz: fOut.sampleRate, canales: fOut.channelCount),
                   AlmaIntentar({ self.player.stop(); self.engine.disconnectNodeOutput(self.player); self.engine.connect(self.player, to: self.engine.mainMixerNode, format: nuevo) }, &m) {
                    formatoSalida = nuevo
                } else {
                    paso("No pude cambiar la voz a \(Int(hz)) Hz (" + ((m as String?) ?? "la salida está en 0 Hz") + "): sigue a \(Int(formatoSalida.sampleRate)) Hz")
                    _ = AlmaIntentar({ self.engine.connect(self.player, to: self.engine.mainMixerNode, format: self.formatoSalida) }, &m)
                }
                if engine.isRunning { player.play() }
            }
            estado = .hablando; conectadaDesde = Date(); vozEnPausa = 0
            mandarPasosEnLlamada(forzar: true)   // el inicio de la llamada ya queda en el Hub (Hub #1526 parte 4)
            asegurarSalida("Al conectar")
            vigilar()
            if minimizada { mandar(["type": "contextual_update", "text": MinimizadaReglas.notaEntra]) }   // se reabrió minimizada: Alma lo sabe otra vez
            aConferencia = false; relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; ultimaActividad = Date(); herramienta = false
            despedidaDesde = nil; ultimaDespedida = nil; endCallVisto = false   // conversación nueva: la despedida vuelve a ser la primera
            if tiemposCierre != nil { vigilarCalle() }   // Modo calle, conferencia (conversación continua) o la que abrió un aviso
            if conferencia == nil && !desdeCalle && agente == .alma && !enRespaldo {   // en el Modo calle manda el sueño (más corto); pasar a conferencia apagaría el Modo calle
                relojLargo = Timer.scheduledTimer(withTimeInterval: segundosLargo, repeats: true) { [weak self] t in
                    guard let self, self.estado == .hablando else { t.invalidate(); return }
                    if self.juanOcupado { return }   // pausa de privacidad o lección de Macro: el reloj espera (vuelve a mirar en otra vuelta)
                    t.invalidate()
                    self.aConferencia = true; self.paso("Llamada larga: en la próxima pausa larga pasa al modo conferencia")
                    let d = self.despedida()
                    // La llamada sigue igual. Solo la próxima pausa larga cambia: en vez de preguntar si sigue ahí, Alma se despide y cuelga.
                    self.mandar(["type": "contextual_update", "text": "LLAMADA LARGA: sigue la conversación con normalidad y no la cortes tú. Pero desde ahora, NUNCA preguntes si Juan sigue ahí. En la próxima pausa larga (cuando antes preguntarías si sigue ahí), di solo esta frase: «\(d)» y cuelga con end_call; la app queda escuchando en modo conferencia."])
                    // Respaldo: si tras la pausa nadie dijo nada en 16 s (7 s de espera + la despedida), la app cuelga y pasa a conferencia.
                    self.vigiaLargo = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                        guard let self, self.estado == .hablando, !self.pausada, !self.herramienta, self.modoTexto != .soloTexto else { return }   // en solo texto Juan escribe: no se cuelga (en silencio le habla: sí)
                        if self.juanOcupado { self.ultimaActividad = Date(); return }   // Juan escribe su contraseña o enseña la Macro: ese silencio no cuenta
                        if Date().timeIntervalSince(max(self.ultimaActividad, self.finVozAlma)) > 16 { self.paso("Pausa larga sin respuesta: pasa al modo conferencia"); self.motivoFin = "llamada larga con una pausa de 16 s: queda escuchando en modo conferencia"; self.terminar() }
                    }
                }
            }
            vigiaRespuesta = LlamadaContinua.VigiaRespuesta(); respuestaDeAviso = false   // conversación nueva: sin turnos pendientes
            // Respaldo de voz local: ElevenLabs sí conectó (la prueba ligera o tras volver): el Hub lo sabe y Alma deja la local.
            if agente == .alma, local == nil {
                if probandoEleven { probandoEleven = false; falloCreditos = nil; reportarLocal("eleven_ok", nil, detalle: "ElevenLabs conectó") }
                if let c = causaLocal { causaLocal = nil; reportarLocal("sale", c, detalle: "volvió ElevenLabs") }
            }
            paso("Alma conectada · te escucha" + (colaVoz.isEmpty ? "" : String(format: " (%.1f s dichos mientras conectaba)", Double(colaVoz.count) * 0.128)))
            if inicioEnviado { mandarCola() }   // si no, se mandan tras la ficha
            // Hub #679: «Alma, pásame con Maricarmen» dicho al Modo calle o al inicio con escucha llega aquí como el primer
            // mensaje (no como lo que oyó ElevenLabs): se pasa con ella ya, sin mandárselo a Alma.
            if let t = textoInicial, local?.modo != .maricarmen, puedeMaricarmen, !cambiando, MaricarmenReglas.pideIr(t) { textoInicial = nil; pasarAMaricarmen(); return }
            if let t = textoInicial, !t.isEmpty { turnoPersona.dijoPersona(t, ahora: Date()); mandar(["type": "user_message", "text": t]) }; textoInicial = nil
            if let v = vistaPendiente { vistaPendiente = nil; mandar(["type": "contextual_update", "text": v]) }   // la captura llegó mientras conectaba
            infoBloqueo("Te escucho · dos toques para pausar")
            if modoTexto != .conVoz { mandar(["type": "contextual_update", "text": SoloTextoReglas.aviso(modoTexto)]) }   // en solo texto o en silencio (empezó así o se reabrió): Alma lo sabe
            emitirPersonalidad()   // los chips de la llamada (si es el principal)
            if agente == .alma, !enRespaldo, let id = ev["conversation_id"] as? String { vincular(id) }   // Claudio: el Hub lo reconoce por su firma; la voz de respaldo ya va por el Chat con Alma
            if agente == .claudio, let id = ev["conversation_id"] as? String { idClaudio = id; pedirPanelClaudio(intento: 0) }   // Panel de Claudio: la lista al entrar
        case "audio":
            if callarEnCambio { break }   // Hub #1543: Juan habló durante el cambio a Claudio; Alma no empieza otra frase
            let ev = j["audio_event"] as? [String: Any] ?? [:]
            let eid = (ev["event_id"] as? NSNumber)?.intValue
            if filtro.callado(eid) { break }   // una respuesta callada (comando, repetida, «¿sigues ahí?») no suena, llegue cuando llegue
            // Gestos con la mano: mientras Juan sostiene el pellizco de «hablo yo», Alma no suena; al soltar se le pide que responda.
            if habloYoDesde != nil, local == nil {   // la voz local ya se calla sola cuando le hablas encima
                if let e = eid { callarRespuesta(e) }
                if !habloYoCallo { habloYoCallo = true; paso("Gesto: Alma iba a responder mientras pellizcas; espera a que sueltes") }
                break
            }
            if sinVozPregunta { break }   // la pregunta de «¿sigues ahí?» no suena
            ultimaActividad = Date()
            if let b = ev["audio_base_64"] as? String, var d = Data(base64Encoded: b) {
                // Con el texto por letra de este trozo, se quita solo lo que no va (FiltroVoz): un comando, una frase repetida.
                let letras = FiltroVoz.letras(ev["alignment"])
                var quitados: [Range<Int>] = []
                if !letras.isEmpty {
                    let texto = letras.map { $0.c }.joined()
                    // Guardia 18-dic-2026 (Hub #1951): en conferencia «¿Sigues ahí?» sonó dos veces (segundos 46 y 57) aunque
                    // el texto se callaba: su audio corto llega antes que el texto. Ese trozo no suena; la respuesta entera la decide su texto.
                    if sinSiguesAhi, FiltroVoz.esPregunta(texto), LlamadaContinua.esPreguntaDeSilencio(texto) { paso("Alma iba a preguntar si sigues ahí: este trozo no suena"); break }   // solo este trozo; el texto decide si se calla todo
                    let cortes = filtro.trozo(evento: eid, letras: letras)
                    if filtro.callado(eid) { callarRespuesta(eid); paso("Alma iba a repetir lo que ya dijo (tras un silencio o un sí): no suena"); avisarRepetida(pregunta: filtro.ultimaCalladaPregunta); break }
                    if let cortes = cortes {
                        quitados = cortes
                        if !cortes.isEmpty { d = FiltroVoz.recortar(d, hz: formatoSalida.sampleRate, quitar: cortes); paso("Filtro de la voz: quité \(cortes.reduce(0) { $0 + $1.count }) ms (comando o frase repetida)") }
                    } else { d = Data(); paso("Filtro de la voz: un trozo era solo un comando («\(texto.prefix(30))»): no suena") }
                    if d.count < 2 { break }
                }
                eventoSonando = eid
                let primera = !sono
                if primera { sono = true; paso("Alma está hablando"); asegurarSalida("Su primera frase") }
                // Minimizada (Juan, 10-dic-2026): si el video sigue arriba, baja ANTES de que suene Alma (nunca a media frase)
                // y su voz entra tras el respiro, para que el cambio de la sesión no se coma su primera sílaba.
                let bajo = minimizada && ajustarOtras(almaVa: true)
                // Karaoke: el trozo empieza a sonar cuando termina lo agendado (y, el primero, tras el respiro de 0,12 s de sonar).
                let base = max(finVozAlma, Date()).addingTimeInterval(primera || bajo ? 0.12 : 0)
                karaokeTrozo(letras, evento: eid, base: base, quitar: quitados)
                sonar(d, respiro: primera || bajo)
                if !letras.isEmpty { conLetras = true; finVozPalabras = finVozAlma }   // la música de espera entra después de esto
            }
        case "agent_tool_request":
            let tr = j["agent_tool_request"] as? [String: Any] ?? [:]
            herramientaNombre = tr["tool_name"] as? String ?? ""
            herramienta = true; ultimaActividad = Date()
            // Voz local e híbrida (Juan, 10-dic-2026): Alma se puso a trabajar; la música de espera también suena aquí.
            if local != nil, CoroReglas.esTrabajoLocal(tr["tool_name"] as? String ?? "") { coro.permitido = MinimizadaReglas.coroPermitido(SoloTextoReglas.suena(modoTexto), minimizada: minimizada) }
            coro.empieza(tr["tool_call_id"] as? String ?? "", nombre: tr["tool_name"] as? String ?? "")
            avisarHerramienta(tr["tool_call_id"] as? String ?? "", nombre: tr["tool_name"] as? String ?? "", corre: true)
            if (tr["tool_name"] as? String) == "end_call", agente == .alma, local == nil { cerrarTrasDespedida(porEndCall: true) }   // Alma cuelga: la app corta al terminar su voz
            if conferencia != nil, (tr["tool_name"] as? String ?? "secretaria") == "secretaria" { armarEspera() }
            // El tablero se queda mientras Alma busca otra cosa: lo reemplaza la próxima tarjeta (Hub #508, por estado)
        case "gif":   // el GIF de la emoción de la voz híbrida o local (ClaudioLocal): el Hub solo lo manda al principal (vozGifPoner_)
            mostrarGif(j["idea"], emocion: j["emocion"] as? String ?? "", principal: true)
        case "client_tool_call":
            ultimaActividad = Date()
            let ct = j["client_tool_call"] as? [String: Any] ?? [:]
            herramientaNombre = ct["tool_name"] as? String ?? ""
            coro.empieza(ct["tool_call_id"] as? String ?? "", nombre: ct["tool_name"] as? String ?? "")
            avisarHerramienta(ct["tool_call_id"] as? String ?? "", nombre: ct["tool_name"] as? String ?? "", corre: true)
            herramientaCliente(j["client_tool_call"] as? [String: Any] ?? [:])
        case "agent_tool_response":
            sinVozPregunta = false
            herramienta = false; ultimaActividad = Date()
            relojEspera?.invalidate(); relojEspera = nil
            let rt = j["agent_tool_response"] as? [String: Any] ?? [:]
            coro.termina(rt["tool_call_id"] as? String ?? "")
            avisarHerramienta(rt["tool_call_id"] as? String ?? "", nombre: "", corre: false)
            if (rt["tool_name"] as? String) == "skip_turn" { saltoTurno = Date() }   // Alma calló a propósito: la conversación está viva
            if (rt["tool_name"] as? String) == "end_call", agente == .alma, local == nil { cerrarTrasDespedida(porEndCall: true) }   // Alma cuelga: la app corta al terminar su voz
            if (rt["tool_name"] as? String ?? "") == "secretaria" { pedirTarjeta(intento: 0); revisarSigue(); SesionesAgentes.shared.refrescar() }   // revisarSigue: encargo en espera (Decisión 054)
            if agente == .claudio, (rt["tool_name"] as? String ?? "").hasPrefix("claudio_") { pedirPanelClaudio(intento: 0) }   // lo que dejó la herramienta de Claudio
            // Modo Creator (Hub #770): Claudio cambió el diseño; el Modo Creator sube a pantalla completa y la llamada sigue abajo.
            if CreatorReglas.abre(herramienta: rt["tool_name"] as? String ?? "", conClaudio: agente == .claudio, error: rt["is_error"] as? Bool ?? false) {
                NotificationCenter.default.post(name: .abrirCreator, object: nil)
            }
        case "interruption":
            karaokeVaciar()   // lo que no llegó a sonar no se ve
            if let d = saludoDesde, Date().timeIntervalSince(d) < LlamadaContinua.topeSaludo { paso("ElevenLabs cortó el saludo (oyó voz)") }
            // Cuánta voz de Alma se tiró (lo que faltaba por sonar): si se repite, se ve en el registro por qué no se oyó.
            let tirada = max(0, finVozAlma.timeIntervalSinceNow); cortesVoz += 1
            if tirada > 0.3 { paso(String(format: "ElevenLabs cortó a Alma (oyó voz): %.1f s de su voz no sonaron (corte %d)", tirada, cortesVoz)) }
            player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
            filtro.corte()   // lo que diga después sí suena aunque sea igual: lo de antes puede que no se oyó
            // Si la voz cortó a Alma mientras la secretaria trabajaba, ElevenLabs ya no espera su respuesta; el Hub la deja como
            // aviso y Alma la dice en la misma llamada (Hub seccortada.js). En cualquier llamada, no solo en conferencia
            // (guardia 13-dic-2026: el encargo de las 00:07 se pidió dos veces). Decisión 054 (encargo en espera).
            if herramienta, herramientaNombre == "secretaria", agente == .alma, let id = idLlamada { secretariaCortada(id); marcarEncargo("secretaria cortada") }
            coro.corta()   // Juan interrumpió: el coro se corta
            avisarHerramienta("", nombre: "", corre: false)
        case "ping":
            let ev = j["ping_event"] as? [String: Any] ?? [:]
            mandar(["type": "pong", "event_id": ev["event_id"] ?? 0])
        case "agent_response":
            let ev = j["agent_response_event"] as? [String: Any] ?? [:]
            let eid = (ev["event_id"] as? NSNumber)?.intValue
            vaciarTurnoAbierto()   // Alma respondió: el turno de Juan ya no está abierto (Hub #1526, parte 4)
            if let t = ev["agent_response"] as? String, sinSiguesAhi, LlamadaContinua.esPreguntaDeSilencio(t) { callarPregunta(evento: eid); vigiaRespuesta.respuesta(ahora: Date()); break }   // callada, pero Alma sí respondió
            // Encargo en espera (guardia 13-dic-2026): tras un silencio, el «Sigo en eso, ya casi» no suena desde la primera vez.
            if let t = ev["agent_response"] as? String, EncargoEsperaReglas.callar(t, enEspera: encargoEnEspera, trasSilencio: filtro.trasSilencio) {
                callarRespuesta(eid); paso("Encargo en espera: Alma iba a rellenar el silencio («ya casi»): no suena"); avisarRepetida()
                vigiaRespuesta.respuesta(ahora: Date()); break
            }
            // Guardia 16-dic-2026 (Hub #1526, parte 4; conv_1501ma03g9tre7jbpgvfysb6pgc1): con el encargo en espera Alma dijo
            // que el resultado ya estaba en el WhatsApp de Juan. Eso no suena y la app le recuerda que todavía no está.
            if let t = ev["agent_response"] as? String, EncargoEsperaReglas.callarAdelanto(t, enEspera: encargoEnEspera) {
                callarRespuesta(eid); mandar(["type": "contextual_update", "text": EncargoEsperaReglas.notaAdelanto])
                paso("Encargo en espera: Alma iba a decir que ya quedó: no suena")
                vigiaRespuesta.respuesta(ahora: Date()); break
            }
            if let t = ev["agent_response"] as? String, let m = filtro.respuesta(t, evento: eid) {
                if m == .comando { callarComando(evento: eid) } else { callarRespuesta(eid); paso("Alma iba a repetir la misma respuesta: no suena"); avisarRepetida(pregunta: filtro.ultimaCalladaPregunta) }
                vigiaRespuesta.respuesta(ahora: Date())   // callada (comando o repetida), pero Alma sí respondió
                break
            }
            // Despedida única (guardia 23-nov-2026): una segunda despedida sin nada nuevo de Juan no suena y la llamada se corta.
            // Si Alma ya usó end_call, la despedida que lo acompaña sí suena (es la única; ElevenLabs cuelga después).
            if let t = ev["agent_response"] as? String, despideAlma, !endCallVisto, DespedidaUnica.esDespedida(t),
               DespedidaUnica.queHace(antes: ultimaDespedida, juanSiguio: juanSiguio, continua: despedidaContinua) == .segunda {
                callarRespuesta(eid); paso("Alma iba a despedirse otra vez: no suena")
                if !herramienta { cortarPorDespedida("Alma iba a despedirse por segunda vez: se corta ya") }
                break
            }
            sinVozPregunta = false; textoAlmaCoro = Date()
            if minimizada { _ = ajustarOtras() }   // Alma va a hablar: el video baja antes de su voz (MinimizadaReglas)
            if let t = ev["agent_response"] as? String {
                turnoPersona.dijoAlma(t); emitir(["tipo": "alma", "texto": t]); linea(true, t); Companero.shared.sub(alma: true, t)   // modo compañero (Hub #607)
                if respuestaDeAviso { respuestaDeAviso = false } else { pedirTarjetaTurno(t) }   // la tarjeta del turno (Hub tarjetaturno.js); no la de un aviso de la app
            }
            // Despedida única (Juan, 19-nov-2026): si Alma se despidió en una llamada normal y nadie habla en unos segundos, la app cuelga.
            // Guardia 23-nov-2026: también en conversación continua (calle, conferencia, llamada larga), ahí con corte rápido.
            if let t = ev["agent_response"] as? String, despideAlma, DespedidaUnica.esDespedida(t) { cerrarTrasDespedida() }   // también con su voz local
            if let j = turnoJuan, respuestaVoz.map({ $0 < j }) ?? true { paso(String(format: "%@ contestó en %.1f s", agente.nombre, Date().timeIntervalSince(j))) }
            vigiaRespuesta.respuesta(ahora: Date())
        case "user_transcript":
            let ev = j["user_transcription_event"] as? [String: Any] ?? [:]
            // El aviso que la app le pasó a Alma (decirEnLlamada) no es un turno de Juan: ni chat, ni tarjeta, ni «Juan espera».
            if let t = ev["user_transcript"] as? String, MomentoAviso.esAvisoDeLaApp(t) { break }
            if let t = ev["user_transcript"] as? String { turnoPersona.dijoPersona(t, ahora: Date()) }
            if cambiando, agente == .alma, let t = ev["user_transcript"] as? String, AgenteVoz.dichoAlCambiar([t]) != nil {   // Hub #1543
                dichoEnCambio.append(t); callarEnCambio = true
                paso("Hablaste mientras cambiaba a Claudio: se lo paso a él")
                break
            }
            if let t = ev["user_transcript"] as? String {
                // Tras un silencio, Alma no repite lo que ya dijo. Guardia 14-dic-2026: un turno vacío anota cuánto micrófono llegó.
                if FiltroVoz.normalizar(t).isEmpty {
                    filtro.silencio()
                    paso(String(format: "Turno vacío de Juan: %.0f s de micrófono a Alma, %.0f s como silencio (Alma sonando o eco), pico %.3f%@", micAbierto, micCallado, micPico, manosLibres ? " · manos libres" : ""))
                } else { filtro.juanHablo(t); vaciarTurnoAbierto() }   // su turno llegó escrito: ya no se reenvía (Hub #1526, parte 4)
                micAbierto = 0; micCallado = 0; micPico = 0
                if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sinVozPregunta = false; respuestaDeAviso = false }
                ultimaActividad = Date(); emitir(["tipo": "yo", "texto": t]); linea(false, t); Companero.shared.sub(alma: false, t); turnoTarjeta.juan(t)
                if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    juanDijo = Date()
                    if !DespedidaUnica.esCortesia(t) { juanSiguio = Date() }   // «gracias» tras la despedida no reabre la llamada
                    if vigiaRespuesta.turno(t, ahora: Date()) { paso("Turno de Juan: \(palabrasTurnoJuan) palabras (llegó a ElevenLabs)") }   // sin el texto: solo cuánto habló
                    else { paso("Turno de Juan sin palabras (silencio de ElevenLabs): no cuenta como pedido") }
                }
                // Maricarmen (Hub #666): «pásame con Maricarmen» con la voz de ElevenLabs. La app lo oye y cambia ya, sin esperar a Alma.
                if local == nil, puedeMaricarmen, !cambiando, MaricarmenReglas.pideIr(t) { pasarAMaricarmen(); return }
                // «Toma notas de esta reunión» o «termina las notas» en la llamada (NotasReunionReglas.swift): Alma cuelga y lo hace la app.
                let turnoVoz = VozID.shared.turno()   // en cada turno: así se sabe de cuál es cada veredicto
                if !cambiando, let p = NotasReunionReglas.entender(t, enLlamada: true), p == .empezar || Conferencia.shared.activa {
                    if p == .empezar { notasEnLlamada(turnoVoz) } else { colgarParaNotas(p) }
                    return
                }
                if tiemposCierre != nil, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    vozJuanCalle = Date()
                    if SuenoCalle.esCierre(t) { colgarCalle(.cierre) }
                }
            }
        case "maricarmen":   // Maricarmen (Hub #666): lo manda ClaudioLocal (Juan pidió ir con ella o volver con Alma)
            guard estado == .hablando, !cambiando else { break }
            if (j["hacer"] as? String) == "volver", local?.modo == .maricarmen {
                paso("Juan pidió volver con Alma")
                reabrir(por: "Juan pidió volver con Alma", frase: MaricarmenReglas.vuelta, porClaudio: false)
            } else if (j["hacer"] as? String) == "ir", puedeMaricarmen { pasarAMaricarmen() }
        case "pensando":   // la voz local espera la respuesta del Hub: lo que se ve en la pantalla de la llamada
            pensandoLocal = VozFluidaReglas.Pantalla(rawValue: j["fase"] as? String ?? "")
        case "vad_score":   // solo llega si el agente lo tiene encendido: «alguien habla» según ElevenLabs (mejor que el volumen)
            let v = ((j["vad_score_event"] as? [String: Any])?["vad_score"] as? NSNumber)?.doubleValue ?? 0
            if v >= 0.6 { sonidoCalle = Date() }
        default: break
        }
    }

    /// Corre `hacer` cuando el micrófono deja de oír a la persona (callada: ya), con lo último que dijo. Si la llamada cambió, no corre.
    private func cuandoCalle(_ llamada: Date, desde: Date = Date(), _ hacer: @escaping (AbrirAppReglas.Turno) -> Void) {
        guard inicioLlamada == llamada else { return }
        guard JuntaVozReglas.sigueHablando(sinVoz: ultimaVozJuanMic.map { Date().timeIntervalSince($0) }, lleva: Date().timeIntervalSince(desde)) else { hacer(turnoPersona); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.cuandoCalle(llamada, desde: desde, hacer) }
    }

    /// Herramientas del lado de la app (client tools de ElevenLabs). mostrar_en_chat: abre el chat con lo que Alma
    /// pone en pantalla y la llamada sigue. Sin pantalla a la vista (teléfono bloqueado, modo anillo) no se muestra y se le
    /// dice a Alma que lo diga por voz. Las Manos de Alma (leer_pagina, senalar, tocar, escribir, bajar, abrir: ManosAlma.swift)
    /// correr_atajo y abrir_apple_pay (AtajosIOS.swift) contestan cuando terminan; guiar_camino (GuiaCamino.swift), igual. Siempre se contesta: así Alma nunca se queda esperando.
    private func herramientaCliente(_ ev: [String: Any]) {
        guard let id = ev["tool_call_id"] as? String else { return }
        let nombre = ev["tool_name"] as? String ?? ""
        let p = ev["parameters"] as? [String: Any] ?? [:]
        // Hablar con Claudio (Hub #550): no se contestan (expects_response false), así no hacen hablar al agente.
        if AgenteVoz.esCambio(nombre) {
            if let nuevo = AgenteVoz.cambio(herramienta: nombre, actual: agente) { cambiarAgente(nuevo, motivo: p["motivo"] as? String ?? "") }
            return
        }
        // Maricarmen (Hub #707): Alma entendió que Juan quiere hablar con ella (dicho de una forma que la app no reconoció) y la
        // pasa sin colgar, como «pásame con Maricarmen». No se contesta (expects_response false). Si no se puede
        // (Claudio, ya está con ella), Alma se entera para no prometer lo que no pasó.
        if nombre == MaricarmenReglas.herramienta {
            if local == nil, puedeMaricarmen, !cambiando { pasarAMaricarmen() }
            else if local?.modo != .maricarmen, ws != nil {
                paso("Alma pidió pasar con Maricarmen, pero aquí no se puede")
                mandar(["type": "contextual_update", "text": "No se pudo pasar con Maricarmen en este momento (esta conversación no lo permite). Díselo a Juan en una frase; nunca le ofrezcas WhatsApp ni una llamada aparte."])
            }
            return
        }
        // El anillo QRing (AnilloAlma.swift): estado, medidas, medir ahora, ajustes y buscar. Siempre contesta (también sin anillo).
        if AnilloAlma.herramientas.contains(nombre) {
            herramienta = true; paso("Alma usa " + nombre)
            let llamada = inicioLlamada
            AnilloAlma.shared.correr(nombre, p) { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            return
        }
        // Temporizadores con Alma (Juan, 12-dic-2026; Temporizadores.swift): en casa la bocina cuenta y suena; afuera, el
        // celular. Siempre contesta con la frase que dice Alma.
        if nombre == TemporizadorReglas.herramienta {
            herramienta = true; paso("Alma usa el temporizador")
            let llamada = inicioLlamada
            Temporizadores.shared.herramienta(p) { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            return
        }
        // Mandado de transporte (Hub Decisión 110; TransporteEnCurso.swift): «llévame a casa». Sin medio, la página muestra las
        // opciones; Uber, el enlace listo y la espera; los demás medios, la Guía de camino. Siempre contesta.
        if nombre == TransporteReglas.herramienta {
            herramienta = true; paso("Alma usa pedir_transporte")
            let llamada = inicioLlamada
            TransporteEnCurso.shared.herramienta(p) { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            return
        }
        // Guía de camino (Hub #661): la ruta, el mapa y los pasos al oído justo a tiempo (GuiaCamino.swift). Siempre contesta.
        if nombre == "guiar_camino" {
            herramienta = true; paso("Alma usa guiar_camino")
            let llamada = inicioLlamada
            GuiaCamino.shared.herramienta(p) { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            return
        }
        // Abrir una pantalla de Alma (Juan, 1-ene-2027: «abre el área de entretenimiento en pantalla»; PantallaAlmaReglas):
        // la pantalla de la llamada se baja y la página del inicio la abre (AlmaVoz.evento «abrir_pantalla»). La llamada
        // sigue. Con la app fuera de la vista no se abre nada y Alma lo dice. Siempre contesta enseguida.
        if nombre == PantallaAlmaReglas.herramienta {
            let c = PantallaAlmaReglas.clave(p), aLaVista = UIApplication.shared.applicationState == .active
            let r = PantallaAlmaReglas.respuesta(clave: c, aLaVista: aLaVista)
            if let c, r.abierta { NotificationCenter.default.post(name: .manosAlma, object: nil); emitir(PantallaAlmaReglas.evento(c)) }
            paso(PantallaAlmaReglas.paso(clave: c, abierta: r.abierta))
            mandar(["type": "client_tool_result", "tool_call_id": id, "result": r.texto, "is_error": false])
            return
        }
        if ManosAlma.herramientas.contains(nombre) || nombre == "correr_atajo" || nombre == "abrir_app" || nombre == "abrir_apple_pay" {
            herramienta = true; paso("Alma usa " + nombre)
            let llamada = inicioLlamada
            let contestar: (String, Bool) -> Void = { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }   // la respuesta de una llamada anterior se ignora
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            // Las dos sacan de Alma: si la persona todavía habla, esperan a que calle (JuntaVozReglas.sigueHablando, 2 s como mucho).
            if nombre == "correr_atajo" { cuandoCalle(llamada) { turnoPersona in AbrirApp.shared.herramientaAtajo(ManosAlma.texto(p["nombre"]), turno: turnoPersona, contestar) } }
            else if nombre == "abrir_app" { cuandoCalle(llamada) { turnoPersona in AbrirApp.shared.herramienta(ManosAlma.texto(p["app"]), turno: turnoPersona, contestar) } }   // la misma lista que la voz local
            else if nombre == "abrir_apple_pay" { ApplePay.abrir(contestar) }   // Hub #662: Wallet o su atajo de Apple Pay
            else { ManosAlma.shared.correr(nombre, p, contestar) }
            return
        }
        // Poner una voz (Hub #779; Juan, 18-nov-2026: «que Claudio pueda poner las voces en la llamada»): las voces locales o
        // un audio por enlace suenan por la misma salida que su voz (la cancelación de eco lo resta del micrófono). Contesta
        // cuando terminó de sonar, así Claudio no habla encima.
        if nombre == PonerVozReglas.herramienta {
            herramienta = true; paso("Claudio pone una voz: " + String(((p["voz"] as? String) ?? (p["enlace"] as? String) ?? "la lista").prefix(60)))
            let llamada = inicioLlamada
            ponerVoz.correr(p, hz: Int(formatoSalida.sampleRate), trozo: { [weak self] d in
                guard let self, self.inicioLlamada == llamada, self.estado == .hablando else { return }
                self.ultimaActividad = Date(); self.sonar(d, nivelar: false)
            }, fin: { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                let espera = max(0, self.finVozAlma.timeIntervalSinceNow) + 0.3
                DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
                    guard let self, self.inicioLlamada == llamada else { return }
                    self.herramienta = false; self.ultimaActividad = Date()
                    self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
                }
            })
            return
        }
        // Medidor de personalidad (#410): Alma cuenta en silencio su nivel de Modo Weebo. No espera respuesta (expects_response
        // false): no se contesta, así no la hace hablar.
        // Alma en la Cocina (Hub js/alma-cocina.js; CocinaReglas): Alma dice si Juan sigue con la cocina o cambió de tema. La
        // página que está a la vista decide a dónde ir (el inicio o la Cocina donde quedó). No espera respuesta
        // (expects_response false): no se contesta, así no la hace hablar.
        if nombre == CocinaReglas.herramienta {
            if let c = CocinaReglas.tema(p) { paso(CocinaReglas.paso(cocina: c)); emitir(CocinaReglas.evento(cocina: c)) }
            return
        }
        if nombre == "nivel_weebo" {
            let n: Int? = (p["nivel"] as? NSNumber)?.intValue ?? Int((p["nivel"] as? String) ?? "")
            if let n, (0...3).contains(n) { if n != weebo { paso("Modo Weebo: nivel \(n)") }; ponerWeebo(n); emitirPersonalidad() }
            return
        }
        // GIF de la broma (Hub, 16-nov-2026): no espera respuesta (expects_response false), así no hace hablar a Alma. Si se
        // muestra, la página del inicio lo pide al Hub y lo pone unos segundos en un cuadro del tablero o en el chat.
        if nombre == "mostrar_gif" { mostrarGif(p["idea"], emocion: "broma", principal: personalidad != nil); return }
        // Tarjetas de clubes (Juan, 17-nov-2026; TarjetasClub.swift): la tarjeta que pidió sale en pantalla para la caja, encima
        // de la llamada, y la llamada sigue. Con el teléfono bloqueado, sale al abrir la app. Siempre contesta enseguida.
        if nombre == "mostrar_tarjeta_club" {
            let r = TarjetasClub.shared.porVoz((p["club"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            paso("Alma muestra una tarjeta de club" + (r.error ? " (no se mostró)" : ""))
            mandar(["type": "client_tool_result", "tool_call_id": id, "result": r.texto, "is_error": r.error])
            return
        }
        // Muestras de voz (Hub #781; MuestraVoz.swift): Claudio pone en la llamada cómo suena una voz. Contesta cuando terminó
        // de sonar (o por qué no sonó), así Claudio no habla encima.
        if nombre == MuestraVoz.herramienta {
            herramienta = true; paso("Claudio pone una muestra de voz")
            let llamada = inicioLlamada
            ponerMuestra(p) { [weak self] res, error in
                guard let self, self.inicioLlamada == llamada else { return }
                self.herramienta = false; self.ultimaActividad = Date()
                self.mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
            }
            return
        }
        var res = "Esta herramienta no existe en la app.", error = true
        if nombre == "mostrar_en_chat" {
            let titulo = (p["titulo"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let contenido = (p["contenido"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if contenido.isEmpty { res = "Falta el contenido: no se mostró nada." }
            else if UIApplication.shared.applicationState != .active {
                res = "Juan no tiene la pantalla a la vista (teléfono bloqueado): no se mostró. Díselo por voz, en corto, solo lo más importante."
            } else {
                contador += 1
                mostrado = Mostrado(id: contador, titulo: titulo.isEmpty ? "Alma" : titulo, contenido: contenido)
                paso("Alma lo puso en el chat: " + String(titulo.prefix(40)))
                res = "Listo: ya está en el chat, en la pantalla de Juan. Resúmelo por voz en una sola frase; no lo leas completo."; error = false
            }
        }
        mandar(["type": "client_tool_result", "tool_call_id": id, "result": res, "is_error": error])
    }

    /// Pide la muestra de voz al Hub (vozMuestra) en el formato de esta llamada y la pone por la salida de la voz del agente
    /// (sonar: la cancelación de eco la resta del micrófono). `contestar` va cuando terminó de sonar. Una respuesta de una
    /// llamada anterior se ignora.
    private func ponerMuestra(_ p: [String: Any], _ contestar: @escaping (String, Bool) -> Void) {
        let vid = (p["voice_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines), nom = MuestraVoz.nombre(p["nombre"])
        guard MuestraVoz.idValido(vid) else { contestar(MuestraVoz.noSono("falta el voice_id que devolvió claudio_voces"), true); return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            contestar(MuestraVoz.noSono("la app no tiene la conexión con el Hub"), true); return
        }
        let hz = formatoSalida.sampleRate, llamada = inicioLlamada
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 30
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozMuestra", "voice_id": vid, "nombre": nom,
            "frase": String((p["frase"] as? String ?? "").prefix(180)), "hz": Int(hz), "token": token, "session": sesion])
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada else { return }
                guard self.estado == .hablando else { contestar(MuestraVoz.noSono("la llamada ya no está abierta"), true); return }
                let a = MuestraVoz.audio(j, hz: self.formatoSalida.sampleRate)
                guard let pcm = a.pcm else { self.paso("La muestra de voz no sonó: " + a.error); contestar(MuestraVoz.noSono(a.error), true); return }
                let seg = MuestraVoz.duracion(bytes: pcm.count, hz: self.formatoSalida.sampleRate)
                self.paso("Suena la muestra de " + nom + String(format: " (%.1f s)", seg))
                self.sonar(pcm, respiro: true, nivelar: false)
                let espera = max(seg, self.finVozAlma.timeIntervalSinceNow) + MuestraVoz.colita
                DispatchQueue.main.asyncAfter(deadline: .now() + espera) { contestar(MuestraVoz.sono(nom, segundos: seg), false) }
            }
        }.resume()
    }

    /// La captura de la pantalla, leída por el Hub (almaFoto con captura, la misma lectura del chat; `voz` pide la versión
    /// rápida). Llega a la llamada como contexto; si todavía conecta, espera en vistaPendiente. Una respuesta de una llamada
    /// anterior se ignora.
    private func describir(_ captura: String, aviso: String?) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        let llamada = inicioLlamada
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 40
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "almaFoto", "foto": captura, "captura": true, "voz": true, "token": token, "session": sesion])
        paso("Leyendo la captura de la pantalla")
        let kb = captura.utf8.count / 1024
        URLSession.shared.dataTask(with: r) { [weak self] data, resp, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let texto = ((j?["ok"] as? Bool) == true ? ((j?["texto"] as? String) ?? "") : "").trimmingCharacters(in: .whitespacesAndNewlines)
            // Por qué falló (#908): queda en el registro de la llamada y Alma lo sabe.
            let red: String? = err.map { ($0 as? URLError)?.code == .timedOut ? "el Hub tardó más de 40 s" : "sin conexión con el Hub" }
            let motivo = PantallaVista.motivo(respuesta: j, http: (resp as? HTTPURLResponse)?.statusCode, sinRed: red)
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.estado == .conectando || self.estado == .hablando else { return }
                if texto.isEmpty { self.verPantalla(PantallaVista.sinLectura(motivo), paso: "No pude leer la captura: " + motivo + " (\(kb) KB)") }
                else { self.verPantalla(PantallaVista.leida(texto, aviso: aviso), paso: "Captura leída") }
            }
        }.resume()
    }

    /// `respiro`: la primera voz de la llamada va después de 0.12 s de silencio. El audio con cancelación de eco recién
    /// abierto puede comerse el arranque de lo primero que suena (la primera sílaba del saludo); el respiro lo protege.
    /// `nivelar`: la voz de Alma (falso para una voz que se pone o una muestra de voz: suenan tal cual).
    private func sonar(_ crudo: Data, respiro: Bool = false, nivelar: Bool = true) {
        // Nivel parejo (NivelLlamadaReglas, Hub #1160): la voz de ElevenLabs con la misma nivelación de la voz gratis. La voz
        // local ya viene nivelada (y su tecleo y su «ajá» son bajitos a propósito).
        let pcm16 = nivelar && NivelLlamadaReglas.aplica(conVozLocal: local != nil, encendido: nivelEncendido)
            ? NivelLlamadaReglas.nivelarPCM16(crudo, &nivelLlamada, hz: Int(formatoSalida.sampleRate)) : crudo
        let suena = SoloTextoReglas.suena(modoTexto)   // Solo texto: se agenda en silencio (el karaoke y los tiempos siguen igual)
        let n = pcm16.count / 2
        guard n > 0, let buf = AVAudioPCMBuffer(pcmFormat: formatoSalida, frameCapacity: AVAudioFrameCount(n)), let ch = buf.floatChannelData else { return }
        buf.frameLength = AVAudioFrameCount(n)
        if respiro, let sil = AVAudioPCMBuffer(pcmFormat: formatoSalida, frameCapacity: AVAudioFrameCount(formatoSalida.sampleRate * 0.12)), let sc = sil.floatChannelData {
            sil.frameLength = sil.frameCapacity
            for i in 0..<Int(sil.frameLength) { sc[0][i] = 0 }
            player.scheduleBuffer(sil, completionHandler: nil)
            finVozAlma = max(finVozAlma, Date()).addingTimeInterval(0.12)
        }
        var e: Float = 0
        pcm16.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
            let s = r.bindMemory(to: Int16.self)
            for i in 0..<n { let v = Float(Int16(littleEndian: s[i])) / 32768; ch[0][i] = v; e += v * v }
        }
        // Alma habla mientras suena este trozo: el círculo late con su voz
        let dur = Double(n) / formatoSalida.sampleRate, nv = min(1, CGFloat(sqrt(e / Float(n))) * 6)
        almaHabla = true; nivel = suena ? nv : 0; ultimoAudioAlma = Date()
        let inicio = max(finVozAlma, Date())
        finVozAlma = inicio.addingTimeInterval(dur)   // los trozos llegan más rápido de lo que suenan
        if suena { agendarNivelAlma(ch[0], n: n, inicio: inicio) }   // en solo texto la roca no late con una voz que no se oye
        // Suena en la bocina de Google: aquí se agenda en silencio (el tiempo de cada frase sigue igual).
        if BocinasGoogle.shared.sonando || !suena { for i in 0..<n { ch[0][i] = 0 } }
        finHabla?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.almaHabla = false; self?.nivel = 0; self?.ventanasAlma = [] }
        finHabla = w; DispatchQueue.main.asyncAfter(deadline: .now() + dur + 0.25, execute: w)
        if interrumpidaDesde != nil { return }   // iOS tiene el audio: lo que llega ahora no puede sonar (sigue al volver)
        if !engine.isRunning, Date().timeIntervalSince(revividoPorVoz) > 2 {
            // iOS apagó el audio (otra app, un cambio de salida): la voz se agendaba pero no sonaba. Se vuelve a abrir.
            revividoPorVoz = Date(); paso("La voz de Alma llegó con el audio apagado: lo vuelvo a abrir"); revivirMicrofono()
        }
        player.scheduleBuffer(buf, completionHandler: nil)
        // Con el motor apagado (cambio de ruta y el motor no volvió todavía) encenderlo cerraba la app: queda agendado y
        // suena cuando el motor vuelve (AudioLlamadaReglas.tocarAhora, guardia 4-dic-2026).
        if AudioLlamadaReglas.tocarAhora(motorAndando: engine.isRunning, sonando: player.isPlaying) { player.play() }
        guard suena else { return }
        Retransmision.shared.audio(pcm16, hz: Int(formatoSalida.sampleRate))   // Modo compañero con sonido (Hub #727): la misma voz en el iPad
        BocinasGoogle.shared.audio(pcm16, hz: Int(formatoSalida.sampleRate))   // y en la bocina de Google elegida, si estás en casa
    }

    /// La voz de Alma tiene que oírse (Juan, 16-nov-2026: «todo el audio previo estaba en mute y el saludo no se escuchó»).
    /// Con la cancelación de eco, iOS a veces manda la voz al auricular de oreja aunque la sesión pida el parlante: con el
    /// teléfono lejos de la cara suena como si estuviera en mudo. Si sale por ahí, se pasa al parlante (con audífonos,
    /// Bluetooth o el carro no se toca). También queda en el registro por dónde sale, el volumen del teléfono y si hay eco.
    /// ¿La llamada va por un manos libres (EcoManosLibres)? Se mira al conectar y cada vez que cambia la ruta.
    private func revisarManosLibres() {
        let r = AVAudioSession.sharedInstance().currentRoute
        let ahora = EcoManosLibres.esManosLibres(entrada: r.inputs.first?.portType.rawValue ?? "", salida: r.outputs.first?.portType.rawValue ?? "")
        if ahora != manosLibres { paso(ahora ? "Manos libres: mientras Alma habla, el eco del carro va como silencio (umbral más alto)" : "Ya no va por manos libres: el eco se filtra como siempre") }
        manosLibres = ahora
    }

    private func asegurarSalida(_ cuando: String) {
        revisarManosLibres()
        let s = AVAudioSession.sharedInstance()
        if player.volume < LlamadaContinua.volumenVoz { player.volume = LlamadaContinua.volumenVoz }
        if !player.isPlaying, engine.isRunning { player.play() }
        let salida = s.currentRoute.outputs.first?.portType.rawValue ?? "?"
        var t = cuando + ": la voz sale por " + salida + String(format: " · volumen del teléfono %d %%", Int((s.outputVolume * 100).rounded())) + (sinEco ? " · sin cancelación de eco" : "")
        if LlamadaContinua.aParlante(salida: salida) {
            do { try s.overrideOutputAudioPort(.speaker); t += " → la paso al parlante" }
            catch { t += " → no pude pasarla al parlante (\((error as NSError).code))" }
        }
        if LlamadaContinua.volumenBajo(s.outputVolume) { t += " · el volumen del teléfono está casi en cero: súbelo para oír a Alma" }
        paso(t)
        revisarVolumen(s.outputVolume)
        if vigiaVolumen == nil {   // mientras dure la llamada: el aviso se quita (o vuelve) en cuanto Juan mueve el volumen
            vigiaVolumen = s.observe(\.outputVolume, options: [.new]) { [weak self] _, c in
                guard let v = c.newValue else { return }
                DispatchQueue.main.async { self?.revisarVolumen(v) }
            }
        }
    }

    /// El aviso del volumen casi en cero: en pantalla y una vibración (también con el teléfono bloqueado; con el micrófono
    /// abierto iOS calla las vibraciones si no se le pide permitirlas).
    private func revisarVolumen(_ v: Float) {
        let aviso = LlamadaContinua.avisoVolumen(volumen: v, enLlamada: estado == .hablando || estado == .conectando)
        if aviso != volumenBajo {
            volumenBajo = aviso
            paso(aviso ? String(format: "Volumen del teléfono al %d %%: aviso en pantalla para subirlo", Int((v * 100).rounded())) : "Subiste el volumen: se quita el aviso")
        }
        guard LlamadaContinua.vibrarVolumen(aviso: aviso, yaVibro: vibroVolumen) else { return }
        vibroVolumen = true
        try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }

    /// Parte el trozo en ventanas de 50 ms y las pone a la hora en que van a sonar: así el nivel que ve la roca sigue la voz
    /// siempre (antes llegaba un solo valor por trozo y el límite de envío tiraba los demás: la roca a veces no se movía).
    private func agendarNivelAlma(_ x: UnsafePointer<Float>, n: Int, inicio: Date) {
        let paso = max(1, Int(formatoSalida.sampleRate * 0.05))
        var i = 0
        while i < n {
            let fin = min(n, i + paso); var e: Float = 0
            for k in i..<fin { e += x[k] * x[k] }
            ventanasAlma.append((inicio.addingTimeInterval(Double(i) / formatoSalida.sampleRate), min(1, CGFloat(sqrt(e / Float(fin - i))) * 6)))
            i = fin
        }
        if relojAlma == nil {
            relojAlma = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.tickNivelAlma() }
        }
    }
    private func tickNivelAlma() {
        let ahora = Date()
        while ventanasAlma.count > 1, ventanasAlma[1].inicio <= ahora { ventanasAlma.removeFirst() }
        guard almaHabla, let v = ventanasAlma.first, v.inicio <= ahora else {
            if ventanasAlma.isEmpty { relojAlma?.invalidate(); relojAlma = nil }
            return
        }
        nivel = v.nivel
    }

    /// La señal de Alma suena siempre que empieza a escuchar: el anillo, la roca, «Alma» en el inicio, el modo conferencia,
    /// el dictado y la voz de las páginas (que la piden por el puente: suena igual aunque la página esté tomando el micrófono).
    /// Sonidos de Alma (Hub specs/2026-12-18-sonidos-de-alma, familia Cristal): esta es su única puerta. Inicio y fin
    /// suenan como siempre; los de la isla, las barras y el botón clave pasan por SonidosReglas y suenan como sonido del sistema.
    func sonar(_ n: String) {
        if n == "alma-inicio" || n == "alma-fin" { sonido(n); return }
        if let m = SonidosReglas.momento(n), m.esBarra { sonidoBarra(m) }
    }
    func senal() { sonido("alma-inicio") }
    /// ¿Está sonando una señal (inicio o despedida)? El modo conferencia espera a que termine antes de volver a escuchar.
    var senalSonando: Bool { campanas.values.contains { $0.isPlaying } }

    /// Los sonidos de Alma (Recursos/Sonidos): calma primero, tecnología después.
    private func sonido(_ n: String, llamada: Bool = false) {
        // nunca el mismo sonido dos veces seguidas (dos avisos de un mismo gesto), salvo el beep de la llamada tras el del inicio
        if !llamada, let t = ultimoSonido[n], Date().timeIntervalSince(t) < 2.5 { return }
        ultimoSonido[n] = Date()
        if let m = SonidosReglas.momento(n), !m.esBarra { ultimoMomento[m] = Date() }   // la campana: los de barra callan 0,8 s tras ella
        if campanas[n] == nil, let u = Bundle.main.url(forResource: n, withExtension: "wav") { campanas[n] = try? AVAudioPlayer(contentsOf: u) }
        campanas[n]?.volume = 0.9; campanas[n]?.currentTime = 0; campanas[n]?.play()
    }

    /// Los de barra (isla, arriba, abajo, botón clave): sonido del sistema, que respeta el modo silencio y no toca la sesión de
    /// audio de la llamada; su volumen va horneado en el WAV (tools/sonidos-de-alma.py del Hub).
    /// Decisión 158 (Sonidos de Alma: una puerta, sistema en la app, callan en llamada): en llamada viva, Modo conferencia y
    /// Solo texto callan, y también si otro de barra sonó hace menos de 0,25 s o la campana hace menos de 0,8 s.
    private func sonidoBarra(_ m: SonidosReglas.Momento) {
        let ahora = Date()
        let e = SonidosReglas.Estado(enLlamada: estado == .hablando || estado == .conectando,
                                     conferencia: Conferencia.shared.activa || conferencia != nil,
                                     soloTexto: modoTexto == .soloTexto)
        guard SonidosReglas.decidir(m, ahora: ahora, ultimo: ultimoMomento, estado: e) == .suena else { return }
        ultimoMomento[m] = ahora
        if idsSistema[m.rawValue] == nil, let u = Bundle.main.url(forResource: m.rawValue, withExtension: "wav") {
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(u as CFURL, &id) == kAudioServicesNoError { idsSistema[m.rawValue] = id }
        }
        if let id = idsSistema[m.rawValue] { AudioServicesPlaySystemSound(id) }
    }

    private func mandar(_ o: [String: Any]) {
        if (o["type"] as? String) == "client_tool_result", let id = o["tool_call_id"] as? String { coro.termina(id); avisarHerramienta(id, nombre: "", corre: false) }   // la app contestó su herramienta
        if let l = local { l.recibir(o); return }   // Claudio local: nada va a ElevenLabs
        // Nada de la conversación antes de la ficha: si no, ElevenLabs empieza sin quien_llama (InicioVoz, 6-nov-2026).
        if InicioVoz.decidir(tipo: InicioVoz.tipo(o), inicioEnviado: inicioEnviado) == .esperar { antesDeFicha.append(o); return }
        guard let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return }
        ws?.send(.string(s)) { _ in }
    }

    /// La llamada queda ligada a tu chat con Alma en el Hub (como la voz de las web apps).
    /// En modo conferencia también avisa que es conferencia (el Hub espera hasta 45 s) y pide la frase de espera en el formato
    /// de audio de esta llamada.
    private func vincular(_ id: String) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        var b: [String: Any] = ["hub": 1, "action": "vozWebVincular", "app": "alma", "conv_id": id, "token": token, "session": sesion]
        let enConf = conferencia != nil
        if enConf { b["conferencia"] = true; b["hz"] = Int(formatoSalida.sampleRate) }
        if let pa = porAviso { b["aviso_id"] = pa.id }   // Alma abre (Hub #509 T4): ese aviso cuenta como dicho, no el saludo de retomar
        Companero.shared.empezo(id)   // modo compañero (Hub #607): el otro dispositivo ve esta llamada
        idLlamada = id; tiposDichosEnLlamada = []; encargoDesde = nil; turnoTarjeta.empezar(); b["pantalla"] = pantallaVisible   // tarjeta de la llamada: con el teléfono bloqueado no se muestra
        b["tablero"] = "estado"   // Hub #508: esta app deja el tablero por estado (se queda y se reemplaza; puede volver a lo ya visto)
        b["tipos"] = TarjetaVoz.tipos   // Hub #508 Fase 2: los tipos que esta app pinta (un tipo nuevo, como «socio», sale en pantalla solo si va aquí)
        vigilarPantalla()
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        r.timeoutInterval = VinculoReglas.plazo
        enviarVinculo(r, intento: 0, llamada: inicioLlamada, enConf: enConf)
    }

    /// Un intento del vínculo. Si el Hub no contestó (sin red, HTML, sin ok), lo repite a los 2 s y a los 5 s
    /// (VinculoReglas; guardia 8-dic-2026, Hub #1485): sin vínculo, Alma no reconocía a Juan en la llamada.
    /// Guardia 29-dic-2026 (Hub #2357): el paso del reintento dice por qué no llegó (plazo agotado, sin red, no era JSON…),
    /// el reintento le lleva al Hub su número y esa causa, y se anota cuándo llegó si fue tras reintentar o lento.
    private func enviarVinculo(_ r: URLRequest, intento: Int, llamada: Date, enConf: Bool) {
        let t0 = Date()
        URLSession.shared.dataTask(with: r) { [weak self] data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode
            let codigoRed = error.map { ($0 as NSError).code }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada else { return }   // la de una llamada anterior no sirve
                if VinculoReglas.llego(status: status, data: data) {
                    if let nota = VinculoReglas.notaLlego(intento: intento, segundos: Date().timeIntervalSince(t0)) { self.paso(nota) }
                    guard enConf, self.conferencia != nil, let d = data,
                          let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
                    let hz = self.formatoSalida.sampleRate, e = SaludosGrabadosReglas.esperas(j, hz: hz)
                    if !e.lista.isEmpty { self.espera = (e.lista, hz, e.tras) }
                    return
                }
                guard self.estado == .conectando || self.estado == .hablando else { return }
                let causa = VinculoReglas.causa(codigoRed: codigoRed, status: status, data: data)
                if let espera = VinculoReglas.reintentar(status: status, data: data, intento: intento) {
                    self.paso("El Hub no contestó el vínculo (\(causa)): reintento \(intento + 2)")
                    var r2 = r; if let b = VinculoReglas.cuerpo(r.httpBody, intento: intento, causaAnterior: causa) { r2.httpBody = b }
                    DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
                        guard let self, self.inicioLlamada == llamada, self.estado == .conectando || self.estado == .hablando else { return }
                        self.enviarVinculo(r2, intento: intento + 1, llamada: llamada, enConf: enConf)
                    }
                } else {
                    self.paso("El Hub no recibió el vínculo de la llamada (\(causa))")
                }
            }
        }.resume()
    }

    /// Conferencia (Hub pc1795362470439): ElevenLabs cortó a Alma (oyó voz) mientras la secretaria trabajaba, así que su
    /// respuesta ya no entra a la llamada. Se avisa al Hub: cuando la secretaria termine, la deja como aviso al oído de la
    /// conferencia y la app la dice en la misma llamada (como lo que termina en segundo plano).
    private func secretariaCortada(_ id: String) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        paso("La voz cortó a Alma mientras la secretaria trabajaba: su respuesta llegará en la llamada")
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozSecCortada", "app": "alma", "conv_id": id, "token": token, "session": sesion] as [String: Any])
        URLSession.shared.dataTask(with: r).resume()
    }

    /// La secretaria empezó a trabajar en una llamada del modo conferencia: si pasa de `tras` segundos, «Sigo en eso, ya casi».
    /// Suena por la misma salida que la voz de Alma (sonar), así el micrófono no la toma como si Juan hablara.
    private func armarEspera() {
        relojEspera?.invalidate(); relojEspera = nil
        let tras = espera?.tras ?? 15, llamada = inicioLlamada
        relojEspera = Timer.scheduledTimer(withTimeInterval: tras, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.relojEspera = nil
            guard self.inicioLlamada == llamada, self.estado == .hablando, self.herramienta, !self.almaHabla,
                  let e = self.espera, e.hz == self.formatoSalida.sampleRate,
                  let f = SaludosGrabadosReglas.otra(e.lista, ultimo: e.lista.first(where: { $0.texto == self.ultimaEsperaConf })) else { return }
            self.ultimaEsperaConf = f.texto
            self.paso("La secretaria tarda: «" + (f.texto.isEmpty ? "Sigo en eso, ya casi" : f.texto) + "»")
            self.sonar(f.pcm)
        }
    }

    /// Mientras hablan: cada 10 s anota cuánta voz llegó; si el micrófono calla más de 3 s, lo vuelve a abrir.
    private func vigilar() {
        vigia?.invalidate(); vozEnviada = 0; ultimaVoz = Date(); latidoAnotado = false
        var tramo = 0
        vigia = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self, self.estado == .hablando else { t.invalidate(); return }
            tramo += 1
            // Latido (guardia 10-dic-2026, cortes 1002/1006): sin audio del micrófono, un trocito de silencio para que no cierre.
            if LatidoSocketReglas.latir(ahora: Date(), ultimoEnvio: self.ultimoEnvioAudio, hablando: self.estado == .hablando, fichaMandada: self.inicioEnviado) {
                self.mandar(["user_audio_chunk": LatidoSocketReglas.silencio().base64EncodedString()]); self.ultimoEnvioAudio = Date()
                if !self.latidoAnotado { self.latidoAnotado = true; self.paso("Sin audio del micrófono: la app manda silencio para que ElevenLabs no cierre (1002)") }
            }
            if self.cerrarTrasRespuesta {   // pausa sin retomar: cuando Alma terminó de responder (o a los 45 s), se cierra
                // Alma no respondió al «(Terminé de hablar…)» en 10 s: no se cuelga callada (Hub #1178, parte 5).
                if EcoManosLibres.pausaSinRespuesta(desdeCierre: self.desdeCierre, ultimoAudioAlma: self.ultimoAudioAlma, ahora: Date()) {
                    self.paso("Alma no respondió tras la pausa larga: no cuelgo, vuelve a escuchar")
                    self.cerrarTrasRespuesta = false
                    self.reanudar()
                    return
                }
                let callada = Date().timeIntervalSince(self.ultimoAudioAlma) > 5 && self.ultimoAudioAlma > self.desdeCierre
                let juanHabla = Date().timeIntervalSince(self.sonidoCalle) < SuenoCalle.oyendo   // si Juan habla, no se corta (16-nov-2026)
                if !juanHabla && ((callada && !self.almaHabla) || Date().timeIntervalSince(self.desdeCierre) > 45) { self.motivoFin = "pausa de 25 s sin retomar"; self.terminar() }
                return
            }
            // Solo texto, micrófono en pausa o llamada en pausa: el micrófono calla a propósito; no se reabre (guardia 7-dic-2026).
            if !SoloTextoReglas.vigilaMicrofono(self.modoTexto, mudo: self.mudo, pausada: self.pausada) { self.ultimaVoz = Date(); self.vozEnviada = 0; return }
            if self.interrumpidaDesde != nil { self.ultimaVoz = Date(); return }   // iOS tiene el audio: se espera a que lo devuelva
            if Date().timeIntervalSince(self.ultimaVoz) > 3 {
                self.paso("El micrófono dejó de mandar voz (motor " + (self.engine.isRunning ? "encendido" : "apagado") + ")")
                if self.desdeCalle && !self.mudo { self.colgarCalle(.corte); return }   // Modo calle: sin reintentar; vuelve a esperar «Alma»
                self.ultimaVoz = Date()
                self.revivirMicrofono()
            }
            if tramo % 10 == 0 {
                // Lo normal ya no se anota (llenaba el registro del Hub y se perdía el cierre): solo cuando el micrófono mandó poco.
                if LlamadaContinua.anotaVozEnviada(self.vozEnviada) { self.paso(String(format: "Voz enviada: %.1f s en 10 s", self.vozEnviada)) }
                self.vozEnviada = 0
                // La última señal de vida: si la app se cierra a media llamada, al volver a abrir se sabe dónde iba.
                let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
                UserDefaults.standard.set(f.string(from: Date()) + MemoriaApp.texto + String(format: " · %.0f s conectada", Date().timeIntervalSince(self.conectadaDesde)) + self.corteNota(), forKey: "voz_latido")
                self.mandarPasosEnLlamada()   // y la misma señal llega al Hub cada 20 s (Hub #1526 parte 4)
            }
        }
    }

    /// Si no se deja abrir a la primera (iOS a veces tarda un momento en soltar el audio), se intenta una vez más antes de
    /// dar la llamada por perdida.
    private func revivirMicrofono(segundoIntento: Bool = false) {
        // Primero se suelta lo viejo: con el motor andando y la escucha puesta, el formato que se lee es el de antes del cambio
        // de ruta y volver a ponerla cerraba la app (guardia 23-nov-2026, Bluetooth del carro en plena llamada).
        engine.inputNode.removeTap(onBus: 0); if engine.isRunning { engine.stop() }
        do { try prepararMotor(); fallosAnillo = 0; paso("Micrófono abierto otra vez"); if estado == .hablando { asegurarSalida("Audio abierto otra vez") } }
        catch {
            falloMicrofono = Date()
            paso("No pude volver a abrir el micrófono (\((error as NSError).code))" + (segundoIntento ? "" : ": lo intento otra vez"))
            // Lista para el anillo y el micrófono a media ruta nueva: un segundo intento en un momento (guardia 23-nov-2026).
            if estado == .lista, !segundoIntento, (error as NSError).code == -3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self, self.estado == .lista else { return }
                    self.engine.inputNode.removeTap(onBus: 0); if self.engine.isRunning { self.engine.stop() }; self.engine.reset()   // toma el formato nuevo (guardia 8-dic-2026)
                    self.revivirMicrofono(segundoIntento: true)
                }
                return
            }
            guard estado == .hablando else { return }
            if segundoIntento { fallo("iOS apagó el micrófono y no dejó volver a abrirlo. Abre Alma y vuelve a intentar."); return }
            let llamada = inicioLlamada
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, self.inicioLlamada == llamada, self.estado == .hablando else { return }
                self.ultimaVoz = Date(); self.revivirMicrofono(segundoIntento: true)
            }
        }
    }

    /// Cierra la llamada. Lo que le dice a Alma la ficha del Modo calle y de la conferencia (sin despedidas y SIN colgar:
    /// conversación continua) está en LlamadaContinua.regla; lo que queda trabajando se lo cuenta después Alma abre.
    private func terminar() {
        coro.permitido = false   // colgó: el coro se corta
        VigiaMusica.tomo("al colgar")
        vigia?.invalidate(); vigia = nil
        relojRespaldo?.invalidate(); relojRespaldo = nil
        vigiaCalle?.invalidate(); vigiaCalle = nil
        if estado == .hablando || estado == .conectando {
            ultimaLlamada = (estado == .hablando ? max(0, Date().timeIntervalSince(conectadaDesde)) : 0, motivoCalle)
        }
        motivoCalle = nil
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil
        let pasarAConferencia = aConferencia && (estado == .hablando || estado == .conectando); aConferencia = false
        let charla = pasarAConferencia ? charlaReciente : []   // de qué se hablaba: el modo conferencia lo lleva de contexto
        pausaT?.cancel(); pausaT = nil; pausada = false; pausaRemotaEn = nil; cerrarTrasRespuesta = false; colaVoz = []; vaciarTurnoAbierto(); ultimaVozJuanMic = nil; topeCola = VozNativa.topeColaBase; reenviando = false; saludoDesde = nil; inicioEnviado = false; antesDeFicha = []; mudo = false; enChat = false; player.volume = LlamadaContinua.volumenVoz
        silencioAlEmpezar = false
        if modoTexto != SoloTextoReglas.alEmpezar { modoTexto = SoloTextoReglas.alEmpezar; emitir(SoloTextoReglas.evento(modoTexto)) }
        let habia = estado == .hablando || estado == .conectando
        if let c = causaLocal { causaLocal = nil; reportarLocal("sale", c, detalle: "terminó la llamada") }   // Respaldo de voz local
        relojEspera?.invalidate(); relojEspera = nil; espera = nil
        conferencia = nil; textoInicial = nil; alOir = false; pantalla = nil; vistaPendiente = nil; porAviso = nil
        cambiando = false; callarEnCambio = false; dichoEnCambio = []; volviendo = false; reabierta = nil; despedidaDesde = nil; ultimaDespedida = nil; endCallVisto = false
        reglasTarjeta.terminar(); publicarTarjeta(); idLlamada = nil; idClaudio = nil   // lo que hubo queda en el Chat con Alma (lo guarda el Hub)
        avisoPantalla.forEach { NotificationCenter.default.removeObserver($0) }; avisoPantalla = []
        // Minimizada (Juan, 10-dic-2026): termina con la llamada; la sesión se suelta abajo como siempre.
        minimizada = false; relojMinimizada?.invalidate(); relojMinimizada = nil; opcionesLlamada = nil; bajandoOtras = nil; avisoEnLlamadaEn = .distantPast
        // El porqué queda en el registro (antes decía solo «Pausa» y no se sabía quién había colgado).
        if habia { paso("Llamada terminada" + (motivoFin.map { " · " + $0 } ?? "") + MemoriaApp.texto) }
        if habia { VocesLocales.shared.soltarSiLibre("colgaste") }
        motivoFin = nil
        vigiaVolumen?.invalidate(); vigiaVolumen = nil; vibroVolumen = false; if volumenBajo { volumenBajo = false }
        UserDefaults.standard.set(false, forKey: "voz_abierta"); sono = false; sinVozPregunta = false; filtro = FiltroVoz(); encargoDesde = nil; eventoSonando = nil; karaokeVaciar(true)
        habloYoDesde = nil; habloYoCallo = false   // Gestos con la mano: el «hablo yo» no pasa a la próxima llamada
        // Cierre normal de verdad: se deja salir el aviso de cierre antes de soltar la sesión (invalidateAndCancel lo
        // cortaba a veces y ElevenLabs lo anotaba como corte anormal, 1006, aunque hubiera colgado la app).
        // Guardia 20-nov-2026: en segundo plano iOS suspendía la app antes de que saliera ese aviso (ElevenLabs veía 1006):
        // se pide un momento para que salga.
        interrumpidaDesde = nil; corteEnInterrupcion = nil; interrupcionALaVista = false; interrupcionConRuta = false
        if ws != nil, UIApplication.shared.applicationState == .background { pedirTiempoFondo() }
        if tareaFondo != .invalid { soltarTiempoFondo(tras: LlamadaContinua.tiempoCierre) }
        ws?.cancel(with: .normalClosure, reason: nil); ws = nil
        local?.parar(); local = nil
        sesionURL?.finishTasksAndInvalidate(); sesionURL = nil
        AudioLlamada.shared.termino()   // suelta el micrófono o la bocina que pidió la llamada
        player.stop()
        if (modoAnillo || unRato) && engine.isRunning { player.play() }   // el micrófono sigue listo para el próximo doble toque
        else { engine.inputNode.removeTap(onBus: 0); if engine.isRunning { engine.stop() } }
        // La señal de salida suena siempre, igual que la de entrada (también en conferencia): así se sabe que Alma colgó
        // o se desconectó (Juan, 16-nov-2026, Hub #575).
        if !avisoSonando { campanas["grabado"]?.stop() }   // colgó mientras sonaba el saludo grabado: se calla
        grabadoSono = false; finGrabado = .distantPast
        if habia { if !avisoSonando { sonido("alma-fin") }; fichaLista = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.buscarAvisos() } }
        estado = .apagada
        // Guardia 11-dic-2026 (Hub #1543): tras hablar con Claudio no subió ni el cierre; los pasos van al colgar, con tiempo de fondo.
        if habia {
            var bt = UIBackgroundTaskIdentifier.invalid
            bt = UIApplication.shared.beginBackgroundTask(withName: "pasos al colgar") { UIApplication.shared.endBackgroundTask(bt); bt = .invalid }
            buscarAvisos { if bt != .invalid { UIApplication.shared.endBackgroundTask(bt); bt = .invalid } }
        }
        if agente != .alma { agente = .alma }   // colgó con Claudio: vuelve el halo de Alma (después de «apagada»: la página ya cerró la llamada)
        if modoAnillo || unRato { quedarLista(); DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.fichaLista = nil; self?.precargarSiToca() } }
        else { apagar() }
        // la llamada larga terminó: queda el modo conferencia, escuchando hasta que digan «Alma»
        if pasarAConferencia && !Conferencia.shared.activa {
            paso("La llamada larga pasó al modo conferencia")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { Conferencia.shared.encender(contexto: charla, por: .llamada) }   // si en 7 min nadie dice «Alma», se apaga
        }
    }

    // MARK: - Hablar con Claudio (Hub #550)

    /// Alma dijo «te paso con Claudio» (o Claudio «te paso con Alma»). Mientras termina esa frase se pide al Hub la
    /// conversación nueva; cuando las dos cosas están, se cambia el socket sin colgar: el micrófono y el audio siguen.
    /// Si el Hub no la da, sigue quien estaba y lo dice en una frase.
    private func cambiarAgente(_ nuevo: AgenteVoz, motivo: String) {
        guard !cambiando, estado == .hablando, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"),
              let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        cambiando = true; dichoEnCambio = []; callarEnCambio = false
        let llamada = inicioLlamada, pedido = Date()
        paso("Cambiando a " + nuevo.nombre)
        var ficha: [String: Any]?, error: String?
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 15
        r.httpBody = try? JSONSerialization.data(withJSONObject: AgenteVoz.pedido(nuevo, token: token, sesion: sesion, motivo: motivo, deClaudio: nuevo == .alma ? (idClaudio ?? "") : ""))
        URLSession.shared.dataTask(with: r) { data, _, err in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                if let j, (j["ok"] as? Bool) == true, j["signed_url"] is String { ficha = j }
                else { error = (j?["error"] as? String) ?? err?.localizedDescription ?? "sin respuesta del Hub" }
            }
        }.resume()
        Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] t in
            guard let self, self.inicioLlamada == llamada, self.estado == .hablando else { t.invalidate(); return }   // colgó: terminar() ya lo dejó en cero
            if let e = error {
                t.invalidate(); self.cambiando = false; self.callarEnCambio = false; self.paso("No se pudo cambiar a " + nuevo.nombre + ": " + e)
                self.mandar(["type": "contextual_update", "text": "No se pudo " + (nuevo == .claudio ? "pasar con Claudio" : "volver con Alma") + ": " + e + ". Díselo a Juan en una frase y sigue tú."])
                return
            }
            guard let f = ficha, AgenteVoz.listo(finVoz: self.finVozAlma, pedido: pedido, ahora: Date()) else { return }
            t.invalidate()
            // Solo voz local (Juan, 19-nov-2026): sin Claudio local no se abre su agente de ElevenLabs; sigue Alma y dice qué falta.
            if nuevo == .claudio, let falta = ClaudioLocal.falta(f) {
                self.cambiando = false; self.callarEnCambio = false; self.paso("Claudio local no está listo: sigue Alma, sin ElevenLabs (" + falta + ")")
                self.mandar(["type": "contextual_update", "text": "No se pudo pasar con Claudio: Claudio solo habla con voz local y ahora no está lista. Díselo a Juan en una frase: «" + falta + "» y sigue tú."])
                return
            }
            self.reconectar(nuevo, ficha: f)
        }
    }

    /// Alma volvió de Claudio y dijo su frase de cierre: si Juan no dice nada, la app cuelga sola (AgenteVoz.cuelgaTrasVuelta).
    /// Es un reloj aparte: no toca el cierre por silencio de la conferencia ni del Modo calle.
    private func cerrarTrasVuelta() {
        let llamada = inicioLlamada, desde = Date()
        paso("Alma cerró lo de Claudio: cuelga si no dices nada")
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self, self.inicioLlamada == llamada, self.agente == .alma, self.estado == .hablando || self.estado == .conectando else { t.invalidate(); return }
            if let j = self.juanDijo, j >= desde { t.invalidate(); self.paso("Seguiste hablando: la llamada sigue"); return }
            guard AgenteVoz.cuelgaTrasVuelta(desde: desde, finVoz: self.finVozAlma, juanHablo: self.juanDijo, ahora: Date()) else { return }
            t.invalidate(); self.motivoFin = "volvió de Claudio y Alma cerró la interacción"; self.terminar()
        }
    }

    /// Despedida única (DespedidaUnica): Alma se despidió. Si Juan no dice nada nuevo en `DespedidaUnica.tras` segundos desde
    /// que su voz terminó, la app cuelga aunque Alma no haya usado end_call. Si Juan sigue con algo nuevo, la llamada sigue.
    /// Guardia 23-nov-2026: también en conversación continua (calle, conferencia, llamada larga): ahí corta a los
    /// `DespedidaUnica.trasContinua` s sin esperar respuesta. Una cortesía de Juan («gracias») no la deja abierta, y una
    /// segunda despedida no suena (agent_response). `ultimaDespedida` dura toda la conversación de ElevenLabs.
    private var despedidaDesde: Date?, ultimaDespedida: Date?
    /// La última vez que Juan dijo algo nuevo (lo que no es solo una cortesía).
    private var juanSiguio: Date?
    /// ¿La despedida corta rápido? Calle, conferencia o la que abrió un aviso (tiemposCierre), y la llamada larga.
    private var despedidaContinua: Bool { tiemposCierre != nil || aConferencia }
    /// `porEndCall`: Alma usó end_call (guardia 23-nov-2026, tarde): la app corta en cuanto termina su voz, aunque Juan hable
    /// (ElevenLabs ya está colgando). Además, siempre queda el respaldo final (`vigilarDespedida`).
    private func cerrarTrasDespedida(porEndCall: Bool = false) {
        let llamada = inicioLlamada, desde = Date(), continua = despedidaContinua
        let vigilada = despedidaDesde.map { desde.timeIntervalSince($0) < 30 } ?? false
        if porEndCall, vigilada { endCallVisto = true; return }   // ya se vigila esta despedida: solo se marca
        let yaColgo = endCallVisto && vigilada   // el end_call llegó antes que el texto de su despedida
        despedidaDesde = desde; ultimaDespedida = desde; endCallVisto = porEndCall || yaColgo
        let espera = continua ? DespedidaUnica.trasContinua : DespedidaUnica.tras
        paso((porEndCall ? "Alma usó end_call" : "Alma se despidió") + String(format: ": cuelga si no dices nada en %.1f s", espera) + (continua ? " (conversación continua)" : ""))
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] t in
            guard let self, self.despedidaDesde == desde, self.inicioLlamada == llamada, self.despideAlma,
                  self.estado == .hablando || self.estado == .conectando else { t.invalidate(); return }
            let colgo = self.endCallVisto
            if !colgo, let j = self.juanSiguio, j >= desde { t.invalidate(); self.despedidaDesde = nil; self.paso("Hablaste tras la despedida: la llamada sigue"); return }
            guard DespedidaUnica.cuelga(desde: desde, finVoz: self.finVozAlma, juanHablo: colgo ? nil : self.juanSiguio, vozJuan: colgo ? Date.distantPast : self.sonidoCalle,
                                        trabajando: colgo ? false : self.herramienta, ahora: Date(), continua: continua) else { return }
            t.invalidate(); self.despedidaDesde = nil
            self.cortarPorDespedida(colgo ? "Alma usó end_call: la app cortó al terminar su voz" : String(format: "Alma se despidió y no hubo nada nuevo en %.1f s", espera))
        }
        vigilarDespedida(desde: desde, llamada: llamada)
    }
    /// Alma usó end_call en esta despedida (ElevenLabs ya cuelga): nada de Juan la deja abierta.
    private var endCallVisto = false

    /// Respaldo final de la despedida (guardia 23-nov-2026, tarde): un reloj aparte, que no depende de quién habla ni de las
    /// otras guardias del reloj de arriba. `DespedidaUnica.forzado` s después de que la voz de Alma terminó, si la misma
    /// llamada sigue viva y Juan no dijo nada nuevo (o Alma usó end_call), la cierra a la fuerza. Vigila hasta 60 s.
    private func vigilarDespedida(desde: Date, llamada: Date) {
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self, self.inicioLlamada == llamada, self.estado == .hablando || self.estado == .conectando,
                  Date().timeIntervalSince(desde) < 60 else { t.invalidate(); return }
            guard let u = self.ultimaDespedida, u >= desde else { t.invalidate(); return }   // terminó o empezó otra conversación
            if u > desde { t.invalidate(); return }   // hubo otra despedida: la vigila su propio reloj
            if !self.endCallVisto, let j = self.juanSiguio, j >= desde { t.invalidate(); return }   // Juan siguió: la llamada sigue
            let ahora = Date(), sono = self.finVozAlma > desde
            guard sono ? ahora.timeIntervalSince(self.finVozAlma) >= DespedidaUnica.forzado
                       : ahora.timeIntervalSince(desde) >= DespedidaUnica.tope else { return }
            t.invalidate()
            self.paso("Respaldo de la despedida: la llamada seguía viva tras la despedida; se cierra a la fuerza")
            self.cortarPorDespedida("respaldo final de la despedida (seguía abierta)")
            if self.estado == .hablando || self.estado == .conectando {   // nada la cerró: se suelta el socket a mano
                self.motivoFin = "respaldo final de la despedida (cierre forzado)"; self.terminar()
            }
        }
    }

    /// Corta la conversación de ElevenLabs tras la despedida: en conversación continua sin despedida extra ni error (vuelve
    /// a escuchar «Alma»); en la llamada larga pasa al modo conferencia; en una llamada normal, cuelga. Nunca se reabre.
    private func cortarPorDespedida(_ motivo: String) {
        guard estado == .hablando || estado == .conectando else { return }
        despedidaDesde = nil
        motivoFin = motivo
        if tiemposCierre != nil { colgarCalle(.cierre) } else { terminar() }
    }

    /// Cierra el socket de quien estaba (sin la señal de fin ni apagar el micrófono) y abre el del otro agente.
    private func reconectar(_ nuevo: AgenteVoz, ficha: [String: Any]) {
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; aConferencia = false
        relojEspera?.invalidate(); relojEspera = nil; herramienta = false
        let viejo = ws, viejaSesion = sesionURL
        ws = nil; sesionURL = nil
        viejo?.cancel(with: .normalClosure, reason: nil); viejaSesion?.finishTasksAndInvalidate()
        local?.parar(); local = nil   // Claudio local se va: vuelve Alma
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        inicioEnviado = false; antesDeFicha = []; colaVoz = []; vaciarTurnoAbierto(); topeCola = VozNativa.topeColaBase; reenviando = false; sono = false; sinVozPregunta = false; filtro = FiltroVoz(); encargoDesde = nil; eventoSonando = nil; karaokeVaciar(true)
        habloYoDesde = nil; habloYoCallo = false
        idLlamada = nil; idClaudio = nil; reglasTarjeta.terminar(); publicarTarjeta()   // vuelve Alma: el Panel de Claudio se quita
        volviendo = nuevo == .alma
        agente = nuevo
        VozID.shared.nuevaLlamada()
        estado = .conectando
        cambiando = false; callarEnCambio = false
        if nuevo != .claudio { dichoEnCambio = [] }
        paso("Conectando con " + nuevo.nombre)
        conectar(agente: ficha["agent_id"] as? String ?? "", ficha: ficha)
    }

    // MARK: - Tarjeta de la llamada (#446 T2)

    /// ¿Juan ve la pantalla? Con el teléfono bloqueado o en el Modo calle, no (la tarjeta queda en el chat). En el modo
    /// conferencia con la app a la vista, sí (Juan, 13-nov-2026).
    private var pantallaVisible: Bool {
        ReglasTarjeta.pantallaVisible(appActiva: UIApplication.shared.applicationState == .active, calle: desdeCalle)
    }

    /// La secretaria contestó: si el Hub armó una tarjeta, se pide y se pinta. Se reintenta una vez a los 1.5 s.
    private func pedirTarjeta(intento: Int) {
        guard pantallaVisible, let id = idLlamada, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"),
              let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 12
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozTarjeta", "conv_id": id, "token": token, "session": sesion])
        let llamada = inicioLlamada
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let t = (j?["tarjeta"] as? [String: Any]).flatMap { TarjetaVoz($0) }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.estado == .hablando else { return }
                guard let t else {
                    if intento == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.pedirTarjeta(intento: 1) } }
                    return
                }
                let d = self.reglasTarjeta.recibir(t, pantalla: self.pantallaVisible)
                if d == .igual { return }   // la misma que ya se ve
                self.paso("Tarjeta de la llamada: " + t.tipo + (d == .mostrar ? "" : " (sin pantalla: queda en el chat)"))
                if d == .mostrar { self.publicarTarjeta() }
            }
        }.resume()
    }

    /// Tarjeta de cada turno (Juan, 24-nov-2026: «mostrar información SIEMPRE, relevante a la conversación»): con cada
    /// respuesta de Alma (ElevenLabs o la voz local) se pide vozTurno; el Hub arma sin IA el tablero de lo que se habla (o
    /// deja el que está, o el reposo) y aquí se pinta como el de la secretaria. Al iPad le llega al momento por la red de
    /// cerca (Retransmision), aunque aquí la pantalla esté bloqueada; el Hub también se lo deja (vivo.js).
    private func pedirTarjetaTurno(_ texto: String) {
        guard let cuerpo = turnoTarjeta.alma(texto, conClaudio: agente == .claudio), let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"),
              let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var b: [String: Any] = ["hub": 1, "action": "vozTurno", "conv_id": idLlamada ?? "", "token": token, "session": sesion]
        cuerpo.forEach { b[$0.key] = $0.value }
        if local?.hibrida == true { b["hibrida"] = true }   // turnos con tarjeta, por modelo (Hub vozhibrida.js)
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 12
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        let llamada = inicioLlamada
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            guard let crudo = j?["tarjeta"] as? [String: Any], let t = TarjetaVoz(crudo) else { return }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.estado == .hablando, self.agente == .alma else { return }
                if (j?["nueva"] as? Bool) == true { Retransmision.shared.tarjeta(crudo) }   // el iPad, al momento
                let d = self.reglasTarjeta.recibir(t, pantalla: self.pantallaVisible)
                if d == .mostrar { self.paso("Tarjeta del turno: " + t.tipo); self.publicarTarjeta() }
            }
        }.resume()
    }

    // MARK: - Panel de Claudio (Hub #550, apps-script/claudiopanel.js)

    /// Con Claudio, la pantalla muestra lo que hace desarrollo: al entrar, la lista de trabajos; después de cada herramienta de
    /// Claudio, lo que ella dejó (la lista o el trabajo del que se habla). Se pinta como la tarjeta (tipo «claudio»): se queda
    /// y lo reemplaza el siguiente; al volver con Alma o al colgar se quita. Solo con la pantalla a la vista; el Hub lo da
    /// solo al administrador principal (acción vozClaudioPanel con su sesión). Se reintenta una vez a los 2 s.
    private func pedirPanelClaudio(intento: Int) {
        guard agente == .claudio, pantallaVisible, let id = idClaudio, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"),
              let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 20
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozClaudioPanel", "conv_id": id, "token": token, "session": sesion])
        let llamada = inicioLlamada
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let t = (j?["panel"] as? [String: Any]).flatMap { TarjetaVoz($0) }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.agente == .claudio, self.idClaudio == id, self.estado == .hablando else { return }
                guard let t, t.tipo == "claudio" else {
                    if intento == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.pedirPanelClaudio(intento: 1) } }
                    return
                }
                if self.reglasTarjeta.recibir(t, pantalla: self.pantallaVisible) == .mostrar { self.paso("Panel de Claudio: " + t.titulo); self.publicarTarjeta() }
            }
        }.resume()
    }

    /// La página del inicio avisa que Juan respondió tocando una opción del panel (ya salió por el camino de Pendientes):
    /// Claudio lo sabe en esta conversación y el panel se pide otra vez. { hacer: "respondio", nombre, texto }
    func panelClaudio(_ d: [String: Any]) {
        guard agente == .claudio, estado == .hablando, (d["hacer"] as? String) == "respondio" else { return }
        let nombre = String((d["nombre"] as? String ?? "").prefix(80)), texto = String((d["texto"] as? String ?? "").prefix(200))
        if !texto.isEmpty {
            let quien = nombre.isEmpty ? "un trabajo" : nombre
            mandar(["type": "contextual_update", "text": "Juan respondió en pantalla a la pregunta de «\(quien)»: «\(texto)». Ya le llegó a desarrollo; no se la vuelvas a preguntar."])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.pedirPanelClaudio(intento: 1) }
    }

    /// Lo que Juan toca en la tarjeta (LlamadaVista o la página del inicio): toque · detalle · abrir · plegar · conv · llamar · whatsapp.
    func tarjetaAccion(_ hacer: String) {
        switch hacer {
        case "toque": return   // la página lo manda cada 12 s (para las apps de antes, que la encogían a los 20 s); ya no cuenta
        case "detalle": reglasTarjeta.detalle()
        case "abrir": reglasTarjeta.abrir()
        case "plegar": reglasTarjeta.plegar()
        case "conv":   // abre la conversación en el navegador de la app; la llamada sigue
            guard let c = tarjeta?.conv, !c.isEmpty, let q = c.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let u = URL(string: "https://hub.spacioam.com/index.html?conv=" + q) else { return }
            reglasTarjeta.plegar()
            NotificationCenter.default.post(name: .abrirDesdeTarjeta, object: u)
        case "llamar", "whatsapp":   // ya preguntó «¿Cuelgo a Alma?» y dijo que sí
            guard let t = tarjeta else { return }
            let u = hacer == "llamar" ? URL(string: "tel:" + t.tel.filter { $0.isNumber || $0 == "+" }) : URL(string: "https://wa.me/" + t.wa.filter { $0.isNumber })
            guard let u, !(hacer == "llamar" ? t.tel : t.wa).isEmpty else { return }
            colgar()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { UIApplication.shared.open(u) }
            return
        default: return
        }
        publicarTarjeta()
    }

    /// Solo si algo cambió: LlamadaVista (lo publicado) y la página del inicio (AlmaVoz.evento «tarjeta»).
    private func publicarTarjeta() {
        let t = reglasTarjeta.actual, v = reglasTarjeta.vista
        guard t != tarjeta || v != tarjetaVista else { return }
        tarjeta = t; tarjetaVista = v
        emitir(["tipo": "tarjeta", "vista": v.rawValue, "tarjeta": t.map { $0.crudo as Any } ?? NSNull()])
        if let t = t, v == .abierta { Retransmision.shared.tarjeta(t.crudo) }   // y al iPad por la red de cerca (Hub tarjetaturno.js)
    }

    /// Juan bloquea el teléfono o vuelve a la app a media llamada: el Hub lo sabe antes de la próxima respuesta (con la
    /// pantalla bloqueada Alma lee los datos en voz alta y la tarjeta queda solo en el chat).
    private func vigilarPantalla() {
        avisoPantalla.forEach { NotificationCenter.default.removeObserver($0) }
        let nc = NotificationCenter.default
        avisoPantalla = [
            nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.avisarPantalla() },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.avisarPantalla() },
            // Minimizada (Juan, 10-dic-2026): al irse al fondo, al volver y cuando otra app empieza o deja de sonar.
            nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.revisarMinimizada() },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.revisarMinimizada() },
            nc.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main) { [weak self] _ in self?.revisarMinimizada() }
        ]
        revisarMinimizada()   // la llamada pudo empezar ya con la app al fondo (el anillo, la pantalla bloqueada)
    }

    // MARK: - Alma minimizada (Juan, 10-dic-2026; MinimizadaReglas.swift)

    /// ¿Entra o sale de minimizada? ¿Baja o sube el video? Mientras la app esté al fondo en una llamada (o falte devolver la
    /// sesión de la llamada), se vuelve a mirar cada 0,5 s: el video puede empezar después de minimizar.
    private func revisarMinimizada() {
        let activa = UIApplication.shared.applicationState == .active, hablando = estado == .hablando
        if minimizada {
            if MinimizadaReglas.sale(appActiva: activa, hablando: hablando) { salirMinimizada() }
        } else if MinimizadaReglas.entra(appActiva: activa, hablando: hablando, calle: desdeCalle, conferencia: conferencia != nil, otraSuena: VozNativa.otraAppSuena) {
            entrarMinimizada()
        }
        if hablando { _ = ajustarOtras() }
        let sigue = hablando && (!activa || minimizada || bajandoOtras != nil)
        if sigue, relojMinimizada == nil {
            relojMinimizada = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.revisarMinimizada() }
        } else if !sigue {
            relojMinimizada?.invalidate(); relojMinimizada = nil
        }
    }

    private func entrarMinimizada() {
        minimizada = true
        paso("App minimizada con otra app sonando: Alma se porta como en conferencia (sin «¿sigues ahí?», contesta solo lo que va para ella)")
        mandar(["type": "contextual_update", "text": MinimizadaReglas.notaEntra])
        coro.corta(); coro.permitido = false   // la música de espera no suena encima del video
    }

    private func salirMinimizada() {
        minimizada = false
        guard estado == .hablando else { return }
        paso("La app volvió a la vista: Alma sigue como siempre")
        mandar(["type": "contextual_update", "text": MinimizadaReglas.notaSale])
        coro.permitido = local == nil && SoloTextoReglas.suena(modoTexto)
    }

    /// Baja o sube el audio de las otras apps (el video) solo entre turnos completos: baja justo antes de que suene Alma y
    /// sube tras 1,5 s de silencio; fuera de minimizada, vuelve a lo que puso la llamada. Sin setActive (con la app al fondo
    /// iOS no deja volver a abrir el micrófono) y nunca a media voz de Alma. `almaVa`: el primer trozo de su voz acaba de
    /// llegar. true: acaba de bajar las otras apps.
    @discardableResult
    private func ajustarOtras(almaVa forzar: Bool = false) -> Bool {
        guard estado == .hablando, let base = opcionesLlamada else { return false }
        let b = AudioCalle.desde(ios: base)
        guard MinimizadaReglas.puedeTocar(b) else { return false }   // la sesión del anillo (no se mezcla): no se toca
        let original = b.contains(.bajarOtras), ahora = Date()
        let va = forzar || MinimizadaReglas.almaVa(ahora: ahora, finVozAlma: finVozAlma, textoAlma: textoAlmaCoro, aviso: avisoEnLlamadaEn)
        let quiere = MinimizadaReglas.bajarOtras(minimizada: minimizada, almaVa: va, silencioAlma: ahora.timeIntervalSince(finVozAlma), original: original)
        guard MinimizadaReglas.aplicar(quiere: quiere, bajando: bajandoOtras ?? original, ultimoCambio: cambioOtras, ahora: ahora), let q = quiere else { return false }
        let vuelve = !minimizada && q == original   // fuera de minimizada: exactamente las opciones de la llamada
        cambioOtras = ahora
        do {
            try SesionAudio.poner(.llamada, opciones: vuelve ? base : AudioCalle.ios(MinimizadaReglas.opciones(b, bajar: q)))
            bajandoOtras = vuelve ? nil : q
            paso(vuelve ? "La sesión de la llamada vuelve a lo de siempre" : q ? "Minimizada: el video baja mientras Alma habla" : "Minimizada: el video vuelve a su volumen")
            return q
        } catch {
            // Sin reintentos en esta llamada: cada intento sería otro cambio de la sesión (y otro posible corte).
            paso("Minimizada: no pude " + (q ? "bajar" : "subir") + " el video (\((error as NSError).code)); ya no lo toco en esta llamada")
            opcionesLlamada = nil; bajandoOtras = nil
            return false
        }
    }
    private func avisarPantalla() {
        guard estado == .hablando, let id = idLlamada, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"),
              let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozPantalla", "conv_id": id, "visible": pantallaVisible, "token": token, "session": sesion])
        URLSession.shared.dataTask(with: r).resume()
    }

    // MARK: - Sueño del Modo calle

    /// Cada medio segundo, en una llamada que abrió el Modo calle (o un aviso, Hub #509 T4): ¿ya hay que colgar? (las reglas, en SuenoCalle).
    private func vigilarCalle() {
        vigiaCalle?.invalidate()
        vozJuanCalle = .distantPast; sonidoCalle = .distantPast; sonidoDesdeCalle = .distantPast
        vigiaCalle = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard self.estado == .hablando, let tc = self.tiemposCierre else { t.invalidate(); if self.vigiaCalle === t { self.vigiaCalle = nil }; return }
            guard SoloTextoReglas.cuelgaPorSilencio(self.modoTexto, enChat: self.enChat, mudo: self.mudo) else { return }   // modo chat, solo texto o mudo con la pantalla a la vista: no se cuelga sola
            let m = SuenoCalle.Momentos(conectada: self.conectadaDesde, finVozAlma: self.finVozAlma, vozJuan: self.vozJuanCalle,
                                        sonido: self.sonidoCalle, herramientaDesde: self.herramientaDesde, finHerramienta: self.finHerramienta,
                                        sonidoDesde: self.sonidoDesdeCalle)
            let espera = self.atenderSinRespuesta()
            if self.estado != .hablando { return }   // se reabrió: la vigía vuelve a empezar al conectar
            let encargo = self.encargoEnEspera && EncargoEsperaReglas.sostieneLlamada(desde: self.encargoDesde, ahora: Date())   // Decisión 054 (encargo en espera)
            if self.encargoEnEspera, !encargo, self.encargoTopeAvisado != self.encargoDesde {
                self.encargoTopeAvisado = self.encargoDesde
                self.paso(String(format: "El encargo pasó de %.0f min: la llamada vuelve a su regla y el resultado llega como aviso", EncargoEsperaReglas.sostiene / 60))
            }
            if let motivo = SuenoCalle.decidir(m, ahora: Date(), silencio: tc.silencio, tope: tc.tope, ruido: tc.ruido, pausa: tc.pausa, duro: tc.duro,
                                               dictado: tc.dictado, juanEspera: espera, encargo: encargo) { self.colgarCalle(motivo) }
        }
    }

    /// El turno de Juan al que ya se le mandó el recordatorio, cuándo, y la última vez que Alma usó skip_turn.
    private var recordadoTurno: Date?, recordadoEn = Date.distantPast, saltoTurno = Date.distantPast
    /// Guardia 20-nov-2026 (LlamadaContinua.sinRespuesta): Juan le contestó a Alma y ella no responde. La app no cuelga:
    /// a los 10 s le recuerda a Alma y a los 20 s reabre la conversación con lo último dicho. Si tras el recordatorio Alma usó
    /// skip_turn (decidió que no era para ella; en una reunión pasa), la conversación está viva: no se reabre. true: Alma le
    /// debe la respuesta (no se cierra todavía).
    private func atenderSinRespuesta() -> Bool {
        guard agente == .alma, local == nil, !pausada, !cambiando, finVozAlma <= Date() else { return false }   // Alma habla ahora: ya respondió
        let hizo: [Date?] = [respuestaVoz, herramientaDesde, finHerramienta == .distantPast ? nil : finHerramienta]
        let respondio = hizo.compactMap { $0 }.max()   // lo último que hizo Alma: responder o usar una herramienta
        guard let s = LlamadaContinua.sinRespuesta(juan: turnoJuan, respondio: respondio, alma: max(conectadaDesde, finVozAlma),
                                                   palabras: palabrasTurnoJuan, ahora: Date(), recordado: turnoJuan != nil && recordadoTurno == turnoJuan,
                                                   puedeReabrir: reabiertas < LlamadaContinua.maxReabrir && saltoTurno < recordadoEn,
                                                   herramienta: herramienta) else { return false }   // una herramienta corre: Alma está atendiendo
        switch s {
        case .esperar: break
        case .recordar:
            recordadoTurno = turnoJuan; recordadoEn = Date()
            paso(String(format: "Alma no respondió a Juan en %.0f s: se lo recuerdo (la llamada no se cierra)", LlamadaContinua.recordarTras))
            mandar(["type": "user_message", "text": LlamadaContinua.recordatorio])
        case .reabrir:
            paso(String(format: "Alma sigue sin responder a Juan a los %.0f s: reabro la conversación con lo último dicho", LlamadaContinua.reabrirTras))
            textoInicial = LlamadaContinua.pedidoTrasCorteEsperando
            reabrir(por: "Alma no respondió a Juan", frase: "", porClaudio: false)
        }
        return true
    }

    /// Cuelga la llamada del Modo calle sin despedida (solo el sonido de fin): el Modo calle vuelve a esperar «Alma».
    private func colgarCalle(_ m: SuenoCalle.Motivo) {
        guard estado == .hablando || estado == .conectando else { return }
        let hablando = m != .cierre && Date().timeIntervalSince(sonidoCalle) < SuenoCalle.pausaDura   // cerró con alguien sonando
        paso(LlamadaContinua.pasoCierre(m.rawValue, calle: desdeCalle, conferencia: conferencia != nil, hablando: hablando))
        motivoCalle = m
        terminar()
    }

    // MARK: - Si iOS interrumpe el audio a media llamada (guardia 20-nov-2026, LlamadaContinua.esperaInterrupcion)

    /// Otra app tomó el audio (conferencia, Modo calle o, desde el 18-dic-2026, una llamada normal con la app a la vista o con
    /// cambio de ruta): la llamada no cuelga; espera a que iOS lo devuelva.
    private func esperarInterrupcion() {
        guard interrumpidaDesde == nil else { return }
        let desde = Date(), llamada = inicioLlamada
        interrumpidaDesde = desde
        pedirTiempoFondo()   // en segundo plano, sin esto iOS suspende la app y el socket se cae (1006)
        paso(String(format: "Otra app tomó el audio: la llamada sigue y espero hasta %.0f s a que vuelva", LlamadaContinua.esperaInterrupcion))
        DispatchQueue.main.asyncAfter(deadline: .now() + LlamadaContinua.esperaInterrupcion) { [weak self] in
            guard let self, self.interrumpidaDesde == desde, self.inicioLlamada == llamada else { return }
            // Guardia 2-dic-2026 (el Bluetooth del carro): la interrupción vino con un cambio de ruta y iOS nunca avisó que
            // terminó. Sin llamada de teléfono se intenta volver una vez antes de colgar (LlamadaContinua.volverAlCambiarRuta).
            // Guardia 18-dic-2026: en una llamada normal con la app a la vista también se intenta una vez (LlamadaContinua.intentaVolverAlVencer).
            let telefono = CXCallObserver().calls.contains { !$0.hasEnded }
            let conRuta = self.interrupcionConRuta || LlamadaContinua.volverAlCambiarRuta(cambioRuta: self.cambioRuta?.cuando, interrumpida: desde, telefono: telefono)
            if LlamadaContinua.intentaVolverAlVencer(continua: self.tiemposCierre != nil, aLaVista: self.interrupcionALaVista, pegadaARuta: conRuta, telefono: telefono) {
                self.paso(String(format: "iOS no devolvió el audio en %.0f s: intento tomarlo una vez", LlamadaContinua.esperaInterrupcion) + (conRuta ? " (vino con un cambio de salida)" : " (app a la vista)"))
                do { try SesionAudio.activar(.llamada); self.volverTrasInterrupcion(); return }
                catch { self.paso("No pude tomar el audio otra vez (\((error as NSError).code))") }
            }
            self.interrumpidaDesde = nil; self.corteEnInterrupcion = nil
            self.paso(String(format: "iOS no devolvió el audio en %.0f s", LlamadaContinua.esperaInterrupcion))
            self.cortarTrasInterrupcion()   // terminar() cierra el socket con 1000 y deja tiempo para que salga
            self.soltarTiempoFondo(tras: LlamadaContinua.tiempoCierre)
        }
    }

    /// iOS devolvió el audio: el micrófono y la voz se vuelven a abrir y sigue la misma conversación. Si la conexión se cayó
    /// mientras tanto, se reabre (LlamadaContinua.trasCorte con interrumpida).
    /// Si el audio no vuelve: la conferencia y el Modo calle cuelgan con su cierre (colgarCalle); la llamada normal con el
    /// error de siempre (guardia 18-dic-2026).
    private func cortarTrasInterrupcion() {
        interrupcionALaVista = false; interrupcionConRuta = false
        if tiemposCierre != nil { colgarCalle(.corte) } else { fallo("Otra app o una llamada tomó el audio.") }
    }

    private func volverTrasInterrupcion() {
        guard let desde = interrumpidaDesde else { return }
        interrumpidaDesde = nil; interrupcionALaVista = false; interrupcionConRuta = false
        let caido = corteEnInterrupcion; corteEnInterrupcion = nil
        guard estado == .hablando || estado == .conectando else { soltarTiempoFondo(tras: 0); return }
        do { try prepararMotor() } catch {
            falloMicrofono = Date()
            paso("Volvió el audio pero no pude abrir el micrófono (\((error as NSError).code))")
            cortarTrasInterrupcion(); return
        }
        ultimaVoz = Date(); finVozAlma = Date()
        asegurarSalida(String(format: "Volvió el audio a los %.0f s", Date().timeIntervalSince(desde)))
        soltarTiempoFondo(tras: 0)
        if let m = caido { corte(m, trasInterrupcion: true) } else { paso("La llamada sigue donde iba") }
        // Voz local (voz de respaldo, Maricarmen, Claudio local): lo que dijo mientras iOS tenía el audio no sonó; lo repite
        // y vuelve a escuchar con un dictado nuevo (guardia 20-nov-2026, Maricarmen).
        local?.trasInterrupcion(desde: desde)
    }

    private func pedirTiempoFondo() {
        guard tareaFondo == .invalid else { return }
        var id = UIBackgroundTaskIdentifier.invalid
        id = UIApplication.shared.beginBackgroundTask(withName: "alma.llamada") { [weak self] in   // se acabó el tiempo: se suelta ya
            if self?.tareaFondo == id { self?.tareaFondo = .invalid }
            UIApplication.shared.endBackgroundTask(id)
        }
        tareaFondo = id
    }
    private func soltarTiempoFondo(tras: TimeInterval) {
        let t = tareaFondo
        guard t != .invalid else { return }
        tareaFondo = .invalid
        DispatchQueue.main.asyncAfter(deadline: .now() + tras) { UIApplication.shared.endBackgroundTask(t) }
    }

    // MARK: - Pausa

    private func pausar(remota: Bool = false) {
        pausaRemotaEn = remota ? Date() : nil
        pausada = true; avisar(); paso("Pausa · Alma espera")
        mandar(["type": "contextual_update", "text": "PAUSA: Juan tocó el anillo para pausar (está pensando o lo interrumpieron). No hables ni respondas hasta que retome."])
        sonido("alma-fin"); infoBloqueo("En pausa · dos toques para seguir")
        let w = DispatchWorkItem { [weak self] in self?.pausaVencida() }
        pausaT = w; DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: w)
    }
    private func reanudar() {
        pausaT?.cancel(); pausaT = nil; pausada = false; pausaRemotaEn = nil; avisar(); ultimaVoz = Date(); paso("Sigue la conversación")
        mandar(["type": "contextual_update", "text": "SIGUE: Juan retomó; sigue escuchando donde iba."])
        sonido("alma-inicio"); infoBloqueo("Te escucho · dos toques para pausar")
    }
    /// 25 s en pausa: lo dicho se toma como enviado. Alma responde y la conversación se cierra sola al terminar.
    private func pausaVencida() {
        guard estado == .hablando, pausada else { return }
        paso("Pausa larga · Alma responde a lo dicho y cierra")
        cerrarTrasRespuesta = true; desdeCierre = Date()
        mandar(["type": "user_message", "text": "(Terminé de hablar. Responde ahora, breve, a lo que te pedí; si ya no hay nada pendiente, despídete en una frase.)"])
        infoBloqueo("Alma te responde…")
    }

    // MARK: - Más rápido: la ficha pedida de antemano

    /// La ficha guardada ya no sirve (entró un archivo en órbita): se pide otra, así la próxima llamada lo lleva.
    func fichaVieja() { DispatchQueue.main.async { self.fichaLista = nil; self.precargarSiToca() } }

    /// También mientras escucha el Modo Inicio o la conferencia, y con la app abierta: así, al despertarla, no espera al Hub.
    /// alSalir: la app acaba de pasar a segundo plano (guardia 2-dic-2026): se pide igual, con un rato de iOS para terminar.
    func precargarSiToca(alSalir: Bool = false) {
        let escucha = alSalir || Conferencia.shared.activa || EscuchaInicio.shared.escuchando || UIApplication.shared.applicationState == .active
        guard modoAnillo || unRato || escucha, !pidiendoFicha, estado == .lista || estado == .apagada else { return }
        if let f = fichaLista, Date().timeIntervalSince(f.t) < 480 { return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        pidiendoFicha = true
        var tarea = UIBackgroundTaskIdentifier.invalid
        if alSalir { tarea = UIApplication.shared.beginBackgroundTask(withName: "alma.ficha") { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid } }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        var pedido = AgenteVoz.pedido(.alma, token: token, sesion: sesion)   // con «claudio»: esta app sabe pasar a Claudio
        pedido["ligero"] = true   // pedida de antemano: en voz_traza del Hub solo entra si fue lenta (ficha_app_antes)
        r.httpBody = try? JSONSerialization.data(withJSONObject: pedido)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            DispatchQueue.main.async {
                if tarea != .invalid { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid }
                guard let self else { return }; self.pidiendoFicha = false
                guard let d = data, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["ok"] as? Bool) == true, j["agent_id"] is String else { return }
                self.fichaLista = (j, Date())
            }
        }.resume()
    }

    // MARK: - Avisos (notificaciones) y lista «un rato»

    /// El Modo calle, al encenderse: pregunta ya por avisos (no espera la próxima vuelta de 45 s).
    func buscarAvisosAhora() { empezarAvisos(); buscarAvisos() }

    /// NUNCA EN UNA LLAMADA (Juan, 27-nov-2026: «las notificaciones no deben cortar la llamada»; MomentoAviso.enLlamada): la
    /// llamada de Alma (conectando o hablando) o una de teléfono o WhatsApp (CallKit). La usan la notificación (sin sonido ni
    /// Siri), el aviso hablado (espera), y el «me duermo» al Hub (no se manda: el Hub no manda push con la llamada abierta).
    static var enLlamadaAhora: Bool {
        let e = shared.estado
        return MomentoAviso.enLlamada(alma: e == .hablando || e == .conectando, telefono: CXCallObserver().calls.contains { !$0.hasEnded })
    }
    /// Al colgar, una pregunta de avisos (sin esperar la vuelta de 45 s), si sigue sin llamada.
    private func buscarAvisosTrasLlamada() {
        guard !VozNativa.enLlamadaAhora else { return }
        buscarAvisos()
    }

    // MARK: - Lo de segundo plano, dentro de la conversación (Juan, 25-nov-2026; MomentoAviso.enConversacion)

    /// ¿Hay una conversación abierta con la voz local (ClaudioLocal)? Ahí se le puede meter una frase en un silencio.
    var conversacionLocal: Bool { local != nil && estado == .hablando }
    /// Ni Juan a media frase ni Alma hablando o pensando.
    var conversacionQuieta: Bool { local?.quieto ?? false }
    /// Lo dice en la conversación de la voz local si está en silencio (y queda en el chat como lo que dice Alma). false: no pudo.
    func decirEnConversacion(_ t: String) -> Bool {
        guard let l = local, estado == .hablando, l.quieto, !t.isEmpty else { return false }
        return l.avisar(t)
    }

    // MARK: - Avisos dentro de la llamada de Alma (Juan, 3-dic-2026; MomentoAviso.dentroDeLaLlamada)

    /// ¿Hay una llamada de ElevenLabs con Alma (no Claudio, no la voz local ni la de respaldo, sin llamada de teléfono) en el
    /// Modo calle o en conferencia? Ahí el aviso no suena aparte: Alma lo dice dentro, en un silencio.
    var llamadaConAlma: Bool {
        if encargoEnEspera { return true }   // Decisión 054 (encargo en espera): el resultado entra también a la llamada normal
        let c = ModoCalle.shared
        // Minimizada cuenta como conferencia (Juan, 10-dic-2026: «Alma puede dar notificaciones encima, breves»).
        return MomentoAviso.dentroDeLaLlamada(donde: MomentoAviso.donde(calle: c.encendido, conferencia: MinimizadaReglas.comoConferencia(conferencia: Conferencia.shared.activa, minimizada: minimizada)),
                                              alma: agente == .alma && !cambiando && !volviendo,
                                              eleven: estado == .hablando && local == nil && ws != nil && inicioEnviado && !pausada,
                                              telefono: CXCallObserver().calls.contains { !$0.hasEnded })
    }
    // MARK: - Encargo en espera (Hub, guardia 13-dic-2026, parte 6; Decisión 054 (encargo en espera), EncargoEsperaReglas)
    /// Desde cuándo esta llamada espera un encargo que sigue por detrás (nil: ninguno).
    private(set) var encargoDesde: Date?
    /// El inicio de la espera que ya pasó de EncargoEsperaReglas.sostiene (para anotarlo una sola vez en los pasos).
    private var encargoTopeAvisado: Date?
    /// Llamada de ElevenLabs con Alma abierta, sea cual sea el modo (sin Claudio, voz local ni de respaldo, ni teléfono).
    private var llamadaAlmaAbierta: Bool {
        agente == .alma && !cambiando && !volviendo && estado == .hablando && local == nil && ws != nil && inicioEnviado && !pausada
            && !CXCallObserver().calls.contains { !$0.hasEnded }
    }
    /// ¿La llamada espera un encargo? Mientras dura, Alma calla el relleno en los silencios y el resultado entra a la llamada.
    var encargoEnEspera: Bool { llamadaAlmaAbierta && EncargoEsperaReglas.activa(desde: encargoDesde, ahora: Date()) }
    /// Empieza la espera (una vez): le avisa a Alma y pregunta por avisos seguido para que el resultado llegue pronto.
    func marcarEncargo(_ motivo: String) {
        if !EncargoEsperaReglas.activa(desde: encargoDesde, ahora: Date()) {
            encargoDesde = Date()
            mandar(["type": "contextual_update", "text": EncargoEsperaReglas.nota])
            paso("Encargo en espera (" + motivo + "): Alma calla en los silencios y el resultado entra a la llamada")
        }
        avisosPronto()
    }
    /// El resultado del encargo ya se dijo en la llamada.
    func encargoTermino() {
        guard encargoDesde != nil else { return }
        encargoDesde = nil
        paso("El resultado del encargo entró a la llamada")
    }
    /// Tras la secretaria: ¿el Hub dejó el encargo por detrás (TARDA MÁS DE LO NORMAL, ya_pedido)? (Hub seccortada.js, vozSigue)
    private func revisarSigue() {
        guard let id = idLlamada, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        let llamada = inicioLlamada
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 8
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "vozSigue", "app": "alma", "conv_id": id, "token": token, "session": sesion] as [String: Any])
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            guard let d = data, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["seguira"] as? Bool) == true else { return }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.idLlamada == id else { return }
                self.marcarEncargo("el Hub sigue por detrás")
            }
        }.resume()
    }

    /// ¿Es un silencio de los dos? (MomentoAviso.silencioEnLlamada)
    private var silencioParaAviso: Bool {
        let ahora = Date()
        let saludando = (saludoDesde.map { LlamadaContinua.saludoSigue(desde: $0, ahora: ahora, sono: sono, finVoz: finVozAlma) } ?? false) || ahora < finGrabado
        let respondio = [respuestaVoz, finHerramienta == .distantPast ? nil : finHerramienta, saltoTurno == .distantPast ? nil : saltoTurno].compactMap { $0 }.max()
        // Minimizada: el micrófono oye el video, no a Juan; ese sonido no detiene el aviso (MinimizadaReglas.vozParaAviso).
        let vozJuan = MinimizadaReglas.vozParaAviso(minimizada: minimizada, vozJuan: sonidoCalle == .distantPast ? nil : sonidoCalle)
        return MomentoAviso.silencioEnLlamada(ahora: ahora, finVozAlma: finVozAlma, respuestaAlma: respuestaVoz, vozJuan: vozJuan,
                                              herramienta: herramienta || coro.audible, saludando: saludando, turnoJuan: turnoJuan, respondio: respondio,
                                              herramientaFin: finHerramienta == .distantPast ? nil : finHerramienta)
    }
    /// El turno que sigue es la respuesta de Alma a un aviso de la app: no pide la tarjeta del turno (no es un pedido de Juan).
    private var respuestaDeAviso = false
    /// Los tipos de aviso que Alma ya dijo en esta llamada (MomentoAviso.yaHuboEnLlamada; lo usa ModoCalle.enLaLlamada).
    var tiposDichosEnLlamada: Set<String> = []
    /// Alma dice el aviso en esta llamada, con su voz: el aviso completo de contexto y un turno marcado (no es de Juan) con la
    /// frase. false: no hay llamada con Alma o no es un silencio (el aviso espera).
    func decirEnLlamada(frase: String, texto: String) -> Bool {
        let f = frase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty, llamadaConAlma, silencioParaAviso else { return false }
        mandar(["type": "contextual_update", "text": MomentoAviso.contextoEnLlamada(texto)])
        turnoPersona.olvidar()   // el turno que sigue es del aviso, no de la persona
        mandar(["type": "user_message", "text": MomentoAviso.mensajeEnLlamada(f)])
        respuestaDeAviso = true; ultimaActividad = Date(); avisoEnLlamadaEn = Date()
        if minimizada { ajustarOtras() }   // Alma va a decir el aviso: el video baja antes (MinimizadaReglas)
        paso("Aviso dentro de la llamada: Alma lo dice en un silencio (no suena aparte)")
        return true
    }

    /// Algo de un turno sigue por detrás (el Hub contestó seguira): pregunta por avisos cada MomentoAviso.prontoCada s
    /// durante MomentoAviso.prontoDura s, para que la respuesta vuelva a la conversación en cuanto exista.
    private var avisosProntoHasta = Date.distantPast, avisosProntoT: Timer?
    func avisosPronto() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.empezarAvisos()
            self.avisosProntoHasta = Date().addingTimeInterval(MomentoAviso.prontoDura)
            if self.avisosProntoT != nil { return }
            self.paso("Algo sigue por detrás: pregunto por avisos cada \(Int(MomentoAviso.prontoCada)) s")
            self.avisosProntoT = Timer.scheduledTimer(withTimeInterval: MomentoAviso.prontoCada, repeats: true) { [weak self] t in
                guard let self, Date() < self.avisosProntoHasta else { t.invalidate(); self?.avisosProntoT = nil; return }
                self.buscarAvisos()
            }
        }
    }

    private func empezarAvisos() {
        if avisosT == nil { avisosT = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in self?.buscarAvisos() } }
        // Notificaciones push (Ticket #28, NotifPush.swift): al irse a segundo plano sin nada que la mantenga despierta, la app
        // le dice al Hub que se duerme; lo que nazca mientras duerme le llega por push (y, si sigue despierta, su próxima
        // pregunta lo corrige sola).
        if avisoDuerme == nil {
            avisoDuerme = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, NotifPush.avisaQueDuerme(calle: ModoCalle.shared.encendido, conferencia: Conferencia.shared.activa, anillo: self.modoAnillo || self.unRato,
                                                         llamada: VozNativa.enLlamadaAhora) else { self?.pasosAlFondo(); return }
                var tarea = UIBackgroundTaskIdentifier.invalid
                tarea = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid }
                self.buscarAvisos(duerme: true) { if tarea != .invalid { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid } }
            }
        }
    }

    /// Los pasos nuevos van al Hub ya (la marca «se cerró», el informe de fallo de FalloApp), sin esperar la vuelta de 45 s.
    /// Como mucho una vez cada 5 s, para no cruzarse con la vuelta normal.
    private var pasosYa = Date.distantPast
    /// Guardia 14-dic-2026: al irse a segundo plano sin dormirse (Modo calle, conferencia), los pasos suben ya, con un rato
    /// de fondo: en la calle iOS la suspendía y el registro del Hub se quedaba sin el cierre ni la llamada siguiente.
    private func pasosAlFondo() {
        var tarea = UIBackgroundTaskIdentifier.invalid
        tarea = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid }
        pasosYa = Date()
        buscarAvisos { if tarea != .invalid { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid } }
    }
    private var pasosEnLlamada = Date.distantPast   // el último envío de pasos a media llamada
    func mandarPasosYa() {
        guard Date().timeIntervalSince(pasosYa) > 5 else { return }
        pasosYa = Date(); buscarAvisos()
    }

    private func buscarAvisos(duerme: Bool = false, listo: (() -> Void)? = nil) {
        // iPad con el Modo compañero (Juan, 19-nov-2026: «muestra notificaciones cuando debería estar deshabilitado»): no
        // pregunta por avisos. Así no se los lleva del Hub, no los muestra ni los dice, y le llegan al teléfono.
        guard !Companero.shared.callaAvisos else { listo?(); return }
        // Con la conversación de la voz local abierta también (MomentoAviso.buscaAvisos): lo que termine se dice ahí.
        // Y en la llamada de ElevenLabs con Alma (3-dic-2026): Alma lo dice dentro, en un silencio (llamadaConAlma).
        let enLlamadaAlma = llamadaConAlma
        guard MomentoAviso.buscaAvisos(vozLibre: estado == .lista || estado == .apagada, hablando: estado == .hablando, conversacionLocal: local != nil, llamadaAlma: enLlamadaAlma),
              let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { listo?(); return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = duerme ? 20 : 40
        // La voz de Alma viene junto con el texto (Juan, 6-nov-2026): el Hub arma el audio de ElevenLabs de lo que se va a
        // decir (hasta el nivel «Habladas»; en conferencia también lo que terminó en segundo plano), solo si ahora se puede
        // decir (Modo calle, conferencia o la app abierta). Así suena sin esperar otra vuelta al Hub.
        // En la llamada con Alma, sin audio del Hub (lo dice Alma con su voz) ni «Alma abre»: ahora = false. Lo que terminó en
        // segundo plano queda además «por decir» en el Hub; si vuelve, la app ya lo tiene como dicho (avisos_dichos).
        let hablado = NivelAvisos.nivel("hablado"), ahora = ModoCalle.shared.puedeHablarAvisos && !enLlamadaAlma
        // Alma abre (Hub #509 T4): solo en Modo calle o conferencia el Hub marca lo que Alma abre ella misma.
        var cuerpo: [String: Any] = ["hub": 1, "action": "vozAvisos", "token": token, "session": sesion,
                                     "hablado": hablado, "conf": Conferencia.shared.activa, "ahora": ahora && hablado > 0,
                                     "abre": !enLlamadaAlma && ModoCalle.shared.puedeAbrir(hablado: hablado)]
        // Diagnóstico del anillo (Juan, 16-nov-2026): los pasos nuevos de la voz van al Hub (ALMA_ANILLO, origen «app»), sin
        // datos personales (PasosAnillo). Se marcan enviados solo si el Hub contestó.
        let nuevos = pasosNuevos()
        if !nuevos.isEmpty { cuerpo["pasos"] = PasosAnillo.limpiar(nuevos); cuerpo["anillo"] = modoAnillo }
        // Notificaciones push (Ticket #28): si su push está listo y si se va a dormir (el Hub manda por push solo así).
        // En segundo plano sin nada que la mantenga despierta, cada pregunta dice «duerme»: iOS la suspende enseguida.
        let dormida = UIApplication.shared.applicationState == .background
            && NotifPush.avisaQueDuerme(calle: ModoCalle.shared.encendido, conferencia: Conferencia.shared.activa, anillo: modoAnillo || unRato, llamada: VozNativa.enLlamadaAhora)
        if let p = PushAlma.shared.estado { cuerpo["push"] = p }
        if duerme || dormida { cuerpo["duerme"] = true }
        r.httpBody = try? JSONSerialization.data(withJSONObject: cuerpo)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            guard let d = data, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["ok"] as? Bool) == true else { DispatchQueue.main.async { listo?() }; return }
            VozNativa.marcarPasosEnviados(nuevos)
            DispatchQueue.main.async { self?.novedades(j); listo?() }
        }.resume()
    }

    /// Los pasos de la voz que el Hub todavía no tiene (una sola forma de leerlos y marcarlos: vozAvisos y a media llamada).
    private func pasosNuevos() -> [String] {
        let ud = UserDefaults.standard
        return PasosAnillo.nuevos(ud.stringArray(forKey: "voz_pasos_hub") ?? ud.stringArray(forKey: "voz_pasos") ?? [], ultimoEnviado: ud.string(forKey: "voz_pasos_enviado"))
    }
    /// Se marcan enviados solo si el Hub contestó.
    private static func marcarPasosEnviados(_ nuevos: [String]) {
        if let u = nuevos.last { UserDefaults.standard.set(u, forKey: "voz_pasos_enviado") }
    }

    /// Los pasos salen a media llamada (guardia 16-dic-2026, Hub #1526 parte 4): la llamada se cortó a los 36 s, la app se
    /// cerró y el Hub no supo nada, porque los pasos solo salían con vozAvisos, que a media llamada no pregunta. Ahora salen
    /// al conectar, con cada aviso de la guía y cada 20 s (LlamadaContinua.mandarPasosEnLlamada), con «solo_pasos»: el Hub
    /// guarda los pasos y no se lleva la cola de avisos (esos se siguen entregando al colgar). Sin datos personales (PasosAnillo).
    func mandarPasosEnLlamada(forzar: Bool = false) {
        guard LlamadaContinua.mandarPasosEnLlamada(hablando: estado == .hablando, ultimoEnvio: pasosEnLlamada, ahora: Date(), forzar: forzar),
              let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        let nuevos = pasosNuevos()
        guard !nuevos.isEmpty else { return }
        pasosEnLlamada = Date()
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 15
        let cuerpo: [String: Any] = ["hub": 1, "action": "vozAvisos", "token": token, "session": sesion,
                                     "solo_pasos": true, "pasos": PasosAnillo.limpiar(nuevos), "anillo": modoAnillo]
        r.httpBody = try? JSONSerialization.data(withJSONObject: cuerpo)
        URLSession.shared.dataTask(with: r) { data, _, _ in
            guard let d = data, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["ok"] as? Bool) == true else { return }
            VozNativa.marcarPasosEnviados(nuevos)
        }.resume()
    }

    private func novedades(_ j: [String: Any]) {
        trabajando = (j["trabajando"] as? NSNumber)?.intValue ?? 0
        porRetomar = (j["pendientes"] as? NSNumber)?.intValue ?? 0
        AjustesNotif.guardar(j["notif_ajustes"])   // ajustes por tipo (Hub #551): con ellos se arma cada notificación
        MomentoAviso.silencioHub = MomentoAviso.delHub(j["aviso_silencio_s"])   // el silencio antes del aviso hablado (Hub AVISO_SILENCIO_S; de fábrica 30 s)
        PushAlma.shared.configurar(j["push"])      // notificaciones push (Ticket #28): con qué registrarse en OneSignal; sin eso, nada
        let l = j["avisos"] as? [[String: Any]] ?? []
        if !l.isEmpty {
            ultimaNovedad = Date(); fichaLista = nil   // la próxima llamada ya empieza por lo nuevo
            // Cada selector de Ajustes filtra por el nivel del aviso (NivelAvisos, ModoCalle.swift): la notificación del
            // teléfono y lo que Alma dice al oído (con el Modo calle, en conferencia o con la app abierta en el inicio).
            for a in l {
                // «Probar con Siri» pedido desde el Hub web (acción notifPrueba): sale ya por el camino de Siri y no se dice.
                // Si ya salió por push (Ticket #28), la trajo la extensión: no se vuelve a programar.
                if (a["prueba"] as? Bool) == true {
                    if (a["push"] as? Bool) == true { paso("Prueba de Siri pedida desde el Hub: llegó por push") }
                    else { paso("Prueba de Siri pedida desde el Hub"); Notificaciones.shared.probarSiri(en: AjustesNotif.pruebaDesdeHub) { _, _ in } }
                    continue
                }
                let id = a["id"] as? String ?? UUID().uuidString, texto = a["texto"] as? String ?? "", n = NivelAvisos.deAviso(a)
                // Con su tarjeta de Pendientes, la notificación lleva la respuesta: el título y hasta 3 líneas del resultado.
                let titulo = a["titulo"] as? String ?? "", lineas = a["lineas"] as? [String] ?? []
                // Modo conferencia: lo que terminó en segundo plano (resultado) se dice sea cual sea su nivel (salvo «Silencio»).
                let resultado = (a["resultado"] as? Bool) == true, enConf = resultado && (Conferencia.shared.activa || encargoEnEspera)   // encargo en espera: Decisión 054
                let hablarlo = n <= NivelAvisos.nivel("hablado") || (enConf && NivelAvisos.nivel("hablado") > 0)
                // Si Alma lo va a decir, la notificación va callada: Siri no la lee con la voz del iPhone encima (14-nov-2026).
                let seDice = hablarlo && ModoCalle.shared.puedeHablarAvisos
                // La lista de Alma (Hub #1036): lo más alto de la lista, para decirlo al terminar una interacción. No es algo nuevo
                // (su tarjeta ya está en Pendientes): no sale como notificación y se dice una sola vez.
                let deLaLista = (a["lista"] as? Bool) == true
                // Lo que ya salió por push (Ticket #28) no se vuelve a mostrar; tampoco si una con su id ya está en el centro.
                if !deLaLista, n <= NivelAvisos.nivel("telefono"), NotifPush.mostrarLocal(a, enCentro: []) {
                    Notificaciones.shared.mostrar(id: id, texto: texto, titulo: titulo, lineas: lineas, seDice: seDice, tipo: a["notif_tipo"] as? String, siNoEsta: true,
                                                  orbita: a["orbita"] as? String,   // al tocarla, el chat con su id (Hub #583)
                                                  abrir: a["abrir"] as? [String: Any], quien: a["quien"] as? String ?? "", tema: a["tema"] as? String ?? "")   // o la conversación, la tarjeta o el renglón exacto (Juan, 27-nov-2026)
                }
                if hablarlo {
                    ModoCalle.shared.avisoHablado(id: id, texto: texto, nivel: n, resultado: resultado, hablar: a["hablar"] as? String ?? "",
                                                  audio: a["audio"] as? String, vozMotivo: a["vozMotivo"] as? String, abre: deLaLista ? nil : AlmaAbre.desde(a), unaVez: deLaLista,
                                                  tipo: a["aviso_tipo"] as? String)   // un solo aviso de promesas por llamada (MomentoAviso.unoPorLlamada)
                }
            }
            paso("Aviso: " + String((l.first?["texto"] as? String ?? "").prefix(60)))
            // Por qué Alma abrió (o no) la conversación por cada aviso (el Hub lo dice en abre_por), para el diagnóstico.
            for a in l { if let por = a["abre_por"] as? String, por != "no_es_resultado" { paso(AlmaAbre.desde(a) != nil ? "Alma abre: resultado de un pedido reciente" : "Alma no abre (" + por + "): aviso de siempre") } }
        }
        Notificaciones.shared.globo((j["numero"] as? NSNumber)?.intValue ?? porRetomar)   // el número solo de los tipos que lo tienen (#551)
        // Sin el modo anillo: mientras Alma trabaja por detrás (o te avisó hace poco), la app queda lista para que dos toques
        // del anillo te reconecten. Después de 15 min sin nada que esperar, se apaga sola.
        guard !modoAnillo, estado == .lista || estado == .apagada else { return }
        let esperar = trabajando > 0 || Date().timeIntervalSince(ultimaNovedad) < 900
        // Juan (audio libre): con el modo anillo apagado no se toma el audio que no se mezcla (pausaría TikTok o la música
        // hasta 15 min). Por eso «un rato» queda apagado; el código sigue para cuando el anillo pase a su nuevo modo.
        if esperar && !unRato && VozNativa.listaUnRato {
            unRato = true; paso("Alma trabaja en segundo plano · dos toques del anillo: modo conferencia"); quedarLista()
            infoBloqueo(trabajando > 0 ? "Alma está trabajando · dos toques para hablar" : "Alma tiene algo para ti · dos toques para hablar")
        } else if !esperar && unRato { apagar() }
    }

    /// conexion: la llamada termina porque no conectó o se cayó sin cómo seguir: suena el Aviso de volver a llamar (Hub #724).
    private func fallo(_ m: String, conexion: Bool = false) {
        if desdeCalle && motivoCalle == nil { motivoCalle = .corte }
        if conexion && (estado == .conectando || estado == .hablando) { avisoVolverALlamar() }
        paso("Error: " + m)
        UserDefaults.standard.set(m, forKey: "voz_ultimo_error")
        emitir(["tipo": "error", "mensaje": m])
        terminar()
        infoBloqueo(m)   // se ve en la pantalla de bloqueo
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in if self?.estado == .lista { self?.infoBloqueo("Dos toques del anillo: modo conferencia") } }
    }

    func urlSession(_ s: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        cerrado(webSocketTask, code: code, reason: reason)
    }

    /// El socket se cerró con un código: lo avisa el delegado o lo ve antes la escucha (escuchar()). Lo que llegue segundo no
    /// hace nada: el socket ya no es el de la llamada (se reabrió) o la llamada ya terminó (guard del estado).
    private func cerrado(_ webSocketTask: URLSessionWebSocketTask, code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        let por = reason.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        guard webSocketTask === ws else { return }   // el socket de antes de cambiar de agente (Hablar con Claudio) no corta la llamada
        guard estado == .conectando || estado == .hablando else { return }
        // Guardia 18-nov-2026: por qué se cerró (código y motivo de ElevenLabs) y si Juan quedó esperando respuesta.
        paso("Cierre del socket: \(code.rawValue)" + (por.isEmpty ? "" : " (" + String(por.prefix(60)) + ")") + cierreNota())
        // Sin créditos de voz (cuota, 402/429, error 3000 «agent not available»): Alma sigue con su voz local (Respaldo de voz
        // local, RespaldoReglas.esDeCreditos); solo si la voz local no está lista se dice el error.
        if RespaldoReglas.esDeCreditos(codigo: code.rawValue, motivo: por) {
            corte("ElevenLabs sin créditos (cierre \(code.rawValue)" + (por.isEmpty ? "" : ": " + String(por.prefix(60))) + ")", sinCreditos: true); return
        }
        if code == .normalClosure && estado == .hablando {
            let conectada = Date().timeIntervalSince(conectadaDesde)
            // ElevenLabs cierra a los 15 min con un cierre normal: en una llamada normal con Alma no es que ella colgó; se
            // vuelve a abrir sola. (El Modo calle y la conferencia vuelven a escuchar «Alma», como al cerrar por silencio.)
            if LlamadaContinua.cerroPorDuracion(conectada: conectada), agente == .alma, tiemposCierre == nil {
                corte("ElevenLabs cerró la conversación a los 15 minutos"); return
            }
            // Claudio «colgó» recién entrado y sin que Juan le hablara: algo cerró su conversación al empezar. Vuelve Alma.
            if LlamadaContinua.cierreAlEmpezar(claudio: agente == .claudio, conectada: conectada, juanHablo: lineas.contains { !$0.alma }) {
                corte("La conversación de Claudio se cerró al empezar" + (por.isEmpty ? "" : " (" + String(por.prefix(60)) + ")")); return
            }
            // Cierre normal con la llamada en curso: colgó (end_call), por ejemplo porque sigue el pedido en segundo plano.
            paso(agente.nombre + " colgó" + (por.isEmpty ? "" : " (" + String(por.prefix(60)) + ")")); motivoFin = "colgó " + agente.nombre; terminar(); return
        }
        corte("ElevenLabs cerró la voz (\(code.rawValue)) \(por)")
    }

    // MARK: - Si la conexión se cae (LlamadaContinua.swift)

    /// La conexión de la llamada se cayó o no llegó a abrir (falló el socket, ElevenLabs cerró sin colgar, no contestó en
    /// 12 s). Una llamada normal se vuelve a abrir sola; si era Claudio, vuelve Alma y lo dice; en el Modo calle y en
    /// conferencia se cierra sin error y se vuelve a escuchar «Alma». Solo si no hay cómo seguir se dice el error y termina.
    private func corte(_ m: String, sinCreditos: Bool = false, trasInterrupcion: Bool = false) {
        guard estado == .conectando || estado == .hablando else { return }
        // Se cayó con el audio interrumpido por iOS: se decide cuando vuelva el audio (o cuelga si no vuelve).
        if interrumpidaDesde != nil, !sinCreditos {
            if corteEnInterrupcion == nil { paso("Se cortó la conexión con el audio interrumpido (" + m + "): espero a que vuelva el audio") }
            corteEnInterrupcion = m; return
        }
        let conectada: TimeInterval? = estado == .hablando ? Date().timeIntervalSince(conectadaDesde) : nil
        // Guardia 5-dic-2026 (en el carro): ¿se cayó justo después de cambiar de salida de audio o de red? Entonces Juan no
        // colgó: se reabre la misma conversación con ElevenLabs (también en el Modo calle) y no cuenta como señal mala.
        let ahoraCorte = Date()
        let cambio = conectada != nil && LlamadaContinua.corteDeCambio(desdeRuta: cambioRuta.map { ahoraCorte.timeIntervalSince($0.cuando) },
                                                                        desdeRed: Senal.shared.cambioRed.map { ahoraCorte.timeIntervalSince($0) })
        // Respaldo de voz local (RespaldoReglas, 23-nov-2026): sin créditos, siempre; si ElevenLabs no llegó a conectar con
        // internet, también (en ese mismo intento, en cualquier modo). Sin internet sigue la voz de respaldo de siempre.
        if agente == .alma, local == nil, !cambiando {
            let c: RespaldoReglas.Causa = !Senal.shared.hayRed ? .red : sinCreditos ? .creditos : .otra
            let llego = RespaldoReglas.llegoAConectar(conectada)
            if RespaldoReglas.aLocal(causa: c, conectada: c == .red ? conectada != nil : llego), c != .red || puedeRespaldo {
                if c == .red { cortesRed = RespaldoReglas.sumarCorte(cortesRed, ahora: Date()); Senal.shared.anotarCorte() }
                pasarALocal(c, por: m, conectada: llego); return
            }
        }
        // Voz de respaldo (Hub #657): sin internet, si ElevenLabs no conectó o si es el segundo corte en 3 min, Alma sigue
        // con la voz del teléfono en vez de volver a abrir (o de colgar con el error).
        if puedeRespaldo, !sinCreditos, local == nil {
            let ahora = Date(), usar = RespaldoReglas.trasCorte(hayRed: Senal.shared.hayRed, conectada: conectada, cortes: cortesRed, ahora: ahora, cambio: cambio)
            if !(cambio && Senal.shared.hayRed) { cortesRed = RespaldoReglas.sumarCorte(cortesRed, ahora: ahora); Senal.shared.anotarCorte() }
            if usar { pasarARespaldo(por: m, conectada: conectada != nil); return }
        }
        let buscando = herramienta && agente == .alma   // Alma buscaba algo (la secretaria): se reabre y lo busca otra vez
        // Juan pidió algo y Alma aún no le respondía (Juan, 19-nov-2026): se reabre y lo atiende, también en conferencia y calle.
        let esperando = !buscando && agente == .alma && conectada != nil
            && LlamadaContinua.juanEspera(juan: turnoJuan, voz: respuestaVoz, palabras: palabrasTurnoJuan, ahora: Date())
        // Guardia 16-dic-2026 (Hub #1526, parte 4; conv_3601ma03fdqve5ws10qy6pzjntra): se cortó a media frase de Juan, sin
        // su turno escrito todavía (juanEspera daba false). Su voz se pasa a la conversación nueva, sin frase de entrada.
        let desdeAlma: TimeInterval? = almaHabla || ahoraCorte < finVozAlma ? 0 : finVozAlma == .distantPast ? nil : ahoraCorte.timeIntervalSince(finVozAlma)
        let turno = LlamadaContinua.turnoAlCorte(vozJuanSeg: vozTurnoSeg, desdeVozJuan: ultimaVozJuanMic.map { ahoraCorte.timeIntervalSince($0) }, desdeVozAlma: desdeAlma)
        let juanHablaba = turno == .juan && !buscando && !esperando && agente == .alma && conectada != nil && !trasInterrupcion
        // Guardia 30-dic-2026 (Hub #2402): con un encargo en espera (Decisión 054) Juan espera su resultado: no se cuelga.
        let encargo = agente == .alma && encargoEnEspera && EncargoEsperaReglas.sostieneLlamada(desde: encargoDesde, ahora: ahoraCorte)
        switch LlamadaContinua.trasCorte(claudio: agente == .claudio, calle: desdeCalle, conferencia: conferencia != nil, conectada: conectada,
                                         reabiertas: reabiertas, sinCreditos: sinCreditos, buscando: buscando, esperando: esperando,
                                         interrumpida: trasInterrupcion, cambio: cambio, encargo: encargo) {
        case .fallar: fallo(m, conexion: true)
        case .colgar: paso("Se cortó la conexión (" + m + ")"); colgarCalle(.corte)
        case .volverConAlma: reabrir(por: m, frase: LlamadaContinua.fraseSinClaudio(conectado: conectada != nil), porClaudio: true)
        case .reabrir:
            // Se cortó buscando: sin frase fija (Alma se quedaría callada esperando); la app le pide que lo diga y lo busque otra vez.
            if buscando { textoInicial = LlamadaContinua.pedidoTrasCorteBuscando; paso("Se cortó mientras Alma usaba " + (herramientaNombre.isEmpty ? "una herramienta" : herramientaNombre) + ": la reabro y lo busca otra vez") }
            if esperando { textoInicial = LlamadaContinua.pedidoTrasCorteEsperando; paso("Se cortó con Juan esperando respuesta: la reabro y Alma lo atiende") }
            let porInterrupcion = trasInterrupcion && !buscando && !esperando
            if porInterrupcion { textoInicial = LlamadaContinua.pedidoTrasInterrupcion; paso("Se cortó mientras otra app tenía el audio: la reabro") }
            if encargo && !buscando && !esperando && !porInterrupcion && !cambio { paso("Se cortó con un encargo en espera: la reabro para que su resultado entre a la llamada") }
            if juanHablaba { paso(String(format: "Se cortó mientras Juan hablaba (%.1f s de voz sin turno): se la paso a la conversación nueva", vozTurnoSeg)) }
            if cambio && !buscando && !esperando && !porInterrupcion {   // cuál fue (Hub #1526, parte 4): la red o la salida de audio
                let causa = LlamadaContinua.causaCambio(desdeRuta: cambioRuta.map { ahoraCorte.timeIntervalSince($0.cuando) },
                                                        desdeRed: Senal.shared.cambioRed.map { ahoraCorte.timeIntervalSince($0) })
                let que = causa == "red" ? "la red" + (Senal.shared.textoCambioRed.isEmpty ? "" : " (" + Senal.shared.textoCambioRed + ")")
                        : causa == "salida" ? "la salida de audio (el carro, los audífonos)" : "la salida de audio o la red (el carro, el Wi-Fi)"
                paso("Se cortó justo después de cambiar " + que + ": la reabro sin colgar")
            }
            reabrir(por: m, frase: buscando || esperando || porInterrupcion || juanHablaba ? "" : LlamadaContinua.fraseTrasCorte, porClaudio: false, juanHablaba: juanHablaba)
        }
    }

    // MARK: - La voz del turno abierto de Juan (guardia 16-dic-2026, Hub #1526, parte 4)

    /// Guarda un pedazo ya mandado del turno abierto de Juan (desde su primera voz), hasta LlamadaContinua.maxReenvio s.
    private func guardarTurno(_ chunk: String, seg: Double, voz: Bool) {
        guard voz || !vozTurnoAbierto.isEmpty else { return }
        vozTurnoAbierto.append((chunk, seg)); vozTurnoLargo += seg
        if voz { vozTurnoSeg += seg }
        while vozTurnoLargo > LlamadaContinua.maxReenvio, !vozTurnoAbierto.isEmpty { vozTurnoLargo -= vozTurnoAbierto.removeFirst().seg }
    }
    private func vaciarTurnoAbierto() { vozTurnoAbierto = []; vozTurnoLargo = 0; vozTurnoSeg = 0 }

    /// Manda al socket lo guardado en colaVoz. Hasta 80 pedazos salen de una vez (como siempre); una cola más larga (la voz
    /// de Juan de antes de un corte) sale en tandas de LlamadaContinua.tandaReenvio cada LlamadaContinua.pausaTanda s.
    private func mandarCola() {
        guard !reenviando else { return }
        guard !colaVoz.isEmpty else { topeCola = VozNativa.topeColaBase; return }
        ultimoEnvioAudio = Date()
        if colaVoz.count <= VozNativa.topeColaBase {
            for c in colaVoz { mandar(["user_audio_chunk": c]) }
            colaVoz = []; topeCola = VozNativa.topeColaBase; return
        }
        reenviando = true
        seguirReenvio(llamada: inicioLlamada, intento: intentoConexion)
    }
    private func seguirReenvio(llamada: Date, intento: Int) {
        guard reenviando, inicioLlamada == llamada, intentoConexion == intento else { return }   // otra llamada u otro intento: no es de este
        guard estado == .hablando, ws != nil else { reenviando = false; return }
        let n = min(LlamadaContinua.tandaReenvio, colaVoz.count)
        for c in colaVoz.prefix(n) { mandar(["user_audio_chunk": c]) }
        colaVoz.removeFirst(n); ultimoEnvioAudio = Date()
        if colaVoz.isEmpty { reenviando = false; topeCola = VozNativa.topeColaBase; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + LlamadaContinua.pausaTanda) { [weak self] in self?.seguirReenvio(llamada: llamada, intento: intento) }
    }

    /// Vuelve a abrir la conversación con Alma sin colgar la llamada: el micrófono y el audio siguen, lo último que se dijo
    /// va en la ficha y Alma abre con una frase que dice qué pasó. Si el Hub no da la conversación nueva, entonces sí es un
    /// error y se dice el de antes.
    private func reabrir(por m: String, frase: String, porClaudio: Bool, juanHablaba: Bool = false) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { fallo(m); return }
        reabiertas += 1
        let llamada = inicioLlamada, charla = charlaReciente
        paso((porClaudio ? "Claudio no siguió (" : "Se cortó la conexión (") + m + (porClaudio ? "): vuelvo con Alma" : "): la vuelvo a abrir"))
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; aConferencia = false
        relojEspera?.invalidate(); relojEspera = nil; herramienta = false
        let viejo = ws, viejaSesion = sesionURL
        ws = nil; sesionURL = nil
        viejo?.cancel(with: .goingAway, reason: nil); viejaSesion?.finishTasksAndInvalidate()
        local?.parar(); local = nil
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        // Lo dicho al conectar (Juan, 3-dic-2026): lo que Juan dijo y no llegó a mandarse se queda para la conexión nueva.
        let dicho = RespaldoReglas.hayDicho(colaVoz.compactMap { Data(base64Encoded: $0) })
        inicioEnviado = false; antesDeFicha = []; if !dicho { colaVoz = [] }
        // Se cortó mientras Juan hablaba (Hub #1526, parte 4): su voz va primero en la cola, y la cola tiene sitio para ella.
        reenviando = false
        if juanHablaba { colaVoz = vozTurnoAbierto.map { $0.chunk } + colaVoz; topeCola = VozNativa.topeColaBase + Int(LlamadaContinua.maxReenvio / 0.128) }
        vaciarTurnoAbierto()
        cambiando = true   // mientras llega la conversación nueva no se cambia de agente
        estado = .conectando
        intentoConexion += 1   // el reloj de 12 s del intento que se cayó ya no cuenta
        let intento = intentoConexion
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 12
        r.httpBody = try? JSONSerialization.data(withJSONObject: AgenteVoz.pedido(.alma, token: token, sesion: sesion))
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self, self.inicioLlamada == llamada, self.estado == .conectando, self.intentoConexion == intento else { return }   // colgó o empezó otra llamada
                self.cambiando = false
                guard let j, (j["ok"] as? Bool) == true, j["agent_id"] is String else {
                    self.paso("El Hub no dio la conversación nueva")
                    if self.puedeRespaldo, self.arrancarRespaldo(frase: RespaldoReglas.fraseSigue) { return }   // Hub #657: sigue la voz de respaldo
                    self.fallo(m, conexion: true); return
                }
                self.reabierta = (frase, charla, porClaudio, juanHablaba)
                let encargo = self.encargoDesde   // guardia 30-dic-2026 (Hub #2402): el encargo en espera sigue en la conversación reabierta
                self.reconectar(.alma, ficha: j)
                if self.encargoDesde == nil { self.encargoDesde = encargo }
            }
        }.resume()
    }

    // MARK: - Voz de respaldo (Hub #657, RespaldoReglas.swift)

    /// La «ficha» de la voz de respaldo: no viene del Hub (con poca señal no se pide).
    private static let fichaRespaldo: [String: Any] = ["respaldo": true]

    /// Alma sigue con la voz del teléfono. Habla como el socket (igual que Claudio local), así el resto de la llamada no cambia.
    /// false: el dictado no tiene permiso o no está disponible.
    /// `nota`: lo que la voz local sabe antes del primer turno (en conferencia, lo último que se dijo). `vigilar`: vuelve sola
    /// a ElevenLabs con la señal estable (no sin créditos: RespaldoReglas.vuelveSola).
    /// Un solo saludo (Juan, 25-nov-2026): toda voz local o híbrida de Alma entra por aquí; si ya sonó el saludo grabado y
    /// nadie ha hablado, no saluda otra vez (SaludosGrabadosReglas.fraseAlEntrar).
    @discardableResult
    private func arrancarRespaldo(frase: String, nota: String? = nil, vigilar: Bool = true, hibrida: Bool = false) -> Bool {
        // Lo dicho al conectar (Juan, 3-dic-2026): si Juan ya pidió algo mientras conectaba, la voz nueva no saluda encima: lo oye.
        let cola = colaVoz.compactMap { Data(base64Encoded: $0) }, dicho = RespaldoReglas.hayDicho(cola)
        // Sin internet, al entrar dice una vez que está en modo limitado y qué puede hacer (si no saluda, lo dice en el primer turno).
        let frase = !dicho && !yaSaludo && !frase.isEmpty && Senal.shared.avisarLimite() ? AccionesLocalesReglas.limitado + " Te escucho." : frase
        let abre = RespaldoReglas.fraseConDicho(SaludosGrabadosReglas.fraseAlEntrar(frase, yaSaludo: yaSaludo, retomar: retomarLlamada), dicho: dicho)
        guard let l = ClaudioLocal(respaldo: abre, hibrida: hibrida) else { paso("La voz de respaldo no está lista (falta el permiso del dictado o no está disponible)"); return false }
        if dicho { l.oirAntes(cola); paso("Lo que dijiste mientras conectaba no se pierde: la voz " + (hibrida ? "híbrida" : "local") + " lo atiende" + (Senal.shared.hayRed ? "" : " (sin señal: en el teléfono)")) }
        else if abre != frase { paso("Ya saludó el saludo grabado: la voz " + (hibrida ? "híbrida" : "local") + " no saluda otra vez" + (abre.isEmpty ? " y te escucha" : "; dice el tema por retomar")) }
        local = l
        l.paso = { [weak self] t in self?.paso(t) }
        l.conVoz = { [weak self] in self.map { SoloTextoReglas.suena($0.modoTexto) } ?? true }   // en solo texto, su texto sale al momento (ClaudioLocalReglas.textoAlMomento)
        l.alEvento = { [weak self, weak l] ev in
            guard let self, let l, self.local === l else { return }
            self.mensaje(ev)
        }
        conectarGuardados(l)
        inicioEnviado = true; saludoDesde = nil; colaVoz = []; antesDeFicha = []; cambiando = false
        if let n = nota, !n.isEmpty { l.recibir(["type": "contextual_update", "text": n]) }
        l.empezar()
        if vigilar { vigilarRespaldo() }
        return true
    }

    /// Lo guardado sin internet (PedidosGuardados): con la voz local, la pregunta y el resultado van hablados.
    private func conectarGuardados(_ l: ClaudioLocal) {
        let g = PedidosGuardados.shared
        g.enVozLocal = { [weak self, weak l] in l != nil && self?.local === l && self?.estado == .hablando }
        g.preguntarPorVoz = { [weak self, weak l] f in
            guard let self, let l, self.local === l, !self.cambiando else { return false }
            return l.preguntarGuardados(f)
        }
        g.contar = { [weak self, weak l] f in
            guard let self, let l, self.local === l else { return false }
            return l.avisar(f)
        }
    }

    // MARK: - Voz híbrida (Hub #1012, VozHibridaReglas)

    /// Alma oye con el dictado, piensa en el Hub (respuesta rápida y secretaria) y habla con su voz de ElevenLabs, frase por
    /// frase. La misma conversación que la voz local (ClaudioLocal), con el saludo de la ficha; con un pedido ya dicho (Modo
    /// calle, conferencia) no saluda. No vuelve sola al agente: si ElevenLabs no da la voz, sigue la voz local.
    @discardableResult
    private func arrancarHibrida(_ ficha: [String: Any], aviso: String) -> Bool {
        let conPedido = !(textoInicial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let saludo = conPedido ? "" : ((ficha["first_message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? RespaldoReglas.saludo)
        modoLocal = RespaldoReglas.modo(calle: desdeCalle, conferencia: conferencia != nil)
        guard arrancarRespaldo(frase: saludo, nota: conferencia.map { RespaldoReglas.notaConferencia($0) }, vigilar: false, hibrida: true) else { return false }
        paso(aviso + " · " + (local?.descripcion ?? ""))
        local?.modoRegistro = modoLocal
        return true
    }

    // MARK: - Respaldo de voz local (RespaldoReglas, 23-nov-2026)

    /// Alma sigue con su voz local en esta misma llamada (cualquier modo): la misma conversación que la voz de respaldo, con
    /// la frase y el aviso de la causa. En conferencia, lo último que se dijo va como nota del primer turno. Sin créditos no
    /// vuelve sola a ElevenLabs (sin bucle); por otra causa, una vez por llamada. false: el dictado no está listo.
    @discardableResult
    private func arrancarLocal(_ c: RespaldoReglas.Causa, conectada: Bool, detalle: String) -> Bool {
        let conPedido = !(textoInicial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let nota = conferencia.map { RespaldoReglas.notaConferencia($0) }
        modoLocal = RespaldoReglas.modo(calle: desdeCalle, conferencia: conferencia != nil)
        causaLocal = c
        guard arrancarRespaldo(frase: RespaldoReglas.frase(c, conectada: conectada, conPedido: conPedido), nota: nota,
                               vigilar: RespaldoReglas.vuelveSola(c) && !volvioOtra) else { causaLocal = nil; return false }
        // Juan, 24-nov-2026: ni se dice ni se ve en grande; solo la marca chica del diagnóstico (los pasos).
        let aviso = RespaldoReglas.aviso(c)
        paso(aviso + " · " + (local?.descripcion ?? ""))
        infoBloqueo("Te escucho…")
        UserDefaults.standard.set(aviso, forKey: "voz_ultimo_aviso")
        local?.modoRegistro = modoLocal   // el tiempo de cada turno va al Hub con su modo (VozFluidaReglas)
        reportarLocal("entra", c, detalle: detalle)
        return true
    }

    /// ElevenLabs no siguió (sin créditos o no conectó al empezar): se cierra ese socket y Alma sigue con su voz local.
    private func pasarALocal(_ c: RespaldoReglas.Causa, por m: String, conectada: Bool) {
        paso((conectada ? "Se cortó la voz (" : "ElevenLabs no conectó (") + m + "): " + RespaldoReglas.aviso(c))
        if c == .creditos { falloCreditos = Date(); probandoEleven = false; reportarLocal("eleven_fallo", c, detalle: m) }
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; aConferencia = false
        relojEspera?.invalidate(); relojEspera = nil; herramienta = false
        relojRespaldo?.invalidate(); relojRespaldo = nil
        let viejo = ws, viejaSesion = sesionURL
        ws = nil; sesionURL = nil
        viejo?.cancel(with: .goingAway, reason: nil); viejaSesion?.finishTasksAndInvalidate()
        local?.parar(); local = nil
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        intentoConexion += 1   // el reloj de «no contestó» de ese intento ya no cuenta
        if !arrancarLocal(c, conectada: conectada, detalle: m) {
            fallo(c == .creditos ? "Se acabaron los créditos de voz de ElevenLabs y la voz local no está lista: falta el permiso del dictado (Ajustes del iPhone → Alma → Reconocimiento de voz). Mientras, escríbele por el chat." : m, conexion: true)
        }
    }

    /// El registro de la voz local en el Hub (acción vozLocal): entra, sale, y si ElevenLabs falló por créditos o volvió a
    /// conectar. Sin nada de la plática. Sin internet no se manda (no hace falta: la voz de respaldo ya lo dice en los pasos).
    private func reportarLocal(_ evento: String, _ c: RespaldoReglas.Causa?, detalle: String) {
        guard Senal.shared.hayRed, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
              let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 20
        r.httpBody = try? JSONSerialization.data(withJSONObject: RespaldoReglas.registro(token: token, sesion: sesion, evento: evento, causa: c, modo: modoLocal,
                                                                                        voz: local?.descripcion ?? "", detalle: detalle))
        URLSession.shared.dataTask(with: r) { _, _, _ in }.resume()
    }

    /// Se cortó la voz de ElevenLabs con la señal mala: se cierra ese socket y Alma sigue sin colgar.
    private func pasarARespaldo(por m: String, conectada: Bool) {
        paso("Se cortó la voz (" + m + "): Alma sigue con la voz de respaldo")
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; aConferencia = false
        relojEspera?.invalidate(); relojEspera = nil; herramienta = false
        let viejo = ws, viejaSesion = sesionURL
        ws = nil; sesionURL = nil
        viejo?.cancel(with: .goingAway, reason: nil); viejaSesion?.finishTasksAndInvalidate()
        local?.parar(); local = nil
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        intentoConexion += 1   // el reloj de «no contestó en 12 s» de ese intento ya no cuenta
        if !arrancarRespaldo(frase: conectada ? RespaldoReglas.fraseSeFue : RespaldoReglas.fraseAlEmpezar) { fallo(m) }
    }

    // MARK: - Maricarmen, el alter ego de Alma (Hub #666, MaricarmenReglas.swift)

    /// «Pásame con Maricarmen»: se cierra ElevenLabs (o la voz de respaldo) y sigue Maricarmen con la voz del iPhone, sin colgar.
    /// No vuelve sola con buena señal: Juan la pidió. Sin el permiso del dictado no se cambia y Alma lo dice.
    private func pasarAMaricarmen() {
        guard let l = ClaudioLocal(maricarmen: MaricarmenReglas.saludo) else {
            paso("Maricarmen no está lista (falta el permiso del dictado o no está disponible)")
            if ws != nil { mandar(["type": "contextual_update", "text": "Juan pidió pasar con Maricarmen, tu alter ego local, pero falta el permiso del dictado en el iPhone. Díselo en una frase: «" + MaricarmenReglas.noLista + "»"]) }
            return
        }
        paso("Juan pidió a Maricarmen: sigue su alter ego, sin ElevenLabs")
        relojLargo?.invalidate(); relojLargo = nil; vigiaLargo?.invalidate(); vigiaLargo = nil; aConferencia = false
        relojEspera?.invalidate(); relojEspera = nil; herramienta = false
        relojRespaldo?.invalidate(); relojRespaldo = nil
        let viejo = ws, viejaSesion = sesionURL
        ws = nil; sesionURL = nil
        viejo?.cancel(with: .goingAway, reason: nil); viejaSesion?.finishTasksAndInvalidate()
        local?.parar(); local = nil
        player.stop(); if engine.isRunning { player.play() }; finVozAlma = Date(); ventanasAlma = []; Retransmision.shared.corte(); BocinasGoogle.shared.corte()
        intentoConexion += 1   // el reloj de «no contestó en 12 s» de ese intento ya no cuenta
        local = l
        l.paso = { [weak self] t in self?.paso(t) }
        l.conVoz = { [weak self] in self.map { SoloTextoReglas.suena($0.modoTexto) } ?? true }   // en solo texto, su texto sale al momento (ClaudioLocalReglas.textoAlMomento)
        l.alEvento = { [weak self, weak l] ev in
            guard let self, let l, self.local === l else { return }
            self.mensaje(ev)
        }
        conectarGuardados(l)
        inicioEnviado = true; saludoDesde = nil; colaVoz = []; antesDeFicha = []; cambiando = false
        l.empezar()
    }

    /// Cada 2 s: con la señal estable 20 s y en un silencio, Alma vuelve a su voz de siempre (se reabre la conversación con
    /// ElevenLabs, con lo último que se dijo). Si no resulta, la próxima vez espera 2 min.
    private func vigilarRespaldo() {
        relojRespaldo?.invalidate()
        relojRespaldo = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self, let l = self.local, l.modo == .respaldo, self.estado == .hablando else { t.invalidate(); return }
            let s = Senal.shared
            guard RespaldoReglas.volver(hayRed: s.hayRed, buenaDesde: s.buenaDesde, quieto: l.quieto && !self.cambiando, ultimoIntento: self.intentoVolver, ahora: Date()) else { return }
            guard !PedidosGuardados.shared.porPreguntar, !PedidosGuardados.shared.esperaSiONo else { return }   // primero «¿Los mando?», y su respuesta
            t.invalidate(); self.relojRespaldo = nil
            self.intentoVolver = Date()
            if self.causaLocal == .otra { self.volvioOtra = true }   // Respaldo de voz local: una sola vuelta por llamada
            self.reabrir(por: self.causaLocal == .otra ? "vuelvo a intentar ElevenLabs" : "volvió la señal",
                         frase: self.causaLocal == .otra ? RespaldoReglas.fraseVolvio : RespaldoReglas.fraseVuelve, porClaudio: false)
        }
    }

    private func avisar() { emitir(resumen) }
    private func emitir(_ e: [String: Any]) { alEvento?(e) }
    /// Qué herramienta usa Alma ahora mismo: la isla del chat de voz (Hub, js/alma-chatvoz.js) lo dice en español («Leyendo mensajes…»).
    /// Aquí solo va el nombre de la herramienta, nunca lo que buscó. Sin id y sin correr: ninguna (Juan la interrumpió).
    private func avisarHerramienta(_ id: String, nombre: String, corre: Bool) {
        emitir(["tipo": "herramienta", "id": id, "nombre": nombre, "on": corre, "conv": idLlamada ?? ""])
    }

    /// Un segundo de silencio en WAV (PCM 16 bits, 8 kHz) para repetir sin fin.
    static func wavSilencio() -> Data? {
        let hz: UInt32 = 8000, muestras = Int(hz), bytes = UInt32(muestras * 2)
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(36 + bytes); d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(hz); u32(hz * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(bytes); d.append(Data(count: Int(bytes)))
        return d
    }
}

/// Guardado en el llavero de este equipo (la sesión es una llave: no va en las preferencias).
enum Llave {
    static func guardar(_ k: String, _ v: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.spacioam.alma.voz", kSecAttrAccount as String: k]
        SecItemDelete(base as CFDictionary)
        var q = base; q[kSecValueData as String] = Data(v.utf8); q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
    static func leer(_ k: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.spacioam.alma.voz", kSecAttrAccount as String: k,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    /// Borra una entrada (la huella de Voice ID al borrarla en Ajustes).
    static func borrar(_ k: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.spacioam.alma.voz", kSecAttrAccount as String: k]
        SecItemDelete(q as CFDictionary)
    }
}

/// Las opciones de iOS de cada momento (la lógica, sin iOS, en AudioCalle.swift con sus pruebas).
extension AudioCalle {
    static func ios(_ o: Set<OpcionAudio>) -> AVAudioSession.CategoryOptions {
        var r: AVAudioSession.CategoryOptions = []
        if o.contains(.mezclar) { r.insert(.mixWithOthers) }
        if o.contains(.bajarOtras) { r.insert(.duckOthers) }
        if o.contains(.pausarHablado) { r.insert(.interruptSpokenAudioAndMixWithOthers) }
        if o.contains(.parlante) { r.insert(.defaultToSpeaker) }
        if o.contains(.audifonos) { r.insert(.allowBluetoothA2DP) }
        if o.contains(.manosLibres) { r.insert(.allowBluetooth) }
        return r
    }
    /// Lo que tiene puesto la sesión, en las mismas palabras (bajar las otras ya mezcla: no se cuenta «mezclar» aparte).
    static func desde(ios o: AVAudioSession.CategoryOptions) -> Set<OpcionAudio> {
        var r = Set<OpcionAudio>()
        let baja = o.contains(.duckOthers), pausa = o.contains(.interruptSpokenAudioAndMixWithOthers)
        if o.contains(.mixWithOthers) && !baja && !pausa { r.insert(.mezclar) }
        if baja { r.insert(.bajarOtras) }
        if pausa { r.insert(.pausarHablado) }
        if o.contains(.defaultToSpeaker) { r.insert(.parlante) }
        if o.contains(.allowBluetoothA2DP) { r.insert(.audifonos) }
        if o.contains(.allowBluetooth) { r.insert(.manosLibres) }
        return r
    }
    /// Lo que eligió Juan en Ajustes: «Bajar la música cuando Alma hable» en el Modo calle y en conferencia.
    static var bajaCalleAhora: Bool { bajaEnCalle(UserDefaults.standard.object(forKey: claveCalle) as? Bool) }
    static var bajaConferenciaAhora: Bool { bajaEnConferencia(UserDefaults.standard.object(forKey: claveConferencia) as? Bool) }
}
