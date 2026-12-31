import ARKit
import AVFoundation
import SceneKit
import SwiftUI

private typealias R = EscaneoCaraReglas

/// ¿Este aparato puede medir una cara? Hace falta la cámara de Face ID (TrueDepth): ARKit también sigue caras sin ella, pero
/// entonces no hay profundidad.
enum EscaneoCaraAparato {
#if targetEnvironment(simulator)
    static let sirve = false
#else
    static let sirve = ARFaceTrackingConfiguration.isSupported && AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) != nil
#endif
}

#if !targetEnvironment(simulator)
/// Donde se junta la toma, fuera del hilo principal y solo en su cola: el volumen y las fotos de color viven en la memoria y se
/// sueltan al terminar. De aquí sale la toma ya hecha malla; ni una foto llega a un archivo.
private final class EscaneoCaraTaller {
    private var volumen: CaraVolumen?, fotos: [CaraFoto] = [], calidades: [Float] = []

    func vacia() { volumen = nil; fotos = []; calidades = [] }

    /// Lo que hace falta de un cuadro de ARKit, ya sin el cuadro (retenerlo frena la cámara).
    struct Cuadro {
        let profundidad: AVDepthData, color: CVPixelBuffer?, lente: CaraLente, pose: CaraPose, puntos: [SIMD3<Float>], triangulos: [Int], calidad: Float
    }

    /// Suma un cuadro. false = no servía (la profundidad no cae en la cara) y no se sumó.
    func suma(_ c: Cuadro) -> Bool {
        guard c.pose.sana, var p = Self.lee(c.profundidad, lente: c.lente) else { return false }
        p.limpiaBordes()
        guard let desvio = p.completa(malla: c.puntos, triangulos: c.triangulos, caraACamara: c.pose), desvio <= CaraProfundidad.desvioMaximo else { return false }
        var pose = c.pose
        if let v = volumen { pose = v.alinea(p, caraACamara: pose) } else {
            guard let caja = CaraCaja(cara: c.puntos) else { return false }
            volumen = CaraVolumen(caja)
        }
        volumen?.suma(p, caraACamara: pose, calidad: c.calidad)
        calidades.append(c.calidad)
        if let k = c.color, let f = Self.foto(k, lente: c.lente, pose: pose, profundidad: p) { fotos.append(f) }
        return true
    }

    func arma(_ b: R.Base) -> (compuerta: R.Compuerta, hecha: R.Hecha?) {
        guard let v = volumen, !fotos.isEmpty else { return (compuerta: .no(.rota, nil), hecha: nil) }
        let p = CaraMallaReglas.principal(v.malla()), lisa = CaraMallaReglas.alisa(p.malla)
        var t = CaraToma(forma: lisa, confianza: CaraMallaReglas.confianza(lisa, lisa.puntos.map { v.confianza($0) }))
        t.calidad = max(0.05, min(1, calidades.reduce(0, +) / Float(max(1, calidades.count))))
        guard t.sana else { return (compuerta: .no(.rota, nil), hecha: nil) }
        t.finos = CaraMallaReglas.pinta(CaraToma.fina(lisa), fotos: fotos)
        return R.arma(t, suelto: p.suelto, base: b)
    }

    private static func lee(_ d: AVDepthData, lente: CaraLente) -> CaraProfundidad? {
        let f = d.depthDataType == kCVPixelFormatType_DepthFloat32 ? d : d.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        let b = f.depthDataMap
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(b) else { return nil }
        let a = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), fila = CVPixelBufferGetBytesPerRow(b)
        guard a > 16, h > 16, fila >= a * 4 else { return nil }
        var v = [Float](repeating: 0, count: a * h)
        v.withUnsafeMutableBytes { o in
            guard let donde = o.baseAddress else { return }
            for y in 0..<h { memcpy(donde + y * a * 4, base + y * fila, a * 4) }
        }
        return CaraProfundidad(lente: lente.en(ancho: a, alto: h), d: v)
    }

    /// Los dos planos de la foto (ARFrame.capturedImage: brillo, y color a la mitad del tamaño).
    private static func foto(_ b: CVPixelBuffer, lente: CaraLente, pose: CaraPose, profundidad: CaraProfundidad) -> CaraFoto? {
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, CVPixelBufferGetPlaneCount(b) == 2 else { return nil }
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        func plano(_ i: Int, bytes: Int) -> (v: [UInt8], ancho: Int, alto: Int)? {
            guard let base = CVPixelBufferGetBaseAddressOfPlane(b, i) else { return nil }
            let a = CVPixelBufferGetWidthOfPlane(b, i), h = CVPixelBufferGetHeightOfPlane(b, i), fila = CVPixelBufferGetBytesPerRowOfPlane(b, i)
            guard a > 0, h > 0, fila >= a * bytes else { return nil }
            var v = [UInt8](repeating: 0, count: a * h * bytes)
            v.withUnsafeMutableBytes { o in
                guard let donde = o.baseAddress else { return }
                for y in 0..<h { memcpy(donde + y * a * bytes, base + y * fila, a * bytes) }
            }
            return (v: v, ancho: a, alto: h)
        }
        guard let y = plano(0, bytes: 1), let c = plano(1, bytes: 2) else { return nil }
        return CaraFoto(lente: lente.en(ancho: y.ancho, alto: y.alto), caraACamara: pose, profundidad: profundidad, brillo: y.v, tinte: c.v)
    }
}

