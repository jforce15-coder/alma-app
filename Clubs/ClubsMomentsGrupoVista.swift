import AVFoundation
import SwiftUI
import UIKit

/// LOS MOMENTS EN EL GRUPO (T5; banco v2, cap-v2-moments). Junto a cada persona, el circulito de sus Moments vigentes
/// (ClubsCirculitoMoments: con anillo si hay uno que no viste). Tocarlo abre una hoja sólida encima del grupo y dentro de él
/// (ClubsHojaMoments, dentro de ClubsPrivado: nunca una .sheet aparte) con sus Moments sin sonido, uno tras otro, con su
/// barra de tiempo; la nota del grupo sigue sonando y arriba se ve en chico quién habla. Al cerrarla quedan vistos.
/// Nada sale del grupo: sin compartir, copiar, arrastrar ni guardar en Fotos; el video va por AVPlayerLayer, mudo, sin
/// pantalla externa ni PiP (spec A.10). La lógica: ClubsMomentsGrupoReglas.

/// La hoja encima del grupo (60 % de alto, desde abajo), con su entrada de resorte; con «Reducir movimiento», aparece.
struct ClubsHojaMoments: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if let p = estado.momentsDe {
                    ClubsPrivado {
                        ClubsMomentsGrupoVista(estado: estado, grabar: estado.grabar, persona: p)
                    }
                    .frame(height: max(260, g.size.height * ClubsMomentsGrupoReglas.hojaAlto))
                    .transition(quieto ? .opacity : .move(edge: .bottom))
                    .id(p.id)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .animation(quieto ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: estado.momentsDe?.id)
    }
}

/// La hoja con los Moments de una persona: las barritas, quién es (y cuándo, «1 de 2»), quién suena en el grupo, cerrar, y
/// su Moment. Tocar a la derecha pasa al siguiente y a la izquierda vuelve; bajarla la cierra.
struct ClubsMomentsGrupoVista: View {
    typealias R = ClubsMomentsGrupoReglas
    @ObservedObject var estado: ClubsGrupoEstado
    @ObservedObject var grabar: ClubsGrabarControl
    let persona: ClubsPersona
    @State private var lista: [ClubsMoment] = []
    @State private var k = 0
    @State private var avance = 0.0
    /// Cambia con cada Moment que empieza: reinicia su barra y su reloj (.task(id:)).
    @State private var vuelta = 0
    @State private var bajar: CGFloat = 0
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let hoja = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let t = Tema.tintas(sobre: hoja)
        let linea = Tema.color(TemaReglas.bordeAviso(oscuro: oscuro))
        VStack(spacing: 8) {
            barras(t: t, linea: linea)
            cabecera(t: t, linea: linea)
            if lista.indices.contains(k) {
                ClubsVerMoment(moment: lista[k], fondo: fondo, siguiente: { ir(1) }, anterior: { ir(-1) })
                    .id(lista[k].id)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 10)
        .background(UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 14, bottomTrailingRadius: 14,
                                           topTrailingRadius: 22, style: .continuous).fill(Tema.color(hoja)))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 14, bottomTrailingRadius: 14,
                                        topTrailingRadius: 22, style: .continuous).stroke(linea, lineWidth: 1))
        .shadow(color: Tema.color(TemaReglas.tinta, 0.18), radius: 15, y: -10)
        .padding(.horizontal, 6)
        .offset(y: max(0, bajar))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { bajar = $0.translation.height }
                .onEnded { v in
                    if v.translation.height > R.hojaCerrarAlBajar { estado.cerrarMoments() }
                    else { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { bajar = 0 } }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Moments de " + persona.nombre)
        .accessibilityAction(.escape) { estado.cerrarMoments() }
        .onAppear {
            lista = R.vigentes(estado.moments, de: persona.id, ahora: Date())
            k = R.empezar(lista)
            vuelta += 1
        }
        .task(id: vuelta) { await correr() }
    }

    // MARK: - Partes

    private func barras(t: Tema.Tintas, linea: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(R.barras(total: lista.count, actual: k, avance: avance).enumerated()), id: \.offset) { _, f in
                Capsule().fill(linea)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in Capsule().fill(t.principal).frame(width: g.size.width * CGFloat(f)) }
                    }
                    .frame(height: 3)
                    .clipShape(Capsule())
            }
        }
        .accessibilityHidden(true)
    }

    private func cabecera(t: Tema.Tintas, linea: Color) -> some View {
        HStack(spacing: 8) {
            ClubsCaraVista(persona: persona, tam: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(persona.nombre)
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(t.principal)
                    .lineLimit(1)
                if lista.indices.contains(k) {
                    Text(R.detalle(lista[k], numero: k + 1, de: lista.count, ahora: Date()))
                        .font(Tema.letra(TemaReglas.etiqueta))
                        .foregroundStyle(t.suave)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ClubsSuenaEnChico(suena: R.suena(grabando: grabar.grabando, nota: estado.suena,
                                             nombre: { estado.grupo.persona($0)?.nombre }),
                              cara: caraQueSuena, alt: ClubsTema.fondo(esquema == .dark), tintas: t, linea: linea)
            Button { estado.cerrarMoments() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(t.principal)
                    .frame(width: 44, height: 44)
                    .overlay(Circle().stroke(linea, lineWidth: 1).padding(4))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar los Moments")
        }
    }

    /// La cara de quien suena (o la tuya si grabas).
    private var caraQueSuena: ClubsPersona? {
        if grabar.grabando { return estado.grupo.yo }
        return estado.suena.flatMap { estado.grupo.persona($0.de) }
    }

    // MARK: - Uno tras otro

    private func ir(_ paso: Int) {
        if let n = R.ir(k, paso: paso, de: lista.count) {
            k = n
            vuelta += 1
        } else {
            estado.cerrarMoments()
        }
    }

    /// Su barra se llena en lo que dura y luego pasa al siguiente (o cierra). Cambiar de Moment cancela el reloj anterior.
    private func correr() async {
        guard lista.indices.contains(k) else { return }
        let m = lista[k]
        let d = R.segundos(video: await Self.duracion(m))
        var sin = Transaction()
        sin.disablesAnimations = true
        withTransaction(sin) { avance = 0 }
        try? await Task.sleep(nanoseconds: 40_000_000)   // un cuadro: la barra arranca de cero
        if Task.isCancelled { return }
        withAnimation(.linear(duration: d)) { avance = 1 }
        try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000))
        if Task.isCancelled { return }
        ir(1)
    }

    /// Lo que dura un Moment con video (nil: dibujado o sin archivo).
    private static func duracion(_ m: ClubsMoment) async -> Double? {
        guard let a = m.archivo else { return nil }
        return try? await AVURLAsset(url: URL(fileURLWithPath: a)).load(.duration).seconds
    }
}

