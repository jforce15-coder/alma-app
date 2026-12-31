import Combine
import Foundation
import HealthKit

/// Lo que la portada de Health sabe de los signos vitales: Apple Salud (la última lectura de la semana, con su hora) y el anillo
/// (AnilloAlma, que ya guarda la suya). Solo lee y solo lo enseña su pantalla: de aquí nada sale del teléfono ni se anota.
/// Va aparte de Salud.swift, que contesta a las páginas y trae las curvas de hoy: aquí basta una lectura por signo, y el permiso se
/// mira signo por signo, para que sumar uno nuevo no apague los que ya se podían leer. Las cuentas: SignosVitalesReglas.
@MainActor final class SignosVitalesModelo: ObservableObject {
    typealias R = SignosVitalesReglas
    typealias Dato = SaludPortadaReglas.Dato

    private struct DeSalud { var lecturas: [Dato: R.Lectura] = [:], hubo: Set<Dato> = [], permiso: [Dato: R.Permiso] = [:] }
    @Published private var salud = DeSalud()
    @Published private(set) var ahora = Date()
    /// Lo que no se pudo medir, dicho una vez y con qué hacer.
    @Published var aviso: String?
    private let lector = SignosVitalesLector()
    private var vuelta = 0
    private var oye: AnyCancellable?

    init() { oye = AnilloAlma.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.ahora = Date() } }

    /// Los seis lugares, siempre, en el orden de la portada. `m` trae lo que el anillo acaba de medir en esta pantalla.
    func signos(_ m: SaludModelo) -> [R.Signo] {
        SaludPortadaReglas.datos { d in
            R.signo(d, lecturas(d, m), permiso: salud.permiso[d] ?? .leyendo, anillo: m.conectado ? .conectado : m.guardado ? .lejos : .ninguno,
                    midiendo: m.midiendo == d.rawValue, hubo: salud.hubo.contains(d), ahora: ahora)
        }
    }
    /// Los latidos por minuto que mueven el punto del pulso, o nil si la última lectura ya no es de ahora.
    func latido(_ m: SaludModelo) -> Double? { R.latido(R.mejor(.ritmo, lecturas(.ritmo, m), ahora: ahora), ahora: ahora) }

    private func lecturas(_ d: Dato, _ m: SaludModelo) -> [R.Lectura?] {
        let a = AnilloAlma.shared.memoria
        func anillo(_ x: AnilloDatos.Memoria.Dato?) -> R.Lectura? { x.map { R.Lectura(Double($0.v), Date(timeIntervalSince1970: $0.t)) } }
        let vivo = m.vivo[d.rawValue].flatMap { v in m.vivoCuando[d.rawValue].map { R.Lectura(v, $0) } }
        switch d {
        case .ritmo: return [salud.lecturas[d], anillo(a.ritmo), vivo]
        case .oxigeno: return [salud.lecturas[d], anillo(a.oxigeno), vivo]
        // Los pasos de Apple Salud juntan el teléfono, el reloj y el anillo: los del anillo solos entran si no hay otros.
        case .pasos: return [salud.lecturas[d] ?? anillo(a.pasos)]
        case .hrv, .temperatura, .sueno: return [salud.lecturas[d]]
        }
    }

    func leer() {
        vuelta += 1
        let esta = vuelta
        lector.leer { [weak self] lecturas, hubo, permiso in
            guard let self, esta == self.vuelta else { return }   // una respuesta vieja no pisa a la nueva
            self.salud = DeSalud(lecturas: lecturas, hubo: hubo, permiso: permiso); self.ahora = Date()
            // Solo en la rama de capturas: lecturas de ejemplo, de nadie.
            if ProcessInfo.processInfo.environment["CAPTURA_CON"] == "1" {
                let h = Date()
                self.salud = DeSalud(lecturas: [.ritmo: R.Lectura(62, h.addingTimeInterval(-300)), .oxigeno: R.Lectura(97, h.addingTimeInterval(-2400)),
                    .sueno: R.Lectura(425, h.addingTimeInterval(-7200), desde: h.addingTimeInterval(-34000)), .pasos: R.Lectura(12432, h),
                    .temperatura: R.Lectura(34.6, h.addingTimeInterval(-90000), muneca: true)], hubo: [.hrv], permiso: Dictionary(uniqueKeysWithValues: Dato.allCases.map { ($0, .preguntado) }))
            }
        }
    }
    func pedirPermiso(_ fin: @escaping () -> Void) {
        lector.pedir { [weak self] in self?.leer(); fin() }
    }
    func medir(_ d: Dato, _ m: SaludModelo) {
        guard d == .ritmo || d == .oxigeno else { return }
        m.medir(d.rawValue) { [weak self] bien in
            self?.ahora = Date()
            if !bien { self?.aviso = "El anillo no logró medir. Déjalo ajustado, con la mano quieta, y toca otra vez." }
        }
    }
}

/// Apple Salud, de a una lectura por signo. Contesta en el hilo principal.
final class SignosVitalesLector {
    typealias R = SignosVitalesReglas
    typealias Dato = SaludPortadaReglas.Dato
    private let store = HKHealthStore()
    /// Cuántas de las últimas lecturas se miran: si la más nueva vino rota, sirve la de antes.
    private static let cuantas = 5

