import UIKit

/// Lo que se pide sin internet: guardarlo, preguntar y mandarlo (reglas y porqués en PedidosGuardadosReglas.swift).
/// · Vive en un archivo de la app con la protección de iOS (cifrado; se puede escribir con el teléfono bloqueado) y sin copia
///   a iCloud. Nunca en las preferencias.
/// · Con la señal estable pregunta UNA vez: por voz si hay una conversación con la voz local o el Modo calle espera; si no,
///   con un aviso de la app. Sin un «sí», nada sale. Se vuelve a preguntar al abrir la app, tras un fallo o si el sí se venció.
/// · Mientras espera ese sí, nada que suene a sí o a no va al Hub (`atiende`): allá confirmaría el borrador que haya pendiente.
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
    private var preguntadoEn = Date.distantPast, noAntes = Date.distantPast
    private weak var enAviso: UIAlertController?
    /// La pregunta hablada que espera respuesta, cuándo dijo que sí hablando, y el pedido que salió y todavía no tiene respuesta.
    private var pregunta: R.Pregunta?
    private var siDicho = Date.distantPast
    private var enCamino: String?
    private var leidos: Set<String> = []          // ya se preguntaron en esta vuelta (de a 3)
    private var trasFallo: Set<String> = []       // ya se volvió a preguntar por ellos después de un fallo
    private var noEsMio = false                   // dijo que lo guardado sin sesión no es suyo
    private var intentos: [String: Int] = [:]
    private var respuestas: [R.Respuesta] = [], fallaron = 0, sinRespuesta = 0, sinSesion = false
    /// ¿El Hub ya contestó alguna vez con pedido_id? Solo así se repite solo: uno viejo lo haría dos veces.
    private static let claveIds = "guardados_hub_ids"
    private var conoceIds: Bool { UserDefaults.standard.bool(forKey: Self.claveIds) }
    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in self?.alFrente() }
    }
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
            preguntado = false; leidos = []
            vigilar()
            return R.guardado
        }
    }

    /// Lo que sigue de un pedido recién guardado: queda uno solo. nil: no se pudo juntar.
    func juntar(_ id: String, con t: String) -> String? {
        guard cargar(), let p = lista.first(where: { $0.id == id }), p.de == yo,
              let l = R.completar(lista, id: id, texto: JuntaVozReglas.unir(p.texto, t)), escribir(l) else { return nil }
        return R.guardado
    }

    var queGuarde: String { R.queGuarde(mios, ahora: Date(), .current) }

    // MARK: - Preguntar

    /// Falta preguntar (la voz local no se va todavía, VozNativa.vigilarRespaldo).
    var porPreguntar: Bool { !preguntado && !mandando && Date() >= noAntes && !mios.isEmpty }
    /// Hay una pregunta en el aire: todavía no se cambia de voz.
    var esperaSiONo: Bool { R.esperando(pregunta, ahora: Date()) }

    /// Se fue la señal: al volver se pregunta otra vez.
    func seFue() { otraVez() }

    /// Hay señal (o se abrió la app): sigue lo que ya tenía el sí y vigila cuándo preguntar por lo demás.
    func hayRed() { mandar(); vigilar() }

    /// Se abrió la app otra vez: se pregunta una vez más, si no se acaba de preguntar.
    private func alFrente() {
        guard Date().timeIntervalSince(preguntadoEn) > R.gracia else { return }
        otraVez()
        if Senal.shared.hayRed { hayRed() }
    }

    /// `olvidar` false: hay una pregunta en el aire y lo ya leído en esta vuelta no se vuelve a leer en ella.
    private func otraVez(en s: TimeInterval = 0, olvidar: Bool = true) {
        preguntado = false; if olvidar { leidos = [] }; noAntes = Date().addingTimeInterval(s); vigilar()
    }

    private var sinDueno: [R.Pedido] { cargar(); return noEsMio ? [] : R.sinDueno(lista, yo: yo) }

    private func vigilar() {
        guard reloj == nil, !mios.isEmpty || !sinDueno.isEmpty else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.revisar() }
    }

    private func revisar() {
        let l = mios, s = Senal.shared, ajenos = sinDueno
        if l.isEmpty && ajenos.isEmpty || !s.hayRed || (preguntado && !mandando && ajenos.isEmpty) { reloj?.invalidate(); reloj = nil; return }
        guard enAviso == nil, !esperaSiONo else { return }
        let ahora = Date()
        if !ajenos.isEmpty, UIApplication.shared.applicationState == .active, !ModoCalle.shared.atendiendo, !enVozLocal() { avisoDeQuien(ajenos); return }
        // Los que van saliendo con su sí no se preguntan otra vez (tras la falla de otro, se repetirían).
        let q = R.porPreguntar(l, ahora: ahora)
        guard R.tocaPreguntar(hay: q.count, hayRed: s.hayRed, buenaDesde: s.buenaDesde, preguntado: preguntado, mandando: mandando, noAntes: noAntes, ahora: ahora) else { return }
        if enVozLocal() {   // en la llamada: en cuanto haya un silencio
            let f = preguntar(R.proximaTanda(q), quedan: q.count)
            if preguntarPorVoz?(f) == true { yaPregunte() } else { pregunta = nil; leidos = [] }
            return
        }
        let f = preguntar(R.proximaTanda(q), quedan: q.count)
        if ModoCalle.shared.preguntarGuardados(f) { yaPregunte(); return }
        pregunta = nil; leidos = []
        guard UIApplication.shared.applicationState == .active, !ModoCalle.shared.atendiendo else { return }
        aviso(q)
    }

    private func yaPregunte() { preguntado = true; preguntadoEn = Date() }

    /// Los pedidos completos: el sí de la tarjeta vale para los que se ven en ella.
    private func aviso(_ l: [R.Pedido]) {
        let ids = Set(l.map { $0.id }), uno = l.count == 1
        let a = UIAlertController(title: uno ? "Guardé un pedido. ¿Lo mando?" : "Guardé \(l.count). ¿Los mando?", message: R.lineas(l, ahora: Date(), .current), preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Mandar", style: .default) { [weak self] _ in self?.siMandar(ids) })
        a.addAction(UIAlertAction(title: "Borrar", style: .destructive) { [weak self] _ in self?.borrar(ids) })
        a.addAction(UIAlertAction(title: uno ? "Dejarlo guardado" : "Dejarlos guardados", style: .cancel))
        if Avisos.mostrar(a) { enAviso = a; yaPregunte() }
    }

    /// Lo que se guardó sin sesión, al entrar una cuenta: sin decir qué es, y sin un «sí» no pasa a ser de nadie.
    private func avisoDeQuien(_ l: [R.Pedido]) {
        let ids = Set(l.map { $0.id }), uno = l.count == 1, quien = yo
        let a = UIAlertController(title: uno ? "¿Es tuyo?" : "¿Son tuyos?", message: R.deQuien(l, ahora: Date(), .current), preferredStyle: .alert)
        a.addAction(UIAlertAction(title: uno ? "Sí, es mío" : "Sí, son míos", style: .default) { [weak self] _ in
            guard let self, self.yo == quien else { return }
            if self.escribir(R.adoptar(self.lista, ids: ids, yo: quien)) { self.otraVez() }
        })
        a.addAction(UIAlertAction(title: "No", style: .cancel) { [weak self] _ in self?.noEsMio = true })
        if Avisos.mostrar(a) { enAviso = a }
    }

    /// Arma la pregunta de esta tanda. El sí vale solo para estos ids, y se espera desde que se termina de decir (`oida`).
    private func preguntar(_ l: [R.Pedido], quedan: Int, mas: Bool = false) -> String {
        leidos.formUnion(l.map { $0.id })
        pregunta = R.Pregunta(ids: Set(l.map { $0.id }), dicha: Date())
        return R.pregunta(l, quedan: quedan, mas: mas, ahora: Date(), .current)
    }

    /// Terminó de decir la pregunta: desde ahora se espera el sí o el no.
    func oida() { pregunta = R.oida(pregunta, ahora: Date()) }

    /// Lo que contesta el teléfono, con o sin señal: el sí o el no a «¿Los mando?», y «¿qué guardaste?», «manda lo guardado» y
    /// «borra lo guardado» si hay algo. `sigue`: al terminar de decirlo se escucha la respuesta (y se llama `oida`).
    /// nil: es otra cosa y se atiende como siempre. hablado false (Modo instrucción): no se pregunta por voz.
    func atiende(_ t: String, hablado: Bool = true) -> (frase: String, sigue: Bool)? {
        guard let r = AccionesLocales.shared.reglas else { return nil }
        let dijo = r.sobreGuardados(t).rawValue, l = mios
        let saliendo = mandando || l.contains { R.vigente($0, ahora: Date()) }
        if R.frenaElGrupo(frena: r.frena(t), preguntando: pregunta != nil, saliendo: saliendo) {
            pregunta = nil
            return (parar() + " Los demás siguen guardados.", false)
        }
        if var p = pregunta {
            pregunta = nil
            let suyos = l.filter { p.ids.contains($0.id) }
            switch R.responde(p, dijo: dijo, ahora: Date()) {
            case .nada: break
            case .mandar:
                guard Senal.shared.hayRed else { return (R.sinSenal, false) }
                siMandar(p.ids); siDicho = Date()
                let faltan = R.porPreguntar(l, leidos: leidos, fuera: p.ids, ahora: Date())
                if faltan.isEmpty { return (R.voy, false) }
                return (R.voy + " " + preguntar(R.proximaTanda(faltan), quedan: faltan.count, mas: true), true)
            case .dejar:
                if p.borrar { return (R.siguenYa, false) }
                p.borrar = true; p.repetida = false; p.dicha = Date(); p.oida = nil; pregunta = p
                return (R.siguen, true)
            case .borrar: return (R.borrados(borrar(p.ids)), false)
            case .paraBorrar, .repetir:
                if p.repetida { return (R.siguenYa, false) }
                p.repetida = true; p.dicha = Date(); p.oida = nil; pregunta = p
                return (p.borrar ? R.paraBorrar : R.repite, true)
            case .releer:
                if p.repetida || suyos.isEmpty { return (R.siguenYa, false) }
                let f = p.borrar ? R.preguntaBorrar(suyos, ahora: Date(), .current) : R.pregunta(suyos, quedan: suyos.count, ahora: Date(), .current)
                p.repetida = true; p.dicha = Date(); p.oida = nil; pregunta = p
                return (f, true)
            case .rendirse: return (R.siguenYa, false)
            }
        }
        let no = r.negativa(t)
        switch R.trasElSi(dijo: dijo, claro: no == .clara, dudoso: no == .dudosa, saliendo: saliendo, lleva: Date().timeIntervalSince(siDicho)) {
        case .parar: return (parar(), false)
        case .deAcuerdo: return (R.deAcuerdo, false)
        case .van: return (R.van, false)
        case .nada: break
        }
        guard !l.isEmpty, case .hacer(let a) = r.entender(t) else { return nil }
        switch a {
        case .queGuarde: return (R.queGuarde(l, ahora: Date(), .current), false)
        case .mandarGuardados, .borrarGuardados:
            let borra = a == .borrarGuardados
            if !borra, !Senal.shared.hayRed { return (R.sinSenal, false) }
            guard hablado else { otraVez(); return (R.enLaApp, false) }
            let q = borra ? l : R.porPreguntar(l, ahora: Date())
            guard !q.isEmpty else { return (R.van, false) }   // todos ya tienen su sí y van saliendo
            leidos = []; yaPregunte()
            let tanda = R.proximaTanda(q), f = preguntar(tanda, quedan: q.count)
            guard borra else { return (f, true) }
            pregunta?.borrar = true
            return (R.preguntaBorrar(tanda, ahora: Date(), .current), true)
        default: return nil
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
        intentos = intentos.filter { !ids.contains($0.key) }
        mandar()
    }

    /// «No», «espera», «para» cuando ya van saliendo: lo que falta no sale y sigue guardado; se dice cuántos ya habían salido.
    private func parar() -> String {
        let salieron = respuestas.count + sinRespuesta + (enCamino == nil ? 0 : 1)
        let x = R.parar(lista, yo: yo, enCamino: enCamino)
        trasFallo.formUnion(mios.map { $0.id })   // acaba de decir que no: no se le vuelve a preguntar enseguida
        yaPregunte(); siDicho = .distantPast
        if !escribir(x.lista) { lista = x.lista }
        if !mandando { enCamino = nil }
        return R.pare(faltaban: x.faltaban, salieron: salieron)
    }

    /// Uno por uno, solo los que tienen el sí. Lo que conteste Alma queda también en el Chat con Alma (lo guarda el Hub).
    private func mandar() {
        guard !mandando, Senal.shared.hayRed, cargar() else { return }
        vencer()
        guard let p = R.proximo(lista, yo: yo, ahora: Date()) else { terminar(); return }
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            sinSesion = true; fallo(p, sesion: true); mandar(); return
        }
        mandando = true; enCamino = p.id
        let tanda = Set(lista.filter { R.vigente($0, ahora: Date()) }.map { $0.id })
        var b = RespaldoReglas.pedido(token: token, sesion: sesion, texto: p.texto, pedidoId: p.id)
        for (k, v) in R.campos(p, ahora: Date(), .current) { b[k] = v }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 90
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        URLSession.shared.dataTask(with: r) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { self?.llego(j, p, tanda) }
        }.resume()
    }

    /// Un sí de hace más de 2 min que no alcanzó a salir: se suelta y se pregunta otra vez.
    private func vencer() {
        let v = R.vencidos(lista, ahora: Date())
        guard !v.isEmpty else { return }
        let l = v.reduce(lista) { R.soltar($0, id: $1) }
        if !escribir(l) { lista = l }
        if let c = enCamino, v.contains(c) { enCamino = nil }
        otraVez()
    }

    private func llego(_ j: [String: Any]?, _ p: R.Pedido, _ tanda: Set<String>) {
        mandando = false
        if (j?["pedido_id"] as? String) == p.id { UserDefaults.standard.set(true, forKey: Self.claveIds) }
        let v = R.veredicto(j, id: p.id)
        // El Hub contestó: la tanda sigue sin cortes y su sí no se vence por lo que tardó este.
        if v != .nada { let l = R.renovar(lista, ids: tanda, ahora: Date()); if !escribir(l) { lista = l } }
        switch v {
        case .hecho(let h, let c):
            enCamino = nil
            if borrar([p.id]) == 0 { lista = R.quitar(lista, ids: [p.id]) }   // no se pudo escribir: aquí ya no sale otra vez, y el Hub conoce su id
            respuestas.append(R.Respuesta(texto: p.texto, hablar: h, clase: c)); mandar()
        case .falla(let e): if e == "session" { sinSesion = true }; fallo(p, sesion: e == "session"); mandar()
        case .enCurso, .nada:   // el mismo id otra vez en un rato: si ya se hizo, el Hub contesta lo mismo
            intentos[p.id, default: 0] += 1
            guard let en = R.reintento(conoceIds: conoceIds, sigueEnEso: v == .enCurso, aprobado: siDe(p), intentos: intentos[p.id, default: 0], ahora: Date()) else { fallo(p, perdido: true); mandar(); return }
            guard Senal.shared.hayRed else { return }   // al volver la señal sigue (hayRed), si el sí todavía vale
            mandando = true
            DispatchQueue.main.asyncAfter(deadline: .now() + en) { [weak self] in
                guard let self else { return }
                self.mandando = false
                if self.siDe(p) == nil { self.fallo(p, perdido: true) }   // dijo que no mientras tanto: ya había salido, no se repite
                self.mandar()
            }
        }
    }

    /// El sí que tiene ahora (la copia que salió pudo quedar vieja).
    private func siDe(_ p: R.Pedido) -> Date? { lista.first { $0.id == p.id }?.aprobado }

    /// Pierde el sí, nunca el pedido.
    private func fallo(_ p: R.Pedido, perdido: Bool = false, sesion: Bool = false) {
        enCamino = nil
        if perdido { sinRespuesta += 1 } else { fallaron += 1 }
        let l = R.fallo(lista, id: p.id, perdido: perdido, ahora: Date())
        if !escribir(l) { lista = l }   // en memoria igual: si no, se repetiría sin fin
        // Se vuelve a preguntar una vez por él, con calma, diciendo que no salió; si falla de nuevo, o falta la sesión, espera a
        // que se abra la app o vuelva la señal. Con otra pregunta en el aire no se olvida lo ya leído en ella.
        if let en = R.preguntarTrasFallo(sinSesion: sesion, primera: !trasFallo.contains(p.id)) {
            trasFallo.insert(p.id); otraVez(en: en, olvidar: pregunta == nil)
        }
    }

    private func terminar() {
        let f = R.resumen(respuestas, fallaron: fallaron, sinRespuesta: sinRespuesta, sesion: sinSesion)
        respuestas = []; fallaron = 0; sinRespuesta = 0; sinSesion = false
        siDicho = .distantPast   // si lo que cuenta es una pregunta de Alma, el próximo «sí» es para ella
        guard !f.isEmpty else { return }
        VozNativa.shared.anotar("Pedidos guardados: terminé de mandarlos; quedan \(lista.count)")
        if !esperaSiONo, contar?(f) == true { return }   // con otra tanda en el aire, no se mezcla: va como notificación
        Notificaciones.shared.mostrar(id: "alma.guardados.\(Int(Date().timeIntervalSince1970))", texto: f, titulo: "Alma")
    }
}
