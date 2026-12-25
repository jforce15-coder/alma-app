import AVFoundation
import SwiftUI
import UIKit

/// **Controles profesionales de la Cámara** (Juan, 24-dic-2026: eligió C · Imagen; números y reglas en ControlesProReglas.swift).
///   · `MandosCamara`: lo que está a mano y lo que hace el dedo sobre la imagen (hilo principal).
///   · `LenteManual`: lo que se le pide al lente, siempre dentro de sus límites (en la cola de la cámara). La sesión de cámara
///     vive solo en CamaraEnVivo.swift.
///   · Las vistas: la tira de controles, la regla que sale al deslizar, AUTO, el botón del control elegido, el cuadro del enfoque y
///     la señal de la primera vez. CamaraEnVivo.swift las acomoda.
final class MandosCamara: ObservableObject {
    typealias R = ControlesProReglas
    typealias C = CamaraReglas

    /// Lo que el lente tiene puesto ahora (en automático también).
    struct Lecturas {
        var obturacion = 1.0 / 60, iso = 100.0, kelvin = 5000.0, foco = 0.5, desfase = 0.0
    }

    /// Los valores a mano del lente. Los del color viven en el rollo.
    @Published private(set) var mano: R.Mano = [:]
    @Published private(set) var tipo = MomentsReglas.tipoDeFabrica
    @Published private(set) var elegido = R.elegido(.obt, MomentsReglas.tipoDeFabrica)
    @Published private(set) var limites = R.Limites()
    /// Lo que muestra la regla (la luz, si se desliza hacia arriba) y dónde va, con decimales, mientras el dedo la mueve.
    @Published private(set) var enRegla: R.Control = .ev
    @Published private(set) var posicion: Double?
    @Published private(set) var reglaVisible = false
    @Published private(set) var aviso: String?
    /// Dónde se tocó para enfocar.
    @Published private(set) var toque: Toque?
    struct Toque: Equatable { let id = UUID(); let punto: CGPoint }

    var grabando = false
    /// La cámara ya está en un lente suelto (los que se fijan a mano).
    var enLente = false
    var leer: () -> Lecturas = { Lecturas() }
    /// Cambió algo del lente: la cámara lo pone.
    var alCambiar: () -> Void = {}
    /// El rollo abierto, donde viven el look y su retoque.
    var rollo: () -> C.Rollo? = { nil }
    var cambiarRollo: ((inout C.Rollo) -> Void) -> Void = { _ in }

    private let tic = UISelectionFeedbackGenerator()
    /// El dedo que desliza. `pasos`: la escala con que empezó (al pasar a un lente suelto los límites cambian; la regla no salta).
    private struct Dedo {
        var eje: R.Eje?
        var control: R.Control
        var antes: R.Mano
        var pasos: [Double] = []
        var inicio = 0.0
        var paso = 0
        var valor = 0.0
        /// Rehacen la cámara (los cuadros, el formato): se le piden al levantar el dedo, una sola vez.
        var alSoltar = false
    }
    private var dedo: Dedo?
    private var esconder: DispatchWorkItem?
    private var callar: DispatchWorkItem?

    // MARK: Leer

    func esMano(_ c: R.Control) -> Bool {
        guard c.delRollo else { return mano[c] != nil }
        return c == .look ? (rollo()?.look ?? .cine) != .cine : valor(c) != 0
    }

    func valor(_ c: R.Control) -> Double {
        if let v = mano[c] { return v }
        let r = rollo(), l = leer()
        switch c {
        case .ev: return mano[.obt] != nil && mano[.iso] != nil ? l.desfase : 0
        case .obt: return l.obturacion
        case .iso: return l.iso
        case .blancos: return l.kelvin
        case .foco: return l.foco
        case .cuadros: return CapturaReglas.fpsVideo
        case .formato: return 0
        case .look: return Double(C.Look.allCases.firstIndex(of: r?.look ?? .cine) ?? 0)
        case .color: return r?.retoque?.color ?? 0
        case .detalle: return r?.retoque?.detalle ?? 0
        case .luces: return r?.retoque?.luces ?? 0
        }
    }

