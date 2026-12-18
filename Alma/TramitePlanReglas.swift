import Foundation

/// El Plan del trámite (Find by ALMA; Hub docs/GLOSARIO.md «Plan del trámite»; Juan, 17-dic-2026: «una vez que el usuario lo
/// dice, ya se toma como una acción: enumera los pasos y, una vez enumerados, se va a la primera página y empieza a
/// ejecutar»). El Hub calcula los pasos ({ action: "cuatro", plan_tramite }, tramiteplan.js); aquí solo se leen, Juan los
/// cambia (quitar, reescribir, agregar) y con «Empezar» van a Los 4 ({ pagina: { modo: "tarea", que, pasos } }). Nada corre
/// antes de «Empezar», y el Hub vuelve a revisar los pasos (tramitePasos_): ninguno lleva claves ni tarjetas. Lo que le toca
/// a Juan (entrar, pagar, firmar, ir a la cita) queda marcado: ahí Los 4 se detienen y esperan. Se prueba sola:
/// Pruebas/NavegacionIdeal.
///
/// Paso previo (Hub Decisión 124, Juan 18-dic-2026): lo que se saca antes y en otra entidad (los antecedentes de Guatemala
/// para la nacionalidad española) llega marcado y primero; al «Empezar», Los 4 lo empiezan de inmediato. Aquí solo se lee,
/// se marca («Paso previo · empieza ya») y se manda tal cual; el Hub lo vuelve a ordenar (tramitePasos_).
enum TramitePlanReglas {
    static let pasosMax = 10, pasoMax = 160

    enum Toca: String {
        case nadie = "", login, pago, firma, cita
        var texto: String {
            switch self {
            case .nadie: return ""
            case .login: return "Te toca: entrar con tu cuenta"
            case .pago: return "Te toca: pagar (tú pagas)"
            case .firma: return "Te toca: firmar"
            case .cita: return "Te toca: ir en persona"
            }
        }
    }

    struct Paso: Equatable, Identifiable {
        var id: Int
        var texto: String
        var sitio: String = ""
        var toca: Toca = .nadie
        /// oficial · confiable · no_seguro (lo juzga el Hub con la misma regla que SitioSeguroReglas).
        var nivel: String = ""
        var riesgo: String = ""
        /// Se saca antes y en otra entidad: Los 4 lo empiezan ya, en paralelo (Hub Decisión 124).
        var previo: Bool = false
    }

    struct Plan: Equatable {
        var que: String
        var pasos: [Paso]
        var oficial: String = ""
        var queSigue: String = ""
        /// El número para el próximo paso nuevo (los id no se repiten al quitar y agregar).
        var siguiente: Int = 0
    }

    private static func s(_ x: Any?) -> String { (x as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// El plan que mandó el Hub (hecho.plan). nil si no trae pasos.
    static func leer(_ d: [String: Any]?) -> Plan? {
        guard let d, let L = d["pasos"] as? [[String: Any]] else { return nil }
        var pasos: [Paso] = []
        for p in L where pasos.count < pasosMax {
            let t = String(s(p["t"]).prefix(pasoMax))
            guard t.count >= 4 else { continue }
            pasos.append(Paso(id: pasos.count, texto: t, sitio: s(p["sitio"]), toca: Toca(rawValue: s(p["toca"])) ?? .nadie,
                              nivel: s(p["nivel"]), riesgo: s(p["riesgo"]), previo: p["previo"] as? Bool ?? false))
        }
        guard !pasos.isEmpty else { return nil }
        return Plan(que: s(d["que"]), pasos: pasos, oficial: s(d["oficial"]), queSigue: s(d["que_sigue"]), siguiente: pasos.count)
    }

    /// La marca de un paso, para que Juan vea de dónde sale: «Oficial», «No seguro: …» o nada.
    static func marca(_ p: Paso) -> String {
        let nivel: String
        switch p.nivel {
        case "oficial": nivel = "Oficial"
        case "no_seguro": nivel = "No seguro: te pedirán tu sí antes de abrirlo" + (p.riesgo.isEmpty ? "" : " · " + p.riesgo)
        default: nivel = ""
        }
        guard p.previo else { return nivel }
        return nivel.isEmpty ? marcaPrevio : marcaPrevio + " · " + nivel
    }
    static let marcaPrevio = "Paso previo · empieza ya"

    /// Reescribir un paso. Si queda vacío, se quita. Lo que Juan escribe pierde su marca (el Hub la vuelve a juzgar).
    static func cambiar(_ plan: Plan, id: Int, texto: String) -> Plan {
        var p = plan
        guard let i = p.pasos.firstIndex(where: { $0.id == id }) else { return p }
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { p.pasos.remove(at: i); return p }
        if t != p.pasos[i].texto { p.pasos[i].texto = String(t.prefix(pasoMax)); p.pasos[i].toca = .nadie }
        return p
    }

    static func quitar(_ plan: Plan, id: Int) -> Plan {
        var p = plan; p.pasos.removeAll { $0.id == id }; return p
    }

    /// Agregar un paso al final (como mucho `pasosMax`). Devuelve el plan y el id del paso nuevo (nil si ya no caben).
    static func agregar(_ plan: Plan, texto: String = "") -> (plan: Plan, id: Int?) {
        var p = plan
        guard p.pasos.count < pasosMax else { return (p, nil) }
        let id = p.siguiente; p.siguiente += 1
        p.pasos.append(Paso(id: id, texto: String(texto.prefix(pasoMax))))
        return (p, id)
    }

    /// ¿Se puede empezar? Con al menos un paso de verdad (4 letras o más).
    static func listo(_ plan: Plan) -> Bool {
        plan.pasos.contains { $0.texto.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4 }
    }

    /// Lo que va al Hub con «Empezar» (cuatroPaginaPedir_, modo tarea con sus pasos). nil si algo lleva una clave o una
    /// tarjeta: entonces no sale nada del aparato.
    static func pagina(_ plan: Plan, pareceSecreto: (String) -> Bool) -> [String: Any]? {
        let que = plan.que.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !que.isEmpty, !pareceSecreto(que), listo(plan) else { return nil }
        var pasos: [[String: String]] = []
        for p in plan.pasos {
            let t = p.texto.trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.count >= 4 else { continue }
            if pareceSecreto(t) { return nil }
            var x = ["t": String(t.prefix(pasoMax)), "sitio": p.sitio, "toca": p.toca.rawValue]
            if p.previo { x["previo"] = "si" }   // el Hub lo acepta así (tramitePaso_) y lo pone primero
            pasos.append(x)
        }
        return ["modo": "tarea", "que": String(que.prefix(280)), "pasos": pasos]
    }

    /// ¿Qué paso tiene un secreto? (para decírselo a Juan en lugar de mandarlo). nil si ninguno.
    static func pasoConSecreto(_ plan: Plan, pareceSecreto: (String) -> Bool) -> Int? {
        plan.pasos.firstIndex { pareceSecreto($0.texto) }.map { $0 + 1 }
    }

    static let fraseCalculando = "Calculando los pasos…"
    static let fraseSigue = "Sigue aunque cierres la app: Los 4 trabajan en el Hub y te esperan donde te toca a ti."
    static func fraseSecreto(_ n: Int) -> String { "El paso \(n) parece llevar una clave o una tarjeta: quítalo. Eso lo escribes tú en la página." }
}
