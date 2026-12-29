import Foundation

/// Ocultar algo de una página en el Navegador de Alma, y que siga oculto la próxima vez (Juan, 23-dic-2026, con el navegador
/// Search; specs/2026-12-23-navegador-search). Reglas puras, sin iOS ni WebKit: se prueban solas (Pruebas/Ocultar) y el JS, en
/// un navegador de verdad (Pruebas/Ocultar/pagina.mjs). Ocultos.swift las guarda y Navegador.swift las pone.
///  · Se guarda por sitio y solo en el aparato: cómo encontrar la cosa, qué tipo de cosa es con su número («Aviso 2») y su
///    huella (palabras revueltas con una sal de este aparato). Nada del texto de la página. Nunca va al Hub ni a un modelo.
///  · Todo se reconoce por su sitio en la página Y por su huella: si ahí ahora hay otra cosa, no se oculta nada. Y si al
///    ocultar no quedaría nada a la vista, tampoco. Mejor ver de más que perder algo.
///  · Las páginas de Spacio AM no se tocan nunca. Con la pausa de privacidad, todo lo oculto vuelve a verse, y algo que
///    contenga una contraseña, un código, una tarjeta o un captcha no se puede ocultar (lo dice el mismo detector de la pausa).
enum OcultarReglas {

    struct Cosa: Codable, Equatable, Identifiable {
        var selector: String
        var tipo: Tipo
        var numero = 0
        /// Solo se oculta si lo que hay ahí se le parece.
        var huella: [String]
        var id: String { selector }
        var nombre: String { "\(tipo.nombre) \(numero)" }
    }
    /// Lo único que se dice de una cosa: qué es, nunca qué dice.
    enum Tipo: String, Codable, CaseIterable {
        case aviso, menu, encabezado, pie, lado, formulario, ventana, video, imagen, marco, boton, recuadro
        var nombre: String {
            switch self {
            case .aviso: return "Aviso"
            case .menu: return "Menú"
            case .encabezado: return "Encabezado"
            case .pie: return "Pie de página"
            case .lado: return "Columna"
            case .formulario: return "Formulario"
            case .ventana: return "Ventana"
            case .video: return "Video"
            case .imagen: return "Imagen"
            case .marco: return "Recuadro de otro sitio"
            case .boton: return "Botón"
            case .recuadro: return "Recuadro"
            }
        }
    }
    struct Sitio: Codable, Equatable { var sitio: String; var cosas: [Cosa] }

    static let porSitio = 40
    static let sitiosTope = 120

