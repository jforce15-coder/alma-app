import ActivityKit
import Combine
import UIKit

/// Las Actividades en vivo de Alma (Juan, 14-dic-2026; Hub «Isla › Avisos del día», T2): lo que muestra la isla del iPhone y
/// la pantalla bloqueada con la app cerrada. Es la ÚNICA entrada que empieza, cambia y termina una (lo revisa el robot):
///   · Los 4: un encargo en curso (quién, su paso y el avance de la salida a la meta) que pasa a «Te toca a ti» con alerta y
///     termina con su resumen, que se queda 15 min. La empieza la app al ver que arranca un encargo.
///   · La llamada con Alma: la pastilla con la roca y el reloj que sube.
///   · Lo que manda una página del Hub por el Puente ({ accion: "actividad" }): el Moment del día (5:00), la música de Alma
///     con el disco holográfico, Jam Studio En vivo · Grabando y la limpieza en curso.
///   · Alma usa el iPhone por ti (MandoEnAlma): cada paso, quién lo hace y Parar.
///   · Ordenar el teléfono (OrdenarFotos): la limpieza de fotos con Los 4 y «2 473 de 8 300», mientras ordena.
///   · Progreso de cada pedido (Juan, 17-dic-2026; Hub Decisión 100): los pedidos fijados en la Isla, con la etapa del que
///     toca y el mini universo del de Los 4 que la hace; si hay varios, rotan (ProgresoReglas, ProgresoPedidos).
///   · Alma en segundo plano (Juan, 16-dic-2026): a la izquierda Alma viva, a la derecha Los 4 (fila o círculo girando).
///     Se empieza al irse Alma de la vista si el audio la mantiene viva; se quita al volver o al soltar el audio
///     (IslaFondoReglas).
/// Qué dice, cuándo alerta, cuándo vence y cuál va primero: ActividadReglas (Pruebas/Actividad). Cómo se ve: la extensión
/// IslaAlma. Apple: solo se empiezan con la app en primer plano (con la app cerrada, push-to-start: T3) y se animan al
/// cambiar su contenido, no con bucles propios.
final class IslaActividades {
    static let shared = IslaActividades()
    typealias R = ActividadReglas

    /// La página que preguntó (Puente): se le cuenta si se encienden o apagan en Ajustes y qué está a la vista.
    var alEvento: (([String: Any]) -> Void)?

    private var subs = Set<AnyCancellable>()
    private var vivas: [R.Tipo: Activity<ActividadAlma>] = [:]
    private var estados: [R.Tipo: R.Estado] = [:]
    private var ultima: [R.Tipo: Date] = [:]
    /// Las que Juan quitó de la pantalla bloqueada: no vuelven hasta que eso termine.
    private var quitadas: Set<R.Tipo> = []
    /// Los 4: desde cuándo nadie trabaja y los pasos que ya estaban al empezar el encargo.
    private var quietoDesde: Date?
    private var pasosBase: Set<String>?
    private var vigia: Task<Void, Never>?
    /// Alma en segundo plano: desde cuándo da vueltas el aro, desde cuándo giran Los 4 y desde qué giro, el último giro y el
    /// reloj del próximo cambio.
    private var aroDesde: Date?
    private var giroDesde: Date?
    private var giroBase: Double = 0
    private var reloj: Timer?

    /// El interruptor «Actividades en vivo» de Alma en Ajustes del iPhone (la app no lo puede encender).
    var habilitadas: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    private var appActiva: Bool { UIApplication.shared.applicationState == .active }

    /// La Actividad del encargo está viva: «Te toca» avisa por ella y no también por notificación (TeToca.notificar).
    var encargoVivo: Bool { vivas[.encargo].map(IslaActividades.vive) ?? false }

    /// Viva: a la vista (también si ya se ve vieja, «stale»: se puede seguir cambiando).
    private static func vive(_ a: Activity<ActividadAlma>) -> Bool { a.activityState == .active || a.activityState == .stale }

