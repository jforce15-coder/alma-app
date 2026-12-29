import UIKit
import WebKit

/// Bloqueo de rastreadores y anuncios en el Navegador de Alma (idea de Obscura, Juan 24-nov-2026). Las reglas son puras
/// (BloqueoReglas.swift); aquí se compilan una vez como WKContentRuleList (WebKit las guarda ya compiladas) y se ponen o
/// se quitan del visor. Solo el visor principal: el panel de Alma y las páginas de Spacio AM no se tocan.
/// Ajustes → Voz y modos → «Navegador de Alma» (Hub alma/inicio.html): { accion: "bloqueo", que: "estado" | "poner" | "medir", on }
/// → AlmaBloqueo.evento({ on, listo, reglas, error, midiendo, medida }). Encendido de fábrica.
final class Bloqueo: NSObject {
    static let shared = Bloqueo()
    static let clave = "nav_bloqueo"
    static let claveMedida = "nav_bloqueo_medida"
    static let claveUltimas = "nav_bloqueo_ultimas"
    /// Sube al cambiar las listas (Alma/Recursos/Bloqueo) o la forma de las reglas: WebKit las vuelve a compilar.
    static let version = "11eb409-1"
    static let listas = ["bloqueo-rastreadores", "bloqueo-anuncios"]

    var encendido: Bool { UserDefaults.standard.object(forKey: Bloqueo.clave) as? Bool ?? true }
    private(set) var compiladas: [WKContentRuleList] = []
    private(set) var listo = false
    private var reglas = 0
    private var error: String?
    private weak var web: WKWebView?
    private var esperando: [() -> Void] = []
    private var preparando = false

    /// El visor principal (Navegador) lo llama al nacer.
    func preparar(_ web: WKWebView) {
        self.web = web
        cuandoListo { [weak self] in self?.aplicar() }
    }

    /// Compila (o encuentra ya compiladas) las dos listas; `fin` corre cuando están (o fallaron).
    func cuandoListo(_ fin: @escaping () -> Void) {
        if listo { fin(); return }
        esperando.append(fin)
        guard !preparando, let store = WKContentRuleListStore.default() else { return }
        preparando = true
        var hechas: [String: WKContentRuleList] = [:], faltan = Bloqueo.listas.count
        let terminar = { [weak self] in
            guard let self else { return }
            self.compiladas = Bloqueo.listas.compactMap { hechas[$0] }
            self.listo = true; self.preparando = false
            let e = self.esperando; self.esperando = []; e.forEach { $0() }
        }
        // Las versiones viejas compiladas se borran (ocupan espacio en el teléfono).
        store.getAvailableContentRuleListIdentifiers { ids in
            for id in ids ?? [] where id.hasPrefix("bloqueo-") && !id.hasSuffix("-" + Bloqueo.version) { store.removeContentRuleList(forIdentifier: id) { _ in } }
        }
        for n in Bloqueo.listas {
            let id = n + "-" + Bloqueo.version
            store.lookUpContentRuleList(forIdentifier: id) { [weak self] lista, _ in
                if let lista { hechas[n] = lista; faltan -= 1; if faltan == 0 { terminar() }; return }
                // Primera vez (o lista nueva): armar el JSON lejos de la pantalla y compilar (unos segundos, una sola vez).
                DispatchQueue.global(qos: .utility).async {
                    let armado = Bloqueo.json(n)
                    DispatchQueue.main.async {
                        guard let armado else {
                            self?.error = "Falta la lista " + n; faltan -= 1; if faltan == 0 { terminar() }; return
                        }
                        let (json, cuantas) = armado
                        store.compileContentRuleList(forIdentifier: id, encodedContentRuleList: json) { lista, e in
                            DispatchQueue.main.async {
                                if let lista { hechas[n] = lista; self?.reglas += cuantas } else { self?.error = "No se pudo preparar " + n + ": " + (e?.localizedDescription ?? "sin motivo") }
                                faltan -= 1; if faltan == 0 { terminar() }
                            }
                        }
                    }
                }
            }
        }
    }

    /// El JSON de WebKit de una lista del paquete de la app, y cuántas reglas trae.
    static func json(_ nombre: String) -> (String, Int)? {
        guard let u = Bundle.main.url(forResource: nombre, withExtension: "txt"), let t = try? String(contentsOf: u, encoding: .utf8) else { return nil }
        let r = BloqueoReglas.reglas(BloqueoReglas.leer(t))
        guard r.count < BloqueoReglas.maxReglas, let d = try? JSONSerialization.data(withJSONObject: r), let s = String(data: d, encoding: .utf8) else { return nil }
        return (s, r.count)
    }

