import SwiftUI

/// Los 4 viven en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md): la ÚNICA forma de dibujar a
/// Los 4 en una pantalla de la app. Dónde están lo dice LosCuatroIslaReglas (casa en la isla, salir a trabajar, volver a
/// descansar); aquí solo se pinta cada uno: su chispa, con sus colores (SesionesReglas.Rol, los mismos del Hub). Una pantalla
/// nueva con Los 4 los pone con LosCuatroIslaReglas.salir / volver y los pinta con LosCuatroIsla.punto (lo revisa el paso
/// «Probar Los 4 en la isla» de testflight.yml).
enum LosCuatroIsla {
    /// Peach orange, verde, azul y amarillo, en neón (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor): su punto, su
    /// núcleo casi blanco y su halo (el mismo tono más hondo), de SesionesReglas.Rol (los mismos de AlmaCuatroColores del Hub).
    static let colores: [UInt32] = SesionesReglas.Rol.allCases.map { $0.colorHex }
    static let nucleos: [UInt32] = SesionesReglas.Rol.allCases.map { $0.nucleoHex }
    static let halos: [UInt32] = SesionesReglas.Rol.allCases.map { $0.haloHex }
    static let claros: [UInt32] = SesionesReglas.Rol.allCases.map { $0.claroHex }

    static let luces: [UInt32] = SesionesReglas.Rol.allCases.map { $0.luzHex }