    func texto(_ c: R.Control) -> String { R.texto(c, valor(c), tipo) }
    func pasos(_ c: R.Control) -> [Double] {
        if let d = dedo, d.control == c, !d.pasos.isEmpty { return d.pasos }
        return R.pasos(c, tipo, limites, fps: R.fps(mano))
    }
    func indice(_ c: R.Control) -> Int { R.indice(valor(c), c, en: pasos(c)) }
    /// Desde dónde se mueve: la luz parte de lo que se pidió, no de lo que mide la cámara.
    private func inicio(_ c: R.Control) -> Int { c == .ev ? R.indice(mano[.ev] ?? 0, c, en: pasos(c)) : indice(c) }
    var controles: [R.Control] { R.controles(tipo) }
    var cuantosAMano: Int { controles.filter(esMano).count }

    // MARK: Cambiar

    func elegir(_ c: R.Control) {
        tic.selectionChanged()
        // Tocar otra vez el elegido lo devuelve a automático (o lo toma a mano donde está).
        if c == elegido { alternar(c); return }
        elegido = c
        mostrar(c, 1.6)
    }

    /// Entre automático y a mano. A mano se parte del valor que tenía puesto la cámara.
    func alternar(_ c: R.Control) {
        if esMano(c) {
            guard puede(c) else { return }
            soltar(c)
            decir(c.nombre + " en automático")
        } else if c.pideLente {
            guard puede(c) else { return }
            mano = R.poner(mano, c, valor(c), tipo)
            alCambiar()
            decir(c.nombre + " a mano")
        } else {
            decir("Desliza la imagen a los lados para cambiarlo")
        }
        mostrar(c, 1.6)
    }

    private func soltar(_ c: R.Control) {
        if c.delRollo { ponerEnRollo(c, 0) } else {
            mano[c] = nil
            mano = R.cabe(mano, tipo)
            alCambiar()
        }
    }

    /// Un paso más o menos (VoiceOver).
    func paso(_ c: R.Control, _ d: Int) {
        elegido = c
        poner(c, inicio(c) + d)
        mostrar(c, 1.6)
    }

    /// La única puerta para cambiar un valor con el dedo.
    private func poner(_ c: R.Control, _ i: Int) {
        guard puede(c) else { return }
        let v = pasos(c), k = max(0, min(v.count - 1, i))
        if c.delRollo { ponerEnRollo(c, v[k]) } else {
            mano = R.poner(mano, c, v[k], tipo)
            if dedo != nil, c == .cuadros || c == .formato { dedo?.alSoltar = true } else { alCambiar() }
        }
        tic.selectionChanged()
        if let t = R.explica(c, v[k], mano, tipo, desfase: leer().desfase) { decir(t) } else { aviso = nil }
    }

    private func puede(_ c: R.Control) -> Bool {
        guard let t = R.impide(c, grabando: grabando, enLente: enLente, limites) else { return true }
        decir(t)
        return false
    }

    private func ponerEnRollo(_ c: R.Control, _ x: Double) {
        cambiarRollo { r in
            if c == .look { r.look = R.look(x); return }
            var q = r.retoque ?? C.Retoque()
            switch c {
            case .color: q.color = x
            case .detalle: q.detalle = x
            default: q.luces = x
            }
            r.retoque = q.nada ? nil : q
        }
    }

    /// AUTO: todo vuelve de un toque, con el look Cine.
    func todoAuto() {
        guard cuantosAMano > 0 else { decir("Todo en automático, look Cine"); return }
        tic.selectionChanged()
        mano = R.todoAuto(mano, grabando: grabando)
        let conLook = controles.contains(.look)
        cambiarRollo { r in
            if conLook { r.look = .cine }
            r.retoque = nil
        }
        alCambiar()
        decir(mano.isEmpty ? "Todo en automático, look Cine" : "En automático; los cuadros y el formato, al parar")
    }

    /// Lo llama la cámara al cambiar entre Foto, Video y Moments.
    func ponerTipo(_ t: MomentsReglas.Tipo) {
        guard t != tipo else { return }
        tipo = t
        mano = R.cambiarTipo(mano, a: t)
        elegido = R.elegido(elegido, t)
        dedo = nil
        posicion = nil
        reglaVisible = false
        aviso = nil
        toque = nil
    }

