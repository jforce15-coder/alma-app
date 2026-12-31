import Foundation
import SpotifyiOS
import UIKit

/// Spotify en la app (reglas y pruebas en SpotifyReglas.swift): el SDK de Spotify para iOS (App Remote) conectado a la app de
/// Spotify del teléfono. Permiso con PKCE (SPTSessionManager sin servidor: el Client Secret nunca está en la app); la sesión
/// (con su permiso para renovarse) queda en el llavero de este iPhone.
///   · Ve qué suena (canción, artista, portada) y si está en pausa: la app ya no adivina si hay música.
///   · Pausa, sigue, siguiente y anterior (Ajustes → Música → Spotify en la app).
///   · La música vuelve: si el Hub no puede retomarla (Spotify dormido para él, sin internet), la retoma la app (VigiaMusica).
///   · Si Juan eligió que la llamada pause la música, Alma la pausa aquí (SesionAudio) y sabe que fue ella.
/// Sin Client ID no hace nada: la app funciona igual que antes. Todo en el hilo principal (el SDK lo pide así).
final class SpotifyAlma: NSObject, ObservableObject {
    static let shared = SpotifyAlma()

    @Published private(set) var estado: SpotifyReglas.Estado = .sinConfigurar
    @Published private(set) var cancion = ""
    @Published private(set) var artista = ""
    @Published private(set) var portada: UIImage?
    @Published private(set) var enPausa = true
    @Published private(set) var aviso: String?
    /// Lo último que pasó (para la pantalla): «Alma la pausó», «La retomó al terminar»…
    @Published private(set) var ultimo: String?

    /// Spotify está conectado y sonando (de primera mano, no lo que adivina iOS).
    var sonando: Bool { estado == .conectado && !enPausa }
    var conectado: Bool { estado == .conectado }
    /// Hay con qué intentarlo (Client ID y permiso): aunque ahora esté desconectado, se puede reconectar.
    var listo: Bool { estado == .desconectado || estado == .conectando || estado == .conectado }

    private static let claveSesion = "spotify_sesion"
    private static let clavePegado = "spotify_client_id"
    private static let claveHub = "spotify_client_id_hub"

    private var manager: SPTSessionManager?
    private var remoto: SPTAppRemote?
    private var idEnUso: String?
    private var sesion: SPTSession?
    private var conectando = false
    private var ultimoIntento = Date.distantPast
    private var trasConectar: [() -> Void] = []
    private var cancionURI = ""
    private var sonaba: Bool?
    private var arrancado = false

    private override init() { super.init() }

    // MARK: - Arranque y configuración

