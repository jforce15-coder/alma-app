import SwiftUI

/// El Mapa del Coordinador (Hub Decisión 079; Juan eligió «C · Carril» el 14-dic-2026, registro pjmxmayhmb134; 17-dic-2026:
/// «que se mire el coordinador como destello, que se mire cómo le manda información a uno de los buscadores o al navegador»),
/// con el diseño de Lo que pienso (Juan, 17-dic-2026: «el diseño de esta pantalla también va en línea con el diseño (Lo que
/// pienso): las burbujas flotando y el background de la pantalla de inicio de fondo»): sobre el cielo del inicio, velado,
/// burbujas de vidrio claro que flotan, cada una con el destello del agente a la izquierda y su chip de estado («EN CURSO»,
/// «TE ESPERA», «LISTO») a la derecha. Arriba el Coordinador con sus decisiones; debajo el Buscador (1), el Navegador (2) y
/// el Revisor (3), cada uno con las miniaturas de las páginas que abrió su pestaña (fotos de verdad; sin fotos, ningún
/// cuadro) y sus partes del plan. Los destellos viajan por los caminos con los datos reales del latido
/// (Los4MapaReglas.envios): naranja del Coordinador a cada uno, verde del Buscador al Navegador y azul del Navegador al
/// Revisor; uno coral de Alma (la roca oficial, RocaAlma) al Coordinador cuando le pasa lo privado (Hub Decisión 080).
/// Arriba de todo, si alguien necesita a Juan, la burbuja del aviso dice qué, el trámite, el monto y el sitio, y su botón
/// abre esa pestaña (Los4PantallaReglas.primero). Las reglas: js/alma-cuatro-mapa.js del Hub y Los4PantallaReglas.
/// Decisión 079 (docs/decisiones/079-mapa-del-coordinador.md, Hub)
struct Los4MapaVista: View {
    let vista: [String: Any]
    let esPad: Bool
    var abrir: (SesionesReglas.Rol) -> Void
    @ObservedObject private var agentes = SesionesAgentes.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var vuelos: [Vuelo] = []
    @State private var antes: [String: Any]?
    @State private var despues = ""   // el aviso que Juan dejó para después (su clave)

