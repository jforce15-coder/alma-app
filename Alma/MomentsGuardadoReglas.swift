import Foundation

/// **Guardar los Moments solos** (Juan, 1-ene-2027: «¿Dónde puedo ver como todos los moments que he tomado? Necesito que se
/// guarden automáticamente en el teléfono.»). Lógica pura, sin iOS: se prueba sola en Pruebas/MomentsGuardado (testflight.yml,
/// «Probar que los Moments se guardan solos»). Quien la cumple es MomentsGuardado.swift.
///   · Un Moment recién grabado queda apartado en la carpeta de la app antes de verse (`PorGuardar`). Solo se pierde si la
///     persona toca «Otra vez»; si la revisión se corta (se cerró la Cámara o la app), se guarda solo con el tramo sugerido.
///   · Cada Moment del rollo va también a la app Fotos, como se ve (con su look). Su toma recuerda que ya está
///     (CamaraReglas.Toma.enFotos): ni se repite ni se vuelve a copiar por estar en un Recopilado.
///   · De a uno y sin estorbar: nada mientras se graba o se revisa; los de hace más de un día esperan a que la cámara descanse.
///   · Lo que falla se intenta una vez cada vez que se abre la Cámara; nunca en bucle.
/// Palabras (glosario): **Moment**, **Rollo**, **Toma**. «Fotos» es la app Fotos del iPhone.
enum MomentsGuardadoReglas {
    typealias C = CamaraReglas
    typealias Copia = RecopiladoReglas.Elegible

    /// El interruptor «Guardar en Fotos» (encendido de fábrica), si ya se contó que también van a Fotos y si ya se explicó que
    /// falta el permiso (cada cosa, una sola vez).
    static let clave = "camara.momentsEnFotos"
    static let claveContado = "camara.momentsEnFotosContado"
    static let claveAviso = "camara.momentsEnFotosAviso"
    /// Lo que se ve el aviso de la primera vez antes de empezar a copiar, para alcanzar a tocar «Apagar».
    static let segundosAviso = 8.0
    /// Con menos libre que esto no se copia nada (un Moment pesa unos 20 MB, y mientras se copia ocupa el doble).
    static let libreMinimo: Int64 = 500_000_000
    /// Un Moment de menos de un día se copia aunque la cámara esté a la vista; los de antes esperan a que descanse.
    static let reciente: Double = 24 * 3600
    /// Después de estos intentos de armarlo, la grabación entra al rollo como video: nunca se pierde ni se insiste sin fin.
    static let intentosMaximos = 3
    /// Veces que iOS puede cortar el mismo trabajo antes de dejarlo para la próxima vez que se abra la Cámara.
    static let cortesMaximos = 3

    // MARK: - Un Moment grabado que todavía no está en su rollo

    /// La ficha que queda junto a la grabación: con qué se grabó y a qué rollo va.
    struct PorGuardar: Codable, Equatable, Identifiable {
        var id = UUID()
        var rollo: UUID
        var fecha: Date
        var fps: Double
        var zoom = 1.0
        var isoRelativo = 0.0
        var escala = 1.0
        var marca: Double? = nil
        var corte: Double? = nil
        /// El look que tenía el rollo (un rollo nuevo todavía no está escrito en el teléfono).
        var look: C.Look? = nil
        var retoque: C.Retoque? = nil
        var intentos = 0

        var archivo: String { id.uuidString + ".mov" }
        var ficha: String { id.uuidString + ".json" }
        /// Ya se intentó armar lo suficiente: entra como video, tal como se grabó.
        var vaComoVideo: Bool { intentos >= MomentsGuardadoReglas.intentosMaximos }
    }

    /// ¿La toma quedó de verdad en su rollo? Su archivo está y el rollo, leído otra vez del teléfono, la trae igual. Solo con este
    /// sí se quita lo apartado.
    static func quedo(_ toma: C.Toma, escrito: C.Rollo?, hayArchivo: Bool) -> Bool {
        hayArchivo && escrito?.tomas.contains(toma) == true
    }

    /// Los intentos que quedan anotados después de una falla: solo cuenta la de armar el Moment. Si se cortó, faltó espacio o ya
    /// estaba armado y no entró al rollo, la grabación está bien y se vuelve a intentar como Moment.
    static func intentos(antes: Int, armado: Bool, cortado: Bool, sinEspacio: Bool) -> Int {
        armado || cortado || sinEspacio ? antes : antes + 1
    }

    /// Los archivos que un intento cortado pudo dejar en la carpeta del rollo con el id de una toma que no llegó a anotarse.
    static func restos(_ id: UUID, en archivos: [String]) -> [String] {
        archivos.filter { a in ["moment-", "toma-", "base-"].contains { a.hasPrefix($0 + id.uuidString + ".") } }
    }

