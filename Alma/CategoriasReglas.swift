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
        /// Si Alma la armó al dividir sola (Reparto.alma): de qué fecha a qué fecha son sus fotos. Las fotos nuevas caen en la
        /// subcategoría de su fecha (porAnio). nil en las demás y en lo guardado antes.
        var desde: Date? = nil
        var hasta: Date? = nil
        /// El usuario dijo «no la dividas por años»: la división por años de fábrica (porDefecto) ya no vuelve. nil: no lo dijo.
        var sinAnios: Bool? = nil
    }

    /// Cómo se dividió una categoría (glosario: Dividir): por años (la de fábrica: Juan, 18-dic-2026, «primero dividir por
    /// categorías y después por fecha, a menos que el usuario lo pida de manera distinta»), por meses, en N con los nombres
    /// del usuario o en N que Alma eligió (Juan, 18-dic-2026: «divide esta categoría en 3» sin nombres: Alma analiza lo que hay
    /// dentro y divide con su mejor criterio, y pone los nombres).
    enum Reparto: String, Codable { case anios, nombres, alma, meses }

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
    /// «Sin fecha» siempre al final.
    static func hijas(_ id: String, _ e: Estado) -> [Categoria] {
        let hs = visibles(e).filter { $0.padre == id }
        let sf = idSinFecha(id)
        let rep = e.categorias.first(where: { $0.id == id })?.reparto
        let conFecha = hs.filter { $0.id != sf }
        let orden = rep == .anios || rep == .meses ? conFecha.sorted { $0.id > $1.id } : conFecha
        return orden + hs.filter { $0.id == sf }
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

    /// El id de la subcategoría de un mes («fab-personas·2024-03»).
    static func idMes(_ padre: String, _ d: Date) -> String {
        let c = O.calendario.dateComponents([.year, .month], from: d)
        return padre + "·" + String(format: "%04d-%02d", c.year ?? 0, c.month ?? 1)
    }

    /// El id de «Sin fecha» dentro de una categoría dividida por tiempo (Juan, 18-dic-2026: las fotos sin fecha quedan
    /// dentro de su categoría, en un grupo «Sin fecha», y no salen de ahí).
    static func idSinFecha(_ padre: String) -> String { padre + "·sin-fecha" }

    /// Si la categoría se dividió por años, la subcategoría del año de esa fecha (siguiendo los desvíos); si no, la misma.
    /// Sin fecha se queda arriba.
    /// Por meses, la de su mes; si Alma la dividió sola, la de su tramo de fechas (o el más cercano). Sin fecha, a «Sin
    /// fecha» (salvo en una dividida con los nombres del usuario: ahí se quedan arriba hasta moverlas).
    static func porAnio(_ c: String, _ fecha: Date?, _ e: Estado) -> String {
        guard let cat = e.categorias.first(where: { $0.id == c }), let rep = cat.reparto, rep != .nombres else { return c }
        guard let d = fecha else { return destino(idSinFecha(c), e) }
        switch rep {
        case .anios:
            return destino(idAnio(c, O.calendario.component(.year, from: d)), e)
        case .meses:
            return destino(idMes(c, d), e)
        default:
            var mejor: (id: String, lejos: TimeInterval)?
            for h in e.categorias where h.padre == c && e.desvios[h.id] == nil {
                guard let a = h.desde, let b = h.hasta else { continue }
                let lejos = d < a ? a.timeIntervalSince(d) : (d > b ? d.timeIntervalSince(b) : 0)
                if mejor == nil || lejos < mejor!.lejos { mejor = (h.id, lejos) }
            }
            return mejor.map { destino($0.id, e) } ?? c
        }
    }

    /// Si `id` es la subcategoría de un año que todavía no existe (llegó una foto de 2027), la crea dentro de su categoría.
    /// Lo mismo con un mes («Mar 2024») o con «Sin fecha». Si la de arriba es Propuesta, la nueva también.
    static func asegurarAnio(_ id: String, _ e: inout Estado) {
        guard !e.categorias.contains(where: { $0.id == id }), let corte = id.lastIndex(of: "·") else { return }
        let padre = String(id[..<corte]), cola = String(id[id.index(after: corte)...])
        guard let arriba = e.categorias.first(where: { $0.id == padre }), let rep = arriba.reparto, rep != .nombres else { return }
        let nombre: String
        if cola == "sin-fecha" {
            nombre = "Sin fecha"
        } else if rep == .anios, cola.count == 4, Int(cola) != nil {
            nombre = cola
        } else if rep == .meses, cola.count == 7, let a = Int(cola.prefix(4)), let m = Int(cola.suffix(2)), (1 ... 12).contains(m) {
            nombre = primeraMayuscula(mesesCortos[m - 1] + " " + String(a))
        } else {
            return
        }
        let tuya = esTuya(arriba)
        e.categorias.append(Categoria(id: id, nombre: nombre, deFabrica: !tuya, padre: padre, tocada: tuya ? true : nil))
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
    /// `ademas`: otras categorías que Alma le suma a una foto sin sacarla de la suya (CategoriasPropuestasReglas: Viajes, Fotos
    /// artísticas, Personas); `propuestas`: las que pueden nacer con eso.
    static func meter(_ fotos: [O.Foto], en e: Estado, todas: Bool, ademas: [String: Set<String>] = [:],
                      propuestas: [Categoria] = []) -> Estado {
        var r = e
        asegurarFabrica(&r)
        asegurarPropuestas(propuestas, usadas: ademas.values.reduce(into: Set<String>()) { $0.formUnion($1) }, &r)
        let hay = Set(r.categorias.map { $0.id })
        var vistas = Set<String>()
        vistas.reserveCapacity(fotos.count)
        for f in fotos {
            vistas.insert(f.id)
            let cat = categoriaDe(f, en: r)
            asegurarAnio(cat, &r)
            var suyas: Set<String> = [cat]
            for x in ademas[f.id] ?? [] where hay.contains(x) {
                let va = porAnio(destino(x, r), f.fecha, r)
                asegurarAnio(va, &r)
                suyas.insert(va)
            }
            if var p = r.piezas[f.id] {
                p.fecha = f.fecha
                p.clase = clase(f)
                if p.quien == .alma { p.en = suyas }
                r.piezas[f.id] = p
            } else {
                r.piezas[f.id] = Pieza(id: f.id, clase: clase(f), fecha: f.fecha, quien: .alma, en: suyas)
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

    /// Una categoría propuesta nace la primera vez que hay fotos para ella, antes de Otros. Si el usuario ya tiene una con ese
    /// nombre en el primer nivel, no nace: manda la suya.
    static func asegurarPropuestas(_ ps: [Categoria], usadas: Set<String>, _ e: inout Estado) {
        for c in ps where usadas.contains(c.id) && !e.categorias.contains(where: { $0.id == c.id }) {
            let clave = O.sinAcentos(c.nombre).lowercased()
            if visibles(e).contains(where: { $0.padre == nil && O.sinAcentos($0.nombre).lowercased() == clave }) { continue }
            let otros = deFabrica(O.TipoFoto.otros).id
            e.categorias.insert(c, at: e.categorias.firstIndex { $0.id == otros } ?? e.categorias.count)
        }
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

    /// Una carpeta de álbumes en Fotos que es una categoría: su id (no cambia al renombrar) y su nombre de ahora.
    struct CarpetaFotos: Equatable, Sendable {
        var id: String
        var nombre: String
    }

    /// Un álbum de «Alma · Categorías»: la categoría (id y nombre completo) con sus fotos (los archivos no van a Fotos).
    /// En Fotos va anidado como en la app (Juan, 18-dic-2026: «no estamos creando nuevas carpetas ni nuevos álbumes»):
    /// «Alma · Categorías» › `ruta` (carpetas, una por categoría de arriba) › álbum `hoja`. Una categoría con subcategorías
    /// es carpeta; si además tiene fotos propias, dentro de su carpeta va un álbum con su mismo nombre.
    struct AlbumCategoria: Equatable, Sendable {
        var id: String
        var nombre: String
        var ids: [String]
        var hoja: String = ""
        var ruta: [CarpetaFotos] = []
    }

    /// Las carpetas (categorías de arriba) donde va el álbum de `c`, de la de más arriba a la de más abajo; si `c` tiene
    /// subcategorías, también la suya.
    static func rutaFotos(_ c: Categoria, _ e: Estado) -> [CarpetaFotos] {
        var r = ancestros(c.id, e).reversed().compactMap { id in e.categorias.first { $0.id == id }.map { CarpetaFotos(id: $0.id, nombre: $0.nombre) } }
        if !hijas(c.id, e).isEmpty { r.append(CarpetaFotos(id: c.id, nombre: c.nombre)) }
        return r
    }

    /// Los álbumes que hay que armar: cada categoría con al menos una foto, en su orden, y sus fotos de la más nueva a la más
    /// vieja. Agregar a un álbum no copia ni mueve la foto.
    static func albumes(_ e: Estado) -> [AlbumCategoria] {
        var m: [String: [Pieza]] = [:]
        for p in e.piezas.values where p.clase != .archivo { for c in p.en { m[c, default: []].append(p) } }
        return e.categorias.compactMap { c -> AlbumCategoria? in
            guard let ps = m[c.id], !ps.isEmpty else { return nil }
            return AlbumCategoria(id: c.id, nombre: nombreCompleto(c, e), ids: ps.sorted(by: masNueva).map { $0.id },
                                  hoja: c.nombre, ruta: rutaFotos(c, e))
        }
    }

    /// Dónde va en Fotos el álbum de cada categoría (su nombre y sus carpetas), y cuáles son carpetas (tienen subcategorías):
    /// para que un cambio a mano (renombrar, mover, dividir) deje cada álbum en su lugar.
    struct LugarFotos: Equatable, Sendable {
        var hoja: String
        var ruta: [CarpetaFotos]
        var esCarpeta: Bool
    }

    static func lugaresFotos(_ e: Estado) -> [String: LugarFotos] {
        var r: [String: LugarFotos] = [:]
        for c in e.categorias { r[c.id] = LugarFotos(hoja: c.nombre, ruta: rutaFotos(c, e), esCarpeta: !hijas(c.id, e).isEmpty) }
        return r
    }

    /// Lo que se le pregunta antes de crear (Juan, 18-dic-2026): cuántos álbumes, cuántas carpetas y cuántas fotos distintas.
    static func cuentaAlbumes(_ e: Estado) -> (albumes: Int, carpetas: Int, fotos: Int) {
        let a = albumes(e)
        var carpetas = Set<String>(), fotos = Set<String>()
        for x in a {
            for t in x.ruta { carpetas.insert(t.id) }
            fotos.formUnion(x.ids)
        }
        return (a.count, carpetas.count, fotos.count)
    }

    /// «Crear 14 álbumes en 6 carpetas con 43 394 fotos».
    static func textoCrear(_ e: Estado) -> String {
        let c = cuentaAlbumes(e)
        let alb = c.albumes == 1 ? "1 álbum" : "\(miles(c.albumes)) álbumes"
        let car = c.carpetas == 0 ? "" : (c.carpetas == 1 ? " en 1 carpeta" : " en \(miles(c.carpetas)) carpetas")
        let fot = c.fotos == 1 ? "1 foto" : "\(miles(c.fotos)) fotos"
        return "Crear \(alb)\(car) con \(fot)"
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
        /// Juan, 18-dic-2026: «divide esta categoría en 3» sin decir cuáles: Alma reparte lo que hay dentro con su mejor
        /// criterio y pone los nombres (repartoSolo). `partes` 0: Alma elige cuántas.
        case dividirSola(categoria: String, partes: Int)
        /// «divide Personas por meses»: cada foto a su mes; las sin fecha a «Sin fecha».
        case dividirPorMeses(categoria: String)
        /// «no la dividas por años»: sus fotos vuelven juntas y la división por años de fábrica ya no vuelve.
        case sinDividir(categoria: String)
        /// Mover una categoría dentro de otra (`dentroDe`) o al primer nivel (nil), con sus fotos y subcategorías.
        case moverA(categoria: String, dentroDe: String?)
        /// Mover varias fotos de una carpeta a otra (Juan, 18-dic-2026: entrar a la carpeta y cambiar): como `mover`, de una
        /// vez y con un solo Deshacer. Las que ya estaban en la otra solo salen de esta.
        case moverVarias(piezas: [String], de: String, a: String)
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
        case pocosMomentos(Int), noCabe, dentroDeSiMisma, yaSinDividir
        var texto: String {
            switch self {
            case .pocosMomentos(let n):
                return n < 2 ? "No tiene fotos de fechas distintas para repartir." : "Sus fotos son de \(n) días distintos: divídela en \(n) como mucho."
            case .noCabe: return "Ahí no puede ir: esa se reparte sola por fecha o ya tiene demasiados niveles."
            case .dentroDeSiMisma: return "Una categoría no puede ir dentro de sí misma."
            case .yaSinDividir: return "Esa categoría no está dividida."
            case .yaDividida: return "Esa categoría ya está dividida. Divide una de sus subcategorías o deshaz la división."
            case .nadaQueDividir: return "No tiene fotos con fecha para repartir."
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
        case .moverVarias(let ids, let de, let a):
            guard visibles(r).contains(where: { $0.id == a }) else { throw Rechazo.noExiste }
            guard de != a else { throw Rechazo.mismaCategoria }
            var n = 0
            for id in Set(ids) {
                guard var p = r.piezas[id], p.en.contains(de) else { continue }
                p.en.remove(de)
                // si la otra se divide por fecha, cada una va a su año o mes (la subcategoría nace si falta)
                let va = porAnio(a, p.fecha, r)
                asegurarAnio(va, &r)
                p.en.insert(va)
                p.quien = .tu
                r.piezas[id] = p
                r.traidas[de]?.remove(id)
                tocadas.append(id)
                n += 1
            }
            if r.traidas[de]?.isEmpty == true { r.traidas[de] = nil }
            guard n > 0 else { throw Rechazo.noExiste }
            aviso = n == 1 ? "La moviste a «\(nombre(a, r))». Dice «Tú lo moviste» y Alma ya no la cambia."
                           : "Moviste \(miles(n)) a «\(nombre(a, r))». Dicen «Tú lo moviste» y Alma ya no las cambia."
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
        case .dividirPorAnios(let id), .dividirPorMeses(let id):
            let anios: Bool
            if case .dividirPorAnios = c { anios = true } else { anios = false }
            try prepararDivision(id, anios ? .anios : .meses, &r, &tocadas)
            let suyas = r.piezas.values.filter { $0.en.contains(id) }
            let fechas = suyas.compactMap { $0.fecha }
            guard !fechas.isEmpty else { throw Rechazo.nadaQueDividir }
            tocar(id, &r)
            dividirTiempo(id, anios ? .anios : .meses, &r, &tocadas)
            let sinFecha = suyas.count - fechas.count
            let nota = sinFecha > 0 ? " Las que no tienen fecha están en «Sin fecha»." : ""
            if anios {
                let nombres = Set(fechas.map { O.calendario.component(.year, from: $0) }).sorted().map(String.init)
                aviso = "Dividiste «\(nombre(id, r))» por años: \(lista(nombres)). Las fotos nuevas caen solas en su año." + nota
            } else {
                let meses = Set(fechas.map { idMes(id, $0) }).count
                aviso = "Dividiste «\(nombre(id, r))» por meses: \(meses == 1 ? "1 mes" : "\(meses) meses"). Las fotos nuevas caen solas en su mes." + nota
            }
        case .sinDividir(let id):
            guard let cat = r.categorias.first(where: { $0.id == id }), visibles(r).contains(where: { $0.id == id }) else { throw Rechazo.noExiste }
            guard let antes = cat.reparto else { throw Rechazo.yaSinDividir }
            guard antes == .anios || antes == .meses else { throw Rechazo.yaDividida }
            try quitarTiempo(id, &r, &tocadas)
            if let i = r.categorias.firstIndex(where: { $0.id == id }) {
                r.categorias[i].sinAnios = true
                r.categorias[i].tocada = true
            }
            aviso = "Listo: «\(nombre(id, r))» ya no se divide por \(antes == .anios ? "años" : "meses"). Sus fotos quedaron juntas."
        case .dividirEn(let id, let ns):
            try prepararDivision(id, .nombres, &r, &tocadas)
            guard let i = r.categorias.firstIndex(where: { $0.id == id }) else { throw Rechazo.noExiste }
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
            // Juan, 18-dic-2026: al terminar, Alma siempre pregunta si quiere cambiar algún nombre.
            aviso = asiQuedo(limpios)
        case .dividirSola(let id, let pedidas):
            if pedidas == 1 || pedidas < 0 { throw Rechazo.pocasPartes }
            if pedidas > maxPartes { throw Rechazo.muchasPartes }
            try prepararDivision(id, .alma, &r, &tocadas)
            guard let i = r.categorias.firstIndex(where: { $0.id == id }) else { throw Rechazo.noExiste }
            var fechas: [String: Date] = [:]
            for (pid, p) in r.piezas where p.en.contains(id) { if let f = p.fecha { fechas[pid] = f } }
            let dias = Set(fechas.values.map { O.calendario.startOfDay(for: $0) }).count
            let n = pedidas == 0 ? min(3, dias) : pedidas
            guard dias >= 2, let tramos = repartoSolo(fechas, partes: n) else { throw Rechazo.pocosMomentos(dias) }
            r.categorias[i].reparto = .alma
            r.categorias[i].tocada = true
            var nombres: [String] = []
            for (k, t) in tramos.enumerated() {
                let hid = nuevoId + "-" + String(k + 1)
                let limpio = try nombreValido(t.nombre, r, padre: id)
                // la armó Alma: sale como Propuesta hasta que el usuario la toque
                r.categorias.append(Categoria(id: hid, nombre: limpio, deFabrica: true, padre: id, desde: t.desde, hasta: t.hasta))
                nombres.append(limpio)
                for pid in t.ids {
                    guard var p = r.piezas[pid] else { continue }
                    p.en.remove(id)
                    p.en.insert(hid)
                    r.piezas[pid] = p
                    tocadas.append(pid)
                }
            }
            // las que no tienen fecha: a «Sin fecha», dentro de la misma categoría
            for (pid, var p) in r.piezas where p.en.contains(id) && p.fecha == nil {
                let va = idSinFecha(id)
                asegurarAnio(va, &r)
                p.en.remove(id)
                p.en.insert(va)
                r.piezas[pid] = p
                tocadas.append(pid)
            }
            aviso = asiQuedo(nombres)
        case .moverA(let id, let dentro):
            guard let i = r.categorias.firstIndex(where: { $0.id == id }), visibles(r).contains(where: { $0.id == id }) else { throw Rechazo.noExiste }
            if let d = dentro, !visibles(r).contains(where: { $0.id == d }) { throw Rechazo.noExiste }
            if dentro == id || dentro.map({ ancestros($0, r).contains(id) }) == true { throw Rechazo.dentroDeSiMisma }
            let antes = r.categorias[i].padre
            if antes == dentro { throw Rechazo.mismaCategoria }
            // Las de años o meses las maneja la fecha de cada foto; y como mucho 5 niveles.
            func porTiempo(_ x: String?) -> Bool {
                guard let x, let rep = r.categorias.first(where: { $0.id == x })?.reparto else { return false }
                return rep == .anios || rep == .meses
            }
            if porTiempo(antes) || porTiempo(dentro) { throw Rechazo.noCabe }
            if (dentro.map { ancestros($0, r).count + 1 } ?? 0) + altura(id, r) > 4 { throw Rechazo.noCabe }
            let clave = O.sinAcentos(r.categorias[i].nombre).lowercased()
            if visibles(r).contains(where: { $0.id != id && $0.padre == dentro && O.sinAcentos($0.nombre).lowercased() == clave }) {
                throw Rechazo.nombreRepetido
            }
            r.categorias[i].padre = dentro
            r.categorias[i].tocada = true
            if let d = dentro { tocar(d, &r) }
            // Si la de antes se quedó sin subcategorías, se puede volver a dividir.
            if let a = antes, hijas(a, r).isEmpty, let j = r.categorias.firstIndex(where: { $0.id == a }) { r.categorias[j].reparto = nil }
            aviso = dentro.map { "Moviste «\(nombre(id, r))» a «\(nombre($0, r))». Su álbum en Fotos también." }
                ?? "«\(nombre(id, r))» quedó en el primer nivel. Su álbum en Fotos también."
        }
        tocadas = Array(Set(tocadas))
        var antes: [String: Pieza] = [:]
        var creadas: [String] = []
        for id in tocadas { if let p = e.piezas[id] { antes[id] = p } else { creadas.append(id) } }
        let paso = Paso(categorias: e.categorias, desvios: e.desvios, piezas: antes, aviso: aviso,
                        traidas: e.traidas, noVan: e.noVan, nuevas: creadas)
        return Resultado(estado: r, fotos: acciones(de: e, a: r, tocadas: tocadas), paso: paso, aviso: aviso)
    }

    // MARK: Categoría › año por defecto, y la división que pida el usuario (Juan, 18-dic-2026)

    /// LA regla del orden de fábrica (Juan, 18-dic-2026: «primero dividir por categorías y después dividir por fecha, a menos
    /// que el usuario lo pida de manera distinta»): cada categoría que propone Alma, con fotos con fecha, se divide por años
    /// por dentro (las sin fecha, a «Sin fecha»). No toca las del usuario, las ya divididas ni las que el usuario pidió no
    /// dividir. No es un cambio del usuario: no entra al historial. La llama CategoriasGuardadas.meter después de meter.
    static func porDefecto(_ e: Estado) -> Estado {
        var r = e
        var tocadas: [String] = []
        for c in visibles(e) where c.padre == nil && c.deFabrica && c.reparto == nil && c.sinAnios != true && hijas(c.id, e).isEmpty {
            guard e.piezas.values.contains(where: { $0.en.contains(c.id) && $0.clase != .archivo && $0.fecha != nil }) else { continue }
            dividirTiempo(c.id, .anios, &r, &tocadas)
        }
        return r
    }

    /// Reparte por tiempo (años o meses): cada foto a la subcategoría de su fecha (nace si falta) y las sin fecha a «Sin fecha».
    static func dividirTiempo(_ id: String, _ rep: Reparto, _ r: inout Estado, _ tocadas: inout [String]) {
        guard let i = r.categorias.firstIndex(where: { $0.id == id }) else { return }
        r.categorias[i].reparto = rep
        r.categorias[i].sinAnios = nil
        for (pid, var p) in r.piezas where p.en.contains(id) {
            let va = porAnio(id, p.fecha, r)
            guard va != id else { continue }
            asegurarAnio(va, &r)
            p.en.remove(id)
            p.en.insert(va)
            r.piezas[pid] = p
            tocadas.append(pid)
        }
    }

    /// Quita la división por tiempo (años o meses): sus fotos vuelven a la categoría y esas subcategorías salen. Si alguna de
    /// ellas ya se dividió por dentro, no (yaDividida). Las demás subcategorías se quedan.
    static func quitarTiempo(_ id: String, _ r: inout Estado, _ tocadas: inout [String]) throws {
        let prefijo = id + "·"
        let suyas = Set(r.categorias.filter { $0.padre == id && $0.id.hasPrefix(prefijo) }.map { $0.id })
        if r.categorias.contains(where: { $0.padre.map { suyas.contains($0) } == true }) { throw Rechazo.yaDividida }
        for (pid, var p) in r.piezas where !p.en.isDisjoint(with: suyas) {
            p.en.subtract(suyas)
            p.en.insert(id)
            r.piezas[pid] = p
            tocadas.append(pid)
        }
        for s in suyas {
            r.desvios[s] = nil
            if let t = r.traidas.removeValue(forKey: s) { r.traidas[id, default: []].formUnion(t) }
            if let n = r.noVan.removeValue(forKey: s) { r.noVan[id, default: []].formUnion(n) }
        }
        for (k, v) in r.desvios where suyas.contains(v) { r.desvios[k] = id }
        r.categorias.removeAll { suyas.contains($0.id) }
        if let i = r.categorias.firstIndex(where: { $0.id == id }) { r.categorias[i].reparto = nil }
    }

    /// Antes de dividir: si ya se divide por tiempo (como la de fábrica, por años) y el usuario pide otra cosa, esa división se
    /// quita primero (Juan, 18-dic-2026: «a menos que el usuario lo pida de otra forma»). Si ya está dividida de otra forma, o
    /// de la misma, no.
    static func prepararDivision(_ id: String, _ nueva: Reparto, _ r: inout Estado, _ tocadas: inout [String]) throws {
        guard let c = r.categorias.first(where: { $0.id == id }), visibles(r).contains(where: { $0.id == id }) else { throw Rechazo.noExiste }
        if let rep = c.reparto, rep == .anios || rep == .meses, rep != nueva { try quitarTiempo(id, &r, &tocadas) }
        if r.categorias.first(where: { $0.id == id })?.reparto != nil || !hijas(id, r).isEmpty { throw Rechazo.yaDividida }
    }

    /// Lo que Alma dice al terminar de dividir en N (Juan, 18-dic-2026): «Así quedó: A, B y C. ¿Quieres cambiar algún nombre?».
    static func asiQuedo(_ ns: [String]) -> String { "Así quedó: \(lista(ns)). ¿Quieres cambiar algún nombre?" }

    /// Cuántos niveles tiene debajo una categoría (0: ninguna subcategoría; como mucho 4).
    static func altura(_ id: String, _ e: Estado, _ nivel: Int = 0) -> Int {
        guard nivel < 4 else { return 0 }
        return e.categorias.filter { $0.padre == id && e.desvios[$0.id] == nil }.map { 1 + altura($0.id, e, nivel + 1) }.max() ?? 0
    }

    /// Una parte de «Alma divide sola»: su nombre, sus fotos y de qué fecha a qué fecha.
    struct Tramo: Equatable {
        var nombre: String
        var ids: [String]
        var desde: Date
        var hasta: Date
    }

    /// LA regla de «divide en N» sin nombres (Juan, 18-dic-2026: «Alma analiza lo que está dentro y hace la división con su
    /// mejor criterio»). Hoy mira las fechas (lo que el teléfono ya guarda de cada foto; los lugares, las personas y el tipo
    /// entran con T2 del spec): corta donde están los saltos más largos entre días (los momentos: un viaje, un año); si no hay
    /// saltos claros, reparte parejo. Nunca corta un día por la mitad. Nombres: el año si cada parte es un año distinto; si
    /// no, los meses («Mar – jun 2024»); si dos se llamarían igual, los días. nil: no hay días suficientes.
    static func repartoSolo(_ fechas: [String: Date], partes n: Int) -> [Tramo]? {
        let cal = O.calendario
        guard n >= 2 else { return nil }
        let orden = fechas.sorted { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }
        var dias: [(dia: Date, ids: [String], primera: Date, ultima: Date)] = []
        for (id, f) in orden {
            let d = cal.startOfDay(for: f)
            if let u = dias.last, u.dia == d {
                dias[dias.count - 1].ids.append(id)
                dias[dias.count - 1].ultima = f
            } else {
                dias.append((dia: d, ids: [id], primera: f, ultima: f))
            }
        }
        guard dias.count >= n else { return nil }
        // los saltos entre días seguidos: el índice del día que empezaría una parte nueva y cuánto tiempo pasó
        let saltos: [(i: Int, s: TimeInterval)] = (1 ..< dias.count).map { (i: $0, s: dias[$0].dia.timeIntervalSince(dias[$0 - 1].dia)) }
        let ordenados = saltos.sorted { $0.s != $1.s ? $0.s > $1.s : $0.i < $1.i }
        let largos = ordenados.prefix(n - 1)
        // un salto claro: el más corto de los elegidos es más del doble que el siguiente (o no queda ninguno)
        let siguiente = ordenados.dropFirst(n - 1).first?.s ?? 0
        var cortes: [Int] = []
        if let menor = largos.map({ $0.s }).min(), menor > 2 * siguiente {
            cortes = largos.map { $0.i }.sorted()
        } else {
            // sin saltos claros: partes parejas por cantidad de fotos, cortando entre días
            var acumulado: [Int] = [], suma = 0
            for d in dias { suma += d.ids.count; acumulado.append(suma) }
            for k in 1 ..< n {
                let meta = Double(suma) * Double(k) / Double(n)
                var mejor = 1, dist = Double.infinity
                for i in 1 ..< dias.count {
                    let x = abs(Double(acumulado[i - 1]) - meta)
                    if x < dist { dist = x; mejor = i }
                }
                let minimo = (cortes.last ?? 0) + 1, maximo = dias.count - (n - k)
                cortes.append(min(max(mejor, minimo), maximo))
            }
        }
        var tramos: [Tramo] = []
        let bordes = [0] + cortes + [dias.count]
        for k in 0 ..< bordes.count - 1 {
            let ds = dias[bordes[k] ..< bordes[k + 1]]
            tramos.append(Tramo(nombre: "", ids: ds.flatMap { $0.ids }, desde: ds.first!.primera, hasta: ds.last!.ultima))
        }
        func anio(_ d: Date) -> Int { cal.component(.year, from: d) }
        let porAnios = tramos.allSatisfy { anio($0.desde) == anio($0.hasta) } && Set(tramos.map { anio($0.desde) }).count == tramos.count
        if porAnios {
            for k in tramos.indices { tramos[k].nombre = String(anio(tramos[k].desde)) }
        } else {
            for k in tramos.indices { tramos[k].nombre = nombreTramo(tramos[k].desde, tramos[k].hasta, dias: false) }
            if Set(tramos.map { $0.nombre }).count < tramos.count {
                for k in tramos.indices { tramos[k].nombre = nombreTramo(tramos[k].desde, tramos[k].hasta, dias: true) }
            }
        }
        return tramos
    }

    /// «Mar 2024», «Mar – jun 2024», «Nov 2023 – feb 2024», «2019 – 2021»; con `dias`: «3 – 10 mar 2024».
    static func nombreTramo(_ a: Date, _ b: Date, dias: Bool) -> String {
        let cal = O.calendario
        let ya = cal.component(.year, from: a), yb = cal.component(.year, from: b)
        let ma = cal.component(.month, from: a), mb = cal.component(.month, from: b)
        let da = cal.component(.day, from: a), db = cal.component(.day, from: b)
        let mesA = mesesCortos[ma - 1], mesB = mesesCortos[mb - 1]
        if dias {
            if ya == yb && ma == mb { return da == db ? "\(da) \(mesA) \(ya)" : "\(da) – \(db) \(mesA) \(ya)" }
            if ya == yb { return "\(da) \(mesA) – \(db) \(mesB) \(ya)" }
            return "\(da) \(mesA) \(ya) – \(db) \(mesB) \(yb)"
        }
        if ya == yb && ma == mb { return primeraMayuscula("\(mesA) \(ya)") }
        if ya == yb { return primeraMayuscula("\(mesA) – \(mesB) \(ya)") }
        if ma == 1 && mb == 12 { return "\(ya) – \(yb)" }
        return primeraMayuscula("\(mesA) \(ya) – \(mesB) \(yb)")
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
    static func textoTarjeta(_ t: Tarjeta) -> String { textoFotos(t.total, t.desde, t.hasta, subcategorias: t.hijas.count) }

    /// «1 240 fotos · mar 2019 – dic 2026»; sin fotos, «Vacía» (o «Vacía · 3 subcategorías»).
    static func textoFotos(_ total: Int, _ desde: Date?, _ hasta: Date?, subcategorias: Int) -> String {
        guard total > 0 else { return subcategorias == 0 ? "Vacía" : "Vacía · \(subcategorias) subcategorías" }
        var s = total == 1 ? "1 foto" : "\(miles(total)) fotos"
        if let a = desde, let b = hasta {
            let x = mesTexto(a), y = mesTexto(b)
            s += " · " + (x == y ? x : x + " – " + y)
        }
        return s
    }

    /// Lo que dice la tarjeta de una dividida con fotos arriba: «320 sin repartir» (las sin fecha viven en «Sin fecha»).
    static func textoArriba(_ t: Tarjeta) -> String? {
        guard !t.hijas.isEmpty, t.arriba > 0 else { return nil }
        return miles(t.arriba) + " sin repartir"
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
        /// "anios", "meses", "nombres" o "alma" (Dividir); nil: no se dividió.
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

    // MARK: Recorrer tus categorías (Juan, 18-dic-2026): el árbol de carpetas, sin fotos

    /// Una fila del árbol: la categoría, en qué nivel está, cuántas fotos tiene (con las de sus subcategorías, cada una una
    /// vez) y de qué fecha a qué fecha. Nunca las fotos: solo nombres, cuántas y cuándo.
    struct Rama: Equatable, Identifiable {
        var categoria: Categoria
        var nivel: Int
        var total = 0
        var desde: Date?
        var hasta: Date?
        var subcategorias = 0
        var tuya = false
        var id: String { categoria.id }
    }

    /// Las filas del árbol, de arriba abajo (cada categoría y debajo sus subcategorías). Como las tarjetas: solo fotos y
    /// videos, y una de fábrica vacía sin subcategorías no sale.
    static func arbol(_ e: Estado) -> [Rama] {
        let vis = visibles(e)
        let ids = Set(vis.map { $0.id })
        var cadenaDe: [String: [String]] = [:]
        for c in vis { cadenaDe[c.id] = [c.id] + ancestros(c.id, e) }
        var total: [String: Int] = [:], desde: [String: Date] = [:], hasta: [String: Date] = [:]
        for p in e.piezas.values where p.clase != .archivo {
            var toca = Set<String>()
            for c in p.en where ids.contains(c) { toca.formUnion(cadenaDe[c] ?? [c]) }
            for c in toca {
                total[c, default: 0] += 1
                if let d = p.fecha {
                    if desde[c] == nil || d < desde[c]! { desde[c] = d }
                    if hasta[c] == nil || d > hasta[c]! { hasta[c] = d }
                }
            }
        }
        var r: [Rama] = []
        func baja(_ c: Categoria, _ nivel: Int) {
            let hs = nivel < 4 ? hijas(c.id, e) : []
            let n = total[c.id] ?? 0
            if nivel == 0 && n == 0 && hs.isEmpty && !esTuya(c) { return }
            r.append(Rama(categoria: c, nivel: nivel, total: n, desde: desde[c.id], hasta: hasta[c.id], subcategorias: hs.count, tuya: esTuya(c)))
            for h in hs { baja(h, nivel + 1) }
        }
        for c in vis where c.padre == nil { baja(c, 0) }
        return r
    }

    static func textoRama(_ x: Rama) -> String { textoFotos(x.total, x.desde, x.hasta, subcategorias: x.subcategorias) }

    /// A dónde se puede mover una categoría: dentro de otra que no sea ella, una de las suyas ni su categoría de ahora, y que
    /// no se reparta por fecha (el primer nivel lo ofrece la pantalla aparte).
    static func destinosMover(_ id: String, _ e: Estado) -> [Categoria] {
        let padre = e.categorias.first { $0.id == id }?.padre
        return visibles(e).filter { $0.id != id && $0.id != padre && $0.reparto != .anios && $0.reparto != .meses && !ancestros($0.id, e).contains(id) }
    }
}
