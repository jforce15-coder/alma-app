import Foundation

/// LOS MOMENTS EN EL GRUPO (T5; Juan, 16-dic-2026: «cada persona debería tener… un circulito con sus moments… su historia
/// vigente… se ve quién subió y quién no… mientras estoy escuchando los audios debería poder ver los moments y el audio… se
/// debería seguir reproduciendo»). Supuesto S4 del spec: vigentes son los de las últimas 24 horas; el circulito lleva anillo si
/// hay alguno que no viste, va sin anillo si ya los viste y no está si la persona no compartió ninguno. Tocarlo abre sus
/// Moments sin sonido, uno tras otro, con su barra de tiempo (ClubsMomentsGrupoVista), y la nota del grupo sigue sonando.
/// A Clubs llega solo lo que la persona decide compartir (Hub Decisión 065): desde Moments, «Compartir en un grupo» (la
/// Puerta a Clubs, ClubsPuerta.swift). Lógica pura, sin iOS: Pruebas/ClubsMomentsGrupo.
enum ClubsMomentsGrupoReglas {
    /// Cuánto dura un Moment vigente en el grupo (segundos).
    static let vigencia: TimeInterval = 24 * 3600
    /// Cuánto se queda en pantalla un Moment que no es video (los dibujados del ejemplo), como el banco v2 (MOM_MS).
    static let segundosSinVideo: Double = 4
    /// Lo menos y lo más que se queda un video en la hoja (uno sin duración legible usa segundosSinVideo).
    static let segundosMinimo: Double = 1.5
    static let segundosMaximo: Double = 15
    /// El circulito junto a la persona (banco v2, .mo): su diámetro y qué tan lejos de su centro va, como fracción del
    /// tamaño de su círculo; va del lado de afuera (nunca hacia el centro), girado un poco hacia arriba.
    static let circulitoTam = 0.48
    static let circulitoLejos = 0.6
    static let circulitoGiro = 0.7
    /// La hoja de Moments: alto como fracción del grupo (banco v2: 60 %) y cuánto hay que bajarla para cerrarla (puntos).
    static let hojaAlto = 0.6
    static let hojaCerrarAlBajar = 90.0
    /// El nombre de un Moment compartido sin título.
    static let tituloDeFabrica = "Moment"

    // MARK: - El circulito

    /// Los Moments vigentes de una persona, del más viejo al más nuevo.
    static func vigentes(_ moments: [ClubsMoment], de persona: String, ahora: Date) -> [ClubsMoment] {
        moments.filter { $0.de == persona && esVigente($0.creado, ahora: ahora) }
            .sorted { $0.creado != $1.creado ? $0.creado < $1.creado : $0.id < $1.id }
    }

    /// ¿Un Moment creado en `creado` sigue vigente? (no del futuro, menos de 24 h).
    static func esVigente(_ creado: Date, ahora: Date) -> Bool {
        creado <= ahora && ahora.timeIntervalSince(creado) < vigencia
    }

    /// ¿Su circulito lleva anillo? (hay uno vigente que no viste).
    static func anillo(_ moments: [ClubsMoment], de persona: String, ahora: Date) -> Bool {
        vigentes(moments, de: persona, ahora: ahora).contains { !$0.visto }
    }

    /// Lo que se dibuja junto a una persona: la portada (su Moment vigente más nuevo) y si lleva anillo. nil = sin circulito.
    struct Circulito: Equatable {
        var portada: ClubsMoment
        var anillo: Bool
        var cuantos: Int
    }

    static func circulito(_ moments: [ClubsMoment], de persona: String, ahora: Date) -> Circulito? {
        let v = vigentes(moments, de: persona, ahora: ahora)
        guard let ultimo = v.last else { return nil }
        return Circulito(portada: ultimo, anillo: v.contains { !$0.visto }, cuantos: v.count)
    }

    /// Dónde va el circulito respecto al centro de la persona (puntos) y su diámetro. `x`, `y`: dónde está la persona
    /// respecto al centro del grupo; `tam`: el diámetro de su círculo. Del lado de afuera, girado `circulitoGiro` hacia
    /// arriba (a la derecha gira al revés que a la izquierda, como el banco v2).
    static func lugarCirculito(x: Double, y: Double, tam: Double) -> (dx: Double, dy: Double, diametro: Double) {
        var dir = (x == 0 && y == 0) ? -Double.pi / 2 : atan2(y, x)
        dir += (cos(dir) >= 0 ? -1 : 1) * circulitoGiro
        let lejos = tam * circulitoLejos
        return (cos(dir) * lejos, sin(dir) * lejos, tam * circulitoTam)
    }

    // MARK: - La hoja: uno tras otro

    /// Por dónde empieza la hoja: el primero que no viste (si ya los viste todos, el primero).
    static func empezar(_ vigentes: [ClubsMoment]) -> Int {
        vigentes.firstIndex { !$0.visto } ?? 0
    }

    /// El siguiente (o el anterior con `paso` -1). nil = se acabaron: la hoja se cierra. Antes del primero se queda en él.
    static func ir(_ k: Int, paso: Int, de total: Int) -> Int? {
        guard total > 0 else { return nil }
        let n = k + paso
        if n >= total { return nil }
        return max(0, n)
    }