    /// ¿La toma de un intento anterior sigue en el rollo? Al guardar otra vez se quita primero: vale el tramo de ahora.
    static func deOtroIntento(_ id: UUID, en rollo: C.Rollo?) -> Bool { rollo?.tomas.contains { $0.id == id } == true }

    /// Qué hacer con un rollo que no está en la lista, al ponerle un Moment: no tiene nada escrito (`nuevo`), lo escrito ahora sí
    /// se lee (`seguir` con él) o no se lee (`apartar` su carpeta entera: nunca se escribe encima).
    enum AlRevivir: Equatable { case nuevo, seguir(C.Rollo), apartar }

    static func alRevivir(_ id: UUID, hayEscrito: Bool, datos: Data?) -> AlRevivir {
        guard hayEscrito else { return .nuevo }
        guard let datos, let r = try? JSONDecoder().decode(C.Rollo.self, from: datos), r.id == id else { return .apartar }
        return .seguir(r)
    }

    /// Lo que hay en la carpeta de lo apartado (`archivos`): cada grabación con su ficha y, si la ficha falta o no se lee, con
    /// valores por defecto en el rollo `rescate` (`fps` 0: los dice el archivo, MomentsReglas.fpsParejo). `sobran`: fichas que
    /// se leen pero ya no tienen su grabación.
    static func apartados(_ archivos: [String], rescate: UUID, hoy: Date, ficha: (String) -> PorGuardar?,
                          fecha: (String) -> Date?) -> (siguen: [PorGuardar], rescatados: Set<UUID>, sobran: [String]) {
        var siguen: [PorGuardar] = [], rescatados = Set<UUID>()
        for n in archivos.sorted() where n.hasSuffix(".mov") {
            let nombre = String(n.dropLast(4))
            guard let id = UUID(uuidString: nombre), id.uuidString == nombre else { continue }
            if let f = ficha(nombre + ".json"), f.id == id { siguen.append(f); continue }
            siguen.append(PorGuardar(id: id, rollo: rescate, fecha: fecha(n) ?? hoy, fps: 0))
            rescatados.insert(id)
        }
        let hay = Set(archivos)
        let sobran = archivos.sorted().filter { n in
            guard n.hasSuffix(".json"), !hay.contains(String(n.dropLast(5)) + ".mov") else { return false }
            return ficha(n) != nil
        }
        return (siguen, rescatados, sobran)
    }

    // MARK: - Qué sigue

    enum Permiso: Equatable { case si, sinPreguntar, no }

    enum Trabajo: Equatable {
        case guardar(PorGuardar), copiar(Copia)
        var id: UUID {
            switch self {
            case .guardar(let p): return p.id
            case .copiar(let c): return c.id
            }
        }
    }

    /// Lo que pasa en este momento en el teléfono.
    struct Ahora: Equatable {
        var encendido = true
        var permiso = Permiso.si
        /// Ya se le contó que los Moments también van a Fotos, con su «Apagar»: antes de eso no se copia ninguno.
        var contado = true
        /// La app está al frente: en segundo plano iOS no deja revelar video.
        var alFrente = true
        /// Se está grabando, o hay un Moment en revisión o guardándose.
        var ocupada = false
        /// La imagen en vivo está a la vista.
        var camaraViva = false
        var hayEspacio = true
        /// El teléfono está caliente (ProcessInfo.thermalState).
        var caliente = false
    }

    /// Los Moments que todavía no están en Fotos, el más nuevo primero. Uno que también está en un Recopilado cuenta una vez, y
    /// basta con que una de sus copias ya lo recuerde.
    static func faltan(_ rollos: [C.Rollo], fecha: (C.Rollo, C.Toma) -> Date? = { _, _ in nil }) -> [Copia] {
        let ya = Set(rollos.flatMap { $0.tomas }.filter { $0.enFotos != nil }.map(\.id))
        return RecopiladoReglas.elegibles(rollos, fecha: fecha).filter { !ya.contains($0.id) }
    }

    /// ¿Se puede hacer (o seguir haciendo) este trabajo ahora?
    static func puede(_ t: Trabajo, _ a: Ahora, hoy: Date) -> Bool {
        guard a.alFrente, !a.ocupada, a.hayEspacio else { return false }
        switch t {
        case .guardar: return true
        case .copiar(let c):
            guard a.encendido, a.permiso == .si, a.contado, !a.caliente else { return false }
            return !a.camaraViva || hoy.timeIntervalSince(c.creado) < reciente
        }
    }

