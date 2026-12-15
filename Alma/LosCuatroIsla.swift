import SwiftUI

/// Los 4 viven en la isla (Hub Decisión 061, docs/decisiones/061-los-4-viven-en-la-isla.md): la ÚNICA forma de dibujar a
/// Los 4 en una pantalla de la app. Dónde están lo dice LosCuatroIslaReglas (casa en la isla, salir a trabajar, volver a
/// descansar); aquí solo se pinta cada uno con su color (el de SesionesReglas.Rol.colorHex, el mismo del Hub). Una pantalla
/// nueva con Los 4 los pone con LosCuatroIslaReglas.salir / volver y los pinta con LosCuatroIsla.punto (lo revisa el paso
/// «Probar Los 4 en la isla» de testflight.yml).
enum LosCuatroIsla {
    /// Naranja, verde, azul y blanco (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor).
    static let colores: [UInt32] = SesionesReglas.Rol.allCases.map { $0.colorHex }

    /// Uno de Los 4 en un Canvas: su resplandor, su aro claro y su punto. escala sale de la pose (reposo en casa, 1
    /// trabajando); latido (0…1) lo agranda un momento cuando hace algo.
    static func punto(_ gc: inout GraphicsContext, _ i: Int, en c: CGPoint, escala: Double = 1, latido: Double = 0) {
        let k = max(0, min(colores.count - 1, i))
        let rad = 5.5 * max(0.1, escala) * (1 + 0.7 * max(0, min(1, latido)))
        let color = Color(hex: colores[k])
        func circulo(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        gc.fill(circulo(rad * 2.1), with: .color(color.opacity(0.22)))
        gc.fill(circulo(rad + 1.6), with: .color(k == 3 ? Color(hex: 0xAEB8D0) : Color.white))
        gc.fill(circulo(rad), with: .color(color))
    }

    /// Lo mismo con una pose de LosCuatroIslaReglas (salir o volver).
    static func punto(_ gc: inout GraphicsContext, _ i: Int, _ p: LosCuatroIslaReglas.Pose, latido: Double = 0) {
        punto(&gc, i, en: CGPoint(x: p.pos.x, y: p.pos.y), escala: p.escala, latido: latido)
    }
}
