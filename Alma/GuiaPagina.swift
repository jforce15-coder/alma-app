import SwiftUI
import WebKit

/// La guía de la página que Juan abrió para conseguir algo (GuiaPaginaReglas), en su navegador. Es suya la página: aquí nada
/// toca ni escribe; solo se dice qué buscar, se señala un momento y, si primero tuvo que entrar, se le lleva a la página justa.
final class GuiaPagina: ObservableObject {
    static let shared = GuiaPagina()
    private typealias R = GuiaPaginaReglas
    @Published private(set) var guia: GuiaPaginaReglas.Guia?
    /// La página pidió entrar y todavía no se llega a la de la guía.
    private var pidio = false
    private var senalada = ""
    private var tarea: DispatchWorkItem?

    /// Desde el Hub (Puente, «guia»). Otra guía reemplaza a la de antes.
    func poner(_ d: [String: Any]) {
        tarea?.cancel()
        pidio = false; senalada = ""
        guia = R.guia(d, ahora: Date())
    }
    func quitar() { tarea?.cancel(); guia = nil; pidio = false }

    /// Cambió algo en la página: se mira un momento después, cuando ya se dibujó.
    func cambio(_ nav: Navegador) {
        guard let g = guia else { return }
        let url = nav.direccion
        if let p = nav.privada, [.clave, .codigo, .captcha].contains(p) { pidio = true }
        // Si entró y cayó justo en la página de la guía, se sabe de una vez: aunque siga adelante enseguida, no se le devuelve.
        else if nav.privada == nil { pidio = R.tras(pidio: pidio, EntrarReglas.Ahora(url: url, cargando: true), meta: nil, guia: g.url).pidio }
        mirar(nav, en: nav.web, url: url, desde: Date(), va: 0)
    }
    private func mirar(_ nav: Navegador, en w: WKWebView, url: String, desde: Date, va: Int) {
        tarea?.cancel()
        guard va < R.intentos, !nav.enInicio, nav.privada == nil, nav.noAbrio == nil, R.seVe(guia, en: url, ahora: Date()) else { return }
        let t = DispatchWorkItem { [weak self, weak nav, weak w] in
            guard let self, let nav, let w, let g = self.guia, nav.web === w, nav.direccion == url, nav.privada == nil, !nav.enInicio else { return }
            let escribe = w.scrollView.subviews.contains { $0.isFirstResponder }
            let x = EntrarReglas.Ahora(url: url, cargando: nav.cargando, quieta: Date().timeIntervalSince(desde), teclado: escribe, ocupada: w.scrollView.isDragging)
            let r = GuiaPaginaReglas.tras(pidio: self.pidio, x, meta: DelicadoReglas.enRuta(g.url) == nil ? g.url : nil, guia: g.url)
            self.pidio = r.pidio
            if let u = r.lleva {
                nav.abrir(texto: u)
                return
            }
            if !nav.cargando, !escribe, self.senalada != url { self.senalar(g.nombre, w, url) }
            if self.pidio || self.senalada != url { self.mirar(nav, en: w, url: url, desde: desde, va: va + 1) }
        }
        tarea = t
        DispatchQueue.main.asyncAfter(deadline: .now() + R.cada, execute: t)
    }
    /// La misma pieza que señala en las pestañas de Los 4 (EnfoqueReglas). Si no hay uno solo que se llame así, no se señala nada.
    private func senalar(_ nombre: String, _ w: WKWebView, _ url: String) {
        w.evaluateJavaScript(EnfoqueReglas.script + "\n;" + EnfoqueReglas.senalar(nombre), in: nil, in: .defaultClient) { [weak self, weak w] r in
            DispatchQueue.main.async {
                guard case .success(let v) = r, (v as? NSNumber)?.intValue == 1 else { return }
                self?.senalada = url
                DispatchQueue.main.asyncAfter(deadline: .now() + EnfoqueReglas.senalaDura) { w?.evaluateJavaScript(EnfoqueReglas.js(.soltar), in: nil, in: .defaultClient, completionHandler: nil) }
            }
        }
    }
}

/// Arriba de la página, con la misma pieza de «Te toca a ti»: la frase corta y, al tocarla, todo.
struct GuiaPaginaCapa: View {
    @ObservedObject var nav: Navegador
    /// Hay otro aviso en ese lugar (la llave de acceso que aquí no funciona): la guía espera a que se vaya.
    var calla = false
    @ObservedObject private var g = GuiaPagina.shared
    private var estado: [String] { [nav.direccion, nav.privada?.rawValue ?? "", nav.cargando ? "1" : "", nav.noAbrio == nil ? "" : "no"] }   // una página que no abrió lo dice ella: la guía espera
    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.allowsHitTesting(false)   // siempre hay vista: así se entera de lo que cambia en la página
            if let x = g.guia, nav.privada == nil, nav.tocaTuya == nil, nav.noAbrio == nil, !calla, GuiaPaginaReglas.seVe(x, en: nav.direccion, ahora: Date()) {
                AvisoTeToca(boton: x.que, explica: x.detalle) { g.quitar() }
            }
        }
        .onChange(of: estado) { _, _ in g.cambio(nav) }
        .onChange(of: g.guia) { _, _ in g.cambio(nav) }
    }
}
