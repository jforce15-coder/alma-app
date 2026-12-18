import Foundation

/// Órdenes de voz de Ordenar (glosario; Hub specs/2026-12-17-ordenar-por-carpetas, T1). Juan, 17-dic-2026: «con su voz va a
/// poder decir: la carpeta de trabajo le quiero llamar Spacio AM, cámbiale el nombre; o Spacio AM lo quiero dividir en 4
/// carpetas…; o las fotos de mi familia las quiero dividir por años». Lo que el usuario dice en Ordenar › Fotos se escucha en
/// el teléfono y se entiende aquí, sin modelo y sin internet: renombrar, dividir por años o por meses, dividir en N (con los
/// nombres que dice el usuario o, sin nombres, Alma elige: Juan, 18-dic-2026), no dividir, mover, juntar y deshacer.
/// Solo devuelve el cambio: lo aplica la única puerta (CategoriasGuardadas.cambiar). Nunca borra nada.
/// Pruebas: Pruebas/OrdenVoz/main.swift.
enum OrdenVozReglas {
    typealias C = CategoriasReglas

    /// Lo que Alma espera de la frase siguiente: los nombres de las partes («¿Cómo se llaman las 4?», cuando dijo un número
    /// y otra cantidad de nombres) o, con `renombrar`, si quiere cambiar algún nombre después de dividir (Juan, 18-dic-2026:
    /// «Así quedó: A, B y C. ¿Quieres cambiar algún nombre?»). `partes` 0: no dijo cuántas.
    struct Pendiente: Equatable {
        var categoria: String
        var partes: Int
        var renombrar = false
    }

    /// Después de un cambio, lo que Alma espera: tras dividir en N, si quiere cambiar algún nombre.
    static func despues(_ c: C.Cambio) -> Pendiente? {
        switch c {
        case .dividirSola(let id, _), .dividirEn(let id, _): return Pendiente(categoria: id, partes: 0, renombrar: true)
        default: return nil
        }
    }

    enum Orden: Equatable {
        case cambio(C.Cambio)
        case deshacer
        /// Alma pregunta y espera la respuesta (la siguiente frase se entiende con `pendiente`).
        case pregunta(String, pendiente: Pendiente)
        /// No se entendió o no se encontró la categoría: lo que Alma dice.
        case nada(String)
    }

    static let ayuda = "Puedes decirme: «a Comida llámala Restaurantes», «divide Paisajes en 3», «divide Paisajes en Playa, Montaña y Ciudad», «divide Personas por meses», «mueve Comida a Paisajes», «junta Comida con Paisajes» o «deshaz»."
    static let asiSeQueda = "Perfecto, así se queda."
    static let cualCambio = "Dime cuál cambio, por ejemplo: «a la segunda llámala Viajes»."
    static let porLugarTodavia = "Por lugar o por persona todavía no: llega cuando Alma guarde dónde y con quién son tus fotos. Puedo dividirla por años, por meses o en partes."

    // MARK: Las palabras

    /// Una palabra dicha: tal cual (para los nombres nuevos) y su clave sin acentos ni mayúsculas (para entender).
    struct Palabra: Equatable {
        var o: String
        var k: String
    }

