import SwiftUI

/// El Mapa del Coordinador (Hub Decisión 079; Juan eligió «C · Carril» el 14-dic-2026, registro pjmxmayhmb134; 17-dic-2026:
/// «que se mire el coordinador como destello, que se mire cómo le manda información a uno de los buscadores o al navegador»):
/// arriba el Coordinador como destello naranja que flota con sus decisiones; debajo tres filas (1 Buscador, 2 Navegador,
/// 3 Revisor) de 4 pantallas cada una. Los destellos viajan por los caminos con los datos reales del latido
/// (Los4MapaReglas.envios): naranja del Coordinador a cada fila, verde del Buscador al Navegador y azul del
/// Navegador al Revisor; uno coral de Alma al Coordinador cuando le pasa lo privado (Hub Decisión 080). Un toque abre esa
/// pantalla en grande; si Los 4 necesitan a Juan, arriba sale la banda con «Ir a esa pantalla». Las reglas son las de
/// js/alma-cuatro-mapa.js del Hub. Decisión 079 (docs/decisiones/079-mapa-del-coordinador.md, Hub)
struct Los4MapaVista: View {
    let vista: [String: Any]
    let esPad: Bool
    var abrir: (SesionesReglas.Rol) -> Void
    @ObservedObject private var agentes = SesionesAgentes.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var vuelos: [Vuelo] = []
    @State private var antes: [String: Any]?
    @State private var despues = ""   // la frase de la banda que Juan dejó para después

    struct Vuelo: Identifiable { let id = UUID(); let k: String; let desde: Date }
    private typealias M = Los4MapaReglas
    private static let dura: TimeInterval = 1.1
    private let filas: [SesionesReglas.Rol] = [.buscador, .navegador, .revisor]

    /// Dónde va cada cosa (un solo cálculo para dibujar y para los destellos).
    private struct Lugares {
        let w: CGFloat, h: CGFloat, arriba: CGFloat, fila: CGFloat
        init(_ s: CGSize, esPad: Bool) {
            w = s.width; h = s.height; arriba = esPad ? 170 : 132
            fila = max(110, (s.height - arriba - 8) / 3)
        }
        var gx: CGFloat { 26 }
        var coord: CGPoint { CGPoint(x: w / 2, y: 40) }
        var alma: CGPoint { CGPoint(x: 30, y: 22) }
        func chispa(_ i: Int) -> CGPoint { CGPoint(x: gx, y: arriba + fila * CGFloat(i) + 16) }
        func arribaDe(_ i: Int) -> CGFloat { arriba + fila * CGFloat(i) }
        /// El camino de un destello: inicio, control y fin de una curva.
        func camino(_ k: String) -> (CGPoint, CGPoint, CGPoint)? {
            let c = CGPoint(x: coord.x, y: coord.y + 22)
            switch k {
            case "a-c": return (alma, CGPoint(x: (alma.x + c.x) / 2, y: alma.y), CGPoint(x: coord.x - 26, y: coord.y))
            case "c-buscador": return (c, CGPoint(x: gx, y: c.y), chispa(0))
            case "c-navegador": return (c, CGPoint(x: gx + 20, y: c.y + 40), chispa(1))
            case "c-revisor": return (c, CGPoint(x: gx + 40, y: c.y + 80), chispa(2))
            case "b-n": let a = chispa(0), b = chispa(1); return (a, CGPoint(x: a.x - 14, y: (a.y + b.y) / 2), b)
            case "n-r": let a = chispa(1), b = chispa(2); return (a, CGPoint(x: a.x - 14, y: (a.y + b.y) / 2), b)
            default: return nil
            }
        }
        static func punto(_ c: (CGPoint, CGPoint, CGPoint), _ t: CGFloat) -> CGPoint {
            let u = 1 - t
            return CGPoint(x: u * u * c.0.x + 2 * u * t * c.1.x + t * t * c.2.x, y: u * u * c.0.y + 2 * u * t * c.1.y + t * t * c.2.y)
        }
    }

