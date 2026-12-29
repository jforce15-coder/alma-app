import Foundation

/// Notificaciones push reales (Hub, Ticket #28; Juan, 16-nov-2026). Lógica pura, sin iOS: la usan la app (PushAlma.swift,
/// VozNativa.swift, Notificaciones.swift) y la extensión de notificaciones (NotifAlma), y se prueba sola en Pruebas/NotifPush.
///   · El Hub (pushapp.js) manda un aviso por push SOLO si la app duerme (no preguntó en 100 s o avisó al dormirse) y su push
///     está listo. Despierta, la app arma la notificación local como siempre: Siri nunca habla encima de Alma.
///   · El push trae en `data.alma` el id del aviso, su tipo y el ajuste de ese tipo (y, con vista previa, el título y hasta 3
///     líneas, con `vista_real` si Juan eligió «solo desbloqueado»). La extensión arma la notificación igual que la app (`contenido`) y con el plan de su tipo (`plan`).
///   · Sin duplicados: el aviso que salió por push llega a la app con `push: true` y la app no arma otra; además push y local
///     usan el mismo identificador (el id del aviso, `collapse_id` en OneSignal) y la app no arma una que ya esté en el centro.
///   · Sin datos del Hub (sin `alma`): la extensión deja el push tal cual.
///   · Al tocarla (Hub #583 T1.3): si habla de un anillo o un tema, trae su id (`orbita`: «mp…», «es…», «ob…», «tm…») y lo que
///     terminó se lee en la ventanita (Hub Decisión 150); el chat de ese pedido queda en «Ver todo».
struct DatosPush: Equatable {
    var id: String
    var tipo: TipoNotif
    var ajuste: AjusteNotif
    var prueba = false
    var titulo = ""
    var lineas: [String] = []
    var orbita = ""
    /// Las tres formas del aviso (Hub Decisión 103): espera una decisión, es de un trámite de Los 4 y de cuál (su rol).
    var decide = false
    var los4 = false
    var rol = ""
    /// Qué es para la isla (Hub Decisión 117, mensajeIsla_): «accion» (pide algo a Juan), «progreso», «resumen» (el Resumen
    /// de la isla, 8 y 18 h, callado: Hub Decisión 154) o "" (solo se lee).
    var isla = ""
    /// Juan eligió «solo desbloqueado» (Hub Decisión 150): si el iPhone muestra las previsualizaciones siempre, se tapa aquí.
    var soloDesbloqueado = false
    /// Quién escribe («claudio», «consejo»; "" = Alma) y de qué tema (Hub Decisión 226, chatsFirma_).
    var quien = ""
    var tema = ""
}

/// Cómo se ve una notificación de Alma: título, subtítulo y cuerpo (lo mismo con push y local).
struct ContenidoNotif: Equatable {
    var titulo = "Alma"
    var subtitulo = ""
    var cuerpo = ""
}

enum NotifPush {
    /// Lo que el Hub puso en `data.alma`. OneSignal lo entrega en `custom.a` (formato de siempre) o arriba (formato nuevo).
    static func datos(_ userInfo: [AnyHashable: Any]) -> DatosPush? {
        let a = (userInfo["custom"] as? [String: Any])?["a"] as? [String: Any]
        guard let d = (a?["alma"] ?? userInfo["alma"]) as? [String: Any],
              let id = d["id"] as? String, !id.isEmpty, let tipo = AjustesNotif.tipo(d["tipo"] as? String) else { return nil }
        var x = DatosPush(id: id, tipo: tipo, ajuste: AjusteNotif.desde(d["aj"] as? [String: Any], tipo: tipo))
        x.prueba = (d["prueba"] as? Bool) == true
        x.titulo = (d["titulo"] as? String) ?? ""
        x.lineas = ((d["lineas"] as? [Any]) ?? []).compactMap { $0 as? String }
        x.orbita = idOrbita(d["orbita"] as? String) ?? ""
        x.decide = (d["decide"] as? Bool) == true
        x.soloDesbloqueado = (d["vista_real"] as? String) == "desbloqueado"
        x.quien = quien(d["quien"] as? String)
        x.tema = (d["tema"] as? String) ?? ""
        x.los4 = (d["los4"] as? Bool) == true
        let isla = (d["isla"] as? String) ?? ""
        x.isla = ["accion", "progreso", "resumen"].contains(isla) ? isla : ""
        let rol = (d["rol"] as? String) ?? ""
        x.rol = rol.range(of: "^[a-z]{3,20}$", options: .regularExpression) != nil ? rol : ""
        return x
    }

