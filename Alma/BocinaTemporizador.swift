import Foundation
import Network

/// La bocina cuenta el temporizador (Temporizadores con Alma, Juan 12-dic-2026; las cuentas en TemporizadorReglas.swift y
/// el formato de Google Cast en BocinasGoogleReglas.swift, el mismo de la llamada en la bocina).
///   · buscar: ¿ves tus bocinas de Google Home en el Wi-Fi? Sí = estás en casa; no = afuera.
///   · entregar: abre Google Cast con la bocina, pone el receptor de audio de fábrica (si la bocina está libre: nunca le
///     quita la bocina a Spotify, a YouTube ni a la llamada con Alma) y le pasa una cola de silencio que dura justo lo que
///     falta, con la alarma al final. Luego se suelta sin pararla: la bocina sigue contando sola aunque el teléfono se
///     bloquee. Con la cola vacía, la para.
final class BocinaTemporizador {
    static let shared = BocinaTemporizador()
    typealias B = BocinasGoogleReglas
    typealias R = TemporizadorReglas

    private let cola = DispatchQueue(label: "com.spacioam.alma.bocina-temporizador")
    private var puntos: [String: NWEndpoint] = [:]   // en `cola`
    private var sesion: Sesion?                      // en `cola`

    private init() {}

    /// Busca tus bocinas en el Wi-Fi hasta `espera` s. nil = no hay ninguna (afuera). Contesta en el hilo principal.
    func buscar(espera: TimeInterval, _ listo: @escaping (B.Bocina?) -> Void) {
        let p = NWParameters(); p.includePeerToPeer = false
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: B.servicio, domain: nil), using: p)
        var hecho = false
        var vistas: [B.Bocina] = []
        let terminar: () -> Void = {   // en `cola`
            guard !hecho else { return }
            hecho = true
            b.cancel()
            let pref = B.elegida(UserDefaults.standard.string(forKey: AudioLlamadaReglas.claveSalida))?.id
            let elegida = R.elegirBocina(vistas, preferida: pref)
            DispatchQueue.main.async { listo(elegida) }
        }
        b.browseResultsChangedHandler = { [weak self] res, _ in
            guard let self else { return }
            var l: [B.Bocina] = []
            for r in res {
                guard case let .service(nombre, _, _, _) = r.endpoint else { continue }
                var txt: [String: String] = [:]
                if case let .bonjour(t) = r.metadata { txt = t.dictionary }
                if let bo = B.bocina(servicio: nombre, txt: txt), !l.contains(bo) { l.append(bo); self.puntos[bo.id] = r.endpoint }
            }
            vistas = l
            // Vista una: un momento más por si también se anuncia un grupo, y listo.
            if !l.isEmpty { self.cola.asyncAfter(deadline: .now() + 0.5) { terminar() } }
        }
        b.stateUpdateHandler = { st in if case .failed = st { terminar() } }
        b.start(queue: cola)
        cola.asyncAfter(deadline: .now() + espera) { terminar() }
    }

    /// Le pasa la cola a la bocina (vacía = la para). listo(ok, porqué) en el hilo principal.
    func entregar(_ items: [R.ItemCola], a bocina: B.Bocina, _ listo: @escaping (Bool, String) -> Void) {
        switch BocinasGoogle.shared.estado {
        case .conectando, .sonando: listo(false, "la bocina está en la llamada con Alma"); return
        default: break
        }
        cola.async {
            if let p = self.puntos[bocina.id] { self.abrir(p, items, listo); return }
            DispatchQueue.main.async {   // no la tengo vista todavía: primero buscarla
                self.buscar(espera: R.esperaBuscar) { _ in
                    self.cola.async {
                        guard let p = self.puntos[bocina.id] else { DispatchQueue.main.async { listo(false, "no veo la bocina en este Wi-Fi") }; return }
                        self.abrir(p, items, listo)
                    }
                }
            }
        }
    }

    /// En `cola`.
    private func abrir(_ punto: NWEndpoint, _ items: [R.ItemCola], _ listo: @escaping (Bool, String) -> Void) {
        sesion?.cerrar("otra entrega")
        let s = Sesion(punto: punto, items: items, cola: cola) { [weak self] ok, por in
            self?.sesion = nil
            DispatchQueue.main.async { listo(ok, por) }
        }
        sesion = s
        s.empezar()
    }

    /// Una conexión con la bocina para una sola entrega (todo en `cola`).
    private final class Sesion {
        enum Paso { case estado, lanzando, cargando, parando }
        private let punto: NWEndpoint
        private let items: [R.ItemCola]
        private let cola: DispatchQueue
        private let fin: (Bool, String) -> Void
        private var c: NWConnection?
        private var entrada = Data()
        private var pedido = 1
        private var paso = Paso.estado
        private var hecho = false
        private var latido: DispatchSourceTimer?

        init(punto: NWEndpoint, items: [R.ItemCola], cola: DispatchQueue, fin: @escaping (Bool, String) -> Void) {
            self.punto = punto; self.items = items; self.cola = cola; self.fin = fin
        }

        func empezar() {
            let tls = NWProtocolTLS.Options()
            // Las bocinas usan un certificado propio, sin firma de una autoridad: en la red de la casa se acepta (como la llamada).
            sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, listo in listo(true) }, cola)
            let tcp = NWProtocolTCP.Options(); tcp.connectionTimeout = 6
            let c = NWConnection(to: punto, using: NWParameters(tls: tls, tcp: tcp))
            c.stateUpdateHandler = { [weak self] st in
                guard let self else { return }
                switch st {
                case .ready: self.alAbrir()
                case .failed(let e): self.cerrar("no pude conectar: \(e.localizedDescription.prefix(60))")
                case .waiting(let e): self.cerrar("la red no deja: \(e.localizedDescription.prefix(60))")
                default: break
                }
            }
            self.c = c
            c.start(queue: cola)
            recibir(c)
            cola.asyncAfter(deadline: .now() + R.esperaBocina) { [weak self] in self?.cerrar("la bocina no contestó") }
        }

        private func alAbrir() {
            mandar(B.espacioConexion, a: "receiver-0", ["type": "CONNECT"])
            mandar(B.espacioReceptor, a: "receiver-0", ["type": "GET_STATUS", "requestId": siguiente()])
            let t = DispatchSource.makeTimerSource(queue: cola)
            t.schedule(deadline: .now() + 5, repeating: 5)
            t.setEventHandler { [weak self] in self?.mandar(B.espacioLatido, a: "receiver-0", ["type": "PING"]) }
            t.resume(); latido = t
        }

        private func recibir(_ c: NWConnection) {
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] datos, _, terminado, error in
                guard let self, self.c === c, !self.hecho else { return }
                if let datos { self.entrada.append(datos); B.desempacar(&self.entrada).forEach { self.atender($0) } }
                if error != nil || terminado { self.cerrar("la bocina cortó"); return }
                self.recibir(c)
            }
        }

        private func atender(_ m: B.Mensaje) {
            guard !hecho else { return }
            let o = B.objeto(m.texto), tipo = o["type"] as? String ?? ""
            switch m.espacio {
            case B.espacioLatido:
                if tipo == "PING" { mandar(B.espacioLatido, a: m.origen, ["type": "PONG"]) }
            case B.espacioConexion:
                if tipo == "CLOSE" { terminar(paso == .parando, paso == .parando ? "parada" : "la bocina cerró") }
            case B.espacioReceptor:
                if tipo == "LAUNCH_ERROR" { cerrar("la bocina no abrió el audio"); return }
                guard let r = R.receptor(o, app: B.appReceptor) else { return }
                switch r {
                case .ocupado(let quien):
                    if paso == .estado { cerrar("la bocina está ocupada (\(quien.prefix(30)))") }
                case .libre:
                    guard paso == .estado else { return }
                    if items.isEmpty { terminar(true, "no había nada que parar"); return }
                    paso = .lanzando
                    mandar(B.espacioReceptor, a: "receiver-0", ["type": "LAUNCH", "appId": B.appReceptor, "requestId": siguiente()])
                case .nuestro(let t, let s):
                    guard paso == .estado || paso == .lanzando else { return }
                    mandar(B.espacioConexion, a: t, ["type": "CONNECT"])
                    if items.isEmpty {
                        paso = .parando
                        mandar(B.espacioReceptor, a: "receiver-0", ["type": "STOP", "sessionId": s, "requestId": siguiente()])
                        cola.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.terminar(true, "parada") }
                    } else {
                        paso = .cargando
                        mandar(B.espacioMedia, a: t, R.cargarCola(items, pedido: siguiente()))
                    }
                }
            case B.espacioMedia:
                if tipo == "LOAD_FAILED" || tipo == "LOAD_CANCELLED" || tipo == "INVALID_REQUEST" { cerrar("la bocina no tomó la cola"); return }
                if paso == .cargando, let r = B.reproductor(o), r.estado == "PLAYING" || r.estado == "BUFFERING" { terminar(true, "la bocina cuenta") }
            default: break
            }
        }

        private func siguiente() -> Int { pedido += 1; return pedido }

        private func mandar(_ espacio: String, a destino: String, _ o: [String: Any]) {
            guard let c, !hecho else { return }
            c.send(content: B.empacar(B.Mensaje(origen: "sender-0", destino: destino, espacio: espacio, texto: B.json(o))), completion: .contentProcessed { _ in })
        }

        /// Falló: se suelta.
        func cerrar(_ por: String) { terminar(false, por) }

        /// Se suelta sin parar la bocina (sigue contando sola) y avisa una sola vez.
        private func terminar(_ ok: Bool, _ por: String) {
            guard !hecho else { return }
            hecho = true
            latido?.cancel(); latido = nil
            let conexion = c
            cola.asyncAfter(deadline: .now() + 0.3) { conexion?.cancel() }
            fin(ok, por)
        }
    }
}
