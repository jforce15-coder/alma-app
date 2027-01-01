import SwiftUI
import UIKit

/// **Guía de la toma** (Juan, 1-ene-2027, banco «Guía de la toma»: eligió A · Línea viva, solo líneas y una palabra; lógica
/// pura en GuiaTomaReglas.swift). Encima de la imagen en vivo de Moments: la línea que Alma encontró (simetría, reflejo o capas),
/// pegada a la toma, las rayas punteadas de su meta y el nombre de la composición. Sin flechas: la línea se aclara al acercarse a
/// la raya y, alineada, se asienta (más gruesa), la palabra lleva un punto ámbar y da un toquecito. Con las referencias de
/// composición (marco, líneas guía, tercios y primer plano) lo hallado son las esquinas del marco, los rayos que se juntan, un
/// anillo en el sujeto o una rayita a la altura de sus ojos, y las rayas se cruzan en la meta. Un Canvas y un texto, sin bucle de
/// animación propio (se redibuja con cada lectura, 4 por segundo) y sin recibir toques. Nunca llega al archivo. La lectura la
/// hace MedidorCuadros (CamaraEnVivo.swift) con la luz del cuadro, en el teléfono. Hacia dónde mover lo dice VoiceOver.

/// Lo que la guía muestra ahora, en el hilo principal. Solo la observa GuiaTomaVista: la pantalla de la cámara no se
/// redibuja entera 4 veces por segundo, y la guía solo cuando cambia lo que se ve (`dibujo`).
final class GuiaTomaVivo: ObservableObject {
    typealias T = GuiaTomaReglas
    /// Lo que se pinta (nil: nada que guiar).
    @Published private(set) var dibujo: GuiaTomaVista.Dibujo?
    private var estado = T.Estado()
    /// El tamaño del cuadro ya de pie (para saber qué parte se ve) y el de la vista (lo pone GuiaTomaVista).
    private var imagen = CGSize(width: 9, height: 16)
    private var vista = CGSize.zero
    private var activo = false

    /// La Guía de movimiento: sigue desde la composición y vive también mientras graba (GuiaMovimiento.swift).
    let movimiento = GuiaMovimientoVivo()

    /// Encendida solo en Moments, con la guía puesta, sin grabar y sin nada encima. Al apagar, la línea se va.
    func encender(_ si: Bool) {
        activo = si
        if !si { reiniciar() }
    }

    /// Empieza de cero (al apagar, al girar el teléfono o si la cámara se pausa): la línea de antes ya no vale.
    func reiniciar() {
        estado = T.Estado()
        pintar()
    }

    /// `sujeto`: las cajas que Alma ya marca (MomentsMarcas), en la misma imagen girada; vacío si no marca nada.
    func recibir(_ l: T.Lectura?, sujeto: [MomentsMarcasReglas.Caja] = [], imagen i: CGSize, ahora: Double) {
        guard activo else { return }   // una lectura que llegó tarde, ya apagada, no revive la guía
        estado = T.seguir(estado, T.elegir(movimiento.soloSujeto ? nil : l, T.deSujeto(sujeto)), ahora: ahora)
        if i.width > 0, i.height > 0 { imagen = i }
        pintar()
        movimiento.compuesta(dibujo.map { .init(tipo: $0.tipo, lista: $0.flecha == .lista, punto: $0.punto) }, vista: vista, ahora: ahora)
    }

    /// Para el valor del visor en VoiceOver: «Guía de la toma: simetría, gira a la izquierda» (nil sin guía).
    var voz: String? { dibujo.map { T.voz($0.tipo, $0.flecha) } }

    func medir(_ v: CGSize) {
        guard v != vista else { return }
        vista = v
        pintar()
    }

    private func pintar() {
        let d = GuiaTomaVista.Dibujo(estado, imagen: imagen, vista: vista, antes: dibujo)
        guard d != dibujo else { return }
        // VoiceOver lo oye al aparecer otra composición y al quedar lista, nunca 4 veces por segundo.
        if let d, UIAccessibility.isVoiceOverRunning, d.tipo != dibujo?.tipo || (d.flecha == .lista && dibujo?.flecha != .lista) {
            AccessibilityNotification.Announcement(T.voz(d.tipo, d.flecha)).post()
        }
        dibujo = d
    }
}

struct GuiaTomaVista: View {
    typealias T = GuiaTomaReglas
    @ObservedObject var vivo: GuiaTomaVivo
    @ObservedObject var movimiento: GuiaMovimientoVivo
    /// Lo que bajan los avisos del visor (el área segura y la franja del encabezado): la etiqueta va bajo el chip del rollo.
    let bajan: CGFloat
    /// Con el nivel puesto, el centro es suyo: la guía le deja el hueco.
    let nivel: Bool

