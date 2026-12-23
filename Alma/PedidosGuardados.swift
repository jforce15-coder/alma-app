import UIKit

/// Lo que se pide sin internet: guardarlo, preguntar y mandarlo (reglas y porqués en PedidosGuardadosReglas.swift).
/// · Vive en un archivo de la app con la protección de iOS (cifrado; se puede escribir con el teléfono bloqueado) y sin copia
///   a iCloud. Nunca en las preferencias.
/// · Con la señal estable pregunta UNA vez: por voz si hay una conversación con la voz local o el Modo calle espera; si no,
///   con un aviso de la app. Sin un «sí», nada sale.
/// Todo en el hilo principal.
final class PedidosGuardados {
    static let shared = PedidosGuardados()
    typealias R = PedidosGuardadosReglas

    /// La llamada con la voz local (VozNativa) lo pregunta hablando. true: ya lo está diciendo.
    var preguntarPorVoz: ((String) -> Bool)?
    /// ¿Hay una llamada con la voz local? Entonces se espera un silencio en vez de poner el aviso.
    var enVozLocal: () -> Bool = { false }
    /// Lo que pasó al mandarlos, por voz. false: no se pudo decir (sale como notificación).
    var contar: ((String) -> Bool)?

    private var lista: [R.Pedido] = []
    private var cargada = false
    private var preguntado = false, mandando = false
    private weak var enAviso: UIAlertController?
    private var intentos: [String: Int] = [:]
    private var respuestas: [String] = [], fallaron = 0, sinSesion = false
    private var reloj: Timer?
    private var yo: String { ModoCalle.correoDeSesion() ?? "" }

    // MARK: - El archivo

    private static let claveVieja = "respaldo_pendientes"
    private static var archivo: URL? {
        guard var c = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("PedidosGuardados", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? c.setResourceValues(v)
        return c.appendingPathComponent("pedidos.json")
    }

    /// false: el archivo está pero no se puede leer ahora (el teléfono no se ha desbloqueado desde que prendió). No se toca.
    @discardableResult
    private func cargar() -> Bool {
        if cargada { return true }
        guard let u = Self.archivo else { return false }
        if FileManager.default.fileExists(atPath: u.path) {
            guard let d = try? Data(contentsOf: u) else { return false }
            if let l = try? JSONDecoder().decode([R.Pedido].self, from: d) { lista = l }
            else {   // roto: se aparta, no se pisa
                do { try FileManager.default.moveItem(at: u, to: u.appendingPathExtension("roto-\(Int(Date().timeIntervalSince1970))")) } catch { return false }
                VozNativa.shared.anotar("Pedidos guardados: el archivo no se pudo leer; quedó aparte")
            }
        }
        cargada = true
        mudar()
        return true
    }

    /// Lo que guardaba la app de antes en las preferencias: solo se borra de ahí cuando ya está escrito en el archivo.
    private func mudar() {
        let d = UserDefaults.standard
        guard let x = d.data(forKey: Self.claveVieja) else { return }
        guard let v = try? JSONDecoder().decode([R.Viejo].self, from: x) else { return }
        if v.isEmpty || escribir(R.migrar(v, a: lista, de: yo)) { d.removeObject(forKey: Self.claveVieja) }
    }

    /// Escribe y, solo si quedó escrito, cambia la lista.
    @discardableResult
    private func escribir(_ l: [R.Pedido]) -> Bool {
        guard let u = Self.archivo, let d = try? JSONEncoder().encode(l) else { return false }
        do { try d.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } catch { return false }
        lista = l
        return true
    }

    private var mios: [R.Pedido] { cargar(); return R.mios(lista, yo: yo) }

    // MARK: - Guardar y contar

    /// Guarda un pedido y devuelve lo que Alma dice (según quedó o no). `intentado`: ya había salido hacia el Hub.
    func guardar(_ texto: String, id: String, intentado: Bool) -> String {
        guard cargar() else { return R.noPude }
        let p = R.Pedido(id: id, texto: texto, cuando: Date(), de: yo, intentado: intentado ? Date() : nil)
        switch R.agregar(lista, p) {
        case .vacio: return R.noPude
        case .lleno: return R.lleno
        case .si(let l):
            guard escribir(l) else { return R.noPude }
            preguntado = false
            vigilar()
            return R.guardado
        }
    }

    var queGuarde: String { R.queGuarde(mios, ahora: Date(), .current) }

    // MARK: - Preguntar

    /// Falta preguntar (la voz local no se va todavía, VozNativa.vigilarRespaldo).
    var porPreguntar: Bool { !preguntado && !mandando && !mios.isEmpty }

    /// Se fue la señal: al volver se pregunta otra vez.
    func seFue() { preguntado = false }

    /// Hay señal (o se abrió la app): sigue lo que ya tenía el sí y vigila cuándo preguntar por lo demás.
    func hayRed() { mandar(); vigilar() }

    private func vigilar() {
        guard reloj == nil, !mios.isEmpty else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.revisar() }
    }

