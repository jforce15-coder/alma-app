import Foundation

/// Modo enfoque (Juan, 13-dic-2026): «me metí a ver cuál de los 4 fantásticos estaba trabado y se había quedado en la
/// pantalla del login, pero no me daban ningún hint […] si el usuario tiene que hacer login, hacer clic en el login y dejar
/// listo solo para que ponga su usuario y contraseña. Igual con los pagos».
/// · Qué le toca a Juan, en una frase con verbo (`frase`): entrar, el código, la tarjeta, el captcha, el pago o dar acceso.
/// · La pestaña lo detecta sola y, a la vista de Juan, esconde lo que estorba (avisos, banners, cookies, chats, velos),
///   deja solo el formulario y pone el cursor en el primer campo vacío. NUNCA escribe un valor, envía ni paga.
/// · UNA sola pieza (pirámide, escalón 1): el JavaScript de `script` es el mismo en la pestaña de agente de la app
///   (PestanaAgente) y en el userscript de Safari (repo navegador: safari/armar-los4.js lo copia tal cual a su bloque
///   marcado y su revisión falla si alguien lo cambia allá). Pruebas/Enfoque comprueba en JavaScriptCore que las frases del
///   JS son las de aquí y que el JS no tiene con qué escribir, enviar ni pagar.
enum EnfoqueReglas {

    /// Lo que le toca a Juan (las mismas palabras que el Hub: apps-script/sesiones.js, SES_MOTIVOS_).
    enum Motivo: String, CaseIterable {
        case clave, codigo, tarjeta, captcha, pago, acceso
    }

    /// El comienzo de cada frase; la frase entera es «<comienzo> <sitio>» («Inicia sesión en airbnb.com»).
    static let frases: [Motivo: String] = [
        .clave: "Inicia sesión en", .codigo: "Escribe el código de", .tarjeta: "Escribe la tarjeta en",
        .captcha: "Demuestra que eres humano en", .pago: "Aprueba el pago en", .acceso: "Da el permiso en",
    ]

    /// «Inicia sesión en airbnb.com»; sin sitio, «la página».
    static func frase(_ m: Motivo, sitio: String) -> String {
        (frases[m] ?? "Inicia sesión en") + " " + (sitio.isEmpty ? "la página" : sitio)
    }

    /// Lo de la píldora: «Te toca: inicia sesión en airbnb.com».
    static func teToca(_ m: Motivo, sitio: String) -> String {
        let f = frase(m, sitio: sitio)
        return "Te toca: " + f.prefix(1).lowercased() + f.dropFirst()
    }

    /// Lo que avisa la pestaña (`vigilar`, mensaje almaEnfoque): el motivo y el paso («entrar»: la página de acceso todavía
    /// sin contraseña a la vista).
    struct Visto: Equatable {
        var motivo = ""
        var paso = ""
        /// La página de entrar cuenta como pantalla privada (como una contraseña): de ahí no sale nada y le toca a Juan.
        var entrar: Bool { motivo == "clave" && paso == "entrar" }
        /// Lo que no es pantalla privada pero igual es de Juan (el pago, dar acceso): solo para el aviso y el enfoque.
        var deJuan: String? { motivo == "pago" || motivo == "acceso" ? motivo : nil }
    }

    /// Cómo se ve el enfoque (decisión visual de Juan, banco A · B · C). De fábrica, «atenuar»: lo demás queda oscuro.
    static let estiloFabrica = "atenuar"

    /// ¿Se prepara la pantalla? Solo con la pestaña a la vista de Juan (a pantalla completa o abierta desde «Te toca a ti»)
    /// y algo que le toca; si no, se suelta (la página vuelve a ser la de siempre).
    static func enfocar(aLaVista: Bool, privada: Bool, visto: Visto) -> Bool {
        aLaVista && (privada || visto.entrar || visto.deJuan != nil)
    }

    /// Lo que corre la app en la pestaña (mundo .defaultClient).
    static var preparar: String { "window.__almaEnfoque && window.__almaEnfoque.preparar({ estilo: '" + estiloFabrica + "' }); 0" }
    static let soltar = "window.__almaEnfoque && window.__almaEnfoque.soltar(); 0"

