import AudioToolbox
import Foundation
import UIKit
import UserNotifications

/// La cocción en curso del Joule (Juan, 12-dic-2026: «Una vez emparejado e iniciado, debería empezar un timer y volver a la
/// pantalla de inicio. Debe haber una alarma cuando termine. Y eso debe estar en comunicación con el Joule en todo momento»).
/// Vive fuera de la página de cocina: Joule.swift le cuenta lo que pasa (Iniciar aceptado, la comida entró, cada dato del
/// feed, la conexión, Parar) y esta clase:
///   · guarda la cocción (receta, objetivo, fin previsto) en las preferencias, así sigue aunque se cambie de página o iOS
///     cierre la app (al abrir, AlmaDelegado la retoma y el Joule se reconecta solo);
///   · deja programada desde que el tiempo corre una notificación local con sonido para el fin previsto (time-sensitive si el
///     permiso lo deja; el sonido respeta el modo silencio, como los temporizadores del iPhone) y la reprograma con cada
///     corrección del feed (manda el Joule);
///   · con la app abierta, al terminar suena una alarma dentro de la app (un pitido cada 2,5 s, hasta 10 min) con el botón
///     «Parar»; en una llamada solo vibra, para no pisar la voz de Alma;
///   · le avisa a cualquier página cada vez que cambia lo que se ve (Puente.swift → AlmaCoccion.evento → AlmaJoule.estado y el
///     evento «alma-coccion» de js/sa-nav.js del Hub, que pone «Cocinando: … · faltan …» en la píldora de la hora).
/// El paro forzado (Juan, 29-dic-2026): «Cerrar de todos modos» acaba la cocción aquí aunque el Joule no conteste y deja
/// guardado un paro pendiente (cerrarForzada, abajo), que Joule.swift cumple si el Joule vuelve y sigue calentando. Nunca
/// se cierra sola: lo decide la persona.
/// Las cuentas (el fin previsto, la corrección, la fase, cuándo suena) están en JouleReglas.swift, con sus pruebas.
/// Leer el estado no crea Joule.shared: preguntar desde una página no prende el Bluetooth.
final class CoccionJoule {
    static let shared = CoccionJoule()
    /// Cambió lo que se ve de la cocción: object = el estado para las páginas ([String: Any]).
    static let cambio = Notification.Name("alma.joule.coccion")

    private typealias R = JouleReglas
    private let clave = "joule_coccion"
    private let claveParo = "joule_paro"
    private let idFin = "joule.fin", idAgua = "joule.agua", idParo = "joule.paro"
    private(set) var coccion: JouleReglas.Coccion?
    /// Hay una cocción en curso (o terminada y sin «Parar» todavía).
    var activa: Bool { coccion != nil }
    // Lo último que dijo el Joule (lo pone Joule.swift)
    private var pasoJoule: JouleReglas.Paso = .reposo
    private var agua: Double?
    private var conectado = false
    private var ultimoDato: Date?
    // La alarma dentro de la app
    private var alarma: Timer?
    private var alarmaDesde: Date?
    private weak var aviso: UIAlertController?
    private var latido: Timer?
    private var huellaEmitida: String?
    /// La cocción que ya se acabó aquí (su inicio): el latido del otro aparato no la vuelve a traer.
    private var olvidada: Double?
    /// El paro pendiente (la persona tocó «Cerrar de todos modos» sin que el Joule contestara): si el Joule vuelve y sigue
    /// calentando, Joule.swift le manda el «parar» de verdad. Se cancela con otra cocción y vence a las 12 h.
    private(set) var paro: JouleReglas.ParoPendiente?

    private init() {
        if let d = UserDefaults.standard.data(forKey: clave), let c = try? JSONDecoder().decode(JouleReglas.Coccion.self, from: d) { coccion = c }
        if let d = UserDefaults.standard.data(forKey: claveParo), let x = try? JSONDecoder().decode(JouleReglas.ParoPendiente.self, from: d) {
            if R.paroVigente(x, ahora: Date()) { paro = x } else { UserDefaults.standard.removeObject(forKey: claveParo) }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.revisar()
        }
        ponerLatido()
    }

    /// Al abrir la app (AlmaDelegado): con una cocción guardada, o si iOS abrió la app por el Joule (restauración de
    /// CoreBluetooth), se crea el Joule para que se reconecte solo; y se revisa si ya terminó.
    func alAbrir(porBluetooth: Bool) {
        // Con un paro pendiente también: el Joule se reconecta solo y, si sigue calentando, se para.
        if coccion != nil || porBluetooth || R.paroVigente(paro, ahora: Date()) { _ = Joule.shared }
        revisar()
    }

