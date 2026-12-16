import SwiftUI

/// LO DIBUJADO DEL GRUPO DE EJEMPLO (banco v2, «Lo dibujado: Moments y fotos»): el saco, la cuerda, los guantes, el gimnasio,
/// la botella, la sombra, la corrida y las pesas, a la manera del banco (un cuadro de 100 × 100). Nunca una foto de una
/// persona real: el ejemplo solo trae dibujos (ClubsNota.dibujo, ClubsMoment.dibujo). `llenar`: cubre todo el marco (el
/// circulito); si no, entra entero y el resto es su color de fondo (la hoja de Moments).
struct ClubsDibujo: View {
    let nombre: String
    var llenar = false

    /// Los dibujos que hay (un nombre que no está sale como un cuadro de su color, sin dibujo).
    static let nombres = ["saco", "cuerda", "guantes", "gimnasio", "botella", "sombra", "corre", "pesas"]

    /// El color de fondo de cada dibujo (el del banco).
    static func fondo(_ nombre: String) -> UInt32 {
        switch nombre {
        case "saco": return 0xEFE7DE
        case "cuerda": return 0xE9DED2
        case "guantes": return 0xE6D8CB
        case "gimnasio": return 0xEADFD3
        case "botella": return 0xE8DED4
        case "sombra": return 0xE4D9CD
        case "corre": return 0xDCE6EE
        case "pesas": return 0xEDE3D8
        default: return TemaReglas.borde
        }
    }

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Tema.color(Self.fondo(nombre))))
            let s = llenar ? max(size.width, size.height) / 100 : min(size.width, size.height) / 100
            ctx.translateBy(x: (size.width - 100 * s) / 2, y: (size.height - 100 * s) / 2)
            ctx.scaleBy(x: s, y: s)
            Self.pintar(nombre, en: &ctx)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Los dibujos (coordenadas del banco: 100 × 100)

    private static func c(_ h: UInt32, _ a: Double = 1) -> GraphicsContext.Shading { .color(Tema.color(h, a)) }
    private static func caja(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }
    private static func circulo(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    private static func elipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }
    private static func linea(_ puntos: [(Double, Double)]) -> Path {
        var p = Path()
        for (i, q) in puntos.enumerated() {
            if i == 0 { p.move(to: CGPoint(x: q.0, y: q.1)) } else { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        }
        return p
    }

    private static func pintar(_ n: String, en g: inout GraphicsContext) {
        switch n {
        case "saco", "sombra":
            let sombra = n == "sombra"
            g.fill(caja(0, 78, 100, 22), with: c(sombra ? 0xCBBDAE : 0xD8CCBF))
            g.fill(elipse(50, 85, 17, 3), with: c(0x3E3F3F, 0.14))
            g.stroke(linea([(50, 0), (50, 22)]), with: c(0x6F6867), lineWidth: 2)
            g.fill(caja(37, 22, 26, 46, 11), with: c(sombra ? 0x3E3F3F : 0xB54D36))
            let banda: UInt32 = sombra ? 0xE9826A : 0x3E3F3F
            g.fill(caja(37, 31, 26, 4), with: c(banda, sombra ? 1 : 0.22))
            g.fill(caja(37, 55, 26, 4), with: c(banda, sombra ? 1 : 0.22))
        case "cuerda":
            g.fill(caja(0, 80, 100, 20), with: c(0xCFC2B4))
            var arco = Path()
            arco.move(to: CGPoint(x: 24, y: 50))
            arco.addQuadCurve(to: CGPoint(x: 76, y: 50), control: CGPoint(x: 50, y: 104))
            g.stroke(arco, with: c(0x3E3F3F), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            g.fill(caja(19, 45, 10, 5, 2.5), with: c(0xE9826A))
            g.fill(caja(71, 45, 10, 5, 2.5), with: c(0xE9826A))
            g.fill(caja(38, 74, 10, 6, 3), with: c(0x3E3F3F))
            g.fill(caja(52, 74, 10, 6, 3), with: c(0x3E3F3F))
            g.stroke(linea([(43, 74), (43, 58)]), with: c(0x6F6867), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            g.stroke(linea([(57, 74), (57, 58)]), with: c(0x6F6867), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        case "guantes":
            g.stroke(linea([(0, 20), (100, 20)]), with: c(0xB7A898), lineWidth: 3)
            g.stroke(linea([(38, 20), (38, 34)]), with: c(0x6F6867), lineWidth: 2)
            g.stroke(linea([(62, 20), (62, 34)]), with: c(0x6F6867), lineWidth: 2)
            g.fill(caja(24, 33, 25, 34, 12), with: c(0xB54D36))
            g.fill(caja(27, 66, 10, 9, 2), with: c(0xF5F3F0))
            g.fill(caja(51, 34, 25, 36, 12), with: c(0x3E3F3F))
            g.fill(caja(63, 68, 10, 9, 2), with: c(0xF5F3F0))
        case "gimnasio":
            g.fill(circulo(74, 22, 9), with: c(0xE9826A))
            g.fill(caja(0, 72, 100, 28), with: c(0xCDBFAF))
            g.fill(caja(14, 62, 72, 12, 2), with: c(0x6F6867))
            g.fill(caja(17, 34, 4, 30), with: c(0x3E3F3F))
            g.fill(caja(79, 34, 4, 30), with: c(0x3E3F3F))
            for y in [40.0, 48, 56] { g.stroke(linea([(21, y), (79, y)]), with: c(0xB54D36), lineWidth: 2) }
            g.fill(circulo(8, 60, 9), with: c(0xA9A08F))
            g.fill(caja(6.5, 62, 3, 12), with: c(0x6F6867))
        case "botella":
            g.fill(caja(0, 76, 100, 24), with: c(0xD3C6B8))
            g.fill(caja(26, 34, 20, 44, 6), with: c(0x6F6867))
            g.fill(caja(31, 25, 10, 10, 2), with: c(0xE9826A))
            g.fill(caja(29, 46, 14, 14, 2), with: c(0xF5F3F0, 0.5))
            g.fill(caja(50, 64, 34, 14, 4), with: c(0xFAFAFA))
            g.stroke(linea([(50, 71), (84, 71)]), with: c(0xE9826A), lineWidth: 2)
        case "corre":
            g.fill(circulo(78, 22, 8), with: c(0xF2B08F))
            g.fill(caja(0, 66, 100, 34), with: c(0xA9C79A))
            var camino = Path()
            camino.move(to: CGPoint(x: 0, y: 86))
            camino.addQuadCurve(to: CGPoint(x: 100, y: 86), control: CGPoint(x: 50, y: 70))
            g.stroke(camino, with: c(0xE6D8CB), lineWidth: 8)
            g.fill(circulo(48, 42, 5), with: c(0xC68F6E))
            let cuerpo = StrokeStyle(lineWidth: 3, lineCap: .round)
            g.stroke(linea([(48, 48), (48, 61)]), with: c(0x3E3F3F), style: cuerpo)
            g.stroke(linea([(42, 70), (48, 61), (55, 69)]), with: c(0x3E3F3F), style: cuerpo)
            g.stroke(linea([(41, 56), (48, 51), (55, 48)]), with: c(0x3E3F3F), style: cuerpo)
        case "pesas":
            g.fill(caja(0, 74, 100, 26), with: c(0xCFC2B4))
            g.fill(caja(30, 48, 40, 5, 2), with: c(0x6F6867))
            g.fill(caja(22, 38, 9, 25, 2), with: c(0x3E3F3F))
            g.fill(caja(69, 38, 9, 25, 2), with: c(0x3E3F3F))
            g.fill(caja(16, 42, 6, 17, 2), with: c(0xB54D36))
            g.fill(caja(78, 42, 6, 17, 2), with: c(0xB54D36))
        default:
            break
        }
    }
}
