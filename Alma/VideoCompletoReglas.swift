import Foundation

/// Un video a pantalla completa en el Navegador de Alma (Juan, 27-dic-2026: «que cuando se reprodujera un video se ocultara la parte
/// de abajo del navegador y se ocultara la parte de arriba… y que siempre tuviéramos acceso tanto a la parte de abajo como a la parte
/// de arriba cuando el usuario hace movimientos en esa zona»). Mientras corre el video principal de una página de fuera, la página
/// ocupa toda la pantalla; un toque en la orilla de arriba o en la de abajo trae sus barras, cada una las suyas, y se van solas.
/// En pausa, al terminar, al cambiar de página o con un campo de escribir, todo vuelve. Nunca en una página de contraseña, pago o
/// banco, ni donde trabajan Los 4: ahí las barras dicen dónde estás. Lógica pura: se prueba sola (Pruebas/VideoCompleto).
enum VideoCompletoReglas {

    // MARK: - Lo que dice cada marco de la página

    struct Video: Equatable {
        var sonido = false
        /// La persona tocó este video con el dedo.
        var tocado = false
        /// Un adorno: en silencio, en bucle y sin controles.
        var fondo = false
        /// Lo que mide, en puntos de su página, y qué parte se ve (0…1).
        var ancho = 0.0, alto = 0.0, visto = 0.0
    }
    struct Marco: Equatable {
        var video: Video?
        /// Hay un campo de escribir activo.
        var campo = false
        /// Un marco de adentro pide una contraseña, un código o una tarjeta.
        var clave = false
    }

    static func leer(_ cuerpo: Any?) -> (id: String, marco: Marco)? {
        guard let d = cuerpo as? [String: Any], let id = d["id"] as? String, !id.isEmpty, id.count <= 20 else { return nil }
        let si = { (o: [String: Any], k: String) in (o[k] as? Bool) ?? ((o[k] as? NSNumber)?.boolValue ?? false) }
        var m = Marco(video: nil, campo: si(d, "campo"), clave: si(d, "clave"))
        if let v = d["video"] as? [String: Any] {
            let n = { (k: String) -> Double in
                let x = (v[k] as? Double) ?? (v[k] as? NSNumber)?.doubleValue ?? (v[k] as? Int).map(Double.init) ?? 0
                return x.isFinite ? max(0, x) : 0
            }
            m.video = Video(sonido: si(v, "sonido"), tocado: si(v, "tocado"), fondo: si(v, "fondo"), ancho: n("ancho"), alto: n("alto"), visto: min(1, n("visto")))
        }
        return (id, m)
    }

    /// ¿Es el video principal? Suena o lo tocó la persona, no es un adorno, se ve al menos la mitad y llena la mayor parte del ancho
    /// o del alto. `ya`: con las barras escondidas se pide menos, para que el cambio de tamaño no las haga ir y venir.
    /// `escala`: puntos de la pantalla por punto de la página (una página de computadora se ve más chica).
    static func principal(_ v: Video, escala: Double, ancho: Double, alto: Double, ya: Bool) -> Bool {
        guard !v.fondo, v.sonido || v.tocado, escala > 0, ancho > 0, alto > 0 else { return false }
        let w = v.ancho * escala / ancho, h = v.alto * escala / alto
        // Una tira muy baja (un anuncio de borde a borde) no es una película.
        guard h >= 0.15, w >= 0.3 else { return false }
        return v.visto >= (ya ? 0.4 : 0.5) && max(w, h) >= (ya ? 0.45 : 0.6)
    }

    enum Pide: Equatable {
        case nada, video
        /// Se escribe o hay algo privado: las barras vuelven ya, sin esperar.
        case volver
    }
    /// `tocada`: la persona ya puso el dedo en esta página. Sin eso nada se esconde: una página que arranca sola un video no decide.
    static func pide(_ marcos: [Marco], tocada: Bool, escala: Double, ancho: Double, alto: Double, ya: Bool) -> Pide {
        if marcos.contains(where: { $0.campo || $0.clave }) { return .volver }
        return tocada && marcos.contains { $0.video.map { principal($0, escala: escala, ancho: ancho, alto: alto, ya: ya) } ?? false } ? .video : .nada
    }

