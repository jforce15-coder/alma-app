import CoreMotion
import SwiftUI

/// Calibrar el estabilizador y definir el centro del usuario (Juan, 11-dic-2026, corrección del nivelador: «una copia del
/// proceso de nivelación/calibración de DJI Mimo… el usuario decide EL CENTRO»). Se abre desde Wearables → Estabilizador.
/// El flujo imita en pasos y movimientos el de la app de DJI, con nuestro diseño (nada de sus textos ni iconos):
///   1. Prepáralo: en el estabilizador, quieto sobre una superficie plana o un trípode; la barra se llena con 2 s quieto.
///   2. Calibrando: Alma lo hace mirar arriba, abajo, izquierda y derecha y volver al centro (04·14 relativo, suave),
///      con la barra de progreso, y aprende hacia qué lado responde la pantalla a cada eje. Termina con Centrar. La
///      autocalibración de DJI (04·08) solo si la segunda prueba la confirma (`Estab.autocalibracionProbada`).
///   3. Nivel fino: la roca es el nivelador (el subibaja); Alma gira el roll de a medio grado hasta que la roca queda al
///      medio y brilla; si el estabilizador no acepta el roll, quedan las flechas ◀ ▶. «Listo» guarda la calibración.
///   4. Tu centro (CentroPanel, también en «Definir mi centro»): apunta la pantalla hacia ti y toca «Este es mi centro».
/// La lógica pura está en CentroReglas.swift y NiveladorReglas.swift; el Servicio del estabilizador mantiene el centro.
/// · La roca es RocaAlma, la única (nada de copias ni de luz encima). Con «reducir movimiento» la roca no rueda ni rebota.
struct CalibrarVista: View {
    enum Paso: Int { case preparar = 1, calibrando, nivel, centro }

    @StateObject private var m = CalibrarModelo()
    @ObservedObject private var servicio = EstabilizadorServicio.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var paso: Paso = .preparar
    @State private var guardado = false

    /// El brillo de «nivelado»: la luz de la expresión «alegre» de la roca (ds/tokens/roca.json, cara.expresiones.alegre.luz).
    static let luzNivelado: UInt32 = 0xFFD98A
    private let diametro = RocaTokens.Tam.boton

