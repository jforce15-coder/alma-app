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
        let sitio: String
        /// Los sitios que ya avisaron en esta pestaña: pasa de un aviso al siguiente.
        var vistos: R.Vistos
        /// El marco que la pidió (el formulario de entrar puede vivir en uno de otro dominio) y su dominio.
        let marco: WKFrameInfo
        let dominio: String
        /// Lo que se lee; nil, Juan ya lo quitó.
        var texto: String?
    }
    @Published private var avisos: [Aviso] = []
    /// El último toque de su dedo en cada página: solo cuándo.
    private let toques = NSMapTable<WKWebView, NSDate>.weakToStrongObjects()

    private override init() {
        super.init()
        // Ya está escribiendo: el aviso no estorba.
        NotificationCenter.default.addObserver(self, selector: #selector(escribe), name: UIResponder.keyboardWillShowNotification, object: nil)
    }
    @objc private func escribe() { avisos.filter { $0.texto != nil }.compactMap { $0.web }.forEach { quitar($0) } }

    /// Una vez por pestaña nueva: por dónde avisa la página y cuándo la toca Juan.
    static func oir(_ w: WKWebView) {
        guard !disponibles else { return }
        w.configuration.userContentController.add(shared, contentWorld: .page, name: "almaLlaveAcceso")
        w.addGestureRecognizer(DedoEnPagina { [weak w] in if let w { shared.toques.setObject(NSDate(), forKey: w) } })
    }
    /// Con los demás scripts de la página (se vuelven a poner todos juntos).
    static func poner(en uc: WKUserContentController) {
        guard !disponibles else { return }
        uc.addUserScript(WKUserScript(source: R.js, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let w = m.webView, let sitio = w.url?.host, avisa(w, sitio, m.frameInfo) else { return }
        let marco = m.frameInfo, dominio = marco.securityOrigin.host
        if marco.isMainFrame {
            if R.mismo(sitio, dominio) { mostrar(w, sitio, marco, dominio) }
            return
        }
        // Un marco: antes de decir nada, la página principal contesta si le dio permiso.
        w.evaluateJavaScript(R.jsMarcos, in: nil, in: .defaultClient) { [weak self, weak w] r in
            guard let self, let w, case .success(let lista) = r, w.url?.host == sitio,
                  R.conPermiso(lista, sitio: sitio, dominio: dominio), self.avisa(w, sitio, marco) else { return }
            self.mostrar(w, sitio, marco, dominio)
        }
    }
    private func vistos(_ w: WKWebView) -> R.Vistos { avisos.first { $0.web === w }?.vistos ?? [:] }
    private func avisa(_ w: WKWebView, _ sitio: String, _ marco: WKFrameInfo) -> Bool {
        R.avisa(principal: marco.isMainFrame, sitio: sitio, toque: toques.object(forKey: w) as Date?, vistos: vistos(w), ahora: Date())
    }
    private func mostrar(_ w: WKWebView, _ sitio: String, _ marco: WKFrameInfo, _ dominio: String) {
        let v = R.anotar(sitio, Date(), en: vistos(w))
        pestana(w)?.pidioLlaveAcceso()
        avisos.removeAll { $0.web == nil || $0.web === w }
        avisos.append(Aviso(web: w, url: w.url?.absoluteString ?? "", sitio: sitio, vistos: v, marco: marco, dominio: dominio, texto: R.frase))
    }
    /// La pestaña de Los 4 que trabaja en esa página, si hay una.
    private func pestana(_ w: WKWebView) -> PestanaAgente? { SesionesAgentes.shared.pestanas.values.first { $0.web === w } }

    /// El aviso de esa pestaña, mientras siga en la página que la pidió.
    func texto(_ w: WKWebView, _ url: String) -> String? { avisos.first { $0.web === w && $0.url == url }?.texto }
    func dominio(_ w: WKWebView) -> String { avisos.first { $0.web === w }?.dominio ?? "" }
    func quitar(_ w: WKWebView) { cambiar(w, nil) }
    private func cambiar(_ w: WKWebView, _ t: String?) {
        guard let i = avisos.firstIndex(where: { $0.web === w }) else { return }
        avisos[i].texto = t
        avisos[i].vistos = R.anotar(avisos[i].sitio, Date(), en: avisos[i].vistos)   // desde aquí, solo con un toque nuevo
    }

    /// «Ir a la contraseña», con el dedo de Juan: primero en la página; si ahí no hay por dónde, en el marco que la pidió.
    func ir(_ w: WKWebView) {
        guard let a = avisos.first(where: { $0.web === w }) else { return }
        pestana(w)?.tocoJuan()   // la página es suya: ningún agente la mueve
        let fin: (String?) -> Void = { [weak self] r in self?.cambiar(w, R.despues(r)) }
        buscar(w, nil) { [weak self] r in
            if R.despues(r) == nil || a.marco.isMainFrame { fin(r) } else { self?.buscar(w, a.marco, fin) }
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
                        VStack(alignment: .leading, spacing: 2) {
                            // Cortado por delante: el final del dominio dice de quién es.
                            Text(LlaveAccesoReglas.pide(llave.dominio(web))).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
                                .lineLimit(1).truncationMode(.head)
                            Text(texto).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 12)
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