/// La toma de la cara (Juan, 31-dic-2026): la cámara de Face ID con ARKit, que dice en cada cuadro dónde está la cabeza. Todo pasa
/// en este teléfono: ni red, ni Fotos, ni registros, ni archivos (la cara hecha se la entrega a la pantalla del escaneo, la única
/// que guarda). Cada fase tiene su límite de tiempo. Es privada a este archivo a propósito. Las cuentas: EscaneoCaraReglas,
/// EscaneoCaraMallaReglas y EscaneoCaraSumaReglas (prueba: Pruebas/EscaneoCara).
@MainActor private final class EscaneoCaraMotor: NSObject, ObservableObject, ARSessionDelegate {
    enum Fase: Equatable { case abriendo, encuadre, frente, giro, armando, falta(R.Compuerta), pausa(String) }

    @Published private(set) var fase = Fase.abriendo
    @Published private(set) var frase = CaraFrase.abriendo
    @Published private(set) var anillo = CaraAnillo()
    /// Hacia dónde apunta la nariz y hacia dónde falta, en grados como un reloj.
    @Published private(set) var apunta: Double?
    @Published private(set) var flecha: Double?
    @Published private(set) var puedeTerminar = false
    let vista = ARSCNView()
    var alTerminar: ((R.Hecha) -> Void)?

    private let taller = EscaneoCaraTaller(), cola = DispatchQueue(label: "alma.escaneo.cara", qos: .userInitiated), sena = UUID()
    private var base = R.Base(moldes: [], tomas: [])
    private var abierta = false, ocupada = false, hayVolumen = false
    private var reloj: Timer?
    private var entro = Date(), dichaEn = Date.distantPast, lleneEn = Date(), bienDesde: Date?
    private var cuadros = 0, neutro = (x: 0.0, y: 0.0), conFoto: Set<Int> = [], desde = [SIMD3<Float>?](repeating: nil, count: CaraAnillo.tramos)
    private var antes: (pose: CaraPose, t: TimeInterval)?, prisa = 0.0, luz = 0.5, luzEn = 0.0
    /// Lo que salió, mientras la persona decide si completa el tramo que faltó o sigue así.
    private var hecha: R.Hecha?
    /// Cambia al empezar de cero: lo que llegue tarde de una toma anterior no cuenta.
    private var intento = 0

    deinit { let mia = sena; DispatchQueue.main.async { TurnoCamara.shared.soltar(mia) } }

    // MARK: Abrir y cerrar

