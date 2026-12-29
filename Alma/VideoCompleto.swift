import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// Un video a pantalla completa en el navegador (VideoCompletoReglas): lo que dice la página que se ve, qué barras están a la vista y
/// cuándo se van. ContentView esconde y acomoda; aquí no se toca la página.
final class VideoCompleto: ObservableObject {
    static let shared = VideoCompleto()
    typealias R = VideoCompletoReglas

    /// Corre el video principal de la página que se ve.
    @Published private(set) var corre = false
    /// La página admite pantalla completa (R.admite).
    @Published private(set) var admite = false
    /// «Navega con la voz» está en uso: su botón y lo que oye se quedan a la vista.
    @Published private(set) var voz = false
    /// Las barras que la persona trajo con las orillas.
    @Published private(set) var arriba = false
    @Published private(set) var abajo = false
    @Published private(set) var aviso = false
    /// Un marco de adentro pide una contraseña, un código o una tarjeta.
    @Published private(set) var clave = false
    /// El teclado está abierto en la página: también cuando el campo vive en un componente cerrado, que el script no ve.
    @Published private(set) var teclado = false
    /// El detector de privacidad ya habló de esta página (Navegador.vio).
    private(set) var mirada = false

    private var marcos = R.Marcos()
    private var letrero = R.Aviso()
    /// La página que se ve (Navegador.atar).
    private weak var web: WKWebView?
    private var lugar = false, puesto = false, tocada = false
    private var vigia: DispatchWorkItem?, pausa: DispatchWorkItem?, seVaArriba: DispatchWorkItem?, seVaAbajo: DispatchWorkItem?, seVaAviso: DispatchWorkItem?

    /// ¿Puede un video quedarse con la pantalla ahora? `lugar` lo dice ContentView.
    func permiso(_ lugar: Bool) -> Bool { R.permiso(lugar: lugar, admite: admite, clave: clave, voz: voz, teclado: teclado) }

