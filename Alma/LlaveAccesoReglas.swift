import Foundation

/// Las llaves de acceso (passkeys) dentro de la app (Juan, 31-dic-2026: «Alma no permite el ingreso al KeyPass. Y eso hace todo
/// más difícil»). iOS solo deja usarlas en una página de la app si su sitio está vinculado a la app; con las demás la página ve
/// que la función existe, la pide y falla ahí mismo. Mientras la app no sea navegador para Apple:
///  · `js` esconde la función antes de que la página cargue, así ofrece su camino de siempre: usuario, contraseña y código;
///  · si la página insiste, no falla en silencio: la app dice qué hacer (`frase`) y lleva al campo (`jsIr`).
/// No es una llave de API (LlavesReglas): una llave de acceso la guarda iOS y la app nunca la ve, igual que la contraseña.
/// Lógica pura: Pruebas/LlaveAcceso (main.swift en la Mac; pagina.mjs en un navegador de verdad).
enum LlaveAccesoReglas {

    /// EL ÚNICO lugar que decide si las páginas pueden usar llaves de acceso. `esquemas`: los de CFBundleURLTypes. El paso
    /// «Navegador por defecto» de testflight.yml pone juntos «https» y el permiso com.apple.developer.web-browser, y iOS no deja
    /// leer el permiso desde la app: con «https» ahí, la app salió con él y ya no se esconde nada. Ese día hay que probar una en
    /// un iPhone: Apple no dice que el permiso baste.
    static func disponibles(esquemas: [String]) -> Bool { esquemas.contains { $0.lowercased() == "https" } }

    // MARK: - El aviso

    static let frase = "Aquí todavía no funciona tu llave de acceso. Usa tu contraseña: toca el campo y elígela con Face ID."
    static let boton = "Ir a la contraseña"
    static let sinCampo = "No veo dónde va la contraseña. Busca en la página «Usar contraseña» o «Probar de otra forma»."

    /// Quién la pide, encima de la frase: los dominios que dice iOS, no la página. Un renglón por dominio, para que los dos se lean.
    static func quien(_ dominio: String, dentroDe sitio: String) -> [String] {
        mismo(dominio, sitio) ? ["Lo pide " + dominio] : ["Lo pide " + dominio + ",", "dentro de " + sitio]
    }

    /// Un toque de Juan vale este rato para un marco de adentro.
    static let valeToque: TimeInterval = 5
    /// Los sitios que ya avisaron en una pestaña, y cuándo salió o se quitó su último aviso.
    typealias Vistos = [String: Date]
    static let topeVistos = 20
    /// ¿Se avisa? `toque`: el último toque de su dedo en esa página, medido por la app (DedoEnPagina); lo que diga la página no
    /// cuenta. La página principal avisa sola una vez por sitio; un marco, solo recién tocada la página; y en un sitio que ya
    /// avisó (también si lo cerró), solo con un toque más nuevo. Con la lista llena, un sitio más también lo necesita.
    static func avisa(principal: Bool, sitio: String, toque: Date?, vistos: Vistos, ahora: Date) -> Bool {
        if !principal { guard let toque, ahora.timeIntervalSince(toque) < valeToque else { return false } }
        guard let antes = vistos[sitio] ?? (vistos.count < topeVistos ? nil : vistos.values.max()) else { return true }
        return toque.map { $0 > antes } ?? false
    }
    /// La lista con ese sitio al día; si no cabe, sale el más viejo.
    static func anotar(_ sitio: String, _ hora: Date, en vistos: Vistos) -> Vistos {
        var v = vistos
        if v[sitio] == nil, v.count >= topeVistos, let viejo = v.min(by: { $0.value < $1.value })?.key { v[viejo] = nil }
        v[sitio] = hora
        return v
    }

    static func mismo(_ a: String, _ b: String) -> Bool { !a.isEmpty && a.lowercased() == b.lowercased() }
    /// Un marco avisa si es del mismo sitio o si la página le dio el permiso de pedir la llave. `lista`: lo que contesta
    /// `jsMarcos` (primero el sitio de la página). Sin respuesta, o si ya es otra página, no.
    static func conPermiso(_ lista: Any?, sitio: String, dominio: String) -> Bool {
        guard let l = lista as? [String], let casa = l.first, mismo(casa, sitio) else { return false }
        return l.contains { mismo($0, dominio) }
    }

    /// Qué queda en el aviso después de «Ir a la contraseña»: nil, se va (`jsIr` encontró por dónde).
    static func despues(_ r: String?) -> String? { ["clave", "camino", "usuario"].contains(r ?? "") ? nil : sinCampo }