    var body: some View {
        VStack(spacing: 0) {
            CabezaPasos(paso: paso.rawValue, de: 4) { cerrar() }
            Text(titulo).font(WTipo.serif(34)).frame(maxWidth: .infinity, alignment: .leading)
            Text(explica).font(WTipo.sans(13.5)).foregroundStyle(WColor.suave).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 12)
            switch paso {
            case .preparar: preparar
            case .calibrando: calibrando
            case .nivel: nivel
            case .centro: CentroPanel { cerrar() }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .foregroundStyle(WColor.tinta)
        .background(WColor.fondo.ignoresSafeArea())
        .onAppear { servicio.usarPantalla(true); m.empezar() }
        .onDisappear { m.parar(); if paso != .centro { servicio.usarPantalla(false) } }
        .onChange(of: paso) { _, p in
            // En «Tu centro» el Servicio vuelve a mandar (el control mantiene el centro nuevo mientras miras).
            if p == .centro { servicio.usarPantalla(false) }
        }
    }

    private var titulo: String {
        switch paso {
        case .preparar: return "Prepáralo"
        case .calibrando: return "Calibrando"
        case .nivel: return "Nivel fino"
        case .centro: return "Tu centro"
        }
    }

    private var explica: String {
        switch paso {
        case .preparar: return "Pon el teléfono en el estabilizador y déjalo sobre una mesa plana o un trípode. No lo toques."
        case .calibrando: return "El estabilizador mira hacia todos lados y vuelve al centro. No lo toques."
        case .nivel: return servicio.estaConectado && !m.ajuste.sinEfecto
            ? "Alma gira la pantalla de a medio grado hasta que la roca queda quieta al medio."
            : "Gira la pantalla con las flechas hasta que la roca quede quieta al medio."
        case .centro: return "Apunta la pantalla hacia ti con las flechas y toca «Este es mi centro»."
        }
    }

    // MARK: - 1. Prepáralo

    private var preparar: some View {
        VStack(spacing: 0) {
            subibaja(Nivelador.Medidor(), fijo: true)
            Spacer(minLength: 12)
            Text(m.quieto >= 1 ? "Listo, está quieto." : "Quieto…").font(WTipo.sans(14, .medium))
            ProgressView(value: m.quieto).tint(Tinta.peach).frame(width: 200).padding(.top, 6)
            Spacer(minLength: 12)
            principal(servicio.estaConectado ? "Empezar a calibrar" : "Seguir sin el estabilizador", activo: m.quieto >= 1) {
                if servicio.estaConectado { m.empezarBarrido(); paso = .calibrando } else { m.empezarNivel(); paso = .nivel }
            }
            nota(servicio.estaConectado ? "Cierra la app Mimo: el estabilizador atiende a una app a la vez."
                                       : "El estabilizador no está conectado: sin él solo se mide el nivel del iPhone.")
        }
    }

    // MARK: - 2. Calibrando

    private var calibrando: some View {
        VStack(spacing: 0) {
            RocaAlma(diametro: diametro, luzColor: m.barridoListo ? Self.luzNivelado : nil)
                .frame(height: diametro * 2.6)
            Text("\(Int((m.progreso * 100).rounded())) %").font(WTipo.serif(44, .medium)).monospacedDigit()
            ProgressView(value: m.progreso).tint(Tinta.peach).frame(maxWidth: 260).padding(.top, 6)
            HStack(spacing: 6) {
                ForEach(["arriba", "abajo", "a la izquierda", "a la derecha"], id: \.self) { q in
                    Text(q + (m.hechos.contains(q) ? " ✓" : "")).font(WTipo.sans(11, .medium))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(m.hechos.contains(q) ? WColor.tinta : WColor.linea.opacity(0.6)))
                        .foregroundStyle(m.hechos.contains(q) ? WColor.fondo : WColor.suave)
                }
            }
            .padding(.top, 10)
            Spacer(minLength: 12)
            principal("Siguiente: nivel fino", activo: m.barridoListo) { m.empezarNivel(); paso = .nivel }
            nota(m.barridoListo ? "Calibración lista." : "Calibrando… no lo toques.")
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 3. Nivel fino

    private var nivel: some View {
        let md = m.medidor
        return VStack(spacing: 0) {
            subibaja(md, fijo: false)
            Spacer(minLength: 12)
            VStack(spacing: 6) {
                Text(md.roll.map { Nivelador.grados($0) } ?? "—").font(WTipo.serif(44, .medium)).monospacedDigit()
                Text(md.nivelado ? "Nivelado." : (md.estado == .casi ? "Así. Quieto un momento…" : Nivelador.consejo(md)))
                    .font(WTipo.sans(14, .medium)).multilineTextAlignment(.center)
                    .foregroundStyle(md.nivelado ? Tinta.peach : WColor.tinta)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 14) {
                Flecha(ico: "chevron.left", nombre: "Girar a la izquierda medio grado") { m.girarAMano(-1) }
                Flecha(ico: "chevron.right", nombre: "Girar a la derecha medio grado") { m.girarAMano(1) }
            }
            .padding(.top, 12)
            .opacity(servicio.estaConectado ? 1 : 0.4).disabled(!servicio.estaConectado)
            Spacer(minLength: 12)
            principal(guardado ? "Guardado" : "Listo", activo: md.nivelado && !guardado) {
                guard let c = m.calibracion(estabilizador: servicio.conectado ? servicio.actitud : nil) else { return }
                servicio.guardar(c)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                guardado = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { paso = .centro }
            }
            nota(m.ajuste.sinEfecto ? "El estabilizador no giró con la orden: usa las flechas, o gira el teléfono en su soporte."
                                    : "Se guarda en este iPhone y se repite cada vez que se conecta.")
        }
    }

    /// La tabla con la roca encima. La roca rueda: se mueve sobre la tabla y gira lo que rodaría (salvo reducir movimiento).
    private func subibaja(_ md: Nivelador.Medidor, fijo: Bool) -> some View {
        let r = fijo ? 0 : (md.roll ?? 0)
        let brilla = fijo ? m.quieto >= 1 : md.nivelado
        return GeometryReader { geo in
            let ancho = min(geo.size.width, 440)
            let recorrido = max(0, (ancho - diametro) / 2)
            let x = CGFloat(Nivelador.posicion(r)) * recorrido
            ZStack {
                Rectangle().fill(WColor.suave.opacity(0.25)).frame(width: 1, height: 24).offset(y: 12)
                Capsule().fill(brilla ? Tinta.peach : WColor.tinta.opacity(0.7)).frame(width: ancho, height: 3)
                RocaAlma(diametro: diametro, luzColor: brilla ? Self.luzNivelado : nil)
                    .rotationEffect(.radians(quieto ? 0 : Double(x / (diametro / 2))))
                    .offset(x: x, y: -(diametro / 2) - 1.5)
            }
            .rotationEffect(.degrees(Nivelador.inclinacion(r)))
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(quieto ? nil : .spring(response: RocaTokens.Resortes.seguir[0], dampingFraction: RocaTokens.Resortes.seguir[1]), value: r)
        }
        .frame(height: diametro * 2.6)
        .opacity(!fijo && md.estado == .acostado ? 0.4 : 1)
        .accessibilityElement()
        .accessibilityLabel(brilla ? "Nivelado" : (fijo ? "Esperando que esté quieto" : "Inclinado " + Nivelador.grados(r)))
    }

    private func principal(_ t: String, activo: Bool, _ hacer: @escaping () -> Void) -> some View {
        BotonPrincipal(t: t, activo: activo, hacer: hacer)
    }

    private func nota(_ t: String) -> some View {
        Text(t).font(WTipo.sans(11.5)).foregroundStyle(WColor.suave).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
    }
}

/// «Definir mi centro» (Wearables → Estabilizador): el mismo paso 4, solo.
struct CentroVista: View {
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        VStack(spacing: 0) {
            CabezaPasos(paso: 0, de: 0) { cerrar() }
            Text("Tu centro").font(WTipo.serif(34)).frame(maxWidth: .infinity, alignment: .leading)
            Text("Apunta la pantalla hacia ti con las flechas y toca «Este es mi centro». Desde ahí Alma lo mantiene.")
                .font(WTipo.sans(13.5)).foregroundStyle(WColor.suave).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 12)
            CentroPanel { cerrar() }
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .foregroundStyle(WColor.tinta)
        .background(WColor.fondo.ignoresSafeArea())
    }
}

/// El centro: la roca se corre hacia donde está el centro (como la burbuja de un nivel) y, centrada, brilla. Flechas para
/// apuntar, «Este es mi centro», «Mantener mi centro» y cómo poner uno nuevo (doble presión del gatillo o Siri).
struct CentroPanel: View {
    var alTerminar: () -> Void
    @ObservedObject private var s = EstabilizadorServicio.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var listo = false
    private let diametro = RocaTokens.Tam.boton