    private init() {
        let nc = NotificationCenter.default
        for n in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.abrioTeclado() }
        }
        nc.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            if let self, self.teclado { self.teclado = false }
        }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.olvidar() }
    }
    private func abrioTeclado() {
        guard !teclado, let web, web.scrollView.subviews.contains(where: { $0.isFirstResponder }) else { return }
        teclado = true; parar(); revisar(web)
    }

    // MARK: Lo que dice la página

    func dijo(_ cuerpo: Any, _ w: WKWebView) {
        guard w === web, let (id, m) = R.leer(cuerpo) else { return }
        marcos.dice(id, m, ya)
        decidir()
    }
    /// La persona puso el dedo en la página (DedoEnPagina; un clic de JavaScript no pasa por ahí).
    func toco(_ w: WKWebView) {
        guard w === web, !tocada else { return }
        tocada = true; decidir()
    }

    private func decidir() {
        vigia?.cancel(); vigia = nil
        marcos.vencen(ya)
        if clave != marcos.clave { clave = marcos.clave; if let web { revisar(web) } }
        guard let web, web.bounds.width > 0 else { parar(); return }
        switch R.pide(marcos.lista, tocada: tocada, escala: Double(web.scrollView.zoomScale), ancho: Double(web.bounds.width), alto: Double(web.bounds.height), ya: corre) {
        case .video:
            pausa?.cancel(); pausa = nil
            if !corre { corre = true }
        case .volver: parar()
        case .nada:
            if corre, pausa == nil { pausa = luego(R.gracia) { [weak self] in self?.parar() } }
        }
        // La página se quedó callada (se trabó, o se fue el marco del video): las barras vuelven solas.
        if !marcos.lista.isEmpty { vigia = luego(R.vence + 0.1) { [weak self] in self?.decidir() } }
    }
    private func parar() { pausa?.cancel(); pausa = nil; if corre { corre = false } }
    private var ya: Double { ProcessInfo.processInfo.systemUptime }

    /// Otra dirección en la misma página, o la app se fue al fondo: se vuelve a mirar.
    func olvidar() {
        marcos = R.Marcos(); vigia?.cancel(); vigia = nil; parar()
        if clave { clave = false }
    }
    /// Otra página u otra pestaña: falta que el detector la vea y que la persona la toque, y el aviso sale otra vez.
    func pagina(_ w: WKWebView) {
        olvidar(); web = w
        mirada = false; tocada = false; letrero = R.Aviso(); admitir(false)
    }
    func miro() { mirada = true }
    func admitir(_ si: Bool) {
        if admite != si { admite = si }
        if !si, let web { revisar(web) }
    }
    func usaVoz(_ si: Bool) { if voz != si { voz = si } }

    // MARK: Las barras

    /// Las barras se escondieron (true) o volvieron.
    func cambio(_ si: Bool) {
        guard si != puesto else { return }
        puesto = si
        esconder(.arriba); esconder(.abajo)
        seVaAviso?.cancel(); if aviso { aviso = false }
        guard si else { letrero.termina(ya); return }
        guard letrero.empieza(ya) else { return }
        aviso = true
        seVaAviso = luego(R.avisoDura) { [weak self] in
            guard let self else { return }
            self.letrero.termina(self.ya); self.aviso = false
        }
    }
    /// Un toque, un deslizar o el puntero en una orilla: su barra sale y empieza a contar otra vez.
    func traer(_ b: R.Borde) {
        guard puesto else { return }
        letrero.trajoBarra(); seVaAviso?.cancel(); if aviso { aviso = false }
        switch b {
        case .arriba:
            if !arriba { arriba = true }
            seVaArriba?.cancel(); seVaArriba = luego(R.seVan) { [weak self] in self?.esconder(.arriba) }
        case .abajo:
            if !abajo { abajo = true }
            seVaAbajo?.cancel(); seVaAbajo = luego(R.seVan) { [weak self] in self?.esconder(.abajo) }
        }
    }
    private func esconder(_ b: R.Borde) {
        switch b {
        case .arriba: seVaArriba?.cancel(); seVaArriba = nil; if arriba { arriba = false }
        case .abajo: seVaAbajo?.cancel(); seVaAbajo = nil; if abajo { abajo = false }
        }
    }

    // MARK: La pantalla completa que pide la página (el botón de su reproductor)

    /// ContentView dice si ahora se puede. Si deja de poderse (una llamada de Alma, Los 4, algo privado), la página sale de ahí.
    func permitir(_ si: Bool) { lugar = si; if let web { revisar(web) } }
    /// Cualquier pestaña, también una de atrás (Navegador.preparar).
    func revisar(_ w: WKWebView) {
        guard w.fullscreenState == .enteringFullscreen || w.fullscreenState == .inFullscreen,
              R.cierra(permiso: permiso(lugar), aLaVista: w === web, prestada: SesionesAgentes.shared.esPrestada(w)) else { return }
        w.closeAllMediaPresentations(completionHandler: nil)
    }

    private func luego(_ s: Double, _ hacer: @escaping () -> Void) -> DispatchWorkItem {
        let i = DispatchWorkItem(block: hacer)
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: i)
        return i
    }
}

// MARK: - En la pantalla

/// Una barra que se va por su orilla y vuelve; sigue viva (su menú abierto no se cierra). Con «reducir movimiento», sin viaje.
struct BarraDelVideo: ViewModifier {
    let escondida: Bool
    let borde: VideoCompletoReglas.Borde
    let alto: CGFloat
    let quieto: Bool
    func body(content: Content) -> some View {
        content
            .offset(y: escondida && !quieto ? (borde == .arriba ? -alto : alto) : 0)
            .opacity(escondida ? 0 : 1)
            .allowsHitTesting(!escondida)
            .accessibilityHidden(escondida)
    }
}

/// Lo que se agrega a la pantalla mientras corre el video: las orillas, el aviso de cómo volver y el movimiento de las barras.
struct PantallaDelVideo: ViewModifier {
    @ObservedObject private var video = VideoCompleto.shared
    let activo: Bool
    /// La pantalla está libre (también para la pantalla completa que pide la página).
    let lugar: Bool
    let sitio: String
    let quieto: Bool
    let seguraArriba: CGFloat, seguraAbajo: CGFloat
    /// Lo que mide cada barra a la vista, con su zona segura.
    let barraArriba: CGFloat, barraAbajo: CGFloat

