import Foundation

/// Ordenar por categorías (Juan, 16-dic-2026: «hoy estamos clasificando por año. Y yo creo que no deberíamos de clasificar por
/// año, sino… por tipo, por categoría… que se agrupen solas al principio, pero que el usuario tenga la capacidad de cambiar
/// esas agrupaciones en cualquier momento»). La lógica pura de las categorías de Ordenar el teléfono: cuáles arma Alma sola
/// al principio, a cuál va cada pieza, los filtros, la vista y los cambios a mano. Sin PhotoKit ni archivos (eso es
/// CategoriasGuardadas y OrdenarFotos). Nada de esto sale del teléfono. Pruebas: Pruebas/Categorias/main.swift.
enum CategoriasReglas {
    typealias O = OrdenarReglas

    /// Una categoría: un grupo de piezas con nombre (Familia, Bancos, Cocina de la casa del lago). `id` no cambia aunque se
    /// renombre (así Alma reconoce su álbum en Fotos por el identificador guardado y no por el título).
    struct Categoria: Codable, Equatable, Identifiable {
        var id: String
        var nombre: String
        /// La armó Alma sola al principio (supuesto S6); las demás las crea el usuario.
        var deFabrica: Bool
        /// Subcategoría (Juan, 17-dic-2026: «las fotos de mi familia las quiero dividir por años»): la categoría de arriba.
        /// nil = de primer nivel. Lo guardado antes no lo trae y se lee nil.
        var padre: String? = nil
        /// Cómo se dividió (Dividir): por años o en N con nombres. nil = no se dividió.
        var reparto: Reparto? = nil
        /// El usuario la tocó (renombrar, dividir, juntar en ella): pasa de Propuesta a Tuya. nil en lo guardado antes.
        var tocada: Bool? = nil
    }

    /// Cómo se dividió una categoría (glosario: Dividir).
    enum Reparto: String, Codable { case anios, nombres }

    /// Propuesta · Tuya: la armó Alma y nadie la tocó, o es del usuario.
    static func esTuya(_ c: Categoria) -> Bool { !c.deFabrica || c.tocada == true }

    /// El nombre con el de arriba: «Personas y familia › 2024» (así se llama su álbum en Fotos).
    static func nombreCompleto(_ c: Categoria, _ e: Estado) -> String {
        var partes = [c.nombre], actual = c.padre, saltos = 0
        while let p = actual, saltos < 4, let arriba = e.categorias.first(where: { $0.id == p }) {
            partes.insert(arriba.nombre, at: 0)
            actual = arriba.padre
            saltos += 1
        }
        return partes.joined(separator: " › ")
    }

    static func nombreCompleto(_ id: String, _ e: Estado) -> String {
        e.categorias.first { $0.id == id }.map { nombreCompleto($0, e) } ?? ""
    }

    /// Las subcategorías que se ven de una categoría; las de años, de la más nueva a la más vieja.
    static func hijas(_ id: String, _ e: Estado) -> [Categoria] {
        let hs = visibles(e).filter { $0.padre == id }
        guard e.categorias.first(where: { $0.id == id })?.reparto == .anios else { return hs }
        return hs.sorted { $0.nombre > $1.nombre }
    }

    /// Las de arriba de una categoría, de la más cercana a la de primer nivel (como mucho 4: nunca un ciclo eterno).
    static func ancestros(_ id: String, _ e: Estado) -> [String] {
        var r: [String] = [], actual = e.categorias.first { $0.id == id }?.padre
        while let p = actual, r.count < 4, !r.contains(p) {
            r.append(p)
            actual = e.categorias.first { $0.id == p }?.padre
        }
        return r
    }

    /// La de primer nivel de una categoría (ella misma si no tiene padre).
    static func raiz(_ id: String, _ e: Estado) -> String { ancestros(id, e).last ?? id }

    /// El id de la subcategoría de un año («fab-personas·2024»).
    static func idAnio(_ padre: String, _ anio: Int) -> String { padre + "·" + String(anio) }

    /// Si la categoría se dividió por años, la subcategoría del año de esa fecha (siguiendo los desvíos); si no, la misma.
    /// Sin fecha se queda arriba.
    static func porAnio(_ c: String, _ fecha: Date?, _ e: Estado) -> String {
        guard let d = fecha, e.categorias.first(where: { $0.id == c })?.reparto == .anios else { return c }
        return destino(idAnio(c, O.calendario.component(.year, from: d)), e)
    }

    /// Si `id` es la subcategoría de un año que todavía no existe (llegó una foto de 2027), la crea dentro de su categoría.
    static func asegurarAnio(_ id: String, _ e: inout Estado) {
        guard !e.categorias.contains(where: { $0.id == id }), let corte = id.lastIndex(of: "·") else { return }
        let padre = String(id[..<corte]), anio = String(id[id.index(after: corte)...])
        guard anio.count == 4, Int(anio) != nil, e.categorias.first(where: { $0.id == padre })?.reparto == .anios else { return }
        e.categorias.append(Categoria(id: id, nombre: anio, deFabrica: false, padre: padre, tocada: true))
    }

    /// La categoría de fábrica de un tipo de foto (los nombres viven en OrdenarReglas.TipoFoto.categoria).
    static func deFabrica(_ t: O.TipoFoto) -> Categoria {
        Categoria(id: "fab-" + t.rawValue, nombre: t.categoria, deFabrica: true)
    }

    /// Las de fábrica, en su orden de siempre.
    static var deFabricaTodas: [Categoria] { O.TipoFoto.allCases.map(deFabrica) }

    // MARK: - T2 · Piezas y a qué categoría va cada una

    /// De dónde viene una pieza (para el ícono, el texto y «Ver de dónde salió»).
    enum Clase: String, Codable {
        case foto, captura, video, archivo
        var nombre: String {
            switch self {
            case .foto: return "Foto"
            case .captura: return "Captura"
            case .video: return "Video"
            case .archivo: return "Archivo"
            }
        }
    }

    /// Quién puso la pieza en su categoría. Lo que Tú moviste, Alma ya no lo cambia (categoriaDe no lo toca).
    enum Quien: String, Codable {
        case alma, tu, importada
        var texto: String {
            switch self {
            case .alma: return "Alma lo agrupó"
            case .tu: return "Tú lo moviste"
            case .importada: return "Alma la trajo"
            }
        }
    }

    /// Una foto, captura, video o archivo dentro de una o varias categorías. `id`: el localIdentifier de la foto o la ruta del
    /// archivo relativa a la carpeta elegida. La pertenencia es de muchas a muchas (`en`): una pieza puede estar en varias
    /// categorías sin duplicarse (sirve para las dos respuestas de P1). Claves cortas: pueden ser decenas de miles.
    struct Pieza: Codable, Equatable, Identifiable {
        var id: String
        var clase: Clase
        var fecha: Date?
        var quien: Quien = .alma
        var en: Set<String> = []
        enum CodingKeys: String, CodingKey { case id = "i", clase = "c", fecha = "f", quien = "q", en = "e" }
    }

