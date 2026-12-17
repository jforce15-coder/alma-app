import Foundation

/// Las cuatro intenciones de Find by ALMA (Hub docs/GLOSARIO.md «Cuatro intenciones»; Juan, 17-dic-2026). Lo que Juan pide
/// al navegador, escrito en la Pregunta de Los 4 o dicho en «Navega con la voz», es una de cuatro cosas:
///   1. un trámite («tengo que hacer el trámite de la nacionalidad española»): primero el Plan del trámite (los pasos, que
///      Juan revisa y cambia), y con «Empezar» Los 4 van a la primera página oficial y lo hacen;
///   2. una sección de un sitio, mejor el oficial («el pago de autónomos de la seguridad social»): la navegación por voz
///      busca, abre el sitio oficial y entra a la sección (NavegadorVozReglas.elegirSitio);
///   3. las mejores opciones en Google («muéstrame las cinco mejores opciones de hoteles en Madrid»): los primeros sitios
///      distintos de los resultados, numerados, y «abre la 2»;
///   4. una página específica (una dirección): se abre tal cual.
/// Lo demás de varios pasos que no es trámite (comparar precios) va a Los 4 como antes, sin plan. Una sola regla, sin
/// pantalla; la usan PreguntaLos4Vista.swift y NavegadorVoz.swift. Se prueba sola: Pruebas/NavegacionIdeal.
enum IntencionReglas {
    enum Intencion: Equatable {
        case nada
        case secreto                  // una clave o una tarjeta: no se manda a nadie
        case tramite(String)          // 1: primero el plan
        case seccion(String)          // 2: un sitio (el oficial gana) y su sección
        case mejores(String, Int)     // 3: las N mejores en Google («» = las de la búsqueda que ya está abierta)
        case pagina(String)           // 4: una dirección
        case tarea(String)            // varios pasos que no son un trámite: a Los 4, sin plan
    }

    private static func llano(_ t: String) -> String { NavegadorVozReglas.llano(t) }

    // MARK: - Trámite

    /// Palabras de trámite. Escrito basta una; dicho en voz (con una página abierta «llévame a la solicitud» o «muéstrame
    /// los trámites» es navegar a esa sección) hace falta la palabra trámite y que pida hacerlo («hacer», «tengo que»…).
    static let deTramite = ["tramite", "tramites", "tramitar", "solicitar", "solicitud", "renovar", "renovacion", "sacar cita",
                            "pedir cita", "inscribir", "inscripcion", "nacionalidad", "pasaporte", "visa", "residencia", "empadronar",
                            "empadronamiento", "declaracion de la renta", "paso a paso"]
    static let deTramiteVoz = ["tramite", "tramites", "tramitar", "paso a paso"]
    static let deHacerVoz = ["hacer", "tengo que", "tramitar", "empezar", "iniciar", "ayudame", "encargate", "paso a paso"]

    static func esTramite(_ t: String, voz: Bool) -> Bool {
        let n = " " + llano(t) + " "
        func tiene(_ L: [String]) -> Bool { L.contains { n.contains(" " + $0 + " ") } }
        return voz ? tiene(deTramiteVoz) && tiene(deHacerVoz) : tiene(deTramite)
    }

    // MARK: - Las mejores opciones

    static let numeros: [String: Int] = ["una": 1, "uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
                                         "ocho": 8, "nueve": 9, "diez": 10]
    static let ordinales: [String: Int] = ["primera": 1, "primero": 1, "primer": 1, "segunda": 2, "segundo": 2, "tercera": 3,
                                           "tercero": 3, "tercer": 3, "cuarta": 4, "cuarto": 4, "quinta": 5, "quinto": 5]
    static let mejoresPorDefecto = 5, mejoresMax = 10

    private static func numero(_ w: String) -> Int? { Int(w) ?? numeros[w] }

    /// «las cinco mejores opciones de hoteles en Madrid» → («hoteles en madrid», 5); «top 3 de cafeterías» → («cafeterias», 3);
    /// «muéstrame las mejores opciones» → («», 5). nil si no pide las mejores.
    static func mejores(_ t: String) -> (consulta: String, n: Int)? {
        let w = llano(t).split(separator: " ").map(String.init)
        guard let i = w.firstIndex(where: { $0 == "mejores" || $0 == "top" }) else { return nil }
        var n = mejoresPorDefecto, desde = i + 1
        if w[i] == "top" {
            guard i + 1 < w.count, let k = numero(w[i + 1]) else { return nil }
            n = k; desde = i + 2
        } else if i > 0, let k = numero(w[i - 1]) { n = k }
        else if i + 1 < w.count, let k = numero(w[i + 1]) { n = k; desde = i + 2 }   // «mejores 5 hoteles»
        // «mejores» solo cuenta si pide opciones o resultados, o si dice cuántas («las 5 mejores pizzerías»).
        let pideOpciones = desde < w.count && ["opciones", "resultados", "sitios", "paginas", "lugares"].contains(w[desde])
        let dijoCuantas = w[i] == "top" || (i > 0 && numero(w[i - 1]) != nil) || desde == i + 2
        guard pideOpciones || dijoCuantas else { return nil }
        var resto = Array(w[min(desde, w.count)...])
        let relleno: Set<String> = ["opciones", "resultados", "sitios", "paginas", "lugares", "de", "del", "para", "en", "google", "que", "hay", "por", "favor"]
        while let p = resto.first, relleno.contains(p) { resto.removeFirst() }
        if resto.count >= 2, resto[resto.count - 2] == "en", resto.last == "google" { resto.removeLast(2) }
        return (resto.joined(separator: " "), max(1, min(mejoresMax, n)))
    }

