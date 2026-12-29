import CoreMotion
import SwiftUI
import UIKit

/// **Guía de movimiento** (Juan, 24-dic-2026: «las líneas de guía… donde te iban orientando hacia un camino, hacia un paneo»;
/// lógica pura en GuiaMovimientoReglas.swift). Encima de la imagen de Moments: un camino punteado con su meta, el punto que lo
/// recorre al ritmo justo y el aro, que es el teléfono. Antes de grabar se propone; mientras graba el aro sigue al giroscopio:
/// si va muy rápido se dobla y frena, si se tuerce se sale de la línea y una flecha lo trae, y al llegar todo se pone ámbar con
/// un toquecito. No mira ningún cuadro de video, no recibe toques y nunca llega al archivo. Se apaga en el botón de las Guías.

/// Lo que la guía muestra ahora, en el hilo principal. Lee el giroscopio (30 veces por segundo) solo mientras está puesta.
final class GuiaMovimientoVivo: ObservableObject {
    typealias R = GuiaMovimientoReglas

    /// Lo que se propone o se sigue (nil: nada a la vista) y, mientras graba, cómo va.
    @Published private(set) var recorrido: R.Recorrido?
    @Published private(set) var marcha: R.Marcha?
    /// Desde cuándo se ve la propuesta (para el punto que la muestra).
    private(set) var desde = Date()

    var seVe: Bool { recorrido != nil && marcha?.aviso != .seFue }
    /// Para el valor del visor en VoiceOver (nil: nada que decir).
    var voz: String? {
        guard seVe, let r = recorrido else { return nil }
        let t = R.voz(r.movimiento, marcha?.aviso)
        return t.isEmpty ? nil : t
    }

    private var puesta = false, grabando = false
    private var zoom = 1.0
    private var vista = CGSize(width: 9, height: 16)
    private var propuesta = R.Propuesta()
    private var ultima: R.Compuesta?
    /// La toma que la persona escogió para lo que eligió grabar (ElegirSujeto): manda sobre la propuesta.
    private var escogida: (movimiento: R.Movimiento, alGrabar: Bool)?
    /// Un retrato: antes de grabar, la Guía de la toma encuadra solo a lo elegido.
    var soloSujeto: Bool { escogida?.alGrabar == true }

    // El giroscopio: lo girado desde que empezó a grabar (grados).
    private let movimiento = CMMotionManager()
    private var elevacion = 0.0, elevacionAlEmpezar = 0.0
    private var derecha = 0.0, velocidad = 0.0
    private var antes: Double?, empezo: Double?

    /// Puesta en Moments (antes de grabar y grabando) con su guía encendida; al apagarse, el giroscopio también.
    func poner(_ si: Bool, grabando g: Bool, zoom z: Double) {
        zoom = z
        if si != puesta {
            puesta = si
            si ? encender() : apagar()
            if si { soltar() }
        }
        guard si, g != grabando else { return }
        grabando = g
        if g { empezar() } else { soltar() }
    }

    /// La toma escogida (nil: vuelve a proponer la suya). `alGrabar`: antes de grabar no se dibuja (el retrato se encuadra).
    func elegir(_ m: R.Movimiento?, alGrabar: Bool) {
        escogida = m.map { ($0, alGrabar) }
        guard puesta, !grabando else { return }
        soltar()
        if recorrido != nil { avisar() }
    }

    func medir(_ v: CGSize) { if v.width > 0, v.height > 0 { vista = v } }

    /// Lo que ve la Guía de la toma (nil: nada claro), 4 veces por segundo, solo antes de grabar.
    func compuesta(_ c: R.Compuesta?, vista v: CGSize, ahora: Double) {
        guard puesta, !grabando, movimiento.isDeviceMotionAvailable else { return }
        medir(v)
        guard escogida == nil else { return }
        ultima = c
        propuesta = R.proponer(propuesta, c, dePie: vista.height >= vista.width, elevacion: elevacion, ahora: ahora)
        guard propuesta.movimiento != recorrido?.movimiento else { return }
        desde = Date()
        recorrido = propuesta.movimiento.map(recorrer)
        if recorrido != nil { avisar() }
    }

    private func recorrer(_ m: R.Movimiento) -> R.Recorrido {
        R.recorrido(m, vista: (Double(vista.width), Double(vista.height)), zoom: zoom)
    }

    private func empezar() {
        guard movimiento.isDeviceMotionAvailable else { return }
        // Lo propuesto o, si aún no había nada a la vista, lo que toca con lo que se ve. Desde aquí el rumbo no cambia.
        let m = escogida?.movimiento ?? propuesta.movimiento ?? R.elegir(ultima, dePie: vista.height >= vista.width, elevacion: elevacion)
        derecha = 0; velocidad = 0; empezo = nil
        recorrido = recorrer(m)
        marcha = R.Marcha()
    }