    /// Lo llama la cámara cada vez que se arma: los límites de este lente, y si pudo dar el formato pedido.
    func armada(_ l: R.Limites, enLente e: Bool, sinMaximo: Bool) {
        limites = l
        enLente = e
        if let f = mano[.cuadros], tipo == .video, !l.cuadros.contains(f) {
            decir("Este lente no graba a \(Int(f))")
            mano[.cuadros] = nil
            alCambiar()
        }
        if sinMaximo, mano[.formato] != nil {
            decir("Este lente no da " + R.Formato.maximo.nombre(tipo))
            mano[.formato] = nil
            alCambiar()
        }
    }

    // MARK: El dedo sobre la imagen

    /// Desliza (desde donde tocó). false: no es de los controles (en Moments, el zoom).
    @discardableResult
    func deslizar(dx: Double, dy: Double, ancho: Double) -> Bool {
        if dedo == nil { dedo = Dedo(control: elegido, antes: mano) }
        guard var d = dedo else { return true }
        if d.eje == nil {
            guard let e = R.eje(dx: dx, dy: dy, tipo) else { return true }
            d.eje = e
            d.control = e == .luz ? .ev : elegido
            d.pasos = pasos(d.control)
            d.paso = inicio(d.control)
            d.inicio = Double(d.paso)
            d.valor = valor(d.control)
            dedo = d
            if e != .zoom { tic.prepare() }
        }
        guard let e = d.eje, e != .zoom else { return false }
        guard puede(d.control) else { return true }
        let p = R.posicion(inicio: d.inicio, dx: dx, dy: dy, eje: e, cuantos: d.pasos.count, ancho: ancho)
        posicion = p
        mostrar(d.control, nil)
        let i = Int(p.rounded())
        if i != d.paso {
            dedo?.paso = i
            poner(d.control, i)
        }
        return true
    }

    /// Levantó el dedo. true: era de los controles.
    @discardableResult
    func soltarDedo() -> Bool {
        guard let d = dedo else { return false }
        dedo = nil
        guard d.eje != .zoom else { return false }
        if d.alSoltar { alCambiar() }
        if posicion != nil { mostrar(d.control, 0.9) }
        posicion = nil
        return true
    }

    /// Llegó un segundo dedo: era el zoom. Lo que alcanzó a moverse vuelve a como estaba.
    func deshacer() {
        guard let d = dedo else { return }
        dedo = nil
        posicion = nil
        reglaVisible = false
        aviso = nil
        guard d.eje != nil, d.paso != Int(d.inicio) else { return }
        if d.control.delRollo { ponerEnRollo(d.control, d.valor) } else {
            mano = d.antes
            alCambiar()
        }
    }

    /// Tocó para enfocar: el enfoque a mano se suelta y el automático va a ese punto.
    func toco(_ p: CGPoint) {
        toque = Toque(punto: p)
        if mano[.foco] != nil { mano[.foco] = nil; alCambiar() }
    }

    // MARK: La regla y el aviso

    private func mostrar(_ c: R.Control, _ segundos: Double?) {
        esconder?.cancel()
        if enRegla != c { enRegla = c }
        if !reglaVisible { reglaVisible = true }
        guard let segundos else { return }
        let w = DispatchWorkItem { [weak self] in self?.reglaVisible = false }
        esconder = w
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos, execute: w)
    }

    func decir(_ t: String) {
        callar?.cancel()
        if aviso != t {
            aviso = t
            UIAccessibility.post(notification: .announcement, argument: t)
        }
        let w = DispatchWorkItem { [weak self] in self?.aviso = nil }
        callar = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w)
    }
}

// MARK: - Lo que se le pide al lente

/// Todo dentro de los límites del formato de ahora; con el lente ya tomado (lockForConfiguration), en la cola de la cámara.
enum LenteManual {
    typealias R = ControlesProReglas