    var estado: [String: Any] {
        let ahora = Date()
        var e = R.estadoCoccion(coccion, fase: fase(ahora), agua: coccion == nil ? nil : agua, sonando: alarma != nil, ahora: ahora)
        if coccion != nil { e["paso_joule"] = pasoJoule.rawValue }   // para el otro aparato (el latido al Hub)
        return e
    }

    private func fase(_ ahora: Date) -> JouleReglas.Fase? {
        coccion.map { R.fase($0, pasoJoule: pasoJoule, conSenal: R.conSenal(conectado: conectado, ultimoDato: ultimoDato, ahora: ahora), ahora: ahora) }
    }

    // MARK: - Lo que cuenta Joule.swift

    /// El Joule aceptó Iniciar: empieza una cocción nueva (calentando, sin fin previsto todavía).
    func empezar(receta: String?, objetivo: Double, minutos: Int) {
        quitarParo()   // otra cocción: el paro pendiente de la anterior ya no cuenta
        pararAlarmaSola()
        quitarNotificaciones()
        coccion = R.empezarCoccion(receta: receta, objetivo: objetivo, minutos: minutos, ahora: Date())
        guardar()
        emitir(forzar: true)
    }

    /// La comida entró y el Joule aceptó el tiempo: el tiempo corre y queda programada la alarma.
    func tiempoCorre(segundos: Int) {
        guard let c = coccion else { return }
        let antes = c.fin
        coccion = R.ponerFin(c, segundos: segundos, ahora: Date())
        if R.reprogramar(antes: antes, despues: coccion?.fin) { guardar(); programarFin() }
        revisar()
    }

    /// Cada dato del feed: el paso, el agua y lo que falta (corrige el fin previsto).
    func dato(paso: JouleReglas.Paso, agua a: Double?, restante: Int?) {
        pasoJoule = paso
        if let a { agua = a }
        conectado = true; ultimoDato = Date()
        guard let c = coccion else { return }
        let antes = c.fin
        coccion = R.corregirFin(c, restante: restante, ahora: Date())
        if R.reprogramar(antes: antes, despues: coccion?.fin) { guardar(); programarFin() }
        if coccion?.avisoAgua == false, fase(Date()) == .aguaLista {
            coccion?.avisoAgua = true; guardar()
            let t = R.textoAguaLista(objetivo: coccion?.objetivo ?? 56)
            notificar(id: idAgua, titulo: t.titulo, cuerpo: t.cuerpo, en: nil)
        }
        revisar()
    }

    /// El Joule se conectó (listo para hablar) o se desconectó. Sin señal, la cocción sigue contando con el último fin previsto.
    func conexion(_ on: Bool) {
        conectado = on
        if !on { ultimoDato = nil }
        emitir()
    }

    /// En el aparato que no tiene el Joule (un Joule, dos aparatos): la cocción como la late el dueño al Hub. Así la alarma
    /// suena también aquí, con una notificación local para el fin previsto del Hub. fresco = el dueño latió hace menos de
    /// 20 s; si no, la cocción sigue contando sin señal con el último fin previsto.
    func desdeHub(_ e: [String: Any]?, fresco: Bool) {
        let empezo = (e?["empezo"] as? NSNumber)?.doubleValue
        // La que se cerró aquí (también de todos modos: paro.empezo, que sobrevive a cerrar la app) no vuelve por el latido.
        guard let e, (e["activa"] as? Bool) == true, empezo == nil || empezo != olvidada, !R.mismaCoccion(paro?.empezo, empezo) else {
            if fresco, coccion != nil, coccion?.termino == nil { terminarPorParar() }   // el dueño la paró
            conectado = fresco && coccion != nil; emitir()
            return
        }
        let ahora = Date(), antes = coccion
        // El dueño late OTRA cocción, más nueva que la que aquí se seguía: la de aquí se cambia por esa, con su inicio.
        let otra = R.hubLateOtra(local: coccion?.empezo, hub: empezo)
        if otra { pararAlarmaSola(); quitarNotificaciones() }   // la alarma y los avisos eran de la anterior
        if coccion == nil || otra {
            // El otro aparato inició otra cocción después: el paro pendiente de la anterior ya no cuenta (una anterior no lo quita).
            if R.otraCoccionCancela(paro, empezo: empezo) { quitarParo() }
            var c = R.empezarCoccion(receta: e["receta"] as? String, objetivo: (e["objetivo"] as? NSNumber)?.doubleValue ?? 56,
                                     minutos: (e["minutos"] as? NSNumber)?.intValue ?? 0, ahora: ahora)
            if let em = empezo { c.empezo = Date(timeIntervalSince1970: em) }
            c.avisoAgua = true   // el aviso del agua lo da el dueño
            coccion = c
        }
        if let f = (e["fin"] as? NSNumber)?.doubleValue, coccion?.termino == nil { coccion?.fin = Date(timeIntervalSince1970: f) }
        if let p = e["paso_joule"] as? String, let x = JouleReglas.Paso(rawValue: p) { pasoJoule = x }
        if let a = (e["agua"] as? NSNumber)?.doubleValue { agua = a }
        conectado = fresco; ultimoDato = nil
        if coccion != antes { guardar() }
        if otra || R.reprogramar(antes: antes?.fin, despues: coccion?.fin) { programarFin() }
        revisar()
    }

