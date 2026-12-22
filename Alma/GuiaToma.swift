import SwiftUI

/// **Guía de la toma** (Juan, 18-dic-2026, banco del proyecto «Moments · Guía de la toma»: eligió B · Guía con flecha; lógica
/// pura en GuiaTomaReglas.swift). Encima de la imagen en vivo de Moments: la línea que Alma encontró (simetría, reflejo o capas),
/// la meta punteada y una flecha hacia donde mover el teléfono; alineada, la línea se pone ámbar, dice «LISTA» y da un
/// toquecito. Un Canvas y un texto, sin bucle de animación propio (se redibuja con cada lectura, 4 por segundo) y sin recibir
/// toques. Nunca llega al archivo. La lectura la hace MedidorCuadros (CamaraEnVivo.swift) con la luz del cuadro, en el teléfono.

/// Lo que la guía muestra ahora, en el hilo principal. Solo la observa GuiaTomaVista: la pantalla de la cámara no se
/// redibuja entera 4 veces por segundo.
final class GuiaTomaVivo: ObservableObject {
    typealias T = GuiaTomaReglas
    @Published private(set) var estado = T.Estado()
    /// El tamaño del cuadro ya de pie (para saber qué parte se ve).
    @Published private(set) var imagen = CGSize(width: 9, height: 16)
    /// El tamaño de la vista (lo pone GuiaTomaVista), para lo que dice VoiceOver.
    var vista = CGSize.zero
    private var activo = false

    /// Encendida solo en Moments, con la guía puesta y sin grabar. Al apagar, la línea se va.
    func encender(_ si: Bool) {
        activo = si
        if !si, estado != T.Estado() { estado = T.Estado() }
    }

    func recibir(_ l: T.Lectura?, imagen i: CGSize, ahora: Double) {
        guard activo else { return }   // una lectura que llegó tarde, ya apagada, no revive la guía
        let n = T.seguir(estado, l, ahora: ahora)
        if n != estado { estado = n }
        if i.width > 0, i.height > 0, i != imagen { imagen = i }
    }

    /// Para VoiceOver: «Alma guía la toma: simetría, ve a la izquierda» (nil sin guía).
    var voz: String? {
        guard let d = GuiaTomaVista.Dibujo(estado, imagen: imagen, vista: vista) else { return nil }
        return T.voz(d.tipo, d.flecha)
    }
}

struct GuiaTomaVista: View {
    typealias T = GuiaTomaReglas
    @ObservedObject var vivo: GuiaTomaVivo

    /// Lo que se pinta, ya en la pantalla (0…1).
    struct Dibujo: Equatable {
        var tipo: T.Tipo
        var eje: Double
        var meta: Double
        var flecha: T.Flecha
        var capas: [Double]

        init?(_ e: T.Estado, imagen: CGSize, vista: CGSize) {
            guard let t = e.tipo, vista.width > 0, vista.height > 0 else { return nil }
            let v = T.visible(imagen: (Double(imagen.width), Double(imagen.height)), vista: (Double(vista.width), Double(vista.height)))
            let f = t == .simetria ? v.ancho : v.alto
            let p = { (x: Double) in T.enPantalla(x, visible: f) }
            let ej = p(e.eje)
            guard ej > 0.02, ej < 0.98 else { return nil }   // la línea cae fuera de lo que se ve
            tipo = t
            eje = ej
            meta = T.meta(t, eje: ej)
            flecha = T.flecha(t, ejePantalla: ej, meta: meta)
            capas = e.capas.dropFirst().map(p).filter { $0 > 0 && $0 < 1 }
        }
    }

