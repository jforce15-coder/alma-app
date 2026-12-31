import SwiftUI
import WebKit

/// Las llaves de acceso en las páginas del Navegador de Alma y de Los 4: las esconde mientras la app no pueda usarlas y, si una
/// página insiste, guarda el aviso de esa pestaña. Las reglas y por qué: LlaveAccesoReglas.
final class LlaveAcceso: NSObject, ObservableObject, WKScriptMessageHandler {
    static let shared = LlaveAcceso()
    typealias R = LlaveAccesoReglas

    static let disponibles = R.disponibles(esquemas: (Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? [])
        .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] })

    private struct Aviso {
        weak var web: WKWebView?
        let url: String
        let hora: Date
        /// El marco que la pidió: el formulario de entrar puede vivir en uno de otro dominio.
        let marco: WKFrameInfo
        /// Lo que se lee; nil, Juan ya lo quitó.
        var texto: String?
    }
    @Published private var avisos: [Aviso] = []

    private override init() {
        super.init()
        // Ya está escribiendo: el aviso no estorba.
        NotificationCenter.default.addObserver(self, selector: #selector(escribe), name: UIResponder.keyboardWillShowNotification, object: nil)
    }
    @objc private func escribe() { if avisos.contains(where: { $0.texto != nil }) { for i in avisos.indices { avisos[i].texto = nil } } }

    /// Una vez por página nueva: por dónde avisa.
    static func oir(_ uc: WKUserContentController) {
        guard !disponibles else { return }
        uc.add(shared, contentWorld: .page, name: "almaLlaveAcceso")
    }
    /// Con los demás scripts de la página (se vuelven a poner todos juntos).
    static func poner(en uc: WKUserContentController) {
        guard !disponibles else { return }
        uc.addUserScript(WKUserScript(source: R.js, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let w = m.webView, let url = w.url?.absoluteString, let tocado = R.tocado(m.body) else { return }
        SesionesAgentes.shared.pestanas.values.first { $0.web === w }?.pidioLlaveAcceso()
        let antes = avisos.first { $0.web === w }.map { (url: $0.url, hora: $0.hora) }
        guard R.avisa(tocado: tocado, principal: m.frameInfo.isMainFrame, url: url, antes: antes, ahora: Date()) else { return }
        avisos.removeAll { $0.web == nil || $0.web === w }
        avisos.append(Aviso(web: w, url: url, hora: Date(), marco: m.frameInfo, texto: R.frase))
    }

    /// El aviso de esa pestaña, mientras siga en la página que la pidió.
    func texto(_ w: WKWebView, _ url: String) -> String? { avisos.first { $0.web === w && $0.url == url }?.texto }
    func quitar(_ w: WKWebView) { cambiar(w, nil) }
    private func cambiar(_ w: WKWebView, _ t: String?) {
        if let i = avisos.firstIndex(where: { $0.web === w }) { avisos[i].texto = t }
    }

    /// «Ir a la contraseña»: primero en el marco que la pidió; si ahí no hay por dónde, en la página.
    func ir(_ w: WKWebView) {
        guard let a = avisos.first(where: { $0.web === w }) else { return }
        let fin: (String?) -> Void = { [weak self] r in self?.cambiar(w, R.despues(r)) }
        buscar(w, a.marco) { [weak self] r in
            if R.despues(r) == nil || a.marco.isMainFrame { fin(r) } else { self?.buscar(w, nil, fin) }
        }
    }
    private func buscar(_ w: WKWebView, _ marco: WKFrameInfo?, _ fin: @escaping (String?) -> Void) {
        w.evaluateJavaScript(R.jsIr, in: marco, in: .defaultClient) { r in
            if case .success(let v) = r { fin(v as? String) } else { fin(nil) }
        }
    }
}

/// El aviso, arriba de la página. Sin nada que decir no pinta nada.
struct AvisoLlaveAcceso: View {
    let web: WKWebView
    let url: String
    @ObservedObject private var llave = LlaveAcceso.shared
    private var relleno: UInt32 { TemaReglas.rellenoConLetra(TemaReglas.coral) }

    var body: some View {
        if let texto = llave.texto(web, url) {
            AvisoTema { t in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 4) {
                        Text(texto).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal)
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                        Spacer(minLength: 0)
                        Button { llave.quitar(web) } label: {
                            Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.suave)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Cerrar el aviso")
                    }
                    if texto == LlaveAccesoReglas.frase {
                        Button { llave.ir(web) } label: {
                            Text(LlaveAccesoReglas.boton).font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                                .foregroundStyle(Tema.color(TemaReglas.tintaSobre(relleno)))
                                .padding(.horizontal, 16).frame(minHeight: 44)
                                .background(Capsule().fill(Tema.color(relleno))).contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 14).padding(.trailing, 2).padding(.bottom, 12)
            }
            .shadow(color: .black.opacity(0.15), radius: 12, y: 5)
            .frame(maxWidth: 380)
            .padding(.horizontal, 12)
            .onAppear { UIAccessibility.post(notification: .announcement, argument: texto) }
            .onChange(of: texto) { _, n in UIAccessibility.post(notification: .announcement, argument: n) }
        }
    }
}