    /// El documento que pide la llave, como lo dice iOS (WKFrameInfo).
    struct Marco { let principal: Bool; let dominio: String }
    /// Lo que contestó la página principal a `jsMarcos`, y en qué sitio se le preguntó.
    struct Permiso { let sitio: String; let lista: Any? }
    /// Qué hace la app con un pedido: nada, preguntarle a la página principal por el permiso de ese marco, o avisar.
    enum Paso: Equatable { case nada, pregunta(String), avisa }
    /// Un lugar donde buscar el campo y el sitio que tiene que seguir siendo.
    struct Busca: Equatable { let enMarco: Bool; let dominio: String }
    struct Aviso: Equatable {
        /// Cuál es, de los que han salido en la pestaña.
        let numero: Int
        let principal: Bool
        let url: String
        let sitio: String
        let dominio: String
        /// Lo que se lee; nil, Juan ya lo quitó.
        var texto: String?
        /// Dónde busca «Ir a la contraseña», en orden: donde la pidieron y, si fue un marco, después en la página.
        var donde: [Busca] {
            (principal ? [] : [Busca(enMarco: true, dominio: dominio)]) + [Busca(enMarco: false, dominio: sitio)]
        }
    }
    /// Todo lo que se sabe de una pestaña y TODA la decisión: LlaveAcceso solo le cuenta lo que pasó y hace lo que contesta.
    struct Pestana {
        private(set) var aviso: Aviso?
        private(set) var vistos: Vistos = [:]
        private(set) var toque: Date?
        private var numero = 0

        mutating func toco(ahora: Date = Date()) { toque = ahora }

        /// Una página pidió una llave de acceso. `url`: la dirección de la pestaña. Un marco se decide en dos vueltas: primero
        /// contesta `pregunta` y, con el `permiso`, se vuelve a mirar todo.
        mutating func pide(_ m: Marco, en url: URL?, permiso: Permiso? = nil, ahora: Date = Date()) -> Paso {
            guard let url, let sitio = url.host, avisa(principal: m.principal, sitio: sitio, toque: toque, vistos: vistos, ahora: ahora) else { return .nada }
            if m.principal {
                guard mismo(sitio, m.dominio) else { return .nada }
            } else {
                guard let permiso else { return .pregunta(sitio) }
                guard permiso.sitio == sitio, conPermiso(permiso.lista, sitio: sitio, dominio: m.dominio) else { return .nada }
            }
            numero += 1
            aviso = Aviso(numero: numero, principal: m.principal, url: url.absoluteString, sitio: sitio, dominio: m.dominio, texto: frase)
            vistos = anotar(sitio, ahora, en: vistos)
            return .avisa
        }
        /// El aviso, mientras la pestaña siga en la página que la pidió.
        func texto(en direccion: String) -> String? { aviso?.url == direccion ? aviso?.texto : nil }
        var quien: [String] { aviso.map { LlaveAccesoReglas.quien($0.dominio, dentroDe: $0.sitio) } ?? [] }
        func sigue(_ a: Aviso) -> Bool { aviso?.numero == a.numero && aviso?.texto != nil }
        /// La ✕ (nil) o lo que quedó después del botón: desde aquí, solo se repite con un toque nuevo.
        /// `a`: el aviso que tocó. Si ya se fue o hay otro, no cambia nada.
        mutating func deja(_ texto: String?, de a: Aviso, ahora: Date = Date()) {
            guard sigue(a) else { return }
            aviso?.texto = texto
            vistos = anotar(a.sitio, ahora, en: vistos)
        }
    }

    // MARK: - En la página

