import Foundation

/// Voz local fluida (Juan, 24-nov-2026: «después de que hablo se escucha el typing y tardan muchísimo en responder. No
/// funciona como una conversación fluida»). Lógica pura, con sus pruebas en Pruebas/VozFluida. Lo que toca iOS está en
/// ClaudioLocal.swift (la conversación local de Alma, Claudio y Maricarmen).
/// Medido antes (llamadas reales del 22 al 24-nov): Juan calla → su frase escrita ~1,1 s; el Hub (acción calle, la
/// secretaria completa) de 10 a 22 s, siempre «Esto toma un rato…»; la voz gratis ~0,3 s para su primer audio. Mientras
/// tanto sonaba un tecleo sintético (Hub #651, copiado del de ElevenLabs).
/// Ahora:
///   · Si la respuesta tarda, el tecleo suave y frases de espera cortas con la misma voz local (nunca la misma dos veces
///     seguidas), espaciadas: ver abajo. Rápido, nada.
///   · Primero la respuesta rápida del Hub (acción calleRapida, vozfluida.js: sin IA o el modelo rápido, ~1-3 s). Si hace
///     falta la secretaria, el Hub manda un puente («Claro, ya lo hago.») que se dice ya, y se pide la acción calle de siempre.
///   · Duplex A (Juan eligió A, 24-nov-2026; inspirado en PersonaPlex/Moshi, con lo que ya hay): Juan la puede interrumpir
///     y Alma piensa antes con el texto parcial del dictado. El «ajá» en sus pausas ya no existe (Juan, 4-dic-2026: «empieza
///     la voz o hablarme mientras yo estoy a media instrucción… primero distrae y después confunde»).
///   · Paciente (Juan, 4-dic-2026): si Juan sigue hablando mientras Alma piensa, no era el final de su idea: el tecleo y la
///     frase de espera callan al instante, lo pensado se tira y lo nuevo se junta con lo de antes en el mismo pedido
///     (`retoma`). Ni el tecleo ni una frase de espera empiezan mientras se oye su voz (`calladoParaSonar`).
///   · Cada turno deja el tiempo de cada tramo en el Hub (acción vozLocal, evento turno: VOZ_LOCAL_TIEMPOS).
/// Metas: primera palabra ≤ 2 s tras callar Juan en lo simple; ≤ 4 s con la secretaria (contando el puente).
/// Alma no se queda callada ni dice «sin internet» con red (Juan, 24-nov-2026, build 443: «Alma saluda y luego nunca
/// responde… el tap tap sí me gustaba; lo que me preocupa es no saber si Alma está trabajando o se quedó frenada»):
///   · El tecleo vuelve (suave) como señal de «estoy trabajando»: empieza `tecleoTras` después de que Juan calla y para
///     cuando Alma habla (también mientras suena una frase de espera). Interruptor en Ajustes → Voces locales.
///     Desde el 10-dic-2026 solo cuando trabaja (la secretaria) o si tarda más de `tecleoSinSaber` s: la plática normal va sin tecleo, como ElevenLabs.
///   · Las frases de espera, espaciadas para no encimarse con el tecleo: a los `esperaPrimera` y `esperaSegunda` s y, si
///     sigue, un aviso («Sigo en eso, te aviso.» o una de sus variantes) a los `esperaAviso` s. La respuesta llega cuando llegue (`esperaCompleto`).
///   · En pantalla: «Pensando…» y, pasados `sigueTras` s, «Sigo en eso…».
///   · «Sin internet» solo con la red caída de verdad (NWPathMonitor: RespaldoReglas.sinInternet).
enum VozFluidaReglas {

    // MARK: - La frase de espera (con el tecleo)

