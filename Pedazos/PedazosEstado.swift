import Combine
import Foundation
import UIKit

/// Lo que la pantalla de Pedazos muestra (las reglas: PedazosReglas; el que mide: PedazosMotor). Vive en el hilo principal;
/// el motor corre aparte y le manda su avance en orden, por la cola principal.
@MainActor
final class PedazosEstado: ObservableObject {
    typealias R = PedazosReglas

    enum Etapa: Equatable { case lista, preparando(Double), cargando(Double), midiendo, terminada }

    @Published private(set) var etapa: Etapa = .lista
    @Published private(set) var opciones: [R.Opcion] = []
    @Published private(set) var elegida = 0
    @Published var minutos = 3
    @Published private(set) var muestras: [R.Muestra] = []
    @Published private(set) var informe: String?
    @Published private(set) var veredicto: R.Veredicto?
    @Published private(set) var fin: R.Fin?
    @Published private(set) var calor: R.Calor = .tranquilo
    @Published private(set) var memoriaLibre: Int64 = 0
    @Published private(set) var discoLibre: Int64 = 0
    @Published private(set) var plan: R.Plan?

    let memoriaFisica = Int64(ProcessInfo.processInfo.physicalMemory)
    private var motor: PedazosMotor?
    private var memoriaAlEmpezar: Int64 = 0
    private var anterior: (segundo: Double, procesados: Int64, leidos: Int64) = (0, 0, 0)
    private var avisos: [NSObjectProtocol] = []

    init() {
        // Si la app se cerró a medias, el modelo de prueba quedó en el disco: se borra al abrir.
        PedazosMotor.borrarArchivo()
        revisar()
        let c = NotificationCenter.default
        avisos.append(c.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.motor?.parar(.memoria) }
        })
        avisos.append(c.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.calor = PedazosMotor.calorAhora() }
        })
    }

    var midiendo: Bool {
        switch etapa {
        case .preparando, .cargando, .midiendo: return true
        case .lista, .terminada: return false
        }
    }

    /// Lo último medido (para los números grandes mientras mide).
    var ultima: R.Muestra? { muestras.last }

    /// Cuánto falta, en segundos, mientras mide.
    var falta: Double? {
        guard etapa == .midiendo else { return nil }
        return max(0, R.segundos(minutos: minutos) - (ultima?.segundo ?? 0))
    }

    /// Mira otra vez el equipo: memoria, disco, calor y los tamaños que puede probar. Nunca mientras mide.
    func revisar() {
        guard !midiendo else { return }
        memoriaLibre = R.memoriaLibre(disponible: PedazosMotor.memoriaDisponible(), fisica: memoriaFisica)
        discoLibre = PedazosMotor.discoLibre()
        calor = PedazosMotor.calorAhora()
        opciones = R.opciones(memoriaFisica: memoriaFisica, memoriaLibre: memoriaLibre, discoLibre: discoLibre)
        if !opciones.contains(where: { $0.gb == elegida }) { elegida = R.recomendada(opciones)?.gb ?? 0 }
        plan = opciones.first(where: { $0.gb == elegida }).map { R.plan(tamano: $0.bytes, memoriaLibre: memoriaLibre) }
    }

    func elegir(_ gb: Int) {
        guard !midiendo else { return }
        elegida = gb
        plan = opciones.first(where: { $0.gb == gb }).map { R.plan(tamano: $0.bytes, memoriaLibre: memoriaLibre) }
    }

    func medir() {
        guard !midiendo else { return }
        revisar()
        guard let p = plan else { return }
        memoriaAlEmpezar = memoriaLibre
        muestras = []; informe = nil; veredicto = nil; fin = nil; anterior = (0, 0, 0)
        etapa = .preparando(0)
        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        let m = PedazosMotor()
        motor = m
        let segundos = R.segundos(minutos: minutos)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let r = m.correr(plan: p, segundos: segundos) { a in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.recibir(a) } }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.terminar(r, plan: p) } }
        }
    }

    func parar() { motor?.parar(.parada) }

    /// La app se fue atrás: iOS la va a dormir y la medida dejaría de valer.
    func alIrseAtras() { motor?.parar(.atras) }

    private func recibir(_ a: PedazosMotor.Avance) {
        guard motor != nil else { return }
        switch a.fase {
        case .preparando(let f): etapa = .preparando(f)
        case .cargando(let f): etapa = .cargando(f)
        case .midiendo:
            guard let p = plan else { return }
            if etapa != .midiendo {
                etapa = .midiendo
                anterior = (a.segundo, a.procesados, a.leidos)
                return
            }
            let nivel = UIDevice.current.batteryLevel
            calor = PedazosMotor.calorAhora()
            muestras.append(R.muestra(segundo: a.segundo, antes: anterior, procesados: a.procesados, leidos: a.leidos,
                                      tamano: p.tamano, memoria: a.memoria, calor: calor,
                                      bateria: nivel >= 0 ? Double(nivel) : nil))
            anterior = (a.segundo, a.procesados, a.leidos)
        }
    }

    private func terminar(_ r: PedazosMotor.Resultado, plan p: R.Plan) {
        UIApplication.shared.isIdleTimerDisabled = false
        UIDevice.current.isBatteryMonitoringEnabled = false
        motor = nil
        fin = r.fin
        etapa = .terminada
        if let res = R.resumir(muestras) {
            veredicto = R.veredicto(res.palabrasPorSegundo)
            informe = R.informe(equipo: Self.equipo, sistema: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
                                memoriaFisica: memoriaFisica, memoriaLibre: memoriaAlEmpezar, plan: p, resumen: res,
                                calculoBytesPorSegundo: r.calculoBytesPorSegundo, fin: r.fin)
        }
        revisar()
    }

    /// El modelo del equipo, sin nada de la persona: «iPhone (iPhone17,1)», «iPad (iPad16,3)» o «Mac».
    static var equipo: String {
        if ProcessInfo.processInfo.isiOSAppOnMac { return "Mac" }
        var u = utsname()
        uname(&u)
        let id = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
        return "\(UIDevice.current.model) (\(id))"
    }
}
