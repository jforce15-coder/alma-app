import Combine
import SwiftUI
import UIKit
import WebKit

/// El Giro sin cortes (GiroReglas.swift; Hub, Decisión 037 (docs/decisiones/037-giro-sin-cortes.md)): lo que la página del
/// Hub le dijo a la app (que sabe girar sola y el color del cielo de la fase) y el aviso de «listo» de cada giro.
final class GiroPagina: ObservableObject {
    static let shared = GiroPagina()
    /// El color del cielo de la fase (lo manda la página); el último que dijo, guardado para la próxima vez.
    @Published private(set) var cielo: UIColor?
    /// La dirección de la página que dijo «sabe» y la vista web en la que vive.
    private var sabeURL: String?
    private weak var sabeWeb: WKWebView?
    /// Sube cada vez que una página dice «sabe» (el controlador vuelve a pintar su fondo).
    @Published private(set) var avisos = 0
    private var listo: (() -> Void)?

    private init() {
        if let c = UserDefaults.standard.string(forKey: GiroReglas.claveCielo) { cielo = GiroPagina.color(c) }
    }

    static func color(_ s: String) -> UIColor? {
        guard let c = GiroReglas.rgb(s) else { return nil }
        return UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
    }

    /// { accion: "giro", que: "sabe" | "cielo" | "listo" } (Puente.swift)
    func recibir(_ d: [String: Any], de web: WKWebView?) {
        switch GiroReglas.mensaje(d) {
        case .sabe(let c):
            sabeWeb = web; sabeURL = web?.url?.absoluteString
            if let c { ponerCielo(c) }
            avisos += 1
        case .cielo(let c): ponerCielo(c)
        case .listo: let f = listo; listo = nil; f?()
        case .nada: break
        }
    }

    private func ponerCielo(_ c: String) {
        guard let u = GiroPagina.color(c) else { return }
        UserDefaults.standard.set(c, forKey: GiroReglas.claveCielo)
        cielo = u
    }

    /// ¿Esta vista web muestra la página que sabe girar sola?
    func sabe(_ web: WKWebView) -> Bool { sabeWeb === web && GiroReglas.misma(sabeURL, web.url?.absoluteString) }

    /// Lo que hace la app cuando la página avisa «listo» (uno a la vez: el giro de ahora).
    func alListo(_ f: (() -> Void)?) { listo = f }
}

/// El WKWebView del navegador dentro de SwiftUI, en su controlador: así la app sabe ANTES de que iOS gire
/// (viewWillTransition) y puede hacer el Giro sin cortes. La página a la vista: con pestañas, la página cambia; la caja se
/// queda y solo se cambia lo que lleva dentro (las páginas de las otras pestañas siguen vivas, fuera de la pantalla).
struct WebVista: UIViewControllerRepresentable {
    let web: WKWebView
    /// El ancho que la página le deja a la línea de los Pasos del pedido (0: ninguna).
    var cede: CGFloat = 0
    func makeUIViewController(context: Context) -> GiroControlador { let c = GiroControlador(web: web); c.ceder(cede); return c }
    func updateUIViewController(_ c: GiroControlador, context: Context) { c.poner(web); c.ceder(cede) }
}

final class GiroControlador: UIViewController {
    private(set) var web: WKWebView
    private var cubierta: UIView?
    private var cielo: AnyCancellable?
    private static weak var aLaVista: GiroControlador?

    /// Una página que estaba en la ventana de Los 4 (la pestaña prestada, PrestamoReglas) vuelve aquí, si es la que Juan
    /// tiene abierta y el navegador está en la pantalla.
    @discardableResult
    static func devolver(_ w: WKWebView) -> Bool {
        guard let c = aLaVista, c.web === w, c.viewIfLoaded?.window != nil else { return false }
        if w.superview is CasaDeWeb { w.removeFromSuperview() }
        c.poner(w)
        return true
    }

    init(web: WKWebView) { self.web = web; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }   // solo se crea desde WebVista

    override func viewDidLoad() {
        super.viewDidLoad()
        GiroControlador.aLaVista = self
        poner(web)
        // El fondo de la vista y de la página es el cielo de la fase (nunca lila ni blanco detrás de lo que no se pintó).
        cielo = GiroPagina.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.pintarFondo() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        poner(web)   // al cerrar otra pantalla: la página pudo trabajar fuera de aquí
    }

    func poner(_ w: WKWebView) {
        guard isViewLoaded else { web = w; return }
        if w.superview is CasaDeWeb, w.window != nil { web = w; return }   // se ve en la ventana de Los 4: ella la devuelve
        if view.subviews.first(where: { $0 is WKWebView }) === w { pintarFondo(); return }
        // El reproductor de la página la tiene a pantalla completa (VideoCompleto): iOS la saca de aquí y la devuelve al salir.
        if w === web, w.fullscreenState != .notInFullscreen { return }
        view.subviews.filter { $0 is WKWebView }.forEach { $0.removeFromSuperview() }
        web = w
        w.transform = .identity
        w.frame = view.bounds
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(w, at: 0)
        acomodar()
        pintarFondo()
    }

