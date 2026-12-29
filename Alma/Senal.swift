import Foundation
import Network

/// La señal de internet del teléfono (Hub #657): la vigila todo el tiempo para que la voz de respaldo de Alma entre solo
/// cuando hay problemas de conexión y salga sola cuando la señal vuelve (RespaldoReglas.swift).
/// Lo que se pide sin internet lo guarda PedidosGuardados, que pregunta al volver la señal.
final class Senal {
    static let shared = Senal()
    static let cambio = Notification.Name("alma.senal.cambio")

    /// ¿Hay camino a internet? (Lo que dice iOS; si hay camino pero no alcanza, lo dicen los cortes de la voz.)
    private(set) var hayRed = true
    /// Desde cuándo hay señal sin cortes (nil: ahora no hay).
    private(set) var buenaDesde: Date? = Date()

    /// Cuándo cambió la red por última vez (se fue, volvió o pasó de Wi-Fi a datos): un corte de la voz pegado a esto es
    /// del cambio, no de la señal (LlamadaContinua.corteDeCambio, guardia 5-dic-2026).
    private(set) var cambioRed: Date?
    /// De qué a qué cambió la red esa vez (solo el tipo: wifi, datos, otra o «sin red»). Guardia 16-dic-2026 (Hub #1526,
    /// parte 4; conv_3601ma03fdqve5ws10qy6pzjntra): el corte (error 57) vino de un cambio de red que no quedaba en los pasos.
    private(set) var cambioRedDe: (antes: String, despues: String)?
    /// Se avisa cada vez que cambia el tipo de red (VozNativa lo anota en los pasos de la llamada).
    static let cambioTipo = Notification.Name("alma.senal.tipo")
    /// «wifi → datos» del último cambio ("" si no hubo).
    var textoCambioRed: String { cambioRedDe.map { $0.antes + " → " + $0.despues } ?? "" }
    private var interfaz: String?   // nil: todavía no llega la primera lectura (abrir la app no es un cambio)
    /// La conexión es limitada (modo de datos bajos): la señal de la isla baja a 1 (Hub Decisión 157). Los datos del celular
    /// solos no cuentan: iOS los marca «caros» siempre, aunque la señal sea buena.
    private(set) var limitada = false
    /// Cuándo volvió el internet por última vez: la señal de la isla se ve en 2 hasta que está estable.
    private(set) var volvioRed: Date?
    /// El último corte de la voz con internet (anotarCorte): un minuto después, la señal de la isla vuelve a subir.
    private(set) var ultimoCorte: Date?

    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] p in
            let hay = p.status == .satisfied
            let i = !hay ? "" : p.usesInterfaceType(.wifi) ? "wifi" : p.usesInterfaceType(.cellular) ? "datos" : "otra"
            let lim = hay && p.isConstrained
            DispatchQueue.main.async {
                guard let self else { return }
                let cambio = self.interfaz != nil && self.interfaz != i
                if let antes = self.interfaz, antes != i {
                    self.cambioRed = Date(); self.cambioRedDe = (antes.isEmpty ? "sin red" : antes, i.isEmpty ? "sin red" : i)
                    NotificationCenter.default.post(name: Senal.cambioTipo, object: nil)
                }
                self.interfaz = i
                let limCambio = lim != self.limitada
                self.limitada = lim
                // la isla (IslaAparato) también quiere saber si cambió la red o si quedó limitada (Hub Decisión 157)
                guard hay != self.hayRed else { if cambio || limCambio { NotificationCenter.default.post(name: Senal.cambio, object: nil) }; return }
                self.hayRed = hay; self.buenaDesde = hay ? Date() : nil
                if hay { self.volvioRed = Date() }
                NotificationCenter.default.post(name: Senal.cambio, object: nil)
                if hay { self.limiteDicho = false; PedidosGuardados.shared.hayRed() } else { PedidosGuardados.shared.seFue() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "alma.senal"))
    }

    /// Se empieza a vigilar al abrir la app (la primera lectura llega en milisegundos).
    func empezar() { if hayRed { PedidosGuardados.shared.hayRed() } }

    /// Un corte de la voz con internet: la señal no es tan buena; vuelve a contar desde ahora.
    func anotarCorte() {
        guard hayRed else { return }
        buenaDesde = Date(); ultimoCorte = Date()
        NotificationCenter.default.post(name: Senal.cambio, object: nil)   // la señal de la isla baja un rato (Hub Decisión 157)
    }

    // MARK: - Modo limitado

    /// ¿Toca decir «estoy en modo limitado»? Una sola vez desde que se fue la señal (y queda dicho).
    private var limiteDicho = false
    func avisarLimite() -> Bool {
        guard !hayRed, !limiteDicho else { return false }
        limiteDicho = true
        return true
    }
}
