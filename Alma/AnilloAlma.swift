import Foundation
import UIKit

/// Dónde vive lo que se leyó del anillo: solo en este teléfono. Privado a este archivo.
private enum AnilloGuardado {
    static var carpeta: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Anillo", isDirectory: true) }
    static var archivo: URL { carpeta.appendingPathComponent("memoria.json") }
    static var hay: Bool { FileManager.default.fileExists(atPath: archivo.path) }
    /// nil con el teléfono bloqueado: no se puede abrir.
    static func lee() -> Data? { try? Data(contentsOf: archivo) }
    /// Cifrado con el bloqueo del iPhone y fuera de la copia de iCloud, como el resto de Health. false con el teléfono bloqueado.
    static func escribe(_ d: Data) -> Bool {
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var c = carpeta, v = URLResourceValues()
            v.isExcludedFromBackup = true
            try c.setResourceValues(v)
            try d.write(to: archivo, options: [.atomic, .completeFileProtection])
            return true
        } catch { return false }
    }
    static func borra() { try? FileManager.default.removeItem(at: carpeta) }
}

/// Alma maneja el anillo QRing (Juan, 16-nov-2026, rebanada 2 del anillo): las herramientas de cliente de la voz
/// (anillo_estado, anillo_medidas, anillo_medir_ahora, anillo_ajustes, anillo_buscar; las define el Hub en anillo.js),
/// la pantalla Wearables y la Lectura del anillo que va al Hub (action anilloResumen, como mucho cada 10 min).
/// · Escucha todo lo que manda el anillo (Anillo.swift → .almaAnillo) y guarda lo último con su hora (AnilloDatos.Memoria).
/// · Si el anillo no está conectado lo dice claro: lo que da es lo último leído, con su hora. Nunca inventa.
/// · Lo que lee es dato de salud: sigue la misma cuenta que Health (SaludCuenta). Cada lectura queda con la cuenta que la tomó, cifrada en
///   el teléfono (AnilloGuardado); al cambiar o cerrar la cuenta se borra, y al Hub solo sube con esa misma cuenta (AnilloDatos.Caja).
/// · Lo que se sabe leer está en AnilloDatos.swift (lógica pura, Pruebas/AnilloDatos).
final class AnilloAlma: ObservableObject {
    static let shared = AnilloAlma()
    static let herramientas: Set<String> = ["anillo_estado", "anillo_medidas", "anillo_medir_ahora", "anillo_ajustes", "anillo_buscar"]
    typealias Contestar = (String, Bool) -> Void
    typealias L = AnilloDatos.Lectura

    @Published private var caja = AnilloDatos.Caja()
    /// Lo leído, solo para la cuenta que lo tomó; para cualquier otra, o sin sesión, sale vacío.
    var memoria: AnilloDatos.Memoria { caja.para(SaludCuenta.quien) }
    @Published private(set) var conectado = false
    @Published private(set) var midiendo: AnilloDatos.Medida?
    /// Lo último que pasó (para la pantalla Wearables): «Midiendo…», «72 lpm», «El anillo parpadea».
    @Published var aviso = ""

    private let claveSubida = "anillo_subida"
    /// Lo guardado ya se abrió (o no había); hasta entonces no se escribe encima. `falta`: hay algo leído sin guardar.
    private var abierto = false, falta = false
    /// Cambia con la cuenta: lo que se pidió antes ya no sigue.
    private var turno = 0
    private var pasos = AnilloDatos.PasosDia(), hist = AnilloDatos.RitmoHist()
    private var diaPedido = 0, diaDe: String?   // el día que se está leyendo y la cuenta que lo pidió
    private struct Espera { let id: Int; let quiere: (L) -> Bool; let listo: (L?) -> Void }
    private var esperas: [Espera] = []
    private var siguiente = 0
    private var medicion: (tipo: AnilloDatos.Medida, de: String?, valores: [Int], inicio: Date, fin: (Int?, String?) -> Void)?
    private var relojMedicion: Timer?
    private var sincronizando = false

    /// Donde vivían antes las lecturas, sin su cuenta: se quita al abrir la app (AlmaApp.init), haya o no un anillo guardado.
    static func quitaLoDeAntes() { UserDefaults.standard.removeObject(forKey: "anillo_memoria") }

