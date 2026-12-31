import SwiftUI

/// UNA SOLA ROCA (Juan, 16-nov y 26-nov-2026, Hub #1067): «que en todos lados donde usemos el botón roca se use exactamente
/// el mismo». Esta es la única piedra que dibuja la app: la gemela de la de la web (piedraHTML de js/sa-nav.js), con los
/// mismos números (Alma/RocaTokens.swift, que sale de ds/tokens/roca.json del Hub): el halo del atardecer (todo naranja con
/// Claudio) proporcional al diámetro, su anillo, el alabastro con su luz, el borde y su cara: los dos ojos redondos de la roca
/// del inicio (OjosAlma; Una sola cara, Juan 17-dic-2026), siempre: la roca nunca se vuelve destello, tampoco al hablar o en llamada (Juan, 4-dic-2026: «Ese icono
/// de sparkle ya no lo vamos a tener ahí… la única vez… estado 2… como una X… iniciar la llamada no debe interrumpir lo que
/// se está mostrando»). El destello solo es la X del estado 2 del menú de la roca (en la web) y la marca ✦ «lo hizo Alma».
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
    /// La cara (los ojos redondos de OjosAlma). false: lisa, como la roca del inicio cuando Alma se fue (el portal y el Modo
    /// Alice ponen lo suyo encima).
    var glifo: Bool = true
    /// El color que tiñe el brillo interno (el de una expresión: enojo rojo…; nil = su color de reposo). Es la única forma de
    /// cambiarlo: la roca no lleva otra luz adentro (Juan, 4-dic-2026). Cambia con un fundido (RocaTokens.luzFundido).
    var luzColor: UInt32? = nil
    /// Quieta y sin reloj de animación: la isla del iPhone con la app cerrada (Actividades en vivo, IslaAlma) no corre bucles
    /// propios. Es la misma roca, en reposo.
    var fija: Bool = false
    /// Alma expandida (Decisión 227 del Hub; AlmaExpandida.swift): cuánto ha crecido (0…1), cuánto miden sus ojos frente a su
    /// tamaño en la piedra y cuánto se corren (en diámetros). Con 0, 1 y 0 es la roca de siempre.
    var crece: CGFloat = 0
    var ojosEscala: CGFloat = 1
    var ojosSube: CGFloat = 0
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

    var body: some View {
        Group {
            if fija {
                roca(0, G: gelatina, colores: luz.ahora(0, quieto: true), quieto: true)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    let _ = quieto ? gelatina.reiniciar() : gelatina.paso(t, nivel: Double(nivel))
                    roca(t, G: gelatina, colores: luz.ahora(t, quieto: quieto), quieto: quieto)
                }
            }
        }
        .animation(quieto ? nil : .easeInOut(duration: 0.6), value: claudio)
        .onAppear { luz.fija(luzColor) }
        .onChange(of: luzColor) { _, c in luz.cambia(a: c, t: Date().timeIntervalSinceReferenceDate, quieto: quieto) }
        .frame(width: diametro, height: diametro)
        .accessibilityHidden(true)
    }

    /// Un solo objeto (Juan, 4-dic-2026): halo de afuera, anillo, piedra, luz de adentro y cara (ojos, nariz, M o accesorio)
    /// crecen, se achican, se estiran y se aplastan juntos, como en la web (todo va en el transform de la roca). El halo solo
    /// cambia aparte su brillo (respira y sube con la voz), nunca su tamaño ni su forma.
    private func roca(_ t: Double, G: RocaPulso.Gelatina, colores: [UInt32], quieto: Bool) -> some View {
        let aplasta = RocaTokens.Gelatina.aplasta
        return ZStack {
            // Al crecer se apaga antes de que nazca el brillo del borde: nunca los dos, ni una máscara del tamaño de la pantalla.
            if haloCrece > 0.01 {
                brillo
                    .opacity(min(1.5, RocaPulso.halo(t, nivel: Double(nivel), quieto: quieto) + G.v * RocaTokens.Gelatina.haloVoz) * haloCrece)
            }
            piedra(colores, t: t, quieto: quieto)
        }
        .scaleEffect(1 + (RocaPulso.respira(t, enLlamada: enLlamada, quieto: quieto) * (1 + G.v) - 1) * (1 - Double(crece) * 0.8))
        // el bamboleo: se estira en un ángulo al azar en cada golpe de voz (como la web)
        .rotationEffect(.radians(G.angulo))
        .scaleEffect(x: 1 + G.w, y: 1 - G.w * aplasta)
        .rotationEffect(.radians(-G.angulo))
    }

    private var haloCrece: Double { crece <= 0 ? 1 : max(0, 1 - Double(crece) * 2) }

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
    private func piedra(_ colores: [UInt32], t: Double, quieto: Bool) -> some View {
        let banda = max(RocaTokens.anilloBandaMin, diametro * CGFloat(RocaTokens.anilloBanda))
        let S = RocaTokens.sombraLejos, sombra = RocaAlma.rgb(RocaTokens.sombraColor)
        return ZStack {
            if haloCrece > 0.01 {
                Circle()
                    .strokeBorder(LinearGradient(stops: halo, startPoint: .top, endPoint: .bottom), lineWidth: banda)
                    .frame(width: diametro + 2 * banda, height: diametro + 2 * banda)
                    .opacity(haloCrece)
            }
            Circle()
                .fill(RadialGradient(stops: RocaAlma.paradas(RocaTokens.alabastro), center: UnitPoint(x: RocaTokens.alabastroCentro.x, y: RocaTokens.alabastroCentro.y), startRadius: 0, endRadius: diametro * 0.62))
                .shadow(color: sombra.opacity(S.alfa * haloCrece), radius: haloCrece > 0.01 ? diametro * CGFloat(S.blur) / 2 : 0, y: diametro * CGFloat(S.y))
            brilloInterno(colores)
            Circle()   // el borde: brillo arriba a la izquierda, sombra suave abajo
                .fill(RadialGradient(stops: RocaTokens.bordeBrillo.map { .init(color: .white.opacity($0.alfa), location: $0.en) } +
                                            RocaTokens.bordeSombra.map { .init(color: .black.opacity($0.alfa), location: $0.en) },
                                     center: UnitPoint(x: RocaTokens.bordeCentro.x, y: RocaTokens.bordeCentro.y), startRadius: 0, endRadius: diametro * 0.72))
            // La cara sigue (Juan, 4-dic-2026): se queda también al llamar y al hablar; nunca se cambia por el destello. Es la
            // del inicio (Juan, 17-dic-2026: «Tenemos que siempre usar el oficial»): los ojos redondos, nunca las Λ ni el logo.
            if glifo { OjosAlma(diametro: diametro * ojosEscala, t: t, quieto: quieto).offset(y: diametro * ojosSube) }
        }
        .frame(width: diametro, height: diametro)
    }
}

