import Foundation

/// Un trámite de Los 4 con sus pasos (Juan, 18-dic-2026; Hub Decisión 124): «el usuario pide el trámite y puede ver el
/// proceso. Luego Alma lo lleva a la pantalla donde el usuario tiene que hacer la acción; esa pantalla se puede minimizar,
/// la puede cerrar y seguir trabajando en otra cosa, y se le avisa cuando le toque». Y: «poder fijar el estado de un
/// trámite que inicié para que se quede fijo en la isla».
///
/// El estado de cada paso NO se calcula aquí: lo decide una sola función del Hub (apps-script/tramitepasos.js,
/// tramiteVista_) y llega en { action: "cuatro", tramites: 1 }. Aquí solo se lee, se decide qué hace la pantalla de la
/// acción (abierta, minimizada en la isla o cerrada), qué se guarda para retomar al volver, qué mandan las respuestas
/// rápidas (Abrir · Más tarde · Ya lo hice) y cómo se fija en la isla (el mismo progreso_fijar de los pedidos, con el id
/// «tr:<pedido>»; la Actividad en vivo la pone ProgresoReglas.actividad y alerta al pasar a «Te toca a ti»).
/// Lógica pura, sin iOS; se prueba sola (Pruebas/Tramite). Cómo se ve la pantalla minimizada y la Actividad del trámite
/// la eligió Juan en el banco «Trámite en la isla»: B · Línea de pasos (29-dic-2026).
enum TramiteReglas {

    /// Los cuatro estados de un paso (los mismos del Hub, TRAMITE_ESTADOS_).
    enum Estado: String, Codable, CaseIterable {
        case los4, teToca = "te_toca", listo, atorado
        var texto: String {
            switch self {
            case .los4: return "Los 4"
            case .teToca: return "Te toca a ti"
            case .listo: return "Listo"
            case .atorado: return "Atorado"
            }
        }
    }

    struct Paso: Equatable, Identifiable {
        var id: Int
        var texto: String
        var estado: Estado
        var previo: Bool
        var toca: String
        var porque: String
    }

    struct TeToca: Equatable {
        var paso: Int
        var texto: String
        var porque: String
        /// La página oficial donde Juan actúa (https), o nil: entonces la acción es en Los 4 (la pestaña del agente).
        var abrir: URL?
        /// El de Los 4 que lo espera (su pestaña), o "".
        var rol: String
    }

    struct Tramite: Equatable, Identifiable {
        /// «tr:<pedido>»: el id que se fija en la isla (progreso_fijar) y que abre alma://progreso?id=…
        var id: String
        var pedido: String
        var que: String
        var pasos: [Paso]
        var estado: Estado
        var ahora: Int
        var hechos: Int
        var total: Int
        var teToca: TeToca?
    }

