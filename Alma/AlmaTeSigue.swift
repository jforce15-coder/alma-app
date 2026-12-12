import Combine
import UIKit

/// «Alma te sigue», el motor (Juan, 11-dic-2026; Hub specs/2026-12-11-alma-te-sigue). Junta la cámara (CamaraSeguimiento), el
/// seguimiento (SeguimientoReglas), la Cabeza de Alma (CabezaAlmaReglas) y el Servicio del estabilizador:
///   · Con el estabilizador conectado y Alma a la vista, la cámara sigue a la persona de enfrente, con o sin llamada (Juan,
///     11-dic-2026: «siempre que el estabilizador esté conectado»). El interruptor es «Seguirme» (el iconito de la cámara y
///     Wearables → Estabilizador), encendido de fábrica y recordado. Se apaga solo con el Modo de bajo consumo, con el
///     teléfono caliente, con Alma al fondo (iOS no deja la cámara) o con Calibrar abierto.
///   · La Cabeza de Alma va siempre, con o sin cámara: mientras Alma habla, el tilt al ritmo de la roca. Con seguimiento vuelve
///     al sujeto; sin seguimiento, vuelve al centro del usuario (el control de CentroReglas sigue mandando).
///   · Diez veces por segundo junta las dos cosas en una orden de velocidad (04·0C). Mientras sigue a alguien, el control del
///     centro del usuario espera; perdida la persona `Seguimiento.devolverTras` segundos, vuelve a mandar.
final class AlmaTeSigue: ObservableObject {
    static let shared = AlmaTeSigue()
    static let claveSeguirme = "estab_seguirme"

    @Published private(set) var seguirme = UserDefaults.standard.object(forKey: AlmaTeSigue.claveSeguirme) as? Bool ?? true
    /// Por qué la cámara está apagada (nil = encendida o por encender).
    @Published private(set) var porQueNo: String?

    private let camara = CamaraSeguimiento.shared
    private let servicio = EstabilizadorServicio.shared
    private var control = Seguimiento.Control()
    private let cabeza = CabezaAlma.Cabeza()
    private var reloj: Timer?
    private var ultimo: (r: Seguimiento.Recuadro?, campo: (ancho: Double, alto: Double), t: Double)?
    private var alFrente = UIApplication.shared.applicationState != .background
    private var subs = Set<AnyCancellable>()
    private var vueltas = 0
    private var sport = false

    private var ahora: Double { ProcessInfo.processInfo.systemUptime }

