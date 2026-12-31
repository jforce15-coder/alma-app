import Foundation

/// La pestaña de Los 4 mientras Juan la usa (Juan, 26-dic-2026: «estaba poniendo un símbolo y de pronto, ¡pum!, se reinició la
/// página otra vez… volví a hacerlo y ¡pum!, otra vez»). La causa: en pausa de privacidad nada leía ni tocaba, pero «abrir» y
/// «atras» sí corrían, así que un paso del agente cambiaba la página con la contraseña a medio escribir; y con el formulario en
/// un marco de otro dominio la pausa ni siquiera se enteraba.
///  · Un solo dueño a la vez: mientras le toca a Juan (`porque`), ninguna orden de un agente ni del Hub navega, recarga, toca,
///    enfoca ni desplaza esa página. La suelta «Listo, sigue», cerrar la pantalla o el tope.
///  · Una sola puerta para navegar la pestaña: PestanaAgente.navegar (`navega`); hay un paso que lo cuida en testflight.yml.
///  · Solo se sabe que hay actividad (un toque, el teclado abierto): nunca qué se escribe, cuánto ni qué teclas.
/// Lógica pura: Pruebas/Entrar.
enum EntrarReglas {

    enum Quien { case juan, agente }

    /// Lo que se sabe de Juan en una pestaña. Ninguna fecha dice qué hizo, solo cuándo.
    struct Turno: Equatable {
        /// Está abierta para él: a pantalla completa (Los 4) o en la página grande de «Te toca a ti».
        var aLaVista = false
        /// La página grande de «Te toca a ti»: es suya desde que se abre hasta «Listo, sigue» o cerrar.
        var suya = false
        /// Cuándo la abrió.
        var abierta: Date? = nil
        /// Escribió en ella: es suya hasta «Listo, sigue», cerrar o el tope, aunque el teclado se cierre un momento.
        var escribio = false
        /// Eso fue en la página anterior: si la nueva no es privada, deja de contar (`yaSeVio`).
        var deAntes = false
        /// En su pestaña prestada, sin nada privado a la vista: ahí no hay «Listo, sigue» y se suelta pronto (`topePrestada`).
        var corto = false
        /// Su último toque en la página (o el momento en que salió el teclado).
        var toque: Date? = nil
        var teclado = false
        /// Desde cuándo la página pide algo privado (entrar, un código, una tarjeta, un captcha).
        var privadaDesde: Date? = nil
        /// Tocó esta misma carga de la página: ya no se le mueve el cursor ni el zoom.
        var tocoEsta = false

        /// «Listo, sigue», cerrar la pantalla o contestar Sí o No: la página vuelve a ser del agente.
        mutating func soltar() { self = Turno() }
        /// El teclado salió o se fue. Al irse no cuenta como que escribió: puede cerrarse solo porque la página cambió.
        mutating func teclado(_ abierto: Bool, ahora: Date) {
            teclado = abierto; toque = ahora
            if abierto { tocoEsta = true; escribio = true; deAntes = false }
        }
        /// El cursor ya estaba en la página al prestarla.
        mutating func yaEscribia(teclado t: Bool, ahora: Date) { teclado(true, ahora: ahora); teclado = t }
        /// Entró otra página.
        mutating func otraPagina() { tocoEsta = false; deAntes = escribio }
        /// La página nueva ya cargó y sus marcos ya hablaron.
        mutating func yaSeVio(privada: Bool) {
            if deAntes, !privada, !teclado { escribio = false }
            deAntes = false
        }
    }

    /// Un toque suelto (mirar, bajar) guarda la página estos segundos.
    static let trasToque: TimeInterval = 20
    /// Abierta para él: lo más que se guarda sin un toque nuevo.
    static let tope: TimeInterval = 600
    /// Lo mismo en su pestaña prestada, sin nada privado a la vista.
    static let topePrestada: TimeInterval = 60
    /// Lo que se espera tras cargar una página, o al recibir la prestada, para saber si un marco pide entrar (repite cada 3 s).
    static let trasCargar: TimeInterval = 4
    /// Recién prestada: lo que falta para que un paso pueda correr; nil si ya puede. La bandeja no toca la página y no espera;
    /// la tarjeta nunca va en la prestada (PrestamoReglas.pasos), así que tampoco.
    static func faltaPrestada(_ accion: String, _ desde: Date?, ahora: Date) -> TimeInterval? {
        guard !["bandeja", "tarjeta"].contains(accion), let desde else { return nil }
        let falta = trasCargar - ahora.timeIntervalSince(desde)
        return falta > 0 ? min(falta, trasCargar) : nil
    }
    /// Tras la espera el paso corre solo si la pestaña sigue prestada y el préstamo es el de su mismo pedido.
    static func siguePrestada(_ prestada: Bool, prestamo: String?, pedido: String?) -> Bool { prestada && pedido != nil && prestamo == pedido }
    /// Pide algo privado y nadie la abrió: el agente espera esto antes de poder irse a otra página.
    static let topeSinAbrir: TimeInterval = 120
    /// Cada cuánto se le recuerda al Hub que Juan la tiene. Se mira en cada latido (20 s como mucho): sale siempre antes de 60 s.
    static let recordar: TimeInterval = 38

