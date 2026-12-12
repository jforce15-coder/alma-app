import AVFoundation
import AudioToolbox
import Combine
import Speech
import UIKit

/// Gestos con la mano, el motor (Juan, 12-dic-2026: un pellizco sostenido para hablarle a Alma sin tocar el teléfono, «cuando
/// el estabilizador esté conectado»). Las reglas están en GestosReglas.swift; la mano la ve Vision en la cámara de «Alma te
/// sigue» (CamaraSeguimiento.swift, la misma sesión y la misma petición). Aquí se junta todo con la voz:
///   · Activo con el estabilizador conectado, Alma a la vista y el ajuste «Gestos con la mano» (Wearables → Estabilizador,
///     encendido de fábrica y recordado). Pide la cámara mientras está activo y la suelta al apagarse.
///   · Pellizco sostenido sin conversación: el teléfono escucha con el dictado (en el teléfono si lo tiene, como el Modo Inicio)
///     mientras sostienes; al soltar, lo dicho abre la conversación como primer turno (VozNativa.hablarAlOir, el mismo camino
///     de «Alma, …» y de Siri) o, en Modo instrucción, va como instrucción (ModoCalle.mandarInstruccion). Sin palabras, nada.
///   · Con la conversación abierta es «hablo yo» (VozNativa.habloYo): Alma se calla y te escucha. Con el Modo calle, su botón
///     del caminante (escucha ya, sin «Alma»).
///   · Mano abierta: Alma se calla (VozNativa.callarPorGesto o, si habla el Modo calle, ModoCalle.callarPorGesto).
///   · Señal: mientras dura el pellizco la roca escucha (el Puente: SANav.escuchar y tu voz en AlmaVozFuera) y el iconito de la
///     cámara se pone coral; un clic suave al empezar y otro al mandar.
///   · Privacidad: los cuadros solo los usa Vision (nunca se guardan ni salen del teléfono); el audio del dictado no se guarda
///     ni se manda: solo el texto, al soltar, a Alma.
final class GestosMano: ObservableObject {
    static let shared = GestosMano()
    static let clave = "estab_gestos"
    /// Cambió `escuchando` (object: Bool): el Puente lo pasa a la página (SANav.escuchar).
    static let cambio = Notification.Name("alma.gestos.escucha")
    /// Tu voz mientras dictas (object: Double, 0…1, 20 veces por segundo): el Puente la pasa a la roca (AlmaVozFuera).
    static let nivelVoz = Notification.Name("alma.gestos.nivel")

    @Published private(set) var ajuste = UserDefaults.standard.object(forKey: GestosMano.clave) as? Bool ?? true
    @Published private(set) var activo = false
    /// Por qué no están activos (nil = activos).
    @Published private(set) var porQueNo: String?
    /// Mientras dura el pellizco (dictado, «hablo yo» o el botón del Modo calle).
    @Published private(set) var escuchando = false {
        didSet { if escuchando != oldValue { NotificationCenter.default.post(name: GestosMano.cambio, object: escuchando) } }
    }
    /// El pellizco tiene el micrófono (el Modo Inicio no abre otro y el audio no se suelta).
    private(set) var dictando = false

    private enum Modo { case dictado, habloYo, calle }
    private var modo: Modo?
    private let camara = CamaraSeguimiento.shared
    private var detector = Gestos.Detector()
    private var alFrente = UIApplication.shared.applicationState != .background
    private var subs = Set<AnyCancellable>()
    private var conServicio = false

    // El dictado del pellizco
    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private var motor = AVAudioEngine()
    private var compartido = false               // por el micrófono de la voz (VozNativa), ya abierto
    private let candado = NSLock()               // `pedido` y `pico` también los usa el hilo del micrófono
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var pico: Float = 0
    private var tarea: SFSpeechRecognitionTask?
    private var vuelta = 0
    private var previo = "", texto = ""
    private var soltando = false
    private var relojNivel: Timer?

    private init() {
        camara.alManos = { [weak self] manos, t in self?.ver(manos, t: t) }
        let nc = NotificationCenter.default
        let avisos: [Notification.Name] = [UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification,
                                           UIApplication.willEnterForegroundNotification, ProcessInfo.thermalStateDidChangeNotification]
        for a in avisos {
            nc.publisher(for: a).receive(on: DispatchQueue.main).sink { [weak self] n in
                guard let self else { return }
                if n.name == UIApplication.didEnterBackgroundNotification { self.alFrente = false }
                if n.name == UIApplication.didBecomeActiveNotification || n.name == UIApplication.willEnterForegroundNotification { self.alFrente = true }
                self.evaluar()
            }.store(in: &subs)
        }
    }

    private var servicio: EstabilizadorServicio { EstabilizadorServicio.shared }

    /// Wearables → Estabilizador → «Gestos con la mano» (se recuerda).
    func ponerAjuste(_ on: Bool) {
        ajuste = on
        UserDefaults.standard.set(on, forKey: Self.clave)
        servicio.nota(on ? "Gestos con la mano: encendidos." : "Gestos con la mano: apagados.")
        evaluar()
    }