/// El brillo del borde de Alma expandida (Decisión 227 del Hub): el halo oficial, pero por dentro de la pantalla. El mismo
/// degradado, enmascarado; solo cambia su opacidad. Respira y sigue la frase, no cada sílaba (menos de 3 destellos por segundo).
struct BordeAlma: View {
    var claudio: Bool, ancho: CGFloat, luz: Double, voz: Double, nivel: CGFloat
    @Environment(\.accessibilityReduceMotion) private var quieto
    private static let paradas: [Gradient.Stop] = [.init(color: .black, location: 0), .init(color: .black.opacity(0.42), location: 0.3), .init(color: .black.opacity(0.12), location: 0.65), .init(color: .clear, location: 1)]
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
            let r = RocaPulso.borde(ctx.date.timeIntervalSinceReferenceDate, quieto: quieto)   // el pulso de la roca, en fase con su halo
            LinearGradient(stops: RocaAlma.paradas(claudio ? RocaTokens.haloClaudio : RocaTokens.haloAlma), startPoint: .top, endPoint: .bottom)
                .mask {
                    ZStack {
                        HStack(spacing: 0) { lado(.leading).frame(width: ancho); Spacer(minLength: 0); lado(.trailing).frame(width: ancho) }
                        VStack(spacing: 0) { lado(.top).frame(height: ancho); Spacer(minLength: 0); lado(.bottom).frame(height: ancho) }
                    }
                }
                .opacity(min(1, luz * r))
        }
        .opacity(min(1, 0.8 + voz * 0.4 * Double(nivel)))
        .animation(.easeOut(duration: 0.45), value: nivel)
        .accessibilityHidden(true)
    }
    private func lado(_ p: UnitPoint) -> LinearGradient { LinearGradient(stops: Self.paradas, startPoint: p, endPoint: UnitPoint(x: 1 - p.x, y: 1 - p.y)) }
}