    /// Todo lo de las categorías de este teléfono (CategoriasGuardadas lo guarda en Application Support, fuera del respaldo).
    struct Estado: Codable, Equatable {
        var categorias: [Categoria] = []
        var piezas: [String: Pieza] = [:]
        /// Al juntar A en B: lo que Alma mandaría a A va a B (A queda vacía y no se muestra).
        var desvios: [String: String] = [:]
        /// El localIdentifier del álbum de cada categoría en «Alma · Categorías» (Alma lo reconoce por esto, no por el título).
        var albumes: [String: String] = [:]
        /// T5 · Lo que Alma trajo a cada categoría con «Importar todas las coincidencias» (categoría → piezas): dicen
        /// «Alma la trajo» y se pueden quitar.
        var traidas: [String: Set<String>] = [:]
        /// T5 · Lo que el usuario quitó de una importación (supuesto S7, «no va»): la próxima importación no lo vuelve a traer.
        var noVan: [String: Set<String>] = [:]

        init() {}
        enum CodingKeys: String, CodingKey { case categorias, piezas, desvios, albumes, traidas, noVan }
        /// Lo guardado antes de T5 no tiene traidas ni noVan: todo lo que falta se lee vacío.
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            categorias = try c.decodeIfPresent([Categoria].self, forKey: .categorias) ?? []
            piezas = try c.decodeIfPresent([String: Pieza].self, forKey: .piezas) ?? [:]
            desvios = try c.decodeIfPresent([String: String].self, forKey: .desvios) ?? [:]
            albumes = try c.decodeIfPresent([String: String].self, forKey: .albumes) ?? [:]
            traidas = try c.decodeIfPresent([String: Set<String>].self, forKey: .traidas) ?? [:]
            noVan = try c.decodeIfPresent([String: Set<String>].self, forKey: .noVan) ?? [:]
        }
    }

    /// La categoría (por id) siguiendo los desvíos de juntar (como mucho 20 saltos: nunca un ciclo eterno).
    static func destino(_ id: String, _ e: Estado) -> String {
        var actual = id, saltos = 0
        while let sig = e.desvios[actual], sig != actual, saltos < 20 { actual = sig; saltos += 1 }
        return actual
    }

    /// LA regla de a qué categoría va una foto (R-01): la de fábrica de su tipo (lo que ve Vision), siguiendo los desvíos; si
    /// esa categoría se dividió por años, la subcategoría de su año.
    static func categoriaDe(_ f: O.Foto, en e: Estado) -> String {
        porAnio(destino(deFabrica(O.tipo(f)).id, e), f.fecha, e)
    }

    static func clase(_ f: O.Foto) -> Clase {
        f.esCaptura ? .captura : f.esVideo ? .video : .foto
    }

    /// Mete lo que Alma acaba de ordenar: cada foto nueva va a su categoría (categoriaDe) con «Alma lo agrupó». Las que ya
    /// agrupó Alma siguen a categoriaDe (si Vision la ve mejor, se acomoda); lo que Tú moviste y lo que Alma trajo nunca
    /// cambia. Con `todas` (acceso completo a Fotos), las fotos que ya no están en el teléfono salen (los archivos no se tocan).
    static func meter(_ fotos: [O.Foto], en e: Estado, todas: Bool) -> Estado {
        var r = e
        asegurarFabrica(&r)
        var vistas = Set<String>()
        vistas.reserveCapacity(fotos.count)
        for f in fotos {
            vistas.insert(f.id)
            let cat = categoriaDe(f, en: r)
            asegurarAnio(cat, &r)
            if var p = r.piezas[f.id] {
                p.fecha = f.fecha
                p.clase = clase(f)
                if p.quien == .alma { p.en = [cat] }
                r.piezas[f.id] = p
            } else {
                r.piezas[f.id] = Pieza(id: f.id, clase: clase(f), fecha: f.fecha, quien: .alma, en: [cat])
            }
        }
        if todas {
            for (id, p) in r.piezas where p.clase != .archivo && !vistas.contains(id) { r.piezas[id] = nil }
        }
        return r
    }

    /// Las categorías de fábrica están siempre (aunque vacías no se muestran); las que faltan se agregan al principio, en orden.
    static func asegurarFabrica(_ e: inout Estado) {
        let ya = Set(e.categorias.map { $0.id })
        let faltan = deFabricaTodas.filter { !ya.contains($0.id) }
        if !faltan.isEmpty { e.categorias = faltan + e.categorias }
    }

    // MARK: Archivos (la carpeta que el usuario eligió en Ordenar › Archivos)

    /// La categoría de un archivo: si su carpeta se llama como una de fábrica (Documentos, Capturas, Videos, Otros), esa; si
    /// no, una con el nombre de su carpeta (Contratos, Facturas, Hojas de cálculo…).
    static func deArchivo(_ c: O.Categoria) -> Categoria {
        if let t = O.TipoFoto.allCases.first(where: { $0.categoria == c.carpeta }) { return deFabrica(t) }
        return Categoria(id: "fab-arc-" + c.rawValue, nombre: c.carpeta, deFabrica: true)
    }

    /// La fecha del nombre claro («2026-02-03 · notas.pdf»), o nil.
    static func fechaDeNombre(_ ruta: String) -> Date? {
        let n = (ruta as NSString).lastPathComponent
        guard O.empiezaConFecha(n) else { return nil }
        let c = Array(n.prefix(10))
        guard let a = Int(String(c[0..<4])), let m = Int(String(c[5..<7])), let d = Int(String(c[8..<10])) else { return nil }
        var dc = DateComponents(); dc.year = a; dc.month = m; dc.day = d; dc.hour = 12
        return O.calendario.date(from: dc)
    }

    /// Lo que OrdenarArchivos movió (desde, hasta): la pieza que ya existía cambia de ruta y se queda en sus categorías; uno
    /// nuevo entra a la categoría de su carpeta con «Alma lo agrupó». Lo que va a «Para revisar · eliminar» sale de las
    /// categorías (Juan decide en Archivos). Al deshacer se llama con los pares al revés.
    static func moverArchivos(_ pares: [(String, String)], en e: Estado) -> Estado {
        var r = e
        asegurarFabrica(&r)
        for (de, a) in pares {
            let vieja = r.piezas[de]
            r.piezas[de] = nil
            if a.hasPrefix(O.paraRevisar + "/") { continue }
            if var p = vieja {
                p.id = a
                r.piezas[a] = p
                continue
            }
            let carpeta = a.split(separator: "/").first.map(String.init) ?? ""
            guard a.contains("/"), let c = O.Categoria.allCases.first(where: { $0.carpeta == carpeta }) else { continue }
            let cat = deArchivo(c)
            if !r.categorias.contains(where: { $0.id == cat.id }) { r.categorias.append(cat) }
            let fecha = fechaDeNombre(a), va = porAnio(destino(cat.id, r), fecha, r)
            asegurarAnio(va, &r)
            r.piezas[a] = Pieza(id: a, clase: .archivo, fecha: fecha, quien: .alma, en: [va])
        }
        return r
    }

    /// Un álbum de «Alma · Categorías»: la categoría (id y nombre) con sus fotos (los archivos no van a Fotos).
    struct AlbumCategoria: Equatable, Sendable {
        var id: String
        var nombre: String
        var ids: [String]
    }

    /// Los álbumes que hay que armar: cada categoría con al menos una foto, en su orden, y sus fotos de la más nueva a la más
    /// vieja. Agregar a un álbum no copia ni mueve la foto.
    static func albumes(_ e: Estado) -> [AlbumCategoria] {
        var m: [String: [Pieza]] = [:]
        for p in e.piezas.values where p.clase != .archivo { for c in p.en { m[c, default: []].append(p) } }
        return e.categorias.compactMap { c -> AlbumCategoria? in
            guard let ps = m[c.id], !ps.isEmpty else { return nil }
            return AlbumCategoria(id: c.id, nombre: nombreCompleto(c, e), ids: ps.sorted(by: masNueva).map { $0.id })
        }
    }

    // MARK: Filtros (Fecha × Categorías, combinados)

    enum FiltroFecha: Equatable, Hashable {
        case todo, esteMes, esteAnio, anio(Int)
    }

    struct Filtro: Equatable {
        var fecha: FiltroFecha = .todo
        /// Vacío: todas.
        var categorias: Set<String> = []
    }

    static func pasa(_ fecha: Date?, _ f: FiltroFecha, hoy: Date) -> Bool {
        if f == .todo { return true }
        guard let d = fecha else { return false }
        let a = O.calendario.component(.year, from: d), ah = O.calendario.component(.year, from: hoy)
        switch f {
        case .todo: return true
        case .esteMes: return a == ah && O.calendario.component(.month, from: d) == O.calendario.component(.month, from: hoy)
        case .esteAnio: return a == ah
        case .anio(let x): return a == x
        }
    }

    /// Una categoría en la Lista o en las Pilas: cuántas piezas (y cuántas de Fotos y de Archivos), de qué fecha a qué fecha y
    /// las 3 más nuevas para las miniaturas.
    struct Grupo: Equatable, Identifiable {
        var categoria: Categoria
        var total = 0
        var fotos = 0
        var archivos = 0
        var desde: Date?
        var hasta: Date?
        var muestra: [Pieza] = []
        var id: String { categoria.id }
    }

    /// Las categorías que se ven: sin las juntadas en otra (desvío) y en su orden.
    static func visibles(_ e: Estado) -> [Categoria] { e.categorias.filter { e.desvios[$0.id] == nil } }

    /// Lo más nuevo primero; sin fecha al final.
    static func masNueva(_ a: Pieza, _ b: Pieza) -> Bool {
        let fa = a.fecha ?? .distantPast, fb = b.fecha ?? .distantPast
        return fa != fb ? fa > fb : a.id < b.id
    }

    /// Los grupos con el filtro (R-01 ya decidió dónde va cada pieza): una de fábrica vacía no sale; una tuya vacía sí (para
    /// poder llenarla), salvo con un filtro de fecha.
    static func grupos(_ e: Estado, _ f: Filtro, hoy: Date) -> [Grupo] {
        var m: [String: Grupo] = [:]
        var tops: [String: [Pieza]] = [:]
        let cats = visibles(e).filter { f.categorias.isEmpty || f.categorias.contains($0.id) }
        for c in cats { m[c.id] = Grupo(categoria: c) }
        for p in e.piezas.values where pasa(p.fecha, f.fecha, hoy: hoy) {
            for c in p.en {
                guard var g = m[c] else { continue }
                g.total += 1
                if p.clase == .archivo { g.archivos += 1 } else { g.fotos += 1 }
                if let d = p.fecha {
                    if g.desde == nil || d < g.desde! { g.desde = d }
                    if g.hasta == nil || d > g.hasta! { g.hasta = d }
                }
                m[c] = g
                var t = tops[c, default: []]
                t.append(p)
                if t.count > 6 { t.sort(by: masNueva); t.removeLast(t.count - 3) }
                tops[c] = t
            }
        }
        return cats.compactMap { c -> Grupo? in
            guard var g = m[c.id] else { return nil }
            g.muestra = Array((tops[c.id] ?? []).sorted(by: masNueva).prefix(3))
            if g.total == 0 && (c.deFabrica || f.fecha != .todo) { return nil }
            return g
        }
    }

    /// Cuántas piezas distintas pasan el filtro (una pieza en dos categorías cuenta una vez).
    static func cuantasPiezas(_ e: Estado, _ f: Filtro, hoy: Date) -> Int {
        let cats = Set(visibles(e).map { $0.id }).filter { f.categorias.isEmpty || f.categorias.contains($0) }
        return e.piezas.values.filter { !$0.en.isDisjoint(with: cats) && pasa($0.fecha, f.fecha, hoy: hoy) }.count
    }

    /// Las piezas de una categoría con el filtro de fecha, de la más nueva a la más vieja.
    static func piezas(de c: String, _ e: Estado, fecha: FiltroFecha, hoy: Date) -> [Pieza] {
        e.piezas.values.filter { $0.en.contains(c) && pasa($0.fecha, fecha, hoy: hoy) }.sorted(by: masNueva)
    }

    /// Los años que tienen piezas, del más nuevo al más viejo (para «Elegir un año»).
    static func anios(_ e: Estado) -> [Int] {
        Set(e.piezas.values.compactMap { $0.fecha.map { O.calendario.component(.year, from: $0) } }).sorted(by: >)
    }

    // MARK: Vista (Juan, 16-dic-2026: «escogí C, pero también me gustaría que fuese posible con algún toggle cambiarlo a la
    // vista tipo B»): C · Lista de fábrica, con un cambio a B · Pilas que se recuerda en el teléfono (UserDefaults).

    enum Vista: String, CaseIterable {
        case lista, pilas
        var nombre: String { self == .lista ? "Lista" : "Pilas" }
    }
    static let vistaDeFabrica: Vista = .lista
    static let claveVista = "ordenar_categorias_vista"
    static func vista(_ s: String?) -> Vista { s.flatMap { Vista(rawValue: $0) } ?? vistaDeFabrica }

    // MARK: Textos

    static let mesesCortos = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    /// «16 mar 2024».
    static func fechaTexto(_ d: Date?) -> String {
        guard let d else { return "Sin fecha" }
        let c = O.calendario.dateComponents([.year, .month, .day], from: d)
        return "\(c.day ?? 1) \(mesesCortos[max(1, min(12, c.month ?? 1)) - 1]) \(c.year ?? 0)"
    }

    /// «mar 2024».
    static func mesTexto(_ d: Date) -> String {
        let c = O.calendario.dateComponents([.year, .month], from: d)
        return "\(mesesCortos[max(1, min(12, c.month ?? 1)) - 1]) \(c.year ?? 0)"
    }

    /// El título de una pieza: el nombre del archivo, o «Foto · 16 mar 2024».
    static func titulo(_ p: Pieza) -> String {
        p.clase == .archivo ? (p.id as NSString).lastPathComponent : p.clase.nombre + " · " + fechaTexto(p.fecha)
    }

    /// «6 fotos», «3 fotos · 4 archivos», «1 archivo», «Vacía».
    static func cuantas(_ g: Grupo) -> String {
        var partes: [String] = []
        if g.fotos > 0 { partes.append(g.fotos == 1 ? "1 foto" : "\(g.fotos) fotos") }
        if g.archivos > 0 { partes.append(g.archivos == 1 ? "1 archivo" : "\(g.archivos) archivos") }
        return partes.isEmpty ? "Vacía" : partes.joined(separator: " · ")
    }

    /// «mar 2024 – dic 2026», «dic 2026» o "".
    static func fechas(_ g: Grupo) -> String {
        guard let d = g.desde, let h = g.hasta else { return "" }
        let a = mesTexto(d), b = mesTexto(h)
        return a == b ? a : a + " – " + b
    }

    static func textoFecha(_ f: FiltroFecha) -> String {
        switch f {
        case .todo: return "Todo"
        case .esteMes: return "Este mes"
        case .esteAnio: return "Este año"
        case .anio(let a): return String(a)
        }
    }

    static func textoCategorias(_ sel: Set<String>, _ e: Estado) -> String {
        let nombres = visibles(e).filter { sel.contains($0.id) }.map { $0.nombre }
        if nombres.isEmpty { return "Todas" }
        return nombres.count == 1 ? nombres[0] : "\(nombres.count) categorías"
    }

    /// «43 piezas».
    static func textoPiezas(_ n: Int) -> String { n == 1 ? "1 pieza" : "\(n) piezas" }

    /// Lo que dice la tarjeta de la pieza: quién la puso (en esa categoría: quienEn), dónde y que sigue en su lugar.
    static func textoPieza(_ p: Pieza, en c: Categoria?, quien: Quien? = nil) -> String {
        let donde = c.map { " en «\($0.nombre)»" } ?? ""
        let sigue = p.clase == .archivo ? "Sigue en Archivos, en tu teléfono." : "Sigue en Fotos, en tu teléfono."
        return (quien ?? p.quien).texto + donde + ". " + sigue
    }

    /// Quién puso la pieza en ESTA categoría: «Alma la trajo» solo donde Alma la importó; en su categoría de antes sigue
    /// diciendo «Alma lo agrupó» (o «Tú lo moviste»).
    static func quienEn(_ p: Pieza, _ categoria: String?, _ e: Estado) -> Quien {
        if let c = categoria, e.traidas[c]?.contains(p.id) == true { return .importada }
        return p.quien == .importada ? .alma : p.quien
    }

    // MARK: - T3 · Cambiar a mano (Juan, 16-dic-2026: «que el usuario tenga la capacidad de cambiar esas agrupaciones en
    // cualquier momento»). Una sola puerta (R-02): aplicar(_:a:nuevoId:), con su deshacer. La vista nunca toca lo guardado.

    enum Cambio: Equatable {
        /// Mover a mano SÍ saca la pieza de la categoría de antes (tinta de Juan) y queda «Tú lo moviste».
        case mover(pieza: String, de: String, a: String)
        case renombrar(categoria: String, nombre: String)
        /// A queda vacía y lo que Alma mandaría a A va a B (desvío). Su álbum se queda (Alma no borra álbumes).
        case juntar(String, en: String)
        case crearVacia(nombre: String)
        /// T4 · Una categoría nueva con lo encontrado al buscar (nombre = la búsqueda). P1 · A (Juan, 16-dic-2026: «una foto
        /// puede quedar también en su categoría de antes»): las piezas SIGUEN en la suya y quedan «Tú lo moviste».
        case crearCon(nombre: String, piezas: [String])
        /// T5 · Las fotos de ejemplo que el usuario mete en una categoría (de la fototeca). Con P1 · A siguen también en la suya.
        case meterEjemplos(categoria: String, piezas: [Pieza])
        /// T5 · «Importar todas las coincidencias»: lo que Alma encontró parecido a los ejemplos. Dicen «Alma la trajo» y,
        /// con P1 · A, siguen también en su categoría de antes. Lo que el usuario quitó antes («no va») no entra.
        case importar(categoria: String, piezas: [Pieza])
        /// T5 · Quitar lo que Alma trajo (una o todas): sale de esta categoría y de su álbum (la foto no se toca) y queda «no va».
        case quitarTraidas(categoria: String, piezas: [String])
        /// Dividir por años (Juan, 17-dic-2026: «las fotos de mi familia las quiero dividir por años»): cada pieza con fecha va
        /// a la subcategoría de su año; lo que Alma agrupe después cae solo en su año (porAnio). Sin fecha se queda arriba.
        case dividirPorAnios(categoria: String)
        /// Dividir en N (Juan: «Spacio AM lo quiero dividir en 4 carpetas según cada uno de los proyectos»): nacen vacías con
        /// esos nombres; las piezas se quedan arriba («sin repartir») hasta que el usuario las mueva (supuesto S3).
        case dividirEn(categoria: String, nombres: [String])
    }

    /// Lo que hay que hacer en Fotos después de un cambio: agregar o quitar fotos de un álbum (nunca borrar) o renombrarlo.
    enum AccionFotos: Equatable, Sendable {
        case renombrar(categoria: String, nombre: String)
        case agregar(categoria: String, ids: [String])
        case quitar(categoria: String, ids: [String])
    }

    enum Rechazo: Error, Equatable {
        case nombreVacio, nombreLargo, nombreRepetido, noExiste, mismaCategoria, nadaEncontrado, nadaNuevo
        case yaDividida, nadaQueDividir, pocasPartes, muchasPartes
        var texto: String {
            switch self {
            case .yaDividida: return "Esa categoría ya está dividida. Divide una de sus subcategorías o deshaz la división."
            case .nadaQueDividir: return "No tiene fotos con fecha para repartir por años."
            case .pocasPartes: return "Dime al menos dos nombres."
            case .muchasPartes: return "Como mucho \(CategoriasReglas.maxPartes) partes a la vez."
            case .nadaEncontrado: return "No encontré nada con esa búsqueda."
            case .nadaNuevo: return "No hay fotos nuevas para traer: ya están aquí o las quitaste antes."
            case .nombreVacio: return "Escribe un nombre."
            case .nombreLargo: return "Un nombre corto, de \(CategoriasReglas.largoNombre) letras como mucho."
            case .nombreRepetido: return "Ya hay una categoría con ese nombre."
            case .noExiste: return "Esa categoría ya no está."
            case .mismaCategoria: return "Ya está ahí."
            }
        }
    }

    /// Cómo estaba lo que tocó un cambio (para deshacer): las categorías, los desvíos y las piezas tocadas, tal como eran.
    struct Paso: Equatable {
        var categorias: [Categoria]
        var desvios: [String: String]
        var piezas: [String: Pieza]
        var aviso: String
        /// T5: lo traído y lo que no va, tal como era, y las piezas que el cambio creó (al deshacer, salen).
        var traidas: [String: Set<String>] = [:]
        var noVan: [String: Set<String>] = [:]
        var nuevas: [String] = []
    }

    struct Resultado: Equatable {
        var estado: Estado
        var fotos: [AccionFotos]
        var paso: Paso
        var aviso: String
    }

    static let largoNombre = 40
    /// Cuántas subcategorías como mucho al dividir en N.
    static let maxPartes = 12
    /// Cuántos cambios se pueden deshacer.
    static let topeDeshacer = 20

    /// El nombre limpio y si se puede usar (de 1 a 40 letras y sin repetir otra categoría visible, sin mirar acentos).
    /// Sin repetir entre las del mismo nivel (`padre`): dos subcategorías «2024» pueden vivir en categorías distintas.
    static func nombreValido(_ n: String, _ e: Estado, salvo: String? = nil, padre: String? = nil) throws -> String {
        let limpio = n.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
        if limpio.isEmpty { throw Rechazo.nombreVacio }
        if limpio.count > largoNombre { throw Rechazo.nombreLargo }
        let clave = O.sinAcentos(limpio).lowercased()
        let nivel = salvo.flatMap { s in e.categorias.first { $0.id == s }?.padre } ?? padre
        if visibles(e).contains(where: { $0.id != salvo && $0.padre == nivel && O.sinAcentos($0.nombre).lowercased() == clave }) {
            throw Rechazo.nombreRepetido
        }
        return limpio
    }

    /// Marca la categoría como Tuya.
    static func tocar(_ id: String, _ e: inout Estado) {
        if let i = e.categorias.firstIndex(where: { $0.id == id }) { e.categorias[i].tocada = true }
    }

    /// «Grow, Epi, Casa y Web».
    static func lista(_ ns: [String]) -> String {
        ns.count <= 1 ? (ns.first ?? "") : ns.dropLast().joined(separator: ", ") + " y " + ns.last!
    }

    static func nombre(_ id: String, _ e: Estado) -> String { e.categorias.first { $0.id == id }?.nombre ?? "" }

    /// LA puerta para cambiar las categorías (R-02): devuelve el estado nuevo, lo que hay que hacer en Fotos, cómo deshacerlo
    /// y el aviso corto. `nuevoId` es el id de una categoría nueva (lo da quien llama: CategoriasGuardadas).
    static func aplicar(_ c: Cambio, a e: Estado, nuevoId: String) throws -> Resultado {
        var r = e
        var tocadas: [String] = []
        let aviso: String
        switch c {
        case .mover(let id, let de, let a):
            guard var p = r.piezas[id], visibles(r).contains(where: { $0.id == a }) else { throw Rechazo.noExiste }
            if de == a || (p.en.contains(a) && !p.en.contains(de)) { throw Rechazo.mismaCategoria }
            p.en.remove(de)
            p.en.insert(a)
            p.quien = .tu
            r.piezas[id] = p
            r.traidas[de]?.remove(id)
            if r.traidas[de]?.isEmpty == true { r.traidas[de] = nil }
            tocadas = [id]
            aviso = "La moviste a «\(nombre(a, r))». Dice «Tú lo moviste» y Alma ya no la cambia."
        case .renombrar(let id, let n):
            guard let i = r.categorias.firstIndex(where: { $0.id == id }) else { throw Rechazo.noExiste }
            let limpio = try nombreValido(n, r, salvo: id)
            r.categorias[i].nombre = limpio
            r.categorias[i].tocada = true
            aviso = "Ahora se llama «\(limpio)». Su álbum en Fotos también."
        case .juntar(let a, let b):
            guard a != b else { throw Rechazo.mismaCategoria }
            guard visibles(r).contains(where: { $0.id == a }), visibles(r).contains(where: { $0.id == b }) else { throw Rechazo.noExiste }
            // Juntar una categoría en una de sus propias subcategorías haría un círculo (la de arriba dentro de su hija).
            if ancestros(b, r).contains(a) { throw Rechazo.mismaCategoria }
            for (id, var p) in r.piezas where p.en.contains(a) {
                p.en.remove(a)
                // Si B se dividió por años, cada una va a su año (la subcategoría nace si falta).
                let va = porAnio(b, p.fecha, r)
                asegurarAnio(va, &r)
                p.en.insert(va)
                p.quien = .tu
                r.piezas[id] = p
                tocadas.append(id)
            }
            // Las subcategorías de A pasan a B; B queda Tuya.
            for i in r.categorias.indices where r.categorias[i].padre == a { r.categorias[i].padre = b }
            tocar(b, &r)
            for (k, v) in r.desvios where v == a { r.desvios[k] = b }
            r.desvios[a] = b
            if let t = r.traidas.removeValue(forKey: a) { r.traidas[b, default: []].formUnion(t) }
            if let n = r.noVan.removeValue(forKey: a) { r.noVan[b, default: []].formUnion(n) }
            let total = r.piezas.values.filter { $0.en.contains(b) }.count
            aviso = "Juntaste «\(nombre(a, r))» en «\(nombre(b, r))»: ahora son \(textoPiezas(total))."
        case .crearVacia(let n):
            let limpio = try nombreValido(n, r)
            r.categorias.append(Categoria(id: nuevoId, nombre: limpio, deFabrica: false))
            aviso = "Creaste «\(limpio)». Está vacía: mantén una pieza y suéltala aquí."
        case .crearCon(let n, let ids):
            let limpio = try nombreValido(primeraMayuscula(n), r)
            var ya = Set<String>()
            let hay = ids.filter { r.piezas[$0] != nil && ya.insert($0).inserted }
            guard !hay.isEmpty else { throw Rechazo.nadaEncontrado }
            r.categorias.append(Categoria(id: nuevoId, nombre: limpio, deFabrica: false))
            for id in hay {
                guard var p = r.piezas[id] else { continue }
                p.en.insert(nuevoId)   // P1 · A: se agrega, no se mueve
                p.quien = .tu          // así Alma no se la quita al volver a ordenar (meter solo acomoda lo de «Alma lo agrupó»)
                r.piezas[id] = p
            }
            tocadas = hay
            aviso = "Creaste «\(limpio)» con \(textoPiezas(hay.count)). Siguen también en su categoría de antes."
        case .meterEjemplos(let cat, let nuevas):
            guard visibles(r).contains(where: { $0.id == cat }) else { throw Rechazo.noExiste }
            for x in nuevas {
                if var p = r.piezas[x.id] {
                    guard !p.en.contains(cat) else { continue }
                    p.en.insert(cat)   // P1 · A: sigue también en la suya
                    p.quien = .tu
                    r.piezas[x.id] = p
                } else {
                    var p = x
                    p.en = [cat]
                    p.quien = .tu
                    r.piezas[x.id] = p
                }
                r.noVan[cat]?.remove(x.id)
                tocadas.append(x.id)
            }
            guard !tocadas.isEmpty else { throw Rechazo.mismaCategoria }
            let cuantas = tocadas.count == 1 ? "1 foto" : "\(tocadas.count) fotos"
            aviso = "Metiste \(cuantas) en «\(nombre(cat, r))». Siguen también en su categoría de antes."
        case .importar(let cat, let traer):
            guard visibles(r).contains(where: { $0.id == cat }) else { throw Rechazo.noExiste }
            let fuera = r.noVan[cat] ?? []
            for x in traer where !fuera.contains(x.id) {
                if var p = r.piezas[x.id] {
                    guard !p.en.contains(cat) else { continue }
                    p.en.insert(cat)   // P1 · A: sigue también en su categoría de antes
                    if p.quien == .alma { p.quien = .importada }   // lo que Tú moviste sigue siendo tuyo
                    r.piezas[x.id] = p
                } else {
                    var p = x
                    p.en = [cat]
                    p.quien = .importada
                    r.piezas[x.id] = p
                }
                r.traidas[cat, default: []].insert(x.id)
                tocadas.append(x.id)
            }
            guard !tocadas.isEmpty else { throw Rechazo.nadaNuevo }
            aviso = "Alma trajo \(textoPiezas(tocadas.count)) a «\(nombre(cat, r))». Siguen también en su categoría de antes. Quita las que no van."
        case .quitarTraidas(let cat, let ids):
            let traidas = r.traidas[cat] ?? []
            var ya = Set<String>()
            for id in ids where traidas.contains(id) && ya.insert(id).inserted {
                r.traidas[cat]?.remove(id)
                r.noVan[cat, default: []].insert(id)
                if var p = r.piezas[id] {
                    p.en.remove(cat)
                    // Si ya no está traída en ninguna, vuelve a ser de Alma (al ordenar otra vez entra a su categoría).
                    if p.quien == .importada && !r.traidas.values.contains(where: { $0.contains(id) }) { p.quien = .alma }
                    r.piezas[id] = p
                }
                tocadas.append(id)
            }
            guard !tocadas.isEmpty else { throw Rechazo.noExiste }
            if r.traidas[cat]?.isEmpty == true { r.traidas[cat] = nil }
            aviso = tocadas.count == 1 ? "La quitaste de «\(nombre(cat, r))». Alma no la vuelve a traer."
                                       : "Quitaste \(tocadas.count) de «\(nombre(cat, r))». Alma no las vuelve a traer."
        case .dividirPorAnios(let id):
            guard let i = r.categorias.firstIndex(where: { $0.id == id }), visibles(r).contains(where: { $0.id == id }) else { throw Rechazo.noExiste }
            if r.categorias[i].reparto != nil || !hijas(id, r).isEmpty { throw Rechazo.yaDividida }
            r.categorias[i].reparto = .anios
            r.categorias[i].tocada = true
            var anios = Set<Int>()
            for (pid, var p) in r.piezas where p.en.contains(id) && p.fecha != nil {
                let va = porAnio(id, p.fecha, r)
                asegurarAnio(va, &r)
                p.en.remove(id)
                p.en.insert(va)
                r.piezas[pid] = p
                tocadas.append(pid)
                anios.insert(O.calendario.component(.year, from: p.fecha!))
            }
            guard !anios.isEmpty else { throw Rechazo.nadaQueDividir }
            let nombres = anios.sorted().map(String.init)
            aviso = "Dividiste «\(nombre(id, r))» por años: \(lista(nombres)). Las fotos nuevas caen solas en su año."
        case .dividirEn(let id, let ns):
            guard let i = r.categorias.firstIndex(where: { $0.id == id }), visibles(r).contains(where: { $0.id == id }) else { throw Rechazo.noExiste }
            if r.categorias[i].reparto != nil || !hijas(id, r).isEmpty { throw Rechazo.yaDividida }
            var limpios: [String] = []
            for n in ns {
                let l = try nombreValido(primeraMayuscula(n), r, padre: id)
                if !limpios.contains(where: { O.sinAcentos($0).lowercased() == O.sinAcentos(l).lowercased() }) { limpios.append(l) }
            }
            if limpios.count < 2 { throw Rechazo.pocasPartes }
            if limpios.count > maxPartes { throw Rechazo.muchasPartes }
            r.categorias[i].reparto = .nombres
            r.categorias[i].tocada = true
            for (k, n) in limpios.enumerated() {
                r.categorias.append(Categoria(id: nuevoId + "-" + String(k + 1), nombre: n, deFabrica: false, padre: id, tocada: true))
            }
            aviso = "Dividiste «\(nombre(id, r))» en \(lista(limpios)). Sus fotos siguen arriba hasta que las muevas."
        }
        var antes: [String: Pieza] = [:]
        var creadas: [String] = []
        for id in tocadas { if let p = e.piezas[id] { antes[id] = p } else { creadas.append(id) } }
        let paso = Paso(categorias: e.categorias, desvios: e.desvios, piezas: antes, aviso: aviso,
                        traidas: e.traidas, noVan: e.noVan, nuevas: creadas)
        return Resultado(estado: r, fotos: acciones(de: e, a: r, tocadas: tocadas), paso: paso, aviso: aviso)
    }

    /// «playa» → «Playa» (el nombre de una categoría creada con lo encontrado).
    static func primeraMayuscula(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let f = t.first else { return t }
        return f.uppercased() + String(t.dropFirst())
    }

    /// Deshacer el último cambio: todo como estaba (categorías, desvíos y piezas tocadas) y lo que hay que hacer en Fotos.
    static func deshacer(_ p: Paso, en e: Estado) -> (estado: Estado, fotos: [AccionFotos]) {
        var r = e
        r.categorias = p.categorias
        r.desvios = p.desvios
        r.traidas = p.traidas
        r.noVan = p.noVan
        for (id, pieza) in p.piezas { r.piezas[id] = pieza }
        for id in p.nuevas { r.piezas[id] = nil }
        return (r, acciones(de: e, a: r, tocadas: Array(p.piezas.keys) + p.nuevas))
    }

    /// Lo que cambia en Fotos entre dos estados: los álbumes renombrados y, de las piezas tocadas que son fotos (no archivos),
    /// las que entran o salen de cada categoría. Primero renombrar, luego agregar y al final quitar.
    static func acciones(de a: Estado, a b: Estado, tocadas: [String]) -> [AccionFotos] {
        var r: [AccionFotos] = []
        for c in b.categorias {
            // con el nombre completo: renombrar una categoría también renombra los álbumes de sus subcategorías
            if let v = a.categorias.first(where: { $0.id == c.id }) {
                let antes = nombreCompleto(v, a), ahora = nombreCompleto(c, b)
                if antes != ahora { r.append(.renombrar(categoria: c.id, nombre: ahora)) }
            }
        }
        var entran: [String: [String]] = [:], salen: [String: [String]] = [:]
        for id in tocadas.sorted() {
            guard let p = b.piezas[id] ?? a.piezas[id], p.clase != .archivo else { continue }
            let ya = a.piezas[id]?.en ?? [], ahora = b.piezas[id]?.en ?? []
            for c in ahora.subtracting(ya) { entran[c, default: []].append(id) }
            for c in ya.subtracting(ahora) { salen[c, default: []].append(id) }
        }
        for c in entran.keys.sorted() { r.append(.agregar(categoria: c, ids: entran[c]!)) }
        for c in salen.keys.sorted() { r.append(.quitar(categoria: c, ids: salen[c]!)) }
        return r
    }
}


