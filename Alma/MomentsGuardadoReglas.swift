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

    /// El interruptor «Guardar en Fotos» (encendido de fábrica) y si ya se explicó que falta el permiso (una sola vez).
    static let clave = "camara.momentsEnFotos"
    static let claveAviso = "camara.momentsEnFotosAviso"
    /// El álbum de Fotos, solo si la persona ya dio el acceso completo para Ordenar el teléfono.
    static let album = "Moments"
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
            guard a.encendido, a.permiso == .si, !a.caliente else { return false }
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
        case guardando(Int), copiando(Int, de: Int), faltan(Int), noSePudo(Int), sinEspacio(Int), sinPermiso, sinPreguntar, apagado, alDia
    }

    enum Boton: Equatable { case encender, permitir, ajustes, otraVez }

    /// `enCurso`: lo que se hace ahora. `hechas`: las que ya llegaron a Fotos en esta tanda.
    static func estado(_ a: Ahora, enCurso: Trabajo?, porGuardar: Int, faltan: [UUID], probados: Set<UUID>, hechas: Int) -> Estado {
        if case .guardar? = enCurso { return .guardando(max(1, porGuardar)) }
        let esperan = porGuardar + (a.encendido && a.permiso == .si ? faltan.count : 0)
        if !a.hayEspacio, esperan > 0 { return .sinEspacio(esperan) }
        if !a.encendido { return .apagado }
        if a.permiso == .sinPreguntar { return .sinPreguntar }
        if a.permiso == .no { return .sinPermiso }
        if faltan.isEmpty { return .alDia }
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
        case .permitir: return "Permitir"
        case .ajustes: return "Abrir Ajustes"
        case .otraVez: return "Probar otra vez"
        }
    }

    /// Lo que se dice, una sola vez, al guardar un Moment sin permiso para Fotos.
    static let avisoSinPermiso = "Tu Moment está guardado en Alma. Para que llegue a Fotos falta tu permiso."
}
