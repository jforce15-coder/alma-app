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
/// js/progreso-isla.js) y qué dice la Actividad en vivo «progreso». Por secciones (Juan, 18-dic-2026; Hub Decisión 143): el Hub
/// manda la sección (trabajando · cola · decision · frenada · lista), el lugar, el turno y lo que se puede hacer ahí mismo;
/// aquí se filtra, se cuenta y se arma lo que se manda al decidir (ProgresoReglas.cuerpo). Lógica pura, sin iOS: la usan ProgresoVista (la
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

    /// Lo que Juan puede hacer ahí mismo con un pedido que lo espera o está frenado (Hub progresoAccion_, Decisión 143). Se
    /// contesta por los caminos que ya existen: pruebaElegir, pendienteResponder (pj: o mp:) y pendienteResolver.
    struct Accion: Equatable {
        struct Grupo: Equatable {
            var grupo: String
            var titulo: String
            var opciones: [(k: String, t: String)]
            static func == (a: Grupo, b: Grupo) -> Bool { a.grupo == b.grupo && a.titulo == b.titulo && a.opciones.map { $0.k } == b.opciones.map { $0.k } && a.opciones.map { $0.t } == b.opciones.map { $0.t } }
        }
        /// elegir · opciones · texto · hecho · esfera · reintentar
        var tipo: String
        var pregunta: String
        var porque: String
        var grupos: [Grupo]
        var opciones: [String]
        var recomendada: String
        var id: String
        var proyectoId: String
        var prueba: String
        var pasos: [String]
        var url: String
        /// Cuántas preguntas quedan (opciones): al contestar una, la hoja trae la siguiente.
        var quedan: Int = 1
    }

    struct Pedido: Equatable, Identifiable {
        var id: String
        var nombre: String
        var corto: String
        var etapa: Etapa
        var log: [Paso]
        /// Los cambios de GitHub: solo llegan al reporte «Cambios por pedido» (Hub, cambios: true); la pantalla no los muestra.
        var prs: [String]
        var fijado: Bool
        /// La sección (Hub progresoGrupo_): trabajando · cola · decision · frenada · lista.
        var grupo: String = "trabajando"
        /// El lugar de lo que trabaja (1, 2, 3…) y el turno de la cola (1 = entra al siguiente lugar libre); 0 si no aplica.
        var lugar: Int = 0
        var turno: Int = 0
        /// Por qué está frenada.
        var motivo: String = ""
        var accion: Accion? = nil
        /// Un trámite de Los 4 («tr:…», Hub Decisión 124): sus pasos con su estado, su rol y su porqué. nil en los demás.
        var tramite: Tramite? = nil
    }

    // MARK: - La línea del trámite (Hub Decisión 124; Juan, 29-dic-2026, banco «Trámite en la isla»)

    /// Juan eligió la B · Línea de pasos (antes, el 18-dic, la píldora): en la pantalla bloqueada, los pasos con sus palabras
    /// (renglonesTramite) en vez de la barra. Donde solo caben puntos, el MISMO estilo de la línea de Progreso: un punto por
    /// paso (no los 7 de un pedido), el mini universo del de Los 4 que lo hace, el que trabaja grande, lila = te toca a ti,
    /// rojo = atorado, aro tenue = por venir. El estado, el rol y cuál trabaja ahora los decide el Hub
    /// (tramiteVista_, tramitePasoRol_ y progresoTramiteTrabaja_); aquí solo se leen. Este lector vive aquí y no en
    /// TramiteReglas porque la extensión de la isla compila ProgresoReglas y no TramiteReglas; lo que solo usa la app
    /// (abrir la página, «Ya lo hice», el texto del estado) sigue en TramiteReglas.
    struct PasoTramite: Equatable {
        var t: String
        /// los4 · te_toca · listo · atorado
        var estado: String
        var previo: Bool
        /// El de Los 4 que lo hace (índice: rolIndice).
        var rol: Int
        var porque: String
        /// El que trabaja ahora (lo marca el Hub).
        var trabaja: Bool = false
    }
    struct Tramite: Equatable {
        var pedido: String
        var pasos: [PasoTramite]
        /// El paso que le toca a Juan (para «Ya lo hice») y la página donde se hace.
        var teToca: Int? = nil
        var abrir: String = ""
    }
    /// Un paso en la Actividad en vivo: una letra (l listo · w trabaja ahora · 4 Los 4 por venir · t te toca · a atorado)
    /// y el rol. t es el paso en pocas palabras (34 letras, lo corta el Hub): solo va el del trámite que se ve, porque la
    /// Actividad pesa poco (4 KB de Apple). Opcional: con un Hub o una Actividad de antes no llega y se ven los puntos.
    struct PasoIsla: Codable, Hashable {
        var e: String
        var r: Int
        var t: String? = nil
    }
    static let pasosIslaMax = 8
    static let pasoTextoMax = 34

    /// Un renglón de la lista de pasos en la pantalla bloqueada: su punto, sus palabras y si es el de ahora.
    struct RenglonTramite: Equatable {
        var punto: PuntoTramite
        var texto: String
        var ahora: Bool
    }
    /// Cuántos pasos caben en la tarjeta (Apple la corta a 160 pt): 4, o 2 si abajo va su botón.
    static func renglonesMax(conBoton: Bool) -> Int { conBoton ? 2 : 4 }
    /// Los pasos que se leen en la tarjeta, siempre con el de ahora y, si cabe, el de antes. Vacío si falta alguna palabra.
    static func renglonesTramite(_ p: [PasoIsla], max m: Int) -> [RenglonTramite] {
        guard m > 0, !p.isEmpty, p.allSatisfy({ !($0.t ?? "").isEmpty }) else { return [] }
        let k = p.firstIndex { $0.e != "l" } ?? p.count - 1
        let desde = Swift.max(0, Swift.min(p.count - m, k - (m > 2 ? 1 : 0))), q = puntosTramite(p)
        return (desde ..< Swift.min(p.count, desde + m)).map { RenglonTramite(punto: q[$0], texto: p[$0].t ?? "", ahora: $0 == k && p[$0].e != "l") }
    }
    /// El rojo de «Atorado» y el lila de «Te toca a ti» (los de alma/progreso.html: --mal y --lila).
    static let rojo: UInt32 = 0xB03A2E
    static let lila: UInt32 = 0x5E4B8B
    /// El verde de «Listo» (--ok).
    static let ok: UInt32 = 0x3D6B52
    static let letraDe = ["listo": "l", "los4": "4", "te_toca": "t", "atorado": "a"]

    enum PuntoTramite: Equatable {
        /// Ya pasó: el mini universo chico y quieto de quien lo hizo.
        case hecho(Int)
        /// El que trabaja: grande (y moviéndose en la app).
        case ahora(Int)
        /// Te toca a ti: lila.
        case teToca
        /// Atorado: rojo con su aro.
        case atorado
        /// Por venir: aro tenue del color de quien lo hará.
        case futuro(Int)
    }
    /// LA FUNCIÓN ÚNICA que pasa la línea del trámite a puntos (la isla, la Actividad y la pantalla). Cuál trabaja lo dice
    /// el Hub con la letra «w»: aquí no se calcula.
    static func puntosTramite(_ p: [PasoIsla]) -> [PuntoTramite] {
        p.map { x in
            let r = max(0, min(3, x.r))
            switch x.e {
            case "l": return .hecho(r)
            case "w": return .ahora(r)
            case "t": return .teToca
            case "a": return .atorado
            default: return .futuro(r)
            }
        }
    }
    /// Los pasos de la hoja, en la forma de la isla (para dibujarlos con la misma función).
    static func pasosIsla(_ t: Tramite) -> [PasoIsla] { t.pasos.map { PasoIsla(e: $0.trabaja ? "w" : letraDe[$0.estado] ?? "4", r: $0.rol) } }
    /// El número chico de la isla: «3/7» en un pedido, «2/5» en un trámite (sus pasos de verdad).
    static func marcador(hechos: Int, total: Int, tramite: Bool) -> String {
        guard tramite, total > 0 else { return "\(min(7, hechos + 1))/7" }
        return "\(min(total, hechos + 1))/\(total)"
    }
    /// El trámite que se ve en la isla está atorado (la isla lo pinta en rojo y su botón dice «Ver qué se atoró»).
    static func atorado(_ e: ActividadReglas.Estado) -> Bool {
        guard let it = e.progreso?.actual, !(it.pasos ?? []).isEmpty else { return false }
        return it.tono == "detenido"
    }
    static func actividadDeTramite(_ e: ActividadReglas.Estado) -> Bool { !(e.progreso?.actual?.pasos ?? []).isEmpty }
    static func tramite(_ d: [String: Any]?) -> Tramite? {
        guard let d, !texto(d, "pedido").isEmpty else { return nil }
        // Todos los pasos (el Hub guarda como mucho 10) y en su lugar: un estado que no se conoce va como «Los 4», así el
        // índice del paso que te toca sigue siendo el del Hub.
        let ps: [PasoTramite] = (d["pasos"] as? [[String: Any]] ?? []).map { x in
            let e = texto(x, "estado")
            return PasoTramite(t: texto(x, "t"), estado: letraDe[e] != nil ? e : "los4", previo: x["previo"] as? Bool ?? false,
                               rol: rolIndice(texto(x, "rol")), porque: texto(x, "porque"), trabaja: x["trabaja"] as? Bool ?? false)
        }
        guard !ps.isEmpty else { return nil }
        var tt: Int? = nil, abrir = ""
        if let x = d["te_toca"] as? [String: Any] {
            let i = Int(numero(x, "i"))
            if i >= 0, i < ps.count { tt = i }
            let u = texto(x, "abrir"); if u.hasPrefix("https://") { abrir = u }
        }
        return Tramite(pedido: texto(d, "pedido"), pasos: ps, teToca: tt, abrir: abrir)
    }

    struct Fijado: Equatable {
        var id: String
        var corto: String
        var etapa: Etapa
        /// nil mientras no llega a «En tu app»; después, la hora en que se quita sola (la pone el Hub).
        var quitarEn: Date?
        /// Un trámite: su línea (como mucho pasosIslaMax) y sus pasos hechos y total de verdad (Hub progresoPasosIsla_).
        var pasos: [PasoIsla] = []
        var hechos: Int = 0
        var total: Int = 0
        /// Lo puso el Hub solo porque se mueve (nadie tocó «Fijar en la Isla»): no dice «Fijo».
        var auto: Bool = false
    }

    struct Lista: Equatable {
        var pedidos: [Pedido]
        var fijados: [Fijado]
        /// Las 7 etapas de la línea (sus k) y de quién es cada etapa (k → rol): la tabla del Hub.
        var linea: [String]
        var rolDe: [String: String]
        var nombreDe: [String: String]
        var max: Int
        /// Las secciones en su orden y los lugares de trabajo a la vez (los manda el Hub).
        var grupos: [String] = ProgresoReglas.gruposFabrica
        var lugares: Int = 3
        /// Cuántos lugares están ocupados: lo cuenta el Hub (usados; Decisión 143) y aquí solo se lee.
        var usados: Int = 0
        /// La copia de la última vez (ProgresoReglas.deCopia; Hub Decisión 195): solo la forma, sin nombres; no se toca.
        var copia: Bool = false
    }

    /// Las secciones, por si un Hub viejo no las manda (el orden de PROGRESO_GRUPOS_).
    static let gruposFabrica = ["trabajando", "cola", "decision", "frenada", "lista"]
    /// El nombre de cada sección y de su filtro (cuál va en cuál lo decide el Hub).
    static func seccion(_ g: String) -> String {
        ["trabajando": "Trabajando ahora", "cola": "En cola", "decision": "Te espera", "frenada": "Frenadas", "lista": "Listas"][g] ?? g
    }
    static func filtroNombre(_ g: String) -> String {
        ["todas": "Todas", "trabajando": "Trabajando", "cola": "En cola", "decision": "Te espera", "frenada": "Frenadas", "lista": "Listas"][g] ?? g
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

    static func accion(_ d: [String: Any]?) -> Accion? {
        guard let d, !texto(d, "tipo").isEmpty else { return nil }
        let gs: [Accion.Grupo] = (d["grupos"] as? [[String: Any]] ?? []).compactMap { g -> Accion.Grupo? in
            let ops = (g["opciones"] as? [[String: Any]] ?? []).map { (k: texto($0, "k"), t: texto($0, "t")) }.filter { !$0.k.isEmpty }
            return texto(g, "grupo").isEmpty || ops.isEmpty ? nil : Accion.Grupo(grupo: texto(g, "grupo"), titulo: texto(g, "titulo"), opciones: ops)
        }
        let url = texto(d, "url")
        return Accion(tipo: texto(d, "tipo"), pregunta: texto(d, "pregunta"), porque: texto(d, "porque"), grupos: gs,
                      opciones: (d["opciones"] as? [String] ?? []).filter { !$0.isEmpty }, recomendada: texto(d, "recomendada"),
                      id: texto(d, "id"), proyectoId: texto(d, "proyecto_id"), prueba: texto(d, "prueba"),
                      pasos: d["pasos"] as? [String] ?? [], url: url.hasPrefix("https://") ? url : "", quedan: Swift.max(1, Int(numero(d, "quedan"))))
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
            let g = texto(p, "grupo")
            return Pedido(id: texto(p, "id"), nombre: texto(p, "nombre"), corto: texto(p, "corto"), etapa: e, log: log,
                          prs: (p["prs"] as? [String] ?? []).filter { $0.hasPrefix("https://github.com/") }, fijado: p["fijado"] as? Bool ?? false,
                          grupo: gruposFabrica.contains(g) ? g : grupoSinHub(e), lugar: Int(numero(p, "lugar")), turno: Int(numero(p, "turno")),
                          motivo: texto(p, "motivo"), accion: accion(p["accion"] as? [String: Any]), tramite: tramite(p["tramite"] as? [String: Any]))
        }
        let fij: [Fijado] = (j["fijados"] as? [[String: Any]] ?? []).compactMap { f in
            guard let e = etapa(f["etapa"] as? [String: Any]), !texto(f, "id").isEmpty else { return nil }
            let ps: [PasoIsla] = (f["pasos"] as? [[String: Any]] ?? []).compactMap { x in
                let le = texto(x, "e"); return ["l", "w", "4", "t", "a"].contains(le) ? PasoIsla(e: le, r: rolIndice(texto(x, "r")), t: texto(x, "t").isEmpty ? nil : ActividadReglas.limpio(texto(x, "t"), max: pasoTextoMax)) : nil
            }
            return Fijado(id: texto(f, "id"), corto: texto(f, "corto"), etapa: e, quitarEn: fecha(numero(f, "quitar_en")),
                          pasos: Array(ps.prefix(pasosIslaMax)), hechos: Int(numero(f, "hechos")), total: Int(numero(f, "total")), auto: f["auto"] as? Bool ?? false)
        }
        var rolDe: [String: String] = [:], nombreDe: [String: String] = [:]
        for x in j["etapas"] as? [[String: Any]] ?? [] { rolDe[texto(x, "k")] = texto(x, "rol"); nombreDe[texto(x, "k")] = texto(x, "t") }
        let linea = (j["linea"] as? [String] ?? []).prefix(7)
        let gs = (j["grupos"] as? [String] ?? []).filter { gruposFabrica.contains($0) }
        let lug = Int(numero(j, "lugares"))
        return Lista(pedidos: peds, fijados: fij, linea: Array(linea), rolDe: rolDe, nombreDe: nombreDe, max: Int(numero(j, "max")),
                     grupos: gs.isEmpty ? gruposFabrica : gs, lugares: lug > 0 ? lug : 3,
                     // Un Hub viejo sin «usados»: los que traen lugar (nunca todo lo que trabaja: lo que se publica no ocupa uno).
                     usados: j["usados"] != nil ? Int(numero(j, "usados")) : peds.filter { $0.lugar > 0 }.count)
    }

    /// Respaldo temporal para un Hub viejo (sin «grupo»): la sección sale solo del tono de la etapa, sin cola (lo de la cola
    /// lo sabe el Hub). Se puede borrar cuando todos los Hub publicados manden «grupo» (Hub Decisión 143).
    static func grupoSinHub(_ e: Etapa) -> String {
        e.tono == "decision" ? "decision" : e.tono == "detenido" ? "frenada" : e.hecho ? "lista" : "trabajando"
    }

    // MARK: - Las secciones y los filtros (Hub Decisión 143)

    /// Las secciones que se ven con un filtro («todas» o una sección), con sus pedidos en el orden del Hub. Con «todas», las
    /// vacías no salen, salvo «trabajando» (para ver sus lugares libres); con un filtro, sale esa aunque esté vacía.
    static func secciones(_ l: Lista, filtro: String) -> [(grupo: String, pedidos: [Pedido])] {
        l.grupos.compactMap { g -> (grupo: String, pedidos: [Pedido])? in
            guard filtro == "todas" || filtro == g else { return nil }
            let ps = l.pedidos.filter { $0.grupo == g }
            if ps.isEmpty && filtro == "todas" && g != "trabajando" { return nil }
            return (g, ps)
        }
    }
    /// Cuántos hay en cada sección (para los filtros y el resumen de arriba).
    static func cuenta(_ l: Lista) -> [String: Int] {
        var n: [String: Int] = [:]
        for g in l.grupos { n[g] = 0 }
        for p in l.pedidos { n[p.grupo, default: 0] += 1 }
        return n
    }
    /// «2 te esperan · 3 de 3 lugares · 4 en cola»: primero lo que te espera (lo único que pide algo de ti).
    static func resumen(_ l: Lista) -> String {
        let n = cuenta(l), c = n["cola"] ?? 0, d = n["decision"] ?? 0
        var s = d == 0 ? "" : d == 1 ? "1 te espera · " : "\(d) te esperan · "
        s += "\(l.usados) de \(l.lugares) lugares"
        return s + " · \(c) en cola"
    }
    /// Los lugares libres que se dibujan debajo de lo que trabaja.
    static func libres(_ l: Lista) -> Int { Swift.max(0, l.lugares - l.usados) }

    /// Lo que se le manda al Hub al decidir ahí mismo (o nil si falta algo). eleccion: la letra (elegir), la opción
    /// (opciones), el texto (texto) o vacío («Ya lo hice», «Reintentar»). grupo: el de la letra en elegir.
    static func cuerpo(_ a: Accion, eleccion: String, grupo: String = "") -> [String: Any]? {
        let e = eleccion.trimmingCharacters(in: .whitespacesAndNewlines)
        switch a.tipo {
        case "elegir":
            guard let x = elegida(a, opcion: e, grupo: grupo, cid: "", creada: 0) else { return nil }
            return cuerpo(de: x)
        case "reintentar":
            guard !a.id.isEmpty else { return nil }
            return ["action": "progreso_reintentar", "id": a.id]
        case "opciones", "texto":
            guard !a.id.isEmpty, !e.isEmpty else { return nil }
            return ["action": "pendienteResponder", "id": a.id, "texto": String(e.prefix(1500)), "canal": "app"]
        case "hecho":
            guard !a.id.isEmpty else { return nil }
            return ["action": "pendienteResolver", "id": a.id]
        default:
            return nil
        }
    }

    // MARK: - Elegir A · B · C sin esperar (Hub Decisión 137 y 143)

    /// Una elección que espera en el aparato hasta que el Hub dice ok: se marca al instante, nunca se desmarca y sale con
    /// su cid y su hora (el Hub no guarda dos veces el mismo cid ni deja que una vieja pise a una más nueva).
    struct Elegida: Codable, Equatable {
        var cid: String
        var creada: Int
        var proyecto: String
        var grupo: String
        var opcion: String
        /// Ya llegó al Hub (ok): sigue marcada hasta que una carga nueva ya no ofrezca ese grupo (nunca se desmarca).
        var llego = false
        var clave: String { proyecto + "|" + grupo }
    }
    /// Las que faltan por mandar.
    static func porMandar(_ l: [Elegida]) -> [Elegida] { l.filter { !$0.llego } }
    /// El ok del Hub: se anota que llegó, sin quitarla (la marca se queda).
    static func llego(_ l: [Elegida], cid: String) -> [Elegida] { l.map { var x = $0; if x.cid == cid { x.llego = true }; return x } }
    /// Con una carga nueva: las que ya llegaron se van cuando su pedido ya no ofrece ese grupo (el Hub ya la tiene).
    static func podar(_ l: [Elegida], lista: Lista) -> [Elegida] {
        l.filter { x in
            guard x.llego else { return true }
            guard let p = lista.pedidos.first(where: { $0.id == x.proyecto }), let a = p.accion, a.tipo == "elegir" else { return false }
            return a.grupos.contains { $0.grupo == x.grupo }
        }
    }
    /// La elección de una letra (o nil si la letra no está en ese grupo).
    static func elegida(_ a: Accion, opcion: String, grupo: String, cid: String, creada: Int) -> Elegida? {
        let e = opcion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard a.tipo == "elegir", !a.proyectoId.isEmpty, !e.isEmpty else { return nil }
        let g = grupo.isEmpty ? (a.grupos.first?.grupo ?? "") : grupo
        guard a.grupos.contains(where: { $0.grupo == g && $0.opciones.contains { $0.k == e } }) else { return nil }
        return Elegida(cid: cid, creada: creada, proyecto: a.proyectoId, grupo: g, opcion: e)
    }
    static func cuerpo(de x: Elegida) -> [String: Any] {
        var c: [String: Any] = ["action": "pruebaElegir", "proyecto_id": x.proyecto, "grupo": x.grupo, "opcion": x.opcion]
        if !x.cid.isEmpty { c["cid"] = x.cid; c["creada"] = x.creada }
        return c
    }
    /// La cola del aparato: la misma pregunta se queda con lo último.
    static func encolar(_ l: [Elegida], _ x: Elegida) -> [Elegida] { l.filter { $0.clave != x.clave } + [x] }
    /// Lo que ya elegiste de un pedido (grupo → letra), aunque todavía no haya llegado al Hub.
    static func elegidas(_ l: [Elegida], proyecto: String) -> [String: String] {
        var r: [String: String] = [:]
        for x in l where x.proyecto == proyecto { r[x.grupo] = x.opcion }
        return r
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
            /// La línea de un trámite (Hub Decisión 124). Opcional: una Actividad de antes (sin pasos) se sigue leyendo.
            var pasos: [PasoIsla]? = nil
            /// Lo fijó la persona («Fijo» en la pantalla bloqueada). Opcional, por lo mismo.
            var fijo: Bool? = nil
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
        // Las palabras de los pasos, solo las del que se ve (4 KB de Apple).
        let pasos: (Fijado) -> [PasoIsla]? = { f in f.pasos.isEmpty ? nil : f.id == x.id ? f.pasos : f.pasos.map { PasoIsla(e: $0.e, r: $0.r) } }
        let items = l.map { Isla.Item(id: $0.id, corto: ActividadReglas.limpio($0.corto, max: 24), etapa: ActividadReglas.limpio($0.etapa.t, max: 24),
                                      quien: $0.etapa.quien, rol: rolIndice($0.etapa.rol), n: $0.etapa.n, tono: $0.etapa.tono,
                                      hecho: $0.etapa.hecho, desvio: $0.etapa.desvio, pasos: pasos($0), fijo: $0.pasos.isEmpty ? nil : !$0.auto) }
        var e = ActividadReglas.Estado(titulo: ActividadReglas.limpio(x.corto, max: ActividadReglas.tituloMax),
                                       linea: ActividadReglas.limpio("\(x.etapa.quien) · \(x.etapa.t)" + (l.count > 1 ? "  \(k + 1)/\(l.count)" : "")),
                                       color: color(rol))
        e.hechos = x.etapa.n
        e.total = 6
        if !x.pasos.isEmpty {
            // Un trámite: el anillo cuenta SUS pasos y, si se atoró, la isla va en rojo (Hub Decisión 124).
            e.total = x.total > 0 ? x.total : x.pasos.count
            e.hechos = max(0, min(e.total, x.hechos))
            // «Paso 3 de 5 · Navegador»; en «Te toca a ti» no hay de quién más.
            e.linea = ActividadReglas.limpio((x.etapa.tono == "decision" ? x.etapa.t : "\(x.etapa.t) · \(x.etapa.quien)") + (l.count > 1 ? "  \(k + 1)/\(l.count)" : ""))
            if x.etapa.tono == "detenido" { e.color = rojo }
        }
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

// MARK: - Al instante (Juan, 24-dic-2026: «Implementemos esto», los trucos de Instagram; Hub Decisión 195)

/// Dos de los 4 trucos, en el Progreso de la app (los mismos del Hub, una sola regla cada uno):
///   · LA ÚLTIMA PANTALLA: al abrir, se pinta primero la copia de la última vez, la misma lista cerrada de SACopia.progreso
///     (js/sa-copia.js): secciones, lugares, turnos y en qué etapa va cada uno. Ni un nombre, ni una frase, ni una pregunta,
///     ni un id: esas filas son rayas que no se tocan hasta que llega lo fresco. Vence en 24 h y es de un solo usuario.
///   · TOCAR SIN ESPERAR: «Ya lo hice» se anota en el aparato con su cid y su hora y sale solo; sin señal espera y sale en la
///     próxima carga; el Hub no lo hace dos veces (toqueUnaVez_, apps-script/toque.js) y un no de verdad (definitivo) vuelve
///     el botón con su porqué. Solo «Ya lo hice» (pendienteResolver): nada que no se pueda deshacer entra aquí.
extension ProgresoReglas {

    /// Cuánto vale la copia (las 24 h de SACopia en el Hub) y cuántas filas guarda (las 80 de SACopia.progreso).
    static let copiaVida: TimeInterval = 24 * 3600
    static let copiaFilas = 80
    private static let tonos: Set<String> = ["curso", "desvio", "decision", "detenido", "listo"]

    /// El dueño de lo guardado, sin el correo en claro (UserDefaults va al respaldo): su huella FNV-1a de 64 bits.
    static func huella(_ correo: String) -> String {
        let c = correo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !c.isEmpty else { return "" }
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in c.utf8 { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01B3 }
        return String(format: "%016llx", h)
    }

    /// La copia de una lista para el aparato, en la misma forma que manda el Hub (la lee `leer`, una sola puerta), sin
    /// ningún texto libre. `de`: el correo del usuario; sin él no se guarda nada.
    static func copia(_ l: Lista, de: String, ahora: Date) -> Data? {
        let yo = huella(de)
        guard !yo.isEmpty, !l.copia else { return nil }
        let corto: (String) -> String = { String($0.prefix(40)) }
        let peds: [[String: Any]] = l.pedidos.prefix(copiaFilas).enumerated().map { i, p in
            let e = p.etapa
            let et: [String: Any] = ["k": e.k, "t": corto(e.t), "rol": e.rol, "n": e.n, "tono": tonos.contains(e.tono) ? e.tono : "curso", "hecho": e.hecho, "desvio": e.desvio]
            return ["id": "copia\(i)", "nombre": "", "corto": "", "grupo": p.grupo, "lugar": p.lugar, "turno": p.turno, "etapa": et]
        }
        let etapas: [[String: Any]] = l.linea.map { ["k": $0, "t": corto(l.nombreDe[$0] ?? ""), "rol": l.rolDe[$0] ?? "coordinador"] }
        let j: [String: Any] = ["ok": true, "copia": true, "de": yo, "ts": ahora.timeIntervalSince1970 * 1000, "max": l.max,
                                "lugares": l.lugares, "usados": l.usados, "grupos": l.grupos, "linea": l.linea, "etapas": etapas, "pedidos": peds]
        return try? JSONSerialization.data(withJSONObject: j)
    }

    /// La copia guardada, si es de este usuario y tiene menos de 24 h (o nil).
    static func deCopia(_ d: Data?, de: String, ahora: Date) -> Lista? {
        guard let d, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], j["copia"] as? Bool == true else { return nil }
        let yo = huella(de), ts = numero(j, "ts"), t = ahora.timeIntervalSince1970 * 1000
        guard !yo.isEmpty, (j["de"] as? String) == yo, ts > 0, ts <= t + 60_000, t - ts < copiaVida * 1000, var l = leer(j) else { return nil }
        l.pedidos = l.pedidos.map { var p = $0; p.nombre = ""; p.corto = ""; p.log = []; p.prs = []; p.accion = nil; p.tramite = nil; p.motivo = ""; p.fijado = false
                                    p.etapa.frase = ""; p.etapa.quien = ""; return p }
        l.fijados = []
        l.copia = true
        return l
    }

    /// Un «Ya lo hice» que espera en el aparato hasta que el Hub contesta. `de`: el correo de quien lo tocó (solo sale con su
    /// sesión: el de otra persona en el mismo aparato no se manda).
    struct Hecho: Codable, Equatable {
        var cid: String
        var creada: Int
        var id: String
        var de: String
    }
    static func hecho(_ a: Accion, cid: String, creada: Int, de: String) -> Hecho? {
        guard a.tipo == "hecho", !a.id.isEmpty, !cid.isEmpty, !de.isEmpty else { return nil }
        return Hecho(cid: cid, creada: creada, id: a.id, de: huella(de))
    }
    /// El mismo camino de siempre (pendienteResolver), con su cid y su hora para el recibo del Hub.
    static func cuerpo(de x: Hecho) -> [String: Any] { ["action": "pendienteResolver", "id": x.id, "cid": x.cid, "creada": x.creada] }
    /// Doble toque: uno solo.
    /// Tope de la cola: los 20 más nuevos (nadie toca 20 «Ya lo hice» sin señal; el tope evita que crezca sin fin).
    static let hechosMax = 20
    static func encolar(_ l: [Hecho], _ x: Hecho) -> [Hecho] { l.contains { $0.id == x.id } ? l : Array((l + [x]).suffix(hechosMax)) }
    /// Los que salen con la sesión de ahora.
    static func porMandar(_ l: [Hecho], de: String) -> [Hecho] { let yo = huella(de); return yo.isEmpty ? [] : l.filter { $0.de == yo } }
    /// ¿Hay un «Ya lo hice» de esta acción y de esta persona esperando? (la hoja lo muestra hecho aunque no haya llegado).
    static func enCola(_ l: [Hecho], id: String, de: String) -> Bool { !id.isEmpty && !porMandar(l, de: de).filter { $0.id == id }.isEmpty }
    /// Un «Ya lo hice» que lleva un día sin poder salir ya no se manda (sería un toque viejo): sale de la cola y su hoja lo
    /// dice para que se toque otra vez. Devuelve los que siguen y los vencidos.
    static let hechoVida: TimeInterval = 24 * 3600
    static func vencidos(_ l: [Hecho], ahora: Date) -> (siguen: [Hecho], vencidos: [Hecho]) {
        let t = Int(ahora.timeIntervalSince1970 * 1000), vida = Int(hechoVida * 1000)
        let viejo: (Hecho) -> Bool = { t - $0.creada >= vida || $0.creada > t + 60_000 }
        return (l.filter { !viejo($0) }, l.filter(viejo))
    }

    /// Lo que contestó el Hub a un toque: llegó (sale de la cola) · no, con su porqué (sale y el botón vuelve) · espera
    /// (sin señal, ocupado o la sesión: se queda y sale en la próxima carga).
    enum Recibo: Equatable { case llego, no(String), espera }
    static func recibo(_ j: [String: Any]?) -> Recibo {
        guard let j else { return .espera }
        if j["ok"] as? Bool == true { return .llego }
        if j["definitivo"] as? Bool == true { let e = (j["error"] as? String) ?? ""; return .no(e.isEmpty ? "No se pudo anotar." : e) }
        return .espera
    }
}