    /// El JavaScript único (también en el userscript de Safari, armado por safari/armar-los4.js; no lo copies a mano).
    static let script = #"""
(function(){
  /* Modo enfoque (Juan, 13-dic-2026): cuando le toca a Juan (entrar, código, tarjeta, captcha, pago o dar acceso), la pestaña
     dice qué necesita en una frase con verbo, esconde lo que estorba (avisos, banners, cookies, chats, velos) y deja a la
     vista solo lo que importa, con el primer campo listo. Nunca escribe un valor, nunca envía ni paga: eso es de Juan.
     Esta es la ÚNICA copia (alma-app Alma/EnfoqueReglas.swift); el userscript de Safari la lleva armada por
     safari/armar-los4.js del repo navegador. Sin DOM en lo de arriba: se carga también en JavaScriptCore (la prueba). */
  if (typeof window === 'undefined' || window.__almaEnfoque) return;
  var FRASES = { clave: 'Inicia sesión en', codigo: 'Escribe el código de', tarjeta: 'Escribe la tarjeta en',
    captcha: 'Demuestra que eres humano en', pago: 'Aprueba el pago en', acceso: 'Da el permiso en' };
  var ESTILOS = ['atenuar', 'esconder'];
  var ENTRAR_URL = /(^|[\/._-])(log-?in|sign-?in|signin|iniciar-?sesion|inicia-?sesion|acceder|ingresar|authenticate|session\/new|ap\/signin|account\/login|cuenta\/entrar)([\/._?#-]|$)/i;
  var ENTRAR_TXT = /(\blog ?in\b|\bsign ?in\b|iniciar sesi[oó]n|inicia sesi[oó]n|ingresa a tu cuenta|entra a tu cuenta|accede a tu cuenta|welcome back|bienvenid[oa] de nuevo|continue with (email|google|apple|facebook|phone)|continuar con (correo|google|apple|facebook|tel[eé]fono))/i;
  var PIDE_ENTRAR = /(log ?in to continue|sign ?in to continue|please (log|sign) ?in|inicia sesi[oó]n para (continuar|seguir)|necesitas iniciar sesi[oó]n|debes iniciar sesi[oó]n|tu sesi[oó]n (venci[oó]|expir[oó]|caduc[oó]))/i;
  var BOTON_ENTRAR = /^(log ?in|sign ?in|iniciar sesi[oó]n|inicia sesi[oó]n|entrar|acceder|ingresar|continue with email|continuar con (el )?correo( electr[oó]nico)?|use email|usar (el )?correo)$/i;
  var USUARIO = /(e-?mail|correo|user|usuario|login|phone|tel[eé]fono|m[oó]vil|celular|account|cuenta|identifier)/i;
  var PAGO_URL = /(checkout|\/pay(ment)?([\/?#]|$)|\/pago([\/?#]|$)|\/book\/stays|place-?order|\/cart\/pay|finalizar-?compra)/i;
  var PAGO_TXT = /^(confirm and pay|confirmar y pagar|pay now|pagar( ahora)?|place (your )?order|realizar (el )?pedido|complete (purchase|booking)|finalizar compra|reservar y pagar)$/i;
  var ACCESO_TXT = /(wants to access your|quiere acceder a tu|is requesting (access|permission)|solicita (acceso|permiso) a|authorize .{1,40} to (access|use)|autoriza(r)? a .{1,40} (a|para) )/i;
  var ESTORBO = /(intercom|drift|zendesk|zEWidget|hubspot|hs-?chat|crisp|tawk|livechat|freshchat|fc_frame|olark|tidio|gorgias|onetrust|cookie|consent|didomi|usercentrics|cookiebot|truste|osano|qc-cmp|cmp-?banner|gdpr|newsletter|smartbanner|app-?banner|push-?prompt|onesignal)/i;
  var tocadoEn = '', guardado = [], host = null, caja = null, objetivo = null, reloj = 0, estilo = 'atenuar', reintentos = 0;

  function sitioDe(h) { return String(h || '').replace(/^www\./, ''); }
  function frase(motivo, sitio) { return (FRASES[motivo] || FRASES.clave) + ' ' + (sitio || 'la página'); }
  function teToca(motivo, sitio) { var f = frase(motivo, sitio); return 'Te toca: ' + f.charAt(0).toLowerCase() + f.slice(1); }

  function vis(e) {
    if (!e || !e.getBoundingClientRect) return false;
    var r = e.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return false;
    var s = getComputedStyle(e); return !(s.visibility === 'hidden' || s.display === 'none' || +s.opacity < 0.05);   // dibujado, aunque esté más abajo
  }
  function nuestro(e) { return !!(e && e.closest && e.closest('#__alma_enfoque,#__alma_senal,[data-alma-pildora]')); }
  function texto(e) { return String((e && (e.innerText || e.textContent)) || '').replace(/\s+/g, ' ').trim(); }
  function nombre(e) { return texto(e) || String(e.getAttribute('aria-label') || e.value || e.title || '').trim(); }
  function pista(e) { var l = ''; try { if (e.labels && e.labels[0]) l = e.labels[0].textContent; } catch (x) {} return [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.getAttribute('autocomplete'), l].join(' '); }
  function campos(raiz) {
    var l = (raiz || document).querySelectorAll('input,textarea,select'), o = [];
    for (var i = 0; i < l.length; i++) {
      var e = l[i], t = (e.type || '').toLowerCase();
      if (/^(hidden|submit|button|reset|image|checkbox|radio|file|search)$/.test(t) || e.disabled || e.readOnly || !vis(e) || nuestro(e)) continue;
      o.push(e);
    }
    return o;
  }
  function esUsuario(e) {
    var t = (e.type || '').toLowerCase(), ac = (e.getAttribute('autocomplete') || '').toLowerCase();
    return t === 'email' || t === 'tel' || /username|email|tel/.test(ac) || ((t === 'text' || !t) && USUARIO.test(pista(e)));
  }
  function esClave(e) { return (e.type || '').toLowerCase() === 'password' || /current-password|new-password/.test(e.getAttribute('autocomplete') || ''); }
  function botones(raiz) {
    var l = (raiz || document).querySelectorAll('button,a[href],[role=button],input[type=submit],input[type=button]'), o = [];
    for (var i = 0; i < l.length && i < 800; i++) if (vis(l[i]) && !nuestro(l[i])) o.push(l[i]);
    return o;
  }
  function contenedor(e) {   // el formulario o el diálogo que lo tiene; si no, el antepasado que ya no es toda la página
    if (!e) return null;
    var c = e.closest('form,[role=dialog],[aria-modal=true],dialog');
    if (c && vis(c)) return c;
    var p = e, a = innerWidth * innerHeight;
    while (p.parentElement && p.parentElement !== document.body) {
      var r = p.parentElement.getBoundingClientRect();
      if (r.width * r.height > a * 0.7) break;
      p = p.parentElement;
    }
    return p;
  }
  function dialogoDeEntrar() {   // un diálogo o formulario corto que dice «inicia sesión» y tiene un campo de usuario
    var l = document.querySelectorAll('form,[role=dialog],[aria-modal=true],dialog');
    for (var i = 0; i < l.length; i++) {
      var d = l[i]; if (!vis(d) || nuestro(d)) continue;
      var t = texto(d); if (t.length > 1500 || !ENTRAR_TXT.test(t)) continue;
      var u = campos(d).filter(esUsuario); if (u.length) return d;
    }
    return null;
  }
  function botonEntrar() {
    var l = botones();
    for (var i = 0; i < l.length; i++) {
      var b = l[i], n = nombre(b);
      if (n.length > 40 || !BOTON_ENTRAR.test(n)) continue;
      var f = b.form || b.closest('form');
      if (f && campos(f).length) continue;   // el botón final de un formulario con campos: nunca (eso lo envía Juan)
      return b;
    }
    return null;
  }
  function botonPago() {
    var l = botones();
    for (var i = 0; i < l.length; i++) { var n = nombre(l[i]); if (n.length <= 40 && PAGO_TXT.test(n)) return l[i]; }
    return null;
  }

  /* ¿Le toca a Juan? { motivo, paso, sitio, frase, te_toca } o { motivo: '' }. Mira la pausa de privacidad
     (window.__almaPrivada, el mismo mundo) y además la página de entrar, el pago y el dar acceso. Nunca lee un valor. */
  function detectar() {
    var sitio = sitioDe(location.hostname), m = '', paso = '';
    var p = null; try { p = window.__almaPrivada ? window.__almaPrivada() : null; } catch (x) {}
    if (p && p.motivo) m = p.motivo;
    if (m === 'tarjeta' && PAGO_URL.test(location.pathname)) { m = 'pago'; paso = 'tarjeta'; }
    var body = document.body ? texto(document.body).slice(0, 4000) : '';
    if (!m) {
      var c = campos(), u = c.filter(esUsuario).length, porUrl = ENTRAR_URL.test(location.pathname + location.search);
      if (c.some(esClave)) m = 'clave';
      else if (dialogoDeEntrar() || (porUrl && (u || botonEntrar())) || (PIDE_ENTRAR.test(body) && (u || botonEntrar()))) { m = 'clave'; paso = 'entrar'; }
    }
    if (!m && (PAGO_URL.test(location.pathname) || (botonPago() && /(total|precio|price|pago|payment)/i.test(body)))) m = 'pago';
    if (!m && ACCESO_TXT.test(document.title + ' ' + body)) m = 'acceso';
    if (!m) return { motivo: '' };
    return { motivo: m, paso: paso, sitio: sitio, frase: frase(m, sitio), te_toca: teToca(m, sitio) };
  }

  function buscarObjetivo(d) {
    var c = campos(), e = null;
    if (d.motivo === 'clave') e = c.filter(esClave)[0] || c.filter(esUsuario)[0] || dialogoDeEntrar();
    else if (d.motivo === 'codigo') e = c.filter(function (x) { return /one-time-code/.test(x.getAttribute('autocomplete') || '') || x.maxLength === 1 || /c[oó]digo|code|otp/i.test(pista(x)); })[0] || c[0];
    else if (d.motivo === 'tarjeta' || d.motivo === 'pago') {
      e = c.filter(function (x) { return /cc-|card|tarjeta|cvv|cvc/i.test(pista(x)); })[0];
      if (!e) { var f = document.querySelectorAll('iframe'); for (var i = 0; i < f.length && !e; i++) if (vis(f[i]) && /stripe|braintree|adyen|checkout|paypal|card|pago|payment/i.test((f[i].src || '') + ' ' + (f[i].title || ''))) e = f[i]; }
      if (!e) e = botonPago();
    } else if (d.motivo === 'captcha') {
      var k = document.querySelectorAll('iframe,.g-recaptcha,.h-captcha,.cf-turnstile,#px-captcha,#challenge-stage,[data-sitekey]');
      for (var j = 0; j < k.length && !e; j++) if (vis(k[j])) e = k[j];
    } else if (d.motivo === 'acceso') {
      var b = botones(); for (var n = 0; n < b.length && !e; n++) if (/^(allow|permitir|authorize|autorizar|continue|continuar)$/i.test(nombre(b[n]))) e = b[n];
    }
    return contenedor(e);
  }

  function guardar(e, prop, valor) {
    guardado.push([e, prop, e.style.getPropertyValue(prop), e.style.getPropertyPriority(prop)]);
    e.style.setProperty(prop, valor, 'important');
  }
  function esconderEstorbos(o) {   // lo fijo que no es el objetivo (banners, cabeceras, chats, velos) y los avisos conocidos
    var l = document.body ? document.body.querySelectorAll('*') : [], n = 0;
    for (var i = 0; i < l.length && i < 6000; i++) {
      var e = l[i];
      if (nuestro(e) || (o && (o === e || o.contains(e) || e.contains(o)))) continue;
      var marca = (e.id || '') + ' ' + (typeof e.className === 'string' ? e.className : '') + ' ' + (e.tagName === 'IFRAME' ? (e.src || '') + ' ' + (e.title || '') : '');
      var pos = '';
      if (ESTORBO.test(marca)) pos = 'x';
      else { var cs = getComputedStyle(e); if (cs.position === 'fixed' || cs.position === 'sticky') pos = cs.position; }
      if (!pos || !vis(e)) continue;
      guardar(e, 'display', 'none'); n++;
    }
    return n;
  }
  function velo() {   // el recorte alrededor del objetivo: lo demás queda atenuado, nada se tapa ni se bloquea
    if (!host) {
      host = document.createElement('div'); host.id = '__alma_enfoque';
      host.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:2147483646';
      var sh = host.attachShadow ? host.attachShadow({ mode: 'closed' }) : host;
      caja = document.createElement('div');
      caja.style.cssText = 'position:fixed;border-radius:18px;pointer-events:none;transition:all .25s ease;outline:2px solid #E9826A;outline-offset:4px';
      sh.appendChild(caja);
      document.documentElement.appendChild(host);
      addEventListener('scroll', medir, true); addEventListener('resize', medir);
      reloj = setInterval(medir, 700);
    }
    caja.style.boxShadow = '0 0 0 200vmax ' + (estilo === 'esconder' ? 'rgba(246,244,241,1)' : 'rgba(20,20,20,.55)');   // esconder: lo demás no se ve
    medir();
  }
  function medir() {
    if (!caja || !objetivo) return;
    if (!objetivo.isConnected) { soltar(); return; }
    var r = objetivo.getBoundingClientRect(), m = 10;
    caja.style.left = (r.left - m) + 'px'; caja.style.top = (r.top - m) + 'px';
    caja.style.width = (r.width + 2 * m) + 'px'; caja.style.height = (r.height + 2 * m) + 'px';
  }
  function listo(o) {   // el primer campo vacío, con el cursor: nunca un valor
    var c = campos(o), f = null;
    for (var i = 0; i < c.length && !f; i++) if (!c[i].value) f = c[i];
    if (!f) return '';
    try { f.focus({ preventScroll: true }); } catch (x) { try { f.focus(); } catch (y) {} }
    return String(f.getAttribute('aria-label') || f.placeholder || f.name || f.type || 'campo').slice(0, 60);
  }

  /* Prepara la pantalla para Juan. opciones: { estilo: 'atenuar' | 'esconder' }. Si es la página de entrar y todavía no
     hay formulario, toca UNA vez el botón «Iniciar sesión» (nunca el final de un formulario) y vuelve a mirar. */
  function preparar(op) {
    op = op || {};
    if (ESTILOS.indexOf(op.estilo) >= 0) estilo = op.estilo;
    var d = detectar();
    if (!d.motivo) { soltar(); return { ok: false, motivo: '' }; }
    if (d.motivo === 'clave' && !campos().filter(function (x) { return esUsuario(x) || esClave(x); }).length) {
      var b = botonEntrar();
      if (b && tocadoEn !== location.href) {
        tocadoEn = location.href; reintentos = 0;
        try { b.click(); } catch (x) {}
        setTimeout(function rep() { if (++reintentos <= 4 && !preparar(op).listo) setTimeout(rep, 900); }, 900);
        d.toco = nombre(b).slice(0, 40); return d;
      }
    }
    soltar(true);
    objetivo = buscarObjetivo(d);
    d.escondidos = esconderEstorbos(objetivo);
    if (objetivo) {
      try { objetivo.scrollIntoView({ block: 'center' }); } catch (x) {}
      velo();
      if (d.motivo !== 'pago' && d.motivo !== 'acceso') d.campo = listo(objetivo);
    }
    d.listo = !!objetivo;
    return d;
  }
  function soltar(seguir) {
    for (var i = guardado.length - 1; i >= 0; i--) { var g = guardado[i]; g[0].style.removeProperty(g[1]); if (g[2]) g[0].style.setProperty(g[1], g[2], g[3]); }
    guardado = [];
    if (!seguir) {
      objetivo = null;
      if (host) { host.remove(); host = null; caja = null; clearInterval(reloj); removeEventListener('scroll', medir, true); removeEventListener('resize', medir); }
    }
    return { ok: true };
  }

  /* Avisa cuando cambia lo que le toca a Juan: a la función que le pasen (el userscript) o a la app (almaEnfoque). */
  function vigilar(fn) {
    if (window.__almaEnfoqueVigila) return; window.__almaEnfoqueVigila = true;
    var antes = null, espera = 0;
    function avisar() {
      espera = 0;
      var d = detectar(), firma = d.motivo + '|' + (d.paso || '') + '|' + location.href;
      if (firma === antes) return; antes = firma;
      if (fn) { try { fn(d); } catch (x) {} return; }
      try { webkit.messageHandlers.almaEnfoque.postMessage({ motivo: d.motivo, paso: d.paso || '', sitio: d.sitio || '' }); } catch (x) {}
    }
    function luego() { if (!espera) espera = setTimeout(avisar, 600); }
    try { new MutationObserver(luego).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['type', 'style', 'class', 'hidden', 'open'] }); } catch (x) {}
    setInterval(avisar, 2500);
    avisar();
  }

  window.__almaEnfoque = { frase: frase, teToca: teToca, detectar: detectar, preparar: preparar, soltar: soltar, vigilar: vigilar, frases: FRASES, estilos: ESTILOS };
})();
"""#
}