// MARK: - T4 · Buscar con palabras (historia 8; banco que Juan miró: «recibo de luz», «cocina», «playa» y «Crear uno con lo
// encontrado»). Busca en tres lugares, todo en el teléfono: lo que vio Vision (con un diccionario español → identificadores),
// el nombre de sus categorías y las palabras leídas de capturas y documentos (o el nombre, si es un archivo). Sin acentos ni
// mayúsculas, y cada palabra de la búsqueda tiene que estar («recibo de luz» = recibo Y luz).

extension CategoriasReglas {
    /// Palabras en español → partes de los identificadores de VNClassifyImageRequest (se comparan como en
    /// OrdenarReglas.coincide). Las claves se guardan sin acentos (clave), igual que la búsqueda y las palabras leídas.
    static let palabrasVision: [String: [String]] = {
        let crudo: [(String, [String])] = [
            // Casa y diseño
            ("cocina", ["kitchen"]), ("baño", ["bathroom", "toilet", "shower", "sink"]), ("dormitorio", ["bedroom", "bed"]),
            ("habitación", ["bedroom", "room"]), ("cuarto", ["bedroom", "room"]), ("sala", ["living_room", "living", "sofa", "couch"]),
            ("comedor", ["dining", "table"]), ("casa", ["house", "home", "interior"]), ("apartamento", ["apartment", "interior"]),
            ("edificio", ["building"]), ("ventana", ["window"]), ("puerta", ["door"]), ("cama", ["bed"]), ("sofá", ["sofa", "couch"]),
            ("mueble", ["furniture"]), ("lámpara", ["lamp"]), ("escalera", ["stairs"]), ("balcón", ["balcony"]),
            ("piscina", ["pool"]), ("jardín", ["garden"]), ("hotel", ["hotel"]), ("diseño", ["interior", "furniture"]),
            // Documentos
            ("recibo", ["receipt", "document"]), ("factura", ["receipt", "document"]), ("documento", ["document", "paper", "text"]),
            ("papel", ["paper", "document"]), ("contrato", ["document", "paper", "text"]), ("carta", ["letter", "document"]),
            ("libro", ["book"]), ("menú", ["menu"]), ("boleto", ["ticket"]), ("entrada", ["ticket"]),
            ("tarjeta", ["credit_card", "id_card"]), ("pizarra", ["whiteboard"]), ("letrero", ["sign"]), ("cartel", ["poster", "sign"]),
            ("captura", ["screenshot"]), ("pantalla", ["screenshot"]),
            // Comida
            ("comida", ["food", "dish", "meal"]), ("plato", ["dish", "food"]), ("postre", ["dessert", "cake"]), ("pastel", ["cake"]),
            ("fruta", ["fruit"]), ("verdura", ["vegetable"]), ("bebida", ["drink", "beverage"]), ("café", ["coffee"]), ("pan", ["bread"]),
            ("pizza", ["pizza"]), ("ensalada", ["salad"]), ("vino", ["wine"]), ("coctel", ["cocktail"]), ("desayuno", ["breakfast"]),
            ("hamburguesa", ["burger"]), ("pasta", ["pasta"]), ("sopa", ["soup"]), ("carne", ["meat"]), ("mariscos", ["seafood"]),
            ("queso", ["cheese"]),
            // Personas y familia
            ("persona", ["people", "person", "adult"]), ("gente", ["people", "crowd"]), ("familia", ["family", "people", "child"]),
            ("niño", ["child", "baby"]), ("niña", ["child", "baby"]), ("bebé", ["baby"]), ("boda", ["wedding"]), ("retrato", ["portrait"]),
            ("selfie", ["selfie"]),
            // Paisajes
            ("playa", ["beach", "shore"]), ("mar", ["ocean", "sea"]), ("montaña", ["mountain", "hill"]), ("paisaje", ["landscape"]),
            ("cielo", ["sky"]), ("atardecer", ["sunset"]), ("amanecer", ["sunrise"]), ("lago", ["lake"]), ("río", ["river"]),
            ("bosque", ["forest"]), ("árbol", ["tree"]), ("cascada", ["waterfall"]), ("desierto", ["desert"]), ("nieve", ["snow"]),
            ("volcán", ["volcano"]), ("nube", ["cloud"]), ("parque", ["park"]), ("flor", ["flower"]), ("ciudad", ["cityscape", "city"]),
            // Otros de uso común
            ("perro", ["dog"]), ("gato", ["cat"]), ("mascota", ["dog", "cat", "pet"]), ("carro", ["car", "vehicle"]), ("coche", ["car"]),
            ("avión", ["airplane", "aircraft"]), ("bicicleta", ["bicycle"]),
        ]
        var r: [String: [String]] = [:]
        for (k, v) in crudo { r[CategoriasReglas.clave(k), default: []].append(contentsOf: v) }
        return r
    }()

