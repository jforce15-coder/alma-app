import Foundation

/// Los signos vitales de la portada de Health, siempre a la vista (Juan, 31-dic-2026: «Los signos vitales y todo esto todavía no
/// está presente»): cada uno en su lugar, con su cifra y su hora. Si falta, su lugar dice qué falta y un toque lo resuelve. Aquí
/// va la cuenta, sin pantalla ni Apple Salud: qué lectura vale, qué tan vieja puede ser, cómo se dice cuándo fue y qué pedir
/// cuando no hay. Una cifra nunca se inventa ni se rellena. Prueba: Pruebas/SignosVitales.
enum SignosVitalesReglas {
    typealias Dato = SaludPortadaReglas.Dato

    /// Una lectura de verdad: cuánto y cuándo. El sueño va en minutos dormidos, y además cuándo empezó.
    struct Lectura: Equatable {
        var valor: Double, cuando: Date, desde: Date?
        /// La temperatura que el reloj toma en la muñeca mientras duermes no es la del cuerpo: se dice.
        var muneca = false
        init(_ valor: Double, _ cuando: Date, desde: Date? = nil, muneca: Bool = false) {
            self.valor = valor; self.cuando = cuando; self.desde = desde; self.muneca = muneca
        }
    }

    /// Lo que se sabe de Apple Salud para un signo. iOS no dice si la persona negó el permiso: solo si ya se le preguntó.
    enum Permiso { case leyendo, noHay, sinPreguntar, preguntado }
    enum Anillo { case ninguno, lejos, conectado }

    /// Lo que resuelve lo que falta, con un toque.
    enum Accion: Equatable { case nada, permiso, anillo, medir, revisar, detalle }

    enum Estado: Equatable {
        case cifra(valor: String, unidad: String, cuando: String)
        case falta(texto: String, accion: Accion)
    }
    struct Signo: Equatable, Identifiable {
        let dato: Dato, nombre: String, estado: Estado, voz: String
        var muneca = false
        var id: String { dato.rawValue }
        var accion: Accion { if case .falta(_, let a) = estado { return a } else { return .detalle } }
    }

    // MARK: Qué lectura vale

    /// Lo que un cuerpo puede marcar. Fuera de aquí es un error del aparato, no un dato.
    static func rango(_ d: Dato) -> ClosedRange<Double> {
        switch d {
        case .ritmo: return 20...250
        case .oxigeno: return 50...100
        case .hrv: return 1...400
        case .temperatura: return 30...45
        case .sueno: return 1...1440
        case .pasos: return 1...200_000
        }
    }
    /// Cuánto puede tener una lectura y seguir en la portada. Los pasos son los de hoy.
    static let dias = 7
    static func vale(_ d: Dato, _ l: Lectura, ahora: Date, cal: Calendar) -> Bool {
        guard l.valor.isFinite, rango(d).contains(l.valor), l.cuando <= ahora.addingTimeInterval(300) else { return false }
        if d == .pasos { return cal.isDate(l.cuando, inSameDayAs: ahora) }
        return ahora.timeIntervalSince(l.cuando) < Double(dias) * 86_400
    }
    /// De varias lecturas (Apple Salud, el anillo en vivo), la más nueva que valga.
    static func mejor(_ d: Dato, _ ls: [Lectura?], ahora: Date, cal: Calendar = .current) -> Lectura? {
        ls.compactMap { $0 }.filter { vale(d, $0, ahora: ahora, cal: cal) }.max { $0.cuando < $1.cuando }
    }

    // MARK: Lo que se ve en cada lugar

