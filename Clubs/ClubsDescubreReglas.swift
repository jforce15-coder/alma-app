import Foundation

/// DESCUBRE (Clubs): los clubes abiertos, como una revista. Juan eligió «C · Revista» para las categorías en la prueba «Clubs,
/// la red» (30-dic-2026; registro Alma App › Clubs). La revista abre con la portada (un club destacado, que cambia cada 3 h y
/// pasa por todos antes de repetir) y sigue con una sección por categoría: arriba su club más vivo, a lo ancho, y debajo los
/// demás en dos columnas. Arriba van las categorías para filtrar y la búsqueda. Un Grupo privado nunca sale aquí.
/// Lógica pura: la prueba es Pruebas/ClubsDescubre/main.swift («Probar Clubs» en testflight.yml).
enum ClubsDescubreReglas {
    /// Cada cuánto cambia la portada (como la Nota destacada de la Lectura).
    static let portadaCadaHoras: Double = 3

    /// Una sección de la revista: su categoría, el club que va a lo ancho y los demás.
    struct Seccion: Equatable, Identifiable {
        let categoria: ClubsCategoria
        let principal: ClubsClub
        let resto: [ClubsClub]
        var id: String { categoria.rawValue }
        var cuantos: Int { 1 + resto.count }
    }

    /// Qué tan vivo está un club: primero las notas de la semana; a igual, más personas; a igual, por nombre.
    static func masVivo(_ a: ClubsClub, _ b: ClubsClub) -> Bool {
        if a.notasSemana != b.notasSemana { return a.notasSemana > b.notasSemana }
        if a.personas != b.personas { return a.personas > b.personas }
        return a.nombre.localizedStandardCompare(b.nombre) == .orderedAscending
    }

    /// El texto sin mayúsculas ni acentos, para buscar («musica» encuentra «Música»).
    static func plano(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// ¿El club sale con esta búsqueda? Cada palabra tiene que estar en su nombre, su lema, su lugar o su categoría.
    static func coincide(_ c: ClubsClub, busqueda: String) -> Bool {
        let palabras = plano(busqueda).split(whereSeparator: { $0 == " " }).map(String.init)
        if palabras.isEmpty { return true }
        let donde = plano([c.nombre, c.lema, c.lugar ?? "", c.categoria.nombre].joined(separator: " "))
        return palabras.allSatisfy { donde.contains($0) }
    }

    /// Los clubes que se ven con el filtro de categoría (nil = todas) y la búsqueda.
    static func filtrar(_ clubs: [ClubsClub], categoria: ClubsCategoria?, busqueda: String) -> [ClubsClub] {
        clubs.filter { (categoria == nil || $0.categoria == categoria) && coincide($0, busqueda: busqueda) }
    }

    /// Las secciones de la revista en el orden de las categorías, sin las vacías; en cada una, el más vivo a lo ancho.
    static func secciones(_ clubs: [ClubsClub], categoria: ClubsCategoria? = nil, busqueda: String = "") -> [Seccion] {
        let vistos = filtrar(clubs, categoria: categoria, busqueda: busqueda)
        return ClubsCategoria.allCases.compactMap { cat in
            let deEsta = vistos.filter { $0.categoria == cat }.sorted(by: masVivo)
            guard let primero = deEsta.first else { return nil }
            return Seccion(categoria: cat, principal: primero, resto: Array(deEsta.dropFirst()))
        }
    }

    /// Las categorías que tienen clubes (los botones de arriba), en orden y con cuántos tiene cada una.
    static func categorias(_ clubs: [ClubsClub]) -> [(categoria: ClubsCategoria, cuantos: Int)] {
        ClubsCategoria.allCases.compactMap { cat in
            let n = clubs.filter { $0.categoria == cat }.count
            return n > 0 ? (cat, n) : nil
        }
    }

    /// La portada: uno de los clubes, que cambia cada 3 h y pasa por todos (en orden de id) antes de repetir.
    /// Solo sale sin búsqueda ni filtro: con ellos, la revista muestra lo que se busca.
    static func portada(_ clubs: [ClubsClub], ahora: Date) -> ClubsClub? {
        guard !clubs.isEmpty else { return nil }
        let orden = clubs.sorted { $0.id < $1.id }
        let turno = Int(floor(ahora.timeIntervalSince1970 / (portadaCadaHoras * 3600)))
        let i = ((turno % orden.count) + orden.count) % orden.count
        return orden[i]
    }

    /// «1 persona» / «42 personas».
    static func personas(_ n: Int) -> String { n == 1 ? "1 persona" : "\(n) personas" }

    /// La línea chica de un club: personas, lugar y cuántas notas esta semana.
    static func linea(_ c: ClubsClub) -> String {
        var partes = [personas(c.personas)]
        if let l = c.lugar, !l.isEmpty { partes.append(l) }
        if c.notasSemana > 0 { partes.append(c.notasSemana == 1 ? "1 nota esta semana" : "\(c.notasSemana) notas esta semana") }
        return partes.joined(separator: " · ")
    }

    /// Lo que dice la revista cuando no hay nada que mostrar.
    static func vacio(busqueda: String) -> String {
        plano(busqueda).isEmpty ? "Todavía no hay clubes abiertos." : "Ningún club con «\(busqueda.trimmingCharacters(in: .whitespaces))»."
    }

    /// Lo que dice la ficha cuando pedir entrar no se pudo.
    static func aviso(_ f: ClubsFallo) -> String {
        switch f {
        case .soloConServidor: return "Entrar a un club llega cuando Clubs tenga su servidor. Por ahora son clubes de ejemplo."
        case .noExiste: return "Ese club ya no está en Descubre."
        case .noTeToca: return f.texto
        }
    }

    /// Lo que se lee para VoiceOver en un club.
    static func etiqueta(_ c: ClubsClub) -> String {
        "\(c.nombre). \(c.categoria.nombre). \(c.lema) \(linea(c))." + (c.esEjemplo ? " Ejemplo." : "")
    }
}
