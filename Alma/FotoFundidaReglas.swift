import Foundation

/// La foto borrosa en la app (Juan, 24-dic-2026: «Implementemos esto», los trucos de Instagram; Hub Decisión 195). La misma
/// idea de SAFotos.fundir (js/sa-fotos.js del Hub): nunca un cuadro vacío. La primera vez que una foto llega, el aparato se
/// guarda una copia diminuta (16 px de lado mayor, unos cientos de bytes, en Caches); la próxima vez esa copia se pinta
/// agrandada y borrosa en el acto, y la de verdad aparece encima con un fundido. En la misma sesión, la de verdad sale de la
/// memoria sin esperar. Lógica pura, sin iOS (la usa FotoFundida); se prueba sola (Pruebas/FotoFundida).
enum FotoFundidaReglas {

    /// El lado mayor de la copia diminuta (los 16 px de fotoborrosa.js en el Hub).
    static let lado: Double = 16
    /// Cuántas fotos nítidas quedan en la memoria de la sesión.
    static let enMemoria = 40
    /// El fundido de la de verdad sobre la borrosa (el mismo de SAFotos.fundir); con Reducir movimiento, sin fundido.
    static func fundido(quieto: Bool) -> Double { quieto ? 0 : 0.25 }

    /// El nombre del archivo de la copia de una foto, o nil si no es una dirección https (nunca se guarda otra cosa).
    /// FNV-1a de 64 bits: estable entre aperturas (el hashValue de Swift cambia en cada una).
    static func archivo(_ url: String) -> String? {
        guard url.hasPrefix("https://"), url.count > 8, url.count <= 2048 else { return nil }
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in url.utf8 { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01B3 }
        return String(format: "%016llx", h) + ".jpg"
    }

    /// El tamaño de la copia: el lado mayor en 16, sin deformarla y nunca menos de 1 px.
    static func tamano(ancho: Double, alto: Double) -> (ancho: Double, alto: Double) {
        guard ancho > 0, alto > 0, ancho.isFinite, alto.isFinite else { return (lado, lado) }
        let k = lado / Swift.max(ancho, alto)
        return (Swift.max(1, (ancho * k).rounded()), Swift.max(1, (alto * k).rounded()))
    }
}