    /// Lo último que dijo cada marco. Con el cupo lleno, un campo de escribir o algo privado entra siempre: sale uno que no los tenga.
    struct Marcos {
        static let cupo = 40
        private var todos: [String: (marco: Marco, t: Double)] = [:]
        var lista: [Marco] { todos.values.map { $0.marco } }
        var clave: Bool { todos.values.contains { $0.marco.clave } }
        mutating func dice(_ id: String, _ m: Marco, _ ahora: Double) {
            vencen(ahora)
            if todos[id] == nil, todos.count >= Marcos.cupo {
                guard m.campo || m.clave, let sale = todos.first(where: { !$0.value.marco.campo && !$0.value.marco.clave })?.key else { return }
                todos[sale] = nil
            }
            todos[id] = (m, ahora)
        }
        /// Un marco que ya no habla se fue.
        mutating func vencen(_ ahora: Double) { todos = todos.filter { ahora - $0.value.t < vence } }
    }

    // MARK: - Dónde se puede

    /// La página lo admite: de fuera, ya mirada por el detector de privacidad y sin nada privado (aunque Juan haya dicho «Listo»),
    /// que no sea de un banco ni de pagos, y que no esté prestada a Los 4.
    static func admite(navegar: Bool, mirada: Bool, privada: Bool, delicada: Bool, prestada: Bool) -> Bool {
        navegar && mirada && !privada && !delicada && !prestada
    }
    /// ¿Ahora? `lugar`: la pantalla está libre (sin llamada, hojas ni otra cosa de Alma). `clave`: un marco de adentro pide algo privado.
    static func permiso(lugar: Bool, admite: Bool, clave: Bool, voz: Bool, teclado: Bool) -> Bool { lugar && admite && !clave && !voz && !teclado }
    /// La pantalla completa que pidió una página se cierra si no hay permiso, si su pestaña no es la que se ve o si la tienen Los 4.
    static func cierra(permiso: Bool, aLaVista: Bool, prestada: Bool) -> Bool { !permiso || !aLaVista || prestada }

    // MARK: - Los tiempos (segundos)

    /// Cada cuánto dice la página que el video sigue (js), y cuánto se espera sin saber de ella antes de devolver las barras.
    static let vence = 4.0
    /// Una pausa muy corta (adelantar, pasar del anuncio a la película) no trae las barras.
    static let gracia = 0.6
    /// Lo que se quedan las barras después del último toque en su zona.
    static let seVan = 4.0
    static let avisoDura = 4.0
    static func aviso(_ sitio: String) -> String { (sitio.isEmpty ? "" : sitio + " · ") + "Toca la orilla de arriba o la de abajo para ver las barras" }

    /// El aviso de cómo volver, una vez por página: cuenta cuando se quedó su tiempo entero o la persona ya trajo una barra. Si se
    /// corta antes, la próxima vez sale entero.
    struct Aviso: Equatable {
        private(set) var cumplido = false
        private var desde: Double?
        /// Las barras se esconden: ¿sale?
        mutating func empieza(_ ahora: Double) -> Bool { desde = cumplido ? nil : ahora; return !cumplido }
        /// Se quita, por su tiempo o porque las barras volvieron.
        mutating func termina(_ ahora: Double) { if let d = desde, ahora - d >= avisoDura { cumplido = true }; desde = nil }
        mutating func trajoBarra() { cumplido = true; desde = nil }
    }

    // MARK: - Las orillas

    enum Borde: Equatable { case arriba, abajo }
    /// La orilla que trae cada barra: angosta, para no estorbar a los controles del reproductor. El toque también le llega a la página.
    static let franja = 32.0
    static func franja(segura: Double) -> Double { max(franja, segura) }

    /// En qué orilla cae un toque, o en qué barra si ya está a la vista (`barraArriba`, `barraAbajo`: su alto; 0, escondida).
    static func borde(y: Double, alto: Double, arriba: Double, abajo: Double, barraArriba: Double = 0, barraAbajo: Double = 0) -> Borde? {
        guard alto > 0, y >= 0, y <= alto else { return nil }
        if y <= max(arriba, barraArriba) { return .arriba }
        if y >= alto - max(abajo, barraAbajo) { return .abajo }
        return nil
    }

    // MARK: - En la página (WKContentWorld.defaultClient, en todos sus marcos)