    init(alTerminar: @escaping () -> Void) { self.alTerminar = alTerminar }

    var body: some View {
        let e = s.centroGuardado != nil ? s.lejos : nil
        let enCentro = (e ?? 99) < Centro.entra
        VStack(spacing: 0) {
            ZStack {
                Circle().stroke(WColor.suave.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: diametro + 18, height: diametro + 18)
                RocaAlma(diametro: diametro, luzColor: enCentro ? CalibrarVista.luzNivelado : nil)
                    .offset(desvio)
                    .animation(quieto ? nil : .spring(response: RocaTokens.Resortes.seguir[0], dampingFraction: RocaTokens.Resortes.seguir[1]), value: desvio)
            }
            .frame(height: diametro * 2.6)
            .accessibilityElement()
            .accessibilityLabel(e.map { String(format: "A %.0f grados de tu centro", $0) } ?? "Sin centro todavía")
            Text(estado(e)).font(WTipo.sans(14, .medium)).multilineTextAlignment(.center)
                .foregroundStyle(enCentro ? Tinta.peach : WColor.tinta)
            HStack(spacing: 12) {
                Flecha(ico: "chevron.left", nombre: "A la izquierda") { s.empujar(yaw: -Centro.pasoFlecha, pitch: 0) }
                Flecha(ico: "chevron.up", nombre: "Arriba") { s.empujar(yaw: 0, pitch: Centro.pasoFlecha) }
                Flecha(ico: "chevron.down", nombre: "Abajo") { s.empujar(yaw: 0, pitch: -Centro.pasoFlecha) }
                Flecha(ico: "chevron.right", nombre: "A la derecha") { s.empujar(yaw: Centro.pasoFlecha, pitch: 0) }
            }
            .padding(.top, 12)
            .opacity(s.estaConectado ? 1 : 0.4).disabled(!s.estaConectado)
            Toggle(isOn: Binding(get: { s.mantener }, set: { s.ponerMantener($0) })) {
                Text("Mantener mi centro").font(WTipo.sans(14))
            }
            .tint(Tinta.peach).padding(.top, 14)
            Spacer(minLength: 12)
            BotonPrincipal(t: listo ? "Listo" : "Este es mi centro", activo: s.postura != nil) {
                if listo { alTerminar(); return }
                s.nuevoCentroAhora(por: "Este es mi centro")
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                listo = true
            }
            Text("Para un centro nuevo donde estás mirando: doble presión del gatillo, «Nuevo centro» aquí o di a Siri «Nuevo centro en Alma».")
                .font(WTipo.sans(11.5)).foregroundStyle(WColor.suave).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
    }

    /// Hacia dónde se corre la roca: hacia el centro, hasta 60 pt (1,5 pt por grado).
    private var desvio: CGSize {
        guard let p = s.postura, let c = s.centroSesion else { return .zero }
        let e = Centro.error(c, p)
        let k = 1.5, tope = 60.0
        return CGSize(width: max(-tope, min(tope, -e.rumbo * k)), height: max(-tope, min(tope, -e.altura * k)))
    }

    private func estado(_ e: Double?) -> String {
        guard s.estaConectado else { return "El estabilizador no está conectado." }
        guard let e else { return s.postura == nil ? "Levanta el teléfono." : "Apunta la pantalla hacia ti." }
        if !s.mantener { return String(format: "Tu centro está a %.0f°. «Mantener» está apagado.", e) }
        return e < Centro.entra ? "Mantengo tu centro." : String(format: "Vuelvo a tu centro (%.0f°)…", e)
    }
}

// MARK: - Piezas

/// Arriba: los pasos (barras) y cerrar.
struct CabezaPasos: View {
    var paso: Int
    var de: Int
    var cerrar: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(de > 0 ? "PASO \(paso) DE \(de)" : "ESTABILIZADOR").tracking(1.4).font(WTipo.sans(11, .semibold)).foregroundStyle(WColor.suave)
                Spacer()
                Button { cerrar() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                        .background(Circle().fill(WColor.linea.opacity(0.5)))
                }
                .accessibilityLabel("Cerrar")
            }
            if de > 0 {
                HStack(spacing: 4) {
                    ForEach(1...de, id: \.self) { i in
                        Capsule().fill(i <= paso ? Tinta.peach : WColor.linea).frame(height: 3)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.top, 10).padding(.bottom, 6)
    }
}

struct BotonPrincipal: View {
    var t: String
    var activo: Bool
    var hacer: () -> Void