    private init() {
        camara.alNuevo = { [weak self] r, c, t in self?.ultimo = (r, c, t) }
        camara.alMedir = { [weak self] s in self?.servicio.nota(s) }
        // .receive(on:) deja que el valor nuevo ya esté puesto (@Published avisa antes de cambiar).
        servicio.$conectado.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.evaluar() }.store(in: &subs)
        servicio.$conPantalla.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.evaluar() }.store(in: &subs)
        let nc = NotificationCenter.default
        let avisos: [Notification.Name] = [UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification,
                                           UIApplication.willEnterForegroundNotification, .NSProcessInfoPowerStateDidChange,
                                           ProcessInfo.thermalStateDidChangeNotification, UIDevice.orientationDidChangeNotification]
        for a in avisos {
            nc.publisher(for: a).receive(on: DispatchQueue.main).sink { [weak self] n in
                guard let self else { return }
                if n.name == UIApplication.didEnterBackgroundNotification { self.alFrente = false }
                if n.name == UIApplication.didBecomeActiveNotification || n.name == UIApplication.willEnterForegroundNotification { self.alFrente = true }
                if n.name == UIDevice.orientationDidChangeNotification { self.mirarLado(); return }
                self.evaluar()
            }.store(in: &subs)
        }
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        mirarLado()
        evaluar()
    }

    /// El iconito, la hoja y Wearables: prender o apagar el seguimiento y la cámara (se recuerda).
    func ponerSeguirme(_ on: Bool) {
        seguirme = on
        UserDefaults.standard.set(on, forKey: Self.claveSeguirme)
        servicio.nota(on ? "Seguirme: encendido." : "Seguirme: apagado (la cámara se apaga; la cabeza de Alma sigue).")
        evaluar()
    }

    /// Decide si la cámara va y si el motor corre. Se llama en cada cambio (conexión, fondo, energía, calor, permiso).
    func evaluar() {
        let c = Seguimiento.Condiciones(conectado: servicio.estaConectado, interruptor: seguirme, alFrente: alFrente,
                                        bajoConsumo: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                        calor: ProcessInfo.processInfo.thermalState.rawValue,
                                        permiso: CamaraSeguimiento.leerPermiso(), pantallas: servicio.conPantalla)
        let no = Seguimiento.porQueNo(c)
        if no != porQueNo { porQueNo = no }
        // La cámara la comparte con los Gestos con la mano (GestosMano.swift): se pide y se suelta, no se apaga a la fuerza.
        if Seguimiento.encender(c) {
            if !(camara.siguiendo && camara.activa) { camara.usar(.seguir, true); if camara.activa { servicio.nota("Seguimiento: cámara encendida (modo mínimo).") } }
        } else if camara.siguiendo {
            camara.usar(.seguir, false)
            ultimo = nil
            servicio.nota("Seguimiento: apagado (" + (no ?? "") + ")" + (camara.activa ? "; la cámara sigue solo para los gestos." : "; cámara apagada."))
        }
        // El motor (la cabeza va siempre): con el estabilizador conectado y sin Calibrar abierto.
        let motor = servicio.estaConectado && !servicio.conPantalla
        if motor, reloj == nil {
            control = Seguimiento.Control(signoRumbo: servicio.signos.rumbo, signoAltura: servicio.signos.altura)
            vueltas = 0
            reloj = Timer.scheduledTimer(withTimeInterval: Seguimiento.cada, repeats: true) { [weak self] _ in self?.paso() }
        } else if !motor, reloj != nil {
            reloj?.invalidate(); reloj = nil
            if let o = control.parar() { servicio.velocidad(yaw: o.yaw, pitch: o.pitch) }
            cabeza.reiniciar()
        }
    }

    private func paso() {
        let t = ahora
        let voz = VozNativa.shared
        let habla = voz.estado == .hablando && voz.almaHabla
        let cab = cabeza.paso(t, nivel: Double(voz.nivel), habla: habla)
        // El recuadro de la cámara, si es reciente (la cámara manda ~12 por segundo).
        var r: Seguimiento.Recuadro?
        var campo = Seguimiento.campo(fovSensor: 60, largo: 352, corto: 288, vertical: true)
        if camara.activa, let u = ultimo, t - u.t <= 0.3 { r = u.r; campo = u.campo }
        let o = control.paso(r, campo: campo, cabeza: cab, t: t)
        // Mientras sigue a alguien, el centro del usuario espera; perdida la persona un rato, vuelve.
        if control.siguiendo(t) { servicio.esperarCentro(Seguimiento.cada * 3) }
        if let o { servicio.velocidad(yaw: o.yaw, pitch: o.pitch) }
        if control.vueltas != vueltas {
            vueltas = control.vueltas
            servicio.nota("Seguimiento: un eje iba al revés; Alma lo aprendió.")
        }
        if control.sport != sport {
            sport = control.sport
            servicio.nota(sport ? "Seguimiento: te mueves rápido, Sport." : "Seguimiento: más calmo, normal.")
        }
    }

    private func mirarLado() {
        let l: Seguimiento.Lado
        switch UIDevice.current.orientation {
        case .portrait: l = .vertical
        case .portraitUpsideDown: l = .verticalAlReves
        case .landscapeLeft: l = .horizontalIzquierda
        case .landscapeRight: l = .horizontalDerecha
        default: return   // boca arriba, boca abajo o sin saber: se queda como estaba
        }
        camara.ponerLado(l)
    }
}