    struct Vuelo: Identifiable { let id = UUID(); let k: String; let desde: Date }
    private typealias M = Los4MapaReglas
    private typealias P = Los4PantallaReglas
    private static let dura: TimeInterval = 1.1
    private let filas: [SesionesReglas.Rol] = [.buscador, .navegador, .revisor]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                if let a = aviso { banda(a).transition(.move(edge: .top).combined(with: .opacity)) }
                Los4Estilo.seccion("El Coordinador")
                coordinador
                Los4Estilo.seccion("Sus pestañas").padding(.top, 4)
                ForEach(Array(filas.enumerated()), id: \.offset) { i, rol in burbuja(rol, i) }
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
            .frame(maxWidth: esPad ? 680 : .infinity)
            .frame(maxWidth: .infinity)
            // los caminos van detrás de las burbujas (se ven entre una y otra); los destellos, encima
            .backgroundPreferenceValue(PuntosLos4.self) { pts in GeometryReader { g in caminos(pts, g) } }
            .overlayPreferenceValue(PuntosLos4.self) { pts in GeometryReader { g in if !vuelos.isEmpty { destellos(pts, g) } } }
        }
        .animation(quieto ? nil : .spring(response: 0.4, dampingFraction: 0.86), value: aviso?.clave ?? "")
        .onAppear { antes = vista }
        .onChange(of: firma) { _, _ in recibir() }
    }

    // MARK: - Lo que cambia (para los destellos)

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

    // MARK: - Los caminos y los destellos (entre los destellos de cada burbuja)

    /// El camino de un destello: inicio, control y fin de una curva que sale por la izquierda de las burbujas.
    private func camino(_ k: String, _ p: [String: CGPoint]) -> (CGPoint, CGPoint, CGPoint)? {
        func curva(_ a: CGPoint?, _ b: CGPoint?, _ lado: CGFloat) -> (CGPoint, CGPoint, CGPoint)? {
            guard let a, let b else { return nil }
            return (a, CGPoint(x: min(a.x, b.x) - lado, y: (a.y + b.y) / 2), b)
        }
        switch k {
        case "a-c": return curva(p["alma"], p["coordinador"], 6)
        case "c-buscador": return curva(p["coordinador"], p["buscador"], 10)
        case "c-navegador": return curva(p["coordinador"], p["navegador"], 16)
        case "c-revisor": return curva(p["coordinador"], p["revisor"], 22)
        case "b-n": return curva(p["buscador"], p["navegador"], 8)
        case "n-r": return curva(p["navegador"], p["revisor"], 8)
        default: return nil
        }
    }
    private static func punto(_ c: (CGPoint, CGPoint, CGPoint), _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * c.0.x + 2 * u * t * c.1.x + t * t * c.2.x, y: u * u * c.0.y + 2 * u * t * c.1.y + t * t * c.2.y)
    }
    private func resueltos(_ pts: [String: Anchor<CGPoint>], _ g: GeometryProxy) -> [String: CGPoint] {
        var o: [String: CGPoint] = [:]
        for (k, a) in pts { o[k] = g[a] }
        return o
    }

    private func caminos(_ pts: [String: Anchor<CGPoint>], _ g: GeometryProxy) -> some View {
        let p = resueltos(pts, g)
        return Canvas { gc, _ in
            for (k, col) in [("a-c", Color.almaCoral), ("c-buscador", color(.coordinador)), ("c-navegador", color(.coordinador)),
                             ("c-revisor", color(.coordinador)), ("b-n", color(.buscador)), ("n-r", color(.navegador))] {
                guard let c = camino(k, p) else { continue }
                var path = Path(); path.move(to: c.0); path.addQuadCurve(to: c.2, control: c.1)
                gc.stroke(path, with: .color(col.opacity(0.45)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func destellos(_ pts: [String: Anchor<CGPoint>], _ g: GeometryProxy) -> some View {
        let p = resueltos(pts, g)
        return TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            Canvas { gc, _ in
                for v in vuelos {
                    let t = ctx.date.timeIntervalSince(v.desde) / Self.dura
                    guard t >= 0, t <= 1, let c = camino(v.k, p) else { continue }
                    let e = CGFloat(1 - pow(1 - t, 3))   // sale rápido y llega suave
                    let q = Self.punto(c, e)
                    let col = tono(v.k)
                    gc.drawLayer { l in
                        l.addFilter(.blur(radius: 6))
                        l.fill(Path(ellipseIn: CGRect(x: q.x - 11, y: q.y - 11, width: 22, height: 22)), with: .color(col.opacity(0.75)))
                    }
                    gc.fill(Path(ellipseIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8)), with: .color(.white))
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

    // MARK: - El aviso (lo que necesita a Juan)

    private var aviso: P.Aviso? {
        guard let a = P.primero(vista), a.clave != despues else { return nil }
        return a
    }

    private func banda(_ a: P.Aviso) -> some View {
        let quien = SesionesReglas.Rol(rawValue: a.rol) ?? .coordinador
        let destino = SesionesReglas.Rol(rawValue: a.destino) ?? quien
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ChispaCuatro(rol: quien, lado: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(quien.nombre) · \(a.titulo)").font(Los4Estilo.letra(15, .semibold))
                    if !a.detalle.isEmpty {
                        Text(a.detalle).font(Los4Estilo.letra(13, .medium)).foregroundStyle(Los4Estilo.suave).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button { abrir(destino) } label: {
                    Text(a.boton).font(Los4Estilo.letra(14, .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 40).background(Capsule().fill(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral))))
                }
                .accessibilityLabel(a.boton + " del " + destino.nombre)
                Button { despues = a.clave } label: {
                    Text("Después").font(Los4Estilo.letra(14, .medium)).foregroundStyle(Color.almaTinta)
                        .padding(.horizontal, 16).frame(height: 40).background(Capsule().fill(Color.almaTinta.opacity(0.08)))
                }
            }
        }
        .foregroundStyle(Color.almaTinta)
        .modifier(Burbuja(borde: Color.almaCoral.opacity(0.85)))
        .accessibilityElement(children: .contain)
    }

    // MARK: - El Coordinador

    private var coordinador: some View {
        let c = M.coord(vista)
        let dec = M.decisiones(vista, esPad: esPad)
        let a = M.agente(vista, "coordinador")
        let chip = c.piensa ? P.Chip(texto: "PENSANDO", tono: .curso) : c.quieto ? P.chip(a) : P.Chip(texto: "REPARTE", tono: .curso)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ChispaCuatro(rol: .coordinador, lado: 34)
                    .scaleEffect(c.piensa && !quieto ? 1.12 : 1)
                    .animation(quieto ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: c.piensa)
                    .anchorPreference(key: PuntosLos4.self, value: .center) { ["coordinador": $0] }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Coordinador").font(Los4Estilo.letra(15, .semibold))
                    Text(c.texto).font(Los4Estilo.letra(12.5, .medium)).foregroundStyle(Los4Estilo.suave).lineLimit(2)
                }
                Spacer(minLength: 4)
                ChipLos4(chip: chip)
            }
            if !dec.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(dec.enumerated()), id: \.offset) { _, d in
                        HStack(spacing: 6) {
                            if d.alma {
                                // lo que Alma les pasó: la roca oficial, de donde sale su destello
                                RocaAlma(diametro: 18, fija: true).frame(width: 18, height: 18)
                                    .anchorPreference(key: PuntosLos4.self, value: .center) { ["alma": $0] }
                                Text("De Alma · " + d.t)
                            } else {
                                Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Los4Estilo.suave)
                                Text(d.t)
                            }
                        }
                        .font(Los4Estilo.letra(12, .medium)).foregroundStyle(Color.almaTinta.opacity(0.8)).lineLimit(1)
                    }
                }
                .padding(.leading, 46)
            }
        }
        .foregroundStyle(Color.almaTinta)
        .modifier(Burbuja(borde: nil))
        .contentShape(Rectangle())
        .onTapGesture { abrir(.coordinador) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Coordinador: \(c.texto)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Uno de Los 4 con su pestaña

    private func burbuja(_ rol: SesionesReglas.Rol, _ i: Int) -> some View {
        let a = M.agente(vista, rol.rawValue)
        let partes = M.pantallas(vista, rol: rol.rawValue).filter { $0.e != .vacia }
        let deJuan = P.aviso(vista, rol: rol.rawValue) != nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ChispaCuatro(rol: rol, lado: 30)
                    .anchorPreference(key: PuntosLos4.self, value: .center) { [rol.rawValue: $0] }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(i + 1) · \(rol.nombre)").font(Los4Estilo.letra(15, .semibold))
                    Text(M.ahora(a)).font(Los4Estilo.letra(12.5, .medium)).foregroundStyle(Los4Estilo.suave).lineLimit(2)
                }
                Spacer(minLength: 4)
                ChipLos4(chip: P.chip(a))
            }
            if let tab = agentes.pestanas[rol] {
                MiniaturasLos4(tab: tab, color: color(rol), viva: (a?["estado"] as? String) == "trabajando" || (a?["corriendo"] as? Bool) == true,
                               cupo: P.fotosVisibles(esPad: esPad), alto: esPad ? 118 : 88)
            }
            if !partes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(partes.prefix(esPad ? 4 : 3).enumerated()), id: \.offset) { _, p in parte(p, rol) }
                }
            }
        }
        .foregroundStyle(Color.almaTinta)
        .modifier(Burbuja(borde: deJuan ? Color.almaCoral.opacity(0.8) : nil))
        .contentShape(Rectangle())
        .onTapGesture { abrir(rol) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rol.nombre): \(M.ahora(a))")
        .accessibilityAddTraits(.isButton)
    }

    private func parte(_ p: M.Pantalla, _ rol: SesionesReglas.Rol) -> some View {
        HStack(spacing: 8) {
            Group {
                switch p.e {
                case .listo: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.32))
                case .toca: Image(systemName: "hand.raised.fill").foregroundStyle(Color.almaCoral)
                case .trabaja: PiezaLos4(rol: rol, tam: .pequeno, estado: .trabaja)
                case .cola: PiezaLos4(rol: rol, tam: .pequeno, estado: .enCola)
                default: Circle().stroke(Color.almaTinta.opacity(0.4), lineWidth: 1.2).frame(width: 9, height: 9)
                }
            }
            .font(.system(size: 12)).frame(width: 16, height: 16)
            Text(p.titulo).font(Los4Estilo.letra(12.5, p.e == .trabaja || p.e == .toca ? .semibold : .medium))
                .foregroundStyle(Color.almaTinta.opacity(p.e == .listo ? 0.6 : 0.9)).lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    /// Su color (para teñir sus caminos); a él se lo dibuja con PiezaLos4 (Hub Decisión 136).
    private func color(_ rol: SesionesReglas.Rol) -> Color { rol.color }
}

