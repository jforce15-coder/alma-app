import CoreMotion
import SwiftUI

/// El nivelador: la calibración del estabilizador (Juan, 11-dic-2026: «el botón roca es el nivelador: aparece una línea y la
/// roca se balancea sobre ella como en un subibaja, siguiendo la inclinación real del teléfono… cuando queda en equilibrio,
/// toca Aceptar y se guarda la calibración sola»). Se abre desde Wearables → Estabilizador → «Calibrar con la roca».
/// La lógica pura (ángulos, suavizado, ±1°, tiempo quieto, lo que se guarda) está en NiveladorReglas.swift.
/// · La tabla (la línea del horizonte) se inclina con el teléfono, el doble para que 1° se note; la roca rueda hacia el
///   lado que quedó abajo con el resorte de seguir de la roca (RocaTokens.Resortes.seguir). Nivelado: se aquieta al medio y
///   su brillo se tiñe del color de la alegría (cara.expresiones.alegre de ds/tokens/roca.json), con un toque del teléfono.
/// · La roca es RocaAlma, la única (nada de copias ni de luz encima). Con «reducir movimiento» la roca no rueda ni rebota:
///   cambia de lugar sin animación.
/// · Mide con CoreMotion del iPhone (la medida fiable); si el estabilizador está conectado, al aceptar se guarda también
///   su error de cero contra el iPhone. No le manda nada al estabilizador.
struct NiveladorVista: View {
    @StateObject private var m = NiveladorModelo()
    @ObservedObject private var servicio = EstabilizadorServicio.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var listo = false

    /// El brillo de «nivelado»: la luz de la expresión «alegre» de la roca (ds/tokens/roca.json, cara.expresiones.alegre.luz).
    static let luzNivelado: UInt32 = 0xFFD98A
    private let diametro = RocaTokens.Tam.boton

    var body: some View {
        let md = m.medidor
        VStack(spacing: 0) {
            HStack {
                Text("CALIBRAR").tracking(1.4).font(WTipo.sans(11, .semibold)).foregroundStyle(WColor.suave)
                Spacer()
                Button { cerrar() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                        .background(Circle().fill(WColor.linea.opacity(0.5)))
                }
                .accessibilityLabel("Cerrar")
            }
            .padding(.top, 10)
            Text("El nivelador").font(WTipo.serif(36)).frame(maxWidth: .infinity, alignment: .leading)
            Text("Con el teléfono en el estabilizador, muévelo hasta que la roca se quede quieta al medio de la línea.")
                .font(WTipo.sans(13.5)).foregroundStyle(WColor.suave).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 12)
            subibaja(md)
            Spacer(minLength: 12)
            lectura(md)
            aceptar(md)
            Text(nota).font(WTipo.sans(11.5)).foregroundStyle(WColor.suave).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .foregroundStyle(WColor.tinta)
        .background(WColor.fondo.ignoresSafeArea())
        .onAppear { m.empezar() }
        .onDisappear { m.parar() }
    }

    /// La tabla con la roca encima. La roca rueda: se mueve sobre la tabla y gira lo que rodaría (salvo reducir movimiento).
    private func subibaja(_ md: Nivelador.Medidor) -> some View {
        let r = md.roll ?? 0
        return GeometryReader { geo in
            let ancho = min(geo.size.width, 440)
            let recorrido = max(0, (ancho - diametro) / 2)
            let x = CGFloat(Nivelador.posicion(r)) * recorrido
            ZStack {
                Rectangle().fill(WColor.suave.opacity(0.25)).frame(width: 1, height: 24).offset(y: 12)
                Capsule().fill(md.nivelado ? Tinta.peach : WColor.tinta.opacity(0.7)).frame(width: ancho, height: 3)
                RocaAlma(diametro: diametro, luzColor: md.nivelado ? Self.luzNivelado : nil)
                    .rotationEffect(.radians(quieto ? 0 : Double(x / (diametro / 2))))
                    .offset(x: x, y: -(diametro / 2) - 1.5)
            }
            .rotationEffect(.degrees(Nivelador.inclinacion(r)))
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(quieto ? nil : .spring(response: RocaTokens.Resortes.seguir[0], dampingFraction: RocaTokens.Resortes.seguir[1]), value: r)
        }
        .frame(height: diametro * 2.6)
        .opacity(md.estado == .acostado ? 0.4 : 1)
        .accessibilityElement()
        .accessibilityLabel(md.nivelado ? "Nivelado" : "Inclinado " + Nivelador.grados(r))
    }

    private func lectura(_ md: Nivelador.Medidor) -> some View {
        VStack(spacing: 6) {
            Text(md.roll.map { Nivelador.grados($0) } ?? "—").font(WTipo.serif(44, .medium)).monospacedDigit()
            Text(Nivelador.consejo(md)).font(WTipo.sans(14, .medium)).multilineTextAlignment(.center)
                .foregroundStyle(md.nivelado ? Tinta.peach : WColor.tinta)
            ProgressView(value: md.progreso(t: m.t)).tint(Tinta.peach).frame(width: 120).opacity(md.estado == .casi ? 1 : 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func aceptar(_ md: Nivelador.Medidor) -> some View {
        Button {
            guard let c = Nivelador.calibrar(md, estabilizador: servicio.conectado ? servicio.actitud : nil,
                                             fecha: Date().timeIntervalSince1970) else { return }
            servicio.guardar(c)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            listo = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { cerrar() }
        } label: {
            Text(listo ? "Guardado" : "Aceptar").font(WTipo.sans(16, .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Tinta.peach.opacity(md.nivelado || listo ? 1 : 0.35)))
        }
        .buttonStyle(Presion())
        .disabled(!md.nivelado || listo)
        .padding(.top, 18)
        .accessibilityHint(md.nivelado ? "Guarda la calibración" : "Se activa cuando la roca queda en equilibrio")
    }

    private var nota: String {
        let base = "Es una calibración de Alma: no le manda nada al estabilizador."
        if servicio.conectado && servicio.actitud != nil { return base + " Con el estabilizador conectado, también se guarda su cero." }
        return base + " El estabilizador no está conectado: se guarda solo el nivel del iPhone."
    }
}

/// Lee CoreMotion a 30 por segundo y se lo da al medidor. Toque del teléfono al nivelarse.
final class NiveladorModelo: ObservableObject {
    @Published private(set) var medidor = Nivelador.Medidor()
    @Published private(set) var t = 0.0
    private let movimiento = CMMotionManager()
    private let toque = UINotificationFeedbackGenerator()

    func empezar() {
        guard movimiento.isDeviceMotionAvailable, !movimiento.isDeviceMotionActive else { return }
        toque.prepare()
        movimiento.deviceMotionUpdateInterval = 1.0 / 30
        movimiento.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self, let d else { return }
            let u = d.userAcceleration
            let sacudida = (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot()
            let ahora = ProcessInfo.processInfo.systemUptime
            var md = self.medidor
            if md.medir(gx: d.gravity.x, gy: d.gravity.y, gz: d.gravity.z, sacudida: sacudida, t: ahora) {
                self.toque.notificationOccurred(.success)
            }
            self.medidor = md
            self.t = ahora
        }
    }

    func parar() { movimiento.stopDeviceMotionUpdates() }
}
