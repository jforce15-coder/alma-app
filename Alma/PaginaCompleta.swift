import SwiftUI
import UIKit
import WebKit

/// Una página del Hub a pantalla completa, sin barras (Hub: Decisión 065, Núcleo común). Nació dentro de la pantalla Sala
/// (SalaVista.swift, Juan 15-dic-2026) y salió a su archivo el 16-dic-2026 para que también la use la Cáscara de Jam Studio
/// (JamStudio/): un solo WKWebView para la Sala de la app, el App Clip de la Sala y las apps aparte que son una página del Hub.
///   · Aquí no hay reglas: qué dirección entra, quién recibe la cámara o el micrófono y qué mensajes valen lo dice quien la usa
///     (SalaReglas, JamReglas) con PaginaCompleta.Reglas. Este archivo solo es la plomería.
///   · Video y audio en la página, sin pantalla completa de iOS y sin toque previo. La página dibuja debajo de la isla
///     (viewport-fit=cover). alert(), confirm() y prompt() salen como avisos de iOS (Avisos.swift).
///   · Con reglas de contenido (Reglas.contenido), la página no se abre hasta que WebKit las tiene puestas: lo que no está en
///     la lista no se carga. Si WebKit no las acepta, no se abre nada (Estado.fallo).
///   · Al cerrar suelta la cámara y el micrófono (carga una página vacía).
/// La usan SalaVista.swift (la app y el App Clip), JamStudio/JamStudioApp.swift y XboxVista.swift (Entretenimiento, con su user
/// script y pantalla completa). Solo WebKit, UIKit y Avisos.swift.
struct PaginaCompleta: UIViewRepresentable {
    /// Qué hacer con una navegación: se queda en la pantalla, se abre fuera (Safari u otra app), no se abre o se abre otra
    /// dirección en su lugar (ir: la nueva URL corregida de Xbox, XboxReglas).
    enum Paso: Equatable { case sigue, fuera, nada, ir(URL) }
    /// Cómo va la página: cargando, ya cargó o no se pudo abrir.
    enum Estado: Equatable { case cargando, lista, fallo }

    /// Las reglas de contenido de WebKit (WKContentRuleList) con su nombre: lo que la página puede cargar y lo que no.
    struct Contenido {
        let id: String
        let json: String
    }

    /// Lo que decide quien usa la pantalla (todo sale de sus reglas puras: SalaReglas, JamReglas).
    struct Reglas {
        /// Lo que se agrega al agente del navegador: así la página sabe dónde está.
        var agente: String
        /// El nombre del mensaje que la página le manda a la app (window.webkit.messageHandlers.<nombre>); nil = ninguno.
        var mensajes: String? = nil
        /// El único dominio del que se aceptan mensajes (y solo del marco principal).
        var dominio: String
        /// Qué hacer con cada navegación (la dirección y si es el marco principal).
        var navegacion: (URL?, Bool) -> Paso
        /// target="_blank" y window.open: fuera de la pantalla (Safari u otra app) o nada.
        var abreVentanasFuera = true
        /// ¿Se le da la cámara o el micrófono? (protocolo y dominio de quien pide, si es el marco principal y qué pide)
        var concedeMedios: (String, String, Bool, WKMediaCaptureType) -> Bool
        /// El teclado del prompt() de la página.
        var tecladoDePregunta: UIKeyboardType = .default
        /// Reglas de contenido: con ellas, la página no se abre hasta tenerlas puestas.
        var contenido: Contenido? = nil
        /// Código que corre al empezar cada página del marco principal (el user script de Xbox, ya envuelto por quien lo usa
        /// para que solo corra en sus direcciones: XboxReglas.envolver). Vacío = ninguno.
        var scripts: [String] = []
        /// Un video o juego de la página puede ponerse a pantalla completa (Xbox).
        var pantallaCompleta = false
    }