    enum Porque: Equatable { case escribe, entra, toca }

    /// ¿Es de Juan ahora? nil: no.
    static func porque(_ t: Turno, ahora: Date, alFrente: Bool = false) -> Porque? {
        if t.teclado, alFrente { return .escribe }   // con el teclado abierto y la app en la pantalla no hay tope
        let hace = { (d: Date?) -> TimeInterval in d.map { ahora.timeIntervalSince($0) } ?? .infinity }
        let ultimo = min(hace(t.toque), hace(t.abierta))
        if t.teclado || t.suya || (t.escribio && t.aLaVista), ultimo < (t.corto ? topePrestada : tope) { return .escribe }
        if t.privadaDesde != nil {
            let limite = t.aLaVista ? tope : topeSinAbrir
            if min(ultimo, hace(t.privadaDesde)) < limite { return .entra }
        }
        return hace(t.toque) < trasToque ? .toca : nil
    }

    /// La puerta: ¿puede cambiar de página? Juan, siempre; un agente, solo si no es de Juan.
    static func navega(_ q: Quien, _ p: Porque?) -> Bool { q == .juan || p == nil }

    /// Lo que se hace con un paso que llega del Hub.
    enum Respuesta: Equatable {
        case corre
        /// Vuelve al Hub sin correr y se entrega otra vez (usaJuan).
        case espera
        /// Vuelve como «Te toca a ti»: el agente duerme hasta «Listo, sigue».
        case leToca
    }
    static func respuesta(_ accion: String, _ p: Porque?, aLaVista: Bool, prestada: Bool, privada: Bool) -> Respuesta {
        guard let p, accion != "bandeja" else { return .corre }   // la bandeja es del aparato, no de la página
        switch p {
        case .toca: return .espera
        // Sin nada privado a la vista no se marca una contraseña: el paso espera, y al cerrar la pantalla sigue solo.
        case .escribe: return prestada || !privada ? .espera : .leToca
        // Lo demás ya lo para la pausa de privacidad con su motivo, y la Tarjeta de Alma lleva su propia regla.
        case .entra: return ["abrir", "atras"].contains(accion) ? (aLaVista && !prestada ? .leToca : .espera) : .corre
        }
    }
    /// Lo que se contesta en `.espera`: no_disponible porque la usa Juan, prestada incluida. Con `juan` el Hub no pasa el «abrir» al otro
    /// aparato. Solo ese sí: ni la dirección ni nada de la página.
    static let usaJuan: [String: Any] = ["ok": false, "no_disponible": true, "juan": true]
    /// El motivo cuando Juan la tomó con un paso ya empezado.
    static let fraseUsa = "Juan está usando esta página y no la moví. Espera unos segundos y léela otra vez antes de seguir."

    /// ¿Se le dice al Hub que Juan la tiene (op mano)? Si la toca, escribe o la tiene abierta para entrar. Al soltarla el Hub puede
    /// tomarlo como su «Listo» (Hub Decisión 217): por eso cerrar el teclado nunca la suelta (`escribio`).
    static func avisa(_ p: Porque?, aLaVista: Bool, prestada: Bool) -> Bool {
        guard let p, !prestada else { return false }
        return p != .entra || aLaVista
    }

    // MARK: - No recargar lo que ya está

