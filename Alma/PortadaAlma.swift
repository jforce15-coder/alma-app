import MediaPlayer
import UIKit

/// La portada de Alma en «Reproduciendo» (Now Playing: el Centro de control y la pantalla bloqueada; Juan, 15-dic-2026):
/// la foto de Alma (alma-foto.png, la misma de sus notificaciones), junto al título «Alma» que ya ponen la voz
/// (VozNativa.infoBloqueo) y el Modo Alice. Solo es la imagen: el audio y la sesión de audio no se tocan.
/// iOS pide la imagen desde otro hilo: el cierre solo devuelve la imagen ya cargada (no toca nada de la app).
enum PortadaAlma {
    static let obra: MPMediaItemArtwork? = {
        guard let u = Bundle.main.url(forResource: "alma-foto", withExtension: "png"),
              let d = try? Data(contentsOf: u), let img = UIImage(data: d) else { return nil }
        return MPMediaItemArtwork(boundsSize: img.size) { _ in img }
    }()

    /// La información de «Reproduciendo» con la portada de Alma (si está en la app).
    static func con(_ info: [String: Any]) -> [String: Any] {
        guard let o = obra else { return info }
        var i = info
        i[MPMediaItemPropertyArtwork] = o
        return i
    }
}
