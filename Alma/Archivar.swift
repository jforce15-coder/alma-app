import UIKit

/// Archivar en la isla (Hub Decisión 061): el iPhone siente que Los 4 archivaron. La página del inicio avisa por el puente
/// ({ accion: "archivar" }) cuando el primer destello llega a la isla; aquí, un toque suave por cada destello, con los tiempos
/// de ArchivarReglas. Nada se dibuja aquí: la isla de Los 4 es la del inicio (una sola isla).
final class Archivar {
    static let shared = Archivar()
    private var ultima = Date.distantPast

    func recibir(_ d: [String: Any]) {
        let ahora = Date()
        let plan = ArchivarReglas.toques(ArchivarReglas.tareas(d).count, desdeUltima: ahora.timeIntervalSince(ultima))
        guard let fin = plan.last else { return }
        ultima = ahora.addingTimeInterval(fin.en)
        let g = UIImpactFeedbackGenerator(style: .soft)
        g.prepare()
        for t in plan {
            DispatchQueue.main.asyncAfter(deadline: .now() + t.en) { g.impactOccurred(intensity: CGFloat(t.fuerza)) }
        }
    }
}
