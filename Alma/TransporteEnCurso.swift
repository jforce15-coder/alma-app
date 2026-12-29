import AVFoundation
import CoreLocation
import Foundation
import UIKit
import UserNotifications

/// El Mandado de transporte en curso, «llévame a casa» (Juan, 18-dic-2026; Hub Decisión 110). Las cuentas están en
/// TransporteReglas.swift, con sus pruebas; aquí solo lo de iOS. Todo en el hilo principal (como CoccionJoule).
///   · La herramienta de la voz pedir_transporte (VozNativa.herramientaCliente): sin medio, la página del inicio muestra las
///     opciones tocables y Alma pregunta «¿Cómo te vas?»; un medio que no es Uber va por la Guía de camino (guiar_camino);
///     Uber: la app toma la ubicación, le pide al Hub el enlace con la ruta lista (transporteUber, apps-script/transporte.js) y
///     abre Uber. Uber sin API: Juan confirma en Uber y Alma no paga.
///   · La espera: Juan dice en cuántos minutos llega (o lo toca en la Pantalla del transporte). Recogido y llegaste salen del
///     GPS (TransporteReglas.recogido / llego) o del botón; nunca se inventan. Con la app en segundo plano, una notificación
///     corta al cambiar de fase.
///   · Se guarda en las preferencias y se retoma al abrir (AlmaDelegado → alAbrir).
///   · Lo-fi: mientras espera y va en camino, la canción de la música de espera (CoroTrabajo.archivo) en bucle, a 0,35 con
///     fundido de 1 s; calla con una llamada abierta y vuelve al colgar; se apaga al llegar.
///   · Cada cambio va a la página que esté a la vista (Puente → AlmaTransporte.evento).
final class TransporteEnCurso: NSObject, CLLocationManagerDelegate {
    static let shared = TransporteEnCurso()
    /// Cambió el transporte: object = el estado para la página ([String: Any]).
    static let cambio = Notification.Name("TransporteEnCurso.cambio")

    private typealias R = TransporteReglas   // solo para lo de adentro (lo público usa el nombre completo)
    private let clave = "transporte_en_curso"
    private let idAviso = "transporte.fase"
    private(set) var transporte: TransporteReglas.Transporte?
    private let gps = CLLocationManager()
    private var muestras: [(Date, Double)] = []
    private var ultimoRecalculo = Date.distantPast
    private var latido: Timer?
    private var reproductor: AVAudioPlayer?
    private var sesionPropia = false

    private override init() {
        super.init()
        if let d = UserDefaults.standard.data(forKey: clave), let t = try? JSONDecoder().decode(R.Transporte.self, from: d) { transporte = t }
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        gps.distanceFilter = kCLDistanceFilterNone
        gps.pausesLocationUpdatesAutomatically = false
        gps.activityType = .automotiveNavigation
    }

    /// Al abrir la app (AlmaDelegado): un transporte guardado sigue (GPS, lo-fi y la página).
    func alAbrir() {
        guard let t = transporte else { return }
        if t.fase == .llegaste { terminar(); return }
        arrancar()
        emitir()
    }

    var estado: [String: Any] { R.estado(transporte) }

    // MARK: - La herramienta de Alma

    /// pedir_transporte { destino?, medio?, minutos?, que?, guardar_casa? } → siempre contesta (texto JSON, ¿es error?).
    func herramienta(_ p: [String: Any], _ listo: @escaping (String, Bool) -> Void) {
        DispatchQueue.main.async { self.correr(p, listo) }
    }

