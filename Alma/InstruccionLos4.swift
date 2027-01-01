import SwiftUI

/// La instrucción de Los 4 que siempre se puede leer entera (InstruccionReglas): la frase corta y, al tocarla, todo lo demás ahí
/// mismo. La letra crece con la del aparato: con letra muy grande el resto se desliza, nunca se corta. Los colores los pone el
/// aviso que la lleva.
struct InstruccionLos4: View {
    let texto: InstruccionReglas.Texto
    /// Un renglón chico debajo («Los agentes no miran», el sitio).
    var nota = ""
    let tinta: Color
    let suave: Color
    @Binding var abierta: Bool
    /// Sin esto, lo completo sale debajo de la frase. Con esto lo pinta quien la lleva (InstruccionCompleta), sobre la página.
    var aparte = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        Button { withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.18)) { abierta.toggle() } } label: {
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(texto.corta).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(tinta)
                        .fixedSize(horizontal: false, vertical: true)
                    if !nota.isEmpty { Text(nota).font(Tema.letra(TemaReglas.nota)).foregroundStyle(suave).fixedSize(horizontal: false, vertical: true) }
                    if abierta && !aparte && texto.seAbre { InstruccionCompleta(texto: texto, tinta: tinta).padding(.top, 4) }
                }
                .multilineTextAlignment(.leading)
                if texto.seAbre {
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(suave)
                        .rotationEffect(.degrees(abierta ? 180 : 0))
                }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!texto.seAbre)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texto.dicho + (nota.isEmpty ? "" : ". " + nota))
        .accessibilityHint(texto.seAbre ? (abierta ? "Toca para cerrarla" : "Toca para verla completa") : "")
        .accessibilityAddTraits(texto.seAbre ? .isButton : [])
    }
}

/// Todo el texto. Si no cabe (letra muy grande, el teléfono acostado), se desliza.
struct InstruccionCompleta: View {
    let texto: InstruccionReglas.Texto
    let tinta: Color
    /// Lo más alto que ocupa antes de deslizarse.
    var alto: CGFloat = 260
    @State private var mide: CGFloat = 0
    var body: some View {
        ScrollView {
            letra.background(GeometryReader { g in
                Color.clear.onAppear { mide = g.size.height }.onChange(of: g.size.height) { _, h in mide = h }
            })
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(mide, 20), alto))
    }
    private var letra: some View {
        Text(texto.completa).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tinta)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}