    /// Palabras que no buscan nada («recibo de luz» busca «recibo» y «luz»).
    static let vacias: Set<String> = ["de", "del", "la", "las", "el", "los", "lo", "y", "e", "o", "u", "en", "un", "una", "unos",
                                      "unas", "con", "por", "para", "mi", "mis", "al", "a", "que", "fotos", "foto"]

    /// Sin acentos ni mayúsculas (como OrdenarReglas.palabrasLeidas).
    static func clave(_ s: String) -> String { O.sinAcentos(s).lowercased() }

    static func partes(_ s: String) -> [String] {
        clave(s).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// Las palabras de la búsqueda, sin las vacías ni repetidas.
    static func terminos(_ consulta: String) -> [String] {
        var ya = Set<String>()
        return partes(consulta).filter { !vacias.contains($0) && ya.insert($0).inserted }
    }

    /// Singular y plural: «playas» → «playas», «playa»; «flores» → «flores», «flore», «flor».
    static func formas(_ t: String) -> [String] {
        var r = [t]
        if t.count > 3 && t.hasSuffix("s") { r.append(String(t.dropLast())) }
        if t.count > 4 && t.hasSuffix("es") { r.append(String(t.dropLast(2))) }
        return r
    }

    /// Alguna palabra es una de las formas o empieza con ella (de 3 letras o más: «recib» encuentra «recibo»).
    static func empiezaCon(_ palabras: [String], _ fs: [String]) -> Bool {
        palabras.contains { w in fs.contains { f in w == f || (f.count >= 3 && w.hasPrefix(f)) } }
    }

    /// Si una pieza tiene esa palabra: en el nombre de sus categorías, en el nombre del archivo, en lo leído o en lo que vio
    /// Vision (con el diccionario o, si alguien escribe en inglés, el identificador tal cual).
    static func tiene(_ t: String, nombres: [String], vista: O.Vista?, archivo: [String]) -> Bool {
        let fs = formas(t)
        if empiezaCon(nombres, fs) || empiezaCon(archivo, fs) { return true }
        guard let v = vista else { return false }
        if let ps = v.palabras, empiezaCon(ps, fs) { return true }
        let ids = fs.flatMap { palabrasVision[$0] ?? [] } + [t]
        return v.etiquetas.contains { $0.confianza >= O.confianzaMinima && O.coincide($0.id, ids) }
    }

    /// Buscar con palabras: las piezas que tienen TODAS las palabras de la búsqueda, vengan de la categoría que vengan, de la
    /// más nueva a la más vieja. `vistas`: el índice de fotos (lo que vio Vision y lo leído), solo en este teléfono.
    static func buscar(_ consulta: String, en e: Estado, vistas: [String: O.Vista]) -> [String] {
        let ts = terminos(consulta)
        guard !ts.isEmpty else { return [] }
        var nombres: [String: [String]] = [:]
        for c in e.categorias { nombres[c.id] = partes(nombreCompleto(c, e)) }
        return e.piezas.values.filter { p in
            let ns = p.en.flatMap { nombres[destino($0, e)] ?? [] }
            let arch = p.clase == .archivo ? partes((p.id as NSString).lastPathComponent) : []
            let v = vistas[p.id]
            return ts.allSatisfy { tiene($0, nombres: ns, vista: v, archivo: arch) }
        }.sorted(by: masNueva).map { $0.id }
    }

    /// «12 encontradas», «1 encontrada», «Nada con esas palabras».
    static func textoEncontradas(_ n: Int) -> String {
        n == 0 ? "Nada con esas palabras" : n == 1 ? "1 encontrada" : "\(n) encontradas"
    }

    // MARK: - T5 · Fotos de ejemplo y lo que Alma trajo

    /// Las fotos de ejemplo de una categoría: sus fotos y capturas (no videos ni archivos: las huellas son de imagen) que no
    /// trajo Alma, de la más nueva a la más vieja.
    static func ejemplos(de c: String, _ e: Estado) -> [String] {
        let traidas = e.traidas[c] ?? []
        return e.piezas.values
            .filter { $0.en.contains(c) && ($0.clase == .foto || $0.clase == .captura) && !traidas.contains($0.id) }
            .sorted(by: masNueva).map { $0.id }
    }

    /// Lo que Alma trajo a una categoría y sigue ahí (para «Quitar todas las que trajo»).
    static func traidas(de c: String, _ e: Estado) -> [String] {
        (e.traidas[c] ?? []).filter { e.piezas[$0]?.en.contains(c) == true }.sorted()
    }
}


// MARK: - Ordenar por categorías que guías con la voz (Hub specs/2026-12-17-ordenar-por-carpetas, T1). Juan, 17-dic-2026: «el
// objetivo no es eliminar fotografías; eso va a ser una consecuencia del orden… el usuario va a ver ahí todas las carpetas y con
// su voz va a poder decir…». Las tarjetas de Ordenar › Fotos (Propuesta · Tuya) y Mi orden, la taxonomía del usuario.

extension CategoriasReglas {
    /// Una subcategoría dentro de su tarjeta: cuántas fotos tiene (con las de sus propias subcategorías).
    struct Hija: Equatable, Identifiable {
        var categoria: Categoria
        var total = 0
        var id: String { categoria.id }
    }

