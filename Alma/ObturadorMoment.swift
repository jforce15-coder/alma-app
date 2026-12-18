import CoreHaptics
import SwiftUI
import UIKit

/// Moments v3, T2: el **Obturador de goma** de Moments (lógica pura en ObturadorReglas.swift). Juan, 16-dic-2026: «sentirse
/// analógico, casi de goma, similar al que tenemos para los loops en Music Studio, con háptica, todo conectado».
///   · Se ve como el Pedal de Jam Studio (Hub js/sa-pedal.js): anillo oscuro con sus marcas, cara redonda con degradado
///     (#3B3A37 → #1C1B1A → #0E0D0D), borde negro, textura y el punto que late al grabar. En ámbar, el color de Moments.
///   · No es un Button: lo toca una vista de UIKit (TactoObturador) que lee cada UITouch: apretar, soltar y el ancho del dedo
///     (majorRadius) o su fuerza, para el Marcador del Moment.
///   · Goma: al apretar se aplasta 8 % y al soltar rebota (resorte blando); al marcar se aplasta un poco más, un instante.
///   · Háptica conectada: golpecito suave al tocar, un latido que sube mientras graba (Core Haptics), golpe rigid al marcar y uno
///     firme a los 5 s (HapticaObturador).
struct ObturadorMoment: View {
    typealias O = ObturadorReglas
    let grabando: Bool
    /// Un toque que corre solo sus 5 s (ObturadorReglas, los dos modos): la cara muestra el conteo.
    var toque = false
    /// Lo que va del Moment, de 0 a 1 (el anillo de 5 s).
    let avance: Double
    /// Los segundos desde que empezó (para el punto que late, sin otra animación).
    let segundos: Double
    /// Dónde quedó el marcador en el anillo (de 0 a 1), si hay.
    let marca: Double?
    var activo = true
    let apretar: () -> Void
    let soltar: () -> Void
    let marcar: () -> Void
    @State private var abajo = false
    @State private var marcando = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    /// El Morph (Moments v3, T8; MorphCamaraCapa en CamaraVista.swift): mientras el botón del menú viaja hasta aquí, este
    /// obturador avisa dónde está y espera escondido y sordo (no graba solo aunque el dedo siga apretado al llegar).
    @Environment(\.morphObturador) private var morph

