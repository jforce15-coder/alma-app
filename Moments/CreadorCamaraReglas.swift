import Foundation

/// Modo creador de la Cámara (Juan, 14-dic-2026; registro pjmxnc57n8715): el cuarto tipo arriba de la cámara
/// (Foto · Video · Moments · Creador). Abre la página del Hub (alma/creador.html) a pantalla completa; si se abrió desde un
/// rollo, sus tomas llegan ya hechas cuadros clave chicos con su segundo («Tu material»). El video completo nunca sale del
/// teléfono: solo viajan esos cuadros (JPEG de 384 px) y su texto. Sin cámara ni red aquí: solo reglas, para probarlas.
enum CreadorCamaraReglas {
    static let nombre = "Creador"
    /// `app=1`: la página esconde su botón de volver (la cierra la X de la app).
    static let direccion = URL(string: "https://hub.spacioam.com/alma/creador.html?app=1")!
    static let lado = 384
    static let calidad = 0.6
    static let maxCuadros = 6
    static let maxMaterial = 8

    /// Los segundos de los cuadros clave: uno cada ~4 s, de 1 a 6, al centro de cada tramo (igual que la página).
    static func segundosClave(_ duracion: Double) -> [Double] {
        guard duracion > 0 else { return [0] }
        let n = min(maxCuadros, max(1, Int((duracion / 4).rounded(.up))))
        return (0..<n).map { i in ((Double(i) + 0.5) * duracion / Double(n) * 10).rounded() / 10 }
    }

    struct Cuadro: Equatable { let s: Double; let jpeg: Data }
    struct Material: Equatable { let tipo: String; let nombre: String; let dur: Double; let cuadros: [Cuadro] }

    /// Lo que la app le pasa a la página (window.CreadorMaterialApp): [{ tipo, nombre, dur, fotos:[{ s, b64 }] }].
    /// Solo JPEG, como mucho 8 materiales con 6 cuadros cada uno.
    static func json(_ lista: [Material]) -> String {
        let items: [[String: Any]] = lista.prefix(maxMaterial).compactMap { m in
            let fotos: [[String: Any]] = m.cuadros.filter { esJpeg($0.jpeg) }.prefix(maxCuadros).map { c in
                ["s": c.s, "b64": "data:image/jpeg;base64," + c.jpeg.base64EncodedString()]
            }
            guard !fotos.isEmpty else { return nil }
            return ["tipo": m.tipo == "foto" ? "foto" : "video", "nombre": String(m.nombre.prefix(60)), "dur": m.tipo == "foto" ? 0 : max(0, m.dur), "fotos": fotos]
        }
        guard let d = try? JSONSerialization.data(withJSONObject: items), let t = String(data: d, encoding: .utf8) else { return "[]" }
        return t
    }
    static func esJpeg(_ d: Data) -> Bool { d.count > 3 && d.prefix(3) == Data([0xFF, 0xD8, 0xFF]) }

    /// El nombre de una toma en la lista de Tu material.
    static func nombreToma(_ n: Int, video: Bool) -> String { (video ? "toma " : "foto ") + String(n) }
}
