import SwiftUI
import UIKit
import WebKit

/// El motor de Find by ALMA: WebKit con la misma sesión que guardaría Safari (data store por defecto) y las reglas del
/// Navegador de Alma (Núcleo común). Las decisiones viven en FindReglas, NavegadorReglas, PestanasReglas y SitioSeguroReglas;
/// aquí solo se conectan con WebKit.
///   · Apple (navegador por defecto): abre la dirección pedida tal cual, sin desviarla ni meterle código a la página. Por
///     eso no hay userscripts, ni puente, ni nada que la página no traiga.
///   · Un sitio no seguro no se abre sin el sí de la persona (SitioSeguroReglas.preguntar; Hub Decisión 097). El sí dura
///     mientras la app sigue abierta.
///   · Las miniaturas de las pestañas, solo en memoria. Lo que se guarda: las direcciones de las pestañas y los 4 números.
final class FindNavegador: NSObject, ObservableObject {
    final class Pestana: Identifiable {
        let id = UUID()
        let web: WKWebView
        fileprivate(set) var pendiente: URL?
        init(web: WKWebView, pendiente: URL? = nil) { self.web = web; self.pendiente = pendiente }
        var url: String { (web.url ?? pendiente)?.absoluteString ?? "" }
        var nombre: String { NavegadorReglas.nombrePestana(titulo: web.title ?? "", url: url) }
        var enBlanco: Bool { web.url == nil && pendiente == nil }
    }

    /// El aviso de un sitio no seguro, a pantalla completa (la misma pantalla del Navegador de Alma: PaginaNoSeguraVista).
    struct Aviso: Identifiable {
        let id = UUID()
        let juicio: SitioSeguroReglas.Juicio
        let url: URL
        weak var web: WKWebView?
    }

    @Published private(set) var pestanas: [Pestana] = []
    @Published private(set) var actual = 0
    @Published private(set) var titulo = ""
    @Published private(set) var direccion = ""
    @Published private(set) var progreso: Double = 0
    @Published private(set) var cargando = false
    @Published private(set) var puedeAtras = false
    @Published private(set) var puedeAdelante = false
    @Published private(set) var fotos: [UUID: UIImage] = [:]
    @Published var verPestanas = false
    @Published var aviso: Aviso?
    /// La barra pide el teclado (pestaña nueva en blanco).
    @Published var pedirTeclado = false

    private var permitidos = Set<String>()
    private var observaciones: [NSKeyValueObservation] = []
    private(set) var medidas: FindReglas.Medidas

    private static let clavePestanas = "find_pestanas"
    private static let claveActual = "find_actual"
    private static let claveMedidas = "find_medidas"

    var pestana: Pestana? { pestanas.indices.contains(actual) ? pestanas[actual] : nil }
    var web: WKWebView? { pestana?.web }
    var enBlanco: Bool { pestana?.enBlanco ?? true }

    override init() {
        if let d = UserDefaults.standard.data(forKey: FindNavegador.claveMedidas),
           let m = try? JSONDecoder().decode(FindReglas.Medidas.self, from: d) {
            medidas = m
        } else {
            medidas = FindReglas.Medidas()
        }
        super.init()
        let guardadas = FindReglas.paraGuardar(UserDefaults.standard.stringArray(forKey: FindNavegador.clavePestanas) ?? [])
        pestanas = guardadas.compactMap(URL.init(string:)).map { Pestana(web: hacerWeb(), pendiente: $0) }
        if pestanas.isEmpty { pestanas = [Pestana(web: hacerWeb())] }
        let a = UserDefaults.standard.integer(forKey: FindNavegador.claveActual)
        irA(pestanas.indices.contains(a) ? a : pestanas.count - 1)
    }

    // MARK: - Las páginas

