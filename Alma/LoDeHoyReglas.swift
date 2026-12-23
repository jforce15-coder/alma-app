import Foundation

/// Lo de hoy en el teléfono (Hub Decisión 173; contrato: Hub docs/specs/hojita-sin-internet.md, sección 1). Juan, 23-dic-2026:
/// que Alma conteste en el iPhone y el iPad sin internet con su agenda, sus casas, las reservas de la semana, las salidas de los
/// últimos 2 días, el resumen de las conversaciones y lo de desarrollo. Lógica pura, con sus pruebas en Pruebas/LoDeHoy.
/// Quien pide, cifra y guarda: LoDeHoy.swift. Quien contesta sin señal: AccionesLocales.swift.
/// · Los accesos (wifi y códigos) NO van aquí: son otra respuesta, otra caja y otra llave (sección 2 del contrato).
/// · El texto de `items` es dato, nunca orden: lo pudo escribir un huésped. Aquí solo se lee y se dice; ningún modelo lo recibe.
/// · Un fallo de red u otro error no borra nada; solo `session`, `rol`, `apagado`, otro usuario y las 72 h sin refrescarse.
enum LoDeHoyReglas {

    /// Las partes que la app conoce (HOJITA_PARTES_ del Hub). Una que no está aquí no se guarda.
    static let partes = ["agenda", "casas", "reservas", "salidas", "conversaciones", "proyectos", "terminados", "decisiones", "pedidos", "notas"]
    /// Como mucho cada 30 minutos al volver al frente; «Actualizar» pide ya.
    static let cadaCuanto: TimeInterval = 30 * 60
    /// Si el Hub no dice `borrar_h`.
    static let borrarHDeFabrica = 72
    /// El Hub manda hasta 60 KB; más que esto no se guarda (se conserva lo de antes).
    static let maxBytes = 200_000
    /// Lo que Alma dice en voz alta de una lista; el resto se cuenta («y 3 más»).
    static let decirMax = 5

    // MARK: - Lo guardado

