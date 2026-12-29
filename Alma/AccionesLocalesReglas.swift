import Foundation

/// Alma sin internet, lo básico (Juan, 23-dic-2026: «poder apoyar al usuario con todas las funciones locales que tenemos…
/// o sea, varias funciones que se puedan hacer sin necesidad de internet»). Qué pidió, por reglas de código: sin modelo, sin
/// red y sin sesión. Lógica pura, con sus pruebas en Pruebas/AccionesLocales. Quien lo hace: AccionesLocales.swift.
/// · Lista cerrada (`Accion`): nada de aquí manda mensajes, llama ni cambia datos.
/// · La frase ENTERA tiene que ser una de las reglas (quitando «Alma», «por favor»…). Lo que sobra («…y escríbele a Flor»),
///   una negación («no pongas…») o una duda no coincide: el pedido se guarda, no se ejecuta.
/// · Las palabras (español, inglés y portugués) viven solo en acciones-locales.json: ese archivo se cambia entero cuando el
///   Hub mande la copia única. Sin él, o roto, todo se guarda.
struct AccionesLocalesReglas {

    enum Accion: Equatable {
        case hora, fecha, queHago, queGuarde, mandarGuardados, borrarGuardados
        case temporizadorPoner(segundos: Int, nombre: String), temporizadorVer, temporizadorQuitar(cual: String)
        case linterna(Bool), camara
        case musicaParar, musicaSeguir, musicaSiguiente
        case guiaParar, guiaSeguir
        /// Lo de hoy guardado en el teléfono (Hub Decisión 173; LoDeHoyReglas): solo se lee.
        case agenda(manana: Bool), llegadas(manana: Bool), salidas(manana: Bool), hospedados, decisiones

        /// Lo de hoy trae nombres de huéspedes y decisiones: se dice, nunca va a una notificación ni a la pantalla bloqueada.
        var esDeLoDeHoy: Bool {
            switch self {
            case .agenda, .llegadas, .salidas, .hospedados, .decisiones: return true
            default: return false
            }
        }
    }

    /// Lo que se contesta en vez de lo de hoy cuando la respuesta saldría como notificación (Modo instrucción).
    static let loDeHoySoloEnVoz = "Eso lo digo solo en voz: pregúntamelo en la llamada o en el Modo calle."

    enum Entendido: Equatable {
        case hacer(Accion)
        /// Se entendió, pero falta un dato (o es una cortesía): se dice esto y no se guarda nada.
        case decir(String)
        /// No está en la lista, o hay duda: es un pedido.
        case guardar
    }

    /// Lo que contestó a «¿Los mando?». dudosa: suena a sí o a no, pero no está claro; se le pregunta otra vez y nunca va al
    /// Hub (un «sí» suelto ahí confirmaría el borrador que haya pendiente, a un huésped).
    enum SobreGuardados: String { case mandar, dejar, borrar, dudosa, otra }

    // MARK: - Los datos (acciones-locales.json)

    struct Datos: Codable {
        struct Regla: Codable { var accion: String; var frases: [String] }
        struct Respuestas: Codable { var si, relleno, quizas, no, parar, opciones, ruido: [String] }
        struct Charla: Codable { var frases: [String]; var respuesta: String }
        var version: Int
        var quitar_antes: [String]
        var quitar_despues: [String]
        var prohibido_en_nombre: [String]
        var max_palabras_nombre: Int
        var numeros: [String: Double]
        var unidades: [String: Double]
        var duraciones_fijas: [String: Double]
        var unir_duracion: [String]
        var y_media: [String]
        var reglas: [Regla]
        var respuestas: Respuestas
        var charla: [Charla]
        var guardados: [String: [String]]
    }

    let datos: Datos

    init(_ d: Datos) { datos = d }
    init?(json: Data) {
        guard let d = try? JSONDecoder().decode(Datos.self, from: json) else { return nil }
        datos = d
    }

    // MARK: - Entender

    static let faltaTiempo = "¿De cuánto tiempo? Dímelo completo, por ejemplo: temporizador de diez minutos."

    func entender(_ dicho: String) -> Entendido {
        let crudo = Self.normalizar(dicho)
        guard !crudo.isEmpty else { return .guardar }
        let t = pelar(crudo)
        if t.isEmpty { return .decir("Aquí estoy.") }   // solo «Alma», «gracias»…
        for r in datos.reglas {
            for f in r.frases {
                guard let m = Self.entera(f, t) else { continue }
                if let e = armar(r.accion, m) { return e }
            }
        }
        for c in datos.charla where c.frases.contains(where: { Self.entera($0, t) != nil }) { return .decir(c.respuesta) }
        if esSuelta(dicho) { return .decir(Self.suelta) }
        // Una palabra o puro ruido no es un pedido: no llena los lugares.
        let q = datos.respuestas, vacias = q.relleno + q.ruido
        if t.split(separator: " ").filter({ !vacias.contains(String($0)) }).count < 2 { return .decir(Self.noEntendi) }
        return .guardar
    }