    /// Los primeros N sitios distintos de los resultados del buscador, en el orden en que los puso (sin el buscador, sin
    /// Google y nada que pague, envíe o borre).
    static func mejores(_ elementos: [NavegadorVozReglas.Elemento], _ n: Int) -> [NavegadorVozReglas.Elemento] {
        var vistos = Set<String>(), L: [NavegadorVozReglas.Elemento] = []
        for e in elementos {
            let d = e.dominio.lowercased()
            guard !d.isEmpty, !NavegadorVozReglas.esBuscador(d), !d.contains("google"), !e.sensible, !e.riesgo,
                  e.rol == "enlace", !e.nombre.trimmingCharacters(in: .whitespaces).isEmpty, !vistos.contains(d) else { continue }
            vistos.insert(d); L.append(e)
            if L.count >= n { break }
        }
        return L
    }

    /// «abre la 3», «la tercera», «opción 2», «el número 1» → 3, 3, 2, 1. Solo cuenta si no dice otra cosa.
    static func elegida(_ dicho: String) -> Int? {
        var w = llano(dicho).split(separator: " ").map(String.init)
        let antes: Set<String> = ["abre", "abrir", "abreme", "ve", "a", "entra", "elige", "escoge", "quiero", "dame", "la", "el",
                                  "opcion", "numero", "resultado", "sitio", "pagina", "por", "favor"]
        w.removeAll { antes.contains($0) }
        guard w.count == 1 else { return nil }
        return numero(w[0]) ?? ordinales[w[0]]
    }

    /// La dirección de un resultado (el sitio y su ruta).
    static func direccion(_ e: NavegadorVozReglas.Elemento) -> String {
        "https://" + e.dominio + (e.ruta.hasPrefix("/") ? e.ruta : "/" + e.ruta)
    }

    // MARK: - LA regla

    /// `pedido`: lo que ya decidió Los4ToqueReglas.clasificar (navegar, tarea o secreto). `voz`: dicho en «Navega con la voz».
    static func intencion(_ texto: String, pedido: Los4ToqueReglas.Pedido, voz: Bool) -> Intencion {
        switch pedido {
        case .nada: return .nada
        case .secreto: return .secreto
        case .navegar(let x):
            if Los4ToqueReglas.esDireccion(x) { return .pagina(x) }
            if let m = mejores(x) { return .mejores(m.consulta, m.n) }
            return esTramite(x, voz: voz) ? .tramite(x) : .seccion(x)
        case .tarea(let x):
            if let m = mejores(x) { return .mejores(m.consulta, m.n) }
            if esTramite(x, voz: voz) { return .tramite(x) }
            return voz ? .seccion(x) : .tarea(x)   // en voz, como antes: navegar
        }
    }

    // MARK: - Frases

    static let fraseTramite = "Es un trámite: primero te muestro los pasos para que los revises."
    static let fraseMejoresDeQue = "¿Las mejores de qué? Dime, por ejemplo: «las cinco mejores opciones de hoteles en Madrid»."
    static func fraseMejores(_ L: [NavegadorVozReglas.Elemento]) -> String {
        guard !L.isEmpty else { return NavegadorVozReglas.fraseSinResultados }
        let lista = L.enumerated().map { i, e in
            "\(i + 1), " + NavegadorVozReglas.corto(e.nombre, 40) + (SitioSeguroReglas.oficial(e.dominio).isEmpty ? "" : " (oficial)")
        }.joined(separator: "; ")
        return (L.count == 1 ? "Encontré una: " : "Estas son las \(L.count) mejores: ") + lista + ". Dime «abre la 2», por ejemplo."
    }
    static func fraseAbro(_ e: NavegadorVozReglas.Elemento) -> String { "Abro «" + NavegadorVozReglas.corto(e.nombre, 40) + "»." }
    static let fraseSecreto = "Eso parece una clave o una tarjeta: escríbelo tú en la página, Los 4 no lo reciben."
}
