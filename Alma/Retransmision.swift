import AVFoundation
import MultipeerConnectivity
import UIKit

/// Modo compañero con sonido (Hub #727; Juan, 17-nov-2026: «El audio que se reproduce en el teléfono es lo mismo que se
/// debería reproducir en el iPad»). Las reglas y el formato de lo que se manda: RetransmisionReglas.swift.
///   · El dispositivo de la llamada (el iPhone) se anuncia en la red de cerca mientras dura la llamada y le manda al
///     compañero cada trozo de la voz de Alma (o de Claudio) en el momento en que lo pone a sonar, más «corte» cuando
///     Juan la interrumpe y «fin» al colgar. No pasa por internet ni por el Hub, así que llega casi al mismo tiempo.
///   · El compañero (el iPad con «Modo compañero» encendido, que la página avisa con { accion: "companero", on }) busca
///     esa llamada con la app abierta y muestra lo que llega. El micrófono sigue solo en el teléfono.
///   · Una sola voz (Juan, 19-nov-2026): la voz suena en el compañero solo con «Sonido de la llamada aquí» encendido en él
///     (Ajustes → Voz y modos); de fábrica suena solo en el dispositivo de la llamada (sus audífonos o sus bocinas).
///   · Solo se juntan dispositivos de la misma cuenta (la huella de la llave de la app) y el canal va cifrado.
///   · Automático por red (Juan, 5-dic-2026): conectarse por la red de cerca ya es estar en la misma red; el iPad se lo dice a
///     la página ({ tipo: "enlace", on }) y el Modo compañero pasa a «auto» (EstadoCompanero, RetransmisionReglas.swift).
final class Retransmision: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    static let shared = Retransmision()
    static let servicio = "alma-vivo"   // NSBonjourServices: _alma-vivo._tcp y _alma-vivo._udp (project.yml)
    private static let clave = "companero_on"
    static let claveSonido = "companero_sonido"   // «Sonido de la llamada aquí» (apagado de fábrica: una sola voz)

    private let yo = MCPeerID(displayName: UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")
    private lazy var sesion: MCSession = {
        let s = MCSession(peer: yo, securityIdentity: nil, encryptionPreference: .required); s.delegate = self; return s
    }()
    private var anunciante: MCNearbyServiceAdvertiser?
    private var buscador: MCNearbyServiceBrowser?
    private var reglas = ReglasRetransmision()
    private let envio = DispatchQueue(label: "com.spacioam.alma.retransmision")

    // Lo que suena en el compañero
    private let motor = AVAudioEngine()
    private let reproductor = AVAudioPlayerNode()
    private var hzSonando = 0

    private override init() {
        super.init()
        reglas.companero = UserDefaults.standard.bool(forKey: Retransmision.clave)
        reglas.sonidoAqui = UserDefaults.standard.bool(forKey: Retransmision.claveSonido)
        reglas.aLaVista = UIApplication.shared.applicationState != .background
        reglas.ipad = UIDevice.current.userInterfaceIdiom == .pad   // el iPad muestra solo la llamada del iPhone (24-nov-2026)
        motor.attach(reproductor)
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.reglas.aLaVista = true; self?.actualizar() }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.reglas.aLaVista = false; self?.actualizar() }
    }

    /// Para que arranque al abrir la app (si el Modo compañero ya estaba encendido en este dispositivo).
    func arrancar() { DispatchQueue.main.async { self.actualizar() } }

    // MARK: - Lo que dice la página (el interruptor del Modo compañero de este dispositivo)

    /// `sonido`: «Sonido de la llamada aquí»; sin él (o con una página de antes que no lo manda), el compañero no suena.
    func poner(companero on: Bool, sonido: Bool = false) {
        DispatchQueue.main.async {
            UserDefaults.standard.set(on, forKey: Retransmision.clave)
            UserDefaults.standard.set(sonido, forKey: Retransmision.claveSonido)
            self.reglas.companero = on; self.reglas.sonidoAqui = sonido; self.actualizar()
        }
    }

    // MARK: - El dispositivo de la llamada (Companero.swift y VozNativa.swift)

    func empezo() {
        DispatchQueue.main.async {
            self.reglas.llamadaAqui = true; self.actualizar()
            guard self.anunciante == nil, let p = ReglasRetransmision.pareja(Llave.leer("voz_token")) else { return }
            let a = MCNearbyServiceAdvertiser(peer: self.yo, discoveryInfo: ["p": p], serviceType: Retransmision.servicio)
            a.delegate = self; a.startAdvertisingPeer(); self.anunciante = a
        }
    }

    func termino() {
        DispatchQueue.main.async {
            guard self.reglas.llamadaAqui else { return }
            self.mandar(.fin)
            self.anunciante?.stopAdvertisingPeer(); self.anunciante = nil
            self.reglas.llamadaAqui = false
            self.envio.asyncAfter(deadline: .now() + 1) { [weak self] in self?.sesion.disconnect() }   // que alcance a llegar el «fin»
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.actualizar() }
        }
    }

    /// La voz que acaba de ponerse a sonar aquí (desde cualquier hilo).
    func audio(_ pcm16: Data, hz: Int) { mandar(.audio(hz: hz, pcm: pcm16)) }
    /// Juan interrumpió: lo que quedaba se tira también en el compañero.
    func corte() { mandar(.corte) }
    /// Lo que se ve, al momento (Juan, 19-nov-2026): cada subtítulo y cada cambio de estado (Companero.swift).
    func texto(alma: Bool, _ t: String) {
        let limpio = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        if !limpio.isEmpty { mandar(.texto(alma: alma, t: limpio)) }
    }
    func estado(_ e: String) { mandar(.estado(e)) }
    /// El tablero que se acaba de mostrar (o armar) en esta llamada: al iPad, al momento.
    func tarjeta(_ crudo: [String: Any]) {
        guard reglas.llamadaAqui, let d = try? JSONSerialization.data(withJSONObject: crudo), d.count <= PaqueteVivo.largoTarjeta else { return }
        mandar(.tarjeta(d))
    }

    /// En el compañero: lo que llega por la red de cerca va a la página al momento (AlmaCompanero.cerca en alma/inicio.html):
    /// { tipo: "sub", de, t } · { tipo: "estado", estado } · { tipo: "nivel", v }. Lo pone Puente (accion «companero»).
    var alCerca: (([String: Any]) -> Void)?
    private var ultimoNivel = Date.distantPast

    private func mandar(_ p: PaqueteVivo) {
        envio.async { [weak self] in
            guard let self, !self.sesion.connectedPeers.isEmpty else { return }
            try? self.sesion.send(p.datos(), toPeers: self.sesion.connectedPeers, with: .reliable)
        }
    }

    // MARK: - Buscar y conectar

    private func actualizar() {
        if reglas.busca, buscador == nil {
            let b = MCNearbyServiceBrowser(peer: yo, serviceType: Retransmision.servicio); b.delegate = self; b.startBrowsingForPeers(); buscador = b
        } else if !reglas.busca, let b = buscador {
            b.stopBrowsingForPeers(); buscador = nil
        }
        if !reglas.suena { callar(apagar: true) }   // una sola voz: sin «Sonido aquí», nada suena en el compañero
        if !reglas.recibe && !reglas.llamadaAqui { envio.async { [weak self] in self?.sesion.disconnect() } }
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            guard self.reglas.busca, let p = ReglasRetransmision.pareja(Llave.leer("voz_token")), info?["p"] == p,
                  !self.sesion.connectedPeers.contains(peerID) else { return }
            browser.invitePeer(peerID, to: self.sesion, withContext: Data(p.utf8), timeout: 10)
        }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { if self.buscador === browser { self.buscador = nil } }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            let ok = ReglasRetransmision.acepta(contexto: context, pareja: ReglasRetransmision.pareja(Llave.leer("voz_token")), llamadaAqui: self.reglas.llamadaAqui)
            invitationHandler(ok, ok ? self.sesion : nil)
        }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { if self.anunciante === advertiser { self.anunciante = nil } }
    }

    // MARK: - Lo que llega al compañero

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let p = PaqueteVivo.leer(data) else { return }
        DispatchQueue.main.async {
            guard self.reglas.recibe else { return }
            switch p {
            case let .audio(hz, pcm):
                if self.reglas.suena { self.sonar(pcm, hz: hz) }   // callado, la pantalla igual se mueve con la voz
                if Date().timeIntervalSince(self.ultimoNivel) > 0.08 { self.ultimoNivel = Date(); self.alCerca?(["tipo": "nivel", "v": NivelVivo.de(pcm)]) }
            case .corte: self.callar(apagar: false); self.alCerca?(["tipo": "nivel", "v": 0])
            case .fin: self.callar(apagar: true); self.alCerca?(["tipo": "estado", "estado": "fin"])
            case let .texto(alma, t): self.alCerca?(["tipo": "sub", "de": alma ? "alma" : "yo", "t": t])
            case let .estado(e): self.alCerca?(["tipo": "estado", "estado": e])
            case let .tarjeta(j): if let o = try? JSONSerialization.jsonObject(with: j) { self.alCerca?(["tipo": "tarjeta", "tarjeta": o]) }
            }
        }
    }
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        guard state != .connecting else { return }
        DispatchQueue.main.async {
            let antes = self.reglas.conectado
            self.reglas.conectado = !self.sesion.connectedPeers.isEmpty && !self.reglas.llamadaAqui
            if state == .notConnected && !self.reglas.llamadaAqui { self.callar(apagar: true) }
            if !self.reglas.suena { self.callar(apagar: true) }
            // Lo que ve la página: el indicador «Compañero · misma red» y el modo «auto» (alma/inicio.html, AlmaCompanero.cerca)
            if antes != self.reglas.conectado { self.alCerca?(["tipo": "enlace", "on": self.reglas.conectado]) }
        }
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    private func sonar(_ pcm16: Data, hz: Int) {
        let n = pcm16.count / 2
        guard n > 0, let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(hz), channels: 1, interleaved: false),
              let buf = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(n)), let ch = buf.floatChannelData else { return }
        buf.frameLength = AVAudioFrameCount(n)
        pcm16.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
            let s = r.bindMemory(to: Int16.self)
            for i in 0..<n { ch[0][i] = Float(Int16(littleEndian: s[i])) / 32768 }
        }
        if hz != hzSonando || !motor.isRunning {
            let a = AVAudioSession.sharedInstance()
            // Si este dispositivo ya usa el micrófono (escucha del inicio), se respeta su modo; si no, solo reproducir.
            if a.category != .playAndRecord { _ = try? SesionAudio.poner(.companero, .playback, modo: .spokenAudio, opciones: [.mixWithOthers]) }
            try? SesionAudio.activar(.companero)
            reproductor.stop()
            if hz != hzSonando { motor.disconnectNodeOutput(reproductor); motor.connect(reproductor, to: motor.mainMixerNode, format: f); hzSonando = hz }
            if !motor.isRunning { motor.prepare(); try? motor.start() }
        }
        guard motor.isRunning else { return }
        reproductor.scheduleBuffer(buf, completionHandler: nil)
        if !reproductor.isPlaying { reproductor.play() }
    }

    /// `apagar`: al terminar la llamada se suelta el audio del dispositivo; en un corte solo se tira lo pendiente.
    private func callar(apagar: Bool) {
        reproductor.stop()
        guard apagar, motor.isRunning else { return }
        motor.stop()
    }
}
