import AVFoundation
import SwiftUI

/// «Flexibilidad guiada» (Juan, 29-dic-2026): Alma enseña el ejercicio y la persona lo hace viéndose en la cámara de enfrente,
/// con palitos y puntos sobre sus articulaciones y una corrección a la vez, en voz alta y en grande. La forma la decidió Juan:
/// silueta muy oscura con neblina blanca. Se abre desde Health › Más datos › Movimiento.
struct CoachVista: View {
    /// Los grados de afuera, si se saben: con ellos se viste Alma (CoachReglas.ropa). Alma no pide la ubicación para esto.
    var grados: Double?
    @StateObject private var m = CoachModelo()
    @State private var tapada = false
    @State private var pregunta = false
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        GeometryReader { g in
            ZStack {
                Tinta.papel.ignoresSafeArea()
                if m.conCamara { CoachEnVivo(m: m, trazo: m.trazo, seguro: g.safeAreaInsets).accessibilityHidden(!m.conVista) }
                switch m.fase {
                case .inicio: inicio
                case .encuadre, .cuenta, .haciendo: EmptyView()
                case .abriendo: aviso("Abriendo la cámara…", nil).background(Tinta.papel.ignoresSafeArea())
                case .muestra: ensena.background(Tinta.papel.ignoresSafeArea())
                case .resultado(let r): resultado(r).background(Tinta.papel.ignoresSafeArea())
                case .pausa(let t): aviso(t, "Seguir")
                case .resumen: resumen
                }
                if tapada {
                    Text("Tapado mientras Alma no está al frente o la pantalla se graba.").font(Tipo.sans(15)).foregroundStyle(Tinta.suave).multilineTextAlignment(.center).padding(40)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel).ignoresSafeArea()
                }
                // Encima de todo, también de la tapa: siempre se puede parar.
                VStack {
                    HStack {
                        Spacer()
                        if m.fase == .inicio || m.fase == .resumen { salir } else { parar }
                    }
                    Spacer()
                }
                .padding(.horizontal, 18).padding(.top, 8)
            }
        }
        .preferredColorScheme(.light)
        .modifier(CoachVigia(tapada: $tapada))
        .onChange(of: tapada, initial: true) { _, t in m.tapada = t; if t { m.interrumpe() } }
        .onAppear { m.grados = grados; m.llega() }
        .onChange(of: grados) { _, g in m.grados = g }
        .onDisappear { m.seVa() }
        .confirmationDialog("¿Borrar tus resultados?", isPresented: $pregunta, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) { m.borraTodo() }
            Button("Cancelar", role: .cancel) {}
        }
    }

    // MARK: Salir y parar

    private var salir: some View {
        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Tinta.tinta)
            .frame(width: 44, height: 44).background(Circle().fill(.white)).boton { Portal.shared.pasar(tono: .claro) { cerrar() } }.accessibilityLabel("Cerrar")
    }
    private var parar: some View {
        Text("PARAR").tracking(2).font(Tipo.sans(14, .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 26).frame(height: 54).background(Capsule().fill(Color(hex: 0xA3402B))).boton { m.parar() }.accessibilityLabel("Parar")
    }

    // MARK: Antes de empezar

    private var inicio: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Etiqueta("Flexibilidad guiada", punto: true).padding(.top, 20)
                Titulo("Muévete", "con Alma.").padding(.top, 10)
                Text("Alma te enseña cada ejercicio. Luego lo haces tú, viéndote, y ella te va corrigiendo.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave).padding(.top, 12)
                VStack(alignment: .leading, spacing: 14) {
                    paso("1", "Apoya el teléfono derecho, a la altura de tu cintura.")
                    paso("2", "Da dos pasos atrás, hasta verte de cabeza a pies.")
                    paso("3", "Que la luz te dé de frente y haya espacio a tus lados.")
                }.padding(.top, 26)
                if let n = m.nota { Text(n).font(Tipo.sans(15, .medium)).foregroundStyle(Color(hex: 0xA3402B)).padding(.top, 20) }
                Pildora("Empezar") { m.empezar() }.padding(.top, 28)
                Text(CoachTexto.aviso).font(Tipo.sans(14)).foregroundStyle(Tinta.tinta).padding(.top, 20)
                Text(CoachTexto.privado).font(Tipo.sans(13)).foregroundStyle(Tinta.suave).padding(.top, 8)
                if let s = m.historia.sesiones.last {
                    Etiqueta("La última vez").padding(.top, 34)
                    tabla(s.resultados).padding(.top, 10)
                }
                if !m.historia.sesiones.isEmpty || m.nota == CoachTexto.noSeAbre {
                    BotonClaro("Borrar mis resultados", rojo: true) { pregunta = true }.padding(.top, 16)
                }
            }
            .frame(maxWidth: 560, alignment: .leading).padding(.horizontal, 26).padding(.top, 40).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
    }
    private func paso(_ n: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(n).font(Tipo.serif(26, .medium)).foregroundStyle(Tinta.peach).frame(width: 18)
            Text(t).font(Tipo.sans(16)).foregroundStyle(Tinta.tinta).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    // MARK: La demostración

    private var ensena: some View {
        ZStack(alignment: .bottom) {
            switch m.muestra {
            case .video: if let u = m.video { CoachVideo(url: u, mudo: VozNativa.enLlamadaAhora) { m.yaVi() }.ignoresSafeArea() }
            default: CoachMuestra(m: m).padding(.top, 40).padding(.bottom, 170)
            }
            VStack(alignment: .leading, spacing: 12) {
                Etiqueta("Mira a Alma")
                Text(m.tanda.nombre).font(Tipo.serif(38, .medium)).foregroundStyle(Tinta.tinta).accessibilityAddTraits(.isHeader)
                if m.muestra != .video { Text(m.texto).font(Tipo.sans(18)).foregroundStyle(Tinta.tinta).fixedSize(horizontal: false, vertical: true) }
                BotonClaro("Ya lo vi") { m.yaVi() }
            }
            .frame(maxWidth: 560, alignment: .leading).padding(24)
            .frame(maxWidth: .infinity)
            .background(alignment: .bottom) {
                LinearGradient(colors: [Tinta.papel.opacity(0), Tinta.papel.opacity(0.94), Tinta.papel], startPoint: .top, endPoint: .center).padding(.top, -70).ignoresSafeArea()
            }
        }
    }

    // MARK: Cómo fue

    private func resultado(_ r: CoachResultado) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Etiqueta(r.tanda.nombre, punto: true)
            if r.valor > 0 {
                Text(CoachReglas.texto(r.valor, r.ejercicio)).font(Tipo.serif(120, .medium)).foregroundStyle(Tinta.tinta).minimumScaleFactor(0.5).lineLimit(1)
                Text(r.ejercicio.mide.prefix(1).uppercased() + r.ejercicio.mide.dropFirst()).font(Tipo.sans(16)).foregroundStyle(Tinta.suave)
                CoachNiveles(r: r).padding(.top, 26)
            }
            Text(m.texto).font(Tipo.serif(34, .medium)).foregroundStyle(Tinta.tinta).padding(.top, 26).fixedSize(horizontal: false, vertical: true)
            Spacer()
            BotonClaro("Siguiente") { m.siguiente() }
        }
        .frame(maxWidth: 560, alignment: .leading).padding(26).frame(maxWidth: .infinity)
    }

    private var resumen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Etiqueta("Tu sesión", punto: true).padding(.top, 20)
                Titulo("Bien hecho.", "Así te fue.").padding(.top, 10)
                if m.resultados.isEmpty {
                    Text("Esta vez no alcancé a medirte. Prueba con más luz y un paso más atrás.").font(Tipo.sans(16)).foregroundStyle(Tinta.suave).padding(.top, 14)
                } else { tabla(m.resultados).padding(.top, 22) }
                if let d = lado(.derecha), let i = lado(.izquierda) {
                    Text(CoachReglas.simetria(derecha: d, izquierda: i)).font(Tipo.sans(16, .medium)).foregroundStyle(Tinta.tinta).padding(.top, 18)
                }
                if let n = m.nota { Text(n).font(Tipo.sans(14)).foregroundStyle(Color(hex: 0xA3402B)).padding(.top, 14) }
                Text("Los niveles son una guía propia de Alma para que veas tu avance. No son un examen médico.").font(Tipo.sans(13)).foregroundStyle(Tinta.suave).padding(.top, 18)
                Pildora("Otra vez") { m.empezar() }.padding(.top, 26)
            }
            .frame(maxWidth: 560, alignment: .leading).padding(.horizontal, 26).padding(.top, 40).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
    }
    private func lado(_ l: CoachLado) -> Double? { m.resultados.first { $0.ejercicio == .lateral && $0.lado == l }?.valor }
    private func tabla(_ rs: [CoachResultado]) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(rs.enumerated()), id: \.offset) { _, r in
                Fila(r.tanda.nombre, r.nivel.nombre + " · " + CoachTexto.meta(r)) { Text(CoachReglas.texto(r.valor, r.ejercicio)).font(Tipo.serif(26, .medium)).foregroundStyle(Tinta.tinta) }
                    .accessibilityElement(children: .combine)
            }
        }
    }

    private func aviso(_ t: String, _ boton: String?) -> some View {
        VStack(spacing: 24) {
            Text(t).font(Tipo.serif(32, .medium)).foregroundStyle(Tinta.tinta).multilineTextAlignment(.center)
            if let boton { Pildora(boton) { m.seguir() } } else { ProgressView() }
        }
        .frame(maxWidth: 480).padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Dónde quedó: de Bajo a Excelente. El nivel también va en palabras, no solo en color.
private struct CoachNiveles: View {
    let r: CoachResultado
    var body: some View {
        let u = CoachUmbral.nivel(r.ejercicio)
        VStack(alignment: .leading, spacing: 10) {
            CoachBarra(valor: r.valor, u: u, lleno: Tinta.tinta, fondo: Tinta.tinta.opacity(0.12), marca: Tinta.peach).frame(height: 22)
            HStack { Text(r.nivel.nombre).font(Tipo.sans(20, .semibold)); Spacer(); Text(CoachTexto.meta(r)).font(Tipo.sans(15)) }.foregroundStyle(Tinta.tinta)
        }.accessibilityElement(children: .combine)
    }
}

/// La barra con las dos rayas: desde dónde es Normal y desde dónde es Excelente.
private struct CoachBarra: View {
    let valor: Double, u: (normal: Double, excelente: Double, tope: Double), lleno: Color, fondo: Color, marca: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(fondo).frame(height: 9)
                Capsule().fill(lleno).frame(width: max(9, x(valor, g.size.width)), height: 9)
                Rectangle().fill(marca).frame(width: 2, height: 22).offset(x: x(u.normal, g.size.width))
                Rectangle().fill(marca).frame(width: 2, height: 22).offset(x: x(u.excelente, g.size.width))
            }.frame(maxHeight: .infinity)
        }
    }
    private func x(_ v: Double, _ w: CGFloat) -> CGFloat { CGFloat(min(1, max(0, v / u.tope))) * w }
}

