import Foundation

/// Avisos de cookies en las pestañas de agente (Juan, 13-dic-2026: el Navegador se quedó trabado en el «Accept all» de
/// Airbnb y Juan no sabía qué hacer). La pestaña acepta o cierra sola los avisos de cookies o consentimiento, sin despertar
/// a Juan. Nunca toca pagos, cuentas, términos ni permisos: eso sigue siendo de Juan.
/// Reglas puras (Pruebas/Cookies). El JS de la pestaña (`js`) lleva estas mismas listas y la misma prueba (`tocar`).
enum CookiesReglas {

    /// El diálogo es de cookies o consentimiento si su texto (normalizado) tiene una de estas.
    static let delDialogo = ["cookie", "galleta", "consent", "gdpr", "rgpd"]

    /// Los botones que aceptan o cierran el aviso: el texto completo del botón, normalizado (`normal`).
    static let aceptar: Set<String> = [
        "accept", "accept all", "accept all cookies", "accept cookies", "accept and continue", "accept and close",
        "allow all", "allow all cookies", "allow cookies", "i accept", "i agree", "agree", "agree and close",
        "agree and continue", "got it", "ok", "okay", "understood", "continue", "close", "dismiss", "x", "×", "✕",
        "aceptar", "aceptar todo", "aceptar todas", "aceptar todas las cookies", "aceptar cookies", "aceptar y continuar",
        "aceptar y cerrar", "acepto", "de acuerdo", "estoy de acuerdo", "entendido", "permitir todas", "permitir todo",
        "permitir cookies", "permitir todas las cookies", "continuar", "cerrar", "ok entendido",
    ]

    /// Lo que nunca se toca: si el botón o el diálogo hablan de esto, la pestaña no hace nada (es de Juan).
    static let nunca = [
        "pay", "pagar", "pago", "payment", "buy", "comprar", "purchase", "checkout", "subscribe", "suscribirse",
        "suscribete", "sign up", "sign in", "log in", "login", "register", "registrarse", "iniciar sesion",
        "terms of service", "terms and conditions", "terminos y condiciones", "terminos de servicio", "password",
        "contrasena", "credit card", "tarjeta", "delete", "borrar", "eliminar", "notifications", "notificaciones",
        "location", "ubicacion",
    ]

    /// Un botón no es un aviso de cookies si su texto es más largo que esto.
    static let botonMax = 40
    /// Un contenedor con más texto que esto ya es la página, no el aviso.
    static let dialogoMax = 3000

    /// Minúsculas, sin acentos, solo letras y números (y × ✕) separados por un espacio.
    static func normal(_ s: String) -> String {
        let f = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        var o = ""
        var espacio = false
        for ch in f.unicodeScalars {
            let ok = (ch.value >= 97 && ch.value <= 122) || (ch.value >= 48 && ch.value <= 57) || ch == "×" || ch == "✕"
            if ok { o.unicodeScalars.append(ch); espacio = false } else if !espacio && !o.isEmpty { o += " "; espacio = true }
        }
        return o.trimmingCharacters(in: .whitespaces)
    }

    /// ¿La frase aparece como palabras enteras? (en «discard» no hay «card»)
    static func tiene(_ texto: String, _ frase: String) -> Bool { (" " + texto + " ").contains(" " + frase + " ") }

    /// ¿La pestaña toca este botón? Solo si el botón acepta o cierra, el diálogo habla de cookies y ninguno de los dos
    /// habla de pagos, cuentas, términos ni permisos.
    static func tocar(boton: String, dialogo: String) -> Bool {
        let b = normal(boton), d = normal(String(dialogo.prefix(dialogoMax * 2)))
        guard !b.isEmpty, b.count <= botonMax, aceptar.contains(b) else { return false }
        guard dialogo.count <= dialogoMax, delDialogo.contains(where: { d.contains($0) }) else { return false }
        return !nunca.contains { tiene(b, $0) || tiene(d, $0) }
    }

    /// Cuántas veces como mucho toca por página cargada (un aviso, a veces otro detrás).
    static let toquesMax = 3
    /// Cuántos segundos mira después de cargar (los avisos aparecen tarde).
    static let mirarS = 25

    private static func lista(_ l: [String]) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: l)) ?? Data("[]".utf8)
        return String(data: d, encoding: .utf8) ?? "[]"
    }

    /// El JS de la pestaña (mundo de la app, nunca el de la página): las mismas listas y la misma prueba que `tocar`.
    static var js: String {
        """
        (function(){
          if (window.__almaCookies) return; window.__almaCookies = 1;
          var DIALOGO = \(lista(delDialogo)), ACEPTAR = \(lista(aceptar.sorted())), NUNCA = \(lista(nunca));
          var BMAX = \(botonMax), DMAX = \(dialogoMax), TMAX = \(toquesMax), MIRAR = \(mirarS) * 1000;
          function normal(s){ return String(s || '').normalize('NFD').replace(/[\\u0300-\\u036f]/g, '').toLowerCase().replace(/[^a-z0-9×✕]+/g, ' ').trim(); }
          function tiene(t, f){ return (' ' + t + ' ').indexOf(' ' + f + ' ') >= 0; }
          function tocar(boton, dialogo){
            var b = normal(boton), d = normal(String(dialogo || '').slice(0, DMAX * 2));
            if (!b || b.length > BMAX || ACEPTAR.indexOf(b) < 0) return false;
            if (String(dialogo || '').length > DMAX || !DIALOGO.some(function(w){ return d.indexOf(w) >= 0; })) return false;
            return !NUNCA.some(function(f){ return tiene(b, f) || tiene(d, f); });
          }
          function visible(el){ var r = el.getBoundingClientRect(); if (r.width < 4 || r.height < 4) return false; var cs = getComputedStyle(el); return cs.visibility !== 'hidden' && cs.display !== 'none' && Number(cs.opacity) > 0.05; }
          function texto(el){ return (el.innerText || el.textContent || el.getAttribute('aria-label') || el.value || '').trim(); }
          var toques = 0, desde = Date.now(), hechos = [];
          function mirar(){
            if (toques >= TMAX) return;
            var l = document.querySelectorAll('button, [role=button], a, input[type=button], input[type=submit]');
            for (var i = 0; i < l.length && i < 600; i++) {
              var el = l[i]; if (hechos.indexOf(el) >= 0 || !visible(el)) continue;
              var t = texto(el); if (!t || t.length > BMAX) continue;
              if (ACEPTAR.indexOf(normal(t)) < 0) continue;
              var c = el.parentElement;
              for (var k = 0; c && k < 10; k++, c = c.parentElement) {
                var ct = (c.innerText || c.textContent || '');
                if (ct.length > DMAX) break;
                if (tocar(t, ct)) { hechos.push(el); toques++; try { el.click(); } catch (e) {} return; }
              }
            }
          }
          var espera = null;
          function pronto(){ if (espera || Date.now() - desde > MIRAR) return; espera = setTimeout(function(){ espera = null; mirar(); }, 400); }
          try { new MutationObserver(pronto).observe(document.documentElement, { childList: true, subtree: true }); } catch (e) {}
          [300, 1200, 3000, 6000, 12000].forEach(function(ms){ setTimeout(mirar, ms); });
        })();
        """
    }
}