    /// Al abrir la app: si hay Client ID y permiso, queda lista para conectarse; pide el Client ID al Hub si no lo tiene.
    func arrancar() {
        guard !arrancado else { return }
        arrancado = true
        preparar()
        pedirClientIDAlHub()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pedirClientIDAlHub()
            self?.quizaConectar()
        }
        quizaConectar()
    }

    var clientID: String? {
        let d = UserDefaults.standard
        return SpotifyReglas.clientID(pegado: d.string(forKey: SpotifyAlma.clavePegado), hub: d.string(forKey: SpotifyAlma.claveHub))
    }
    var clientIDPegado: String { UserDefaults.standard.string(forKey: SpotifyAlma.clavePegado) ?? "" }

    /// Ajustes → Música: Juan pega el Client ID de su app de Spotify (o lo borra para usar el del Hub). nil si no es válido.
    @discardableResult
    func guardarClientID(_ texto: String) -> Bool {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { UserDefaults.standard.removeObject(forKey: SpotifyAlma.clavePegado); preparar(); return true }
        guard let id = SpotifyReglas.clientIDValido(t) else { aviso = "Ese no parece un Client ID: son 32 letras y números."; return false }
        UserDefaults.standard.set(id, forKey: SpotifyAlma.clavePegado)
        aviso = nil
        preparar()
        return true
    }

    /// El Client ID de la app de Spotify que el Hub ya usa para poner música (no es secreto; el Client Secret no sale del Hub).
    private func pedirClientIDAlHub() {
        ModoCalle.shared.llamarHub([:], accion: "spotifyApp", timeout: 12) { [weak self] j in
            guard let self, let id = SpotifyReglas.clientIDValido(j?["client_id"] as? String) else { return }
            if UserDefaults.standard.string(forKey: SpotifyAlma.claveHub) != id {
                UserDefaults.standard.set(id, forKey: SpotifyAlma.claveHub)
                self.preparar()
            }
        }
    }

    /// Arma el SDK con el Client ID de ahora (si cambió, lo rehace) y lee la sesión guardada.
    private func preparar() {
        guard let id = clientID, let redirect = URL(string: SpotifyReglas.redirect) else {
            manager = nil; remoto = nil; idEnUso = nil; actualizarEstado(); return
        }
        if id != idEnUso {
            remoto?.disconnect()
            let c = SPTConfiguration(clientID: id, redirectURL: redirect)
            c.playURI = ""   // al dar permiso desde la app de Spotify, sigue lo último que sonaba
            manager = SPTSessionManager(configuration: c, delegate: self)
            let r = SPTAppRemote(configuration: c, logLevel: .error)
            r.delegate = self
            remoto = r
            if idEnUso != nil { borrarSesion() }   // otra app de Spotify: el permiso de la anterior ya no sirve
            idEnUso = id
        }
        if sesion == nil { sesion = SpotifyAlma.leerSesion() }
        if let s = sesion { manager?.session = s; remoto?.connectionParameters.accessToken = s.accessToken }
        actualizarEstado()
    }

    private func actualizarEstado() {
        let e = SpotifyReglas.estado(clientID: manager != nil, sesion: sesion != nil, conectado: remoto?.isConnected == true, conectando: conectando)
        if e != estado { estado = e }
        if e != .conectado { if sonaba == true { anotarCambio(suena: false) }; sonaba = nil }
    }

    // MARK: - Permiso (PKCE)

    /// «Conectar Spotify»: abre la app de Spotify para dar permiso (si no está instalada, la página de Spotify). Vuelve por
    /// alma://spotify-login.
    func pedirPermiso() {
        preparar()
        guard let manager else { aviso = SpotifyReglas.texto(.sinConfigurar); return }
        aviso = nil
        let alcance: SPTScope = [.appRemoteControl, .userReadPlaybackState, .userModifyPlaybackState, .userReadCurrentlyPlaying]
        manager.initiateSession(with: alcance, options: .default, campaign: nil)
    }

    /// La vuelta de Spotify (onOpenURL). true si era suya.
    @discardableResult
    func abrir(_ url: URL) -> Bool {
        guard SpotifyReglas.esRedirect(url) else { return false }
        preparar()
        guard let manager else { return true }
        _ = manager.application(UIApplication.shared, open: url, options: [:])
        return true
    }

    /// «Olvidar Spotify»: borra el permiso de este iPhone (en Spotify se quita en spotify.com/account/apps).
    func olvidar() {
        remoto?.disconnect()
        borrarSesion()
        cancion = ""; artista = ""; portada = nil; enPausa = true; ultimo = nil
        actualizarEstado()
    }

    private func guardarSesion(_ s: SPTSession) {
        sesion = s
        if let d = try? NSKeyedArchiver.archivedData(withRootObject: s, requiringSecureCoding: true) {
            Llave.guardar(SpotifyAlma.claveSesion, d.base64EncodedString())
        }
        manager?.session = s
        remoto?.connectionParameters.accessToken = s.accessToken
    }
    private func borrarSesion() {
        sesion = nil
        Llave.guardar(SpotifyAlma.claveSesion, "")
    }
    private static func leerSesion() -> SPTSession? {
        guard let t = Llave.leer(claveSesion), !t.isEmpty, let d = Data(base64Encoded: t) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: SPTSession.self, from: d)
    }

    // MARK: - Conexión con la app de Spotify

    /// Intenta conectar si toca (la app a la vista o música sonando; nunca seguido).
    func quizaConectar(forzado: Bool = false) {
        let ahora = Date()
        guard SpotifyReglas.intentar(estado, appActiva: UIApplication.shared.applicationState == .active,
                                     otraSuena: SesionAudio.otraAppSuena, ultimo: ultimoIntento, ahora: ahora, forzado: forzado) else { return }
        ultimoIntento = ahora
        conectar()
    }

    private func conectar() {
        guard let remoto, let s = sesion, !conectando, !remoto.isConnected else { return }
        conectando = true; actualizarEstado()
        // Guardia: si Spotify no contesta en 15 s, se da por fallido (las órdenes que esperaban contestan que no pudieron).
        let intento = ultimoIntento
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.conectando, self.ultimoIntento == intento, self.remoto?.isConnected != true else { return }
            self.conectando = false; self.actualizarEstado(); self.vaciarPendientes(conectado: false)
        }
        if SpotifyReglas.renovar(vence: s.expirationDate, ahora: Date()) {
            manager?.renewSession()   // al renovarse (didRenew) se conecta
            return
        }
        remoto.connectionParameters.accessToken = s.accessToken
        remoto.connect()
    }

    // MARK: - Mandos

    func alternar() { enPausa ? seguir() : pausar() }

    func pausar(_ fin: ((Bool) -> Void)? = nil) {
        orden({ api, cb in api.pause(cb) }, fin)
    }
    func seguir(_ fin: ((Bool) -> Void)? = nil) {
        orden({ api, cb in api.resume(cb) }, fin)
    }
    func siguiente(_ fin: ((Bool) -> Void)? = nil) { orden({ api, cb in api.skip(toNext: cb) }, fin) }
    func anterior() { orden({ api, cb in api.skip(toPrevious: cb) }, nil) }

    /// Alma va a tomar el audio y Juan eligió que la llamada pause la música: la pausa ella (y lo anota para retomarla).
    func pausarPorAlma(_ quien: String) {
        VigiaMusica.tomo("Alma pausó Spotify para " + quien)
        ultimo = "Alma la pausó para " + quien
        pausar()
    }

    /// La música vuelve con Spotify en la app (el Hub no pudo): conecta si hace falta y la retoma.
    func retomarPorAlma(_ fin: @escaping (Bool, String?) -> Void) {
        orden({ api, cb in api.resume(cb) }) { [weak self] ok in
            if ok { self?.ultimo = "La retomó al terminar Alma" }
            fin(ok, ok ? nil : self?.aviso)
        }
    }

    /// Una orden a Spotify: si no está conectado, conecta primero (una vez) y la manda al conectar.
    private func orden(_ hacer: @escaping (SPTAppRemotePlayerAPI, @escaping SPTAppRemoteCallback) -> Void, _ fin: ((Bool) -> Void)?) {
        let mandar: () -> Void = { [weak self] in
            guard let self, let api = self.remoto?.playerAPI, self.remoto?.isConnected == true else { fin?(false); return }
            hacer(api) { [weak self] _, error in
                if let error { self?.aviso = "Spotify no lo hizo: " + error.localizedDescription }
                fin?(error == nil)
            }
        }
        if remoto?.isConnected == true { mandar(); return }
        guard listo else { fin?(false); return }
        trasConectar.append(mandar)
        if trasConectar.count > 4 { trasConectar.removeFirst() }
        quizaConectar(forzado: true)
        if !conectando { DispatchQueue.main.async { [weak self] in self?.vaciarPendientes(conectado: false) } }
    }

    /// Manda lo que esperaba a la conexión (sin conexión, cada orden contesta que no pudo).
    private func vaciarPendientes(conectado: Bool) {
        let l = trasConectar; trasConectar = []
        l.forEach { $0() }
    }

    // MARK: - Lo que suena

    private func mirar(_ p: SPTAppRemotePlayerState) {
        let uri = p.track.uri
        cancion = p.track.name
        artista = p.track.artist.name
        enPausa = p.isPaused
        anotarCambio(suena: !p.isPaused)
        guard uri != cancionURI else { return }
        cancionURI = uri
        remoto?.imageAPI?.fetchImage(forItem: p.track, with: CGSize(width: 300, height: 300)) { [weak self] img, _ in
            guard let self, self.cancionURI == uri else { return }
            self.portada = img as? UIImage
        }
    }

    /// Cada vez que Spotify pasa de sonar a pausa (o al revés) queda en el registro de la voz con lo que hacía Alma: así el
    /// próximo «se corta» dice si fue Alma, el anillo u otra cosa.
    private func anotarCambio(suena: Bool) {
        let v = VozNativa.shared
        let ocupada = v.estado == .hablando || v.estado == .conectando || ModoCalle.shared.atendiendo
        if let t = SpotifyReglas.textoCambio(sonaba: sonaba, suena: suena, almaOcupada: ocupada, ultimoAudio: SesionAudio.ultimoTexto,
                                             sinRegistro: SesionAudio.sinRegistro) { v.anotar(t) }
        sonaba = suena
    }
}

