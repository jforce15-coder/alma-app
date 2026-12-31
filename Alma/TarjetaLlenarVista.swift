import SwiftUI
import UIKit

/// La hoja «Llenar tu tarjeta» (Hub Decisión 071): el sitio real de la pestaña y el monto, con «Llenar» y «No». Va antes de Face
/// ID, que se cumple solo con mirar el teléfono y casi nunca enseña su texto. En una ventana propia, encima de la
/// página: ella no la puede tapar ni tocar. Qué dice, qué toque cuenta y quién crea el sí
/// que pide TarjetaTelefono.leer: TarjetaTelefonoReglas (Hoja, Pregunta, Descanso).
final class HojaLlenar {
    static let shared = HojaLlenar()
    typealias R = TarjetaTelefonoReglas
    /// La altura de «Alma cerrada» (LlaveAnillo) y de la tarjeta de la caja: la hoja va justo debajo, encima de todo lo demás.
    private static let cerrada = UIWindow.Level.alert.rawValue + 2
    private var ventana: VentanaLlenar?
    private var contesta: ((R.Toque) -> Void)?
    private var pregunta: R.Pregunta?
    private var descanso = R.Descanso()

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.contesta?(.sinRespuesta) }
    }

    /// Contesta una sola vez, en el hilo de la pantalla: el sí, o cómo terminó. Pide la compra ya mirada (TarjetaReglas.lista).
    func pedir(_ l: TarjetaReglas.Lista, _ fin: @escaping (R.Pregunta.Respuesta) -> Void) {
        guard ventana == nil, UIApplication.shared.applicationState == .active,
              let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              !escena.windows.contains(where: { !$0.isHidden && $0.windowLevel.rawValue >= Self.cerrada })   // con Alma cerrada no se pregunta nada
        else { fin(.no(.sinPantalla)); return }
        guard let nueva = R.Pregunta(l, descanso) else { fin(.no(.descansa)); return }
        pregunta = nueva
        contesta = { [weak self] t in
            guard let self, self.contesta != nil, let r = self.pregunta?.toca(t) else { return }   // el toque todavía no cuenta
            if case .no(.no) = r { self.dijoNo(l.permiso.sitio) }
            self.contesta = nil
            self.quitar()
            fin(r)
        }
        let v = VentanaLlenar(windowScene: escena)
        v.dedo = { [weak self] in self?.pregunta?.dedo() }
        v.windowLevel = UIWindow.Level(rawValue: Self.cerrada - 0.5)
        v.backgroundColor = .clear
        let raiz = UIHostingController(rootView: HojaLlenarVista(hoja: nueva.hoja) { [weak self] t in self?.contesta?(t) })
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

    /// Juan tocó «No llenar» en Face ID: es el mismo no, y la hoja también descansa en ese sitio.
    func dijoNo(_ sitio: String) { descanso.dijoNo(sitio) }

    private func quitar() {
        ventana?.isHidden = true
        ventana?.rootViewController = nil
        ventana = nil
        pregunta = nil
    }
}

/// La ventana de la hoja: avisa de cada dedo que baja, en cualquier parte de ella (TarjetaTelefonoReglas.Pregunta.dedo).
private final class VentanaLlenar: UIWindow {
    var dedo: (() -> Void)?
    override func sendEvent(_ event: UIEvent) {
        if event.type == .touches, event.allTouches?.contains(where: { $0.phase == .began }) == true { dedo?() }
        super.sendEvent(event)
    }
}

/// Solo pinta. La dirección va entera (nunca cortada con «…»), con el sitio autorizado resaltado: es lo que hay que leer antes de tocar.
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
                    (Text(hoja.antes).font(Tipo.sans(20)).foregroundColor(c.suave) + Text(hoja.sitio).font(Tipo.sans(26, .semibold)))
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text(hoja.monto).font(Tipo.numero(40)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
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