    // MARK: - Quién escribe (Juan, 28-dic-2026: «me llega específicamente qué persona o qué grupo me escribió y qué me dijo»)
    /// Solo los que tienen su chat; cualquier otra cosa es Alma ("").
    static func quien(_ s: String?) -> String {
        guard let s, ["claudio", "consejo"].contains(s) else { return "" }
        return s
    }
    static func nombre(_ quien: String) -> String { ["claudio": "Claudio", "consejo": "Consejo de sabios"][quien] ?? "Alma" }
    /// Agrupar «automático»: los avisos de un mismo tema van juntos, como un chat; sin tema, en el hilo de siempre. Con el hilo
    /// del tema, lo que se contesta por Siri también llega a ese tema (RespuestaSiriReglas.delAviso).
    static func hilo(_ p: PlanNotif, orbita: String) -> String {
        guard p.hilo == AjustesNotif.hiloDeSiempre, p.contenido == .completo, let o = idOrbita(orbita) else { return p.hilo }
        return "alma.tema." + o
    }

    /// Un id de anillo o de tema como los manda el Hub (orbita.js, ORBITA_ID_RE_): «mp», «es», «ob» o «tm» y letras o
    /// números. Cualquier otra cosa, nil (nunca va al chat ni a la página).
    static func idOrbita(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), (4...82).contains(s.count),
              ["mp", "es", "ob", "tm"].contains(String(s.prefix(2))),
              s.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) && $0.isASCII }) else { return nil }
        return s
    }

    /// Al tocar una notificación: el id del anillo o del tema del que habla. Local: `orbita` en userInfo (Notificaciones.mostrar);
    /// push: `data.alma.orbita` (en `custom.a` o arriba). nil si no habla de uno.
    static func orbita(_ userInfo: [AnyHashable: Any]) -> String? {
        if let o = idOrbita(userInfo["orbita"] as? String) { return o }
        let a = (userInfo["custom"] as? [String: Any])?["a"] as? [String: Any]
        let d = (a?["alma"] ?? userInfo["alma"]) as? [String: Any]
        return idOrbita(d?["orbita"] as? String)
    }

    // MARK: - Al tocarla: la conversación o el ítem exacto (Juan, 27-nov-2026: «al hacer click en push notifications nos debe
    // llevar directamente a la conversación o al ítem que se está notificando para tomar acción»)
    /// El Hub decide a dónde lleva cada aviso (voz.js, avisoAbrir_) y lo manda igual en la local (`abrir` en el aviso) y en la
    /// push (`data.alma.abrir`): { t: conv | pend | orbita | noti, id }. La app solo lo sigue. Sin `abrir` (un Hub viejo), el
    /// anillo o el tema si lo trae (orbita); si no, nil y se abre la app como siempre.
    enum Destino: Equatable {
        case conversacion(String)   // un huésped: su conversación en el Hub (?conv=)
        case pendiente(String)      // la tarjeta que necesita su sí, abierta en Pendientes
        case notificacion(String)   // su renglón en Notificaciones (lo para leer o el aviso)
        case orbita(String)         // el chat del pedido o del tema (#583)
    }
    /// Los ids que pueden llegar a la página: letras, números y «:_.-», hasta 120 (nunca comillas ni etiquetas).
    static func idSeguro(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), (1...120).contains(s.count),
              s.unicodeScalars.allSatisfy({ $0.isASCII && (CharacterSet.alphanumerics.contains($0) || ":_.-".unicodeScalars.contains($0)) }) else { return nil }
        return s
    }
    static func destino(_ userInfo: [AnyHashable: Any]) -> Destino? {
        let a = (userInfo["custom"] as? [String: Any])?["a"] as? [String: Any]
        let d = (a?["alma"] ?? userInfo["alma"]) as? [String: Any]
        if let ab = (userInfo["abrir"] ?? d?["abrir"]) as? [String: Any], let t = ab["t"] as? String {
            switch t {
            case "conv": if let id = idSeguro(ab["id"] as? String) { return .conversacion(id) }
            case "pend": if let id = idSeguro(ab["id"] as? String) { return .pendiente(id) }
            case "noti": if let id = idSeguro(ab["id"] as? String) { return .notificacion(id) }
            case "orbita": if let id = idOrbita(ab["id"] as? String) { return .orbita(id) }
            default: break
            }
        }
        if let o = orbita(userInfo) { return Destino.orbita(o) }
        return nil
    }
    /// «Te toca a ti» de Los 4: { t: "tetoca", id: "navegador" } en `abrir` (push o local). Al tocarla, la pestaña de ese agente a
    /// pantalla completa (TeToca.desdeNotificacion), sin pasar por el inicio. Solo los cuatro; cualquier otra cosa, nil.
    static func teToca(_ userInfo: [AnyHashable: Any]) -> String? {
        let a = (userInfo["custom"] as? [String: Any])?["a"] as? [String: Any]
        let d = (a?["alma"] ?? userInfo["alma"]) as? [String: Any]
        guard let ab = (userInfo["abrir"] ?? d?["abrir"]) as? [String: Any], ab["t"] as? String == "tetoca", let id = ab["id"] as? String,
              ["coordinador", "buscador", "navegador", "revisor"].contains(id) else { return nil }
        return id
    }
    /// La conversación de un huésped en el Hub (la misma que abren las filas «›» del chat: ?conv=<reserva o conversación>).
    static func urlConversacion(_ id: String) -> URL? {
        guard let i = idSeguro(id) else { return nil }
        var c = URLComponents(string: "https://hub.spacioam.com/")!
        c.queryItems = [URLQueryItem(name: "conv", value: i)]
        return c.url
    }
    /// La conversación dentro del inicio (Hub #1394, Juan eligió A el 6-dic-2026: Conversaciones en la misma página): abrir otra
    /// página completa hacía que iOS cerrara la app por memoria. Se va al inicio (si no estaba) y se abre la capa de
    /// Conversaciones con la Bandeja en esa conversación (AlmaConv.abrir, alma/inicio.html; bandeja.html?p= busca por
    /// conversación o código de reserva). Si la página es vieja y no tiene AlmaConv, a los 15 s se abre como antes
    /// (urlConversacion). "" si el id no sirve.
    static func abrirConvJS(_ id: String) -> String {
        guard let i = idSeguro(id), let viejo = urlConversacion(i)?.absoluteString else { return "" }
        return "(function(i,v,n){function f(){try{if(window.AlmaConv&&AlmaConv.abrir&&AlmaConv.abrir(\"/alma/bandeja.html?p=\"+encodeURIComponent(i)))return}catch(e){}if(--n>0)setTimeout(f,500);else location.href=v}f()})(\"" + i + "\",\"" + viejo + "\",30)"
    }
    /// El JavaScript que abre la tarjeta en su hoja (SANav.ver("pend" | "noti", id), js/sa-nav.js): en cuanto la página está
    /// lista abre la hoja (así se cargan sus datos) y, con los datos ya cargados, la abre en esa tarjeta (seis veces por
    /// segundo, hasta 15 s). "" si el id no sirve.
    /// Con el Hub nuevo la abre SADestino (Hub js/sa-destino.js, Decisión 089: Juan, 17-dic-2026, «que me lleve directamente a
    /// una página donde yo pueda ver el contexto y tomar una decisión»): la misma pieza que la push del Hub web; si la tarjeta
    /// ya se resolvió, dice «Ya está resuelto» y por quién en vez de una hoja sin nada. Sin SADestino (Hub viejo), como antes.
    static func verJS(pendiente: Bool, id: String, previo: Previo? = nil) -> String {
        guard let i = idSeguro(id) else { return "" }
        let tipo = pendiente ? "pend" : "noti"
        return "(function(t,i,n,p){var ya=0;function f(){try{if(window.SADestino&&SADestino.abrir){SADestino.abrir(t,i,p);return}if(document.readyState==='complete'&&window.SANav&&SANav.ver&&SANav.datos){var d=SANav.datos();if(d&&(t==='pend'?d.pend:d.noti)){SANav.ver(t,i);return}if(!ya){ya=1;SANav.ver(t,i)}}}catch(e){}if(--n>0)setTimeout(f,150)}f()})(\"" + tipo + "\",\"" + i + "\",200," + previoJS(previo) + ")"
    }

    /// VOLVER AL INICIO antes de ir al destino (Juan, 17-dic-2026: «al cerrar una prueba o alguna notificación Alma se está
    /// quedando atascada»: pantalla crema con solo la roca). Toda notificación pasa por aquí: primero SADestino.inicio()
    /// (Hub js/sa-destino.js) cierra las pruebas abiertas y quita su tapa, y después se abre su destino. Con un Hub viejo,
    /// sin SADestino, solo el destino. Decisión 090 del Hub (docs/decisiones/090-el-mensaje-de-alma-con-su-contexto.md).
    static let inicioJS = "try{if(window.SADestino&&SADestino.inicio){SADestino.inicio();if(SADestino.revisar)SADestino.revisar()}}catch(e){};"
    /// Lo que decía la notificación (Juan, 22-dic-2026: «no carga en automático lo que deberíamos de ver, que es la
    /// notificación»): va con el toque y la ventanita sale ya, sin esperar al Hub (SADestino.abrir, Hub Decisión 150).
    struct Previo: Equatable { var titulo = "", texto = "", lineas: [String] = [], quien = "" }
    /// El aviso tal cual (título, texto y líneas) se guarda en la notificación solo cuando va completa; al tocarla se lee de
    /// ahí. No se reconstruye de lo que se ve: el genérico nunca pasa por aviso y nada llega recortado.
    static func paraVer(titulo: String, texto: String, lineas: [String], quien: String = "", tema: String = "") -> [String: Any] {
        ["titulo": tema.isEmpty ? titulo : tema, "texto": texto, "lineas": lineas, "quien": NotifPush.quien(quien)]
    }
    static func previo(_ userInfo: [AnyHashable: Any]) -> Previo? {
        guard let p = userInfo["previo"] as? [String: Any],
              let t = (p["texto"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return Previo(titulo: p["titulo"] as? String ?? "", texto: t, lineas: p["lineas"] as? [String] ?? [], quien: NotifPush.quien(p["quien"] as? String))
    }
    /// En JSON para la página (comillas, etiquetas y saltos escapados); «null» sin él.
    static func previoJS(_ p: Previo?) -> String {
        guard let p, let data = try? JSONSerialization.data(withJSONObject: ["titulo": p.titulo, "texto": p.texto, "lineas": p.lineas, "quien": p.quien] as [String: Any], options: [.sortedKeys]),
              let j = String(data: data, encoding: .utf8) else { return "null" }
        return j.replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029").replacingOccurrences(of: "<", with: "\\u003c")
    }
    /// El id del aviso que tocaron (para no decirlo en voz alta): local en userInfo, push en `data.alma`.
    static func idAviso(_ userInfo: [AnyHashable: Any]) -> String? { idSeguro(userInfo["id"] as? String) ?? idSeguro(datos(userInfo)?.id) }

    /// La única pieza que arma el JavaScript de un destino: el inicio completo y luego la conversación, la tarjeta, el mensaje
    /// (con su contexto, en la ventanita de SADestino) o el chat. "" si el id no sirve (no se hace nada).
    /// Solo la ventanita entra apenas la página existe: su guion insiste hasta que está lista. La conversación y el chat
    /// esperan a que termine de cargar (con red lenta, su plazo se vencería antes).
    static func entraTemprano(_ d: Destino) -> Bool {
        switch d {
        case .pendiente, .notificacion: return true
        case .conversacion, .orbita: return false
        }
    }

    static func destinoJS(_ d: Destino, texto: String, previo: Previo? = nil) -> String {
        let js: String
        switch d {
        case .conversacion(let id): js = abrirConvJS(id)   // dentro del inicio, sin cargar otra página (Hub #1394)
        case .pendiente(let id): js = verJS(pendiente: true, id: id, previo: previo)   // su chat sale ya con lo que decía
        case .notificacion(let id): js = verJS(pendiente: false, id: id, previo: previo)   // el aviso mismo, en su ventanita
        case .orbita(let id): js = abrirChatJS(orbita: id, texto: texto)
        }
        return js.isEmpty ? "" : inicioJS + js
    }

    /// Lo que se le pregunta a Alma al abrir el chat desde la notificación (como al tocar el anillo: «¿Qué pasó con «X»?»).
    /// Un título que no dice qué pedido es («No se pudo», «Cambio listo», una palabra o una letra) no va entre «»: se pregunta
    /// por «esto» (Juan, 18-dic-2026: «Pedido · No se pudo» no dice nada). Igual que SAChat.fijado del Hub (js/sa-chat.js).
    /// Decisión 127 (la roca no tapa la caja del chat; lo fijado lleva título y motivo).
    static func tituloGenerico(_ titulo: String) -> Bool {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.count < 4 { return true }
        let palabras = t.split(whereSeparator: { !$0.isLetter })
        if !palabras.contains(where: { $0.count >= 3 }) { return true }
        let genericos: Set<String> = ["no se pudo", "no pude", "cambio listo", "cambio unido", "necesito tu respuesta",
            "ya tengo la respuesta", "te toca a ti", "todavía no está", "todavia no esta", "ya está lo que pediste",
            "falló la publicación", "fallo la publicacion", "pedido", "pedidos", "pedido en curso", "tema", "temas", "chat",
            "chat con alma", "alma", "listo", "en curso", "en trabajo", "error", "atorado", "hecho", "nada", "esto",
            "este mensaje", "sin título", "sin titulo"]
        return genericos.contains(t)
    }

    static func pregunta(titulo: String) -> String {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        if tituloGenerico(t) { return "¿Qué pasó con esto? Cuéntame qué se hizo y en qué estado quedó." }
        return "¿Qué pasó con «" + String(t.prefix(60)) + "»? Cuéntame qué se hizo y en qué estado quedó."
    }

    /// El JavaScript que abre el chat de la roca con ese id (SANav.chat({ texto, orbita }), js/sa-nav.js). Si la página aún
    /// no está lista, reintenta cada medio segundo hasta 15 s. "" si no se puede armar.
    static func abrirChatJS(orbita: String, texto: String) -> String {
        guard let o = idOrbita(orbita), let data = try? JSONSerialization.data(withJSONObject: ["texto": texto, "orbita": o], options: [.sortedKeys]),
              let j = String(data: data, encoding: .utf8) else { return "" }
        let seguro = j.replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return "(function(o,n){function f(){try{if(window.SANav&&SANav.chat&&SANav.chat(o))return}catch(e){}if(--n>0)setTimeout(f,500)}f()})(" + seguro + ",30)"
    }

    /// El plan del push: la prueba siempre con Siri; lo demás con el ajuste de su tipo y la app dormida (AjustesNotif.planPush).
    static func plan(_ d: DatosPush) -> PlanNotif {
        if d.prueba { return AjustesNotif.planPrueba() }
        var p = AjustesNotif.planPush(tipo: d.tipo, ajuste: d.ajuste, id: d.id)
        /// El Resumen de la isla sale callado: sin sonido, sin vibración y sin Siri, aunque su tipo los tenga (Hub Decisión 154).
        /// Tampoco enciende la Actividad en vivo: AvisoFormaReglas.vaEnIsla solo deja pasar «accion».
        if d.isla == "resumen" && p.mostrar { p.nivel = .pasiva; p.sonido = false; p.siri = false }
        return p
    }

    /// Título, subtítulo y cuerpo, como siempre (Notificaciones.mostrar): con líneas, «Alma · título», el aviso de subtítulo y
    /// las líneas con viñetas; sin ellas, el texto entero y, si es largo, su primera frase arriba.
    /// Con quien escribe o con su tema (Hub Decisión 226), como en cualquier mensajería: quién, de qué tema y qué dijo.
    static func contenido(texto: String, titulo: String = "", lineas: [String] = [], quien: String = "", tema: String = "") -> ContenidoNotif {
        var c = ContenidoNotif()
        let de = tema.trimmingCharacters(in: .whitespacesAndNewlines)
        if !NotifPush.quien(quien).isEmpty || !de.isEmpty {
            c.titulo = nombre(quien)
            c.subtitulo = String((de.isEmpty ? titulo.trimmingCharacters(in: .whitespacesAndNewlines) : de).prefix(60))
            c.cuerpo = String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
            return c
        }
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        let ls = lineas.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3)
        let tit = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ls.isEmpty {
            if !tit.isEmpty { c.titulo = "Alma · " + String(tit.prefix(60)) }
            c.subtitulo = String(t.prefix(120))
            c.cuerpo = ls.map { "· " + $0 }.joined(separator: "\n")
        } else {
            let primera = t.components(separatedBy: CharacterSet(charactersIn: ".!?\n")).first ?? t
            if t.count > 90, !primera.isEmpty, primera.count <= 90 { c.subtitulo = primera }
            c.cuerpo = String(t.prefix(1000))
        }
        return c
    }

    /// ¿La app arma la notificación local de un aviso del Hub? No si ya salió por push (`push: true`) ni si una con su id ya
    /// está en el centro de notificaciones.
    static func mostrarLocal(_ aviso: [String: Any], enCentro: Set<String>) -> Bool {
        if (aviso["push"] as? Bool) == true { return false }
        guard let id = aviso["id"] as? String, !id.isEmpty else { return true }
        return !enCentro.contains(id)
    }

    /// Lo que la app le dice al Hub en vozAvisos: si su push está listo (permiso, suscripción de OneSignal y el external_id
    /// que mandó el Hub).
    static func listo(permiso: Bool, suscripcion: String?, optedIn: Bool, externoApp: String?, externoHub: String?) -> Bool {
        guard permiso, optedIn, let s = suscripcion, !s.isEmpty, let h = externoHub, !h.isEmpty else { return false }
        return externoApp == h
    }

    /// Lo que el Hub manda en vozAvisos para registrarse (`push`: { app_id, externo }). Sin él, nada: avisos locales.
    static func config(_ hub: Any?) -> (app: String, externo: String)? {
        guard let d = hub as? [String: Any], let app = d["app_id"] as? String, let ext = d["externo"] as? String else { return nil }
        let a = app.trimmingCharacters(in: .whitespaces), e = ext.trimmingCharacters(in: .whitespaces)
        return a.isEmpty || e.isEmpty ? nil : (a, e)
    }

    /// ¿Avisa al Hub que se duerme? Solo si nada la mantiene despierta (Modo calle, conferencia, el anillo esperando): así el
    /// Hub manda por push lo que nazca mientras duerme. Si sigue despierta, su próxima pregunta lo corrige sola.
    /// En una llamada tampoco (Juan, 27-nov-2026): si el Hub la diera por dormida mandaría el push, Siri lo anunciaría y la
    /// llamada se cortaría. Lo que llegue espera a que cuelgue (el Hub tampoco manda push con la llamada viva, pushapp.js).
    static func avisaQueDuerme(calle: Bool, conferencia: Bool, anillo: Bool, llamada: Bool) -> Bool { !calle && !conferencia && !anillo && !llamada }
}