    /// Juan paró el Joule: la cocción se acaba y se quitan la alarma y las notificaciones.
    func terminarPorParar() {
        guard coccion != nil else { return }
        olvidada = coccion?.empezo.timeIntervalSince1970.rounded()
        coccion = nil
        guardar()
        pararAlarmaSola()
        quitarNotificaciones()
        emitir(forzar: true)
    }

    // MARK: - El paro forzado

    /// «Cerrar de todos modos» (lo decidió la persona, aquí o en el otro aparato; nunca sola): la cocción se acaba en este
    /// aparato (tiempo, alarma, notificaciones y la píldora del inicio) y queda el paro pendiente desde `desde`. Devuelve el
    /// inicio de la cocción cerrada (para avisarle al Hub cuál fue).
    @discardableResult
    func cerrarForzada(desde: Date, empezo: Double?, avisado: Bool) -> Double? {
        let e = empezo ?? coccion.map { $0.empezo.timeIntervalSince1970.rounded() }
        paro = R.ParoPendiente(desde: desde, empezo: e, avisado: avisado)
        guardarParo()
        terminarPorParar()
        return e
    }

    /// El Hub ya sabe del cierre.
    func paroAvisado() {
        guard paro != nil, paro?.avisado == false else { return }
        paro?.avisado = true
        guardarParo()
    }

    /// El paro pendiente se cumplió, venció o se canceló (otra cocción).
    func quitarParo() {
        guard paro != nil else { return }
        paro = nil
        guardarParo()
    }

    /// El Joule volvió, seguía encendido y ya se paró: se dice (si la app no está a la vista, con una notificación).
    func avisarParoHecho() {
        quitarParo()
        notificar(id: idParo, titulo: "Joule parado", cuerpo: R.textoParoHecho, en: nil)
    }

    /// El paro pendiente se quitó porque hay otra cocción más nueva: se dice (si la app no está a la vista, con una notificación).
    func avisarParoOtra() {
        notificar(id: idParo, titulo: "Joule", cuerpo: R.textoParoOtra, en: nil)
    }

