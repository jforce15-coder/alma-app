import CryptoKit
import Foundation

// Modo compañero con sonido (Hub #727; Juan, 17-nov-2026: «El audio que se reproduce en el teléfono es lo mismo que se
// debería reproducir en el iPad»). La lógica pura (sin red ni iOS), para probarla sola (Pruebas/Retransmision).
// El dispositivo de la llamada manda por la red de cerca (Wi-Fi o Bluetooth, sin pasar por internet) la misma voz que
// suena en él; el otro, con «Modo compañero» encendido, la reproduce. Lo que va por la red (Retransmision.swift):

/// Un paquete: 1 byte de tipo; el audio lleva además la frecuencia (4 bytes) y el sonido en PCM de 16 bits.
enum PaqueteVivo: Equatable {
    case audio(hz: Int, pcm: Data)   // un trozo de la voz, tal como sonó en el teléfono
    case corte                        // Juan interrumpió: lo que quedaba por sonar se tira (igual que en el teléfono)
    case fin                          // terminó la llamada
    // Lo que se ve, al momento (Juan, 19-nov-2026: «no sincroniza la actividad de voz en pantalla en tiempo real»): el iPad
    // lo pinta en cuanto llega, sin esperar la vuelta por el Hub.
    case texto(alma: Bool, t: String) // un subtítulo: lo que dijo Alma (o Claudio) o lo que dijiste tú
    case estado(String)               // conectando · hablando · …
    // La Tarjeta de cada turno (Hub tarjetaturno.js; Juan, 24-nov-2026: «el iPad debería mostrar inmediatamente un bento
    // box»): el tablero que se ve en el teléfono, en JSON, para que el iPad lo pinte sin esperar al Hub.
    case tarjeta(Data)
    static let largoTexto = 280, largoEstado = 20, largoTarjeta = 60_000

    func datos() -> Data {
        switch self {
        case .corte: return Data([2])
        case .fin: return Data([3])
        case let .texto(alma, t): var d = Data([4, alma ? 1 : 0]); d.append(Data(String(t.prefix(PaqueteVivo.largoTexto)).utf8)); return d
        case let .estado(e): var d = Data([5]); d.append(Data(String(e.prefix(PaqueteVivo.largoEstado)).utf8)); return d
        case let .tarjeta(j): var d = Data([6]); d.append(j.count <= PaqueteVivo.largoTarjeta ? j : Data()); return d
        case let .audio(hz, pcm):
            var d = Data([1]); let h = UInt32(clamping: max(0, hz))
            d.append(contentsOf: [UInt8(h & 0xff), UInt8((h >> 8) & 0xff), UInt8((h >> 16) & 0xff), UInt8((h >> 24) & 0xff)])
            d.append(pcm); return d
        }
    }

    static func leer(_ d: Data) -> PaqueteVivo? {
        let b = [UInt8](d)
        guard let t = b.first else { return nil }
        switch t {
        case 2: return .corte
        case 3: return .fin
        case 4:
            guard b.count > 2, b[1] <= 1, let t = String(bytes: b[2...], encoding: .utf8) else { return nil }
            let limpio = t.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !limpio.isEmpty, limpio.count <= PaqueteVivo.largoTexto else { return nil }
            return .texto(alma: b[1] == 1, t: limpio)
        case 5:
            guard b.count > 1, let e = String(bytes: b[1...], encoding: .utf8), !e.isEmpty, e.count <= PaqueteVivo.largoEstado,
                  e.unicodeScalars.allSatisfy({ CharacterSet.lowercaseLetters.contains($0) }) else { return nil }
            return .estado(e)
        case 6:
            // Solo un objeto JSON con su clave y su id, y no más grande que largoTarjeta
            guard b.count > 2, b.count - 1 <= PaqueteVivo.largoTarjeta else { return nil }
            let j = Data(b[1...])
            guard let o = (try? JSONSerialization.jsonObject(with: j)) as? [String: Any], o["clave"] is String, o["id"] is String else { return nil }
            return .tarjeta(j)
        case 1:
            guard b.count > 5 else { return nil }
            let hz = Int(b[1]) | Int(b[2]) << 8 | Int(b[3]) << 16 | Int(b[4]) << 24
            let pcm = Data(b[5...])
            guard (8000...48000).contains(hz), pcm.count % 2 == 0 else { return nil }
            return .audio(hz: hz, pcm: pcm)
        default: return nil
        }
    }
}

/// Qué tan fuerte suena un trozo de la voz (0 a 1), para que la pantalla del iPad se mueva con ella (la roca y el punto
/// de «En vivo»). PCM de 16 bits, como llega.
enum NivelVivo {
    static func de(_ pcm16: Data) -> Double {
        let n = pcm16.count / 2
        guard n > 0 else { return 0 }
        var suma = 0.0
        pcm16.withUnsafeBytes { (r: UnsafeRawBufferPointer) in
            let s = r.bindMemory(to: Int16.self)
            for i in 0..<n { let x = Double(Int16(littleEndian: s[i])) / 32768; suma += x * x }
        }
        return min(1, (suma / Double(n)).squareRoot() * 4)
    }
}

/// Cuándo busca, cuándo acepta y cuándo suena.
struct ReglasRetransmision {
    var companero = false     // «Modo compañero» encendido en este dispositivo (lo dice la página)
    var llamadaAqui = false   // la llamada está en este dispositivo: él es el que manda, no el que oye
    var aLaVista = true       // la app abierta (con la app cerrada no se busca)