    /// Cuánto se queda en pantalla: un video lo que dure (entre el mínimo y el máximo); lo demás, segundosSinVideo.
    static func segundos(video duracion: Double?) -> Double {
        guard let d = duracion, d.isFinite, d > 0 else { return segundosSinVideo }
        return min(segundosMaximo, max(segundosMinimo, d))
    }

    /// Cómo va cada barrita de arriba (0 vacía … 1 llena): las de antes llenas, la de ahora en `avance`, las de después vacías.
    static func barras(total: Int, actual: Int, avance: Double) -> [Double] {
        (0..<max(0, total)).map { i in i < actual ? 1 : i > actual ? 0 : min(1, max(0, avance.isFinite ? avance : 0)) }
    }

    /// Lo que queda visto al cerrar la hoja: todos sus vigentes (banco v2: al cerrar, el circulito queda sin anillo).
    static func vistosAlCerrar(_ vigentes: [ClubsMoment]) -> [String] {
        vigentes.filter { !$0.visto }.map(\.id)
    }

    /// Marca como vistos esos ids en la lista.
    static func marcar(_ moments: [ClubsMoment], vistos ids: [String]) -> [ClubsMoment] {
        let s = Set(ids)
        return moments.map { m in var c = m; if s.contains(m.id) { c.visto = true }; return c }
    }

    /// La línea de la cabecera de la hoja: «hace 6 h · 1 de 2».
    static func detalle(_ m: ClubsMoment, numero: Int, de total: Int, ahora: Date) -> String {
        hace(m.creado, ahora: ahora) + " · \(numero) de \(total)"
    }

    /// Hace cuánto (para algo de las últimas 24 h): «ahora», «hace 40 min», «hace 6 h».
    static func hace(_ d: Date, ahora: Date) -> String {
        let s = max(0, ahora.timeIntervalSince(d))
        if s < 60 { return "ahora" }
        if s < 3600 { return "hace \(Int(s / 60)) min" }
        if s < 86400 { return "hace \(Int(s / 3600)) h" }
        return "ayer"
    }

    /// Lo que dice en chico arriba de la hoja quién suena en el grupo: tu grabación, la nota que suena o el grupo en silencio.
    enum Suena: Equatable {
        case grabas
        case habla(persona: String)
        case silencio

        var titulo: String {
            switch self {
            case .grabas: return "Tú grabas"
            case .habla(let p): return p
            case .silencio: return "El grupo"
            }
        }
        var detalle: String {
            switch self {
            case .grabas: return "grabando"
            case .habla: return "suena ahora"
            case .silencio: return "en silencio"
            }
        }
    }

    static func suena(grabando: Bool, nota: ClubsNota?, nombre: (String) -> String?) -> Suena {
        if grabando { return .grabas }
        if let n = nota, let p = nombre(n.de) { return .habla(persona: p) }
        return .silencio
    }

    // MARK: - Compartir desde Moments (la Puerta a Clubs)

    /// Un Moment que compartiste desde Moments: vive en el teléfono (Application Support/Clubs/Moments) hasta que deja de
    /// estar vigente. `archivo` es solo el nombre (la carpeta de la app cambia entre versiones).
    struct Compartido: Codable, Equatable {
        var id: String
        var titulo: String
        var creado: Date
        var archivo: String
    }

    /// El nombre del archivo de un Moment compartido: su id con la extensión del original (mov de fábrica).
    static func nombreArchivo(id: String, extension ext: String) -> String {
        let e = ext.lowercased().filter { $0.isLetter || $0.isNumber }
        return id + "." + (e.isEmpty ? "mov" : e)
    }

    /// Un nombre de archivo seguro: sin carpetas ni puntos al principio (nunca sale de la carpeta de Clubs).
    static func archivoSeguro(_ nombre: String) -> Bool {
        !nombre.isEmpty && !nombre.hasPrefix(".") && !nombre.contains("/") && !nombre.contains("\\") && !nombre.contains("..")
    }

    /// Agrega uno nuevo y quita lo que ya no está vigente. Devuelve la lista nueva y los archivos que hay que borrar.
    static func agregar(_ nuevo: Compartido, a lista: [Compartido], ahora: Date) -> (lista: [Compartido], borrar: [String]) {
        podar(lista.filter { $0.id != nuevo.id } + [nuevo], ahora: ahora)
    }

    /// Lo vigente se queda; de lo demás (o de un archivo que no es seguro) se devuelven los archivos para borrarlos.
    static func podar(_ lista: [Compartido], ahora: Date) -> (lista: [Compartido], borrar: [String]) {
        var quedan: [Compartido] = []
        var borrar: [String] = []
        for c in lista {
            if esVigente(c.creado, ahora: ahora) && archivoSeguro(c.archivo) { quedan.append(c) }
            else if archivoSeguro(c.archivo) { borrar.append(c.archivo) }
        }
        return (quedan.sorted { $0.creado < $1.creado }, borrar)
    }

    /// Lo compartido, como Moments del grupo: de `yo`, ya vistos (son tuyos), con la ruta completa del archivo.
    static func comoMoments(_ lista: [Compartido], de yo: String, carpeta: String, ahora: Date) -> [ClubsMoment] {
        podar(lista, ahora: ahora).lista.map { c in
            ClubsMoment(id: "mio-" + c.id, de: yo, titulo: c.titulo.isEmpty ? tituloDeFabrica : c.titulo, creado: c.creado,
                        dibujo: nil, archivo: (carpeta as NSString).appendingPathComponent(c.archivo), visto: true)
        }
    }
}