    /// Una tarjeta de Ordenar › Fotos: una categoría de primer nivel con todas sus fotos (las suyas y las de sus
    /// subcategorías, cada una una vez), sus fechas, su chip y sus subcategorías. `arriba`: las que quedan sin repartir.
    struct Tarjeta: Equatable, Identifiable {
        var categoria: Categoria
        var total = 0
        var arriba = 0
        var desde: Date?
        var hasta: Date?
        var tuya = false
        var hijas: [Hija] = []
        var id: String { categoria.id }
    }

    /// Las tarjetas de Fotos, en el orden de las categorías: solo fotos y videos (los archivos viven en Archivos). Una de
    /// fábrica vacía y sin subcategorías no sale; una tuya vacía sí (para poder llenarla).
    static func tarjetas(_ e: Estado) -> [Tarjeta] {
        let vis = visibles(e)
        let ids = Set(vis.map { $0.id })
        var raizDe: [String: String] = [:], cadenaDe: [String: [String]] = [:]
        for c in vis {
            let a = ancestros(c.id, e)
            raizDe[c.id] = a.last ?? c.id
            cadenaDe[c.id] = [c.id] + a
        }
        var t: [String: Tarjeta] = [:]
        for c in vis where c.padre == nil { t[c.id] = Tarjeta(categoria: c, tuya: esTuya(c)) }
        var porHija: [String: Int] = [:]
        for p in e.piezas.values where p.clase != .archivo {
            var raices = Set<String>(), hijasDe = Set<String>()
            for c in p.en where ids.contains(c) {
                guard let r = raizDe[c] else { continue }
                raices.insert(r)
                if c != r {
                    // la hija de primer nivel bajo la raíz (la cuenta incluye a sus propias subcategorías)
                    let cadena = cadenaDe[c] ?? [c]
                    if let i = cadena.firstIndex(of: r), i > 0 { hijasDe.insert(cadena[i - 1]) }
                }
            }
            for h in hijasDe { porHija[h, default: 0] += 1 }
            for r in raices {
                guard var x = t[r] else { continue }
                x.total += 1
                if p.en.contains(r) { x.arriba += 1 }
                if let d = p.fecha {
                    if x.desde == nil || d < x.desde! { x.desde = d }
                    if x.hasta == nil || d > x.hasta! { x.hasta = d }
                }
                t[r] = x
            }
        }
        return vis.filter { $0.padre == nil }.compactMap { c -> Tarjeta? in
            guard var x = t[c.id] else { return nil }
            x.hijas = hijas(c.id, e).map { Hija(categoria: $0, total: porHija[$0.id] ?? 0) }
            if x.total == 0 && x.hijas.isEmpty && !x.tuya { return nil }
            return x
        }
    }

