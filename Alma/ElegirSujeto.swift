import CoreVideo
import ImageIO
import SwiftUI
import UIKit
import Vision

/// **Elegir qué se graba** (Juan, 24-dic-2026: «¿qué es lo que quiero grabar? Esto… y entonces ahí sí empezamos a guiarlo con las
/// tomas»; lógica pura en ElegirSujetoReglas.swift). Aquí está lo que sigue a lo elegido y lo que pinta:
///   · `ElegirSujeto` recibe de MomentsMarcas lo que Alma ya reconoce (2 cuadros por segundo) y, solo con algo elegido, lo sigue
///     6 veces por segundo con el rastreador de Vision EN EL TELÉFONO (VNTrackObjectRequest). Mientras se graba no mira ningún
///     cuadro (MomentsConsejo.tocaSeguir); al volver, busca otra vez lo elegido. Solo quedan cajas y giros en memoria: nadie se
///     reconoce por su cara, nada se guarda y nada sale del teléfono (hay un check).
///   · `TocarParaElegir` separa el toque del zoom de deslizar; `ElegirSujetoVista` pinta la marca ámbar con su ×, la línea que
///     invita y los botones de las tomas. Nunca es un paso obligatorio: sin elegir, todo sigue en automático.
final class ElegirSujeto: ObservableObject {
    typealias R = ElegirSujetoReglas
    typealias K = MomentsMarcasReglas

    struct Pintura: Equatable {
        var elegido: R.Elegido?
        /// Se acaba de grabar (o se giró el teléfono) y se busca otra vez: la caja aún no se pinta.
        var buscando = false
        var escena = R.Escena.nada
        var linea: String?
        var imagen: (ancho: Double, alto: Double) = (1080, 1920)
        static func == (a: Pintura, b: Pintura) -> Bool {
            a.elegido == b.elegido && a.buscando == b.buscando && a.escena == b.escena && a.linea == b.linea && a.imagen == b.imagen
        }
    }

    // Hilo principal.
    @Published private(set) var pintura = Pintura()
    /// La toma que se escogió de las que se ofrecen (nil: ninguna; la guía propone la suya).
    @Published private(set) var toma: R.Toma?
    /// Lleva el enfoque y la exposición a un punto de la vista (nil: vuelven a automático).
    var enfocar: ((CGPoint?) -> Void)?
    /// Le da a la Guía de movimiento la toma escogida (nil: la suya). `alGrabar`: no se dibuja antes de grabar.
    var lleva: ((GuiaMovimientoReglas.Movimiento?, _ alGrabar: Bool) -> Void)?
    private var vista = CGSize(width: 9, height: 16)
    private var enfocado: (x: Double, y: Double, en: Double)?

    /// Lo que comparten el hilo principal y la cola de los cuadros, siempre con el candado.
    private struct Dentro {
        var visto = R.Visto()
        var cajas: [K.Caja] = []
        var imagen: (ancho: Double, alto: Double) = (1080, 1920)
        var orientacion = CGImagePropertyOrientation.right
        var elegido: R.Elegido?
        var buscando = false
        /// De dónde arranca el rastro (al elegir y cuando lo reconocido lo corrige).
        var semilla: K.Caja?
        var ultimo: Double?
        /// Hay un cuadro en el rastreador: los demás se sueltan (nunca hay más de uno esperando).
        var ocupado = false
        var linea: String?
        var lineaHasta = 0.0
        var invito = false
        /// Cambia con cada elección: lo que el rastreador miraba de antes ya no vale.
        var vez = 0
    }
    private let candado = NSLock()
    private var dentro = Dentro()

    // Solo en su cola: el rastreador no frena la de los cuadros, donde se mide el parpadeo de las luces.
    private let colaRastro = DispatchQueue(label: "alma.camara.rastro", qos: .utility)
    private var rastreador = VNSequenceRequestHandler()
    private var rastro: VNTrackObjectRequest?

    private func con<T>(_ f: (inout Dentro) -> T) -> T {
        candado.lock()
        defer { candado.unlock() }
        return f(&dentro)
    }

