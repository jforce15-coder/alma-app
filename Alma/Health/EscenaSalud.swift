import Combine
import SwiftUI
import UIKit

/// La escena de Health debajo del inicio de Alma: no es otra pantalla, es el mismo cuarto y la cámara baja (EscenaSaludReglas).
/// La página pide el viaje con su menú { accion: "camara_salud", meta }; la app dice de dónde sale, a dónde va y a qué hora
/// (AlmaSaludEscena.tramo), y cada lado mueve lo suyo. La figura nunca pasa por la página.
/// Apagada mientras se prueba en un iPhone y un iPad: con ella apagada, Health abre como siempre. alma://salud-escena la prende o la apaga.
@MainActor final class EscenaSalud: ObservableObject {
    static let shared = EscenaSalud()
    /// Por dónde va la cámara. Aparte, para que en cada cuadro solo se mueva lo que cuelga de s y Health no se vuelva a armar.
    final class Cuadro: ObservableObject {
        @Published fileprivate(set) var s = 0.0
        /// Cuánto se enseñan los datos de Health (EscenaSaludReglas.paraHealth).
        fileprivate(set) var paraHealth = 0.0
        fileprivate(set) var reducido = false
    }
    let cuadro = Cuadro()
    /// Hay algo de Health en la pantalla, o viene en camino.
    @Published private(set) var montada = false
    /// A dónde va o dónde está la cámara: 0 el inicio, 1 Health, 2 Body.
    @Published private(set) var meta = 0
    /// Los datos de Body están en la escena: solo se leen si la persona fue a Body, y se sueltan al salir de ahí.
    @Published private(set) var enCuerpo = false
    /// Lo que se le deja libre al menú de la página y en qué orilla está.
    @Published private(set) var banda: CGFloat = 96
    @Published private(set) var lado = EscenaSaludReglas.Lado.abajo
    /// A la página: el tramo que empieza.
    var avisa: (([String: Any]) -> Void)?
    /// A la página: la escena se quitó sin viaje, que ponga el inicio en su lugar.
    var avisaCorte: (() -> Void)?
    private var tramo = EscenaSaludReglas.Tramo()
    private var reloj: CADisplayLink?, antes = 0.0

    nonisolated static let llave = "salud_escena"
    nonisolated static var prendida: Bool { UserDefaults.standard.bool(forKey: llave) }
    /// Solo con la cuenta de Juan (SaludCuenta): con otra no se avisa a la página ni se enciende.
    nonisolated static var encendida: Bool { prendida && SaludCuenta.puede }

    /// La página pide ir a un lugar. false: no se puede ahora, y Health abre como siempre.
    @discardableResult
    func pedir(_ x: Any?, banda b: Any? = nil, lado l: Any? = nil) -> Bool {
        guard EscenaSalud.encendida, let meta = EscenaSaludReglas.meta(x) else { return false }
        if meta > 0 {
            let p = UIScreen.main.bounds.size
            lado = EscenaSaludReglas.Lado(rawValue: l as? String ?? "") ?? .abajo
            banda = CGFloat(EscenaSaludReglas.banda(b, largo: Double(lado == .abajo ? p.height : p.width)))
        }
        ir(meta)
        return true
    }
    /// «‹ ALMA»: la cámara vuelve por el mismo camino.
    func volver() { ir(0) }
    /// «Mi cuerpo», desde Health: la página se entera por el tramo y su menú pasa a Body.
    func aCuerpo() { ir(2) }