    /// - hubo: Apple Salud guarda alguna lectura del último mes, aunque ya no valga para hoy.
    static func signo(_ d: Dato, _ lecturas: [Lectura?], permiso: Permiso, anillo: Anillo, midiendo: Bool = false, hubo: Bool = false,
                      ahora: Date, cal: Calendar = .current) -> Signo {
        if let l = mejor(d, lecturas, ahora: ahora, cal: cal), let c = SaludPortadaReglas.cifra(d, l.valor) {
            let cuando = d == .sueno ? noche(l, ahora: ahora, cal: cal) : hora(l.cuando, ahora: ahora, cal: cal)
            let nombre = l.muneca ? "Temp. muñeca" : c.nombre
            let voz = l.muneca ? "Temperatura de la muñeca al dormir: \(c.valor) grados" : c.voz
            return Signo(dato: d, nombre: nombre, estado: .cifra(valor: c.valor, unidad: c.unidad, cuando: cuando.corto), voz: "\(voz), \(cuando.voz)", muneca: l.muneca)
        }
        let n = nombre(d)
        func falta(_ t: String, _ a: Accion, _ voz: String) -> Signo {
            Signo(dato: d, nombre: n, estado: .falta(texto: t, accion: a), voz: "\(n): \(voz)")
        }
        // El anillo le da a Alma pulso, oxígeno y pasos. Lo demás le llega por Apple Salud.
        let delAnillo = d == .ritmo || d == .oxigeno || d == .pasos
        if midiendo { return falta("Midiendo…", .nada, "el anillo lo está midiendo") }
        switch permiso {
        case .leyendo: return falta("Leyendo…", .nada, "leyendo")
        case .sinPreguntar: return falta("Da permiso", .permiso, "falta el permiso de Apple Salud")
        case .noHay where !delAnillo: return falta("No en este equipo", .nada, "este equipo no tiene Apple Salud")
        case .noHay, .preguntado: break
        }
        if anillo == .conectado, d == .ritmo || d == .oxigeno { return falta("Mídelo ahora", .medir, "sin dato. Tu anillo lo puede medir ahora") }
        if d == .pasos, hubo { return falta("Aún nada hoy", .detalle, "todavía no hay pasos hoy") }
        if hubo { return falta("Sin dato esta semana", .detalle, "sin dato esta semana") }
        if delAnillo, anillo == .ninguno { return falta("Conecta tu anillo", .anillo, "sin dato. Conecta tu anillo") }
        if delAnillo, anillo == .lejos { return falta("Acerca tu anillo", .anillo, "sin dato. Tu anillo no está cerca") }
        return falta(d == .sueno ? "Sin noches en Salud" : "Sin dato en Salud", .revisar, "Alma no lo encuentra en Apple Salud")
    }

    static func nombre(_ d: Dato) -> String {
        switch d {
        case .ritmo: return "Pulso"
        case .oxigeno: return "Oxígeno"
        case .sueno: return "Sueño"
        case .pasos: return "Pasos"
        case .hrv: return "Variabilidad"
        case .temperatura: return "Temperatura"
        }
    }

    /// Qué decir cuando Alma preguntó y Apple Salud no devolvió nada: iOS no avisa si el permiso está apagado.
    static func revisar(_ d: Dato) -> (titulo: String, texto: String) {
        let que: String, la: Bool
        switch d {
        case .ritmo: (que, la) = ("tu pulso", false)
        case .oxigeno: (que, la) = ("tu oxígeno", false)
        case .sueno: (que, la) = ("tu sueño", false)
        case .pasos: (que, la) = ("tus pasos", false)
        case .hrv: (que, la) = ("tu variabilidad", true)
        case .temperatura: (que, la) = ("tu temperatura", true)
        }
        let l = la ? "la" : "lo"
        return ("Alma no ve \(que)",
                "Si tu reloj o la app de tu anillo \(d == .pasos ? "los" : l) mide, revisa dos cosas: que \(d == .pasos ? "los" : l) guarde en Apple Salud, y que Alma pueda leer\(d == .pasos ? "los" : l) (Salud › tu foto › Apps › Alma).")
    }

    // MARK: Cuándo fue