    private func correr(_ p: [String: Any], _ listo: @escaping (String, Bool) -> Void) {
        let que = (p["que"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch que {
        case "estado": listo(json(estadoParaAlma), false); return
        case "cancelar":
            let habia = transporte != nil
            terminar()
            listo(json(habia ? ["ok": true, "cancelado": true, "instruccion": "Di solo que ya lo quitaste; si ya pidió el Uber, que lo cancele en Uber."]
                             : ["ok": true, "nota": "No había un transporte en curso."]), false); return
        case "recogido":
            guard transporte != nil else { listo(json(["error": "No hay un transporte en curso."]), true); return }
            recogido()
            listo(json(["ok": true, "fase": "contigo", "minutos_viaje": transporte?.minutosViaje ?? 0]), false); return
        default: break
        }
        if let m = R.minutos(p), transporte != nil, R.medio(p) == nil {
            llegaEn(m)
            listo(json(["ok": true, "fase": "en_camino", "minutos": max(1, min(60, m)), "instruccion": "Di en una frase que le avisas cuando llegue."]), false); return
        }
        let destino = (p["destino"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let dest = destino.isEmpty ? "casa" : destino
        let guardarCasa = R.guardarCasa(p)
        guard let medio = R.medio(p) else {
            VozNativa.shared.alEvento?(R.eventoOpciones(destino: dest))
            listo(json(["ok": true, "mostradas": true, "instruccion": "Di solo: ¿Cómo te vas?"]), false); return
        }
        guard medio == "uber" else {
            var g: [String: Any] = ["destino": dest, "modo": medio]
            if guardarCasa { g["guardar_casa"] = true }
            GuiaCamino.shared.herramienta(g, listo); return
        }
        pedirUber(dest, guardarCasa: guardarCasa, listo)
    }

    private func pedirUber(_ destino: String, guardarCasa: Bool, _ listo: @escaping (String, Bool) -> Void) {
        let guia = GuiaCamino.shared
        guia.ubicacion { [weak self] loc in
            guard let self else { return }
            guard let loc else { listo(self.json(["error": guia.sinUbicacion()]), true); return }
            var b: [String: Any] = ["destino": destino, "lat": loc.coordinate.latitude, "lng": loc.coordinate.longitude]
            if guardarCasa { b["guardar_casa"] = true }
            guia.llamarHub(b, accion: "transporteUber", timeout: 15) { j in
                guard let j else { listo(self.json(["error": "El Hub no contestó a tiempo. Dile que lo intentas de nuevo en un momento."]), true); return }
                if (j["necesita_casa"] as? Bool) == true { listo(self.json(j), false); return }
                guard (j["ok"] as? Bool) == true, let f = j["fin"] as? [String: Any], let lat = self.num(f["lat"]), let lng = self.num(f["lng"]) else {
                    listo(self.json(["error": (j["error"] as? String) ?? "No pude armar el Uber."]), true); return
                }
                let minutos = (j["minutos_viaje"] as? NSNumber)?.intValue ?? 0
                self.transporte = R.Transporte(medio: "uber", destinoNombre: (j["destino_nombre"] as? String) ?? destino, finLat: lat, finLng: lng,
                                               minutosViaje: minutos, fase: .pedido, fin: nil, totalS: 0,
                                               empezo: String(Int(Date().timeIntervalSince1970 * 1000)), musica: true, distanciaContigo: nil)
                self.muestras = []
                self.guardar()
                self.abrirUber(app: j["enlace_app"] as? String, web: j["enlace"] as? String)
                self.arrancar()
                self.emitir()
                listo(self.json(["ok": true, "destino": self.transporte?.destinoNombre ?? destino, "minutos_viaje": minutos,
                                 "instruccion": "Di: Te dejé el Uber listo; confirma en Uber y dime en cuántos minutos llega."]), false)
            }
        }
    }

    /// Primero la app de Uber (uber://); si no está, el enlace https (m.uber.com) en Safari.
    private func abrirUber(app: String?, web: String?) {
        let w = web.flatMap(URL.init(string:))
        ManosAlma.shared.nav?.actuoAgente()   // lo abre Alma, no la persona (MundoReglas.Rastro)
        guard let a = app.flatMap(URL.init(string:)) else { if let w { UIApplication.shared.open(w) }; return }
        UIApplication.shared.open(a, options: [:]) { ok in if !ok, let w { ManosAlma.shared.nav?.actuoAgente(); UIApplication.shared.open(w) } }
    }

    private var estadoParaAlma: [String: Any] {
        guard let t = transporte else { return ["activo": false, "nota": "No hay un transporte en curso."] }
        var e = R.estado(t)
        if let f = t.fin { e["minutos_faltan"] = max(0, Int((f.timeIntervalSinceNow / 60).rounded())) }
        return e
    }

    // MARK: - Lo que cuenta la página (Puente «transporte»)

    /// Juan dijo (o tocó) en cuántos minutos llega el Uber.
    func llegaEn(_ minutos: Int) {
        guard var t = transporte, t.fase == .pedido || t.fase == .enCamino else { return }
        let l = R.llegaEn(minutos: minutos, ahora: Date())
        t.fase = .enCamino; t.fin = l.fin; t.totalS = l.totalS
        cambiar(t)
    }

    /// Ya lo recogieron (el GPS o el botón).
    func recogido() {
        guard var t = transporte, t.fase == .pedido || t.fase == .enCamino else { return }
        let total = max(1, t.minutosViaje) * 60
        t.fase = .contigo; t.fin = Date().addingTimeInterval(Double(total)); t.totalS = total
        t.distanciaContigo = gps.location.map { R.distancia($0.coordinate.latitude, $0.coordinate.longitude, t.finLat, t.finLng) }
        ultimoRecalculo = Date()
        cambiar(t)
    }

    func cancelar() { terminar() }

    /// El lo-fi encendido o apagado desde la Pantalla del transporte.
    func musica(_ on: Bool) {
        guard var t = transporte, t.musica != on else { return }
        t.musica = on
        cambiar(t)
    }

    // MARK: - El GPS

    private func arrancar() {
        if gps.authorizationStatus == .notDetermined { gps.requestWhenInUseAuthorization() }
        if let modos = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String], modos.contains("location") {
            gps.allowsBackgroundLocationUpdates = true
            gps.showsBackgroundLocationIndicator = true
        }
        gps.startUpdatingLocation()
        ponerLatido()
        revisarMusica()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        guard var t = transporte, let l = ls.last else { return }
        let ahora = Date()
        if l.speed >= 0, l.horizontalAccuracy >= 0, l.horizontalAccuracy <= 65 { muestras.append((l.timestamp, l.speed)) }
        muestras = R.enVentana(muestras, ahora: ahora)
        switch t.fase {
        case .pedido, .enCamino:
            let cubre = muestras.first.map { ahora.timeIntervalSince($0.0) } ?? 0
            if R.recogido(muestras.map { $0.1 }, cubre: cubre) { recogido() }
        case .contigo:
            let d = R.distancia(l.coordinate.latitude, l.coordinate.longitude, t.finLat, t.finLng)
            if l.speed >= 0, R.llego(distancia: d, velocidad: l.speed) {
                t.fase = .llegaste; t.fin = ahora
                cambiar(t)
                DispatchQueue.main.asyncAfter(deadline: .now() + R.cerrarTras) { [weak self] in
                    if self?.transporte?.fase == .llegaste { self?.terminar() }
                }
                return
            }
            if ahora.timeIntervalSince(ultimoRecalculo) >= R.recalcularCada {
                ultimoRecalculo = ahora
                if t.distanciaContigo == nil { t.distanciaContigo = d }
                t.fin = R.finContigo(minutosViaje: t.minutosViaje, restante: d, total: t.distanciaContigo ?? d, ahora: ahora)
                transporte = t; guardar(); emitir()
            }
        case .llegaste: break
        }
    }

    // MARK: - Cambiar, terminar, guardar y avisar

    private func cambiar(_ t: R.Transporte) {
        let antes = transporte?.fase
        transporte = t
        guardar()
        if antes != t.fase, UIApplication.shared.applicationState != .active, let texto = R.aviso(t, ahora: Date()) { notificar(texto) }
        revisarMusica()
        emitir()
    }

    /// Se acaba: GPS apagado, lo-fi fuera y la página cierra la Pantalla del transporte.
    func terminar() {
        transporte = nil
        muestras = []
        guardar()
        gps.stopUpdatingLocation()
        gps.allowsBackgroundLocationUpdates = false
        latido?.invalidate(); latido = nil
        revisarMusica()
        emitir()
    }

    private func guardar() {
        if let t = transporte, let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: clave) }
        else { UserDefaults.standard.removeObject(forKey: clave) }
    }

    private func emitir() { NotificationCenter.default.post(name: TransporteEnCurso.cambio, object: estado) }

    /// Una notificación local corta (con la app en segundo plano). El mismo id reemplaza la anterior.
    private func notificar(_ texto: String) {
        let centro = UNUserNotificationCenter.current()
        centro.getNotificationSettings { s in
            guard [UNAuthorizationStatus.authorized, .provisional, .ephemeral].contains(s.authorizationStatus) else { return }
            let n = UNMutableNotificationContent()
            n.title = "Alma"; n.body = texto; n.sound = .default
            n.threadIdentifier = "alma.transporte"
            centro.add(UNNotificationRequest(identifier: self.idAviso, content: n, trigger: nil))
        }
    }

    /// Cada 2 s con el transporte activo: la llamada se abrió o se cerró (el lo-fi calla o vuelve).
    private func ponerLatido() {
        guard latido == nil else { return }
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.revisarMusica() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        latido = t
    }

    // MARK: - El lo-fi de la espera

    private func revisarMusica() {
        let enLlamada = VozNativa.enLlamadaAhora
        let debe = R.suena(transporte, enLlamada: enLlamada, musicaApp: CoroReglas.musica)
        let suena = reproductor?.isPlaying == true && (reproductor?.volume ?? 0) > 0
        if debe && !suena { entrar() } else if !debe && suena { salir(soltar: !enLlamada) }
        else if !debe && !enLlamada && reproductor?.isPlaying != true && sesionPropia { soltarAudio() }
    }

    private func entrar() {
        if reproductor == nil {
            let ant = UserDefaults.standard.object(forKey: CoroTrabajo.ultimaCancion) as? Int
            let c = CoroReglas.cancion(anterior: ant, azar: Double.random(in: 0..<1))
            UserDefaults.standard.set(c, forKey: CoroTrabajo.ultimaCancion)
            guard let u = CoroTrabajo.archivo(c), let p = try? AVAudioPlayer(contentsOf: u) else { return }
            p.numberOfLoops = -1; p.prepareToPlay(); reproductor = p
        }
        guard let p = reproductor else { return }
        if !sesionPropia {
            do {
                try SesionAudio.poner(.transporte, .playback, opciones: [.mixWithOthers])
                try SesionAudio.activar(.transporte); sesionPropia = true
            } catch { return }
        }
        p.volume = 0
        p.play()
        p.setVolume(R.volumen, fadeDuration: R.fundido)
    }

    /// Fundido de salida; `soltar`: devuelve el audio (no con una llamada abierta: el audio ya es de la llamada).
    private func salir(soltar: Bool) {
        guard let p = reproductor else { return }
        p.setVolume(0, fadeDuration: R.fundido)
        DispatchQueue.main.asyncAfter(deadline: .now() + R.fundido) { [weak self] in
            guard let self, self.reproductor === p, p.volume <= 0.001 else { return }
            p.pause()
            if self.transporte == nil { p.stop(); self.reproductor = nil }
            if soltar { self.soltarAudio() } else { self.sesionPropia = false }
        }
    }

    private func soltarAudio() {
        guard sesionPropia else { return }
        sesionPropia = false
        SesionAudio.soltar(.transporte)
    }

    // MARK: - Ayudas

    private func num(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }

    private func json(_ o: [String: Any]) -> String { GuiaCamino.json(o) }
}