/// En chico, arriba de la hoja: quién suena en el grupo (su cara con el aro coral), «Tú grabas» o «El grupo · en silencio».
struct ClubsSuenaEnChico: View {
    let suena: ClubsMomentsGrupoReglas.Suena
    let cara: ClubsPersona?
    /// El fondo del grupo (la píldora va en ese tono, sobre la hoja).
    let alt: UInt32
    let tintas: Tema.Tintas
    let linea: Color

    var body: some View {
        let on = suena != .silencio
        HStack(spacing: 6) {
            ZStack {
                if let c = cara, on {
                    ClubsCaraVista(persona: c, tam: 26)
                } else {
                    Circle().fill(Tema.color(alt))
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(tintas.suave)
                }
            }
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Tema.color(TemaReglas.coral), lineWidth: on ? 2 : 0).padding(-1))
            .opacity(on ? 1 : 0.6)
            VStack(alignment: .leading, spacing: 0) {
                Text(suena.titulo)
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(tintas.principal)
                Text(suena.detalle)
                    .font(Tema.letra(TemaReglas.etiqueta))
                    .foregroundStyle(tintas.suave)
            }
            .lineLimit(1)
        }
        .padding(.leading, 3)
        .padding(.trailing, 9)
        .frame(minHeight: 32)
        .background(Capsule().fill(Tema.color(alt)))
        .overlay(Capsule().stroke(linea, lineWidth: 1))
        .frame(maxWidth: 150, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(suena.titulo + ", " + suena.detalle)
    }
}

/// Un Moment en la hoja: su video mudo o su dibujo, el ícono de sin sonido, su pie, y las dos mitades para ir y volver.
struct ClubsVerMoment: View {
    let moment: ClubsMoment
    let fondo: UInt32
    let siguiente: () -> Void
    let anterior: () -> Void