    /// Lo que sigue: primero lo que se podría perder (el más viejo antes), después lo que falta en Fotos. `probados`: lo que ya
    /// falló desde que se abrió la Cámara.
    static func siguiente(porGuardar: [PorGuardar], faltan: [Copia], probados: Set<UUID>, _ a: Ahora, hoy: Date) -> Trabajo? {
        let cola = porGuardar.sorted { $0.fecha < $1.fecha }.map { Trabajo.guardar($0) } + faltan.map { Trabajo.copiar($0) }
        return cola.first { !probados.contains($0.id) && puede($0, a, hoy: hoy) }
    }

    // MARK: - Lo que se dice

    enum Estado: Equatable {
        case guardando(Int), copiando(Int, de: Int), faltan(Int), noSePudo(Int), noEntro(Int), sinEspacio(Int), porContar, sinPermiso, sinPreguntar, apagado, alDia
    }

    enum Boton: Equatable { case encender, apagar, permitir, ajustes, otraVez }

    /// `enCurso`: lo que se hace ahora. `hechas`: las que ya llegaron a Fotos en esta tanda. `atascados`: cuántos de los apartados
    /// ya se intentaron esta vez y siguen sin entrar a su rollo.
    static func estado(_ a: Ahora, enCurso: Trabajo?, porGuardar: Int, faltan: [UUID], probados: Set<UUID>, hechas: Int, atascados: Int = 0) -> Estado {
        if case .guardar? = enCurso { return .guardando(max(1, porGuardar)) }
        let esperan = porGuardar + (a.encendido && a.permiso == .si ? faltan.count : 0)
        if !a.hayEspacio, esperan > 0 { return .sinEspacio(esperan) }
        if atascados > 0 { return .noEntro(atascados) }
        if !a.encendido { return .apagado }
        if a.permiso == .sinPreguntar { return .sinPreguntar }
        if a.permiso == .no { return .sinPermiso }
        if faltan.isEmpty { return .alDia }
        if !a.contado, a.alFrente, !a.ocupada { return .porContar }
        if case .copiar? = enCurso { return .copiando(hechas + 1, de: hechas + faltan.count) }
        if faltan.allSatisfy({ probados.contains($0) }) { return .noSePudo(faltan.count) }
        return .faltan(faltan.count)
    }

    static func cuantos(_ n: Int) -> String { n == 1 ? "1 Moment" : "\(n) Moments" }

    static func linea(_ e: Estado) -> (texto: String, boton: Boton?) {
        switch e {
        case .guardando(let n): return ("Terminando de guardar " + cuantos(n) + "…", nil)
        case .copiando(let k, let n): return (n == 1 ? "Guardando en Fotos…" : "Guardando en Fotos · \(k) de \(n)", nil)
        case .faltan(let n): return ("Falta guardar " + cuantos(n) + " en Fotos.", nil)
        case .noSePudo(let n): return ("No se pudo guardar " + cuantos(n) + " en Fotos.", .otraVez)
        case .noEntro(let n): return ("No se pudo terminar de guardar " + cuantos(n) + ". La grabación sigue aquí.", .otraVez)
        case .porContar: return ("Tus Moments también se guardan en Fotos", .apagar)
        case .sinEspacio(let n): return ("Sin espacio en el teléfono para guardar " + cuantos(n) + ".", .otraVez)
        case .sinPermiso: return ("Falta tu permiso para guardarlos en Fotos.", .ajustes)
        case .sinPreguntar: return ("Alma puede guardarlos solos en Fotos.", .permitir)
        case .apagado: return ("Guardar en Fotos está apagado.", .encender)
        case .alDia: return ("También se guardan solos en Fotos.", nil)
        }
    }

    static func texto(_ b: Boton) -> String {
        switch b {
        case .encender: return "Encender"
        case .apagar: return "Apagar"
        case .permitir: return "Permitir"
        case .ajustes: return "Abrir Ajustes"
        case .otraVez: return "Probar otra vez"
        }
    }

    /// Debajo de «Tus rollos»: dónde están. Solo dice «solo» si ningún Moment va ni fue a Fotos.
    static func dondeQuedan(encendido: Bool, permiso: Permiso, rollos: [C.Rollo]) -> String {
        let enFotos = rollos.contains { $0.tomas.contains { $0.enFotos != nil } }
        return enFotos || (encendido && permiso == .si) ? "EN ESTE TELÉFONO · MOMENTS, TAMBIÉN EN FOTOS" : "SOLO EN ESTE TELÉFONO"
    }

    /// Lo que se dice, una sola vez, al guardar un Moment sin permiso para Fotos.
    static let avisoSinPermiso = "Tu Moment está guardado en Alma. Para que llegue a Fotos falta tu permiso."
}
