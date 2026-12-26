#if canImport(CellUseRuntime)
@preconcurrency import BackgroundTasks
import Foundation
import UIKit

/// El permiso de iOS para seguir trabajando mientras se ve otra app. Lo empieza siempre la persona y iOS lo muestra en la
/// isla y la pantalla bloqueada, desde donde también se para. Adaptado de ContinuedWork (skydive-ios, Apache 2.0).
@MainActor final class MandoTurno {
    private var tarea: BGContinuedProcessingTask?
    private var pedido: String?
    private var respuesta: CheckedContinuation<Bool, Never>?
    private var corto: UIBackgroundTaskIdentifier = .invalid
    private var alVencer: (() -> Void)?

    /// Los segundos que iOS concede: los pedidos, o unos 25 si no da el turno largo (pasa si al firmar cambió el identificador).
    func empezar(titulo: String, segundos: Double, alVencer: @escaping () -> Void) async -> Double {
        self.alVencer = alVencer
        if await largo(titulo: titulo, segundos: segundos) { return segundos }
        corto = UIApplication.shared.beginBackgroundTask(withName: "Alma Control") { [weak self] in
            MainActor.assumeIsolated { self?.vencer() }
        }
        return min(segundos, 25)
    }

    func avance(_ hechos: Double, texto: String) {
        guard let tarea else { return }
        tarea.progress.completedUnitCount = min(tarea.progress.totalUnitCount, Int64(hechos))
        tarea.updateTitle("Alma Control", subtitle: texto)
    }

    func terminar(bien: Bool) {
        alVencer = nil
        contestar(false)
        if let tarea {
            tarea.expirationHandler = nil
            tarea.setTaskCompleted(success: bien)
        } else if let pedido { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: pedido) }
        tarea = nil; pedido = nil
        if corto != .invalid { UIApplication.shared.endBackgroundTask(corto); corto = .invalid }
    }

    private func vencer() {
        let avisa = alVencer
        terminar(bien: false)
        avisa?()
    }

    private func contestar(_ si: Bool) { respuesta?.resume(returning: si); respuesta = nil }

    private func largo(titulo: String, segundos: Double) async -> Bool {
        guard let paquete = Bundle.main.bundleIdentifier,
              let dejan = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
              dejan.contains(paquete + ".turno.*") else { return false }
        let id = paquete + ".turno." + UUID().uuidString
        pedido = id
        let anotado = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] recibida in
            MainActor.assumeIsolated {
                guard let self, self.pedido == id, let t = recibida as? BGContinuedProcessingTask else {
                    recibida.setTaskCompleted(success: false); return
                }
                self.tarea = t
                t.progress.totalUnitCount = Int64(segundos)
                t.expirationHandler = { [weak self] in Task { @MainActor in self?.vencer() } }
                self.contestar(true)
            }
        }
        guard anotado else { pedido = nil; return false }
        let solicitud = BGContinuedProcessingTaskRequest(identifier: id, title: "Alma Control", subtitle: titulo)
        solicitud.strategy = .fail
        do { try await BGTaskScheduler.shared.submitTaskRequest(solicitud) } catch { pedido = nil; return false }
        if tarea != nil { return true }
        let tope = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { self?.contestar(false) }
        }
        defer { tope.cancel() }
        let dio = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            if tarea != nil { c.resume(returning: true) } else { respuesta = c }
        }
        if !dio { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id); pedido = nil }
        return dio
    }
}
#endif