    /// Al empezar cada documento, en todos los marcos y en el mundo de la página. Sin PublicKeyCredential, la página sabe que
    /// este navegador no las tiene. Lo demás de navigator.credentials sigue igual. En las páginas de Spacio AM no hace nada
    /// (su Face ID de la web pregunta por esta función).
    static let js = #"""
    (function () {
      var casa = location.hostname || String(window.origin || '').replace(/^https?:\/\//, '').replace(/:\d+$/, '');
      if (/(^|\.)spacioam\.com$/i.test(casa)) return;
      try { delete window.PublicKeyCredential; } catch (x) {}
      if (window.PublicKeyCredential) try { Object.defineProperty(window, 'PublicKeyCredential', { value: undefined, configurable: true, writable: true }); } catch (x) {}
      var C = window.CredentialsContainer, P = C && C.prototype;
      if (!P) return;
      function no() { return new DOMException('The operation is not allowed.', 'NotAllowedError'); }
      function avisa() { try { webkit.messageHandlers.almaLlaveAcceso.postMessage(true); } catch (x) {} }
      function sinLlave(o, pide) {
        var s = o.signal;
        if (s && s.aborted) return Promise.reject(s.reason);
        // La sugerencia en el campo de usuario: espera callada, como cuando no hay ninguna guardada.
        if (pide && o.mediation === 'conditional') return new Promise(function (_, mal) {
          if (s) s.addEventListener('abort', function () { mal(s.reason); }, { once: true });
        });
        if (pide && o.mediation !== 'silent') avisa();
        return Promise.reject(no());
      }
      function cambia(n, hacer) {
        var d = Object.getOwnPropertyDescriptor(P, n);
        if (!d || typeof d.value !== 'function') return;
        d.value = hacer(d.value);
        try { Object.defineProperty(P, n, d); } catch (x) {}
      }
      cambia('get', function (antes) { return ({ get() { var o = arguments[0]; return o && o.publicKey ? sinLlave(o, true) : antes.apply(this, arguments); } }).get; });
      cambia('create', function (antes) { return ({ create() { var o = arguments[0]; return o && o.publicKey ? sinLlave(o, false) : antes.apply(this, arguments); } }).create; });
    })();
    """#

    /// En la página principal: su sitio y los de sus marcos con permiso para pedir una llave de acceso (allow). Solo mira.
    static let jsMarcos = #"""
    (function () {
      var l = [location.hostname];
      Array.prototype.forEach.call(document.querySelectorAll('iframe[allow]'), function (f) {
        var m = /^https?:\/\/([^\/:?#@]+)(:\d+)?([\/?#]|$)/i.exec(f.src || '');
        if (!m || f.getAttribute('srcdoc') !== null) return;
        var p = String(f.getAttribute('allow')).toLowerCase().split(';').map(function (x) { return x.trim().split(/\s+/); })
          .filter(function (x) { return x[0] === 'publickey-credentials-get'; })[0];
        if (!p) return;
        var si = p.length === 1 || p.slice(1).some(function (x) {
          return x === '*' || x === "'src'" || x.replace(/^https?:\/\//, '').replace(/:\d+$/, '') === m[1].toLowerCase();
        });
        if (si) l.push(m[1]);
      });
      return l;
    })()
    """#

    /// «Ir a la contraseña», con el dedo de Juan (nunca un agente): deja a la vista y marca el campo de la contraseña; si no
    /// está, toca el «Usar contraseña» de la página; si no, marca el del usuario; si no, toca «Probar de otra forma». No pone
    /// el cursor (sin un toque suyo iOS no abre el teclado ni ofrece la contraseña), no lee ni escribe nada. Dice qué encontró.
    /// Solo si sigue siendo el sitio que dice el aviso (`dominio`). Dentro de un marco solo marca el campo: ahí nunca toca un botón.
    static func ir(_ dominio: String) -> String {
        let d = (try? JSONEncoder().encode([dominio.lowercased()])).flatMap { String(data: $0, encoding: .utf8) }
        return jsIr + "(" + (d ?? "[]") + ")"
    }
    static let jsIr = #"""
    (function (espera) {
      var marco = window !== window.top;
      if (location.hostname.toLowerCase() !== espera[0]) return '';
      function vis(e) {
        var r = e.getBoundingClientRect(), s = getComputedStyle(e);
        return r.width > 2 && r.height > 2 && s.visibility !== 'hidden' && s.display !== 'none' && +s.opacity > 0.05;
      }
      function lista(q) { return Array.prototype.filter.call(document.querySelectorAll(q), function (e) { return !e.disabled && vis(e); }); }
      function ac(e) { return (e.getAttribute('autocomplete') || '').toLowerCase(); }
      function marca(e, que) {
        e.scrollIntoView({ block: 'center' });
        var o = e.style.outline, f = e.style.outlineOffset, t = 0;
        function quita() { clearTimeout(t); e.removeEventListener('focus', quita); e.style.outline = o; e.style.outlineOffset = f; }
        e.style.outline = '3px solid #B54D36'; e.style.outlineOffset = '2px';
        e.addEventListener('focus', quita); t = setTimeout(quita, 8000);
        return que;
      }
      function dice(e) { return String(e.innerText || e.value || e.getAttribute('aria-label') || '').replace(/\s+/g, ' ').trim(); }
      function toca(re) {
        if (marco) return false;
        var b = lista('button,a,[role=button],[role=link],input[type=button],input[type=submit]').filter(function (e) { return re.test(dice(e)); })[0];
        if (b) b.click();
        return !!b;
      }
      var campos = lista('input').filter(function (e) { return !e.readOnly; });
      var clave = campos.filter(function (e) { return ac(e).indexOf('new-password') < 0 && (e.type === 'password' || ac(e).indexOf('current-password') >= 0); })[0];
      if (clave) return marca(clave, 'clave');
      if (toca(/^(usar|ingresar|escribir|entrar con|iniciar sesi[oó]n con|continuar con|use|enter|sign in with|log in with|continue with)( (mi|tu|la|una|my|your|a))? (contrase[nñ]a|password)( (instead|en su lugar))?$/i)) return 'camino';
      var usuario = campos.filter(function (e) {
        return /^(text|email|tel)$/.test(e.type) && (/\b(username|email|tel)\b/.test(ac(e)) || e.type === 'email' || /(user|usuario|e-?mail|correo|login|phone|tel[eé]fono)/i.test([e.name, e.id, e.placeholder].join(' ')));
      })[0];
      if (usuario) return marca(usuario, 'usuario');
      return toca(/^((probar|intentar|usar)( (de|con))? otr[oa] (m[eé]todo|forma|manera|modo|opci[oó]n)|try another way|(use|try) another method)$/i) ? 'camino' : '';
    })
    """#
}