// MARK: - Viéndose

private struct CoachEnVivo: View {
    @ObservedObject var m: CoachModelo
    let trazo: CoachTrazo
    let seguro: EdgeInsets

    var body: some View {
        GeometryReader { g in
            let marcos = CoachEnVivo.marcos(g.size, seguro)
            ZStack(alignment: .topLeading) {
                CoachPrevia(camara: m.camara).accessibilityHidden(true)
                CoachPalitos(trazo: trazo)
                // Alma, chiquita, sigue haciendo el movimiento: en la esquina que la persona deja libre.
                if m.fase == .haciendo, let l = m.esquina, let c = marcos[l] {
                    CoachMuestra(m: m, chica: true).padding(6)
                        .frame(width: c.ancho, height: c.alto)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Tinta.papel.opacity(0.92)))
                        .offset(x: c.x, y: c.y).transition(.opacity).id(l)
                }
                VStack(spacing: 14) {
                    Spacer()
                    if case .cuenta(let n) = m.fase {
                        Text("\(n)").font(Tipo.serif(190, .medium)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 12).accessibilityLabel("Empieza en \(n)")
                        Spacer()
                    }
                    if m.conVista { cartel }
                    if m.fase == .haciendo { CoachMedida(trazo: trazo, tanda: m.tanda) }
                }
                .frame(maxWidth: 640).padding(.horizontal, 18).padding(.bottom, seguro.bottom + 18).frame(maxWidth: .infinity)
            }
            .onAppear { pon(g.size, marcos) }
            .onChange(of: g.size) { _, s in pon(s, CoachEnVivo.marcos(s, seguro)) }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: m.esquina)
    }
    private func pon(_ s: CGSize, _ c: [CoachEsquina.Lugar: CoachReglas.Marco]) { m.pantalla = s; m.marcos = c }

    /// Lo que hay que hacer ahora, para leerlo a tres metros. Con una corrección cambia de color y lleva su seña.
    private var cartel: some View {
        HStack(spacing: 14) {
            if m.corrige { Image(systemName: "exclamationmark.circle.fill").font(.system(size: 26, weight: .semibold)).accessibilityHidden(true) }
            Text(m.texto).font(Tipo.sans(26, .semibold)).minimumScaleFactor(0.7).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white).padding(20)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(m.corrige ? Color(hex: 0xA3402B, opacity: 0.94) : Color.black.opacity(0.66)))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.updatesFrequently)
    }

    static func marcos(_ s: CGSize, _ seguro: EdgeInsets) -> [CoachEsquina.Lugar: CoachReglas.Marco] {
        let w = min(150, max(92, s.width * 0.24)), h = w * 1.3, y = seguro.top + 74
        return [.derecha: .init(x: s.width - w - 14, y: y, ancho: w, alto: h), .izquierda: .init(x: 14, y: y, ancho: w, alto: h)]
    }
}

