import SwiftUI
import UIKit

/// El aviso que sale de la isla (AvisoDeIslaReglas), para las pantallas propias a pantalla completa y sin barra de estado: la
/// del Xbox. Se esconde solo a los 2 minutos, al tocarlo o al subirlo; también cuando quien lo puso deja texto en nil.
/// Escondido no se ve ni recibe toques. Con «reducir movimiento», aparece y se va sin viaje.
struct AvisoDeIsla: View {
    typealias R = AvisoDeIslaReglas
    @Binding var texto: String?
    /// Lo último que dijo: sigue escrito mientras la pieza vuelve a la isla.
    @State private var dicho = ""
    @State private var abierto = false
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        GeometryReader { g in
            let o = g.safeAreaInsets
            pieza(aparato(CGSize(width: g.size.width + o.leading + o.trailing, height: g.size.height + o.top + o.bottom), arriba: o.top))
                .offset(x: -o.leading, y: -o.top)
        }
        .allowsHitTesting(abierto)
        .onAppear { cambia(texto) }
        .onChange(of: texto) { _, t in cambia(t) }
        .task(id: texto) {
            guard texto != nil else { return }
            try? await Task.sleep(nanoseconds: UInt64(R.dura * 1_000_000_000))
            if !Task.isCancelled { texto = nil }
        }
    }

    private func pieza(_ ap: AlmaEnIslaReglas.Aparato) -> some View {
        let mide = alto(R.anchoTexto(ap)), lleno = R.abierto(ap, texto: mide), f = abierto || quieto ? lleno : R.escondido(ap)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: f.radio, style: .continuous).fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: f.radio, style: .continuous).strokeBorder(Color.white.opacity(abierto ? 0.16 : 0), lineWidth: 0.5))
                .frame(width: f.rect.width, height: f.rect.height)
                .position(x: f.rect.midX, y: f.rect.midY)
            Text(dicho)
                .font(Font(Self.letra))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(width: R.anchoTexto(ap), height: mide)
                .position(x: lleno.rect.midX, y: R.arribaTexto(ap) + mide / 2)
                .opacity(abierto ? 1 : 0)
        }
        .opacity(abierto ? 1 : 0)
        .contentShape(Path(roundedRect: lleno.rect, cornerRadius: lleno.radio))
        .onTapGesture { texto = nil }
        .gesture(DragGesture(minimumDistance: 8).onEnded { if $0.translation.height < R.subir { texto = nil } })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dicho)
        .accessibilityHint("Toca para esconder")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { texto = nil }
        .accessibilityHidden(!abierto)
    }

    private func cambia(_ t: String?) {
        if let t { dicho = t; UIAccessibility.post(notification: .announcement, argument: t) }
        withAnimation(quieto ? IslaSimuladaVista.suave : IslaSimuladaVista.muelle) { abierto = t != nil }
    }

    private static var letra: UIFont { UIFont.preferredFont(forTextStyle: .footnote) }
    private func alto(_ ancho: CGFloat) -> CGFloat {
        ceil((dicho as NSString).boundingRect(with: CGSize(width: ancho, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                              attributes: [.font: Self.letra], context: nil).height) + 2
    }
    private func aparato(_ v: CGSize, arriba: CGFloat) -> AlmaEnIslaReglas.Aparato {
        let pantalla = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.bounds.size }.first ?? v
        return AlmaEnIslaReglas.siempre(AlmaEnIslaReglas.isla(ancho: v.width, alto: v.height, arriba: arriba, pantalla: pantalla), ancho: v.width, arriba: arriba)
    }
}