    /// «Sonido de la llamada aquí» (Juan, 19-nov-2026: «solo debe haber un agente activo… por defecto el móvil / audífonos,
    /// salvo que el usuario configure explícitamente la salida de audio en otro dispositivo como iPad o bocinas»). Viene
    /// apagado: la voz suena solo en el dispositivo de la llamada y el compañero se queda callado.
    var sonidoAqui = false
    /// Este dispositivo es un iPad (Juan, 24-nov-2026: «si estoy en el iPhone y en el iPad, el iPad debería mostrar
    /// inmediatamente un bento box»): busca y muestra la llamada del iPhone aunque el Modo compañero esté apagado. Callado.
    var ipad = false
    /// La red de cerca está conectada con el otro dispositivo (Juan, 5-dic-2026: las dos apps en la misma red → «auto»).
    var conectado = false

    /// El estado único del Modo compañero en este dispositivo (EstadoCompanero, abajo; el mismo que la página).
    var estado: EstadoCompanero { ReglasRetransmision.estado(manual: companero, cerca: conectado) }

    /// El compañero (o el iPad) busca la llamada del otro sin llamada propia y con la app abierta.
    var busca: Bool { (companero || ipad) && !llamadaAqui && aLaVista }
    /// Lo que llega (subtítulos, estado, nivel, tablero) se recibe sin llamada propia.
    var recibe: Bool { (companero || ipad) && !llamadaAqui }
    /// Y la voz suena aquí solo con el Modo compañero (manual, o automático con el otro conectado) y si se pidió a propósito
    /// (una vez conectado, sigue sonando bloqueado).
    var suena: Bool { estado != .apagado && !llamadaAqui && sonidoAqui }

    /// Solo se juntan los dispositivos de la misma cuenta: los dos guardan la misma llave de la app (voz_token), y lo que
    /// se anuncia es una huella de ella (nunca la llave). Sin llave, nada.
    static func pareja(_ token: String?) -> String? {
        guard let t = token?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        let h = SHA256.hash(data: Data(("alma-vivo|" + t).utf8))
        return h.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// El teléfono acepta al compañero solo durante su llamada y con la misma huella.
    static func acepta(contexto: Data?, pareja: String?, llamadaAqui: Bool) -> Bool {
        guard llamadaAqui, let p = pareja, let c = contexto else { return false }
        return String(data: c, encoding: .utf8) == p
    }
}

/// Modo compañero automático por red (Juan, 5-dic-2026: «el botón va a aparecer como encendido una vez que tanto el teléfono
/// móvil y el desktop están conectados a la misma red… también es posible activar el modo companion manual, pero en la
/// configuración»). La misma regla que la página (Hub js/alma-companero.js, estado()):
///   · manual: el interruptor de Ajustes › Voz y modos («Modo compañero manual (redes distintas)») manda.
///   · auto: las dos apps se encuentran en la red de cerca (Retransmision) o el Hub ve las dos en la misma red (misma_red).
///   · apagado: nada (y el indicador del inicio no se ve).
enum EstadoCompanero: String { case apagado, auto, manual }

extension ReglasRetransmision {
    static func estado(manual: Bool, cerca: Bool, mismaRed: Bool = false) -> EstadoCompanero {
        if manual { return .manual }
        return cerca || mismaRed ? .auto : .apagado
    }
}

/// La huella de la red (la misma que la página, Hub js/alma-companero.js): la dirección pública que ve Cloudflare en
/// hub.spacioam.com/cdn-cgi/trace → el prefijo (IPv4 entera; IPv6, sus primeros 4 bloques: la red /64 de la casa, porque
/// cada aparato tiene su propia dirección) → SHA-256 de «alma-red|» + prefijo, 16 cifras hex. Al Hub va solo la huella.
enum RedCompanero {
    static let traza = URL(string: "https://hub.spacioam.com/cdn-cgi/trace")!

    /// La línea «ip=» de la traza
    static func ip(deTrace t: String) -> String? {
        for l in t.split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }) where l.hasPrefix("ip=") {
            let v = String(l.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            return (2...45).contains(v.count) && v.allSatisfy({ $0.isHexDigit || $0 == ":" || $0 == "." }) ? v : nil
        }
        return nil
    }

    private static func v4(_ ip: String) -> String? {
        let p = ip.split(separator: ".", omittingEmptySubsequences: false)
        guard p.count == 4 else { return nil }
        var n: [Int] = []
        for x in p {
            guard (1...3).contains(x.count), x.allSatisfy({ $0.isASCII && $0.isNumber }), let v = Int(x), v <= 255 else { return nil }
            n.append(v)
        }
        return n.map(String.init).joined(separator: ".")
    }

    static func prefijo(_ ip0: String) -> String? {
        let ip = ip0.trimmingCharacters(in: .whitespaces).lowercased()
        guard !ip.isEmpty else { return nil }
        if !ip.contains(":") { return v4(ip) }
        if ip.hasPrefix("::ffff:"), ip.contains(".") { return v4(String(ip.dropFirst(7))) }
        guard ip.allSatisfy({ $0.isHexDigit || $0 == ":" }) else { return nil }
        let lados = ip.components(separatedBy: "::")
        guard lados.count <= 2 else { return nil }
        let a = lados[0].isEmpty ? [] : lados[0].components(separatedBy: ":")
        let b = lados.count == 2 && !lados[1].isEmpty ? lados[1].components(separatedBy: ":") : []
        let faltan = 8 - a.count - b.count
        guard lados.count == 2 ? faltan >= 1 : faltan == 0 else { return nil }
        let todo = a + Array(repeating: "0", count: faltan) + b
        guard todo.count == 8, todo.allSatisfy({ (1...4).contains($0.count) }) else { return nil }
        return todo.prefix(4).map { String(repeating: "0", count: 4 - $0.count) + $0 }.joined(separator: ":")
    }

    static func huella(_ ip: String) -> String? {
        guard let p = prefijo(ip) else { return nil }
        let h = SHA256.hash(data: Data(("alma-red|" + p).utf8))
        return h.prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
