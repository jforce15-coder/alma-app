import Foundation

/// LA CAPA PRIVADA DEL GRUPO (T12; Juan, 16-dic-2026: «lo que pasa dentro del chat del grupo es 100 % privado, como un grupo
/// de WhatsApp»; supuestos S12 y S13 del spec; Hub Decisión 067). Lógica pura: Pruebas/ClubsPrivado. La pieza que la usa es
/// ClubsPrivado (Clubs/ClubsPrivado.swift).
///   · Estados: normal · grabando (iOS graba o duplica la pantalla) · selector (la app pasa al selector de apps). Grabando y
///     selector tapan el grupo con el vidrio del Tema; grabando dice por qué. Grabando gana: es el que tiene algo que decir.
///   · La pausa al grabar NO vive aquí: la nota que suena para por la única forma de no sonar (puedoSonar de la Ventanilla,
///     con su motivo «pantalla que se graba» en ClubsColaReglas.puedeSonar).
///   · Aviso de captura (S13): la captura sale en negro y el grupo ve una línea en sus historias («Tú intentaste tomar una
///     captura»), como mucho una por persona por minuto.
///   · La capa segura: la vista de adentro de un campo de contraseña, que iOS dibuja en negro en capturas y grabaciones. Se
///     busca por su capa (la primera capa del campo que es de una de sus vistas), nunca por su nombre (cambió entre versiones
///     de iOS). Si no está, el grupo se ve igual, sin capa, y se anota: la app nunca se cae.
enum ClubsPrivadoReglas {
    enum Estado: Equatable {
        case normal
        /// iOS graba o duplica la pantalla (sceneCaptureState activo).
        case grabando
        /// La app no está activa: el selector de apps, el Centro de control, un aviso del sistema encima.
        case selector
    }

    /// El estado de la capa: grabando gana; si no, fuera de foco es selector.
    static func estado(pantallaGrabada: Bool, activa: Bool) -> Estado {
        if pantallaGrabada { return .grabando }
        return activa ? .normal : .selector
    }

    /// ¿Se tapa el grupo?
    static func tapado(_ e: Estado) -> Bool { e != .normal }

    static let textoGrabando = "Pausado mientras se graba la pantalla"
    static let textoSelector = "Grupo privado"

    /// Lo que dice el tapado (nada en normal).
    static func texto(_ e: Estado) -> String? {
        switch e {
        case .normal: return nil
        case .grabando: return textoGrabando
        case .selector: return textoSelector
        }
    }

    /// El símbolo del tapado.
    static func icono(_ e: Estado) -> String {
        e == .grabando ? "record.circle" : "lock.fill"
    }

    // MARK: - Aviso de captura (S13)

    /// Como mucho un aviso por persona en este tiempo (s).
    static let intervaloAviso: TimeInterval = 60

    /// La línea de las historias: «Tú intentaste tomar una captura» / «Ana intentó tomar una captura».
    static func lineaCaptura(nombre: String, soyYo: Bool) -> String {
        if soyYo { return "Tú intentaste tomar una captura" }
        let n = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        return (n.isEmpty ? "Alguien" : n) + " intentó tomar una captura"
    }

    /// Lo último que se avisó de cada persona: un aviso por persona por minuto.
    struct Avisos: Equatable {
        private(set) var ultimo: [String: Date] = [:]

        init() {}

        /// ¿Toca avisar de esta captura? Si sí, queda anotada. Con el reloj hacia atrás, avisa (y vuelve a contar).
        mutating func toca(_ persona: String, ahora: Date) -> Bool {
            if let u = ultimo[persona], ahora >= u, ahora.timeIntervalSince(u) < ClubsPrivadoReglas.intervaloAviso { return false }
            ultimo[persona] = ahora
            return true
        }
    }

    // MARK: - La capa segura

    /// Cuál es la capa segura: recibe, por cada capa del campo en orden, el índice de la vista del campo a la que pertenece
    /// (nil si no es de ninguna) y devuelve la vista de la primera que sí es (en iOS 17 y después, la primera capa). nil: no
    /// hay capa segura.
    static func capaSegura(_ vistaDeCadaCapa: [Int?]) -> Int? {
        vistaDeCadaCapa.lazy.compactMap { $0 }.first
    }

    /// Cómo se monta el grupo.
    enum Montaje: Equatable {
        /// Dentro de la capa segura: capturas y grabaciones salen en negro.
        case capaSegura
        /// Sin capa (otra versión de iOS): el grupo se ve igual y se anota (notaSinCapa); el tapado sigue funcionando.
        case sinCapa
    }

    static func montaje(vista: Int?) -> Montaje { vista == nil ? .sinCapa : .capaSegura }

    static let notaSinCapa = "Clubs: no encontré la capa segura en esta versión de iOS. El grupo se ve igual, pero las capturas no salen en negro."
}