    /// «1 240 fotos · mar 2019 – dic 2026» (sin fotos: «Vacía»).
    static func textoTarjeta(_ t: Tarjeta) -> String {
        guard t.total > 0 else { return t.hijas.isEmpty ? "Vacía" : "Vacía · \(t.hijas.count) subcategorías" }
        var s = t.total == 1 ? "1 foto" : "\(miles(t.total)) fotos"
        if let a = t.desde, let b = t.hasta {
            let x = mesTexto(a), y = mesTexto(b)
            s += " · " + (x == y ? x : x + " – " + y)
        }
        return s
    }

    /// Lo que dice la tarjeta de una dividida con fotos arriba: «320 sin repartir» (en N) o «12 sin fecha» (por años).
    static func textoArriba(_ t: Tarjeta) -> String? {
        guard !t.hijas.isEmpty, t.arriba > 0 else { return nil }
        return miles(t.arriba) + (t.categoria.reparto == .anios ? " sin fecha" : " sin repartir")
    }

    /// «1 240»: miles con espacio duro (como ActividadReglas.miles; aquí sin depender de ella para la prueba).
    static func miles(_ n: Int) -> String {
        let s = String(abs(n))
        var r = ""
        for (i, c) in s.enumerated() {
            if i > 0 && (s.count - i) % 3 == 0 { r.append("\u{00A0}") }
            r.append(c)
        }
        return (n < 0 ? "-" : "") + r
    }