    /// Los límites de verdad: los números, del formato de ahora; lo que se deja fijar a mano, del lente suelto que se usaría.
    static func limites(_ dev: AVCaptureDevice, suelto: AVCaptureDevice, cuadros: [Double], maximo: Bool) -> R.Limites {
        let f = dev.activeFormat
        return R.Limites(isoMin: Double(f.minISO), isoMax: Double(f.maxISO),
                         obtMin: f.minExposureDuration.seconds, obtMax: f.maxExposureDuration.seconds,
                         evMin: Double(dev.minExposureTargetBias), evMax: Double(dev.maxExposureTargetBias),
                         cuadros: cuadros.isEmpty ? [CapturaReglas.fpsVideo] : cuadros, formatos: maximo ? [.normal, .maximo] : [.normal],
                         exposicion: suelto.isExposureModeSupported(.custom),
                         blancos: suelto.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
                         foco: suelto.isLockingFocusWithCustomLensPositionSupported)
    }

    static func leer(_ dev: AVCaptureDevice) -> MandosCamara.Lecturas {
        var l = MandosCamara.Lecturas()
        l.obturacion = dev.exposureDuration.seconds
        l.iso = Double(dev.iso)
        l.foco = Double(dev.lensPosition)
        l.desfase = Double(dev.exposureTargetOffset)
        l.kelvin = kelvin(dev) ?? 5000
        return l
    }

    /// La temperatura de color de ahora (nil: la cámara todavía no la sabe).
    static func kelvin(_ dev: AVCaptureDevice) -> Double? {
        let g = dev.deviceWhiteBalanceGains, mx = dev.maxWhiteBalanceGain
        guard [g.redGain, g.greenGain, g.blueGain].allSatisfy({ $0 >= 1 && $0 <= mx }) else { return nil }
        return Double(dev.temperatureAndTintValues(for: g).temperature)
    }

