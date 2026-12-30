import Foundation

/// La única lista de nombres de los campos de una tarjeta (Hub Decisión 071). La usan las tres cosas que tienen que estar de
/// acuerdo: llenar (TarjetaReglas.campo), detectar que hay una tarjeta a la vista (Navegador.jsPrivada) y no leer ni escribir
/// ahí (ManosAlma.sensible). Con una lista para cada una, «cc_number» se llenaba y no se detectaba. Un nombre nuevo va aquí.
/// Los patrones se comparan con el texto sin tildes, en minúsculas y con los separadores (_ - . espacio) hechos un espacio.
enum TarjetaCampos {
    /// Las «…_duda» solo cuentan si la página también pide el número: «security code» o «expira» sueltos pueden ser de otra cosa.
    static let lista = #"""
{
  "numero": "card ?num|\\bcc ?num|ccnum|card ?no\\b|\\bcc ?no\\b|numero (de )?(la )?tarjeta|tarjeta ?num",
  "cvc": "cvc|cvv|csc|cvn|codigo de seguridad",
  "cvc_duda": "security ?code|card ?code",
  "vence": "\\bcc ?exp|ccexp|card ?exp|fecha de vencimiento",
  "vence_duda": "expir|exp ?date|vencim|caducidad|mm ?/ ?(yy|aa)|valid ?thru",
  "mes_duda": "exp(ir(y|ation))? ?month|mes de (venc|exp)|(cc|card) ?month",
  "anio_duda": "exp(ir(y|ation))? ?year|ano de (venc|exp)|(cc|card) ?year"
}
"""#

    /// Números y códigos que no son los de tu tarjeta de pago (de regalo, de socio, de identidad, un cupón): ahí nunca se llena.
    /// Para detectar y tapar siguen contando como privados: solo cierran la escritura (TarjetaReglas.campo).
    static let fuera = "regalo|gift|socio|miembro|member|membres|loyalty|lealtad|fidelidad|reward|recompensa|puntos|identi(dad|ty|ficacion)|cupon|coupon|voucher"
    /// ¿El texto (ya normal) habla de una de esas?
    static func ajeno(_ t: String) -> Bool { t.range(of: fuera, options: .regularExpression) != nil }

    private static let patrones: [String: String] = (try? JSONSerialization.jsonObject(with: Data(lista.utf8)) as? [String: String]) ?? [:]

    static func normal(_ s: String) -> String {
        s.folding(options: .diacriticInsensitive, locale: nil).lowercased()
            .replacingOccurrences(of: #"[\s_\-.]+"#, with: " ", options: .regularExpression)
    }
    /// ¿El texto (ya normal) nombra ese campo? Con y sin «_duda».
    static func es(_ que: String, _ t: String) -> Bool {
        [que, que + "_duda"].contains { k in patrones[k].map { t.range(of: $0, options: .regularExpression) != nil } ?? false }
    }

    /// Lo mismo en la página: `__almaCampoTarjeta(campo)` dice sí o no, sin leer su valor. Va antes de quien lo usa.
    static let js = "(function(){ if (typeof window.__almaCampoTarjeta === 'function') return; var N = " + lista + ";\n" + jsCampo

    static let jsCampo = #"""
  var R = {}; for (var k in N) R[k] = new RegExp(N[k]);
  function normal(s) { return String(s == null ? '' : s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[\s_\-.]+/g, ' '); }
  function pista(e) {
    var l = ''; try { if (e.labels && e.labels[0]) l = e.labels[0].textContent; } catch (x) {}
    return normal([e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.getAttribute('data-placeholder'), l].join(' '));
  }
  function ac(e) { return (e.getAttribute('autocomplete') || '').toLowerCase(); }
  function pideNumero() {
    var l = document.querySelectorAll('input');
    for (var i = 0; i < l.length; i++) if (/cc-number/.test(ac(l[i])) || R.numero.test(pista(l[i]))) return true;
    return false;
  }
  window.__almaCampoTarjeta = function (e) {
    if (/(^|\s)cc-(number|csc|exp)/.test(ac(e))) return true;
    var t = pista(e);
    if (R.numero.test(t) || R.cvc.test(t) || R.vence.test(t)) return true;
    return (R.cvc_duda.test(t) || R.vence_duda.test(t) || R.mes_duda.test(t) || R.anio_duda.test(t)) && pideNumero();
  };
})();
"""#
}
