import Foundation
import UniformTypeIdentifiers

/// LA CARPETA DEL GRUPO (T18; Juan, 16-dic-2026, nota de voz en el banco de la carpeta). Lógica pura, sin iOS: se prueba sola en
/// Pruebas/ClubsCarpeta.
///   · Qué va a dónde: una foto con personas, sin texto y que no es captura va a las Fotos del grupo (el collage, primero);
///     lo demás va a lo Compartido, en su categoría. Quien clasifica es la Ventanilla (con la configuración de Ordenar, una
///     sola regla); aquí solo se decide con su respuesta. La Ventanilla vacía no ve caras: nada suyo va al collage.
///   · En la pantalla del grupo (vista A de siempre, con las órbitas): detrás de cada persona, un abanico con las últimas 3
///     cosas que subió (abanico) y cuántas lleva (cuenta; nunca en 0).
///   · La carpeta abre en la vista B (lista: la fila de caras con «Todos», el collage y lo Compartido con sus filtros); un
///     botón arriba la cambia a la vista A (las personas con su abanico) y de vuelta (vistaDeFabrica).
///   · Los filtros se combinan: persona (o todos), Archivos o Fotos compartidas, categoría y fecha.
///   · Lo movido a mano no lo cambia Alma (reclasificar).
///   · La cámara del grupo manda un Moment (lo destacado) o una foto, como opción aparte (opcionesCamara).
enum ClubsCarpetaReglas {
    /// A dónde va una pieza.
    enum Destino: Equatable {
        case collage
        case compartido(String)
    }

    /// Con estas palabras leídas o más, la foto tiene texto (afiche, menú, papel) y no va al collage.
    static let palabrasParaTexto = 4
    /// Las categorías de Ordenar que nunca son Fotos del grupo, aunque salga gente (un papel con una cara, una captura).
    static let nuncaCollage: Set<String> = ["capturas", "documentos"]

    static func destino(_ c: ClubsClase) -> Destino {
        if c.tipo == .foto, c.caras > 0, c.palabras < palabrasParaTexto, !c.captura, !nuncaCollage.contains(c.categoria) {
            return .collage
        }
        return .compartido(c.categoria)
    }

    static func esDelGrupo(_ p: ClubsPieza) -> Bool { destino(p.clase) == .collage }

    // MARK: - Las vistas

    enum Vista: String, Codable { case lista, visual }
    /// Juan: «al presionar la carpeta nos va a abrir en la visibilidad tipo B».
    static let vistaDeFabrica: Vista = .lista
    static func otra(_ v: Vista) -> Vista { v == .lista ? .visual : .lista }
    /// El botón de arriba que cambia de vista.
    static func botonVista(_ v: Vista) -> String { v == .lista ? "Ver en círculos" : "Ver en lista" }

    // MARK: - Lo de cada persona (el abanico y su número)

    /// Lo más nuevo primero (empate: el id, para que el orden no baile).
    static func ordenadas(_ ps: [ClubsPieza]) -> [ClubsPieza] {
        ps.sorted { $0.fecha != $1.fecha ? $0.fecha > $1.fecha : $0.id < $1.id }
    }

    /// Cuántas cosas se ven en el abanico detrás de una persona.
    static let enAbanico = 3

    /// Las últimas `enAbanico` cosas que subió una persona (lo más nuevo adelante).
    static func abanico(_ ps: [ClubsPieza], de persona: String) -> [ClubsPieza] {
        Array(ordenadas(ps.filter { $0.de == persona }).prefix(enAbanico))
    }

    /// Cuántas cosas subió; nil en 0 (sin número ni abanico).
    static func cuenta(_ ps: [ClubsPieza], de persona: String) -> Int? {
        let n = ps.filter { $0.de == persona }.count
        return n > 0 ? n : nil
    }

    /// Quiénes subieron algo, quien subió lo último primero (la fila de caras de la vista B).
    static func quienes(_ ps: [ClubsPieza]) -> [String] {
        var r: [String] = []
        for p in ordenadas(ps) where !r.contains(p.de) { r.append(p.de) }
        return r
    }

    /// El ángulo de cada carta del abanico (en grados): la de adelante derecha y las de atrás abriéndose.
    static func anguloAbanico(_ i: Int, de n: Int) -> Double {
        guard n > 1 else { return 0 }
        let paso = 14.0
        return (Double(i) - Double(n - 1) / 2) * paso * -1
    }

    // MARK: - Los filtros

    enum Seccion: String, Codable, CaseIterable {
        case archivos, fotos
        var nombre: String { self == .archivos ? "Archivos" : "Fotos compartidas" }
    }

