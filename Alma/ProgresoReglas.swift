import Foundation

/// Progreso de cada pedido (Juan, 17-dic-2026; eligió B · Línea de tiempo en el banco pv:1CffB5XIVuff5eucGenQFTabm8lMG5d0W):
/// «los círculos que van marcando el tiempo, que los reemplacemos por los círculos de Los Cuatro Fantásticos… que siempre
/// haya un coordinador, alguien que repare, otro que una… Y cada proceso debe tener un botoncito para fijar algo en la
/// Isla… cierro la app y en la Isla se mantiene ese indicador… Si fijo varios procesos, debe haber una rotación…
/// después de una hora sin revisar se quita solo». Hub Decisión 100 (docs/decisiones/100-progreso-de-cada-pedido.md).
///
/// La etapa NO se calcula aquí: la calcula una sola función del Hub (apps-script/progreso.js, progresoEtapa_) y llega en
/// «progreso_lista» con la tabla de etapas, quién de Los 4 hace cada una y la línea de 7 puntos. Aquí solo se lee esa
/// respuesta, se decide qué punto de la línea va hecho, ahora o por venir, qué fijado sigue vivo (comparando la hora con
/// su quitar_en, que pone el Hub), a quién le toca en la rotación (el turno sale de la hora: el mismo de la isla del Hub,
/// js/progreso-isla.js) y qué dice la Actividad en vivo «progreso». Lógica pura, sin iOS: la usan ProgresoVista (la
/// pantalla), IslaActividades (la Actividad) y la extensión de la isla (IslaAlma); se prueba sola (Pruebas/Progreso).
enum ProgresoReglas {

    /// Cada cuánto cambia el fijado que se ve (el mismo ROTAR_MS de js/progreso-isla.js).
    static let rotarCada: TimeInterval = 6
    /// Cuántos fijados caben en la Actividad (los 4 KB de Apple): el Hub deja fijar 5; la isla muestra los 3 primeros vivos.
    static let maxIsla = 3
    /// La tarea de fondo que pone al día la Actividad con la app cerrada (BGAppRefresh; iOS decide cuándo, desde 15 min).
    static let tareaFondo = "com.spacioam.alma.progreso"
    static let fondoCada: TimeInterval = 15 * 60
    /// El orden de Los 4 (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor), el de SesionesReglas.Rol y LosCuatroIsla.
    static let roles = ["coordinador", "buscador", "navegador", "revisor"]
    static func rolIndice(_ r: String) -> Int { roles.firstIndex(of: r) ?? 0 }

    // MARK: - Lo que manda el Hub

    struct Etapa: Equatable {
        var k: String
        var t: String
        var rol: String
        var quien: String
        /// Su lugar en la línea de 7 (0…6).
        var n: Int
        /// curso · desvio · decision · detenido · listo
        var tono: String
        var frase: String
        var hecho: Bool
        var desvio: Bool
    }

    struct Paso: Equatable {
        var k: String
        var t: String
        var ts: Date
        var frase: String
    }

    struct Pedido: Equatable, Identifiable {
        var id: String
        var nombre: String
        var corto: String
        var etapa: Etapa
        var log: [Paso]
        var prs: [String]
        var fijado: Bool
    }

    struct Fijado: Equatable {
        var id: String
        var corto: String
        var etapa: Etapa
        /// nil mientras no llega a «En tu app»; después, la hora en que se quita sola (la pone el Hub).
        var quitarEn: Date?
    }

    struct Lista: Equatable {
        var pedidos: [Pedido]
        var fijados: [Fijado]
        /// Las 7 etapas de la línea (sus k) y de quién es cada etapa (k → rol): la tabla del Hub.
        var linea: [String]
        var rolDe: [String: String]
        var nombreDe: [String: String]
        var max: Int
    }