    /// El sitio de una página donde se puede ocultar, sin «www.»; nil si ahí no se toca nada.
    static func sitio(_ url: String) -> String? {
        guard let u = URL(string: url), let s = u.scheme?.lowercased(), s == "http" || s == "https",
              let h = u.host?.lowercased(), !h.isEmpty, !NavegadorReglas.esDeSpacio(h) else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    /// Lo que manda la página, revisado antes de guardarlo. nil si no sirve.
    static func leer(_ d: [String: Any]) -> Cosa? {
        guard let s = (d["selector"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty, s.count <= 600,
              !s.contains(where: { "{};,<\n\r".contains($0) }), !s.contains("/*"), !["html", "body", "*", ":root"].contains(s.lowercased()) else { return nil }
        let h = (d["huella"] as? [String] ?? []).filter { !$0.isEmpty && $0.count <= 12 && $0.allSatisfy { $0.isLetter || $0.isNumber } }
        guard !h.isEmpty else { return nil }
        return Cosa(selector: s, tipo: Tipo(rawValue: d["tipo"] as? String ?? "") ?? .recuadro, huella: Array(h.prefix(24)))
    }

    static func cosas(_ l: [Sitio], _ sitio: String?) -> [Cosa] { l.first { $0.sitio == sitio }?.cosas ?? [] }

    /// Agrega una (sin repetir) y deja el sitio como el más reciente; pasado el tope, salen las más viejas.
    static func ocultar(_ c: Cosa, en sitio: String, _ l: [Sitio]) -> [Sitio] {
        let antes = cosas(l, sitio)
        var cs = antes.filter { $0.selector != c.selector }, nueva = c
        nueva.numero = antes.first { $0.selector == c.selector && $0.tipo == c.tipo }?.numero ?? (cs.filter { $0.tipo == c.tipo }.map(\.numero).max() ?? 0) + 1
        cs.append(nueva)
        return Array((l.filter { $0.sitio != sitio } + [Sitio(sitio: sitio, cosas: Array(cs.suffix(porSitio)))]).suffix(sitiosTope))
    }
    /// Vuelve a mostrar una.
    static func mostrar(_ selector: String, en sitio: String, _ l: [Sitio]) -> [Sitio] {
        l.compactMap { s in
            guard s.sitio == sitio else { return s }
            let cs = s.cosas.filter { $0.selector != selector }
            return cs.isEmpty ? nil : Sitio(sitio: sitio, cosas: cs)
        }
    }
    static func mostrarTodo(en sitio: String, _ l: [Sitio]) -> [Sitio] { l.filter { $0.sitio != sitio } }
    /// La última que se ocultó ahí (la que quita «Deshacer»).
    static func ultima(_ l: [Sitio], _ sitio: String) -> String? { cosas(l, sitio).last?.selector }

    /// Lo que contesta la página al pedirle que deje señalar.
    static func porqueNo(_ r: String?) -> String? {
        switch r {
        case "ok": return nil
        case "privado": return "Hay algo privado en esta página (una contraseña, un código, una tarjeta o una verificación), así que todo se queda a la vista."
        default: return "Aquí no se puede ocultar nada ahora. Espera a que la página termine de cargar y prueba otra vez."
        }
    }

    // MARK: - Lo que corre en la página

    // Corre en el mundo de la app (WKContentWorld.defaultClient): la página no puede leer sus variables ni llamarlo. Sí puede
    // notar que algo dejó de verse o que hay un velo encima, como con cualquier bloqueador.

    /// Las cosas en JSON, sin nada que pueda cerrar el script.
    static func json(_ cs: [Cosa]) -> String {
        let l = cs.map { ["s": $0.selector, "h": $0.huella] as [String: Any] }
        guard let d = try? JSONSerialization.data(withJSONObject: l, options: [.sortedKeys]), let s = String(data: d, encoding: .utf8) else { return "[]" }
        return s.replacingOccurrences(of: "\u{2028}", with: "").replacingOccurrences(of: "\u{2029}", with: "")
    }

    /// El script de cada pestaña de navegar: la pieza y lo oculto de cada sitio. Corre antes de que la página pinte, así lo
    /// oculto no aparece y desaparece.
    static func script(_ l: [Sitio], sal: String) -> String {
        let todos = l.map { "\"" + $0.sitio.filter { $0.isLetter || $0.isNumber || ".-:[]".contains($0) } + "\":" + json($0.cosas) }.joined(separator: ",")
        return js + "\n;window.__almaOcultos && __almaOcultos.alEmpezar({" + todos + "},\"" + sal.filter { $0.isLetter || $0.isNumber } + "\");"
    }
    static func jsPoner(_ cs: [Cosa], aviso: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [aviso])).flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return "window.__almaOcultos && __almaOcultos.poner(" + json(cs) + "," + d + "[0])"
    }
    static let jsElegir = "window.__almaOcultos ? __almaOcultos.elegir() : ''"
    static let jsTerminar = "window.__almaOcultos && __almaOcultos.terminar()"

    static let js = #"""
(function(){
  if (window.__almaOcultos) return;
  var SENS = 'input[type="password"],input[autocomplete*="password"],input[autocomplete*="one-time-code"],input[autocomplete*="cc-"],iframe[src*="captcha"],iframe[src*="challenges.cloudflare.com"],iframe[src*="stripe"],iframe[src*="arkoselabs"],.g-recaptcha,.h-captcha,.cf-turnstile,[data-sitekey]';
  var RAIZ = '#root,#app,#__next,#__nuxt', QUEDA = 40;
  /* Lo privado lo dice el detector de la pausa (Navegador.jsPrivada), con su misma lista. Sin él, todo se trata como privado. */
  function priv(e) { try { return !window.__almaPrivadaEn || __almaPrivadaEn(e); } catch (x) { return true; } }
  var sitio = location.hostname.toLowerCase().replace(/^www\./, '');
  var cosas = [], sal = '', hoja = null, firma = null, pausa = false, aLaVista = false, ojo = null, reloj = 0, cada = 0, vacia = 0;

  /* ── La huella: hasta 24 palabras revueltas con la sal del aparato (nunca el texto) ── */
  function revuelta(p) { p = sal + p + sal; var h = 2166136261; for (var i = 0; i < p.length; i++) { h ^= p.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0).toString(36); }
  function huella(e) {
    var v = {}, l = [], ps = (e.textContent || '').slice(0, 2000).toLowerCase().split(/[^a-záéíóúüñç]+/);
    for (var i = 0; i < ps.length && l.length < 24; i++) if (ps[i].length > 2) { var r = revuelta(ps[i]); if (!v[r]) { v[r] = 1; l.push(r); } }
    if (!l.length) { var m = /^(IMG|IFRAME|VIDEO)$/.test(e.tagName) ? e : e.querySelector('img,iframe,video'); l.push(revuelta(e.tagName + (m ? (m.getAttribute('src') || '').split('?')[0] : ''))); }
    return l;
  }
  function seParece(e, h) {
    var a = huella(e), n = 0; a.forEach(function (x) { if (h.indexOf(x) >= 0) n++; });
    return n / (a.length + h.length - n) >= 0.6;
  }

  /* ── Lo que quedaría a la vista sin esas cosas: letras, una imagen, un video o un dibujo ── */
  function seVe(e, min) {
    var r = e.getBoundingClientRect(); if (r.width < min || r.height < min || r.right <= 0 || r.bottom + scrollY <= 0) return false;
    var s = getComputedStyle(e); return s.visibility !== 'hidden' && +s.opacity >= 0.05;
  }
  function queda(sin) {
    if (!document.body) return true;
    var letras = 0, n, w = document.createTreeWalker(document.body, 5, { acceptNode: function (n) {
      return n.nodeType === 1 && (sin.indexOf(n) >= 0 || (ui && n === ui.casa) || /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE)$/.test(n.tagName)) ? 2 : 1; } });
    if (sin.indexOf(document.body) >= 0) return false;
    while ((n = w.nextNode())) {
      if (n.nodeType === 3) { var t = n.data.trim(); if (t && seVe(n.parentElement, 3)) letras += t.length; }
      else if (/^(IMG|VIDEO|CANVAS|SVG|PICTURE)$/i.test(n.tagName) && seVe(n, 60)) return true;
      if (letras >= QUEDA) return true;
    }
    return false;
  }

  /* ── Pintar: una hoja de estilo propia; cada cosa, su regla. Se mira todo cada vez: que sea la misma, que no tenga nada
     privado y que sin ella quede algo a la vista. ── */
  /* El camino lleva a una sola cosa si su punto de partida es uno solo (los demás pasos van contados). */
  function sola(s) { var de = s.split(' > ')[0]; return de === 'body' || document.querySelectorAll(de).length === 1; }
  function activas() {
    if (pausa) return [];
    var es = [], l = cosas.filter(function (c) {
      try {
        var e = document.querySelector(c.s);
        if (!e || !c.h.length || !seParece(e, c.h) || !sola(c.s) || priv(e)) return false;
        es.push(e); return true;
      } catch (x) { return false; }
    });
    /* Sin nada más a la vista por 1,5 s seguidos, se enseña. Antes no: el contenido puede venir en camino. */
    if (!l.length || document.readyState !== 'complete' || queda(es)) vacia = 0;
    else if (!vacia) { vacia = performance.now(); setTimeout(pintar, 1550); }
    else if (performance.now() - vacia >= 1500) return [];
    return l.map(function (c) { return c.s; });
  }
  function regla(s) { return ':is(' + s + '):not(html):not(body):not(:has(' + SENS + ')):not(' + SENS + '):not(#a_l):not(#a_l):not(#a_l){display:none!important}'; }
  function hojaBien(n) {
    return !!hoja && hoja.h.cssRules.length === n && (hoja.adoptada ? document.adoptedStyleSheets.indexOf(hoja.h) >= 0 : hoja.de.isConnected && hoja.de.sheet === hoja.h);
  }
  function pintar() {
    /* La pausa dura hasta que lo privado sale de la página (no basta con que salga de la pantalla): así nada parpadea. */
    if (pausa && !aLaVista && !priv(document.documentElement)) pausa = false;
    var l = activas(), f = l.join('\n');
    if (f === firma && (!l.length || hojaBien(l.length))) return;
    if (!hoja && !l.length) { firma = f; return; }
    if (hoja && !hoja.adoptada && !(hoja.de.isConnected && hoja.de.sheet === hoja.h)) hoja = null;
    if (!hoja) {
      try { hoja = { h: new CSSStyleSheet(), adoptada: true }; }
      catch (x) { var t = document.createElement('style'); (document.head || document.documentElement).appendChild(t); hoja = { h: t.sheet, de: t, adoptada: false }; }
    }
    if (hoja.adoptada && document.adoptedStyleSheets.indexOf(hoja.h) < 0) document.adoptedStyleSheets = Array.prototype.slice.call(document.adoptedStyleSheets).concat([hoja.h]);
    while (hoja.h.cssRules.length) hoja.h.deleteRule(0);
    l.forEach(function (s) { try { hoja.h.insertRule(regla(s), hoja.h.cssRules.length); } catch (x) {} });
    firma = f;
  }
  /* Con algo oculto se vigila siempre: cuando la página cambia (al cargar, en el acto; después, como mucho 5 veces por segundo)
     y cada 2 s, porque un sitio puede cambiar sus hojas de estilo sin que se note en la página. */
  function alVerse() { if (!document.hidden) pintar(); }
  function mirar() {
    var hace = cosas.length > 0;
    if (hace && !ojo) {
      ojo = new MutationObserver(function () {
        if (document.readyState !== 'complete') { pintar(); return; }
        if (!reloj) reloj = setTimeout(function () { reloj = 0; pintar(); }, 200);
      });
      ojo.observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['id', 'type', 'name', 'autocomplete', 'maxlength', 'placeholder', 'aria-label', 'src', 'title', 'data-sitekey'] });
      cada = setInterval(alVerse, 2000);   // con la página escondida no gasta: se repasa al volver
      document.addEventListener('visibilitychange', alVerse);
    } else if (!hace && ojo) { ojo.disconnect(); ojo = null; clearInterval(cada); document.removeEventListener('visibilitychange', alVerse); }
    pintar();
  }

