import AVFoundation
import CallKit
import Speech
import UIKit

/// Modo conferencia (el botón entre Ajustes y la roca del inicio): un solo modo, inteligente. Alma escucha una reunión,
/// una conferencia, una llamada o un dictado SIN la llamada de ElevenLabs: los silencios no cuestan nada.
///   · El iPhone transcribe en el teléfono (gratis) y, a la vez, graba el audio en el teléfono en partes de 5 min.
///   · Cada tramo dicho (se corta en las pausas) queda con su hora; cada 90 s se manda al Hub (acción «conferencia»).
///   · El Hub decide con los primeros minutos: una persona → dictado (el audio se borra sin subirse); varias → reunión:
///     se suben las partes (también las de antes) y ElevenLabs las transcribe distinguiendo las voces.
///   · Si alguien dice «Alma, …», se enciende la llamada real con la señal, con lo último que se dijo como contexto; si solo
///     dijeron «Alma», ella contesta con un saludo corto y natural. Alma responde y se queda en la llamada (conversación
///     continua, LlamadaContinua.swift): se le puede seguir hablando sin decir «Alma». Tras un silencio la app cierra sola
///     esa llamada, sin despedida, y vuelve a escuchar aquí; lo hablado con Alma queda de contexto para la próxima vez.
///   · Escuchar no le quita el sonido a las otras apps (la sesión se mezcla); solo la llamada real lo toma. El micrófono queda
///     encendido entre tramos: solo se cambia el reconocimiento.
///   · Encendida por «Alma» en el Modo Inicio: se apaga sola a los 7 min sin «Alma» y al salir de la app. Encendida con el
///     botón (o el anillo) sigue como siempre, también en segundo plano.
///   · Al apagarlo, el Hub lo clasifica (reunión, conferencia, llamada o memo · esfera · proyecto), resume los acuerdos y
///     lo deja en Pendientes. No se guarda audio: solo el texto.
///   · Mientras está encendida, la pantalla no se bloquea sola (para ver las animaciones de la roca). Si la bloqueas con el
///     botón de un lado, se bloquea como siempre y Alma sigue escuchando. Al apagarla, el bloqueo automático vuelve.
final class Conferencia {
    static let shared = Conferencia()
    private(set) var activa = false
    /// Silenciada (el botón del micrófono en el inicio): el modo sigue encendido —el reloj de apagado, lo ya oído, el
    /// envío al Hub—, pero el micrófono no oye. Al apagar la conferencia se quita sola.
    private(set) var mudo = false
    var alEvento: (([String: Any]) -> Void)?

    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private var motor = AVAudioEngine()          // se rehace si iOS reinicia el audio (mediaServicesWereReset)
    private var formatoMotor: AVAudioFormat?
    private var pedido: SFSpeechAudioBufferRecognitionRequest?   // con `candado`: también lo usa el hilo del micrófono
    /// El texto (de cualquiera de las versiones que propone el reconocedor) donde alguien dijo «Alma»; nil si nadie.
    private var conAlma: String?
    /// Encendida por «Alma» en el Modo Inicio (no con el botón): se apaga al salir de la app.
    private var porVoz = false
    /// Otra app (o una llamada de teléfono) tomó el audio: se espera a que lo devuelva.
    private var interrumpida = false
    private var tarea: SFSpeechRecognitionTask?
    private var vuelta = 0                      // cada reconocimiento nuevo; los avisos de uno viejo se ignoran
    private var id = ""
    private var actual = ""                     // lo que va del tramo, reconocido en vivo
    /// «Alma, …» a medias: el dictado cerró la frase en una pausa corta y Juan no había terminado (PedidoCalle.seguir).
    /// El tramo siguiente empieza con esto y le suma lo nuevo (Juan, 4-dic-2026: «me corta a media explicación»).
    private var arrastre: String?
    private var ultimoCambio = Date(), inicioTramo = Date(), inicio = Date()
    /// La última vez que cambió lo que se oye (alguien hablando): el aviso hablado espera el silencio (MomentoAviso).
    var ultimaVoz: Date { ultimoCambio }
    /// Cuándo terminó la última llamada con Alma desde la conferencia: el aviso puede salir justo después (MomentoAviso).
    private(set) var finLlamada: Date?
    private var pendiente: [String] = []        // tramos por mandar al Hub
    private var reciente: [String] = []         // los últimos tramos: el contexto si llaman a Alma
    private var reloj: Timer?, envio: Timer?
    private var enLlamada = false
    /// El audio en el teléfono, por partes. Solo sale del teléfono si el Hub dice que es una reunión.
    private var archivo: AVAudioFile?, archivoDesde = Date(), parte = 0, archivoFormato: AVAudioFormat?
    /// Escucha por el micrófono de la voz (VozNativa, ya abierto con «Alma con el anillo») en vez de abrir otro.
    private var compartido = false
    private var partes: [Int: URL] = [:]        // partes cerradas que todavía no se suben
    private var reunion = false
    private var subidas = 0                     // partes que ya llegaron al Hub (se las espera antes de cerrar)
    private let candado = NSLock()
    /// Encendida por una llamada larga: si en `apagarTras` segundos nadie dice «Alma», se apaga sola. (Encendida a mano o con
    /// el anillo queda prendida hasta que la apaguen.) El reloj vuelve a empezar después de cada vez que la llaman.
    private var apagarTras: TimeInterval?, relojApagar: Timer?
    /// Alma acaba de decir un aviso (lo que terminó en segundo plano: «Listo: …», la respuesta lista): lo que
    /// contesten en estos segundos abre la llamada con el aviso de contexto, sin tener que decir «Alma». «No» o «luego»: nada.
    private var respuestaHasta: Date?, respuestaAviso = "", respuestaId: String?
    /// El juez del aviso del Hub está decidiendo si lo que dijeron le responde (RespuestaAviso.swift): no se escucha otro tramo.
    private var juzgando = false
    /// Modo instrucción: tras un «Alma» solo, hasta cuándo la frase que sigue va como instrucción (ModoVozReglas.esperaFrase).
    private var instrHasta: Date?
    private func armarApagado() {
        relojApagar?.invalidate(); relojApagar = nil
        guard let t = apagarTras else { return }
        relojApagar = Timer.scheduledTimer(withTimeInterval: t, repeats: false) { [weak self] _ in
            guard let self, self.activa, !self.enLlamada else { return }
            self.apagar()
        }
    }

