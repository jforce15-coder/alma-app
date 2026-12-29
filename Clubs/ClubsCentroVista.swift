import AVFoundation
import SwiftUI
import UIKit

/// El centro del Grupo privado (banco v2): el círculo grande con el halo, el anillo y la luz de adentro de la roca. En silencio
/// dice cuántas notas nuevas hay; tocarlo suena lo nuevo y, mientras suena, muestra a quien habla (T4): su video recortado en
/// el círculo, o su cara si mandó solo voz (si la nota es tuya, tu Foto que habla, que sigue tu voz), o la foto, o el texto en grande (que no se puede seleccionar), con su
/// nombre debajo, que entra con el resorte del botón (cubic-bezier 0,3 · 1,25 · 0,55 · 1 · 0,55 s), y la rayita del avance.
/// Tocarlo mientras suena, para (ClubsReproductor). Se mueve con ClubsCentroReglas (la cuenta de RocaPulso y RocaBrillo del
/// Núcleo común; nunca otra roca):
///   · en silencio respira «quieta» sin ningún bucle: la vista anima la fase del pulso (3,6 s, curva (1 − cos) / 2);
///   · con voz, `voz` trae la gelatina que avanza el único bucle de la escena (ClubsMovimiento): la de tu voz al grabar o la
///     envolvente de la nota que suena;
///   · con «Reducir movimiento», quieto, con el halo fijo y el nombre sin resorte.
struct ClubsCentroVista: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @ObservedObject var rep: ClubsReproductor
    let diametro: CGFloat
    /// Lo que la voz le hace (en silencio, la de fábrica: nada).
    var voz = ClubsCentroReglas.Voz()
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var respira = false

    init(estado: ClubsGrupoEstado, diametro: CGFloat, voz: ClubsCentroReglas.Voz = ClubsCentroReglas.Voz()) {
        _estado = ObservedObject(wrappedValue: estado)
        _rep = ObservedObject(wrappedValue: estado.reproductor)
        self.diametro = diametro
        self.voz = voz
    }

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        let c = ClubsCentroReglas.curva
        let disco = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        ZStack {
            ClubsCentroCuerpo(fase: respira ? 1 : 0, voz: voz, quieto: quieto, diametro: diametro, disco: disco,
                              contenido: contenido(disco: disco, tintas: t))
                .animation(respira ? Animation.timingCurve(c.0, c.1, c.2, c.3, duration: ClubsCentroReglas.mediaRespiracion)
                                        .repeatForever(autoreverses: true) : nil, value: respira)
            if !rep.sonando {
                Text(estado.cargando ? " " : ClubsCentroReglas.etiqueta(nuevas: estado.nuevas))
                    .font(Tema.letra(TemaReglas.subtitulo))
                    .foregroundStyle(t.principal)
            }
            ClubsCentroQuienHabla(rep: rep, grupo: estado.grupo, diametro: diametro, quieto: quieto)
        }
        .frame(width: diametro, height: diametro)
        .contentShape(Circle())
        .onTapGesture { tocar() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(etiquetaAccesible)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tocar() }
        .onAppear { respira = !quieto }
        .onChange(of: quieto) { _, q in respira = !q }
        .onDisappear { rep.parar() }
    }

    private func tocar() {
        guard !estado.cargando else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        rep.tocarCentro()
    }

    /// Lo que va adentro del círculo mientras suena (se mueve con él, como la roca).
    private func contenido(disco: UInt32, tintas: Tema.Tintas) -> AnyView? {
        guard let n = rep.actual else { return nil }
        let persona = estado.grupo.persona(n.de)
        // Tu Foto que habla (T3 de foto-que-habla): solo tu nota de solo voz, con el instante de este cuadro del bucle único.
        let habla = ClubsCentroReglas.hablaMiFoto(soloVoz: n.tipo == .voz, esMia: persona?.soyYo == true)
            ? estado.ventanilla.miFotoQueHabla(ahora: Date(), nivel: rep.nivel) : nil
        return AnyView(ClubsCentroNota(nota: n, persona: persona, player: rep.player,
                                       video: rep.conArchivo && n.tipo == .video, imagen: rep.imagen, diametro: diametro,
                                       disco: disco, tintas: tintas, habla: habla)
            .id(n.id))
    }

    private var etiquetaAccesible: String {
        if let n = rep.actual {
            let quien = estado.grupo.persona(n.de)?.nombre ?? "alguien"
            return "Parar: \(n.tipo.nombre) de \(quien)" + (rep.cola?.posicion.map { ", \($0)" } ?? "")
        }
        if rep.sonando { return "Parar las historias del grupo" }
        let nuevas = estado.nuevas
        return nuevas > 0 ? "Oír lo nuevo de las historias del grupo: " + ClubsCentroReglas.etiqueta(nuevas: nuevas)
                          : "Al día. Volver a oír las últimas historias del grupo"
    }
}