    /// Dice qué video corre, cuánto mide, cuánto se ve en la pantalla (también desde un marco de otro sitio) y si se está escribiendo.
    /// Nunca dice qué video es ni qué se escribe, y no cambia nada de la página.
    static let js = #"""
(function(){
  if (window.__almaVideo) return; window.__almaVideo = true;
  var id = Math.random().toString(36).slice(2, 12), raices = [document], tocado = null, bajo = null, reloj = 0, ojo = null, dijo = false;
  var EVENTOS = ['play', 'playing', 'pause', 'ended', 'emptied', 'volumechange', 'loadedmetadata', 'enterpictureinpicture', 'leavepictureinpicture'];
  var PRIVADO = 'input[type=password],input[autocomplete^="cc-"],input[autocomplete="one-time-code"]';
  function escuchar(r) { EVENTOS.forEach(function (n) { r.addEventListener(n, pronto, true); }); }
  function videos() { var l = []; raices.forEach(function (r) { l = l.concat(Array.prototype.slice.call(r.querySelectorAll('video'))); }); return l; }
  function area(v) { var r = v.getBoundingClientRect(); return r.width * r.height; }
  /* Transparente u oculto, él o lo que lo contiene: no se ve. */
  function pintado(v) {
    var o = 1;
    for (var e = v; e; e = e.parentElement || (e.getRootNode() instanceof ShadowRoot ? e.getRootNode().host : null)) o *= +getComputedStyle(e).opacity;
    return o >= 0.2 && getComputedStyle(v).visibility === 'visible';
  }
  function corre(v) {
    if (v.paused || v.ended || !v.videoWidth || !pintado(v) || document.pictureInPictureElement === v) return false;
    var m = v.webkitPresentationMode; return !m || m === 'inline';
  }
  function actual() { return videos().filter(corre).sort(function (a, b) { return area(b) - area(a); })[0] || null; }
  function campo() {
    var e = document.activeElement; while (e && e.shadowRoot && e.shadowRoot.activeElement) e = e.shadowRoot.activeElement;
    if (!e || !document.hasFocus()) return false;
    if (e.isContentEditable) return true;
    if (e.tagName === 'TEXTAREA') return !e.readOnly && !e.disabled;
    return e.tagName === 'INPUT' && !/^(button|submit|reset|checkbox|radio|range|color|file|image|hidden)$/.test(e.type) && !e.readOnly && !e.disabled;
  }
  function clave() {
    if (window === top || innerWidth < 80 || innerHeight < 40) return false;   // la página principal la mira su detector
    return Array.prototype.some.call(document.querySelectorAll(PRIVADO), function (e) {
      var r = e.getBoundingClientRect(); return r.width > 0 && r.height > 0 && getComputedStyle(e).visibility !== 'hidden'; });
  }
  function decir(v, visto) {
    var o = { id: id, campo: campo(), clave: clave(), video: null };
    if (v) {
      var r = v.getBoundingClientRect(), mudo = v.muted || v.volume === 0;
      o.video = { sonido: !mudo, tocado: tocado === v, fondo: mudo && v.loop && !v.controls, ancho: r.width, alto: r.height, visto: visto };
    }
    var algo = !!v || o.campo || o.clave;
    if (algo || dijo) { try { webkit.messageHandlers.almaVideo.postMessage(o); } catch (x) {} }
    dijo = algo;
  }
  function mirar() {
    clearTimeout(reloj); if (ojo) { ojo.disconnect(); ojo = null; }
    var v = actual();
    if (v) {   // lo que se ve se mide contra la pantalla, no contra el marco
      ojo = new IntersectionObserver(function (l) { if (ojo) { ojo.disconnect(); ojo = null; } if (corre(v)) decir(v, l[l.length - 1].intersectionRatio); });
      ojo.observe(v);
    } else decir(null, 0);
    reloj = setTimeout(mirar, dijo || v ? 1000 : 2000);
  }
  function pronto() { clearTimeout(reloj); reloj = setTimeout(mirar, 60); }
  function abrir(ev) { ev.composedPath().forEach(function (n) { if (n instanceof ShadowRoot && raices.indexOf(n) < 0 && raices.length < 40) { raices.push(n); escuchar(n); } }); }
  addEventListener('pointerdown', function (ev) { if (ev.isTrusted) { abrir(ev); bajo = [ev.clientX, ev.clientY]; } }, { capture: true, passive: true });
  addEventListener('pointerup', function (ev) {
    if (!ev.isTrusted || !bajo || Math.abs(ev.clientX - bajo[0]) + Math.abs(ev.clientY - bajo[1]) > 12) return;
    var l = videos().filter(function (v) { var r = v.getBoundingClientRect(); return ev.clientX >= r.left && ev.clientX <= r.right && ev.clientY >= r.top && ev.clientY <= r.bottom; });
    if (l.length) { tocado = l.sort(function (a, b) { return area(b) - area(a); })[0]; pronto(); }
  }, { capture: true, passive: true });
  addEventListener('focusin', pronto, true); addEventListener('focusout', pronto, true);
  escuchar(document); pronto();
})();
"""#
}