    /// Uno de Los 4 en un Canvas: su MINI UNIVERSO CON LA CHISPA (B; Juan, 16-dic-2026: «Se miran como que si fueran mini
    /// universos»), el mismo de AlmaCuatroColores.chispa del Hub (LosCuatroIslaReglas.Chispa: sus números y sus partículas):
    /// su resplandor, su nube de partículas que giran y titilan (t: segundos del reloj de quien lo dibuja; quieto: «Reducir
    /// movimiento», en su sitio), su núcleo brillante y la estrella de 4 puntas al centro; grande (trabajando) enciende su borde
    /// de partículas. claro: lo de atrás es claro (Ordenar sobre el papel, Sesiones, «Te toca a ti»): núcleo, partículas y aro
    /// en su tono hondo (Rol.claroHex, 3:1). escala sale de la pose (reposo en casa, 1 trabajando); latido (0…1) lo agranda un
    /// momento; estira y rumbo, su deformación al volar (el vuelo Weebo), al mini universo entero. Su tamaño, de
    /// LosCuatroIslaReglas.Num.tamano; descansando sobre oscuro se ve a Chispa.descansa × Num.halo. El mismo brillo, no otro:
    /// Hub Decisión 062 (docs/decisiones/062-los-4-viven-en-la-isla.md).
    static func punto(_ gc: inout GraphicsContext, _ i: Int, en c: CGPoint, escala: Double = 1, latido: Double = 0, estira: Double = 1, rumbo: Double = 0, claro: Bool = false, t: Double = 0, quieto: Bool = false, grande: Bool? = nil, centroNeon: Bool = false) {
        let N = LosCuatroIslaReglas.Num.self, K = LosCuatroIslaReglas.Chispa.self
        let k = max(0, min(colores.count - 1, i))
        let rad = 5.5 * N.tamano * max(0.1, escala) * (1 + 0.7 * max(0, min(1, latido)))
        let u = rad * K.porRadio, crece = grande ?? (escala * (1 + latido) >= 0.9)
        var g = gc
        if !claro && escala < 1 { g.opacity *= min(1, K.descansa * N.halo) }
        g.translateBy(x: c.x, y: c.y)
        let e = max(N.estiraMin, min(N.estiraMax, estira.isFinite ? estira : 1))
        if abs(e - 1) > 0.005 {
            g.rotate(by: .radians(rumbo))
            g.scaleBy(x: e, y: 1 / e)
            g.rotate(by: .radians(-rumbo))
        }
        g.scaleBy(x: u, y: u)
        func circulo(_ r: Double, _ x: Double = 0, _ y: Double = 0) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        func degradado(_ paradas: [(Double, UInt32, Double)], _ r: Double) -> GraphicsContext.Shading {
            .radialGradient(Gradient(stops: paradas.map { p -> Gradient.Stop in Gradient.Stop(color: Color(hex: p.1).opacity(p.2), location: CGFloat(p.0)) }), center: .zero, startRadius: 0, endRadius: r)
        }
        let nu = nucleos[k], lz = luces[k], ha = halos[k], pu = colores[k], ho = claros[k], R = K.R
        // su resplandor (el de siempre)
        let tonos = [nu, lz, ha]
        g.fill(circulo(K.lado), with: degradado(K.paradas.map { ($0.donde, tonos[$0.color], $0.opacidad) }, K.lado))
        // sus partículas: un círculo suave y su centro (sin un degradado por partícula)
        let parts = K.todas[k]
        func particula(_ q: LosCuatroIslaReglas.Chispa.Particula) {
            let d = K.donde(q, t: t, quieto: quieto)
            if claro {
                g.fill(circulo(q.rad * 0.9, d.x, d.y), with: .color(Color(hex: ho).opacity(0.6 * d.alfa)))
                g.fill(circulo(q.rad * 0.45, d.x, d.y), with: .color(Color(hex: ho).opacity(d.alfa)))
            } else {
                g.fill(circulo(q.rad * 0.95, d.x, d.y), with: .color(Color(hex: lz).opacity(0.45 * d.alfa)))
                g.fill(circulo(q.rad * 0.4, d.x, d.y), with: .color(Color.white.opacity(0.9 * d.alfa)))
            }
        }
        if crece {   // grande: la esfera con su borde de partículas
            g.fill(circulo(R), with: degradado([(0, lz, 0.08), (0.82, lz, 0.16), (0.95, lz, 0.55), (1, lz, 0)], R))
            parts.borde.forEach(particula)
        }
        parts.nube.forEach(particula)
        // su núcleo brillante (en claro, en su tono hondo)
        let nr = K.nucleo * R
        g.fill(circulo(nr), with: degradado(claro && !centroNeon ? [(0, nu, 1), (0.22, pu, 0.9), (0.45, ho, 0.55), (1, ho, 0)] : [(0, nu, 1), (0.18, nu, 0.95), (0.45, lz, 0.7), (1, lz, 0)], nr))
        // la estrella de 4 puntas al centro (en claro, con su aro de tono hondo)
        let tip = K.punta * R
        if claro && !centroNeon { g.stroke(circulo(K.aro * tip), with: .color(Color(hex: ho)), lineWidth: K.aroAncho * tip) }
        var estrella = Path()
        let v = LosCuatroIslaReglas.Chispa.estrella()
        estrella.move(to: CGPoint(x: v[0].x * tip, y: v[0].y * tip))
        for q in v.dropFirst() { estrella.addLine(to: CGPoint(x: q.x * tip, y: q.y * tip)) }
        estrella.closeSubpath()
        g.fill(estrella, with: .color(Color.white))
    }

