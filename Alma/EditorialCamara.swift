import CoreImage
import UIKit

/// La plantilla **Editorial** de la Cámara (la del video de una Session): la portada al empezar y la firma pequeña en el respiro
/// del final. Solo dibuja las dos imágenes; cuándo se ven lo dicen CamaraReglas.tramoPortada y tramoFirma, y las pinta
/// CompositorCamara (CamaraVideo.swift), el único que arma el video.
///   · Portada, sobre la primera toma con un velo café muy suave: la primera idea en serif, la segunda en cursiva, la fecha en
///     mayúsculas espaciadas y una raya terracota. Todo a la izquierda y con aire.
///   · Firma: fondo crema que entra encima de la última toma, con el título chico abajo a la izquierda, en café.
enum EditorialCamara {
    typealias R = CamaraReglas

    static let crema = UIColor(red: 0xF3 / 255, green: 0xED / 255, blue: 0xE1 / 255, alpha: 1)
    static let cafe = UIColor(red: 0x2E / 255, green: 0x28 / 255, blue: 0x20 / 255, alpha: 1)
    static let terracota = UIColor(red: 0xA8 / 255, green: 0x4F / 255, blue: 0x2A / 255, alpha: 1)

    private static let margen: CGFloat = 96
    private static var ancho: CGFloat { TextosCamara.lienzo.width - margen * 2 }

    static func portada(_ r: R.Rollo) -> CIImage? {
        let t = r.titulo
        let chica = t.chica.trimmingCharacters(in: .whitespaces).isEmpty ? R.lineaChica(numero: r.numero, fecha: r.creado) : t.chica.uppercased()
        return TextosCamara.imagen { c in
            c.setFillColor(cafe.withAlphaComponent(0.26).cgColor)
            c.fill(CGRect(origin: .zero, size: TextosCamara.lienzo))
            var y: CGFloat = 720
            y += linea(chica, fecha(chica), y: y, kern: 8) + 26
            y += linea(t.grande, titulo(t.grande, 178), y: y)
            y += linea(t.cursiva, titulo(t.cursiva, 150, cursiva: true), y: y)
            c.setFillColor(terracota.cgColor)
            c.fill(CGRect(x: margen + 4, y: y + 40, width: 132, height: 4))
        }
    }

    static func firma(_ r: R.Rollo) -> CIImage? {
        let texto = R.firma(r.titulo)
        guard !texto.isEmpty else { return nil }
        return TextosCamara.imagen { c in
            c.setFillColor(crema.cgColor)
            c.fill(CGRect(origin: .zero, size: TextosCamara.lienzo))
            // Termina donde terminan los subtítulos: así los botones de las redes no la tapan.
            let s = NSAttributedString(string: texto, attributes: [.font: titulo(texto, 58), .foregroundColor: cafe])
            s.draw(at: CGPoint(x: margen, y: 1640 - s.size().height))
        }
    }

    /// Una imagen con su transparencia (0 a 1).
    static func alfa(_ i: CIImage, _ k: Double) -> CIImage {
        k >= 1 ? i : i.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(max(0, k)))])
    }

    // MARK: - Dibujar

    /// Una línea crema a la izquierda. Devuelve su alto (0 si no hay texto).
    private static func linea(_ texto: String, _ letra: UIFont, y: CGFloat, kern: CGFloat = 0) -> CGFloat {
        guard !texto.isEmpty else { return 0 }
        let sombra = NSShadow()
        sombra.shadowColor = cafe.withAlphaComponent(0.4)
        sombra.shadowBlurRadius = 20
        sombra.shadowOffset = .zero
        let s = NSAttributedString(string: texto, attributes: [.font: letra, .foregroundColor: crema, .kern: kern, .shadow: sombra])
        s.draw(at: CGPoint(x: margen, y: y))
        return ceil(s.size().height)
    }

    /// El serif del título en una sola línea: se achica hasta que quepa.
    private static func titulo(_ texto: String, _ base: CGFloat, cursiva: Bool = false) -> UIFont {
        cabe(texto, base, kern: 0) { TextosCamara.serif($0, cursiva: cursiva) }
    }

    private static func fecha(_ texto: String) -> UIFont { cabe(texto, 27, kern: 8) { TextosCamara.sans($0, .medium) } }

    private static func cabe(_ texto: String, _ base: CGFloat, kern: CGFloat, _ letra: (CGFloat) -> UIFont) -> UIFont {
        var t = base
        while t > 16, (texto as NSString).size(withAttributes: [.font: letra(t), .kern: kern]).width > ancho { t -= base > 60 ? 6 : 1 }
        return letra(t)
    }
}
