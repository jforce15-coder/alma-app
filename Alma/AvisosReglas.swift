import Foundation

/// Avisos que tapan lo que la pestaña quiere tocar (Juan, 13-dic-2026: «en Airbnb salen opciones como Rearrange Photos y sale
/// un pop-up y entonces ahí se queda la gente como trabado… esos pop-ups son como ads, entonces debería de darles skip… Que no
/// frene el progreso»). Cuando un toque sale tapado por un aviso, un anuncio o un recorrido de bienvenida, la pestaña lo
/// cierra sola con su botón de saltar («Skip», «Not now», la X…) y vuelve a tocar, sin esperar a Juan.
/// · Se elige SALTAR, nunca aceptar: aceptar lo que ofrece el aviso («Rearrange photos») cambiaría el anuncio o la cuenta.
/// · Nunca toca pagos, cuentas, borrar ni publicar: si el botón o el aviso hablan de eso, la pestaña no hace nada.
/// · Solo cuando el aviso tapa el elemento: un aviso abierto que no estorba se deja (puede ser lo que el agente abrió).
/// Reglas puras (Pruebas/Avisos). El JS de la pestaña (`js`) lleva estas mismas listas y la misma prueba (`cerrar`).
enum AvisosReglas {

    /// Los botones que saltan o cierran el aviso sin aceptar nada: el texto completo del botón, normalizado (`normal`).
    static let saltar: Set<String> = [
        "skip", "skip for now", "skip tour", "skip this", "not now", "maybe later", "later", "remind me later", "no thanks",
        "no thank you", "close", "close dialog", "close modal", "dismiss", "x", "×", "✕", "got it", "ok", "okay",
        "understood", "i understand",
        "saltar", "omitir", "ahora no", "mas tarde", "quizas mas tarde", "recordarme mas tarde", "no gracias", "cerrar",
        "cerrar dialogo", "entendido", "ok entendido", "de acuerdo",
    ]

    /// Lo que nunca se toca: si el botón o el aviso hablan de esto, la pestaña no hace nada (es de Juan).
    static let nunca = [
        "pay", "pagar", "pago", "payment", "buy", "comprar", "purchase", "checkout", "subscribe", "suscribirse",
        "suscribete", "sign up", "sign in", "log in", "login", "register", "registrarse", "iniciar sesion", "password",
        "contrasena", "credit card", "tarjeta", "delete", "borrar", "eliminar", "remove", "quitar", "publish", "publicar",
        "discard", "descartar", "unsaved", "sin guardar", "terms of service", "terminos y condiciones", "verify", "verificar",
    ]

    /// Un botón no es de saltar si su texto es más largo que esto.
    static let botonMax = 30
    /// Un contenedor con más texto que esto ya es la página, no el aviso.
    static let avisoMax = 2500
    /// Cuántas veces cierra un aviso y vuelve a tocar en un mismo toque (un aviso, a veces otro detrás).
    static let reintentosMax = 2
    /// Lo que espera después de cerrar el aviso, antes de volver a tocar (la página lo quita con su animación).
    static let esperaS = 0.8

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

    /// ¿La pestaña toca este botón para quitar el aviso? Solo si el botón salta o cierra, el aviso es corto y ninguno de los
    /// dos habla de pagos, cuentas, borrar ni publicar.
    static func cerrar(boton: String, aviso: String) -> Bool {
        let b = normal(boton)
        guard !b.isEmpty, b.count <= botonMax, saltar.contains(b), aviso.count <= avisoMax else { return false }
        return seguro(aviso) && !nunca.contains { tiene(b, $0) }
    }

    /// ¿El aviso se puede cerrar sin preguntarle a Juan? (también para la tecla Esc, cuando no tiene botón de saltar)
    static func seguro(_ aviso: String) -> Bool {
        guard aviso.count <= avisoMax else { return false }
        let d = normal(aviso)
        return !nunca.contains { tiene(d, $0) }
    }

    /// Lo que se suma al resultado del toque: qué aviso se cerró solo.
    static func frase(_ botones: [String]) -> String {
        let l = botones.filter { !$0.isEmpty }.map { "«" + String($0.prefix(botonMax)) + "»" }
        guard !l.isEmpty else { return "" }
        return "Cerré solo el aviso que tapaba (" + l.joined(separator: ", ") + ") y seguí."
    }