    /// Desde SesionesAgentes.arrancar (el arranque de la app), junto a TeToca.
    func arrancar() {
        guard subs.isEmpty else { return }
        adoptar()
        SesionesAgentes.shared.$vista.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.encargo() }.store(in: &subs)
        TeToca.shared.$aviso.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.encargo() }.store(in: &subs)
        VozNativa.shared.$estado.receive(on: DispatchQueue.main).sink { [weak self] e in self?.llamada(e) }.store(in: &subs)
        let nc = NotificationCenter.default
        nc.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self] _ in
            self?.alFondo()
            // Progreso de cada pedido: con fijados vivos, la tarea de fondo los pone al día con la app cerrada.
            Task { @MainActor in ProgresoPedidos.shared.programarFondo() }
        }.store(in: &subs)
        // Alma en segundo plano: se empieza cuando Alma se va de la vista (la app todavía está en primer plano, como pide Apple).
        nc.publisher(for: UIApplication.willResignActiveNotification).sink { [weak self] _ in self?.fondo(alIrse: true) }.store(in: &subs)
        nc.publisher(for: .audioDeAlma).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.fondo() }.store(in: &subs)
        nc.publisher(for: UIApplication.didBecomeActiveNotification).sink { [weak self] _ in
            self?.quitarAviso()   // dentro de la app, el mensaje lo toma la isla de la página (Decisión 103)
            self?.encargo(); self?.llamada(VozNativa.shared.estado); self?.fondo(); self?.contar()
            Task { @MainActor in ProgresoPedidos.shared.cargar(soloFijados: true) }   // los fijados en la Isla, al día
        }.store(in: &subs)
        vigia = Task { [weak self] in
            for await _ in ActivityAuthorizationInfo().activityEnablementUpdates {
                await MainActor.run { self?.contar() }
            }
        }
    }

    /// Las que quedaron de antes (la app se cerró): se retoman las de esta versión; las viejas o ya vencidas se quitan.
    private func adoptar() {
        let ahora = Date()
        for a in Activity<ActividadAlma>.activities {
            let vencida = a.content.state.aviso == nil && (a.content.staleDate.map { $0 < ahora } ?? false)
            // La de Alma Control y «Tomando notas» nunca se retoman: si la app se cerró, ya no trabaja ni escucha.
            if let t = R.Tipo(rawValue: a.attributes.tipo), t != .mando, t != .notas, vivas[t] == nil, IslaActividades.vive(a), !(t.dePagina && vencida) {
                vivas[t] = a; estados[t] = a.content.state
            } else {
                Task { await a.end(nil, dismissalPolicy: .immediate) }
            }
        }
    }

    // MARK: - Los 4

    /// Los 4 como los ve la app ahora (SesionesAgentes) y los pasos que ya hicieron.
    private func agentesAhora() -> (agentes: [R.Agente], pasos: Set<String>) {
        let lista = (SesionesAgentes.shared.vista["agentes"] as? [[String: Any]]) ?? []
        var pasos = Set<String>()
        let agentes: [R.Agente] = SesionesReglas.Rol.allCases.map { rol in
            let d = lista.first { ($0["rol"] as? String) == rol.rawValue } ?? [:]
            for h in SesionesReglas.hist(d["hist"]) { pasos.insert(rol.rawValue + "|" + String(h.ts) + "|" + h.que) }
            let estado = d["estado"] as? String ?? ""
            let corriendo = (d["corriendo"] as? Bool) == true
            return R.Agente(rol: rol.rawValue, nombre: rol.nombre, color: rol.colorHex,
                            activo: TeTocaReglas.activos.contains(estado) || corriendo,
                            trabajando: estado == "trabajando" || corriendo, paso: d["paso"] as? String ?? "")
        }
        return (agentes, pasos)
    }

    private func encargo() {
        let (agentes, pasos) = agentesAhora()
        defer { fondo() }
        let tt = TeToca.shared.aviso.map { (rol: $0.rol, frase: $0.frase) }
        let ahora = Date()
        if agentes.contains(where: { $0.activo }) || tt != nil {
            quietoDesde = nil
            if pasosBase == nil { pasosBase = pasos }
        } else if quietoDesde == nil, estados[.encargo] != nil {
            quietoDesde = ahora
        }
        let hechos = pasos.subtracting(pasosBase ?? pasos).count
        if let e = R.encargo(agentes, teToca: tt, hechos: hechos) {
            poner(.encargo, e)
        } else if let e = estados[.encargo], !e.listo, R.encargoTermina(quietoDesde: quietoDesde, ahora: ahora) {
            terminar(.encargo, con: R.terminado(e))
            pasosBase = nil; quietoDesde = nil
            quitadas.remove(.encargo)
        }
    }

    /// Al irse la app al fondo con «Te toca» a la vista: la alerta de la Actividad (suena y abre la isla) en vez de la
    /// notificación.
    private func alFondo() {
        guard let a = vivas[.encargo], IslaActividades.vive(a), let e = estados[.encargo], R.alertaAlFondo(e) else { return }
        mandar(a, .encargo, e, alerta: true)
    }

    // MARK: - Alma en segundo plano (IslaFondoReglas)

    private typealias F = IslaFondoReglas

    /// Empieza (solo al irse Alma de la vista), cambia o quita la de Alma en segundo plano, y pone el reloj del próximo cambio.
    private func fondo(alIrse: Bool = false) {
        let audio = SesionAudio.activa
        if F.quitar(appActiva: appActiva, audioActivo: audio) && !alIrse {
            if estados[.fondo] != nil || vivas[.fondo] != nil { terminar(.fondo, con: nil, ya: true) }
            quitadas.remove(.fondo)
            reloj?.invalidate(); reloj = nil
            aroDesde = nil; giroDesde = nil; giroBase = 0
            return
        }
        let viva = vivas[.fondo] != nil
        guard viva || (alIrse && F.empezar(audioActivo: audio, yaViva: viva)) else { return }
        let ahora = Date()
        let agentes = agentesAhora().agentes
        let m = F.modo(agentes)
        if aroDesde == nil { aroDesde = ahora }
        let ultimo = estados[.fondo]?.giro ?? giroBase
        if m == .trabajando, giroDesde == nil { giroDesde = ahora; giroBase = F.vueltaEntera(ultimo) }
        if m == .reposo { giroDesde = nil; giroBase = ultimo }
        let e = IslaFondoReglas.estado(agentes, aroDesde: aroDesde ?? ahora, giroDesde: giroDesde, giroBase: giroBase, ahora: ahora)
        if viva { poner(.fondo, e) } else { self.empezar(.fondo, e, aunInactiva: true) }
        guard vivas[.fondo] != nil else { return }
        let prox = F.proxima(m, aroDesde: aroDesde ?? ahora, giroDesde: giroDesde, ahora: ahora)
        reloj?.invalidate()
        let t = Timer(fire: prox.addingTimeInterval(0.05), interval: 0, repeats: false) { [weak self] _ in self?.fondo() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        reloj = t
    }

    // MARK: - Progreso de cada pedido (los fijados en la Isla, ProgresoReglas; Hub Decisión 100)

    private var fijados: [ProgresoReglas.Fijado] = []
    private var lineaRoles: [Int] = []
    private var relojProgreso: Timer?

    /// Lo llama ProgresoPedidos cada vez que llegan los fijados del Hub (al fijar, al volver a la app, de fondo).
    func progreso(_ f: [ProgresoReglas.Fijado], linea: [Int]) {
        fijados = f; lineaRoles = linea
        rotar()
    }

    /// La Actividad «progreso» con el fijado que toca (o se termina si no queda ninguno vivo). Con la app a la vista, un
    /// reloj la hace rotar y quita el completado a su hora; con la app cerrada cambia en cada vuelta de la tarea de fondo
    /// (las Actividades no corren bucles propios).
    private func rotar() {
        relojProgreso?.invalidate(); relojProgreso = nil
        let ahora = Date(), colores = LosCuatroIsla.colores
        guard let e = ProgresoReglas.actividad(fijados, ahora: ahora, linea: lineaRoles,
                                               color: { colores[max(0, min(colores.count - 1, $0))] }) else {
            if estados[.progreso] != nil || vivas[.progreso] != nil { terminar(.progreso, con: nil, ya: true) }
            quitadas.remove(.progreso)
            return
        }
        poner(.progreso, e)
        let vivos = ProgresoReglas.vivos(fijados, ahora: ahora)
        guard appActiva, vivos.count > 1 || vivos.contains(where: { $0.quitarEn != nil }) else { return }
        let cada = ProgresoReglas.rotarCada
        let prox = Date(timeIntervalSince1970: ((ahora.timeIntervalSince1970 / cada).rounded(.down) + 1) * cada)
        let t = Timer(fire: prox.addingTimeInterval(0.05), interval: 0, repeats: false) { [weak self] _ in self?.rotar() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        relojProgreso = t
    }

    // MARK: - La llamada con Alma

    private func llamada(_ v: VozNativa.Estado) {
        if v == .conectando || v == .hablando {
            let desde = estados[.llamada]?.desde ?? Date()
            poner(.llamada, R.Estado(titulo: "Alma", linea: v == .conectando ? "Conectando…" : "En llamada contigo", color: R.coral,
                                     desde: desde, enlace: R.enlace(tipo: .llamada)))
        } else if estados[.llamada] != nil || vivas[.llamada] != nil || quitadas.contains(.llamada) {
            terminar(.llamada, con: nil)
            quitadas.remove(.llamada)
        }
    }

    // MARK: - Ordenar el teléfono (la limpieza de fotos, OrdenarFotos.ordenarTodo)

    /// Mientras Alma ordena las fotos: «Los 4 · Ordenando tus fotos · 2 473 de 8 300» con la barra. La empieza la app al
    /// tocar «Ordenar» (está a la vista, como pide Apple); OrdenarFotos ya la manda sin pasarse (OrdenarRioReglas.islaToca).
    func ordenar(hechos: Int, total: Int, pausado: Bool) {
        poner(.limpieza, R.ordenar(hechos: hechos, total: total, pausado: pausado, colores: SesionesReglas.Rol.allCases.map { $0.colorHex }))
    }

    /// Al terminar (o al parar), se quita.
    func ordenarTermina() {
        terminar(.limpieza, con: nil, ya: true)
        quitadas.remove(.limpieza)
    }

    // MARK: - Alma usa el iPhone por ti (MandoEnAlma)

    /// Cada paso. Empieza al tocar «Hazlo» (Alma está a la vista, como pide Apple). → true si la isla lo está diciendo: con
    /// «Te toca» ya alertó ella y no va también una notificación.
    func mando(paso: String, hechos: Int, espera: Bool) -> Bool {
        let quien = SesionesReglas.Rol.navegador
        poner(.mando, R.mando(paso: paso, hechos: hechos, espera: espera, quien: quien.nombre, color: quien.colorHex,
                              puntos: SesionesReglas.Rol.allCases.map { R.Punto(color: $0.colorHex, on: $0 == quien) }))
        return vivas[.mando].map(IslaActividades.vive) ?? false
    }

    func mandoTermina() {
        terminar(.mando, con: nil, ya: true)
        quitadas.remove(.mando)
    }

    // MARK: - Alma escuchando (Conferencia: el modo conferencia y las notas de una reunión)

    /// La Actividad «Tomando notas» está a la vista (si no, Conferencia avisa con la notificación).
    var notasVivas: Bool { habilitadas && (vivas[.notas].map(IslaActividades.vive) ?? false) }
    /// Mientras escucha, su estado (se vuelve a mandar cada minuto: R.notasLate); nil al terminar, y no queda ninguna.
    func notas(_ e: R.Estado?) {
        if let e { poner(.notas, e); return }
        terminar(.notas, con: nil, ya: true)
        quitadas.remove(.notas)
        for a in Activity<ActividadAlma>.activities where a.attributes.tipo == R.Tipo.notas.rawValue {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: - Lo que manda una página del Hub (Puente, { accion: "actividad" })

    /// { que: "poner", tipo, … } · { que: "quitar", tipo } · { que: "estado" } → lo que está a la vista y si están encendidas.
    func desdePagina(_ d: [String: Any]) -> [String: Any] {
        switch d["que"] as? String ?? "" {
        case "poner":
            if let p = R.dePagina(d, ahora: Date()) {
                poner(p.0, R.conservar(p.1, antes: estados[p.0], trajoDesde: d["desde"] != nil, trajoFin: d["fin"] != nil || d["segundos"] != nil))
            }
        case "quitar":
            if let t = R.Tipo(rawValue: d["tipo"] as? String ?? ""), t.dePagina {
                terminar(t, con: nil)
                quitadas.remove(t)
            }
        default: break
        }
        return resumen
    }

    var resumen: [String: Any] {
        ["habilitadas": habilitadas, "activas": vivas.keys.map { $0.rawValue }.sorted(),
         "aviso": R.avisoAjustes(habilitadas: habilitadas) ?? NSNull()]
    }

    private func contar() { alEvento?(resumen) }

    // MARK: - El toque en la isla (alma://isla?…, AlmaApp.onOpenURL)

    static func abrir(_ u: URL, _ nav: Navegador) {
        // Con la app recién abierta, la escena tarda un momento (como TeToca.desdeNotificacion).
        switch R.destino(u) {
        case .teToca(let rol): TeToca.shared.desdeNotificacion(rol)
        case .sesiones: DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NotificationCenter.default.post(name: .abrirSesiones, object: nil) }
        case .pagina(let p): nav.abrir(texto: "https://hub.spacioam.com" + p)
        case .app: break
        }
    }

    // MARK: - El aviso de Alma en la isla (Hub Decisión 103, AvisoFormaReglas)

    /// El aviso que está en la isla y en cuál Actividad va.
    private var avisoActual: R.Aviso?
    private var avisoEn: R.Tipo?
    private var pendientes = AvisoFormaReglas.Pendientes()
    private var salida: Timer?

    /// Un push de Alma con la app fuera de la vista (AlmaDelegado: el Hub lo manda con content_available y iOS despierta a
    /// la app). Fuera de la app, la notificación de Alma entra en la isla del iPhone unos segundos y se vuelve un número
    /// junto a Los 4 (AvisoFormaReglas.llega; en no molestar, solo el número). Va en la Actividad de Alma que esté
    /// viva (AvisoFormaReglas.donde), sin alerta propia: la notificación ya avisó y nunca suenan dos. Sin Actividad viva, iOS
    /// no deja empezar una desde el fondo: queda la notificación de siempre. → true si la puso.
    @discardableResult
    func avisoDePush(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard !appActiva, let d = NotifPush.datos(userInfo), !d.prueba, AvisoFormaReglas.vaEnIsla(decide: d.decide, isla: d.isla) else { return false }   // Hub Decisión 117
        let ahora = Date()
        let vivasYa = vivas.filter { IslaActividades.vive($0.value) }.map { $0.key }
        let momento = AvisoFormaReglas.Momento(conferencia: Conferencia.shared.activa,
                                llamada: VozNativa.shared.estado == .conectando || VozNativa.shared.estado == .hablando)
        guard AvisoFormaReglas.forma(hay: true, decide: d.decide, momento: momento, appAbierta: false, actividadViva: !vivasYa.isEmpty) != .sistema,
              let t = AvisoFormaReglas.donde(vivas: vivasYa), let e = estados[t] else { return false }
        let aps = userInfo["aps"] as? [String: Any]
        let cuerpo = ((aps?["alert"] as? [String: Any])?["body"] as? String) ?? (aps?["alert"] as? String) ?? ""
        let rol = SesionesReglas.Rol.allCases.firstIndex { $0.rawValue == d.rol }
        if !AvisoFormaReglas.vigente(avisoActual, ahora: ahora) { pendientes = .init() }
        let l = AvisoFormaReglas.llega(pendientes, id: d.id, texto: d.titulo + " " + cuerpo,
                                       urgente: AvisoFormaReglas.urgente(nivel: aps?["interruption-level"] as? String ?? ""), momento: momento, ahora: ahora)
        pendientes = l.pendientes
        var av = AvisoFormaReglas.aviso(id: d.id, titulo: d.titulo.isEmpty ? cuerpo : d.titulo, linea: d.titulo.isEmpty ? "" : (d.lineas.first ?? cuerpo),
                         decide: d.decide, los4: d.los4, rol: rol, momento: momento, cuantos: l.pendientes.lista.count, entra: l.entra, ahora: ahora)
        av.reservado = d.soloDesbloqueado
        // Si estaba en otra Actividad, se le quita de ahí: un solo aviso en la isla.
        if let viejo = avisoEn, viejo != t, let ev = estados[viejo] { avisoActual = nil; avisoEn = nil; poner(viejo, ev) }
        avisoActual = av; avisoEn = t
        poner(t, e)
        if l.entra { saleEn(av) }
        return true
    }

    /// El aviso ya entró: vuelven Los 4 y él queda como un número. iOS deja correr la app unos segundos más; si la duerme
    /// antes, la isla lo quita sola a la misma hora (staleDate, AvisoFormaReglas.enLaIsla).
    private func saleEn(_ av: R.Aviso) {
        salida?.invalidate()
        var tarea = UIBackgroundTaskIdentifier.invalid
        let fin = { if tarea != .invalid { UIApplication.shared.endBackgroundTask(tarea); tarea = .invalid } }
        tarea = UIApplication.shared.beginBackgroundTask(withName: "aviso-isla") { fin() }
        let t = Timer(fire: av.entraHasta, interval: 0, repeats: false) { [weak self] _ in
            if let self, self.avisoActual == av, let donde = self.avisoEn, let e = self.estados[donde] {
                self.avisoActual = AvisoFormaReglas.yaEntro(av)
                self.poner(donde, e)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: fin)   // Activity.update va en otra tarea
        }
        RunLoop.main.add(t, forMode: .common)
        salida = t
    }

    /// Al volver a la app (o al vencer): la Actividad vuelve a lo suyo.
    private func quitarAviso() {
        pendientes = .init()
        guard let t = avisoEn else { return }
        avisoActual = nil; avisoEn = nil
        if let e = estados[t] { poner(t, e) }
    }

    // MARK: - Empezar, cambiar y terminar (solo aquí)

    private func poner(_ t: R.Tipo, _ e0: R.Estado) {
        guard !quitadas.contains(t) else { return }
        // El aviso de Alma va solo en la Actividad que lo lleva, mientras esté vigente (AvisoFormaReglas).
        let e = AvisoFormaReglas.conAviso(e0, avisoEn == t ? avisoActual : nil, ahora: Date())
        if let a = vivas[t], !IslaActividades.vive(a) {
            // Juan la quitó de la pantalla bloqueada (o iOS la terminó): no vuelve hasta que eso termine.
            vivas[t] = nil
            if a.activityState == .dismissed { quitadas.insert(t); return }
        }
        let antes = estados[t], ahora = Date()
        if let a = vivas[t] {
            guard R.actualizar(antes: antes, ahora: e, tipo: t, ultima: ultima[t], reloj: ahora) else { return }
            estados[t] = e; ultima[t] = ahora
            mandar(a, t, e, alerta: R.alerta(antes: antes, ahora: e, appActiva: appActiva))
        } else {
            empezar(t, e)
        }
        // El Moment se va solo cuando se acaba su cuenta (si la app sigue despierta; si no, se ve vencido hasta que vuelva).
        if t == .moment, let f = e.fin {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(1, f.timeIntervalSinceNow + 1)) { [weak self] in
                if self?.estados[.moment]?.fin == f { self?.terminar(.moment, con: nil) }
            }
        }
    }

    private func contenido(_ t: R.Tipo, _ e: R.Estado) -> ActivityContent<R.Estado> {
        ActivityContent(state: e, staleDate: e.aviso.map(AvisoFormaReglas.seVeHasta) ?? R.vence(t, ahora: Date(), fin: e.fin), relevanceScore: R.relevancia(t, teToca: e.teToca))
    }

    private func empezar(_ t: R.Tipo, _ e: R.Estado, aunInactiva: Bool = false) {
        // Apple: se empieza con la app en primer plano y con el interruptor encendido. Si no, se intenta al volver. Alma en
        // segundo plano se empieza al irse de la vista (inactiva: todavía en primer plano, a punto de irse al fondo).
        let enFrente = appActiva || (aunInactiva && UIApplication.shared.applicationState == .inactive)
        guard habilitadas, enFrente, R.bytes(e, tipo: t) < R.bytesMax else { return }
        if let s = R.sobra(activas: Array(vivas.keys), nueva: t) {
            if s == t { return }
            terminar(s, con: nil, ya: true)
        }
        do {
            vivas[t] = try Activity.request(attributes: ActividadAlma(tipo: t.rawValue), content: contenido(t, e), pushType: nil)
            estados[t] = e; ultima[t] = Date()
            contar()
        } catch {
            print("Actividad en vivo \(t.rawValue): no empezó (\(error.localizedDescription))")
        }
    }

    private func mandar(_ a: Activity<ActividadAlma>, _ t: R.Tipo, _ e: R.Estado, alerta: Bool) {
        let c = contenido(t, e)
        let aviso = alerta ? AlertConfiguration(title: LocalizedStringResource(stringLiteral: e.titulo),
                                                body: LocalizedStringResource(stringLiteral: e.linea), sound: .default) : nil
        Task { await a.update(c, alertConfiguration: aviso) }
    }

    /// Termina la de ese tipo: con su resumen (se queda lo que diga ActividadReglas.quedaTrasTerminar) o ya.
    private func terminar(_ t: R.Tipo, con final: R.Estado?, ya: Bool = false) {
        let ultimoEstado = final ?? estados[t]
        estados[t] = nil; ultima[t] = nil
        guard let a = vivas.removeValue(forKey: t) else { return }
        let queda = ya ? 0 : R.quedaTrasTerminar(t)
        let fin = ultimoEstado.map { ActivityContent(state: $0, staleDate: nil) }
        Task { await a.end(fin, dismissalPolicy: queda > 0 ? .after(Date().addingTimeInterval(queda)) : .immediate) }
        contar()
    }
}