    /// Cómo quedó el último «abrir» de un agente en esta pestaña.
    struct Abierta: Equatable {
        /// La dirección que pidió y la página donde quedó (un sitio sin sesión manda a su página de entrar).
        var pedida = "", quedo = ""
        /// Ya se le dijo una vez que esa página está abierta.
        var dicho = false
    }
    static func mismaPagina(_ a: String, _ b: String) -> Bool {
        let l = { (u: String) -> String in
            var s = u
            if s.hasSuffix("#") { s.removeLast() }
            while s.hasSuffix("/") { s.removeLast() }
            return s
        }
        return !l(a).isEmpty && l(a) == l(b)
    }
    /// ¿El «abrir» es de la página que ya está abierta? Entonces se lee y no se recarga. Si el agente lo pide otra vez porque de
    /// verdad la quiere recargar, sí, salvo en una página privada. Una que no cargó se abre siempre.
    static func yaEsta(_ pide: String, actual: String, _ x: Abierta, fallo: Bool, privada: Bool) -> Bool {
        guard !fallo, mismaPagina(pide, actual) || (mismaPagina(pide, x.pedida) && mismaPagina(actual, x.quedo)) else { return false }
        return privada || !x.dicho
    }
    static let fraseYaEsta = "Esa página ya estaba abierta: no la recargué. Si de verdad hay que recargarla, pide abrirla otra vez."

    /// El Hub vuelve a entregar un paso a los 90 s si la respuesta no le llegó. Si ese paso ya se hizo, se le manda la misma
    /// respuesta: hacerlo otra vez recargaba la página o repetía un toque. Lo que solo mira se hace de nuevo.
    static func contestaIgual(_ accion: String) -> Bool { !["leer", "esperar", "enlaces", "bandeja"].contains(accion) }

    /// Lo que sale de un paso ya empezado cuando Juan tomó la página: si se hizo y qué cambió, sin lo que hay en ella.
    /// Si quitó algo, deja la marca `quitado`: esa lectura no vale como haber mirado la página. La marca no sale al Hub (SesionesReglas.salida).
    static let quitado = "sin_lo_suyo"
    static func sinLoSuyo(_ r: [String: Any]) -> [String: Any] {
        var o = r, quito = false
        for k in ["texto", "elementos", "titulo", "enlaces", "fila"] where o.removeValue(forKey: k) != nil { quito = true }
        if quito { o[quitado] = true }
        if quito, o["que"] == nil { o["que"] = "Juan está usando esta página: léela otra vez cuando la suelte." }
        return o
    }

    // MARK: - Ya entró: lo llevan a donde hace falta

    /// Juan, 31-dic-2026: «una vez que ya hice login, los 4 fantásticos deberían tomar el mando y llevarme específicamente a la
    /// página que se necesita… ya se hizo login, ok, ahora espera, te voy a llevar». Tras entrar, un sitio cae en su inicio: nadie
    /// volvía a la página del encargo hasta «Listo, sigue». Ahora, si la entrada ya quedó atrás y Juan no la está usando, la
    /// página vuelve a ser del agente y va a la última que él pidió abrir. Un solo dueño a la vez, como siempre.
    enum TrasEntrar: Equatable {
        /// Todavía no: falta la segunda verificación, sigue cargando o Juan la está usando.
        case espera
        /// Ya entró: la página es otra vez del agente, que sigue desde ahí.
        case suelta
        /// Ya entró y cayó en otra parte: se le lleva a la página del encargo.
        case lleva(String)
    }
    static let fraseLlevo = "Listo, ya entraste. Te llevo."
    /// Lo que se queda esa frase si nadie pide nada más.
    static let llevoDura: TimeInterval = 45
    /// Tras su último toque en la página nueva (cerrar un aviso, decir «ahora no»), lo que se espera antes de moverla.
    static let trasSuToque: TimeInterval = 8

    /// Lo que se ve de la página en ese momento. Nada de lo que hay escrito en ella.
    struct Ahora: Equatable {
        var url = ""
        /// Pide algo privado, hay un marco para entrar, o es un pago o dar acceso.
        var delicada = false
        var cargando = false
        /// Hace cuánto que la página es la misma, ya cargada y sin nada privado.
        var quieta: TimeInterval = 0
        var teclado = false
        /// Hace cuánto que la tocó (esta misma carga); nil: no la ha tocado.
        var toco: TimeInterval? = nil
        /// Un paso corriendo, una tarjeta puesta o algo que Juan está haciendo con su dedo.
        var ocupada = false
    }
    /// `pidio`: esta pestaña mostró una entrada (contraseña, código o captcha) y todavía no se resolvió. `meta`: la última página que
    /// el agente pidió abrir, o nil si no hay o no se puede abrir sola. `dijo`: Juan tocó «Listo, sigue», no hace falta esperar más.
    static func trasEntrar(pidio: Bool, _ x: Ahora, meta: String?, dijo: Bool = false) -> TrasEntrar {
        guard pidio, !x.delicada, !x.ocupada, !x.teclado, !x.url.isEmpty, x.url != "about:blank", !pareceEntrada(x.url) else { return .espera }
        if !dijo {
            guard !x.cargando, x.quieta >= trasCargar else { return .espera }
            if let t = x.toco, t < trasSuToque { return .espera }
        }
        guard let m = meta, !mismaPagina(m, x.url), !pareceEntrada(m), familia(m) == familia(x.url), !familia(m).isEmpty else { return .suelta }
        return .lleva(m)
    }

