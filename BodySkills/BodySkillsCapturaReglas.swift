import Foundation

/// Leer una captura de la app del gimnasio (Body Skills, «Mi cuerpo»): el teléfono saca el texto (Vision) y aquí se decide qué
/// cifra es de quién, sin pantalla ni red. Entiende español e inglés y dos pantallas: la de componentes (Fuerza, Flexibilidad,
/// Metabolismo, Cardio, cada uno con sus años o una raya) y la de flexibilidad (una tarjeta por zona con izquierda, derecha y su
/// nivel, o «sin datos»). La regla de oro: **ante la duda, la casilla queda vacía**. Solo cuentan los renglones hechos enteros de
/// palabras conocidas («5 years younger» no es una edad), y dos cifras distintas para lo mismo se anulan. Prueba:
/// Pruebas/BodySkillsCaptura.

/// Un renglón de texto de la captura y dónde está, en puntos de la imagen contados desde arriba a la izquierda.
struct BodySkillsRenglon {
    let texto: String, x: Double, y: Double, ancho: Double, alto: Double, confianza: Double
    init(_ texto: String, x: Double, y: Double, ancho: Double, alto: Double, confianza: Double = 1) {
        self.texto = texto; self.x = x; self.y = y; self.ancho = ancho; self.alto = alto; self.confianza = confianza
    }
}

struct BodySkillsLeido: Equatable { let valor: Int; let duda: Bool }

/// Lo que se entendió de una captura (o de varias juntas).
struct BodySkillsCaptura: Equatable {
    var componentes: [BodySkillsComponente: BodySkillsLeido] = [:]
    var izq: [BodySkillsZona: BodySkillsLeido] = [:]
    var der: [BodySkillsZona: BodySkillsLeido] = [:]
    var niveles: [BodySkillsZona: BodySkillsNivel] = [:]
    /// Lo que la captura muestra a propósito sin dato (una raya, «sin datos»).
    var sinDatoComponentes: Set<BodySkillsComponente> = []
    var sinDatoZonas: Set<BodySkillsZona> = []
    /// Lo que salió con dos cifras distintas: queda vacío para que la persona lo escriba.
    var choques: Set<BodySkillsCampo> = []

    var hayCifras: Bool { !componentes.isEmpty || !izq.isEmpty || !der.isEmpty }
    /// Se reconoció la pantalla, aunque no traiga cifras.
    var entendida: Bool { hayCifras || !sinDatoComponentes.isEmpty || !sinDatoZonas.isEmpty || !choques.isEmpty }
}

enum BodySkillsCapturaReglas {
    static let maximas = 10
    /// Vision da 0.3, 0.5 o 1: por debajo de esto, la cifra se marca para revisar.
    static let confianzaMinima = 0.5

    // MARK: Las palabras

    private enum Que: Equatable {
        case componente(BodySkillsComponente), zona(BodySkillsZona), lado(BodySkillsLado), nivel(BodySkillsNivel)
        case anios(Int), grados(Int, duda: Bool), numero(Int), unidadAnios, raya, sinDato
    }
    private struct Ficha {
        let que: Que, renglon: Int, x: Double, y: Double, ancho: Double, alto: Double, duda: Bool
        var fin: Double { x + ancho }
        var medio: Double { x + ancho / 2 }
        var centro: Double { y + alto / 2 }
    }

