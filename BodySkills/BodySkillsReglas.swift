import Foundation

/// Body Skills, primera rebanada: «Mi cuerpo» dentro de Health (Juan, 29-dic-2026: «Necesito que pienses una forma de hacerlo
/// para que automáticamente esté conectado con mi gimnasio, esté conectado con mi Health App»). Apple Salud trae solo el peso,
/// la grasa, la masa magra, la altura, la cintura, el VO2 máx y los ejercicios; lo que Salud no guarda (la edad por componente
/// y la flexibilidad de cada lado) sale de una captura leída en el teléfono (BodySkillsCapturaReglas). Aquí va lo que se decide
/// sin pantalla: qué se guarda, qué vale como cifra, cómo se juntan las fechas y cómo se cuenta el avance. Es progreso propio,
/// no un diagnóstico: el avance dice cuánto cambió, nunca si está bien o mal. Prueba: Pruebas/BodySkills.

/// La edad que la app del gimnasio le da a cada componente del cuerpo, en años.
enum BodySkillsComponente: String, CaseIterable, Codable, Identifiable {
    case fuerza, flexibilidad, metabolismo, cardio, edad
    var id: String { rawValue }
    var nombre: String {
        switch self {
        case .fuerza: return "Fuerza"
        case .flexibilidad: return "Flexibilidad"
        case .metabolismo: return "Metabolismo"
        case .cardio: return "Cardio"
        case .edad: return "Edad biológica"
        }
    }
    /// Los cuatro de siempre. La edad biológica solo se muestra si hay una.
    static let principales: [BodySkillsComponente] = [.fuerza, .flexibilidad, .metabolismo, .cardio]
}

enum BodySkillsZona: String, CaseIterable, Codable, Identifiable {
    case cuello, pecho, lateral, cadera, isquios
    var id: String { rawValue }
    var nombre: String {
        switch self {
        case .cuello: return "Cuello"
        case .pecho: return "Pecho"
        case .lateral: return "Flexión lateral"
        case .cadera: return "Cadera"
        case .isquios: return "Isquiotibiales"
        }
    }
}

enum BodySkillsNivel: String, CaseIterable, Codable, Identifiable {
    case bajo, normal, excelente
    var id: String { rawValue }
    var nombre: String { self == .bajo ? "Bajo" : self == .normal ? "Normal" : "Excelente" }
}

enum BodySkillsLado: String, CaseIterable, Codable {
    case izq, der
    var nombre: String { self == .izq ? "Izquierda" : "Derecha" }
}

/// Una zona de flexibilidad: grados de cada lado y el nivel que dice la app del gimnasio.
struct BodySkillsFlex: Codable, Equatable {
    var izq: Int?, der: Int?, nivel: BodySkillsNivel?
    var vacia: Bool { izq == nil && der == nil && nivel == nil }
    func grados(_ l: BodySkillsLado) -> Int? { l == .izq ? izq : der }
}

/// Lo que se midió un día. El día va como «2026-11-03», el de la persona: así no cambia si viaja a otra zona horaria.
struct BodySkillsMedicion: Codable, Equatable, Identifiable {
    var dia: String
    var componentes: [BodySkillsComponente: Int] = [:]
    var flex: [BodySkillsZona: BodySkillsFlex] = [:]
    var id: String { dia }
    var vacia: Bool { componentes.isEmpty && flex.values.allSatisfy(\.vacia) }
}

/// Todo lo que «Mi cuerpo» guarda, en un solo archivo cifrado del teléfono. Lo de Apple Salud no se copia: se lee cada vez.
struct BodySkillsGuardado: Codable, Equatable {
    var version = 1
    var usaPeso = true
    var mediciones: [BodySkillsMedicion] = []
}

/// Una casilla de la revisión: el texto que la persona ve y corrige antes de guardar.
enum BodySkillsCampo: Hashable {
    case componente(BodySkillsComponente), grados(BodySkillsZona, BodySkillsLado)
}

