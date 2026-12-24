import CoreVideo
import ImageIO
import SwiftUI
import Vision

/// Moments te dice qué grabar, rebanada 2 (Juan, 17-dic-2026: «también debería reconocer objetos visualmente y marcarlos en
/// pantalla»): **Alma marca en la imagen lo que reconoce**. Lo que decide qué se marca y dónde es puro (MomentsMarcasReglas.swift);
/// aquí está lo que mira y lo que pinta:
///   · `MomentsMarcas` recibe de MomentsConsejo los mismos cuadros que ya mira (2 por segundo, solo en Moments, con Alma en la
///     isla a la vista y nunca mientras se graba) y le pregunta a Vision EN EL TELÉFONO dónde hay personas
///     (VNDetectHumanRectanglesRequest), animales (VNRecognizeAnimalsRequest) y qué resalta (VNGenerateObjectnessBasedSaliency-
///     ImageRequest). El nombre de lo que resalta sale de lo último que Vision reconoció para el consejo. Solo quedan cajas
///     (números) en memoria: el cuadro no se guarda, no se convierte en imagen y nada sale del teléfono (hay un check).
///   · `MomentsMarcasVista` dibuja encima de la imagen en vivo unas esquinas finas y el nombre: sin fondo ni píldora, para no
///     tapar lo que se graba. No recibe toques: los de la imagen eligen qué se graba (TocarParaElegir) o hacen zoom.
final class MomentsMarcas: ObservableObject {
    typealias R = MomentsMarcasReglas

    /// Lo que se pinta ahora: las marcas y el tamaño de la imagen girada en la que viven sus cajas.
    struct Pintura: Equatable {
        var marcas: [R.Marca] = []
        var imagen: (ancho: Double, alto: Double) = (1080, 1920)
        static func == (a: Pintura, b: Pintura) -> Bool { a.marcas == b.marcas && a.imagen == b.imagen }
    }

    @Published private(set) var pintura = Pintura()
    /// Elegir qué se graba (ElegirSujeto.swift): lo tocado, su rastro y sus tomas. Aquí le llega lo que se reconoce.
    let sujeto = ElegirSujeto()

    // Solo en la cola de los cuadros (MomentsConsejo.mirar).
    private var estado = R.Estado()
    private let personas: VNDetectHumanRectanglesRequest = {
        let r = VNDetectHumanRectanglesRequest()
        r.upperBodyOnly = false
        return r
    }()
    /// Las caras, solo su lugar y su giro (¿mira a la cámara?): no se reconoce a nadie.
    private let caras = VNDetectFaceRectanglesRequest()
    private let animales = VNRecognizeAnimalsRequest()
    private let resalta = VNGenerateObjectnessBasedSaliencyImageRequest()

    /// En la cola de los cuadros: Alma calló (se empezó a grabar o la isla dejó de verse). Las marcas vuelven a nacer.
    func reiniciar() { estado = R.Estado(); sujeto.reiniciar() }

    /// Hilo principal: sin marcas en la pantalla.
    func borrar() { if !pintura.marcas.isEmpty { pintura = Pintura(marcas: [], imagen: pintura.imagen) } }

    /// Hilo principal: lo que se pinta ahora (lo manda MomentsConsejo si nadie calló a Alma mientras se miraba el cuadro).
    func pintar(_ p: Pintura) { if p != pintura { pintura = p } }

