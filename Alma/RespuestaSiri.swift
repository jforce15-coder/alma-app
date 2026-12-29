import Intents
import UIKit
import UserNotifications

/// El delegado de la app (AlmaApp.swift, @UIApplicationDelegateAdaptor). Juan, 10-dic-2026: Siri le pasa a la app la respuesta
/// a un aviso anunciado (INSendMessageIntent, manejo dentro de la app de iOS 14+: con la app cerrada, iOS la despierta en
/// segundo plano). Apple solo llama a application(_:handlerFor:) si la app declara varias escenas (project.yml): Alma sigue
/// con una sola ventana (RespuestaSiriReglas.ventanaDeMas).
final class AlmaDelegado: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        TurnoCamara.shared.empezar()   // la Cámara de Alma manda sobre las páginas que piden la cámara
        // Una sola ventana (en el iPad, «Nueva ventana» abriría otra Alma encima de la misma voz y el mismo anillo).
        NotificationCenter.default.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: .main) { n in
            guard let s = n.object as? UIScene, s.session.role == .windowApplication else { return }
            let otras = UIApplication.shared.connectedScenes.filter { $0 !== s && $0.session.role == .windowApplication }.count
            if RespuestaSiriReglas.ventanaDeMas(otras: otras) {
                UIApplication.shared.requestSceneSessionDestruction(s.session, options: nil, errorHandler: nil)
            }
        }
        // El permiso de Siri (una vez, con la app a la vista): sin él, Siri no le pasa la respuesta a Alma.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            RespuestaSiri.pedirPermiso()
            Task { @MainActor in OrdenarRitmo.shared.programar() }   // el Ritmo de Ordenar: el aviso de respaldo y la noche al día
        }
        // La tarea de noche del Ritmo de Ordenar (OrdenarRitmo.swift): iOS exige registrarla antes de que termine de abrir.
        OrdenarRitmo.registrar()
        // La tarea de fondo del Progreso de cada pedido (ProgresoVista.swift): pone al día los fijados en la Isla.
        ProgresoPedidos.registrar()
        // La cocción del Joule (CoccionJoule.swift): si había una, o si iOS abrió la app por el Joule (la restauración de
        // CoreBluetooth), el Joule se crea ya para que se reconecte solo y la alarma siga.
        let porBluetooth = ((launchOptions?[.bluetoothCentrals] as? [String]) ?? []).contains(JouleReglas.restaurar)
        CoccionJoule.shared.alAbrir(porBluetooth: porBluetooth)
        // El Mandado de transporte (TransporteEnCurso.swift): si había uno, sigue (GPS, lo-fi y la Pantalla del transporte).
        TransporteEnCurso.shared.alAbrir()
        return true
    }

    /// Un push de Alma con la app en segundo plano (el Hub lo manda con content_available, apps-script/pushapp.js): el aviso
    /// va a la isla del iPhone con la forma B, en la Actividad en vivo de Alma que esté viva (IslaActividades.avisoDePush,
    /// Hub Decisión 103). Con la app abierta no hace nada aquí: el mensaje lo toma la isla de la página.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler fin: @escaping (UIBackgroundFetchResult) -> Void) {
        let puso = IslaActividades.shared.avisoDePush(userInfo)
        // La isla se pone al día en otra tarea (Activity.update): un momento antes de devolverle el turno a iOS.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { fin(puso ? .newData : .noData) }
    }

    /// La ventana de Alma lleva la escena EscenaAlma (AccionRapida.swift): ahí llega la acción rápida «Cámara» del ícono.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication { c.delegateClass = EscenaAlma.self }
        // La segunda pantalla de Aprender antes de iOS 27 (Aprender.swift): sin la clase abierta, iOS sigue duplicando la pantalla.
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive { c.delegateClass = EscenaPared.self }
        return c
    }

    func application(_ application: UIApplication, handlerFor intent: INIntent) -> Any? {
        intent is INSendMessageIntent ? RespuestaSiri() : nil
    }
}

/// La respuesta de Juan a un aviso de Alma por Siri (Juan, 10-dic-2026): el texto llega al chat de Alma como si Juan lo hubiera
/// escrito (ChatAlma.mandar, lo mismo que «Mándale a Alma»), con el tema del aviso si lo tiene. Siri contesta rápido y Alma
/// deja una notificación corta («Listo, lo tomo.»), estilo Modo calle; lo largo queda en el chat. Lo que se decide está en
/// RespuestaSiriReglas (lógica pura, con pruebas). Solo va al chat de Juan con Alma: nunca le escribe a otra persona.
final class RespuestaSiri: NSObject, INSendMessageIntentHandling {
    static func pedirPermiso() {
        guard INPreferences.siriAuthorizationStatus() == .notDetermined else { return }
        INPreferences.requestSiriAuthorization { _ in }
    }

    private static func personas(_ intent: INSendMessageIntent) -> [RespuestaSiriReglas.Persona]? {
        intent.recipients?.map { RespuestaSiriReglas.Persona(id: $0.customIdentifier, handle: $0.personHandle?.value, nombre: $0.displayName) }
    }