/// UNA SOLA CARA (Juan, 17-dic-2026: «En las fotos estás usando a Alma dentro de la animación de las carpetas, pero no estás
/// usando Alma Roca, el oficial, el que está en la pantalla de inicio. Tenemos que siempre usar el oficial. No podemos tener
/// pantallas con un alma distinta»). La cara de la roca: los dos ojos redondos de la roca del inicio en reposo (rocaCaraPose
/// de js/sa-nav.js), donde la web los pone y de su tamaño (RocaTokens.Ojos, que sale de ds/tokens/roca.json), grabados en la
/// piedra con el mismo relieve que la roca quieta de los bancos (luz abajo, sombra arriba). Parpadean como en la web
/// (RocaPulso.parpadeo); con «Reducir movimiento» o la roca fija, quietos y abiertos. Nadie más dibuja una cara de Alma: las
/// dos Λ (el monograma) y el logo ΛLMΛ en la piedra eran otra Alma (lo revisa testflight.yml, «Probar una sola roca»).
struct OjosAlma: View {
    var diametro: CGFloat
    var t: Double = 0
    var quieto: Bool = true
    var body: some View {
        let O = RocaTokens.Ojos.self, R = diametro / 2
        let abierto = CGFloat(1 - RocaPulso.parpadeo(t, quieto: quieto))
        ZStack {
            par(Color.white.opacity(0.85), dy: diametro * 0.009, abierto: abierto)
            par(Color(red: 80 / 255, green: 70 / 255, blue: 60 / 255).opacity(0.3), dy: -diametro * 0.007, abierto: abierto)
            par(RocaAlma.rgb(O.color), dy: 0, abierto: abierto)
        }
        .offset(y: O.y * R)
        .frame(width: diametro, height: diametro)
        .allowsHitTesting(false)
    }
    /// Los dos ojos de un color, a ±Ojos.x del centro; al parpadear se cierran de arriba y abajo (como la web).
    private func par(_ c: Color, dy: CGFloat, abierto: CGFloat) -> some View {
        let O = RocaTokens.Ojos.self, R = diametro / 2, d = 2 * O.r * R
        return ZStack {
            Ellipse().fill(c).frame(width: d, height: max(d * 0.06, d * abierto)).offset(x: -O.x * R)
            Ellipse().fill(c).frame(width: d, height: max(d * 0.06, d * abierto)).offset(x: O.x * R)
        }
        .offset(y: dy)
    }
}

/// El logo ΛLMΛ (la marca, no la cara): solo en el portal entre pantallas, a pantalla completa, como el portal de la web
/// (RocaTokens.Tam.portal). Nunca va en la roca: su cara son los ojos (OjosAlma). El trazo nunca baja de RocaTokens.logoTrazoMin.
struct LogoAlma: View {
    var diametro: CGFloat
    var body: some View {
        let g = RocaTokens.logoCompleto
        GlifoVista(g: g, ancho: diametro * g.ancho, color: RocaAlma.rgb(RocaTokens.logoColor))
            .shadow(color: .white.opacity(0.85), radius: 0, y: 1)
            .shadow(color: Color(red: 80 / 255, green: 70 / 255, blue: 60 / 255).opacity(0.30), radius: 0, y: -0.8)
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

/// El destello de Alma (el mismo trazo de la web: ROCA.destello, en una caja de 24): solo el ✦ de «lo hizo Alma», nunca en la
/// piedra (lo revisa testflight.yml).
struct Destello: Shape {
    func path(in r: CGRect) -> Path {
        let lado = min(r.width, r.height)
        return GlifoForma(g: RocaTokens.destello).path(in: CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado))
    }
}