    /// Las fechas del filtro: nombre y cuántos días atrás (nil = todo).
    static let fechas: [(nombre: String, dias: Int?)] = [("Todo", nil), ("Esta semana", 7), ("Este mes", 31), ("Este año", 365)]

    struct Filtro: Equatable {
        /// nil = todos.
        var persona: String?
        var seccion: Seccion = .archivos
        /// nil = todas las categorías.
        var categoria: String?
        /// nil = todo el tiempo.
        var dias: Int?
    }

    private static func pasa(_ p: ClubsPieza, persona: String?, dias: Int?, ahora: Date) -> Bool {
        if let q = persona, p.de != q { return false }
        if let d = dias, p.fecha < ahora.addingTimeInterval(-Double(d) * 86400) { return false }
        return true
    }

    /// Las Fotos del grupo (el collage), con la persona y la fecha del filtro; lo más nuevo primero.
    static func collage(_ ps: [ClubsPieza], _ f: Filtro, ahora: Date) -> [ClubsPieza] {
        ordenadas(ps.filter { esDelGrupo($0) && pasa($0, persona: f.persona, dias: f.dias, ahora: ahora) })
    }

    /// Lo Compartido de una sección (Archivos o Fotos compartidas), antes de la categoría.
    static func deSeccion(_ ps: [ClubsPieza], _ s: Seccion) -> [ClubsPieza] {
        ps.filter { !esDelGrupo($0) && ($0.clase.tipo == .archivo) == (s == .archivos) }
    }

    /// Lo Compartido con todos los filtros juntos; lo más nuevo primero.
    static func compartido(_ ps: [ClubsPieza], _ f: Filtro, ahora: Date) -> [ClubsPieza] {
        ordenadas(deSeccion(ps, f.seccion).filter {
            pasa($0, persona: f.persona, dias: f.dias, ahora: ahora) && (f.categoria == nil || $0.clase.categoria == f.categoria)
        })
    }

    /// Cuántas hay en cada sección con la persona y la fecha del filtro (el «Archivos · 9»).
    static func cuantas(_ ps: [ClubsPieza], _ s: Seccion, _ f: Filtro, ahora: Date) -> Int {
        deSeccion(ps, s).filter { pasa($0, persona: f.persona, dias: f.dias, ahora: ahora) }.count
    }

    /// Las categorías que hay en la sección (con persona y fecha), en el orden de Ordenar y con cuántas tiene cada una.
    struct Categoria: Equatable, Identifiable {
        var clave: String
        var nombre: String
        var cuantas: Int
        var id: String { clave }
    }

    /// El orden de las categorías (las de Ordenar); una que no esté aquí va al final.
    static let orden = ["documentos", "contratos", "facturas", "hojas", "presentaciones", "capturas", "casa", "comida",
                        "paisajes", "personas", "fotos", "videos", "audio", "comprimidos", "otros"]

    static func categorias(_ ps: [ClubsPieza], _ f: Filtro, ahora: Date) -> [Categoria] {
        var r: [Categoria] = []
        for p in deSeccion(ps, f.seccion) where pasa(p, persona: f.persona, dias: f.dias, ahora: ahora) {
            if let i = r.firstIndex(where: { $0.clave == p.clase.categoria }) { r[i].cuantas += 1 }
            else { r.append(Categoria(clave: p.clase.categoria, nombre: p.clase.nombreCategoria, cuantas: 1)) }
        }
        func lugar(_ c: String) -> Int { orden.firstIndex(of: c) ?? orden.count }
        return r.sorted { lugar($0.clave) != lugar($1.clave) ? lugar($0.clave) < lugar($1.clave) : $0.nombre < $1.nombre }
    }

    // MARK: - Cómo se ve cada pieza

    /// El iconito de una pieza (un símbolo de iOS) según su tipo y su categoría.
    static func icono(_ p: ClubsPieza) -> String {
        if esDelGrupo(p) { return "person.2.fill" }
        switch p.clase.categoria {
        case "documentos": return "doc.text"
        case "contratos": return "signature"
        case "facturas": return "receipt"
        case "hojas": return "tablecells"
        case "presentaciones": return "rectangle.on.rectangle"
        case "capturas": return "iphone"
        case "casa": return "house"
        case "comida": return "fork.knife"
        case "paisajes": return "mountain.2"
        case "audio": return "waveform"
        case "videos": return "film"
        case "comprimidos": return "doc.zipper"
        default: return p.clase.tipo == .foto ? "photo" : "doc"
        }
    }

    /// ¿Se ve como miniatura (una foto) o como iconito (un archivo)?
    static func miniatura(_ p: ClubsPieza) -> Bool { p.clase.tipo == .foto }