    private static var ahora: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: - En la cola de los cuadros

    /// Lo que Alma reconoció en este cuadro (MomentsMarcas.mirar). Devuelve lo que se marca: sin la gente que va de paso.
    func ver(personas: [K.Caja], caras: [R.Cara], otras: [K.Caja], etiquetas: [String: Double], orientacion: CGImagePropertyOrientation,
             imagen: (ancho: Double, alto: Double), ahora: Double) -> [K.Caja] {
        let marcar = con { d -> [K.Caja] in
            // Se giró el teléfono: las cajas de antes viven en otra imagen.
            if orientacion != d.orientacion { d.visto = R.Visto(); Self.volverABuscar(&d, ahora: ahora) }
            d.orientacion = orientacion
            d.imagen = imagen
            d.visto = R.ver(d.visto, personas: personas, caras: caras, otras: otras, etiquetas: etiquetas, ahora: ahora)
            d.cajas = R.paraTocar(d.visto, otras: K.elegir(otras, nombreResalta: K.nombreDeLoQueResalta(etiquetas)), ahora: ahora)
            if let e = d.elegido {
                let c = R.corregir(e, d.visto, cajas: d.cajas, ahora: ahora)
                if d.buscando {
                    // Otra vez a la vista: solo si de verdad se reconoció.
                    if let c, c.corrigio || e.que == .lugar || (e.que != .uno && c.elegido.bien == ahora) {
                        d.elegido = c.elegido; d.buscando = false; d.semilla = c.elegido.caja
                    } else if ahora - e.bien > R.pierde { Self.perder(&d, ahora: ahora) }
                } else if let c {
                    // El rastro arranca de nuevo solo si se había corrido.
                    if c.corrigio && K.iou(c.elegido.caja, e.caja) < 0.6 { d.semilla = c.elegido.caja }
                    d.elegido = c.elegido
                } else { Self.perder(&d, ahora: ahora) }
            } else if !d.invito && d.visto.escena != .nada {
                d.invito = true
                d.linea = R.invitacion; d.lineaHasta = ahora + R.seVe
            }
            if d.linea != nil && ahora >= d.lineaHasta { d.linea = nil }
            return R.paraMarcar(d.visto, otras: otras, ahora: ahora)
        }
        publicar()
        return marcar
    }

    /// Alma dejó de mirar (se grabó, o algo tapó la Cámara) y vuelve: lo elegido se busca otra vez.
    func reiniciar() {
        con { d in
            d.visto = R.Visto()
            Self.volverABuscar(&d, ahora: Self.ahora)
        }
    }

    private static func volverABuscar(_ d: inout Dentro, ahora: Double) {
        guard d.elegido != nil else { return }
        d.elegido?.bien = ahora
        d.buscando = true
        d.semilla = nil
    }

    private static func perder(_ d: inout Dentro, ahora: Double) {
        d.elegido = nil; d.buscando = false; d.semilla = nil
        d.vez += 1
        d.linea = R.perdido; d.lineaHasta = ahora + R.seVe
    }

    /// ¿Toca seguir lo elegido en este cuadro? Lo pregunta MomentsConsejo, que sabe si se graba.
    func toca(_ ahora: Double, activo: Bool, grabando: Bool) -> Bool {
        con { d in
            guard !d.ocupado, R.tocaSeguir(ahora: ahora, ultimo: d.ultimo, hay: d.elegido?.que == .uno && !d.buscando, activo: activo, grabando: grabando) else { return false }
            d.ultimo = ahora
            d.ocupado = true
            return true
        }
    }

    /// Sigue lo elegido en un cuadro, en su propia cola, y lo suelta.
    func seguir(_ pb: CVPixelBuffer, ahora: Double) {
        colaRastro.async { [weak self] in
            guard let self else { return }
            self.rastrear(pb, ahora: ahora)
            self.con { $0.ocupado = false }
        }
    }