    /// Uno de Los 4 descansando en la fila al lado de la isla (Hub Decisión 087, docs/decisiones/087-los-4-del-tamano-de-los-
    /// semaforos.md): SU DIBUJO DE SIEMPRE, el mini universo con la chispa (punto: su resplandor, su nube de partículas que
    /// giran y titilan, su núcleo y la estrella, con su borde de partículas encendido como en la fila del Hub), escalado para
    /// que su nube mida LosCuatroIslaReglas.Semaforo.punto (12 pt; Semaforo.chispa). Juan, 17-dic-2026, cuando se cambió por
    /// un círculo sólido: «ya no son destellos ni son galaxias como lo habíamos diseñado con partículas, sino que ahora son
    /// círculos y no es lo que habíamos pedido… Lo que cambiamos fue únicamente funcionalidad y visibilidad y comportamiento».
    /// Nítido y encendido en todo estado, también en reposo y apagado (Juan, 17-dic-2026, ya con el vestido galaxia: «aparecen
    /// como difuminados o como dos colores, como apagados… no debería ser así»): opacidad 1, sin desenfoque, su borde de
    /// partículas solo trabajando y, sobre lo claro, solo sus partículas en su tono hondo (centroNeon: el núcleo y la
    /// estrella siempre en su neón, sin el aro hondo que los partía en dos tonos; como la fila del Hub). El
    /// estado se lee en su aro (LosCuatroIslaReglas.Aro): trabajando, de su color; trabado, ámbar quieto; «te toca a ti»,
    /// durazno que late (con quieto, sin latido). Sin texto: las palabras son para VoiceOver.
    static func enFila(_ gc: inout GraphicsContext, _ i: Int, en c: CGPoint, aro: LosCuatroIslaReglas.Aro = .ninguno, claro: Bool = true, t: Double = 0, quieto: Bool = false) {
        let S = LosCuatroIslaReglas.Semaforo.self, A = LosCuatroIslaReglas.Aro.self
        let k = max(0, min(colores.count - 1, i)), r = S.punto / 2
        let cx = Double(c.x), cy = Double(c.y)
        func circulo(_ rr: Double) -> Path { Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: rr * 2, height: rr * 2)) }
        var g = gc
        g.opacity = 1
        punto(&g, k, en: c, escala: S.chispa, claro: claro, t: t, quieto: quieto, grande: aro == .trabajando, centroNeon: true)
        let ra = r + A.aire - A.ancho / 2
        switch aro {
        case .ninguno: break
        case .trabajando: gc.stroke(circulo(ra), with: .color(Color(hex: colores[k]).opacity(0.9)), lineWidth: A.ancho)
        case .trabado: gc.stroke(circulo(ra), with: .color(Color(hex: A.ambar)), lineWidth: A.ancho)
        case .teToca:
            let l = A.latido(t: t, quieto: quieto)
            gc.stroke(circulo(ra * l.escala), with: .color(Color(hex: A.durazno).opacity(l.opacidad)), lineWidth: A.ancho)
        }
    }

    /// Lo mismo con una pose de LosCuatroIslaReglas (salir o volver), con su deformación.
    static func punto(_ gc: inout GraphicsContext, _ i: Int, _ p: LosCuatroIslaReglas.Pose, latido: Double = 0, claro: Bool = false, t: Double = 0, quieto: Bool = false) {
        punto(&gc, i, en: CGPoint(x: p.pos.x, y: p.pos.y), escala: p.escala, latido: latido, estira: p.estira, rumbo: p.rumbo, claro: claro, t: t, quieto: quieto)
    }

}

/// La chispa de uno de Los 4 suelta, en una fila (Sesiones, «Te toca a ti»): el mismo LosCuatroIsla.punto, con su resplandor
/// dentro de la caja (lado). claro: lo de atrás es claro (enciende su aro de tono hondo).
struct ChispaCuatro: View {
    let rol: SesionesReglas.Rol
    var lado: CGFloat = 18
    var claro = true
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        // un solo reloj por fila (TimelineView) y un Canvas; con «Reducir movimiento», en pausa
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
            Canvas { gc, size in
                let i = SesionesReglas.Rol.allCases.firstIndex(of: rol) ?? 0
                let radio = Double(min(size.width, size.height)) / 2
                // el resplandor (lado × porRadio × rad) llena la caja
                let rad = radio / (LosCuatroIslaReglas.Chispa.lado * LosCuatroIslaReglas.Chispa.porRadio)
                let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                LosCuatroIsla.punto(&gc, i, en: CGPoint(x: size.width / 2, y: size.height / 2), escala: rad / (5.5 * LosCuatroIslaReglas.Num.tamano), claro: claro, t: t, quieto: quieto, grande: false)
            }
        }
        .frame(width: lado, height: lado)
        .accessibilityHidden(true)
    }
}
