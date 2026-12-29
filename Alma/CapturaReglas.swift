import Foundation

/// Lo que se le pide a la cámara para que la foto y el video salgan como en la app del iPhone (Juan, 24-dic-2026: «tiene que
/// salir igual o mejor que las fotos tomadas con un iPhone normal»). Lógica pura, sin iOS: se prueba en Pruebas/Captura
/// (testflight.yml, «Probar la calidad de captura»). La usa CamaraEnVivo.swift, que solo pide lo que el teléfono dice que da.
enum CapturaReglas {

    // MARK: - Foto

    struct Medida: Equatable {
        var ancho: Int
        var alto: Int
        var puntos: Int { ancho * alto }
    }

    /// Desde este ISO la foto grande sale con más grano que la normal: con poca luz el sensor junta puntos (12 millones), como
    /// hace el iPhone.
    static let isoPocaLuz = 800.0
    static let puntosPocaLuz = 13_000_000

    /// El tamaño de la foto entre los que da el lente: el más grande con luz; con poca luz, el mayor que no pase de 12 millones.
    static func medidaFoto(_ ms: [Medida], iso: Double) -> Medida? {
        let grande = ms.max { $0.puntos < $1.puntos }
        guard iso >= isoPocaLuz else { return grande }
        return ms.filter { $0.puntos <= puntosPocaLuz }.max { $0.puntos < $1.puntos } ?? ms.min { $0.puntos < $1.puntos }
    }

    // MARK: - Video

    static let fpsVideo = 30.0

    /// Un formato de video de la cámara.
    struct Formato: Equatable {
        var ancho: Int
        var alto: Int
        var fpsMin: Double
        var fpsMax: Double
        var diezBits = false
        var estabiliza = false
        var binado = false
    }

    /// El mejor para Video: 4K a 30 si lo hay (si no, lo más grande hasta 4K), de 16:9. Entre iguales: que estabilice, sin
    /// juntar puntos, 10 bits y el que menos corre (no es de cámara lenta). nil si ninguno graba a 30
    /// (o a los `fps` que se eligieron a mano, ControlesProReglas).
    static func mejorVideo(_ fs: [Formato], fps: Double = fpsVideo) -> Int? {
        func sirve(_ f: Formato) -> Bool { f.fpsMin <= fps + 0.01 && f.fpsMax >= fps - 0.01 && f.ancho <= 3840 && f.alto <= 2160 }
        func ancho169(_ f: Formato) -> Bool { f.alto > 0 && abs(Double(f.ancho) / Double(f.alto) - 16.0 / 9) < 0.02 }
        let todos = fs.indices.filter { sirve(fs[$0]) }
        let anchos = todos.filter { ancho169(fs[$0]) }
        func puntos(_ f: Formato) -> [Double] {
            [Double(f.ancho * f.alto), f.estabiliza ? 1 : 0, f.binado ? 0 : 1, f.diezBits ? 1 : 0, -f.fpsMax]
        }
        return (anchos.isEmpty ? todos : anchos).max { puntos(fs[$0]).lexicographicallyPrecedes(puntos(fs[$1])) }
    }

    // MARK: - Estabilización

    enum Estabiliza: Equatable { case normal, cine, optica }

    /// El orden en que se pide: en Moments la normal (la que menos atrasa el principio de la toma); en Video la de cine. Lo que
    /// el formato no dé se salta; sin ninguna queda `optica` (el lente, si lo tiene).
    static func estabilizacion(moment: Bool, da: (Estabiliza) -> Bool) -> Estabiliza {
        (moment ? [.normal, .cine] : [.cine, .normal]).first(where: da) ?? .optica
    }

    // MARK: - Los formatos que se miran

    /// Los tipos de imagen que se guardan en HEVC: 8 bits (420v, 420f) y 10 bits (x420, xf20). Los de ProRes (4:2:2) y los
    /// crudos quedan fuera: pesan 10 veces más y el look no gana nada.
    static let tiposComunes: Set<String> = ["420v", "420f", "x420", "xf20"]
    /// Los de ProRes (4:2:2 de 10 bits): solo cuando se elige ese formato a mano.
    static let tiposProRes: Set<String> = ["x422"]
    static func esDiezBits(_ tipo: String) -> Bool { tipo.hasPrefix("x") }

    /// Cuatro letras de un tipo de imagen («420f»).
    static func letras(_ codigo: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: codigo >> $0) }, as: UTF8.self)
    }
}
