import SwiftUI

/// Moments v3, T3: la capa de los **efectos al grabar un Moment**, encima de toda la Cámara (lógica pura en
/// MomentoEfectosReglas.swift; el sonido, en MomentoSonido.swift). Juan, 16-dic-2026: «una onda expansiva… que emane del botón
/// de Moments, de ahí salga y se expanda por toda la pantalla» y «partículas de polvo doradas… de forma radial: el centro es el
/// momento que intentamos capturar… Este efecto solo se ve mientras se graba y no en la grabación».
///   · La onda: un anillo de vidrio (Material: desenfoca lo que hay detrás, la imagen de la cámara incluida) con un borde de
///     luz y un poco de color separado. Nace en el centro del obturador con el golpe y sale por la esquina más lejana. Los
///     shaders de SwiftUI no leen la imagen en vivo de la cámara (es una capa de UIKit): por eso el vidrio.
///   · Detrás de la onda, la imagen queda un poco más cálida y tenue mientras se graba.
///   · El polvo dorado: partículas con semilla fija que giran despacio y caen en espiral hacia el centro de la imagen, unas
///     más brillantes que otras; se apagan al llegar al centro (que queda claro) y en la orilla, con una viñeta suave.
///   · Una sola animación: un TimelineView que solo existe mientras hay efecto (la vista que la pone la quita al terminar);
///     todo se dibuja en Canvas. Con «Reducir movimiento»: sin onda y el polvo quieto.
///   · Solo en la pantalla: esto es una capa de la vista. La cámara graba con su salida de archivo, que no ve las capas
///     de SwiftUI, y el Moment se arma sin ella (hay un check: MomentoArmado y MomentoImagen no la nombran).
///   · Modo **quieto** (Moments v3, T4: escoger el Moment en la revisión, PolvoDelMoment en MomentoEscoger.swift): solo el
///     polvo, quieto sobre el cuadro detenido mientras el dedo tiene el tiempo (el reloj en pausa: no hay bucle) y, al
///     soltar, gira hacia el centro y se va (MomentoEfectosReglas.polvoQuieto). Sin onda y sin tinte.
struct MomentoEfectos: View {
    typealias E = MomentoEfectosReglas
    /// Cuándo se apretó el obturador y cuándo se soltó (nil: sigue apretado).
    let desde: Date
    let soltado: Date?
    /// El centro del obturador, la imagen de la cámara y el tamaño de la capa (toda la pantalla), en el espacio de la capa.
    let centro: CGPoint
    let imagen: CGRect
    let tamano: CGSize
    var intensidad: E.Intensidad = E.intensidad
    /// Escoger el Moment: solo el polvo, quieto mientras el dedo tiene el tiempo (`desde`: cuándo lo tomó; `soltado`: cuándo
    /// lo soltó). Mientras lo tiene, el reloj está en pausa.
    var quieto = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    /// Las partículas: siempre las mismas (semilla fija), hechas una vez.
    private static let particulas = E.particulas()
    private static let calido = Color(red: 1, green: 0.62, blue: 0.28)
    private static let oro = Color(red: 0.93, green: 0.69, blue: 0.30)
    private static let crema = Color(red: 1, green: 0.91, blue: 0.68)
    private static let esquina: CGFloat = 20

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: quieto && soltado == nil)) { ctx in
            let t = ctx.date.timeIntervalSince(desde)
            let s = soltado.map { ctx.date.timeIntervalSince($0) }
            if quieto { polvoQuieto(soltadoHace: s) } else { capas(t: t, soltadoHace: s) }
        }
        .frame(width: tamano.width, height: tamano.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func capas(t: Double, soltadoHace s: Double?) -> some View {
        let c = E.Punto(x: Double(centro.x), y: Double(centro.y))
        let onda = E.onda(t, desde: c, ancho: Double(tamano.width), alto: Double(tamano.height), reducir: sinMovimiento)
        let tinte = E.tinte(t, soltadoHace: s, reducir: sinMovimiento)
        let polvo = E.polvo(t, soltadoHace: s)
        ZStack {
            if tinte > 0.001 { tibio(tinte, onda: onda) }
            if polvo > 0.001 { polvoDorado(t: t - E.golpe, cuanto: polvo) }
            if let o = onda, o.opacidad > 0.01 { anillo(o) }
        }
    }

    /// El polvo de escoger el Moment: quieto en su lugar y, al soltar, gira hacia el centro y se va.
    @ViewBuilder
    private func polvoQuieto(soltadoHace s: Double?) -> some View {
        let q = E.polvoQuieto(soltadoHace: s, reducir: sinMovimiento)
        if q.cuanto > 0.001 { polvoDorado(t: q.t, cuanto: q.cuanto) }
    }

    /// Lo cálido y tenue sobre la imagen: mientras la onda viaja, solo donde ya pasó.
    private func tibio(_ k: Double, onda: E.Onda?) -> some View {
        Canvas { ctx, size in
            var g = ctx
            g.clip(to: Path(roundedRect: imagen, cornerRadius: Self.esquina))
            let zona: Path
            if let o = onda {
                let r = CGFloat(o.radio)
                zona = Path(ellipseIn: CGRect(x: centro.x - r, y: centro.y - r, width: 2 * r, height: 2 * r))
            } else {
                zona = Path(CGRect(origin: .zero, size: size))
            }
            g.fill(zona, with: .color(Self.calido.opacity(E.tinteCalido * k)))
            g.fill(zona, with: .color(Color.black.opacity(E.tinteTenue * k)))
        }
    }

    /// El polvo dorado sobre la imagen, con la viñeta que deja el centro claro.
    private func polvoDorado(t: Double, cuanto: Double) -> some View {
        Canvas { ctx, _ in
            let cx = imagen.midX, cy = imagen.midY
            let radio = (imagen.width * imagen.width + imagen.height * imagen.height).squareRoot() / 2
            guard radio > 1 else { return }
            let medio = CGPoint(x: cx, y: cy)
            // La viñeta: oscurece la orilla de la imagen, el centro queda claro.
            var v = ctx
            v.clip(to: Path(roundedRect: imagen, cornerRadius: Self.esquina))
            let paradas = [0, 0.35, 0.55, 0.75, 1].map { r in
                Gradient.Stop(color: Color.black.opacity(E.vineta(r, intensidad: intensidad) * cuanto), location: CGFloat(r))
            }
            v.fill(Path(imagen), with: .radialGradient(Gradient(stops: paradas), center: medio, startRadius: 0, endRadius: radio))
            // Las partículas: un halo dorado y un punto crema, sumando luz.
            var p = ctx
            p.blendMode = .plusLighter
            for particula in Self.particulas {
                let q = E.poner(particula, t: t, intensidad: intensidad, reducir: sinMovimiento)
                let a = q.alfa * cuanto
                guard a > 0.01 else { continue }
                let x = cx + CGFloat(q.x) * radio, y = cy + CGFloat(q.y) * radio
                let d = CGFloat(q.tamano)
                p.fill(Path(ellipseIn: CGRect(x: x - 3 * d, y: y - 3 * d, width: 6 * d, height: 6 * d)), with: .color(Self.oro.opacity(0.22 * a)))
                p.fill(Path(ellipseIn: CGRect(x: x - d, y: y - d, width: 2 * d, height: 2 * d)), with: .color(Self.crema.opacity(a)))
            }
        }
    }

    /// La onda: el vidrio recortado en anillo (bordes suaves) y su borde de luz con un poco de color separado.
    private func anillo(_ o: E.Onda) -> some View {
        let r = CGFloat(o.radio), w = CGFloat(o.ancho)
        return ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .mask {
                    Canvas { ctx, _ in
                        let circulo = Path(ellipseIn: CGRect(x: centro.x - r, y: centro.y - r, width: 2 * r, height: 2 * r))
                        ctx.stroke(circulo, with: .color(.white.opacity(0.35)), lineWidth: w)
                        ctx.stroke(circulo, with: .color(.white.opacity(0.7)), lineWidth: w * 0.66)
                        ctx.stroke(circulo, with: .color(.white), lineWidth: w * 0.33)
                    }
                }
                .opacity(o.opacidad)
            Canvas { ctx, _ in
                var g = ctx
                g.blendMode = .plusLighter
                let k = o.opacidad
                func aro(_ radio: CGFloat, _ color: Color, _ grueso: CGFloat) {
                    let p = Path(ellipseIn: CGRect(x: centro.x - radio, y: centro.y - radio, width: 2 * radio, height: 2 * radio))
                    g.stroke(p, with: .color(color), lineWidth: grueso)
                }
                let fuera = r + w / 2, sep = CGFloat(o.separacion)
                aro(fuera + sep, Color(red: 1, green: 0.45, blue: 0.35).opacity(0.35 * k), 1.2)
                aro(fuera - sep, Color(red: 0.4, green: 0.65, blue: 1).opacity(0.35 * k), 1.2)
                aro(fuera, Color.white.opacity(0.6 * k), 1.5)
                aro(max(0, r - w / 2), Color.white.opacity(0.18 * k), 1)
            }
        }
    }
}

/// Dónde están el obturador de Moments y la imagen de la cámara, para la capa de los efectos (la onda sale del obturador y el
/// polvo se centra en la imagen). Cada uno pone su lugar con anchorPreference; la Cámara los lee con overlayPreferenceValue.
struct PuntosEfectos: PreferenceKey {
    struct Valor {
        var obturador: Anchor<CGRect>? = nil
        var imagen: Anchor<CGRect>? = nil
    }

    static let defaultValue = Valor()

    static func reduce(value: inout Valor, nextValue: () -> Valor) {
        let n = nextValue()
        if let o = n.obturador { value.obturador = o }
        if let i = n.imagen { value.imagen = i }
    }
}
