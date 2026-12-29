import UserNotifications

/// Avisos de Alma en el iPhone: cuando terminó en segundo plano algo que necesita algo de ti, llega una notificación.
/// El número en el ícono es cuántos temas hay por retomar; al tocar la notificación se abre la app y, con dos toques del
/// anillo (o el botón de voz), Alma empieza por el más importante.
final class Notificaciones: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notificaciones()
    private var pedido = false

    /// El permiso se pide una vez, la primera vez que hay algo que avisar.
    private func conPermiso(pedir: Bool = true, _ hacer: @escaping () -> Void) {
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: hacer()
            case .notDetermined:
                guard pedir, !self.pedido else { return }; self.pedido = true
                c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { hacer() } }
            default: break
            }
        }
    }

    /// ¿Saldría una notificación? Si nunca se pidió el permiso y la app está a la vista, se pide ahora. Contesta en el hilo principal.
    func puedeAvisar(pedir: Bool, _ fin: @escaping (Bool) -> Void) {
        let c = UNUserNotificationCenter.current()
        let listo: (Bool) -> Void = { ok in DispatchQueue.main.async { fin(ok) } }
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: listo(true)
            case .notDetermined:
                guard pedir else { listo(false); return }
                c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in listo(ok) }
            default: listo(false)
            }
        }
    }

    /// Registra la categoría con el botón «Abrir» (sale al expandir la notificación): lleva al mismo lugar que tocarla.
    func registrarCategorias() {
        let abrir = UNNotificationAction(identifier: "alma.abrir", title: "Abrir", options: [.foreground])
        // Una por tipo: si iOS tapa el texto con el teléfono bloqueado, al menos dice de qué es (Juan, 22-dic-2026; Hub Decisión 150).
        let tipos: [TipoNotif?] = [nil, .urgentes, .huespedes, .equipo, .socios, .pendientes]
        let avisos = tipos.map { UNNotificationCategory(identifier: AjustesNotif.categoria($0), actions: [abrir], intentIdentifiers: [],
                                                        hiddenPreviewsBodyPlaceholder: AjustesNotif.generico($0), options: []) }
        UNUserNotificationCenter.current().setNotificationCategories(Set(avisos + [OrdenarRitmo.categoria()] + Notificaciones.categoriasNotas()))   // los avisos del Ritmo de Ordenar: Ordenar · Mañana (OrdenarRitmo.swift)
    }

    /// `titulo` y `lineas` (del Hub, vozAvisos): lo que terminó en segundo plano llega con la respuesta, no solo el aviso
    /// («Alma · Operación de hoy», el aviso de subtítulo y hasta 3 líneas del resultado). Sin ellos, como antes.
    /// Lo completo está en la tarjeta de Pendientes. Con la app dormida el aviso llega por push (Ticket #28, NotifAlma).
    /// `seDice`: Alma lo va a decir en voz alta (Modo calle, conferencia o la app abierta). Entonces la notificación va callada
    /// (EstadoCalle.notificacionCallada): sin sonido y pasiva, para que Siri no la lea con la voz del iPhone encima de Alma.
    /// `tipo` (Hub #551, `notif_tipo` del aviso): se arma con los ajustes de su tipo (AjustesNotif.swift, NotifArmar.swift).
    /// Sin tipo (los avisos propios de la app, como la pausa del Modo calle), como antes.
    /// `siNoEsta` (avisos del Hub, Ticket #28): si una con el mismo id ya está en el centro (la trajo el push), no se arma otra.
    /// `orbita` (Hub #583 T1.3): el id del anillo o del tema del que habla; al tocarla se abre el chat con ese id.
    /// `abrir` (Juan, 27-nov-2026; Hub avisoAbrir_): a dónde lleva al tocarla (la conversación, la tarjeta o el aviso en su ventanita).
    func mostrar(id: String, texto: String, titulo: String = "", lineas: [String] = [], seDice: Bool = false, tipo: String? = nil, siNoEsta: Bool = false, orbita: String? = nil,
                 abrir: [String: Any]? = nil, quien: String = "", tema: String = "") {
        guard !texto.isEmpty else { return }
        guard !Companero.shared.callaAvisos else { return }   // iPad con el Modo compañero (Juan, 19-nov-2026): llegan al teléfono
        let enLlamada = VozNativa.enLlamadaAhora   // Juan, 27-nov-2026: nada suena ni la anuncia Siri en una llamada
        let clase = AjustesNotif.tipo(tipo)
        let plan = clase.map { AjustesNotif.plan(tipo: $0, ajuste: AjustesNotif.leer()[$0] ?? .deFabrica($0), momento: momentoAhora(seDice: seDice), id: id) }
        if plan?.mostrar == false { return }   // los tres lugares apagados: este tipo no llega
        let armar: () -> Void = {
            let n = UNMutableNotificationContent()
            // Notificación expandible: en el banner se ve el resumen (subtítulo) y al mantenerla presionada se abre el texto completo.
            // Lo mismo que arma la extensión con las push (NotifPush.contenido).
            let c = NotifPush.contenido(texto: texto, titulo: titulo, lineas: lineas, quien: quien, tema: tema)
            n.title = c.titulo; n.subtitle = c.subtitulo; n.body = c.cuerpo
            n.sound = .default; n.threadIdentifier = "alma.retomar"
            if EstadoCalle.notificacionCallada(seDice: seDice, enLlamada: enLlamada) { n.sound = nil; n.interruptionLevel = .passive }   // en una llamada, callada
            n.categoryIdentifier = "alma.aviso"; n.userInfo = ["id": id, "seDice": seDice]
            if let o = NotifPush.idOrbita(orbita) { n.userInfo["orbita"] = o; n.userInfo["titulo"] = titulo }
            if let ab = abrir, let t = ab["t"] as? String, let i = ab["id"] as? String { n.userInfo["abrir"] = ["t": t, "id": i]; n.userInfo["titulo"] = titulo }
            n.userInfo["previo"] = NotifPush.paraVer(titulo: titulo, texto: texto, lineas: lineas, quien: quien, tema: tema)
            if let clase, let plan {
                guard AjustesNotif.leer()[clase]?.vista == .desbloqueado else { self.publicar(n, id: id, plan: plan, tipo: clase); return }
                UNUserNotificationCenter.current().getNotificationSettings { s in
                    DispatchQueue.main.async {
                        var final = plan
                        if AjustesNotif.tapar(soloDesbloqueado: true, muestraSiempre: s.showPreviewsSetting == .always) { final.contenido = .generico }
                        self.publicar(n, id: id, plan: final, tipo: clase)
                    }
                }
                return
            }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: n, trigger: nil))
        }
        conPermiso {
            guard siNoEsta else { armar(); return }
            UNUserNotificationCenter.current().getDeliveredNotifications { l in
                let enCentro = Set(l.map { $0.request.identifier })
                guard NotifPush.mostrarLocal(["id": id], enCentro: enCentro) else { return }
                DispatchQueue.main.async { armar() }
            }
        }
    }

    /// Tocar la notificación (Juan, 27-nov-2026: «nos debe llevar directamente a la conversación o al ítem que se está
    /// notificando para tomar acción»; Hub #583 T1.3): a donde dice el aviso (NotifPush.destino): la conversación del huésped,
    /// la tarjeta en Pendientes o el aviso mismo en su ventanita. Push o local, igual (ContentView la toma).
    /// Con la app cerrada iOS la entrega al abrir: por eso queda guardada en `porAbrir` hasta que la pantalla la tome.
    /// `previo`: lo que decía la notificación, para verlo en el mismo toque (Hub Decisión 150).
    static var porAbrir: (destino: NotifPush.Destino, texto: String, previo: NotifPush.Previo?)?
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler fin: @escaping () -> Void) {
        let u = r.notification.request.content.userInfo
        // Tocaron la alarma de la cocción: ya se enteró; al abrir la app no vuelve a sonar (CoccionJoule.swift).
        if (u["joule"] as? String) == "joule.fin" { DispatchQueue.main.async { CoccionJoule.shared.pararAlarma() }; fin(); return }
        // Tocaron el fin de un Temporizador con Alma: ya se enteró; calla la alarma (y la bocina) (Temporizadores.swift).
        if u["temporizador"] is String { Temporizadores.shared.pararAlarma(); fin(); return }
        // Un aviso del Ritmo de Ordenar (OrdenarRitmo.swift): Ordenar abre Ordenar el teléfono ordenando; Mañana lo pospone.
        if let o = u["ordenar"] as? String {
            let accion = r.actionIdentifier
            Task { @MainActor in OrdenarRitmo.shared.respuesta(id: o, accion: accion); fin() }   // «Mañana» corre sin abrir la app: fin al terminar
            return
        }
        // «Tomando notas» (Conferencia.swift): «Seguir tomando notas» o «Terminar», solo de esa reunión; tocarla abre la app.
        if let id = u["notas"] as? String {
            let accion = r.actionIdentifier
            DispatchQueue.main.async {
                if accion == Notificaciones.notasSeguir { Conferencia.shared.seguir(id: id) }
                if accion == Notificaciones.notasTerminar { Conferencia.shared.terminar(id: id) }
                fin()
            }
            return
        }
        // «Te toca a ti» (TeToca.swift): abre la pestaña del agente que necesita a Juan.
        if let rol = u["tetoca"] as? String ?? NotifPush.teToca(u) {
            if r.actionIdentifier != UNNotificationDismissActionIdentifier { DispatchQueue.main.async { TeToca.shared.desdeNotificacion(rol) } }
            fin(); return
        }
        if r.actionIdentifier != UNNotificationDismissActionIdentifier, let d = NotifPush.destino(u) {
            let titulo = NotifPush.datos(u)?.titulo ?? (u["titulo"] as? String ?? "")
            let texto = NotifPush.pregunta(titulo: titulo)
            let previo = NotifPush.previo(u)
            let id = NotifPush.idAviso(u)
            DispatchQueue.main.async {
                ModoCalle.shared.revisarAviso(id)   // mientras lo revisa, los avisos hablados esperan
                Notificaciones.porAbrir = (d, texto, previo)
                NotificationCenter.default.post(name: .abrirChatOrbita, object: nil)
            }
        }
        fin()
    }

    // MARK: - Alma escuchando (Conferencia: notas de una reunión)

    static let notasSeguir = "alma.notas.seguir", notasTerminar = "alma.notas.terminar"
    /// Con «Terminar»; si las pidieron hablando, también con «Seguir tomando notas» (con el iPhone desbloqueado).
    static func categoriasNotas() -> [UNNotificationCategory] {
        let terminar = UNNotificationAction(identifier: notasTerminar, title: NotasReunionReglas.botonTerminar, options: [])
        let seguir = UNNotificationAction(identifier: notasSeguir, title: NotasReunionReglas.botonSeguir, options: [.authenticationRequired])
        return [UNNotificationCategory(identifier: "alma.notas", actions: [terminar], intentIdentifiers: [], options: []),
                UNNotificationCategory(identifier: "alma.notas.voz", actions: [seguir, terminar], intentIdentifiers: [], options: [])]
    }
    /// Que Alma escucha se avisa en el aparato que escucha: también en el iPad con el Modo compañero. Sin sonido (hay gente
    /// hablando), salvo `suena`. Si mientras tanto terminó, no sale.
    func notas(_ que: String, id: String, titulo: String, texto: String, seguir: Bool, suena: Bool = false) {
        conPermiso {
            DispatchQueue.main.async {
                guard Conferencia.shared.sigue(id) else { return }
                let n = UNMutableNotificationContent()
                n.title = titulo; n.body = texto
                n.sound = suena && !VozNativa.enLlamadaAhora ? .default : nil
                n.threadIdentifier = "alma.notas"; n.categoryIdentifier = seguir ? "alma.notas.voz" : "alma.notas"
                n.userInfo = ["notas": id]
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "notas-" + que + "-" + id, content: n, trigger: nil))
            }
        }
    }
    /// Terminó (o ya se ve en la app): se quitan.
    func quitarNotas(_ id: String, solo: [String] = ["tomando", "avisa", "no-oigo"]) {
        let ids = solo.map { "notas-" + $0 + "-" + id }, c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ids); c.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// El número del ícono: temas por retomar.
    func globo(_ n: Int) {
        conPermiso(pedir: n > 0) { UNUserNotificationCenter.current().setBadgeCount(max(0, n)) }
    }

    /// Con la app abierta, ninguna notificación de Alma sale del sistema: el mensaje llega por la isla (Juan, 17-dic-2026;
    /// AjustesNotif.delSistemaConAppAbierta). Lo de abajo (banner según su tipo) queda por si esa regla cambia.
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler fin: @escaping (UNNotificationPresentationOptions) -> Void) {
        // El fin de la cocción del Joule con la app abierta: suena la alarma de adentro, con «Parar» (CoccionJoule.swift).
        // Va antes que el Modo compañero: la alarma suena en los dos aparatos (un Joule, dos aparatos).
        if (n.request.content.userInfo["joule"] as? String) == "joule.fin" { DispatchQueue.main.async { CoccionJoule.shared.llegoElFin() }; fin([]); return }
        // El fin de un Temporizador con Alma con la app abierta: «Parar» adentro (y el pitido si suena en el celular).
        if n.request.content.userInfo["temporizador"] is String { Temporizadores.shared.llegoElFin(); fin([]); return }
        if Companero.shared.callaAvisos { fin([]); return }   // iPad con el Modo compañero: ni banner ni sonido (Juan, 19-nov-2026)
        // Dentro de la app, solo la isla (Juan, 17-dic-2026; AjustesNotif.delSistemaConAppAbierta): nada del sistema; el
        // mensaje se le pasa a la isla del inicio. Va después del Joule y del Temporizador, que suenan adentro.
        if !AjustesNotif.delSistemaConAppAbierta(deAlma: true) {
            DispatchQueue.main.async { NotificationCenter.default.post(name: .mensajeALaIsla, object: nil) }
            fin([]); return
        }
        // En una llamada (Juan, 27-nov-2026: «las notificaciones no deben cortar la llamada»): se ve, pero sin sonido.
        let callar = !MomentoAviso.puedeSonar(enLlamada: VozNativa.enLlamadaAhora)
        let dar: (UNNotificationPresentationOptions) -> Void = { o in var x = o; if callar { x.remove(.sound) }; fin(x) }
        let u = n.request.content.userInfo
        if let banner = u["banner"] as? Bool {   // armada con los ajustes de su tipo (NotifArmar.swift)
            var o: UNNotificationPresentationOptions = []
            if banner { o.insert(.banner) }
            if (u["sonido"] as? Bool) == true { o.insert(.sound) }
            if (u["lista"] as? Bool) != false { o.insert(.list) }
            dar(o); return
        }
        if (u["seDice"] as? Bool) == true { dar([.list]); return }
        dar([.banner, .sound, .list])
    }
}

extension Notification.Name {
    /// Tocaron una notificación: ContentView abre su destino (la conversación, la tarjeta, el chat o el renglón).
    static let abrirChatOrbita = Notification.Name("alma.notif.abrirChat")
    /// Llegó un mensaje de Alma con la app abierta: la isla del inicio lo toma (AjustesNotif.jsALaIsla).
    static let mensajeALaIsla = Notification.Name("alma.notif.aLaIsla")
}