    /// La página le cede el ancho a los Pasos del pedido (PasosPedidoReglas.pagina): cambia su marco, nunca se recarga.
    private var cedido: CGFloat = 0
    func ceder(_ x: CGFloat) {
        guard x != cedido else { return }
        cedido = x
        guard isViewLoaded else { return }
        if UIAccessibility.isReduceMotionEnabled || view.window == nil { acomodar(); return }
        UIViewPropertyAnimator(duration: 0.34, controlPoint1: CGPoint(x: 0.32, y: 0.72), controlPoint2: CGPoint(x: 0, y: 1)) { self.acomodar() }.startAnimation()
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); if cedido > 0 { acomodar() } }
    private func acomodar() {
        guard web.superview === view else { return }
        let b = view.bounds, orilla = view.safeAreaInsets.right
        guard cedido > 0, b.width > 0 else {
            if web.transform != .identity { web.transform = .identity }
            if web.frame != b { web.frame = b }
            web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            return
        }
        let m = PasosPedidoReglas.pagina(ancho: Double(b.width - orilla), alto: Double(b.height), linea: Double(cedido))
        web.autoresizingMask = []
        web.transform = CGAffineTransform(scaleX: CGFloat(m.escala), y: CGFloat(m.escala))
        web.bounds.size = CGSize(width: CGFloat(m.ancho), height: CGFloat(m.alto))
        web.center = CGPoint(x: b.minX + CGFloat(m.ancho * m.escala / 2), y: b.minY + CGFloat(m.alto * m.escala / 2))
    }

    private func pintarFondo() {
        guard isViewLoaded else { return }
        let c = GiroPagina.shared.sabe(web) ? GiroPagina.shared.cielo : nil
        view.backgroundColor = c ?? UIColor(named: "Fondo")
        // La página de Spacio AM que gira sola: lo de debajo de la página es su cielo. Otra página: lo suyo (nil).
        web.underPageBackgroundColor = c
        web.scrollView.backgroundColor = c
    }

    override func viewWillTransition(to size: CGSize, with c: UIViewControllerTransitionCoordinator) {
        let t = c.targetTransform
        let vuelta = GiroReglas.vuelta(a: Double(t.a), b: Double(t.b))
        let sabe = GiroPagina.shared.sabe(web)
        pintarFondo()
        quitarCubierta(ya: true)   // la de un giro anterior, si quedaba: nunca dos ni dentro de la foto
        guard GiroReglas.quien(paginaSabe: sabe, vuelta: vuelta) == .pagina, let ventana = view.window,
              let foto = view.snapshotView(afterScreenUpdates: false) else {
            super.viewWillTransition(to: size, with: c)
            return
        }
        // 1. la página guarda dónde está cada cosa y sabe la vuelta de verdad
        web.evaluateJavaScript(GiroReglas.jsAviso(vuelta: vuelta, ancho: size.width, alto: size.height))
        // 2. la cubierta: la última imagen, quieta en el vidrio, sobre el cielo
        let antes = ventana.bounds.size, centro = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        let despues = vuelta == 90 || vuelta == 270 ? CGSize(width: antes.height, height: antes.width) : antes
        let cub = UIView(frame: view.bounds)
        cub.isUserInteractionEnabled = false
        cub.backgroundColor = GiroPagina.shared.cielo ?? view.backgroundColor
        cub.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        foto.bounds = CGRect(origin: .zero, size: view.bounds.size)
        cub.addSubview(foto)
        view.addSubview(cub)
        cubierta = cub
        GiroPagina.shared.alListo { [weak self, weak cub] in if let cub, self?.cubierta === cub { self?.quitarCubierta() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + GiroReglas.esperaPagina) { [weak self, weak cub] in
            if let cub, self?.cubierta === cub { self?.quitarCubierta() }
        }
        // 3. iOS cambia en un solo cuadro: sin su animación (la foto girando con el fondo detrás). Se vuelve a encender al terminar.
        UIView.setAnimationsEnabled(false)
        super.viewWillTransition(to: size, with: c)
        c.animate(alongsideTransition: { [weak self] _ in
            guard let self else { return }
            let p = GiroReglas.centroCubierta(x: Double(centro.x), y: Double(centro.y), antes: (Double(antes.width), Double(antes.height)),
                                              despues: (Double(despues.width), Double(despues.height)), vuelta: vuelta)
            foto.center = self.view.convert(CGPoint(x: p.x, y: p.y), from: nil)
            foto.transform = CGAffineTransform(rotationAngle: CGFloat(GiroReglas.giroCubierta(vuelta)))
        }, completion: { _ in
            UIView.setAnimationsEnabled(true)
        })
    }

    /// 4. la cubierta se va con un fundido corto (la página ya está moviéndose debajo)
    private func quitarCubierta(ya: Bool = false) {
        guard let cub = cubierta else { return }
        // todavía dentro del cambio de iOS (las animaciones apagadas): el fundido, en la vuelta siguiente
        if !ya && !UIView.areAnimationsEnabled { DispatchQueue.main.async { [weak self] in self?.quitarCubierta() }; return }
        cubierta = nil
        if ya || UIAccessibility.isReduceMotionEnabled { cub.removeFromSuperview(); return }
        UIView.animate(withDuration: GiroReglas.fundido, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: { cub.alpha = 0 },
                       completion: { _ in cub.removeFromSuperview() })
    }
}
