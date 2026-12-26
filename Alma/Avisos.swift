import UIKit

/// alert(), confirm() y prompt() de las páginas, como avisos de iOS. Lo usan el visor, el panel de Alma y la pantalla Sala
/// (SalaVista, también en el App Clip de la Sala: por eso va aparte de Navegador.swift, solo con UIKit). El permiso de micrófono
/// y cámara de las páginas (Avisos.permiso) se queda en Navegador.swift.
enum Avisos {
    /// Una página pide la cámara: ¿se puede ahora? En Alma lo contesta el Turno de la cámara (TurnoCamara.swift); en las apps
    /// aparte y en el App Clip, siempre sí.
    static var pideCamara: (UIView) -> Bool = { _ in true }

    static func alerta(_ texto: String, _ listo: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: texto, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in listo() })
        if !mostrar(a) { listo() }
    }

    static func confirmar(_ texto: String, _ listo: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: texto, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in listo(false) })
        a.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in listo(true) })
        if !mostrar(a) { listo(false) }
    }

    static func preguntar(_ texto: String, _ inicial: String?, _ listo: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: texto, preferredStyle: .alert)
        a.addTextField { $0.text = inicial }
        a.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in listo(nil) })
        a.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in listo(a.textFields?.first?.text) })
        if !mostrar(a) { listo(nil) }
    }

    /// Presenta sobre lo que esté encima (el visor o el panel de Alma). false si no hay dónde.
    @discardableResult
    static func mostrar(_ vc: UIViewController) -> Bool {
        let escena = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard var arriba = escena?.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? escena?.windows.first?.rootViewController else { return false }
        while let p = arriba.presentedViewController { arriba = p }
        arriba.present(vc, animated: true)
        return true
    }
}
