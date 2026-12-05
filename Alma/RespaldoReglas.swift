import Foundation

/// Voz de respaldo de Alma (Hub #657; Juan, 17-nov-2026: «voz local de respaldo para Alma, al igual que Claudio, monitoreando
/// la señal de internet para activarla únicamente en casos de problemas de conexión»). Lógica pura, con sus pruebas en
/// Pruebas/Respaldo. Lo que toca iOS: Senal.swift (vigila la señal y manda lo guardado), ClaudioLocal.swift (la voz) y
/// VozNativa.swift (cuándo entra y cuándo sale).
/// · Entra solo con problemas de conexión, en una llamada normal con Alma (no en el Modo calle ni en conferencia, que
///   tienen su propio camino): sin internet al llamar, si la ficha no llega por la red, si ElevenLabs no conecta, o si la
///   voz se corta sin internet o por segunda vez en 3 minutos (la primera se vuelve a abrir como siempre).
/// · Sale sola: con la señal estable 20 s y en un silencio, Alma vuelve a su voz de ElevenLabs. Si no se pudo, espera 2 min
///   para intentarlo otra vez.
/// · Sin internet, lo que Juan pide se guarda y se manda al volver la señal (máximo 5 pedidos, de los últimos 30 min).
enum RespaldoReglas {

    // MARK: - Cuándo entra

    /// Ventana en la que un segundo corte de la voz ya no es casualidad: la señal está mala.
    static let ventanaCortes: TimeInterval = 180

    /// ¿Se pasa a la voz de respaldo tras un corte de ElevenLabs? Sin internet, siempre; si nunca conectó, también (la señal
    /// no alcanzó); si ya hubo otro corte hace poco, también. Con un solo corte y con internet, se vuelve a abrir como siempre.
    /// `cambio` (guardia 5-dic-2026, LlamadaContinua.corteDeCambio): con internet, un corte pegado a un cambio de red o de
    /// salida de audio no es señal mala: se vuelve a abrir aunque haya otro corte reciente.
    static func trasCorte(hayRed: Bool, conectada: TimeInterval?, cortes: [Date], ahora: Date, cambio: Bool = false) -> Bool {
        if !hayRed || conectada == nil { return true }
        if cambio { return false }
        return cortes.contains { ahora.timeIntervalSince($0) < ventanaCortes }
    }

    /// Los cortes que todavía cuentan (los de la ventana), con el de ahora.
    static func sumarCorte(_ cortes: [Date], ahora: Date) -> [Date] {
        Array((cortes.filter { ahora.timeIntervalSince($0) < ventanaCortes } + [ahora]).suffix(5))
    }

    /// Errores de la red que dicen «no hay conexión» o «la conexión no alcanza» (no un error del Hub).
    static func esDeRed(_ codigo: Int) -> Bool {
        [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
         NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed, NSURLErrorCannotConnectToHost, NSURLErrorTimedOut,
         NSURLErrorSecureConnectionFailed, NSURLErrorCallIsActive].contains(codigo)
    }

    /// ¿Fue de verdad falta de internet? Solo si el teléfono no tiene red (NWPathMonitor, `Senal.hayRed`) y el error es de
    /// la red. Con red, un error o un tiempo agotado es el Hub que tardó o falló (guardia 24-nov-2026, build 443: el Hub tardó
    /// 10 s y Alma dijo «Estoy sin internet, lo guardo» con Wi-Fi): no se guarda; sigue la secretaria, Alma avisa que sigue
    /// en eso y contesta cuando llegue (o pide que se lo repita). Juan: «nunca decir sin internet si el teléfono tiene conexión».
    static func sinInternet(codigo: Int?, hayRed: Bool) -> Bool {
        guard let c = codigo, esDeRed(c) else { return false }
        return !hayRed
    }

    /// Cuánto se espera la ficha de inicio del Hub, y la segunda vez (Hub #976).
    static let esperaFicha: TimeInterval = 20, esperaReintentoFicha: TimeInterval = 30

    /// Guardia (Hub #976): ¿se pide la ficha una vez más? Solo al primer intento, con internet y si el Hub estaba lento (tardó
    /// más de 20 s) o contestó algo que no es la ficha (ocupado, p. ej. mientras se publica). Si la llamada tiene voz de
    /// respaldo, un tiempo agotado la sigue llevando a ella enseguida (como siempre); la llamada que abre un aviso, la
    /// conferencia y el Modo calle no la tienen: ahí, en vez de terminar, se reintenta.
    static func reintentarFicha(codigo: Int?, hubRaro: Bool, intento: Int, hayRed: Bool, hayRespaldo: Bool) -> Bool {
        guard intento == 1, hayRed else { return false }
        if hubRaro { return true }
        return codigo == NSURLErrorTimedOut && !hayRespaldo
    }