    private static func tipos(_ d: Dato) -> [HKSampleType] {
        switch d {
        case .ritmo: return [HKQuantityType(.heartRate)]
        case .oxigeno: return [HKQuantityType(.oxygenSaturation)]
        case .hrv: return [HKQuantityType(.heartRateVariabilitySDNN)]
        case .temperatura: return [HKQuantityType(.bodyTemperature), HKQuantityType(.appleSleepingWristTemperature)]
        case .pasos: return [HKQuantityType(.stepCount)]
        case .sueno: return [HKCategoryType(.sleepAnalysis)]
        }
    }
    private static func valor(_ d: Dato, _ q: HKQuantity) -> Double {
        switch d {
        case .ritmo: return q.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        case .oxigeno: return q.doubleValue(for: .percent()) * 100
        case .hrv: return q.doubleValue(for: .secondUnit(with: .milli))
        case .temperatura: return q.doubleValue(for: .degreeCelsius())
        case .pasos, .sueno: return 0
        }
    }

    /// Pide de una vez lo de la portada y lo de Más datos, para no preguntar dos veces.
    func pedir(_ fin: @escaping () -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { fin(); return }
        let todos = Dato.allCases.flatMap { Self.tipos($0) }.reduce(into: Salud.shared.tipos) { $0.insert($1) }
        store.requestAuthorization(toShare: nil, read: todos) { _, _ in DispatchQueue.main.async { fin() } }
    }

    func leer(_ fin: @escaping ([Dato: R.Lectura], Set<Dato>, [Dato: R.Permiso]) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else {
            DispatchQueue.main.async { fin([:], [], Dictionary(uniqueKeysWithValues: Dato.allCases.map { ($0, .noHay) })) }; return
        }
        let ahora = Date(), cal = Calendar.current, g = DispatchGroup(), cerrojo = NSLock()
        let mes = HKQuery.predicateForSamples(withStart: ahora.addingTimeInterval(-30 * 86_400), end: ahora)
        let nuevoPrimero = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
        var hay: [Dato: [R.Lectura]] = [:], hubo: Set<Dato> = [], permiso: [Dato: R.Permiso] = [:]
        func pon(_ f: () -> Void) { cerrojo.lock(); f(); cerrojo.unlock() }

        for d in Dato.allCases {
            for t in Self.tipos(d) {
                g.enter()
                store.getRequestStatusForAuthorization(toShare: [], read: [t]) { [store] estado, _ in
                    defer { g.leave() }
                    // La temperatura tiene dos: mientras falte preguntar por una, si no hay lectura se ofrece pedir el permiso.
                    guard estado == .unnecessary else { pon { permiso[d] = .sinPreguntar }; return }
                    pon { if permiso[d] == nil { permiso[d] = .preguntado } }
                    g.enter()
                    if d == .sueno {
                        let semana = HKQuery.predicateForSamples(withStart: ahora.addingTimeInterval(-Double(R.dias + 1) * 86_400), end: ahora)
                        let dormido: Set<Int> = [HKCategoryValueSleepAnalysis.asleepREM.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                                 HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue]
                        store.execute(HKSampleQuery(sampleType: t, predicate: semana, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, m, _ in
                            let tramos = (m as? [HKCategorySample] ?? []).filter { dormido.contains($0.value) }
                                .map { R.Tramo(desde: $0.startDate, hasta: $0.endDate, fuente: $0.sourceRevision.source.bundleIdentifier) }
                            if let n = R.ultimaNoche(tramos) { pon { hay[d, default: []].append(n); hubo.insert(d) } }
                            g.leave()
                        })
                        return
                    }
                    store.execute(HKSampleQuery(sampleType: t, predicate: mes, limit: Self.cuantas, sortDescriptors: nuevoPrimero) { _, m, _ in
                        let ms = m as? [HKQuantitySample] ?? []
                        guard let ultima = ms.first else { g.leave(); return }
                        pon { hubo.insert(d) }
                        guard d == .pasos else {
                            let muneca = t == HKQuantityType(.appleSleepingWristTemperature)
                            pon { hay[d, default: []] += ms.map { R.Lectura(Self.valor(d, $0.quantity), $0.endDate, muneca: muneca) } }
                            g.leave(); return
                        }
                        // Los pasos de hoy, sin contar dos veces los del teléfono y el reloj: los suma Apple Salud.
                        let hoy = HKQuery.predicateForSamples(withStart: cal.startOfDay(for: ahora), end: ahora)
                        store.execute(HKStatisticsQuery(quantityType: HKQuantityType(.stepCount), quantitySamplePredicate: hoy, options: .cumulativeSum) { _, r, _ in
                            if let v = r?.sumQuantity()?.doubleValue(for: .count()) { pon { hay[d] = [R.Lectura(v, ultima.endDate)] } }
                            g.leave()
                        })
                    })
                }
            }
        }
        g.notify(queue: .main) {
            var buenas: [Dato: R.Lectura] = [:]
            for (d, ls) in hay {
                // La del cuerpo manda sobre la de la muñeca, aunque sea un poco más vieja.
                let cuerpo = ls.filter { !$0.muneca }
                buenas[d] = R.mejor(d, cuerpo, ahora: ahora, cal: cal) ?? R.mejor(d, ls, ahora: ahora, cal: cal)
            }
            fin(buenas, hubo, permiso)
        }
    }
}