/// Lo que se ve de la nota que suena, adentro del círculo: el video (AVPlayerLayer), la cara quieta de quien habla, la foto
/// (o el dibujo del ejemplo, ClubsDibujo de T5) con su cara en chico, o el texto en grande, que no se puede seleccionar.
struct ClubsCentroNota: View {
    let nota: ClubsNota
    let persona: ClubsPersona?
    let player: AVPlayer
    let video: Bool
    let imagen: UIImage?
    let diametro: CGFloat
    let disco: UInt32
    let tintas: Tema.Tintas
    /// Tu Foto que habla (la da la Ventanilla); nil = la cara de siempre.
    var habla: AnyView? = nil

    var body: some View {
        let d = diametro
        ZStack {
            Circle().fill(Tema.color(disco))
            switch nota.tipo {
            case .video:
                if video { ClubsVideoCirculo(player: player) } else { cara(d) }
            case .voz:
                if let habla { habla.frame(width: d, height: d) } else { cara(d) }
            case .foto, .moment:
                if let i = imagen {
                    Image(uiImage: i).resizable().scaledToFill().frame(width: d, height: d).clipped()
                } else {
                    ClubsDibujo(nombre: nota.dibujo ?? "", llenar: true).frame(width: d, height: d)
                }
                if let p = persona {
                    ClubsCaraVista(persona: p, tam: d * 0.28)
                        .padding(d * 0.1)
                        .frame(width: d, height: d, alignment: .topTrailing)
                }
            case .texto:
                Text("«" + nota.texto + "»")
                    .font(Tema.letra(TemaReglas.titulo))
                    .foregroundStyle(tintas.principal)
                    .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .minimumScaleFactor(0.55)
                    .textSelection(.disabled)
                    .padding(.horizontal, d * 0.15)
                    .padding(.top, d * 0.12)
                    .padding(.bottom, d * 0.28)
            }
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
    }

    @ViewBuilder private func cara(_ d: CGFloat) -> some View {
        if let p = persona { ClubsCaraVista(persona: p, tam: d) } else { Circle().fill(tintas.suave.opacity(0.3)) }
    }
}

/// Debajo de quien habla: un velo, su nombre en una pastilla («icono Abril · 2 de 5») que entra con el resorte del botón, y
/// la rayita del avance (una animación lineal de SwiftUI por nota: sin bucle propio).
struct ClubsCentroQuienHabla: View {
    @ObservedObject var rep: ClubsReproductor
    let grupo: ClubsGrupo
    let diametro: CGFloat
    let quieto: Bool
    @State private var avance = 0.0

    var body: some View {
        let d = diametro
        ZStack {
            if let n = rep.actual {
                LinearGradient(colors: [Tema.color(0x221C1E, 0), Tema.color(0x221C1E, 0.58)], startPoint: .top, endPoint: .bottom)
                    .frame(height: d * 0.44)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
                VStack(spacing: d * 0.035) {
                    pastilla(n)
                        .id(n.id)
                        .transition(.asymmetric(insertion: .scale(scale: 0.82).combined(with: .opacity).combined(with: .offset(y: 9)),
                                                removal: .opacity))
                    Capsule()
                        .fill(Tema.color(TemaReglas.blanco, 0.35))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Tema.color(TemaReglas.blanco)).scaleEffect(x: avance, y: 1, anchor: .leading)
                        }
                        .frame(width: d * 0.56, height: 3)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, d * 0.065)
            }
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
        .allowsHitTesting(false)
        .animation(quieto ? nil : .timingCurve(0.3, 1.25, 0.55, 1, duration: 0.55), value: rep.actual?.id)
        .onChange(of: rep.actual?.id) { _, _ in empezarAvance() }
        .onAppear { empezarAvance() }
    }

    private func empezarAvance() {
        var sin = Transaction()
        sin.disablesAnimations = true
        withTransaction(sin) { avance = 0 }
        guard rep.actual != nil else { return }
        let dura = rep.duracion
        DispatchQueue.main.async { withAnimation(.linear(duration: dura)) { avance = 1 } }
    }

    private func pastilla(_ n: ClubsNota) -> some View {
        HStack(spacing: 4) {
            Image(systemName: Self.icono(n.tipo)).font(.system(size: 11, weight: .semibold))
            Text(grupo.persona(n.de)?.nombre ?? "Alguien")
                .font(Tema.letra(TemaReglas.nota, .seminegrita))
                .lineLimit(1)
            if let pos = rep.cola?.posicion {
                Text(pos).font(Tema.letra(TemaReglas.etiqueta, .seminegrita)).opacity(0.85)
            }
        }
        .foregroundStyle(Tema.color(0xFFFDFB))
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .padding(.vertical, 2)
        .background(Capsule().fill(Tema.color(0x221C1E, 0.66)))
        .frame(maxWidth: diametro * 0.82)
    }

    /// El icono de la pastilla: video, voz, foto, Moment o texto.
    static func icono(_ t: ClubsTipoNota) -> String {
        switch t {
        case .video: return "video.fill"
        case .voz: return "mic.fill"
        case .foto: return "camera.fill"
        case .moment: return "sparkles"
        case .texto: return "keyboard"
        }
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
    /// Lo que suena (T4): va sobre el disco y bajo la luz, y se mueve con el círculo.
    var contenido: AnyView? = nil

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
            if let contenido { contenido }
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