    let direccion: URL
    let reglas: Reglas
    /// Lo que la página manda por Reglas.mensajes (ya revisado: marco principal y dominio).
    var alMensaje: (Any) -> Void = { _ in }
    /// Cómo va la carga (para mostrar «no se pudo abrir»).
    var alEstado: (Estado) -> Void = { _ in }

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    func makeUIView(context: Context) -> WKWebView {
        let conf = WKWebViewConfiguration()
        conf.allowsInlineMediaPlayback = true
        conf.mediaTypesRequiringUserActionForPlayback = []
        conf.applicationNameForUserAgent = reglas.agente
        if reglas.pantallaCompleta { conf.preferences.isElementFullscreenEnabled = true }
        for js in reglas.scripts { conf.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        if let nombre = reglas.mensajes { conf.userContentController.add(Puente(context.coordinator), name: nombre) }
        let web = WKWebView(frame: .zero, configuration: conf)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never   // la página dibuja debajo de la isla (viewport-fit=cover)
        web.scrollView.bounces = false
        web.allowsBackForwardNavigationGestures = false
        context.coordinator.abrir(web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) { context.coordinator.padre = self }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinador) {
        if let nombre = coordinator.padre.reglas.mensajes {
            web.configuration.userContentController.removeScriptMessageHandler(forName: nombre)
        }
        web.stopLoading()
        web.loadHTMLString("", baseURL: nil)   // suelta la cámara y el micrófono al cerrar
    }

    /// El puente débil: WKUserContentController retiene a quien recibe los mensajes.
    final class Puente: NSObject, WKScriptMessageHandler {
        weak var c: Coordinador?
        init(_ c: Coordinador) { self.c = c }
        func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { c?.recibir(m) }
    }

    @MainActor final class Coordinador: NSObject, WKNavigationDelegate, WKUIDelegate {
        var padre: PaginaCompleta
        init(_ p: PaginaCompleta) { padre = p }

        /// Carga la página. Con reglas de contenido, primero se las pone a WebKit; si no las acepta, no se abre nada.
        func abrir(_ web: WKWebView) {
            guard let contenido = padre.reglas.contenido else {
                web.load(URLRequest(url: padre.direccion))
                return
            }
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: contenido.id, encodedContentRuleList: contenido.json) { lista, _ in
                DispatchQueue.main.async { [weak self, weak web] in
                    guard let self, let web else { return }
                    guard let lista else { self.padre.alEstado(.fallo); return }
                    web.configuration.userContentController.add(lista)
                    web.load(URLRequest(url: self.padre.direccion))
                }
            }
        }

        func recibir(_ m: WKScriptMessage) {
            guard m.frameInfo.isMainFrame, m.frameInfo.securityOrigin.host.lowercased() == padre.reglas.dominio else { return }
            padre.alMensaje(m.body)
        }

        func webView(_ webView: WKWebView, decidePolicyFor accion: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            switch padre.reglas.navegacion(accion.request.url, accion.targetFrame?.isMainFrame ?? true) {
            case .sigue: decisionHandler(.allow)
            case .fuera:
                if let u = accion.request.url { UIApplication.shared.open(u) }
                decisionHandler(.cancel)
            case .nada: decisionHandler(.cancel)
            case .ir(let otra):
                decisionHandler(.cancel)
                webView.load(URLRequest(url: otra))
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { padre.alEstado(.lista) }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }   // otra carga la reemplazó: no es un fallo
            padre.alEstado(.fallo)
        }

        /// target="_blank" y window.open: fuera de la pantalla, en Safari u otra app (o nada, si las reglas no lo dejan).
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for accion: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if padre.reglas.abreVentanasFuera, let u = accion.request.url { UIApplication.shared.open(u) }
            return nil
        }

        func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            if type != .microphone, !Avisos.pideCamara(webView) { decisionHandler(.deny); return }   // la Cámara de Alma tiene el turno
            decisionHandler(padre.reglas.concedeMedios(origin.protocol, origin.host, frame.isMainFrame, type) ? .grant : .deny)
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            Avisos.alerta(message, completionHandler)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            Avisos.confirmar(message, completionHandler)
        }

        /// prompt() de la página (la Sala pide así el enlace de Canva): sin esto, WKWebView devuelve nil y no pasa nada.
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            guard let raiz = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { completionHandler(nil); return }
            var arriba = raiz; while let p = arriba.presentedViewController { arriba = p }
            let teclado = padre.reglas.tecladoDePregunta
            let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText; $0.keyboardType = teclado }
            a.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in completionHandler(nil) })
            a.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
            arriba.present(a, animated: true)
        }
    }
}
