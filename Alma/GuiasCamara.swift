import CoreMotion
import SwiftUI
import UIKit

/// **Guías de cámara** (Juan, 18-dic-2026: «Moments se debe sentir como una herramienta cinematográfica… Permite poner grid en
/// pantalla y algunos indicadores de cámaras profesionales»; lógica pura en GuiasCamaraReglas.swift). Se dibujan encima de la
/// imagen en vivo con un solo Canvas y nunca llegan al archivo: la cuadrícula (tercios o el marco de cine 2,39), el nivel (una
/// línea crema que se pone ámbar con un toquecito al quedar derecha), los datos de la cámara y el histograma. No reciben toques.
/// El nivel lee el giroscopio solo mientras esta vista existe y el nivel está encendido.
struct GuiasCamaraVista: View {
    typealias G = GuiasCamaraReglas
    let guias: G.Guias
    /// La línea de datos («240 CUADROS/S · 1/240 · ISO 800 · 4300K»), nil si está apagada o no se sabe.
    let datos: String?
    /// Las barras del histograma (0…1); vacío si está apagado o no hay.
    let histograma: [Double]
    @StateObject private var nivel = NivelGuias()

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                dibujarCuadricula(ctx, size)
                if guias.nivel { dibujarNivel(ctx, size) }
            }
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                if guias.histograma && !histograma.isEmpty { barras }
                if guias.datos, let d = datos {
                    Text(d).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.crema)
                        .shadow(color: .black.opacity(0.6), radius: 2)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            // Encima de las marcas del zoom (40 pt y su margen).
            .padding(.horizontal, 12).padding(.bottom, 64)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { nivel.encender(guias.nivel) }
        .onDisappear { nivel.encender(false) }
        .onChange(of: guias.nivel) { _, n in nivel.encender(n) }
    }

    private func dibujarCuadricula(_ ctx: GraphicsContext, _ s: CGSize) {
        var dentro = CGRect(origin: .zero, size: s)
        if guias.cuadricula == .cine {
            let m = G.marcoCine(ancho: Double(s.width), alto: Double(s.height))
            let arriba = CGFloat(m.arriba), abajo = CGFloat(m.abajo)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: arriba)), with: .color(.black.opacity(0.45)))
            ctx.fill(Path(CGRect(x: 0, y: s.height - abajo, width: s.width, height: abajo)), with: .color(.black.opacity(0.45)))
            dentro = CGRect(x: 0, y: arriba, width: s.width, height: s.height - arriba - abajo)
        }
        guard guias.cuadricula != .nada else { return }
        var p = Path()
        for f in G.lineasTercios() {
            let x = dentro.minX + dentro.width * CGFloat(f), y = dentro.minY + dentro.height * CGFloat(f)
            p.move(to: CGPoint(x: x, y: dentro.minY)); p.addLine(to: CGPoint(x: x, y: dentro.maxY))
            p.move(to: CGPoint(x: dentro.minX, y: y)); p.addLine(to: CGPoint(x: dentro.maxX, y: y))
        }
        // Con su sombra se lee sobre blanco y sobre negro (Juan, 24-dic-2026: «ya no lo veo»).
        TrazoGuia.pintar(ctx, p, .white.opacity(0.6), ancho: 1, sombra: 0.28)
    }

    /// Una línea corta al centro que muestra el horizonte; ámbar cuando está derecha.
    private func dibujarNivel(_ ctx: GraphicsContext, _ s: CGSize) {
        guard nivel.activo else { return }
        let n = G.nivel(gradosGiro: nivel.grados)
        var c = ctx
        c.translateBy(x: s.width / 2, y: s.height / 2)
        c.rotate(by: .degrees(-n.angulo))
        var p = Path()
        p.move(to: CGPoint(x: -36, y: 0)); p.addLine(to: CGPoint(x: -8, y: 0))
        p.move(to: CGPoint(x: 8, y: 0)); p.addLine(to: CGPoint(x: 36, y: 0))
        TrazoGuia.pintar(c, p, n.nivelado ? EstiloCamara.ambar : EstiloCamara.crema, ancho: n.nivelado ? 2.5 : 1.8)
    }

    private var barras: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(histograma.indices, id: \.self) { i in
                Rectangle().fill(EstiloCamara.crema.opacity(0.7))
                    .frame(height: max(1, 24 * CGFloat(histograma[i])))
            }
        }
        .padding(2)
        .frame(width: 72, height: 28, alignment: .bottom)
        .background(RoundedRectangle(cornerRadius: 4).fill(.black.opacity(0.35)))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// El trazo de todas las guías del visor: el color encima de una sombra un poco más ancha, para que se lea igual sobre una pared
/// blanca que de noche.
enum TrazoGuia {
    static func pintar(_ ctx: GraphicsContext, _ p: Path, _ color: Color, ancho: CGFloat, raya: [CGFloat] = [], sombra: Double = 0.45) {
        ctx.stroke(p, with: .color(.black.opacity(sombra)), style: StrokeStyle(lineWidth: ancho + 2, lineCap: .round, lineJoin: .round, dash: raya))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: ancho, lineCap: .round, lineJoin: .round, dash: raya))
    }

    /// Una punta de flecha de 14 pt hacia donde mover el teléfono.
    static func flecha(_ ctx: GraphicsContext, _ centro: CGPoint, _ hacia: GuiaTomaReglas.Flecha, _ color: Color = EstiloCamara.crema) {
        let giro: Double
        switch hacia {
        case .derecha: giro = 0
        case .abajo: giro = 90
        case .izquierda: giro = 180
        case .arriba: giro = 270
        case .lista: return
        }
        var c = ctx
        c.translateBy(x: centro.x, y: centro.y)
        c.rotate(by: .degrees(giro))
        var f = Path()   // apunta a la derecha antes de girar
        f.move(to: CGPoint(x: -3.5, y: -7)); f.addLine(to: CGPoint(x: 3.5, y: 0)); f.addLine(to: CGPoint(x: -3.5, y: 7))
        pintar(c, f, color, ancho: 2.5)
    }

    /// La letra de las guías del visor, con su fondo para leerse sobre claro.
    static func etiqueta(_ t: String, _ color: Color) -> some View {
        Text(t).font(EstiloCamara.mono(12)).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(.black.opacity(0.45)))
    }
}

/// El nivel: el giro del teléfono sobre su pantalla, del giroscopio (30 veces por segundo) solo mientras se ve; un toquecito al
/// quedar derecho.
final class NivelGuias: ObservableObject {
    @Published private(set) var grados = 0.0
    @Published private(set) var activo = false
    private let movimiento = CMMotionManager()
    private let tic = UISelectionFeedbackGenerator()
    private var nivelado = false

    func encender(_ si: Bool) {
        if si {
            guard !movimiento.isDeviceMotionActive, movimiento.isDeviceMotionAvailable else { return }
            movimiento.deviceMotionUpdateInterval = 1.0 / 30
            movimiento.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let self, let g = m?.gravity else { return }
                // De pie el horizonte es 0°; girar el teléfono a la derecha da grados positivos (de lado, 90°).
                let a = atan2(g.x, -g.y) * 180 / .pi
                self.grados = a
                self.activo = true
                let n = GuiasCamaraReglas.nivel(gradosGiro: a).nivelado
                if n && !self.nivelado { self.tic.selectionChanged() }
                self.nivelado = n
            }
        } else {
            movimiento.stopDeviceMotionUpdates()
            activo = false
            nivelado = false
        }
    }

    deinit { movimiento.stopDeviceMotionUpdates() }
}
