import Foundation

/// La Tarjeta de Alma (Hub: Decisión 071, apps-script/tarjetaalma.js). El Hub manda la tarjeta de agente de Mercury SOLO en
/// la entrega del paso «tarjeta» (con una compra autorizada: el pedido del dueño dentro de su monto sin preguntar, o su sí a
/// «Aprobar compra»). La pestaña del Navegador la escribe en los campos de tarjeta que ella misma encuentra y devuelve solo
/// sí o no: nunca el número, nunca texto de la página. El agente nunca la ve.
/// Desde el 22-dic-2026 (misma Decisión), si hay una tarjeta en este aparato (TarjetaTelefono) el Hub no manda ninguna: manda
/// la compra autorizada (su id, sitio, monto, cuánto le queda) y la app usa la suya después del toque en «Llenar» y de Face ID. Con la del aparato
/// Alma SOLO LLENA: Juan ve el total de la página y toca Pagar (tocaPagar); la app nunca lo toca, aunque se lo manden.
/// Reglas puras (Pruebas/Tarjeta): qué tarjeta sirve, qué campo es cuál, qué va en cada uno y qué vuelve al Hub.
enum TarjetaReglas {

    struct Tarjeta: Codable, Equatable {
        let numero: String
        let mes: Int
        let anio: Int
        let cvc: String
    }

    enum Campo: String { case numero, vence, mes, anio, cvc }

    /// Lo que la página dice de un campo (nunca su valor): autocomplete, name e id, etiqueta y placeholder, maxlength, si es una
    /// lista, sus opciones, y en qué formulario está (-1: en ninguno).
    struct Pista: Equatable {
        var i: Int
        var ac: String = ""
        var nombre: String = ""
        var etiqueta: String = ""
        var max: Int = 0
        var lista: [String] = []
        var form: Int = -1
        var esLista: Bool { !lista.isEmpty }
    }

    static let sinTarjeta = "El Hub no mandó la Tarjeta de Alma: esta vez paga Juan."
    static let noSirve = "La tarjeta que llegó no sirve (número, vencimiento o CVC): esta vez paga Juan."
    static let sinCampos = "No encuentro los campos de tarjeta en esta página (puede que estén en un marco de otro sitio): esta vez paga Juan."
    static let dosCampos = "Hay más de un campo que parece de la tarjeta y no sé cuál es el del pago: no se llenó nada. Esta vez la escribe Juan."
    static let otroFormulario = "El número, el vencimiento y el código no están en el mismo formulario: no se llenó nada. Esta vez la escribe Juan."
    static let sinPermiso = "El Hub no mandó la compra autorizada: esta vez paga Juan."
    static let venceCompra = "La compra autorizada venció: vuelve a llegue_al_pago."
    static let otroSitio = "La pestaña no está en el sitio autorizado con conexión segura: la tarjeta solo se llena ahí."
    static let soloNavegador = SesionesReglas.soloNavegadorPaga

    /// La tarjeta del paso, o por qué no se llena (el motivo que mandó el Hub, o datos que no sirven).
    static func tarjeta(_ datos: [String: Any], ahora: Date = Date()) -> (tarjeta: Tarjeta?, no: String?) {
        if let no = datos["no"] as? String, !no.isEmpty { return (nil, String(no.prefix(200))) }
        guard let t = datos["tarjeta"] as? [String: Any] else { return (nil, sinTarjeta) }
        let txt = { (k: String) -> String in (t[k] as? String) ?? ((t[k] as? NSNumber)?.stringValue ?? "") }
        let numero = txt("numero").filter(\.isNumber), cvc = txt("cvc").filter(\.isNumber)
        let mes = Int(txt("mes")) ?? 0, anio = Int(txt("anio")) ?? 0
        guard SesionesReglas.pareceTarjeta(numero), (3...4).contains(cvc.count), vigente(mes: mes, anio: anio, ahora: ahora) else { return (nil, noSirve) }
        return (Tarjeta(numero: numero, mes: mes, anio: anio, cvc: cvc), nil)
    }

