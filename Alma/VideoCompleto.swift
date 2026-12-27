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
    /// El detector de privacidad ya habló de esta página (Navegador.vio).
    private(set) var mirada = false

    private var marcos: [String: (marco: R.Marco, t: Date)] = [:]
    private weak var web: WKWebView?
    private var permiso = false, puesto = false, avisado = false
    private var vigia: DispatchWorkItem?, pausa: DispatchWorkItem?, seVaArriba: DispatchWorkItem?, seVaAbajo: DispatchWorkItem?, seVaAviso: DispatchWorkItem?

    // MARK: Lo que dice la página

    func dijo(_ cuerpo: Any, _ w: WKWebView) {
        guard let (id, m) = R.leer(cuerpo) else { return }
        if web !== w { olvidar(); web = w }
        if marcos[id] != nil || marcos.count < 40 { marcos[id] = (m, Date()) }
        decidir()
    }

    private func decidir() {
        vigia?.cancel(); vigia = nil
        let ahora = Date()
        marcos = marcos.filter { ahora.timeIntervalSince($0.value.t) < R.vence }
        guard let web, web.bounds.width > 0 else { parar(); return }
        switch R.pide(marcos.values.map { $0.marco }, escala: Double(web.scrollView.zoomScale), ancho: Double(web.bounds.width), alto: Double(web.bounds.height), ya: corre) {
        case .video:
            pausa?.cancel(); pausa = nil
            if !corre { corre = true }
        case .volver: parar()
        case .nada:
            if corre, pausa == nil { pausa = luego(R.gracia) { [weak self] in self?.parar() } }
        }
        // La página se quedó callada (se trabó, o se fue el marco del video): las barras vuelven solas.
        if !marcos.isEmpty { vigia = luego(R.vence + 0.1) { [weak self] in self?.decidir() } }
    }
    private func parar() { pausa?.cancel(); pausa = nil; if corre { corre = false } }

    /// Otra página u otra pestaña. `nueva`: además, el detector todavía no la ha visto (y el aviso sale otra vez).
    func olvidar(nueva: Bool = false) {
        marcos = [:]; vigia?.cancel(); vigia = nil; parar()
        if nueva { mirada = false; avisado = false; if admite { admite = false } }
    }
    func miro() { mirada = true }
    func admitir(_ si: Bool) { if admite != si { admite = si } }
    func usaVoz(_ si: Bool) { if voz != si { voz = si } }

    // MARK: Las barras

    /// Las barras se escondieron (true) o volvieron.
    func cambio(_ si: Bool) {
        guard si != puesto else { return }
        puesto = si
        esconder(.arriba); esconder(.abajo)
        seVaAviso?.cancel(); if aviso { aviso = false }
        guard si, !avisado else { return }
        avisado = true; aviso = true
        seVaAviso = luego(R.avisoDura) { [weak self] in self?.aviso = false }
    }
    /// Un toque, un deslizar o el puntero en una orilla: su barra sale y empieza a contar otra vez.
    func traer(_ b: R.Borde) {
        guard puesto else { return }
        if aviso { aviso = false }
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
    func permitir(_ si: Bool, _ w: WKWebView) { permiso = si; revisar(w) }
    func revisar(_ w: WKWebView) {
        guard !permiso, w.fullscreenState == .enteringFullscreen || w.fullscreenState == .inFullscreen else { return }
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
    /// ¿Se puede ahora? (también para la pantalla completa que pide la página)
    let permiso: Bool
    let web: WKWebView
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
            .onChange(of: permiso, initial: true) { _, si in video.permitir(si, web) }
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