    private func rastrear(_ pb: CVPixelBuffer, ahora: Double) {
        let (semilla, orientacion, mia) = con { d -> (K.Caja?, CGImagePropertyOrientation, Int) in
            defer { d.semilla = nil }
            return (d.semilla, d.orientacion, d.vez)
        }
        if let s = semilla {
            // Vision cuenta desde abajo a la izquierda.
            let r = CGRect(x: s.x, y: 1 - s.y - s.alto, width: s.ancho, height: s.alto)
            rastreador = VNSequenceRequestHandler()
            let p = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: r))
            p.trackingLevel = .accurate
            rastro = p
        }
        guard let p = rastro else { return }
        var c: K.Caja?
        if (try? rastreador.perform([p], on: pb, orientation: orientacion)) != nil, let o = p.results?.first as? VNDetectedObjectObservation {
            p.inputObservation = o
            let b = o.boundingBox
            c = K.deVision(x: b.minX, y: b.minY, ancho: b.width, alto: b.height, tipo: .objeto, confianza: Double(o.confidence))
        }
        con { d in
            guard d.vez == mia, !d.buscando, let e = d.elegido else { return }
            if let n = R.rastrear(e, c, ahora: ahora) { d.elegido = n } else { Self.perder(&d, ahora: ahora) }
        }
        publicar()
    }

    // MARK: - Hilo principal

    func medir(_ v: CGSize) {
        guard v.width > 0, v.height > 0, v != vista else { return }
        vista = v
        if let t = toma { llevar(t) }
    }

    /// Un toque en la imagen: elige lo que hay ahí o, si ya estaba elegido, lo suelta.
    func tocar(_ p: CGPoint) {
        let (e, cajas, imagen, escena) = con { ($0.elegido, $0.cajas, $0.imagen, $0.visto.escena) }
        let v = (ancho: Double(vista.width), alto: Double(vista.height))
        guard let c = R.alTocar(e, x: Double(p.x), y: Double(p.y), cajas: cajas, imagen: imagen, vista: v) else { return soltar() }
        poner(R.Elegido(que: .uno, caja: c, escena: escena, bien: Self.ahora))
    }

    func elegir(_ c: K.Caja) { poner(R.Elegido(que: .uno, caja: c, escena: pintura.escena, bien: Self.ahora)) }

    /// El botón de «Los dos», «Todos» o «El lugar».
    func elegirConjunto() {
        let t = Self.ahora
        let e = con { d -> R.Elegido? in
            if d.visto.escena.esLugar { return R.Elegido(que: .lugar, caja: K.Caja(x: 0, y: 0, ancho: 1, alto: 1, tipo: .objeto), escena: d.visto.escena, bien: t) }
            let ps = R.protagonistas(d.visto.personas, ahora: t).map(\.caja)
            guard ps.count >= 2, let j = R.juntar(ps) else { return nil }
            return R.Elegido(que: .juntos(cuantos: ps.count), caja: j.caja, escena: d.visto.escena, bien: t, separados: j.separados)
        }
        if let e { poner(e) }
    }

    func soltar() {
        con { d in
            d.elegido = nil; d.buscando = false; d.semilla = nil; d.linea = nil
            d.vez += 1
        }
        pintar()
    }

    private func poner(_ e: R.Elegido) {
        con { d in
            d.elegido = e; d.buscando = false; d.linea = nil; d.invito = true
            d.semilla = e.que == .uno ? e.caja : nil
            d.vez += 1
        }
        escoger(nil)
        enfocado = nil
        pintar()
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Una de las tomas que se ofrecen; la misma otra vez la quita.
    func escoger(_ t: R.Toma?) {
        toma = t == toma ? nil : t
        if let t = toma { llevar(t) } else { lleva?(nil, false) }
    }

    private func llevar(_ t: R.Toma) {
        guard let e = pintura.elegido else { return }
        let v = (ancho: Double(vista.width), alto: Double(vista.height))
        let ve = GuiaTomaReglas.visible(imagen: pintura.imagen, vista: v).ancho
        lleva?(R.movimiento(t, e, dePie: v.alto >= v.ancho, visible: ve), t == .tercios)
    }

    private func publicar() { DispatchQueue.main.async { [weak self] in self?.pintar() } }

    /// Lo de ahora a la pantalla, y el enfoque a donde va lo elegido.
    private func pintar() {
        let t = Self.ahora
        let (n, foco) = con { d in
            (Pintura(elegido: d.elegido, buscando: d.buscando, escena: d.visto.escena, linea: d.linea, imagen: d.imagen),
             d.buscando ? nil : d.elegido.flatMap { R.foco($0, d.visto, ahora: t) })
        }
        let antes = pintura
        if n != antes { pintura = n }
        if n.elegido == nil {
            if toma != nil { escoger(nil) }
            if enfocado != nil { enfocado = nil; enfocar?(nil) }
        } else if n.elegido?.que == .lugar {
            if enfocado != nil { enfocado = nil; enfocar?(nil) }
        } else if let f = foco, R.tocaEnfocar(antes: enfocado, x: f.x, y: f.y, ahora: t) {
            enfocado = (f.x, f.y, t)
            let r = K.aPantalla(K.Caja(x: f.x, y: f.y, ancho: 0, alto: 0, tipo: .objeto), imagen: n.imagen, vista: (Double(vista.width), Double(vista.height)))
            enfocar?(CGPoint(x: min(max(0, CGFloat(r.x)), vista.width), y: min(max(0, CGFloat(r.y)), vista.height)))
        }
        // VoiceOver lo oye al elegir, al soltar o al perderse; nunca con cada paso del rastro.
        if UIAccessibility.isVoiceOverRunning {
            if n.elegido?.que != antes.elegido?.que, let e = n.elegido { AccessibilityNotification.Announcement("Elegido: " + R.nombre(e)).post() }
            else if n.linea != antes.linea, let l = n.linea { AccessibilityNotification.Announcement(l).post() }
        }
    }
}

