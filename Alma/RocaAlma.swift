import SwiftUI

/// UNA SOLA ROCA (Juan, 16-nov y 26-nov-2026, Hub #1067): «que en todos lados donde usemos el botón roca se use exactamente
/// el mismo». Esta es la única piedra que dibuja la app: la gemela de la de la web (piedraHTML de js/sa-nav.js), con los
/// mismos números (Alma/RocaTokens.swift, que sale de ds/tokens/roca.json del Hub): el halo del atardecer (todo naranja con
/// Claudio) proporcional al diámetro, su anillo, el alabastro con su luz, el borde y, al centro, el logo ΛLMΛ (solo los dos ojos Λ si
/// mide menos de 120) cuando Alma está en reposo o el destello cuando hace algo (hablando, en llamada).
/// La usan la llamada (LlamadaVista), Health, el Modo Alice, el mapa de la Guía de camino y el portal. Ninguna otra
/// pantalla dibuja la suya (lo revisa el robot: solo este archivo y RocaTokens.swift tienen el degradado y los colores).
///
/// El pulso (RocaPulso): respira siempre; con la voz, la gelatina de la web (rebote suelto y un bamboleo corto en cada golpe
/// de voz). Capas separadas: el halo respira en su capa y la piedra en la suya; quien la cambie de tamaño o la mueva lo
/// hace por fuera, con su propio scaleEffect, sin pisar el pulso.
struct RocaAlma: View {
    var diametro: CGFloat
    /// Nivel de la voz (0…1): VozNativa.nivel. Sin llamada, 0.
    var nivel: CGFloat = 0
    /// En llamada respira hacia afuera; quieta, hacia adentro, como en la web.
    var enLlamada: Bool = false
    /// Hablar con Claudio (Hub #550): el halo todo naranja. false = el atardecer de Alma.
    var claudio: Bool = false
    /// El logo o el destello al centro. false: nada (el portal y el Modo Alice ponen lo suyo encima).
    var glifo: Bool = true
    /// Alma hace algo (destello) o está en reposo (logo). Sin decirlo: en llamada, hace algo.
    var haciendo: Bool? = nil
    /// El color que tiñe el brillo interno (el de una expresión: enojo rojo…; nil = su color de reposo). Es la única forma de
    /// cambiarlo: la roca no lleva otra luz adentro (Juan, 4-dic-2026). Cambia con un fundido (RocaTokens.luzFundido).
    var luzColor: UInt32? = nil
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var gelatina = RocaPulso.Gelatina()
    @State private var luz = RocaBrillo.Fundido()

    static func rgb(_ h: UInt32) -> Color { Color(red: Double((h >> 16) & 0xFF) / 255, green: Double((h >> 8) & 0xFF) / 255, blue: Double(h & 0xFF) / 255) }
    static func colores(_ p: [RocaTokens.Parada]) -> [Color] { p.map { rgb($0.color) } }
    static func paradas(_ p: [RocaTokens.Parada]) -> [Gradient.Stop] { p.map { .init(color: rgb($0.color), location: $0.en) } }
    /// El alabastro de la piedra (tokens: material.alabastro). Wearables lo usa de base para las fotos.
    static let alabastro: [Color] = colores(RocaTokens.alabastro)
    /// El halo: el atardecer del inicio (azul, lavanda, coral, durazno, malva) o el naranja de Claudio (tokens: halo.estados).
    static let atardecer: [Color] = colores(RocaTokens.haloAlma)
    static let naranja: [Color] = colores(RocaTokens.haloClaudio)

