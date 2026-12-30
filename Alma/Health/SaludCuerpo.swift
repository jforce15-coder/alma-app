import Foundation
import HealthKit

/// Lo que Apple Salud sabe del cuerpo, para «Mi cuerpo» (Body Skills): peso, grasa, masa magra, altura, cintura, VO2 máx y los
/// ejercicios con la app que los guardó. Solo lee (Alma nunca escribe en Apple Salud) y solo se lo da a su pantalla.
///
/// Va aparte de Salud.swift a propósito, por dos cosas:
///   · Su permiso es otro. Si estos tipos entraran al conjunto de Salud, la portada de Health diría que no hay permiso hasta
///     pedirlo de nuevo, aunque la persona ya lo haya dado.
///   · Salud.manejar contesta también a las páginas (Puente.swift). Esto no pasa por ahí: ninguna página puede pedirlo.
/// Lo cuida «Probar Mi cuerpo» (testflight.yml).
final class SaludCuerpo {
    typealias Medida = BodySkillsReglas.Medida
    struct Datos {
        var lecturas: [Medida: [BodySkillsReglas.Lectura]] = [:]
        var ejercicios: [BodySkillsReglas.Ejercicio] = []
        /// Las unidades que la persona usa en Apple Salud.
        var libras = false, pulgadas = false
    }
    enum Respuesta { case noHay, sinPermiso, datos(Datos) }

    private let store = HKHealthStore()
    /// Cuántas lecturas de cada medida: alcanza para el avance y no crece sin fin.
    private static let tope = 200

    private static func tipo(_ m: Medida) -> HKQuantityType {
        switch m {
        case .peso: return HKQuantityType(.bodyMass)
        case .grasa: return HKQuantityType(.bodyFatPercentage)
        case .magra: return HKQuantityType(.leanBodyMass)
        case .altura: return HKQuantityType(.height)
        case .cintura: return HKQuantityType(.waistCircumference)
        case .vo2: return HKQuantityType(.vo2Max)
        }
    }
    /// En kilos, centímetros, por ciento o ml/kg·min.
    private static func valor(_ m: Medida, _ q: HKQuantity) -> Double {
        switch m {
        case .peso, .magra: return q.doubleValue(for: .gramUnit(with: .kilo))
        case .grasa: return q.doubleValue(for: .percent()) * 100
        case .altura, .cintura: return q.doubleValue(for: .meterUnit(with: .centi))
        case .vo2: return q.doubleValue(for: HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute())))
        }
    }
    private static func tipos(_ usaPeso: Bool) -> Set<HKObjectType> {
        Set<HKObjectType>(BodySkillsReglas.medidas(usaPeso: usaPeso).map { tipo($0) }).union([HKObjectType.workoutType()])
    }

    /// Lee sin preguntar nada: si a la persona todavía no se le ha pedido este permiso, lo dice y no lee.
    func leer(usaPeso: Bool, _ fin: @escaping (Respuesta) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { fin(.noHay); return }
        store.getRequestStatusForAuthorization(toShare: [], read: SaludCuerpo.tipos(usaPeso)) { [weak self] estado, _ in
            guard let self, estado == .unnecessary else { DispatchQueue.main.async { fin(.sinPermiso) }; return }
            self.todo(usaPeso, fin)
        }
    }
    /// Pide el permiso de estas medidas (solo lectura) y avisa cuando la persona contestó. iOS no dice qué aceptó: lo que no,
    /// después sale vacío.
    func pedir(usaPeso: Bool, _ fin: @escaping () -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { fin(); return }
        store.requestAuthorization(toShare: nil, read: SaludCuerpo.tipos(usaPeso)) { _, _ in DispatchQueue.main.async { fin() } }
    }

    private func todo(_ usaPeso: Bool, _ fin: @escaping (Respuesta) -> Void) {
        let g = DispatchGroup(), cerrojo = NSLock(), nuevoPrimero = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
        var d = Datos()
        func pon(_ f: (inout Datos) -> Void) { cerrojo.lock(); f(&d); cerrojo.unlock() }

        for m in BodySkillsReglas.medidas(usaPeso: usaPeso) {
            g.enter()
            store.execute(HKSampleQuery(sampleType: SaludCuerpo.tipo(m), predicate: nil, limit: SaludCuerpo.tope, sortDescriptors: nuevoPrimero) { _, r, _ in
                let l = (r as? [HKQuantitySample] ?? []).map { BodySkillsReglas.Lectura(valor: SaludCuerpo.valor(m, $0.quantity), fecha: $0.startDate) }
                pon { $0.lecturas[m] = l }
                g.leave()
            })
        }

        g.enter()
        store.execute(HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: nil, limit: BodySkillsReglas.cuantosEjercicios, sortDescriptors: nuevoPrimero) { _, r, _ in
            let l = (r as? [HKWorkout] ?? []).map { w in
                BodySkillsReglas.Ejercicio(id: w.uuid.uuidString, tipo: Salud.nombre(w.workoutActivityType), fecha: w.startDate, minutos: w.duration / 60,
                                           kcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0,
                                           origen: w.sourceRevision.source.name)
            }
            pon { $0.ejercicios = BodySkillsReglas.recientes(l) }
            g.leave()
        })

        g.enter()
        // Libras o kilos solo importa con el peso prendido: apagado no sale ninguna cifra de masa, y por eso no se pregunta.
        let masa = SaludCuerpo.tipo(.peso), alto = SaludCuerpo.tipo(.altura)
        store.preferredUnits(for: usaPeso ? [masa, alto] : [alto]) { u, _ in
            pon { $0.libras = usaPeso && u[masa] == .pound(); $0.pulgadas = u[alto] == .foot() || u[alto] == .inch() }
            g.leave()
        }

        g.notify(queue: .main) { fin(.datos(d)) }
    }
}