    private static let palabras: [(NSRegularExpression, (Int?) -> Que)] = {
        func r(_ p: String, _ f: @escaping (Int?) -> Que) -> (NSRegularExpression, (Int?) -> Que) {
            // Todas las expresiones son fijas y las corre la prueba: si una está mal escrita, falla ahí.
            (try! NSRegularExpression(pattern: "(?:" + p + ")(?![a-z0-9])"), f)
        }
        return [
            r("no data yet|no data|(?:aun|todavia) no hay datos|(?:aun|todavia) sin datos|sin datos(?: aun| todavia)?") { _ in .sinDato },
            r("biological age|bio ?age|edad biologica") { _ in .componente(.edad) },
            r("strength|fuerza") { _ in .componente(.fuerza) },
            r("flexibility|flexibilidad") { _ in .componente(.flexibilidad) },
            r("metabolism|metabolismo") { _ in .componente(.metabolismo) },
            r("cardio") { _ in .componente(.cardio) },
            r("neck|cuello") { _ in .zona(.cuello) },
            r("chest|pecho") { _ in .zona(.pecho) },
            r("lat\\.? ?flex\\.?|lateral flexion|flexion lateral") { _ in .zona(.lateral) },
            r("hips?|caderas?") { _ in .zona(.cadera) },
            r("hamstrings?|isquiotibiales|isquios") { _ in .zona(.isquios) },
            r("left|izquierd[oa]|izq\\.?") { _ in .lado(.izq) },
            r("right|derech[oa]|der\\.?") { _ in .lado(.der) },
            r("low|baj[oa]") { _ in .nivel(.bajo) },
            r("normal") { _ in .nivel(.normal) },
            r("excellent|excelente") { _ in .nivel(.excelente) },
            r("([0-9]{1,3}) ?(?:years old|years?|yrs?|anos?)") { .anios($0 ?? -1) },
            r("([0-9]{1,3}) ?°") { .grados($0 ?? -1, duda: false) },
            r("([0-9]{1,3}) ?o") { .grados($0 ?? -1, duda: true) },   // el ° leído como una «o»
            r("([0-9]{1,3})(?![.,][0-9])") { .numero($0 ?? -1) },
            r("years old|years?|yrs?|anos?") { _ in .unidadAnios },
            r("[-–—−]{1,3}") { _ in .raya }
        ]
    }()