    /// Pone lo que está a mano y devuelve a automático lo que se soltó (lo que estaba en `antes`). `lectura`: cómo se veía justo
    /// antes, para que el valor que compensa arranque bien. En Moments la exposición la manda el motor del lento: solo la luz.
    static func poner(_ m: R.Mano, antes: R.Mano, en dev: AVCaptureDevice, tipo: MomentsReglas.Tipo, lectura l: MandosCamara.Lecturas) {
        if m[.ev] != nil || antes[.ev] != nil {
            let ev = max(dev.minExposureTargetBias, min(dev.maxExposureTargetBias, Float(m[.ev] ?? 0)))
            if ev != dev.exposureTargetBias { dev.setExposureTargetBias(ev, completionHandler: nil) }
        }
        if tipo != .moments { exposicion(m, antes: antes, dev, tipo, l) }
        if let k = m[.blancos] {
            if dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported, k != antes[.blancos] || dev.whiteBalanceMode != .locked {
                var g = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: Float(k), tint: 0))
                let mx = dev.maxWhiteBalanceGain
                g.redGain = max(1, min(mx, g.redGain))
                g.greenGain = max(1, min(mx, g.greenGain))
                g.blueGain = max(1, min(mx, g.blueGain))
                dev.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
            }
        } else if antes[.blancos] != nil, dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            dev.whiteBalanceMode = .continuousAutoWhiteBalance
        }
        if let f = m[.foco] {
            if dev.isLockingFocusWithCustomLensPositionSupported, f != antes[.foco] || dev.focusMode != .locked {
                dev.setFocusModeLocked(lensPosition: Float(max(0, min(1, f))), completionHandler: nil)
            }
        } else if antes[.foco] != nil, dev.isFocusModeSupported(.continuousAutoFocus) {
            dev.focusMode = .continuousAutoFocus
        }
    }

    private static func exposicion(_ m: R.Mano, antes: R.Mano, _ dev: AVCaptureDevice, _ tipo: MomentsReglas.Tipo, _ l: MandosCamara.Lecturas) {
        let obt = m[.obt], iso = m[.iso]
        guard obt != nil || iso != nil else {
            if antes[.obt] != nil || antes[.iso] != nil, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            return
        }
        guard dev.isExposureModeSupported(.custom), obt != antes[.obt] || iso != antes[.iso] || dev.exposureMode != .custom else { return }
        let r = rangos(dev, tipo, fps: R.fps(m))
        let t: Double, s: Double
        if let obt, let iso { t = obt; s = iso }
        else if let obt { t = obt; s = R.compensa(otro: l.iso, antes: l.obturacion, ahora: obt, minimo: r.isoMin, maximo: r.isoMax) }
        else { s = iso ?? l.iso; t = R.compensa(otro: l.obturacion, antes: l.iso, ahora: s, minimo: r.obtMin, maximo: r.obtSola) }
        fijar(dev, t: t, iso: s, r)
    }

    private typealias Rangos = (isoMin: Double, isoMax: Double, obtMin: Double, obtMax: Double, obtSola: Double)

    private static func rangos(_ dev: AVCaptureDevice, _ tipo: MomentsReglas.Tipo, fps: Double) -> Rangos {
        let f = dev.activeFormat
        var l = R.Limites()
        l.obtMax = f.maxExposureDuration.seconds
        return (Double(f.minISO), Double(f.maxISO), f.minExposureDuration.seconds,
                R.obtMasLenta(tipo, l, fps: fps), R.obtSolaMasLenta(tipo, l, fps: fps))
    }

    private static func fijar(_ dev: AVCaptureDevice, t: Double, iso: Double, _ r: Rangos) {
        let f = dev.activeFormat
        var d = CMTime(seconds: max(r.obtMin, min(r.obtMax, t)), preferredTimescale: 1_000_000_000)
        // Fuera de los extremos exactos iOS cierra la app: se comparan los tiempos del propio formato.
        if CMTimeCompare(d, f.minExposureDuration) < 0 { d = f.minExposureDuration }
        if CMTimeCompare(d, f.maxExposureDuration) > 0 { d = f.maxExposureDuration }
        dev.setExposureModeCustom(duration: d, iso: max(f.minISO, min(f.maxISO, Float(iso))), completionHandler: nil)
    }

    /// Con uno a mano y el otro solo, el que va solo sigue a la luz (toma el lente él mismo). En Moments no: es del motor.
    static func seguir(_ m: R.Mano, en dev: AVCaptureDevice, tipo: MomentsReglas.Tipo) {
        guard tipo != .moments, (m[.obt] == nil) != (m[.iso] == nil), dev.exposureMode == .custom, !dev.isAdjustingExposure else { return }
        let r = rangos(dev, tipo, fps: R.fps(m)), desfase = Double(dev.exposureTargetOffset)
        if let t = m[.obt] {
            guard let s = R.seguir(Double(dev.iso), desfase: desfase, minimo: r.isoMin, maximo: r.isoMax), (try? dev.lockForConfiguration()) != nil else { return }
            fijar(dev, t: t, iso: s, r)
        } else if let s = m[.iso] {
            guard let t = R.seguir(dev.exposureDuration.seconds, desfase: desfase, minimo: r.obtMin, maximo: r.obtSola), (try? dev.lockForConfiguration()) != nil else { return }
            fijar(dev, t: t, iso: s, r)
        }
        dev.unlockForConfiguration()
    }

    /// El enfoque y la luz van a un punto (coordenadas del lente); nil: vuelven al centro, siguiendo solos. Lo que está a mano
    /// no se toca. `sigue`: el punto se mueve con lo elegido (Moments), así que enfoca sin parar y no vuelve solo al centro.
    /// `exposicionFija`: la obturación es del antiparpadeo; la luz se mide ahí, pero su modo no cambia.
    static func enfocar(_ p: CGPoint?, _ m: R.Mano, en dev: AVCaptureDevice, sigue: Bool = false, exposicionFija: Bool = false) {
        guard (try? dev.lockForConfiguration()) != nil else { return }
        let q = p.map { CGPoint(x: max(0, min(1, $0.x)), y: max(0, min(1, $0.y))) } ?? CGPoint(x: 0.5, y: 0.5)
        if m[.foco] == nil {
            if dev.isFocusPointOfInterestSupported { dev.focusPointOfInterest = q }
            let modo: AVCaptureDevice.FocusMode = p == nil || sigue ? .continuousAutoFocus : .autoFocus
            if dev.isFocusModeSupported(modo) { dev.focusMode = modo }
        }
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = q
            if !exposicionFija, m[.obt] == nil, m[.iso] == nil, dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        }
        // Al cambiar la escena vuelve al centro solo, como la cámara del iPhone.
        dev.isSubjectAreaChangeMonitoringEnabled = p != nil && !sigue
        dev.unlockForConfiguration()
    }
}

// MARK: - El dedo sobre la imagen