    var body: some View {
        GeometryReader { g in
            let d = Dibujo(vivo.estado, imagen: vivo.imagen, vista: g.size)
            let lista = d?.flecha == .lista
            ZStack(alignment: .top) {
                if let d {
                    Canvas { ctx, s in pintar(ctx, s, d) }
                    Text(T.etiqueta(d.tipo, d.flecha))
                        .font(EstiloCamara.mono(11))
                        .foregroundStyle(lista ? EstiloCamara.ambar : EstiloCamara.crema)
                        .shadow(color: .black.opacity(0.6), radius: 2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.top, 56)   // bajo el chip del rollo; los datos y el histograma van abajo
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .sensoryFeedback(.selection, trigger: lista) { antes, ahora in !antes && ahora }
            .onChange(of: g.size, initial: true) { _, s in vivo.vista = s }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // VoiceOver lo oye en el valor del visor (GuiaTomaVivo.voz)
    }

    private func pintar(_ ctx: GraphicsContext, _ s: CGSize, _ d: Dibujo) {
        let lista = d.flecha == .lista
        let vertical = d.tipo == .simetria
        let w = s.width, h = s.height
        // Un punto de la línea: en simetría la x, en reflejo y capas la y.
        let pos = { (v: Double) in CGFloat(v) * (vertical ? w : h) }
        func linea(_ v: Double) -> Path {
            var p = Path()
            if vertical { p.move(to: CGPoint(x: pos(v), y: 0)); p.addLine(to: CGPoint(x: pos(v), y: h)) }
            else { p.move(to: CGPoint(x: 0, y: pos(v))); p.addLine(to: CGPoint(x: w, y: pos(v))) }
            return p
        }
        let color = lista ? EstiloCamara.ambar : EstiloCamara.crema.opacity(0.85)
        let trazo = StrokeStyle(lineWidth: lista ? 2 : 1.2, lineCap: .round)

        // Las otras orillas de las capas, tenues.
        for c in d.capas { ctx.stroke(linea(c), with: .color(EstiloCamara.crema.opacity(0.35)), lineWidth: 1) }

        // La meta punteada (se va al quedar lista).
        if !lista {
            ctx.stroke(linea(d.meta), with: .color(EstiloCamara.ambar.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
        }

        // La línea hallada y sus marquitas de espejo.
        var l = linea(d.eje)
        let e = pos(d.eje)
        if d.tipo == .simetria {
            for lado in [-1.0, 1.0] as [CGFloat] {
                l.move(to: CGPoint(x: e + lado * 5, y: h / 2)); l.addLine(to: CGPoint(x: e + lado * 13, y: h / 2))
            }
        } else if d.tipo == .reflejo {
            for x in [0.25, 0.5, 0.75] as [CGFloat] {
                for lado in [-1.0, 1.0] as [CGFloat] {
                    l.move(to: CGPoint(x: w * x, y: e + lado * 4)); l.addLine(to: CGPoint(x: w * x, y: e + lado * 10))
                }
            }
        }
        ctx.stroke(l, with: .color(color), style: trazo)

        // La flecha, entre la línea y la meta (o al lado de la línea si están muy cerca).
        guard !lista else { return }
        let m = pos(d.meta)
        let hacia: CGFloat = m > e ? 1 : -1
        let entre = abs(m - e) >= 24 ? (e + m) / 2 : e + hacia * 14
        let centro = vertical ? CGPoint(x: entre, y: h / 2) : CGPoint(x: w * 0.25, y: entre)
        let giro: Double
        switch d.flecha {
        case .derecha: giro = 0
        case .abajo: giro = 90
        case .izquierda: giro = 180
        case .arriba: giro = 270
        case .lista: return
        }
        var c = ctx
        c.translateBy(x: centro.x, y: centro.y)
        c.rotate(by: .degrees(giro))
        var f = Path()   // un chevron de 14 pt que apunta a la derecha antes de girar
        f.move(to: CGPoint(x: -3.5, y: -7)); f.addLine(to: CGPoint(x: 3.5, y: 0)); f.addLine(to: CGPoint(x: -3.5, y: 7))
        c.stroke(f, with: .color(EstiloCamara.crema.opacity(0.95)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}
