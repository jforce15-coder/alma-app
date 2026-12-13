import SwiftUI
import UIKit

/// La animación de Alma entre pantallas nativas (Health, Respira, la conexión del anillo) y entre páginas de la app: la roca
/// crece desde su punto hasta cubrir la pantalla, detrás se cambia o se carga y se encoge para mostrar la nueva.
/// Transición de página (Juan, 12-dic-2026): con tono, el círculo se rellena de negro si la pantalla siguiente es oscura o de
/// blanco si es clara (TransicionReglas); si la carga tarda, el monograma de Alma respira al centro. Sin tono, la roca de
/// siempre con su logo. Entre apps de Spacio AM, sa-nav (Hub) hace su propio portal: aquí no se duplica.
/// Fuera del cambio, la ventana queda oculta: no se ve nada.
/// Vive en su propia ventana, por encima de todo (también de las pantallas completas), y no deja tocar mientras pasa.
final class Portal: ObservableObject {
    static let shared = Portal()
    @Published private(set) var cubierto = false
    /// De dónde sale la roca al cubrir y adónde vuelve al descubrir (en la pantalla); nil = el centro.
    @Published private(set) var punto: CGPoint?
    private var ventana: UIWindow?
    private var cubiertoDesde = Date.distantPast
    private var pendiente: DispatchWorkItem?
    private var espera: DispatchWorkItem?
    /// Negro o blanco según la pantalla siguiente; nil = la roca de siempre (quien no dice tono).
    @Published private(set) var tono: TransicionReglas.Tono?
    /// La carga tarda: el monograma respira al centro.
    @Published private(set) var esperando = false

    static let entrada = 0.42, salida = 0.5
    /// Entre páginas, más ágil.
    static let entradaPagina = 0.34, salidaPagina = 0.42
    /// Ya tapada, si la carga tarda más que esto aparece el monograma respirando (s).
    static let tardaDesde = 0.8
    private(set) var dEntrada = Portal.entrada, dSalida = Portal.salida

    /// Se instala una vez, en la escena de la app.
    func instalar() {
        guard ventana == nil, let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let v = UIWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        v.backgroundColor = .clear
        let raiz = UIHostingController(rootView: PortalVista(portal: self))
        raiz.view.backgroundColor = .clear
        v.rootViewController = raiz
        v.isUserInteractionEnabled = false
        v.isHidden = true
        ventana = v
    }

    /// Cubre, hace el cambio sin la animación del sistema y descubre.
    func pasar(tono t: TransicionReglas.Tono? = nil, _ cambio: @escaping () -> Void) {
        ponerTono(t)
        cubrir()
        DispatchQueue.main.asyncAfter(deadline: .now() + dEntrada) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { cambio() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.descubrir() }
        }
    }

    /// Cubre saliendo desde un punto (p. ej. donde está la roca de Alma).
    func cubrir(desde p: CGPoint?) { cubrir(desde: p, tono: nil) }
    /// Cubre saliendo desde un punto, sobre negro o blanco según la pantalla siguiente.
    func cubrir(desde p: CGPoint?, tono t: TransicionReglas.Tono?) {
        if !cubierto { var x = Transaction(); x.disablesAnimations = true; withTransaction(x) { punto = p } }
        ponerTono(t)
        cubrir()
    }
    /// El tono y las duraciones se ponen sin animar y solo antes de cubrir (a media transición no cambian).
    private func ponerTono(_ t: TransicionReglas.Tono?) {
        guard !cubierto else { return }
        var x = Transaction(); x.disablesAnimations = true
        withTransaction(x) { tono = t }
        dEntrada = t == nil ? Portal.entrada : Portal.entradaPagina
        dSalida = t == nil ? Portal.salida : Portal.salidaPagina
    }
    /// Descubre encogiéndose hacia un punto (p. ej. donde quedó la roca en la página nueva).
    func descubrir(hacia p: CGPoint?) {
        punto = p
        descubrir()
    }

    func cubrir() {
        instalar()
        pendiente?.cancel()
        guard !cubierto else { return }
        ventana?.isHidden = false
        ventana?.isUserInteractionEnabled = true
        cubiertoDesde = Date()
        withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: dEntrada)) { cubierto = true }
        // si la carga tarda, que la espera sea movimiento y no una pantalla quieta
        espera?.cancel()
        let e = DispatchWorkItem { [weak self] in
            guard let self, self.cubierto, self.tono != nil else { return }
            withAnimation(.easeOut(duration: 0.3)) { self.esperando = true }
        }
        espera = e; DispatchQueue.main.asyncAfter(deadline: .now() + dEntrada + Portal.tardaDesde, execute: e)
        // por si nadie lo descubre (una página que nunca termina de cargar)
        let w = DispatchWorkItem { [weak self] in self?.descubrir() }
        pendiente = w; DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: w)
    }

    /// Descubre cuando ya terminó de cubrir (la roca nunca se corta a media animación).
    func descubrir() {
        pendiente?.cancel()
        espera?.cancel()
        let falta = max(0, dEntrada - Date().timeIntervalSince(cubiertoDesde))
        DispatchQueue.main.asyncAfter(deadline: .now() + falta) {
            guard self.cubierto else { return }
            let sal = self.dSalida
            if self.esperando { withAnimation(.easeOut(duration: 0.2)) { self.esperando = false } }
            withAnimation(.timingCurve(0.22, 0.61, 0.36, 1, duration: sal)) { self.cubierto = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + sal + 0.05) {
                guard !self.cubierto else { return }
                self.ventana?.isUserInteractionEnabled = false; self.ventana?.isHidden = true
                self.tono = nil; self.dEntrada = Portal.entrada; self.dSalida = Portal.salida
            }
        }
    }
}