/// Un dedo desliza los controles, dos dedos el zoom y un toque enfoca. Va encima de la imagen y debajo de los botones, en Foto y
/// Video. Si llega un segundo dedo, lo que el primero alcanzó a mover se deshace.
struct GestosPro: UIViewRepresentable {
    let pro: MandosCamara
    let tocar: (CGPoint) -> Void
    let zoomEmpieza: () -> Void
    /// Cuánto se abrieron los dedos (1 = igual).
    let zoom: (Double) -> Void
    let zoomTermina: () -> Void

    final class Coordinador: NSObject, UIGestureRecognizerDelegate {
        var v: GestosPro
        weak var pan: UIPanGestureRecognizer?
        init(_ v: GestosPro) { self.v = v }

        /// El segundo dedo puede llegar con el primero ya deslizando.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otro: UIGestureRecognizer) -> Bool { g.view === otro.view }

        @objc func desliza(_ g: UIPanGestureRecognizer) {
            guard let vista = g.view else { return }
            switch g.state {
            case .began, .changed:
                let t = g.translation(in: vista)
                v.pro.deslizar(dx: Double(t.x), dy: Double(t.y), ancho: Double(vista.bounds.width))
            case .ended, .cancelled, .failed: v.pro.soltarDedo()
            default: break
            }
        }

        @objc func pellizca(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                v.pro.deshacer()
                pan?.isEnabled = false   // suelta el dedo que ya deslizaba
                v.zoomEmpieza()
                v.zoom(Double(g.scale))
            case .changed: v.zoom(Double(g.scale))
            case .ended, .cancelled, .failed:
                pan?.isEnabled = true
                v.zoomTermina()
            default: break
            }
        }

        @objc func toca(_ g: UITapGestureRecognizer) {
            if g.state == .ended { v.tocar(g.location(in: g.view)) }
        }
    }

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    func makeUIView(context: Context) -> UIView {
        let u = UIView(), c = context.coordinator
        u.backgroundColor = .clear
        u.isMultipleTouchEnabled = true
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinador.desliza))
        pan.maximumNumberOfTouches = 1
        c.pan = pan
        u.addGestureRecognizer(pan)
        let dos = UIPinchGestureRecognizer(target: c, action: #selector(Coordinador.pellizca))
        pan.delegate = c
        dos.delegate = c
        u.addGestureRecognizer(dos)
        u.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinador.toca)))
        // Para VoiceOver, la imagen es una sola (la de abajo) y los controles están en la tira.
        u.isAccessibilityElement = false
        return u
    }

    func updateUIView(_ u: UIView, context: Context) { context.coordinator.v = self }
}

/// El cuadro ámbar donde se tocó para enfocar.
struct FocoPro: View {
    @ObservedObject var pro: MandosCamara
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @State private var visible = false
    @State private var grande = false

    var body: some View {
        GeometryReader { _ in
            if let t = pro.toque {
                RoundedRectangle(cornerRadius: 8).stroke(EstiloCamara.ambar, lineWidth: 1.5)
                    .frame(width: 72, height: 72)
                    .scaleEffect(grande ? 1.25 : 1)
                    .opacity(visible ? 1 : 0)
                    .position(t.punto)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: pro.toque) {
            guard pro.toque != nil else { return }
            grande = !sinMovimiento
            visible = true
            try? await Task.sleep(nanoseconds: 16_000_000)
            withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.2)) { grande = false }
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { visible = false }
        }
    }
}

// MARK: - La regla

