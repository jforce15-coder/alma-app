import Foundation

/// CLUBS › GRUPO PRIVADO (Juan, 16-dic-2026: «Ahorita desarrollemos»; Hub Decisión 067 y specs/2026-12-16-clubs-grupo-privado).
/// Clubs es un Módulo (Hub Decisión 065): vive en esta carpeta, solo usa el Núcleo común y lo que necesita de la app donde
/// está lo pide por su Ventanilla (ClubsVentanilla.swift). Este archivo es su modelo: lo que hay en un grupo. Lógica pura,
/// sin iOS: se prueba sola en Pruebas/ClubsModelo (con el grupo de ejemplo).
///   · Un grupo (ClubsGrupo) tiene personas (ClubsPersona) y su anfitrión.
///   · Lo que una persona deja es una Nota del grupo (ClubsNota): video con su voz, solo voz, foto, texto o un Moment.
///     Viaja con su texto (transcrito en el teléfono) y su envolvente de volumen (20 por segundo), para que el centro
///     reaccione igual en cualquier teléfono sin escuchar el audio otra vez (supuesto S10 del spec).
///   · Todo es Codable y lleva versión: la fase 2 lo guarda y lo manda sin cambiar la pantalla.
enum ClubsModelo {
    /// Sube cuando cambia la forma de lo guardado (2: la Carpeta del grupo, ClubsPieza).
    static let version = 2
    /// La envolvente de una nota: niveles de 0 a 1, tantos por segundo.
    static let envolventePorSegundo = 20

    /// Las iniciales de un nombre (las de la persona sin foto): la primera letra de las dos primeras palabras.
    static func iniciales(_ nombre: String) -> String {
        let palabras = nombre.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
        let letras = palabras.prefix(2).compactMap { $0.first }
        return String(letras).uppercased()
    }
}

/// Una cara dibujada (solo el grupo de ejemplo: nada de fotos de personas). Colores en hex, como el Tema.
struct ClubsCara: Codable, Hashable {
    enum Peinado: String, Codable, CaseIterable { case corto, largo, rizos, mono, barba, gorra }
    var piel: UInt32
    var pelo: UInt32
    var ropa: UInt32
    var fondo: UInt32
    var peinado: Peinado
}

/// Una persona de un grupo. `id` es estable y nunca es su correo ni su teléfono.
struct ClubsPersona: Codable, Hashable, Identifiable {
    var id: String
    var nombre: String
    /// Su color (el de sus iniciales cuando no tiene foto ni cara).
    var color: UInt32
    var cara: ClubsCara?
    var entro: Date
    var esAnfitrion: Bool
    var soyYo: Bool

    var iniciales: String { ClubsModelo.iniciales(nombre) }
}

/// Qué es una nota: de fábrica, video con voz; luego solo voz, foto, texto (la última opción) o un Moment compartido.
enum ClubsTipoNota: String, Codable, CaseIterable {
    case video, voz, foto, texto, moment

    /// Cómo se nombra en la pantalla.
    var nombre: String {
        switch self {
        case .video: return "Video"
        case .voz: return "Nota de voz"
        case .foto: return "Foto"
        case .texto: return "Texto"
        case .moment: return "Moment"
        }
    }

    /// ¿Suena? (video y voz).
    var suena: Bool { self == .video || self == .voz }
}

/// Una palabra de una nota y cuándo se dice (segundos desde que empieza la nota).
struct ClubsPalabra: Codable, Hashable {
    var texto: String
    var inicio: Double
    var duracion: Double
}

/// Una Nota del grupo.
struct ClubsNota: Codable, Hashable, Identifiable {
    var id: String
    /// El id de la persona que la mandó.
    var de: String
    var tipo: ClubsTipoNota
    var creada: Date
    /// Segundos (0 en foto y texto). Nunca más que el tope de grabar.
    var duracion: Double
    /// Su volumen, de 0 a 1, ClubsModelo.envolventePorSegundo por segundo (vacía en foto y texto).
    var envolvente: [Float]
    /// Lo que dice (transcrito en el teléfono de quien la mandó), el texto escrito o el pie de la foto.
    var texto: String
    /// El archivo: local en la fase 1, remoto en la fase 2; nil en el texto y en lo dibujado del ejemplo.
    var archivo: String?
    /// Solo el ejemplo: el nombre del dibujo de la foto o del Moment.
    var dibujo: String?
    /// ¿Ya la oíste (o la viste)?
    var vista: Bool
    /// Las palabras de `texto` con su tiempo, como las dio el teléfono de quien la mandó. nil: no hay tiempos (foto, texto, una
    /// nota de antes, o el texto final no llegó a tiempo).
    var palabras: [ClubsPalabra]? = nil
}

/// Una línea de sistema en las historias del grupo (T12, supuesto S13): alguien intentó tomar una captura (salió en negro).
/// No es una nota: no suena, no cuenta como nueva ni como actividad en las órbitas. En la fase 1 es local (solo las tuyas, solo
/// en este teléfono); con el servidor la ve todo el grupo (T15).
struct ClubsCaptura: Codable, Hashable, Identifiable {
    var id: String
    /// El id de la persona que la intentó.
    var de: String
    var creada: Date
}

/// Un Moment que una persona compartió al grupo (Hub Decisión 065: a Clubs llega solo lo que la persona decide compartir).
struct ClubsMoment: Codable, Hashable, Identifiable {
    var id: String
    var de: String
    var titulo: String
    var creado: Date
    var dibujo: String?
    var archivo: String?
    var visto: Bool
}

