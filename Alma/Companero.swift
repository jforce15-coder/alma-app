import Network
import UIKit

/// Modo compañero (Hub #607 T-C1): manda al Hub (acción vivoPublicar) el estado y los subtítulos de la llamada que está en
/// este dispositivo, para que el otro los muestre sin audio. Las reglas de cuándo mandar: ColaVivo.swift.
final class Companero {
    static let shared = Companero()
    private var cola = ColaVivo()
    private var reloj: Timer?
    private var enviando = false
    private let dispositivo = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"

    /// Una sola llamada (UnaLlamada, ColaVivo.swift): lo que la página cuenta de este dispositivo. Se guarda el interruptor
    /// porque el Modo calle o un aviso pueden abrir con la página cerrada.
    private static let claveOn = "companero_on"
    private let candado = NSLock()
    private var otra = "", vista: Date?, telActivo = false
    /// `tel`: el iPhone está activo (una voz a la vez); en el iPad la página lo cuenta aunque el compañero esté apagado.
    func pagina(on: Bool, otra o: String, tel: Bool = false) {
        UserDefaults.standard.set(on, forKey: Companero.claveOn)
        candado.lock(); otra = String(o.prefix(30)); telActivo = tel; vista = Date(); candado.unlock()
        PushAlma.shared.callar(callaAvisos)   // iPad compañero (Juan, 19-nov-2026): su push se apaga y vuelve al apagar el modo
    }
    /// El iPad con el Modo compañero encendido no muestra notificaciones (UnaLlamada.callaAvisos): quedan en el teléfono.
    var callaAvisos: Bool { UnaLlamada.callaAvisos(companero: UserDefaults.standard.bool(forKey: Companero.claveOn), ipad: dispositivo == "iPad") }
    /// nil = este dispositivo puede abrir la llamada; si no, por qué no (desde cualquier hilo).
    func noDeja(porVoz: Bool) -> String? {
        candado.lock(); let o = otra, v = vista, t = telActivo; candado.unlock()
        return UnaLlamada.motivo(companero: UserDefaults.standard.bool(forKey: Companero.claveOn), ipad: dispositivo == "iPad", telefono: dispositivo == "iPhone", porVoz: porVoz,
                                 otra: o, visto: v, ahora: Date(), telActivo: t)
    }

    /// Una voz a la vez (Juan, 19-nov-2026: «si está activado el teléfono, usar por default el agente del teléfono»): el
    /// iPhone le avisa al Hub (vivoTelefono) cada minuto que está activo (la app abierta, o escuchando en el Modo calle o la
    /// conferencia) y, al irse al fondo sin escuchar, que ya no. El iPad y la computadora lo leen y no abren otra por voz.
    private var latido: Timer?
    private var ultimoActivo: Bool?
    func arrancar() {
        guard dispositivo == "iPhone" else { return }
        DispatchQueue.main.async {
            let nc = NotificationCenter.default
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.avisarTelefono(forzar: true) }
            nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.avisarTelefono(forzar: true) }
            self.latido = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.avisarTelefono(forzar: false) }
            self.avisarTelefono(forzar: true)
        }
    }
    private func avisarTelefono(forzar: Bool) {
        let activo = UIApplication.shared.applicationState != .background || Conferencia.shared.activa || ModoCalle.shared.encendido
        // Al fondo y sin escuchar: se avisa una vez que ya no está activo; después, nada hasta que vuelva.
        if !activo && ultimoActivo == false && !forzar { return }
        ultimoActivo = activo
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        // Y en qué red está (la huella, nunca la dirección): con el escritorio en la misma, el Modo compañero se enciende solo
        RedPublica.shared.leer { red in
            var b: [String: Any] = ["hub": 1, "action": "vivoTelefono", "token": token, "session": sesion, "dispositivo": self.dispositivo, "activo": activo]
            if self.dispositivo == "iPhone" { b["busca"] = 1 }   // esta versión sabe Buscar en mi teléfono (BuscarTelefono.swift)
            if !red.isEmpty { b["red"] = red }
            var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 10
            r.httpBody = try? JSONSerialization.data(withJSONObject: b)
            // La respuesta trae la huella de los Temporizadores con Alma (Hub vivo.js): si cambió, se pide la lista.
            URLSession.shared.dataTask(with: r) { d, _, _ in
                guard let j = d.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) else { return }
                // Y si Juan pidió buscar algo en su teléfono (también al abrir la app desde el aviso). Decisión 260 del Hub (docs/decisiones/260-alma-busca-en-tu-telefono.md)
                if BuscarTelefonoReglas.hayPedido(j) { Task { @MainActor in BuscarTelefono.shared.revisar() } }
                guard let h = j["tempo"] as? String else { return }
                Temporizadores.shared.huellaDelHub(h)
            }.resume()
        }
    }
    /// La red cambió (otro wifi, o datos): el Hub lo sabe al momento, sin esperar el latido de un minuto.
    func cambioDeRed() {
        guard dispositivo == "iPhone" else { return }
        DispatchQueue.main.async { self.avisarTelefono(forzar: true) }
    }

    func empezo(_ conv: String) { DispatchQueue.main.async { self.cola.empezo(conv); self.revisar() }; Retransmision.shared.empezo() }   // y la voz, por la red de cerca (Hub #727)
    // El estado y los subtítulos van también por la red de cerca (Juan, 19-nov-2026: «no sincroniza la actividad de voz en
    // pantalla en tiempo real»): llegan al iPad al momento; lo del Hub (cada 1,2 s) queda para el tablero y si no hay red de cerca.
    func estado(_ e: String) {
        DispatchQueue.main.async { self.cola.cambiar(e); self.revisar() }
        if e == "fin" { Retransmision.shared.termino() } else { Retransmision.shared.estado(e) }
    }
    func sub(alma: Bool, _ t: String) { DispatchQueue.main.async { self.cola.sub(alma: alma, t); self.revisar() }; Retransmision.shared.texto(alma: alma, t) }

    private func revisar() {
        if reloj == nil { reloj = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.mandar() } }
        mandar()
    }
    private func mandar() {
        guard !enviando else { return }
        guard let b0 = cola.sacar(Date()) else { if cola.conv.isEmpty { reloj?.invalidate(); reloj = nil }; return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else { return }
        var b = b0; b["hub"] = 1; b["action"] = "vivoPublicar"; b["token"] = token; b["session"] = sesion; b["dispositivo"] = dispositivo
        let red = RedPublica.shared.ultima; if !red.isEmpty { b["red"] = red }   // en una llamada, la red de ahora (Modo compañero automático)
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 10
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        enviando = true
        let conv = b0["conv_id"] as? String ?? ""
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                guard let self else { return }
                self.enviando = false
                if let m = j?["mirando"] as? Bool { self.cola.mirando = m; AudioLlamada.shared.companeroMira(m) }
                // «Terminar» en el compañero (Hub vivoColgar; Juan, 19-nov-2026): cuelga esta llamada, si sigue siendo la misma
                if (j?["colgar"] as? Bool) == true, !conv.isEmpty, self.cola.conv == conv { VozNativa.shared.colgarDesdeCompanero() }
                if (j?["ceder"] as? Bool) == true { VozNativa.shared.cederAlTelefono(j?["otra"] as? String ?? "") }   // una sola voz: manda el del teléfono (Hub vivo.js)
            }
        }.resume()
    }
}