    private init() {
        abre()
        // Con el teléfono bloqueado el archivo no se abre ni se escribe: lo leído espera en memoria hasta el desbloqueo.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.abre()
            if self.falta { self.guardar() }
        }
        NotificationCenter.default.addObserver(forName: .almaAnillo, object: nil, queue: .main) { [weak self] n in self?.evento(n.userInfo as? [String: Any] ?? [:]) }
        conectado = Anillo.hayGuardado && Anillo.shared.listo
    }

    private var ahora: Double { Date().timeIntervalSince1970 }

    // MARK: - Lo que llega del anillo

    private func evento(_ e: [String: Any]) {
        let tipo = e["tipo"] as? String ?? ""
        switch tipo {
        case "listo":
            conectado = true
            // Al conectar: los pasos y el ritmo de hoy, como mucho cada 30 min (la batería y los ajustes ya los pide Anillo).
            if ahora - (memoria.sync ?? 0) > 1800 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.sincronizar() } }
        case "desconectado", "sin_conexion", "estado", "error":
            conectado = Anillo.shared.listo
        case "firmware":
            if let f = e["firmware"] as? String { anota { $0.firmware = f } }
        default: break
        }
        guard let hex = e["hex"] as? String else { return }
        let l = AnilloDatos.leer(Anillo.bytes(hex))
        anotar(l)
        if let m = medicion, case .medida(let t, let v) = l, t == m.tipo { medicion?.valores.append(v); revisarMedicion() }
        if medicion != nil, case .medidaError(let c) = l { terminarMedicion(nil, "El anillo no pudo medir (código \(c)): que lo tenga bien puesto, ajustado y quieto.") }
        for w in esperas where w.quiere(l) { esperas.removeAll { $0.id == w.id }; w.listo(l) }
    }

    /// Lo único que cambia la memoria: con la cuenta de ahora, y sin ella nada. `pidio`: la cuenta que pidió la lectura, si tardó en llegar.
    private func anota(pidio: String? = nil, _ cambio: (inout AnilloDatos.Memoria) -> Void) {
        let yo = SaludCuenta.quien
        if caja.anota(yo, pidio: pidio ?? yo, cambio) { guardar() }
    }

    /// Guarda en la memoria lo que trae cada paquete.
    private func anotar(_ l: L) {
        let t = ahora
        switch l {
        case .bateria(let n, let c): anota { $0.bateria = .init(v: n, t: t); $0.cargando = c }
        case .ritmoAjustes(let a, let m): anota { $0.ritmoActivo = a; $0.ritmoMinutos = m; $0.ajustesT = t }
        case .pasosInicio, .pasosSinDatos, .pasosParte:
            guard pasos.sumar(l), diaPedido == 0 else { return }
            let p = pasos
            anota(pidio: diaDe) { $0.pasos = .init(v: p.pasos, t: t); $0.kcal = .init(v: p.kcalMostrar, t: t); $0.metros = .init(v: p.metros, t: t); $0.sync = t }
        case .ritmoHistInicio, .ritmoHistSinDatos, .ritmoHistParte:
            guard hist.sumar(l), diaPedido == 0, let r = hist.resumen else { return }
            // La última lectura automática del día también es «el último ritmo», con su hora real.
            let tu = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 + Double(r.ultimoMin * 60)
            anota(pidio: diaDe) {
                $0.ritmoMin = r.min; $0.ritmoMax = r.max; $0.ritmoProm = r.prom
                $0.ritmoUltimoMin = r.ultimoMin; $0.ritmoLecturas = r.lecturas; $0.ritmoDiaT = t
                if tu <= t + 60, tu > ($0.ritmo?.t ?? 0) { $0.ritmo = .init(v: r.ultimo, t: tu) }
                $0.sync = t
            }
        default: return
        }
    }

    /// Abre lo guardado la primera vez que se puede. Lo de otra cuenta, o lo que no se entiende, se borra.
    private func abre() {
        guard !abierto else { return }
        guard AnilloGuardado.hay else { abierto = true; return }
        guard let d = AnilloGuardado.lee() else { return }   // bloqueado: se intenta al desbloquear
        abierto = true
        if !caja.abre(d, SaludCuenta.quien) { AnilloGuardado.borra() }
    }

    private func guardar() {
        abre()
        falta = true
        if abierto, let d = try? JSONEncoder().encode(caja), AnilloGuardado.escribe(d) { falta = false }
        subirSiToca()
    }

    /// La cuenta cambió o se cerró (SaludCuenta.cambio): lo leído se borra de la memoria y del teléfono, y lo que se estaba pidiendo para.
    /// Con la cuenta de Health puesta se vuelve a leer el anillo.
    func cambioLaCuenta() {
        turno += 1
        terminarMedicion(nil, "Cambió la cuenta.")
        pasos = .init(); hist = .init(); diaPedido = -1; diaDe = nil
        caja = .init(); aviso = ""; abierto = true; falta = false
        AnilloGuardado.borra()
        UserDefaults.standard.removeObject(forKey: claveSubida)
        if Anillo.hayGuardado { _ = Anillo.shared.tomarRegistro() }
        let quedan = esperas; esperas = []
        for w in quedan { w.listo(nil) }
        sincronizando = false
        sincronizar()
    }

    // MARK: - Pedir y esperar

    /// Manda un comando y espera el paquete que lo contesta (o nada, a los `segundos`).
    private func pedir(_ comando: String, _ d: [String: Any] = [:], segundos: Double, hasta: @escaping (L) -> Bool, _ listo: @escaping (L?) -> Void) {
        siguiente += 1
        let id = siguiente
        esperas.append(Espera(id: id, quiere: hasta, listo: listo))
        Anillo.shared.comando(comando, d)
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos) { [weak self] in
            guard let self, let w = self.esperas.first(where: { $0.id == id }) else { return }
            self.esperas.removeAll { $0.id == id }; w.listo(nil)
        }
    }

    /// Los pasos y el historial del ritmo de un día, uno tras otro.
    private func leerDia(_ dia: Int, _ listo: @escaping (_ pasosOk: Bool, _ ritmoOk: Bool) -> Void) {
        diaPedido = dia; pasos = .init(); hist = .init()
        let mio = turno
        diaDe = SaludCuenta.quien
        pedir("pasos", ["dia": dia], segundos: 8, hasta: { [weak self] _ in self?.pasos.listo == true }) { [weak self] p in
            guard let self else { return }
            guard mio == self.turno else { return listo(false, false) }   // cambió la cuenta
            self.pedir("ritmoHistorial", ["dia": dia], segundos: 8, hasta: { [weak self] _ in self?.hist.listo == true }) { h in listo(p != nil, h != nil) }
        }
    }

    /// Lee hoy (pasos y ritmo) y la batería. La usan la conexión y la pantalla Wearables. Sin un anillo guardado no toca `Anillo.shared`:
    /// crearlo enciende el Bluetooth y puede pedir su permiso.
    func sincronizar() {
        guard SaludCuenta.puede, Anillo.hayGuardado, Anillo.shared.listo, !sincronizando, medicion == nil else { return }
        sincronizando = true
        let mio = turno
        leerDia(0) { [weak self] _, _ in
            guard mio == self?.turno else { return }
            self?.pedir("bateria", segundos: 4, hasta: { if case .bateria = $0 { return true }; return false }) { _ in self?.sincronizando = false }
        }
    }

    // MARK: - Las herramientas de la voz

    /// Lo que se contesta sin la cuenta de Health (VozNativa pregunta antes de llamar a `correr`).
    static let sinCuenta = "{\"ok\":false,\"nota\":\"Las lecturas del anillo son solo de la cuenta del administrador principal, con su sesión abierta. Dilo así y no inventes datos.\"}"

    func correr(_ nombre: String, _ p: [String: Any], _ contestar: @escaping Contestar) {
        switch nombre {
        case "anillo_estado": estadoHerramienta(p, contestar)
        case "anillo_medidas": medidasHerramienta(p, contestar)
        case "anillo_medir_ahora": medirHerramienta(p, contestar)
        case "anillo_ajustes": ajustesHerramienta(p, contestar)
        case "anillo_buscar":
            guard Anillo.shared.listo else { return contestar(json(sinConexion()), false) }
            buscar(); contestar(json(["ok": true, "hecho": "El anillo está parpadeando."]), false)
        default: contestar("Esta herramienta del anillo no existe en la app.", true)
        }
    }

    private func json(_ d: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// Lo último que se leyó, en frases cortas con su hora.
    func loLeido() -> [String: Any] {
        let m = memoria, a = ahora
        let h = { (t: Double?) -> String in AnilloDatos.hace(t, ahora: a) ?? "" }
        var r: [String: Any] = [:]
        if let b = m.bateria { r["bateria"] = "\(b.v) %" + (m.cargando == true ? ", cargando" : "") + " (\(h(b.t)))" }
        if let p = m.pasos {
            r["actividad_hoy"] = "\(p.v) pasos" + (m.kcal.map { " · \($0.v) kcal" } ?? "") + (m.metros.map { String(format: " · %.1f km", Double($0.v) / 1000) } ?? "") + " (contados \(h(p.t)))"
        }
        if let x = m.ritmo { r["ultimo_ritmo"] = "\(x.v) lpm (\(h(x.t)))" }
        if let x = m.oxigeno { r["ultimo_oxigeno"] = "\(x.v) % (\(h(x.t)))" }
        if let mn = m.ritmoMin, let mx = m.ritmoMax, let pr = m.ritmoProm { r["ritmo_de_hoy"] = "mín \(mn) · máx \(mx) · promedio \(pr) (leído \(h(m.ritmoDiaT)))" }
        if let act = m.ritmoActivo { r["monitoreo_ritmo"] = act ? "encendido, cada \(m.ritmoMinutos ?? 0) min" : "apagado" }
        if let f = m.firmware, !f.isEmpty { r["firmware"] = f }
        if let s = m.sync { r["ultima_sincronizacion"] = h(s) }
        return r
    }

    private func sinConexion() -> [String: Any] {
        if !Anillo.hayGuardado { return ["conectado": false, "nota": "No hay un anillo conectado a la app. Dile que lo conecte desde Health → Anillo; después lo ve en Ajustes → Wearables."] }
        Anillo.shared.buscar()   // que intente reconectarse para la próxima
        var r: [String: Any] = ["conectado": false, "nota": "El anillo no está conectado ahora (lejos, sin batería o apagado). Dilo claro. Lo de lo_ultimo es lo último que se leyó, con su hora; no lo des como de ahora."]
        let l = loLeido(); if !l.isEmpty { r["lo_ultimo"] = l }
        return r
    }

    private func estadoHerramienta(_ p: [String: Any], _ contestar: @escaping Contestar) {
        if AnilloDatos.booleano(p["mostrar"]) == true { NotificationCenter.default.post(name: .abrirWearables, object: nil) }
        guard Anillo.shared.listo else { return contestar(json(sinConexion()), false) }
        pedir("bateria", segundos: 4, hasta: { if case .bateria = $0 { return true }; return false }) { [weak self] l in
            guard let self else { return }
            var r: [String: Any] = ["conectado": true]
            if case .bateria(let n, let c)? = l { r["bateria"] = "\(n) %"; r["cargando"] = c } else { r["bateria"] = "no respondió; lo último: " + ((self.loLeido()["bateria"] as? String) ?? "sin dato") }
            if let f = self.memoria.firmware, !f.isEmpty { r["firmware"] = f }
            if let s = self.memoria.sync { r["ultima_sincronizacion"] = AnilloDatos.hace(s, ahora: self.ahora) ?? "" }
            if AnilloDatos.booleano(p["mostrar"]) == true { r["pantalla"] = "Abrí la pantalla Wearables." }
            contestar(self.json(r), false)
        }
    }

    private func medidasHerramienta(_ p: [String: Any], _ contestar: @escaping Contestar) {
        let dia = max(0, min(6, AnilloDatos.entero(p["dia"]) ?? 0))
        guard Anillo.shared.listo, medicion == nil else {
            var r: [String: Any] = medicion != nil ? ["conectado": true, "nota": "El anillo está midiendo ahora; espera a que termine."] : sinConexion()
            if dia > 0 { r["dia_pedido"] = "Sin conexión no tengo ese día: solo lo último leído de hoy." }
            return contestar(json(r), false)
        }
        leerDia(dia) { [weak self] pOk, hOk in
            guard let self else { return }
            var r: [String: Any] = ["conectado": true, "dia": dia == 0 ? "hoy" : dia == 1 ? "ayer" : "hace \(dia) días"]
            if pOk { r["actividad"] = "\(self.pasos.pasos) pasos · \(self.pasos.kcalMostrar) kcal · " + String(format: "%.1f km", Double(self.pasos.metros) / 1000) }
            else { r["actividad"] = "el anillo no respondió los pasos" }
            if hOk, let h = self.hist.resumen {
                r["ritmo_del_dia"] = "mín \(h.min) · máx \(h.max) · promedio \(h.prom) (\(h.lecturas) lecturas); la última \(h.ultimo) lpm a las \(AnilloDatos.horaDelDia(h.ultimoMin))"
            } else { r["ritmo_del_dia"] = hOk ? "sin lecturas del ritmo ese día (¿monitoreo apagado?)" : "el anillo no respondió el ritmo" }
            if let x = self.memoria.ritmo { r["ultimo_ritmo"] = "\(x.v) lpm (\(AnilloDatos.hace(x.t, ahora: self.ahora) ?? ""))" }
            if let x = self.memoria.oxigeno { r["ultimo_oxigeno_en_vivo"] = "\(x.v) % (\(AnilloDatos.hace(x.t, ahora: self.ahora) ?? ""))" }
            else { r["oxigeno"] = "solo se tiene lo medido en vivo (anillo_medir_ahora con oxigeno)" }
            contestar(self.json(r), false)
        }
    }

    private func medirHerramienta(_ p: [String: Any], _ contestar: @escaping Contestar) {
        if AnilloDatos.booleano(p["cancelar"]) == true {
            let habia = medicion != nil
            terminarMedicion(nil, "Cancelada.")
            return contestar(json(["ok": true, "hecho": habia ? "Detuve la medición." : "No había una medición en curso."]), false)
        }
        guard Anillo.shared.listo else { return contestar(json(sinConexion()), false) }
        let tipo: AnilloDatos.Medida = (p["tipo"] as? String ?? "").lowercased().hasPrefix("ox") ? .oxigeno : .ritmo
        medir(tipo) { [weak self] valor, error in
            guard let self else { return }
            if let v = valor {
                contestar(self.json(["ok": true, "medida": tipo == .ritmo ? "ritmo cardíaco" : "oxígeno en sangre", "valor": tipo == .ritmo ? "\(v) lpm" : "\(v) %", "cuando": "ahora"]), false)
            } else {
                contestar(self.json(["ok": false, "error": error ?? "No se pudo medir."]), false)
            }
        }
    }

    private func ajustesHerramienta(_ p: [String: Any], _ contestar: @escaping Contestar) {
        guard Anillo.shared.listo else { return contestar(json(sinConexion()), false) }
        let cambiar = (p["accion"] as? String ?? "") == "cambiar" || p["activo"] != nil || p["minutos"] != nil
        let responder: (L?) -> Void = { [weak self] l in
            guard let self else { return }
            if case .ritmoAjustes(let a, let m)? = l {
                contestar(self.json(["ok": true, "monitoreo_ritmo": a ? "encendido, cada \(m) min" : "apagado", "cambiado": cambiar]), false)
            } else { contestar(self.json(["ok": false, "error": "El anillo no respondió sus ajustes."]), false) }
        }
        if cambiar {
            ajustar(activo: AnilloDatos.booleano(p["activo"]), minutos: AnilloDatos.entero(p["minutos"]), responder)
        } else {
            pedir("ritmoAjustes", segundos: 4, hasta: AnilloAlma.esAjustes, responder)
        }
    }
    private static func esAjustes(_ l: L) -> Bool { if case .ritmoAjustes = l { return true }; return false }

    // MARK: - Acciones (voz y pantalla Wearables)

    func buscar() { Anillo.shared.comando("buscarAnillo", [:]); aviso = "El anillo está parpadeando." }

    /// Cambia el monitoreo del ritmo y lo vuelve a leer para decir cómo quedó.
    func ajustar(activo: Bool?, minutos: Int?, _ listo: ((L?) -> Void)? = nil) {
        let a = activo ?? memoria.ritmoActivo ?? true
        let m = AnilloDatos.minutosValidos(minutos ?? memoria.ritmoMinutos ?? 30)
        Anillo.shared.comando("ritmoGuardar", ["activo": a, "minutos": m])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.pedir("ritmoAjustes", segundos: 4, hasta: AnilloAlma.esAjustes) { l in
                if case .ritmoAjustes(let a2, let m2)? = l { self?.aviso = a2 ? "Monitoreo encendido, cada \(m2) min." : "Monitoreo apagado." }
                listo?(l)
            }
        }
    }

    /// Mide en vivo (15 a 30 s): espera lecturas buenas, para el anillo y guarda el valor con su hora.
    func medir(_ tipo: AnilloDatos.Medida, _ fin: @escaping (Int?, String?) -> Void) {
        terminarMedicion(nil, "Se empezó otra medición.")
        guard Anillo.shared.listo else { return fin(nil, "El anillo no está conectado.") }
        midiendo = tipo; aviso = tipo == .ritmo ? "Midiendo tu ritmo… quédate quieto." : "Midiendo tu oxígeno… quédate quieto."
        medicion = (tipo, SaludCuenta.quien, [], Date(), fin)
        Anillo.shared.comando(tipo == .ritmo ? "ritmoAhora" : "oxigenoAhora", [:])
        relojMedicion = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.revisarMedicion() }
    }

    private func revisarMedicion() {
        guard let m = medicion else { return }
        let cumplido = Date().timeIntervalSince(m.inicio) >= 30
        if let v = AnilloDatos.medicionLista(m.valores, tipo: m.tipo, tiempoCumplido: cumplido) { terminarMedicion(v, nil) }
        else if cumplido { terminarMedicion(nil, "El anillo no logró una lectura en 30 s: que lo tenga bien puesto y quieto, y lo intentamos otra vez.") }
    }

    private func terminarMedicion(_ valor: Int?, _ error: String?) {
        relojMedicion?.invalidate(); relojMedicion = nil
        guard let m = medicion else { return }
        medicion = nil; midiendo = nil
        Anillo.shared.comando("pararMedicion", ["tipo": m.tipo == .ritmo ? 1 : 3])
        if let v = valor {
            let t = ahora
            if let de = m.de { anota(pidio: de) { if m.tipo == .ritmo { $0.ritmo = .init(v: v, t: t) } else { $0.oxigeno = .init(v: v, t: t) } } }
            aviso = m.tipo == .ritmo ? "\(v) lpm, ahora." : "\(v) % de oxígeno, ahora."
        } else if let e = error { aviso = e }
        m.fin(valor, error)
    }

    // MARK: - La ficha de la llamada y el Hub

    /// «ANILLO DE JUAN …» en la ficha: solo si hay un anillo guardado (si no, Alma no ofrece sus herramientas).
    var ficha: String? {
        guard Anillo.hayGuardado else { return nil }
        return AnilloDatos.ficha(conectado: Anillo.shared.listo, m: memoria, ahora: ahora)
    }

    /// La Lectura del anillo al Hub (anillo.js · anilloResumenGuardar_), como mucho cada 10 min, solo con algo nuevo y con la sesión de la cuenta que lo tomó.
    private func subirSiToca() {
        let ultima = UserDefaults.standard.object(forKey: claveSubida) as? Double
        guard AnilloDatos.tocaSubir(ultimaSubida: ultima, ultimoDato: AnilloDatos.ultimoDato(memoria), ahora: ahora),
              let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
              caja.esDe(SaludCuentaReglas.quien(sesion: sesion, cerrada: LoDeHoy.yo() == nil)), let u = URL(string: url) else { return }
        UserDefaults.standard.set(ahora, forKey: claveSubida)
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 30
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["hub": 1, "action": "anilloResumen", "token": token, "session": sesion,
                                                                  "resumen": AnilloDatos.resumenHub(memoria, conectado: Anillo.shared.listo)])
        URLSession.shared.dataTask(with: r).resume()
    }
}

extension Notification.Name {
    /// Ajustes → Wearables, o Alma con anillo_estado (mostrar: true): abre la pantalla Wearables (Wearables.swift). El objeto,
    /// si viene, es el wearable que se abre directo («anillo», «lentes», «agregar» o el id de unos audífonos).
    static let abrirWearables = Notification.Name("alma.wearables.abrir")
}
