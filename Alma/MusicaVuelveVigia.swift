import AVFoundation
import UIKit

/// El vigía de «La música vuelve» (Hub #822): mira cada segundo si la música de otra app paró por Alma y, cuando Alma
/// termina, le pide al Hub que Spotify siga (reglas en MusicaVuelve.swift). Todo en el hilo principal.
/// Spotify en la app (SpotifyAlma.swift, 24-nov-2026): «suena» también lo dice Spotify de primera mano (iOS a veces no lo ve)
/// y, si el Hub no puede retomarla (Spotify dormido para él, sin internet), la retoma la app en el teléfono (SpotifyReglas).
final class VigiaMusica {
    static let shared = VigiaMusica()
    private var reglas = MusicaVuelve()
    private var reloj: Timer?
    private var pidiendo = false
    private var paroCallado = false   // la última parada llegó con el audio en manos de quien no anota

    func empezar() {
        guard reloj == nil else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: MusicaVuelve.cada, repeats: true) { [weak self] _ in self?.mirar() }
    }

    /// Alma tomó, cambió o soltó su audio: si la música para en los próximos segundos, la paró Alma.
    static func tomo(_ motivo: String) {
        if Thread.isMainThread { shared.reglas.tomo(motivo, ahora: Date()) }
        else { DispatchQueue.main.async { shared.reglas.tomo(motivo, ahora: Date()) } }
    }

    /// «Para la música» sin internet (AccionesLocales): queda en pausa al terminar Alma.
    static func laPidieronParar() { shared.reglas.laPidieronParar(ahora: Date()) }

    private func mirar() {
        let v = VozNativa.shared
        let ocupada = v.estado == .hablando || v.estado == .conectando || ModoCalle.shared.atendiendo
        let ios = AVAudioSession.sharedInstance().isOtherAudioPlaying
        if ios { SpotifyAlma.shared.quizaConectar() }   // con música sonando, Spotify en la app se conecta sola (nunca seguido)
        // Con el audio en manos de quien no anota (Mi voz, SesionAudio.sinRegistro) las reglas siguen al día, pero esa parada
        // ni se anota ni se le pide al Hub, tampoco después.
        let callado = SesionAudio.sinRegistro
        switch reglas.mirar(suena: ios || SpotifyAlma.shared.sonando, almaOcupada: ocupada, ahora: Date()) {
        case .nada: return
        case .paro(let m):
            paroCallado = callado
            if !callado { v.anotar("La música de otra app paró (" + m + "): vuelve cuando Alma termine") }
        case .pedir:
            let saltar = callado || paroCallado
            paroCallado = false
            if !saltar { pedir() }
        }
    }

    private func pedir() {
        guard !pidiendo else { return }
        pidiendo = true
        VozNativa.shared.anotar("Alma terminó: le pido a Spotify que siga")
        ModoCalle.shared.llamarHub([:], accion: "musicaVuelve", timeout: 12) { [weak self] j in
            VozNativa.shared.anotar(MusicaVuelve.texto(j))
            // El Hub sabe si Juan pidió la pausa; si no pudo (Spotify dormido para él, sin internet), la retoma la app.
            guard SpotifyReglas.retomarEnApp(hub: j, listo: SpotifyAlma.shared.listo) else { self?.pidiendo = false; return }
            SpotifyAlma.shared.retomarPorAlma { ok, error in
                self?.pidiendo = false
                VozNativa.shared.anotar(SpotifyReglas.textoRetomo(ok, error: error))
            }
        }
    }
}