    var body: some View {
        Button { hacer() } label: {
            Text(t).font(WTipo.sans(16, .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Tinta.peach.opacity(activo ? 1 : 0.35)))
        }
        .buttonStyle(Presion())
        .disabled(!activo)
        .padding(.top, 14)
    }
}

struct Flecha: View {
    var ico: String
    var nombre: String
    var hacer: () -> Void

    var body: some View {
        Button { UIImpactFeedbackGenerator(style: .soft).impactOccurred(); hacer() } label: {
            Image(systemName: ico).font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 48)
                .background(Circle().fill(WColor.linea.opacity(0.5)))
        }
        .buttonStyle(Presion())
        .accessibilityLabel(nombre)
    }
}

// MARK: - El modelo de Calibrar

/// Lee CoreMotion a 30 por segundo (la gravedad para el nivel y la postura para el barrido) y lleva los pasos 1 a 3.
final class CalibrarModelo: ObservableObject {
    enum Fase { case preparar, barrido, nivel, nada }

    @Published private(set) var medidor = Nivelador.Medidor()
    @Published private(set) var quieto = 0.0          // 0…1: 2 s quieto en «Prepáralo»
    @Published private(set) var progreso = 0.0        // 0…1: el barrido
    @Published private(set) var barridoListo = false
    @Published private(set) var hechos: Set<String> = []
    @Published private(set) var ajuste = Centro.Ajuste()
    private(set) var signoRumbo: Double?
    private(set) var signoAltura: Double?

    private let movimiento = CMMotionManager()
    private let toque = UINotificationFeedbackGenerator()
    private let servicio = EstabilizadorServicio.shared
    private var fase = Fase.preparar
    private var quietoDesde: Double?
    private var inicio = 0.0
    private var hecho = -1
    private var centrado = false
    private var alEmpezarTramo: Centro.Postura?
    private var postura: Centro.Postura?
    static let quietoSeg = 2.0

    private var ahora: Double { ProcessInfo.processInfo.systemUptime }

    func empezar() {
        guard movimiento.isDeviceMotionAvailable, !movimiento.isDeviceMotionActive else { return }
        toque.prepare()
        movimiento.deviceMotionUpdateInterval = 1.0 / 30
        let marcos = CMMotionManager.availableAttitudeReferenceFrames()
        let marco: CMAttitudeReferenceFrame = marcos.contains(.xArbitraryCorrectedZVertical) ? .xArbitraryCorrectedZVertical : .xArbitraryZVertical
        movimiento.startDeviceMotionUpdates(using: marco, to: .main) { [weak self] d, _ in
            guard let self, let d else { return }
            self.cada(d, t: self.ahora)
        }
    }

    func parar() { movimiento.stopDeviceMotionUpdates(); fase = .nada }

