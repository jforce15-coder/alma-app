import AVFoundation
import UIKit

/// El único administrador de la sesión de audio de la app (reglas y pruebas en SesionAudioReglas.swift). Todo el que necesita
/// el audio lo pide aquí, nunca a iOS directo: la llamada, el anillo, el Modo calle, un aviso, la conferencia y la escucha del
/// inicio, el Modo Alice, la Guía de camino, las voces de prueba y el Modo compañero.
///   · poner: la categoría y sus opciones, con la guardia de la música (la llamada no pausa la música sin querer) y una línea
///     en el registro de la voz cuando algo puede pausar la música (así el próximo corte dice quién fue).
///     Mi voz no anota (SesionAudioReglas.anota): toma el audio sin dejar ninguna línea.
///   · activar / soltar: soltar siempre avisa a las otras apps (notifyOthersOnDeactivation), que es lo que deja seguir a Spotify.
///   · La música suena en este teléfono: lo dice iOS (otra app con su audio). Spotify en la app (SpotifyAlma) dice además si
///     Spotify suena o está en pausa, aunque sea en otro dispositivo: lo usan «La música vuelve» y el registro.
/// Todo en el hilo principal, como el resto del audio de la app.
enum SesionAudio {
    typealias Quien = SesionAudioReglas.Quien

    /// Quién tomó el audio por última vez y cómo (para el registro y para Spotify en la app).
    private(set) static var ultimo: (quien: Quien, mezcla: Bool, cuando: Date)?
    /// Lo último que pasó con el audio, en palabras (va en la línea de Spotify cuando se pausa).
    static var ultimoTexto: String? {
        guard let u = ultimo, Date().timeIntervalSince(u.cuando) < 15 else { return nil }
        return SesionAudioReglas.textoUltimo(u.quien, mezcla: u.mezcla)
    }

    /// Quien no anota (Mi voz): SesionAudioReglas.Callado.
    private static var callado = SesionAudioReglas.Callado()
    /// Quien no anota tiene el audio: mientras, nada del audio ni de la música va al registro de la voz.
    static var sinRegistro: Bool { callado.ahora }
    /// `quien` terminó con el audio sin soltarlo (lo suelta después VozNativa.soltarAudio, si ya nadie lo usa).
    static func termino(_ quien: Quien) { callado.termino(quien) }

    /// Otra app suena con su propio audio (iOS). Tomar el audio que no se mezcla la pausaría.
    static var otraAppSuena: Bool {
        let s = AVAudioSession.sharedInstance()
        return s.secondaryAudioShouldBeSilencedHint || s.isOtherAudioPlaying
    }

    /// Pone la categoría y las opciones que pide `quien`. `eligioPausar`: Juan apagó «Bajar la música cuando Alma hable» en el
    /// modo de esta llamada. Devuelve las opciones que de verdad quedaron.
    @discardableResult
    static func poner(_ quien: Quien, _ categoria: AVAudioSession.Category = .playAndRecord, modo: AVAudioSession.Mode = .default,
                      opciones: AVAudioSession.CategoryOptions, eligioPausar: Bool = false) throws -> AVAudioSession.CategoryOptions {
        let s = AVAudioSession.sharedInstance()
        let pide = AudioCalle.desde(ios: opciones)
        // La música de este teléfono (iOS): Spotify en la app también dice «sonando» si suena en una bocina o en la compu, y
        // ahí la llamada no tiene por qué bajar nada.
        let musica = otraAppSuena
        let g = SesionAudioReglas.guardia(quien, pide: pide, musica: musica, eligioPausar: eligioPausar, spotifyConectado: SpotifyAlma.shared.conectado)
        var o = opciones
        if g == .bajar { o.insert(.duckOthers); o.insert(.interruptSpokenAudioAndMixWithOthers) }
        if SpotifyReglas.pausarAntes(g, suena: SpotifyAlma.shared.sonando, conectado: SpotifyAlma.shared.conectado) {
            SpotifyAlma.shared.pausarPorAlma(quien.texto)
        }
        // Si el anterior no anotaba (Mi voz), este no tiene «antes» que contar.
        let sinAntes = callado.puso(quien)
        let teniaAudio = s.category == .playAndRecord || s.category == .playback
        let antes: Bool? = teniaAudio && !sinAntes ? SesionAudioReglas.mezcla(AudioCalle.desde(ios: s.categoryOptions)) : nil
        let pone = SesionAudioReglas.aplicar(g, pide)
        try s.setCategory(categoria, mode: modo, options: o)
        let mezcla = SesionAudioReglas.mezcla(pone)
        if SesionAudioReglas.anota(quien) { ultimo = (quien, mezcla, Date()) } else { ultimo = nil }
        if let t = SesionAudioReglas.texto(quien, antes: antes, pone: pone, guardia: g, musica: musica) { anotar(t) }
        return o
    }

    /// La app tiene el audio tomado: es lo que la mantiene viva en segundo plano (la isla pone entonces a Alma viva y a Los 4:
    /// IslaActividades, IslaFondoReglas). Cambia con activar y soltar, y avisa con `.audioDeAlma`.
    private(set) static var activa = false { didSet { if activa != oldValue { NotificationCenter.default.post(name: .audioDeAlma, object: nil) } } }

    /// Toma el audio (lo que pidió `poner`).
    static func activar(_ quien: Quien) throws {
        try AVAudioSession.sharedInstance().setActive(true)
        activa = true
    }

    /// poner + activar, sin errores (los que no los necesitan).
    static func tomar(_ quien: Quien, _ categoria: AVAudioSession.Category = .playAndRecord, modo: AVAudioSession.Mode = .default,
                      opciones: AVAudioSession.CategoryOptions) {
        _ = try? poner(quien, categoria, modo: modo, opciones: opciones)
        try? activar(quien)
    }

    /// Suelta el audio SIEMPRE avisando a las otras apps: es lo que hace que Spotify siga y que iOS les devuelva el volumen.
    /// Con una llamada de Alma andando solo la llamada suelta (guardia 16-dic-2026, Hub #1526 parte 4): SesionAudioReglas.puedeSoltar.
    static func soltar(_ quien: Quien) {
        let e = VozNativa.shared.estado
        guard SesionAudioReglas.puedeSoltar(quien, llamadaAlma: e == .hablando || e == .conectando) else {
            if let t = SesionAudioReglas.textoNoSuelta(quien) { anotar(t) }
            return
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        activa = false
    }

    private static func anotar(_ t: String) {
        if Thread.isMainThread { VozNativa.shared.anotar(t) } else { DispatchQueue.main.async { VozNativa.shared.anotar(t) } }
    }
}

extension Notification.Name {
    /// La app tomó o soltó el audio (SesionAudio.activa).
    static let audioDeAlma = Notification.Name("alma.audioDeAlma")
}