    private var halo: [Gradient.Stop] { RocaAlma.paradas(claudio ? RocaTokens.haloClaudio : RocaTokens.haloAlma) }
    private var hace: Bool { haciendo ?? enLlamada }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let _ = quieto ? gelatina.reiniciar() : gelatina.paso(t, nivel: Double(nivel))
            let G = gelatina, aplasta = RocaTokens.Gelatina.aplasta, colores = luz.ahora(t, quieto: quieto)
            // Un solo objeto (Juan, 4-dic-2026): halo de afuera, anillo, piedra, luz de adentro y cara (ojos, nariz, M o
            // accesorio) crecen, se achican, se estiran y se aplastan juntos, como en la web (todo va en el transform de la
            // roca). El halo solo cambia aparte su brillo (respira y sube con la voz), nunca su tamaño ni su forma.
            ZStack {
                brillo
                    .opacity(min(1.5, RocaPulso.halo(t, nivel: Double(nivel), quieto: quieto) + G.v * RocaTokens.Gelatina.haloVoz))
                piedra(colores)
            }
            .scaleEffect(RocaPulso.respira(t, enLlamada: enLlamada, quieto: quieto) * (1 + G.v))
            // el bamboleo: se estira en un ángulo al azar en cada golpe de voz (como la web)
            .rotationEffect(.radians(G.angulo))
            .scaleEffect(x: 1 + G.w, y: 1 - G.w * aplasta)
            .rotationEffect(.radians(-G.angulo))
        }
        .animation(quieto ? nil : .easeInOut(duration: 0.6), value: claudio)
        .onAppear { luz.fija(luzColor) }
        .onChange(of: luzColor) { _, c in luz.cambia(a: c, t: Date().timeIntervalSinceReferenceDate, quieto: quieto) }
        .frame(width: diametro, height: diametro)
        .accessibilityHidden(true)
    }

    /// El halo: un círculo con el degradado que sale RocaTokens.brilloAfuera × d de la piedra, con la misma máscara que la web.
    private var brillo: some View {
        let R = diametro * (0.5 + CGFloat(RocaTokens.brilloAfuera))
        let mascara = RocaTokens.brilloParadas.map { p in
            Gradient.Stop(color: .black.opacity(p.alfa), location: max(0, min(1, (R - CGFloat(p.desdeBorde) * diametro) / R)))
        }.sorted { $0.location < $1.location }
        return Circle()
            .fill(LinearGradient(stops: halo, startPoint: .top, endPoint: .bottom))
            .frame(width: 2 * R, height: 2 * R)
            .mask(RadialGradient(stops: mascara, center: .center, startRadius: 0, endRadius: R))
    }

    /// EL BRILLO INTERNO (uno solo; Juan, 4-dic-2026): la luz de adentro, blanco cálido con tono melocotón y suave
    /// (RocaTokens.luzNucleo, luzTinte y luzFuerza). Ninguna otra capa pinta luz dentro de la piedra: una expresión solo lo
    /// tiñe con luzColor (RocaBrillo). Lo revisa el robot («Probar una sola roca»).
    private func brilloInterno(_ c: [UInt32]) -> some View {
        let F = RocaTokens.luzFuerza
        return Circle()
            .fill(RadialGradient(stops: [.init(color: RocaAlma.rgb(c[0]).opacity(0.55 * F), location: 0),
                                         .init(color: RocaAlma.rgb(c[4]).opacity(0.3 * F), location: 0.5),
                                         .init(color: RocaAlma.rgb(c[5]).opacity(0), location: 1)],
                                 center: UnitPoint(x: 0.42, y: 0.36), startRadius: 0, endRadius: diametro * 0.5))
    }

    /// La piedra: anillo del halo, alabastro, su brillo interno, el borde y el logo o el destello (las capas de piedraHTML en la web).
    private func piedra(_ colores: [UInt32]) -> some View {
        let banda = max(RocaTokens.anilloBandaMin, diametro * CGFloat(RocaTokens.anilloBanda))
        let S = RocaTokens.sombraLejos, sombra = RocaAlma.rgb(RocaTokens.sombraColor)
        return ZStack {
            Circle()
                .strokeBorder(LinearGradient(stops: halo, startPoint: .top, endPoint: .bottom), lineWidth: banda)
                .frame(width: diametro + 2 * banda, height: diametro + 2 * banda)
            Circle()
                .fill(RadialGradient(stops: RocaAlma.paradas(RocaTokens.alabastro), center: UnitPoint(x: RocaTokens.alabastroCentro.x, y: RocaTokens.alabastroCentro.y), startRadius: 0, endRadius: diametro * 0.62))
                .shadow(color: sombra.opacity(S.alfa), radius: diametro * CGFloat(S.blur) / 2, y: diametro * CGFloat(S.y))
            brilloInterno(colores)
            Circle()   // el borde: brillo arriba a la izquierda, sombra suave abajo
                .fill(RadialGradient(stops: RocaTokens.bordeBrillo.map { .init(color: .white.opacity($0.alfa), location: $0.en) } +
                                            RocaTokens.bordeSombra.map { .init(color: .black.opacity($0.alfa), location: $0.en) },
                                     center: UnitPoint(x: RocaTokens.bordeCentro.x, y: RocaTokens.bordeCentro.y), startRadius: 0, endRadius: diametro * 0.72))
            if glifo {
                ZStack {
                    LogoAlma(diametro: diametro).opacity(hace ? 0 : 1).scaleEffect(hace ? 0.85 : 1)
                    DestelloRoca(diametro: diametro).opacity(hace ? 1 : 0).scaleEffect(hace ? 1 : 0.8)
                }
                .animation(quieto ? nil : .easeInOut(duration: 0.35), value: hace)
            }
        }
        .frame(width: diametro, height: diametro)
    }
}

