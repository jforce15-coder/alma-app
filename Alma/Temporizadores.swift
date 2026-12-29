import AudioToolbox
import Foundation
import UIKit
import UserNotifications

/// Temporizadores con Alma (Juan, 12-dic-2026; Hub apps-script/temporizador.js y js/sa-nav.js AlmaTemporizador). Las cuentas
/// están en TemporizadorReglas.swift, con sus pruebas; la bocina, en BocinaTemporizador.swift.
///   · Se piden hablando (la herramienta «temporizador» de la voz, que llega aquí desde VozNativa) o por chat (el Hub los
///     pone y la página le pide a la app que sincronice). La lista vive en el Hub; este aparato cuida los suyos.
///   · Al pedir uno: ¿se ven tus bocinas en el Wi-Fi? En casa la bocina cuenta y suena (el celular avisa en silencio); afuera,
///     una notificación local con sonido para el fin, que suena aunque la app esté cerrada. Mientras la bocina no confirma,
///     la notificación queda con sonido (si la bocina no lo toma, suena el celular).
///   · Con la app abierta, al terminar sale «Parar» y, si suena en el celular, un pitido cada 2,5 s hasta 2 min (en una
///     llamada solo vibra). «Parar» también calla la bocina.
///   · A cualquier página: AlmaTemporizador.evento({ lista, sonando }) cada vez que cambia (Puente.swift), para el halo.
final class Temporizadores {
    static let shared = Temporizadores()
    /// Cambió la lista o lo que suena: object = el estado para las páginas ([String: Any]).
    static let cambio = Notification.Name("alma.temporizadores")

    typealias R = TemporizadorReglas
    private let claveLista = "temporizadores_lista", claveAvisos = "temporizadores_avisos", claveSonados = "temporizadores_sonados", claveCola = "temporizadores_bocina", claveQuitados = "temporizadores_quitados"
    let aparato = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    private(set) var lista: [R.Temporizador] = []
    private var avisos: [String: String] = [:]        // id → huella de la notificación programada
    private var sonados: [String] = []                // los míos que ya sonaron aquí
    private var enBocina = ""                         // la huella de lo que la bocina tiene en su cola
    private var entregando = false
    private var bocina: BocinasGoogleReglas.Bocina?   // la última bocina vista en casa
    private var sonando: Set<String> = []
    private var alarma: Timer?
    private var alarmaDesde: Date?
    private weak var aviso: UIAlertController?
    private var reloj: Timer?
    private var huellaHub: String?
    private var pidiendo = false
    private var ultimaSync = Date.distantPast