    /// Pone o quita las listas del visor según el ajuste (vale desde la próxima página que se cargue).
    func aplicar() { if let web { aplicar(en: web, hacia: web.url?.host) } }

    /// Antes de cada página (Navegador, decidePolicyFor): las listas van o no según el sitio al que se va.
    func aplicar(en w: WKWebView, hacia host: String?) {
        guard listo else { return }   // al terminar de prepararse, `preparar` las pone
        let uc = w.configuration.userContentController
        let van = BloqueoReglas.activo(host: host, encendido: encendido, apagados: apagados)
        if puestas.object(forKey: uc)?.boolValue == van { return }
        compiladas.forEach { uc.remove($0) }
        if van { compiladas.forEach { uc.add($0) } }
        puestas.setObject(NSNumber(value: van), forKey: uc)
    }
    /// Qué visores las tienen puestas, para no ponerlas de nuevo en cada página.
    private let puestas = NSMapTable<WKUserContentController, NSNumber>.weakToStrongObjects()

    /// Los sitios donde Juan lo apagó (una página que se rompía). Solo en este aparato.
    static let claveApagados = "nav_bloqueo_apagados"
    var apagados: [String] { UserDefaults.standard.stringArray(forKey: Bloqueo.claveApagados) ?? [] }
    func apagar(_ si: Bool, en host: String) {
        UserDefaults.standard.set(BloqueoReglas.alternar(host, apagar: si, apagados), forKey: Bloqueo.claveApagados)
        aplicar()
    }

    func poner(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Bloqueo.clave)
        cuandoListo { [weak self] in self?.aplicar() }
    }

    var estado: [String: Any] {
        var o: [String: Any] = ["on": encendido, "listo": listo, "midiendo": medidor != nil,
                                "medida": UserDefaults.standard.string(forKey: Bloqueo.claveMedida) ?? ""]
        if reglas > 0 { o["reglas"] = reglas }
        if let error { o["error"] = error }
        return o
    }

    // MARK: - Cuánto baja la carga

    /// Las páginas que visitó Juan fuera de los sitios de trabajo (solo el inicio del sitio, en este teléfono): con ellas se mide.
    func visitada(_ u: URL?) {
        guard let u, let s = u.scheme?.lowercased(), s == "https", let h = u.host?.lowercased(), !BloqueoReglas.esDeTrabajo(h) else { return }
        let origen = "https://" + h + "/"
        var l = UserDefaults.standard.stringArray(forKey: Bloqueo.claveUltimas) ?? []
        l.removeAll { $0 == origen }; l.insert(origen, at: 0)
        UserDefaults.standard.set(Array(l.prefix(3)), forKey: Bloqueo.claveUltimas)
    }

    /// Si Juan todavía no visitó otros sitios, se mide con estos (periódicos y viajes, llenos de rastreadores).
    static let deMuestra = ["https://elpais.com/", "https://www.prensalibre.com/", "https://www.xataka.com/", "https://www.tripadvisor.es/"]

    private var medidor: Medidor?

    /// «Medir»: cada página se carga dos veces en un visor escondido y limpio (sin caché ni sesión): sin bloqueo y con
    /// bloqueo. Se compara cuántas peticiones, cuántos KB y cuánto tarda en quedarse quieta. ~1 minuto; `fin` al terminar.
    func medir(_ fin: @escaping () -> Void) {
        guard medidor == nil else { return }
        let sitios = Array(((UserDefaults.standard.stringArray(forKey: Bloqueo.claveUltimas) ?? []) + Bloqueo.deMuestra).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4))
        cuandoListo { [weak self] in
            guard let self else { return }
            let m = Medidor(sitios: sitios.compactMap(URL.init(string:)), listas: self.compiladas)
            self.medidor = m
            m.correr { [weak self] sin, con in
                let a = BloqueoReglas.ahorro(sin: sin, con: con)
                UserDefaults.standard.set(BloqueoReglas.frase(a, paginas: sin.count), forKey: Bloqueo.claveMedida)
                self?.medidor = nil
                fin()
            }
        }
    }
}

