import AVFoundation

/// Moments v3, T3: el **sonido de tiempo detenido** al grabar un Moment (Juan, 16-dic-2026: «un efecto de sonidos… que simule
/// ese momento que se está quedando parado en el tiempo»). Las muestras salen de MomentoEfectosReglas.Sonido: propio,
/// sintetizado en la app, sin muestras de nadie. Al apretar: la subida en reversa, el golpe grave y apagado (junto al golpe en
/// la mano) y la cinta que se frena; mientras graba, el latido lento y el brillo suave; al soltar, el barrido de vuelta. El
/// Momento mágico suma su campanita de dos notas (`campana`), solo si el sonido del Moment ya está sonando.
///   · La música NUNCA se corta: el sonido va encima, con la sesión que se mezcla (.ambient + .mixWithOthers, sin bajar a
///     nadie) pedida a SesionAudio (Quien .moment). Si la sesión no quedó mezclándose, no suena. iOS no deja filtrar ni bajar
///     la música de otra app. Respeta el interruptor de silencio, como el obturador del iPhone.
///   · Calla en una llamada y con el Modo calle o la conferencia escuchando (MomentoEfectosReglas.puedeSonar): ahí no se toca
///     la sesión de audio.
///   · Suena solo en el teléfono: la Cámara no graba audio (CamaraEnVivo no toca la sesión de audio; hay un check).
///   · Todo en el hilo principal; las muestras se hacen una vez, fuera de él, al abrir la Cámara (`preparar`).
final class MomentoSonido {
    typealias S = MomentoEfectosReglas.Sonido
    static let shared = MomentoSonido()

    private let motor = AVAudioEngine()
    /// La entrada y, detrás, el bucle mientras graba.
    private let uno = AVAudioPlayerNode()
    /// El barrido de vuelta.
    private let dos = AVAudioPlayerNode()
    /// La campanita del Momento mágico.
    private let tres = AVAudioPlayerNode()
    private let formato = AVAudioFormat(standardFormatWithSampleRate: S.tasa, channels: 1)
    private var entrada: AVAudioPCMBuffer?
    private var bucle: AVAudioPCMBuffer?
    private var salida: AVAudioPCMBuffer?
    private var campanita: AVAudioPCMBuffer?
    private var armado = false
    private var preparando = false
    /// Tiene la sesión de audio (hay que soltarla avisando a las otras apps).
    private var tomado = false
    /// Suena la entrada o el bucle (entre empezar y terminar).
    private var sonando = false
    /// Cada vez que empieza: un soltar viejo no suelta lo nuevo.
    private var vuelta = 0
    private var rampa: Timer?

    /// Hace las muestras una vez, fuera del hilo principal (al abrir la Cámara).
    func preparar() {
        guard entrada == nil, !preparando, let f = formato else { return }
        preparando = true
        DispatchQueue.global(qos: .userInitiated).async {
            let e = MomentoSonido.buffer(S.entrada(), f), b = MomentoSonido.buffer(S.bucle(), f), s = MomentoSonido.buffer(S.salida(), f)
            let c = MomentoSonido.buffer(S.campana(), f)
            DispatchQueue.main.async {
                let yo = MomentoSonido.shared
                yo.entrada = e
                yo.bucle = b
                yo.salida = s
                yo.campanita = c
                yo.preparando = false
            }
        }
    }

    private static func buffer(_ m: [Float], _ f: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !m.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(m.count)),
              let canal = b.floatChannelData?[0] else { return nil }
        b.frameLength = AVAudioFrameCount(m.count)
        for i in 0 ..< m.count { canal[i] = m[i] }
        return b
    }

    /// Al apretar el obturador.
    func empezar() {
        guard MomentoEfectosReglas.puedeSonar(enLlamada: VozNativa.enLlamadaAhora,
                                              escuchando: ModoCalle.shared.encendido || Conferencia.shared.activa) else { return }
        guard let e = entrada, let b = bucle, let f = formato else { preparar(); return }   // sin muestras todavía: callado
        // Encima de la música: la sesión que se mezcla, sin bajar ni pausar a nadie. Si no quedó mezclándose, no suena.
        do { try SesionAudio.poner(.moment, .ambient, opciones: [.mixWithOthers]) } catch { return }
        let s = AVAudioSession.sharedInstance()
        guard s.category == .ambient || s.categoryOptions.contains(.mixWithOthers) else { return }
        try? SesionAudio.activar(.moment)
        tomado = true
        vuelta += 1
        rampa?.invalidate()
        rampa = nil
        if !armado {
            motor.attach(uno)
            motor.attach(dos)
            motor.attach(tres)
            motor.connect(uno, to: motor.mainMixerNode, format: f)
            motor.connect(dos, to: motor.mainMixerNode, format: f)
            motor.connect(tres, to: motor.mainMixerNode, format: f)
            armado = true
        }
        if !motor.isRunning {
            do { try motor.start() } catch { soltar(); return }
        }
        uno.stop()
        dos.stop()
        uno.volume = 1
        uno.scheduleBuffer(e, at: nil, options: [], completionHandler: nil)
        uno.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
        uno.play()
        sonando = true
    }

    /// Al soltar (o a los 5 s): se apaga lo que suena y va el barrido de vuelta; luego se suelta la sesión. `corto`: un toque
    /// corto, sin barrido.
    func terminar(corto: Bool) {
        guard sonando else { return }
        sonando = false
        let v = vuelta
        apagar(en: corto ? 0.06 : 0.15)
        var resta = 0.1
        if !corto, let s = salida, motor.isRunning {
            dos.stop()
            dos.volume = 1
            dos.scheduleBuffer(s, at: nil, options: [], completionHandler: nil)
            dos.play()
            resta = S.salidaDura + 0.1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(resta, corto ? 0.1 : 0.2)) { [weak self] in
            guard let self, self.vuelta == v, !self.sonando else { return }
            self.soltar()
        }
    }

    /// El Momento mágico: la campanita de dos notas, encima de lo que suena. Solo si el sonido del Moment está sonando (ya
    /// tiene la sesión que se mezcla y pasó por puedeSonar); si no, callada.
    func campana() {
        guard sonando, motor.isRunning, let c = campanita else { return }
        tres.stop()
        tres.volume = 1
        tres.scheduleBuffer(c, at: nil, options: [], completionHandler: nil)
        tres.play()
    }

    /// Baja el volumen de lo que suena hasta callarlo (sin chasquido) y lo para.
    private func apagar(en d: Double) {
        rampa?.invalidate()
        let inicio = Date(), v0 = uno.volume
        rampa = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let u = min(1, Date().timeIntervalSince(inicio) / d)
            self.uno.volume = v0 * Float(1 - u)
            if u >= 1 {
                t.invalidate()
                self.rampa = nil
                self.uno.stop()
            }
        }
    }

    /// Para todo y suelta la sesión avisando a las otras apps (la música sigue como estaba).
    private func soltar() {
        rampa?.invalidate()
        rampa = nil
        uno.stop()
        dos.stop()
        tres.stop()
        if motor.isRunning { motor.stop() }
        guard tomado else { return }
        tomado = false
        SesionAudio.soltar(.moment)
    }
}