    /// El chip de la tarjeta (glosario: Propuesta · Tuya).
    static func chip(_ t: Tarjeta) -> String { t.tuya ? "Tuya" : "Propuesta" }

    // MARK: Mi orden (glosario): la taxonomía del usuario, solo nombres y reglas

    /// Una categoría de Mi orden: su nombre, cómo se dividió, si la propuso Alma y nadie la tocó, y sus subcategorías.
    /// Nada de ids de fotos, caras ni fechas de fotos: es lo único que algún día podrá salir del teléfono (T3 del spec).
    struct Nodo: Codable, Equatable {
        var nombre: String
        /// "anios" o "nombres" (Dividir); nil: no se dividió.
        var regla: String?
        var propuesta: Bool
        var sub: [Nodo] = []
    }

    /// LA lectura de Mi orden (una sola función): la usarán Archivos, Correos y Conversaciones (T3 y T4 del spec).
    static func miOrden(_ e: Estado) -> [Nodo] {
        let vis = visibles(e)
        func nodo(_ c: Categoria, _ nivel: Int) -> Nodo {
            let hs = nivel < 4 ? hijas(c.id, e) : []
            return Nodo(nombre: c.nombre, regla: c.reparto?.rawValue, propuesta: !esTuya(c), sub: hs.map { nodo($0, nivel + 1) })
        }
        return vis.filter { $0.padre == nil }.map { nodo($0, 0) }
    }
}
