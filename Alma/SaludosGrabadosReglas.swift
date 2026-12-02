import Foundation

/// Saludos grabados (Hub #724; Juan, 17-nov-2026: «reducir el tiempo de conexión inicial en llamadas con ElevenLabs: unos 50
/// saludos pregrabados con la voz de Alma en diferentes tonos para responder de inmediato mientras conecta, y un mensaje
/// pregrabado de respaldo si la conexión falla o no se escucha nada, pidiendo reiniciar la llamada»). Lógica pura, con sus
/// pruebas en Pruebas/SaludosGrabados. Lo que toca iOS: SaludosGrabados.swift (bajar, guardar y sonar) y VozNativa.swift.
/// · El Hub los graba con la voz de Alma (apps-script/saludosgrabados.js) y la app los guarda en el teléfono.
/// · Al abrir la llamada, pasada la señal, suena uno al instante (nunca el mismo dos veces seguidas) y ElevenLabs ya no
///   saluda: Alma solo escucha. Solo donde Alma abriría con el Saludo variado; si Juan ya habla, no suena.
/// · Aviso de volver a llamar: si la llamada termina porque no conectó (o se cayó y no se pudo seguir), Alma lo dice con su voz.
enum SaludosGrabadosReglas {
    /// El id del Aviso de volver a llamar (los saludos son s01…s50).
    static let aviso = "aviso"
    /// Sigo conectando (guardia 2-dic-2026, Hub pedido pc1796204803789): la frase que suena si la ficha pasa de 4 s
    /// (InicioVoz.sigoConectando). No es un saludo: nunca sale al azar.
    static let conecta = "conecta"
    /// Variedad (Juan, 2-dic-2026: «agregar más variedad a esos mensajes para que no sea siempre lo mismo»): Sigo conectando
    /// también puede venir en variantes conecta2…conecta9 (el Hub las graba con la misma voz y el mismo modelo que la llamada:
    /// docs/voz-llamada-frases.md). Suena una, nunca la misma de la vez anterior.
    static func esConecta(_ id: String) -> Bool { id == conecta || id.range(of: "^conecta[2-9]$", options: .regularExpression) != nil }
    /// Los saludos son s01…s50: lo demás (el aviso, Sigo conectando y lo que venga) nunca sale como saludo.
    static func esSaludo(_ id: String) -> Bool { id.range(of: "^s[0-9]{1,3}$", options: .regularExpression) != nil }
    /// Cada cuánto se le pregunta al Hub como mucho, y cuántas vueltas seguidas mientras faltan (cada una graba hasta 12).
    static let cadaCuanto: TimeInterval = 90
    static let vueltas = 6

    /// Dónde se abre la llamada (lo que decide si Alma saludaría con el Saludo variado).
    struct Llamada {
        var alma = true            // no Claudio ni Alma que vuelve de Claudio
        var reabierta = false      // tras un corte: abre con su frase
        var porAviso = false       // Alma abre para contar un resultado
        var pantalla = false       // tres toques en el navegador: «Hola, ahora lo veo»
        var conferencia = false    // la nombraron en conferencia (o el Modo Inicio)
        var conPedido = false      // dijeron el pedido junto con «Alma»
        var juanHabla = false      // ya hablaba al conectar
        var sinRed = false         // va con la voz de respaldo
    }

    /// ¿Suena un saludo grabado? Igual que el Saludo variado: no con otra frase de apertura ni si Juan ya habla.
    static func toca(_ l: Llamada) -> Bool {
        guard l.alma, !l.reabierta, !l.porAviso, !l.pantalla, !l.juanHabla, !l.sinRed else { return false }
        if l.conferencia && l.conPedido { return false }
        return true
    }

    /// Uno al azar entre los saludos guardados, nunca el último que sonó.
    static func elegir(_ ids: [String], ultimo: String?, azar: (Int) -> Int = { Int.random(in: 0..<$0) }) -> String? {
        otra(ids.filter(esSaludo), ultimo: ultimo, azar: azar)
    }
    /// Una de las Sigo conectando guardadas, nunca la de la vez anterior.
    static func elegirConecta(_ ids: [String], ultimo: String?, azar: (Int) -> Int = { Int.random(in: 0..<$0) }) -> String? {
        otra(ids.filter(esConecta), ultimo: ultimo, azar: azar)
    }
    /// Una al azar de la lista, distinta de la última (si hay más de una).
    static func otra<T: Equatable>(_ l: [T], ultimo: T?, azar: (Int) -> Int = { Int.random(in: 0..<$0) }) -> T? {
        let opciones = l.count > 1 ? l.filter { $0 != ultimo } : l
        return opciones.isEmpty ? nil : opciones[min(opciones.count - 1, max(0, azar(opciones.count)))]
    }