    private static func s(_ d: [String: Any], _ k: String) -> String { (d[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func n(_ d: [String: Any], _ k: String) -> Int {
        if let x = d[k] as? NSNumber { let v = x.doubleValue; return v.isFinite ? Int(max(-1e6, min(1e6, v))) : 0 }
        return Int(d[k] as? String ?? "") ?? 0
    }

    /// Una página que se puede abrir desde la isla: solo https y sin la @ escondida (el Hub ya la juzgó con sitioSeguro_).
    static func pagina(_ t: String) -> URL? {
        guard t.hasPrefix("https://"), !t.contains("@"), t.count <= 300, let u = URL(string: t), u.host != nil else { return nil }
        return u
    }

    /// Un trámite de la lista del Hub (o nil si no sirve).
    static func leer(_ d: [String: Any]) -> Tramite? {
        let id = s(d, "id"), pedido = s(d, "pedido")
        guard id.range(of: "^tr:[A-Za-z0-9_-]{3,60}$", options: .regularExpression) != nil, !pedido.isEmpty else { return nil }
        let pasos: [Paso] = (d["pasos"] as? [[String: Any]] ?? []).prefix(10).enumerated().compactMap { i, p in
            guard let e = Estado(rawValue: s(p, "estado")) else { return nil }
            return Paso(id: i, texto: s(p, "t"), estado: e, previo: p["previo"] as? Bool ?? false, toca: s(p, "toca"), porque: s(p, "porque"))
        }
        guard !pasos.isEmpty, let est = Estado(rawValue: s(d, "estado")) else { return nil }
        var tt: TeToca? = nil
        if let x = d["te_toca"] as? [String: Any] {
            let i = n(x, "i")
            if i >= 0, i < pasos.count { tt = TeToca(paso: i, texto: s(x, "t"), porque: s(x, "porque"), abrir: pagina(s(x, "abrir")), rol: s(x, "rol")) }
        }
        return Tramite(id: id, pedido: pedido, que: s(d, "que"), pasos: pasos, estado: est, ahora: max(0, min(pasos.count - 1, n(d, "ahora"))),
                       hechos: max(0, min(pasos.count, n(d, "hechos"))), total: pasos.count, teToca: tt)
    }

    /// La respuesta de { action: "cuatro", tramites: 1 }: los trámites (los cancelados ya no vienen).
    static func lista(_ j: [String: Any]?) -> [Tramite] {
        (j?["tramites"] as? [[String: Any]] ?? []).compactMap { leer($0) }
    }

    /// 0…1: cuánto de la línea del trámite va listo (los pasos listos sobre el total).
    static func avance(_ t: Tramite) -> Double { t.total > 0 ? min(1, Double(t.hechos) / Double(t.total)) : 0 }

    /// «Paso 2 de 5 · Los 4», «Te toca a ti · Pagar la tasa», «Atorado · …» o «Listo».
    static func linea(_ t: Tramite) -> String {
        switch t.estado {
        case .listo: return "Listo"
        case .teToca: return "Te toca a ti · " + (t.teToca?.texto ?? t.pasos[t.ahora].texto)
        case .atorado: return "Atorado · " + t.pasos[t.ahora].texto
        case .los4: return "Paso \(t.ahora + 1) de \(t.total) · Los 4"
        }
    }

    // MARK: - La pantalla de la acción: abierta, minimizada o cerrada, y retomar al volver

    enum Modo: String, Codable { case abierta, minimizada, cerrada }

    /// Lo único que se guarda en el aparato (UserDefaults): qué trámite, en qué paso y cómo estaba. Nada del contenido.
    struct Retomar: Codable, Equatable {
        var id: String
        var paso: Int
        var modo: Modo
        var ts: Date
    }

    /// Lo guardado deja de valer a los 7 días (el Hub guarda los trámites 14).
    static let retomarVale: TimeInterval = 7 * 86400

    static func guardar(_ r: Retomar) -> Data? { try? JSONEncoder().encode(r) }
    static func leerRetomar(_ d: Data?) -> Retomar? {
        guard let d, let r = try? JSONDecoder().decode(Retomar.self, from: d),
              r.id.range(of: "^tr:[A-Za-z0-9_-]{3,60}$", options: .regularExpression) != nil else { return nil }
        return r
    }

    /// Minimizar o cerrar: se queda el trámite (la isla sigue mostrando su barra); cerrar no lo cancela.
    static func cambiar(_ r: Retomar, a modo: Modo, ahora: Date) -> Retomar { Retomar(id: r.id, paso: r.paso, modo: modo, ts: ahora) }

    /// Abrir la pantalla de un trámite: en el paso que le toca a Juan si hay uno; si no, en el paso de ahora.
    static func abrir(_ t: Tramite, ahora: Date) -> Retomar { Retomar(id: t.id, paso: t.teToca?.paso ?? t.ahora, modo: .abierta, ts: ahora) }

    /// Al volver a la app: qué se muestra. Un trámite que ya no está, que terminó o que es viejo: nada. Uno que pasó a «Te
    /// toca» mientras estaba minimizado o cerrado: se abre en ese paso. Si no, vuelve como estaba (minimizado queda en la
    /// isla; cerrado no se abre solo).
    static func alVolver(_ r: Retomar?, tramites: [Tramite], ahora: Date) -> Retomar? {
        guard let r, ahora.timeIntervalSince(r.ts) < retomarVale, let t = tramites.first(where: { $0.id == r.id }), t.estado != .listo else { return nil }
        if let tt = t.teToca, r.modo != .abierta || tt.paso != r.paso { return Retomar(id: r.id, paso: tt.paso, modo: .abierta, ts: ahora) }
        return Retomar(id: r.id, paso: min(r.paso, t.total - 1), modo: r.modo, ts: r.ts)
    }

    // MARK: - Respuestas rápidas (las mismas del aviso del Hub: Abrir · Más tarde · Ya lo hice)

    enum Rapida: Equatable {
        /// La página oficial donde Juan actúa.
        case abrirPagina(URL)
        /// La pestaña del de Los 4 que lo espera (ActividadReglas.Destino.teToca).
        case abrirPestana(String)
        /// La pantalla del trámite en Los 4.
        case abrirTramite(String)
        case masTarde
        case yaLoHice
        var texto: String {
            switch self {
            case .abrirPagina, .abrirPestana, .abrirTramite: return "Abrir"
            case .masTarde: return "Más tarde"
            case .yaLoHice: return "Ya lo hice"
            }
        }
    }

    /// Las respuestas de un trámite que le toca a Juan (vacío si no le toca). «Abrir» va primero: la pestaña del agente que
    /// lo espera manda (ahí está la página lista); si no, la página oficial; si no, el trámite.
    static func rapidas(_ t: Tramite) -> [Rapida] {
        guard t.estado == .teToca, let tt = t.teToca else { return [] }
        let abrir: Rapida
        if tt.rol.range(of: "^[a-z]{3,20}$", options: .regularExpression) != nil { abrir = .abrirPestana(tt.rol) }
        else if let u = tt.abrir { abrir = .abrirPagina(u) }
        else { abrir = .abrirTramite(t.id) }
        return [abrir, .masTarde, .yaLoHice]
    }

    /// «Ya lo hice» al Hub (cuatro → tramite_ya): ese paso queda listo y, si un agente lo esperaba, sigue.
    static func cuerpoYaLoHice(_ t: Tramite) -> [String: Any]? {
        guard let tt = t.teToca else { return nil }
        return cuerpoYaLoHice(pedido: t.pedido, paso: tt.paso)
    }
    /// El mismo cuerpo desde la hoja de Progreso (ProgresoReglas.Tramite, que lee la extensión de la isla).
    static func cuerpoYaLoHice(pedido: String, paso: Int) -> [String: Any]? {
        guard !pedido.isEmpty, paso >= 0 else { return nil }
        let ya: [String: Any] = ["pedido": pedido, "paso": paso]
        return ["action": "cuatro", "tramite_ya": ya]
    }

    /// Lo que se pide para la pantalla (la lista con sus pasos).
    static let cuerpoLista: [String: Any] = ["action": "cuatro", "tramites": 1]

    // MARK: - Fijar en la isla (el mismo botón de los pedidos: progreso_fijar, Hub Decisión 100)

    static func esTramite(_ id: String) -> Bool { id.hasPrefix("tr:") }

    /// Fijar o soltar: el mismo cuerpo que ProgresoVista manda para un pedido, con el id del trámite.
    static func cuerpoFijar(_ t: Tramite, fijar: Bool) -> [String: Any] { ["action": "progreso_fijar", "id": t.id, "fijar": fijar] }

    /// ¿Está fijado? (la lista de progreso_lista dice cuáles; los automáticos no cuentan como fijados).
    static func fijado(_ t: Tramite, en lista: ProgresoReglas.Lista?) -> Bool {
        lista?.pedidos.first(where: { $0.id == t.id })?.fijado ?? false
    }

    /// El toque largo de la tarjeta del trámite y su botón dicen lo mismo.
    static func textoFijar(fijado: Bool) -> String { fijado ? "Quitar de la isla" : "Fijar en la isla" }
}