    // MARK: - Notas de una reunión (NotasReunionReglas.swift; Hub specs/2026-12-27-notas-de-reunion)

    private let llamadas = CXCallObserver()
    private var ultimoSonido = Date()           // con `candado`: la última vez que el micrófono trajo algo que no son ceros
    private var oyoAlgo = false                 // ¿se guardó algún tramo?
    private var ultimoOye = NotasReunionReglas.Oye.si, avisoDado = false
    /// La transcripción a la vista: la última frase siempre; las líneas, solo si la página abrió el panel. Nada se escribe en disco.
    private var transcripcion: [String] = []
    var verVivo = false { didSet { if activa { emitirVivo(ya: true) } } }
    private var vivoT = Date.distantPast, vivoIba = ""

    private func oyeAhora() -> NotasReunionReglas.Oye {
        guard activa, !enLlamada, !mudo else { return .si }
        candado.lock(); let quieto = Date().timeIntervalSince(ultimoSonido); candado.unlock()
        return NotasReunionReglas.oye(llamadaActiva: llamadas.calls.contains { !$0.hasEnded }, interrumpida: interrumpida,
                                      microfono: compartido || motor.isRunning, sinSonido: quieto)
    }
    /// Lo que va cambiando (lo dicho, si oye o no) a la página: como mucho una vez por segundo y solo con la app a la vista.
    private func emitirVivo(ya: Bool = false) {
        guard ya || Date().timeIntervalSince(vivoT) >= 1 else { return }
        vivoT = Date()
        let o = oyeAhora()
        if o != ultimoOye { ultimoOye = o; if o != .si { avisarQueNoOigo() } }
        guard UIApplication.shared.applicationState == .active else { return }
        let va = o.rawValue + "|" + String(transcripcion.count) + "|" + actual
        guard ya || va != vivoIba else { return }
        vivoIba = va
        var e = resumen; e["enLlamada"] = enLlamada; alEvento?(e)
    }
    /// Una sola notificación por reunión, y solo si la app no está a la vista (ahí ya lo dice la pantalla).
    private func avisarQueNoOigo() {
        guard !porVoz, !avisoDado, UIApplication.shared.applicationState != .active else { return }
        let mia = id
        // Un cambio de ruta dura un momento: solo si a los 8 s sigue sin oír.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.activa, self.id == mia, !self.avisoDado else { return }
            let sigue = self.oyeAhora(); guard sigue != .si else { return }
            self.avisoDado = true
            Notificaciones.shared.mostrar(id: "notas-no-oigo-" + mia, texto: NotasReunionReglas.aviso(sigue), titulo: "No oigo la reunión")
        }
    }
    /// «Toma notas» con la escucha ya encendida por «Alma» (se apagaba sola): ahora se queda hasta que la terminen.
    private func quedarse() {
        porVoz = false; apagarTras = nil; relojApagar?.invalidate(); relojApagar = nil
        anunciar(); emitir()
    }
    /// El Hub sabe que hay notas abiertas (no ofrece tomarlas ni avisa que faltaron) y Juan recuerda decirlo a los demás.
    private func anunciar() {
        llamar(["que": "empieza", "id": id], accion: "conferencia", timeout: 20) { _ in }
        if UIApplication.shared.applicationState != .active {
            Notificaciones.shared.mostrar(id: "notas-" + id, texto: NotasReunionReglas.avisales, titulo: "Tomando notas")
        }
    }

    private init() {
        let nc = NotificationCenter.default
        // Encendida por «Alma» (no con el botón): no sigue escuchando con la app en segundo plano.
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.activa, self.porVoz, !self.enLlamada else { return }
            self.apagar()
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, self.activa, let t = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            if t == AVAudioSession.InterruptionType.began.rawValue {
                guard !self.enLlamada, !self.mudo else { return }
                self.interrumpida = true; self.vuelta += 1; self.guardarTramo(); self.detener(); self.emitirVivo(ya: true)
            } else { self.volverAEscuchar(tras: 0.5) }
        }
        // Si iOS no avisa que terminó la interrupción, al volver a la app se escucha otra vez.
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.interrumpida else { return }
            self.volverAEscuchar(tras: 0.5)
        }
        // iOS reinició el audio: el motor viejo ya no sirve; se hace otro y se vuelve a escuchar.
        nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.vuelta += 1; self.detener(); self.motor = AVAudioEngine(); self.formatoMotor = nil
            if self.activa { self.cerrarArchivo(); self.volverAEscuchar(tras: 1) }
        }
    }
    private func volverAEscuchar(tras t: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
            guard let self, self.activa else { return }
            self.interrumpida = false
            if !self.enLlamada, !self.mudo { self.escuchar() }
        }
    }

    /// `musica`: «Bajar la música cuando Alma hable» (AudioCalle; apagado de fábrica en conferencia), para pintar Ajustes.
    /// `notas`: la pidieron (el botón o «toma notas»), no la encendió «Alma» por unos minutos. `vivo`: lo último que se dijo.
    var resumen: [String: Any] {
        var e: [String: Any] = ["tipo": "conferencia", "activa": activa, "voces": reunion, "minutos": activa ? Int(Date().timeIntervalSince(inicio) / 60) : 0, "mudo": mudo,
                                "musica": AudioCalle.bajaConferenciaAhora]
        guard activa else { return e }
        let o = oyeAhora()
        e["notas"] = !porVoz; e["oye"] = o.rawValue; e["aviso"] = NotasReunionReglas.aviso(o)
        e["vivo"] = String((actual.isEmpty ? (transcripcion.last ?? "") : actual).suffix(200))
        if verVivo { e["lineas"] = Array(transcripcion.suffix(200)); e["ahora"] = actual }
        return e
    }

    func poner(_ on: Bool) { if !on { apagar() } else if activa { quedarse() } else { encender() } }

    /// Silenciar o volver a escuchar sin apagar el modo. Con `on`: cierra el tramo (no se pierde), deja de oír (el
    /// reconocedor y el motor o el oyente de VozNativa, como al apagar) y conserva todo lo demás. Con `off`: escucha otra vez.
    func silenciar(_ on: Bool) {
        guard activa else { mudo = false; emitir(); return }
        guard on != mudo else { emitir(); return }
        mudo = on
        if on {
            vuelta += 1   // los avisos del reconocimiento que se corta se ignoran (que no reintente ni pase al siguiente tramo)
            if !enLlamada { reloj?.invalidate(); reloj = nil }   // en llamada, ese reloj es el que espera que cuelguen: se queda
            guardarTramo(); detener()
        } else {
            escuchar()   // si Alma está en una llamada, volverá a escuchar sola al colgar
        }
        emitir()
    }

    /// `pedido`: viene del Modo Inicio (EscuchaInicio.swift); «Alma, …» (o "" si solo la llamaron) se atiende de una vez.
    /// `contexto`: lo que se venía hablando (el Modo Inicio o la llamada larga): si llaman a Alma, lo lleva de contexto.
    /// `porVoz`: la encendió «Alma» en el Modo Inicio (no el botón): se apaga al salir de la app.
    func encender(pedido: String? = nil, contexto: [String] = [], alFallar: (() -> Void)? = nil, apagarTras: TimeInterval? = nil, porVoz: Bool = false) {
        guard !activa else { emitir(); return }
        self.apagarTras = apagarTras; self.porVoz = porVoz; interrumpida = false
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                DispatchQueue.main.async {
                    guard st == .authorized, mic, self.reconocedor?.isAvailable == true else {
                        self.alEvento?(["tipo": "conferencia", "activa": false, "error": "Activa el micrófono y el reconocimiento de voz para Alma en Ajustes del iPhone."]); alFallar?(); return
                    }
                    EscuchaInicio.shared.detener()   // el modo conferencia tiene su propio despertar
                    if ModoAlice.shared.activo { ModoAlice.shared.apagar() }   // un modo a la vez (Modo Alice, Hub #988)
                    if ModoCalle.shared.encendido { ModoCalle.shared.poner(false, por: .conferencia) }   // uno u otro: no van juntos
                    self.activa = true; self.mudo = false; self.id = "cf" + String(Int(Date().timeIntervalSince1970)); self.inicio = Date()
                    self.pendiente = []; self.reciente = Array(contexto.suffix(8)); self.enLlamada = false
                    self.transcripcion = []; self.oyoAlgo = false; self.avisoDado = false; self.ultimoOye = .si; self.vivoIba = ""
                    self.candado.lock(); self.ultimoSonido = Date(); self.candado.unlock()
                    self.reunion = false; self.parte = 0; self.subidas = 0; self.partes = [:]; self.cerrarArchivo(); self.borrarViejos()
                    // Sin señal al encender (tampoco al abrir la app): la única señal es la de la llamada a Alma.
                    if let pedido { self.despertar(pedido, texto: "") } else { self.escuchar() }
                    self.envio = Timer.scheduledTimer(withTimeInterval: 90, repeats: true) { [weak self] _ in self?.mandar(fin: false) }
                    self.armarApagado()
                    Conferencia.pantallaDespierta(true)
                    if !porVoz { self.anunciar() }
                    self.emitir()
                }
            }
        }
    }

    private func apagar() {
        guard activa else { emitir(); return }
        let pedidas = !porVoz, minuto = Date().timeIntervalSince(inicio) > 60, comoOia = oyeAhora()
        mudo = false
        reloj?.invalidate(); reloj = nil; envio?.invalidate(); envio = nil
        relojApagar?.invalidate(); relojApagar = nil; apagarTras = nil; porVoz = false; interrumpida = false; respuestaHasta = nil
        arrastre = nil; guardarTramo(); detener()
        cerrarArchivo()
        if reunion { subirPartes { [weak self] in self?.mandar(fin: true) } } else { mandar(fin: true); borrarPartes() }
        activa = false; enLlamada = false
        transcripcion = []; verVivo = false
        if pedidas, minuto, let m = NotasReunionReglas.sinNota(oyo: oyoAlgo, ultimo: comoOia == .si ? ultimoOye : comoOia) {
            if UIApplication.shared.applicationState == .active { alEvento?(["tipo": "conferencia", "activa": false, "sinNota": m]) }
            else { Notificaciones.shared.mostrar(id: "notas-vacia-" + id, texto: m, titulo: "No hay nota") }
        }
        Conferencia.pantallaDespierta(false)
        // Con «Alma con el anillo» el audio no se suelta: así el próximo doble toque llega aunque el teléfono esté bloqueado.
        if VozNativa.shared.anilloListo { VozNativa.shared.listaTrasConferencia() }
        else { VozNativa.soltarAudio() }   // sin anillo: se suelta el audio (si nadie más escucha) y las otras apps siguen
        emitir()
        EscuchaInicio.shared.liberar()   // de vuelta al Modo Inicio (otro minuto de escucha)
    }

    /// La pantalla no se apaga sola mientras la conferencia está encendida (Juan, 16-nov-2026). Solo quita el bloqueo
    /// automático: el botón de un lado la sigue bloqueando. Al apagar la conferencia vuelve el bloqueo automático.
    private static func pantallaDespierta(_ on: Bool) {
        if UIApplication.shared.isIdleTimerDisabled != on { UIApplication.shared.isIdleTimerDisabled = on }
    }

    /// Escucha un tramo: abre el micrófono si hace falta (el de la voz si está abierto, o el propio con la sesión que se
    /// mezcla) y empieza un reconocimiento nuevo. Entre tramos el micrófono sigue encendido: solo se cambia el pedido.
    private func escuchar() {
        guard activa, !enLlamada, !mudo, !interrumpida else { return }
        let voz = VozNativa.shared
        if !compartido, !motor.isRunning { candado.lock(); ultimoSonido = Date(); candado.unlock() }   // micrófono recién abierto: el silencio se cuenta desde aquí
        if voz.microfonoListo, let formato = voz.formatoOyente {
            // El micrófono de la voz ya está abierto: se escucha por él (dos micrófonos a la vez dejan mudo a uno).
            if !compartido {
                detener(); compartido = true
                voz.ponerOyente("conferencia") { [weak self] b in self?.oir(b) }
            }
            rotarArchivo(formato)
        } else {
            if compartido { voz.quitarOyente("conferencia"); compartido = false }
            if !motor.isRunning {
                VozNativa.sesionEscucha()   // se mezcla: las otras apps siguen sonando
                let entrada = motor.inputNode, formato = entrada.outputFormat(forBus: 0)
                guard formato.sampleRate > 0 else { reintentar(); return }
                // iOS cambiando la ruta (WhatsApp toma el audio, Bluetooth): sin cerrar la app, otro intento en un momento.
                guard TapSeguro.instalar(en: entrada, buffer: 1024, formato: formato, bloque: { [weak self] b, _ in self?.oir(b) }) else {
                    reintentar(tras: TapSeguro.esperaSiguiente); return
                }
                rotarArchivo(formato); formatoMotor = formato
                motor.prepare()
                do { try motor.start() } catch { reintentar(); return }
            } else if let f = formatoMotor { rotarArchivo(f) }
        }
        nuevoPedido()
        voz.precargarSiToca()   // la ficha del Hub queda pedida: si dicen «Alma», la llamada no la espera
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.revisar() }
    }

    /// Lo que oye el micrófono (hilo del micrófono): va al reconocimiento del tramo y a la parte de audio en el teléfono.
    private func oir(_ b: AVAudioPCMBuffer) {
        var pico: Float = 0
        if let c = b.floatChannelData?[0] { for i in stride(from: 0, to: Int(b.frameLength), by: 8) { pico = max(pico, abs(c[i])) } } else { pico = 1 }
        candado.lock(); pedido?.append(b); try? archivo?.write(from: b)
        if pico > NotasReunionReglas.pisoSonido { ultimoSonido = Date() }
        candado.unlock()
    }

    /// Parte de audio nueva cada 5 min (o si cambió el formato del micrófono).
    private func rotarArchivo(_ f: AVAudioFormat) {
        if archivo == nil || archivoFormato != f || Date().timeIntervalSince(archivoDesde) > 300 { cerrarArchivo(); abrirArchivo(f) }
    }

    /// Un reconocimiento nuevo para el tramo, con el micrófono como esté.
    private func nuevoPedido() {
        tarea?.cancel(); tarea = nil
        let p = SFSpeechAudioBufferRecognitionRequest(); p.shouldReportPartialResults = true
        if reconocedor?.supportsOnDeviceRecognition == true { p.requiresOnDeviceRecognition = true }
        if #available(iOS 16, *) { p.addsPunctuation = true }
        p.contextualStrings = ["Alma"]   // que el reconocedor espere oír «Alma» (no «palma» ni «al ma»)
        candado.lock(); let viejo = pedido; pedido = p; candado.unlock()
        viejo?.endAudio()
        vuelta += 1; let mia = vuelta
        // Con un «Alma, …» a medias se sigue el mismo pedido: lo dicho queda y la pausa se sigue contando desde la última palabra.
        if let a = arrastre { actual = a; conAlma = a } else { actual = ""; conAlma = nil; inicioTramo = Date(); ultimoCambio = Date() }
        tarea = reconocedor?.recognitionTask(with: p) { [weak self] r, e in
            DispatchQueue.main.async {
                guard let self, self.vuelta == mia, self.activa, !self.enLlamada, !self.mudo, !self.juzgando else { return }
                if let r {
                    let base = self.arrastre, nuevo = r.bestTranscription.formattedString
                    let t = base.map { PedidoCalle.unir($0, nuevo) } ?? nuevo
                    if t != self.actual { self.actual = t; self.ultimoCambio = Date() }
                    self.conAlma = base.map { PedidoCalle.unir($0, Conferencia.versionConAlma(r) ?? nuevo) } ?? Conferencia.versionConAlma(r)
                    // Al cerrar el tramo (o si falla) primero se mira si llamaron a Alma; solo si no, sigue el siguiente.
                    if r.isFinal, !self.llamaron() { self.siguienteTramo() }
                } else if e != nil, !self.llamaron() { self.siguienteTramo() }
            }
        }
    }

    private func reintentar(tras t: TimeInterval = 2) {
        reloj?.invalidate(); reloj = nil   // que revisar() no lo vuelva a intentar mientras tanto
        detener(); emitirVivo(ya: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in self?.escuchar() }
    }

    /// Cada cuarto de segundo: ¿llamaron a Alma?, ¿terminó una frase (pausa)?, ¿el tramo ya es largo?
    private func revisar() {
        guard activa, !enLlamada, !mudo, !interrumpida, !juzgando else { return }
        emitirVivo()
        let quieto = Date().timeIntervalSince(ultimoCambio)
        if instruccionSiguiente(quieto: PedidoCalle.pausa(para: actual)) { return }
        // Solo «Alma» (sin pedido): despierta rápido (0,7 s quieto). Con pedido, espera su pausa (PedidoCalle.pausa(para:):
        // más larga si es una explicación o si quedó colgando) y mientras tanto no se cambia de tramo.
        if let a = conAlma, let pide = Conferencia.pedidoAAlma(a) {
            if PedidoCalle.listo(pide: pide, quieto: quieto, lleva: Date().timeIntervalSince(inicioTramo)) { respuestaHasta = nil; despertar(pide, texto: a) }
            return
        }
        if respondio(quieto: PedidoCalle.pausa(para: actual)) { return }
        // El micrófono de la voz se abrió (o se cerró) mientras escuchaba, o iOS apagó el propio: se cambia al que corresponde.
        let v = VozNativa.shared
        if compartido != v.microfonoListo, v.estado == .lista || v.estado == .apagada { siguienteTramo(); return }
        if !compartido && !motor.isRunning { siguienteTramo(); return }
        if (!actual.isEmpty && quieto > 2.5) || Date().timeIntervalSince(inicioTramo) > 50 { siguienteTramo() }
    }

    /// ¿Llamaron a Alma en este tramo (o contestaron su aviso)? Entonces despierta y no se empieza otro.
    private func llamaron() -> Bool {
        if instruccionSiguiente(quieto: 0) { return true }
        if respondio(quieto: 0) { return true }
        guard let a = conAlma, let pide = Conferencia.pedidoAAlma(a) else { return false }
        // El dictado cerró en una pausa corta y Juan no ha terminado: el mismo pedido sigue en un tramo nuevo.
        if PedidoCalle.seguir(pide: pide, quieto: Date().timeIntervalSince(ultimoCambio), lleva: Date().timeIntervalSince(inicioTramo)) {
            arrastre = a; escuchar(); return true
        }
        despertar(pide, texto: a); return true
    }

    /// Alma dijo un aviso (ModoCalle.procesarAvisos): durante 8 s lo que digas es la respuesta, sin «Alma».
    func esperarRespuesta(aviso: String, id: String? = nil) {
        guard activa, !enLlamada, !mudo, !interrumpida else { return }
        guardarTramo()   // lo que se venía diciendo (y la voz de Alma) queda en su tramo; la respuesta empieza limpia
        respuestaAviso = aviso; respuestaId = id; respuestaHasta = Date().addingTimeInterval(8)
        escuchar()
    }

    /// ¿Contestaron el aviso? Con una pausa de `quieto` s tras hablar: «no», «luego» o «después» solo cierran la espera;
    /// cualquier otra cosa abre la llamada con el aviso de contexto. Si empezaron a hablar a tiempo, se espera a que terminen.
    private func respondio(quieto: TimeInterval) -> Bool {
        guard let h = respuestaHasta else { return false }
        let dicho = actual.trimmingCharacters(in: .whitespacesAndNewlines)
        if dicho.isEmpty { if Date() > h { respuestaHasta = nil }; return false }
        if Date() > h.addingTimeInterval(15) { respuestaHasta = nil; return false }
        guard Date().timeIntervalSince(ultimoCambio) >= quieto else { return false }
        respuestaHasta = nil
        let id = respuestaId; respuestaId = nil
        // Contestó «no» o «luego»: sale de la rotación de avisos (RitmoAvisos); sin respuesta, se recuerda después.
        if RespuestaAviso.esNoOLuego(dicho) { if let id { DispatchQueue.main.async { ModoCalle.shared.avisoAtendido(id) } }; return false }
        // ¿De verdad le contestó? (Juan, 17-nov-2026; RespuestaAviso.swift): antes cualquier voz abría la llamada. El juez del
        // aviso del Hub lo decide; si es otra plática o ruido, nada suena, no se abre la llamada y el aviso vuelve después.
        // Mientras tanto no se escucha otro tramo (juzgando). Sin respuesta del Hub a tiempo, se abre como antes.
        let aviso = respuestaAviso, conA = conAlma
        juzgando = true
        ModoCalle.shared.llamarHub(["texto": dicho, "aviso": aviso, "aviso_id": id ?? ""], accion: "avisoRespuesta", timeout: RespuestaAviso.espera) { [weak self] j in
            guard let self, self.juzgando else { return }
            self.juzgando = false
            guard self.activa, !self.enLlamada, !self.mudo, !self.interrumpida else { return }
            if RespuestaAviso.callar(avisoRespuesta: j) {
                ModoCalle.shared.anotar("Tras el aviso: " + RespuestaAviso.motivo(j) + "; Alma se queda callada")
                self.siguienteTramo(); return
            }
            if let id { ModoCalle.shared.avisoAtendido(id) }
            self.reciente.append("[Alma te avisó] " + aviso)
            self.despertar(conA.flatMap { Conferencia.pedidoAAlma($0) } ?? dicho, texto: conA ?? "")
        }
        return true
    }

    /// Busca «Alma» en todas las versiones que propone el reconocedor (no solo la más probable): devuelve esa versión.
    static func versionConAlma(_ r: SFSpeechRecognitionResult) -> String? {
        r.transcriptions.map { $0.formattedString }.first { pedidoAAlma($0) != nil }
    }

    /// Cómo puede oír el reconocedor «Alma» (en el texto sin acentos ni mayúsculas), siempre como palabra entera:
    ///   · «alma» y «halma» (la h no suena);
    ///   · «al ma» y «el ma» (la partió en dos);
    ///   · «palma», solo al empezar la frase («Palma, apunta…»): en medio de una frase casi siempre es la palabra palma.
    /// No se aceptan «alba», «salma», «calma» ni «palma» en medio de la frase: son palabras o nombres comunes y la
    /// despertarían sin que la llamen.
    private static let llamada = try! NSRegularExpression(pattern: "\\b(h?alma|[ae]l ma)\\b|(?:^|[.!?¿¡])\\W*(palma)\\b")

    /// Dónde nombraron a Alma por última vez en el texto llano (sin acentos ni mayúsculas); nil si nadie.
    private static func ultimaAlma(_ llano: String) -> Range<String.Index>? {
        guard let m = llamada.matches(in: llano, range: NSRange(llano.startIndex..., in: llano)).last else { return nil }
        return Range(m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 2), in: llano)
    }

    /// Lo que viene después de «Alma» (o "" si solo la llamaron); nil si nadie la nombró.
    static func pedidoAAlma(_ t: String) -> String? {
        let llano = t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
        guard let r = ultimaAlma(llano) else { return nil }
        let i = llano.distance(from: llano.startIndex, to: r.upperBound)
        let resto = String(t.dropFirst(i)).trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines))
        return resto
    }

    /// Lo que se dijo antes de «Alma» en el mismo tramo ("" si nada).
    static func antesDeAlma(_ t: String) -> String {
        let llano = t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
        guard let r = ultimaAlma(llano) else { return "" }
        let i = llano.distance(from: llano.startIndex, to: r.lowerBound)
        return String(t.prefix(i)).trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines))
    }

    /// El tramo terminó: se guarda y empieza otro (el micrófono no se reabre si sigue encendido).
    private func siguienteTramo() {
        guardarTramo(); escuchar()
    }

    private func guardarTramo() {
        let t = actual.trimmingCharacters(in: .whitespacesAndNewlines); actual = ""
        guard !t.isEmpty else { return }
        let h = DateFormatter(); h.dateFormat = "HH:mm"
        let l = "[\(h.string(from: inicioTramo))] \(t)"
        transcripcion.append(l); oyoAlgo = true
        pendiente.append(l); reciente.append(l); if reciente.count > 8 { reciente.removeFirst(reciente.count - 8) }
    }

    private func detener() {
        VozNativa.shared.quitarOyente("conferencia")
        tarea?.cancel(); tarea = nil
        candado.lock(); let p = pedido; pedido = nil; candado.unlock()
        p?.endAudio()
        if motor.isRunning { motor.inputNode.removeTap(onBus: 0); motor.stop() }
        compartido = false; conAlma = nil
    }

    /// Alguien dijo «Alma, …»: la llamada real se enciende con la señal, con el contexto de la reunión. Si solo dijeron
    /// «Alma», no se manda texto: Alma contesta con el saludo variado (VozNativa.saludoVariado) y escucha. `texto`: la versión donde se oyó.
    private func despertar(_ pide: String, texto: String) {
        arrastre = nil
        // «Alma, toma notas de esta reunión» / «Alma, termina las notas»: sin llamada. La orden no queda en la transcripción.
        if let p = NotasReunionReglas.entender(pide) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            actual = Conferencia.antesDeAlma(texto)
            if p == .terminar { apagar() } else { quedarse(); siguienteTramo() }
            return
        }
        if !texto.isEmpty { actual = texto }   // el tramo queda con la versión donde se oyó «Alma»
        // Modo instrucción (ModoVozReglas.swift): sin llamada. «Alma, <pedido>» va directo y se sigue escuchando; solo
        // «Alma» suena el inicio y la frase que sigue va como instrucción.
        switch ModoVozReglas.despertar(modo: ModoCalle.modoVoz, pide: pide) {
        case .conversar: break
        case .mandar(let p):
            instrHasta = nil
            ModoCalle.shared.mandarInstruccion(p)
            siguienteTramo(); return
        case .escuchar:
            VozNativa.shared.senal()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            guardarTramo(); instrHasta = Date().addingTimeInterval(ModoVozReglas.esperaFrase)
            escuchar(); return
        }
        guardarTramo(); detener(); reloj?.invalidate(); relojApagar?.invalidate()
        respuestaHasta = nil
        enLlamada = true; emitir()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let ctx = reciente.suffix(6).joined(separator: "\n")
        VozNativa.shared.hablarDesdeConferencia(contexto: ctx, texto: pide.isEmpty ? "" : "Alma, " + pide)
        volverAlColgar()
        ultimoCambio = Date()
    }

    /// Modo instrucción: tras un «Alma» solo, la frase que sigue (con su pausa) va al Hub como instrucción, sin llamada.
    /// true: la tomó (o sigue hablando y se espera en el mismo tramo).
    private func instruccionSiguiente(quieto: TimeInterval) -> Bool {
        guard let h = instrHasta else { return false }
        let dicho = actual.trimmingCharacters(in: .whitespacesAndNewlines)
        if dicho.isEmpty { if Date() > h { instrHasta = nil }; return false }
        guard Date().timeIntervalSince(ultimoCambio) >= quieto else { return true }
        instrHasta = nil
        ModoCalle.shared.mandarInstruccion(Conferencia.pedidoAAlma(dicho) ?? dicho)
        siguienteTramo()
        return true
    }

    /// Alma abre la conversación por un aviso (Hub #509 T4, AlmaAbre.swift): el resultado de un pedido reciente de Juan.
    /// Como cuando la llaman con «Alma», pero habla ella primero con la frase del aviso, con lo último que se dijo de
    /// contexto, y el sueño la cuelga si Juan no contesta. false: no se pudo (silenciada, otra app tiene el audio o ya hay
    /// una llamada) y va la notificación hablada de siempre.
    func abrirPorAviso(_ d: AlmaAbre.Datos, id: String) -> Bool {
        guard activa, !enLlamada, !mudo, !interrumpida else { return false }
        guardarTramo(); detener(); reloj?.invalidate(); relojApagar?.invalidate()
        respuestaHasta = nil
        let ctx = reciente.suffix(6).joined(separator: "\n")
        guard VozNativa.shared.hablarPorAviso(d, id: id, conferencia: ctx) else { escuchar(); armarApagado(); return false }
        enLlamada = true; emitir()
        volverAlColgar()
        ultimoCambio = Date()
        return true
    }

    /// Al colgar, vuelve a escuchar sola.
    private func volverAlColgar() {
        reloj = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.enLlamada else { return }
            let e = VozNativa.shared.estado
            // espera también a que termine la señal de salida: si no, al tomar el micrófono se cortaría a la mitad
            if (e == .lista || e == .apagada) && !VozNativa.shared.senalSonando && Date().timeIntervalSince(self.ultimoCambio) > 4 {
                self.enLlamada = false; self.reloj?.invalidate(); self.finLlamada = Date()
                // Encendida por «Alma» y la app quedó en segundo plano durante la llamada: no sigue escuchando.
                if self.porVoz && UIApplication.shared.applicationState == .background { self.apagar(); return }
                // Conversación continua (LlamadaContinua.swift): lo que se habló con Alma queda en lo último que se dijo; si la
                // vuelven a nombrar, sabe de qué iban.
                self.reciente = LlamadaContinua.contexto(self.reciente, charla: VozNativa.shared.charlaReciente)
                self.escuchar(); self.armarApagado(); self.emitir()
            }
        }
        ultimoCambio = Date()
    }

    // MARK: - El audio (en el teléfono)

    private var carpeta: URL { FileManager.default.temporaryDirectory.appendingPathComponent("conferencia", isDirectory: true) }

    private func abrirArchivo(_ f: AVAudioFormat) {
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let u = carpeta.appendingPathComponent("\(id)-\(parte).m4a")
        let ajustes: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: f.sampleRate, AVNumberOfChannelsKey: f.channelCount, AVEncoderBitRateKey: 48000]
        candado.lock(); archivo = try? AVAudioFile(forWriting: u, settings: ajustes, commonFormat: f.commonFormat, interleaved: f.isInterleaved); candado.unlock()
        archivoDesde = Date(); archivoFormato = f
    }

    /// Cierra la parte actual; si ya es reunión, se sube enseguida.
    private func cerrarArchivo() {
        candado.lock(); let a = archivo; archivo = nil; candado.unlock()
        guard let a else { return }
        partes[parte] = a.url; parte += 1
        if reunion { subirPartes(nil) }
    }

    private func subirPartes(_ listo: (() -> Void)?) {
        let lista = partes.sorted { $0.key < $1.key }
        guard !lista.isEmpty else { listo?(); return }
        let grupo = DispatchGroup()
        for (n, u) in lista {
            guard let d = try? Data(contentsOf: u), d.count > 2000 else { partes[n] = nil; try? FileManager.default.removeItem(at: u); continue }
            partes[n] = nil; grupo.enter()
            llamar(["id": id, "n": n, "audio": d.base64EncodedString(), "mime": "audio/mp4"], accion: "conferenciaAudio", timeout: 120) { [weak self] j in
                if j?["ok"] as? Bool == true { try? FileManager.default.removeItem(at: u); self?.subidas += 1 } else { self?.partes[n] = u }   // se reintenta
                grupo.leave()
            }
        }
        grupo.notify(queue: .main) { listo?() }
    }

    private func borrarPartes() { for (_, u) in partes { try? FileManager.default.removeItem(at: u) }; partes = [:] }
    private func borrarViejos() { try? FileManager.default.removeItem(at: carpeta) }

    // MARK: - El Hub

    /// El cierre no se pierde: lleva lo último que se dijo, así que si el Hub no contesta se vuelve a mandar igual (el Hub no
    /// suma dos veces lo mismo ni cierra dos veces), aunque ya se haya encendido otra reunión.
    private func mandarFin(_ b: [String: Any], van: Int = 1) {
        var tiempo = UIBackgroundTaskIdentifier.invalid
        tiempo = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(tiempo); tiempo = .invalid }
        llamar(b, accion: "conferencia", timeout: 40) { [weak self] j in
            if tiempo != .invalid { UIApplication.shared.endBackgroundTask(tiempo); tiempo = .invalid }
            guard (j?["ok"] as? Bool) != true, let t = NotasReunionReglas.esperaReintento(van: van) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { self?.mandarFin(b, van: van + 1) }
        }
    }

    private func mandar(fin: Bool) {
        if pendiente.isEmpty && !fin { return }
        let texto = pendiente.joined(separator: "\n"); let enviados = pendiente; pendiente = []
        let iso = ISO8601DateFormatter()
        var b: [String: Any] = ["que": fin ? "fin" : "trozo", "id": id, "texto": texto, "inicio": iso.string(from: inicio)]
        if fin { b["partes"] = reunion ? subidas : 0; mandarFin(b); return }
        llamar(b, accion: "conferencia", timeout: 40) { [weak self] j in
            guard let self else { return }
            if (j?["ok"] as? Bool) != true { self.pendiente.insert(contentsOf: enviados, at: 0); return }   // se reintenta en la próxima vuelta
            // El Hub decidió que son varias personas: desde ya, la reunión va con voces (también las partes de antes).
            if (j?["modo"] as? String) == "reunion", !self.reunion { self.reunion = true; self.subirPartes(nil); self.emitir() }
        }
    }

    private func llamar(_ cuerpo: [String: Any], accion: String, timeout: TimeInterval, _ listo: @escaping ([String: Any]?) -> Void) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { listo(nil); return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.timeoutInterval = timeout
        r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        var b = cuerpo; b["hub"] = 1; b["action"] = accion; b["token"] = token; b["session"] = sesion
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        URLSession.shared.dataTask(with: r) { d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { listo(j) }
        }.resume()
    }

    private func emitir() {
        var e = resumen; e["enLlamada"] = enLlamada; alEvento?(e)
        // Alma en la isla (Hub Decisión 059): con la conferencia encendida, en el navegador Alma escucha desde la isla.
        let on = activa
        DispatchQueue.main.async { NotificationCenter.default.post(name: .conferenciaCambio, object: on) }
    }
}