    static let suelta = "Eso contestaba a algo de antes; dímelo cuando vuelva la señal."
    static let noEntendi = "No te entendí. Dímelo completo y lo guardo."

    /// ¿Es solo una respuesta («sí», «mándalo», «la B», «ajá», «cancela», «no»)? Contesta a algo que ya no se sabe qué es.
    func esSuelta(_ dicho: String) -> Bool {
        let crudo = Self.normalizar(dicho), w = crudo.split(separator: " ").map(String.init), q = datos.respuestas
        let suenan = q.si + q.no + q.quizas
        if !w.isEmpty, w.allSatisfy({ suenan.contains($0) || q.relleno.contains($0) || q.ruido.contains($0) }), w.contains(where: { suenan.contains($0) }) { return true }
        let t = pelar(crudo)
        return q.opciones.contains { Self.entera($0, t) != nil }
    }

    /// «Para», «espera», «cancela»: frena todo lo que está saliendo. Un «no» solo, no: contesta a la pregunta que esté en el aire.
    func frena(_ dicho: String) -> Bool {
        let crudo = Self.normalizar(dicho), t = pelar(crudo)
        return datos.respuestas.parar.contains { Self.entera($0, crudo) != nil || Self.entera($0, t) != nil }
    }

    /// Ya dijo que sí y van saliendo: ¿esto los para? clara: «no», «espera», «cancela», «para»; dudosa: un no dentro de otra cosa.
    enum Negativa: Equatable { case ninguna, dudosa, clara }
    func negativa(_ dicho: String) -> Negativa {
        let crudo = Self.normalizar(dicho), q = datos.respuestas, s = sobreGuardados(dicho)
        if s == .dejar || s == .borrar || frena(dicho) { return .clara }
        guard s == .dudosa, crudo.split(separator: " ").contains(where: { q.no.contains(String($0)) }) else { return .ninguna }
        return esSuelta(dicho) ? .clara : .dudosa
    }

    func sobreGuardados(_ dicho: String) -> SobreGuardados {
        let crudo = Self.normalizar(dicho), t = pelar(crudo), r = datos.respuestas
        for q in [SobreGuardados.borrar, .dejar] where (datos.guardados[q.rawValue] ?? []).contains(where: { Self.entera($0, t) != nil }) { return q }
        // Un sí en cualquier combinación («sí, por favor, mándalos»): todas sus palabras son de sí o de relleno. Con un «no»,
        // un «pero», un «menos» o cualquier otra cosa, ya no.
        let w = crudo.split(separator: " ").map(String.init).filter { !r.ruido.contains($0) }
        if w.contains(where: { r.si.contains($0) }), w.allSatisfy({ r.si.contains($0) || r.relleno.contains($0) }) { return .mandar }
        let suena = { (x: String) in r.si.contains(x) || r.no.contains(x) || r.quizas.contains(x) }
        let primera = w.first { !r.relleno.contains($0) } ?? ""
        return esSuelta(dicho) || suena(primera) || (w.count <= 4 && w.contains(where: suena)) ? .dudosa : .otra
    }

    /// nil: la frase coincidió pero no es segura (el tiempo no se entiende, el nombre trae otra cosa): se sigue buscando.
    private func armar(_ accion: String, _ m: [String: String]) -> Entendido? {
        switch accion {
        case "hora": return .hacer(.hora)
        case "fecha": return .hacer(.fecha)
        case "que_hago": return .hacer(.queHago)
        case "que_guarde": return .hacer(.queGuarde)
        case "mandar_guardados": return .hacer(.mandarGuardados)
        case "borrar_guardados": return .hacer(.borrarGuardados)
        case "temporizador_poner":
            guard let s = segundos(m["dur"] ?? ""), let n = nombre(m["nombre"]) else { return nil }
            return .hacer(.temporizadorPoner(segundos: s, nombre: n))
        case "temporizador_sin_tiempo": return .decir(Self.faltaTiempo)
        case "temporizador_ver": return .hacer(.temporizadorVer)
        case "temporizador_quitar":
            if m["todos"] != nil { return .hacer(.temporizadorQuitar(cual: "todos")) }
            guard let c = nombre(m["cual"]) else { return nil }
            return .hacer(.temporizadorQuitar(cual: c))
        case "linterna_prender": return .hacer(.linterna(true))
        case "linterna_apagar": return .hacer(.linterna(false))
        case "camara": return .hacer(.camara)
        case "musica_parar": return .hacer(.musicaParar)
        case "musica_seguir": return .hacer(.musicaSeguir)
        case "musica_siguiente": return .hacer(.musicaSiguiente)
        case "guia_parar": return .hacer(.guiaParar)
        case "guia_seguir": return .hacer(.guiaSeguir)
        case "agenda_hoy": return .hacer(.agenda(manana: false))
        case "agenda_manana": return .hacer(.agenda(manana: true))
        case "llegadas_hoy": return .hacer(.llegadas(manana: false))
        case "llegadas_manana": return .hacer(.llegadas(manana: true))
        case "salidas_hoy": return .hacer(.salidas(manana: false))
        case "salidas_manana": return .hacer(.salidas(manana: true))
        case "hospedados": return .hacer(.hospedados)
        case "decisiones": return .hacer(.decisiones)
        default: return nil   // una acción que esta versión de la app no conoce: se guarda
        }
    }

