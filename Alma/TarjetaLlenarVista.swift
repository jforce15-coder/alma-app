import SwiftUI
import UIKit

/// El sí de la persona para llenar su tarjeta en UNA compra: solo lo crea la hoja, al tocar «Llenar» (su init es de este archivo).
/// TarjetaTelefono.leer lo pide: sin ese toque no hay forma de leer la tarjeta.
struct SiLlenar {
    let permiso: TarjetaReglas.Permiso
    fileprivate init(_ p: TarjetaReglas.Permiso) { permiso = p }
}

/// La hoja «Llenar tu tarjeta» (Hub Decisión 071): el sitio real de la pestaña y el monto, con «Llenar» y «No». Va antes de Face
/// ID, que se cumple solo con mirar el teléfono y casi nunca enseña su texto. En una ventana propia, encima de la
/// página: ella no la puede tapar ni tocar. Qué dice y cuándo procede: TarjetaTelefonoReglas (hoja, noLee, cuenta).
final class HojaLlenar {
    static let shared = HojaLlenar()
    typealias R = TarjetaTelefonoReglas
    /// La altura de «Alma cerrada» (LlaveAnillo) y de la tarjeta de la caja: la hoja va justo debajo, encima de todo lo demás.
    private static let cerrada = UIWindow.Level.alert.rawValue + 2
    private var ventana: UIWindow?
    private var contesta: ((R.Toque) -> Void)?

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.contesta?(.sinRespuesta) }
    }

    /// Contesta una sola vez, en el hilo de la pantalla: el sí, o el motivo de que no.
    func pedir(_ p: TarjetaReglas.Permiso, _ fin: @escaping (SiLlenar?, String?) -> Void) {
        guard ventana == nil, UIApplication.shared.applicationState == .active,
              let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              !escena.windows.contains(where: { !$0.isHidden && $0.windowLevel.rawValue >= Self.cerrada })   // con Alma cerrada no se pregunta nada
        else { fin(nil, R.noLee(.sinPantalla)); return }
        let salio = Date()
        contesta = { [weak self] t in
            if t == .llenar, !R.cuenta(tras: Date().timeIntervalSince(salio)) { return }
            guard let self, self.contesta != nil else { return }
            self.contesta = nil
            self.quitar()
            let no = R.noLee(t)
            fin(no == nil ? SiLlenar(p) : nil, no)
        }
        let v = UIWindow(windowScene: escena)
        v.windowLevel = UIWindow.Level(rawValue: Self.cerrada - 0.5)
        v.backgroundColor = .clear
        let raiz = UIHostingController(rootView: HojaLlenarVista(hoja: R.hoja(p)) { [weak self] t in self?.contesta?(t) })
        raiz.view.backgroundColor = .clear
        raiz.view.accessibilityViewIsModal = true
        v.rootViewController = raiz
        v.isHidden = false
        ventana = v
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        UIAccessibility.post(notification: .screenChanged, argument: raiz.view)
        DispatchQueue.main.asyncAfter(deadline: .now() + R.topeHoja) { [weak self, weak v] in
            guard let self, let v, self.ventana === v else { return }
            self.contesta?(.sinRespuesta)
        }
    }

    private func quitar() {
        ventana?.isHidden = true
        ventana?.rootViewController = nil
        ventana = nil
    }
}

/// Solo pinta. El sitio va entero (nunca cortado con «…»): es lo que hay que leer antes de tocar.
struct HojaLlenarVista: View {
    let hoja: TarjetaTelefonoReglas.Hoja
    let toca: (TarjetaTelefonoReglas.Toque) -> Void
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var sale = false
    private var c: TarjetaColores { TarjetaColores(oscuro: esquema == .dark) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(sale ? 0.5 : 0).ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing: 18) {
                Text(hoja.titulo).font(Tipo.sans(16, .semibold)).foregroundStyle(c.suave).accessibilityAddTraits(.isHeader)
                VStack(spacing: 6) {
                    Text(hoja.sitio).font(Tipo.sans(26, .semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text(hoja.monto).font(Tipo.serif(40)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                }
                Text(hoja.nota).font(Tipo.sans(14)).foregroundStyle(c.suave).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 8) {
                    TarjetaBoton(hoja.si, tono: .lleno, c) { toca(.llenar) }
                    TarjetaBoton(hoja.no, tono: .suave, c) { toca(.no) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
            .frame(maxWidth: 460)
            .foregroundStyle(c.tinta)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(c.fondo))
            .padding(.horizontal, 10).padding(.bottom, 8)
            .offset(y: sale || quieto ? 0 : 60).opacity(sale ? 1 : 0)
        }
        .onAppear { withAnimation(quieto ? .linear(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.9)) { sale = true } }
    }
}