/// Dónde está el destello de cada uno (y la roca de Alma): para dibujar los caminos y que los destellos viajen entre ellos.
struct PuntosLos4: PreferenceKey {
    static var defaultValue: [String: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [String: Anchor<CGPoint>], nextValue: () -> [String: Anchor<CGPoint>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Las miniaturas de una pestaña: la foto de sus últimas páginas (PestanaAgente.fotos), de la más nueva a la más vieja,
/// con su sitio abajo. La primera lleva el color del agente si está trabajando. Sin fotos no se dibuja nada (Juan: «si no
/// está en uso algún navegador… quitar el cuadro»).
struct MiniaturasLos4: View {
    @ObservedObject var tab: PestanaAgente
    let color: Color
    let viva: Bool
    let cupo: Int
    let alto: CGFloat
    var body: some View {
        let fotos = Array(tab.fotos.prefix(cupo))
        if !fotos.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(fotos.enumerated()), id: \.element.id) { k, f in
                    VStack(alignment: .leading, spacing: 4) {
                        Image(uiImage: f.imagen).resizable().aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity).frame(height: alto, alignment: .top).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(k == 0 && viva ? color : Color.white.opacity(0.9), lineWidth: k == 0 && viva ? 2 : 1))
                            .shadow(color: Color.black.opacity(0.12), radius: 6, y: 3)
                        Text(f.sitio).font(Los4Estilo.letra(10, .semibold)).foregroundStyle(Los4Estilo.suave).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Página de " + f.sitio)
                }
                // los lugares libres no se dibujan: solo guardan el ancho para que las fotos no se estiren
                ForEach(fotos.count..<cupo, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
        }
    }
}

/// El chip de estado de una burbuja (como «EN CURSO» y «LISTO» de Lo que pienso).
struct ChipLos4: View {
    let chip: Los4PantallaReglas.Chip
    var body: some View {
        Text(chip.texto).font(Los4Estilo.letra(10, .semibold)).kerning(1.2).foregroundStyle(ChipLos4.letra(chip.tono))
            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(ChipLos4.fondo(chip.tono)))
            .fixedSize()
            .accessibilityLabel(chip.texto.capitalized)
    }
}

