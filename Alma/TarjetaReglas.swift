import Foundation

/// La Tarjeta de Alma (Hub: Decisión 071, apps-script/tarjetaalma.js). El Hub manda la tarjeta de agente de Mercury SOLO en
/// la entrega del paso «tarjeta» (con una compra autorizada: el pedido del dueño dentro de su monto sin preguntar, o su sí a
/// «Aprobar compra»). La pestaña del Navegador la escribe en los campos de tarjeta que ella misma encuentra y devuelve solo
/// sí o no: nunca el número, nunca texto de la página. El agente nunca la ve.
/// Reglas puras (Pruebas/Tarjeta): qué tarjeta sirve, qué campo es cuál, qué va en cada uno y qué vuelve al Hub.
enum TarjetaReglas {

    struct Tarjeta: Equatable {
        let numero: String
        let mes: Int
        let anio: Int
        let cvc: String
    }

    enum Campo: String { case numero, vence, mes, anio, cvc }

    /// Lo que la página dice de un campo (nunca su valor): autocomplete, name e id, etiqueta y placeholder, maxlength y, si es
    /// una lista, sus opciones.
    struct Pista: Equatable {
        var i: Int
        var ac: String = ""
        var nombre: String = ""
        var etiqueta: String = ""
        var max: Int = 0
        var lista: [String] = []
        var esLista: Bool { !lista.isEmpty }
    }

    static let sinTarjeta = "El Hub no mandó la Tarjeta de Alma: esta vez paga Juan."
    static let noSirve = "La tarjeta que llegó no sirve (número, vencimiento o CVC): esta vez paga Juan."
    static let sinCampos = "No encuentro los campos de tarjeta en esta página (puede que estén en un marco de otro sitio): esta vez paga Juan."
    static let soloNavegador = SesionesReglas.soloNavegadorPaga

