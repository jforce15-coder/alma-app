import UIKit

/// Quien vigila la batería y la señal para la isla de la página (Hub Decisión 157; la regla: IslaAparatoReglas). Un solo
/// dueño: escucha a UIDevice (batería) y a Senal (la conexión) y, cuando cambia algo que se ve, avisa al Puente, que llama a
/// AlmaIsla.aparato en la página a la vista. Sin sondeo: un solo reloj de una vez cuando un corte o un cambio de red deja
/// de ser reciente (para subir otra vez de nivel). Al volver la app al frente manda lo de ahora (en el fondo iOS no avisa).
final class IslaAparato {
    static let shared = IslaAparato()
    static let cambio = Notification.Name("alma.isla.aparato")

    private var ultimo: IslaAparatoReglas.Paquete?
    private var reloj: Timer?

    private init() {
        // La batería se vigila mientras la app vive (el Modo calle ya no la apaga al salir: ModoCalle.swift).
        UIDevice.current.isBatteryMonitoringEnabled = true
        let nc = NotificationCenter.default
        for n in [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification, Senal.cambio] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.avisar() }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.avisar(forzar: true) }
    }

    /// El paquete de ahora (nil si iOS aún no da la batería).
    func paquete(ahora: Date = Date()) -> IslaAparatoReglas.Paquete? {
        let s = Senal.shared, R = IslaAparatoReglas.self
        let nivel = R.senalNivel(hayRed: s.hayRed,
                                 conCortes: R.reciente(s.ultimoCorte, ahora: ahora, dura: R.corteSeg),
                                 limitada: s.limitada,
                                 recienVolvio: R.reciente(s.volvioRed, ahora: ahora, dura: R.estableSeg))
        let e = UIDevice.current.batteryState
        return R.paquete(nivel: UIDevice.current.batteryLevel, cargando: e == .charging || e == .full, senal: nivel)
    }

    /// Manda el paquete si cambió (forzar: la página acaba de cargar y lo pidió).
    func avisar(forzar: Bool = false) {
        let ahora = Date(), p = paquete(ahora: ahora), R = IslaAparatoReglas.self
        // un solo reloj: cuando el corte o el cambio de red deja de ser reciente, el nivel sube solo
        reloj?.invalidate(); reloj = nil
        let falta = [R.faltan(Senal.shared.ultimoCorte, ahora: ahora, dura: R.corteSeg), R.faltan(Senal.shared.volvioRed, ahora: ahora, dura: R.estableSeg)].compactMap { $0 }.min()
        if let f = falta { reloj = Timer.scheduledTimer(withTimeInterval: f + 0.1, repeats: false) { [weak self] _ in self?.avisar() } }
        guard R.debeMandar(ultimo, p, forzar: forzar), let p else { return }
        ultimo = p
        NotificationCenter.default.post(name: IslaAparato.cambio, object: p.dic)
    }
}