    /// Un renglón en fichas, o ninguna si trae algo que no se conoce: una frase no es una medida.
    private static func fichas(_ l: BodySkillsRenglon, _ i: Int) -> [Ficha] {
        var t = l.texto
        for g in ["º", "˚", "ᵒ"] { t = t.replacingOccurrences(of: g, with: "°") }
        t = t.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        let n = t as NSString
        guard n.length > 0, n.length <= 80, l.alto > 0, l.ancho > 0 else { return [] }
        let deja = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "·•|,:;/()[]<>›‹*"))
        var r: [Ficha] = [], p = 0
        while p < n.length {
            if let u = UnicodeScalar(n.character(at: p)), deja.contains(u) { p += 1; continue }
            var hallada: (Que, Int)?
            for (re, que) in palabras {
                guard let m = re.firstMatch(in: t, options: .anchored, range: NSRange(location: p, length: n.length - p)), m.range.length > 0 else { continue }
                let num = m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? Int(n.substring(with: m.range(at: 1))) : nil
                hallada = (que(num), m.range.length); break
            }
            guard let (q, largo) = hallada else { return [] }
            let parte = l.ancho / Double(n.length)
            r.append(Ficha(que: q, renglon: i, x: l.x + Double(p) * parte, y: l.y, ancho: Double(largo) * parte, alto: l.alto, duda: l.confianza < confianzaMinima))
            p += largo
        }
        return r
    }

    /// «38» grande y «years» chico salen a veces en dos renglones: se juntan si van pegados, al lado o uno sobre otro.
    private static func juntaAnios(_ f: [Ficha]) -> [Ficha] {
        var r = f
        for u in f where u.que == .unidadAnios {
            let cerca = r.enumerated().compactMap { i, n -> (Int, Double)? in
                guard case .numero = n.que else { return nil }
                let h = max(n.alto, u.alto)
                let alLado = u.x >= n.fin - h * 0.3 && u.x - n.fin < h * 1.2 && u.centro > n.y - h * 0.3 && u.centro < n.y + n.alto + h * 0.3
                let debajo = u.y >= n.centro && u.y - (n.y + n.alto) < h * 0.8 && u.x < n.fin && n.x < u.fin
                return alLado || debajo ? (i, abs(u.centro - n.centro) + abs(u.x - n.fin)) : nil
            }.min { $0.1 < $1.1 }
            if let (i, _) = cerca, case .numero(let v) = r[i].que {
                let n = r[i]
                r[i] = Ficha(que: .anios(v), renglon: n.renglon, x: n.x, y: n.y, ancho: n.ancho, alto: n.alto, duda: n.duda || u.duda)
            }
        }
        return r
    }

    // MARK: De quién es cada cifra

    /// Cómo se acomoda la pantalla: la cifra debajo de su nombre (o a su derecha) o encima, y alineada a la izquierda o al centro.
    private struct Acomodo { let debajo: Bool, izquierda: Bool }
    private static let acomodos = [Acomodo(debajo: true, izquierda: true), Acomodo(debajo: true, izquierda: false),
                                   Acomodo(debajo: false, izquierda: true), Acomodo(debajo: false, izquierda: false)]

    /// Las etiquetas por columnas: dos van en la misma si una está encima de la otra.
    private static func columnas(_ e: [Ficha]) -> [[Ficha]] {
        var r: [[Ficha]] = []
        for f in e.sorted(by: { $0.x < $1.x }) {
            if let u = r.indices.last, f.x < (r[u].map(\.fin).max() ?? 0) { r[u].append(f) } else { r.append([f]) }
        }
        return r
    }
    /// A qué etiqueta pertenece una ficha en ese acomodo. nil: a ninguna.
    private static func dueno(_ f: Ficha, _ cols: [[Ficha]], _ a: Acomodo) -> Ficha? {
        let col: [Ficha]?
        if cols.count == 1 { col = cols[0] } else if a.izquierda {
            col = cols.last { ($0.map(\.x).min() ?? 0) <= f.x + f.alto * 0.5 }
        } else {
            func lejos(_ c: [Ficha]) -> Double { c.map { abs($0.medio - f.medio) }.min() ?? .infinity }
            col = cols.min { lejos($0) < lejos($1) }
        }
        let mismo = { (e: Ficha) in abs(e.centro - f.centro) <= max(e.alto, f.alto) * 0.5 }
        if a.debajo { return col?.filter { $0.centro < f.centro || mismo($0) }.max { $0.centro < $1.centro } }
        return col?.filter { $0.centro > f.centro || mismo($0) }.min { $0.centro < $1.centro }
    }

    /// Una cifra repetida igual vale una vez; dos distintas no valen ninguna.
    private static func unica(_ l: [BodySkillsLeido]) -> (BodySkillsLeido?, choque: Bool) {
        guard let p = l.first else { return (nil, false) }
        guard l.allSatisfy({ $0.valor == p.valor }) else { return (nil, true) }
        return (BodySkillsLeido(valor: p.valor, duda: l.allSatisfy(\.duda)), false)
    }

    private static func leeComponentes(_ f: [Ficha], _ a: Acomodo) -> (BodySkillsCaptura, fallas: Int) {
        let cols = columnas(f.filter { if case .componente = $0.que { return true }; return false })
        var r = BodySkillsCaptura(), fallas = 0
        guard !cols.isEmpty else { return (r, 0) }
        // Lo que está dentro de la tarjeta de una zona no es de un componente, aunque «Flexibilidad» sea el título de arriba.
        let zonas = f.filter { if case .zona = $0.que { return true }; return false }
        func deZona(_ v: Ficha, _ d: Ficha) -> Bool { zonas.contains { $0.centro > min(v.centro, d.centro) && $0.centro < max(v.centro, d.centro) + v.alto * 0.5 } }
        var hay: [BodySkillsComponente: [BodySkillsLeido]] = [:], rayas: Set<BodySkillsComponente> = []
        for v in f {
            let valor: Int?
            switch v.que {
            case .anios(let n): valor = n
            case .raya, .sinDato: valor = nil
            default: continue
            }
            guard let d = dueno(v, cols, a), case .componente(let c) = d.que else { if valor != nil { fallas += 1 }; continue }
            if deZona(v, d) { continue }
            if let n = valor {
                if BodySkillsReglas.anios.contains(n) { hay[c, default: []].append(BodySkillsLeido(valor: n, duda: v.duda)) }
            } else { rayas.insert(c) }
        }
        for (c, l) in hay {
            let (u, choque) = unica(l)
            if choque || rayas.contains(c) { fallas += 1; r.choques.insert(.componente(c)) } else { r.componentes[c] = u }
        }
        r.sinDatoComponentes = rayas.subtracting(hay.keys)
        return (r, fallas)
    }

    /// Los pares lado–grados de una tarjeta. Lo que no se puede emparejar con certeza no sale.
    private static func pares(_ f: [Ficha]) -> [(BodySkillsLado, BodySkillsLeido)] {
        func leido(_ x: Ficha) -> BodySkillsLeido? {
            switch x.que {
            case .grados(let n, let d): return BodySkillsLeido(valor: n, duda: d || x.duda)
            // Sin el ° no se sabe si «120» es 120 o un 12° mal leído: con tres cifras no se toma; con menos, con duda.
            case .numero(let n): return n < 100 ? BodySkillsLeido(valor: n, duda: true) : nil
            default: return nil
            }
        }
        func esGrado(_ x: Ficha) -> Bool { switch x.que { case .grados, .numero: return true; default: return false } }
        func lado(_ x: Ficha) -> BodySkillsLado? { if case .lado(let l) = x.que { return l }; return nil }
        var r: [(BodySkillsLado, BodySkillsLeido)] = [], sueltos: [Ficha] = []
        for (_, g) in Dictionary(grouping: f.filter { esGrado($0) || lado($0) != nil }, by: \.renglon) {
            let l = g.sorted { $0.x < $1.x }
            let alterna = l.count % 2 == 0 && zip(l, l.dropFirst()).allSatisfy { esGrado($0) != esGrado($1) }
            guard alterna else { sueltos += l; continue }
            for i in stride(from: 0, to: l.count, by: 2) {
                let (a, b) = (l[i], l[i + 1])
                if let s = lado(a) ?? lado(b), let v = leido(esGrado(a) ? a : b) { r.append((s, v)) }
            }
        }
        let s = sueltos.filter { lado($0) != nil }, g = sueltos.filter(esGrado)
        guard s.count == g.count, s.count == 1 || (s.count == 2 && lado(s[0]) != lado(s[1])) else { return r }
        // Dos lados uno junto al otro se emparejan de izquierda a derecha; uno sobre otro, de arriba abajo.
        let juntos = s.count == 2 && (min(s[0].fin, s[1].fin) <= max(s[0].x, s[1].x))
        let orden: (Ficha, Ficha) -> Bool = juntos ? { $0.x < $1.x } : { $0.centro < $1.centro }
        for (a, b) in zip(s.sorted(by: orden), g.sorted(by: orden)) { if let q = lado(a), let v = leido(b) { r.append((q, v)) } }
        return r
    }

    private static func leeZonas(_ f: [Ficha], _ a: Acomodo) -> (BodySkillsCaptura, fallas: Int) {
        let cols = columnas(f.filter { if case .zona = $0.que { return true }; return false })
        var r = BodySkillsCaptura(), fallas = 0
        guard !cols.isEmpty else { return (r, 0) }
        var tarjetas: [BodySkillsZona: [Ficha]] = [:]
        for v in f {
            switch v.que {
            case .lado, .grados, .numero, .nivel, .sinDato: break
            default: continue
            }
            guard let d = dueno(v, cols, a), case .zona(let z) = d.que else { if case .grados = v.que { fallas += 1 }; continue }
            tarjetas[z, default: []].append(v)
        }
        for (z, t) in tarjetas {
            let p = pares(t), sin = t.contains { $0.que == .sinDato }
            for l in BodySkillsLado.allCases {
                let (u, choque) = unica(p.filter { $0.0 == l }.map(\.1).filter { BodySkillsReglas.grados.contains($0.valor) })
                if choque || (sin && u != nil) { fallas += 1; r.choques.insert(.grados(z, l)); continue }
                if l == .izq { r.izq[z] = u } else { r.der[z] = u }
            }
            let niveles = Set(t.compactMap { x -> BodySkillsNivel? in if case .nivel(let n) = x.que { return n }; return nil })
            if niveles.count == 1, !sin { r.niveles[z] = niveles.first }
            if sin, p.isEmpty { r.sinDatoZonas.insert(z) }
            // Grados que quedaron sin lado: el acomodo no calza.
            if t.filter({ if case .grados = $0.que { return true }; return false }).count > p.count { fallas += 1 }
        }
        return (r, fallas)
    }

    /// Una captura. Se prueba cada acomodo y gana el que deja menos cifras sueltas o chocando; en empate, el más común.
    static func leer(_ renglones: [BodySkillsRenglon]) -> BodySkillsCaptura {
        let f = juntaAnios(renglones.enumerated().flatMap { fichas($1, $0) })
        func mejor(_ lee: ([Ficha], Acomodo) -> (BodySkillsCaptura, fallas: Int)) -> BodySkillsCaptura {
            var m = lee(f, acomodos[0])
            for a in acomodos.dropFirst() { let o = lee(f, a); if o.fallas < m.fallas { m = o } }
            return m.0
        }
        var r = mejor(leeZonas)
        let c = mejor(leeComponentes)
        r.componentes = c.componentes; r.sinDatoComponentes = c.sinDatoComponentes; r.choques.formUnion(c.choques)
        return r
    }

    /// Varias capturas en una. Si dos dicen distinto de lo mismo, esa casilla queda vacía y se avisa.
    static func juntar(_ l: [BodySkillsCaptura]) -> BodySkillsCaptura {
        var r = BodySkillsCaptura()
        l.forEach { r.choques.formUnion($0.choques) }
        func une<K: Hashable>(_ k: KeyPath<BodySkillsCaptura, [K: BodySkillsLeido]>, _ campo: (K) -> BodySkillsCampo) -> [K: BodySkillsLeido] {
            var o: [K: BodySkillsLeido] = [:]
            for c in Set(l.flatMap { $0[keyPath: k].keys }) {
                let (u, choque) = unica(l.compactMap { $0[keyPath: k][c] })
                if choque { r.choques.insert(campo(c)) } else if !r.choques.contains(campo(c)) { o[c] = u }
            }
            return o
        }
        r.componentes = une(\.componentes) { .componente($0) }
        r.izq = une(\.izq) { .grados($0, .izq) }
        r.der = une(\.der) { .grados($0, .der) }
        for z in BodySkillsZona.allCases {
            let n = Set(l.compactMap { $0.niveles[z] })
            if n.count == 1 { r.niveles[z] = n.first }
        }
        r.sinDatoComponentes = l.reduce(into: Set()) { $0.formUnion($1.sinDatoComponentes) }.subtracting(r.componentes.keys)
        r.sinDatoZonas = l.reduce(into: Set()) { $0.formUnion($1.sinDatoZonas) }.subtracting(r.izq.keys).subtracting(r.der.keys)
        return r
    }

    // MARK: Lo que ve la persona

    static func borrador(_ c: BodySkillsCaptura) -> BodySkillsBorrador {
        var b = BodySkillsBorrador()
        func pon(_ k: BodySkillsCampo, _ v: BodySkillsLeido) { b.textos[k] = "\(v.valor)"; if v.duda { b.dudas.insert(k) } }
        c.componentes.forEach { pon(.componente($0), $1) }
        c.izq.forEach { pon(.grados($0, .izq), $1) }
        c.der.forEach { pon(.grados($0, .der), $1) }
        b.niveles = c.niveles
        return b
    }

    /// Por qué no se abre la revisión: nada se entendió, o la captura dice que todavía no hay datos. nil si hay algo que revisar.
    static func motivo(_ c: BodySkillsCaptura, capturas n: Int) -> String? {
        if c.hayCifras || !c.choques.isEmpty { return nil }
        if c.entendida { return "Tu captura dice que todavía no hay datos. No se guardó nada." }
        return (n == 1 ? "No entendí esa captura." : "No entendí esas capturas.") + " Prueba con la pantalla de componentes o la de flexibilidad de la app de tu gimnasio. No se guardó nada."
    }
    /// Lo que se dice arriba de la revisión.
    static func nota(sinEntender n: Int, choques: Int) -> String? {
        var p: [String] = []
        if n > 0 { p.append(n == 1 ? "Una captura no se entendió y no se usó." : "\(n) capturas no se entendieron y no se usaron.") }
        if choques > 0 { p.append(choques == 1 ? "Una cifra salió con dos valores distintos: la dejé vacía." : "\(choques) cifras salieron con dos valores distintos: las dejé vacías.") }
        return p.isEmpty ? nil : p.joined(separator: " ")
    }
}