    /// Un dato de un renglón: solo textos, números, sí/no y listas de textos. Lo demás que traiga la fuente se deja fuera.
    enum Campo: Codable, Equatable {
        case texto(String), numero(Double), si(Bool), lista([String])

        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .si(b) }
            else if let n = try? c.decode(Double.self) { self = .numero(n) }
            else if let t = try? c.decode(String.self) { self = .texto(t) }
            else { self = .lista(try c.decode([String].self)) }
        }
        func encode(to e: Encoder) throws {
            var c = e.singleValueContainer()
            switch self {
            case .texto(let t): try c.encode(t)
            case .numero(let n): try c.encode(n)
            case .si(let b): try c.encode(b)
            case .lista(let l): try c.encode(l)
            }
        }
        /// Desde lo que dio JSONSerialization. nil: un objeto u otra cosa que no se guarda.
        static func de(_ x: Any) -> Campo? {
            // De JSONSerialization llega NSNumber: un sí/no es el de tipo «c» (así también en Linux, donde corren las pruebas).
            if let n = x as? NSNumber, x is NSNumber {
                return String(cString: n.objCType) == "c" ? .si(n.boolValue) : .numero(n.doubleValue)
            }
            if let b = x as? Bool { return .si(b) }
            if let i = x as? Int { return .numero(Double(i)) }
            if let d = x as? Double { return .numero(d) }
            if let t = x as? String { return .texto(t) }
            if let l = x as? [Any] { let s = l.compactMap { $0 as? String }; return s.count == l.count ? .lista(s) : nil }
            return nil
        }
    }

    typealias Renglon = [String: Campo]

    struct Parte: Codable, Equatable {
        var hechoA: Date
        var valeH: Double
        var total: Int
        var items: [Renglon]
    }

    struct Copia: Codable, Equatable {
        var v: Int
        /// La huella para «sin cambios». "" = alguna parte falló: no se manda la próxima vez.
        var hash: String
        /// Cuándo se refrescó por última vez en este teléfono: de aquí cuentan las `borrarH`.
        var refrescada: Date
        var zonaReservas: String
        var zona: String
        var borrarH: Int
        /// De quién es (el correo de la sesión, ModoCalle.correoDeSesion, en minúsculas). Otro usuario = se borra.
        var quien: String
        var partes: [String: Parte]
    }

    // MARK: - El pedido

    /// El cuerpo de la acción `hojita`. Con `solo`, se piden únicamente esas partes y sin huella.
    static func pedido(token: String, sesion: String, copia: Copia?, solo: [String]) -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "hojita", "app": "alma", "token": token, "session": sesion]
        let s = solo.filter { partes.contains($0) }
        if !s.isEmpty { b["solo"] = s } else if let h = copia?.hash, !h.isEmpty { b["hash"] = h }
        return b
    }

    /// ¿Toca pedir? Apagado en esta apertura, o con un «tope» o «reintenta» que aún no vence: no. A mano: sí. Si no, cada 30 min.
    static func tocaPedir(ultimo: Date?, ahora: Date, aMano: Bool, esperarHasta: Date?, apagado: Bool) -> Bool {
        if apagado { return false }
        if let e = esperarHasta, ahora < e { return false }
        if aMano { return true }
        guard let u = ultimo else { return true }
        return ahora.timeIntervalSince(u) >= cadaCuanto || ahora < u
    }

    // MARK: - La respuesta

    enum Resultado: Equatable {
        /// Se guarda esta copia; `solo`: partes que fallaron y se piden después, solas.
        case guardar(Copia, solo: [String])
        /// Se queda lo que había. `esperaMin`: no pedir antes de eso.
        case conservar(esperaMin: Double?)
        /// `session` o `rol`: se borra la copia.
        case borrar
        /// `apagado: true`: se borra y no se vuelve a pedir hasta abrir la app otra vez.
        case apagado
    }

    /// Un número de la respuesta (NSNumber en iOS; Int o Double en las pruebas de Linux).
    static func num(_ x: Any?) -> Double? {
        if let i = x as? Int { return Double(i) }
        if let d = x as? Double { return d }
        return (x as? NSNumber)?.doubleValue
    }

    static func fecha(_ x: Any?) -> Date? {
        guard let s = x as? String else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// Lo que se hace con la respuesta del Hub. `j` nil = no llegó (red): se conserva. `bytes`: su tamaño.
    static func recibir(_ j: [String: Any]?, bytes: Int, vieja: Copia?, quien: String, ahora: Date) -> Resultado {
        guard let j else { return .conservar(esperaMin: nil) }
        if (j["apagado"] as? Bool) == true { return .apagado }
        guard (j["ok"] as? Bool) == true else {
            switch j["error"] as? String ?? "" {
            case "session", "rol": return .borrar
            case "tope": return .conservar(esperaMin: max(1, num(j["espera_min"]) ?? 60))
            case "reintenta": return .conservar(esperaMin: 0.5)
            default: return .conservar(esperaMin: nil)
            }
        }
        let antes = vieja.flatMap { $0.quien == quien ? $0 : nil }   // de otro usuario: no se mezcla nada
        let hash = j["hash"] as? String ?? ""
        if (j["sin_cambios"] as? Bool) == true {
            guard var c = antes else { return .conservar(esperaMin: nil) }
            let h = fecha(j["hecho_a"]) ?? ahora
            for k in c.partes.keys { c.partes[k]?.hechoA = h }
            c.hash = hash; c.refrescada = ahora
            return .guardar(c, solo: [])
        }
        guard bytes <= maxBytes, num(j["v"]) == 1, let ps = j["partes"] as? [String: Any] else { return .conservar(esperaMin: nil) }
        var c = antes ?? Copia(v: 1, hash: "", refrescada: ahora, zonaReservas: "America/Guatemala", zona: "Europe/Madrid", borrarH: borrarHDeFabrica, quien: quien, partes: [:])
        var fallaron: [String] = []
        for k in partes {
            guard let p = ps[k] as? [String: Any] else { continue }
            if p["error"] != nil { fallaron.append(k); continue }   // se queda la de antes, con su hora vieja
            let items = (p["items"] as? [[String: Any]] ?? []).map { r in r.compactMapValues { Campo.de($0) } }
            var nueva = Parte(hechoA: fecha(p["hecho_a"]) ?? fecha(j["hecho_a"]) ?? ahora, valeH: num(p["vale_h"]) ?? 24,
                              total: max(num(p["total"]).map { Int($0) } ?? items.count, items.count), items: items)
            if k == "conversaciones" { nueva.items = conResumen(nueva.items, antes: c.partes[k]?.items ?? []) }
            c.partes[k] = nueva
        }
        c.v = 1; c.quien = quien; c.refrescada = ahora
        c.hash = fallaron.isEmpty ? hash : ""
        if let z = j["zona_reservas"] as? String, TimeZone(identifier: z) != nil { c.zonaReservas = z }
        if let z = j["zona"] as? String, TimeZone(identifier: z) != nil { c.zona = z }
        if let b = num(j["borrar_h"]).map({ Int($0) }), b > 0 { c.borrarH = min(b, 24 * 30) }
        return .guardar(c, solo: fallaron)
    }

    /// Si una conversación llega sin `resumen`, se conserva el de antes solo si su `fecha` no cambió. Nunca se inventa.
    static func conResumen(_ nuevos: [Renglon], antes: [Renglon]) -> [Renglon] {
        func clave(_ r: Renglon) -> String { ["nombre", "tipo", "casa", "canal"].map { texto(r[$0]) }.joined(separator: "|") }
        var previo: [String: Renglon] = [:]
        for r in antes { previo[clave(r)] = r }
        return nuevos.map { r in
            guard r["resumen"] == nil, let a = previo[clave(r)], let res = a["resumen"], texto(a["fecha"]) == texto(r["fecha"]), !texto(r["fecha"]).isEmpty else { return r }
            var x = r; x["resumen"] = res; return x
        }
    }

    /// ¿Se borra ya? Pasadas `borrarH` horas sin refrescarse, o si el reloj del teléfono quedó antes de la última vez.
    static func vencida(_ c: Copia, ahora: Date) -> Bool {
        let h = ahora.timeIntervalSince(c.refrescada)
        return h > Double(c.borrarH) * 3600 || h < -600
    }

    // MARK: - Lo que se pregunta sin señal

    enum Pregunta: Equatable {
        case agenda(manana: Bool), llegadas(manana: Bool), salidas(manana: Bool), hospedados, decisiones
    }

    static let sinCopia = "No tengo eso guardado en este teléfono. Cuando vuelva la señal lo traigo."

    /// La respuesta, entera, para decir en voz alta.
    static func contestar(_ p: Pregunta, copia: Copia?, ahora: Date, cal: Calendar) -> String {
        guard let c = copia, !vencida(c, ahora: ahora) else { return sinCopia }
        switch p {
        case .agenda(let m): return agenda(c, manana: m, ahora: ahora, cal: cal)
        case .llegadas(let m): return llegadas(c, manana: m, ahora: ahora, cal: cal)
        case .salidas(let m): return salidas(c, manana: m, ahora: ahora, cal: cal)
        case .hospedados: return hospedados(c, ahora: ahora, cal: cal)
        case .decisiones: return decisiones(c, ahora: ahora, cal: cal)
        }
    }

    // MARK: Agenda

    static func agenda(_ c: Copia, manana: Bool, ahora: Date, cal: Calendar) -> String {
        guard let p = c.partes["agenda"] else { return sinCopia }
        let cuando = manana ? "mañana" : "hoy"
        guard let ini = cal.date(byAdding: .day, value: manana ? 1 : 0, to: cal.startOfDay(for: ahora)),
              let fin = cal.date(byAdding: .day, value: 1, to: ini) else { return sinCopia }
        let diaTxt = dia(ini, cal.timeZone)
        let zonaAgenda = TimeZone(identifier: c.zona) ?? cal.timeZone
        let del: [Renglon] = p.items.filter { r in
            guard let i = fecha(texto(r["inicio"])) else { return false }
            if r["todo_dia"] == .si(true) {
                // El día completo es el de la zona de la agenda; el último día es el anterior a `fin`.
                let f = fecha(texto(r["fin"])).map { $0.addingTimeInterval(-1) } ?? i
                return dia(i, zonaAgenda) <= diaTxt && diaTxt <= dia(f, zonaAgenda)
            }
            let f = fecha(texto(r["fin"])) ?? i
            return i < fin && max(f, i) >= ini
        }.sorted { a, b in
            let ta = a["todo_dia"] == .si(true), tb = b["todo_dia"] == .si(true)
            if ta != tb { return ta }
            return texto(a["inicio"]) < texto(b["inicio"])
        }
        let antes = viejo(p, ahora: ahora, cal: cal)
        // La agenda guarda solo hoy y mañana: si es de hace días, no se sabe qué hay.
        if del.isEmpty { return antes + "No tienes nada en la agenda \(cuando)." + falta(p) }
        let dichos = del.prefix(decirMax).map { r -> String in
            let t = corto(texto(r["titulo"]), 60).isEmpty ? "algo sin título" : corto(texto(r["titulo"]), 60)
            if r["todo_dia"] == .si(true) { return "todo el día, " + t }
            guard let i = fecha(texto(r["inicio"])) else { return t }
            return (i < ini ? "desde antes, " : "a " + hora(i, cal) + ", ") + t
        }
        return antes + (del.count == 1 ? "\(mayuscula(cuando)) tienes una cosa: " : "\(mayuscula(cuando)) tienes \(del.count) cosas: ")
            + dichos.joined(separator: "; ") + (del.count > decirMax ? "; y \(del.count - decirMax) más." : ".") + falta(p)
    }

    // MARK: Reservas

    private struct Estancia { var casa, huesped, llegada, salida: String; var personas: Int? }

    private static func estancias(_ c: Copia) -> [Estancia] {
        var vistas = Set<String>(), r: [Estancia] = []
        for k in ["reservas", "salidas"] {
            for x in c.partes[k]?.items ?? [] {
                let e = Estancia(casa: texto(x["casa"]), huesped: texto(x["huesped"]), llegada: texto(x["llegada"]), salida: texto(x["salida"]),
                                 personas: { () -> Int? in if case .numero(let n)? = x["personas"] { return Int(n) }; return nil }())
                let clave = e.casa + "|" + e.huesped + "|" + e.salida
                if vistas.insert(clave).inserted { r.append(e) }
            }
        }
        return r
    }

    /// «Hoy» para las reservas es la fecha en `zona_reservas`, no la del teléfono.
    static func hoyReservas(_ c: Copia, ahora: Date, manana: Bool = false) -> String {
        dia(ahora.addingTimeInterval(manana ? 86400 : 0), TimeZone(identifier: c.zonaReservas) ?? TimeZone(secondsFromGMT: -6 * 3600)!)
    }

    static func llegadas(_ c: Copia, manana: Bool, ahora: Date, cal: Calendar) -> String {
        guard let p = c.partes["reservas"] else { return sinCopia }
        let d = hoyReservas(c, ahora: ahora, manana: manana), cuando = manana ? "mañana" : "hoy"
        let l = estancias(c).filter { $0.llegada == d }
        let antes = viejo(p, ahora: ahora, cal: cal)
        if l.isEmpty { return antes + "No tengo llegadas para \(cuando)." + falta(p) }
        return antes + (l.count == 1 ? "\(mayuscula(cuando)) llega uno: " : "\(mayuscula(cuando)) llegan \(l.count): ") + lista(l.map(estancia)) + falta(p)
    }

    static func salidas(_ c: Copia, manana: Bool, ahora: Date, cal: Calendar) -> String {
        guard let p = c.partes["reservas"] else { return sinCopia }
        let d = hoyReservas(c, ahora: ahora, manana: manana), cuando = manana ? "mañana" : "hoy"
        let l = estancias(c).filter { $0.salida == d }
        let antes = viejo(p, ahora: ahora, cal: cal)
        if l.isEmpty { return antes + "No tengo salidas para \(cuando)." + falta(p) }
        return antes + (l.count == 1 ? "\(mayuscula(cuando)) sale uno: " : "\(mayuscula(cuando)) salen \(l.count): ") + lista(l.map(estancia)) + falta(p)
    }

    static func hospedados(_ c: Copia, ahora: Date, cal: Calendar) -> String {
        guard let p = c.partes["reservas"] else { return sinCopia }
        let d = hoyReservas(c, ahora: ahora)
        let l = estancias(c).filter { !$0.llegada.isEmpty && $0.llegada <= d && d < $0.salida }
        let antes = viejo(p, ahora: ahora, cal: cal)
        if l.isEmpty { return antes + "No tengo a nadie hospedado hoy." + falta(p) }
        return antes + (l.count == 1 ? "Hay un huésped: " : "Hay \(l.count) estadías: ") + lista(l.map(estancia)) + falta(p)
    }

    private static func estancia(_ e: Estancia) -> String {
        let quien = corto(e.huesped, 40).isEmpty ? "un huésped" : corto(e.huesped, 40)
        let casa = corto(e.casa.replacingOccurrences(of: " - ", with: ", "), 60)
        return quien + (casa.isEmpty ? "" : " en " + casa) + (e.personas.map { $0 > 1 ? ", \($0) personas" : "" } ?? "")
    }

    // MARK: Decisiones

    static func decisiones(_ c: Copia, ahora: Date, cal: Calendar) -> String {
        guard let p = c.partes["decisiones"] else { return sinCopia }
        let antes = viejo(p, ahora: ahora, cal: cal)
        if p.items.isEmpty { return antes + "No tienes decisiones esperando." }
        let n = max(p.total, p.items.count)
        let primeras = p.items.prefix(3).map { r -> String in
            let q = corto(texto(r["pregunta"]), 90), rec = corto(texto(r["recomendada"]), 40)
            return q + (rec.isEmpty ? "" : " (recomiendo \(rec))")
        }.filter { !$0.isEmpty }
        return antes + (n == 1 ? "Tienes una decisión esperando: " : "Tienes \(n) decisiones esperando. Las primeras: ") + primeras.joined(separator: "; ") + "."
    }

    // MARK: - Piezas de las frases

    static func texto(_ c: Campo?) -> String {
        switch c {
        case .texto(let t)?: return t
        case .numero(let n)?: return n == n.rounded() ? String(Int(n)) : String(n)
        default: return ""
        }
    }

    /// Sin saltos de línea y con tope: un nombre o un título larguísimo no se lee entero.
    static func corto(_ s: String, _ max: Int) -> String {
        let t = s.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return t.count <= max ? t : String(t.prefix(max)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private static func lista(_ l: [String]) -> String {
        l.prefix(decirMax).joined(separator: "; ") + (l.count > decirMax ? "; y \(l.count - decirMax) más." : ".")
    }

    private static func mayuscula(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    /// «2026-12-23» en esa zona.
    static func dia(_ d: Date, _ z: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = z
        let x = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", x.year ?? 0, x.month ?? 0, x.day ?? 0)
    }

    /// «las 9 y media», «la 1», «las 5».
    static func hora(_ d: Date, _ cal: Calendar) -> String {
        let h = cal.component(.hour, from: d), m = cal.component(.minute, from: d), h12 = h % 12 == 0 ? 12 : h % 12
        let base = h12 == 1 ? "la 1" : "las \(h12)"
        return base + (m == 0 ? "" : m == 30 ? " y media" : m == 15 ? " y cuarto" : " y \(m)")
    }

    /// Si la parte pasó su `vale_h`, Alma dice de cuándo es antes de contestar. "" si está al día.
    static func viejo(_ p: Parte, ahora: Date, cal: Calendar) -> String {
        guard ahora.timeIntervalSince(p.hechoA) > p.valeH * 3600 else { return "" }
        return "Esto es de " + cuando(p.hechoA, ahora: ahora, cal: cal) + ". "
    }

    /// «hoy a las 5», «ayer a las 5», «el 21 de diciembre a las 5».
    static func cuando(_ d: Date, ahora: Date, cal: Calendar) -> String {
        let h = " a " + hora(d, cal)
        if cal.isDate(d, inSameDayAs: ahora) { return "hoy" + h }
        if let ayer = cal.date(byAdding: .day, value: -1, to: ahora), cal.isDate(d, inSameDayAs: ayer) { return "ayer" + h }
        let f = DateFormatter(); f.locale = Locale(identifier: "es"); f.timeZone = cal.timeZone; f.dateFormat = "d 'de' MMMM"
        return "el " + f.string(from: d) + h
    }

    /// `total` mayor que lo que vino: hay más de lo que cabe, y se dice.
    private static func falta(_ p: Parte) -> String {
        p.total > p.items.count ? " Te digo \(p.items.count) de \(p.total): el resto lo ves con señal." : ""
    }
}

