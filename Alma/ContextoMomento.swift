import CoreMotion
import Foundation
import UIKit

/// El Contexto del momento en vivo para Alma guía (Hub js/alma-guia.js, Decisión 121 del Hub): CoreMotion
/// (CMMotionActivityManager) dice si Juan está quieto, caminando, en bici o en carro; ContextoReglas lo vuelve contexto.
/// Arranca solo cuando la página lo pide ({ accion: "contexto" }), avisa solo si el contexto cambia, recalcula cada 60 s
/// (parado vence, casa llega) y se detiene al ir al fondo. No pide ubicación, no guarda la actividad y no manda nada al Hub.
/// Sin sensor (iPad) o sin permiso de Movimiento: disponible false y contexto «sin» (la página usa el Papel del aparato).
final class ContextoMomento {
    static let shared = ContextoMomento()
    typealias R = ContextoReglas

    private let manager = CMMotionActivityManager()
    private var corriendo = false
    private var actual: R.Actividad = .desconocido
    private var desde = Date()
    private var anterior: R.Actividad?
    private var ultimo: R.Contexto?
    private var negado = false
    private var timer: Timer?
    private var alCambiar: (([String: Any]) -> Void)?

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.parar() }
    }

    var disponible: Bool { CMMotionActivityManager.isActivityAvailable() && !negado && CMMotionActivityManager.authorizationStatus() != .denied && CMMotionActivityManager.authorizationStatus() != .restricted }

    /// Lo de ahora para la página.
    var estado: [String: Any] { R.paraPagina(disponible ? calcular() : .sin, disponible: disponible) }

    private func calcular() -> R.Contexto {
        R.contexto(actual: actual, desde: desde, anterior: anterior, ultimaCamara: UserDefaults.standard.object(forKey: R.llaveCamara) as? Date, ahora: Date())
    }

    /// La página lo pidió: arranca (si no corre ya) y avisa cada cambio. Siempre en el hilo principal.
    func empezar(alCambiar: @escaping ([String: Any]) -> Void) {
        self.alCambiar = alCambiar
        guard disponible, !corriendo else { return }
        corriendo = true
        manager.startActivityUpdates(to: .main) { [weak self] a in
            guard let self, let a else { return }
            let nueva = R.actividad(estacionario: a.stationary, caminando: a.walking, corriendo: a.running, bici: a.cycling, carro: a.automotive, confianza: a.confidence.rawValue)
            if nueva == .desconocido { return }   // con poca confianza, se queda con lo que había
            if nueva != self.actual { self.anterior = self.actual; self.actual = nueva; self.desde = a.startDate }
            self.avisar()
        }
        timer?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.avisar() }
        RunLoop.main.add(t, forMode: .common)   // sigue contando aunque se esté deslizando la pantalla
        timer = t
        // Si iOS lo niega, la próxima vez queda «sin» (la página usa el Papel del aparato).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            if CMMotionActivityManager.authorizationStatus() == .denied { self.negado = true; self.parar(); self.alCambiar?(self.estado) }
        }
    }

    private func avisar() {
        // Si Juan negó el permiso de Movimiento (aunque haya tardado en contestar): «sin» y disponible false.
        if CMMotionActivityManager.authorizationStatus() == .denied { negado = true; parar(); alCambiar?(estado); return }
        let c = calcular()
        guard c != ultimo else { return }
        ultimo = c
        alCambiar?(R.paraPagina(c, disponible: true))
    }

    func parar() {
        guard corriendo else { return }
        manager.stopActivityUpdates()
        timer?.invalidate(); timer = nil
        corriendo = false
        ultimo = nil
        actual = .desconocido; anterior = nil; desde = Date()   // al volver no sale un «ruta» o «casa» viejo
    }

    /// Se cerró la Cámara: «creando» por un rato (ContextoReglas.creandoDura).
    func marcarCamara() {
        UserDefaults.standard.set(Date(), forKey: R.llaveCamara)
        if corriendo { avisar() }
    }
}