    func resolveRecipients(for intent: INSendMessageIntent, with completion: @escaping ([INSendMessageRecipientResolutionResult]) -> Void) {
        guard RespuestaSiriReglas.esParaAlma(RespuestaSiri.personas(intent)) else {
            completion([INSendMessageRecipientResolutionResult.unsupported()]); return
        }
        completion([INSendMessageRecipientResolutionResult.success(with: NotifComunicacion.alma())])
    }

    func resolveContent(for intent: INSendMessageIntent, with completion: @escaping (INStringResolutionResult) -> Void) {
        let t = RespuestaSiriReglas.limpio(intent.content)
        completion(t.isEmpty ? INStringResolutionResult.needsValue() : INStringResolutionResult.success(with: t))
    }

    func handle(intent: INSendMessageIntent, completion: @escaping (INSendMessageIntentResponse) -> Void) {
        let texto = RespuestaSiriReglas.limpio(intent.content)
        guard !texto.isEmpty, RespuestaSiriReglas.esParaAlma(RespuestaSiri.personas(intent)) else {
            completion(INSendMessageIntentResponse(code: .failure, userActivity: nil)); return
        }
        let conversacion = intent.conversationIdentifier
        Task { @MainActor in
            // iOS da poco tiempo a la app despertada: se pide más hasta que el Hub conteste (o se acabe).
            let fondo = TareaFondo("alma.siri.respuesta")
            let aviso = await RespuestaSiri.aviso(de: conversacion)
            let envio = Task { await ChatAlma.mandar(texto, extra: RespuestaSiriReglas.pedido(orbita: aviso?.orbita)) }
            let pronto = await RespuestaSiri.primero(envio, en: RespuestaSiriReglas.esperaSiri)
            let d = RespuestaSiriReglas.alResponder(pronto, texto: texto)
            completion(INSendMessageIntentResponse(code: RespuestaSiri.codigo(d.siri), userActivity: nil))
            if let a = d.aviso { RespuestaSiri.avisar(a, aviso: aviso) }
            let final = await envio.value
            if let a = RespuestaSiriReglas.despues(final, pronto: pronto, texto: texto) { RespuestaSiri.avisar(a, aviso: aviso) }
            try? await Task.sleep(nanoseconds: 1_500_000_000)   // que la notificación alcance a quedar
            fondo.terminar()
        }
    }

    private static func codigo(_ s: RespuestaSiriReglas.Siri) -> INSendMessageIntentResponseCode {
        switch s {
        case .listo: return .success
        case .fallo: return .failure
        case .abrirApp: return .failureRequiringAppLaunch
        }
    }

    /// El aviso al que contesta: el último del mismo hilo que sigue en el centro de notificaciones (su tema y su tipo).
    private static func aviso(de conversacion: String?) async -> RespuestaSiriReglas.Aviso? {
        guard let conversacion, !conversacion.isEmpty else { return nil }
        let l: [RespuestaSiriReglas.Aviso] = await withCheckedContinuation { c in
            UNUserNotificationCenter.current().getDeliveredNotifications { ns in
                c.resume(returning: ns.map { n in
                    let u = n.request.content.userInfo
                    return RespuestaSiriReglas.Aviso(hilo: n.request.content.threadIdentifier, fecha: n.date,
                                                     orbita: NotifPush.orbita(u), tipo: u["tipo"] as? String)
                })
            }
        }
        return RespuestaSiriReglas.delAviso(l, conversacion: conversacion)
    }

    /// La notificación corta de Alma, armada con los ajustes del tipo del aviso (si el tipo tiene Siri, Siri la anuncia).
    @MainActor private static func avisar(_ texto: String, aviso: RespuestaSiriReglas.Aviso?) {
        let id = "alma.siri." + String(Int(Date().timeIntervalSince1970 * 1000))
        Notificaciones.shared.mostrar(id: id, texto: texto, tipo: aviso?.tipo, orbita: aviso?.orbita)
    }

    /// Lo que conteste el Hub antes de `segundos`, o nil si sigue trabajando (el pedido no se corta).
    private static func primero(_ t: Task<EnvioAlma, Never>, en segundos: TimeInterval) async -> EnvioAlma? {
        await withCheckedContinuation { (c: CheckedContinuation<EnvioAlma?, Never>) in
            let una = UnaVezSiri(c)
            Task { una.dar(await t.value) }
            Task { try? await Task.sleep(nanoseconds: UInt64(segundos * 1_000_000_000)); una.dar(nil) }
        }
    }
}

/// Tiempo extra de iOS con la app en segundo plano; se suelta al terminar o cuando iOS lo pide.
@MainActor private final class TareaFondo {
    private var id = UIBackgroundTaskIdentifier.invalid
    init(_ nombre: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: nombre) { [weak self] in
            MainActor.assumeIsolated { self?.terminar() }   // iOS la llama en el hilo principal
        }
    }
    func terminar() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id); id = .invalid
    }
}

/// Reanuda la espera una sola vez (gana el Hub o el reloj).
private final class UnaVezSiri: @unchecked Sendable {
    private let c: CheckedContinuation<EnvioAlma?, Never>
    private var hecho = false
    private let candado = NSLock()
    init(_ c: CheckedContinuation<EnvioAlma?, Never>) { self.c = c }
    func dar(_ r: EnvioAlma?) {
        candado.lock(); let ya = hecho; hecho = true; candado.unlock()
        if !ya { c.resume(returning: r) }
    }
}