/// El logo de Alma grabado en la piedra: ΛLMΛ en la de 120 o más, en la más chica solo los dos ojos Λ, sin nariz (RocaTokens.logo).
/// El trazo nunca baja de RocaTokens.logoTrazoMin.
struct LogoAlma: View {
    var diametro: CGFloat
    var body: some View {
        let grande = diametro >= RocaTokens.logoGrandeDesde, chico = diametro <= RocaTokens.monogramaChicoHasta
        let g = grande ? RocaTokens.logoCompleto : RocaTokens.monograma
        let ancho = diametro * (chico && !grande ? CGFloat(RocaTokens.monogramaAnchoChico) : g.ancho)
        GlifoVista(g: g, ancho: ancho, color: RocaAlma.rgb(chico ? RocaTokens.logoColorChico : RocaTokens.logoColor))
            .shadow(color: .white.opacity(0.85), radius: 0, y: chico ? 0.5 : 1)
            .shadow(color: Color(red: 80 / 255, green: 70 / 255, blue: 60 / 255).opacity(chico ? 0 : 0.30), radius: 0, y: -0.8)
    }
}

/// El destello al centro de la piedra (cuando Alma hace algo).
struct DestelloRoca: View {
    var diametro: CGFloat
    var body: some View {
        let lado = diametro * CGFloat(diametro <= RocaTokens.monogramaChicoHasta ? RocaTokens.destelloChico : Double(RocaTokens.destello.ancho))
        Destello()
            .fill(RocaAlma.rgb(RocaTokens.destelloColor))
            .frame(width: lado, height: lado)
            .shadow(color: .white.opacity(0.8), radius: 0, y: 1)
            .shadow(color: Color(red: 80 / 255, green: 70 / 255, blue: 60 / 255).opacity(0.32), radius: 0, y: -0.8)
    }
}

/// Un glifo de los tokens (logo o monograma) en trazo, recortado por su caja como en la web.
struct GlifoVista: View {
    let g: Glifo
    let ancho: CGFloat
    var color: Color
    var body: some View {
        let s = ancho / g.caja.width, alto = g.caja.height * s
        GlifoForma(g: g)
            .stroke(color, style: StrokeStyle(lineWidth: max(RocaTokens.logoTrazoMin, g.trazo * s), lineCap: .butt, lineJoin: .miter, miterLimit: 12))
            .frame(width: ancho, height: alto)
            .mask(alignment: .topLeading) {
                if let r = g.recorte {
                    Rectangle().frame(width: r.width * s, height: r.height * s).offset(x: (r.minX - g.caja.minX) * s, y: (r.minY - g.caja.minY) * s)
                } else { Rectangle() }
            }
    }
}

/// El trazo de un glifo de los tokens, de su caja SVG al rectángulo de la vista.
struct GlifoForma: Shape {
    let g: Glifo
    func path(in r: CGRect) -> Path {
        let s = min(r.width / g.caja.width, r.height / g.caja.height)
        let ox = r.midX - g.caja.midX * s, oy = r.midY - g.caja.midY * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        var c = Path()
        for k in g.comandos {
            switch k {
            case let .m(x, y): c.move(to: p(x, y))
            case let .l(x, y): c.addLine(to: p(x, y))
            case let .c(x1, y1, x2, y2, x, y): c.addCurve(to: p(x, y), control1: p(x1, y1), control2: p(x2, y2))
            case .z: c.closeSubpath()
            }
        }
        return c
    }
}

/// El destello de Alma (el mismo trazo de la web: ROCA.destello, en una caja de 24). También es el ✦ de «lo hizo Alma».
struct Destello: Shape {
    func path(in r: CGRect) -> Path {
        let lado = min(r.width, r.height)
        return GlifoForma(g: RocaTokens.destello).path(in: CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado))
    }
}
