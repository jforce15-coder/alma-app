import SwiftUI
import UIKit

/// La animación de Alma entre pantallas nativas (Health, Respira, la conexión del anillo) y al cargar el inicio: la roca
/// crece desde su punto hasta cubrir la pantalla, detrás se cambia o se carga y se encoge para mostrar la nueva. Entre páginas
/// nunca sale (Juan, 24-dic-2026; TransicionReglas.tapar).
/// Con tono (Juan, 12-dic-2026), el círculo se rellena de negro si la pantalla siguiente es oscura o de
/// blanco si es clara (TransicionReglas); si la carga tarda, la roca oficial (lisa) respira al centro. Sin tono, la roca de
/// siempre con su logo. Entre apps de Spacio AM, sa-nav (Hub) hace su propio portal: aquí no se duplica.
/// El arranque (Juan, 17-dic-2026; ArranqueReglas.swift, Hub Decisión 103 (docs/decisiones/103-arranque-aterriza-en-la-roca.md)):
/// hacia el inicio, el círculo es del color del fundido (de fábrica, el cielo de la hora), lleva encima la roca oficial en el
/// lugar y del tamaño de la roca del inicio (lo que dijo la página) y, cuando la página se abre, se encoge hasta ser esa roca
/// y se desvanece (aterriza) mientras la página aparece con su fundido. Nunca un punto fijo.
/// Fuera del cambio, la ventana queda oculta: no se ve nada.
/// Vive en su propia ventana, por encima de todo (también de las pantallas completas), y no deja tocar mientras pasa.
final class Portal: ObservableObject {
    static let shared = Portal()
    @Published private(set) var cubierto = false
    /// De dónde sale el círculo al cubrir y adónde vuelve al descubrir: el centro (pt) y el diámetro de la roca (d = 0: solo
    /// un punto, sin roca encima). nil = el centro de la pantalla.
    @Published private(set) var roca: ArranqueReglas.Roca?
    /// El punto de la roca (la transición de siempre, sin tono).
    var punto: CGPoint? { roca.map { CGPoint(x: $0.x, y: $0.y) } }
    /// Va hacia el inicio: el círculo es del color del fundido del arranque y aterriza en la roca del inicio.
    @Published private(set) var alInicio = false
    /// La roca oficial encima del círculo, en su lugar (solo cuando se sabe su lugar y su tamaño: la del inicio).
    @Published private(set) var conRoca = false
    private var ventana: UIWindow?
    private var cubiertoDesde = Date.distantPast
    private var pendiente: DispatchWorkItem?
    private var espera: DispatchWorkItem?
    /// El inicio ya cargó y la app espera que diga dónde quedó su roca (ArranqueReglas.espera).
    private var aterrizaje: DispatchWorkItem?
    /// Adónde vuelve el círculo al descubrir (lo pone descubrir(hacia:); se aplica dentro de la animación).
    private var destino: ArranqueReglas.Roca?
    /// Negro o blanco según la pantalla siguiente; nil = la roca de siempre (quien no dice tono).
    @Published private(set) var tono: TransicionReglas.Tono?
    /// La carga tarda: la roca oficial respira al centro (si no se sabe dónde va la roca).
    @Published private(set) var esperando = false

    static let entrada = 0.42, salida = 0.5
    /// Entre páginas, más ágil.
    static let entradaPagina = 0.34, salidaPagina = 0.42
    /// Ya tapada, si la carga tarda más que esto aparece la roca respirando (s).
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
    func cubrir(desde p: CGPoint?) { cubrir(desde: Portal.rocaDe(p), tono: nil) }
    /// Cubre saliendo desde un punto, sobre negro o blanco según la pantalla siguiente.
    func cubrir(desde p: CGPoint?, tono t: TransicionReglas.Tono?) { cubrir(desde: Portal.rocaDe(p), tono: t) }
    /// Cubre saliendo de la roca (su centro y su diámetro). Hacia el inicio (alInicio), con el color del fundido del arranque
    /// y la roca oficial encima, en su lugar.
    func cubrir(desde r: ArranqueReglas.Roca?, tono t: TransicionReglas.Tono?, inicio: Bool = false) {
        if !cubierto {
            var x = Transaction(); x.disablesAnimations = true
            withTransaction(x) { roca = r; alInicio = inicio; conRoca = inicio && (r?.d ?? 0) > 0; destino = nil }
        }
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
    func descubrir(hacia p: CGPoint?) { descubrir(hacia: Portal.rocaDe(p)) }
    /// Descubre encogiéndose hasta la roca (su centro y su diámetro); el lugar cambia dentro de la misma animación.
    func descubrir(hacia r: ArranqueReglas.Roca?) {
        destino = r
        descubrir()
    }

    /// El inicio terminó de cargar: se espera a que la página diga dónde quedó su roca (aterrizar); si no lo dice, a los
    /// ArranqueReglas.espera s se destapa igual, hacia la roca guardada.
    func esperarInicio(respaldo r: ArranqueReglas.Roca?) {
        guard cubierto, alInicio else { descubrir(hacia: r); return }
        aterrizaje?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.descubrir(hacia: r) }
        aterrizaje = w; DispatchQueue.main.asyncAfter(deadline: .now() + ArranqueReglas.espera, execute: w)
    }