    private static func configuracion() -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        c.allowsInlineMediaPlayback = true
        c.defaultWebpagePreferences.preferredContentMode = .mobile
        return c
    }

    private func hacerWeb(_ c: WKWebViewConfiguration = FindNavegador.configuracion()) -> WKWebView {
        let w = WKWebView(frame: .zero, configuration: c)
        w.allowsBackForwardNavigationGestures = true
        w.allowsLinkPreview = true
        w.navigationDelegate = self
        w.uiDelegate = self
        return w
    }

    /// Lo que se escribe en la barra: una dirección o una búsqueda (FindReglas.destino). Las búsquedas se cuentan.
    func abrir(texto: String) {
        guard let u = FindReglas.destino(texto) else { return }
        if FindReglas.esBusqueda(texto) { contar { FindReglas.busco($0, hoy: $1) } }
        cargar(u)
    }

    func cargar(_ u: URL) {
        guard let p = pestana else { return }
        p.pendiente = nil
        p.web.load(URLRequest(url: u))
        leer()
    }

    /// Un enlace que llega de otra app (navegador por defecto): una pestaña nueva, directo a su dirección. Si ya no caben,
    /// va en la pestaña de ahora.
    func abrirEntrante(_ u: URL) {
        guard let destino = FindReglas.entrante(u) else { return }
        if pestana?.enBlanco == true { cargar(destino); return }
        if pestanas.count < FindReglas.tope { nueva(cargando: destino) } else { cargar(destino) }
    }

    func atras() { web?.goBack() }
    func adelante() { web?.goForward() }
    func recargar() { web?.reload() }
    func parar() { web?.stopLoading() }

    // MARK: - Pestañas

    func nueva(cargando u: URL? = nil) {
        guard pestanas.count < FindReglas.tope else { return }
        fotografiar()
        let p = Pestana(web: hacerWeb())
        pestanas.append(p)
        irA(pestanas.count - 1)
        if let u { cargar(u) } else { pedirTeclado = true }
        guardar()
    }

    func irA(_ i: Int) {
        guard pestanas.indices.contains(i) else { return }
        if i != actual { fotografiar() }
        actual = i
        let p = pestanas[i]
        if let u = p.pendiente, p.web.url == nil { p.pendiente = nil; p.web.load(URLRequest(url: u)) }
        atar(p.web)
        leer()
        UserDefaults.standard.set(i, forKey: FindNavegador.claveActual)
    }

    func ir(_ s: PestanasReglas.Soltar) {
        switch s {
        case .quedarse: break
        case .ir(let i): irA(i)
        case .nueva: nueva()
        }
    }

    func cerrar(_ id: UUID) {
        guard let i = pestanas.firstIndex(where: { $0.id == id }) else { return }
        let siguiente = FindReglas.alCerrar(i, cuantas: pestanas.count)
        let p = pestanas.remove(at: i)
        p.web.stopLoading()
        fotos[p.id] = nil
        if let s = siguiente {
            actual = -1
            irA(s)
        } else {
            pestanas = [Pestana(web: hacerWeb())]
            actual = -1
            irA(0)
        }
        guardar()
    }

    /// La miniatura de la pestaña a la vista, para la cuadrícula. Solo en memoria.
    func fotografiar() {
        guard let p = pestana, p.web.url != nil, p.web.bounds.width > 0 else { return }
        let id = p.id
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = 360
        p.web.takeSnapshot(with: c) { [weak self] img, _ in
            guard let img else { return }
            DispatchQueue.main.async { self?.fotos[id] = img }
        }
    }

    private func guardar() {
        UserDefaults.standard.set(FindReglas.paraGuardar(pestanas.map(\.url)), forKey: FindNavegador.clavePestanas)
        UserDefaults.standard.set(actual, forKey: FindNavegador.claveActual)
    }

    // MARK: - Lo que se ve de la pestaña a la vista

    private func atar(_ w: WKWebView) {
        observaciones = [
            w.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in self?.leer() },
            w.observe(\.isLoading, options: [.new]) { [weak self] _, _ in self?.leer() },
            w.observe(\.url, options: [.new]) { [weak self] _, _ in self?.leer(); self?.guardar() },
            w.observe(\.title, options: [.new]) { [weak self] _, _ in self?.leer() },
            w.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in self?.leer() },
            w.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in self?.leer() },
        ]
    }

    private func leer() {
        let hacer = { [weak self] in
            guard let self, let p = self.pestana else { return }
            self.titulo = p.nombre
            self.direccion = p.url
            self.progreso = p.web.estimatedProgress
            self.cargando = p.web.isLoading
            self.puedeAtras = p.web.canGoBack
            self.puedeAdelante = p.web.canGoForward
        }
        if Thread.isMainThread { hacer() } else { DispatchQueue.main.async(execute: hacer) }
    }

    // MARK: - Los 4 números

    /// La app pasó a primer plano: cuenta el día y pregunta a iOS si es el navegador por defecto (iOS 18.2 o más nuevo).
    func alActivar() {
        var porDefecto: Bool?
        if #available(iOS 18.2, *) { porDefecto = try? UIApplication.shared.isDefault(.webBrowser) }
        contar { m, hoy in
            var n = FindReglas.abrio(m, hoy: hoy)
            if let porDefecto { n.porDefecto = porDefecto }
            return n
        }
    }

    private func contar(_ cambio: (FindReglas.Medidas, String) -> FindReglas.Medidas) {
        medidas = cambio(medidas, FindReglas.dia(Date()))
        if let d = try? JSONEncoder().encode(medidas) { UserDefaults.standard.set(d, forKey: FindNavegador.claveMedidas) }
    }

    // MARK: - Sitio no seguro

    func volverDelAviso() {
        aviso = nil
    }

    func entrarDelAviso() {
        guard let a = aviso else { return }
        permitidos.insert(a.juicio.sitio)
        aviso = nil
        a.web?.load(URLRequest(url: a.url))
    }
}

extension FindNavegador: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = action.request.url else { decisionHandler(.allow); return }
        let esquema = u.scheme ?? ""
        let principal = action.targetFrame?.isMainFrame ?? true
        if !NavegadorReglas.esWeb(esquema) {
            // Otra app (llamar, Mensajes, WhatsApp, el mapa…): solo si la persona tocó el enlace (FindReglas.abreApp).
            if FindReglas.abreApp(esquema: esquema, tocado: action.navigationType == .linkActivated) {
                UIApplication.shared.open(u)
            }
            decisionHandler(.cancel); return
        }
        // La pestaña entera solo va a http, https o en blanco: una data: o blob: no tiene sitio y saltaría el aviso.
        if principal, !FindReglas.principalPermitido(u) { decisionHandler(.cancel); return }
        if principal,
           let j = SitioSeguroReglas.preguntar(u.absoluteString, permitidos: permitidos) {
            decisionHandler(.cancel)
            DispatchQueue.main.async { [weak self] in self?.aviso = Aviso(juicio: j, url: u, web: webView) }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === web { leer() }
    }
}

extension FindNavegador: WKUIDelegate {
    /// Un enlace que pide ventana nueva (target=_blank, window.open tocado): una pestaña nueva, como Safari. Si ya no caben,
    /// se abre en la misma.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard pestanas.count < FindReglas.tope else {
            if let u = action.request.url { webView.load(URLRequest(url: u)) }
            return nil
        }
        fotografiar()
        let w = hacerWeb(configuration)
        pestanas.append(Pestana(web: w))
        irA(pestanas.count - 1)
        guardar()
        return w
    }

    func webViewDidClose(_ webView: WKWebView) {
        if let p = pestanas.first(where: { $0.web === webView }) { cerrar(p.id) }
    }
}
