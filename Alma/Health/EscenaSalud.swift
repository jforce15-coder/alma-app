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
        fileprivate(set) var reducido = false
    }
    let cuadro = Cuadro()
    /// Hay algo de Health en la pantalla, o viene en camino.
    @Published private(set) var montada = false
    /// Ya llegó a Health y no se mueve.
    @Published private(set) var quieta = false
    /// Lo que se le deja libre al menú de la página y en qué orilla está.
    @Published private(set) var banda: CGFloat = 96
    @Published private(set) var lado = EscenaSaludReglas.Lado.abajo
    /// La página pidió Body. Por ahora es su pantalla de siempre.
    @Published var pideCuerpo = false
    /// A la página: el tramo que empieza.
    var avisa: (([String: Any]) -> Void)?
    /// A la página: la escena se quitó sin viaje, que ponga el inicio en su lugar.
    var avisaCorte: (() -> Void)?
    private var tramo = EscenaSaludReglas.Tramo()
    private var reloj: CADisplayLink?

    nonisolated static let llave = "salud_escena"
    nonisolated static var encendida: Bool { UserDefaults.standard.bool(forKey: llave) }

    /// La página pide ir a un lugar. false: no se puede ahora, y Health abre como siempre.
    @discardableResult
    func pedir(_ x: Any?, banda b: Any? = nil, lado l: Any? = nil) -> Bool {
        guard EscenaSalud.encendida, let meta = EscenaSaludReglas.meta(x) else { return false }
        if meta > 0 {
            let p = UIScreen.main.bounds.size
            lado = EscenaSaludReglas.Lado(rawValue: l as? String ?? "") ?? .abajo
            banda = CGFloat(EscenaSaludReglas.banda(b, largo: Double(lado == .abajo ? p.height : p.width)))
        }
        if meta == 2 { pideCuerpo = true }
        ir(min(1, meta))
        return true
    }
    /// «‹ ALMA»: la cámara vuelve por el mismo camino.
    func volver() { ir(0) }

    private func ir(_ meta: Int) {
        guard montada || meta > 0 else { return }
        if meta == 0 { pideCuerpo = false }
        if Double(meta) != tramo.meta || !montada {
            tramo = EscenaSaludReglas.sigue(tramo, meta: Double(meta), ahora: Date().timeIntervalSince1970, reducido: UIAccessibility.isReduceMotionEnabled)
            cuadro.reducido = tramo.reducido
            quieta = false; montada = true
            if reloj == nil {
                let l = CADisplayLink(target: self, selector: #selector(paso(_:)))
                l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
                l.add(to: .main, forMode: .common); reloj = l
            }
        }
        avisa?(tramo.paraPagina)
    }
    func captura(_ s: Double, acostado: Bool) { banda = 110; lado = acostado ? .izquierda : .abajo; montada = true; cuadro.s = s }
    /// Sin viaje: la página se recargó, cambió o empezó algo que ocupa el inicio.
    func corta() {
        reloj?.invalidate(); reloj = nil
        tramo = EscenaSaludReglas.Tramo(n: tramo.n)
        guard montada else { return }
        cuadro.s = 0; quieta = false; montada = false; pideCuerpo = false
        avisaCorte?()
    }

    @objc private func paso(_ l: CADisplayLink) {
        // La hora en que se va a ver este cuadro, no la de ahora.
        let hora = Date().timeIntervalSince1970 + max(0, l.targetTimestamp - CACurrentMediaTime())
        guard tramo.llego(hora) else { cuadro.s = tramo.punto(hora).s; return }
        reloj?.invalidate(); reloj = nil
        cuadro.s = tramo.meta
        if tramo.meta > 0 { quieta = true; UIAccessibility.post(notification: .screenChanged, argument: nil) }
        else { montada = false; pideCuerpo = false }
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
                SaludVista(escena: escena, viaje: alto)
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

/// El menú pidió Body con la escena puesta: por ahora abre Mi cuerpo, su pantalla de siempre.
struct EscenaPideCuerpo: ViewModifier {
    let escena: EscenaSalud?
    let abre: () -> Void
    func body(content: Content) -> some View {
        if let escena {
            // Cuando la cámara ya llegó: abrirlo antes cortaría el viaje.
            content.onReceive(escena.$pideCuerpo.combineLatest(escena.$quieta)) { pide, quieta in
                guard pide, quieta else { return }
                DispatchQueue.main.async { if escena.pideCuerpo { escena.pideCuerpo = false; abre() } }
            }
        } else { content }
    }
}

/// La figura sube derecho con la cámara, con su neblina por delante.
struct EscenaSube: ViewModifier {
    @ObservedObject var cuadro: EscenaSalud.Cuadro
    let alto: CGFloat
    func body(content: Content) -> some View {
        let r = EscenaSaludReglas.self, h = alto * CGFloat(r.neblina), velo = r.velo(cuadro.s, reducido: cuadro.reducido)
        content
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

/// Lo que va encima de la figura: llega cuando ella ya está, uno tras otro.
struct EscenaLlega: ViewModifier {
    @ObservedObject var cuadro: EscenaSalud.Cuadro
    let orden: Int
    func body(content: Content) -> some View {
        let k = EscenaSaludReglas.llega(orden, cuadro.s, reducido: cuadro.reducido)
        content.opacity(k).offset(y: cuadro.reducido ? 0 : 18 * CGFloat(1 - k)).allowsHitTesting(k > 0.9)
    }
}

extension View {
    /// Sin escena (Health en su pantalla de siempre) no cambia nada.
    @ViewBuilder func sube(_ e: EscenaSalud?, alto: CGFloat) -> some View {
        if let e { modifier(EscenaSube(cuadro: e.cuadro, alto: alto)) } else { self }
    }
    @ViewBuilder func llega(_ e: EscenaSalud?, _ orden: Int) -> some View {
        if let e { modifier(EscenaLlega(cuadro: e.cuadro, orden: orden)) } else { self }
    }
    /// Lo que solo le toca a Health en su pantalla: su fondo entero, la hora y los colores claros de la ventana.
    @ViewBuilder func enSuPantalla(_ si: Bool) -> some View {
        if si { background(Tinta.papel.ignoresSafeArea()).statusBarHidden(false).preferredColorScheme(.light) } else { self }
    }
}
