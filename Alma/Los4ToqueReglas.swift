import Foundation

/// Tocar Los 4 en cualquier lado (Juan, 17-dic-2026: «a Los 4 Fantásticos se les debería poder presionar en cualquier lado,
/// y cuando estén inactivos debería empezar un browser con un survey guiado… que el usuario pueda escoger o dar una
/// instrucción, por ejemplo quiero hacer el trámite de la nacionalidad. Entonces ya es una tarea compuesta… y la ejecutamos
/// como la estamos haciendo ahora»). Una sola regla, sin pantalla: la usan la barra y la isla del inicio (la página manda
/// { accion: "sesiones", toque: 1 }, Puente.swift) y la Pregunta de Los 4 (PreguntaLos4Vista.swift). Hub: docs/GLOSARIO.md
/// «Pregunta de Los 4»; la tarea llega a Los 4 con { pagina: { modo: "tarea", que } } (cuatroPaginaPedir_).
enum Los4ToqueReglas {
    /// Adónde lleva el toque.
    enum Destino: Equatable { case sesiones, pregunta }

    /// Cómo se ve la Pregunta de Los 4 (banco A · B · C). Juan eligió B · Pregunta al centro (17-dic-2026).
    enum Estilo: String { case tarjetas, centro, conversacion }
    static let estilo: Estilo = .centro

    /// Cómo se ven las Tareas anteriores en la pregunta (banco, segunda pregunta). Juan eligió B · Botón arriba
    /// (17-dic-2026): un botón chico en la barra de arriba que, al tocarlo, abre la lista encima de la pregunta.
    enum TareasEstilo: String { case seccion, boton }
    static let tareasEstilo: TareasEstilo = .boton

    static let activos: Set<String> = ["trabajando", "durmiendo", "trabado"]
    private static let partesVivas: Set<String> = ["tomada", "trabada", "libre"]

