import Foundation
import WebKit

/// La página del inicio pide lo que quedó de «Compartir» (Puente, CompartirReglas.accion): cada nota se le entrega y se borra
/// del llavero solo si contestó que ya la tiene. Si la página es de antes y no sabe, la nota espera.
@MainActor
enum NotasCompartidas {
    static func entregar(a web: WKWebView?) {
        guard let web, RuedaReglas.esHub(web.url) else { return }   // la página pudo cambiar desde que lo pidió
        for id in CompartirLlavero.pendientes() {
            guard let texto = CompartirLlavero.leer(id), let js = CompartirReglas.js(id: id, texto: texto) else { continue }
            web.evaluateJavaScript(js) { r, _ in
                if (r as? Bool) == true { CompartirLlavero.borrar(id) }
            }
        }
    }
}