    func empezarBarrido() {
        fase = .barrido
        hecho = -1; centrado = false; barridoListo = false; hechos = []; progreso = 0
        // La autocalibración de DJI (04·08) solo cuando la segunda prueba la confirme: entonces se le dan 10 s antes.
        inicio = ahora + (servicio.autocalibrar() ? 10 : 0)
    }

    func empezarNivel() {
        fase = .nivel
        ajuste = Centro.Ajuste()
        medidor = Nivelador.Medidor()
    }

    /// Las flechas del nivel fino: medio grado de roll.
    func girarAMano(_ lado: Double) {
        let o = lado * Centro.Ajuste.medio
        ajuste.manual(o)
        servicio.girar(roll: o, tiempo: 0.4, modo: .relativoConRoll, por: "Nivel fino a mano", callado: true)
    }

    /// Lo que se guarda al tocar «Listo»: el nivel del iPhone (Nivelador.calibrar), el roll que giró Alma y los signos.
    func calibracion(estabilizador: Estab.Actitud?) -> Nivelador.Calibracion? {
        guard var c = Nivelador.calibrar(medidor, estabilizador: estabilizador, fecha: Date().timeIntervalSince1970) else { return nil }
        if servicio.estaConectado, !ajuste.sinEfecto { c.rollAjuste = ajuste.total }
        c.signoRumbo = signoRumbo
        c.signoAltura = signoAltura
        return c
    }

    private func cada(_ d: CMDeviceMotion, t: Double) {
        let r = d.attitude.rotationMatrix
        postura = Centro.postura(m31: r.m31, m32: r.m32, m33: r.m33)
        let u = d.userAcceleration, w = d.rotationRate
        let sacudida = (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot()
        let giro = (w.x * w.x + w.y * w.y + w.z * w.z).squareRoot() * 180 / Double.pi
        switch fase {
        case .preparar:
            if sacudida <= Nivelador.sacudidaMax, giro <= Nivelador.giroMax { quietoDesde = quietoDesde ?? t } else { quietoDesde = nil }
            let q = quietoDesde.map { min(1, (t - $0) / Self.quietoSeg) } ?? 0
            if q >= 1, quieto < 1 { toque.notificationOccurred(.success) }
            if abs(q - quieto) > 0.02 || q >= 1 { quieto = q }
        case .barrido:
            barrer(t)
        case .nivel:
            var md = medidor
            if md.medir(gx: d.gravity.x, gy: d.gravity.y, gz: d.gravity.z, sacudida: sacudida, t: t) { toque.notificationOccurred(.success) }
            medidor = md
            if servicio.estaConectado, !md.nivelado, let roll = md.roll, md.estado != .acostado,
               let o = ajuste.paso(roll: roll, t: t) {
                servicio.girar(roll: o, tiempo: 0.4, modo: .relativoConRoll, por: "Nivel fino", callado: true)
            }
        case .nada:
            break
        }
    }

    /// El barrido: una orden por tramo; al terminar cada giro de ida se aprende el signo de ese eje.
    private func barrer(_ t: Double) {
        let e = t - inicio
        guard e >= 0 else { progreso = 0; return }
        progreso = Centro.progreso(e)
        let i = min(Centro.barrido.count - 1, Int(e / Centro.tramo))
        while hecho < i {
            // El tramo que termina: ¿cuánto se movió la pantalla?
            if hecho >= 0, let a = alEmpezarTramo, let p = postura {
                let mv = Centro.barrido[hecho]
                if mv.pitch != 0, signoAltura == nil, mv.que != "al centro" { signoAltura = Centro.aprender(mandado: mv.pitch, medido: p.altura - a.altura) }
                if mv.yaw != 0, signoRumbo == nil, mv.que != "al centro" { signoRumbo = Centro.aprender(mandado: mv.yaw, medido: Centro.dif(p.rumbo, a.rumbo)) }
                if mv.que != "al centro" { hechos.insert(mv.que) }
            }
            hecho += 1
            let mv = Centro.barrido[hecho]
            alEmpezarTramo = postura
            servicio.girar(yaw: mv.yaw, pitch: mv.pitch, tiempo: Centro.giroBarrido, por: "Calibrar: " + mv.que, callado: true)
        }
        if !centrado, e >= Double(Centro.barrido.count) * Centro.tramo {
            centrado = true
            servicio.centrar(por: "Calibrar: centrar.")
        }
        if e >= Centro.duracionBarrido, !barridoListo {
            barridoListo = true
            toque.notificationOccurred(.success)
            servicio.nota("Calibrado: barrido listo" + (signoRumbo == nil || signoAltura == nil ? " (sin aprender el signo de un eje)." : "."))
        }
    }
}