    /// Los bytes en una línea («820 KB», «1,2 MB»).
    static func tamano(_ b: Int64) -> String {
        if b < 1_000 { return "\(max(0, b)) B" }
        if b < 1_000_000 { return "\(Int((Double(b) / 1_000).rounded())) KB" }
        let mb = Double(b) / 1_000_000
        let t = mb < 10 ? String(format: "%.1f", mb).replacingOccurrences(of: ".", with: ",") : "\(Int(mb.rounded()))"
        return "\(t) MB"
    }

    // MARK: - Subir

    /// El aviso de una línea de por qué fue a donde fue.
    static func aviso(_ c: ClubsClase) -> String {
        switch destino(c) {
        case .collage:
            return "Tiene personas: va a las Fotos del grupo."
        case .compartido:
            if c.tipo == .archivo { return "Va a Archivos › \(c.nombreCategoria)." }
            if c.captura { return "Es una captura: va a Fotos compartidas › \(c.nombreCategoria)." }
            if c.caras > 0, c.palabras >= palabrasParaTexto { return "Tiene texto: va a Fotos compartidas › \(c.nombreCategoria)." }
            return "Va a Fotos compartidas › \(c.nombreCategoria)."
        }
    }

    /// Lo que no se pudo subir.
    static let noSeSubio = "No se pudo subir. Prueba otra vez."
    /// Tope de una pieza en la fase 1 (la carpeta vive en el teléfono).
    static let maximoBytes: Int64 = 50_000_000
    static let muyGrande = "Es muy grande para la carpeta (más de 50 MB)."

    /// Una pieza nueva mía, con lo que dijo la Ventanilla.
    static func nueva(id: String, de: String, clase: ClubsClase, nombre: String, bytes: Int64, archivo: String?, ahora: Date) -> ClubsPieza {
        ClubsPieza(id: id, de: de, clase: clase, nombre: nombre, bytes: bytes, fecha: ahora, archivo: archivo, dibujo: nil, gente: nil,
                   movidaAMano: false)
    }

    /// Moverla a mano a otra categoría: queda marcada y Alma ya no la cambia.
    static func mover(_ p: ClubsPieza, a categoria: String, nombre: String) -> ClubsPieza {
        var q = p
        q.clase.categoria = categoria
        q.clase.nombreCategoria = nombre
        q.movidaAMano = true
        return q
    }

    /// Alma la vuelve a clasificar (otra versión de Ordenar): la movida a mano se queda como está.
    static func reclasificar(_ p: ClubsPieza, con c: ClubsClase) -> ClubsPieza {
        guard !p.movidaAMano else { return p }
        var q = p
        q.clase = c
        return q
    }

    // MARK: - De fábrica (la Ventanilla vacía: la app aparte de mañana, sin Ordenar)

    /// Una foto sin Vision: no se ven caras, así que nunca va al collage (mejor de menos que un afiche entre las fotos).
    static func claseDeFabrica(foto: Bool) -> ClubsClase {
        ClubsClase(tipo: .foto, caras: 0, palabras: 0, captura: false, categoria: "otros", nombreCategoria: "Otros")
    }

    /// Un archivo por su tipo de iOS (UTType, sin listas de extensiones: esas viven en Ordenar).
    static func claseDeFabrica(archivo nombre: String) -> ClubsClase {
        let ext = (nombre as NSString).pathExtension
        let t = UTType(filenameExtension: ext)
        func es(_ u: UTType) -> Bool { t?.conforms(to: u) ?? false }
        let c: (String, String)
        if es(.image) { return claseDeFabrica(foto: true) }
        else if es(.spreadsheet) { c = ("hojas", "Hojas de cálculo") }
        else if es(.presentation) { c = ("presentaciones", "Presentaciones") }
        else if es(.audio) { c = ("audio", "Audio") }
        else if es(.movie) { c = ("videos", "Videos") }
        else if es(.archive) { c = ("comprimidos", "Comprimidos") }
        else if es(.pdf) || es(.text) || es(.compositeContent) { c = ("documentos", "Documentos") }
        else { c = ("otros", "Otros") }
        return ClubsClase(tipo: .archivo, caras: 0, palabras: 0, captura: false, categoria: c.0, nombreCategoria: c.1)
    }

    // MARK: - La cámara del grupo

    /// Juan: «la cámara… va a dejar mandar únicamente Moments… tenemos que dejar mandar fotos también, como una opción aparte.
    /// Moments es la favorita, la que tenemos que resaltar». En la bandeja, el Moment va primero y grande.
    enum OpcionCamara: String, CaseIterable {
        case moment, foto
        var nombre: String { self == .moment ? "Moment" : "Foto" }
        var icono: String { self == .moment ? "sparkles" : "camera" }
    }

    static let opcionesCamara: [OpcionCamara] = [.moment, .foto]
    static let destacada: OpcionCamara = .moment
}
