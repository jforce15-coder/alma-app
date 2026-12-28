import Intents
import UIKit
import UserNotifications

/// Arma cada notificación con los ajustes de su tipo (Hub #551). Lo que se decide está en AjustesNotif.swift (lógica pura,
/// con pruebas); aquí solo se aplica con las piezas de iOS:
///   · nivel → interruptionLevel (pasiva, activa o time-sensitive), sonido, hilo (threadIdentifier);
///   · vista previa «nunca» → solo de qué tipo es; «solo desbloqueado» va completa y la tapa iOS (Hub Decisión 150);
///   · sin «Bloqueada» con el teléfono bloqueado → espera en una fila y sale al desbloquear;
///   · sin «Centro» → se quita del centro un momento después de verse;
///   · Siri → notificación de comunicación: se dona un INSendMessageIntent de Alma y el contenido se actualiza con él
///     (content.updating(from:)). Requiere la capacidad Communication Notifications (Alma.entitlements, project.yml) y
///     NSUserActivityTypes con INSendMessageIntent. Sin la capacidad, iOS la muestra como una notificación normal.
extension Notificaciones {
    /// Dónde está la app ahora (en el hilo principal).
    func momentoAhora(seDice: Bool) -> MomentoNotif {
        MomentoNotif(appActiva: UIApplication.shared.applicationState == .active, conferencia: Conferencia.shared.activa,
                     calle: ModoCalle.shared.encendido, bloqueado: !UIApplication.shared.isProtectedDataAvailable, seDice: seDice,
                     enLlamada: VozNativa.enLlamadaAhora)
    }

    func publicar(_ n: UNMutableNotificationContent, id: String, plan p: PlanNotif, tipo: TipoNotif, trigger: UNNotificationTrigger? = nil,
                  listo: ((Error?) -> Void)? = nil) {
        n.threadIdentifier = NotifPush.hilo(p, orbita: n.userInfo["orbita"] as? String ?? "")
        n.sound = p.sonido ? .default : nil
        n.interruptionLevel = p.nivel == .pasiva ? .passive : (p.nivel == .urgente ? .timeSensitive : .active)
        n.userInfo["tipo"] = tipo.rawValue
        n.userInfo["banner"] = p.bannerAbierta; n.userInfo["lista"] = p.listaAbierta; n.userInfo["sonido"] = p.sonido
        n.categoryIdentifier = AjustesNotif.categoria(tipo)
        if p.contenido != .completo { n.title = "Alma"; n.subtitle = ""; n.body = AjustesNotif.generico(tipo); n.userInfo.removeValue(forKey: "previo") }
        let salida: UNNotificationContent = p.siri ? (comunicacion(n) ?? n) : n
        if p.esperarDesbloqueo { AlDesbloquear.shared.poner(id: id, contenido: salida, quitar: p.quitarDelCentro); return }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: salida, trigger: trigger)) { e in
            listo?(e)
            if p.quitarDelCentro { Notificaciones.quitarDespues(id) }
        }
    }

    /// «Probar con Siri» (Ajustes → Notificaciones; Juan, 16-nov-2026): una notificación a los `en` segundos, armada como mensaje
    /// de Alma (comunicación) y con Siri aunque el tipo no lo tenga (AjustesNotif.planPrueba). Contesta si quedó programada
    /// o por qué no (sin permiso de notificaciones).
    func probarSiri(en segundos: TimeInterval = AjustesNotif.pruebaEn, _ listo: @escaping (Bool, String?) -> Void) {
        let c = UNUserNotificationCenter.current()
        let armar: () -> Void = {
            let n = UNMutableNotificationContent()
            n.title = "Alma"; n.body = AjustesNotif.textoPrueba
            n.categoryIdentifier = "alma.aviso"; n.userInfo = ["id": AjustesNotif.idPrueba, "prueba": true]
            c.removePendingNotificationRequests(withIdentifiers: [AjustesNotif.idPrueba])   // tocar dos veces deja una sola
            self.publicar(n, id: AjustesNotif.idPrueba, plan: AjustesNotif.planPrueba(), tipo: .urgentes,
                          trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, segundos), repeats: false)) { e in
                DispatchQueue.main.async { listo(e == nil, e.map { "No se pudo programar: " + $0.localizedDescription }) }
            }
        }
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: DispatchQueue.main.async { armar() }
            case .notDetermined:
                c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
                    DispatchQueue.main.async { if ok { armar() } else { listo(false, "Activa las notificaciones de Alma en Ajustes del iPhone.") } }
                }
            default: DispatchQueue.main.async { listo(false, "Activa las notificaciones de Alma en Ajustes del iPhone → Notificaciones → Alma.") }
            }
        }
    }

    /// Notificación de comunicación: Siri la anuncia con su voz («Alma dice…»), con la foto de Alma (NotifComunicacion.swift,
    /// lo mismo que usa la extensión con las push).
    private func comunicacion(_ n: UNMutableNotificationContent) -> UNNotificationContent? { NotifComunicacion.armarYa(n) }

    static func quitarDespues(_ id: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + AjustesNotif.quitarEn) {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
        }
    }
}

/// Lo que espera al desbloqueo: lo que no va en la pantalla bloqueada.
final class AlDesbloquear {
    static let shared = AlDesbloquear()
    private var fila: [(id: String, contenido: UNNotificationContent, quitar: Bool)] = []
    private var observando = false

    func poner(id: String, contenido: UNNotificationContent, quitar: Bool) {
        DispatchQueue.main.async {
            self.fila.removeAll { $0.id == id }
            self.fila.append((id: id, contenido: contenido, quitar: quitar))
            self.observar()
            if UIApplication.shared.isProtectedDataAvailable { self.soltar() }   // ya lo desbloqueaste
        }
    }

    private func observar() {
        guard !observando else { return }
        observando = true
        for nombre in [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: nombre, object: nil, queue: .main) { [weak self] _ in self?.soltar() }
        }
    }

    private func soltar() {
        guard UIApplication.shared.isProtectedDataAvailable, !fila.isEmpty else { return }
        let l = fila; fila = []
        for x in l {
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: x.id, content: x.contenido, trigger: nil)) { _ in
                if x.quitar { Notificaciones.quitarDespues(x.id) }
            }
        }
    }
}