    private func ir(_ x: Int) {
        guard montada || x > 0 else { return }
        if x == 2 { enCuerpo = true }
        if Double(x) != tramo.meta || !montada {
            meta = x
            tramo = EscenaSaludReglas.sigue(tramo, meta: Double(x), ahora: Date().timeIntervalSince1970, reducido: UIAccessibility.isReduceMotionEnabled)
            cuadro.reducido = tramo.reducido
            montada = true
            if reloj == nil {
                antes = 0
                let l = CADisplayLink(target: self, selector: #selector(paso(_:)))
                l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
                l.add(to: .main, forMode: .common); reloj = l
            }
        }
        avisa?(tramo.paraPagina)
    }
    func captura(_ s: Double, acostado: Bool) { banda = acostado ? (UIDevice.current.userInterfaceIdiom == .pad ? 158 : 172) : 156; lado = acostado ? .izquierda : .abajo; montada = true; cuadro.paraHealth = s <= 1.4 ? 1 : 0; meta = s > 1 ? 2 : 1; enCuerpo = s > 1; cuadro.s = s }
    /// Sin viaje: la página se recargó, cambió o empezó algo que ocupa el inicio.
    func corta() {
        reloj?.invalidate(); reloj = nil
        tramo = EscenaSaludReglas.Tramo(n: tramo.n)
        guard montada else { return }
        cuadro.paraHealth = 0; cuadro.s = 0; meta = 0; montada = false; enCuerpo = false
        avisaCorte?()
    }

    @objc private func paso(_ l: CADisplayLink) {
        // La hora en que se va a ver este cuadro, no la de ahora.
        let hora = Date().timeIntervalSince1970 + max(0, l.targetTimestamp - CACurrentMediaTime())
        cuadro.paraHealth = EscenaSaludReglas.paraHealth(cuadro.paraHealth, meta: tramo.meta, seg: antes > 0 ? hora - antes : 0)
        antes = hora
        guard tramo.llego(hora) else { cuadro.s = tramo.punto(hora).s; return }
        reloj?.invalidate(); reloj = nil
        cuadro.paraHealth = tramo.meta == 1 ? 1 : 0; cuadro.s = tramo.meta
        if tramo.meta < 2 { enCuerpo = false }
        if tramo.meta > 0 { UIAccessibility.post(notification: .screenChanged, argument: nil) } else { montada = false }
    }
}

/// En ContentView, encima de la página del inicio. Vacía mientras nadie baja. El menú sigue siendo el de la página: la escena
/// termina donde él empieza (abajo de pie, a un lado acostado) y ahí se deshace en el papel de la página. Ahí no hay nada de Health, ni para el dedo.
struct EscenaSaludCapa: View {
    /// Lo que tarda en deshacerse la orilla de Health junto al menú de la página.
    static let orla: CGFloat = 40
    let enInicio: Bool
    @ObservedObject private var escena = EscenaSalud.shared
    var body: some View {
        GeometryReader { g in
            let s = g.safeAreaInsets, alto = g.size.height + s.top + s.bottom, b = escena.banda
            if escena.montada {
                SaludVista(escena: escena, viaje: alto, enBody: escena.meta == 2, conCuerpo: escena.enCuerpo)
                    // Los datos y los botones se quedan antes de la orilla que se deshace; la figura sí llega hasta ella.
                    .safeAreaPadding(escena.lado == .abajo ? .bottom : escena.lado == .izquierda ? .leading : .trailing, Self.orla)
                    .padding(.bottom, escena.lado == .abajo ? max(0, b - s.bottom) : 0)
                    .padding(.leading, escena.lado == .izquierda ? max(0, b - s.leading) : 0)
                    .padding(.trailing, escena.lado == .derecha ? max(0, b - s.trailing) : 0)
                    .mask { orilla(b).ignoresSafeArea() }
                    .environment(\.colorScheme, .light)
            }
        }
        .onChange(of: enInicio) { _, si in if !si { escena.corta() } }
    }
    @ViewBuilder private func orilla(_ b: CGFloat) -> some View {
        let n = Self.orla
        switch escena.lado {
        case .abajo:
            VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: n); Color.clear.frame(height: b) }
        case .izquierda:
            HStack(spacing: 0) { Color.clear.frame(width: b); LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: n); Color.black }
        case .derecha:
            HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: n); Color.clear.frame(width: b) }
        }
    }
}

