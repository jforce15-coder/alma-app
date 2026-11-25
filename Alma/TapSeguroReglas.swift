import Foundation

/// La regla de los formatos para poner la escucha del micrófono (lógica pura; la usa TapSeguro.swift y la prueban
/// Pruebas/TapSeguro). iOS cierra la app si la escucha se pone con un formato que no es el del micrófono de ahora o en
/// pleno cambio de ruta (informe de fallo del 22-nov-2026: WhatsApp tomó el audio mientras Alma volvía a escuchar).
enum TapSeguroReglas {
    /// Cuánto esperar antes de volver a intentar: lo que tarda iOS en terminar de cambiar la ruta del audio.
    static let espera: TimeInterval = 0.4

    /// Tras `fallos` intentos seguidos sin poder: el primero se reintenta rápido; si sigue sin poder, cada 2 s (sin girar en
    /// vacío mientras otra app tiene el audio).
    static func esperaTras(fallos: Int) -> TimeInterval { fallos <= 1 ? espera : 2 }

    /// ¿Se puede poner la escucha? `frecuencia`/`canales`: el formato que se pide. `frecuenciaNodo`/`canalesNodo`: el que
    /// el nodo da ahora (si cambió desde que se leyó, el pedido es viejo). `frecuenciaMicrofono`: el del micrófono de ahora
    /// (solo en la entrada; nil en otros nodos). Todo en 0 o distinto = iOS está cambiando la ruta: no se pone.
    static func sePuede(frecuencia: Double, canales: UInt32, frecuenciaNodo: Double, canalesNodo: UInt32, frecuenciaMicrofono: Double?) -> Bool {
        guard frecuencia > 0, canales > 0, frecuenciaNodo > 0, canalesNodo > 0 else { return false }
        guard abs(frecuencia - frecuenciaNodo) < 1, canales == canalesNodo else { return false }
        if let m = frecuenciaMicrofono { return m > 0 && abs(frecuencia - m) < 1 }
        return true
    }
}