/// Carga cada sitio sin y con bloqueo en un visor escondido y anota lo que pesó (BloqueoReglas.Carga).
private final class Medidor: NSObject, WKNavigationDelegate {
    private let sitios: [URL]
    private let listas: [WKContentRuleList]
    private var sin: [BloqueoReglas.Carga] = [], con: [BloqueoReglas.Carga] = []
    private var web: WKWebView?
    private var listo: ((BloqueoReglas.Carga?) -> Void)?
    private var reloj: DispatchWorkItem?

    init(sitios: [URL], listas: [WKContentRuleList]) { self.sitios = sitios; self.listas = listas }

    func correr(_ fin: @escaping ([BloqueoReglas.Carga], [BloqueoReglas.Carga]) -> Void) {
        func paso(_ i: Int) {
            guard i < sitios.count else { quitar(); fin(sin, con); return }
            let u = sitios[i]
            cargar(u, bloqueo: false) { [weak self] a in
                self?.cargar(u, bloqueo: true) { b in
                    if let a, let b { self?.sin.append(a); self?.con.append(b) }   // solo cuentan los pares completos
                    paso(i + 1)
                }
            }
        }
        paso(0)
    }

    private static let medida = "(function(){var e=performance.getEntriesByType('resource'),u=0,kb=0;for(var i=0;i<e.length;i++){u=Math.max(u,e[i].responseEnd);kb+=(e[i].transferSize||e[i].encodedBodySize||0)}var n=performance.getEntriesByType('navigation')[0];if(n){u=Math.max(u,n.loadEventEnd||n.responseEnd);kb+=(n.transferSize||n.encodedBodySize||0)}return JSON.stringify({n:e.length+1,kb:kb/1024,u:u,ahora:performance.now()})})()"

    private func cargar(_ u: URL, bloqueo: Bool, _ fin: @escaping (BloqueoReglas.Carga?) -> Void) {
        quitar()
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()   // limpio cada vez: sin caché que favorezca a la segunda carga
        c.applicationNameForUserAgent = Navegador.firmaSafari
        c.userContentController.addUserScript(WKUserScript(source: "try{performance.setResourceTimingBufferSize(2000)}catch(e){}", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if bloqueo { listas.forEach { c.userContentController.add($0) } }
        let w = WKWebView(frame: CGRect(x: -2000, y: 0, width: 390, height: 844), configuration: c)
        w.navigationDelegate = self
        w.alpha = 0.01
        let ventana = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }
        ventana?.insertSubview(w, at: 0)
        web = w
        listo = fin
        let r = DispatchWorkItem { [weak self] in self?.tomar() }   // a los 25 s se toma lo que haya
        reloj = r
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: r)
        w.load(URLRequest(url: u, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { quieta(desde: Date()) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { terminar(nil) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { terminar(nil) }

    /// Cargada: se espera a que la red se quede quieta 1 s (o 10 s como mucho) y se toma la medida.
    private func quieta(desde: Date) {
        web?.evaluateJavaScript(Medidor.medida) { [weak self] v, _ in
            guard let self else { return }
            let o = (v as? String).flatMap { $0.data(using: .utf8) }.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let u = (o?["u"] as? NSNumber)?.doubleValue ?? 0, ahora = (o?["ahora"] as? NSNumber)?.doubleValue ?? 0
            if ahora - u < 1000 && Date().timeIntervalSince(desde) < 10 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.quieta(desde: desde) }
            } else { self.tomar(o) }
        }
    }

    private func tomar(_ o: [String: Any]? = nil) {
        guard let o else {
            web?.evaluateJavaScript(Medidor.medida) { [weak self] v, _ in
                let o = (v as? String).flatMap { $0.data(using: .utf8) }.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                self?.terminar(o.map(Medidor.carga))
            }
            return
        }
        terminar(Medidor.carga(o))
    }

    private static func carga(_ o: [String: Any]) -> BloqueoReglas.Carga {
        let n = { (k: String) in (o[k] as? NSNumber)?.doubleValue ?? 0 }
        return BloqueoReglas.Carga(peticiones: Int(n("n")), kb: n("kb"), segundos: n("u") / 1000)
    }

    private func terminar(_ c: BloqueoReglas.Carga?) {
        guard let f = listo else { return }
        listo = nil; reloj?.cancel(); reloj = nil
        f(c)
    }

    private func quitar() {
        web?.stopLoading(); web?.navigationDelegate = nil; web?.removeFromSuperview(); web = nil
    }
}