    /// Lo que se pinta, ya en la pantalla (0…1).
    struct Dibujo: Equatable {
        var tipo: T.Tipo
        var eje: Double
        var meta: Double
        var flecha: T.Flecha
        var capas: [Double]
        /// En los tipos de punto (pantalla 0…1): el punto, su meta, la caja (marco o sujeto) y los rayos (ángulos ya en la
        /// pantalla 0…1).
        var punto: T.Punto? = nil
        var metaPunto: T.Punto? = nil
        var caja: T.Rect? = nil
        var rayos: [Double] = []

        /// Lo que le falta a lo hallado para llegar a su meta y las rayas que la muestran.
        var falta: Double {
            guard let p = punto, let m = metaPunto else { return abs(eje - meta) }
            return p.distancia(m)
        }
        var rayas: T.Rayas {
            guard let p = punto, let m = metaPunto else { return T.rayas(tipo, meta: meta) }
            return T.rayas(tipo, p, meta: m)
        }

        /// `antes`: lo que se pintaba (para la meta de capas y el margen de LISTA). El eje se redondea a 1/500 de la
        /// pantalla: lo que no se nota no redibuja.
        init?(_ e: T.Estado, imagen: CGSize, vista: CGSize, antes: Dibujo? = nil) {
            guard let t = e.tipo, vista.width > 0, vista.height > 0 else { return nil }
            let v = T.visible(imagen: (Double(imagen.width), Double(imagen.height)), vista: (Double(vista.width), Double(vista.height)))
            let mismo = antes?.tipo == t ? antes : nil
            if t.dePunto {
                guard let pe = e.punto else { return nil }
                let x = { (a: Double) in (T.enPantalla(a, visible: v.ancho) * 500).rounded() / 500 }
                let y = { (a: Double) in (T.enPantalla(a, visible: v.alto) * 500).rounded() / 500 }
                let p = T.Punto(x: x(pe.x), y: y(pe.y))
                guard p.x > 0.02, p.x < 0.98, p.y > 0.02, p.y < 0.98 else { return nil }   // el punto cae fuera de lo que se ve
                let m = T.metaPunto(t, p, antes: mismo?.metaPunto)
                tipo = t
                eje = p.x
                meta = m.x
                punto = p
                metaPunto = m
                flecha = T.flecha(p, meta: m, estaba: mismo?.flecha)
                capas = []
                caja = e.caja.map { c in
                    let x0 = x(c.x), y0 = y(c.y)
                    return T.Rect(x: x0, y: y0, ancho: x(c.x + c.ancho) - x0, alto: y(c.y + c.alto) - y0)
                }
                // Un rumbo en la imagen se abre distinto en cada lado al llenar la vista: se pasa a la pantalla.
                rayos = e.rayos.map { a in ((atan2(sin(a) / v.alto, cos(a) / v.ancho)) * 500).rounded() / 500 }
                return
            }
            let f = t == .simetria ? v.ancho : v.alto
            let p = { (x: Double) in (T.enPantalla(x, visible: f) * 500).rounded() / 500 }
            let ej = p(e.eje)
            guard ej > 0.02, ej < 0.98 else { return nil }   // la línea cae fuera de lo que se ve
            tipo = t
            eje = ej
            meta = T.meta(t, eje: ej, antes: mismo?.meta)
            flecha = T.flecha(t, ejePantalla: ej, meta: meta, estaba: mismo?.flecha)
            capas = e.capas.dropFirst().map(p).filter { $0 > 0 && $0 < 1 }
        }
    }