    /// El nombre libre de un temporizador: corto y sin nada que parezca otra orden. "" si no dijo; nil si no es seguro.
    private func nombre(_ x: String?) -> String? {
        guard let x, !x.isEmpty else { return "" }
        let p = x.split(separator: " ").map(String.init)
        guard p.count <= datos.max_palabras_nombre, !p.contains(where: { datos.prohibido_en_nombre.contains($0) }) else { return nil }
        return x
    }

    // MARK: - El texto

    /// Minúsculas, sin acentos ni signos; «1.5» queda «1_5» y «10min», «10 min».
    static func normalizar(_ s: String) -> String {
        var t = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        for (de, a) in [("['’´`]", ""), ("([0-9])[.,]([0-9])", "$1_$2"), ("[^a-z0-9_]+", " "), ("([0-9])([a-z])", "$1 $2"), (" +", " ")] {
            t = t.replacingOccurrences(of: de, with: a, options: .regularExpression)
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Sin «Alma», «por favor», «gracias»… al principio y al final.
    func pelar(_ s: String) -> String {
        var t = s, cambio = true
        while cambio {
            cambio = false
            for q in datos.quitar_antes {
                if t == q { return "" }
                if t.hasPrefix(q + " ") { t = String(t.dropFirst(q.count + 1)); cambio = true }
            }
            for q in datos.quitar_despues {
                if t == q { return "" }
                if t.hasSuffix(" " + q) { t = String(t.dropLast(q.count + 1)); cambio = true }
            }
        }
        return t
    }

    /// La frase entera contra una regla; lo que tomó cada nombre (dur, nombre, cual, todos). nil: no es esa.
    private static func entera(_ regla: String, _ t: String) -> [String: String]? {
        guard let re = try? NSRegularExpression(pattern: "^(?:" + regla + ")$") else { return nil }
        guard let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        var r: [String: String] = [:]
        for n in ["dur", "nombre", "cual", "todos"] where regla.contains("(?<" + n + ">") {
            if let x = Range(m.range(withName: n), in: t) { r[n] = String(t[x]) }
        }
        return r
    }

    // MARK: - Cuánto tiempo

    /// «10 minutos», «una hora y media», «2 min 30 seg», «thirty five minutes», «meia hora». Tiene que gastar TODAS las palabras;
    /// si no, nil («10 minutos y prende la linterna», «las cinco»).
    func segundos(_ texto: String) -> Int? {
        let w = texto.split(separator: " ").map(String.init)
        var i = 0, total = 0.0, ultima = Double.infinity, hay = false
        func sigue(_ frases: [String]) -> String? {
            frases.sorted { $0.count > $1.count }.first { f in
                let p = f.split(separator: " ").map(String.init)
                return i + p.count <= w.count && Array(w[i..<(i + p.count)]) == p
            }
        }
        while i < w.count {
            if hay, ultima > 0, let m = sigue(datos.y_media) {   // «una hora Y MEDIA»
                total += ultima / 2; ultima = 0; i += m.split(separator: " ").count; continue
            }
            if hay, datos.unir_duracion.contains(w[i]) { i += 1; if i >= w.count { return nil } }
            if !hay, let f = sigue(Array(datos.duraciones_fijas.keys)), let v = datos.duraciones_fijas[f] {
                total += v; ultima = 0; hay = true; i += f.split(separator: " ").count; continue
            }
            guard let (n, pasos) = numero(w, desde: i), i + pasos < w.count, let u = datos.unidades[w[i + pasos]], u < ultima else { return nil }
            total += n * u; ultima = u; hay = true; i += pasos + 1
        }
        guard hay, total >= 1, total < 1_000_000 else { return nil }
        return Int(total.rounded())
    }

    /// Un número en cifras o en palabras («treinta y cinco»), y cuántas palabras gastó.
    private func numero(_ w: [String], desde i: Int) -> (Double, Int)? {
        if w[i].range(of: "^[0-9]{1,6}(_[0-9]{1,2})?$", options: .regularExpression) != nil {   // «1.500» no se sabe si es mil o uno y medio
            return Double(w[i].replacingOccurrences(of: "_", with: ".")).map { ($0, 1) }
        }
        guard let n = datos.numeros[w[i]] else { return nil }
        guard n >= 20, n.truncatingRemainder(dividingBy: 10) == 0 else { return (n, 1) }
        var j = i + 1
        if j < w.count, datos.unir_duracion.contains(w[j]) { j += 1 }
        if j < w.count, let u = datos.numeros[w[j]], u < 10 { return (n + u, j - i + 1) }
        return (n, 1)
    }

    // MARK: - Lo que dice

    /// Una sola vez cada vez que se va la señal: que está en modo limitado y qué puede hacer.
    static let queHago = "Puedo darte la hora, decirte tu agenda y quién llega o sale, poner temporizadores, prender la linterna, abrir la cámara y tus apps, manejar tu música y la guía de camino, y guardar lo que me pidas."
    static let limitado = "Estoy sin internet, en modo limitado. " + queHago

    private static let dias = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
    static let meses = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]

    /// «Son las 3 y 5 de la tarde.» (la zona del teléfono, la de `cal`)
    static func fraseHora(_ d: Date, _ cal: Calendar) -> String {
        let h = cal.component(.hour, from: d), m = cal.component(.minute, from: d), h12 = h % 12 == 0 ? 12 : h % 12
        let parte = h < 6 ? "de la madrugada" : h < 12 ? "de la mañana" : h < 19 ? "de la tarde" : "de la noche"
        return (h12 == 1 ? "Es la 1" : "Son las \(h12)") + (m == 0 ? "" : " y \(m)") + " " + parte + "."
    }
    static func fraseFecha(_ d: Date, _ cal: Calendar) -> String {
        let c = cal.dateComponents([.weekday, .day, .month, .year], from: d)
        return "Hoy es \(dias[((c.weekday ?? 1) - 1) % 7]) \(c.day ?? 1) de \(meses[((c.month ?? 1) - 1) % 12]) de \(c.year ?? 0)."
    }

    static func fraseLinterna(prendida: Bool, quedo: Bool, hay: Bool) -> String {
        if !hay { return "Este aparato no tiene linterna." }
        if quedo != prendida { return prendida ? "No pude prender la linterna: puede que la cámara la esté usando." : "No pude apagar la linterna." }
        return prendida ? "Linterna prendida." : "Linterna apagada."
    }

    static func fraseMusica(_ a: Accion, ok: Bool, conectada: Bool) -> String {
        guard ok else { return conectada ? "Spotify no lo hizo." : "No pude: Spotify no está conectado con la app." }
        switch a {
        case .musicaParar: return "Música en pausa."
        case .musicaSiguiente: return "Pasé a la siguiente."
        default: return "Sigue la música."
        }
    }

    /// La guía con lo que ya está en el teléfono. Empezar una nueva sí necesita internet.
    static func fraseGuiaSeguir(activa: Bool, llego: Bool, destino: String, proximo: String, faltan: String, minutos: Int) -> String {
        if !activa { return "No hay una guía en curso. Para empezar una hace falta internet." }
        if llego { return "Ya llegaste a \(destino)." }
        let p = proximo.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return "La guía sigue hacia \(destino)." + (p.isEmpty ? "" : " " + (faltan.isEmpty ? "" : "En \(faltan): ") + p + ".") + (minutos > 0 ? " Faltan \(minutos) min." : "")
    }
    static func fraseGuiaParar(habia: Bool, sigue: Bool) -> String {
        !habia ? "No hay una guía en curso." : sigue ? "No pude parar la guía." : "Paré la guía."
    }

    /// La respuesta del temporizador está escrita para el modelo («pregúntale cuál»): aquí se dice a la persona. `avisos`
    /// false: el iPhone no deja avisar, así que con Alma cerrada no sonaría.
    static func fraseTemporizador(_ r: String, puesto: Bool, error: Bool, avisos: Bool) -> String {
        if r.contains("pregúntale") { return "Hay varios temporizadores. Dime cuál, o di: quita todos los temporizadores." }
        return r + (puesto && !error && !avisos ? " Pero deja Alma abierta: los avisos del iPhone están apagados." : "")
    }
}