    private init() {
        let d = UserDefaults.standard
        if let x = d.data(forKey: claveLista), let l = try? JSONDecoder().decode([R.Temporizador].self, from: x) { lista = l }
        avisos = d.dictionary(forKey: claveAvisos) as? [String: String] ?? [:]
        sonados = d.stringArray(forKey: claveSonados) ?? []
        enBocina = d.string(forKey: claveCola) ?? ""
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.revisar()
            self.sincronizar(reclamar: R.reclamar(pagina: false, aparato: self.aparato), forzar: true)
        }
        ponerReloj()
    }

    var mios: [R.Temporizador] { R.mios(lista, aparato: aparato) }
    var estado: [String: Any] { R.estadoPagina(lista, sonando: sonando) }

    // MARK: - La herramienta de la voz (VozNativa.herramientaCliente)

    /// poner · ver · cancelar. listo(la frase que dice Alma, es error) en el hilo principal.
    func herramienta(_ p: [String: Any], _ listo: @escaping (String, Bool) -> Void) {
        DispatchQueue.main.async {
            switch R.accion(p) {
            case "poner": self.poner(p, listo)
            case "cancelar": self.cancelar(p, listo)
            default: self.ver(listo)
            }
        }
    }

    private func poner(_ p: [String: Any], _ listo: @escaping (String, Bool) -> Void) {
        guard let s = R.segundos(p) else { listo("Falta de cuánto tiempo: pregúntale.", true); return }
        if let e = R.motivo(segundos: s, corriendo: R.vivos(mios, ahora: Date()).count) { listo(e, true); return }
        let nombre = R.nombre(p["nombre"])
        // Sin internet la bocina no puede bajar su alarma: lo cuida el celular.
        let buscar: (@escaping (BocinasGoogleReglas.Bocina?) -> Void) -> Void = { fin in
            if Senal.shared.hayRed { BocinaTemporizador.shared.buscar(espera: R.esperaBuscar, fin) } else { fin(nil) }
        }
        buscar { [weak self] b in
            guard let self else { return }
            if let b { self.bocina = b }
            let donde = R.donde(veBocina: b != nil)
            self.hub(["accion": "poner", "segundos": s, "nombre": nombre, "aparato": self.aparato, "donde": donde.rawValue]) { j in
                let ahora = Date()
                let nuevo: R.Temporizador
                if let j, (j["ok"] as? Bool) == true, let t = R.desdeHub([j["t"] ?? NSNull()]).first {
                    nuevo = t
                    self.lista = R.unir(hub: self.delHub(j["lista"]), antes: self.lista, aparato: self.aparato, ahora: ahora)
                } else if let j, (j["ok"] as? Bool) == false, let e = j["error"] as? String, e != "session" {
                    listo(e, true); return
                } else {   // sin internet o sin sesión: vive solo aquí (igual suena)
                    nuevo = R.local(segundos: s, nombre: nombre, donde: donde, aparato: self.aparato, ahora: ahora)
                    self.lista = R.podar(self.lista + [nuevo], ahora: ahora)
                }
                VozNativa.shared.anotar("Temporizador de " + R.texto(Double(s)) + (donde == .casa ? " · en casa: a la bocina" : " · afuera: en el celular"))
                listo(R.respuestaPoner(nuevo, enCasa: donde == .casa), false)
                self.aplicar()
            }
        }
    }

    private func ver(_ listo: @escaping (String, Bool) -> Void) {
        hub(["accion": "ver", "aparato": aparato, "marcas": R.marcas(mios)]) { j in
            if let j, (j["ok"] as? Bool) == true { self.lista = R.unir(hub: self.delHub(j["lista"]), antes: self.lista, aparato: self.aparato, ahora: Date()); self.aplicar() }
            listo(R.respuestaVer(self.lista, ahora: Date()), false)
        }
    }

    private func cancelar(_ p: [String: Any], _ listo: @escaping (String, Bool) -> Void) {
        let cual = (p["cual"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        hub(["accion": "cancelar", "cual": cual]) { j in
            let ahora = Date()
            var quitados: [R.Temporizador]
            if let j, (j["ok"] as? Bool) == true {
                quitados = R.desdeHub(j["quitados"])
                let locales = R.cuales(self.lista.filter { $0.id.hasPrefix("l") }, cual: cual, ahora: ahora)
                quitados += locales
                let fuera = Set(locales.map { $0.id })
                self.lista = R.unir(hub: self.delHub(j["lista"]), antes: self.lista.filter { !fuera.contains($0.id) }, aparato: self.aparato, ahora: ahora)
            } else {   // sin internet: se quita aquí
                quitados = R.cuales(self.lista, cual: cual, ahora: ahora)
                let fuera = Set(quitados.map { $0.id })
                self.lista = self.lista.filter { !fuera.contains($0.id) }
                self.quitadosSinRed = Array((self.quitadosSinRed + fuera.filter { !$0.hasPrefix("l") }).suffix(20))   // el Hub aún los tiene
            }
            listo(R.respuestaCancelar(quitados, quedan: R.vivos(self.lista, ahora: ahora).count), false)
            self.aplicar()
        }
    }

    // MARK: - La lista del Hub

    /// Pide la lista otra vez. reclamar: «nuevos» (la página acaba de pedir uno por chat) o «viejos» (el iPhone toma los de la
    /// computadora). Sin forzar, como mucho una vez cada 20 s.
    func sincronizar(reclamar: String?, forzar: Bool = false) {
        DispatchQueue.main.async {
            guard !self.pidiendo, forzar || reclamar != nil || Date().timeIntervalSince(self.ultimaSync) > 20 else { self.emitir(); return }
            self.pidiendo = true
            let pedir: (R.Donde?) -> Void = { donde in
                var b: [String: Any] = ["accion": "ver", "aparato": self.aparato, "marcas": R.marcas(self.mios)]
                if let reclamar, let donde { b["reclamar"] = reclamar; b["donde"] = donde.rawValue }
                self.hub(b) { j in
                    self.pidiendo = false
                    self.ultimaSync = Date()
                    guard let j, (j["ok"] as? Bool) == true else { self.emitir(); return }
                    self.lista = R.unir(hub: self.delHub(j["lista"]), antes: self.lista, aparato: self.aparato, ahora: Date())
                    self.aplicar()
                }
            }
            if reclamar != nil {
                BocinaTemporizador.shared.buscar(espera: R.esperaBuscar) { b in
                    if let b { self.bocina = b }
                    pedir(R.donde(veBocina: b != nil))
                }
            } else { pedir(nil) }
        }
    }

    /// El latido del iPhone al Hub (Companero.swift) trae la huella de la lista: si cambió (uno pedido por chat o por la
    /// secretaria en una llamada), se pide entera.
    func huellaDelHub(_ h: String) {
        DispatchQueue.main.async {
            guard h != self.huellaHub else { return }
            self.huellaHub = h
            self.sincronizar(reclamar: R.reclamar(pagina: false, aparato: self.aparato), forzar: true)
        }
    }

    /// Quitados sin internet: el Hub todavía no lo sabe. Sin esto volvían a la lista (y sonaban) al volver la señal.
    private var quitadosSinRed: [String] {
        get { UserDefaults.standard.stringArray(forKey: claveQuitados) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: claveQuitados) }
    }
    /// La lista del Hub sin esos, y se le pide que los quite. Cuando ya no vienen, se olvidan.
    private func delHub(_ x: Any?) -> [R.Temporizador] {
        let antes = quitadosSinRed, l = R.desdeHub(x)
        guard !antes.isEmpty else { return l }
        let r = R.sinQuitados(l, quitados: antes)
        quitadosSinRed = r.avisar
        r.avisar.forEach { id in hub(["accion": "cancelar", "cual": id]) { _ in } }
        return r.quedan
    }

    private func hub(_ cuerpo: [String: Any], _ listo: @escaping ([String: Any]?) -> Void) {
        guard Senal.shared.hayRed else { DispatchQueue.main.async { listo(nil) }; return }   // sin internet, al momento
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            DispatchQueue.main.async { listo(nil) }; return
        }
        var b = cuerpo; b["hub"] = 1; b["action"] = "temporizador"; b["token"] = token; b["session"] = sesion
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 8
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        URLSession.shared.dataTask(with: r) { d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { listo(j) }
        }.resume()
    }

    // MARK: - La bocina y las notificaciones

    /// Lleva la bocina y las notificaciones a lo que dice la lista (en el hilo principal).
    private func aplicar() {
        let ahora = Date()
        lista = R.podar(lista, ahora: ahora)
        // 1 · En casa la bocina cuenta: se le pasa la cola si cambió lo que tiene.
        let casa = R.paraBocina(mios, ahora: ahora), h = R.huellaCola(casa)
        if h != enBocina, !entregando {
            if let b = bocina {
                entregando = true
                let ids = Set(casa.map { $0.id })
                BocinaTemporizador.shared.entregar(R.colaBocina(casa, ahora: Date()), a: b) { [weak self] ok, por in
                    guard let self else { return }
                    self.entregando = false
                    self.enBocina = h   // con o sin éxito: no se reintenta en bucle
                    UserDefaults.standard.set(h, forKey: self.claveCola)
                    VozNativa.shared.anotar("Temporizador en la bocina: " + por)
                    if !ids.isEmpty { self.marcar(ids, ok ? .bocina : .celular) }
                    self.aplicar()
                }
            } else if !casa.isEmpty {
                marcar(Set(casa.map { $0.id }), .celular)   // en casa pero sin bocina a la vista: el celular
                aplicar(); return
            }
        }
        // 2 · Las notificaciones de los míos (con sonido salvo que la bocina lo tenga).
        let pl = R.plan(programadas: avisos, mios: mios, ahora: ahora)
        pl.poner.forEach { notificar($0) }
        if !pl.quitar.isEmpty {
            let ids = pl.quitar.map { R.prefijoAviso + $0 }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        }
        (pl.quitar + pl.olvidar).forEach { avisos.removeValue(forKey: $0) }
        guardar()
        revisar()
        ponerReloj()
    }

    private func marcar(_ ids: Set<String>, _ s: R.Suena) {
        var cambio = false
        for i in lista.indices where ids.contains(lista[i].id) && lista[i].suena != s.rawValue { lista[i].suena = s.rawValue; cambio = true }
        guard cambio else { return }
        guardar()
        hub(["accion": "ver", "aparato": aparato, "marcas": R.marcas(mios)]) { _ in }   // que el chat sepa dónde suena
    }

    private func notificar(_ t: R.Temporizador) {
        guard let a = R.aviso(t, ahora: Date()) else { return }
        avisos[t.id] = R.huellaAviso(t)
        let centro = UNUserNotificationCenter.current()
        centro.getNotificationSettings { s in
            let armar = {
                let n = UNMutableNotificationContent()
                n.title = a.titulo; n.body = a.cuerpo
                n.sound = a.sonido ? .default : nil
                n.threadIdentifier = R.hilo
                n.userInfo = ["temporizador": t.id]
                n.interruptionLevel = a.sonido && s.timeSensitiveSetting == .enabled ? .timeSensitive : .active
                let disparo = UNTimeIntervalNotificationTrigger(timeInterval: max(1, a.espera), repeats: false)
                centro.add(UNNotificationRequest(identifier: a.id, content: n, trigger: disparo))   // el mismo id reemplaza la anterior
            }
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: armar()
            case .notDetermined: centro.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { armar() } }
            default: break
            }
        }
    }

    // MARK: - El fin

    /// La notificación llegó con la app abierta (Notificaciones.willPresent): suena adentro.
    func llegoElFin() { DispatchQueue.main.async { self.revisar() } }

    /// ¿Terminó alguno de los míos? Con la app abierta: «Parar» y, si suena en el celular, el pitido.
    private func revisar() {
        let ahora = Date()
        let nuevos = mios.filter { $0.fin <= ahora && $0.fin > ahora.addingTimeInterval(-R.alarmaDura) && !sonados.contains($0.id) }
        guard !nuevos.isEmpty else { emitir(); return }
        sonados = Array((sonados + nuevos.map { $0.id }).suffix(40))
        UserDefaults.standard.set(sonados, forKey: claveSonados)
        if UIApplication.shared.applicationState == .active { sonar(nuevos) }
        emitir()
    }

    private func sonar(_ ts: [R.Temporizador]) {
        ts.forEach { sonando.insert($0.id) }
        let enBocina = !R.celularSuenaEnCasa && ts.allSatisfy { $0.suena == R.Suena.bocina.rawValue }
        if enBocina {
            DispatchQueue.main.asyncAfter(deadline: .now() + R.suenaBocina) { [weak self] in
                guard let self, self.alarma == nil else { return }
                ts.forEach { self.sonando.remove($0.id) }; self.aviso?.dismiss(animated: true); self.emitir()
            }
        } else if alarma == nil {
            alarmaDesde = Date()
            pitar()
            alarma = Timer.scheduledTimer(withTimeInterval: R.alarmaCada, repeats: true) { [weak self] _ in self?.pitar() }
        }
        let ids = ts.map { R.prefijoAviso + $0.id }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        let f = R.textoFin(ts, enBocina: enBocina)
        aviso?.dismiss(animated: false)
        let a = UIAlertController(title: f.titulo, message: f.cuerpo, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Parar", style: .default) { [weak self] _ in self?.pararAlarma() })
        if Avisos.mostrar(a) { aviso = a }
    }

    /// Un pitido: con sonido (vibra si el iPhone está en silencio) o, en una llamada, solo vibra.
    private func pitar() {
        guard let d = alarmaDesde, Date().timeIntervalSince(d) < R.alarmaDura else { pararAlarmaSola(); sonando.removeAll(); emitir(); return }
        if VozNativa.enLlamadaAhora { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        else { AudioServicesPlayAlertSound(SystemSoundID(1005)) }
    }

    private func pararAlarmaSola() {
        alarma?.invalidate(); alarma = nil; alarmaDesde = nil
        aviso?.dismiss(animated: true); aviso = nil
    }

    /// «Parar» (el aviso, la notificación tocada o la página): calla el celular y, si sonaba en la bocina, la bocina (se le
    /// vuelve a pasar la cola con lo que falta).
    func pararAlarma() {
        DispatchQueue.main.async {
            let enBocina = self.sonando.contains { id in self.lista.first(where: { $0.id == id })?.suena == R.Suena.bocina.rawValue }
            self.pararAlarmaSola()
            self.sonando.removeAll()
            if enBocina {
                let ahora = Date()
                self.lista = self.lista.filter { !($0.fin <= ahora && $0.dueno == self.aparato && $0.suena == R.Suena.bocina.rawValue) }
                self.enBocina = "parar"   // fuerza otra entrega (sin el que ya sonó; vacía, la para)
            }
            self.aplicar()
        }
    }

    // MARK: - Guardar y avisar

    private func guardar() {
        let d = UserDefaults.standard
        if let x = try? JSONEncoder().encode(lista) { d.set(x, forKey: claveLista) }
        d.set(avisos, forKey: claveAvisos)
    }

    /// Con alguno de los míos corriendo y la app despierta, cada segundo se revisa si terminó.
    private func ponerReloj() {
        let hay = mios.contains { $0.fin > Date().addingTimeInterval(-1) }
        if !hay { reloj?.invalidate(); reloj = nil; return }
        guard reloj == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.revisar()
            if !self.mios.contains(where: { $0.fin > Date().addingTimeInterval(-1) }) { self.reloj?.invalidate(); self.reloj = nil }
        }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        reloj = t
    }

    private var huellaEmitida = ""
    /// A las páginas, solo cuando cambia lo que se ve.
    private func emitir() {
        let e = estado
        let h = (try? JSONSerialization.data(withJSONObject: e)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        guard h != huellaEmitida else { return }
        huellaEmitida = h
        NotificationCenter.default.post(name: Temporizadores.cambio, object: e)
    }

    /// La página lo pide (Puente.swift): el estado ahora, aunque no haya cambiado.
    func estadoParaPagina() -> [String: Any] { huellaEmitida = ""; return estado }
}
