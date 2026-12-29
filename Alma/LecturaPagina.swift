import UIKit
import WebKit

/// Dos ideas de Obscura para las Manos de Alma (Juan 24-nov-2026, «Navegador B»), sin nada de su modo «stealth»:
///  · Leer la página en vez de capturarla: con tres toques a la roca, si el texto basta (NavegadorReglas.bastaTexto), Alma
///    recibe la lectura de la página (texto principal tipo Readability, botones, enlaces y formularios con su número) al
///    momento, sin mandar una foto a la IA. Con fotos, mapas o videos llenando la pantalla, va la captura como antes.
///  · Esperar a que la página esté de verdad lista antes de actuar (NavegadorReglas.lista): red quieta 500 ms, DOM quieto y
///    sin ruedas de «cargando» a la vista, con un tope. Se usa antes de tocar o escribir (modo control), al abrir y después de
///    actuar. El vigía (jsVigia) corre en el mundo de la app desde que empieza la página: la página no lo ve ni lo cambia, y
///    no toca fetch ni XHR de la página (solo mira las peticiones que terminan y los nodos que cambian).
/// Respeta la pausa de privacidad (nada se lee con una contraseña, un código, una tarjeta o un captcha a la vista) y el tope
/// por sitio (solo cuenta lo que actúa; leer no).
enum LecturaPagina {
    /// Al empezar cada página (WKContentWorld.defaultClient): cuándo terminó la última petición y cuándo cambió el DOM.
    /// Probado en un navegador de verdad: Pruebas/Navegador/pagina.mjs.
    static let jsVigia = #"""
(function(){
  if (window.__almaVigia) return;
  var v = { red: performance.now(), dom: performance.now() };
  window.__almaVigia = v;
  try { new PerformanceObserver(function () { v.red = performance.now(); }).observe({ type: 'resource' }); } catch (x) {}
  function mirar() {
    try {
      new MutationObserver(function (ms) {
        for (var i = 0; i < ms.length; i++) {
          var m = ms[i], n = m.addedNodes[0] || m.removedNodes[0];
          if (n && n.id === '__alma_senal') continue;   /* la marca de Alma no cuenta */
          if (m.addedNodes.length || m.removedNodes.length) { v.dom = performance.now(); return; }
        }
      }).observe(document.documentElement || document, { childList: true, subtree: true });
    } catch (x) {}
  }
  mirar();
})();
"""#

    /// Lo que Alma recibe de la pantalla en vez de la captura (máximo ~3 500 letras).
    static func textoParaAlma(_ r: [String: Any]) -> String {
        var t = ""
        let r = Direcciones.salida(r)   // antes de cortar
        let titulo = r["titulo"] as? String ?? "", url = r["url"] as? String ?? ""
        t += "Página: «" + titulo + "» (" + url + ")."
        if let b = r["bajado"] as? String { t += " Bajada al " + b + "." }
        if let x = r["texto"] as? String, !x.isEmpty { t += "\nTEXTO PRINCIPAL:\n" + String(x.prefix(1800)) }
        if let e = r["elementos"] as? [String], !e.isEmpty {
            t += "\nBOTONES, ENLACES Y CAMPOS (número · tipo · nombre; usa el número con senalar o tocar):\n" + e.prefix(40).joined(separator: "\n")
        }
        if let fs = r["formularios"] as? [[String: Any]], !fs.isEmpty {
            t += "\nFORMULARIOS:"
            for f in fs.prefix(4) {
                let campos = (f["campos"] as? [String] ?? []).joined(separator: "; ")
                t += "\n· " + (f["nombre"] as? String ?? "Formulario") + ": " + campos + ((f["enviar"] as? String).map { " → botón " + $0 } ?? "")
            }
        }
        return String(t.prefix(3500))
    }
}

extension ManosAlma {
    /// Tres toques a la roca: la lectura de la página si basta el texto; nil si no (va la captura) o si hay pausa de privacidad.
    func lecturaPantalla(_ fin: @escaping (String?) -> Void) {
        guard let nav, nav.privada == nil, !nav.enInicio else { fin(nil); return }
        js("leer", ["para": "", "medir": true]) { r in
            guard let r, r["te_toca"] == nil, r["error"] == nil, let m = r["medida"] as? [String: Any] else { fin(nil); return }
            let n = { (k: String) in (m[k] as? NSNumber)?.doubleValue ?? 0 }
            let l = NavegadorReglas.Lectura(caracteres: Int(n("caracteres")), elementos: Int(n("elementos")), medios: Int(n("medios")), pantalla: n("pantalla"))
            fin(NavegadorReglas.bastaTexto(l) ? LecturaPagina.textoParaAlma(r) : nil)
        }
    }

    /// Espera a que la página esté lista (o al tope). `minimo`: lo que se espera antes de empezar a mirar (después de tocar,
    /// la página tarda un instante en reaccionar).
    func esperarLista(tope: TimeInterval, minimo: TimeInterval = 0, _ fin: @escaping (NavegadorReglas.EstadoLista) -> Void) {
        let desde = Date()
        func mirar() {
            js("medir", [:]) { [weak self] r in
                guard let self else { return }
                let n = { (k: String, d: Double) in (r?[k] as? NSNumber)?.doubleValue ?? d }
                let m = NavegadorReglas.Medida(cargando: self.nav?.web.isLoading ?? false, estado: r?["estado"] as? String ?? "complete",
                                               red: n("red", 10_000), dom: n("dom", 10_000), ruedas: Int(n("ruedas", 0)))
                let pasado = Date().timeIntervalSince(desde)
                let e = r == nil && pasado < tope ? NavegadorReglas.EstadoLista.esperar : NavegadorReglas.lista(m, pasado: pasado, tope: tope)
                if e == .esperar { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { mirar() } } else { fin(e) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + minimo) { mirar() }
    }

    /// Si la página no llegó a estar lista, la respuesta lo dice (Alma revisa el resultado en vez de suponerlo).
    static func conNota(_ r: String, _ e: NavegadorReglas.EstadoLista) -> String {
        guard case .tope(let porque) = e, let d = r.data(using: .utf8), var o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return r }
        o["pagina_lista"] = false
        o["nota_pagina"] = "Esperé y la página no terminó de estar lista (" + porque + "). Revisa el resultado con leer_pagina antes de seguir."
        return json(o)
    }
}
