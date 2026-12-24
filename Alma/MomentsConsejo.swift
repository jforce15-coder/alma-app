import CoreVideo
import ImageIO
import SwiftUI
import Vision

/// Moments v3, T6: **Moments te dice qué grabar**, como el Modo creador (Juan, 16-dic-2026: «Alma se va a la Island bar y
/// desde ahí da sus recomendaciones»). Lo que decide qué decir es puro (MomentsConsejoReglas.swift); aquí está lo que mira y
/// lo que pinta:
///   · `MomentsConsejo` recibe de la Cámara (CamaraEnVivo.swift, su salida de cuadros) 2 cuadros por segundo, solo en Moments,
///     con Alma en la isla a la vista y nunca mientras se graba. De cada cuadro saca una rejilla chica de luz (números en
///     memoria) y, cuando toca un consejo, le pregunta a Vision EN EL TELÉFONO qué hay (VNClassifyImageRequest) y cuántas
///     personas (VNDetectHumanRectanglesRequest). El cuadro se mira y se suelta: no se guarda, no se convierte en imagen y nada
///     sale del teléfono (hay un check).
///   · Los mismos cuadros (2 por segundo) van también a `marcas` (MomentsMarcas.swift, rebanada 2: Alma marca en la imagen
///     lo que reconoce). Para nombrar lo que resalta usa lo último que Vision reconoció aquí (`ultimas`).
///   · `MomentsConsejoIsla` es Alma en la isla sobre la Cámara: la misma isla de siempre (AlmaEnIslaVista, forma acompaña; Hub
///     Decisiones 059 y 061: una sola isla, una sola roca) con el consejo en su línea. Sin isla (un iPhone con muesca o
///     acostado, el iPad con la Cámara abierta), Alma no aconseja; sus marcas sí salen, para elegir qué se graba.
final class MomentsConsejo: ObservableObject {
    typealias R = MomentsConsejoReglas

    /// Lo que Alma dice ahora en la isla (nil: calla).
    @Published private(set) var frase: String?
    /// Lo que Alma marca en la imagen (rebanada 2): lo pinta MomentsMarcasVista encima de la vista previa.
    let marcas = MomentsMarcas()

    // Con el candado: lo tocan el hilo principal y la cola de los cuadros.
    private let candado = NSLock()
    private var activo = false
    private var seGraba = false
    private var angulo = 90.0
    private var ultimoCuadro: Double?
    private var vez = 0
    private var borrar = false

    // Solo en la cola de los cuadros (mirar).
    private var estado = R.Estado()
    private var rejilla: [Double]?
    /// Lo último que Vision reconoció para el consejo: nombra lo que resalta en las marcas.
    private var ultimas: [String: Double] = [:]
    private let clasifica = VNClassifyImageRequest()
    private let personas = VNDetectHumanRectanglesRequest()

    // MARK: - Hilo principal

    /// La Cámara está en Moments, lista, sin grabar y sin nada encima (o dejó de estarlo).
    func activar(_ si: Bool) {
        candado.lock()
        let cambia = activo != si
        activo = si
        candado.unlock()
        if cambia && !si { callar() }
    }

    /// La cámara empezó o dejó de grabar: mientras graba, Alma calla y no mira.
    func grabando(_ si: Bool) {
        candado.lock()
        let cambia = seGraba != si
        seGraba = si
        candado.unlock()
        if cambia && si { callar() }
    }

    /// El giro de la vista (0, 90, 180 o 270): para saber qué es izquierda y derecha en la pantalla.
    func girar(_ a: Double) {
        candado.lock()
        angulo = a
        candado.unlock()
    }

    private func callar() {
        candado.lock()
        vez += 1
        borrar = true
        ultimoCuadro = nil
        candado.unlock()
        if frase != nil { frase = nil }
        marcas.borrar()
    }

    // MARK: - En la cola de los cuadros

    /// ¿Toca mirar este cuadro? Se pregunta en cada uno (hasta 240 por segundo): casi siempre es que no, y no cuesta nada.
    func toca(_ ahora: Double) -> Bool {
        candado.lock()
        defer { candado.unlock() }
        guard R.tocaMirar(ahora: ahora, ultimo: ultimoCuadro, activo: activo, grabando: seGraba) else { return false }
        ultimoCuadro = ahora
        return true
    }

    /// ¿Toca seguir en este cuadro lo que la persona eligió? (ElegirSujeto: 6 por segundo, solo con algo elegido y nunca grabando.)
    func tocaSeguir(_ ahora: Double) -> Bool {
        candado.lock()
        let si = activo, g = seGraba
        candado.unlock()
        return marcas.sujeto.toca(ahora, activo: si, grabando: g)
    }