  /* ── Cómo encontrarla la próxima vez ── */
  function firme(id) { return /^[a-zA-Z][\w-]{1,59}$/.test(id) && !/\d{3,}/.test(id) && !/^(radix|headlessui|react|ember|mui|yui|ext)-/.test(id); }
  function unica(s, e) { try { var l = document.querySelectorAll(s); return l.length === 1 && l[0] === e; } catch (x) { return false; } }
  function lugar(e) {
    var ps = [], n = e;
    while (n && n !== document.documentElement) {
      if (n === document.body) { ps.unshift('body'); break; }
      if (n !== e && n.id && firme(n.id) && unica('#' + CSS.escape(n.id), n)) { ps.unshift('#' + CSS.escape(n.id)); break; }
      var k = 1, h = n; while ((h = h.previousElementSibling)) if (h.tagName === n.tagName) k++;
      ps.unshift(n.tagName.toLowerCase() + ':nth-of-type(' + k + ')');
      n = n.parentElement;
    }
    return ps.join(' > ');
  }
  function comoEs(e) {
    if (e.id && firme(e.id) && unica('#' + CSS.escape(e.id), e)) return { selector: '#' + CSS.escape(e.id), huella: huella(e) };
    var s = lugar(e);
    return unica(s, e) ? { selector: s, huella: huella(e) } : null;
  }
  /* Qué tipo de cosa es: lo único que se dice y se guarda de ella (Tipo). */
  var TIPOS = { NAV: 'menu', HEADER: 'encabezado', FOOTER: 'pie', ASIDE: 'lado', FORM: 'formulario', DIALOG: 'ventana', VIDEO: 'video', IMG: 'imagen', PICTURE: 'imagen', IFRAME: 'marco', BUTTON: 'boton' };
  var DICE = { aviso: 'Aviso', menu: 'Menú', encabezado: 'Encabezado', pie: 'Pie de página', lado: 'Columna', formulario: 'Formulario', ventana: 'Ventana', video: 'Video', imagen: 'Imagen', marco: 'Recuadro de otro sitio', boton: 'Botón', recuadro: 'Recuadro' };
  function tipo(e) { return TIPOS[e.tagName] || (flota(e) ? 'aviso' : 'recuadro'); }
  function noSePuede(e) {
    if (!e || e === document.body || e === document.documentElement || e.contains(document.body) || e.matches(RAIZ)) return 'Eso es toda la página.';
    if (priv(e)) return 'Eso tiene algo privado: se queda a la vista.';
    var ya = []; cosas.forEach(function (c) { try { var x = document.querySelector(c.s); if (x) ya.push(x); } catch (z) {} });
    if (!queda(ya.concat([e]))) return 'Eso es casi toda la página.';
    var todo = (document.body.innerText || '').length;
    if (todo > 600 && (e.innerText || '').length > todo * 0.7 && !flota(e)) return 'Eso es casi toda la página.';
    return '';
  }
  function flota(e) { var p = getComputedStyle(e).position; return p === 'fixed' || p === 'sticky'; }
  /* Lo que la persona quiso tocar: el aviso entero que flota o, si no, la caja más grande del mismo tamaño. */
  function entera(e) {
    for (var n = e; n && n !== document.body && n !== document.documentElement; n = n.parentElement) if (flota(n)) return n;
    var r = e.getBoundingClientRect();
    while (e.parentElement && e.parentElement !== document.body && e.parentElement !== document.documentElement) {
      var p = e.parentElement.getBoundingClientRect();
      if (Math.abs(p.width - r.width) > 8 || Math.abs(p.height - r.height) > 8) break;
      e = e.parentElement;
    }
    return e;
  }