/// La medida en vivo y cuánto falta por sostener.
private struct CoachMedida: View {
    @ObservedObject var trazo: CoachTrazo
    let tanda: CoachTanda
    var body: some View {
        HStack(spacing: 16) {
            Text(trazo.valor.map { CoachReglas.texto($0, tanda.ejercicio) } ?? "—").font(Tipo.serif(44, .medium)).monospacedDigit().frame(minWidth: 96, alignment: .leading)
            CoachBarra(valor: trazo.valor ?? 0, u: CoachUmbral.nivel(tanda.ejercicio), lleno: trazo.sostiene > 0 ? CoachDibujo.verde : CoachDibujo.crema, fondo: .white.opacity(0.25), marca: .white)
                .frame(height: 30)
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 5)
                Circle().trim(from: 0, to: trazo.sostiene).stroke(CoachDibujo.verde, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            }.frame(width: 34, height: 34)
        }
        .foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.66)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trazo.valor.map { "Vas en " + CoachReglas.texto($0, tanda.ejercicio) } ?? "Todavía no te mido")
    }
}

private struct CoachPalitos: View {
    @ObservedObject var trazo: CoachTrazo
    var body: some View {
        Canvas { c, _ in CoachDibujo.palitos(&c, trazo.dibujo, grueso: 5) }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: - El dibujo

/// Una sola forma de dibujar un cuerpo, para la persona y para la demostración.
private enum CoachDibujo {
    static let crema = Color(hex: 0xF4EADB), oro = Color(hex: 0xD3A67A), verde = Color(hex: 0xA9D3A6), rojo = Color(hex: 0xFF6A48)
    static func p(_ v: CoachVector) -> CGPoint { CGPoint(x: v.x, y: v.y) }
    static func circulo(_ q: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)) }