    private static func texto(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
    private static func numero(_ d: [String: Any], _ k: String) -> Double {
        if let n = d[k] as? NSNumber { let v = n.doubleValue; return v.isFinite ? v : 0 }
        return Double(d[k] as? String ?? "") ?? 0
    }
    private static func fecha(_ ms: Double) -> Date? { ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : nil }

    static func etapa(_ d: [String: Any]?) -> Etapa? {
        guard let d, !texto(d, "k").isEmpty else { return nil }
        let n = Int(max(0, min(6, numero(d, "n"))))
        return Etapa(k: texto(d, "k"), t: texto(d, "t"), rol: roles.contains(texto(d, "rol")) ? texto(d, "rol") : "coordinador",
                     quien: texto(d, "quien"), n: n, tono: texto(d, "tono").isEmpty ? "curso" : texto(d, "tono"),
                     frase: texto(d, "frase"), hecho: d["hecho"] as? Bool ?? false, desvio: d["desvio"] as? Bool ?? false)
    }

    /// La respuesta de «progreso_lista» (o nil si no sirve).
    static func leer(_ j: [String: Any]?) -> Lista? {
        guard let j, j["ok"] as? Bool == true else { return nil }
        let peds: [Pedido] = (j["pedidos"] as? [[String: Any]] ?? []).compactMap { p in
            guard let e = etapa(p["etapa"] as? [String: Any]), !texto(p, "id").isEmpty else { return nil }
            let log: [Paso] = (p["log"] as? [[String: Any]] ?? []).compactMap { x in
                guard let ts = fecha(numero(x, "ts")) else { return nil }
                return Paso(k: texto(x, "k"), t: texto(x, "t"), ts: ts, frase: texto(x, "frase"))
            }
            return Pedido(id: texto(p, "id"), nombre: texto(p, "nombre"), corto: texto(p, "corto"), etapa: e, log: log,
                          prs: (p["prs"] as? [String] ?? []).filter { $0.hasPrefix("https://github.com/") }, fijado: p["fijado"] as? Bool ?? false)
        }
        let fij: [Fijado] = (j["fijados"] as? [[String: Any]] ?? []).compactMap { f in
            guard let e = etapa(f["etapa"] as? [String: Any]), !texto(f, "id").isEmpty else { return nil }
            return Fijado(id: texto(f, "id"), corto: texto(f, "corto"), etapa: e, quitarEn: fecha(numero(f, "quitar_en")))
        }
        var rolDe: [String: String] = [:], nombreDe: [String: String] = [:]
        for x in j["etapas"] as? [[String: Any]] ?? [] { rolDe[texto(x, "k")] = texto(x, "rol"); nombreDe[texto(x, "k")] = texto(x, "t") }
        let linea = (j["linea"] as? [String] ?? []).prefix(7)
        return Lista(pedidos: peds, fijados: fij, linea: Array(linea), rolDe: rolDe, nombreDe: nombreDe, max: Int(numero(j, "max")))
    }

    // MARK: - Los fijados en la isla

    /// Los que siguen: sin hora de quitarse, o todavía antes de esa hora.
    static func vivos(_ f: [Fijado], ahora: Date) -> [Fijado] { f.filter { $0.quitarEn.map { ahora < $0 } ?? true } }

    /// A cuál le toca ahora (el mismo turno en el Hub y en la app: la hora entre rotarCada).
    static func turno(_ n: Int, ahora: Date) -> Int {
        guard n > 0 else { return 0 }
        let t = Int((ahora.timeIntervalSince1970 / rotarCada).rounded(.down))
        return ((t % n) + n) % n
    }

    /// Lo corto que viaja en la Actividad (cabe de sobra en 4 KB).
    struct Isla: Codable, Hashable {
        struct Item: Codable, Hashable {
            var id: String
            var corto: String
            var etapa: String
            var quien: String
            var rol: Int
            var n: Int
            var tono: String
            var hecho: Bool
            var desvio: Bool
        }
        var items: [Item]
        var turno: Int
        /// De quién es cada punto de la línea (índice de Los 4), tal como lo manda el Hub (ProgresoReglas.lineaRoles).
        var linea: [Int]
        var actual: Item? { items.isEmpty ? nil : items[min(max(0, turno), items.count - 1)] }
        func rol(_ i: Int) -> Int { i >= 0 && i < linea.count ? max(0, min(3, linea[i])) : 0 }
    }

    /// Los roles de los 7 puntos (índices de Los 4) desde la tabla del Hub: «linea» y el rol de cada etapa.
    static func lineaRoles(_ l: Lista) -> [Int] { l.linea.map { rolIndice(l.rolDe[$0] ?? "") } }

    /// La Actividad «progreso» de los fijados vivos, o nil si no queda ninguno (entonces se termina). color: el color de
    /// punto de cada uno de Los 4 por su índice (LosCuatroIsla.colores); linea: lineaRoles de la última lista.
    static func actividad(_ f: [Fijado], ahora: Date, linea: [Int], color: (Int) -> UInt32) -> ActividadReglas.Estado? {
        let l = Array(vivos(f, ahora: ahora).prefix(maxIsla))
        guard !l.isEmpty else { return nil }
        let k = turno(l.count, ahora: ahora), x = l[k], rol = rolIndice(x.etapa.rol)
        let items = l.map { Isla.Item(id: $0.id, corto: ActividadReglas.limpio($0.corto, max: 24), etapa: ActividadReglas.limpio($0.etapa.t, max: 24),
                                      quien: $0.etapa.quien, rol: rolIndice($0.etapa.rol), n: $0.etapa.n, tono: $0.etapa.tono,
                                      hecho: $0.etapa.hecho, desvio: $0.etapa.desvio) }
        var e = ActividadReglas.Estado(titulo: ActividadReglas.limpio(x.corto, max: ActividadReglas.tituloMax),
                                       linea: ActividadReglas.limpio("\(x.etapa.quien) · \(x.etapa.t)" + (l.count > 1 ? "  \(k + 1)/\(l.count)" : "")),
                                       color: color(rol))
        e.hechos = x.etapa.n
        e.total = 6
        e.listo = l.allSatisfy { $0.etapa.hecho }
        e.teToca = x.etapa.tono == "decision"
        e.enlace = enlace(id: x.id)
        e.progreso = Isla(items: items, turno: k, linea: linea)
        return e
    }

    // MARK: - La línea (7 puntos)

    enum Punto: Equatable {
        /// Ya pasó: el mini universo pequeño y quieto del que la hizo.
        case hecho
        /// El que trabaja ahora: grande y moviéndose (en el lazo de abajo si es un desvío).
        case ahora
        /// Por venir: un aro tenue del color de quien la hará.
        case futuro
    }

    /// Cómo va cada uno de los 7 puntos (como alma/progreso.html). En un desvío el punto de su lugar queda por venir y el que
    /// trabaja va abajo, en el lazo ámbar (lo dibuja quien llama con `abajo`).
    static func puntos(n: Int, hecho: Bool, desvio: Bool) -> [Punto] {
        let m = max(0, min(6, n))
        return (0 ..< 7).map { i in
            if hecho { return i == 6 ? .ahora : .hecho }
            if i < m { return .hecho }
            if i == m && !desvio { return .ahora }
            return .futuro
        }
    }

    // MARK: - Enlaces

    static let pantalla = "alma://progreso"
    static func enlace(id: String) -> String {
        var c = URLComponents(string: pantalla)
        if id.range(of: "^[A-Za-z0-9:_-]{3,40}$", options: .regularExpression) != nil { c?.queryItems = [URLQueryItem(name: "id", value: id)] }
        return c?.string ?? pantalla
    }
    static func esPantalla(_ u: URL) -> Bool { u.scheme?.lowercased() == "alma" && u.host?.lowercased() == "progreso" }
    static func idDe(_ u: URL) -> String? {
        guard esPantalla(u) else { return nil }
        let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value ?? ""
        return v.range(of: "^[A-Za-z0-9:_-]{3,40}$", options: .regularExpression) != nil ? v : nil
    }

    /// Tocar un fijado: si ya está en tu app, se quita («visto»); si no, se abre su línea.
    enum Toque: Equatable { case visto(String), abrir(String) }
    static func toque(_ f: Fijado) -> Toque { f.etapa.hecho ? .visto(f.id) : .abrir(f.id) }
}
