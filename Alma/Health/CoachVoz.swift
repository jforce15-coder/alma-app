import AVFoundation

/// La voz del coach: la de Alma, la del propio teléfono. Lo que puede decir se arma antes (mientras la persona se prepara y ve
/// la demostración), así una corrección suena en el acto; si alguna no está lista, la dice la voz del iPhone sin esperar. Con
/// una llamada abierta calla y todo queda escrito en grande. El audio de la app pasa por SesionAudio (.coach).
@MainActor final class CoachVoz: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private var listas: [String: Data] = [:]
    private var porArmar: [String] = [], armando = false, puedeArmar = false, sinVoz = 0
    private var reproductor: AVAudioPlayer?
    private let sintetizador = AVSpeechSynthesizer()
    private var luego: (() -> Void)?, turno = 0, conAudio = false, conVideo = false
    private(set) var habla = false

    override init() { super.init(); sintetizador.delegate = self }

    // MARK: Armar antes

    func prepara(_ frases: [String]) { porArmar = frases.filter { listas[$0] == nil }; sinVoz = 0 }
    /// Mientras se mide a la persona no se arma nada: la cámara va primero.
    func arma(_ si: Bool) { puedeArmar = si; sigueArmando() }

    private func sigueArmando() {
        guard puedeArmar, !armando, sinVoz < 2, let t = porArmar.first else { return }
        porArmar.removeFirst(); armando = true
        VocesLocales.shared.decirEntera(t, .alma, espera: 12) { [weak self] wav in
            DispatchQueue.main.async {
                guard let self else { return }
                self.armando = false
                if let wav { self.listas[t] = wav; self.sinVoz = 0 } else { self.sinVoz += 1 }
                self.sigueArmando()
            }
        }
    }

    // MARK: Decir

    /// Dice `t` y llama a `luego` al terminar (también si no se pudo: nada espera para siempre).
    func di(_ t: String, luego f: (() -> Void)? = nil) {
        calla()
        turno += 1
        let mio = turno, lectura = Double(t.count) * 0.07 + 0.6
        luego = f
        guard !VozNativa.enLlamadaAhora else { return despues(lectura, mio) }
        habla = true
        tomaAudio()
        if let w = listas[t], let p = try? AVAudioPlayer(data: w) {
            p.delegate = self
            if p.play() { reproductor = p; return despues(p.duration + 1, mio) }
        }
        let u = AVSpeechUtterance(string: t)
        u.voice = VozIphone.elegida ?? AVSpeechSynthesisVoice(language: "es-MX")
        sintetizador.speak(u)
        despues(lectura * 2 + 3, mio)
    }

    /// Se calla ya. Lo que esperaba a que terminara no corre: quien calla decide qué sigue.
    func calla() {
        luego = nil; habla = false; conVideo = false; turno += 1
        reproductor?.stop(); reproductor = nil
        if sintetizador.isSpeaking { sintetizador.stopSpeaking(at: .immediate) }
    }
    /// Al cerrar: se calla, devuelve el audio y suelta las frases.
    func cierra() {
        calla(); puedeArmar = false; porArmar = []; listas = [:]
        sueltaAudio()
    }

    private func despues(_ s: Double, _ mio: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in self?.termina(mio) }
    }
    private func termina(_ mio: Int) {
        guard mio == turno else { return }
        turno += 1; habla = false; reproductor = nil
        let f = luego
        luego = nil
        f?()
        // La música de otras apps vuelve a su volumen si en un momento no se dice nada más.
        let t = turno
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if let self, self.turno == t { self.sueltaAudio() } }
    }

    /// El video del coach trae su propio sonido: el audio se queda tomado hasta que algo se diga o se calle.
    func paraVideo() { conVideo = true; tomaAudio() }
    private func tomaAudio() {
        guard !conAudio else { return }
        conAudio = true
        SesionAudio.tomar(.coach, .playback, modo: .voicePrompt, opciones: [.duckOthers])
    }
    private func sueltaAudio() {
        guard conAudio, !habla, !conVideo else { return }
        conAudio = false
        SesionAudio.soltar(.coach)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let de = ObjectIdentifier(player)
        DispatchQueue.main.async { if let r = self.reproductor, ObjectIdentifier(r) == de { self.termina(self.turno) } }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { if self.habla, self.reproductor == nil, !self.sintetizador.isSpeaking { self.termina(self.turno) } }
    }
}