    /// Los palitos y los puntos. Lo que hay que corregir, en rojo, con su aro y su flecha hacia donde va.
    static func palitos(_ c: inout GraphicsContext, _ d: CoachTrazo.Dibujo, grueso g: CGFloat) {
        var normal = Path(), mal = Path()
        for (a, b) in CoachUnion.palitos {
            guard let x = d.puntos[a], let y = d.puntos[b] else { continue }
            if d.rojos[a] != nil && d.rojos[b] != nil { mal.move(to: p(x)); mal.addLine(to: p(y)) } else { normal.move(to: p(x)); normal.addLine(to: p(y)) }
        }
        palo(&c, normal, d.bien ? verde : crema, g)
        palo(&c, mal, rojo, g)
        for (u, v) in d.puntos {
            let r: CGFloat = u.deLaCara ? g * 0.6 : g * 1.5, q = p(v), malo = d.rojos[u] != nil
            c.fill(circulo(q, r + 2), with: .color(.black.opacity(0.45)))
            c.fill(circulo(q, r), with: .color(malo ? rojo : d.bien ? verde : oro))
            if malo { c.stroke(circulo(q, r + 9), with: .color(rojo), lineWidth: 3) }
        }
        for (u, h) in d.rojos where h.largo > 0.01 { if let v = d.puntos[u] { flecha(&c, p(v), h, g) } }
    }
    private static func palo(_ c: inout GraphicsContext, _ camino: Path, _ color: Color, _ g: CGFloat) {
        c.stroke(camino, with: .color(.black.opacity(0.45)), style: StrokeStyle(lineWidth: g + 4, lineCap: .round))
        c.stroke(camino, with: .color(color), style: StrokeStyle(lineWidth: g, lineCap: .round))
    }
    private static func flecha(_ c: inout GraphicsContext, _ de: CGPoint, _ h: CoachVector, _ g: CGFloat) {
        let x = CGFloat(h.x / h.largo), y = CGFloat(h.y / h.largo), ala: CGFloat = 18
        let a = CGPoint(x: de.x + x * 24, y: de.y + y * 24), b = CGPoint(x: de.x + x * 78, y: de.y + y * 78)
        var f = Path()
        f.move(to: a); f.addLine(to: b)
        for s in [CGFloat(-0.8), 0.8] {
            f.move(to: b)
            f.addLine(to: CGPoint(x: b.x - (x + s * y) * ala, y: b.y - (y - s * x) * ala))
        }
        c.stroke(f, with: .color(.white), style: StrokeStyle(lineWidth: g + 6, lineCap: .round, lineJoin: .round))
        c.stroke(f, with: .color(rojo), style: StrokeStyle(lineWidth: g + 1, lineCap: .round, lineJoin: .round))
    }