    /// Guardia 4-dic-2026 (pedido pc1796399207361): en Modo calle sonaron «Ahorita te digo» (4 s) y el puente del Hub (7 s,
    /// cuenta como la segunda), el aviso esperaba a los 18 s y Juan colgó a los 16 s sin oír nada más. Ahora la segunda va a
    /// los 8 s y el aviso honesto («Sigo en eso, te aviso.») a los 12 s; ninguna sale a menos de `esperaHueco` s de la anterior.
    static let esperaPrimera: TimeInterval = 4, esperaSegunda: TimeInterval = 8, esperaAviso: TimeInterval = 12
    static let esperaHueco: TimeInterval = 3.5
    /// Variedad (Juan, 2-dic-2026: «agregar más variedad a esos mensajes para que no sea siempre lo mismo»): al menos cinco
    /// por intención, y nunca una de las últimas que se dijeron en la llamada (`recientes`).
    static let frasesEspera = ["Mmm, déjame ver.", "Un momento.", "Dame un segundo.", "A ver.", "Déjame revisar.", "Ahorita te digo."]
    static let frasesSigue = ["Sigo en eso.", "Ya casi.", "Un momento más.", "Ya casi lo tengo.", "Sigo revisando."]
    /// La tercera, si el Hub tarda mucho: Alma avisa que sigue y que contestará en cuanto tenga la respuesta.
    static let frasesAviso = ["Sigo en eso, te aviso.", "Esto tarda un poquito; te aviso.", "Sigo trabajando en eso y te cuento.",
                              "Todavía estoy en eso; en cuanto lo tenga, te digo.", "Va tardando, pero sigo; te aviso."]
    /// Todas las frases de espera (las que la voz híbrida guarda con la voz de Alma).
    static var todasLasEsperas: [String] { frasesEspera + frasesSigue + frasesAviso }
    /// Cuántas de las últimas frases de espera no se repiten.
    static let recientesMax = 4

    /// ¿Ya toca una frase de espera? `dichas`: cuántas sonaron en este turno (el puente del Hub cuenta como la primera).
    /// Como mucho tres por turno (la tercera es el aviso).
    /// `ultima`: cuándo sonó la frase anterior (o el puente) de este turno; la que sigue espera `esperaHueco` s.
    /// `juanVoz`: la última vez que se oyó a Juan mientras Alma piensa; con su voz de hace menos de `calladoParaSonar`, nada.
    static func tocaEspera(desde: Date, ahora: Date, dichas: Int, ultima: Date? = nil, juanVoz: Date? = nil) -> Bool {
        if juanHabla(juanVoz, ahora: ahora) { return false }
        if let u = ultima, ahora.timeIntervalSince(u) < esperaHueco { return false }
        let t = ahora.timeIntervalSince(desde)
        switch dichas {
        case 0: return t >= esperaPrimera
        case 1: return t >= esperaSegunda
        case 2: return t >= esperaAviso
        default: return false
        }
    }

    /// La frase que toca: de la lista de su turno y distinta de la última que se dijo (en toda la llamada).
    static func fraseEspera(dichas: Int, anterior: String?, semilla: Int) -> String {
        elegirEspera(dichas: dichas, recientes: anterior.map { [$0] } ?? [], semilla: semilla) ?? frasesEspera[0]
    }

    /// La frase que toca, de la lista de su turno (la primera, la segunda o el aviso): ninguna de las `recientes` si se puede
    /// y nunca la última. `vale`: solo las que se pueden decir con la voz de la llamada (en la voz híbrida, las que ya están
    /// guardadas con la voz de Alma). nil: ninguna vale (no se dice nada: sigue el tecleo).
    static func elegirEspera(dichas: Int, recientes: [String], semilla: Int, vale: (String) -> Bool = { _ in true }) -> String? {
        let l = (dichas <= 0 ? frasesEspera : dichas == 1 ? frasesSigue : frasesAviso).filter(vale)
        guard !l.isEmpty else { return nil }
        let i0 = ((semilla % l.count) + l.count) % l.count
        let orden = (0..<l.count).map { l[(i0 + $0) % l.count] }
        return orden.first(where: { !recientes.contains($0) }) ?? orden.first(where: { $0 != recientes.last }) ?? orden[0]
    }

    /// Las últimas frases de espera dichas en la llamada (como mucho `recientesMax`).
    static func recordar(_ recientes: [String], _ f: String) -> [String] { Array((recientes.filter { $0 != f } + [f]).suffix(recientesMax)) }

    /// Con qué voz se dice una frase de espera. Una sola voz en la llamada (Juan, 2-dic-2026: «las voces pregrabadas de textos
    /// como "sigo en eso, te aviso" no suenan con la misma voz y se escucha muy extraño»): en la voz híbrida la respuesta va
    /// con la voz de Alma de ElevenLabs, así que la frase va con su audio guardado; si no lo hay, no se dice (antes la decía
    /// la voz local, con otra voz). Sin la híbrida, todo va con la voz local: la misma de las respuestas.
    enum VozEspera: Equatable { case guardada, local, nada }
    static func vozEspera(hibrida: Bool, guardada: Bool) -> VozEspera {
        guard hibrida else { return .local }
        return guardada ? .guardada : .nada
    }

