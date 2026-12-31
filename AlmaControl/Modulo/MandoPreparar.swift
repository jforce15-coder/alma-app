#if canImport(CellUseRuntime)
import CryptoKit
import Foundation
import MandoC

/// Preparar el iPhone sin computadora: baja las cinco piezas de apoyo para desarrolladores de Apple y se las deja a la
/// conexión (Herramientas/alma_preparar.rs), que pide la firma de Apple para este aparato y las instala por el camino de adentro.
/// Se guardan: después de reiniciar el iPhone hay que instalarlas otra vez y ya no hace falta bajarlas.
///
/// Son archivos de Apple en un repositorio público de la comunidad (doronz88/DeveloperDiskImage), en una versión fija. Cada uno
/// se usa solo si su suma es la que está escrita aquí; y el iPhone los rechaza si no traen la firma de Apple.
enum MandoPreparar {
    struct Fallo: Error { let texto: String }

    private static let origen = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/d35005adb77a9912fcacda65873cd7f08fb72f7f/PersonalizedImages/Xcode_iOS_DDI_Cryptex/"
    private static let piezas: [(nombre: String, suma: String)] = [
        ("BuildManifest.plist", "82dfaea6380c3c4e4c9f2d367b0f8524d3ccf3669ad5ce7d4a4f84b9daed61cb"),
        ("Image.dmg", "e4b0de4bdf85edaacd01da60813e19aace08c727acb4ceb0e5309c7a3d2d8cea"),
        ("Image.dmg.cryptex_info", "d4cc2a0ac05e7df055e508a121188f046e0c811fb51df3196b47fa6d27631dfc"),
        ("Image.dmg.root_hash", "757685da3dbc0d572682359ae9fb6ddcc53bf46f9af178359d55a03c6d40f500"),
        ("Image.dmg.trustcache", "d679b8aba65c3b38a0effb50c6e64865bcf83501bf614e212bd1343731b540ba"),
    ]

    private static var carpeta: URL {
        URL.applicationSupportDirectory.appending(path: "AlmaControl/apoyo", directoryHint: .isDirectory)
    }

    private static func sirve(_ datos: Data, _ suma: String) -> Bool {
        SHA256.hash(data: datos).map { String(format: "%02x", $0) }.joined() == suma
    }

    private static func completas() -> Bool {
        piezas.allSatisfy { p in
            (try? Data(contentsOf: carpeta.appending(path: p.nombre), options: .mappedIfSafe)).map { sirve($0, p.suma) } ?? false
        }
    }

    /// Si ya están bajadas y enteras, se las deja a la conexión. → si están.
    @discardableResult
    static func usarSiEstan() async -> Bool {
        guard await Task.detached(operation: { completas() }).value else { return false }
        return carpeta.path(percentEncoded: false).withCString { alma_preparar_carpeta($0) }
    }

    static func bajar() async throws {
        if await usarSiEstan() { return }
        var destino = carpeta
        try FileManager.default.createDirectory(at: destino, withIntermediateDirectories: true)
        var fuera = URLResourceValues(); fuera.isExcludedFromBackup = true
        try? destino.setResourceValues(fuera)
        for p in piezas {
            guard let u = URL(string: origen + p.nombre) else { continue }
            let (datos, respuesta) = try await URLSession.shared.data(from: u)
            guard (respuesta as? HTTPURLResponse)?.statusCode == 200 else { throw Fallo(texto: "No pude bajar las piezas de apoyo. Revisa tu internet y reintenta.") }
            guard sirve(datos, p.suma) else { throw Fallo(texto: "Una pieza de apoyo no es la que esperaba, así que no la usé.") }
            try datos.write(to: destino.appending(path: p.nombre), options: .atomic)
        }
        guard await usarSiEstan() else { throw Fallo(texto: "No pude guardar las piezas de apoyo. Revisa que haya espacio.") }
    }

    /// Para el Diagnóstico: en qué quedó, qué falta (1 pantalla · 2 toques · 4 teclas · 8 giro) y el número del error.
    static var detalle: String { " · piezas \(alma_preparar_estado()) · falta \(alma_preparar_faltan()) · error \(alma_preparar_error())" }

    /// Qué pasó la última vez que la conexión quiso instalarlas (los números son los de alma_preparar.rs). nil = nada que decir.
    static var fallo: String? {
        switch alma_preparar_estado() {
        case -1: "Preparar este iPhone tardó demasiado. Reintenta con Wi-Fi."
        case -2: "Las piezas de apoyo no se pudieron leer. Reintenta."
        case -3: "Apple no firmó las piezas de apoyo para este iPhone. Reintenta en un rato; si sigue, tu versión de iOS pide unas más nuevas."
        case -4: "El iPhone no aceptó las piezas de apoyo. Reinícialo y reintenta; si sigue, tu versión de iOS pide unas más nuevas."
        case -5: "Se cortó la conexión mientras preparaba el iPhone. Reintenta."
        case -6: "Las piezas quedaron instaladas, pero el iPhone todavía no deja ver o tocar. Reinícialo, abre Alma y toca Conectar."
        case -7: "Este iPhone no dejó abrir la puerta para instalar las piezas. Manda una captura del Diagnóstico."
        default: nil
        }
    }
}
#endif