    /// La silueta muy oscura de la demostración, lisa: sin texto ni logo. `m`: puntos por metro.
    static func silueta(_ c: inout GraphicsContext, _ q: [CoachUnion: CoachVector], m: CGFloat) {
        let negro = Color(white: AvatarReglas.silueta)
        let partes: [([CoachUnion], CGFloat)] = [
            ([.caderaDerecha, .rodillaDerecha], 0.15), ([.caderaIzquierda, .rodillaIzquierda], 0.15), ([.rodillaDerecha, .tobilloDerecho], 0.105), ([.rodillaIzquierda, .tobilloIzquierdo], 0.105),
            ([.hombroDerecho, .codoDerecho], 0.085), ([.hombroIzquierdo, .codoIzquierdo], 0.085), ([.codoDerecho, .munecaDerecha], 0.068), ([.codoIzquierdo, .munecaIzquierda], 0.068),
            ([.hombroDerecho, .hombroIzquierdo], 0.1), ([.cuello, .raiz], 0.23)]
        for (us, ancho) in partes {
            guard let a = q[us[0]], let b = q[us[1]] else { continue }
            linea(&c, p(a), p(b), ancho * m, negro)
        }
        if let a = q[.hombroDerecho], let b = q[.hombroIzquierdo], let d = q[.caderaIzquierda], let e = q[.caderaDerecha] {
            var tronco = Path()
            tronco.addLines([p(a), p(b), p(d), p(e)]); tronco.closeSubpath()
            c.fill(tronco, with: .color(negro))
            c.stroke(tronco, with: .color(negro), style: StrokeStyle(lineWidth: 0.09 * m, lineJoin: .round))
        }
        if let a = q[.orejaDerecha], let b = q[.orejaIzquierda], let n = q[.cuello] {
            let k = p((a + b) * 0.5), r = 0.108 * m
            linea(&c, p(n), k, 0.1 * m, negro)
            c.fill(Path(ellipseIn: CGRect(x: k.x - r * 0.88, y: k.y - r * 1.12, width: r * 1.76, height: r * 2.24)), with: .color(negro))
        }
        for t in [CoachUnion.tobilloDerecho, .tobilloIzquierdo] {
            if let v = q[t] { c.fill(Path(ellipseIn: CGRect(x: CGFloat(v.x) - 0.065 * m, y: CGFloat(v.y) - 0.02 * m, width: 0.13 * m, height: 0.1 * m)), with: .color(negro)) }
        }
    }
    private static func linea(_ c: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ color: Color) {
        var f = Path()
        f.move(to: a); f.addLine(to: b)
        c.stroke(f, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }
}

/// El coach haciendo el movimiento: la figura 3D si está, o la silueta con sus palitos. En espejo, para seguirlo como en una clase.
private struct CoachMuestra: View {
    @ObservedObject var m: CoachModelo
    var chica = false
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { t in
            if let f = m.figura { figura(f, m.reloj.postura(t.date, quieto: quieto)) } else { silueta(m.reloj.pose(t.date, quieto: quieto)) }
        }
        // La neblina blanca, desde el piso.
        .overlay(alignment: .bottom) {
            LinearGradient(stops: AvatarReglas.neblinaParadas.map { Gradient.Stop(color: Tinta.papel.opacity($0.alfa * 0.85), location: CGFloat($0.en)) }, startPoint: .top, endPoint: .bottom)
                .frame(height: chica ? 26 : 120)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel("Alma hace el ejercicio: " + m.tanda.nombre).accessibilityHidden(chica)
    }
    private func figura(_ f: CoachFigura, _ p: (CoachPostura, Double)) -> some View {
        CoachFiguraVista(figura: f, postura: p.0, giro: p.1).scaleEffect(x: -1, y: 1)
    }
    private func silueta(_ pose: CoachPose) -> some View {
        Canvas { c, s in
            let k = min(s.height, s.width * 1.35)
            let marco = CoachReglas.Marco(x: (s.width - k) / 2, y: s.height - k, ancho: k, alto: k)
            let q = pose.puntos.mapValues { CoachReglas.aPantalla($0, marco, espejo: true) }
            CoachDibujo.silueta(&c, q, m: k / CoachEsqueleto.alto)
            if !chica { CoachDibujo.palitos(&c, CoachTrazo.Dibujo(puntos: q), grueso: 3) }
        }
    }
}

/// El video del coach, si está en la app. Trae su propia voz y avisa al terminar.
private struct CoachVideo: UIViewRepresentable {
    let url: URL, mudo: Bool, alTerminar: () -> Void
    final class Lienzo: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var capa: AVPlayerLayer { layer as! AVPlayerLayer }
        var avisos: [NSObjectProtocol] = []
    }
    func makeUIView(context: Context) -> Lienzo {
        let v = Lienzo(), a = AVPlayerItem(url: url), p = AVPlayer(playerItem: a), fin = alTerminar
        v.capa.videoGravity = .resizeAspect
        v.capa.player = p
        p.isMuted = mudo
        for n in [Notification.Name.AVPlayerItemDidPlayToEndTime, .AVPlayerItemFailedToPlayToEndTime] {
            v.avisos.append(NotificationCenter.default.addObserver(forName: n, object: a, queue: .main) { _ in fin() })
        }
        p.play()
        return v
    }
    func updateUIView(_ v: Lienzo, context: Context) {}
    static func dismantleUIView(_ v: Lienzo, coordinator: ()) {
        v.avisos.forEach { NotificationCenter.default.removeObserver($0) }
        v.capa.player?.pause(); v.capa.player = nil
    }
}

/// La tapa de privacidad, con la misma cuenta que el escaneo (EscaneoReglas.tapada).
private struct CoachVigia: ViewModifier {
    @Binding var tapada: Bool
    @Environment(\.scenePhase) private var fase
    private func cuenta(_ f: ScenePhase) -> Bool {
        EscaneoReglas.tapada(ventanaAlFrente: f == .active, appAlFrente: UIApplication.shared.applicationState == .active,
                             ventanas: UIApplication.shared.connectedScenes.filter { $0.session.role == .windowApplication }.count, grabando: UIScreen.main.isCaptured)
    }
    func body(content: Content) -> some View {
        content
            .onAppear { tapada = cuenta(fase) }
            .onChange(of: fase) { _, f in tapada = f != .active || cuenta(f) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = cuenta(fase) }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = cuenta(fase) }
    }
}