/// La huella de la red de este dispositivo (RedCompanero, RetransmisionReglas.swift; Juan, 5-dic-2026: «el modo companion…
/// aparece como encendido una vez que tanto el teléfono móvil y el desktop están conectados a la misma red»). Se lee en
/// hub.spacioam.com/cdn-cgi/trace como mucho cada minuto y otra vez al cambiar de red (NWPathMonitor). Al Hub va solo la huella.
final class RedPublica {
    static let shared = RedPublica()
    private let candado = NSLock()
    private var huella = "", cuando = Date.distantPast, pidiendo = false, esperan: [(String) -> Void] = []
    private let monitor = NWPathMonitor()
    private var primera = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] _ in
            guard let self else { return }
            self.candado.lock(); let fue = self.primera; self.primera = false; self.cuando = .distantPast; self.candado.unlock()
            if !fue { self.leer { _ in Companero.shared.cambioDeRed() } }
        }
        monitor.start(queue: DispatchQueue(label: "com.spacioam.alma.red"))
    }

    /// La última huella ("" si no hay): para lo que se manda seguido (vivoPublicar). Si ya es vieja, se vuelve a leer.
    var ultima: String {
        candado.lock(); let h = huella, vieja = Date().timeIntervalSince(cuando) > 60; candado.unlock()
        if vieja { leer { _ in } }
        return h
    }

    /// La huella de ahora (la guardada si es de hace menos de un minuto). `listo` corre en cualquier hilo.
    func leer(_ listo: @escaping (String) -> Void) {
        candado.lock()
        if Date().timeIntervalSince(cuando) < 60 { let h = huella; candado.unlock(); listo(h); return }
        esperan.append(listo)
        if pidiendo { candado.unlock(); return }
        pidiendo = true; candado.unlock()
        var r = URLRequest(url: RedCompanero.traza); r.timeoutInterval = 5; r.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            guard let self else { return }
            let h = data.flatMap { String(data: $0, encoding: .utf8) }.flatMap(RedCompanero.ip(deTrace:)).flatMap(RedCompanero.huella) ?? ""
            self.candado.lock(); self.huella = h; self.cuando = Date(); self.pidiendo = false; let todos = self.esperan; self.esperan = []; self.candado.unlock()
            todos.forEach { $0(h) }
        }.resume()
    }
}