/// El toque que elige, sin chocar con el zoom: si el dedo se movió 6 pt en algún momento, fue zoom y no elige nada.
struct TocarParaElegir: ViewModifier {
    typealias R = ElegirSujetoReglas
    let sujeto: ElegirSujeto
    /// Solo en Moments, sin grabar y sin nada encima.
    let puesto: Bool
    @State private var dedo: (inicio: CGPoint, desde: Date, zoomo: Bool)?

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if dedo?.inicio != v.startLocation { dedo = (v.startLocation, v.time, false) }
                    if R.esZoom(dx: Double(v.translation.width), dy: Double(v.translation.height)) { dedo?.zoomo = true }
                }
                .onEnded { v in
                    let d = dedo
                    dedo = nil
                    guard puesto, let d, R.esToque(zoomo: d.zoomo, dx: Double(v.translation.width), dy: Double(v.translation.height),
                                                   dura: v.time.timeIntervalSince(d.desde)) else { return }
                    sujeto.tocar(v.location)
                }
        )
    }
}

/// Encima de la imagen: la marca ámbar de lo elegido con su ×, la línea que invita y los botones. Solo los botones reciben toques.
struct ElegirSujetoVista: View {
    typealias R = ElegirSujetoReglas
    typealias K = MomentsMarcasReglas
    @ObservedObject var sujeto: ElegirSujeto
    @ObservedObject var marcas: MomentsMarcas
    /// Con la Guía de la toma apagada se elige y se enfoca, pero no se ofrecen tomas.
    let conTomas: Bool
    /// Lo que ocupa lo de abajo (las marcas del zoom, o la tira de controles abierta): ControlesProReglas.sitio.
    let abajo: CGFloat
    @Environment(\.accessibilityReduceMotion) private var quieto
    @Environment(\.accessibilityVoiceOverEnabled) private var conVoz

