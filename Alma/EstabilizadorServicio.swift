import CoreBluetooth
import CoreMotion
import UIKit

/// Servicio del estabilizador (Juan, 11-dic-2026, fase 1b): no solo la pantalla del explorador. Con el DJI Osmo Mobile 3
/// encendido y conectado (y Mimo cerrada), la app aplica sola las reglas de EstabilizadorReglas.swift:
///   · Reposo automático: `Estab.Reposo.tras` (10 min de fábrica) sin uso → 04·0D b5 2a (dormir; la orden alterna, por eso
///     solo se manda si la actitud dice que está despierto). Uso = el iPhone se mueve, el estabilizador gira más de 5°, o un botón.
///   · Modo Sport automático: mucho movimiento del iPhone (acelerómetro, con histéresis) → Sport; calmo → como estaba. No hay
///     bytes públicos de Sport (`Estab.comandoSport` = nil): por ahora decide y lo anota, sin mandar nada.
///   · Vertical ↔ horizontal (M ×2): si el iPhone y el estabilizador dicen los dos que giró, la pantalla de Alma gira aunque
///     esté puesto el bloqueo de rotación (requestGeometryUpdate). Así el Giro del inicio y del Tablero lo nota.
///   · Botones: gatillo ×2 centra, M ×3 reposo (lo mismo que Mimo). Lo hace el estabilizador solo; la app solo lo manda si la
///     segunda prueba muestra que con Mimo cerrada no lo hace (`Estab.laAppLoManda`, hoy vacío; `Estab.mapaBotones`, hoy vacío).
/// Solo con un Osmo guardado: el explorador lo guarda al encontrar el canal de DJI (solo lo abre el administrador principal).
/// Se conecta con Alma abierta; al irse Alma al fondo con el teléfono desbloqueado (otra app, quizá Mimo) suelta el
/// estabilizador a los 12 s; con el teléfono bloqueado sigue hasta dormirlo y luego lo suelta. Mientras el explorador está
/// abierto, se hace a un lado (pausar/seguir) para no pelear por la conexión.
/// Calibración (Juan, 11-dic-2026; Nivelador.swift y NiveladorReglas.swift): con el nivelador guardado, el reposo y el giro
/// miran la actitud del estabilizador desde su cero calibrado, y el Sport descuenta el ruido quieto del acelerómetro.
/// Es de la app: no le manda nada al estabilizador. «Centrar» sigue siendo el recentrado de DJI (04·4C 01 01).
final class EstabilizadorServicio: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = EstabilizadorServicio()
    static let claveId = "estab_id"
    static let claveActivo = "estab_servicio"
    static let claveCalibracion = "estab_calibracion"

    static var hayGuardado: Bool { UserDefaults.standard.string(forKey: claveId) != nil }

    /// El explorador guarda el Osmo que respondió con el canal de DJI.
    static func recordar(_ id: UUID) {
        guard UserDefaults.standard.string(forKey: claveId) != id.uuidString else { return }
        UserDefaults.standard.set(id.uuidString, forKey: claveId)
        shared.nota("Estabilizador guardado: Alma lo busca sola desde ahora.")
    }

    @Published private(set) var activo = true
    @Published private(set) var conectado = false
    @Published private(set) var pausado = false
    @Published private(set) var actitud: Estab.Actitud?
    @Published private(set) var sport = false
    @Published private(set) var notas: [String] = []
    @Published private(set) var calibracion: Nivelador.Calibracion? = Nivelador.leer(UserDefaults.standard.data(forKey: EstabilizadorServicio.claveCalibracion))

    private var central: CBCentralManager?
    private var osmo: CBPeripheral?
    private var escribir: CBCharacteristic?
    private var lector = Estab.Lector()
    private var seq: UInt16 = 1
    private let movimiento = CMMotionManager()
    private var reglaSport = Estab.Sport()
    private var reposo = Estab.Reposo(t: ProcessInfo.processInfo.systemUptime)
    private var orientacion = Estab.Orientacion()
    private var toques: [Estab.Boton: Estab.Toques] = [:]
    private var ultimosBotones: [UInt8] = []
    private var reloj: Timer?
    private var soltarAlFondo: DispatchWorkItem?
    private var alFondo = false

    private static let fff0 = CBUUID(string: Estab.servicio)
    private static let fff4 = CBUUID(string: Estab.escucha)
    private static let fff5 = CBUUID(string: Estab.escribe)

    private override init() {
        super.init()
        activo = UserDefaults.standard.object(forKey: Self.claveActivo) as? Bool ?? true
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.alFrente() }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.alIrseAlFondo() }
        arrancar()
    }

    private var ahora: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: - Lo que piden el explorador y la app

    func ponerActivo(_ on: Bool) {
        activo = on
        UserDefaults.standard.set(on, forKey: Self.claveActivo)
        if on { nota("Servicio encendido."); arrancar() } else { nota("Servicio apagado."); soltar() }
    }

    /// El nivelador guarda la calibración (Aceptar). Solo en este iPhone.
    func guardar(_ c: Nivelador.Calibracion) {
        calibracion = c
        if let d = Nivelador.codificar(c) { UserDefaults.standard.set(d, forKey: Self.claveCalibracion) }
        nota("Calibrado: " + Nivelador.resumen(c) + ".")
    }

    func borrarCalibracion() {
        calibracion = nil
        UserDefaults.standard.removeObject(forKey: Self.claveCalibracion)
        nota("Calibración borrada: vuelve al cero de fábrica.")
    }

    /// El explorador se abre: el servicio suelta la conexión hasta que se cierre.
    func pausar() {
        pausado = true
        soltar()
    }

    func seguir() {
        pausado = false
        arrancar()
    }

    func arrancar() {
        guard activo, !pausado, Self.hayGuardado, !alFondo else { return }
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }   // su propio gestor: no toca el del anillo
        else { conectar() }
    }

    private func conectar() {
        guard let c = central, c.state == .poweredOn, osmo == nil,
              let s = UserDefaults.standard.string(forKey: Self.claveId), let id = UUID(uuidString: s) else { return }
        guard let p = c.retrievePeripherals(withIdentifiers: [id]).first else { return }
        osmo = p
        p.delegate = self
        // Sin tiempo límite: iOS lo conecta cuando el estabilizador está encendido y libre (con Mimo cerrada).
        c.connect(p, options: nil)
    }

    private func soltar() {
        soltarAlFondo?.cancel()
        parar()
        if let p = osmo { central?.cancelPeripheralConnection(p) }
        osmo = nil
        escribir = nil
        conectado = false
    }

    private func alFrente() {
        alFondo = false
        soltarAlFondo?.cancel()
        if conectado { empezarMovimiento() } else { arrancar() }
    }

    /// Al fondo: con el teléfono desbloqueado (otra app, quizá Mimo) se suelta a los 12 s; bloqueado, sigue para el reposo.
    private func alIrseAlFondo() {
        alFondo = true
        movimiento.stopDeviceMotionUpdates()
        guard osmo != nil else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.alFondo else { return }
            if UIApplication.shared.isProtectedDataAvailable { self.nota("Alma se fue al fondo: suelta el estabilizador (para Mimo)."); self.soltar() }
        }
        soltarAlFondo = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: w)
    }

    // MARK: - Las reglas

    private func revisar() {
        let t = ahora
        for (b, var tq) in toques {
            if let g = tq.revisar(t: t) { gesto(b, g) }
            toques[b] = tq
        }
        if reposo.toca(t: t, despierto: Estab.despierto(actitud.map { Nivelador.corregida($0, calibracion) })) {
            mandar(Estab.Orden.dormirAlterna.paquete(seq: seq), "\(Int(Estab.Reposo.tras / 60)) min sin uso: a dormir (04·0D).")
            // Bloqueado y ya dormido: se suelta para no gastar batería; al volver a Alma se conecta otra vez.
            if alFondo { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.soltar() } }
        }
    }

    private func botones(_ d: [UInt8]) {
        let t = ahora
        for (b, bit) in Estab.mapaBotones {
            guard let ap = Estab.apretado(d, bit) else { continue }
            var tq = toques[b] ?? Estab.Toques()
            if let g = tq.revisar(t: t) { gesto(b, g) }
            if let g = tq.cambia(ap, t: t) { gesto(b, g) }
            toques[b] = tq
        }
    }

    private func gesto(_ b: Estab.Boton, _ g: Estab.Gesto) {
        reposo.uso(t: ahora)
        guard let a = Estab.accion(b, g) else { return }
        let que = b.rawValue + (g == .toques(2) ? " ×2" : g == .toques(3) ? " ×3" : " ×2 y mantener")
        guard Estab.laAppLoManda.contains(a), let paq = Estab.paquete(a, seq: seq) else {
            nota(que + ": lo hace el estabilizador solo (" + a.rawValue + ").")
            return
        }
        mandar(paq, que + ": Alma manda «" + a.rawValue + "».")
    }

    private func empezarMovimiento() {
        guard conectado, !alFondo, movimiento.isDeviceMotionAvailable, !movimiento.isDeviceMotionActive else { return }
        movimiento.deviceMotionUpdateInterval = 0.1
        movimiento.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let t = self.ahora
            let u = m.userAcceleration
            let g = (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot()
            if g > 0.08 { self.reposo.uso(t: t) }
            if let c = self.reglaSport.medir(Nivelador.sinRuido(g, self.calibracion), t: t) { self.cambiarSport(c) }
            if let l = self.orientacion.medir(gx: m.gravity.x, gy: m.gravity.y, t: t) { self.girarPantalla(l) }
        }
    }

    private func parar() {
        movimiento.stopDeviceMotionUpdates()
        reloj?.invalidate()
        reloj = nil
    }

    private func cambiarSport(_ c: Estab.Sport.Cambio) {
        sport = c == .entrar
        guard let paq = Estab.comandoSport else {
            nota(c == .entrar ? "Mucho movimiento: pasaría a Sport (todavía no hay comando)." : "Se calmó: volvería a como estaba.")
            return
        }
        mandar(paq, c == .entrar ? "Mucho movimiento: Sport." : "Se calmó: como estaba.")
    }

    /// M ×2 (o el estabilizador giró el teléfono): la pantalla de Alma gira también, aunque esté el bloqueo de rotación.
    private func girarPantalla(_ l: Estab.Lado) {
        let gimbal = Estab.horizontal(actitud.map { Nivelador.corregida($0, calibracion) })
        guard Estab.girarPantalla(lado: l, estabilizador: gimbal) else {
            if gimbal != nil { nota("El iPhone quedó " + l.texto + " y el estabilizador no: la pantalla no se fuerza.") }
            return
        }
        guard UIDevice.current.userInterfaceIdiom == .phone, UIApplication.shared.applicationState == .active,
              let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
        let m: UIInterfaceOrientationMask
        switch l {
        case .vertical: m = .portrait
        case .horizontalDerecha: m = .landscapeRight
        case .horizontalIzquierda: m = .landscapeLeft
        }
        escena.requestGeometryUpdate(.iOS(interfaceOrientations: m)) { _ in }
        nota("Quedó " + l.texto + ": la pantalla de Alma también.")
    }

    private func mandar(_ b: [UInt8], _ por: String) {
        guard let p = osmo, let ch = escribir, p.state == .connected else { nota(por + " (sin conexión)"); return }
        let tipo: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        // El FFF5 del Osmo espera pedazos de 20 bytes o menos (hackathon_sciencespo_2026, osmo_ble.py).
        for pedazo in Estab.pedazos(b, de: min(20, p.maximumWriteValueLength(for: tipo))) { p.writeValue(Data(pedazo), for: ch, type: tipo) }
        seq = Estab.siguiente(seq)
        nota(por)
    }

    func nota(_ s: String) {
        notas.insert(String(DiagAnillo.reloj.string(from: Date()).prefix(5)) + " · " + s, at: 0)
        if notas.count > 30 { notas.removeLast(notas.count - 30) }
    }

    // MARK: - Bluetooth

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { conectar() } else { osmo = nil; escribir = nil; conectado = false; parar() }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard p == osmo else { return }
        p.discoverServices([Self.fff0])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p == osmo else { return }
        osmo = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.arrancar() }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == osmo else { return }
        if conectado { nota("Se desconectó el estabilizador.") }
        conectado = false
        escribir = nil
        parar()
        osmo = nil
        // Se queda esperando a que vuelva (apagado, lejos o tomado por Mimo).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.arrancar() }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.fff0 }) else { return }
        p.discoverCharacteristics([Self.fff4, Self.fff5], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            if ch.uuid == Self.fff4 { p.setNotifyValue(true, for: ch) }
            if ch.uuid == Self.fff5 { escribir = ch }
        }
        guard escribir != nil else { return }
        conectado = true
        lector = Estab.Lector()
        reposo.uso(t: ahora)
        nota("Conectado con el estabilizador.")
        empezarMovimiento()
        reloj?.invalidate()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.revisar() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard ch.uuid == Self.fff4, let v = ch.value else { return }
        let t = ahora
        for paq in lector.meter([UInt8](v)) {
            if let a = Estab.actitud(paq) { actitud = a; reposo.actitud(a, t: t) }
            if Estab.esBotones(paq), paq.datos != ultimosBotones { ultimosBotones = paq.datos; botones(paq.datos) }
        }
        // Con el teléfono bloqueado el reloj no corre: el reposo se revisa también con cada paquete.
        if alFondo { revisar() }
    }
}