// MARK: - SDK

extension SpotifyAlma: SPTSessionManagerDelegate {
    func sessionManager(manager: SPTSessionManager, didInitiate session: SPTSession) {
        DispatchQueue.main.async {
            self.guardarSesion(session)
            self.aviso = nil
            VozNativa.shared.anotar("Spotify en la app: permiso listo")
            self.conectando = false; self.actualizarEstado()
            self.quizaConectar(forzado: true)
        }
    }
    func sessionManager(manager: SPTSessionManager, didRenew session: SPTSession) {
        DispatchQueue.main.async {
            self.guardarSesion(session)
            self.conectando = false
            self.conectar()
        }
    }
    func sessionManager(manager: SPTSessionManager, didFailWith error: Error) {
        DispatchQueue.main.async {
            self.conectando = false
            self.aviso = "Spotify no dio el permiso: " + error.localizedDescription
            VozNativa.shared.anotar("Spotify en la app: sin permiso (" + String(error.localizedDescription.prefix(60)) + ")")
            self.actualizarEstado()
            self.vaciarPendientes(conectado: false)
        }
    }
}

extension SpotifyAlma: SPTAppRemoteDelegate {
    func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        conectando = false
        aviso = nil
        appRemote.playerAPI?.delegate = self
        appRemote.playerAPI?.subscribe(toPlayerState: { _, _ in })
        appRemote.playerAPI?.getPlayerState { [weak self] r, _ in
            if let p = r as? SPTAppRemotePlayerState { self?.mirar(p) }
        }
        actualizarEstado()
        VozNativa.shared.anotar("Spotify en la app: conectada")
        vaciarPendientes(conectado: true)
    }
    func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        conectando = false
        actualizarEstado()
        vaciarPendientes(conectado: false)
    }
    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        conectando = false
        actualizarEstado()
        VozNativa.shared.anotar("Spotify en la app: se desconectó (Spotify se cerró o se durmió)")
    }
}

extension SpotifyAlma: SPTAppRemotePlayerStateDelegate {
    func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) { mirar(playerState) }
}