    var body: some View {
        let velo = Tema.color(0xF7F5F2, 0.86)
        let tinta = Tema.color(TemaReglas.tinta)
        ZStack {
            Tema.color(moment.dibujo.map { ClubsDibujo.fondo($0) } ?? fondo)
            if let a = moment.archivo {
                ClubsVideoMudo(url: URL(fileURLWithPath: a))
            } else if let d = moment.dibujo {
                ClubsDibujo(nombre: d)
            }
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(perform: anterior)
                    .accessibilityElement()
                    .accessibilityLabel("Moment anterior")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { anterior() }
                Color.clear
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(perform: siguiente)
                    .accessibilityElement()
                    .accessibilityLabel("Moment siguiente")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { siguiente() }
            }
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "speaker.slash.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tinta)
                .frame(width: 28, height: 28)
                .background(Circle().fill(velo))
                .padding(10)
                .accessibilityLabel("Sin sonido")
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomLeading) {
            Text(moment.titulo)
                .font(Tema.letra(TemaReglas.nota, .seminegrita))
                .foregroundStyle(tinta)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(velo))
                .padding(10)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// El circulito de Moments junto a una persona (banco v2, .mo): su Moment vigente más nuevo, con el anillo coral si hay uno
/// que no viste y una línea fina si ya los viste. El área de toque es más grande que el dibujo.
struct ClubsCirculitoMoments: View {
    let circulito: ClubsMomentsGrupoReglas.Circulito
    let persona: ClubsPersona
    let diametro: CGFloat
    let fondo: UInt32
    let oscuro: Bool
    let abrir: () -> Void

    var body: some View {
        let d = max(8, diametro)
        let aro: CGFloat = circulito.anillo ? 2 : 1
        Button(action: abrir) {
            ZStack {
                Circle().fill(circulito.anillo ? Tema.color(TemaReglas.coral) : Tema.color(TemaReglas.bordeAviso(oscuro: oscuro)))
                    .frame(width: d + 3 + aro * 2, height: d + 3 + aro * 2)
                Circle().fill(Tema.color(fondo)).frame(width: d + 3, height: d + 3)
                ClubsPortadaMoment(moment: circulito.portada)
                    .frame(width: d, height: d)
                    .clipShape(Circle())
            }
            .padding(9)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Moments de " + persona.nombre + (circulito.anillo ? ", tiene nuevos" : ""))
    }
}

/// La portada de un Moment: su dibujo (el ejemplo) o el primer cuadro de su video, pequeño, hecho en el teléfono.
struct ClubsPortadaMoment: View {
    let moment: ClubsMoment
    @State private var cuadro: CGImage?

    var body: some View {
        ZStack {
            if let d = moment.dibujo {
                ClubsDibujo(nombre: d, llenar: true)
            } else if let c = cuadro {
                Image(decorative: c, scale: 1).resizable().scaledToFill()
            } else {
                Tema.color(TemaReglas.borde)
            }
        }
        .task(id: moment.id) {
            guard moment.dibujo == nil, let a = moment.archivo else { return }
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: a)))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 120, height: 120)
            cuadro = try? await gen.image(at: .zero).image
        }
    }
}

/// El video de un Moment en la hoja: AVPlayerLayer (nunca AVPlayerViewController), mudo (no toca el audio: la nota del grupo
/// sigue sonando), sin pantalla externa ni AirPlay y sin PiP; se repite mientras está en pantalla.
struct ClubsVideoMudo: UIViewRepresentable {
    let url: URL

    final class Capa: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var capa: AVPlayerLayer { layer as! AVPlayerLayer }
        var fin: NSObjectProtocol?
        deinit { if let f = fin { NotificationCenter.default.removeObserver(f) } }
    }

    func makeUIView(context: Context) -> Capa {
        let v = Capa()
        v.isUserInteractionEnabled = false
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        p.isMuted = true
        p.allowsExternalPlayback = false
        p.preventsDisplaySleepDuringVideoPlayback = false
        p.actionAtItemEnd = .none
        v.capa.videoGravity = .resizeAspect
        v.capa.player = p
        v.fin = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak p] _ in
            p?.seek(to: .zero)
            p?.play()
        }
        p.play()
        return v
    }

    func updateUIView(_ v: Capa, context: Context) {}

    static func dismantleUIView(_ v: Capa, coordinator: ()) {
        v.capa.player?.pause()
        v.capa.player = nil
    }
}