    static func palabras(_ s: String) -> [Palabra] {
        var r: [Palabra] = []
        let quitar = CharacterSet(charactersIn: ".,;:!?¿¡\"«»()“”")
        let t = s.replacingOccurrences(of: ",", with: ", ").replacingOccurrences(of: ";", with: ", ")
        for crudo in t.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }) {
            let w = String(crudo)
            let coma = w.hasSuffix(",")
            let limpia = w.trimmingCharacters(in: quitar)
            if !limpia.isEmpty { r.append(Palabra(o: limpia, k: C.clave(limpia))) }
            if coma { r.append(Palabra(o: ",", k: ",")) }
        }
        // «por favor», «porfa» y «gracias» no son parte de ningún nombre ni de ninguna orden
        var sin: [Palabra] = []
        for (i, p) in r.enumerated() {
            if p.k == "porfa" || p.k == "gracias" || p.k == "porfavor" { continue }
            if p.k == "por", i + 1 < r.count, r[i + 1].k == "favor" { continue }
            if p.k == "favor", i > 0, r[i - 1].k == "por" { continue }
            sin.append(p)
        }
        return sin
    }

    static let deshacerV: Set<String> = ["deshaz", "deshazlo", "deshacer", "deshace", "deshas", "deshaga", "anula", "anulalo",
                                         "revierte", "revertir"]
    static let dividirV: Set<String> = ["divide", "dividir", "dividela", "dividelo", "dividelas", "dividelos", "divida", "dividas",
                                        "separa", "separar", "separala", "separalo", "separalas", "separalos", "parte", "partela",
                                        "partelo", "partir"]
    static let juntarV: Set<String> = ["junta", "juntar", "juntala", "juntalo", "juntalas", "juntalos", "une", "unir", "unela",
                                       "unelo", "combina", "combinar", "fusiona", "fusionar", "mete", "meter", "metela", "metelo",
                                       "pasa", "pasar", "pasala", "pasalo"]
    /// Renombrar con el nombre nuevo después del verbo: «a Comida llámala Restaurantes», «… le quiero llamar Spacio AM».
    static let llamarV: Set<String> = ["llamala", "llamalo", "llamale", "llamalas", "llamar", "llame", "llamarla", "llamarlo",
                                       "llamarle", "llama", "llamen", "nombrala", "nombralo", "ponle", "ponerle", "bautizala"]
    /// Renombrar con «renombra X a Y» o «cámbiale el nombre a X por Y».
    static let renombrarV: Set<String> = ["renombra", "renombrar", "renombrala", "renombralo", "cambia", "cambiale", "cambiar",
                                          "cambiarle"]
    /// Lo que no nombra una categoría («la carpeta de», «las fotos de mi», «lo quiero»).
    static let relleno: Set<String> = C.vacias.union(["carpeta", "carpetas", "categoria", "categorias", "album", "albumes",
                                                      "subcategoria", "quiero", "quisiera", "le", "les", "se", "ahora", "esta",
                                                      "este", "esa", "ese", "toda", "todas", "todo", "todos", "porfa", "favor",
                                                      "nombre", "alma", "oye", "ok", "bueno", "pues", "que", "me", "gustaria",
                                                      "puedes", "podrias", "llamada", "llamado", "ya", "tambien", ","])
    static let numeros: [String: Int] = ["dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8,
                                         "nueve": 9, "diez": 10, "once": 11, "doce": 12]
    static let partesV: Set<String> = ["carpetas", "partes", "categorias", "subcategorias", "grupos", "pedazos", "secciones", "albumes"]
    static let moverV: Set<String> = ["mueve", "mover", "muevela", "muevelo", "muevelas", "muevelos", "saca", "sacar", "sacala", "sacalo"]
    /// «así está bien», «no», «perfecto»: no cambia ningún nombre.
    static let basta: Set<String> = ["no", "asi", "esta", "estan", "bien", "perfecto", "listo", "dejalo", "dejala", "dejalos", "dejalas",
                                     "quedan", "queda", "ok", "okay", "vale", "nada", "ninguno", "ninguna", "gracias", "todo", "me", "gusta",
                                     "gustan", "excelente", "genial", "bueno", "claro"]
    static let ordinales: [String: Int] = ["primera": 0, "primero": 0, "segunda": 1, "segundo": 1, "tercera": 2, "tercero": 2,
                                           "cuarta": 3, "cuarto": 3, "quinta": 4, "quinto": 4, "sexta": 5, "sexto": 5,
                                           "septima": 6, "septimo": 6, "octava": 7, "octavo": 7, "novena": 8, "noveno": 8,
                                           "decima": 9, "decimo": 9, "ultima": -1, "ultimo": -1]
    static let tiempoV: Set<String> = ["anos", "ano", "anio", "anios", "meses", "mes", "division", "divisiones"]
    static let lugarV: Set<String> = ["lugar", "lugares", "sitio", "sitios", "pais", "paises", "ciudad", "ciudades", "persona",
                                      "personas", "gente", "viaje", "viajes"]

    static func numero(_ k: String) -> Int? { Int(k) ?? numeros[k] }

    // MARK: Entender

    /// Lo que quiere decir una frase. `pendiente`: Alma acaba de preguntar los nombres de las partes.
    static func entender(_ dicho: String, _ e: C.Estado, pendiente: Pendiente? = nil) -> Orden {
        let ps = palabras(dicho)
        let ks = ps.map { $0.k }
        guard !ps.isEmpty else { return .nada(ayuda) }
        if ks.contains(where: { deshacerV.contains($0) }) || dicho.lowercased().contains("como estaba") { return .deshacer }
        // «no dividas Personas por años», «deja Personas sin dividir», «quítale los años a Personas»
        let noDividir = ks.indices.contains { i in
            dividirV.contains(ks[i]) && ((i >= 1 && ["no", "sin"].contains(ks[i - 1])) || (i >= 2 && ks[i - 2] == "no"))
        } || (ks.contains { ["quita", "quitale", "quitar", "quitarle"].contains($0) } && ks.contains { tiempoV.contains($0) })
        if noDividir {
            let fuera: Set<String> = dividirV.union(tiempoV).union(["no", "sin", "por", "quita", "quitale", "quitar", "quitarle", "deja",
                                                                    "dejala", "dejalo", "dejes", "a"])
            let nombra = ps.filter { !fuera.contains($0.k) }
            guard let c = categoria(nombra, e) else { return noEncontre(nombra) }
            return .cambio(.sinDividir(categoria: c.id))
        }
        let verbo = ks.firstIndex { dividirV.contains($0) || juntarV.contains($0) || llamarV.contains($0) || renombrarV.contains($0) || moverV.contains($0) }
        let padre = pendiente?.renombrar == true ? pendiente?.categoria : nil
        // Después de «¿Quieres cambiar algún nombre?»: «no, así está bien» o cuál cambia.
        if let p = pendiente, p.renombrar, verbo == nil {
            if ks.first == "no" || ks.allSatisfy({ basta.contains($0) || relleno.contains($0) }) { return .nada(asiSeQueda) }
            return .pregunta(cualCambio, pendiente: p)
        }
        // La respuesta a «¿Cómo se llaman las 4?»: solo los nombres.
        if let p = pendiente, verbo == nil {
            let ns = nombres(ps, esperadas: p.partes > 0 ? p.partes : nil)
            if ns.count >= 2 { return .cambio(.dividirEn(categoria: p.categoria, nombres: ns)) }
            return .pregunta("Dime los nombres uno tras otro, por ejemplo: «Grow, Epi y Casa».", pendiente: p)
        }
        guard let i = verbo else { return .nada(ayuda) }
        if dividirV.contains(ks[i]) { return dividir(ps, i, e) }
        if let j = ks.firstIndex(where: { llamarV.contains($0) }) { return renombrarLlamando(ps, j, e, en: padre) }
        if renombrarV.contains(ks[i]) {
            if ks.contains("nombre") || ks[i].hasPrefix("renombr") { return renombrar(ps, i, e, en: padre) }
            return .nada(ayuda)
        }
        if moverV.contains(ks[i]) { return mover(ps, i, e) }
        return juntar(ps, i, e)
    }

    /// «mueve Comida a Paisajes», «mueve Comida dentro de Paisajes»; «saca 2024 de Personas» (al primer nivel).
    static func mover(_ ps: [Palabra], _ i: Int, _ e: C.Estado) -> Orden {
        let resto = Array(ps[(i + 1)...])
        let ks = resto.map { $0.k }
        if ps[i].k.hasPrefix("saca") || ks.contains("afuera") || ks.contains("fuera") || (ks.contains("primer") && ks.contains("nivel")) {
            let corte = ks.firstIndex { ["de", "del", "afuera", "fuera", "al", "a"].contains($0) } ?? ks.count
            var nombra = Array(resto[..<corte])
            if C.terminos(nombra.map { $0.o }.joined(separator: " ")).isEmpty { nombra = Array(ps[..<i]) }
            guard let c = categoria(nombra, e) else { return noEncontre(nombra) }
            return .cambio(.moverA(categoria: c.id, dentroDe: nil))
        }
        guard let s = ks.firstIndex(where: { ["a", "al", "en", "dentro", "adentro", "hacia"].contains($0) }) else { return .nada(ayuda) }
        var a = Array(resto[..<s])
        if C.terminos(a.map { $0.o }.joined(separator: " ")).isEmpty { a = Array(ps[..<i]) }
        var b = Array(resto[(s + 1)...])
        while let f = b.first, ["de", "del", "la", "el"].contains(f.k) { b.removeFirst() }
        guard let ca = categoria(a, e) else { return noEncontre(a) }
        guard let cb = categoria(b, e) else { return noEncontre(b) }
        guard ca.id != cb.id else { return .nada("Esas dos son la misma categoría.") }
        return .cambio(.moverA(categoria: ca.id, dentroDe: cb.id))
    }

    /// «a Comida llámala Restaurantes», «la carpeta de trabajo le quiero llamar Spacio AM, cámbiale el nombre»; tras dividir,
    /// «a la segunda llámala Viajes» (`en`: la categoría que se acaba de dividir).
    static func renombrarLlamando(_ ps: [Palabra], _ i: Int, _ e: C.Estado, en padre: String? = nil) -> Orden {
        guard let c = categoria(Array(ps[..<i]), e, en: padre) else { return noEncontre(Array(ps[..<i])) }
        let n = nombreNuevo(Array(ps[(i + 1)...]))
        guard !n.isEmpty else { return .nada("¿Cómo quieres que se llame «\(c.nombre)»?") }
        return .cambio(.renombrar(categoria: c.id, nombre: C.primeraMayuscula(n)))
    }

    /// «renombra Comida a Restaurantes», «cámbiale el nombre a Comida por Restaurantes».
    static func renombrar(_ ps: [Palabra], _ i: Int, _ e: C.Estado, en padre: String? = nil) -> Orden {
        var resto = Array(ps[(i + 1)...])
        while let f = resto.first, ["el", "nombre", "de", "la", "lo"].contains(f.k) { resto.removeFirst() }
        let ks = resto.map { $0.k }
        let corte = ks.lastIndex(where: { $0 == "por" || $0 == "como" }) ?? ks.lastIndex(of: "a")
        guard let s = corte else { return .nada(ayuda) }
        var antes = Array(resto[..<s])
        if antes.first?.k == "a" { antes.removeFirst() }
        if C.terminos(antes.map { $0.o }.joined(separator: " ")).isEmpty { antes = Array(ps[..<i]) }
        guard let c = categoria(antes, e, en: padre) else { return noEncontre(antes) }
        let n = nombreNuevo(Array(resto[(s + 1)...]))
        guard !n.isEmpty else { return .nada("¿Cómo quieres que se llame «\(c.nombre)»?") }
        return .cambio(.renombrar(categoria: c.id, nombre: C.primeraMayuscula(n)))
    }

    /// El nombre nuevo: lo que sigue al verbo, sin «de nombre», «como»…, hasta una coma o «cámbiale el nombre», «por favor».
    static func nombreNuevo(_ ps: [Palabra]) -> String {
        var r = ps
        while let f = r.first, ["de", "nombre", "como", "el", "asi", "a", "que", "se", "llame", "ahora"].contains(f.k) { r.removeFirst() }
        var fuera: [String] = []
        for (k, p) in r.enumerated() {
            if p.k == "," || renombrarV.contains(p.k) || p.k == "gracias" { break }
            if p.k == "por", k + 1 < r.count, r[k + 1].k == "favor" { break }
            fuera.append(p.o)
        }
        return fuera.joined(separator: " ")
    }

    /// «divide Personas y familia por años» o «por meses», «divide Trabajo en Grow, Epi y Casa» (con esos nombres, tal cual);
    /// «Spacio AM lo quiero dividir en 4 carpetas» o «divide Paisajes» sin nombres: Alma reparte y pone los nombres (Juan,
    /// 18-dic-2026: «Alma en automático siempre elige los nombres de las categorías»).
    static func dividir(_ ps: [Palabra], _ i: Int, _ e: C.Estado) -> Orden {
        let ks = ps.map { $0.k }
        let despues = Array(ps[(i + 1)...])
        let fin = despues.firstIndex { ["por", "en", "segun", "cada"].contains($0.k) } ?? despues.count
        var nombra = Array(despues[..<fin])
        if C.terminos(nombra.map { $0.o }.joined(separator: " ")).isEmpty { nombra = Array(ps[..<i]) }
        guard let c = categoria(nombra, e) else { return noEncontre(nombra) }
        if let j = ks.firstIndex(of: "por"), j + 1 < ks.count, lugarV.contains(ks[j + 1]) { return .nada(porLugarTodavia) }
        if ks.contains(where: { ["anos", "ano", "anio", "anios"].contains($0) }) { return .cambio(.dividirPorAnios(categoria: c.id)) }
        if ks.contains(where: { ["meses", "mes"].contains($0) }) { return .cambio(.dividirPorMeses(categoria: c.id)) }
        guard fin < despues.count, despues[fin].k == "en" else { return .cambio(.dividirSola(categoria: c.id, partes: 0)) }
        var cola = Array(despues[(fin + 1)...])
        var n: Int?
        if let f = cola.first, let x = numero(f.k) {
            n = x
            cola.removeFirst()
            if let g = cola.first, partesV.contains(g.k) { cola.removeFirst() }
            while let g = cola.first, g.k == "," || g.k == "que" || g.k == "se" || g.k == "llaman" { cola.removeFirst() }
        }
        let ns = nombres(cola, esperadas: n)
        if let n, ns.isEmpty { return .cambio(.dividirSola(categoria: c.id, partes: n)) }
        if n == nil, cola.allSatisfy({ partesV.contains($0.k) || ["varias", "algunas", "unas", "pocas"].contains($0.k) }) {
            return .cambio(.dividirSola(categoria: c.id, partes: 0))
        }
        if let n, ns.count != n {
            return .pregunta("¿Cómo se llaman las \(n) partes de «\(c.nombre)»?", pendiente: Pendiente(categoria: c.id, partes: n))
        }
        if ns.count < 2 {
            return .pregunta("¿En qué partes divido «\(c.nombre)»? Dime sus nombres.", pendiente: Pendiente(categoria: c.id, partes: 0))
        }
        return .cambio(.dividirEn(categoria: c.id, nombres: ns))
    }

    /// «junta Comida con Paisajes», «mete Comida en Paisajes», «Comida júntala con Paisajes»: la primera entra en la segunda.
    static func juntar(_ ps: [Palabra], _ i: Int, _ e: C.Estado) -> Orden {
        let resto = Array(ps[(i + 1)...])
        let ks = resto.map { $0.k }
        guard let s = ks.firstIndex(where: { ["con", "en", "a", "dentro"].contains($0) }) ?? ks.firstIndex(of: "y") else { return .nada(ayuda) }
        var a = Array(resto[..<s])
        if C.terminos(a.map { $0.o }.joined(separator: " ")).isEmpty { a = Array(ps[..<i]) }
        var b = Array(resto[(s + 1)...])
        if b.first?.k == "de" { b.removeFirst() }
        guard let ca = categoria(a, e) else { return noEncontre(a) }
        guard let cb = categoria(b, e) else { return noEncontre(b) }
        guard ca.id != cb.id else { return .nada("Esas dos son la misma categoría.") }
        return .cambio(.juntar(ca.id, en: cb.id))
    }

    /// Los nombres de las partes: separados por comas o «y»; sin comas, uno por palabra si así salen las que dijo (o si
    /// ninguna parte lleva «de», «del»…). Sin lo que viene desde «según» («según cada uno de los proyectos»).
    static func nombres(_ ps0: [Palabra], esperadas: Int?) -> [String] {
        var ps = ps0
        if let s = ps.firstIndex(where: { $0.k == "segun" }) { ps = Array(ps[..<s]) }
        while let f = ps.first, ["y", "e", ",", "las", "los", "a", "son"].contains(f.k) { ps.removeFirst() }
        var trozos: [[Palabra]] = [[]]
        for p in ps {
            if p.k == "," || p.k == "y" || p.k == "e" { if !(trozos.last ?? []).isEmpty { trozos.append([]) } } else { trozos[trozos.count - 1].append(p) }
        }
        trozos = trozos.filter { !$0.isEmpty }
        let porTrozo = trozos.map { $0.map { $0.o }.joined(separator: " ") }
        let porPalabra = trozos.flatMap { $0.map { $0.o } }
        let conComas = ps.contains { $0.k == "," }
        var r: [String]
        if let n = esperadas {
            r = porTrozo.count == n ? porTrozo : (porPalabra.count == n && !conComas ? porPalabra : porTrozo)
        } else if conComas || trozos.contains(where: { t in t.contains { C.vacias.contains($0.k) } }) {
            r = porTrozo
        } else {
            r = porPalabra
        }
        r = r.map { C.primeraMayuscula($0) }
        return r
    }

    // MARK: Cuál categoría

    /// La categoría que nombran esas palabras: la que comparte más palabras con lo dicho (singular o plural da igual); una
    /// subcategoría también cuenta las de su categoría de arriba, pero menos («2024 de personas» es Personas y familia › 2024).
    /// Con `en` (la que se acaba de dividir), «la segunda» es su segunda subcategoría.
    static func categoria(_ ps: [Palabra], _ e: C.Estado, en padre: String? = nil) -> C.Categoria? {
        let dichas = ps.map { $0.k }.filter { !relleno.contains($0) }
        guard !dichas.isEmpty else { return nil }
        if let padre, let k = dichas.compactMap({ ordinales[$0] }).first {
            let hs = C.hijas(padre, e)
            if k == -1 { return hs.last }
            if k < hs.count { return hs[k] }
        }
        func comparte(_ ws: [String]) -> Int {
            dichas.filter { d in ws.contains { w in w == d || C.formas(d).contains(w) || C.formas(w).contains(d) } }.count
        }
        var mejor: (c: C.Categoria, puntos: Int)?
        for c in C.visibles(e) {
            let propias = C.partes(c.nombre).filter { !C.vacias.contains($0) }
            let exacta = propias == dichas ? 10_000 : 0
            var puntos = exacta + comparte(propias) * 100
            guard puntos > 0 else { continue }
            if c.padre != nil {
                let arriba = C.ancestros(c.id, e).flatMap { a in C.partes(C.nombre(a, e)) }
                puntos += comparte(arriba) * 10
            } else {
                puntos += 1   // a puntos iguales, la de primer nivel
            }
            if mejor == nil || puntos > mejor!.puntos { mejor = (c, puntos) }
        }
        return mejor?.c
    }

    static func noEncontre(_ ps: [Palabra]) -> Orden {
        let dicho = ps.filter { !relleno.contains($0.k) }.map { $0.o }.joined(separator: " ")
        return .nada(dicho.isEmpty ? "¿Cuál categoría? " + ayuda : "No encontré «\(dicho)» en tus categorías.")
    }
}