    /// Sin grabar: la toma escogida sigue a la vista para repetirla; si no hay, se vuelve a proponer.
    private func soltar() {
        marcha = nil
        desde = Date()
        let e = puesta && movimiento.isDeviceMotionAvailable ? escogida : nil
        recorrido = e.flatMap { $0.alGrabar ? nil : recorrer($0.movimiento) }
        propuesta = R.Propuesta()
        ultima = nil
    }

    private func encender() {
        guard movimiento.isDeviceMotionAvailable, !movimiento.isDeviceMotionActive else { return }
        antes = nil
        movimiento.deviceMotionUpdateInterval = 1.0 / 30
        movimiento.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            self.giro(m)
        }
    }

    private func apagar() {
        movimiento.stopDeviceMotionUpdates()
        grabando = false
        soltar()
    }

    private func giro(_ m: CMDeviceMotion) {
        let g = (x: m.gravity.x, y: m.gravity.y, z: m.gravity.z)
        let e = R.elevacion(gravedad: g)
        let dt = antes.map { max(0, min(0.2, m.timestamp - $0)) } ?? 0
        let sube = dt > 0 ? (e - elevacion) / dt : 0
        antes = m.timestamp
        elevacion = e
        guard grabando, let r = recorrido, let ma = marcha else { return }
        if empezo == nil { empezo = m.timestamp; elevacionAlEmpezar = e }
        let gira = R.haciaLaDerecha(giro: (m.rotationRate.x, m.rotationRate.y, m.rotationRate.z), gravedad: g) * 180 / .pi
        derecha += gira * dt
        let hacia: Double
        switch r.movimiento.rumbo {
        case .derecha: hacia = gira
        case .izquierda: hacia = -gira
        case .arriba: hacia = sube
        case .abajo: hacia = -sube
        case .quieto: hacia = 0
        }
        velocidad += 0.25 * (hacia - velocidad)
        let n = R.marchar(ma, r, derecha: derecha, arriba: e - elevacionAlEmpezar, velocidad: velocidad, t: m.timestamp - (empezo ?? m.timestamp))
        guard n != ma else { return }
        marcha = n
        if n.aviso != ma.aviso { avisar() }
    }

    /// VoiceOver lo oye al proponerse y cuando cambia el aviso, nunca 30 veces por segundo.
    private func avisar() {
        guard UIAccessibility.isVoiceOverRunning, let v = voz else { return }
        AccessibilityNotification.Announcement(v).post()
    }

    deinit { movimiento.stopDeviceMotionUpdates() }
}

