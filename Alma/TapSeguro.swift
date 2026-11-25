import AVFoundation

/// La única puerta para poner la escucha del micrófono (el tap de AVAudioEngine). Ponerla con un formato viejo o mientras
/// iOS cambia la ruta del audio (WhatsApp toma o suelta el audio, el Bluetooth del carro pasa a manos libres) lanza una
/// excepción que Swift no atrapa y cierra la app (informe de fallo del 22-nov-2026). Aquí: se quita la escucha anterior, se
/// compara el formato con el del micrófono de ahora (TapSeguroReglas) y la excepción se atrapa en Objective-C
/// (TapSeguroObjC.m). Si devuelve false, quien llamó lo intenta otra vez en `TapSeguro.espera` segundos.
/// El robot (testflight.yml) falla si alguien llama installTap fuera de este archivo.
enum TapSeguro {
    static let espera = TapSeguroReglas.espera

    /// Por qué no se pudo la última vez (para el registro de quien llamó).
    private(set) static var motivo = ""
    /// Intentos seguidos sin poder (vuelve a 0 al poder).
    private(set) static var fallos = 0
    /// Cuánto esperar para el siguiente intento: rápido la primera vez, luego cada 2 s.
    static var esperaSiguiente: TimeInterval { TapSeguroReglas.esperaTras(fallos: fallos) }

    /// Pone la escucha en `nodo` con `formato` (nil = el que da el nodo ahora). true si quedó puesta.
    static func instalar(en nodo: AVAudioNode, bus: AVAudioNodeBus = 0, buffer: AVAudioFrameCount, formato: AVAudioFormat? = nil,
                         bloque: @escaping AVAudioNodeTapBlock) -> Bool {
        nodo.removeTap(onBus: bus)
        let ahora = nodo.outputFormat(forBus: bus), f = formato ?? ahora
        let mic = (nodo as? AVAudioInputNode)?.inputFormat(forBus: bus).sampleRate
        guard TapSeguroReglas.sePuede(frecuencia: f.sampleRate, canales: f.channelCount, frecuenciaNodo: ahora.sampleRate,
                                      canalesNodo: ahora.channelCount, frecuenciaMicrofono: mic) else {
            motivo = "el audio está cambiando de ruta (\(Int(f.sampleRate)) Hz pedido, \(Int(ahora.sampleRate)) Hz del nodo"
                + (mic.map { ", \(Int($0)) Hz del micrófono" } ?? "") + ")"
            fallos += 1
            return false
        }
        var m: NSString?
        guard AlmaIntentar({ nodo.installTap(onBus: bus, bufferSize: buffer, format: f, block: bloque) }, &m) else {
            motivo = "iOS rechazó la escucha: " + ((m as String?) ?? "sin motivo")
            nodo.removeTap(onBus: bus)
            fallos += 1
            return false
        }
        motivo = ""; fallos = 0
        return true
    }
}