  /* ── Señalar: un velo encima (la página no recibe el toque), el marco y una barra chica ── */
  var ui = null, el = null, hechas = 0;
  function mandar(o) { o.sitio = sitio; try { webkit.messageHandlers.almaOcultar.postMessage(o); } catch (x) {} }
  function boton(t, f) {
    var b = document.createElement('button'); b.type = 'button'; b.textContent = t;
    b.addEventListener('click', function (ev) { ev.stopPropagation(); if (ev.isTrusted) f(); });
    return b;
  }
  function armar() {
    var casa = document.createElement('div'), s = casa.attachShadow({ mode: 'closed' });
    casa.style.cssText = 'all:initial!important;position:fixed!important;inset:0!important;width:100%!important;height:100%!important;max-width:none!important;max-height:none!important;margin:0!important;padding:0!important;border:0!important;background:none!important;overflow:visible!important;z-index:2147483647!important;display:block!important';
    var h = document.createElement('style');
    h.textContent = '#velo{position:fixed;inset:0;touch-action:pan-x pan-y pinch-zoom;-webkit-tap-highlight-color:transparent}'
      + '#marco{position:fixed;pointer-events:none;border:3px solid #E9826A;background:rgba(233,130,106,.16);border-radius:8px;box-sizing:border-box;display:none}'
      + '#barra{position:fixed;left:50%;transform:translateX(-50%);bottom:calc(env(safe-area-inset-bottom) + 118px);width:min(340px,calc(100vw - 24px));box-sizing:border-box;padding:10px 12px;border-radius:22px;background:#FAF8F6;color:#3E3F3F;box-shadow:0 6px 20px rgba(0,0,0,.28);font:500 15px/1.3 -apple-system,system-ui,sans-serif}'
      + '#dice{text-align:center;padding:4px 6px 8px;overflow-wrap:anywhere}#botones{display:flex;gap:8px;justify-content:center}'
      + 'button{font:600 15px/1 -apple-system,system-ui,sans-serif;color:#3E3F3F;background:#fff;border:1px solid rgba(62,63,63,.22);border-radius:22px;min-height:44px;padding:0 13px;margin:0;white-space:nowrap}'
      + 'button.si{background:#3E3F3F;color:#fff;border-color:#3E3F3F}[hidden]{display:none!important}';
    var velo = document.createElement('div'), marco = document.createElement('div'), barra = document.createElement('div'), dice = document.createElement('div'), bs = document.createElement('div');
    velo.id = 'velo'; marco.id = 'marco'; barra.id = 'barra'; dice.id = 'dice'; bs.id = 'botones';
    dice.setAttribute('role', 'status'); barra.setAttribute('role', 'group'); barra.setAttribute('aria-label', 'Ocultar algo de esta página');
    var mas = boton('Más grande', function () { if (el && el.parentElement) tomar(el.parentElement); });
    var si = boton('Ocultar', function () {
      if (!el) return; var no = noSePuede(el), c = no ? null : comoEs(el);
      if (!c) { decir(no || 'No la voy a reconocer la próxima vez. Prueba «Más grande».'); return; }
      mandar({ que: 'ocultar', selector: c.selector, huella: c.huella, tipo: tipo(el) });
    }); si.className = 'si';
    var des = boton('Deshacer', function () { mandar({ que: 'deshacer' }); });
    var listo = boton('Listo', terminar);
    [mas, si, des, listo].forEach(function (b) { bs.appendChild(b); });
    barra.appendChild(dice); barra.appendChild(bs);
    [h, velo, marco, barra].forEach(function (x) { s.appendChild(x); });
    velo.addEventListener('click', function (ev) {
      ev.stopPropagation(); ev.preventDefault(); if (!ev.isTrusted) return;
      var l = document.elementsFromPoint(ev.clientX, ev.clientY).filter(function (x) { return x !== casa; });
      if (l[0]) tomar(entera(l[0]));
    });
    var abierta = null; try { abierta = document.querySelector('dialog:modal'); } catch (x) {}
    (abierta || document.documentElement).appendChild(casa);
    try { casa.setAttribute('popover', 'manual'); casa.showPopover(); } catch (x) {}
    ui = { casa: casa, marco: marco, dice: dice, mas: mas, si: si, des: des };
    addEventListener('scroll', seguir, true); addEventListener('resize', seguir);
  }
  function decir(t) { if (ui) ui.dice.textContent = t; }
  function seguir() {
    if (!ui) return;
    if (!el || !el.isConnected) { ui.marco.style.display = 'none'; return; }
    var r = el.getBoundingClientRect(), m = ui.marco.style;
    m.display = 'block'; m.left = r.left + 'px'; m.top = r.top + 'px'; m.width = r.width + 'px'; m.height = r.height + 'px';
  }
  function ver() { ui.mas.hidden = ui.si.hidden = !el; ui.des.hidden = !!el || !hechas; seguir(); }
  function tomar(e) {
    var no = noSePuede(e);
    if (no) { decir(no); return; }
    el = e; decir(DICE[tipo(e)]); ver();
  }
  function terminar() {
    if (!ui) return;
    removeEventListener('scroll', seguir, true); removeEventListener('resize', seguir);
    ui.casa.remove(); ui = null; el = null; hechas = 0;
  }

  window.__almaOcultos = {
    alEmpezar: function (todos, s) { sal = s; cosas = todos[sitio] || []; mirar(); },
    /* La app ya guardó: se pinta lo que quedó y la barra lo dice. */
    poner: function (l, aviso) {
      var antes = cosas.length; cosas = l; firma = null; mirar();
      if (ui) { hechas = Math.max(0, hechas + (l.length > antes ? 1 : l.length < antes ? -1 : 0)); el = null; decir(aviso || 'Toca lo que quieras ocultar'); ver(); }
    },
    /* 'ok', 'privado' (hay algo privado en la página) o '' (todavía no se puede). */
    elegir: function () {
      if (!document.body || !sal) return '';
      pintar();
      if (pausa || (window.__almaPrivada && __almaPrivada().motivo)) return 'privado';
      terminar(); armar(); decir('Toca lo que quieras ocultar'); ver(); return 'ok';
    },
    terminar: terminar,
    pausa: function (si) { aLaVista = !!si; if (si && !pausa) { pausa = true; terminar(); } pintar(); }
  };
})();
"""#
}