struct GuiaMovimientoVista: View {
    typealias R = GuiaMovimientoReglas
    @ObservedObject var vivo: GuiaMovimientoVivo
    /// Lo que bajan los avisos del visor: la letra va en el mismo lugar que la de la Guía de la toma.
    let bajan: CGFloat
    @Environment(\.accessibilityReduceMotion) private var calmado

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                if vivo.seVe, let r = vivo.recorrido {
                    if let m = vivo.marcha {
                        // Mientras graba lo mueve el giroscopio: sin reloj propio.
                        Canvas { ctx, s in pintar(ctx, s, r.movimiento, m, propone: false) }
                    } else {
                        // Antes de grabar, el punto muestra el ritmo; con Reducir movimiento espera quieto en la salida.
                        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calmado)) { t in
                            let p = calmado ? 0 : R.muestra(t.date.timeIntervalSince(vivo.desde))
                            Canvas { ctx, s in pintar(ctx, s, r.movimiento, R.Marcha(punto: p), propone: true) }
                        }
                        .transition(.opacity)
                    }
                    TrazoGuia.etiqueta(R.etiqueta(r.movimiento, vivo.marcha?.aviso), llego ? EstiloCamara.ambar : EstiloCamara.crema)
                        .padding(.top, bajan + 48)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .animation(calmado ? nil : .easeOut(duration: 0.25), value: vivo.seVe)
            .sensoryFeedback(.selection, trigger: llego) { antes, ahora in !antes && ahora }
            .onChange(of: g.size, initial: true) { _, s in vivo.medir(s) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // VoiceOver la oye en el valor del visor y en un aviso al cambiar (GuiaMovimientoVivo)
    }

    private var llego: Bool { vivo.marcha?.aviso == .llego }

    private func pintar(_ ctx: GraphicsContext, _ s: CGSize, _ mov: R.Movimiento, _ m: R.Marcha, propone: Bool) {
        let c = R.camino(mov.rumbo)
        let de = CGPoint(x: c.de.x * s.width, y: c.de.y * s.height), a = CGPoint(x: c.a.x * s.width, y: c.a.y * s.height)
        if mov.rumbo == .quieto { pintarQuieto(ctx, a, m, acerca: mov.acerca) } else { pintarCamino(ctx, de, a, mov.rumbo, m, propone: propone) }
    }

    private func aro(_ p: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }

    /// El camino: lo recorrido en línea llena, lo que falta punteado, la meta, el punto del ritmo y el aro del teléfono.
    private func pintarCamino(_ ctx: GraphicsContext, _ de: CGPoint, _ a: CGPoint, _ rumbo: R.Rumbo, _ m: R.Marcha, propone: Bool) {
        let llego = m.aviso == .llego
        let color = llego ? EstiloCamara.ambar : EstiloCamara.crema
        let en = { (f: Double) in CGPoint(x: de.x + (a.x - de.x) * CGFloat(f), y: de.y + (a.y - de.y) * CGFloat(f)) }
        let va = max(0, min(1, m.avance))
        let yo = en(va)

        var falta = Path(); falta.move(to: yo); falta.addLine(to: a)
        if !llego { TrazoGuia.pintar(ctx, falta, EstiloCamara.crema.opacity(0.85), ancho: 3, raya: [0.1, 11]) }
        if va > 0 {
            var hecho = Path(); hecho.move(to: de); hecho.addLine(to: yo)
            TrazoGuia.pintar(ctx, hecho, color, ancho: 3)
        }
        TrazoGuia.pintar(ctx, aro(a, 15), color, ancho: 2, raya: llego ? [] : [5, 6])

        // El punto que marca el ritmo (con Reducir movimiento, solo antes de grabar y quieto).
        if !llego, !(calmado && !propone) {
            let p = en(m.punto)
            ctx.fill(aro(p, 7), with: .color(.black.opacity(0.45)))
            ctx.fill(aro(p, 5.5), with: .color(EstiloCamara.crema))
        }
        // La flecha del rumbo: antes de grabar, en medio del camino.
        if propone, let f = rumbo.flecha {
            let medio = en(0.5)
            TrazoGuia.flecha(ctx, rumbo.aLoAncho ? CGPoint(x: medio.x, y: medio.y - 20) : CGPoint(x: medio.x - 20, y: medio.y), f)
        }
        // El aro: se sale de la línea lo que el teléfono se tuerce.
        let fuera = CGFloat(max(-1.6, min(1.6, m.desvio))) * 20
        let t = rumbo.aLoAncho ? CGPoint(x: yo.x, y: yo.y - fuera) : CGPoint(x: yo.x + fuera, y: yo.y)
        TrazoGuia.pintar(ctx, aro(t, 11), color, ancho: 3)
        guard !propone else { return }
        if m.aviso == .rapido, let f = rumbo.alReves.flecha {
            // Muy rápido: el aro se dobla y dos puntas miran hacia atrás.
            TrazoGuia.pintar(ctx, aro(t, 17), color, ancho: 2)
            let atras: CGFloat = (rumbo == .derecha || rumbo == .abajo) ? -1 : 1
            for d in [28, 38] as [CGFloat] {
                TrazoGuia.flecha(ctx, rumbo.aLoAncho ? CGPoint(x: t.x + atras * d, y: t.y) : CGPoint(x: t.x, y: t.y + atras * d), f)
            }
        } else if m.aviso == .torcido {
            // Torcido: una punta lo trae de vuelta a la línea, del lado de afuera.
            let lado: CGFloat = m.desvio > 0 ? 1 : -1
            if rumbo.aLoAncho { TrazoGuia.flecha(ctx, CGPoint(x: t.x, y: t.y - lado * 24), m.desvio > 0 ? .abajo : .arriba) }
            else { TrazoGuia.flecha(ctx, CGPoint(x: t.x + lado * 24, y: t.y), m.desvio > 0 ? .izquierda : .derecha) }
        }
    }

    /// Quieto: la meta es un aro punteado que se llena con el tiempo; el teléfono, el punto que no debe salirse.
    /// Al acercarse o alejarse, el aro crece o se achica al ritmo justo (los pasos no se miden).
    private func pintarQuieto(_ ctx: GraphicsContext, _ c: CGPoint, _ m: R.Marcha, acerca: Double) {
        let llego = m.aviso == .llego, torcido = m.aviso == .torcido
        let color = llego ? EstiloCamara.ambar : EstiloCamara.crema
        let radio: CGFloat = 26 + CGFloat(acerca == 0 ? 0 : acerca > 0 ? 16 * m.punto : 16 * (1 - m.punto))
        TrazoGuia.pintar(ctx, aro(c, radio), color.opacity(llego ? 1 : 0.85), ancho: torcido ? 3 : 2, raya: llego ? [] : [5, 6])
        if !llego, m.punto > 0 {
            var arco = Path()
            arco.addArc(center: c, radius: radio, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * m.punto), clockwise: false)
            TrazoGuia.pintar(ctx, arco, color, ancho: 3.5)
        }
        let p = CGPoint(x: c.x + CGFloat(max(-2, min(2, m.desvio))) * (radio - 6), y: c.y - CGFloat(max(-2, min(2, m.desvioAlto))) * (radio - 6))
        ctx.fill(aro(p, 7.5), with: .color(.black.opacity(0.45)))
        ctx.fill(aro(p, 6), with: .color(color))
        if torcido {
            var vuelve = Path(); vuelve.move(to: p); vuelve.addLine(to: c)
            TrazoGuia.pintar(ctx, vuelve, color, ancho: 2, raya: [4, 6])
        }
    }
}