    // MARK: - «Sigo en eso, ya casi» en la conferencia (Hub vozWebVincular)

    /// Lo que manda el Hub al vincular una llamada de la conferencia: `esperas` (varias frases, cada una con su audio en el
    /// formato de la llamada) o, un Hub de antes, `espera` (una sola). Solo las del mismo formato que la llamada.
    struct Espera: Equatable { let pcm: Data; let texto: String }
    static func esperas(_ j: [String: Any]?, hz: Double) -> (lista: [Espera], tras: Double) {
        var crudas = (j?["esperas"] as? [[String: Any]]) ?? []
        if crudas.isEmpty, let e = j?["espera"] as? [String: Any] { crudas = [e] }
        var lista: [Espera] = [], tras = 15.0
        for e in crudas {
            guard (e["hz"] as? NSNumber)?.doubleValue == hz, let a = e["audio"] as? String, let pcm = Data(base64Encoded: a), pcm.count >= 2 else { continue }
            lista.append(Espera(pcm: pcm.count % 2 == 0 ? pcm : pcm.dropLast(), texto: e["texto"] as? String ?? ""))
            if let t = (e["tras"] as? NSNumber)?.doubleValue { tras = t }
        }
        return (lista, max(5, tras))
    }

    /// El primer mensaje para ElevenLabs cuando ya sonó un saludo grabado: vacío (Alma escucha), salvo un tema por retomar.
    static func primerMensaje(retomar: String?) -> String { retomar ?? "" }

    // MARK: - Un solo saludo (Juan, 25-nov-2026)

    /// Juan: «estamos haciendo 2 saludos: el saludo automático con la voz pregrabada y luego otro saludo cuando se conecta.
    /// Eso tenemos que eliminarlo». El saludo tiene un solo dueño: si ya sonó el grabado y en la llamada todavía no se dijo
    /// nada, ya saludó. Entonces la voz que entra después (ElevenLabs, la voz local o la híbrida, en cualquier modo) no
    /// saluda: escucha a Juan, o dice el tema por retomar sin volver a saludar. Si ya hablaron, su frase sí va (un corte a
    /// media plática: «¿Qué me decías?»).
    static func yaSaludo(sono: Bool, dichas: Int) -> Bool { sono && dichas == 0 }

    /// La frase con la que abre la voz que entra: la suya, o, si ya saludó el grabado, el primer mensaje de arriba.
    static func fraseAlEntrar(_ frase: String, yaSaludo: Bool, retomar: String?) -> String {
        yaSaludo ? primerMensaje(retomar: retomar) : frase
    }

    /// ¿Hay que preguntarle al Hub? Si la versión cambió, si faltan, si falta Sigo conectando (no cambia la versión) o si
    /// nunca se pidió; como mucho cada `cadaCuanto`.
    static func pedir(version: String?, local: String, completo: Bool, ultimo: Date?, ahora: Date, faltaConecta: Bool = false) -> Bool {
        if let u = ultimo, ahora.timeIntervalSince(u) < cadaCuanto { return false }
        if let v = version, !v.isEmpty, v != local { return true }
        return local.isEmpty || !completo || faltaConecta
    }

    /// Lo que se manda al Hub: los que ya tiene (con su versión), para recibir solo los que faltan.
    static func pedido(token: String, sesion: String, version: String, tiene: [String]) -> [String: Any] {
        ["hub": 1, "action": "vozSaludosGrabados", "token": token, "session": sesion, "version": version, "tiene": tiene.sorted(), "conecta": true, "variantes": true]
    }

    /// Lo que contestó el Hub: la versión, si ya están todos y los clips nuevos (id → mp3 en base64).
    struct Respuesta: Equatable { let version: String; let completo: Bool; let clips: [String: String] }
    static func respuesta(_ j: [String: Any]?) -> Respuesta? {
        guard let j, (j["ok"] as? Bool) == true, let v = j["version"] as? String, !v.isEmpty else { return nil }
        var clips: [String: String] = [:]
        for c in (j["clips"] as? [[String: Any]]) ?? [] {
            if let id = c["id"] as? String, id.range(of: "^[a-z0-9]{1,12}$", options: .regularExpression) != nil, let mp3 = c["mp3"] as? String, !mp3.isEmpty { clips[id] = mp3 }
        }
        return Respuesta(version: v, completo: (j["completo"] as? Bool) == true, clips: clips)
    }
}