    // Juan, 18-dic-2026: rojo con textura de látex (los tonos viven en ObturadorReglas.Latex).
    private static let anillo = Color(hex: ObturadorReglas.Latex.anillo)
    private static let hueco = Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x0D / 255)
    private static let borde = Color(hex: ObturadorReglas.Latex.borde)
    private static let cara = [Color(hex: ObturadorReglas.Latex.luz), Color(hex: ObturadorReglas.Latex.medio), Color(hex: ObturadorReglas.Latex.sombra)]
    private static let puntoApagado = Color(hex: ObturadorReglas.Latex.sombra)

    var body: some View {
        let lado: CGFloat = 92
        let r = lado / 2 - 3
        ZStack {
            // El anillo de 5 s con una marca por segundo, como el del Pedal.
            Circle().stroke(Self.anillo, lineWidth: 6).frame(width: lado - 6, height: lado - 6)
            ForEach(1 ..< 5, id: \.self) { k in
                Capsule().fill(Self.hueco).frame(width: 2.5, height: 7)
                    .offset(y: -r).rotationEffect(.degrees(Double(k) * 72))
            }
            Circle().trim(from: 0, to: grabando ? avance : 0)
                .stroke(EstiloCamara.ambar, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: lado - 6, height: lado - 6)
            // El Marcador del Moment, en el anillo donde quedó.
            if let m = marca {
                Capsule().fill(EstiloCamara.crema).frame(width: 3.5, height: 13)
                    .offset(y: -r).rotationEffect(.degrees(m * 360))
                    .shadow(color: EstiloCamara.ambar, radius: 4)
            }
            caraPedal(lado - 18)
        }
        .frame(width: lado, height: lado)
        // Dónde está en la pantalla y si está activo, para el Morph (el círculo llega justo encima y es igual a él).
        .background(GeometryReader { g in
            let marco = g.frame(in: .global)
            Color.clear
                .onAppear { morph.avisa?(marco, activo) }
                .onChange(of: marco) { _, m in morph.avisa?(m, activo) }
                .onChange(of: activo) { _, a in morph.avisa?(marco, a) }
        })
        .scaleEffect(sinMovimiento ? 1 : O.escala(apretado: abajo, marcando: marcando))
        .animation(.spring(response: O.resorteRespuesta, dampingFraction: O.resorteAmortiguacion), value: abajo)
        .animation(.spring(response: 0.18, dampingFraction: 0.5), value: marcando)
        .opacity(morph.oculto ? 0 : (activo ? 1 : 0.45))
        .overlay(
            TactoObturador(activo: activo,
                           apretar: { abajo = true; apretar() },
                           soltar: { abajo = false; marcando = false; soltar() },
                           marcar: {
                               guard grabando else { return }
                               marcando = true
                               marcar()
                               DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { marcando = false }
                           })
                .clipShape(Circle())
        )
        .allowsHitTesting(!morph.sordo)
        .onChange(of: grabando) { _, g in if !g { marcando = false } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MomentsReglas.etiquetaBoton(.moments, grabando: grabando))
        .accessibilityHint(O.instruccion)
        .accessibilityAddTraits(.isButton)
        // VoiceOver no puede mantener: su acción es un toque (graba los 5 s enteros y la cámara para sola).
        .accessibilityAction { if activo && !grabando && !morph.sordo { apretar() } }
    }

    /// La cara del Pedal: degradado radial con luz arriba a la izquierda, borde negro, sombra, textura y el punto.
    private func caraPedal(_ d: CGFloat) -> some View {
        ZStack {
            Circle().fill(EllipticalGradient(colors: Self.cara, center: UnitPoint(x: 0.38, y: 0.30), startRadiusFraction: 0, endRadiusFraction: 0.75))
            TexturaLatex().clipShape(Circle()).allowsHitTesting(false)
            // El reflejo húmedo del látex, arriba a la izquierda, y un brillo de borde abajo a la derecha.
            Ellipse().fill(Color.white.opacity(ObturadorReglas.Latex.brillo))
                .frame(width: d * 0.46, height: d * 0.26)
                .offset(x: -d * 0.14, y: -d * 0.22)
                .blur(radius: 3)
                .allowsHitTesting(false)
            Circle().trim(from: 0.55, to: 0.85).rotation(.degrees(180))
                .stroke(Color.white.opacity(0.12), lineWidth: 1.5).padding(2)
            Circle().stroke(LinearGradient(colors: [.white.opacity(0.09), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
            VStack(spacing: 4) {
                Circle()
                    .fill(grabando ? EstiloCamara.crema : Self.puntoApagado)
                    .frame(width: 15, height: 15)
                    .opacity(grabando && !sinMovimiento ? O.brilloPunto(segundos) : 1)
                    .shadow(color: grabando ? EstiloCamara.crema : .clear, radius: 7)
                // Sobre el rojo, el ámbar no se lee: el punto y la palabra van en crema.
                Text(O.palabra(grabando: grabando, toque: toque, segundos: segundos))
                    .font(.system(size: 10, weight: .bold)).tracking(0.8)
                    .foregroundStyle(EstiloCamara.crema)
            }
        }
        .frame(width: d, height: d)
        .overlay(Circle().stroke(Self.borde, lineWidth: 4).padding(-2))
        .shadow(color: .black.opacity(0.8), radius: 7, y: 6)
    }
}

/// La textura de látex: relieve fino y quieto (puntos fijos con semilla, se dibuja una vez; nada animado). Cada punto es un
/// brillo claro con su sombra 0,6 px abajo a la derecha: se lee como látex con relieve (Juan, 18-dic-2026).
private struct TexturaLatex: View {
    var body: some View {
        Canvas { ctx, size in
            var semilla: UInt64 = 0x9E3779B97F4A7C15
            func azar() -> CGFloat {
                semilla = semilla &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(semilla >> 33) / CGFloat(UInt32.max >> 1)
            }
            for _ in 0 ..< ObturadorReglas.Latex.relieve {
                let x = azar() * size.width, y = azar() * size.height
                let t = 1.0 + azar() * 0.8, claro = 0.05 + azar() * 0.05, oscuro = 0.10 + azar() * 0.08
                ctx.fill(Path(ellipseIn: CGRect(x: x + 0.6, y: y + 0.6, width: t, height: t)), with: .color(.black.opacity(oscuro)))
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: t, height: t)), with: .color(.white.opacity(claro)))
            }
        }
        .drawingGroup()
    }
}

// MARK: - El dedo sobre el obturador