    /// En la cola de los cuadros: mira un cuadro y devuelve lo que se pinta. `etiquetas`: lo último que Vision reconoció para
    /// el consejo (para nombrar lo que resalta).
    func mirar(_ pb: CVPixelBuffer, orientacion: CGImagePropertyOrientation, angulo: Double, ahora: Double, etiquetas: [String: Double]) -> Pintura {
        let pedido = VNImageRequestHandler(cvPixelBuffer: pb, orientation: orientacion, options: [:])
        var gente: [R.Caja] = [], cajas: [R.Caja] = [], giros: [ElegirSujetoReglas.Cara] = []
        if (try? pedido.perform([personas, caras, animales, resalta])) != nil {
            for o in caras.results ?? [] {
                let b = o.boundingBox
                giros.append(.init(caja: R.deVision(x: b.minX, y: b.minY, ancho: b.width, alto: b.height, tipo: .persona),
                                   giro: o.yaw?.doubleValue, inclinacion: o.pitch?.doubleValue))
            }
            for o in personas.results ?? [] {
                let b = o.boundingBox
                gente.append(R.deVision(x: b.minX, y: b.minY, ancho: b.width, alto: b.height, tipo: .persona, confianza: Double(o.confidence)))
            }
            for o in animales.results ?? [] {
                let b = o.boundingBox
                let n = o.labels.first.flatMap { R.nombre($0.identifier) }
                cajas.append(R.deVision(x: b.minX, y: b.minY, ancho: b.width, alto: b.height, tipo: .animal, confianza: Double(o.confidence), nombre: n))
            }
            for s in resalta.results ?? [] {
                for o in s.salientObjects ?? [] {
                    let b = o.boundingBox
                    cajas.append(R.deVision(x: b.minX, y: b.minY, ancho: b.width, alto: b.height, tipo: .objeto, confianza: Double(o.confidence)))
                }
            }
        }
        let img = R.imagenGirada(ancho: Double(CVPixelBufferGetWidth(pb)), alto: Double(CVPixelBufferGetHeight(pb)), angulo: angulo)
        // La gente que va de paso no se marca, y cada persona dice si mira a la cámara cuando se sabe (ElegirSujetoReglas).
        let marcar = sujeto.ver(personas: gente, caras: giros, otras: cajas, etiquetas: etiquetas, orientacion: orientacion, imagen: img, ahora: ahora)
        estado = R.seguir(estado, nuevas: R.elegir(marcar, nombreResalta: R.nombreDeLoQueResalta(etiquetas)), ahora: ahora)
        return Pintura(marcas: estado.marcas, imagen: img)
    }
}

/// Las marcas encima de la imagen en vivo: esquinas finas y el nombre, en el mismo acomodo que la vista previa (llenar).
struct MomentsMarcasVista: View {
    typealias R = MomentsMarcasReglas
    @ObservedObject private var marcas: MomentsMarcas
    @ObservedObject private var sujeto: ElegirSujeto
    @Environment(\.accessibilityReduceMotion) private var quieto

    init(marcas m: MomentsMarcas) { marcas = m; sujeto = m.sujeto }

    var body: some View {
        GeometryReader { g in
            let p = marcas.pintura
            // Con algo elegido, su marca es la ámbar (ElegirSujetoVista) y las demás se apagan.
            let e = sujeto.pintura.buscando ? nil : sujeto.pintura.elegido
            ZStack(alignment: .topLeading) {
                ForEach(p.marcas) { m in
                    let r = R.aPantalla(m.caja, imagen: p.imagen, vista: (Double(g.size.width), Double(g.size.height)))
                    let esa = e.map { $0.que == .uno && R.iou($0.caja, m.caja) >= ElegirSujetoReglas.corrige } ?? false
                    MarcaEsquinas(nombre: m.caja.nombre, ancho: r.ancho, alto: r.alto)
                        .opacity(esa ? 0 : e == nil ? 1 : 0.35)
                        .frame(width: CGFloat(r.ancho), height: CGFloat(r.alto))
                        .position(x: CGFloat(r.x + r.ancho / 2), y: CGFloat(r.y + r.alto / 2))
                        .transition(.opacity)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .animation(quieto ? nil : .easeOut(duration: 0.45), value: p)
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(R.etiqueta(marcas.pintura.marcas))
        .accessibilityHidden(marcas.pintura.marcas.isEmpty)
    }

}

/// Una marca: las cuatro esquinas y, arriba a la izquierda, el nombre (si Alma lo sabe). Ámbar y más gruesa, lo elegido.
struct MarcaEsquinas: View {
    let nombre: String?
    let ancho: Double, alto: Double
    var color = Color.white.opacity(0.92)
    var grueso: CGFloat = 2

    var body: some View {
        let e = CGFloat(MomentsMarcasReglas.esquina(ancho: ancho, alto: alto))
        return ZStack(alignment: .topLeading) {
            Esquinas(largo: e)
                .stroke(color, style: StrokeStyle(lineWidth: grueso, lineCap: .round, lineJoin: .round))
                .shadow(color: .black.opacity(0.45), radius: 2)
            if let n = nombre {
                Text(n)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .offset(x: 6, y: -18)
            }
        }
    }
}

/// Las cuatro esquinas de un marco (como el enfoque de una cámara), sin los lados.
private struct Esquinas: Shape {
    let largo: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let l = min(largo, r.width / 2, r.height / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - l, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + l))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - l)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - l, y: r.maxY))
        p.move(to: CGPoint(x: r.minX + l, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - l))
        return p
    }
}