    /// Lo que se le dice al agente si el aviso no se pudo cerrar solo: ciérralo tú, sin despertar a Juan, salvo pagos o cuentas.
    static let instruccion = "Algo tapa ese elemento (un aviso, un anuncio o un banner). Si es un aviso o un anuncio, ciérralo tú sin preguntarle a Juan: toca el id_tapa si es «skip», «not now», «cerrar» o una X (salta, no aceptes lo que ofrece: cambiaría el anuncio). Si habla de pagar, entrar a la cuenta o borrar, eso es de Juan. Luego vuelve a leer_pagina."

    private static func lista(_ l: [String]) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: l)) ?? Data("[]".utf8)
        return String(data: d, encoding: .utf8) ?? "[]"
    }

    /// El JS del mundo de la app (el de las manos, nunca el de la página): window.__almaAvisos(arriba, objetivo) busca el aviso
    /// que tapa el objetivo, toca su botón de saltar (o manda Esc) y devuelve qué tocó, o '' si no tocó nada.
    static var js: String {
        """
        (function(){
          if (window.__almaAvisos) return;
          var SALTAR = \(lista(saltar.sorted())), NUNCA = \(lista(nunca)), BMAX = \(botonMax), AMAX = \(avisoMax);
          function normal(s){ return String(s || '').normalize('NFD').replace(/[\\u0300-\\u036f]/g, '').toLowerCase().replace(/[^a-z0-9×✕]+/g, ' ').trim(); }
          function tiene(t, f){ return (' ' + t + ' ').indexOf(' ' + f + ' ') >= 0; }
          function seguro(aviso){ if (String(aviso || '').length > AMAX) return false; var d = normal(aviso); return !NUNCA.some(function(f){ return tiene(d, f); }); }
          function cerrar(boton, aviso){
            var b = normal(boton);
            if (!b || b.length > BMAX || SALTAR.indexOf(b) < 0 || String(aviso || '').length > AMAX) return false;
            return seguro(aviso) && !NUNCA.some(function(f){ return tiene(b, f); });
          }
          function visible(el){ var r = el.getBoundingClientRect(); if (r.width < 4 || r.height < 4) return false; var cs = getComputedStyle(el); return cs.visibility !== 'hidden' && cs.display !== 'none' && Number(cs.opacity) > 0.05; }
          function texto(el){ return String(el.innerText || el.textContent || '').trim(); }
          function nombre(el){ return String(el.getAttribute('aria-label') || el.innerText || el.title || el.value || '').replace(/\\s+/g, ' ').trim(); }
          var DIALOGO = '[role=dialog],[role=alertdialog],[aria-modal=true],dialog[open]';
          function capa(el){
            var d = el.closest && el.closest(DIALOGO); if (d) return d;
            for (var c = el, k = 0; c && c !== document.body && k < 12; c = c.parentElement, k++) {
              var p = getComputedStyle(c).position; if (p === 'fixed' || p === 'sticky') return c;
            }
            return null;
          }
          function boton(c){
            var l = c.querySelectorAll('button,[role=button],a[aria-label],input[type=button]'), t = texto(c);
            for (var i = 0; i < l.length && i < 80; i++) { var b = l[i]; if (visible(b) && cerrar(nombre(b), t)) return b; }
            return null;
          }
          window.__almaAvisos = function (arriba, objetivo) {
            try {
              var capas = [], c0 = arriba ? capa(arriba) : null;
              if (c0) capas.push(c0);
              document.querySelectorAll(DIALOGO).forEach(function(d){ if (capas.indexOf(d) < 0 && visible(d)) capas.push(d); });
              for (var i = 0; i < capas.length; i++) {
                var c = capas[i];
                if (objetivo && (c === objetivo || c.contains(objetivo))) continue;   // el objetivo vive en el aviso: no es un estorbo
                var b = boton(c);
                if (b) { var n = nombre(b); try { b.click(); } catch (e) {} return n || 'X'; }
              }
              if (c0 && !(objetivo && c0.contains(objetivo)) && c0.matches(DIALOGO) && seguro(texto(c0))) {
                var o = { key: 'Escape', code: 'Escape', keyCode: 27, which: 27, bubbles: true, cancelable: true };
                try { c0.dispatchEvent(new KeyboardEvent('keydown', o)); document.dispatchEvent(new KeyboardEvent('keydown', o)); } catch (e) {}
                return 'Esc';
              }
            } catch (e) {}
            return '';
          };
        })();
        """
    }
}
