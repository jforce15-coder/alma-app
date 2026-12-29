import Foundation
import WebKit

/// El Turno de la cámara (TurnoCamaraReglas.swift): la Cámara de Alma lo toma al abrir y lo suelta al cerrar. Las demás
/// funciones que prenden la cámara la ceden mientras tanto. Siempre en el hilo principal.
final class TurnoCamara {
    static let shared = TurnoCamara()

    private var turno = TurnoCamaraReglas.Turno()
    /// Las páginas que alguna vez pidieron la cámara (la Sala, el Navegador…). Sin retenerlas.
    private let paginas = NSHashTable<WKWebView>.weakObjects()
    /// Las que tenían la cámara prendida al tomar el turno: solo a esas se les devuelve.
    private let pausadas = NSHashTable<WKWebView>.weakObjects()

    /// Las que están volviendo a prender su cámara (iOS tarda un momento): si alguien toma el turno mientras tanto, se apagan otra vez.
    private let volviendo = NSHashTable<WKWebView>.weakObjects()

    private init() {}

    /// El turno de toda la pantalla de la Cámara (CamaraVista): lo conserva mientras se revisa un Moment, se crea, se ve un rollo
    /// o Alma está al fondo. Si la pantalla se va sin avisar, se suelta solo.
    final class Sena {
        let id = UUID()
        deinit { let id = id; DispatchQueue.main.async { TurnoCamara.shared.soltar(id) } }
    }

    /// Al arrancar la app: toda página que pide la cámara pasa por aquí (Avisos.pideCamara) y, con el turno tomado, no la recibe.
    func empezar() {
        Avisos.pideCamara = { v in
            let t = TurnoCamara.shared
            if let w = v as? WKWebView { t.paginas.add(w) }
            return !t.turno.tomado
        }
    }

    /// Toma el turno. `listo` llega cuando «Alma te sigue» y los gestos ya apagaron su cámara.
    func tomar(_ dueño: UUID, listo: @escaping () -> Void) {
        _ = turno.tomar(dueño)
        MainActor.assumeIsolated {
            for w in self.paginas.allObjects where w.cameraCaptureState == .active && !self.volviendo.contains(w) { self.pausar(w) }
        }
        CamaraSeguimiento.shared.ceder(true, listo: listo)
    }

    @MainActor private func pausar(_ w: WKWebView) {
        guard w.cameraCaptureState == .active else { return }
        pausadas.add(w)
        w.setCameraCaptureState(.muted, completionHandler: nil)   // su micrófono sigue: la Sala no se corta
    }

    /// Suelta el turno: vuelve lo que estaba prendido.
    func soltar(_ dueño: UUID) {
        guard turno.soltar(dueño) else { return }
        MainActor.assumeIsolated {
            for w in self.pausadas.allObjects where w.cameraCaptureState == .muted {
                self.volviendo.add(w)
                w.setCameraCaptureState(.active) { [weak self, weak w] in
                    guard let self, let w else { return }
                    self.volviendo.remove(w)
                    if self.turno.tomado { self.pausar(w) }
                }
            }
        }
        pausadas.removeAllObjects()
        CamaraSeguimiento.shared.ceder(false)
    }
}