    /// La página del inicio se abrió y dice dónde quedó su roca (en puntos de la pantalla; Puente.swift, «arranque»): se
    /// guarda para el próximo arranque (la misma fuente) y, si el portal la está tapando, aterriza ahí.
    func aterrizar(en r: ArranqueReglas.Roca) {
        if let tam = ventana?.bounds.size ?? Portal.pantalla, tam.width > 0 {
            UserDefaults.standard.set(ArranqueReglas.guardar(Portal.guardadas, ancho: Double(tam.width), alto: Double(tam.height), roca: r),
                                      forKey: ArranqueReglas.claveGuardada)
        }
        guard cubierto, alInicio else { return }
        descubrir(hacia: r)
    }

    /// Las rocas del inicio que dijo la página, por tamaño de pantalla.
    static var guardadas: [String] { UserDefaults.standard.stringArray(forKey: ArranqueReglas.claveGuardada) ?? [] }
    /// La roca del inicio para esta pantalla (la última que dijo la página), o nil si todavía no la dijo en este tamaño.
    static func rocaInicio(_ tam: CGSize) -> ArranqueReglas.Roca? {
        ArranqueReglas.buscar(guardadas, ancho: Double(tam.width), alto: Double(tam.height))
    }
    private static var pantalla: CGSize? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.bounds.size
    }
    private static func rocaDe(_ p: CGPoint?) -> ArranqueReglas.Roca? { p.map { ArranqueReglas.Roca(x: Double($0.x), y: Double($0.y), d: 0) } }

    func cubrir() {
        instalar()
        pendiente?.cancel()
        aterrizaje?.cancel()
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

    /// Descubre cuando ya terminó de cubrir (la roca nunca se corta a media animación). Hacia la roca del inicio, aterriza:
    /// el círculo se encoge hasta ser la roca y se desvanece en lo que dura el fundido de la página (ArranqueReglas.aterriza),
    /// y la roca del portal se funde con la de la página, que aparece en el mismo lugar.
    func descubrir() {
        pendiente?.cancel()
        espera?.cancel()
        aterrizaje?.cancel()
        let falta = max(0, dEntrada - Date().timeIntervalSince(cubiertoDesde))
        DispatchQueue.main.asyncAfter(deadline: .now() + falta) {
            guard self.cubierto else { return }
            self.aterrizaje?.cancel()   // ya aterriza: la espera del inicio (esperarInicio) ya no hace falta
            let aterriza = self.alInicio && ((self.destino ?? self.roca)?.d ?? 0) > 0
            let sal = aterriza ? (UIAccessibility.isReduceMotionEnabled ? ArranqueReglas.aterrizaQuieto : ArranqueReglas.aterriza) : self.dSalida
            if self.esperando { withAnimation(.easeOut(duration: 0.2)) { self.esperando = false } }
            withAnimation(aterriza ? .easeInOut(duration: sal) : .timingCurve(0.22, 0.61, 0.36, 1, duration: sal)) {
                if let r = self.destino { self.roca = r }
                self.cubierto = false
            }
            // la roca del portal queda entera mientras el círculo se encoge y después se funde con la de la página (cruce)
            let cruce = self.conRoca ? ArranqueReglas.cruce : 0
            if self.conRoca { withAnimation(.easeInOut(duration: cruce).delay(sal)) { self.conRoca = false } }
            DispatchQueue.main.asyncAfter(deadline: .now() + sal + cruce + 0.05) {
                guard !self.cubierto else { return }
                self.ventana?.isUserInteractionEnabled = false; self.ventana?.isHidden = true
                self.tono = nil; self.alInicio = false; self.destino = nil; self.conRoca = false
                self.dEntrada = Portal.entrada; self.dSalida = Portal.salida
            }
        }
    }
}

