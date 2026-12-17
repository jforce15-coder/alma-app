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

    /// Cómo se ve la Pregunta de Los 4: lo decide Juan en la prueba (banco A · B · C). Se construye la recomendada.
    enum Estilo: String { case tarjetas, centro, conversacion }
    static let estilo: Estilo = .centro

    static let activos: Set<String> = ["trabajando", "durmiendo", "trabado"]
    private static let partesVivas: Set<String> = ["tomada", "trabada", "libre"]

    private static func s(_ x: Any?) -> String { (x as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// ¿Alguno espera algo de Juan? (lo mismo que Los4MapaReglas.necesita, sin la frase)
    private static func espera(_ a: [String: Any]) -> Bool {
        a["pide"] is [String: Any] || a["pausa"] is [String: Any] || a["compra"] != nil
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

    /// Lo que se le manda al Hub por una tarea (cuatro → pagina, modo tarea). Nada con claves ni tarjetas.
    static func pedido(_ t: String, pareceSecreto: (String) -> Bool) -> [String: String]? {
        let x = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !x.isEmpty, !pareceSecreto(x) else { return nil }
        return ["modo": "tarea", "que": String(x.prefix(280))]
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
}