    func abrir(_ b: R.Base) {
        guard !abierta else { return }
        abierta = true; base = b
        vista.session.delegate = self
        vista.automaticallyUpdatesLighting = false
        vista.isUserInteractionEnabled = false
        vista.backgroundColor = .clear
        reloj = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in Task { @MainActor in self?.tic() } }
        // Primero la sueltan las demás funciones de Alma (TurnoCamara); si mientras tanto se cerró, no se prende.
        TurnoCamara.shared.tomar(sena) { [weak self] in Task { @MainActor in self?.corre() } }
    }

    func cerrar() {
        guard abierta else { return }
        abierta = false; intento += 1; hecha = nil; alTerminar = nil
        reloj?.invalidate(); reloj = nil
        vista.session.pause()
        vista.session.delegate = nil
        let t = taller
        cola.async { t.vacia() }
        TurnoCamara.shared.soltar(sena)
    }

    private func corre() {
        guard abierta else { return }
        let c = ARFaceTrackingConfiguration()
        c.maximumNumberOfTrackedFaces = 1
        c.isLightEstimationEnabled = false
        antes = nil; prisa = 0; bienDesde = nil
        pasa(.abriendo); frase = .abriendo; dichaEn = .distantPast
        vista.session.run(c, options: [.resetTracking, .removeExistingAnchors])
    }

    /// De cero: se suelta lo juntado.
    private func limpia() {
        intento += 1; ocupada = false; hayVolumen = false; cuadros = 0; conFoto = []; hecha = nil
        desde = [SIMD3<Float>?](repeating: nil, count: CaraAnillo.tramos)
        anillo = CaraAnillo()
        let t = taller
        cola.async { t.vacia() }
    }
    func reintenta() { limpia(); corre() }

    /// Solo los tramos que ven lo que faltó; lo demás se queda. Si no se sabe cuáles, todo de nuevo.
    func repite() {
        guard case .falta(let c) = fase else { return }
        var z: CaraZona?
        switch c {
        case .falta(let x): z = x
        case .no(_, let x): z = x
        case .pasa: break
        }
        let ts = R.repite(z, desde: desde)
        guard ts.count < CaraAnillo.tramos else { return reintenta() }
        hecha = nil
        anillo.vacia(ts); conFoto.subtract(ts)
        corre()
    }
    func sigueAsi() { if let h = hecha { hecha = nil; alTerminar?(h) } }

    /// Alma se fue atrás, entró una llamada u otra app tomó la cámara: la toma no sigue a ciegas.
    func interrumpe(_ t: String = R.seInterrumpio) {
        guard abierta else { return }
        switch fase {
        case .abriendo, .encuadre, .frente, .giro: vista.session.pause(); limpia(); pasa(.pausa(t))
        case .armando, .falta, .pausa: break
        }
    }

    // MARK: Las fases

    private func pasa(_ f: Fase) {
        fase = f; entro = Date(); lleneEn = Date()
        if f != .giro { apunta = nil; flecha = nil; puedeTerminar = false }
    }
    private func di(_ f: CaraFrase) {
        guard f != frase, Date().timeIntervalSince(dichaEn) >= R.fraseMinima else { return }
        frase = f; dichaEn = Date()
        UIAccessibility.post(notification: .announcement, argument: f.texto)
    }

    /// Los límites de tiempo de cada fase.
    private func tic() {
        guard abierta else { return }
        let t = Date().timeIntervalSince(entro)
        switch fase {
        case .abriendo: if t >= R.topeAbrir { interrumpe(R.sinCamara) }
        case .encuadre: if t >= R.topeEncuadre { interrumpe(R.noTeVi) }
        case .frente: if t >= R.topeFrente { interrumpe(R.noTeVi) }
        case .giro:
            let puede = R.puedeTerminar(llenos: anillo.llenos, pasaron: t)
            if puede != puedeTerminar { puedeTerminar = puede }
            if t >= R.topeGiro { puede ? arma() : interrumpe(R.noTeVi) }
        case .armando, .falta, .pausa: break
        }
    }

    func arma() {
        guard fase == .giro else { return }
        vista.session.pause()
        pasa(.armando)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: "Armando tu 3D")
        let t = taller, b = base, este = intento
        cola.async { [weak self] in
            let r = autoreleasepool { t.arma(b) }
            Task { @MainActor in self?.llega(r.compuerta, r.hecha, este) }
        }
    }
    private func llega(_ c: R.Compuerta, _ h: R.Hecha?, _ de: Int) {
        guard abierta, de == intento, fase == .armando else { return }
        if c == .pasa, let h { alTerminar?(h); return }
        hecha = h
        pasa(.falta(c))
        UIAccessibility.post(notification: .announcement, argument: R.texto(c))
    }

    // MARK: Cada cuadro (hilo principal: aquí solo se mira; juntar va en la cola)

    /// ARKit avisa en el hilo principal (la sesión no tiene otra cola).
    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) { MainActor.assumeIsolated { llega(frame) } }
    private func llega(_ frame: ARFrame) {
        guard abierta else { return }
        switch fase {
        case .abriendo: pasa(.encuadre)
        case .encuadre, .frente, .giro: break
        case .armando, .falta, .pausa: return
        }
        let cara = frame.anchors.lazy.compactMap { $0 as? ARFaceAnchor }.first { $0.isTracked }
        let pose = cara.map { Self.pose(simd_mul(simd_inverse(frame.camera.transform), $0.transform)) }
        let v = mira(frame, cara, pose)
        switch fase {
        case .encuadre:
            guard let e = R.estorbo(v, girando: false) ?? (R.alFrente(v) ? nil : .alFrente) else {
                if frase != .alFrente { di(.alFrente) }
                if bienDesde == nil { bienDesde = Date() }
                if let b = bienDesde, Date().timeIntervalSince(b) >= R.firme { pasa(hayVolumen ? .giro : .frente) }
                return
            }
            bienDesde = nil
            di(e)
        case .frente:
            if let e = R.estorbo(v, girando: false) { return di(e) }
            di(.alFrente)
            guard R.alFrente(v), v.prisa < R.prisaMaxima, let cara, let pose else { return }
            junta(frame, cara, pose, v, foto: cuadros == R.cuadrosFrente - 1) { [weak self] in
                guard let self, self.fase == .frente else { return }
                self.hayVolumen = true; self.cuadros += 1
                if self.cuadros >= R.cuadrosFrente { self.neutro = (x: v.ladoX, y: v.ladoY); self.pasa(.giro) }
            }
        case .giro: gira(frame, cara, pose, v)
        default: break
        }
    }

    private func gira(_ frame: ARFrame, _ cara: ARFaceAnchor?, _ pose: CaraPose?, _ v: CaraVista) {
        let a = R.apunta(v, frente: neutro), lejos = a.llega > 0.35 && v.sigue
        let hacia = lejos ? a.grados : nil
        if hacia != apunta { apunta = hacia }
        let falta = anillo.siguiente(desde: hacia).map { CaraAnillo.angulo($0) }
        if falta != flecha { flecha = falta }
        di(R.frase(v, llega: a.llega, tramoLleno: anillo.lleno(a.tramo), quietoHace: Date().timeIntervalSince(lleneEn), llenos: anillo.llenos))
        guard R.estorbo(v, girando: true) == nil, v.prisa <= R.prisaMaxima, let cara, let pose else { return }
        // Todo cuadro bueno mejora la malla; el tramo se llena solo cuando se llega a su ángulo.
        let tramo = a.llega >= 1 ? a.tramo : nil, foto = tramo.map { !conFoto.contains($0) } ?? false
        junta(frame, cara, pose, v, foto: foto) { [weak self] in
            guard let self, self.fase == .giro, let tramo else { return }
            self.conFoto.insert(tramo)
            self.desde[tramo] = CaraCuenta.unidad(pose.alReves.t)
            guard self.anillo.anota(tramo) else { return }
            self.lleneEn = Date()
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            if self.anillo.completo { self.arma() }
        }
    }

    /// Manda un cuadro a juntarse, uno a la vez. `listo` corre solo si sirvió.
    private func junta(_ f: ARFrame, _ cara: ARFaceAnchor, _ pose: CaraPose, _ v: CaraVista, foto: Bool, listo: @escaping @MainActor () -> Void) {
        // La profundidad llega a otro ritmo que el color: casi la mitad de los cuadros no la traen.
        guard !ocupada, let d = f.capturedDepthData else { return }
        ocupada = true
        let k = f.camera.intrinsics, t = f.camera.imageResolution
        let lente = CaraLente(fx: k.columns.0.x, fy: k.columns.1.y, cx: k.columns.2.x, cy: k.columns.2.y, ancho: Int(t.width), alto: Int(t.height))
        let c = EscaneoCaraTaller.Cuadro(profundidad: d, color: foto ? f.capturedImage : nil, lente: lente, pose: pose, puntos: cara.geometry.vertices,
                                         triangulos: cara.geometry.triangleIndices.map { Int($0) }, calidad: Float(R.calidad(v)))
        let taller = taller, este = intento
        cola.async { [weak self] in
            let bien = autoreleasepool { taller.suma(c) }
            Task { @MainActor in
                guard let self, self.abierta, self.intento == este else { return }
                self.ocupada = false
                if bien { listo() }
            }
        }
    }

    /// Lo que se ve de la cara, en números simples (CaraVista).
    private func mira(_ f: ARFrame, _ cara: ARFaceAnchor?, _ pose: CaraPose?) -> CaraVista {
        var v = CaraVista()
        if f.timestamp - luzEn >= 0.2 { luzEn = f.timestamp; luz = Self.luz(f.capturedImage) }
        v.luz = luz
        guard let cara, let pose, pose.sana else { antes = nil; prisa = 0; return v }
        v.sigue = true
        v.lejos = Double(CaraCuenta.largo(pose.t))
        if let a = antes, f.timestamp > a.t {
            let g = pose.despues(de: a.pose.alReves), traza = Double(g.x.x + g.y.y + g.z.z)
            let coseno: Double = min(1, max(-1, (traza - 1) / 2)), grados: Double = acos(coseno) * 180 / Double.pi
            let va: Double = grados / (f.timestamp - a.t)
            prisa += (va - prisa) * 0.3
        }
        antes = (pose: pose, t: f.timestamp)
        v.prisa = prisa
        // Los ejes de la pantalla, en los de ARKit. La vista puede ir en espejo: se mira hacia dónde se dibuja de verdad.
        let mundo = Self.pose(cara.transform), centro = mundo.t, ojo = Self.pose(f.camera.transform).t
        let m = f.camera.viewMatrix(for: vista.window?.windowScene?.interfaceOrientation ?? .portrait)
        var derecha = SIMD3<Float>(m.columns.0.x, m.columns.1.x, m.columns.2.x)
        let arriba = SIMD3<Float>(m.columns.0.y, m.columns.1.y, m.columns.2.y)
        func donde(_ p: SIMD3<Float>) -> SCNVector3 { vista.projectPoint(SCNVector3(p.x, p.y, p.z)) }
        let c = donde(centro), espejo: Float = donde(centro + derecha * 0.05).x < c.x ? -1 : 1, baja: Float = donde(centro + arriba * 0.05).y < c.y ? 1 : -1
        derecha *= espejo
        let lado = Float(max(1, vista.bounds.width / CGFloat(EscaneoCaraPrevia.sobra))) / 2
        v.x = Double((c.x - Float(vista.bounds.midX)) / lado)
        v.y = Double((Float(vista.bounds.midY) - c.y) * baja / lado)
        let q = R.mirada(nariz: mundo.z, aCamara: ojo - centro, derecha: derecha, arriba: arriba)
        v.ladoX = q.x; v.ladoY = q.y
        return v
    }

    private static func pose(_ m: simd_float4x4) -> CaraPose {
        func c(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3<Float>(v.x, v.y, v.z) }
        return CaraPose(x: c(m.columns.0), y: c(m.columns.1), z: c(m.columns.2), t: c(m.columns.3))
    }

    /// Qué tan claro está el centro del cuadro (0 a 1): un punto de cada 16, del plano de brillo.
    private static func luz(_ b: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard CVPixelBufferGetPlaneCount(b) > 0, let base = CVPixelBufferGetBaseAddressOfPlane(b, 0) else { return 1 }
        let a = CVPixelBufferGetWidthOfPlane(b, 0), h = CVPixelBufferGetHeightOfPlane(b, 0), fila = CVPixelBufferGetBytesPerRowOfPlane(b, 0), p = base.assumingMemoryBound(to: UInt8.self)
        var suma = 0, n = 0
        for y in stride(from: h / 4, to: h * 3 / 4, by: 16) { for x in stride(from: a / 4, to: a * 3 / 4, by: 16) { suma += Int(p[y * fila + x]); n += 1 } }
        return n > 0 ? Double(suma) / Double(n) / 255 : 1
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) { MainActor.assumeIsolated { interrumpe(R.sinCamara) } }
    nonisolated func sessionWasInterrupted(_ session: ARSession) { MainActor.assumeIsolated { interrumpe() } }
}

