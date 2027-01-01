#if canImport(CellUseRuntime)
import CellUse
import Foundation
import MandoC
import Observation
import UIKit
import UserNotifications

/// Une todo: mira, le pregunta al cerebro, pasa por MandoReglas y recién ahí mueve las manos. Una acción por pantalla.
@MainActor @Observable final class MandoMotor {
    enum Estado: Equatable {
        case quieta
        case trabaja(String)
        case pideSi(String)
        case termino(String)
        case paro(String)
        var activa: Bool { switch self { case .trabaja, .pideSi: true; default: false } }
    }

    private(set) var estado: Estado = .quieta { didSet { avisar() } }
    private(set) var conexion: PhoneConnectionState = .idle { didSet { if conexion != oldValue { anotar(); despierta() } } }
    /// Dónde va o dónde se detuvo. Se guarda: prender el Modo de desarrollador reinicia el iPhone.
    private(set) var diagnostico = MandoMotor.guardado() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(diagnostico), forKey: Self.claveDiagnostico) }
    }
    private static let claveDiagnostico = "mando.diagnostico"
    private static func guardado() -> MandoDiagnostico {
        UserDefaults.standard.data(forKey: claveDiagnostico).flatMap { try? JSONDecoder().decode(MandoDiagnostico.self, from: $0) } ?? MandoDiagnostico()
    }
    /// Lo que se hizo en esta orden. Solo en memoria: se borra con la siguiente.
    private(set) var hecho: [String] = [] { didSet { if estado.activa { avisar() } } }
    /// La pantalla sobre la que se pide el sí, para que la persona vea exactamente a qué le dice que sí.
    private(set) var fotoDelSi: UIImage?
    var falloAlArmar: String?
    /// Bajando las piezas de apoyo de Apple (MandoPreparar).
    private(set) var preparando = false
    private(set) var falloAlPreparar: String?
    /// La Ventanilla de Alma: la isla y cerrar la pantalla.
    @ObservationIgnored weak var ventanilla: (any MandoVentanilla)?
    @ObservationIgnored private var islaDice = false
    @ObservationIgnored private var alVolver: (any NSObjectProtocol)?

    @ObservationIgnored private var manos: MandoManos?
    @ObservationIgnored private let turno = MandoTurno()
    @ObservationIgnored private var trabajo: Task<Void, Never>?
    @ObservationIgnored private var reloj: Task<Void, Never>?
    @ObservationIgnored private var respuesta: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var corrida = UUID()
    @ObservationIgnored private var salio = false
    /// En esta conexión, las piezas de Apple ya están puestas.
    private(set) var preparado = false { didSet { if preparado, conexion == .checkingReadiness { diagnostico.recibe(.revisa) } } }
    @ObservationIgnored private var laDesperte = false

    init() {
        do {
            let m = try MandoManos()
            m.alCambiar = { [weak self] e in self?.conexion = e }
            m.alPreparar = { [weak self] in self?.preparado = true }
            manos = m
        } catch { falloAlArmar = "No pude preparar la conexión en este iPhone." }
        alVolver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.volvioAlFrente() }
        }
    }

    /// La isla dice cada paso y quién lo hace; al terminar, se quita.
    private func avisar() {
        switch estado {
        case .trabaja(let que): islaDice = ventanilla?.mandoDice(que, hechos: hecho.count, espera: false) ?? false
        case .pideSi(let que): islaDice = ventanilla?.mandoDice(que, hechos: hecho.count, espera: true) ?? false
        case .quieta, .termino, .paro: ventanilla?.mandoTermina(); islaDice = false
        }
    }

    // MARK: Conexión
    /// Lo que dice la conexión, al diagnóstico.
    private func anotar() {
        let s: MandoDiagnostico.Senal
        switch conexion {
        case .idle, .stopping: return
        case .startingTunnel: preparado = false; s = .abreCamino
        case .pairingRequired, .chooseDevice: s = .faltaVinculo
        case .pairing: s = .vincula
        case .connecting: s = .busca
        case .checkingReadiness: s = preparado ? .revisa : .prepara
        case .ready: s = .lista
        case .needsAction(let cual):
            let en: MandoDiagnostico.Paso? = switch cual {
            case .tunnel: .camino
            case .pairing, .invalidSelection: .vinculo
            case .developerMode: .modo
            case .prepareServices: .piezas
            case .screenUnavailable, .inputUnavailable, .portraitRequired: .pantalla
            default: nil
            }
            var codigo = [String(describing: cual), MandoManos.error].filter { !$0.isEmpty }.joined(separator: " · ")
            if en == .piezas || en == .pantalla || diagnostico.marca(.piezas) == .va { codigo += MandoPreparar.detalle }
            diagnostico.recibe(.falla(en: en), codigo: codigo)
            return
        }
        diagnostico.recibe(s)
    }

    /// Instalar las piezas tarda más que el bloqueo automático, y con el iPhone bloqueado se corta.
    private func despierta() {
        let app = UIApplication.shared
        switch conexion {
        case .startingTunnel, .connecting, .checkingReadiness:
            if !app.isIdleTimerDisabled { laDesperte = true; app.isIdleTimerDisabled = true }
        default:
            if laDesperte { laDesperte = false; app.isIdleTimerDisabled = false }
        }
    }

    func conectar(aparato: String? = nil) {
        falloAlPreparar = nil
        Task {
            await MandoPreparar.usarSiEstan()  // Después de reiniciar el iPhone se instalan solas otra vez.
            manos?.conectar(aparato: aparato)
        }
    }
    /// El botón «Preparar este iPhone»: baja las piezas de apoyo y conecta otra vez, que es cuando se instalan.
    func preparar() {
        guard !preparando else { return }
        preparando = true; falloAlPreparar = nil
        diagnostico.recibe(.baja)
        Task {
            defer { preparando = false }
            do { try await MandoPreparar.bajar() }
            catch let f as MandoPreparar.Fallo { falloAlPreparar = f.texto; diagnostico.recibe(.falla(en: .piezas), codigo: "bajar"); return }
            catch { falloAlPreparar = "No pude bajar las piezas de apoyo. Revisa tu internet y reintenta."; diagnostico.recibe(.falla(en: .piezas), codigo: "bajar · \((error as NSError).domain) \((error as NSError).code)"); return }
            manos?.conectar()
        }
    }
    func vincular() { manos?.vincular() }
    func desconectar() { parar("Desconectaste."); Task { await manos?.desconectar() } }

    // MARK: La orden
    func hazlo(_ orden: String, minutos: Int) {
        guard !estado.activa else { return }
        switch MandoOrdenes.leer(orden) {
        case .noEntendi(let que):
            estado = .paro(que.isEmpty ? "Escribe qué quieres que haga." : "No entendí «\(que)», así que no empecé. \(Self.pista(que))")
        case .plan(let plan):
            empezar(MandoCerebroLocal(plan: plan), minutos: minutos)
        }
    }

    private static func pista(_ que: String) -> String {
        MandoReglas.llano(que).hasPrefix("escrib") ? MandoReglas.letras : "Prueba con: abre Reloj, toca Alarmas, baja y vuelve al inicio."
    }

    /// Sirve para cualquier cerebro. Hoy solo la llama la orden escrita.
    func empezar(_ cerebro: any MandoCerebro, minutos: Int) {
        guard !estado.activa else { return }
        guard let manos, manos.lista else { estado = .paro("Primero conecta tu iPhone."); return }
        let mia = UUID()
        corrida = mia; hecho = []; fotoDelSi = nil; salio = false
        estado = .trabaja("Empiezo")
        trabajo = Task { [weak self] in
            guard let self else { return }
            let pedidos = Double(MandoReglas.minutos(minutos) * 60)
            let segundos = await self.turno.empezar(titulo: "Trabajando en tu teléfono", segundos: pedidos) { [weak self] in
                self?.parar("Paré: se acabó el turno que da iOS, o lo paraste desde la isla.")
            }
            guard self.corrida == mia, self.estado.activa else { return }
            self.vigilar(mia, segundos: segundos)
            do {
                try await self.trabajar(cerebro, manos, mia)
                self.cerrar(mia, .termino("Listo. Mira el resultado: yo toqué, pero la app puede haber hecho otra cosa."))
            } catch let f as MandoManos.Fallo { self.cerrar(mia, .paro(f.texto)) }
            catch is CancellationError { self.cerrar(mia, .paro("Paré.")) }
            catch { self.cerrar(mia, .paro("Paré: el toque no llegó bien y no lo repito.")) }
        }
    }

    func parar(_ por: String = "Paraste. No hago nada más.") { cerrar(corrida, .paro(por)) }

    private func cerrar(_ mia: UUID, _ final: Estado) {
        guard corrida == mia, estado.activa else { return }
        corrida = UUID()  // Desde aquí `sigue` da falso: un gesto a medias levanta el dedo.
        estado = final
        trabajo?.cancel(); reloj?.cancel()
        contestar(false)
        fotoDelSi = nil
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.avisoDelSi])
        if case .termino = final { turno.terminar(bien: true) } else { turno.terminar(bien: false) }
    }

    /// Aparte del trabajo: aunque el cerebro o la conexión se queden colgados, a los N minutos se detiene.
    private func vigilar(_ mia: UUID, segundos: Double) {
        let empezo = ProcessInfo.processInfo.systemUptime
        reloj = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled, self.corrida == mia else { return }
                let ahora = ProcessInfo.processInfo.systemUptime
                if MandoReglas.vencio(empezo: empezo, ahora: ahora, segundos: segundos) {
                    self.parar(segundos < 60 ? "Paré: iOS solo me dio \(Int(segundos)) segundos." : "Paré: ya pasó el tiempo que me diste.")
                    return
                }
                if case .trabaja(let que) = self.estado { self.turno.avance(ahora - empezo, texto: que) }
            }
        }
    }

    private func trabajar(_ cerebro: any MandoCerebro, _ manos: MandoManos, _ mia: UUID) async throws {
        func sigue() -> Bool { corrida == mia && estado.activa }
        var hechas: [MandoAccion] = [], app: MandoApp?, aprobada: String?, desde = Date.distantPast
        var pantallaDelSi: (MandoPantalla, y: Double)?, preguntas = 0, intentos = 0
        while cerebro.falta(hechas) {
            guard sigue() else { throw CancellationError() }
            guard hechas.count < MandoReglas.maximoAcciones else { throw MandoManos.Fallo(texto: "Paré: ya eran demasiados pasos.") }
            // Solo «background» es estar afuera: con el Centro de control encima, Alma sigue ahí debajo.
            let afuera = UIApplication.shared.applicationState == .background
            var foto: MandoManos.Foto?, pantalla = MandoPantalla(textos: [])
            if afuera { (foto, pantalla) = try await mirar(manos, desde: desde) }
            guard sigue() else { throw CancellationError() }
            // Primero la regla y después el cerebro: una pantalla privada no la ve ningún cerebro.
            if afuera, let de = MandoReglas.pantallaPrivada(pantalla) {
                throw MandoManos.Fallo(texto: "Paré: apareció una pantalla de \(de) y ahí no toco nada.")
            }
            if let antes = pantallaDelSi {
                guard MandoReglas.mismaPantalla(antes.0, pantalla, y: antes.y) else { throw MandoManos.Fallo(texto: "Paré: la pantalla cambió después de tu sí.") }
                pantallaDelSi = nil
            }
            switch try await cerebro.siguiente(MandoMirada(pantalla: pantalla, app: app, hechas: hechas)) {
            case .listo: return
            case .noPuedo(let por): throw MandoManos.Fallo(texto: por)
            case .mirarOtraVez(let por):
                intentos += 1
                guard intentos < 4 else { throw MandoManos.Fallo(texto: por) }
                desde = Date().addingTimeInterval(0.5)
            case .hacer(let accion):
                switch MandoReglas.revisar(accion, pantalla: pantalla, app: app, afuera: afuera, aprobada: aprobada) {
                case .prohibida(let por): throw MandoManos.Fallo(texto: por)
                case .pideSi(let pregunta, let llave):
                    preguntas += 1
                    guard preguntas <= 5, let app else { throw MandoManos.Fallo(texto: "Paré: no pude confirmar ese toque contigo.") }
                    guard await preguntar(pregunta, foto) else { throw MandoManos.Fallo(texto: "Sin tu sí no lo hago. Paré ahí.") }
                    guard sigue() else { throw CancellationError() }
                    estado = .trabaja("Vuelvo a \(app.nombre)")
                    aprobada = llave
                    if case .tocar(_, let y) = accion { pantallaDelSi = (pantalla, y) } else { pantallaDelSi = (pantalla, 0.5) }
                    try await volver(a: app, manos, sigue: sigue)
                    desde = Date().addingTimeInterval(0.8)
                case .permitida:
                    estado = .trabaja(Self.decir(accion))
                    aprobada = nil; intentos = 0
                    try await manos.hacer(accion, sobre: foto, sigue: {
                        guard sigue() else { return false }
                        // Un toque nunca cae en Alma: no puede darse el sí a sí misma.
                        switch accion {
                        case .abrir, .inicio, .esperar: return true
                        case .tocar, .deslizar, .escribir: return UIApplication.shared.applicationState == .background
                        }
                    })
                    switch accion {
                    case .abrir(let a): app = a; try await salir(sigue: sigue)
                    case .inicio: app = nil; try await salir(sigue: sigue)
                    default: break
                    }
                    hechas.append(accion)
                    hecho.append(Self.decir(accion))
                    // Una app recién abierta tarda más en pintarse que un botón en responder.
                    if case .abrir = accion { desde = Date().addingTimeInterval(1.5) } else { desde = Date().addingTimeInterval(0.8) }
                }
            }
        }
    }

    /// Una foto tomada después de `desde` (lo que había antes del último toque ya no vale) y lo que dice.
    private func mirar(_ manos: MandoManos, desde: Date) async throws -> (MandoManos.Foto?, MandoPantalla) {
        let tope = Date().addingTimeInterval(10)
        while Date() < tope {
            try Task.checkCancellation()
            if manos.lista, let foto = manos.foto, foto.cuando > desde, Date().timeIntervalSince(foto.cuando) < 2 {
                return (foto, try await Task.detached(priority: .userInitiated) { try MandoOjos.leer(foto.imagen) }.value)
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw MandoManos.Fallo(texto: "Dejé de ver la pantalla. Tenla prendida, derecha y con Wi-Fi.")
    }

    private func salir(sigue: @MainActor () -> Bool) async throws {
        for _ in 0..<40 {
            guard sigue() else { throw CancellationError() }
            if UIApplication.shared.applicationState == .background { salio = true; return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw MandoManos.Fallo(texto: "La app no pasó al frente. Prueba otra vez.")
    }

    private func volver(a app: MandoApp, _ manos: MandoManos, sigue: @escaping @MainActor () -> Bool) async throws {
        try await manos.hacer(.abrir(app), sobre: nil, sigue: sigue)
        try await salir(sigue: sigue)
    }

    // MARK: El sí
    private static let avisoDelSi = "alma.mando.si"
    private func preguntar(_ pregunta: String, _ foto: MandoManos.Foto?) async -> Bool {
        fotoDelSi = foto.map { UIImage(cgImage: $0.imagen) }
        salio = false  // Volver a Alma para contestar no es parar.
        estado = .pideSi(pregunta)
        // La isla ya alertó («Te toca a ti»). Si las Actividades en vivo están apagadas, una notificación; nunca las dos.
        if !islaDice {
            let aviso = UNMutableNotificationContent()
            // Sin el texto de la pantalla: el aviso se puede ver con el teléfono bloqueado.
            aviso.title = "Alma espera tu sí"
            aviso.body = "Vuelve a Alma para ver qué va a hacer."
            aviso.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.avisoDelSi, content: aviso, trigger: nil))
        }
        let tope = Task { [weak self] in
            try? await Task.sleep(for: .seconds(MandoReglas.segundosParaElSi))
            if !Task.isCancelled { self?.contestar(false) }
        }
        defer { tope.cancel(); fotoDelSi = nil }
        guard case .pideSi = estado else { return false }
        return await withCheckedContinuation { respuesta = $0 }
    }

    func contestar(_ si: Bool) { respuesta?.resume(returning: si); respuesta = nil }

    /// Volver a Alma mientras trabaja la detiene: es la forma más rápida de quitarle el teléfono de las manos.
    func volvioAlFrente() {
        if salio, case .trabaja = estado { parar("Paré porque volviste a Alma.") }
    }

    private static func decir(_ a: MandoAccion) -> String {
        switch a {
        case .abrir(let app): "Abro \(app.nombre)"
        case .inicio: "Vuelvo al inicio"
        case .tocar: "Toco la pantalla"
        case .deslizar: "Deslizo"
        case .escribir: "Escribo"
        case .esperar: "Espero"
        }
    }

    #if targetEnvironment(simulator)
    /// Solo en el simulador, para ver cada pantalla sin un iPhone conectado (capturas de la compilación).
    func escena(_ cual: String) {
        switch cual {
        case "lista": conexion = .ready
        case "trabaja": conexion = .ready; hecho = ["Abro Reloj", "Toco la pantalla"]; estado = .trabaja("Deslizo")
        case "si": conexion = .ready; estado = .pideSi("¿Toco «Enviar» en WhatsApp?")
        case "preparar": conexion = .connecting; conexion = .needsAction(.prepareServices)
        case "codigo": conexion = .pairing(code: "000000")
        default: break
        }
    }
    #endif
}
#endif