    static func vigente(mes: Int, anio: Int, ahora: Date = Date()) -> Bool {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: ahora)
        return (1...12).contains(mes) && anio < 2100 && (anio > (c.year ?? 0) || (anio == (c.year ?? 0) && mes >= (c.month ?? 13)))
    }

    /// De dónde sale la tarjeta de este paso. Un «no» del Hub manda siempre, también con una tarjeta en el aparato.
    enum Origen: Equatable { case hub(Tarjeta), telefono, ninguna(String) }
    static func origen(_ datos: [String: Any], ahora: Date = Date()) -> Origen {
        if let no = datos["no"] as? String, !no.isEmpty { return .ninguna(String(no.prefix(200))) }
        if (datos["local"] as? Bool) == true { return .telefono }
        let r = tarjeta(datos, ahora: ahora)
        if let t = r.tarjeta { return .hub(t) }
        return .ninguna(r.no ?? sinTarjeta)
    }

    /// ¿Se toca el botón de pago? Solo con la tarjeta de Mercury y si el Hub lo pidió. Con la del aparato, nunca.
    static func tocaPagar(_ datos: [String: Any]) -> Bool {
        guard case .hub = origen(datos) else { return false }
        return (datos["local"] as? Bool) != true && (datos["pagar"] as? Bool) == true
    }

    /// La compra que autorizó el Hub (su id, en qué sitio, cuánto en la moneda de la página y hasta cuándo) y la dirección real
    /// de la pestaña: solo se escribe en esa. Sin ella completa no se llena nada.
    struct Permiso: Equatable {
        let aut: String
        let sitio: String
        let monto: Double
        let moneda: String
        let hasta: Date
        let host: String
    }
    static func permiso(_ datos: [String: Any], url: URL?, ahora: Date = Date()) -> Permiso? {
        let aut = (datos["aut"] as? String) ?? "", sitio = ((datos["sitio"] as? String) ?? "").lowercased()
        let monto = (datos["monto"] as? NSNumber)?.doubleValue ?? 0, moneda = (datos["moneda"] as? String) ?? ""
        let s = (datos["segundos"] as? NSNumber)?.doubleValue ?? 0
        guard aut.range(of: "^[a-z0-9]{4,40}$", options: .regularExpression) != nil, sitioSirve(sitio), monto > 0,
              moneda.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil, s > 0, s <= 15 * 60 else { return nil }
        return Permiso(aut: aut, sitio: sitio, monto: monto, moneda: moneda, hasta: ahora.addingTimeInterval(s), host: (url?.host ?? "").lowercased())
    }
    /// Alojamientos con páginas de cualquiera: ahí el sitio es la tienda completa. La misma lista del Hub (TJA_COMPARTIDOS_).
    static let compartidos: Set<String> = ["myshopify.com", "shopify.com", "web.app", "firebaseapp.com", "github.io", "gitlab.io", "vercel.app", "netlify.app", "pages.dev", "workers.dev", "herokuapp.com", "onrender.com", "fly.dev", "railway.app", "replit.app", "repl.co", "glitch.me", "surge.sh", "azurewebsites.net", "cloudfront.net", "amazonaws.com", "appspot.com", "run.app", "blogspot.com", "wordpress.com", "wixsite.com", "weebly.com", "webflow.io", "square.site", "squarespace.com", "godaddysites.com", "carrd.co", "bigcartel.com", "mybigcommerce.com", "ngrok.io", "ngrok-free.app", "framer.website", "lovable.app"]
    /// Un sitio de verdad («campero.com»), nunca una terminación que comparten todos («com.gt») ni un alojamiento entero.
    static func sitioSirve(_ s: String) -> Bool {
        !compartidos.contains(s) && s.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$"#, options: .regularExpression) != nil
            && s.range(of: #"^(com|co|org|net|gob|gov|edu|ac)\.[a-z]{2}$"#, options: .regularExpression) == nil
    }
    /// ¿Se puede llenar AHORA en esa dirección? Segura (https), del sitio autorizado, la misma que se vio en la hoja «Llenar» y a tiempo.
    /// nil: sí; si no, por qué.
    static func noPuede(_ p: Permiso, url: URL?, ahora: Date = Date()) -> String? {
        guard ahora < p.hasta else { return venceCompra }
        let h = (url?.host ?? "").lowercased()
        guard url?.scheme?.lowercased() == "https", h == p.host, h == p.sitio || h.hasSuffix("." + p.sitio) else { return otroSitio }
        return nil
    }

    // MARK: - Con la tarjeta puesta

    /// Lo único que un agente puede hacer en una pestaña con la tarjeta puesta: irse a otra página o ver la bandeja.
    static func permite(_ accion: String, conTarjeta: Bool) -> Bool { !conTarjeta || accion == "abrir" || accion == "bandeja" }
    static let puesta = "La tarjeta está puesta en esta página: no la leo ni la toco hasta que cambie. Para seguir, abre otra página del sitio (sus pedidos). La compra NO está pagada hasta que Juan toque Pagar y el sitio lo confirme."
    /// Cambió el documento: la marca se va, salvo si «atrás» vuelve al mismo sitio (la página puede volver con lo escrito, aunque
    /// su dirección haya cambiado sin recargar).
    static func sigueMarcada(en marcada: String?, nueva: String?, atras: Bool) -> Bool {
        guard atras, let m = marcada?.lowercased(), !m.isEmpty else { return false }
        return m == nueva?.lowercased()
    }
    /// Qué contesta el paso después de mandar a escribir (nil: la página no contestó). Con la del teléfono siempre sigue Juan:
    /// toca Pagar o, si quedó a medias, la revisa; el agente no reintenta. Solo un «no escribí nada» vuelve al agente.
    static func trasLlenar(_ r: [String: Any]?, local: Bool) -> [String: Any] {
        let r: [String: Any] = r ?? ["ok": false, "error": "La página no contestó al llenar la tarjeta."]
        guard local, (r["no_escrito"] as? Bool) != true else { return r }
        var o: [String: Any] = ["te_toca": true, "motivo": "pago"]
        if (r["ok"] as? Bool) != true { o["a_medias"] = true }
        return o
    }

    /// Las autorizaciones que este aparato ya usó (solo su id), también después de cerrar la app: ninguna se escribe dos veces.
    struct Usadas {
        var guardado: UserDefaults = .standard
        static let llave = "alma.tarjeta.autorizaciones"
        private var lista: [String] { guardado.stringArray(forKey: Usadas.llave) ?? [] }
        func usada(_ aut: String) -> Bool { lista.contains(aut) }
        /// La aparta antes de escribir. false: ya se usó.
        func apartar(_ aut: String) -> Bool {
            guard !lista.contains(aut) else { return false }
            guardado.set(Array((lista + [aut]).suffix(200)), forKey: Usadas.llave)
            return true
        }
        /// La página contestó que no escribió nada.
        func devolver(_ aut: String) { guardado.set(lista.filter { $0 != aut }, forKey: Usadas.llave) }
    }
    static let yaUsada = "Esa compra ya se usó en este aparato: no se llena dos veces. Que Juan mire la pestaña."

    /// «Es seguro que no se escribió nada»: con eso el Hub devuelve la autorización. Solo si el paso traía una y este aparato no
    /// la usó. Un paso entregado otra vez llega sin ella: decirlo ahí devolvería una compra que quizá sí se llenó.
    static func seguro(_ datos: [String: Any], _ usadas: Usadas = Usadas()) -> [String: Any] {
        guard let a = datos["aut"] as? String, !a.isEmpty, !usadas.usada(a) else { return [:] }
        return ["no_escrito": true]
    }
    static func sinEscribir(_ motivo: String, _ datos: [String: Any], _ usadas: Usadas = Usadas()) -> [String: Any] {
        var o = seguro(datos, usadas)
        o["ok"] = false; o["error"] = motivo
        return o
    }
    /// Hay algo que solo Juan puede hacer en la página (su contraseña, un código): la tarjeta no se escribió.
    static func tocaAJuan(_ datos: [String: Any]) -> [String: Any] {
        var o = seguro(datos)
        o["te_toca"] = true
        return o
    }

    /// Lo que el campo dice de sí mismo con autocomplete («cc-number»…; «one-time-code» es un código que no es de la tarjeta).
    private static func declara(_ p: Pista) -> String? {
        p.ac.lowercased().split(separator: " ").map { String($0) }.first { $0.hasPrefix("cc-") || $0 == "one-time-code" }
    }
    /// Qué campo de tarjeta es (o nil si no es de tarjeta). Primero el autocomplete; si no, el nombre y la etiqueta. Uno de
    /// regalo, de socio, de identidad o un cupón nunca es (TarjetaCampos.ajeno), diga lo que diga.
    static func campo(_ p: Pista) -> Campo? {
        // Los nombres salen de la misma lista con la que la página se detecta y se tapa (TarjetaCampos).
        let t = TarjetaCampos.normal(p.nombre + " " + p.etiqueta)
        guard !TarjetaCampos.ajeno(t) else { return nil }
        switch declara(p) {
        case "cc-number": return .numero
        case "cc-exp": return .vence
        case "cc-exp-month": return .mes
        case "cc-exp-year": return .anio
        case "cc-csc": return .cvc
        case .some: return nil
        case nil: break
        }
        func hay(_ l: [String]) -> Bool { l.contains { t.contains($0) } }
        if TarjetaCampos.es("cvc", t) { return .cvc }
        if TarjetaCampos.es("numero", t) { return .numero }
        let vence = TarjetaCampos.es("vence", t)
        if TarjetaCampos.es("mes", t) || (vence && hay(["month", " mes"]) && !hay(["year", "ano", "/"])) { return .mes }
        if TarjetaCampos.es("anio", t) || (vence && hay(["year", " ano"]) && !hay(["month", "mes", "/"])) { return .anio }
        return vence ? .vence : nil
    }

    /// Lo que va en el campo: el mes con dos cifras, el año con dos o cuatro según el campo, el vencimiento «07/29».
    static func valor(_ c: Campo, _ t: Tarjeta, _ p: Pista) -> String {
        let mm = String(format: "%02d", t.mes), yy = String(format: "%02d", t.anio % 100), yyyy = String(t.anio)
        switch c {
        case .numero: return t.numero
        case .cvc: return t.cvc
        case .mes: return mm
        case .anio:
            if p.esLista { return p.lista.contains { $0.filter(\.isNumber) == yyyy } ? yyyy : yy }
            return p.max == 2 ? yy : yyyy
        case .vence:
            switch p.max {
            case 4: return mm + yy
            case 7: return mm + " / " + yy
            default: return mm + "/" + yy
            }
        }
    }

    /// Qué se escribe dónde: [(índice del campo, valor)]. nil si falta el número, el CVC o el vencimiento (entonces no se
    /// toca nada: o se llena entera o no se llena).
    static func plan(_ pistas: [Pista], _ t: Tarjeta) -> [(i: Int, v: String)]? {
        elegir(pistas).campos?.map { (i: $0.pista.i, v: valor($0.campo, t, $0.pista)) }
    }
    /// Por qué no se puede llenar esta página (nil: sí se puede). Se mira antes de la hoja y de Face ID: no se piden para nada.
    static func noLlena(_ pistas: [Pista]) -> String? { elegir(pistas).no }

    /// Los campos del pago, o por qué no. Si alguno se declara con autocomplete (cc-…), manda ese. Con dos candidatos para lo
    /// mismo no se adivina, y los tres van en el mismo formulario (los que no están en ninguno cuentan como uno).
    private static func elegir(_ pistas: [Pista]) -> (campos: [(campo: Campo, pista: Pista)]?, no: String?) {
        var de: [Campo: [Pista]] = [:]
        for p in pistas { if let c = campo(p) { de[c, default: []].append(p) } }
        for (c, l) in de { let claros = l.filter { declara($0) != nil }; if !claros.isEmpty { de[c] = claros } }
        let orden: [Campo] = de[.vence] != nil ? [.numero, .vence, .cvc] : [.numero, .mes, .anio, .cvc]
        guard orden.allSatisfy({ de[$0] != nil }) else { return (nil, sinCampos) }
        guard orden.allSatisfy({ de[$0]?.count == 1 }) else { return (nil, dosCampos) }
        let elegidos = orden.compactMap { c in de[c]?.first.map { (campo: c, pista: $0) } }
        guard Set(elegidos.map { $0.pista.form }).count == 1 else { return (nil, otroFormulario) }
        return (elegidos, nil)
    }

    /// La pista de un campo, de lo que contó la página (nunca trae valores).
    static func pista(_ d: [String: Any]) -> Pista {
        let s = { (k: String) -> String in String(((d[k] as? String) ?? "").prefix(160)) }
        return Pista(i: (d["i"] as? NSNumber)?.intValue ?? -1, ac: s("ac"), nombre: s("nombre"), etiqueta: s("etiqueta"),
                     max: (d["max"] as? NSNumber)?.intValue ?? 0, lista: ((d["lista"] as? [String]) ?? []).prefix(40).map { String($0.prefix(20)) },
                     form: (d["form"] as? NSNumber)?.intValue ?? -1)
    }

    /// La privacidad deja llenar la tarjeta con la tarjeta a la vista (o nada privado), nunca con una contraseña, un código
    /// o un captcha (eso es de Juan).
    static func puede(privada: String?) -> Bool { privada == nil || privada == "tarjeta" }

    /// Lo único que vuelve al Hub de un paso «tarjeta»: sí o no, cuántos campos, si tocó el botón de pago, el motivo y si es
    /// seguro que no se escribió nada.
    static let vuelve: Set<String> = ["ok", "error", "llenados", "pago_tocado", "nota", "no_escrito"]
    static func salida(_ r: [String: Any]) -> [String: Any] {
        var o: [String: Any] = [:]
        for (k, v) in r where vuelve.contains(k) {
            if let s = v as? String { o[k] = String(s.prefix(200)) } else if v is Bool || v is NSNumber { o[k] = v }
        }
        for k in ["error", "nota"] { if let e = o[k] as? String { o[k] = SesionesReglas.tapar(e) } }
        if (o["ok"] as? Bool) == true { o["no_escrito"] = nil }
        if o["ok"] == nil { o["ok"] = false }
        if (o["ok"] as? Bool) == false, o["error"] == nil { o["error"] = "No se pudo llenar la tarjeta." }
        return o
    }

    /// El JavaScript de la pestaña (mundo de la app, nunca el de la página): cuenta los campos (sin leer valores) y llena los
    /// que dice el plan. Con pagar, toca el botón de pago del mismo formulario.
    static let script = #"""
(function () {
  if (window.__almaTarjeta) return;
  function todos() { return document.querySelectorAll('input, select'); }
  /* ¿Una persona puede ver este campo? Con tamaño, sin transparencia (la suya o la de lo que lo contiene), sin recortar y en un
     lugar de la página al que se llega. Con «ahora», además tiene que estar en la pantalla en este momento y sin nada encima. */
  var ANCHO = 16, ALTO = 8;
  function cruza(c, r) { return { l: Math.max(c.l, r.l), t: Math.max(c.t, r.t), r: Math.min(c.r, r.r), b: Math.min(c.b, r.b) }; }
  function cabe(c) { return c.r - c.l >= ANCHO && c.b - c.t >= ALTO; }
  function caja(e) { var r = e.getBoundingClientRect(); return { l: r.left, t: r.top, r: r.left + r.width, b: r.top + r.height }; }
  function claro(s) {
    var o = parseFloat(s.opacity), f = /opacity\(\s*([\d.]+)(%?)/.exec(s.filter || ''), v = isNaN(o) ? 1 : o;
    return f ? v * (Number(f[1]) / (f[2] ? 100 : 1)) : v;
  }
  function recorte(s) { return /inset\(\s*(50|100)%|circle\(\s*0|polygon\(\s*0(px|%)? 0(px|%)?(,\s*0(px|%)? 0(px|%)?)*\s*\)/.test(s.clipPath || '') || /rect\(\s*([01]px[,\s]*){4}\)/.test(s.clip || ''); }
  function vis(e, ahora) {
    try {
      var c = caja(e), op = 1, sale = '', d = document.documentElement, W = window.innerWidth, H = window.innerHeight;
      if (!cabe(c)) return false;
      for (var x = e; x && x.nodeType === 1; x = x.parentElement) {
        var s = getComputedStyle(x), ov = (s.overflowX || '') + ' ' + (s.overflowY || '');
        if (s.display === 'none' || (x === e && /^(hidden|collapse)$/.test(s.visibility || '')) || recorte(s)) return false;
        op *= claro(s); if (op < 0.1) return false;
        /* Lo que se sale con position no lo recorta quien no lo contiene. */
        if (sale === 'absolute' && s.position && s.position !== 'static') sale = '';
        if (x !== e && x !== document.body && x !== d && !sale) {
          if (/hidden|clip/.test(ov) || (ahora && /auto|scroll/.test(ov))) { c = cruza(c, caja(x)); if (!cabe(c)) return false; }
          else if (/auto|scroll/.test(ov)) {   // se llega bajando dentro de esa caja
            var k = caja(x), dx = (x.scrollLeft || 0) - k.l, dy = (x.scrollTop || 0) - k.t;
            if (!cabe(cruza({ l: c.l + dx, t: c.t + dy, r: c.r + dx, b: c.b + dy }, { l: 0, t: 0, r: x.scrollWidth, b: x.scrollHeight }))) return false;
            c = k;
          }
        }
        if (s.position === 'fixed' || s.position === 'absolute') sale = s.position;
      }
      if (!ahora) {
        var sx = window.scrollX || 0, sy = window.scrollY || 0;
        return cabe(cruza({ l: c.l + sx, t: c.t + sy, r: c.r + sx, b: c.b + sy }, { l: 0, t: 0, r: Math.max(d.scrollWidth, W), b: Math.max(d.scrollHeight, H) }));
      }
      c = cruza(c, { l: 0, t: 0, r: W, b: H }); if (!cabe(c)) return false;
      var h = document.elementFromPoint((c.l + c.r) / 2, (c.t + c.b) / 2); if (!h) return false;
      if (h === e || h.contains(e)) return true;
      var l = h.closest && h.closest('label'); return !!l && (l.control === e || l.contains(e));
    } catch (x) { return false; }
  }
  function aLaVista(e) { try { e.scrollIntoView({ block: 'center', inline: 'nearest', behavior: 'instant' }); } catch (x) {} return vis(e, true); }
  function txt(s) { return String(s == null ? '' : s).replace(/\s+/g, ' ').trim().slice(0, 160); }
  function etiqueta(e) {
    var t = [e.getAttribute('aria-label'), e.getAttribute('placeholder'), e.getAttribute('data-placeholder')];
    try { if (e.id) { var l = document.querySelector('label[for="' + CSS.escape(e.id) + '"]'); if (l) t.push(l.textContent); } } catch (x) {}
    var p = e.closest && e.closest('label'); if (p) t.push(p.textContent);
    return txt(t.filter(Boolean).join(' '));
  }
  /* Lo contado: los elementos mismos, con la ficha de este documento. Se escribe en ellos, nunca «en el campo número 3». */
  var contados = null;
  function tipo(e) { return [e.tagName, e.type, e.getAttribute('autocomplete'), e.name, e.id].join('|'); }
  function formDe(e) { return e.form || (e.closest && e.closest('form')) || null; }
  function campos() {
    var l = todos(), out = [], forms = [], ficha = String(Math.random()).slice(2);
    contados = { ficha: ficha, l: [], t: [], f: [] };
    for (var i = 0; i < l.length; i++) {
      var e = l[i]; contados.l.push(e); contados.t.push(tipo(e)); contados.f.push(formDe(e));
      if (e.disabled || !vis(e) || (e.tagName === 'INPUT' && /^(hidden|checkbox|radio|submit|button|password|email|file|image|reset)$/i.test(e.type || ''))) continue;
      var o = { i: i, ac: txt(e.getAttribute('autocomplete')), nombre: txt((e.name || '') + ' ' + (e.id || '')), etiqueta: etiqueta(e), max: e.maxLength > 0 ? e.maxLength : 0, form: -1 };
      var f = formDe(e); if (f) { o.form = forms.indexOf(f); if (o.form < 0) o.form = forms.push(f) - 1; }
      if (e.tagName === 'SELECT') { o.lista = []; for (var k = 0; k < e.options.length && k < 40; k++) o.lista.push(txt(e.options[k].text).slice(0, 20)); }
      out.push(o);
    }
    return { ok: true, ficha: ficha, campos: out };
  }
  function poner(e, v) {
    if (e.tagName === 'SELECT') {
      for (var k = 0; k < e.options.length; k++) {
        var o = e.options[k], a = String(o.value).trim(), b = txt(o.text);
        if (a === v || b === v || (/^\d+$/.test(a) && Number(a) === Number(v)) || (/^\d+$/.test(b) && Number(b) === Number(v))) { e.selectedIndex = k; break; }
      }
    } else {
      try { e.focus({ preventScroll: true }); } catch (x) {}
      Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(e, v);
      e.dispatchEvent(new Event('input', { bubbles: true }));
    }
    e.dispatchEvent(new Event('change', { bubbles: true }));
    try { e.blur(); } catch (x) {}
    return String(e.value || '').length > 0;
  }
  var PAGAR = /\b(pag(ar|a)|pay|compr(ar|a)|confirm(ar|a)?|place order|realizar pedido|ordenar|finalizar|checkout)\b/i;
  function boton(f) {
    if (!f) return null;
    var b = f.querySelector('button[type=submit], input[type=submit]');
    if (b && vis(b) && !b.disabled) return b;
    var l = f.querySelectorAll('button, [role=button]');
    for (var i = 0; i < l.length; i++) if (vis(l[i]) && !l[i].disabled && PAGAR.test(txt(l[i].textContent || l[i].value))) return l[i];
    return null;
  }
  /* La página en la que de verdad se escribe: segura y exactamente la que Juan vio en la hoja «Llenar» (pudo cambiar mientras confirmaba). */
  function enSitio(host) {
    var h = String(location.hostname || '').toLowerCase(); host = String(host || '');
    return location.protocol === 'https:' && host.length > 3 && h === host;
  }
  function llenar(valores, pagar, host, ficha) {
    if (!enSitio(host)) return { ok: false, no_escrito: true, error: 'La pestaña cambió de sitio: no se llenó nada.' };
    var n = 0, i;
    if (!valores.length) return { ok: false, no_escrito: true, error: 'No llegó qué llenar.' };
    var cambio = { ok: false, no_escrito: true, error: 'La página cambió antes de llenar la tarjeta: no se escribió nada.' };
    if (!contados || !ficha || contados.ficha !== ficha) return cambio;
    var campos = [], igual = function (k) { var x = contados.l[k]; return !!x && document.contains(x) && tipo(x) === contados.t[k] && formDe(x) === contados.f[k] && window.__almaCampoTarjeta(x); };
    for (i = 0; i < valores.length; i++) {
      if (!igual(valores[i].i)) return cambio;
      campos.push(contados.l[valores[i].i]);
    }
    var primero = campos[0];
    for (i = 0; i < campos.length; i++) if (formDe(campos[i]) !== formDe(primero)) return cambio;
    for (i = 0; i < campos.length; i++) if (!aLaVista(campos[i])) return { ok: false, no_escrito: true, error: 'Un campo de la tarjeta no está a la vista (escondido, recortado o tapado): no se escribió nada.' };
    for (i = 0; i < valores.length; i++) {
      /* Otra vez, justo antes de escribir en él: escribir en el anterior pudo cambiar la página. */
      if (!igual(valores[i].i) || !aLaVista(campos[i])) return i ? { ok: false, llenados: n, error: 'La página cambió mientras se llenaba la tarjeta: quedó a medias.' } : cambio;
      if (poner(campos[i], String(valores[i].v))) n++;
    }
    if (n < valores.length) return { ok: false, llenados: n, error: 'La página no aceptó todos los campos de la tarjeta.' };
    if (!pagar) return { ok: true, llenados: n, pago_tocado: false };
    var b = boton(formDe(primero));
    if (!b) return { ok: true, llenados: n, pago_tocado: false, nota: 'La tarjeta quedó llena pero no encontré el botón de pago: que lo toque Juan.' };
    b.click();
    return { ok: true, llenados: n, pago_tocado: true };
  }
  window.__almaTarjeta = function (cmd, a) {
    a = a || {};
    try {
      if (cmd === 'tarjeta_campos') return JSON.stringify(campos());
      if (cmd === 'tarjeta_llenar') return JSON.stringify(llenar(a.valores || [], a.pagar === true, a.host, a.ficha));
      return JSON.stringify({ ok: false, error: 'No sé hacer eso.' });
    } catch (x) { return JSON.stringify({ ok: false, error: 'La página no dejó llenar la tarjeta.' }); }
  };
})();
"""#
}