extension ChipLos4 {
    /// Los tonos de Lo que pienso: en curso durazno, te espera coral suave, listo y libre arena.
    static func fondo(_ t: Los4PantallaReglas.Tono) -> Color {
        switch t {
        case .curso: return Color(red: 0xF7 / 255, green: 0xE3 / 255, blue: 0xD4 / 255)
        case .espera: return Color(red: 0xF2 / 255, green: 0xDA / 255, blue: 0xD5 / 255)
        case .listo, .quieto: return Color(red: 0xEF / 255, green: 0xEA / 255, blue: 0xE4 / 255)
        }
    }
    static func letra(_ t: Los4PantallaReglas.Tono) -> Color {
        switch t {
        case .curso: return Color(red: 0x9A / 255, green: 0x4A / 255, blue: 0x22 / 255)
        case .espera: return Color(red: 0x9E / 255, green: 0x33 / 255, blue: 0x26 / 255)
        case .listo, .quieto: return Color(red: 0x55 / 255, green: 0x52 / 255, blue: 0x4F / 255)
        }
    }
}

/// La burbuja de vidrio claro de Lo que pienso: flota sobre el cielo velado (sombra suave, filo de luz).
struct Burbuja: ViewModifier {
    let borde: Color?
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(red: 0xFA / 255, green: 0xF8 / 255, blue: 0xF6 / 255).opacity(0.82)))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(borde ?? Color.white.opacity(0.7), lineWidth: borde == nil ? 0.5 : 2))
            .shadow(color: Color(red: 0.2, green: 0.12, blue: 0.12).opacity(0.28), radius: 20, y: 12)
            .environment(\.colorScheme, .light)
    }
}

/// La letra y las etiquetas de Lo que pienso (Montserrat; los títulos en la serif del tema).
enum Los4Estilo {
    static let suave = Color(red: 0x6F / 255, green: 0x68 / 255, blue: 0x67 / 255)
    static func letra(_ tam: CGFloat, _ peso: Font.Weight = .regular) -> Font { Font.custom(TemaReglas.sans, size: tam).weight(peso) }
    static func titulo(_ tam: CGFloat) -> Font { Font.custom(TemaReglas.serif, size: tam).weight(.medium) }
    /// «EN PROCESO», «CON RESULTADO»: mayúsculas espaciadas, claras sobre el cielo.
    static func seccion(_ t: String) -> some View {
        Text(t.uppercased()).font(letra(10.5, .semibold)).kerning(2).foregroundStyle(Color.white.opacity(0.88))
            .padding(.leading, 6).accessibilityAddTraits(.isHeader)
    }
}
