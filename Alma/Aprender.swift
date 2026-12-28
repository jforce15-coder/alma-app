import CoreAudioKit
import CoreMIDI
import UIKit
import WebKit

/// APRENDER PIANO EN LA APP (Juan, 28-dic-2026; Hub Decisión 229). La clase es la página del Hub alma/musica-aprender.html. Aquí,
/// lo que la web no puede en el iPhone y el iPad:
///   · la Pared: con una segunda pantalla (cable o AirPlay), la pared muestra SOLO la clase (la misma página con ?pared=1) y el
///     teléfono sigue con los botones. Fuera de Aprender, la pantalla se duplica como siempre.
///   · el piano por cable o Bluetooth (CoreMIDI), solo cuando la persona toca «Buscar». El micrófono sigue siendo lo de siempre.
/// Aquí no hay micrófono ni sesión de audio: eso es de la página, y con una llamada la clase espera (se le avisa).
/// Lo que se decide está en AprenderReglas.
@MainActor final class Aprender {
    static let shared = Aprender()
    private weak var web: WKWebView?
    private var mira: NSKeyValueObservation?
    private var reloj: Timer?
    private var enLlamada = false
    private(set) var despierta = false   // se suma en la lista de quién pide la pantalla despierta (testflight.yml)

    /// Lo que manda la página (Puente.swift: solo la página principal del Hub).
    func recibir(_ d: [String: Any], de w: WKWebView?) {
        guard let w, AprenderReglas.esPagina(w.url), let p = AprenderReglas.pedido(d) else { return }
        if p == .hola { empezar(w); return }
        guard w === web else { return }
        switch p {
        case .hola: break
        case .adios: terminar()
        case .midi: piano.buscar()
        case .despierta(let on): ponerDespierta(on)
        case .pared(let estado): ultimo = estado; pintar()
        }
    }

    private func empezar(_ w: WKWebView) {
        if reloj != nil { terminar() }
        web = w
        // Al irse a otra página todo se suelta, aunque el «adios» no llegue.
        mira = w.observe(\.url, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.revisar() } }
        }
        enLlamada = VozNativa.enLlamadaAhora
        decir("nativo", [["midi": true, "llamada": enLlamada] as [String: Any]])
        reloj = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.revisar() }
        }
        registrar()
        acomodar()
    }

    /// Cada segundo, y al cambiar de página: ¿sigue la clase? ¿entró o salió una llamada?
    private func revisar() {
        guard reloj != nil else { return }
        guard let w = web, AprenderReglas.esPagina(w.url) else { terminar(); return }
        let ahora = VozNativa.enLlamadaAhora
        if ahora != enLlamada { enLlamada = ahora; decir("nativo", [["llamada": ahora] as [String: Any]]) }
    }

    private func terminar() {
        mira = nil; reloj?.invalidate(); reloj = nil
        web = nil; ultimo = nil
        ponerDespierta(false); piano.soltar(); quitarRegistro(); acomodar()
    }

    /// Mientras tocas, el teléfono no se duerme: las manos están en el piano.
    private func ponerDespierta(_ on: Bool) {
        guard despierta != on else { return }
        despierta = on; UIApplication.shared.isIdleTimerDisabled = on
    }

    private func decir(_ funcion: String, _ args: [Any]) {
        guard let w = web, AprenderReglas.esPagina(w.url), let js = AprenderReglas.js(funcion, args) else { return }
        w.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: El piano por cable o Bluetooth

    private lazy var piano = PianoMIDI(tecla: { [weak self] t in self?.decir("nota", [t.nota, t.fuerza]) },
                                       nombre: { [weak self] n in self?.decir("conectado", [n]) })

    // MARK: La Pared

    private weak var escena: UIWindowScene?
    private var ventana: UIWindow?
    private var pared: ParedWeb?
    private var ultimo: String?
    private var registro: AnyObject?          // UISceneAccessoryRegistration (iOS 27)
    private weak var registrado: UIViewController?

    /// La segunda pantalla llegó o se fue (EscenaPared).
    func llego(_ e: UIWindowScene) { escena = e; acomodar() }
    func seFue(_ e: UIScene) { if escena == nil || escena === e { escena = nil; acomodar() } }

    /// Con clase y pantalla: su ventana. Si falta una de las dos: sin ventana, y la pantalla vuelve a duplicarse.
    private func acomodar() {
        guard web != nil, let e = escena else {
            ventana?.isHidden = true; ventana?.rootViewController = nil; ventana = nil; pared = nil
            decir("paredLista", [false]); return
        }
        guard ventana == nil else { return }
        e.screen.overscanCompensation = .none   // hasta la orilla: la zona se marca con las 4 esquinas de la imagen
        let p = ParedWeb(lista: { [weak self] in self?.decir("paredLista", [true]); self?.pintar() })
        let v = UIWindow(windowScene: e)
        v.rootViewController = p
        v.isHidden = false   // sin volverla la ventana principal: esa sigue siendo la de Alma
        pared = p; ventana = v
    }

    private func pintar() { if let ultimo { pared?.mostrar(ultimo) } }

    /// Desde iOS 27 la app pide la segunda pantalla mientras la necesita (UISceneAccessory); antes iOS la daba sola
    /// (AlmaDelegado, configurationForConnecting). https://developer.apple.com/documentation/uikit/presenting-content-on-a-connected-display
    /// compiler(>=6.4) = Xcode 27: el PR compila con Xcode 26, que no conoce UISceneAccessory.
    private func registrar() {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            guard registro == nil, let raiz = web?.window?.rootViewController else { return }
            let c = UISceneConfiguration(name: nil, sessionRole: .windowExternalDisplayNonInteractive)
            c.delegateClass = EscenaPared.self
            registro = raiz.registerSceneAccessory(UISceneAccessory.externalNonInteractive(sceneConfiguration: c))
            registrado = raiz
        }
        #endif
    }

    private func quitarRegistro() {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), let r = registro as? UISceneAccessoryRegistration { registrado?.unregisterSceneAccessory(r) }
        #endif
        registro = nil; registrado = nil
    }
}