/// La cámara de enfrente, como la dibuja ARKit (en espejo, como un espejo de verdad).
private struct EscaneoCaraPrevia: UIViewRepresentable {
    /// Cuánto más grande que el círculo se dibuja la cámara: así la cara lo llena.
    static let sobra = 1.3
    let vista: ARSCNView
    func makeUIView(context: Context) -> ARSCNView { vista }
    func updateUIView(_ v: ARSCNView, context: Context) {}
}

/// Escanear mi cara, como registrar Face ID: la cara en el círculo, el anillo que se llena, una frase corta y la flecha hacia lo
/// que falta. La pantalla del escaneo (EscaneoVista) la pone debajo de su tapa de privacidad y de su X.
struct EscaneoRostroVista: View {
    let base: EscaneoCaraReglas.Base
    let alTerminar: (EscaneoCaraReglas.Hecha) -> Void
    let alCancelar: () -> Void
    @StateObject private var m = EscaneoCaraMotor()
    @Environment(\.scenePhase) private var ventana
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width * 0.70, g.size.height * 0.44, 420)
            VStack(spacing: 0) {
                Spacer(minLength: 64)
                switch m.fase {
                case .armando:
                    RocaAlma(diametro: RocaTokens.Tam.salud)
                    titulo("Armando tu 3D").padding(.top, 22)
                    Text("Unos segundos.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave)
                case .falta(let c):
                    titulo("Casi")
                    Text(R.texto(c)).font(Tipo.sans(17)).multilineTextAlignment(.center).padding(.top, 8)
                case .pausa(let t):
                    titulo("Casi")
                    Text(t).font(Tipo.sans(17)).multilineTextAlignment(.center).padding(.top, 8)
                default:
                    titulo(m.frase.texto).frame(height: 96).accessibilityAddTraits(.updatesFrequently)
                    circulo(d).padding(.vertical, 34)
                }
                Spacer(minLength: 16)
                botones
            }
            .padding(.horizontal, 24).padding(.bottom, 26)
            .frame(width: g.size.width, height: g.size.height)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { m.alTerminar = alTerminar; m.abrir(base) }
        .onChange(of: ventana) { _, f in if f != .active { m.interrumpe() } }
        .onDisappear { m.cerrar() }
    }

    private func titulo(_ t: String) -> some View {
        Text(t).font(Tipo.serif(38)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
    }

    private func circulo(_ d: CGFloat) -> some View {
        ZStack {
            EscaneoCaraPrevia(vista: m.vista).frame(width: d * EscaneoCaraPrevia.sobra, height: d * EscaneoCaraPrevia.sobra).frame(width: d, height: d).clipShape(Circle())
                .opacity(m.fase == .abriendo ? 0 : 1).accessibilityHidden(true)
            ForEach(0..<CaraAnillo.rayitas, id: \.self) { r in
                rayita(r, d)
            }
            if let f = m.flecha {
                Image(systemName: "arrow.up").font(.system(size: 26, weight: .bold)).foregroundStyle(Color.white).shadow(color: Color.black.opacity(0.55), radius: 5)
                    .offset(y: -(d / 2 - 30)).rotationEffect(.degrees(f))
            }
        }
        .frame(width: d + 44, height: d + 44)
        .animation(quieto ? nil : .easeOut(duration: 0.25), value: m.anillo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avance: \(m.anillo.llenos) de \(CaraAnillo.tramos)")
    }

    private func rayita(_ r: Int, _ d: CGFloat) -> some View {
        let t = CaraAnillo.tramoDe(rayita: r), lleno = m.anillo.lleno(t), aqui = m.apunta.map { CaraAnillo.tramo($0) == t } ?? false
        let color: Color = lleno ? Tinta.peach : Tinta.tinta.opacity(aqui ? 0.75 : 0.22)
        let alto: CGFloat = lleno || aqui ? 20 : 12, sube: CGFloat = d / 2 + 20
        let giro: Double = (Double(r) + 0.5) * 360 / Double(CaraAnillo.rayitas)
        return Capsule().fill(color).frame(width: 3, height: alto).offset(y: -sube).rotationEffect(.degrees(giro))
    }

    @ViewBuilder private var botones: some View {
        switch m.fase {
        case .falta(.falta):
            VStack(spacing: 12) { Pildora("Repetir ese tramo") { m.repite() }; BotonClaro("Seguir así") { m.sigueAsi() } }.frame(maxWidth: 420)
        case .falta(.no(_, .some)):
            VStack(spacing: 12) { Pildora("Repetir ese tramo") { m.repite() }; BotonClaro("Cancelar", alCancelar) }.frame(maxWidth: 420)
        case .falta, .pausa:
            VStack(spacing: 12) { Pildora("Repetir") { m.reintenta() }; BotonClaro("Cancelar", alCancelar) }.frame(maxWidth: 420)
        case .giro where m.puedeTerminar:
            VStack(spacing: 12) { Pildora("Terminar así") { m.arma() }; BotonClaro("Cancelar", alCancelar) }.frame(maxWidth: 420)
        default:
            BotonClaro("Cancelar", alCancelar).frame(maxWidth: 420)
        }
    }
}
#else
/// El simulador no tiene cámara de Face ID: la toma no se ofrece y aquí no hay nada que abrir.
struct EscaneoRostroVista: View {
    let base: EscaneoCaraReglas.Base
    let alTerminar: (EscaneoCaraReglas.Hecha) -> Void
    let alCancelar: () -> Void
    var body: some View { Text(R.sinTrueDepth).font(Tipo.sans(17)).padding(32) }
}
#endif