    /// ¿Podría seguir en la entrada? El espejo de sesSigueEntrada_ del Hub: mira el sitio, la ruta y lo de después de «#»
    /// (contraseña, código, verificación, recuperar). Ante la duda, sí.
    static func pareceEntrada(_ url: String) -> Bool {
        guard let r = url.range(of: "://") else { return true }
        let resto = String(url[r.upperBound...])
        if resto.range(of: "^(auth|login|signin|sso|accounts|appleid|idmsa)\\d?\\.", options: [.regularExpression, .caseInsensitive]) != nil { return true }
        let p = resto.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map { String($0.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "") }
        guard let ruta = p.joined(separator: "/").removingPercentEncoding else { return true }
        return ruta.folding(options: .diacriticInsensitive, locale: nil).split(whereSeparator: { "/#".contains($0) }).dropFirst()
            .contains { $0.range(of: entradaRE, options: [.regularExpression, .caseInsensitive]) != nil }
    }
    private static let entradaRE = "(^|[-_.])(log-?in|log-?on|sign-?in|iniciar|inicio-?sesion|acceder|acceso|ingres|entrar|password|passwd|passkey|contrase|clave|mfa|2fa|two-?(factor|step)|2-?step|dos-?pasos|otp|totp|challenge|checkpoint|captcha|verif|forgot|recover|recuper|reset|codigo|security-?code|sso(?![a-z])|oauth|auth(?!or)|identifier|approve(?![a-z])|authori[sz](?:e(?!d)|ation)|device(?=$|[-_.](?:auth|code|login|activat|confirm|link|verif)))"

    /// El sitio sin su subdominio («dashboard.ejemplo.com» → «ejemplo.com»; «app.ejemplo.com.gt» → «ejemplo.com.gt»). Solo https.
    static func familia(_ url: String) -> String {
        guard url.lowercased().hasPrefix("https://"), let h = URL(string: url)?.host?.lowercased() else { return "" }
        let l = h.split(separator: ".").map(String.init)
        guard l.count > 2 else { return h }
        let n = l[l.count - 1].count == 2 && ["com", "co", "org", "net", "gob", "gov", "edu", "ac", "or", "ne"].contains(l[l.count - 2]) ? 3 : 2
        return l.suffix(n).joined(separator: ".")
    }

    // MARK: - Avisarle al Hub, en orden

    /// Los avisos «mano» de una pestaña: uno a la vez, y el de soltar se repite hasta que el Hub conteste.
    struct Mano: Equatable {
        private var enVuelo: Bool?
        private var salio = Date.distantPast
        /// Cuándo salió el último «la tiene Juan» que el Hub contestó.
        private var dicho: Date?
        /// Se le dijo que Juan la tiene (o Juan pidió soltarla) y todavía no contestó que quedó libre.
        private var porSoltar = false

        /// Qué se manda ahora: true, la tiene Juan; false, la soltó; nil, nada. `renueva`: se le recuerda antes de cada minuto.
        mutating func sigue(quiere: Bool, renueva: Bool, ahora: Date) -> Bool? {
            guard enVuelo == nil else { return nil }
            if quiere {
                if let d = dicho, !renueva || ahora.timeIntervalSince(d) < EntrarReglas.recordar { return nil }
                porSoltar = true
            } else if !porSoltar { return nil }
            enVuelo = quiere; salio = ahora
            return quiere
        }
        mutating func contesto(_ llego: Bool) {
            guard let si = enVuelo else { return }
            enVuelo = nil
            dicho = si && llego ? salio : nil
            if !si, llego { porSoltar = false }
        }
        /// «Que siga», con su dedo: se manda aunque esta app no recuerde haberla tomado.
        mutating func suelta() { porSoltar = true }
    }