    // MARK: - Cuándo sale

    /// Segundos de señal estable para volver a la voz de siempre, y la espera tras un intento que no resultó.
    static let estable: TimeInterval = 20, esperaTrasFallo: TimeInterval = 120

    static func volver(hayRed: Bool, buenaDesde: Date?, quieto: Bool, ultimoIntento: Date?, ahora: Date) -> Bool {
        guard hayRed, quieto, let b = buenaDesde, ahora.timeIntervalSince(b) >= estable else { return false }
        if let u = ultimoIntento, ahora.timeIntervalSince(u) < esperaTrasFallo { return false }
        return true
    }

    // MARK: - Lo que dice

    // Juan, 24-nov-2026: «No es indispensable que Alma mencione que es una voz local y que no se están consumiendo créditos».
    // Nada hablado dice «voz local», «del teléfono», créditos ni ElevenLabs: Alma saluda y conversa normal.
    static let fraseAlEmpezar = "Hay poca señal, pero te escucho."
    static let fraseSeFue = "Se fue la señal un momento. ¿Qué me decías?"
    static let fraseSigue = "Sigo aquí."
    static let fraseVuelve = "Ya volvió la señal."
    static let fraseVolvio = "Listo, sigo aquí."
    /// El saludo normal y lo que dice si se cortó a media plática (sin explicar por qué).
    static let saludo = "Hola, aquí estoy. ¿En qué te ayudo?"
    static let fraseCorte = "Perdón, se me fue el audio un momento. ¿Qué me decías?"
    static let fraseGuardado = "Estoy sin internet. Lo guardo y lo mando en cuanto vuelva la señal."
    static let fraseLleno = "Estoy sin internet y ya guardé varios pedidos. Mejor dímelo cuando vuelva la señal."
    static let fraseSinRespuesta = "Perdón, no me llegó la respuesta. ¿Me lo repites?"
    static let fraseMandado = "Ya volvió la señal y mandé lo que me pediste."

    // MARK: - Lo que se manda al Hub