    static func hora(_ d: Date, ahora: Date, cal: Calendar) -> (corto: String, voz: String) {
        let seg = ahora.timeIntervalSince(d)
        if seg < 90 { return ("ahora", "ahora mismo") }
        if seg < 3600 { let m = Int(seg / 60); return ("hace \(m) min", "hace \(m) \(m == 1 ? "minuto" : "minutos")") }
        let h = reloj(d, cal)
        if cal.isDate(d, inSameDayAs: ahora) { return ("hoy \(h)", "hoy a las \(h)") }
        if let ayer = cal.date(byAdding: .day, value: -1, to: ahora), cal.isDate(d, inSameDayAs: ayer) { return ("ayer \(h)", "ayer a las \(h)") }
        let i = max(0, min(6, cal.component(.weekday, from: d) - 1))
        return ("\(["dom", "lun", "mar", "mié", "jue", "vie", "sáb"][i]) \(h)", "el \(["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"][i]) a las \(h)")
    }
    /// La noche: si despertaste hoy, de qué hora a qué hora; si es de antes, cuándo despertaste.
    static func noche(_ l: Lectura, ahora: Date, cal: Calendar) -> (corto: String, voz: String) {
        guard let desde = l.desde, cal.isDate(l.cuando, inSameDayAs: ahora) else { let h = hora(l.cuando, ahora: ahora, cal: cal); return (h.corto, "despertaste \(h.voz)") }
        let a = reloj(desde, cal), b = reloj(l.cuando, cal)
        return ("\(a)–\(b)", "de \(a) a \(b)")
    }
    static func reloj(_ d: Date, _ cal: Calendar) -> String {
        let m = cal.component(.minute, from: d)
        return "\(cal.component(.hour, from: d)):" + (m < 10 ? "0\(m)" : "\(m)")
    }

    // MARK: La última noche

    /// Un tramo dormido, tal como lo guarda Apple Salud, con el aparato que lo midió.
    struct Tramo { let desde: Date, hasta: Date, fuente: String }
    /// Lo que parte una noche de otra, y desde cuánto cuenta como noche y no como siesta (segundos).
    static let corte = 3.0 * 3600, minimoNoche = 3.0 * 3600

    /// La última noche dormida: de un solo aparato (el que más registró), sin contar dos veces lo que se encima. Una siesta de
    /// después no la tapa.
    static func ultimaNoche(_ tramos: [Tramo]) -> Lectura? {
        struct Noche { var desde: Date, hasta: Date, dormido: Double }
        var noches: [Noche] = []
        for (_, lista) in Dictionary(grouping: tramos.filter { $0.hasta > $0.desde }, by: \.fuente) {
            var n: Noche?
            for t in lista.sorted(by: { $0.desde < $1.desde }) {
                guard var a = n, t.desde.timeIntervalSince(a.hasta) < corte else {
                    if let n { noches.append(n) }
                    n = Noche(desde: t.desde, hasta: t.hasta, dormido: t.hasta.timeIntervalSince(t.desde)); continue
                }
                a.dormido += max(0, t.hasta.timeIntervalSince(max(t.desde, a.hasta)))
                a.hasta = max(a.hasta, t.hasta)
                n = a
            }
            if let n { noches.append(n) }
        }
        let largas = noches.filter { $0.dormido >= minimoNoche }, de = largas.isEmpty ? noches : largas
        guard let ultima = de.map(\.hasta).max() else { return nil }
        // Dos aparatos la misma noche: gana el que más registró.
        guard let n = de.filter({ ultima.timeIntervalSince($0.hasta) < corte }).max(by: { $0.dormido < $1.dormido }) else { return nil }
        return Lectura((n.dormido / 60).rounded(), n.hasta, desde: n.desde)
    }

    // MARK: El latido

    /// Una lectura de pulso mueve el punto del pulso solo si es de hace poco; si no, el punto se queda quieto.
    static let latidoVale = 600.0
    static func latido(_ l: Lectura?, ahora: Date) -> Double? {
        guard let l, l.valor.isFinite, rango(.ritmo).contains(l.valor), abs(ahora.timeIntervalSince(l.cuando)) < latidoVale else { return nil }
        return l.valor
    }
}