    var body: some View {
        GeometryReader { g in
            let L = Lugares(g.size, esPad: esPad)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.55))
                caminos(L)
                coordinador(L)
                ForEach(Array(filas.enumerated()), id: \.offset) { i, rol in fila(rol, i, L) }
                if !vuelos.isEmpty { destellos(L) }
                banda.padding(10)
            }
        }
        .environment(\.colorScheme, .light)
        .onAppear { antes = vista }
        .onChange(of: firma) { _, _ in recibir() }
    }

    /// Lo que cambia en el mapa (para saber cuándo mirar si hay destellos nuevos).
    private var firma: String {
        guard let m = M.mapa(vista) else { return "" }
        let o: [String: Any] = ["p": m["pedido"] as? String ?? "", "a": (m["alma"] as? [Any])?.count ?? 0, "x": m["partes"] as? [Any] ?? []]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) else { return "" }
        return String(decoding: d, as: UTF8.self)
    }

    private func recibir() {
        let nuevos = M.envios(antes: antes, ahora: vista)
        antes = vista
        guard !quieto, !nuevos.isEmpty else { return }
        let t0 = Date()
        vuelos += nuevos.enumerated().map { i, e in Vuelo(k: e.k, desde: t0.addingTimeInterval(Double(i) * 0.28)) }
        let fin = Self.dura + Double(nuevos.count) * 0.28 + 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + fin) {
            vuelos.removeAll { Date().timeIntervalSince($0.desde) > Self.dura }
        }
    }

    // MARK: - Los caminos y los destellos

    private func caminos(_ L: Lugares) -> some View {
        Canvas { gc, _ in
            for (k, col) in [("a-c", Color.almaCoral), ("c-buscador", color(.coordinador)), ("c-navegador", color(.coordinador)),
                             ("c-revisor", color(.coordinador)), ("b-n", color(.buscador)), ("n-r", color(.navegador))] {
                guard let c = L.camino(k) else { continue }
                var p = Path(); p.move(to: c.0); p.addQuadCurve(to: c.2, control: c.1)
                gc.stroke(p, with: .color(col.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func destellos(_ L: Lugares) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            Canvas { gc, _ in
                for v in vuelos {
                    let t = ctx.date.timeIntervalSince(v.desde) / Self.dura
                    guard t >= 0, t <= 1, let c = L.camino(v.k) else { continue }
                    let e = CGFloat(1 - pow(1 - t, 3))   // sale rápido y llega suave
                    let p = Lugares.punto(c, e)
                    let col = tono(v.k)
                    gc.drawLayer { l in
                        l.addFilter(.blur(radius: 6))
                        l.fill(Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)), with: .color(col.opacity(0.75)))
                    }
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func tono(_ k: String) -> Color {
        switch k {
        case "a-c": return .almaCoral
        case "b-n": return color(.buscador)
        case "n-r": return color(.navegador)
        default: return color(.coordinador)
        }
    }

    // MARK: - El Coordinador (arriba)

    private func coordinador(_ L: Lugares) -> some View {
        let c = M.coord(vista)
        let dec = M.decisiones(vista, esPad: esPad)
        return ZStack(alignment: .topLeading) {
            Text("Alma").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.almaTinta.opacity(0.75))
                .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Color.almaCoral.opacity(0.18)))
                .position(L.alma)
            VStack(spacing: 4) {
                ChispaCuatro(rol: .coordinador, lado: esPad ? 56 : 44)
                    .scaleEffect(c.piensa && !quieto ? 1.12 : 1)
                    .animation(quieto ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: c.piensa)
                Text("Coordinador").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.almaTinta)
                Text(c.texto).font(.system(size: 13)).foregroundStyle(Color.almaTinta.opacity(0.75)).lineLimit(1)
                ForEach(Array(dec.enumerated()), id: \.offset) { _, d in
                    Text((d.alma ? "De Alma · " : "→ ") + d.t).font(.system(size: 12)).lineLimit(1)
                        .foregroundStyle(Color.almaTinta.opacity(0.7))
                }
            }
            .frame(width: max(160, min(L.w - 120, 520)))
            .position(x: L.coord.x, y: L.coord.y + (esPad ? 52 : 36))
            .contentShape(Rectangle())
            .onTapGesture { abrir(.coordinador) }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Coordinador: \(c.texto)")
            .accessibilityAddTraits(.isButton)
        }
        .frame(width: L.w, height: L.arriba)
    }

    // MARK: - Una fila de 4 pantallas

    private func fila(_ rol: SesionesReglas.Rol, _ i: Int, _ L: Lugares) -> some View {
        let a = M.agente(vista, rol.rawValue)
        let ps = M.pantallas(vista, rol: rol.rawValue)
        let viva = ps.firstIndex { $0.e == .trabaja }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ChispaCuatro(rol: rol, lado: 22)
                Text("\(i + 1) · \(rol.nombre)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaTinta)
                Text(M.ahora(a)).font(.system(size: 12)).foregroundStyle(Color.almaTinta.opacity(0.7)).lineLimit(1)
            }
            .padding(.leading, L.gx - 11)
            HStack(spacing: 8) {
                ForEach(Array(ps.enumerated()), id: \.offset) { k, p in
                    mini(p, rol, viva: k == viva).onTapGesture { abrir(rol) }
                }
            }
            .padding(.leading, L.gx + 20).padding(.trailing, 12)
        }
        .frame(width: L.w, height: L.fila - 6, alignment: .topLeading)
        .offset(y: L.arribaDe(i) + 2)
    }

    @ViewBuilder
    private func mini(_ p: M.Pantalla, _ rol: SesionesReglas.Rol, viva: Bool) -> some View {
        let borde: Color = p.e == .toca ? .almaCoral : p.e == .trabaja ? color(rol) : Color.almaTinta.opacity(p.e == .vacia ? 0.12 : 0.22)
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(p.e == .vacia ? 0.35 : 0.92))
            if viva, let tab = agentes.pestana(rol) {
                PestanaViva(tab: tab, lugar: .tarjeta).allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if p.e != .vacia {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if p.e == .listo { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.32)) }
                        if p.e == .toca { Image(systemName: "hand.raised.fill").foregroundStyle(Color.almaCoral) }
                        Text(p.sitio).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                    }
                    .font(.system(size: 10))
                    Text(p.titulo).font(.system(size: 11)).lineLimit(viva ? 1 : 3)
                }
                .foregroundStyle(Color.almaTinta)
                .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                .background(viva ? Color.white.opacity(0.94) : Color.clear)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(borde, style: StrokeStyle(lineWidth: p.e == .trabaja || p.e == .toca ? 2 : 1, dash: p.e == .cola || p.e == .vacia ? [4, 4] : [])))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.e == .vacia ? "\(rol.nombre): pantalla libre" : "\(rol.nombre): \(p.titulo)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - La banda «te toca a ti»

    /// Quién necesita a Juan primero y su frase (nil si nadie, o si Juan dejó esa misma frase para después).
    private var necesita: (rol: SesionesReglas.Rol, frase: String)? {
        let todos: [SesionesReglas.Rol] = [.coordinador] + filas
        for r in todos {
            let f = M.necesita(M.agente(vista, r.rawValue))
            if !f.isEmpty { return f == despues ? nil : (rol: r, frase: f) }
        }
        return nil
    }

    @ViewBuilder
    private var banda: some View {
        if let n = necesita {
            let quien = n.rol, frase = n.frase
            VStack(alignment: .leading, spacing: 8) {
                Text("\(quien.nombre) · \(frase)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.almaTinta)
                HStack(spacing: 10) {
                    Button("Ir a esa pantalla") { abrir(quien) }
                        .buttonStyle(.borderedProminent).tint(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral)))
                    Button("Después") { despues = frase }.buttonStyle(.bordered).tint(Color.almaTinta)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.97)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.almaCoral.opacity(0.8), lineWidth: 2))
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func color(_ rol: SesionesReglas.Rol) -> Color {
        let h = rol.colorHex
        return Color(red: Double((h >> 16) & 0xFF) / 255, green: Double((h >> 8) & 0xFF) / 255, blue: Double(h & 0xFF) / 255)
    }
}
