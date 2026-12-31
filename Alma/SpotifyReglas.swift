import Foundation

/// Spotify en la app (Juan, 24-nov-2026: «creo que solo lo vamos a solucionar cuando tengamos Spotify en la app, controlando
/// por lo menos cierta parte de Spotify»). Lógica pura, sin iOS: se prueba sola en Pruebas/Spotify. La usa SpotifyAlma.swift
/// (el SDK de Spotify para iOS, App Remote, con PKCE: sin Client Secret en la app) y la pantalla SpotifyVista.swift.
///   · Se conecta a la app de Spotify del teléfono: ve qué suena (portada, canción, artista), pausa, sigue, siguiente y anterior.
///   · Antes la app adivinaba si sonaba música (iOS) y, para que siguiera, se lo pedía al Hub, que la mandaba por internet a
///     Spotify. Si Spotify se había dormido, el Hub ya no lo veía: «La música no volvió: Spotify ya no aparece» (24-nov, 12:21).
///     Ahora Spotify le dice a la app si suena y, si el Hub no puede retomarla, la retoma la app directo en el teléfono.
///   · La pausa que Juan le pidió a Alma se respeta: siempre pregunta primero al Hub (sabe si Juan dijo «pausa la música»).
///   · Sin Client ID (falta registrar la app en developer.spotify.com) todo sigue como antes y Ajustes → Música dice los pasos.
enum SpotifyReglas {
    /// Lo que Juan copia en developer.spotify.com (Redirect URIs y iOS app bundles). El esquema alma:// ya es de la app.
    static let redirect = "alma://spotify-login"
    static let bundle = "com.spacioam.alma"
    static let panel = "https://developer.spotify.com/dashboard"
    /// El de fábrica (vacío hasta que Juan registre la app): el Client ID no es secreto, pero no se inventa. La app lo pide al
    /// Hub (el de la app de Spotify que ya usa Alma para poner música) o Juan lo pega en Ajustes → Música.
    static let clientIDFabrica = ""
    /// Lo que pide la app: controlar la app de Spotify (App Remote) y ver o cambiar lo que suena.
    static let permisos = "app-remote-control user-read-playback-state user-modify-playback-state user-read-currently-playing"

    /// Un Client ID de Spotify: 32 caracteres hexadecimales (sin espacios). nil si no lo es.
    static func clientIDValido(_ s: String?) -> String? {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard t.count == 32, t.allSatisfy({ $0.isHexDigit }) else { return nil }
        return t
    }

    /// El que se usa: el que Juan pegó en la app; si no, el que manda el Hub; si no, el de fábrica.
    static func clientID(pegado: String?, hub: String?, fabrica: String = clientIDFabrica) -> String? {
        clientIDValido(pegado) ?? clientIDValido(hub) ?? clientIDValido(fabrica)
    }

    /// ¿Es la vuelta de Spotify tras autorizar? (alma://spotify-login?code=…)
    static func esRedirect(_ u: URL) -> Bool {
        u.scheme?.lowercased() == "alma" && u.host?.lowercased() == "spotify-login"
    }
    /// ¿Es el enlace que abre la pantalla? (alma://spotify)
    static func esPantalla(_ u: URL) -> Bool {
        u.scheme?.lowercased() == "alma" && u.host?.lowercased() == "spotify"
    }

    enum Estado: String, Equatable {
        case sinConfigurar     // falta el Client ID
        case sinPermiso        // hay Client ID, falta que Juan autorice en Spotify
        case desconectado      // autorizado; Spotify cerrado o dormido
        case conectando
        case conectado
    }

    static func estado(clientID: Bool, sesion: Bool, conectado: Bool, conectando: Bool) -> Estado {
        guard clientID else { return .sinConfigurar }
        guard sesion else { return .sinPermiso }
        if conectado { return .conectado }
        return conectando ? .conectando : .desconectado
    }

    static func texto(_ e: Estado) -> String {
        switch e {
        case .sinConfigurar: return "Falta registrar Alma en Spotify (los pasos, abajo)."
        case .sinPermiso: return "Falta darle permiso: toca «Conectar Spotify»."
        case .desconectado: return "Spotify está cerrado o dormido: ábrelo y dale play, y Alma se conecta sola."
        case .conectando: return "Conectando con Spotify…"
        case .conectado: return "Conectada a Spotify en este teléfono."
        }
    }

    /// ¿Se intenta conectar ahora? Spotify solo acepta la conexión si está despierto (sonando o recién usado): se intenta con la
    /// app a la vista o con música sonando, como mucho cada `entreIntentos` s (cada 60 s en segundo plano). `forzado`: lo pidió
    /// Juan o hace falta para retomar la música.
    static let entreIntentos: TimeInterval = 20
    static func intentar(_ e: Estado, appActiva: Bool, otraSuena: Bool, ultimo: Date, ahora: Date, forzado: Bool = false) -> Bool {
        guard e == .desconectado else { return false }
        if forzado { return ahora.timeIntervalSince(ultimo) >= 3 }
        guard appActiva || otraSuena else { return false }
        return ahora.timeIntervalSince(ultimo) >= (appActiva ? entreIntentos : 60)
    }

    /// ¿Hay que renovar el permiso antes de conectar? (vence en menos de 5 min o ya venció)
    static func renovar(vence: Date?, ahora: Date) -> Bool {
        guard let vence else { return true }
        return vence.timeIntervalSince(ahora) < 5 * 60
    }

    /// Alma va a tomar el audio que pausaría la música: ¿la pausa ella con Spotify en la app? Solo si la guardia lo pide, Spotify
    /// suena y está conectado.
    static func pausarAntes(_ g: SesionAudioReglas.Guardia, suena: Bool, conectado: Bool) -> Bool {
        g == .pausarSpotify && suena && conectado
    }

    /// El Hub contestó a «La música vuelve» (musicaVuelve): ¿la retoma la app con Spotify en la app?
    ///   · hecho, ya suena, la pausó Alma porque Juan se lo pidió, está en otro dispositivo o se pidió hace un momento: no.
    ///   · Spotify dormido para el Hub (sin_dispositivo), el Hub sin Spotify o con error, o sin respuesta (sin internet): sí.
    static func retomarEnApp(hub j: [String: Any]?, listo: Bool) -> Bool {
        guard listo else { return false }
        guard let j else { return true }
        if (j["hecho"] as? Bool) == true { return false }
        switch j["motivo"] as? String ?? "" {
        case "sin_dispositivo", "sin_spotify", "error": return true
        case "": return (j["ok"] as? Bool) != true
        default: return false
        }
    }

    static func textoRetomo(_ ok: Bool, error: String? = nil) -> String {
        ok ? "La música vuelve: Spotify en la app la retomó en el teléfono"
           : "Spotify en la app no pudo retomarla" + (error.map { ": " + String($0.prefix(80)) } ?? "")
    }

    /// El cambio de Spotify que va al registro (para saber quién la pausó): nil si no cambió. `sinRegistro`: el audio lo tiene
    /// quien no anota (Mi voz, SesionAudio.sinRegistro): tampoco se anota el cambio de la música.
    static func textoCambio(sonaba: Bool?, suena: Bool, almaOcupada: Bool, ultimoAudio: String?, sinRegistro: Bool = false) -> String? {
        guard !sinRegistro, let sonaba, sonaba != suena else { return nil }
        if suena { return "Spotify: sonando" }
        var t = "Spotify: en pausa"
        if almaOcupada { t += " (Alma atendía)" }
        if let a = ultimoAudio, !a.isEmpty { t += " · lo último del audio: " + a }
        return t
    }
}