    var body: some View {
        GeometryReader { g in
            let p = sujeto.pintura
            let acostado = g.size.width > g.size.height
            ZStack {
                if let e = p.elegido, !p.buscando, e.que != .lugar { marca(e, p, g.size) }
                // De pie, sobre las marcas del zoom; acostado, a media altura a la izquierda: el camino de la guía queda libre.
                Group {
                    if acostado { VStack(alignment: .leading, spacing: 2) { botones(p) } } else {
                        VStack(spacing: 2) {
                            linea(p)
                            HStack(spacing: 8) { botones(p, conLinea: false) }
                        }
                    }
                }
                .padding(.leading, acostado ? 12 : 0)
                .padding(.bottom, abajo)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: acostado ? .leading : .bottom)
            }
            .frame(width: g.size.width, height: g.size.height)
            .animation(quieto ? nil : .easeOut(duration: 0.2), value: p)
            .animation(quieto ? nil : .easeOut(duration: 0.2), value: sujeto.toma)
            .onChange(of: g.size, initial: true) { _, s in sujeto.medir(s) }
        }
    }

    @ViewBuilder private func linea(_ p: ElegirSujeto.Pintura) -> some View {
        if let l = p.linea {
            Text(l).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.tinta)
                .padding(.horizontal, 14).padding(.vertical, 7).background(Capsule().fill(.black.opacity(0.6)))
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    @ViewBuilder private func botones(_ p: ElegirSujeto.Pintura, conLinea: Bool = true) -> some View {
        if conLinea { linea(p) }
        if let e = p.elegido {
            if conTomas {
                // Con una escogida quedan las demás a un toque: se quita y vuelven.
                ForEach(R.tomas(e).filter { sujeto.toma == nil || sujeto.toma == $0 }, id: \.self) { t in
                    boton(t.nombre, encendido: sujeto.toma == t) { sujeto.escoger(t) }
                }
            }
            if e.que == .lugar { boton("El lugar ×", encendido: false, dice: "Soltar el lugar") { sujeto.soltar() } }
        } else {
            if let c = p.escena.conjunto { boton(c, encendido: false, dice: "Grabar: " + c) { sujeto.elegirConjunto() } }
            // Con VoiceOver no se apunta a la imagen: cada cosa marcada es un botón.
            if conVoz {
                ForEach(marcas.pintura.marcas) { m in
                    if let n = m.caja.nombre { boton(n, encendido: false, dice: "Grabar: " + n) { sujeto.elegir(m.caja) } }
                }
            }
        }
    }

    private func boton(_ t: String, encendido: Bool, dice: String? = nil, _ hacer: @escaping () -> Void) -> some View {
        Button(action: hacer) {
            Text(t).font(EstiloCamara.texto(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(encendido ? EstiloCamara.negro : EstiloCamara.tinta)
                .padding(.horizontal, 13).padding(.vertical, 8)
                .background(Capsule().fill(encendido ? EstiloCamara.ambar : Color.black.opacity(0.6)))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dice ?? t)
        .accessibilityAddTraits(encendido ? .isSelected : [])
    }

    /// La marca de lo elegido: esquinas ámbar, su nombre y la × que lo suelta, siempre dentro de la pantalla.
    private func marca(_ e: R.Elegido, _ p: ElegirSujeto.Pintura, _ s: CGSize) -> some View {
        let r = K.aPantalla(e.caja, imagen: p.imagen, vista: (Double(s.width), Double(s.height)))
        let x = min(max(26, CGFloat(r.x + r.ancho)), s.width - 26), y = min(max(26, CGFloat(r.y)), s.height - abajo - 66)
        return ZStack {
            MarcaEsquinas(nombre: R.nombre(e), ancho: r.ancho, alto: r.alto, color: EstiloCamara.ambar, grueso: 3)
                .frame(width: CGFloat(r.ancho), height: CGFloat(r.alto))
                .position(x: CGFloat(r.x + r.ancho / 2), y: CGFloat(r.y + r.alto / 2))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Button { sujeto.soltar() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(EstiloCamara.negro)
                    .frame(width: 24, height: 24).background(Circle().fill(EstiloCamara.ambar))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: x, y: y)
            .accessibilityLabel("Soltar " + R.nombre(e))
        }
        .transition(.opacity)
    }
}
