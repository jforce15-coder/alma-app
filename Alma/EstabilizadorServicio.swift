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
///     esté puesto el bloqueo de rotación (requestGeometryUpdate). Así el Giro del inicio y del Tablero lo nota, sin la
///     animación de iOS: pasa por el Giro sin cortes de GiroVista.swift como cualquier giro.
///   · Botones: gatillo ×2 centra, M ×3 reposo (lo mismo que Mimo). Lo hace el estabilizador solo; la app solo lo manda si la
///     segunda prueba muestra que con Mimo cerrada no lo hace (`Estab.laAppLoManda`, hoy vacío; `Estab.mapaBotones`, hoy vacío).
/// Solo con un Osmo guardado: el explorador lo guarda al encontrar el canal de DJI (solo lo abre el administrador principal).
/// Se conecta con Alma abierta; al irse Alma al fondo con el teléfono desbloqueado (otra app, quizá Mimo) suelta el
/// estabilizador a los 12 s; con el teléfono bloqueado sigue hasta dormirlo y luego lo suelta. Mientras el explorador está
/// abierto, se hace a un lado (pausar/seguir) para no pelear por la conexión.
/// Calibración (Juan, 11-dic-2026; Nivelador.swift y NiveladorReglas.swift): con el nivelador guardado, el reposo y el giro
/// miran la actitud del estabilizador desde su cero calibrado, y el Sport descuenta el ruido quieto del acelerómetro.
/// Es de la app: no le manda nada al estabilizador. «Centrar» sigue siendo el recentrado de DJI (04·4C 01 01).
/// El centro del usuario (Juan, 11-dic-2026; CentroReglas.swift): con «Mantener mi centro» encendido y un centro definido,
/// mientras Alma está abierta la pantalla no se cae ni se va para los lados: la postura del iPhone (CoreMotion, z hacia
/// arriba) se compara con el centro y Alma corrige con 04·14 relativo (zona muerta, 30°/s como mucho; espera si lo mueven
/// con la mano). Al conectar: Centrar, mide el frente de fábrica, repite el nivel fino del roll y vuelve al centro guardado.
/// Doble presión del gatillo = nuevo centro donde miraba justo antes de la primera presión (búfer de postura): por el bit
/// de 04·57 cuando se sepa (`Estab.mapaBotones`), y mientras tanto por el salto del recentrado de fábrica. También «Nuevo
/// centro» en la pantalla y con Siri («Nuevo centro en Alma», IntentsAlma.swift).
/// Alma te sigue (Juan, 11-dic-2026; AlmaTeSigue.swift): la cámara sigue a la persona y la Cabeza de Alma asiente mientras
/// habla, con la orden de velocidad (04·0C, `velocidad`). Mientras sigue a alguien, el control del centro espera
/// (`esperarCentro`); perdida la persona, vuelve a llevar la pantalla al centro del usuario.
final class EstabilizadorServicio: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = EstabilizadorServicio()
    static let claveId = "estab_id"
    static let claveActivo = "estab_servicio"
    static let claveCalibracion = "estab_calibracion"
    static let claveCentro = "estab_centro"
    static let claveMantener = "estab_mantener"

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
    @Published private(set) var centroGuardado: Centro.Guardado? = Centro.leer(UserDefaults.standard.data(forKey: EstabilizadorServicio.claveCentro))
    @Published private(set) var mantener = UserDefaults.standard.object(forKey: EstabilizadorServicio.claveMantener) as? Bool ?? true
    /// Hacia dónde mira la pantalla (se publica cuando cambia más de medio grado) y cuánto le falta para el centro.
    @Published private(set) var postura: Centro.Postura?
    @Published private(set) var lejos: Double?
    /// Calibrar o «Definir mi centro» abiertos (ellos mueven el estabilizador: Alma te sigue espera).
    @Published private(set) var conPantalla = false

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
    private var control = Centro.Control()
    private var bufer = Centro.Bufer()
    private var salto = Centro.Salto()
    private var centro: Centro.Postura?       // el centro en el marco de esta sesión del sensor
    private var frente: Centro.Postura?       // el centro de fábrica, medido después de Centrar
    private var ultimaPostura: (t: Double, p: Centro.Postura)?
    private var pantallas = 0                 // Calibrar o «Definir mi centro» abiertas: ellas mandan, el control espera

    private static let fff0 = CBUUID(string: Estab.servicio)
    private static let fff4 = CBUUID(string: Estab.escucha)
    private static let fff5 = CBUUID(string: Estab.escribe)

    private override init() {
        super.init()
        activo = UserDefaults.standard.object(forKey: Self.claveActivo) as? Bool ?? true
        control = Centro.Control(signoRumbo: calibracion?.signoRumbo ?? 1, signoAltura: calibracion?.signoAltura ?? 1)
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
        // Los signos que midió el barrido: el control empieza sabiendo hacia dónde responde cada eje.
        control = Centro.Control(signoRumbo: c.signoRumbo ?? control.signoRumbo, signoAltura: c.signoAltura ?? control.signoAltura)
        nota("Calibrado: " + Nivelador.resumen(c) + ".")
    }

    func borrarCalibracion() {
        calibracion = nil
        UserDefaults.standard.removeObject(forKey: Self.claveCalibracion)
        nota("Calibración borrada: vuelve al cero de fábrica.")
    }

    // MARK: - El centro del usuario

    var conCentro: Bool { centro != nil }
    /// El centro en el marco de esta sesión del sensor (para dibujar hacia dónde está).
    var centroSesion: Centro.Postura? { centro }

    func ponerMantener(_ on: Bool) {
        mantener = on
        UserDefaults.standard.set(on, forKey: Self.claveMantener)
        if on, conectado, centro == nil { centrarYVolver() }
        nota(on ? "Mantener mi centro: encendido." : "Mantener mi centro: apagado.")
    }

    /// «Este es mi centro» o «Nuevo centro» (pantalla, Siri): donde mira la pantalla ahora.
    func nuevoCentroAhora(por: String) {
        guard let p = ultimaPostura?.p ?? postura else { nota(por + ": no sé hacia dónde mira la pantalla (¿Alma abierta?)."); return }
        fijarCentro(p, por: por)
    }

    private func fijarCentro(_ p: Centro.Postura, por: String, esperar: Double = 0) {
        centro = p
        let g = Centro.guardar(p, frente: frente, fecha: Date().timeIntervalSince1970)
        centroGuardado = g
        if let d = Centro.codificar(g) { UserDefaults.standard.set(d, forKey: Self.claveCentro) }
        control.reanudar(desde: ahora + esperar)
        nota(por + ": nuevo centro (" + Centro.texto(g) + ").")
    }

    func borrarCentro() {
        centro = nil
        centroGuardado = nil
        lejos = nil
        UserDefaults.standard.removeObject(forKey: Self.claveCentro)
        nota("Centro borrado.")
    }

    /// Las pantallas de Calibrar y «Definir mi centro» mueven el estabilizador ellas: mientras estén abiertas, el control espera.
    func usarPantalla(_ on: Bool) {
        pantallas = max(0, pantallas + (on ? 1 : -1))
        if conPantalla != (pantallas > 0) { conPantalla = pantallas > 0 }
        if on, !movimiento.isDeviceMotionActive { empezarMovimiento() }
        if !on, pantallas == 0, !conectado { movimiento.stopDeviceMotionUpdates() }
    }

    /// Un giro desde una pantalla (04·14 en grados; relativo salvo que se diga otro modo). Cuenta como orden de Alma.
    func girar(yaw: Double = 0, pitch: Double = 0, roll: Double = 0, tiempo: Double, modo: Estab.Modo = .relativo, por: String,
               callado: Bool = false) {
        control.mandado(t: ahora, tiempo: tiempo)
        mandar(Estab.girar(yaw: Int((yaw * 10).rounded()), pitch: Int((pitch * 10).rounded()), roll: Int((roll * 10).rounded()),
                           tiempo: Int((tiempo * 10).rounded()), modo: modo), por, callado: callado)
    }

    /// Las flechas de «Definir mi centro»: el usuario apunta; el control espera como si lo movieran con la mano.
    func empujar(yaw: Double, pitch: Double) {
        control.pausar(hasta: ahora + Centro.pausaMano)
        girar(yaw: yaw, pitch: pitch, tiempo: 0.4, por: "Flechas", callado: true)
    }

    /// Centrar (04·4C 01 01, el recentrado de DJI). Cuenta como orden de Alma: su salto no es una doble presión.
    func centrar(por: String) {
        control.mandado(t: ahora, tiempo: 1.5)
        mandar(Estab.Orden.centrar.paquete(seq: seq), por)
        // Después de centrar mira al frente de fábrica: se mide (el centro se guarda desde ahí).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self, self.conectado, let p = self.ultimaPostura?.p else { return }
            self.frente = p
        }
    }

    /// La autocalibración de DJI (04·08): solo si la segunda prueba la confirmó (`Estab.autocalibracionProbada`).
    @discardableResult
    func autocalibrar() -> Bool {
        guard Estab.autocalibracionProbada else { return false }
        control.mandado(t: ahora, tiempo: 10)
        mandar(Estab.Orden.calibrar.paquete(seq: seq), "Autocalibración (04·08).")
        return true
    }

    var estaConectado: Bool { conectado && escribir != nil }

    // MARK: - Alma te sigue (AlmaTeSigue.swift)

    /// Los signos que midió la calibración (o aprendió el control del centro): cómo responde la pantalla a yaw + y pitch +.
    var signos: (rumbo: Double, altura: Double) { (control.signoRumbo, control.signoAltura) }

    /// Mientras el seguimiento tiene a una persona, el control del centro del usuario espera.
    func esperarCentro(_ segundos: Double) { control.pausar(hasta: ahora + segundos) }

    /// El seguimiento y la cabeza de Alma: girar a esa velocidad (grados por segundo; 0 y 0 = quieto). Es una orden de Alma:
    /// el control del centro no la toma por la mano ni por el salto del recentrado.
    func velocidad(yaw: Double, pitch: Double) {
        let t = ahora
        control.mandado(t: t, tiempo: 0.2)
        if yaw != 0 || pitch != 0 { reposo.uso(t: t) }
        mandar(Estab.girar(yaw: Int((yaw * 10).rounded()), pitch: Int((pitch * 10).rounded()), tiempo: 5, modo: .velocidad),
               "Seguimiento", callado: true)
    }

    /// Al conectar (o al encender «Mantener»): Centrar, medir el frente, repetir el nivel fino y volver al centro guardado.
    private func centrarYVolver() {
        guard mantener, pantallas == 0 else { return }
        centrar(por: "Al conectar: centrar para medir el frente.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
            guard let self, self.conectado else { return }
            if let r = self.calibracion?.rollAjuste, abs(r) >= 0.25 {
                self.girar(roll: r, tiempo: 0.8, modo: .relativoConRoll, por: "Nivel fino guardado: " + Nivelador.grados(r) + " de roll.")
            }
            if let g = self.centroGuardado, let a = self.ultimaPostura?.p {
                self.centro = Centro.aplicar(g, frente: self.frente, actual: a)
                self.control.reanudar(desde: self.ahora + 1)
                self.nota("Vuelve a tu centro (" + Centro.texto(g) + ").")
            }
        }
    }

    /// Cada muestra del sensor: el búfer, la mano, el salto de la doble presión y el control.
    private func sentir(_ m: CMDeviceMotion, t: Double) {
        let r = m.attitude.rotationMatrix
        guard let p = Centro.postura(m31: r.m31, m32: r.m32, m33: r.m33) else { ultimaPostura = nil; return }
        let antes = ultimaPostura
        ultimaPostura = (t, p)
        bufer.meter(p, t: t)
        if postura.map({ Centro.distancia($0, p) > 0.5 }) ?? true { postura = p }
        if let a = antes, t > a.t { control.movimiento(Centro.distancia(p, a.p) / (t - a.t), t: t) }
        // Sin el bit del gatillo: la doble presión se ve por el salto del recentrado de fábrica.
        if Estab.mapaBotones[.gatillo] == nil, mantener,
           let t0 = salto.medir(p, t: t, nuestro: control.nuestro(t), frente: frente),
           let antesDe = bufer.antes(de: t0 - Centro.antesDelSalto) {
            fijarCentro(antesDe, por: "Doble presión (por el salto)")
        }
        guard let c = centro else { lejos = nil; return }
        let d = Centro.distancia(c, p)
        if lejos.map({ abs($0 - d) > 0.5 }) ?? true { lejos = d }
        guard mantener, pantallas == 0, conectado, Estab.despierto(actitud.map { Nivelador.corregida($0, calibracion) }) != false,
              let o = control.paso(centro: c, actual: p, t: t) else { return }
        reposo.uso(t: t)
        mandar(Estab.girar(yaw: Int((o.yaw * 10).rounded()), pitch: Int((o.pitch * 10).rounded()), tiempo: Int((o.tiempo * 10).rounded()),
                           modo: .relativo), String(format: "Vuelve a tu centro (%.0f°).", d), callado: true)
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
            if let g = tq.revisar(t: t) { gesto(b, g, primero: tq.primero) }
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
            if let g = tq.revisar(t: t) { gesto(b, g, primero: tq.primero) }
            if let g = tq.cambia(ap, t: t) { gesto(b, g, primero: tq.primero) }
            toques[b] = tq
        }
    }

    private func gesto(_ b: Estab.Boton, _ g: Estab.Gesto, primero: Double) {
        reposo.uso(t: ahora)
        // Doble presión del gatillo con un centro: el nuevo centro es donde miraba antes de la primera presión. El
        // estabilizador igual salta a su centro de fábrica: se deja terminar ese salto y Alma vuelve ahí.
        if b == .gatillo, g == .toques(2), mantener, let p = bufer.antes(de: primero - 0.05) {
            fijarCentro(p, por: "Gatillo ×2", esperar: Centro.esperaFabrica)
            return
        }
        guard let a = Estab.accion(b, g) else { return }
        let que = b.rawValue + (g == .toques(2) ? " ×2" : g == .toques(3) ? " ×3" : " ×2 y mantener")
        guard Estab.laAppLoManda.contains(a), let paq = Estab.paquete(a, seq: seq) else {
            nota(que + ": lo hace el estabilizador solo (" + a.rawValue + ").")
            return
        }
        mandar(paq, que + ": Alma manda «" + a.rawValue + "».")
    }

    private func empezarMovimiento() {
        guard conectado || pantallas > 0, !alFondo, movimiento.isDeviceMotionAvailable, !movimiento.isDeviceMotionActive else { return }
        // 20 por segundo y con la z hacia arriba: la postura de la pantalla (el centro) y el salto de la doble presión.
        // Un marco nuevo cada vez: el centro de la sesión se vuelve a medir (centrarYVolver) y el búfer empieza vacío.
        movimiento.deviceMotionUpdateInterval = 0.05
        let marcos = CMMotionManager.availableAttitudeReferenceFrames()
        let marco: CMAttitudeReferenceFrame = marcos.contains(.xArbitraryCorrectedZVertical) ? .xArbitraryCorrectedZVertical : .xArbitraryZVertical
        bufer.vaciar(); ultimaPostura = nil; salto = Centro.Salto(); frente = nil
        if centro != nil, conectado { centro = nil; DispatchQueue.main.async { [weak self] in self?.centrarYVolver() } }
        movimiento.startDeviceMotionUpdates(using: marco, to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let t = self.ahora
            self.sentir(m, t: t)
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

    private func mandar(_ b: [UInt8], _ por: String, callado: Bool = false) {
        guard let p = osmo, let ch = escribir, p.state == .connected else { if !callado { nota(por + " (sin conexión)") }; return }
        let tipo: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        // El FFF5 del Osmo espera pedazos de 20 bytes o menos (hackathon_sciencespo_2026, osmo_ble.py).
        for pedazo in Estab.pedazos(b, de: min(20, p.maximumWriteValueLength(for: tipo))) { p.writeValue(Data(pedazo), for: ch, type: tipo) }
        seq = Estab.siguiente(seq)
        if !callado { nota(por) }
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
        DispatchQueue.main.async { AlmaTeSigue.shared.evaluar(); GestosMano.shared.evaluar() }   // Alma te sigue y los gestos arrancan con el primer estabilizador
        empezarMovimiento()
        if mantener, centroGuardado != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.centrarYVolver() } }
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