    /// Cuánto se espera al Hub: la respuesta rápida (si no llega, pasa a la secretaria) y la secretaria (hasta que llegue).
    /// La rápida: 8 s (guardia 25-nov-2026: con 16 s la app esperó 16 s y la primera palabra salió a los 30,5 s). En el Hub la
    /// respuesta rápida ya no corre herramientas lentas ni desconocidas (Hub #1028 y la guardia 25-nov), así que le bastan
    /// ~4-6 s más la llegada (3-4,4 s medidos); pasado eso, sigue la secretaria.
    static let esperaRapida: TimeInterval = 8, esperaCompleto: TimeInterval = 90

    // MARK: - El tecleo mientras piensa (vuelve: Juan, 24-nov-2026)

    /// Solo cuando trabaja de verdad (Juan, 10-dic-2026: «como ElevenLabs… no hay ningún typing hasta que empiece a procesar o a trabajar»): con `trabajando` (la secretaria va en camino) desde `tecleoTras` después de que Juan calla; si no se sabe (Claudio local), solo si la respuesta pasa de `tecleoSinSaber` s. La plática normal (respuesta rápida) va sin tecleo. En trozos cortos (`tecleoTrozo` cada `tecleoCada`). Nunca encima de Alma (ni de una frase de espera). Decisión 027 (Hub: tecleo solo trabajando).
    static let tecleoTras: TimeInterval = 0.8, tecleoCada: TimeInterval = 0.3, tecleoTrozo: TimeInterval = 0.28
    static let tecleoSinSaber: TimeInterval = 3
    /// Ningún sonido de trabajo (tecleo ni frase de espera) mientras se oye a Juan: solo con él callado al menos esto.
    static let calladoParaSonar: TimeInterval = 0.6
    static func juanHabla(_ juanVoz: Date?, ahora: Date) -> Bool { juanVoz.map { ahora.timeIntervalSince($0) < calladoParaSonar } ?? false }
    static func tocaTecleo(encendido: Bool, pensando: Bool, trabajando: Bool = false, desde: Date, ahora: Date, almaHablaHasta: Date?, juanVoz: Date? = nil) -> Bool {
        guard encendido, pensando, ahora.timeIntervalSince(desde) >= (trabajando ? tecleoTras : tecleoSinSaber), !juanHabla(juanVoz, ahora: ahora) else { return false }
        if let h = almaHablaHasta, ahora < h { return false }
        return true
    }
    /// Un trozo de tecleo (PCM 16 bits a `hz`): clics cortos de ruido que se apagan (6–10 ms), separados 70–200 ms y a veces
    /// una pausa de palabra. Suave (como mucho un décimo del volumen). La misma semilla da el mismo trozo.
    static func tecleo(segundos: Double = tecleoTrozo, semilla: UInt64, hz: Int) -> Data {
        let n = max(0, Int(segundos * Double(hz)))
        guard n > 0 else { return Data() }
        var m = [Int16](repeating: 0, count: n)
        var x = semilla &* 6364136223846793005 &+ 1442695040888963407
        func azar() -> Double {
            x = x &* 6364136223846793005 &+ 1442695040888963407
            return Double(x >> 11) / 9007199254740992.0   // 2^53: un número entre 0 y 1
        }
        var i = Int(azar() * 0.06 * Double(hz))
        while i < n {
            let largo = Int(0.006 * Double(hz)) + Int(azar() * 0.004 * Double(hz))
            let fuerza = 0.04 + azar() * 0.05
            for k in 0..<largo where i + k < n {
                let caida = exp(-Double(k) / (Double(largo) / 4))
                m[i + k] = Int16(max(-32767, min(32767, (azar() * 2 - 1) * fuerza * caida * 32767)))
            }
            i += Int((azar() < 0.15 ? 0.25 + azar() * 0.2 : 0.07 + azar() * 0.13) * Double(hz))
        }
        return m.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: - En pantalla mientras piensa

    /// «Pensando…» mientras espera la respuesta y «Sigo en eso…» pasados `sigueTras` s. nil: ya no piensa.
    static let sigueTras: TimeInterval = 8
    enum Pantalla: String { case pensando, sigue
        var texto: String { self == .pensando ? "Pensando" : "Sigo en eso" }
    }
    static func pantalla(pensando: Bool, desde: Date, ahora: Date) -> Pantalla? {
        guard pensando else { return nil }
        return ahora.timeIntervalSince(desde) >= sigueTras ? .sigue : .pensando
    }

    // MARK: - La respuesta rápida del Hub (calleRapida)

    /// guardar_aparte (Hub #1023): el Hub contesta sin escribir en la hoja; si trae por_guardar, la app manda pedidoGuardar.
    /// turno: el de la secretaria en paralelo (abajo); el Hub deja ahí su veredicto.
    static func pedidoRapido(token: String, sesion: String, texto: String, especulativo: Bool = false, puenteAnterior: String = "", turno: String = "") -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "calleRapida", "app": "alma", "token": token, "session": sesion,
                                "texto": String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1500))]
        if especulativo { b["especulativo"] = true } else { b["guardar_aparte"] = true }
        if !puenteAnterior.isEmpty { b["puente_anterior"] = puenteAnterior }
        if !turno.isEmpty, !especulativo { b["turno"] = turno }
        return b
    }
    /// Lo pensado antes se usó: que quede en el Chat con Alma (en especulativo el Hub no guarda nada). Con turno, el Hub
    /// también sabe que la rápida contestó y la secretaria en paralelo se va.
    static func pedidoGuardar(token: String, sesion: String, texto: String, hablar: String, turno: String = "") -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "calleRapida", "app": "alma", "token": token, "session": sesion,
                                "guardar": ["texto": String(texto.prefix(1500)), "hablar": String(hablar.prefix(600))]]
        if !turno.isEmpty { b["turno"] = turno }
        return b
    }

    // MARK: - La secretaria en paralelo (Hub vozparalelo.js; guardia 26-nov-2026)

    /// El 26-nov la app midió «Hub rápido 10,2 s · Hub completo 10,5 s» y el Hub, 3,4 y 7,5 s: de 3 a 7 s se iban fuera del
    /// Hub, porque la secretaria se pedía DESPUÉS de la rápida y pagaba otra vez la llegada (3-4,4 s). Ahora, si el Hub lo
    /// dice (paralelo: 1 en calleRapida), la app pide las dos a la vez con el mismo `turno`: la secretaria espera en el Hub el
    /// veredicto de la rápida. Si la rápida no la contestó el Hub grande (el Hub chico, lo pensado antes), la app se lo avisa
    /// con `pedidoSenal` (o con su `pedidoGuardar`). Si el Hub dice paralelo: 0 (VOZ_PARALELO_ON = 0), vuelve a ser en serie.
    static let claveParalelo = "voz_paralelo"
    /// Lo que dijo el Hub: nil = no dijo nada (queda lo que había); true/false = pedir o no en paralelo.
    static func paraleloDe(_ j: [String: Any]?) -> Bool? {
        guard let n = j?["paralelo"] as? NSNumber else { return nil }
        return n.intValue == 1
    }
    /// ¿Este turno va en paralelo? Solo si el Hub lo dijo y no hay ya una respuesta pensada antes que sirva.
    static func usaParalelo(hubDijo: Bool?, yaPensada: Bool) -> Bool { hubDijo == true && !yaPensada }
    /// Un id al azar para el turno (el Hub lo acepta de 6 a 40 letras, números, - y _).
    static func turnoNuevo() -> String { String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16)).lowercased() }
    static func enParalelo(_ pedido: [String: Any], turno: String) -> [String: Any] {
        var b = pedido; if !turno.isEmpty { b["en_paralelo"] = turno }; return b
    }
    /// El veredicto de una rápida que no contestó el Hub grande: «contesto» (ya habló) o «pasa» (sigue la secretaria).
    static func pedidoSenal(token: String, sesion: String, turno: String, contesto: Bool, yaRapida: String = "") -> [String: Any] {
        var s: [String: Any] = ["turno": turno, "que": contesto ? "contesto" : "pasa"]
        if !yaRapida.isEmpty { s["ya_rapida"] = String(yaRapida.prefix(60)) }
        return ["hub": 1, "action": "calleRapida", "app": "alma", "token": token, "session": sesion, "senal": s]
    }
    /// La secretaria en paralelo se fue sin hacer nada porque el Hub ya tenía la respuesta rápida.
    static func omitido(_ j: [String: Any]?) -> Bool { (j?["omitido"] as? Bool) == true }

    // MARK: - La llegada al Hub (guardia 26-nov-2026)

    /// Cada pedido lleva la hora en que sale (t_envio, ms): el Hub devuelve ms.llega (lo que tardó en llegar) y ms.total (lo
    /// de dentro del Hub). Lo que sobra de lo que midió la app es la vuelta.
    static func conEnvio(_ b: [String: Any], ahora: Date = Date()) -> [String: Any] {
        var c = b; c["t_envio"] = Int64((ahora.timeIntervalSince1970 * 1000).rounded()); return c
    }
    /// (llega, hub) en segundos, de lo que devolvió el Hub; nil si no lo dijo.
    static func hubMs(_ j: [String: Any]?) -> (llega: Double?, hub: Double?) {
        let m = j?["ms"] as? [String: Any]
        let s = { (k: String) -> Double? in (m?[k] as? NSNumber).map { $0.doubleValue / 1000 } }
        return (s("llega"), s("total"))
    }
    /// « (llega 3,1 · Hub 3,4)» para el registro de pasos; "" sin datos.
    static func desglose(llega: Double?, hub: Double?) -> String {
        var p: [String] = []
        if let l = llega { p.append(String(format: "llega %.1f", l)) }
        if let h = hub { p.append(String(format: "Hub %.1f", h)) }
        return p.isEmpty ? "" : " (" + p.joined(separator: " · ") + ")"
    }

    /// audio: con la voz híbrida (VozHibridaReglas), la respuesta ya dicha con la voz de Alma (PCM 16 bits, 24 kHz).
    /// porGuardar: el Hub no la guardó (guardar_aparte); la app la deja en el chat con pedidoGuardar.
    /// yaRapida: el Hub chico (VozChicoReglas) ya probó el modelo rápido; la app se lo dice a la secretaria (no lo repite).
    /// llega, hub: lo que tardó en llegar al Hub y lo de dentro (hubMs), para los tramos del turno.
    struct Rapida: Equatable { let hablar: String; let pasar: Bool; let puente: String; let via: String; var audio: Data? = nil; var porGuardar = false; var yaRapida = ""; var llega: Double? = nil; var hub: Double? = nil; var gif: Gif? = nil }
    /// GIF de la emoción (Hub gif.js, vozGifEmocion_; Juan, 5-dic-2026): a veces la respuesta (la rápida o la secretaria) trae
    /// gif { emocion, idea }. Solo lo manda el Hub con el administrador principal y nunca con datos, urgencias ni problemas.
    /// ClaudioLocal lo pasa a VozNativa.mostrarGif (la misma función que mostrar_gif), que lo manda a la página del inicio.
    struct Gif: Equatable { let idea: String; let emocion: String }
    static func gif(_ j: [String: Any]?) -> Gif? {
        guard let g = j?["gif"] as? [String: Any] else { return nil }
        let idea = (g["idea"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let emocion = (g["emocion"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard idea.count >= 2, idea.count <= 60, !emocion.isEmpty, emocion.count <= 20,
              emocion.unicodeScalars.allSatisfy({ CharacterSet.lowercaseLetters.contains($0) || $0 == "_" }) else { return nil }
        return Gif(idea: idea, emocion: emocion)
    }
    /// nil: no sirve (un Hub viejo sin la acción, error, sin frase): se pide la acción calle de siempre sin puente.
    static func rapida(_ j: [String: Any]?) -> Rapida? {
        guard let j, (j["ok"] as? Bool) == true else { return nil }
        let via = ((j["ms"] as? [String: Any])?["via"] as? String) ?? ""
        let limpio = { (k: String) in (j[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let m = hubMs(j)
        if (j["pasar"] as? Bool) == true { return Rapida(hablar: "", pasar: true, puente: String(limpio("puente").prefix(80)), via: via, yaRapida: String(limpio("ya_rapida").prefix(60)), llega: m.llega, hub: m.hub) }
        let h = limpio("hablar")
        var audio: Data? = nil
        if let b = j["audio"] as? String, (j["hz"] as? NSNumber)?.intValue == 24000, let a = Data(base64Encoded: b), a.count >= 2 { audio = a.count % 2 == 0 ? a : a.dropLast() }
        return h.isEmpty ? nil : Rapida(hablar: h, pasar: false, puente: "", via: via.isEmpty ? "rapida" : via, audio: audio, porGuardar: (j["por_guardar"] as? Bool) == true, llega: m.llega, hub: m.hub, gif: gif(j))
    }

    // MARK: - Duplex A · pensar antes (con el texto parcial del dictado)

    /// Con el texto parcial quieto `estableTras` y al menos `palabrasEspecular` palabras, se pide la respuesta rápida en
    /// especulativo (el Hub solo lee y no guarda nada). Una vez por texto.
    static let estableTras: TimeInterval = 0.4, palabrasEspecular = 3
    static func especular(texto: String, ultimoCambio: Date, ahora: Date, yaPedido: String?) -> Bool {
        let n = normal(texto)
        guard palabras(n).count >= palabrasEspecular, n != normal(yaPedido ?? "") else { return false }
        return ahora.timeIntervalSince(ultimoCambio) >= estableTras
    }
    /// ¿Lo pensado antes sirve para la frase final? Solo si dice lo mismo (sin mayúsculas, acentos ni signos). Si cambió, se tira.
    static func coincide(_ especulado: String?, _ final: String) -> Bool {
        guard let e = especulado else { return false }
        let a = normal(e)
        return !a.isEmpty && a == normal(final)
    }

    // MARK: - Duplex A · interrumpir

    /// Mientras Alma habla el micrófono sigue (VozNativa ya deja pasar solo lo que suena más fuerte que su eco). Juan la
    /// interrumpe de verdad si hay voz seguida `vozParaCortar` Y el dictado ya escribió `palabrasParaCortar` palabras que no
    /// son el eco de lo que ella dice. Entonces Alma se calla al instante (se tira lo que faltaba por sonar) y lo escucha.
    static let vozParaCortar: TimeInterval = 0.25, palabrasParaCortar = 2, parecidoEco = 0.6
    static func interrumpe(vozSeguida: TimeInterval, parcial: String, diciendo: String) -> Bool {
        guard vozSeguida >= vozParaCortar else { return false }
        let p = palabras(normal(parcial))
        guard p.count >= palabrasParaCortar else { return false }
        return !esEco(p, diciendo: diciendo)
    }
    /// Lo que oyó el dictado es casi todo palabras de lo que Alma está diciendo: es su eco, no Juan.
    static func esEco(_ oidas: [String], diciendo: String) -> Bool {
        let d = Set(palabras(normal(diciendo)))
        guard !d.isEmpty, !oidas.isEmpty else { return false }
        return Double(oidas.filter { d.contains($0) }.count) / Double(oidas.count) >= parecidoEco
    }
    /// La voz seguida: suma mientras hay voz; un silencio corto (< 0,15 s) no la corta, uno más largo la vuelve a cero.
    static func vozSeguida(_ antes: TimeInterval, esVoz: Bool, dt: TimeInterval, silencio: TimeInterval) -> TimeInterval {
        if esVoz { return antes + dt }
        return silencio < 0.15 ? antes : 0
    }

    // MARK: - Paciente · Juan sigue hablando mientras Alma piensa (Juan, 4-dic-2026)

    /// Llamada del 4-dic: Juan dijo «revisa si los huéspedes de tal apartamento…», hizo una pausa y siguió «…si pidieron early check-in»;
    /// Alma ya había tomado el turno, sonaba el tecleo y lo que siguió diciendo se tiraba (el micrófono no contaba mientras
    /// pensaba). Tres minutos después le preguntó «¿qué necesitabas revisar?». Ahora, mientras piensa, el micrófono sigue: si
    /// es Juan de verdad (la misma regla que para interrumpirla: voz seguida y palabras que no son el eco de su frase de
    /// espera) y dentro de `retomaVentana` desde que calló, no era el final de su idea: Alma deja de trabajar y lo escucha.
    /// Pasada la ventana (en una reunión otros hablan mientras ella busca), no se tira lo que está pensando.
    static let retomaVentana: TimeInterval = 10
    static func retoma(vozSeguida: TimeInterval, parcial: String, diciendo: String, desdeQueCallo: TimeInterval) -> Bool {
        desdeQueCallo <= retomaVentana && interrumpe(vozSeguida: vozSeguida, parcial: parcial, diciendo: diciendo)
    }

    // MARK: - Pausa natural (lecciones de PersonaPlex; Juan, 5-dic-2026)

    /// Juan vio la demo de PersonaPlex (NVIDIA): contesta tan pronto (~0,17 s en su prueba de turnos) que se siente raro.
    /// «Tenemos que agregar pausas de forma natural… y que suene mejor que lo de NVIDIA». Dos reglas:
    ///   · Piso humano: Alma nunca empieza a contestar antes de `pisoNatural` s (± `pisoVariacion`, no siempre igual) desde
    ///     que Juan calló. Entre personas el hueco entre turnos se minimiza (Stivers y otros, PNAS 2009: diez idiomas, cada
    ///     uno a menos de 250 ms de la media) y un silencio largo ya suena a problema; 0,5 s queda más lento que una máquina
    ///     de 0,17 s y antes de que el silencio parezca duda. Medido el 4-dic (VOZ_LOCAL_TIEMPOS): la primera palabra sale
    ///     a los 5,1 s o más (el fin de turno solo ya espera 1,3 s o más), así que hoy el piso no retrasa nada: queda puesto
    ///     para cuando el turno sea más rápido (un motor full-duplex por MotorDuplex o un fin de turno más listo).
    ///   · Reacción corta: si la respuesta es larga o es una búsqueda, Alma la abre con una reacción corta («Mmm…», «A ver…»)
    ///     que sale como su propia oración: la voz local la dice mientras arma la oración larga (la primera voz llega antes).
    ///     Nunca mientras Juan habla, nunca si ya sonó una frase de espera o el puente en este turno, nunca si la respuesta ya
    ///     empieza con una reacción, y nunca una de las últimas dichas en la llamada.
    /// Las dos se apagan en Ajustes → Voces locales → Pausa natural.
    static let pisoNatural: TimeInterval = 0.5, pisoVariacion: TimeInterval = 0.15

    /// El piso de este turno: `pisoNatural` con una variación pequeña según la semilla (siete escalones de 0,05 s).
    static func piso(semilla: Int) -> TimeInterval {
        let pasos = 7, i = ((semilla % pasos) + pasos) % pasos
        return pisoNatural - pisoVariacion + Double(i) * (2 * pisoVariacion / Double(pasos - 1))
    }

    /// Cuánto esperar antes de la primera palabra de la respuesta. 0: ya pasó el piso (lo normal hoy), está apagada o no se
    /// sabe cuándo calló Juan.
    static func esperaNatural(desdeQueCallo: TimeInterval?, semilla: Int, encendida: Bool = true) -> TimeInterval {
        guard encendida, let d = desdeQueCallo, d >= 0 else { return 0 }
        return max(0, piso(semilla: semilla) - d)
    }

    /// Las reacciones cortas. Neutras: sirven igual antes de un sí que de un no (por eso no hay «Claro.»). Sin «ajá».
    static let reacciones = ["Mmm…", "A ver…", "Bueno…", "Mira…", "Pues…"]
    /// Larga: desde estas palabras.
    static let palabrasReaccion = 20
    /// Primeras palabras con las que la respuesta ya reacciona sola: entonces no se le pone otra delante.
    static let yaReacciona: Set<String> = ["mmm", "mm", "a", "bueno", "mira", "pues", "claro", "vale", "listo", "si", "no", "ok", "okay",
                                           "perfecto", "oye", "ah", "eh", "uy", "vaya", "entendido", "va", "dale", "hola", "buenas", "ya"]

    /// La reacción con que abre esta respuesta, o nil. `busqueda`: la contestó la secretaria (buscó en el Hub).
    /// `audioListo`: la respuesta ya trae su voz armada (la híbrida): no se le puede poner nada delante sin otra voz.
    /// `esperasDichas`: frases de espera (o el puente) que ya sonaron en este turno. `recientes`: las últimas reacciones y
    /// frases de espera de la llamada.
    static func abreCon(respuesta: String, busqueda: Bool, audioListo: Bool, esperasDichas: Int, juanVoz: Date?, ahora: Date,
                        recientes: [String], semilla: Int, encendida: Bool = true) -> String? {
        guard encendida, !audioListo, esperasDichas == 0, !juanHabla(juanVoz, ahora: ahora) else { return nil }
        let p = palabras(normal(respuesta))
        guard let primera = p.first, !yaReacciona.contains(primera), busqueda || p.count >= palabrasReaccion else { return nil }
        let usadas = Set(recientes.map(normal)), ultima = recientes.last.map(normal)
        let i0 = ((semilla % reacciones.count) + reacciones.count) % reacciones.count
        let orden = (0..<reacciones.count).map { reacciones[(i0 + $0) % reacciones.count] }
        return orden.first(where: { !usadas.contains(normal($0)) }) ?? orden.first(where: { normal($0) != ultima })
    }

    /// La respuesta con su reacción delante (su propia oración: la voz local la dice primero).
    static func conReaccion(_ reaccion: String?, _ respuesta: String) -> String {
        guard let r = reaccion, !r.isEmpty else { return respuesta }
        return r + " " + respuesta.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - El tiempo de cada tramo

    struct Tramos: Equatable {
        /// Juan calló → su frase escrita · la respuesta rápida · la acción calle (o claudioLocal) · la frase → su primer audio ·
        /// Juan calló → la primera palabra de la respuesta · cuándo sonó la frase de espera (desde que calló).
        var dictado: Double?, rapida: Double?, completo: Double?, sintesis: Double?, total: Double?, espera: Double?
        var via = "", especulativo = false, interrumpida = false
        /// Lo que tardó cada pedido en llegar al Hub y lo de dentro del Hub (hubMs); paralelo: la secretaria se pidió a la vez.
        var rapidaLlega: Double?, rapidaHub: Double?, completoLlega: Double?, completoHub: Double?, paralelo = false
    }
    static func linea(_ t: Tramos) -> String {
        var p: [String] = []
        let f = { (n: String, x: Double?) in if let x { p.append(n + String(format: " %.1f s", x)) } }
        f("dictado", t.dictado); f("Hub rápido", t.rapida)
        if t.rapida != nil, !p.isEmpty { p[p.count - 1] += desglose(llega: t.rapidaLlega, hub: t.rapidaHub) }
        f("Hub completo", t.completo)
        if t.completo != nil, !p.isEmpty { p[p.count - 1] += desglose(llega: t.completoLlega, hub: t.completoHub) + (t.paralelo ? " en paralelo" : "") }
        f("voz", t.sintesis)
        var s = "Turno · " + p.joined(separator: " · ")
        if let x = t.total { s += String(format: " → primera palabra %.1f s", x) + (enMeta(t) ? "" : " (sobre la meta)") }
        if let e = t.espera { s += String(format: " · espera a los %.1f s", e) }
        if !t.via.isEmpty { s += " · " + t.via }
        if t.especulativo { s += " · pensado antes" }
        if t.interrumpida { s += " · interrumpida" }
        return s
    }
    /// Primera palabra ≤ 2 s sin la secretaria; ≤ 4 s con ella.
    static func enMeta(_ t: Tramos) -> Bool {
        guard let x = t.total else { return false }
        return x <= (t.completo != nil ? 4 : 2)
    }
    /// Lo que va al Hub (acción vozLocal, evento turno): solo números, nada de la plática.
    static func registro(token: String, sesion: String, modo: String, _ t: Tramos) -> [String: Any] {
        var tr: [String: Any] = [:]
        let f = { (n: String, x: Double?) in if let x { tr[n] = (x * 100).rounded() / 100 } }
        f("dictado", t.dictado); f("rapida", t.rapida); f("completo", t.completo); f("sintesis", t.sintesis); f("total", t.total); f("espera", t.espera)
        f("rapida_llega", t.rapidaLlega); f("rapida_hub", t.rapidaHub); f("completo_llega", t.completoLlega); f("completo_hub", t.completoHub)
        if t.paralelo { tr["paralelo"] = true }
        if !t.via.isEmpty { tr["via"] = String(t.via.prefix(30)) }
        if t.especulativo { tr["especulativo"] = true }
        if t.interrumpida { tr["interrumpida"] = true }
        return ["hub": 1, "action": "vozLocal", "app": "alma", "token": token, "session": sesion, "evento": "turno", "modo": modo, "tramos": tr]
    }

    // MARK: - Texto

    static func normal(_ t: String) -> String {
        let s = t.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
        let solo = s.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(solo).split(separator: " ").joined(separator: " ")
    }
    static func palabras(_ n: String) -> [String] { n.split(separator: " ").map(String.init) }
}

/// Punto de enchufe para un motor full-duplex en español (Duplex A, Juan 24-nov-2026). Hoy la voz local es por turnos con
/// trucos de duplex (interrumpir, pensar antes, el «ajá»). Un motor que oye y habla a la vez (como PersonaPlex o Moshi,
/// cuando haya uno en español que corra en el iPhone o en un servidor propio) entra así, en ClaudioLocal, en lugar del
/// dictado + Hub + HablaPorFrases, sin tocar VozNativa (que sigue hablando el idioma del socket de ElevenLabs):
///   · `oir` recibe el micrófono SIEMPRE (también mientras el motor habla; la cancelación de eco ya viene de VozNativa).
///   · `alAudio` entrega su voz en PCM 16 bits a `hz` (ClaudioLocal la emite como «audio»); `alTexto` lo que se dijo
///     (para el chat y el halo) y `alCortado` cuando Juan lo interrumpió (ClaudioLocal emite «interruption»).
///   · Las herramientas siguen en el Hub: el motor pide `alPedido` con el texto y espera `responder` (lo que dice el Hub).
protocol MotorDuplex: AnyObject {
    var nombre: String { get }
    var alAudio: ((Data) -> Void)? { get set }
    var alTexto: ((_ deJuan: Bool, _ texto: String, _ final: Bool) -> Void)? { get set }
    var alCortado: (() -> Void)? { get set }
    var alPedido: ((String) -> Void)? { get set }
    func empezar(contexto: String, hz: Int)
    func oir(_ pcm16k: Data)
    func responder(_ texto: String)
    func parar()
}