/// Lee cada UITouch del obturador: apretar, soltar, y el dedo que se aplasta (o su fuerza) para el Marcador del Moment
/// (ObturadorReglas.Presion). La fuerza real solo cuenta si el aparato la da (forceTouchCapability == .available).
struct TactoObturador: UIViewRepresentable {
    var activo: Bool
    let apretar: () -> Void
    let soltar: () -> Void
    let marcar: () -> Void

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false
        poner(v)
        return v
    }

    func updateUIView(_ v: Vista, context: Context) { poner(v) }

    private func poner(_ v: Vista) {
        v.activo = activo
        v.alApretar = apretar
        v.alSoltar = soltar
        v.alMarcar = marcar
    }

    final class Vista: UIView {
        var activo = true
        var alApretar: () -> Void = {}
        var alSoltar: () -> Void = {}
        var alMarcar: () -> Void = {}
        private var presion = ObturadorReglas.Presion()
        private var dedo: UITouch?
        private var inicio: TimeInterval = 0

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activo, dedo == nil, let t = touches.first else { return }
            dedo = t
            inicio = t.timestamp
            let conFuerza = traitCollection.forceTouchCapability == .available
            presion = ObturadorReglas.Presion(fuerzaMax: conFuerza ? Double(t.maximumPossibleForce) : 0)
            _ = presion.muestra(t: 0, radio: Double(t.majorRadius), tolerancia: Double(t.majorRadiusTolerance), fuerza: Double(t.force))
            vigilar()
            alApretar()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let d = dedo, touches.contains(d) else { return }
            for c in event?.coalescedTouches(for: d) ?? [d] {
                let antes = presion.fuerteDesde
                if presion.muestra(t: c.timestamp - inicio, radio: Double(c.majorRadius),
                                   tolerancia: Double(c.majorRadiusTolerance), fuerza: Double(c.force)) {
                    alMarcar()
                } else if antes == nil, presion.fuerteDesde != nil {
                    // Empezó a apretar fuerte: si el dedo se queda quieto, iOS no manda más muestras; se revisa a los 80 ms.
                    DispatchQueue.main.asyncAfter(deadline: .now() + ObturadorReglas.sostener + 0.005) { [weak self] in
                        guard let self, self.dedo === d else { return }
                        if self.presion.revisar(t: ProcessInfo.processInfo.systemUptime - self.inicio) { self.alMarcar() }
                    }
                }
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { terminar(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { terminar(touches) }

        private func terminar(_ touches: Set<UITouch>) {
            guard let d = dedo, touches.contains(d) else { return }
            soltarYa()
        }

        /// Toda salida del dedo llega aquí, una sola vez: el aviso de iOS (ended, cancelled), la vista que se quita con el
        /// dedo encima o el dedo que ya no está y nadie avisó (ObturadorReglas.Salida).
        private func soltarYa() {
            guard dedo != nil else { return }
            dedo = nil
            vigia?.invalidate()
            vigia = nil
            alSoltar()
        }

        // La vista se quita (SwiftUI la rehace, la Cámara se cierra) con el dedo encima: su touchesEnded ya no llegaría aquí.
        override func willMove(toWindow w: UIWindow?) {
            super.willMove(toWindow: w)
            if w == nil { soltarYa() }
        }

        // El vigía: mientras el dedo está encima, cada cuadro mira el toque mismo. Si iOS ya lo terminó (o lo sacó de la
        // ventana) y el aviso no llegó, suelta igual. Solo vive mientras se sostiene.
        private var vigia: CADisplayLink?

        private func vigilar() {
            vigia?.invalidate()
            let l = CADisplayLink(target: self, selector: #selector(mirarDedo))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20)
            l.add(to: .main, forMode: .common)
            vigia = l
        }

        @objc private func mirarDedo() {
            guard let d = dedo else { vigia?.invalidate(); vigia = nil; return }
            if d.phase == .ended || d.phase == .cancelled || d.window == nil { soltarYa() }
        }
    }
}

// MARK: - El botón Momento mágico

/// **Momento mágico** (Juan, 16-dic-2026: «El obturador debe tener al lado otro botón abajo a la derecha. (Posición 4:30 pm si
/// el botón del obturador fuese un reloj). Este otro botón es el botón del momento mágico: al presionarlo se ejecuta la misma
/// acción que tenemos con el press fuerte»). Más chico que el obturador, con la misma cara de goma del Pedal y una chispa en
/// ámbar. Lo pone la Cámara a las 4:30 (ObturadorReglas.desplazamientoMagico) y llama a la misma función que la presión fuerte.
/// Lee su propio toque (TactoMagico, UIKit): así responde aunque el otro pulgar siga sosteniendo el obturador. Solo vale
/// mientras se graba un Moment; si no, se ve apagado.
struct BotonMomentoMagico: View {
    var activo: Bool
    let accion: () -> Void
    @State private var abajo = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        let d = CGFloat(ObturadorReglas.ladoMagico)
        ZStack {
            Circle().fill(EllipticalGradient(colors: [Color(red: 0x3B / 255, green: 0x3A / 255, blue: 0x37 / 255),
                                                      Color(red: 0x1C / 255, green: 0x1B / 255, blue: 0x1A / 255),
                                                      Color(red: 0x0E / 255, green: 0x0D / 255, blue: 0x0D / 255)],
                                             center: UnitPoint(x: 0.38, y: 0.30), startRadiusFraction: 0, endRadiusFraction: 0.75))
            Circle().stroke(Color(red: 0x0B / 255, green: 0x0B / 255, blue: 0x0A / 255), lineWidth: 3)
            Circle().stroke(activo ? EstiloCamara.ambar.opacity(0.7) : Color.white.opacity(0.08), lineWidth: 1.5).padding(3)
            Image(systemName: "sparkles")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(activo ? EstiloCamara.ambar : EstiloCamara.gris)
                .shadow(color: activo ? EstiloCamara.ambar.opacity(0.8) : .clear, radius: 5)
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.7), radius: 5, y: 4)
        .scaleEffect(sinMovimiento ? 1 : (abajo ? ObturadorReglas.aplastadoMarca : 1))
        .animation(.spring(response: 0.18, dampingFraction: 0.5), value: abajo)
        .opacity(activo ? 1 : 0.45)
        .overlay(TactoMagico(activo: activo) {
            abajo = true
            accion()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { abajo = false }
        }.clipShape(Circle()))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Momento mágico")
        .accessibilityHint("Mientras grabas un Moment, marca este instante: lo mismo que apretar más fuerte el obturador")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if activo { accion() } }
    }
}