    /// ¿Se deja quieta (sin zoom ni cursor)? Desde que Juan la toca hasta que carga otra página.
    static func quieta(_ t: Turno) -> Bool { t.teclado || t.tocoEsta }

    /// El zoom ya puesto cuando el sitio pasa solo al paso siguiente (del usuario a la contraseña) con Juan escribiendo: la página
    /// vuelve completa, para que nada quede tapado, sin tocarle el cursor. Con el mismo paso, no se mueve nada.
    static func devuelveCompleta(puesto: String?, ahora: String?) -> Bool { puesto != nil && puesto != ahora }

    // MARK: - iOS cerró la página

    /// iOS cierra el proceso de una página cuando falta memoria, y WebKit la vuelve a cargar solo si la app no dice nada: con un
    /// formulario a medias, lo escrito se borra sin aviso. Si es de Juan o ya pasó hace poco, se le dice; si no, se abre otra vez.
    enum Muerte: Equatable { case avisar, recargar }
    static let ventanaMuerte: TimeInterval = 90
    static func alMorir(deJuan: Bool, aLaVista: Bool, antes: Date?, ahora: Date) -> Muerte {
        deJuan || aLaVista || (antes.map { ahora.timeIntervalSince($0) < ventanaMuerte } ?? false) ? .avisar : .recargar
    }
    static let fraseMuerte = "El iPhone o el iPad cerró esta página para liberar memoria. Lo que habías escrito no se guardó."

    // MARK: - El formulario de entrar en un marco de otro dominio

    /// Lo que dijo cada marco y cuándo. Un marco que se fue ya no repite, y su aviso vence.
    static let venceMarco: TimeInterval = 15
    static func hayMarco(_ marcos: [String: Date], ahora: Date) -> Bool { marcos.values.contains { ahora.timeIntervalSince($0) < venceMarco } }
    /// De vuelta en la app: ningún marco pudo repetir mientras tanto, así que lo que dijeron cuenta desde ahora. El que ya no esté, vence solo.
    static func renovar(_ marcos: [String: Date], ahora: Date) -> [String: Date] { marcos.mapValues { _ in ahora } }
    /// El aviso de un marco: quién es (un número al azar) y si tiene a la vista un campo para entrar. Lo demás no se mira.
    static func deMarco(_ v: Any?) -> (id: String, entrar: Bool)? {
        guard let d = v as? [String: Any], let id = d["id"] as? String, !id.isEmpty, id.count <= 20, let e = d["entrar"] as? Bool else { return nil }
        return (id, e)
    }

    /// Corre solo en los marcos (nunca en la página principal, que ya tiene su detector): dice sí o no, nunca un dato.
    static let jsMarco = #"""
    (function(){
      if (window === window.top || window.__almaMarco) return; window.__almaMarco = 1;
      var ENTRAR = /(log-?in|sign-?in|appleauth|oauth|\bauth\b|\bsso\b|iniciar-?sesion|acceder)/i;
      var id = String(Math.random()).slice(2, 14), antes = false;
      function vis(e) {
        var r = e.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return false;
        var s = getComputedStyle(e); return !(s.visibility === 'hidden' || s.display === 'none' || +s.opacity < 0.05);
      }
      function hay() {
        if (innerWidth < 120 || innerHeight < 80) return false;
        var l = document.querySelectorAll('input'), url = ENTRAR.test(location.hostname + location.pathname);
        for (var i = 0; i < l.length; i++) {
          var e = l[i], t = (e.type || 'text').toLowerCase(), ac = (e.getAttribute('autocomplete') || '').toLowerCase();
          var pide = t === 'password' || /current-password|new-password|one-time-code|username/.test(ac) || (url && /^(text|email|tel|number)$/.test(t));
          if (pide && !e.disabled && vis(e)) return true;
        }
        return false;
      }
      function avisar(si) { try { webkit.messageHandlers.almaMarco.postMessage({ id: id, entrar: si }); } catch (x) {} }
      function mirar() { var si = hay(); if (si || antes) avisar(si); antes = si; }
      mirar(); setInterval(mirar, 3000);
      [400, 1200].forEach(function (ms) { setTimeout(mirar, ms); });
      addEventListener('pagehide', function () { if (antes) avisar(false); antes = false; });
    })();
    """#
}