    private typealias R = VideoCompletoReglas

    func body(content: Content) -> some View {
        content
            .overlay {
                if activo {
                    OrillasDelVideo(zona: zona) { video.traer($0) }
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                }
            }
            .overlay { if activo && video.aviso { letrero } }
            // Mientras dura, el primer deslizar desde arriba o desde abajo trae la barra; el segundo es el de iOS.
            .defersSystemGestures(on: activo ? .vertical : [])
            .animation(curva, value: activo)
            .animation(curva, value: video.arriba)
            .animation(curva, value: video.abajo)
            .animation(.easeOut(duration: 0.2), value: video.aviso)
            .onChange(of: activo) { _, si in video.cambio(si) }
            .onChange(of: lugar, initial: true) { _, si in video.permitir(si) }
            .onReceive(NavegadorVoz.shared.$fase) { video.usaVoz($0 != .quieta) }
    }

    /// La misma curva de la isla y de los Pasos del pedido.
    private var curva: Animation? { quieto ? nil : .timingCurve(0.32, 0.72, 0, 1, duration: 0.34) }

    private func zona(_ y: CGFloat, _ alto: CGFloat) -> R.Borde? {
        R.borde(y: Double(y), alto: Double(alto), arriba: R.franja(segura: Double(seguraArriba)), abajo: R.franja(segura: Double(seguraAbajo)),
                barraArriba: video.arriba ? Double(barraArriba) : 0, barraAbajo: video.abajo ? Double(barraAbajo) : 0)
    }

    /// Lo dice la app, con el nombre del sitio: una página no puede quedarse la pantalla sin que se note cómo salir.
    private var letrero: some View {
        AvisoTema(forma: .capsula) { t in
            Text(R.aviso(sitio))
                .font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(t.principal).lineLimit(4).multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 10)
        }
        .frame(maxWidth: 420).padding(.horizontal, 20).padding(.top, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

/// Mira los toques y el puntero en las orillas sin quedarse con ninguno: el reproductor los recibe igual.
private struct OrillasDelVideo: UIViewRepresentable {
    let zona: (CGFloat, CGFloat) -> VideoCompletoReglas.Borde?
    let traer: (VideoCompletoReglas.Borde) -> Void
    func makeUIView(context: Context) -> OrillasVista { let v = OrillasVista(); v.zona = zona; v.traer = traer; return v }
    func updateUIView(_ v: OrillasVista, context: Context) { v.zona = zona; v.traer = traer }
}

private final class OrillasVista: UIView, UIGestureRecognizerDelegate {
    var zona: ((CGFloat, CGFloat) -> VideoCompletoReglas.Borde?)?
    var traer: ((VideoCompletoReglas.Borde) -> Void)?
    private lazy var dedo = DedoEnOrilla { [weak self] p in self?.paso(p) }
    private lazy var puntero = UIHoverGestureRecognizer(target: self, action: #selector(sobre(_:)))

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
    override func willMove(toWindow nueva: UIWindow?) {
        super.willMove(toWindow: nueva)
        for g in [dedo, puntero] as [UIGestureRecognizer] {
            g.view?.removeGestureRecognizer(g)
            g.delegate = self; g.cancelsTouchesInView = false
            nueva?.addGestureRecognizer(g)
        }
    }
    @objc private func sobre(_ g: UIHoverGestureRecognizer) {
        if g.state == .began || g.state == .changed { paso(g.location(in: self)) }
    }
    private func paso(_ p: CGPoint) { if let b = zona?(p.y, bounds.height) { traer?(b) } }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otro: UIGestureRecognizer) -> Bool { true }

    /// Solo cuenta dónde empezó el dedo: bajar la página desde el centro no trae nada.
    private final class DedoEnOrilla: UIGestureRecognizer {
        private let alPasar: (CGPoint) -> Void
        init(_ alPasar: @escaping (CGPoint) -> Void) {
            self.alPasar = alPasar
            super.init(target: nil, action: nil)
            delaysTouchesBegan = false; delaysTouchesEnded = false
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let t = touches.first { alPasar(t.location(in: view)) }
            state = .failed
        }
    }
}
