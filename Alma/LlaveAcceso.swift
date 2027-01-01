import Combine
import SwiftUI
import WebKit

/// Las llaves de acceso en las páginas del Navegador de Alma y de Los 4: las esconde mientras la app no pueda usarlas y, si una
/// página insiste, enseña el aviso de esa pestaña. Aquí solo está el cable con WebKit; toda decisión es de
/// LlaveAccesoReglas.Pestana, con su prueba.
final class LlaveAcceso: NSObject, ObservableObject, WKScriptMessageHandler {
    static let shared = LlaveAcceso()
    typealias R = LlaveAccesoReglas
    /// Se avisa a mano: un toque de Juan no vuelve a dibujar nada.
    let objectWillChange = ObservableObjectPublisher()

    static let disponibles = R.disponibles(esquemas: (Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? [])
        .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] })

    private final class Caja {
        var pestana = R.Pestana()
        /// El marco que sacó el aviso: ahí se busca el campo si en la página no está.
        var marco: WKFrameInfo?
    }
    private let cajas = NSMapTable<WKWebView, Caja>.weakToStrongObjects()

    private override init() {
        super.init()
        // Ya está escribiendo: el aviso no estorba.
        NotificationCenter.default.addObserver(self, selector: #selector(escribe), name: UIResponder.keyboardWillShowNotification, object: nil)
    }
    @objc private func escribe() { (cajas.keyEnumerator().allObjects as? [WKWebView] ?? []).filter { caja($0).pestana.aviso?.texto != nil }.forEach { quitar($0) } }

    /// Una vez por pestaña nueva: por dónde avisa la página y cuándo la toca Juan.
    static func oir(_ w: WKWebView) {
        guard !disponibles else { return }
        w.configuration.userContentController.add(shared, contentWorld: .page, name: "almaLlaveAcceso")
        w.addGestureRecognizer(DedoEnPagina { [weak w] in if let w { shared.caja(w).pestana.toco() } })
    }
    /// Con los demás scripts de la página (se vuelven a poner todos juntos).
    static func poner(en uc: WKUserContentController) {
        guard !disponibles else { return }
        uc.addUserScript(WKUserScript(source: R.js, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    private func caja(_ w: WKWebView) -> Caja {
        if let c = cajas.object(forKey: w) { return c }
        let c = Caja()
        cajas.setObject(c, forKey: w)
        return c
    }

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        if let w = m.webView { pide(w, m.frameInfo, nil) }
    }
    private func pide(_ w: WKWebView, _ marco: WKFrameInfo, _ permiso: R.Permiso?) {
        let c = caja(w)
        switch c.pestana.pide(R.Marco(principal: marco.isMainFrame, dominio: marco.securityOrigin.host), en: w.url, permiso: permiso) {
        case .nada: break
        case .pregunta(let sitio):
            w.evaluateJavaScript(R.jsMarcos, in: nil, in: .defaultClient) { [weak self, weak w] r in
                if let self, let w, case .success(let lista) = r { self.pide(w, marco, R.Permiso(sitio: sitio, lista: lista)) }
            }
        case .avisa:
            c.marco = marco
            pestana(w)?.pidioLlaveAcceso()
            objectWillChange.send()
        }
    }
    /// La pestaña de Los 4 que trabaja en esa página, si hay una.
    private func pestana(_ w: WKWebView) -> PestanaAgente? { SesionesAgentes.shared.pestanas.values.first { $0.web === w } }

    func texto(_ w: WKWebView, _ url: String) -> String? { cajas.object(forKey: w)?.pestana.texto(en: url) }
    func quien(_ w: WKWebView) -> [String] { cajas.object(forKey: w)?.pestana.quien ?? [] }
    func quitar(_ w: WKWebView) { if let a = caja(w).pestana.aviso { deja(w, nil, a) } }
    private func deja(_ w: WKWebView, _ t: String?, _ a: R.Aviso) {
        objectWillChange.send()
        caja(w).pestana.deja(t, de: a)
    }

    /// «Ir a la contraseña», con el dedo de Juan: donde dice Aviso.donde, en ese orden.
    func ir(_ w: WKWebView) {
        let c = caja(w)
        guard let a = c.pestana.aviso, let marco = c.marco else { return }
        pestana(w)?.tocoJuan()   // la página es suya: ningún agente la mueve
        buscar(w, marco, a, a.donde)
    }
    private func buscar(_ w: WKWebView, _ marco: WKFrameInfo, _ a: R.Aviso, _ lugares: [R.Busca]) {
        guard let b = lugares.first, caja(w).pestana.sigue(a) else { return }
        w.evaluateJavaScript(R.ir(b.dominio), in: b.enMarco ? marco : nil, in: .defaultClient) { [weak self] r in
            var dijo: String?
            if case .success(let v) = r { dijo = v as? String }
            let queda = R.despues(dijo), faltan = Array(lugares.dropFirst())
            if queda == nil || faltan.isEmpty { self?.deja(w, queda, a) } else { self?.buscar(w, marco, a, faltan) }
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
                            ForEach(llave.quien(web), id: \.self) { q in
                                Text(q).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave).lineLimit(1).truncationMode(.head)
                            }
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