    private func guardarParo() {
        if let p = paro, let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: claveParo) }
        else { UserDefaults.standard.removeObject(forKey: claveParo) }
    }

    /// «Parar» (el aviso de la app, la notificación tocada o la página): calla la alarma; si la cocción ya terminó, se acaba.
    func pararAlarma() {
        pararAlarmaSola()
        // Terminada (o ya cumplido su fin aunque la app dormía, al tocar la notificación): se acaba y no vuelve a sonar.
        if let c = coccion, c.termino != nil || R.termino(c, pasoJoule: pasoJoule, ahora: Date()) {
            olvidada = coccion?.empezo.timeIntervalSince1970.rounded()
            coccion = nil
            guardar()
            quitarNotificaciones()
        }
        emitir(forzar: true)
    }

    /// La notificación del fin llegó con la app abierta (Notificaciones.willPresent): suena la de adentro.
    func llegoElFin() { revisar() }

    // MARK: - El fin

    /// Revisa si terminó (el Joule dijo «listo» o se cumplió el fin previsto) y, con la app abierta, hace sonar la alarma.
    private func revisar() {
        guard var c = coccion else { emitir(); return }
        let ahora = Date()
        if R.olvidarTerminada(c, ahora: ahora) { pararAlarma(); return }
        if c.termino == nil, R.termino(c, pasoJoule: pasoJoule, ahora: ahora) {
            let antesDelFin = (c.fin ?? ahora) > ahora.addingTimeInterval(1)
            c.termino = ahora; coccion = c; guardar()
            if UIApplication.shared.applicationState != .active, antesDelFin {
                // El Joule dijo «listo» antes del fin previsto: la notificación sale ya (la programada saldría tarde).
                let t = R.textoAlarma(receta: c.receta)
                notificar(id: idFin, titulo: t.titulo, cuerpo: t.cuerpo, en: nil)
            }
        }
        if let t = c.termino, alarma == nil, UIApplication.shared.applicationState == .active, R.alarmaSigue(desde: t, ahora: ahora) { sonar(c) }
        emitir()
    }

    private func programarFin() {
        guard let c = coccion, let f = c.fin, c.termino == nil else { return }
        let espera = f.timeIntervalSinceNow
        guard espera > 1 else { return }
        let t = R.textoAlarma(receta: c.receta)
        notificar(id: idFin, titulo: t.titulo, cuerpo: t.cuerpo, en: espera)
    }

    /// Una notificación local con sonido; time-sensitive si el permiso lo deja. El mismo id reemplaza la programada.
    private func notificar(id: String, titulo: String, cuerpo: String, en espera: TimeInterval?) {
        let centro = UNUserNotificationCenter.current()
        centro.getNotificationSettings { s in
            let armar = {
                let n = UNMutableNotificationContent()
                n.title = titulo; n.body = cuerpo; n.sound = .default
                n.threadIdentifier = "alma.cocina"
                n.userInfo = ["joule": id]
                n.interruptionLevel = s.timeSensitiveSetting == .enabled ? .timeSensitive : .active
                let disparo = espera.map { UNTimeIntervalNotificationTrigger(timeInterval: max(1, $0), repeats: false) }
                centro.add(UNNotificationRequest(identifier: id, content: n, trigger: disparo))
            }
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: armar()
            case .notDetermined: centro.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { armar() } }
            default: break
            }
        }
    }

    private func quitarNotificaciones() {
        let centro = UNUserNotificationCenter.current()
        centro.removePendingNotificationRequests(withIdentifiers: [idFin, idAgua])
        centro.removeDeliveredNotifications(withIdentifiers: [idFin, idAgua])
    }

    // MARK: - La alarma dentro de la app

    private func sonar(_ c: JouleReglas.Coccion) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [idFin])
        alarmaDesde = Date()
        pitar()
        alarma = Timer.scheduledTimer(withTimeInterval: R.alarmaCada, repeats: true) { [weak self] _ in self?.pitar() }
        let t = R.textoAlarma(receta: c.receta)
        let a = UIAlertController(title: t.titulo, message: t.cuerpo, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Parar", style: .default) { [weak self] _ in self?.pararAlarma() })
        if Avisos.mostrar(a) { aviso = a }
        emitir(forzar: true)
    }

    /// Un pitido: con sonido (vibra si el iPhone está en silencio, como un temporizador) o, en una llamada, solo vibra.
    private func pitar() {
        guard let d = alarmaDesde, R.alarmaSigue(desde: d, ahora: Date()) else { pararAlarmaSola(); emitir(); return }
        if R.pitidoConSonido(enLlamada: VozNativa.enLlamadaAhora) { AudioServicesPlayAlertSound(SystemSoundID(1005)) }
        else { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    }

    private func pararAlarmaSola() {
        alarma?.invalidate(); alarma = nil; alarmaDesde = nil
        aviso?.dismiss(animated: true); aviso = nil
    }

    // MARK: - Guardar y avisar

    private func guardar() {
        if let c = coccion, let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: clave) }
        else { UserDefaults.standard.removeObject(forKey: clave) }
        ponerLatido()
    }

    /// Con una cocción, cada 5 s se revisa el fin previsto y la señal (solo corre con la app despierta).
    private func ponerLatido() {
        if coccion == nil { latido?.invalidate(); latido = nil; return }
        guard latido == nil else { return }
        let t = Timer(timeInterval: R.revisarCada, repeats: true) { [weak self] _ in self?.revisar() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        latido = t
    }

    /// A las páginas, solo cuando cambia lo que se ve (JouleReglas.huella).
    private func emitir(forzar: Bool = false) {
        let ahora = Date()
        let h = R.huella(fase: fase(ahora), fin: coccion?.fin, agua: coccion == nil ? nil : agua, sonando: alarma != nil)
        guard forzar || h != huellaEmitida else { return }
        huellaEmitida = h
        NotificationCenter.default.post(name: CoccionJoule.cambio, object: estado)
    }
}