/// La figura sube derecho con la cámara, con su neblina por delante; en Body la cámara se le acerca. Es la misma vista en el mismo lugar:
/// su tapa de privacidad, su sombra y todo lo que la cuida vienen con ella (Decisiones 247 y 263 del Hub).
struct EscenaSube: ViewModifier {
    @ObservedObject var cuadro: EscenaSalud.Cuadro
    let alto: CGFloat
    /// Desde dónde, contando de abajo, van los datos y el botón del cubo: en Body la neblina llega hasta ahí.
    let pie: CGFloat
    func body(content: Content) -> some View {
        let r = EscenaSaludReglas.self, cerca = CGFloat(r.acerca(cuadro.s, reducido: cuadro.reducido)), niebla = r.neblinaCuerpo(cuadro.s, reducido: cuadro.reducido), h = alto * CGFloat(r.neblina), velo = r.velo(cuadro.s, reducido: cuadro.reducido)
        content
            .scaleEffect(cerca, anchor: UnitPoint(x: 0.5, y: CGFloat(r.mira)))
            .overlay(alignment: .bottom) {
                // Tapa también el botón del cubo, que es de Health: en Body no se ve ni se toca.
                VStack(spacing: 0) { LinearGradient(colors: [Tinta.papel.opacity(0), Tinta.papel], startPoint: .top, endPoint: .bottom).frame(height: alto * 0.1)
                    Tinta.papel.frame(height: max(0, CGFloat(r.maciza(pie: Double(pie), alto: Double(alto), cuadro.s, reducido: cuadro.reducido)))) }
                    .contentShape(Rectangle()).opacity(niebla).allowsHitTesting(niebla > 0.1).accessibilityHidden(true)
            }
            .clipped()
            .overlay(alignment: .top) {
                // Se va aclarando poco a poco: sin una orilla que se note al pasar encima del inicio.
                LinearGradient(stops: [.init(color: Tinta.papel.opacity(0), location: 0), .init(color: Tinta.papel.opacity(0.18), location: 0.35),
                                       .init(color: Tinta.papel.opacity(0.72), location: 0.75), .init(color: Tinta.papel, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h).offset(y: -h).allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                // Y sigue sobre la figura hasta deshacerse: así no se ve dónde empieza el cuarto de Health.
                LinearGradient(stops: [.init(color: Tinta.papel, location: 0), .init(color: Tinta.papel.opacity(0.72), location: 0.3),
                                       .init(color: Tinta.papel.opacity(0.18), location: 0.7), .init(color: Tinta.papel.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: alto * CGFloat(r.velo)).scaleEffect(x: 1, y: max(0.001, CGFloat(velo / r.velo)), anchor: .top)
                    .opacity(velo > 0.0005 ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            .offset(y: alto * CGFloat(r.falta(cuadro.s, reducido: cuadro.reducido)))
            .opacity(r.seVe(cuadro.s, reducido: cuadro.reducido))
    }
}

/// Lo de Health que va encima de la figura: llega cuando ella ya está, uno tras otro, y se va camino a Body.
struct EscenaLlega: ViewModifier {
    @ObservedObject var cuadro: EscenaSalud.Cuadro
    let orden: Int
    /// Lo que es de los dos (la firma) no se va.
    var siempre = false
    func body(content: Content) -> some View {
        let r = EscenaSaludReglas.self, q = cuadro.reducido, va = r.seVa(orden, cuadro.s, reducido: q)
        let k = r.llega(orden, cuadro.s, reducido: q) * (siempre ? 1 : va * cuadro.paraHealth)
        content.opacity(k).offset(y: q ? 0 : 18 * CGFloat(1 - r.llega(orden, cuadro.s, reducido: q))).allowsHitTesting(k > 0.9).accessibilityHidden(k < 0.1)
    }
}

/// Lo de Body, en los mismos lugares.
struct EscenaLlegaCuerpo: ViewModifier {
    @ObservedObject var cuadro: EscenaSalud.Cuadro
    let orden: Int
    func body(content: Content) -> some View {
        let k = EscenaSaludReglas.llegaCuerpo(orden, cuadro.s, reducido: cuadro.reducido)
        content.opacity(k).offset(y: cuadro.reducido ? 0 : 18 * CGFloat(1 - k)).allowsHitTesting(k > 0.9).accessibilityHidden(k < 0.1)
    }
}

extension View {
    /// Sin escena (Health en su pantalla de siempre) no cambia nada.
    @ViewBuilder func sube(_ e: EscenaSalud?, alto: CGFloat, pie: CGFloat) -> some View {
        if let e { modifier(EscenaSube(cuadro: e.cuadro, alto: alto, pie: pie)) } else { self }
    }
    @ViewBuilder func llega(_ e: EscenaSalud?, _ orden: Int, siempre: Bool = false) -> some View {
        if let e { modifier(EscenaLlega(cuadro: e.cuadro, orden: orden, siempre: siempre)) } else { self }
    }
    func llegaCuerpo(_ e: EscenaSalud, _ orden: Int) -> some View { modifier(EscenaLlegaCuerpo(cuadro: e.cuadro, orden: orden)) }
    /// Lo que solo le toca a Health en su pantalla: su fondo entero, la hora y los colores claros de la ventana.
    @ViewBuilder func enSuPantalla(_ si: Bool) -> some View {
        if si { background(Tinta.papel.ignoresSafeArea()).statusBarHidden(false).preferredColorScheme(.light) } else { self }
    }
}
