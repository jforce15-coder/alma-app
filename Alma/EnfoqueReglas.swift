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
        case clave, codigo, tarjeta, captcha, pago, acceso, llave
    }

    /// El comienzo de cada frase; la frase entera es «<comienzo> <sitio>» («Inicia sesión en airbnb.com»).
    static let frases: [Motivo: String] = [
        .clave: "Inicia sesión en", .codigo: "Escribe el código de", .tarjeta: "Escribe la tarjeta en",
        .captcha: "Demuestra que eres humano en", .pago: "Aprueba el pago en", .acceso: "Da el permiso en",
        .llave: "Guarda tu llave nueva de",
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

    // MARK: - Zoom al área (Juan, 13-dic-2026: «cuando necesitamos una acción del usuario, tenemos que hacer zoom en el área
    // donde queremos que el usuario se enfoque […] y luego de eso tenemos que hacer zoom out»)

    /// Qué hace la pestaña con lo que le toca a Juan.
    /// · `preparar`: a su vista (pantalla completa o «Te toca a ti»): zoom al área, lo demás atenuado y el cursor listo.
    /// · `verDeLejos`: en la tarjeta del mosaico (varias pantallas a la vez): la que necesita a Juan hace zoom en su área, sin
    ///   tocar nada ni poner el cursor (el teclado no sale en una tarjeta); las demás siguen como están.
    /// · `soltar`: nada le toca (o terminó): zoom de vuelta a la página completa.
    enum Modo: String { case preparar, verDeLejos, soltar }

    static func modo(aLaVista: Bool, enTarjeta: Bool, privada: Bool, visto: Visto) -> Modo {
        guard privada || visto.entrar || visto.deJuan != nil else { return .soltar }
        return aLaVista ? .preparar : enTarjeta ? .verDeLejos : .soltar
    }

    /// El área que se agranda, según lo que toca: el formulario de entrar (la contraseña, el código, el captcha), la parte del
    /// pago (la tarjeta, el botón de pagar), el permiso (permitir / no) o un botón. Las mismas palabras en el JS y en el Hub.
    static func zona(_ motivo: String) -> String {
        switch motivo {
        case "clave", "codigo", "captcha": return "entrar"
        case "tarjeta", "pago": return "pago"
        case "acceso": return "permiso"
        default: return "boton"
        }
    }

    /// Cuánto zoom (los mismos números que el JS, ZOOM): que el área llene la pantalla con aire alrededor (6 % del lado
    /// corto, al menos 16 px), sin pasar de 2,4 veces ni de letras de 28 px (lo legible), y si no gana al menos 12 %, no se
    /// mueve. Resortes de la casa: entra con «levantar» y vuelve con «soltar» (RocaTokens.Resortes).
    static let aire = 0.06, aireMin = 16.0, escalaMax = 2.4, escalaMin = 1.12, letraMax = 28.0

    struct Encuadre: Equatable { var escala = 1.0, x = 0.0, y = 0.0 }

    /// Lo puro del zoom: el área (en puntos de la pantalla), la pantalla (y lo que ocupa arriba la píldora) y el tamaño de su
    /// letra → el punto P de la pantalla va a escala · P + (x, y): el centro del área al centro de lo libre.
    static func encuadre(x ax: Double, y ay: Double, ancho aw: Double, alto ah: Double,
                         pantallaAncho vw: Double, pantallaAlto vh: Double, arriba a0: Double = 0, letra: Double = 0) -> Encuadre {
        let arriba = max(0, a0), alto = vh - arriba
        guard aw > 0, ah > 0, vw > 0, alto > 0 else { return Encuadre() }
        let redondo = { (v: Double) in (v + 0.5).rounded(.down) }   // como Math.round del JS (los .5 negativos también)
        let margen = max(aireMin, redondo(min(vw, alto) * aire))
        var s = min((vw - 2 * margen) / aw, (alto - 2 * margen) / ah, escalaMax)
        if letra > 0 { s = min(s, letraMax / letra) }
        guard s >= escalaMin else { return Encuadre() }
        s = (s * 100).rounded(.down) / 100
        return Encuadre(escala: s, x: redondo(vw / 2 - s * (ax + aw / 2)), y: redondo(arriba + alto / 2 - s * (ay + ah / 2)))
    }

    /// Lo que corre la app en la pestaña (mundo .defaultClient).
    static var preparar: String { "window.__almaEnfoque && window.__almaEnfoque.preparar({ estilo: '" + estiloFabrica + "' }); 0" }
    static var verDeLejos: String { "window.__almaEnfoque && window.__almaEnfoque.preparar({ estilo: '" + estiloFabrica + "', soloVer: true }); 0" }
    static let soltar = "window.__almaEnfoque && window.__almaEnfoque.soltar(); 0"
    /// Señala en la página lo que se le pide a Juan, por su nombre tal como sale ahí («App ID»): un momento, sin zoom, sin
    /// esconder nada, sin poner el cursor y sin tocarlo. Si no hay uno solo que se llame así, no se señala nada.
    static func senalar(_ nombre: String) -> String {
        let t = (try? JSONSerialization.data(withJSONObject: [nombre])).flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return "window.__almaEnfoque && window.__almaEnfoque.pedir({ texto: " + t + "[0], soloVer: true, soloMarca: true }).ok ? 1 : 0"
    }
    /// Cuánto se queda señalado.
    static let senalaDura = 6.0
    static func js(_ m: Modo) -> String { m == .preparar ? preparar : m == .verDeLejos ? verDeLejos : soltar }

    /// «Toca «Eliminar foto» en airbnb.com»: cuando el agente necesita que Juan presione un botón (pedir en el JS).
    static func fraseBoton(_ nombre: String, sitio: String) -> String {
        "Toca «" + nombre + "» en " + (sitio.isEmpty ? "la página" : sitio)
    }

    /// El JavaScript único (también en el userscript de Safari, armado por safari/armar-los4.js; no lo copies a mano).
    static let script = #"""
(function(){
  /* Modo enfoque (Juan, 13-dic-2026): cuando le toca a Juan (entrar, código, tarjeta, captcha, pago o dar acceso), la pestaña
     dice qué necesita en una frase con verbo, esconde lo que estorba (avisos, banners, cookies, chats, velos) y deja a la
     vista solo lo que importa, con el primer campo listo. Nunca escribe un valor, nunca envía ni paga: eso es de Juan.
     Esta es la ÚNICA copia (alma-app Alma/EnfoqueReglas.swift); el userscript de Safari la lleva armada por
     safari/armar-los4.js del repo navegador. Sin DOM en lo de arriba: se carga también en JavaScriptCore (la prueba).
     Zoom al área (Juan, 13-dic-2026: «hacer zoom en el área donde queremos que el usuario se enfoque […] y luego hacer zoom
     out»): el área de la acción (el formulario de entrar, la parte del pago, el permiso o el botón que pide el agente) crece
     hasta llenar la pantalla con aire alrededor, sin pasar de lo legible (encuadre, puro), y lo demás queda atenuado; al
     terminar Juan (el formulario se fue, la página cambió, el paso desapareció) vuelve a la página completa. Se mueve con
     CSS scale/translate sobre la capa del área (su diálogo fijo o el body), que no pisa el transform de la página, con los
     resortes de la casa (levantar al entrar, soltar al volver; ds/tokens/roca.json) y directo con «reducir movimiento». */
  if (typeof window === 'undefined' || window.__almaEnfoque) return;
  var FRASES = { clave: 'Inicia sesión en', codigo: 'Escribe el código de', tarjeta: 'Escribe la tarjeta en',
    captcha: 'Demuestra que eres humano en', pago: 'Aprueba el pago en', acceso: 'Da el permiso en',
    llave: 'Guarda tu llave nueva de' };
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
  /* Cuánto zoom (los mismos números que EnfoqueReglas en Swift): aire del 6 % del lado corto (al menos 16 px), hasta 2,4
     veces y letras de 28 px como mucho; si no gana un 12 %, no se mueve. Resortes [respuesta, amortiguación] de la roca. */
  var ZOOM = { aire: 0.06, aireMin: 16, escalaMax: 2.4, escalaMin: 1.12, letraMax: 28, levantar: [0.4, 0.85], soltar: [0.55, 0.8] };
  var tocadoEn = '', guardado = [], host = null, caja = null, objetivo = null, reloj = 0, estilo = 'atenuar', reintentos = 0;
  var pedido = null, soltando = false, otraVez = 0;
  var zm = { capa: null, guardado: [], de: null, a: null, p: 1, v: 0, r: ZOOM.levantar, raf: 0, t: 0, fin: null, escala: 1 };

  function sitioDe(h) { return String(h || '').replace(/^www\./, ''); }
  function frase(motivo, sitio) { return (FRASES[motivo] || FRASES.clave) + ' ' + (sitio || 'la página'); }
  function teToca(motivo, sitio) { return teTocaDe(frase(motivo, sitio)); }
  function teTocaDe(f) { return 'Te toca: ' + f.charAt(0).toLowerCase() + f.slice(1); }
  function fraseBoton(nombre, sitio) { return 'Toca «' + nombre + '» en ' + (sitio || 'la página'); }
  function zona(motivo) {   // qué área crece: el formulario de entrar, la parte del pago, el permiso o un botón
    return /^(clave|codigo|captcha)$/.test(motivo) ? 'entrar' : /^(tarjeta|pago)$/.test(motivo) ? 'pago' : motivo === 'acceso' ? 'permiso' : 'boton';
  }
  /* Lo puro del zoom: el área { x, y, ancho, alto } en px de la pantalla, la pantalla { ancho, alto, arriba } (arriba: lo que
     ocupa la píldora) y el tamaño de su letra → { escala, x, y }: el punto P va a escala·P + (x, y); el centro del área queda
     en el centro de lo libre. Sin ganancia (ya llena la pantalla) o con datos raros: escala 1, quieto. */
  function encuadre(a, v, letra) {
    var arriba = Math.max(0, +v.arriba || 0), alto = v.alto - arriba;
    if (!(a.ancho > 0 && a.alto > 0 && v.ancho > 0 && alto > 0)) return { escala: 1, x: 0, y: 0 };
    var aire = Math.max(ZOOM.aireMin, Math.round(Math.min(v.ancho, alto) * ZOOM.aire));
    var s = Math.min((v.ancho - 2 * aire) / a.ancho, (alto - 2 * aire) / a.alto, ZOOM.escalaMax);
    if (letra > 0) s = Math.min(s, ZOOM.letraMax / letra);
    if (!(s >= ZOOM.escalaMin)) return { escala: 1, x: 0, y: 0 };
    s = Math.floor(s * 100) / 100;
    return { escala: s, x: Math.round(v.ancho / 2 - s * (a.x + a.ancho / 2)), y: Math.round(arriba + alto / 2 - s * (a.y + a.alto / 2)) };
  }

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
  function abarca(l) {   // el antepasado común más chico de esos elementos (sin llegar al body)
    var p = l[0];
    while (p && p !== document.body && !l.every(function (x) { return p.contains(x); })) p = p.parentElement;
    return p && p !== document.body ? p : null;
  }
  function grande(e) { var r = e.getBoundingClientRect(); return r.width * r.height > innerWidth * innerHeight * 0.7; }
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
    if (!m && pedidoVivo()) { var fb = fraseBoton(pedido.nombre, sitio); return { motivo: '', boton: pedido.nombre, zona: 'boton', sitio: sitio, frase: fb, te_toca: teTocaDe(fb) }; }
    if (!m) return { motivo: '' };
    return { motivo: m, paso: paso, zona: zona(m), sitio: sitio, frase: frase(m, sitio), te_toca: teToca(m, sitio) };
  }

  /* El botón que el agente necesita que Juan presione (pedir): vale en esa página mientras se vea. */
  function sinAncla(u) { return String(u || '').split('#')[0]; }
  function pedidoVivo() {
    if (pedido && !(pedido.el.isConnected && vis(pedido.el) && pedido.url === sinAncla(location.href))) pedido = null;
    return !!pedido;
  }
  function grupo(e) {   // el botón con lo que lo rodea (su tarjeta, el pie del diálogo): hasta un cuarto de la pantalla
    var p = e, a = innerWidth * innerHeight * 0.25;
    while (p.parentElement && p.parentElement !== document.body) {
      var r = p.parentElement.getBoundingClientRect();
      if (r.width * r.height > a) break;
      p = p.parentElement;
    }
    return p;
  }

  function buscarObjetivo(d) {
    var c = campos(), e = null;
    if (d.motivo === 'clave') e = c.filter(esClave)[0] || c.filter(esUsuario)[0] || dialogoDeEntrar();
    else if (d.motivo === 'codigo') e = c.filter(function (x) { return /one-time-code/.test(x.getAttribute('autocomplete') || '') || x.maxLength === 1 || /c[oó]digo|code|otp/i.test(pista(x)); })[0] || c[0];
    else if (d.motivo === 'tarjeta' || d.motivo === 'pago') {
      /* la parte del pago: lo más chico que abarca los campos de la tarjeta (o sus marcos) y, si cabe, el botón de pagar */
      var base = c.filter(function (x) { return /cc-|card|tarjeta|cvv|cvc/i.test(pista(x)); });
      var f = document.querySelectorAll('iframe'); for (var i = 0; i < f.length; i++) if (vis(f[i]) && /stripe|braintree|adyen|checkout|paypal|card|pago|payment/i.test((f[i].src || '') + ' ' + (f[i].title || ''))) base.push(f[i]);
      var bp = botonPago(), todo = bp ? base.concat([bp]) : base;
      var g = todo.length > 1 ? abarca(todo) : null;
      if (!g || grande(g)) g = base.length > 1 ? abarca(base) : null;
      if (g && !grande(g)) return g;
      e = base[0] || bp;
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
      caja.style.cssText = 'position:fixed;border-radius:18px;pointer-events:none;transition:box-shadow .25s ease,outline-color .25s ease;outline:2px solid #E9826A;outline-offset:4px';
      sh.appendChild(caja);
      document.documentElement.appendChild(host);
      addEventListener('scroll', medir, true); addEventListener('resize', medir); addEventListener('resize', reencuadrar);
      reloj = setInterval(medir, 700);
    }
    caja.style.outlineColor = '#E9826A';
    caja.style.boxShadow = '0 0 0 200vmax ' + (estilo === 'esconder' ? 'rgba(246,244,241,1)' : 'rgba(20,20,20,.55)');   // esconder: lo demás no se ve
    medir();
  }
  function medir() {
    if (!caja || !objetivo) return;
    if (!objetivo.isConnected || !vis(objetivo) || (pedido && objetivo.contains(pedido.el) && !pedidoVivo())) { soltar(); return; }   // terminó: zoom de vuelta
    var r = objetivo.getBoundingClientRect(), m = 10;
    caja.style.left = (r.left - m) + 'px'; caja.style.top = (r.top - m) + 'px';
    caja.style.width = (r.width + 2 * m) + 'px'; caja.style.height = (r.height + 2 * m) + 'px';
  }
  /* ── El zoom: la capa del área (su diálogo fijo o el body) crece con scale/translate (no pisan el transform de la página) ── */
  function capaDe(o) {
    for (var p = o; p && p !== document.body && p !== document.documentElement; p = p.parentElement) if (getComputedStyle(p).position === 'fixed') return p;
    return document.body;
  }
  function arriba() {   // lo que ocupa arriba la píldora «Te toca» (el userscript la sube): el área no se mete debajo
    var l = document.querySelectorAll('[data-alma-pildora]'), b = 0;
    for (var i = 0; i < l.length; i++) { var r = l[i].getBoundingClientRect(); if (r.height && r.top < innerHeight / 3) b = Math.max(b, r.bottom + 8); }
    return b;
  }
  function letra(o) {   // la letra del área (su primer campo o su botón): el tope de lo legible
    var e = campos(o)[0] || (o.matches && o.matches('button,a,[role=button],input') ? o : o.querySelector('button,[role=button],input[type=submit]')) || o;
    var f = parseFloat(getComputedStyle(e).fontSize); return f > 0 ? f : 0;
  }
  function ponerZoom(c, z) {
    if (z.s === 1 && !z.tx && !z.ty) { c.style.removeProperty('scale'); c.style.removeProperty('translate'); return; }
    c.style.setProperty('translate', z.tx.toFixed(1) + 'px ' + z.ty.toFixed(1) + 'px', 'important');
    c.style.setProperty('scale', z.s.toFixed(4), 'important');
  }
  function actual() {
    if (!zm.de) return { s: 1, tx: 0, ty: 0 };
    var p = zm.p; return { s: zm.de.s + (zm.a.s - zm.de.s) * p, tx: zm.de.tx + (zm.a.tx - zm.de.tx) * p, ty: zm.de.ty + (zm.a.ty - zm.de.ty) * p };
  }
  function tomarCapa(c) {
    zm.capa = c; zm.guardado = ['scale', 'translate', 'transition'].map(function (p) { return [p, c.style.getPropertyValue(p), c.style.getPropertyPriority(p)]; });
    c.style.setProperty('transition', 'none', 'important');
  }
  function soltarCapa() {
    var c = zm.capa; if (!c) return;
    if (zm.raf) cancelAnimationFrame(zm.raf);
    zm.guardado.forEach(function (g) { c.style.removeProperty(g[0]); if (g[1]) c.style.setProperty(g[0], g[1], g[2]); });
    zm.capa = null; zm.de = zm.a = null; zm.p = 1; zm.v = 0; zm.raf = 0; zm.fin = null; zm.escala = 1;
  }
  /* El resorte: p va de 0 a 1 (con su pequeño rebote) entre «de» y «a»; UN bucle que se apaga solo al quedarse quieto. */
  function animar(de, a, r, fin) {
    zm.de = de; zm.a = a; zm.p = 0; zm.v = 0; zm.r = r; zm.fin = fin || null;
    var rm = false; try { rm = matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (x) {}
    if (rm) { zm.p = 1; if (zm.raf) { cancelAnimationFrame(zm.raf); zm.raf = 0; } cuadro(0, true); return; }
    if (!zm.raf) { zm.t = 0; zm.raf = requestAnimationFrame(cuadro); }
  }
  function cuadro(ts, yaQuieto) {
    zm.raf = 0; if (!zm.capa) return;
    var sigue = false;
    if (!yaQuieto) {
      var dt = zm.t && ts ? Math.min(1 / 30, (ts - zm.t) / 1000) : 1 / 60, w0 = 2 * Math.PI / zm.r[0];
      zm.t = ts || 0;
      zm.v += (-w0 * w0 * (zm.p - 1) - 2 * zm.r[1] * w0 * zm.v) * dt; zm.p += zm.v * dt;
      sigue = !(Math.abs(zm.p - 1) < 0.001 && Math.abs(zm.v) < 0.01);
      if (!sigue) { zm.p = 1; zm.v = 0; }
    }
    ponerZoom(zm.capa, actual()); medir();
    if (zm.raf || !zm.capa) return;   // medir soltó (terminó) y ya corre otro resorte
    if (sigue) zm.raf = requestAnimationFrame(cuadro);
    else { zm.t = 0; var f = zm.fin; zm.fin = null; if (f) f(); }
  }
  /* Zoom al área: se mide sin el zoom (el área, centrada, y el punto fijo de la capa), se calcula el encuadre y el resorte
     «levantar» lo lleva desde donde esté (otra área de la misma capa, o la página completa). */
  function acercar(o) {
    var c = capaDe(o), desde = c === zm.capa ? actual() : { s: 1, tx: 0, ty: 0 };
    if (zm.capa && zm.capa !== c) soltarCapa();
    if (!zm.capa) tomarCapa(c);
    ponerZoom(c, { s: 1, tx: 0, ty: 0 });
    try { o.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {}
    var r = o.getBoundingClientRect(), c0 = c.getBoundingClientRect();
    c.style.setProperty('scale', '2', 'important');
    var c1 = c.getBoundingClientRect(), ox = 2 * c0.left - c1.left, oy = 2 * c0.top - c1.top;   // su transform-origin, medido
    c.style.removeProperty('scale');
    var e = encuadre({ x: r.left, y: r.top, ancho: r.width, alto: r.height }, { ancho: innerWidth, alto: innerHeight, arriba: arriba() }, letra(o));
    var meta = e.escala === 1 ? { s: 1, tx: 0, ty: 0 } : { s: e.escala, tx: e.x - ox * (1 - e.escala), ty: e.y - oy * (1 - e.escala) };
    zm.escala = e.escala;
    ponerZoom(c, desde);
    animar(desde, meta, ZOOM.levantar);
    return e.escala;
  }
  /* Zoom de vuelta a la página completa con el resorte «soltar»; al quedarse quieta, la capa queda como estaba. */
  function alejar(fin) {
    if (!zm.capa) { if (fin) fin(); return; }
    animar(actual(), { s: 1, tx: 0, ty: 0 }, ZOOM.soltar, function () { soltarCapa(); if (fin) fin(); });
  }
  function reencuadrar() {   // giró el aparato: el mismo área, con la pantalla nueva
    clearTimeout(otraVez);
    otraVez = setTimeout(function () { if (objetivo && zm.capa && !soltando) acercar(objetivo); }, 250);
  }

  function listo(o) {   // el primer campo vacío, con el cursor: nunca un valor
    var c = campos(o), f = null;
    for (var i = 0; i < c.length && !f; i++) if (!c[i].value) f = c[i];
    if (!f) return '';
    try { f.focus({ preventScroll: true }); } catch (x) { try { f.focus(); } catch (y) {} }
    return String(f.getAttribute('aria-label') || f.placeholder || f.name || f.type || 'campo').slice(0, 60);
  }

  /* Prepara la pantalla para Juan: zoom al área, lo demás atenuado y el primer campo listo. opciones: { estilo: 'atenuar' |
     'esconder', soloVer: true (la tarjeta del mosaico: solo el zoom y el velo, sin tocar nada ni poner el cursor), soloMarca:
     true (un momento, señalando: ni zoom ni esconder nada) }. Si es la página de entrar y todavía no hay formulario, toca UNA vez el botón «Iniciar sesión» (nunca el final de un
     formulario) y vuelve a mirar. */
  function preparar(op) {
    op = op || {};
    if (ESTILOS.indexOf(op.estilo) >= 0) estilo = op.estilo;
    var d = detectar();
    if (!d.motivo && !d.boton) { soltar(); return { ok: false, motivo: '' }; }
    if (!op.soloVer && d.motivo === 'clave' && !campos().filter(function (x) { return esUsuario(x) || esClave(x); }).length) {
      var b = botonEntrar();
      if (b && tocadoEn !== location.href) {
        tocadoEn = location.href; reintentos = 0;
        try { b.click(); } catch (x) {}
        setTimeout(function rep() { if (++reintentos <= 4 && !preparar(op).listo) setTimeout(rep, 900); }, 900);
        d.toco = nombre(b).slice(0, 40); return d;
      }
    }
    soltar(true);
    objetivo = d.motivo && !(op.soloMarca && pedido) ? buscarObjetivo(d) : grupo(pedido.el);
    d.escondidos = op.soloMarca ? 0 : esconderEstorbos(objetivo);
    if (objetivo) {
      if (op.soloMarca) { try { objetivo.scrollIntoView({ block: 'center', inline: 'nearest' }); } catch (x) {} }
      velo();
      d.zoom = op.soloMarca ? 1 : acercar(objetivo);
      if (!op.soloVer && d.motivo && d.motivo !== 'pago' && d.motivo !== 'acceso') d.campo = listo(objetivo);
    } else { quitarVelo(); alejar(); }
    d.listo = !!objetivo;
    return d;
  }
  /* Lo que se pide por su nombre (Juan, 31-dic-2026: le circuló «¿olvidaste tu contraseña?» en vez de la contraseña): el botón que
     se llama igual; si nombran la contraseña o el usuario, ese campo; si no, el rótulo que dice eso y es uno solo («App ID»). Un
     botón que apenas lo contiene, solo si no es recuperar, crear cuenta, ayuda ni entrar con otra red. Si no se sabe cuál es, nada. */
  var AJENO = /(olvid|forgot|recuper|recover|restablec|reset|crea|create|registr|sign ?up|ayuda|help|problem|\b(con|with|usando|using) |google|facebook|apple|microsoft|passkey|llave de acceso)/i;
  function cualEs(t) {
    if (!t) return null;
    var l = botones(), i, n, mejor = null, dice = function (e) { return nombre(e).toLowerCase(); };
    for (i = 0; i < l.length; i++) if (dice(l[i]) === t) return l[i];
    if (/^(tu |la |your )?(contrase[ñn]a|password)$/.test(t)) return campos().filter(esClave)[0] || null;
    if (/^(tu |el |your )?(usuario|correo( electr[oó]nico)?|e-?mail|username)$/.test(t)) { var u = campos().filter(esUsuario); return u.length === 1 ? u[0] : null; }
    var r = [], x = document.querySelectorAll('label,legend,dt,dd,th,td,p,span,div,strong,b,h1,h2,h3,h4,h5,h6,li');
    for (i = 0; i < x.length && i < 6000; i++) {
      if ((x[i].textContent || '').length > t.length + 40) continue;
      if (texto(x[i]).toLowerCase().replace(/\s*[:*]$/, '') === t && vis(x[i]) && !nuestro(x[i])) { if (r.length && r[r.length - 1].contains(x[i])) r.pop(); r.push(x[i]); }
    }
    if (r.length) return r.length === 1 ? r[0] : null;
    for (i = 0; i < l.length; i++) { n = dice(l[i]); if (n.indexOf(t) >= 0 && (AJENO.test(t) || !AJENO.test(n)) && (!mejor || n.length < dice(mejor).length)) mejor = l[i]; }
    return mejor;
  }
  /* El agente necesita que Juan presione un botón: { elemento } o { selector } o { texto } (lo que dice el botón), más las
     opciones de preparar. Nunca lo toca: lo agranda y espera; al tocarlo Juan (o al irse el botón), zoom de vuelta. */
  function pedir(op) {
    op = op || {};
    var el = op.elemento && op.elemento.nodeType === 1 ? op.elemento : null;
    if (!el && op.selector) { try { el = document.querySelector(op.selector); } catch (x) {} }
    if (!el && op.texto) {
      el = cualEs(String(op.texto).replace(/\s+/g, ' ').trim().toLowerCase());
    }
    if (!el || !vis(el) || nuestro(el)) return { ok: false, error: 'No veo ese botón en la página.' };
    var nom = nombre(el).slice(0, 40) || 'el botón';
    pedido = { el: el, nombre: nom, url: sinAncla(location.href) };
    el.addEventListener('click', function tocado() {   // Juan lo tocó: zoom de vuelta
      el.removeEventListener('click', tocado);
      setTimeout(function () { if (pedido && pedido.el === el) { pedido = null; soltar(); } }, 400);
    });
    var d = preparar(op); d.ok = !!d.listo; return d;
  }
  function quitarVelo() {
    if (host) { host.remove(); host = null; caja = null; clearInterval(reloj); removeEventListener('scroll', medir, true); removeEventListener('resize', medir); removeEventListener('resize', reencuadrar); }
  }
  function restaurar() {
    for (var i = guardado.length - 1; i >= 0; i--) { var g = guardado[i]; g[0].style.removeProperty(g[1]); if (g[2]) g[0].style.setProperty(g[1], g[2], g[3]); }
    guardado = [];
  }
  /* soltar(true): para volver a preparar (lo escondido vuelve; el zoom sigue y el resorte va al área nueva). soltar(): terminó
     → el velo se apaga y zoom de vuelta a la página completa; lo escondido vuelve cuando la capa ya está quieta. */
  function soltar(seguir) {
    if (seguir) { restaurar(); soltando = false; return { ok: true }; }
    objetivo = null; pedido = null;
    if (soltando) return { ok: true };
    if (!host && !zm.capa) { restaurar(); return { ok: true }; }
    soltando = true;
    if (caja) { caja.style.boxShadow = '0 0 0 200vmax rgba(20,20,20,0)'; caja.style.outlineColor = 'transparent'; }
    alejar(function () { soltando = false; if (!objetivo) { restaurar(); quitarVelo(); } });
    return { ok: true };
  }

  /* Avisa cuando cambia lo que le toca a Juan: a la función que le pasen (el userscript) o a la app (almaEnfoque). */
  function vigilar(fn) {
    if (window.__almaEnfoqueVigila) return; window.__almaEnfoqueVigila = true;
    var antes = null, espera = 0;
    function avisar() {
      espera = 0;
      var d = detectar(), firma = d.motivo + '|' + (d.paso || '') + '|' + (d.boton || '') + '|' + location.href;
      if (firma === antes) return; antes = firma;
      if (fn) { try { fn(d); } catch (x) {} return; }
      try { webkit.messageHandlers.almaEnfoque.postMessage({ motivo: d.motivo, paso: d.paso || '', sitio: d.sitio || '' }); } catch (x) {}
    }
    function luego() { if (!espera) espera = setTimeout(avisar, 600); }
    try { new MutationObserver(luego).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['type', 'style', 'class', 'hidden', 'open'] }); } catch (x) {}
    setInterval(avisar, 2500);
    avisar();
  }

  window.__almaEnfoque = { frase: frase, teToca: teToca, fraseBoton: fraseBoton, zona: zona, encuadre: encuadre, zoom: ZOOM, detectar: detectar,
    preparar: preparar, pedir: pedir, soltar: soltar, vigilar: vigilar, frases: FRASES, estilos: ESTILOS };
})();
"""#
}