/// Lo que salió de las capturas, listo para que la persona lo revise. Nada de esto está guardado todavía.
struct BodySkillsBorrador: Equatable {
    var textos: [BodySkillsCampo: String] = [:]
    var niveles: [BodySkillsZona: BodySkillsNivel] = [:]
    /// Lo que se leyó con duda: se marca hasta que la persona lo toque.
    var dudas: Set<BodySkillsCampo> = []
    mutating func escribe(_ c: BodySkillsCampo, _ t: String) {
        guard textos[c] ?? "" != t else { return }
        textos[c] = t; dudas.remove(c)
    }
}

enum BodySkillsReglas {
    static let aviso = "Es tu progreso, no un diagnóstico."
    static let privado = "Lo que guardas aquí se queda solo en este teléfono."
    static let noSeAbre = "No se pudo abrir lo guardado. Desbloquea tu teléfono y vuelve a entrar. Mientras tanto no se guarda nada nuevo."
    static let noSeGuardo = "No se pudo guardar. Tus cifras siguen aquí: prueba otra vez."
    static let noSeBorro = "No se pudo borrar. Reinicia el teléfono y vuelve a borrarlo."

    // MARK: Qué vale como cifra

    static let anios = 10...110, grados = 0...180
    static func rango(_ c: BodySkillsCampo) -> ClosedRange<Int> {
        if case .componente = c { return anios }
        return grados
    }
    enum Casilla: Equatable { case vacia, bien(Int), mal }
    static func casilla(_ t: String, _ c: BodySkillsCampo) -> Casilla {
        let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return .vacia }
        guard s.count <= 3, s.allSatisfy({ "0123456789".contains($0) }), let n = Int(s), rango(c).contains(n) else { return .mal }
        return .bien(n)
    }
    static func ayuda(_ c: BodySkillsCampo) -> String { "Escribe un número de \(rango(c).lowerBound) a \(rango(c).upperBound), o déjalo vacío." }

    /// El borrador ya revisado, como medición de ese día. nil si alguna casilla está mal o no hay ninguna cifra: el nivel solo
    /// (sin grados) no alcanza para guardar.
    static func medicion(_ b: BodySkillsBorrador, dia: String) -> BodySkillsMedicion? {
        var m = BodySkillsMedicion(dia: dia), cifras = 0
        for (c, t) in b.textos {
            switch casilla(t, c) {
            case .vacia: continue
            case .mal: return nil
            case .bien(let n):
                cifras += 1
                switch c {
                case .componente(let k): m.componentes[k] = n
                case .grados(let z, .izq): m.flex[z, default: BodySkillsFlex()].izq = n
                case .grados(let z, .der): m.flex[z, default: BodySkillsFlex()].der = n
                }
            }
        }
        guard cifras > 0 else { return nil }
        for (z, n) in b.niveles where m.flex[z] != nil { m.flex[z]?.nivel = n }
        return m
    }

    // MARK: Las fechas

    static let meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    static func dia(_ d: Date, _ cal: Calendar = .current) -> String {
        var g = Calendar(identifier: .gregorian); g.timeZone = cal.timeZone
        let c = g.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// El mediodía de ese día: así ningún cambio de hora lo mueve al día de al lado.
    static func fecha(_ dia: String, _ cal: Calendar = .current) -> Date? {
        let p = dia.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        var g = Calendar(identifier: .gregorian); g.timeZone = cal.timeZone
        return g.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }
    /// «3 nov», y con el año si no es el de hoy.
    static func corta(_ dia: String, hoy: String) -> String {
        let p = dia.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return dia }
        let t = "\(p[2]) \(meses[p[1] - 1])"
        return hoy.hasPrefix(String(dia.prefix(4))) ? t : t + " \(p[0])"
    }

    // MARK: El historial

    static let tope = 1000
    /// La medición entra en su día. Si ese día ya tenía algo, lo nuevo reemplaza solo las cifras que trae y lo demás se queda.
    /// nil si ya no caben más fechas: nunca se borra una vieja sin que la persona lo pida.
    static func guardar(_ n: BodySkillsMedicion, en lista: [BodySkillsMedicion]) -> [BodySkillsMedicion]? {
        guard !n.vacia else { return lista }
        var r = lista
        if let i = r.firstIndex(where: { $0.dia == n.dia }) {
            r[i].componentes.merge(n.componentes) { _, b in b }
            for (z, f) in n.flex {
                var v = r[i].flex[z] ?? BodySkillsFlex()
                v.izq = f.izq ?? v.izq; v.der = f.der ?? v.der; v.nivel = f.nivel ?? v.nivel
                r[i].flex[z] = v
            }
        } else {
            guard r.count < tope else { return nil }
            r.append(n)
        }
        return r.sorted { $0.dia < $1.dia }
    }

    /// «3 componentes · 1 zona»: lo que trae una fecha, sin decir las cifras.
    static func resumen(_ m: BodySkillsMedicion) -> String {
        let c = m.componentes.count, z = m.flex.count
        return [c == 0 ? nil : "\(c) \(c == 1 ? "componente" : "componentes")", z == 0 ? nil : "\(z) \(z == 1 ? "zona" : "zonas")"].compactMap { $0 }.joined(separator: " · ")
    }

    struct Dato: Equatable { let valor: Int; let dia: String }
    static func componente(_ c: BodySkillsComponente, _ l: [BodySkillsMedicion]) -> [Dato] {
        l.compactMap { m in m.componentes[c].map { Dato(valor: $0, dia: m.dia) } }.sorted { $0.dia < $1.dia }
    }
    static func zona(_ z: BodySkillsZona, _ lado: BodySkillsLado, _ l: [BodySkillsMedicion]) -> [Dato] {
        l.compactMap { m in m.flex[z]?.grados(lado).map { Dato(valor: $0, dia: m.dia) } }.sorted { $0.dia < $1.dia }
    }
    /// La última vez que se midió esa zona, entera: los dos lados y el nivel son del mismo día, nunca de fechas mezcladas.
    static func ultima(_ z: BodySkillsZona, _ l: [BodySkillsMedicion]) -> (flex: BodySkillsFlex, dia: String)? {
        l.filter { $0.flex[z].map { $0.izq != nil || $0.der != nil } ?? false }.max { $0.dia < $1.dia }.flatMap { m in m.flex[z].map { ($0, m.dia) } }
    }

    /// Cuánto cambió desde la vez anterior, sin decir si es bueno o malo. nil con una sola medida.
    static func avance(_ d: [Dato], unidad: (uno: String, varios: String), hoy: String) -> String? {
        guard let a = d.last, d.count > 1 else { return nil }
        let b = d[d.count - 2], n = a.valor - b.valor, cuando = corta(b.dia, hoy: hoy)
        if n == 0 { return "Igual que el \(cuando)" }
        let u = abs(n) == 1 ? unidad.uno : unidad.varios
        return "\(abs(n))\(u.isEmpty ? "" : u) \(n > 0 ? "más" : "menos") que el \(cuando)"
    }

    /// La diferencia entre lados, solo si se midieron los dos.
    static func lados(_ f: BodySkillsFlex) -> String? {
        guard let i = f.izq, let d = f.der else { return nil }
        if i == d { return "Los dos lados, iguales" }
        return "\(abs(i - d))° de diferencia: llega más el lado \(i > d ? "izquierdo" : "derecho")"
    }

    // MARK: Las tarjetas de Body en la escena de Health

    /// Un dato junto a la figura. Sin valor, dice que falta.
    struct Tarjeta: Equatable, Identifiable {
        let id: String, nombre: String, valor: String?, unidad: String, cuando: String
        /// «ml/kg·min» no se lee bien en voz alta: basta la cifra.
        var voz: String { valor.map { "\(nombre): \($0)\(unidad == "años" || unidad == "año" ? " \(unidad)" : "")" } ?? "\(nombre): sin dato" }
    }
    /// Las seis, siempre en el mismo lugar: la edad de cada componente, la biológica y el VO2 máx. Aquí nunca va el peso ni lo que deja
    /// sacarlo (dicePeso): junto a la figura no hay «Mostrar».
    static func tarjetas(_ l: [BodySkillsMedicion], vo2: Lectura?, hoy: String, _ cal: Calendar = .current) -> [Tarjeta] {
        let c: [Tarjeta] = [BodySkillsComponente.fuerza, .flexibilidad, .cardio, .metabolismo, .edad].map { k in
            let u = componente(k, l).last
            return Tarjeta(id: k.rawValue, nombre: k.nombre, valor: u.map { "\($0.valor)" }, unidad: u?.valor == 1 ? "año" : "años", cuando: u.map { corta($0.dia, hoy: hoy) } ?? "")
        }
        let v = vo2.flatMap { x in cifra(.vo2, x.valor, libras: false, pulgadas: false).map { ($0, corta(dia(x.fecha, cal), hoy: hoy)) } }
        return c + [Tarjeta(id: Medida.vo2.rawValue, nombre: Medida.vo2.nombre, valor: v?.0.valor, unidad: v?.0.unidad ?? "", cuando: v?.1 ?? "")]
    }

    // MARK: Lo de Apple Salud

    enum Medida: String, CaseIterable, Identifiable {
        case peso, grasa, magra, altura, cintura, vo2
        var id: String { rawValue }
        var nombre: String {
            switch self {
            case .peso: return "Peso"
            case .grasa: return "Grasa corporal"
            case .magra: return "Masa magra"
            case .altura: return "Altura"
            case .cintura: return "Cintura"
            case .vo2: return "VO2 máx"
            }
        }
    }
    /// Las medidas que dicen el peso o dejan sacarlo. La masa magra va aquí: con ella en kilos y la grasa en por ciento, el peso
    /// sale con una cuenta (masa magra ÷ (1 − grasa)). Lo que la persona decide para su peso vale para todas: se piden, se leen,
    /// se ocultan y se muestran juntas. Una medida nueva no compila hasta que alguien diga aquí de qué lado va; si va en kilos o
    /// sirve para sacar el peso, va con el peso.
    static func dicePeso(_ m: Medida) -> Bool {
        switch m {
        case .peso, .magra: return true
        case .grasa, .altura, .cintura, .vo2: return false
        }
    }
    /// Lo que se le pide a Apple Salud. Si la persona eligió no usar su peso, ni se pide ni se lee nada que lo diga.
    static func medidas(usaPeso: Bool) -> [Medida] { Medida.allCases.filter { usaPeso || !dicePeso($0) } }
    /// Si esa medida sale tapada, con «Mostrar» en vez de su cifra y de su avance.
    static func oculta(_ m: Medida, pesoVisible: Bool) -> Bool { dicePeso(m) && !pesoVisible }
    /// Las lecturas sin nada que diga el peso: lo que queda en la pantalla en cuanto la persona lo apaga.
    static func sinPeso(_ l: [Medida: [Lectura]]) -> [Medida: [Lectura]] { l.filter { !dicePeso($0.key) } }
    /// Lo que dice la casilla tapada, debajo de «Mostrar».
    static func notaOculta(_ m: Medida) -> String { m == .peso ? "Oculto" : "Va con tu peso" }
    /// Lo que dice el interruptor «Usar mi peso».
    static func notaPeso(usa: Bool) -> String {
        usa ? "Con tu masa magra, sale oculto hasta que toques «Mostrar»" : "Alma no lee ni muestra tu peso ni tu masa magra"
    }

    /// Una lectura en kilos, centímetros, por ciento o ml/kg·min.
    struct Lectura: Equatable { let valor: Double; let fecha: Date }
    struct Cifra: Equatable { let valor: String; let unidad: String }

    /// La cifra como la usa la persona en Apple Salud (libras o kilos, pulgadas o centímetros). nil si no hay nada que mostrar.
    static func cifra(_ m: Medida, _ v: Double, libras: Bool, pulgadas: Bool) -> Cifra? {
        guard v.isFinite, v > 0, v < 1000 else { return nil }
        func f(_ x: Double) -> String { let t = String(format: "%.1f", x); return t.hasSuffix(".0") ? String(t.dropLast(2)) : t }
        switch m {
        case .peso, .magra: return Cifra(valor: f(libras ? v / 0.45359237 : v), unidad: libras ? "lb" : "kg")
        case .grasa: return v <= 100 ? Cifra(valor: f(v), unidad: "%") : nil
        case .vo2: return Cifra(valor: f(v), unidad: "ml/kg·min")
        case .cintura: return Cifra(valor: f(pulgadas ? v / 2.54 : v), unidad: pulgadas ? "in" : "cm")
        case .altura:
            guard pulgadas else { return Cifra(valor: f(v), unidad: "cm") }
            let t = Int((v / 2.54).rounded())
            return Cifra(valor: "\(t / 12)′ \(t % 12)″", unidad: "")
        }
    }

    /// Contra cuál se compara la última lectura: la más nueva que tenga al menos cuatro semanas menos; si no hay, la más vieja
    /// de otro día. Así el cambio de un día a otro no se cuenta como avance.
    static func base(_ l: [Lectura], _ cal: Calendar = .current) -> Lectura? {
        let o = l.sorted { $0.fecha < $1.fecha }
        guard let u = o.last else { return nil }
        if let b = o.last(where: { u.fecha.timeIntervalSince($0.fecha) >= 28 * 86400 }) { return b }
        return o.first { dia($0.fecha, cal) != dia(u.fecha, cal) }
    }
    static func avance(_ m: Medida, _ l: [Lectura], libras: Bool, pulgadas: Bool, hoy: String, _ cal: Calendar = .current) -> String? {
        guard m != .altura, let u = l.max(by: { $0.fecha < $1.fecha }), let b = base(l, cal) else { return nil }
        let cuando = corta(dia(b.fecha, cal), hoy: hoy), d = u.valor - b.valor
        guard let c = cifra(m, abs(d), libras: libras, pulgadas: pulgadas), c.valor != "0" else { return "Igual que el \(cuando)" }
        return "\(c.valor) \(m == .vo2 ? "" : c.unidad + " ")\(d > 0 ? "más" : "menos") que el \(cuando)"
    }

    /// Un ejercicio de Apple Salud con la app que lo guardó (la del gimnasio, el reloj, el anillo…).
    struct Ejercicio: Equatable, Identifiable {
        let id: String, tipo: String, fecha: Date, minutos: Double, kcal: Double, origen: String
        /// «3 nov · 45 min · 320 kcal»: lo que falta o vale cero no sale.
        func detalle(hoy: String, _ cal: Calendar = .current) -> String {
            var p = [BodySkillsReglas.corta(BodySkillsReglas.dia(fecha, cal), hoy: hoy)]
            if minutos.isFinite, minutos >= 0.5 { p.append("\(Int(minutos.rounded())) min") }
            if kcal.isFinite, kcal >= 0.5 { p.append("\(Int(kcal.rounded())) kcal") }
            return p.joined(separator: " · ")
        }
        var quien: String { let t = origen.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? "Apple Salud" : t }
    }
    static let cuantosEjercicios = 10
    static func recientes(_ l: [Ejercicio]) -> [Ejercicio] { Array(l.sorted { $0.fecha > $1.fecha }.prefix(cuantosEjercicios)) }
}