    /// Mira un cuadro y lo suelta. Solo quedan números: la rejilla de luz y lo que Vision dice que hay.
    func mirar(_ pb: CVPixelBuffer, ahora: Double) {
        candado.lock()
        let giro = angulo, mia = vez, limpia = borrar
        borrar = false
        candado.unlock()
        if limpia {
            estado = R.callar(estado)
            rejilla = nil
            ultimas = [:]
            marcas.reiniciar()
        }
        var visto = R.Visto()
        if let nueva = Self.luces(pb) {
            let m = R.medir(nueva, anterior: rejilla, columnas: R.columnas, angulo: giro)
            rejilla = nueva
            visto.luz = m.luz
            visto.luzLado = m.luzLado
            visto.movimiento = m.movimiento
            visto.movLado = m.movLado
            visto.camaraSeMueve = m.camaraSeMueve
        }
        estado = R.mirar(estado, ahora: ahora)
        let orientacion = CGImagePropertyOrientation(rawValue: R.orientacion(giro)) ?? .right
        // Las marcas (rebanada 2): en cada cuadro mirado, dónde hay personas, animales y lo que resalta (MomentsMarcas).
        let pintura = marcas.mirar(pb, orientacion: orientacion, angulo: giro, ahora: ahora, etiquetas: ultimas)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sigue(mia) else { return }
            self.marcas.pintar(pintura)
        }
        guard R.tocaConsejo(estado, ahora: ahora) else { return }
        // Qué hay (las etiquetas), en el teléfono y solo cuando toca un consejo (no en cada cuadro).
        let pedido = VNImageRequestHandler(cvPixelBuffer: pb, orientation: orientacion, options: [:])
        if (try? pedido.perform([clasifica, personas])) != nil {
            var etiquetas: [String: Double] = [:]
            for o in clasifica.results ?? [] where Double(o.confidence) >= R.confianza { etiquetas[o.identifier] = Double(o.confidence) }
            visto.etiquetas = etiquetas
            ultimas = etiquetas
            visto.personas = personas.results?.count ?? 0
        }
        estado = R.aconsejar(estado, visto: visto, ahora: ahora)
        let f = estado.frase
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sigue(mia), self.frase != f else { return }
            self.frase = f
        }
    }

    /// ¿Nadie calló a Alma desde que se miró ese cuadro?
    private func sigue(_ mia: Int) -> Bool {
        candado.lock()
        defer { candado.unlock() }
        return vez == mia && activo && !seGraba
    }

    /// La rejilla de luz del cuadro: `columnas` × `filas` promedios de 0 a 1, leídos del plano de luz como llega de la cámara
    /// (8 bits, o 10 bits tomando el byte alto). Si el cuadro viene en otro formato, nil (Alma aconseja sin luz ni movimiento).
    private static func luces(_ pb: CVPixelBuffer) -> [Double]? {
        guard CVPixelBufferGetPlaneCount(pb) >= 1, CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return nil }
        let ancho = CVPixelBufferGetWidthOfPlane(pb, 0), alto = CVPixelBufferGetHeightOfPlane(pb, 0)
        let fila = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let n = R.muestras, puntosX = R.columnas * n, puntosY = R.filas * n
        guard ancho >= puntosX, alto >= puntosY, fila >= ancho else { return nil }
        let bytes = fila / ancho
        guard bytes == 1 || bytes == 2 else { return nil }
        let p = base.assumingMemoryBound(to: UInt8.self)
        var r = [Double](repeating: 0, count: R.columnas * R.filas)
        for f in 0 ..< R.filas {
            for c in 0 ..< R.columnas {
                var suma = 0
                for j in 0 ..< n {
                    let y = ((f * n + j) * 2 + 1) * alto / (2 * puntosY)
                    for i in 0 ..< n {
                        let x = ((c * n + i) * 2 + 1) * ancho / (2 * puntosX)
                        suma += Int(p[y * fila + x * bytes + bytes - 1])
                    }
                }
                r[f * R.columnas + c] = Double(suma) / Double(255 * n * n)
            }
        }
        return r
    }
}

/// Alma en la isla sobre la Cámara, con su consejo. La isla es la de siempre (AlmaEnIslaVista con la forma de
/// AlmaEnIslaReglas): aquí solo se decide si hay isla en este aparato y se le pasa la frase. No recibe toques.
struct MomentsConsejoIsla: View {
    @ObservedObject var consejo: MomentsConsejo
    /// La Cámara está en Moments, lista, sin grabar y sin nada encima (ni la revisión ni el Modo creador).
    let enMoments: Bool
    /// La guía dibujada en la imagen: con ella a la vista, Alma calla en la isla (una sola voz a la vez) y sigue mirando.
    @ObservedObject var guia: GuiaTomaVivo
    @ObservedObject var movimiento: GuiaMovimientoVivo
    private var frase: String? { guia.dibujo == nil && !movimiento.seVe ? consejo.frase : nil }
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        GeometryReader { g in
            let m = g.safeAreaInsets
            // La pantalla entera (con la zona de la isla): con la barra de estado escondida, la isla de la cámara sigue ahí.
            let ap = AlmaEnIslaReglas.aparato(ancho: g.size.width + m.leading + m.trailing, alto: g.size.height + m.top + m.bottom, arriba: m.top)
            let mira = enMoments && ap != nil
            ZStack {
                if mira, let ap, let f = frase {
                    AlmaEnIslaVista(modo: .acompana, ap: ap, titulo: f, soloDice: true) { _ in }
                        .transition(quieto ? .opacity : .opacity.combined(with: .scale(scale: 0.86, anchor: .top)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(quieto ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: frase)
            // Mira en Moments en todo aparato: sin isla (o acostado) Alma no habla, pero marca y se puede elegir qué se graba.
            .onChange(of: enMoments, initial: true) { _, si in consejo.activar(si) }
        }
        .allowsHitTesting(false)
        .onDisappear { consejo.activar(false) }
    }
}
