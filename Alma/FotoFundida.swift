import SwiftUI
import UIKit

/// Las fotos de la app con su copia borrosa (Hub Decisión 195; las reglas: FotoFundidaReglas). Una sola puerta: la tarjeta
/// que muestre una foto usa FotoFundida, no un AsyncImage con un cuadro de color.
final class FotosFundidas: @unchecked Sendable {
    static let shared = FotosFundidas()
    private let memoria = NSCache<NSString, UIImage>()
    private init() { memoria.countLimit = FotoFundidaReglas.enMemoria }

    /// Caches (no va al respaldo de iCloud y iOS la puede limpiar): solo copias diminutas de fotos que ya se vieron.
    private var carpeta: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("fotos-borrosas", isDirectory: true)
    }

    /// La de verdad, si ya llegó en esta sesión.
    func nitida(_ url: String) -> UIImage? { memoria.object(forKey: url as NSString) }

    /// La copia diminuta de la última vez (o nil la primera vez).
    func borrosa(_ url: String) -> UIImage? {
        guard let n = FotoFundidaReglas.archivo(url), let c = carpeta, let d = try? Data(contentsOf: c.appendingPathComponent(n)) else { return nil }
        return UIImage(data: d)
    }

    /// Trae la de verdad (de la memoria o de la red) y, la primera vez, guarda su copia diminuta.
    func traer(_ url: String) async -> UIImage? {
        if let i = nitida(url) { return i }
        guard FotoFundidaReglas.archivo(url) != nil, let u = URL(string: url),
              let r = try? await URLSession.shared.data(from: u), (r.1 as? HTTPURLResponse)?.statusCode == 200,
              let img = UIImage(data: r.0) else { return nil }
        memoria.setObject(img, forKey: url as NSString)
        guardarBorrosa(img, url)
        return img
    }

    private func guardarBorrosa(_ img: UIImage, _ url: String) {
        guard let n = FotoFundidaReglas.archivo(url), let c = carpeta else { return }
        let f = c.appendingPathComponent(n)
        guard !FileManager.default.fileExists(atPath: f.path) else { return }
        let t = FotoFundidaReglas.tamano(ancho: Double(img.size.width), alto: Double(img.size.height))
        let tam = CGSize(width: t.ancho, height: t.alto)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let chica = UIGraphicsImageRenderer(size: tam, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: tam)) }
        guard let d = chica.jpegData(compressionQuality: 0.5) else { return }
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        try? d.write(to: f, options: .atomic)
    }
}

/// Una foto que nunca sale de un hueco: la borrosa de la última vez ya, y la de verdad encima con un fundido. Sin copia (la
/// primera vez), el fondo de siempre. Se recorta con su forma afuera (clipShape), igual que antes.
struct FotoFundida: View {
    let url: String
    var fondo: Color = .almaFondo
    @State private var nitida: UIImage?
    @State private var borrosa: UIImage?
    @State private var de: String
    @Environment(\.accessibilityReduceMotion) private var quieto

    init(url: String, fondo: Color = .almaFondo) {
        self.url = url; self.fondo = fondo
        _de = State(initialValue: url)
        // En el mismo instante del primer pintado: lo que ya está en la memoria o en Caches, sin esperar a onAppear.
        _nitida = State(initialValue: FotosFundidas.shared.nitida(url))
        _borrosa = State(initialValue: FotosFundidas.shared.nitida(url) == nil ? FotosFundidas.shared.borrosa(url) : nil)
    }

    var body: some View {
        ZStack {
            fondo
            if let b = borrosa {
                Image(uiImage: b).resizable().interpolation(.medium).scaledToFill().blur(radius: 8, opaque: true)
            }
            if let n = nitida {
                Image(uiImage: n).resizable().scaledToFill().transition(.opacity)
            }
        }
        .clipped()
        .task(id: url) {
            // Otra foto en el mismo lugar: se empieza de nuevo con la suya (nunca la de antes).
            if de != url {
                de = url; nitida = FotosFundidas.shared.nitida(url); borrosa = nitida == nil ? FotosFundidas.shared.borrosa(url) : nil
            }
            guard nitida == nil else { return }
            let i = await FotosFundidas.shared.traer(url)
            guard de == url, let i else { return }   // si falla, se queda la borrosa (o el fondo)
            withAnimation(.easeOut(duration: FotoFundidaReglas.fundido(quieto: quieto))) { nitida = i }
        }
    }
}