/// El toque del Momento mágico: dispara al tocar (como la presión fuerte, al instante), una vez por toque.
struct TactoMagico: UIViewRepresentable {
    var activo: Bool
    let accion: () -> Void

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false
        v.activo = activo
        v.alTocar = accion
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {
        v.activo = activo
        v.alTocar = accion
    }

    final class Vista: UIView {
        var activo = false
        var alTocar: () -> Void = {}

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activo else { return }
            alTocar()
        }
    }
}

// MARK: - La háptica del obturador

/// Los golpecitos del obturador, conectados a lo que pasa: suave al tocar, el latido que sube mientras graba (Core Haptics,
/// ObturadorReglas.latidos y zumbido), rigid al marcar y firme a los 5 s. Sin Core Haptics, solo los golpecitos simples.
final class HapticaObturador {
    private var latido: CHHapticAdvancedPatternPlayer?
    private let suave = UIImpactFeedbackGenerator(style: .soft)
    private let rigido = UIImpactFeedbackGenerator(style: .rigid)
    private let firme = UIImpactFeedbackGenerator(style: .heavy)

    /// El motor de Core Haptics, al primer latido (la vista puede rehacerse muchas veces sin grabar).
    private lazy var motor: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let m = try? CHHapticEngine() else { return nil }
        m.isAutoShutdownEnabled = true
        m.playsHapticsOnly = true
        m.resetHandler = { [weak m] in try? m?.start() }
        return m
    }()

    /// Al tocar: el dedo siente la goma.
    func toque() {
        suave.impactOccurred(intensity: 0.8)
        rigido.prepare()
    }

    /// Empieza el latido que sube durante los 5 s.
    func empezarLatido() {
        guard let m = motor else { return }
        pararLatido()
        var eventos: [CHHapticEvent] = ObturadorReglas.latidos().map { l in
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(l.intensidad)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(l.nitidez)),
            ], relativeTime: l.t)
        }
        // El golpe en la mano, junto al golpe grave del sonido y la onda que nace (Moments v3, T3: MomentoEfectosReglas.golpe).
        eventos.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
        ], relativeTime: MomentoEfectosReglas.golpe))
        eventos.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1),
        ], relativeTime: 0, duration: ObturadorReglas.maximo))
        let curva = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: stride(from: 0.0, through: ObturadorReglas.maximo, by: 0.5).map {
            CHHapticParameterCurve.ControlPoint(relativeTime: $0, value: Float(ObturadorReglas.zumbido($0)))
        }, relativeTime: 0)
        do {
            try m.start()
            let p = try m.makeAdvancedPlayer(with: CHHapticPattern(events: eventos, parameterCurves: [curva]))
            try p.start(atTime: CHHapticTimeImmediate)
            latido = p
        } catch { latido = nil }
    }

    func pararLatido() {
        try? latido?.stop(atTime: CHHapticTimeImmediate)
        latido = nil
    }

    /// El Marcador del Moment.
    func marca() { rigido.impactOccurred(intensity: 1) }

    /// A los 5 s para solo.
    func lleno() {
        pararLatido()
        firme.impactOccurred(intensity: 1)
    }

    /// Toque corto: no grabó.
    func corto() {
        pararLatido()
        suave.impactOccurred(intensity: 0.5)
    }
}
