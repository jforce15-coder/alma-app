import SwiftUI
import UIKit
import WebKit

/// La pantalla Sala (Juan, 15-dic-2026: «que se vea en pantalla completa»): la Sala de Alma del Hub a pantalla completa, sin
/// barras ni hora (las reglas: SalaReglas.swift). La abre ContentView con .abrirSala: alma://sala?s=…, el Compartir de iOS
/// (alma://abrir?u=…) o una página de la app que va a hub.spacioam.com/sala (Navegador.decidir).
///   · La página sabe que está aquí por el agente («AlmaSala»): sin la hora, la isla de Alma crece con la nota adentro encima
///     de la isla del iPhone (Decisión 061 del Hub) y «Salir» le avisa a la app por «sala», que cierra la pantalla.
///   · Video y audio en la página, sin pantalla completa de iOS y sin toque previo; cámara y micrófono solo para la Sala del Hub.
///   · En la entrada (antes de unirse) hay un botón chico para cerrar; en la llamada no se ve nada de la app.
extension Notification.Name {
    /// Abre la pantalla Sala; userInfo["url"] es la dirección de la Sala (SalaReglas.desdeEnlace).
    static let abrirSala = Notification.Name("alma.sala.abrir")
}

struct SalaVista: View {
    let direccion: URL
    @Environment(\.dismiss) private var cerrar
    @State private var enLlamada = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x0D / 255).ignoresSafeArea()
            SalaWeb(direccion: direccion, enLlamada: $enLlamada) { cerrar() }
                .ignoresSafeArea()
            if !enLlamada {
                Button { cerrar() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .accessibilityLabel("Cerrar la Sala")
                .padding(.leading, 16)
                .padding(.top, 8)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: enLlamada)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

private struct SalaWeb: UIViewRepresentable {
    let direccion: URL
    @Binding var enLlamada: Bool
    let alSalir: () -> Void

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    func makeUIView(context: Context) -> WKWebView {
        let conf = WKWebViewConfiguration()
        conf.allowsInlineMediaPlayback = true
        conf.mediaTypesRequiringUserActionForPlayback = []
        conf.applicationNameForUserAgent = SalaReglas.agente
        conf.userContentController.add(Puente(context.coordinator), name: SalaReglas.mensajes)
        let web = WKWebView(frame: .zero, configuration: conf)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never   // la página dibuja debajo de la isla (viewport-fit=cover)
        web.scrollView.bounces = false
        web.allowsBackForwardNavigationGestures = false
        web.load(URLRequest(url: direccion))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) { context.coordinator.padre = self }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinador) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: SalaReglas.mensajes)
        web.stopLoading()
        web.loadHTMLString("", baseURL: nil)   // suelta la cámara y el micrófono al cerrar
    }

    /// El puente débil: WKUserContentController retiene a quien recibe los mensajes.
    final class Puente: NSObject, WKScriptMessageHandler {
        weak var c: Coordinador?
        init(_ c: Coordinador) { self.c = c }
        func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { c?.recibir(m) }
    }

    final class Coordinador: NSObject, WKNavigationDelegate, WKUIDelegate {
        var padre: SalaWeb
        init(_ p: SalaWeb) { padre = p }

        func recibir(_ m: WKScriptMessage) {
            guard m.frameInfo.isMainFrame, m.frameInfo.securityOrigin.host.lowercased() == SalaReglas.dominio else { return }
            switch SalaReglas.mensaje(m.body) {
            case .salir: padre.alSalir()
            case .entrada: padre.enLlamada = false
            case .enLlamada: padre.enLlamada = true
            case .otro: break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor accion: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            switch SalaReglas.navegacion(accion.request.url, principal: accion.targetFrame?.isMainFrame ?? true) {
            case .sigue: decisionHandler(.allow)
            case .fuera:
                if let u = accion.request.url { UIApplication.shared.open(u) }
                decisionHandler(.cancel)
            }
        }

        /// target="_blank" y window.open: fuera de la Sala, en Safari u otra app.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for accion: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let u = accion.request.url { UIApplication.shared.open(u) }
            return nil
        }

        func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(SalaReglas.concedeMedios(protocolo: origin.protocol, host: origin.host, principal: frame.isMainFrame) ? .grant : .deny)
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            Avisos.alerta(message, completionHandler)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            Avisos.confirmar(message, completionHandler)
        }

        /// La Sala pide el enlace de Canva con prompt(): sin esto, WKWebView devuelve nil y no pasa nada.
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            guard let raiz = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { completionHandler(nil); return }
            var arriba = raiz; while let p = arriba.presentedViewController { arriba = p }
            let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText; $0.keyboardType = .URL }
            a.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in completionHandler(nil) })
            a.addAction(UIAlertAction(title: "Aceptar", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
            arriba.present(a, animated: true)
        }
    }
}