/// La escena de la segunda pantalla. Sin clase abierta no pone ventana: iOS sigue duplicando la pantalla.
final class EscenaPared: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard session.role == .windowExternalDisplayNonInteractive, let e = scene as? UIWindowScene else { return }
        MainActor.assumeIsolated { Aprender.shared.llego(e) }
    }
    func sceneDidDisconnect(_ scene: UIScene) { MainActor.assumeIsolated { Aprender.shared.seFue(scene) } }
}

/// Lo que se ve en la pared: la página de la clase con ?pared=1. Sin puente con la app, sin toques y sin ir a otra página.
@MainActor private final class ParedWeb: UIViewController, WKNavigationDelegate {
    private let lista: () -> Void
    private var cargada = false
    private lazy var web = WKWebView(frame: .zero, configuration: Navegador.configuracion())

    init(lista: @escaping () -> Void) { self.lista = lista; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }   // solo se crea desde Aprender

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        web.isOpaque = false; web.backgroundColor = .black; web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never; web.scrollView.isScrollEnabled = false
        web.isUserInteractionEnabled = false; web.navigationDelegate = self
        web.frame = view.bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(web)
        cargar()
    }

    private func cargar() { cargada = false; web.load(URLRequest(url: AprenderReglas.direccionPared)) }

    func mostrar(_ estado: String) {
        guard cargada, let js = AprenderReglas.js("recibir", [estado]) else { return }
        web.evaluateJavaScript(js, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let principal = navigationAction.targetFrame?.isMainFrame ?? true
        decisionHandler(!principal || AprenderReglas.esPared(navigationAction.request.url) ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { cargada = true; lista() }
    /// Sin red o si iOS cerró la página: otra vez en 3 segundos (la clase del teléfono sigue).
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { otraVez() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { otraVez() }
    private func otraVez() {
        cargada = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.cargar() }
    }
}

/// El piano por cable (USB) o Bluetooth, con CoreMIDI. Nada se enciende hasta que la persona toca «Buscar» en Ajustes de Aprender: si
/// ya hay uno por cable, se usa; si no, sale la pantalla de iOS para elegir el Bluetooth. Se suelta al salir de la clase.
@MainActor private final class PianoMIDI {
    private let tecla: (AprenderReglas.Tecla) -> Void
    private let nombre: (String) -> Void
    private var cliente = MIDIClientRef()
    private var puerto = MIDIPortRef()
    private var conectados = Set<MIDIEndpointRef>()

    init(tecla: @escaping (AprenderReglas.Tecla) -> Void, nombre: @escaping (String) -> Void) { self.tecla = tecla; self.nombre = nombre }

    func buscar() {
        guard abrir() else { return }
        if conectar() == nil { elegirBluetooth() }
    }

    func soltar() {
        if cliente != 0 { MIDIClientDispose(cliente) }   // suelta también su puerto y sus conexiones
        cliente = 0; puerto = 0; conectados = []
    }

    private func abrir() -> Bool {
        if cliente != 0 { return true }
        let aviso: MIDINotifyBlock = { [weak self] m in
            guard m.pointee.messageID == .msgSetupChanged else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.cambio() } }
        }
        var c = MIDIClientRef(), p = MIDIPortRef()
        guard MIDIClientCreateWithBlock("Alma Aprender" as CFString, &c, aviso) == noErr else { return false }
        cliente = c
        let lee: MIDIReadBlock = { [weak self] lista, _ in   // llega en el hilo de MIDI
            let t = AprenderReglas.teclas(PianoMIDI.bytes(lista))
            guard !t.isEmpty else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { for x in t { self?.tecla(x) } } }
        }
        guard MIDIInputPortCreateWithBlock(c, "Piano" as CFString, &p, lee) == noErr else { soltar(); return false }
        puerto = p
        return true
    }

    private func cambio() { if cliente != 0, conectar() == nil { nombre("") } }

    /// Conecta los pianos que haya y dice el nombre del primero.
    private func conectar() -> String? {
        var primero: String?
        var hay = Set<MIDIEndpointRef>()
        for i in 0..<MIDIGetNumberOfSources() {
            let e = MIDIGetSource(i)
            guard e != 0 else { continue }
            var s: Unmanaged<CFString>?
            var fuera: Int32 = 0
            MIDIObjectGetStringProperty(e, kMIDIPropertyDisplayName, &s)
            MIDIObjectGetIntegerProperty(e, kMIDIPropertyOffline, &fuera)
            let n = s.map { $0.takeRetainedValue() as String } ?? "Piano"
            guard AprenderReglas.esPiano(nombre: n, desconectado: fuera != 0) else { continue }
            if conectados.contains(e) || MIDIPortConnectSource(puerto, e, nil) == noErr { hay.insert(e); if primero == nil { primero = n } }
        }
        conectados = hay
        if let primero { nombre(primero) }
        return primero
    }

    /// Los bytes de todos los paquetes (se leen de la memoria original: copiar MIDIPacket recorta los largos).
    nonisolated private static func bytes(_ lista: UnsafePointer<MIDIPacketList>) -> [UInt8] {
        guard let aPaquete = MemoryLayout<MIDIPacketList>.offset(of: \MIDIPacketList.packet),
              let aDatos = MemoryLayout<MIDIPacket>.offset(of: \MIDIPacket.data) else { return [] }
        var p = UnsafeRawPointer(lista).advanced(by: aPaquete).assumingMemoryBound(to: MIDIPacket.self)
        var r: [UInt8] = []
        for _ in 0..<lista.pointee.numPackets {
            let largo = Int(p.pointee.length)
            r.append(contentsOf: UnsafeRawBufferPointer(start: UnsafeRawPointer(p).advanced(by: aDatos), count: largo))
            p = UnsafePointer(MIDIPacketNext(p))
        }
        return r
    }

    private func elegirBluetooth() {
        #if !targetEnvironment(simulator)
        guard let raiz = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var arriba = raiz; while let p = arriba.presentedViewController { arriba = p }
        let v = CABTMIDICentralViewController(); v.title = "Tu piano por Bluetooth"
        let n = UINavigationController(rootViewController: v)
        v.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak n] _ in n?.dismiss(animated: true) })
        arriba.present(n, animated: true)
        #endif
    }
}