struct PortalVista: View {
    @ObservedObject var portal: Portal
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        GeometryReader { g in
            if let t = portal.tono { conTono(t, g.size) } else { deSiempre(g.size) }
        }
        .ignoresSafeArea()
        .allowsHitTesting(portal.cubierto)
    }

    /// Sin tono: la roca de siempre, del tamaño de la pantalla, con el logo al centro.
    private func deSiempre(_ s: CGSize) -> some View {
        let lado = hypot(s.width, s.height) * 1.15
        return ZStack {
            // la roca: la misma de Alma (RocaAlma), del tamaño de la pantalla, con su propio halo (sin halo extra;
            // Una sola roca, Hub #1067). Al centro, el logo lo pone el portal cuando ya cubrió (Alma se presenta).
            RocaAlma(diametro: lado, glifo: false)
                .scaleEffect(portal.cubierto ? 1 : 0.001).opacity(portal.cubierto ? 1 : 0)
            // el logo ΛLMΛ, del tamaño que tendría en la roca del portal de la web (RocaTokens.Tam.portal)
            LogoAlma(diametro: RocaTokens.Tam.portal)
                .opacity(portal.cubierto ? 1 : 0).scaleEffect(portal.cubierto ? 1 : 0.6)
        }
        // sale de la roca y vuelve a la roca: fuera del cambio, en su punto; cubriendo, en el centro
        .position(portal.cubierto || portal.punto == nil ? CGPoint(x: s.width / 2, y: s.height / 2) : portal.punto!)
        .frame(width: s.width, height: s.height)
        .opacity(quieto ? (portal.cubierto ? 1 : 0) : 1)
    }

    /// Con tono (la Transición de página y el arranque): el círculo de color nace en la roca y vuelve a ella. Hacia el
    /// inicio, su centro y su diámetro al nacer y al aterrizar son los de la roca del inicio (ArranqueReglas.circulo), y la
    /// roca oficial va encima en ese mismo lugar. Con Reducir movimiento no crece ni se encoge: solo el fundido.
    private func conTono(_ t: TransicionReglas.Tono, _ s: CGSize) -> some View {
        let W = Double(s.width), H = Double(s.height)
        let r = portal.roca ?? ArranqueReglas.Roca(x: W / 2, y: H / 2, d: 0)
        let c = ArranqueReglas.circulo(cubierto: portal.cubierto, roca: r, ancho: W, alto: H, quieto: quieto)
        return ZStack {
            Circle().fill(relleno(t))
                .frame(width: CGFloat(c.d), height: CGFloat(c.d))
                .position(x: CGFloat(c.x), y: CGFloat(c.y))
                .opacity(portal.cubierto ? 1 : 0)
            if r.d > 0 {
                // la roca oficial, lisa como empieza la del inicio, en su lugar y de su tamaño: se funde con la de la página
                RocaAlma(diametro: CGFloat(r.d), glifo: false)
                    .position(x: CGFloat(r.x), y: CGFloat(r.y))
                    .opacity(portal.conRoca ? 1 : 0)
            } else if portal.esperando {
                // la carga tarda y no se sabe dónde va la roca: la roca oficial respira al centro (nunca otra cara)
                RocaAlma(diametro: RocaTokens.Tam.portal, glifo: false)
                    .position(x: s.width / 2, y: s.height / 2)
                    .transition(.opacity)
            }
        }
        .frame(width: s.width, height: s.height)
    }

    /// El color del círculo: hacia el inicio, el del fundido del arranque (ArranqueReglas.fundido: de fábrica el cielo de la
    /// hora); entre páginas, negro o blanco según la pantalla siguiente.
    private func relleno(_ t: TransicionReglas.Tono) -> Color {
        guard portal.alInicio else { return t == .oscuro ? Color.black : Color.white }
        return RocaAlma.rgb(ArranqueReglas.color(ArranqueReglas.fundido, cielo: UserDefaults.standard.string(forKey: GiroReglas.claveCielo), oscuro: t == .oscuro))
    }
}