    private func revisar() {
        let l = mios, s = Senal.shared
        if l.isEmpty || !s.hayRed || (preguntado && !mandando) { reloj?.invalidate(); reloj = nil; return }
        guard R.tocaPreguntar(hay: l.count, hayRed: s.hayRed, buenaDesde: s.buenaDesde, preguntado: preguntado, mandando: mandando, ahora: Date()), enAviso == nil else { return }
        let f = R.pregunta(l, ahora: Date(), .current)
        if enVozLocal() { if preguntarPorVoz?(f) == true { preguntado = true }; return }   // en la llamada: en cuanto haya un silencio
        if ModoCalle.shared.preguntarGuardados(f) { preguntado = true; return }
        guard UIApplication.shared.applicationState == .active, !ModoCalle.shared.atendiendo else { return }
        aviso(l)
    }

    private func aviso(_ l: [R.Pedido]) {
        let ids = Set(l.map { $0.id }), uno = l.count == 1
        let a = UIAlertController(title: uno ? "Guardé un pedido. ¿Lo mando?" : "Guardé \(l.count). ¿Los mando?", message: R.lineas(l, ahora: Date(), .current), preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Mandar", style: .default) { [weak self] _ in self?.siMandar(ids) })
        a.addAction(UIAlertAction(title: "Borrar", style: .destructive) { [weak self] _ in self?.borrar(ids) })
        a.addAction(UIAlertAction(title: uno ? "Dejarlo guardado" : "Dejarlos guardados", style: .cancel))
        if Avisos.mostrar(a) { enAviso = a; preguntado = true }
    }

    /// Lo que contestó a la pregunta hablada → lo que dice Alma, y si sigue escuchando (tras un «no», por si dice «bórralos»).
    /// nil: habló de otra cosa; siguen guardados y lo que dijo se atiende como siempre.
    func contesto(_ t: String, segunda: Bool) -> (frase: String, sigue: Bool)? {
        guard let r = AccionesLocales.shared.reglas else { return nil }
        switch r.sobreGuardados(t) {
        case .otra: return nil
        case .mandar where segunda: return (R.paraBorrar, false)
        case .mandar: siMandar(Set(mios.map { $0.id })); return (R.voy, false)
        case .dejar: return segunda ? (R.siguenYa, false) : (R.siguen, true)
        case .borrar: return (R.borrados(borrar(Set(mios.map { $0.id }))), false)
        }
    }

    // MARK: - Mandar

    @discardableResult
    private func borrar(_ ids: Set<String>) -> Int {
        let antes = lista.count
        return escribir(R.quitar(lista, ids: ids)) ? antes - lista.count : 0
    }

    private func siMandar(_ ids: Set<String>) {
        let l = R.aprobar(lista, ids: ids, ahora: Date())
        if !escribir(l) { lista = l }
        intentos = [:]
        mandar()
    }

    /// Uno por uno, solo los que tienen el sí. Lo que conteste Alma queda también en el Chat con Alma (lo guarda el Hub).
    private func mandar() {
        guard !mandando, Senal.shared.hayRed, cargar() else { return }
        guard let p = R.proximo(lista, yo: yo, ahora: Date()) else { terminar(); return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            sinSesion = true; fallo(p); mandar(); return
        }
        mandando = true
        var b = RespaldoReglas.pedido(token: token, sesion: sesion, texto: p.texto, pedidoId: p.id)
        b["texto"] = R.texto(p, ahora: Date(), .current); b["guardado"] = true
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 90
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { self?.llego(j, p) }
        }.resume()
    }

    private func llego(_ j: [String: Any]?, _ p: R.Pedido) {
        mandando = false
        switch R.veredicto(j, id: p.id) {
        case .hecho(let h):
            if borrar([p.id]) == 0 { lista = R.quitar(lista, ids: [p.id]) }   // no se pudo escribir: aquí ya no sale otra vez, y el Hub conoce su id
            respuestas.append(h); mandar()
        case .falla(let e): if e == "session" { sinSesion = true }; fallo(p); mandar()
        case .enCurso, .nada:   // el mismo id otra vez en un rato: si ya se hizo, el Hub contesta lo mismo
            guard Senal.shared.hayRed else { return }   // al volver la señal sigue (hayRed), con el sí todavía vigente
            intentos[p.id, default: 0] += 1
            if intentos[p.id, default: 0] >= 4 { fallo(p); mandar(); return }
            mandando = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.mandando = false; self?.mandar() }
        }
    }

    /// Pierde el sí, nunca el pedido.
    private func fallo(_ p: R.Pedido) {
        fallaron += 1
        if !escribir(R.soltar(lista, id: p.id)) { lista = R.soltar(lista, id: p.id) }   // en memoria igual: si no, se repetiría sin fin
    }

    private func terminar() {
        let f = R.resumen(respuestas: respuestas, fallaron: fallaron, sesion: sinSesion)
        respuestas = []; fallaron = 0; sinSesion = false
        guard !f.isEmpty else { return }
        VozNativa.shared.anotar("Pedidos guardados: terminé de mandarlos; quedan \(lista.count)")
        if contar?(f) == true { return }
        Notificaciones.shared.mostrar(id: "alma.guardados.\(Int(Date().timeIntervalSince1970))", texto: f, titulo: "Alma")
    }
}
