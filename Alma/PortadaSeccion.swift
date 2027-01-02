import CoreText
import SwiftUI

/// La Portada con título: la pinta con lo que dice PortadaSeccionReglas (la tabla y las cuentas). Sin foto, la palabra sola a lo
/// ancho, sin hueco. VoiceOver lee la palabra una vez; la foto es adorno. Con «Reducir movimiento» no sube: ya está ahí.
struct PortadaSeccion: View {
    let seccion: PortadaSeccionReglas.Seccion
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var visto = false
    private typealias R = PortadaSeccionReglas

    init(_ s: PortadaSeccionReglas.Seccion) { seccion = s; LetraPortada.lista() }

    var body: some View {
        if let d = R.tabla[seccion] {
            if let recorte = Self.imagen(d.foto.archivo + "-recorte"), let deLado = Self.imagen(d.foto.archivo + "-fondo-h"), let dePie = Self.imagen(d.foto.archivo + "-fondo-v") {
                conFoto(d, dePie, deLado, recorte)
            } else {
                // El alto sale del ancho (una mayúscula y un poco de aire): el lugar queda apartado desde el primer cuadro.
                GeometryReader { g in
                    palabra(d, CGFloat(R.letraSola(em: d.em, ancho: Double(g.size.width))))
                        .frame(width: g.size.width, height: g.size.height)
                }
                .aspectRatio(CGFloat(d.em / (R.mayuscula + 0.06)), contentMode: .fit)
            }
        }
    }

    private func conFoto(_ d: R.Datos, _ dePie: UIImage, _ deLado: UIImage, _ recorte: UIImage) -> some View {
        let pantalla = UIScreen.main.bounds.size
        let alto = CGFloat(R.medidas(d, ancho: Double(pantalla.width), pantalla: Double(pantalla.height)).alto)
        return GeometryReader { g in
            let m = R.medidas(d, ancho: Double(g.size.width), pantalla: Double(pantalla.height))
            let cap = CGFloat(m.letra * R.mayuscula)
            ZStack(alignment: .topLeading) {
                Color(hex: R.papel)
                capa(Double(g.size.width) > Double(pantalla.height) ? deLado : dePie, R.Caja(x: 0, y: 0, ancho: 1, alto: 1), m)
                palabra(d, CGFloat(m.letra), abre: CGFloat(m.abre)).fixedSize()
                    .frame(width: CGFloat(m.letra * (d.em + m.abre)), height: cap)
                    .offset(x: CGFloat(m.palabraX), y: CGFloat(m.base) - cap)
                capa(recorte, d.foto.caja, m)
            }
        }
        .frame(height: alto).clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.87), .init(color: .clear, location: 0.99)], startPoint: .top, endPoint: .bottom))
    }

    private func capa(_ i: UIImage, _ c: R.Caja, _ m: R.Medidas) -> some View {
        let w = m.fotoAncho, h = m.fotoAncho * R.r
        return Image(uiImage: i).resizable()
            .frame(width: CGFloat(w * c.ancho), height: CGFloat(h * c.alto))
            .offset(x: CGFloat(m.fotoX + w * c.x), y: CGFloat(m.fotoY + h * c.y))
            .accessibilityHidden(true).allowsHitTesting(false)
    }

    private func palabra(_ d: R.Datos, _ t: CGFloat, abre: CGFloat = 0) -> some View {
        let p = d.palabra.uppercased(), tam = max(t, 1), junta = CGFloat(R.junta) * tam
        let letra = (Text(String(p.prefix(1))).kerning(abre > 0 ? abre * tam : junta) + Text(String(p.dropFirst())).kerning(junta))
            .font(.custom(R.letra, fixedSize: tam)).lineLimit(1).minimumScaleFactor(0.4)
        return letra.foregroundStyle(Color(hex: d.color))
            .overlay { Rectangle().fill(ImagePaint(image: Image(uiImage: Self.trama))).mask(letra) }
            .opacity(visto || quieto ? 1 : 0).offset(y: visto || quieto ? 0 : t * 0.3)
            .animation(quieto ? nil : .timingCurve(0.16, 0.9, 0.24, 1, duration: 0.9), value: visto)
            .onAppear { visto = true }
            .accessibilityElement(children: .ignore).accessibilityLabel(d.palabra).accessibilityAddTraits(.isHeader)
    }

    /// La trama de puntos de la palabra: dos puntos claros por cuadro, dibujada una vez.
    private static let trama: UIImage = {
        let p: CGFloat = 5
        return UIGraphicsImageRenderer(size: CGSize(width: p, height: p)).image { c in
            c.cgContext.setFillColor(UIColor(white: 0.98, alpha: 0.2).cgColor)
            for o in [CGPoint(x: p * 0.25, y: p * 0.25), CGPoint(x: p * 0.75, y: p * 0.75)] {
                c.cgContext.fillEllipse(in: CGRect(x: o.x - p * 0.17, y: o.y - p * 0.17, width: p * 0.34, height: p * 0.34))
            }
        }
    }()

    private static func imagen(_ nombre: String) -> UIImage? {
        Bundle.main.path(forResource: nombre, ofType: "webp").flatMap { UIImage(contentsOfFile: $0) }
    }
}

/// La letra de las portadas se registra la primera vez que hay una: el resto de la app no la carga ni la usa.
private enum LetraPortada {
    private static let registrada: Bool = {
        guard let u = Bundle.main.url(forResource: PortadaSeccionReglas.letra, withExtension: "ttf") else { return false }
        return CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
    }()
    static func lista() { _ = registrada }
}