struct PortalVista: View {
    @ObservedObject var portal: Portal
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        GeometryReader { g in
            let lado = hypot(g.size.width, g.size.height) * 1.15
            ZStack {
                // la roca: la misma de Alma (RocaAlma), del tamaño de la pantalla, con su propio halo (sin halo extra;
                // Una sola roca, Hub #1067). Al centro, el logo lo pone el portal cuando ya cubrió (Alma se presenta).
                RocaAlma(diametro: lado, glifo: false)
                    .scaleEffect(portal.cubierto ? 1 : 0.001).opacity(portal.cubierto ? 1 : 0)
                if let t = portal.tono {
                    // el relleno de la misma roca (no otra roca), negro o blanco según la pantalla siguiente: de chica se
                    // ve la roca y al cubrir queda el color plano (como la capa «san-pw» del portal web).
                    Circle().fill(t == .oscuro ? Color.black : Color.white)
                        .frame(width: lado, height: lado)
                        .scaleEffect(portal.cubierto ? 1 : 0.001).opacity(portal.cubierto ? 1 : 0)
                } else {
                    // el logo ΛLMΛ, del tamaño que tendría en la roca del portal de la web (RocaTokens.Tam.portal)
                    LogoAlma(diametro: RocaTokens.Tam.portal)
                        .opacity(portal.cubierto ? 1 : 0).scaleEffect(portal.cubierto ? 1 : 0.6)
                }
            }
            // sale de la roca y vuelve a la roca: fuera del cambio, en su punto; cubriendo, en el centro
            .position(portal.cubierto || portal.punto == nil ? CGPoint(x: g.size.width / 2, y: g.size.height / 2) : portal.punto!)
            .frame(width: g.size.width, height: g.size.height)
            .opacity(quieto ? (portal.cubierto ? 1 : 0) : 1)
            // la carga tarda: el monograma de Alma respira al centro de la pantalla, contrastado con el fondo
            if let t = portal.tono, portal.esperando {
                MonogramaEspera(oscuro: t == .oscuro, quieto: quieto)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(portal.cubierto)
    }
}

/// El monograma de Alma que respira mientras la página tapada termina de cargar (Transición de página).
private struct MonogramaEspera: View {
    let oscuro: Bool
    let quieto: Bool
    @State private var dentro = false
    var body: some View {
        GlifoVista(g: RocaTokens.monograma, ancho: 46, color: oscuro ? Color.white.opacity(0.85) : Tinta.tinta.opacity(0.7))
            .opacity(quieto ? 0.7 : (dentro ? 0.9 : 0.35))
            .scaleEffect(quieto ? 1 : (dentro ? 1.04 : 0.96))
            .onAppear {
                guard !quieto else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { dentro = true }
            }
    }
}