    /// Decide si los gestos van (y si piden la cámara). Se llama en cada cambio: conexión, fondo, calor, permiso, ajuste.
    func evaluar() {
        if !conServicio {   // el aviso de conexión, la primera vez que se evalúa (el Servicio ya existe: él llama aquí)
            conServicio = true
            servicio.$conectado.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.evaluar() }.store(in: &subs)
        }
        let c = Gestos.Condiciones(conectado: servicio.estaConectado, alFrente: alFrente, ajuste: ajuste,
                                   permiso: CamaraSeguimiento.leerPermiso(), calor: ProcessInfo.processInfo.thermalState.rawValue)
        let no = Gestos.porQueNo(c)
        if no != porQueNo { porQueNo = no }
        let on = Gestos.activos(c)
        if on != activo {
            activo = on
            if on { servicio.nota("Gestos con la mano: listos (pellizco sostenido para hablar, mano abierta para callar).") }
            else {
                if detector.reiniciar() || modo != nil { cancelar() }
                servicio.nota("Gestos con la mano: en pausa (" + (no ?? "") + ").")
            }
        }
        camara.usar(.gestos, on)
    }

    // MARK: - Lo que ve la cámara (en el hilo principal)

    private func ver(_ manos: [Gestos.Mano], t: Double) {
        guard activo, let e = detector.paso(manos, t: t) else { return }
        switch e {
        case .empieza: empezar()
        case .suelta: soltar()
        case .callar: callar()
        }
    }

    // MARK: - Los gestos

    private func empezar() {
        let voz = VozNativa.shared
        let accion = Gestos.alEmpezar(voz: voz.estado.rawValue, calle: ModoCalle.shared.ocupaMicrofono, conferencia: Conferencia.shared.activa)
        switch accion {
        case .habloYo:
            clic(GestosMano.sonidoEmpieza)
            voz.habloYo(true)
            modo = .habloYo; escuchando = true
        case .dictar:
            guard empezarDictado() else { return }
            clic(GestosMano.sonidoEmpieza)
            modo = .dictado; escuchando = true
            servicio.nota("Gesto: pellizco · Alma te escucha (suelta para mandar).")
        case .botonCalle:
            clic(GestosMano.sonidoEmpieza)
            ModoCalle.shared.escucharAhora()
            modo = .calle; escuchando = true
            servicio.nota("Gesto: pellizco · el Modo calle te escucha.")
        case .nada:
            servicio.nota(voz.estado == .conectando ? "Gesto: pellizco mientras se abre la llamada (ya te escucha)." : "Gesto: pellizco en conferencia (di «Alma»).")
        }
    }

    private func soltar() {
        guard let m = modo else { return }
        modo = nil
        escuchando = false
        switch m {
        case .habloYo:
            VozNativa.shared.habloYo(false)
            clic(GestosMano.sonidoManda)
        case .dictado:
            soltarDictado()
        case .calle:
            break   // el Modo calle cierra la frase solo, en tu pausa
        }
    }

    private func callar() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        if VozNativa.shared.callarPorGesto() { servicio.nota("Gesto: mano abierta · Alma se calla.") }
        else if ModoCalle.shared.callarPorGesto() { servicio.nota("Gesto: mano abierta · el Modo calle se calla.") }
    }

    /// Apagado a media escucha (el estabilizador se fue, Alma al fondo): lo dicho no se manda.
    private func cancelar() {
        let m = modo
        modo = nil
        if m == .habloYo { VozNativa.shared.habloYo(false) }
        if dictando { cerrarDictado(); EscuchaInicio.shared.evaluar() }
        escuchando = false
    }

    // MARK: - Señal

    static let sonidoEmpieza: SystemSoundID = 1104   // el clic suave del teclado
    static let sonidoManda: SystemSoundID = 1103

    private func clic(_ s: SystemSoundID) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        AudioServicesPlaySystemSound(s)
    }

    // MARK: - El dictado del pellizco (sin conversación)

    private func empezarDictado() -> Bool {
        guard let r = reconocedor, r.isAvailable else { servicio.nota("Gesto: el dictado del iPhone no está disponible ahora."); return false }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized, AVAudioSession.sharedInstance().recordPermission == .granted else {
            SFSpeechRecognizer.requestAuthorization { _ in AVAudioSession.sharedInstance().requestRecordPermission { _ in } }
            servicio.nota("Gesto: falta el permiso del micrófono o del reconocimiento de voz; al darlo, pellizca otra vez.")
            return false
        }
        dictando = true   // antes de soltar el Modo Inicio: así no se vuelve a abrir encima
        EscuchaInicio.shared.detener()
        let voz = VozNativa.shared
        if voz.microfonoListo {
            // El micrófono de la voz ya está abierto («Alma con el anillo»): se escucha por él (dos a la vez dejan mudo a uno).
            compartido = true
            voz.ponerOyente("gestos") { [weak self] b in self?.oir(b) }
        } else {
            compartido = false
            VozNativa.sesionEscucha()   // se mezcla: las otras apps siguen sonando
            let entrada = motor.inputNode, formato = entrada.outputFormat(forBus: 0)
            guard formato.sampleRate > 0,
                  TapSeguro.instalar(en: entrada, buffer: 1024, formato: formato, bloque: { [weak self] b, _ in self?.oir(b) }) else {
                cerrarDictado(); EscuchaInicio.shared.evaluar(); servicio.nota("Gesto: no pude abrir el micrófono."); return false
            }
            motor.prepare()
            do { try motor.start() } catch {
                entrada.removeTap(onBus: 0)
                cerrarDictado(); EscuchaInicio.shared.evaluar(); servicio.nota("Gesto: no pude abrir el micrófono."); return false
            }
        }
        previo = ""; texto = ""; soltando = false
        nuevaVuelta()
        candado.lock(); pico = 0; candado.unlock()
        relojNivel?.invalidate()
        relojNivel = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.candado.lock(); let p = self.pico; self.pico = 0; self.candado.unlock()
            NotificationCenter.default.post(name: GestosMano.nivelVoz, object: ModoVozReglas.nivel(rms: p))
        }
        return true
    }

    /// Lo que oye el micrófono va al dictado (hilo del micrófono). Solo en memoria: nada se guarda.
    private func oir(_ b: AVAudioPCMBuffer) {
        var r: Float = 0
        if let c = b.floatChannelData, b.frameLength > 0 {
            var s: Float = 0
            for i in 0..<Int(b.frameLength) { s += c[0][i] * c[0][i] }
            r = (s / Float(b.frameLength)).squareRoot()
        }
        candado.lock(); pedido?.append(b); if r > pico { pico = r }; candado.unlock()
    }

    /// Un dictado nuevo con el micrófono ya abierto. Si el dictado cierra una frase con el pellizco sostenido, lo dicho queda
    /// y se sigue oyendo en otra vuelta.
    private func nuevaVuelta() {
        tarea?.cancel(); tarea = nil
        let p = SFSpeechAudioBufferRecognitionRequest(); p.shouldReportPartialResults = true
        if reconocedor?.supportsOnDeviceRecognition == true { p.requiresOnDeviceRecognition = true }
        p.contextualStrings = ["Alma"]
        candado.lock(); let viejo = pedido; pedido = p; candado.unlock()
        viejo?.endAudio()
        vuelta += 1; let mia = vuelta
        tarea = reconocedor?.recognitionTask(with: p) { [weak self] r, e in
            DispatchQueue.main.async {
                guard let self, self.dictando, self.vuelta == mia else { return }
                if let r {
                    self.texto = PedidoCalle.unir(self.previo, r.bestTranscription.formattedString)
                    if r.isFinal { self.cerroVuelta() }
                } else if e != nil { self.cerroVuelta() }
            }
        }
    }

    private func cerroVuelta() {
        if soltando { terminarDictado(); return }
        previo = texto
        nuevaVuelta()
    }

    /// Soltaste: el dictado deja de oír y termina de escribir lo último (si tarda más de `Gestos.esperaFinal`, va lo que hay).
    private func soltarDictado() {
        guard dictando, !soltando else { return }
        soltando = true
        relojNivel?.invalidate(); relojNivel = nil
        NotificationCenter.default.post(name: GestosMano.nivelVoz, object: 0.0)
        candado.lock(); let p = pedido; candado.unlock()
        p?.endAudio()
        let mia = vuelta
        DispatchQueue.main.asyncAfter(deadline: .now() + Gestos.esperaFinal) { [weak self] in
            guard let self, self.dictando, self.soltando, self.vuelta == mia else { return }
            self.terminarDictado()
        }
    }

    private func terminarDictado() {
        guard dictando else { return }
        let dicho = texto
        cerrarDictado()   // el micrófono se suelta antes de que la llamada abra el suyo
        switch Gestos.alSoltar(dicho, instruccion: ModoCalle.modoVoz == .instruccion) {
        case .conversar(let t):
            clic(GestosMano.sonidoManda)
            servicio.nota("Gesto: soltaste · se lo mando a Alma.")
            VozNativa.shared.hablarAlOir(t)
        case .instruccion(let t):
            clic(GestosMano.sonidoManda)
            servicio.nota("Gesto: soltaste · va como instrucción.")
            ModoCalle.shared.mandarInstruccion(t)
        case .nada:
            servicio.nota("Gesto: soltaste sin que oyera palabras; no mando nada.")
            EscuchaInicio.shared.evaluar()
        }
    }

    /// Suelta el micrófono y el dictado (lo dicho solo queda en `texto` hasta la próxima vez; nada se guarda).
    private func cerrarDictado() {
        relojNivel?.invalidate(); relojNivel = nil
        tarea?.cancel(); tarea = nil
        candado.lock(); let p = pedido; pedido = nil; pico = 0; candado.unlock()
        p?.endAudio()
        VozNativa.shared.quitarOyente("gestos")
        if motor.isRunning { motor.inputNode.removeTap(onBus: 0); motor.stop() }
        let suelta = !compartido
        compartido = false; dictando = false; soltando = false; vuelta += 1
        previo = ""; texto = ""
        if suelta { VozNativa.soltarAudio() }
    }
}