    private static func s(_ x: Any?) -> String { (x as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// ¿Alguno espera algo de Juan? (lo mismo que Los4MapaReglas.necesita, sin la frase)
    private static func espera(_ a: [String: Any]) -> Bool {
        // `compra: null` llega como NSNull (no es nil): solo un diccionario es una compra.
        a["pide"] is [String: Any] || a["pausa"] is [String: Any] || a["compra"] is [String: Any]
            || ["pago", "aprobacion", "persona"].contains(s(a["espera"]))
    }

    /// Con alguno trabajando, dormido a medio paso, trabado o esperando a Juan, o con un plan a medias: sus pestañas, como
    /// antes. Quietos: la Pregunta de Los 4.
    static func destino(_ vista: [String: Any], teToca: Bool) -> Destino {
        if teToca { return .sesiones }
        let agentes = (vista["agentes"] as? [[String: Any]]) ?? []
        for a in agentes where activos.contains(s(a["estado"])) || (a["corriendo"] as? Bool) == true || espera(a) { return .sesiones }
        let partes = ((vista["mapa"] as? [String: Any])?["partes"] as? [[String: Any]]) ?? []
        if partes.contains(where: { partesVivas.contains(s($0["estado"])) }) { return .sesiones }
        return .pregunta
    }

    /// El ejemplo del banner de Los 4 (Hub alma/progreso.html, Decisión 201 del Hub: { accion: "sesiones", toque: 1, texto }): llega
    /// escrito a la Pregunta de Los 4 y ahí espera; nunca se manda solo. Una línea, sin claves ni tarjetas y de 280 letras o
    /// menos. nil: no hay ejemplo y el toque decide como siempre (destino).
    static func ejemplo(_ x: Any?, pareceSecreto: (String) -> Bool) -> String? {
        let t = s(x).components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        guard !t.isEmpty, !pareceSecreto(t) else { return nil }
        return String(t.prefix(280))
    }

    /// Lo que Juan pide en la pregunta.
    enum Pedido: Equatable {
        case nada
        case navegar(String)   // un sitio o una búsqueda: el Navegador lo abre en esa pestaña
        case tarea(String)     // varios pasos (un trámite): va a Los 4 por el Carril
        case secreto           // una clave o una tarjeta: no se manda
    }

    static func sinAcentos(_ t: String) -> String { t.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es")) }

    /// Palabras de trámite o de hacer algo por Juan: con una basta para que sea tarea.
    static let deTarea = ["tramite", "tramitar", "solicitar", "solicitud", "renovar", "renovacion", "sacar cita", "agendar",
                          "inscribir", "inscripcion", "reservar", "llenar", "rellenar", "formulario", "completar el",
                          "pagar", "comprar", "comparar", "cancelar mi", "hacer el", "hacer la", "hacer un", "hacer una", "paso a paso",
                          "y luego", "y despues", "encargate", "hazme", "ayudame a"]
    /// Lo que pide ver o saber (navegar) después de «quiero» o «necesito».
    private static let deVer = ["ver", "buscar", "saber", "leer", "mirar", "ir", "abrir", "escuchar", "conocer", "entrar", "revisar"]
    private static let deseo = ["quiero", "necesito", "quisiera", "me gustaria", "puedes", "podrias"]

    /// ¿Es una dirección? (algo.com, https://…): se abre tal cual.
    static func esDireccion(_ t: String) -> Bool {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if x.hasPrefix("http://") || x.hasPrefix("https://") { return true }
        return !x.contains(" ") && x.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.[a-z]{2,}(/.*)?$", options: .regularExpression) != nil
    }

    static func clasificar(_ texto: String, pareceSecreto: (String) -> Bool) -> Pedido {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .nada }
        if pareceSecreto(t) { return .secreto }
        if esDireccion(t) { return .navegar(t) }
        let n = " " + sinAcentos(t).replacingOccurrences(of: "[^a-z0-9ñ ]", with: " ", options: .regularExpression) + " "
        // la palabra entera; las largas de una sola palabra también con su final («trámites», «renovarlo»)
        if deTarea.contains(where: { w in n.contains(" " + w + " ") || (w.count >= 6 && !w.contains(" ") && n.contains(" " + w)) }) { return .tarea(t) }
        // «quiero / necesito + algo que no es ver o buscar» con al menos 4 palabras: hacer algo, no navegar.
        let palabras = n.split(separator: " ").map(String.init)
        if palabras.count >= 4, let i = deseo.compactMap({ d -> Int? in
            let p = d.split(separator: " ").map(String.init)
            guard let k = palabras.firstIndex(of: p[0]), k + p.count <= palabras.count, Array(palabras[k..<k + p.count]) == p else { return nil }
            return k + p.count
        }).min(), i < palabras.count {
            var v = palabras[i]; if v == "que" || v == "me" || v == "te", i + 1 < palabras.count { v = palabras[i + 1] }
            if !deVer.contains(v) { return .tarea(t) }
        }
        return .navegar(t)
    }

    /// Lo más largo que puede ser un pedido. Al Hub le llega entero en el contexto de Los 4 (cuatroPaginaPedir_); él resume el
    /// objetivo. Con 280 se perdía la mitad de un pedido de unas 60 palabras sin decirlo.
    static let queMax = 1500
    /// Lo que se le manda al Hub por una tarea (cuatro → pagina, modo tarea). Nada con claves ni tarjetas.
    static func pedido(_ t: String, pareceSecreto: (String) -> Bool) -> [String: String]? {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !x.isEmpty, !pareceSecreto(x) else { return nil }
        return ["modo": "tarea", "que": String(x.prefix(queMax))]
    }

    /// Una sugerencia para tocar: `completa` la manda de una vez; si no, la pone en el campo para que Juan la termine.
    struct Sugerencia: Equatable { var texto: String; var completa: Bool; var tarea: Bool }

    /// Las de siempre (sin datos de nadie): ver algo, buscar algo, y dos que empiezan una tarea.
    static let deSiempre: [Sugerencia] = [
        Sugerencia(texto: "Noticias de hoy", completa: true, tarea: false),
        Sugerencia(texto: "El clima de hoy", completa: true, tarea: false),
        Sugerencia(texto: "Quiero hacer el trámite de ", completa: false, tarea: true),
        Sugerencia(texto: "Comparar precios de ", completa: false, tarea: true),
    ]

    /// Las sugerencias: primero los sitios que Juan abrió hace poco (los nombres de sus pestañas, sin repetir y sin Google
    /// ni Spacio AM), luego las de siempre. Como mucho `tope`.
    static func sugerencias(recientes: [String], tope: Int = 6) -> [Sugerencia] {
        var vistos = Set<String>(), L: [Sugerencia] = []
        for r in recientes {
            let h = r.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                .replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
            guard !h.isEmpty, !h.contains("google."), !h.contains("spacioam"), !vistos.contains(h) else { continue }
            vistos.insert(h); L.append(Sugerencia(texto: h, completa: true, tarea: false))
            if L.count >= 3 { break }
        }
        return Array((L + deSiempre).prefix(tope))
    }

    // MARK: - Tareas anteriores

    /// Las Tareas anteriores (Juan, 17-dic-2026: «si pusimos a ejecutar un trámite, ahí me debería aparecer cómo se ejecutó,
    /// qué pasó, si se quedó parado»). Vienen del Hub (`cuatro` con `tareas: 1`, cuatrotareas.js): los pedidos de Los 4 y sus
    /// informes, sin almacén nuevo. Aquí solo se leen y se ordenan para pintarlas.
    enum Quedo: String {
        case terminada, trabajando, espera, parada, fallo
        var texto: String {
            switch self {
            case .terminada: return "Terminada"
            case .trabajando: return "Trabajando"
            case .espera: return "Te espera"
            case .parada: return "Parada"
            case .fallo: return "Falló"
            }
        }
        var icono: String {
            switch self {
            case .terminada: return "checkmark.circle.fill"
            case .trabajando: return "circle.dotted"
            case .espera: return "hand.raised.fill"
            case .parada: return "pause.circle.fill"
            case .fallo: return "exclamationmark.triangle.fill"
            }
        }
        /// Lo que pide a Juan va primero: te espera, falló, parada, trabajando y al final lo terminado.
        var orden: Int { [.espera: 0, .fallo: 1, .parada: 2, .trabajando: 3, .terminada: 4][self] ?? 5 }
    }
    enum Accion: String { case ninguna = "", responder, otraVez = "otra_vez" }
    struct Paso: Equatable { var texto: String; var ok: Bool; var falta: Bool }
    struct Tarea: Equatable, Identifiable {
        var id: String; var que: String; var creado: Double; var quedo: Quedo
        var pasos: [Paso]; var porque: String; var necesita: String; var accion: Accion
        /// Sigue en curso: se puede cancelar solo esa (Find by ALMA; Hub cuatroCancelarPedido_, cancelar_pedido).
        var cancelable: Bool = false
        /// El botón de la tarjeta, o nil.
        var boton: String? {
            switch accion {
            case .responder: return "Responder en sus pestañas"
            case .otraVez: return "Pedirla otra vez"
            case .ninguna: return nil
            }
        }
    }

    static func tareas(_ lista: [[String: Any]]?) -> [Tarea] {
        let L: [Tarea] = (lista ?? []).compactMap { d in
            let id = s(d["id"]), que = s(d["que"])
            guard !id.isEmpty, !que.isEmpty, let q = Quedo(rawValue: s(d["quedo"])) else { return nil }
            let pasos = ((d["pasos"] as? [[String: Any]]) ?? []).compactMap { p -> Paso? in
                let t = s(p["t"]); return t.isEmpty ? nil : Paso(texto: t, ok: (p["ok"] as? Bool) ?? true, falta: (p["falta"] as? Bool) == true)
            }
            return Tarea(id: id, que: que, creado: (d["creado"] as? NSNumber)?.doubleValue ?? 0, quedo: q, pasos: pasos,
                         porque: s(d["porque"]), necesita: s(d["necesita"]), accion: Accion(rawValue: s(d["accion"])) ?? .ninguna,
                         cancelable: (d["cancelable"] as? Bool) == true)
        }
        // lo que pide a Juan primero; dentro de cada grupo, la más nueva primero
        return L.sorted { a, b in a.quedo.orden != b.quedo.orden ? a.quedo.orden < b.quedo.orden : a.creado > b.creado }
    }

    /// La línea corta de la sección cerrada: «3 tareas · 1 te espera».
    static func resumen(_ L: [Tarea]) -> String {
        guard !L.isEmpty else { return "Todavía no hay tareas" }
        let n = L.count, esp = L.filter { $0.quedo == .espera }.count, par = L.filter { $0.quedo == .parada || $0.quedo == .fallo }.count
        var t = n == 1 ? "1 tarea" : "\(n) tareas"
        if esp > 0 { t += " · \(esp) te espera" + (esp == 1 ? "" : "n") }
        if par > 0 { t += " · \(par) " + (par == 1 ? "parada" : "paradas") }
        return t
    }

    /// «Parar» arriba en Los 4 (Find by ALMA; Juan, 17-dic-2026: «el usuario lo puede parar o cancelar en cualquier momento,
    /// siempre va a tener ese control»): se ve mientras alguno trabaja, duerme a medio paso, está trabado o espera a Juan.
    /// Parar es apagar a todos (Hub { apagar }): guardan dónde quedaron y se retoma con «Seguir» desde la Base.
    static func puedeParar(_ vista: [String: Any]) -> Bool {
        let agentes = (vista["agentes"] as? [[String: Any]]) ?? []
        return agentes.contains { activos.contains(s($0["estado"])) || ($0["corriendo"] as? Bool) == true || espera($0) }
    }
    static let pararTitulo = "¿Parar a Los 4?"
    static let pararMensaje = "Dejan lo que hacen y guardan dónde quedaron. Puedes seguir después desde la Base. Para quitar una sola tarea, cancélala en Tareas anteriores."
    static let cancelarTitulo = "¿Cancelar esta tarea?"
    static let cancelarMensaje = "Los 4 la dejan. Lo que alcanzaron a hacer queda en Tareas anteriores. Las demás tareas siguen."

    /// Lo que va al Hub al tocar «Pedirla otra vez»: la misma tarea (sin claves ni tarjetas).
    static func otraVez(_ t: Tarea, pareceSecreto: (String) -> Bool) -> [String: String]? { pedido(t.que, pareceSecreto: pareceSecreto) }
}
