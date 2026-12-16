import SwiftUI

/// El centro del Grupo privado (banco v2): el círculo grande con el halo, el anillo y la luz de adentro de la roca, y encima
/// cuántas notas nuevas hay (T4 pone a quien habla con su nombre). Se mueve con ClubsCentroReglas (la cuenta de RocaPulso y
/// RocaBrillo del Núcleo común; nunca otra roca):
///   · en silencio respira «quieta» sin ningún bucle: la vista anima la fase del pulso (3,6 s, curva (1 − cos) / 2);
///   · con voz, `voz` trae la gelatina que avanza el único bucle de la escena (ClubsMovimiento);
///   · con «Reducir movimiento», quieto y con el halo fijo.
struct ClubsCentroVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    let diametro: CGFloat
    /// Lo que la voz le hace (en silencio, la de fábrica: nada).
    var voz = ClubsCentroReglas.Voz()
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var respira = false

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        let c = ClubsCentroReglas.curva
        ZStack {
            ClubsCentroCuerpo(fase: respira ? 1 : 0, voz: voz, quieto: quieto, diametro: diametro,
                              disco: ClubsTema.tarjeta(fondo, oscuro: oscuro))
                .animation(respira ? Animation.timingCurve(c.0, c.1, c.2, c.3, duration: ClubsCentroReglas.mediaRespiracion)
                                        .repeatForever(autoreverses: true) : nil, value: respira)
            Text(estado.cargando ? " " : ClubsCentroReglas.etiqueta(nuevas: estado.nuevas))
                .font(Tema.letra(TemaReglas.subtitulo))
                .foregroundStyle(t.principal)
        }
        .frame(width: diametro, height: diametro)
        .accessibilityElement(children: .combine)
        .onAppear { respira = !quieto }
        .onChange(of: quieto) { _, q in respira = !q }
    }
}

/// El cuerpo del círculo: halo, anillo, disco y luz, que crecen, se estiran y se aplastan juntos (un solo objeto, como la
/// roca); el halo y la luz solo cambian aparte su brillo. Animable: la fase del pulso la anima SwiftUI (sin bucle propio).
struct ClubsCentroCuerpo: View, Animatable {
    var fase: Double
    let voz: ClubsCentroReglas.Voz
    let quieto: Bool
    let diametro: CGFloat
    let disco: UInt32

    var animatableData: Double {
        get { fase }
        set { fase = newValue }
    }

    /// Los colores de la luz de adentro, los de reposo de la roca (3 del núcleo y 3 del tinte).
    private static let luz = RocaBrillo.colores(nil)
    private static let halo = RocaTokens.haloAlma.map { Gradient.Stop(color: Tema.color($0.color), location: $0.en) }

    var body: some View {
        let c = ClubsCentroReglas.cuadro(fase: fase, voz: voz, quieto: quieto)
        let d = diametro
        let aplasta = RocaTokens.Gelatina.aplasta
        return ZStack {
            brillo(d).opacity(c.halo)
            anillo(d)
            Circle().fill(Tema.color(disco))
            luzDeAdentro(d).opacity(c.luz).blendMode(.screen)
        }
        .frame(width: d, height: d)
        .scaleEffect(c.escala)
        .rotationEffect(.radians(c.angulo))
        .scaleEffect(x: 1 + c.estira, y: 1 - c.estira * aplasta)
        .rotationEffect(.radians(-c.angulo))
        .accessibilityHidden(true)
    }

    /// El halo de la roca: su degradado, que sale RocaTokens.brilloAfuera × d del círculo, con su máscara.
    private func brillo(_ d: CGFloat) -> some View {
        let R = d * (0.5 + CGFloat(RocaTokens.brilloAfuera))
        let mascara = RocaTokens.brilloParadas.map { p in
            Gradient.Stop(color: .black.opacity(p.alfa), location: max(0, min(1, (R - CGFloat(p.desdeBorde) * d) / R)))
        }.sorted { $0.location < $1.location }
        return Circle()
            .fill(LinearGradient(stops: Self.halo, startPoint: .top, endPoint: .bottom))
            .frame(width: 2 * R, height: 2 * R)
            .mask(RadialGradient(stops: mascara, center: .center, startRadius: 0, endRadius: R))
    }

    /// El anillo de la roca: una banda fina con el mismo degradado, justo afuera del círculo.
    private func anillo(_ d: CGFloat) -> some View {
        let banda = max(RocaTokens.anilloBandaMin, d * CGFloat(RocaTokens.anilloBanda))
        return Circle()
            .strokeBorder(LinearGradient(stops: Self.halo, startPoint: .top, endPoint: .bottom), lineWidth: banda)
            .frame(width: d + 2 * banda, height: d + 2 * banda)
    }

    /// La luz de adentro (la de RocaBrillo): el núcleo blanco cálido sobre el tinte melocotón.
    private func luzDeAdentro(_ d: CGFloat) -> some View {
        let k = Self.luz
        return ZStack {
            LinearGradient(colors: [Tema.color(k[3]), Tema.color(k[4]), Tema.color(k[5])], startPoint: .leading, endPoint: .trailing)
            RadialGradient(stops: [.init(color: Tema.color(k[0], 0.95), location: 0),
                                   .init(color: Tema.color(k[1], 0.6), location: 0.36),
                                   .init(color: Tema.color(k[2], 0), location: 0.8)],
                           center: .center, startRadius: 0, endRadius: d / 2)
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
    }
}