    /// La acción calle del Hub (el mismo Chat con Alma del Modo calle), sin el audio de ElevenLabs: la dice el iPhone.
    /// `alter`: «maricarmen» cuando contesta Maricarmen, el alter ego de Alma (MaricarmenReglas.swift: el Hub le pone el Weebo en 3).
    /// `vozMaricarmen`: Maricarmen con su voz de ElevenLabs, a prueba (MaricarmenReglas.vozElevenLabs): el Hub manda la frase
    /// ya dicha en PCM a 24 kHz (audio + hz). Solo con el interruptor encendido a propósito (de fábrica, apagado).
    /// yaRapida: el Hub chico ya probó el modelo rápido con este pedido (Hub vozchico.js): la secretaria no lo repite.
    static func pedido(token: String, sesion: String, texto: String, alter: String? = nil, vozMaricarmen: Bool = false, yaRapida: String = "") -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "calle", "app": "alma", "token": token, "session": sesion, "canal": "calle", "sin_audio": true,
                                "texto": String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1500))]
        if let a = alter, !a.isEmpty { b["alter"] = a; if vozMaricarmen { b["voz_maricarmen"] = "a_proposito" } }   // = MaricarmenReglas.pedirVozElevenLabs (RespaldoReglas se prueba sola)
        if !yaRapida.isEmpty { b["ya_rapida"] = String(yaRapida.prefix(60)) }
        return b
    }

    struct Respuesta: Equatable { let hablar: String; let claudio: Bool; var audio: Data? = nil }
    static func respuesta(_ j: [String: Any]?) -> Respuesta? {
        guard let j else { return nil }
        let h = (j["hablar"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Respuesta(hablar: h.isEmpty ? fraseSinRespuesta : h, claudio: (j["claudio"] as? Bool) == true, audio: h.isEmpty ? nil : audio(j, hz: 24000))
    }
    /// El audio que mandó el Hub: PCM 16 bits en base64 a `hz` (audio + hz). Otro formato, roto o vacío: nil (habla la voz local).
    static func audio(_ j: [String: Any]?, hz: Int) -> Data? {
        guard let b = j?["audio"] as? String, !b.isEmpty, (j?["hz"] as? NSNumber)?.intValue == hz,
              let a = Data(base64Encoded: b), a.count >= 2 else { return nil }
        return a.count % 2 == 0 ? a : a.dropLast()
    }

    // MARK: - Respaldo de voz local (sin créditos de ElevenLabs; Juan, 23-nov-2026)

    /// Juan: «cuando los créditos de ElevenLabs llegan a su límite, deberíamos pasar inmediatamente a voz local. No la del
    /// iPhone, sino la local que estuvimos desarrollando». En TODOS los modos (llamada, Modo calle, conferencia), Alma sigue
    /// con esta misma conversación local (ClaudioLocal en modo .respaldo: dictado, el Hub piensa por la acción calle y habla
    /// la voz local del teléfono). Por qué entra:
    ///   · creditos: ElevenLabs dijo que no (cuota, créditos, 402/429, «agent not available», call_initialization_error,
    ///     cierre 3000) o el Hub ya sabe que no hay (elevenlabs_disponible falso). No vuelve sola en la misma llamada: así
    ///     no se reintenta ElevenLabs en bucle; la próxima llamada pregunta al Hub.
    ///   · otra: con internet, ElevenLabs no conectó al empezar (otro error o `esperaLocal` s sin contestar). Vuelve sola
    ///     como la voz de respaldo (20 s de señal estable, en un silencio, y 2 min entre intentos).
    ///   · red: sin internet (la voz de respaldo de siempre).
    enum Causa: String { case creditos, red, otra }

    /// Lo que dice ElevenLabs cuando no hay con qué pagar la voz (o el agente no está disponible por eso).
    static func esDeCreditos(codigo: Int, motivo: String) -> Bool {
        if [3000, 402, 429].contains(codigo) { return true }
        return motivo.range(of: "quota|credit|crédito|usage limit|character limit|insufficient|payment|not available|call_initialization|\\b(3000|402|429)\\b",
                            options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Por qué no siguió ElevenLabs: sin internet, por créditos o por otra cosa.
    static func causa(hayRed: Bool, codigo: Int, motivo: String) -> Causa {
        if !hayRed { return .red }
        return esDeCreditos(codigo: codigo, motivo: motivo) ? .creditos : .otra
    }

    /// Cuánto se espera a que ElevenLabs conteste al empezar antes de seguir con la voz local (Juan: «no conecta en ~4 s»).
    static let esperaLocal: TimeInterval = 4

    /// Tras un fallo por créditos en este teléfono, la llamada siguiente empieza en local aunque la ficha (pedida de antemano)
    /// todavía diga que hay: hasta que el Hub lo sepa. 30 min; la prueba ligera del Hub (probar) la salta.
    static let memoriaFallo: TimeInterval = 30 * 60

    enum Motor: String { case elevenlabs, local }

    /// ¿Con qué empieza la llamada de Alma? `disponible` y `probar` vienen de la ficha del Hub (vozlocal.js): sin el dato
    /// (un Hub viejo), ElevenLabs. `probar`: la prueba ligera (una cada 6 h mientras no hay créditos) intenta ElevenLabs.
    static func motorAlEmpezar(disponible: Bool?, probar: Bool, falloLocal: Date?, ahora: Date) -> Motor {
        if probar { return .elevenlabs }
        if disponible == false { return .local }
        if let f = falloLocal, ahora.timeIntervalSince(f) < memoriaFallo, disponible != true || ahora.timeIntervalSince(f) < 120 { return .local }
        return .elevenlabs
    }

    /// ¿La voz local sigue tras este fallo de ElevenLabs? Por créditos, siempre (también a media llamada). Al empezar (nunca
    /// conectó), siempre: con internet es «otra» y sin internet la voz de respaldo. Ya conectada y por otra cosa: no (se
    /// reabre como siempre; la voz de respaldo decide con trasCorte).
    static func aLocal(causa: Causa, conectada: Bool) -> Bool { causa == .creditos || !conectada }

    /// Un cierre en los primeros segundos tras conectar cuenta como «no conectó» (el error de inicio puede llegar justo
    /// después del saludo del socket).
    static let inicioCorto: TimeInterval = 3
    static func llegoAConectar(_ conectada: TimeInterval?) -> Bool { (conectada ?? 0) >= inicioCorto }

    /// ¿Vuelve sola a ElevenLabs en esta misma llamada? Solo si no fue por créditos (no se reintenta en bucle).
    static func vuelveSola(_ c: Causa) -> Bool { c != .creditos }

    /// La marca chica del diagnóstico (los pasos de la llamada): nunca se dice ni va a la pantalla de bloqueo (Juan, 24-nov-2026).
    static func aviso(_ c: Causa) -> String {
        switch c {
        case .creditos: return "local · sin créditos"
        case .otra: return "local · no conectó"
        case .red: return "local · sin internet"
        }
    }

    /// Lo que Alma dice al pasar a su voz local: saluda normal (o, a media llamada, pregunta qué le decían). Con un pedido ya
    /// dicho (Modo calle, conferencia) no saluda: va directo a contestarlo (frase vacía). Sin decir por qué cambió.
    static func frase(_ c: Causa, conectada: Bool, conPedido: Bool) -> String {
        if c == .red { return conectada ? fraseSeFue : fraseAlEmpezar }
        if conPedido && !conectada { return "" }
        return conectada ? fraseCorte : saludo
    }

    /// Lo que se le avisa al Hub (acción vozLocal): el registro de la voz local y si ElevenLabs falló por créditos.
    /// evento: entra · sale · eleven_ok · eleven_fallo. modo: llamada · calle · conferencia. Sin nada de la plática.
    static func registro(token: String, sesion: String, evento: String, causa: Causa?, modo: String, voz: String = "", detalle: String = "") -> [String: Any] {
        var b: [String: Any] = ["hub": 1, "action": "vozLocal", "app": "alma", "token": token, "session": sesion, "evento": evento, "modo": modo]
        if let c = causa { b["causa"] = c.rawValue }
        if !voz.isEmpty { b["voz"] = String(voz.prefix(60)) }
        if !detalle.isEmpty { b["detalle"] = String(detalle.prefix(120)) }
        return b
    }

    /// El modo de la llamada, para el registro.
    static func modo(calle: Bool, conferencia: Bool) -> String { calle ? "calle" : conferencia ? "conferencia" : "llamada" }

    /// En conferencia, la voz local no tiene la ficha de ElevenLabs: lo último que se dijo va como nota del primer turno.
    static func notaConferencia(_ charla: String) -> String {
        let t = charla.trimmingCharacters(in: .whitespacesAndNewlines)
        return "Modo conferencia: Juan está en una reunión; contesta solo lo que te piden, corto." + (t.isEmpty ? "" : " Lo último que se dijo: " + String(t.suffix(300)))
    }

    // MARK: - Lo guardado sin internet

    struct Pendiente: Codable, Equatable { let texto: String; let cuando: Date }
    static let maxPendientes = 5, vigencia: TimeInterval = 30 * 60

    /// Los que todavía se mandan (los de los últimos 30 min), en orden.
    static func vigentes(_ l: [Pendiente], ahora: Date) -> [Pendiente] {
        l.filter { ahora.timeIntervalSince($0.cuando) < vigencia && !$0.texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    /// Suma uno si cabe. nil: ya no cabe (se dice fraseLleno).
    static func guardar(_ l: [Pendiente], texto: String, ahora: Date) -> [Pendiente]? {
        let v = vigentes(l, ahora: ahora), t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return v }
        guard v.count < maxPendientes else { return nil }
        return v + [Pendiente(texto: String(t.prefix(1500)), cuando: ahora)]
    }

    // MARK: - Lo dicho al conectar (Juan, 3-dic-2026)

    /* «Alma, a pesar de que está conectando, ya está escuchando… si por alguna razón no logra conectarse, entonces guardamos
       ese pedido que hizo el usuario y volvemos a intentar reconectar. Y si no, queda como una memoria temporal para
       ejecutarse cuando vuelva a tener señal.» Lo que Juan dice mientras conecta queda en la cola del micrófono (PCM de 16
       bits a 16 kHz). Antes, al pasar a la voz de respaldo o al reabrir, esa cola se borraba y el pedido se perdía. Ahora:
       · si en la cola hay voz de verdad (`hayDicho`), la voz de respaldo no saluda encima: la oye primero con el dictado y la
         atiende como el primer turno (sin internet, se guarda con los pedidos sin red y se manda al volver la señal);
       · al reabrir la conexión, la cola con voz se queda y Alma no abre con su frase: escucha lo que ya se dijo. */

    /// Lo que cuenta como voz en un pedazo de la cola (el mismo umbral que «Juan ya habla» al conectar) y cuánta hace falta.
    static let umbralDicho: Float = 0.04
    static let minDicho: Double = 0.25

    /// Segundos de voz en la cola del micrófono (PCM 16 bits mono, little endian): suma los pedazos que pasan el umbral.
    static func segundosDeVoz(_ cola: [Data], hz: Double = 16000) -> Double {
        var seg = 0.0
        for d in cola {
            let n = d.count / 2
            guard n > 0 else { continue }
            var e: Float = 0
            d.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
                for i in 0..<n {
                    let lo = UInt16(r[2 * i]), hi = UInt16(r[2 * i + 1])
                    let x = Float(Int16(bitPattern: lo | (hi << 8))) / 32768
                    e += x * x
                }
            }
            if (e / Float(n)).squareRoot() > umbralDicho { seg += Double(n) / hz }
        }
        return seg
    }

    /// ¿Juan dijo algo mientras conectaba? (voz de verdad en la cola, no la señal ni silencio)
    static func hayDicho(_ cola: [Data]) -> Bool { segundosDeVoz(cola) >= minDicho }

    /// La frase con la que entra una voz nueva: si Juan ya dijo algo, ninguna (lo escucha y lo atiende).
    static func fraseConDicho(_ frase: String, dicho: Bool) -> String { dicho ? "" : frase }
}