    var body: some View {
        GeometryReader { g in
            let lista = vivo.dibujo?.flecha == .lista
            // Una cosa a la vez: con el camino a la vista, la composición solo queda si ya está lista, tenue y sin letra.
            let camino = movimiento.seVe
            let d = camino && !lista ? nil : vivo.dibujo
            ZStack(alignment: .top) {
                if let d {
                    Canvas { ctx, s in pintar(ctx, s, d, deFondo: camino) }
                    if !camino {
                        palabra(d.tipo.nombre, lista: lista)
                            // Bajo el chip del rollo (12 de margen + unos 30 del chip + 10); los datos y el histograma van abajo.
                            .padding(.top, bajan + 48)
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .sensoryFeedback(.selection, trigger: lista) { antes, ahora in !antes && ahora }
            .onChange(of: g.size, initial: true) { _, s in vivo.medir(s) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // VoiceOver la oye en el valor del visor y en un aviso al cambiar (GuiaTomaVivo)
    }

    /// La palabra, con su fondo para leerse sobre claro. El punto ámbar («quedó bien», como el nivel) tiene su lugar siempre:
    /// la palabra no se corre al aparecer.
    private func palabra(_ t: String, lista: Bool) -> some View {
        Text(t).font(EstiloCamara.texto(15, .semibold)).foregroundStyle(EstiloCamara.crema)
            .lineLimit(1)
            .padding(.horizontal, 22).padding(.vertical, 5)
            .overlay(alignment: .leading) {
                Circle().fill(EstiloCamara.ambar).frame(width: 6, height: 6).padding(.leading, 9).opacity(lista ? 1 : 0)
            }
            .background(Capsule().fill(.black.opacity(0.45)))
    }

    /// Las rayas de la meta y, encima, lo hallado. `deFondo`: manda el camino de la Guía de movimiento.
    private func pintar(_ ctx: GraphicsContext, _ s: CGSize, _ d: Dibujo, deFondo: Bool) {
        let lista = d.flecha == .lista
        let w = s.width, h = s.height
        // El centro es del nivel: una línea a lo ancho que pasa por él le deja un hueco de ±44 pt si el nivel está puesto.
        func aLoAncho(_ v: Double, _ p: inout Path) {
            let y = CGFloat(v) * h
            p.move(to: CGPoint(x: 0, y: y))
            if nivel, abs(y - h / 2) < 12 {
                p.addLine(to: CGPoint(x: w / 2 - 44, y: y)); p.move(to: CGPoint(x: w / 2 + 44, y: y))
            }
            p.addLine(to: CGPoint(x: w, y: y))
        }
        func deArribaAbajo(_ v: Double, _ p: inout Path) {
            p.move(to: CGPoint(x: CGFloat(v) * w, y: 0)); p.addLine(to: CGPoint(x: CGFloat(v) * w, y: h))
        }

        // La meta: las rayas punteadas (se van al quedar lista).
        if !lista {
            let rayas = d.rayas
            var meta = Path()
            for x in rayas.x { deArribaAbajo(x, &meta) }
            for y in rayas.y { aLoAncho(y, &meta) }
            TrazoGuia.pintar(ctx, meta, EstiloCamara.crema.opacity(0.7), ancho: 1.5, raya: [5, 8])
        }

        // Lo hallado, pegado a la toma.
        var l = Path()
        switch d.tipo {
        case .simetria: deArribaAbajo(d.eje, &l)
        case .reflejo: aLoAncho(d.eje, &l)
        case .capas:
            aLoAncho(d.eje, &l)
            // Las otras orillas, tenues.
            var otras = Path()
            for c in d.capas { aLoAncho(c, &otras) }
            TrazoGuia.pintar(ctx, otras, EstiloCamara.crema.opacity(0.55), ancho: 1, sombra: 0.25)
        case .marco:
            // Las esquinas finas del marco de adentro (el mismo largo que las marcas de lo que Alma ve).
            if let c = d.caja {
                let r = CGRect(x: c.x * w, y: c.y * h, width: c.ancho * w, height: c.alto * h)
                let e = CGFloat(MomentsMarcasReglas.esquina(ancho: Double(r.width), alto: Double(r.height)))
                for (x, y, sx, sy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                    l.move(to: CGPoint(x: x + sx * e, y: y)); l.addLine(to: CGPoint(x: x, y: y)); l.addLine(to: CGPoint(x: x, y: y + sy * e))
                }
            }
        case .lineas:
            // Los rayos, desde donde se juntan hasta el borde.
            let p = punto(d, w, h), largo = (w * w + h * h).squareRoot()
            for a in d.rayos {
                let dx = CGFloat(cos(a)) * w, dy = CGFloat(sin(a)) * h
                let n = max(0.001, (dx * dx + dy * dy).squareRoot())
                l.move(to: p); l.addLine(to: CGPoint(x: p.x + dx / n * largo, y: p.y + dy / n * largo))
            }
        case .tercios:
            let p = punto(d, w, h)
            l.addEllipse(in: CGRect(x: p.x - 20, y: p.y - 20, width: 40, height: 40))
        case .primerPlano:
            // Una rayita a la altura de los ojos, del ancho del sujeto (como mucho el 40 % de la pantalla).
            let p = punto(d, w, h), medio = min(0.4 * w, CGFloat(d.caja?.ancho ?? 0.3) * w) / 2
            l.move(to: CGPoint(x: p.x - medio, y: p.y)); l.addLine(to: CGPoint(x: p.x + medio, y: p.y))
        }
        TrazoGuia.pintar(ctx, l, EstiloCamara.crema.opacity(deFondo ? 0.55 : T.claridad(falta: d.falta, lista: lista)),
                         ancho: deFondo ? 1 : lista ? 3 : 2)
    }

    private func punto(_ d: Dibujo, _ w: CGFloat, _ h: CGFloat) -> CGPoint {
        CGPoint(x: CGFloat(d.punto?.x ?? d.eje) * w, y: CGFloat(d.punto?.y ?? 0.5) * h)
    }
}
