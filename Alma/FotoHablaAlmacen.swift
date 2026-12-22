import Foundation
import UIKit

/// Dónde viven la foto de perfil y su mapa: juntos, en una carpeta del teléfono por escenario (Hub specs/2026-12-17-
/// foto-que-habla; reglas del Perfil de la persona: las fotos se quedan en el dispositivo y la persona las puede borrar).
///   · `Application Support/FotoHabla/<escenario>/foto.jpg` y `mapa.json` (el mapa son solo números: FotoHablaReglas).
///   · La carpeta no va a la copia de iCloud (isExcludedFromBackup) y tiene protección de archivo completa.
///   · Borrar la foto borra la carpeta entera: el mapa se va con ella. No hay otra copia del mapa.
///   · Sin red: nada de aquí sube al Hub ni a nadie (lo cuida «Probar Foto que habla»).
enum FotoHablaAlmacen {
    /// Los escenarios de la Foto por escenario (glosario); «general» es la que sale donde no hay una propia.
    static let escenarios = ["general", "clubs", "musica", "bodyskills", "cocina", "negocio"]

    static func carpeta(_ escenario: String) -> URL? {
        guard escenarios.contains(escenario),
              let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true) else { return nil }
        return base.appendingPathComponent("FotoHabla", isDirectory: true).appendingPathComponent(escenario, isDirectory: true)
    }

    /// Guarda la foto y su mapa juntos (reemplaza lo que había en ese escenario).
    @discardableResult
    static func guardar(jpeg: Data, mapa: FotoHablaReglas.Mapa, escenario: String) -> Bool {
        guard let dir = carpeta(escenario), let json = FotoHablaReglas.json(mapa) else { return false }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try jpeg.write(to: dir.appendingPathComponent("foto.jpg"), options: [.atomic, .completeFileProtection])
            try json.write(to: dir.appendingPathComponent("mapa.json"), options: [.atomic, .completeFileProtection])
            var fuera = URLResourceValues()
            fuera.isExcludedFromBackup = true
            var d = dir
            try d.setResourceValues(fuera)
            return true
        } catch {
            borrar(escenario: escenario)
            return false
        }
    }

    /// La foto y su mapa de un escenario; si no hay, los de «general». Sin mapa válido, la foto vuelve sin mapa (se relee).
    static func leer(escenario: String) -> (jpeg: Data, mapa: FotoHablaReglas.Mapa?)? {
        for e in [escenario, "general"] {
            guard let dir = carpeta(e), let jpeg = try? Data(contentsOf: dir.appendingPathComponent("foto.jpg")) else { continue }
            let mapa = (try? Data(contentsOf: dir.appendingPathComponent("mapa.json"))).flatMap(FotoHablaReglas.mapa)
            return (jpeg, mapa)
        }
        return nil
    }

    /// Lado mayor de la foto guardada (nunca se agranda).
    static let ladoMax: CGFloat = 1024

    /// Poner una foto de perfil: la achica, la lee en el teléfono (FotoHablaLectura) y guarda la foto con su mapa. Devuelve
    /// el mapa (su `FotoHablaReglas.clasificar(...).linea` es lo que ve la persona, H3) o nil si no se pudo. Llámalo fuera del
    /// hilo principal: la Lectura tarda unas décimas.
    static func poner(_ imagen: UIImage, escenario: String) -> FotoHablaReglas.Mapa? {
        let e = min(1, ladoMax / max(imagen.size.width, imagen.size.height, 1))
        let tam = CGSize(width: (imagen.size.width * e).rounded(), height: (imagen.size.height * e).rounded())
        let formato = UIGraphicsImageRendererFormat.default()
        formato.scale = 1
        let chica = UIGraphicsImageRenderer(size: tam, format: formato).image { _ in imagen.draw(in: CGRect(origin: .zero, size: tam)) }
        guard let cg = chica.cgImage, let jpeg = chica.jpegData(compressionQuality: 0.85) else { return nil }
        let mapa = FotoHablaLectura.leer(cg)
        return guardar(jpeg: jpeg, mapa: mapa, escenario: escenario) ? mapa : nil
    }

    /// Borra la foto de un escenario y su mapa con ella.
    static func borrar(escenario: String) {
        guard let dir = carpeta(escenario) else { return }
        try? FileManager.default.removeItem(at: dir)
    }

    /// Borra todas las fotos y todos los mapas (la persona borra su perfil).
    static func borrarTodo() {
        escenarios.forEach { borrar(escenario: $0) }
    }
}