/// Una Reunión del grupo: lo que el grupo acordó (día y hora, lugar).
struct ClubsReunion: Codable, Hashable {
    var titulo: String
    var lugar: String
    var cuando: Date
    /// La zona de la hora (de fábrica la del calendario de Alma).
    var zona: String
}

/// Un Grupo privado.
struct ClubsGrupo: Codable, Hashable, Identifiable {
    var id: String
    var nombre: String
    /// El id del Anfitrión del grupo.
    var anfitrion: String
    var personas: [ClubsPersona]
    /// El grupo de ejemplo (vive solo en el teléfono, con personas dibujadas y nombres inventados).
    var esEjemplo: Bool
    var version: Int

    func persona(_ id: String) -> ClubsPersona? { personas.first { $0.id == id } }
    var yo: ClubsPersona? { personas.first { $0.soyYo } }
}

/// Un grupo en la lista de Clubs, con cuántas notas nuevas tiene.
struct ClubsFicha: Hashable, Identifiable {
    var grupo: ClubsGrupo
    var nuevas: Int
    var id: String { grupo.id }
}

/// Quién soy dentro de Clubs (lo contesta la Ventanilla: dentro de Alma, la persona con sesión).
struct ClubsYo: Hashable {
    var nombre: String
    var color: UInt32
}

/// El Resumen del grupo: unas pocas líneas y la reunión, si se acordó una.
struct ClubsResumen: Hashable {
    var lineas: [String]
    var reunion: ClubsReunion?
}

/// Qué es una pieza de la Carpeta del grupo (T18), como la contesta la Ventanilla (ClubsVentanilla.clasificar; dentro de Alma,
/// con la configuración de Ordenar: OrdenarReglas y el Vision de Ordenar). Clubs no clasifica solo: solo decide con esto a dónde
/// va (ClubsCarpetaReglas.destino).
struct ClubsClase: Codable, Hashable {
    enum Tipo: String, Codable { case foto, archivo }
    var tipo: Tipo
    /// Cuántas caras vio Vision (0 en un archivo, o si no se pudo mirar: entonces nunca va al collage).
    var caras: Int
    /// Cuántas palabras se leyeron en la foto (un afiche, un menú o un papel tienen texto y no van al collage).
    var palabras: Int
    /// ¿Es una captura de pantalla?
    var captura: Bool
    /// La clave de su categoría en Ordenar («documentos», «facturas», «comida»…) y cómo se nombra.
    var categoria: String
    var nombreCategoria: String
}

/// Una pieza de la Carpeta del grupo (T18): una foto o un archivo que alguien subió. Las fotos con personas y sin texto son las
/// Fotos del grupo (el collage); lo demás es lo Compartido, por categoría.
struct ClubsPieza: Codable, Hashable, Identifiable {
    var id: String
    /// El id de quien la subió.
    var de: String
    var clase: ClubsClase
    /// El nombre del archivo, o el pie de la foto.
    var nombre: String
    var bytes: Int64
    var fecha: Date
    /// El archivo en el teléfono (fase 1, en la carpeta privada); nil en lo dibujado del ejemplo.
    var archivo: String?
    /// Solo el ejemplo: el dibujo (el fondo de una foto del grupo o la cosa de una foto compartida).
    var dibujo: String?
    /// Solo el ejemplo: quiénes salen en una foto del grupo (ids de personas del grupo).
    var gente: [String]?
    /// Alguien la movió de categoría a mano: Alma ya no la cambia.
    var movidaAMano: Bool
}

// MARK: - Descubre (los clubes abiertos)

/// La categoría de un club en Descubre: lo social de cada Módulo (Body Skills, Moments, Música, Cocina) y el de negocio o
/// profesión (glosario: Clubs). El orden de los casos es el de la revista.
enum ClubsCategoria: String, Codable, CaseIterable, Hashable {
    case bodySkills, moments, musica, cocina, negocio

    var nombre: String {
        switch self {
        case .bodySkills: return "Body Skills"
        case .moments: return "Moments"
        case .musica: return "Música"
        case .cocina: return "Cocina"
        case .negocio: return "Negocio"
        }
    }

    /// La línea de la sección en la revista.
    var bajada: String {
        switch self {
        case .bodySkills: return "Para moverse juntos"
        case .moments: return "Eventos y conciertos"
        case .musica: return "Tocar, cantar, escuchar"
        case .cocina: return "Recetas y mesas largas"
        case .negocio: return "Oficios y profesiones"
        }
    }

    /// Su símbolo de iOS.
    var simbolo: String {
        switch self {
        case .bodySkills: return "figure.run"
        case .moments: return "sparkles"
        case .musica: return "music.note"
        case .cocina: return "fork.knife"
        case .negocio: return "briefcase"
        }
    }
}

/// Un club abierto que se puede descubrir (no es un Grupo privado: esos son por invitación y nunca salen en Descubre).
struct ClubsClub: Codable, Hashable, Identifiable {
    var id: String
    var nombre: String
    var categoria: ClubsCategoria
    /// Una línea: de qué va el club.
    var lema: String
    /// Cuántas personas tiene.
    var personas: Int
    /// Cuántas notas dejaron en los últimos 7 días (lo que dice qué tan vivo está).
    var notasSemana: Int
    /// Dónde se juntan, si se juntan en un lugar («Valencia», «En línea»).
    var lugar: String?
    /// Solo el ejemplo: el club es inventado.
    var esEjemplo: Bool
}