    /// La tarjeta del paso, o por qué no se llena (el motivo que mandó el Hub, o datos que no sirven).
    static func tarjeta(_ datos: [String: Any], ahora: Date = Date()) -> (tarjeta: Tarjeta?, no: String?) {
        if let no = datos["no"] as? String, !no.isEmpty { return (nil, String(no.prefix(200))) }
        guard let t = datos["tarjeta"] as? [String: Any] else { return (nil, sinTarjeta) }
        let txt = { (k: String) -> String in (t[k] as? String) ?? ((t[k] as? NSNumber)?.stringValue ?? "") }
        let numero = txt("numero").filter(\.isNumber), cvc = txt("cvc").filter(\.isNumber)
        let mes = Int(txt("mes")) ?? 0, anio = Int(txt("anio")) ?? 0
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: ahora)
        let vigente = anio > (c.year ?? 0) || (anio == (c.year ?? 0) && mes >= (c.month ?? 13))
        guard SesionesReglas.pareceTarjeta(numero), (3...4).contains(cvc.count), (1...12).contains(mes), vigente, anio < 2100 else { return (nil, noSirve) }
        return (Tarjeta(numero: numero, mes: mes, anio: anio, cvc: cvc), nil)
    }

    /// Qué campo de tarjeta es (o nil si no es de tarjeta). Primero el autocomplete; si no, el nombre y la etiqueta.
    static func campo(_ p: Pista) -> Campo? {
        switch p.ac.lowercased().split(separator: " ").last.map { String($0) } ?? "" {
        case "cc-number": return .numero
        case "cc-exp": return .vence
        case "cc-exp-month": return .mes
        case "cc-exp-year": return .anio
        case "cc-csc": return .cvc
        default: break
        }
        let t = (p.nombre + " " + p.etiqueta).lowercased().folding(options: .diacriticInsensitive, locale: nil)
        func hay(_ l: [String]) -> Bool { l.contains { t.contains($0) } }
        if hay(["cvc", "cvv", "csc", "security code", "codigo de seguridad", "card code"]) { return .cvc }
        if hay(["card number", "cardnumber", "card_number", "card-number", "ccnum", "cc-num", "cc_number", "numero de tarjeta", "numero de la tarjeta", "card no"]) { return .numero }
        let vence = hay(["expir", "vencim", "caducidad", "exp date", "exp-date", "expdate", "mm/yy", "mm / yy", "mm/aa", "mm / aa", "valid thru"])
        if hay(["exp-month", "exp_month", "expmonth", "expiry month", "expiration month", "mes de venc", "mes de exp"]) || (vence && hay(["month", " mes"]) && !hay(["year", "ano", "/"])) { return .mes }
        if hay(["exp-year", "exp_year", "expyear", "expiry year", "expiration year", "ano de venc", "ano de exp"]) || (vence && hay(["year", " ano"]) && !hay(["month", "mes", "/"])) { return .anio }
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
        var visto: [Campo: Pista] = [:]
        for p in pistas { if let c = campo(p), visto[c] == nil { visto[c] = p } }
        guard visto[.numero] != nil, visto[.cvc] != nil, visto[.vence] != nil || (visto[.mes] != nil && visto[.anio] != nil) else { return nil }
        let orden: [Campo] = visto[.vence] != nil ? [.numero, .vence, .cvc] : [.numero, .mes, .anio, .cvc]
        return orden.compactMap { c in visto[c].map { (i: $0.i, v: valor(c, t, $0)) } }
    }

    /// La pista de un campo, de lo que contó la página (nunca trae valores).
    static func pista(_ d: [String: Any]) -> Pista {
        let s = { (k: String) -> String in String(((d[k] as? String) ?? "").prefix(160)) }
        return Pista(i: (d["i"] as? NSNumber)?.intValue ?? -1, ac: s("ac"), nombre: s("nombre"), etiqueta: s("etiqueta"),
                     max: (d["max"] as? NSNumber)?.intValue ?? 0, lista: ((d["lista"] as? [String]) ?? []).prefix(40).map { String($0.prefix(20)) })
    }

    /// La privacidad deja llenar la tarjeta con la tarjeta a la vista (o nada privado), nunca con una contraseña, un código
    /// o un captcha (eso es de Juan).
    static func puede(privada: String?) -> Bool { privada == nil || privada == "tarjeta" }

    /// Lo único que vuelve al Hub de un paso «tarjeta»: sí o no, cuántos campos, si tocó el botón de pago y el motivo.
    static let vuelve: Set<String> = ["ok", "error", "llenados", "pago_tocado", "nota"]
    static func salida(_ r: [String: Any]) -> [String: Any] {
        var o: [String: Any] = [:]
        for (k, v) in r where vuelve.contains(k) {
            if let s = v as? String { o[k] = String(s.prefix(200)) } else if v is Bool || v is NSNumber { o[k] = v }
        }
        if let e = o["error"] as? String, SesionesReglas.pareceTarjeta(e.filter { $0.isNumber || $0 == " " }) { o["error"] = "No se pudo llenar la tarjeta." }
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
  function vis(e) { try { var r = e.getBoundingClientRect(), s = getComputedStyle(e); return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none'; } catch (x) { return false; } }
  function txt(s) { return String(s == null ? '' : s).replace(/\s+/g, ' ').trim().slice(0, 160); }
  function etiqueta(e) {
    var t = [e.getAttribute('aria-label'), e.getAttribute('placeholder'), e.getAttribute('data-placeholder')];
    try { if (e.id) { var l = document.querySelector('label[for="' + CSS.escape(e.id) + '"]'); if (l) t.push(l.textContent); } } catch (x) {}
    var p = e.closest && e.closest('label'); if (p) t.push(p.textContent);
    return txt(t.filter(Boolean).join(' '));
  }
  function campos() {
    var l = todos(), out = [];
    for (var i = 0; i < l.length; i++) {
      var e = l[i];
      if (e.disabled || !vis(e) || (e.tagName === 'INPUT' && /^(hidden|checkbox|radio|submit|button|password|email|file|image|reset)$/i.test(e.type || ''))) continue;
      var o = { i: i, ac: txt(e.getAttribute('autocomplete')), nombre: txt((e.name || '') + ' ' + (e.id || '')), etiqueta: etiqueta(e), max: e.maxLength > 0 ? e.maxLength : 0 };
      if (e.tagName === 'SELECT') { o.lista = []; for (var k = 0; k < e.options.length && k < 40; k++) o.lista.push(txt(e.options[k].text).slice(0, 20)); }
      out.push(o);
    }
    return { ok: true, campos: out };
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
  function llenar(valores, pagar) {
    var l = todos(), n = 0, primero = null;
    for (var i = 0; i < valores.length; i++) {
      var e = l[valores[i].i]; if (!e) return { ok: false, error: 'La página cambió mientras llenaba la tarjeta.' };
      if (!primero) primero = e;
      if (poner(e, String(valores[i].v))) n++;
    }
    if (n < valores.length) return { ok: false, llenados: n, error: 'La página no aceptó todos los campos de la tarjeta.' };
    if (!pagar) return { ok: true, llenados: n, pago_tocado: false };
    var b = boton(primero.form || (primero.closest && primero.closest('form')));
    if (!b) return { ok: true, llenados: n, pago_tocado: false, nota: 'La tarjeta quedó llena pero no encontré el botón de pago: que lo toque Juan.' };
    b.click();
    return { ok: true, llenados: n, pago_tocado: true };
  }
  window.__almaTarjeta = function (cmd, a) {
    a = a || {};
    try {
      if (cmd === 'tarjeta_campos') return JSON.stringify(campos());
      if (cmd === 'tarjeta_llenar') return JSON.stringify(llenar(a.valores || [], a.pagar === true));
      return JSON.stringify({ ok: false, error: 'No sé hacer eso.' });
    } catch (x) { return JSON.stringify({ ok: false, error: 'La página no dejó llenar la tarjeta.' }); }
  };
})();
"""#
}