/// Lo que sale al deslizar: el aviso, el nombre, el valor grande y la regla con su marca ámbar.
struct ReglaPro: View {
    typealias R = ControlesProReglas
    @ObservedObject var pro: MandosCamara
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        VStack(spacing: 6) {
            if let t = pro.aviso {
                Text(t).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.tinta)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.7)))
                    .transition(.opacity)
            }
            if pro.reglaVisible {
                let c = pro.enRegla
                VStack(spacing: 2) {
                    Text(c.nombre).font(EstiloCamara.texto(13)).shadow(color: .black.opacity(0.8), radius: 3)
                    Text(pro.texto(c)).font(EstiloCamara.mono(32)).lineLimit(1).minimumScaleFactor(0.6)
                        .shadow(color: .black.opacity(0.65), radius: 4)
                    RayasPro(control: c, pasos: pro.pasos(c), tipo: pro.tipo, posicion: pro.posicion ?? Double(pro.indice(c)))
                        .animation(sinMovimiento || pro.posicion != nil ? nil : .easeOut(duration: 0.18), value: pro.indice(c))
                        .frame(height: 50)
                }
                .foregroundStyle(EstiloCamara.tinta)
                .transition(.opacity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(sinMovimiento ? nil : .easeOut(duration: 0.2), value: pro.reglaVisible)
        .animation(sinMovimiento ? nil : .easeOut(duration: 0.2), value: pro.aviso)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Las rayas de la regla, con el valor de ahora bajo la marca del centro.
private struct RayasPro: View, Animatable {
    typealias R = ControlesProReglas
    let control: R.Control
    let pasos: [Double]
    let tipo: R.Tipo
    var posicion: Double
    var animatableData: Double {
        get { posicion }
        set { posicion = newValue }
    }

    var body: some View {
        Canvas { ctx, s in
            let medio = Double(s.width) / 2, px = R.puntosPorPaso(cuantos: pasos.count, ancho: Double(s.width))
            ctx.addFilter(.shadow(color: .black.opacity(0.7), radius: 2))
            var libre = -Double.infinity   // hasta dónde llega el último número: dos nunca se enciman
            for i in pasos.indices {
                let x = medio + (Double(i) - posicion) * px
                guard x > -30, x < Double(s.width) + 30 else { continue }
                let larga = R.mayor(control, i, pasos)
                var c = ctx
                c.opacity = max(0, min(1, 1.2 - abs(x - medio) / medio))
                c.fill(Path(CGRect(x: x - 1, y: larga ? 10 : 14, width: 2, height: larga ? 16 : 9)), with: .color(.white))
                if larga {
                    let t = c.resolve(Text(R.texto(control, pasos[i], tipo)).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(.white))
                    let w = Double(t.measure(in: s).width)
                    if x - w / 2 > libre {
                        c.draw(t, at: CGPoint(x: x, y: 40))
                        libre = x + w / 2 + 6
                    }
                }
            }
            ctx.fill(Path(CGRect(x: medio - 1.5, y: 2, width: 3, height: 28)), with: .color(EstiloCamara.ambar))
        }
    }
}

// MARK: - La tira y los botones

/// Cada control con su valor de ahora: en ámbar, lo que está a mano. Tocar uno lo elige; tocarlo otra vez lo devuelve a
/// automático. Con VoiceOver cada uno se sube y se baja.
struct TiraPro: View {
    typealias R = ControlesProReglas
    @ObservedObject var pro: MandosCamara
    /// En Moments, AUTO va al principio de la tira (en Foto y Video está junto al obturador).
    var conAuto = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    static let alto = CGFloat(R.altoTira)

    var body: some View {
        GeometryReader { g in
            ScrollViewReader { sr in
                ScrollView(.horizontal, showsIndicators: false) {
                    // Los valores automáticos cambian solos con la luz: se leen 4 veces por segundo.
                    TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                        HStack(spacing: 2) {
                            if conAuto { AutoPro(pro: pro) }
                            ForEach(pro.controles) { c in ficha(c).id(c) }
                        }
                        .padding(.horizontal, 10)
                        .frame(minWidth: g.size.width)
                    }
                }
                .onChange(of: pro.elegido) { _, c in
                    withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.25)) { sr.scrollTo(c, anchor: .center) }
                }
            }
        }
        .frame(height: Self.alto)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.035),
                                     .init(color: .black, location: 0.965), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func ficha(_ c: R.Control) -> some View {
        let mano = pro.esMano(c), elegida = c == pro.elegido
        return Button { pro.elegir(c) } label: {
            VStack(spacing: 1) {
                Text(c.nombre).font(EstiloCamara.texto(11)).foregroundStyle(elegida ? EstiloCamara.tinta : EstiloCamara.tinta.opacity(0.85))
                Text(pro.texto(c)).font(EstiloCamara.mono(14)).foregroundStyle(mano ? EstiloCamara.ambar : EstiloCamara.tinta)
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
            .frame(minWidth: 76, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 12).fill(elegida ? EstiloCamara.boton.opacity(0.9) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.nombre)
        .accessibilityValue(pro.texto(c) + (mano ? ", a mano" : ", automático"))
        .accessibilityHint("Desliza hacia arriba o hacia abajo para cambiarlo")
        .accessibilityAddTraits(elegida ? .isSelected : [])
        .accessibilityAdjustableAction { d in
            switch d {
            case .increment: pro.paso(c, 1)
            case .decrement: pro.paso(c, -1)
            default: break
            }
        }
        .accessibilityAction(named: mano ? "Volver a automático" : "Poner a mano") { pro.alternar(c) }
    }
}

/// AUTO: encendido cuando todo está en automático; si algo está a mano, dice cuántos y los devuelve de un toque.
struct AutoPro: View {
    @ObservedObject var pro: MandosCamara

    var body: some View {
        let n = pro.cuantosAMano
        Button { pro.todoAuto() } label: {
            VStack(spacing: 1) {
                Text("AUTO").font(EstiloCamara.mono(13))
                Text(n == 0 ? "todo" : "\(n) a mano").font(EstiloCamara.texto(11)).opacity(0.85)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(n == 0 ? EstiloCamara.negro : EstiloCamara.tinta)
            .frame(width: 64, height: 52)
            .background(RoundedRectangle(cornerRadius: 14).fill(n == 0 ? EstiloCamara.ambar : EstiloCamara.boton))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(n == 0 ? "Todo en automático" : "Volver todo a automático")
        .accessibilityValue(n == 0 ? "" : "\(n) a mano")
    }
}

/// El control elegido, al otro lado del obturador: automático o a mano.
struct EstePro: View {
    @ObservedObject var pro: MandosCamara

    var body: some View {
        let c = pro.elegido, mano = pro.esMano(c)
        Button { pro.alternar(c) } label: {
            VStack(spacing: 1) {
                Text(c.corto).font(EstiloCamara.texto(12, .semibold))
                Text(mano ? "a mano" : "auto").font(EstiloCamara.texto(11)).foregroundStyle(mano ? EstiloCamara.ambar : EstiloCamara.tinta.opacity(0.85))
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(EstiloCamara.tinta)
            .frame(width: 64, height: 52)
            .background(RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(mano ? EstiloCamara.ambar : Color.white.opacity(0.22), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(c.nombre + (mano ? ": a mano. Tocar para automático" : ": automático. Tocar para moverlo a mano"))
    }
}

/// Lo que va donde sale la regla (las marcas del zoom) se quita mientras se desliza.
struct SinRegla<Contenido: View>: View {
    @ObservedObject var pro: MandosCamara
    @ViewBuilder let contenido: Contenido

    var body: some View {
        contenido
            .opacity(pro.reglaVisible ? 0 : 1)
            .allowsHitTesting(!pro.reglaVisible)
    }
}

// MARK: - La señal de la primera vez

/// La primera vez que se abre Foto o Video: una mano que se desliza sobre la imagen, unos segundos. Con «Reducir movimiento» se
/// queda quieta. No recibe toques; al deslizar, se va y no vuelve.
struct SenalPro: View {
    @ObservedObject var pro: MandosCamara
    @AppStorage("camara.pro.senal") private var vista = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @State private var visible = false
    @State private var ladeada = false

    var body: some View {
        ZStack {
            if visible {
                VStack(spacing: 12) {
                    Image(systemName: "hand.draw").font(.system(size: 34, weight: .medium)).offset(x: sinMovimiento ? 0 : ladeada ? 44 : -44)
                    Text("Desliza la imagen: a los lados cambia el control, hacia arriba da luz")
                        .font(EstiloCamara.texto(14, .semibold)).multilineTextAlignment(.center)
                }
                .foregroundStyle(EstiloCamara.tinta)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .frame(maxWidth: 270)
                .background(RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.62)))
                .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !vista else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled, !vista else { return }
            withAnimation(.easeOut(duration: 0.25)) { visible = true }
            if !sinMovimiento { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { ladeada = true } }
            try? await Task.sleep(nanoseconds: 3_600_000_000)
            guard !Task.isCancelled else { return }
            irse()
        }
        .onChange(of: pro.posicion != nil) { _, desliza in if desliza { irse() } }
    }

    private func irse() {
        vista = true
        withAnimation(.easeOut(duration: 0.25)) { visible = false }
    }
}
