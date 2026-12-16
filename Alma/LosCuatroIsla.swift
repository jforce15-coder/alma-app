import SwiftUI

/// Los 4 viven en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md): la ÚNICA forma de dibujar a
/// Los 4 en una pantalla de la app. Dónde están lo dice LosCuatroIslaReglas (casa en la isla, salir a trabajar, volver a
/// descansar); aquí solo se pinta cada uno con su color (el de SesionesReglas.Rol.colorHex, el mismo del Hub). Una pantalla
/// nueva con Los 4 los pone con LosCuatroIslaReglas.salir / volver y los pinta con LosCuatroIsla.punto (lo revisa el paso
/// «Probar Los 4 en la isla» de testflight.yml).
enum LosCuatroIsla {
    /// Peach orange, verde, azul y amarillo, en neón (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor): su punto, su
    /// núcleo casi blanco y su halo (el mismo tono más hondo), de SesionesReglas.Rol (los mismos de AlmaCuatroColores del Hub).
    static let colores: [UInt32] = SesionesReglas.Rol.allCases.map { $0.colorHex }
    static let nucleos: [UInt32] = SesionesReglas.Rol.allCases.map { $0.nucleoHex }
    static let halos: [UInt32] = SesionesReglas.Rol.allCases.map { $0.haloHex }
    static let claros: [UInt32] = SesionesReglas.Rol.allCases.map { $0.claroHex }

    /// Uno de Los 4 en un Canvas: su resplandor, su aro claro y su punto. escala sale de la pose (reposo en casa, 1
    /// trabajando); latido (0…1) lo agranda un momento cuando hace algo; estira y rumbo, su deformación al volar (el vuelo
    /// Weebo: estirado hacia donde va, aplastado al frenar). Su tamaño y la fuerza de su mismo halo salen de
    /// LosCuatroIslaReglas.Num (tamano, halo; Juan, 16-dic-2026: «el glow de cada uno fuera un poco más intenso. Los círculos
    /// de cada uno fueran un poco más pequeños»): el punto achica y el halo queda del mismo ancho, más fuerte. No es otro
    /// brillo: Hub Decisión 062 (docs/decisiones/062-los-4-viven-en-la-isla.md). En neón (16-dic-2026): el halo en su tono
    /// hondo y el punto con su núcleo casi blanco en el centro (un degradado, como el puntito de la barra del Hub). claro: lo
    /// de atrás es claro (Ordenar, sobre el papel): su aro va en su borde de tono hondo (Rol.claroHex) en vez de blanco, para
    /// que el punto se lea (3:1); el mismo tamaño. Sobre oscuro, el aro blanco de siempre.
    static func punto(_ gc: inout GraphicsContext, _ i: Int, en c: CGPoint, escala: Double = 1, latido: Double = 0, estira: Double = 1, rumbo: Double = 0, claro: Bool = false) {
        let N = LosCuatroIslaReglas.Num.self
        let k = max(0, min(colores.count - 1, i))
        let rad = 5.5 * N.tamano * max(0.1, escala) * (1 + 0.7 * max(0, min(1, latido)))
        let color = Color(hex: colores[k])
        func circulo(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        var g = gc
        let e = max(N.estiraMin, min(N.estiraMax, estira.isFinite ? estira : 1))
        if abs(e - 1) > 0.005 {
            g.translateBy(x: c.x, y: c.y)
            g.rotate(by: .radians(rumbo))
            g.scaleBy(x: e, y: 1 / e)
            g.translateBy(x: -c.x, y: -c.y)
        }
        g.fill(circulo(rad * 2.1 * N.halo.squareRoot()), with: .color(Color(hex: halos[k]).opacity(0.22 * N.halo)))
        g.fill(circulo(rad + 1.6 * N.tamano), with: .color(claro ? Color(hex: claros[k]) : Color.white))
        let neon = Gradient(stops: [.init(color: Color(hex: nucleos[k]), location: 0), .init(color: Color(hex: nucleos[k]), location: 0.3),
                                    .init(color: color, location: 0.68), .init(color: color, location: 1)])
        g.fill(circulo(rad), with: .radialGradient(neon, center: c, startRadius: 0, endRadius: rad))
    }

    /// Lo mismo con una pose de LosCuatroIslaReglas (salir o volver), con su deformación.
    static func punto(_ gc: inout GraphicsContext, _ i: Int, _ p: LosCuatroIslaReglas.Pose, latido: Double = 0, claro: Bool = false) {
        punto(&gc, i, en: CGPoint(x: p.pos.x, y: p.pos.y), escala: p.escala, latido: latido, estira: p.estira, rumbo: p.rumbo, claro: claro)
    }
}
