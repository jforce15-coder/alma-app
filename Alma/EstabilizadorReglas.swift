import Foundation

/// Explorador del estabilizador, la parte pura (Juan, 11-dic-2026: opción B, usar SU DJI Osmo Mobile 3 en vez de comprar uno
/// con DockKit). Sin iOS: se prueba sola en Pruebas/Estabilizador. La parte de Bluetooth y la pantalla están en Estabilizador.swift.
/// DJI no publica un SDK para la serie Osmo Mobile. Lo que hay aquí sale de fuentes públicas, sin inventar nada:
///   · om-research (github.com/alkersan/om-research, licencia MIT, 2025-2026): el Osmo Mobile habla DUML (el protocolo de DJI)
///     por Bluetooth de baja energía en el servicio FFF0: se escribe en FFF5 y se escucha en FFF4.
///     Su programa de prueba giró un OM2, un OM3 y un OM4 desde una computadora, sin emparejar ni pedir llave.
///   · DJI Onboard SDK (dji_gimbal.hpp, AngleData y SpeedData): ángulos en décimas de grado (yaw, roll, pitch), el byte de
///     modo (bit 0: 1 = absoluto, 0 = relativo; bit 2: no tocar el roll), la duración en décimas de segundo, y la velocidad
///     en décimas de grado por segundo con el bit 7 = «tomar el control» (0x80). Coincide byte a byte con om-research.
///   · Los dos CRC de DUML (CRC-8 con semilla 0x77 y CRC-16 con semilla 0x3692, ambos reflejados) son los de siempre de DJI;
///     las pruebas comparan los paquetes contra los que arma om-research.
/// Lo que NO está probado en público: los botones y el joystick del OM3 por este canal, y la batería (om-research la lee del
/// comando 05·06, sin documentarla). Por eso el explorador muestra crudo todo lo que llega y deja marcar qué tocó Juan.
enum Estab {
    // MARK: - Servicio y características (om-research: gimbal.py y misc/attributes.md)

    static let servicio = "FFF0"
    static let escucha = "FFF4"    // notify: lo que manda el estabilizador
    static let escribe = "FFF5"    // write: los comandos de giro

    // MARK: - CRC de DUML

    /// CRC-8 de la cabecera (los 3 primeros bytes): polinomio 0x31 reflejado (0x8C), semilla 0x77.
    static func crc8(_ b: [UInt8]) -> UInt8 {
        var c: UInt8 = 0x77
        for x in b {
            c ^= x
            for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0x8C : c >> 1 }
        }
        return c
    }

    /// CRC-16 del paquete entero menos los 2 últimos bytes: polinomio 0x1021 reflejado (0x8408), semilla 0x3692.
    static func crc16(_ b: [UInt8]) -> UInt16 {
        var c: UInt16 = 0x3692
        for x in b {
            c ^= UInt16(x)
            for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0x8408 : c >> 1 }
        }
        return c
    }

    // MARK: - Armar un paquete

    /// Quién manda y quién recibe (como en om-research): 0x02 = la app, 0x04 = el estabilizador.
    static let deApp: UInt8 = 0x02
    static let alEstabilizador: UInt8 = 0x04
    /// Conjunto de comandos del estabilizador (gimbal).
    static let setEstabilizador: UInt8 = 0x04
    static let cmdAngulo: UInt8 = 0x14
    static let cmdVelocidad: UInt8 = 0x0C
    /// om-research manda siempre el número de paquete 1 (así giró el OM3): se respeta.
    static let seqProbado: UInt16 = 1

    /// Un paquete DUML v1: 55 · largo (10 bits) + versión · CRC-8 · emisor · receptor · número · tipo · conjunto · comando ·
    /// datos · CRC-16. Tipo 0x00 = pedido sin respuesta.
    static func paquete(conjunto: UInt8, cmd: UInt8, datos: [UInt8], seq: UInt16 = seqProbado,
                        emisor: UInt8 = deApp, receptor: UInt8 = alEstabilizador, tipo: UInt8 = 0x00) -> [UInt8] {
        let largo = 13 + datos.count
        var p: [UInt8] = [0x55, UInt8(largo & 0xFF), UInt8((largo >> 8) & 0x03) | 0x04]
        p.append(crc8(p))
        p += [emisor, receptor, UInt8(seq & 0xFF), UInt8(seq >> 8), tipo, conjunto, cmd]
        p += datos
        let c = crc16(p)
        p += [UInt8(c & 0xFF), UInt8(c >> 8)]
        return p
    }

    enum Modo: UInt8 {
        case relativo = 0x04    // desde donde está; el roll no se toca
        case absoluto = 0x05    // al ángulo pedido (0, 0, 0 = al frente); el roll no se toca
        case velocidad = 0x80   // gira a esa velocidad («tomar el control»)
    }

    // Topes del DJI Onboard SDK (décimas de grado y de grado por segundo).
    static let topeYaw = 3200
    static let topeRoll = 350
    static let pitchMin = -900
    static let pitchMax = 300
    static let topeVelocidad = 1800

    static func i16(_ v: Int) -> [UInt8] {
        let x = UInt16(bitPattern: Int16(v))
        return [UInt8(x & 0xFF), UInt8(x >> 8)]
    }

    /// Girar: yaw, pitch y roll en décimas de grado (o de grado por segundo con .velocidad); tiempo en décimas de segundo.
    /// Los datos van en el orden yaw · roll · pitch · modo · tiempo (om-research y el Onboard SDK).
    static func girar(yaw: Int, pitch: Int = 0, roll: Int = 0, tiempo: Int, modo: Modo) -> [UInt8] {
        let y: Int, p: Int, r: Int
        if modo == .velocidad {
            y = min(max(yaw, -topeVelocidad), topeVelocidad)
            p = min(max(pitch, -topeVelocidad), topeVelocidad)
            r = min(max(roll, -topeVelocidad), topeVelocidad)
        } else {
            y = min(max(yaw, -topeYaw), topeYaw)
            p = min(max(pitch, pitchMin), pitchMax)
            r = min(max(roll, -topeRoll), topeRoll)
        }
        let t = UInt8(min(max(tiempo, 0), 255))
        let datos = i16(y) + i16(r) + i16(p) + [modo.rawValue, t]
        return paquete(conjunto: setEstabilizador, cmd: modo == .velocidad ? cmdVelocidad : cmdAngulo, datos: datos)
    }

    /// Partir en pedazos del tamaño que acepta el teléfono por escritura (20 bytes si no se sabe).
    static func pedazos(_ b: [UInt8], de n: Int) -> [[UInt8]] {
        let k = max(1, n)
        return stride(from: 0, to: b.count, by: k).map { Array(b[$0..<min($0 + k, b.count)]) }
    }

    // MARK: - Los botones del explorador (despacio: 15° o 15°/s)

    enum Orden: String, CaseIterable {
        case izquierda, parar, derecha, pasoIzquierda, pasoDerecha, centrar

        var titulo: String {
            switch self {
            case .izquierda: return "Izquierda despacio"
            case .parar: return "Parar"
            case .derecha: return "Derecha despacio"
            case .pasoIzquierda: return "15° a la izquierda"
            case .pasoDerecha: return "15° a la derecha"
            case .centrar: return "Centrar"
            }
        }

        /// En el Onboard SDK el yaw positivo gira a la derecha visto desde arriba; si el OM3 va al revés, se marca «al revés».
        var bytes: [UInt8] {
            switch self {
            case .izquierda: return Estab.girar(yaw: -150, tiempo: 10, modo: .velocidad)
            case .parar: return Estab.girar(yaw: 0, tiempo: 10, modo: .velocidad)
            case .derecha: return Estab.girar(yaw: 150, tiempo: 10, modo: .velocidad)
            case .pasoIzquierda: return Estab.girar(yaw: -150, tiempo: 10, modo: .relativo)
            case .pasoDerecha: return Estab.girar(yaw: 150, tiempo: 10, modo: .relativo)
            case .centrar: return Estab.girar(yaw: 0, tiempo: 20, modo: .absoluto)
            }
        }
    }

    // MARK: - Leer lo que llega

    struct Paquete: Equatable {
        var emisor: UInt8
        var receptor: UInt8
        var seq: UInt16
        var tipo: UInt8
        var conjunto: UInt8
        var cmd: UInt8
        var datos: [UInt8]
        var crcBien: Bool
        var crudo: [UInt8]
    }

    /// Junta lo que llega por FFF4 (puede venir partido) y saca los paquetes DUML completos; lo que no empieza con 0x55 se tira.
    struct Lector {
        private(set) var buffer: [UInt8] = []
        static let maxBuffer = 4096

        mutating func meter(_ b: [UInt8]) -> [Paquete] {
            buffer += b
            if buffer.count > Lector.maxBuffer { buffer.removeFirst(buffer.count - Lector.maxBuffer) }
            var out: [Paquete] = []
            while !buffer.isEmpty {
                guard buffer[0] == 0x55 else {
                    if let i = buffer.firstIndex(of: 0x55) { buffer.removeFirst(i) } else { buffer.removeAll() }
                    continue
                }
                guard buffer.count >= 4 else { break }
                let largo = Int(buffer[1]) | (Int(buffer[2] & 0x03) << 8)
                // Cabecera mala o largo imposible: se salta este 0x55 y se busca el siguiente.
                if Estab.crc8(Array(buffer[0..<3])) != buffer[3] || largo < 13 {
                    buffer.removeFirst()
                    continue
                }
                guard buffer.count >= largo else { break }
                let p = Array(buffer[0..<largo])
                buffer.removeFirst(largo)
                let c = Estab.crc16(Array(p[0..<(largo - 2)]))
                out.append(Paquete(emisor: p[4], receptor: p[5], seq: UInt16(p[6]) | (UInt16(p[7]) << 8), tipo: p[8],
                                   conjunto: p[9], cmd: p[10], datos: Array(p[11..<(largo - 2)]),
                                   crcBien: p[largo - 2] == UInt8(c & 0xFF) && p[largo - 1] == UInt8(c >> 8), crudo: p))
            }
            return out
        }
    }

    /// Lo que se sabe (o se cree) de cada comando. «probable» = una sola fuente, sin probar aquí.
    static func nombre(conjunto: UInt8, cmd: UInt8) -> String {
        switch (conjunto, cmd) {
        case (0x04, 0x14): return "girar a un ángulo"
        case (0x04, 0x0C): return "girar a una velocidad"
        case (0x05, 0x06): return "batería (probable)"
        default: return ""
        }
    }

    /// Batería según om-research: el primer dato es el porcentaje y el último dice si carga. nil si no tiene sentido.
    static func bateria(_ p: Paquete) -> (porcentaje: Int, cargando: Bool)? {
        guard p.conjunto == 0x05, p.cmd == 0x06, let primero = p.datos.first, primero <= 100 else { return nil }
        return (Int(primero), p.datos.last == 1)
    }

    static func hx(_ v: UInt8) -> String { String(format: "%02x", v) }

    /// Una línea del registro en vivo: «04→02 · 05·06 batería (probable) · 5a 00 01».
    static func describir(_ p: Paquete) -> String {
        let n = nombre(conjunto: p.conjunto, cmd: p.cmd)
        var t = hx(p.emisor) + "→" + hx(p.receptor) + " · " + hx(p.conjunto) + "·" + hx(p.cmd) + (n.isEmpty ? "" : " " + n)
        t += " · " + (p.datos.isEmpty ? "sin datos" : p.datos.prefix(24).map(hx).joined(separator: " "))
        if !p.crcBien { t += " · CRC malo" }
        return t
    }

    /// Cuántas veces llegó cada comando («05·06» → 12): sirve para ver cuál cambia al tocar el joystick.
    static func contar(_ ps: [Paquete]) -> [String: Int] {
        var r: [String: Int] = [:]
        for p in ps { r[hx(p.conjunto) + "·" + hx(p.cmd), default: 0] += 1 }
        return r
    }

    // MARK: - Qué es este aparato

    /// ¿Parece un Osmo? Por el nombre (DJI, OM, Osmo) o porque anuncia el servicio FFF0.
    static func pareceOsmo(nombre: String, servicios: [String]) -> Bool {
        if servicios.contains(where: { DiagAnillo.corto($0) == servicio }) { return true }
        let u = nombre.uppercased()
        if u.contains("OSMO") || u.contains("DJI") { return true }
        return u.range(of: "(^|[^A-Z])OM ?[0-9]", options: .regularExpression) != nil
    }

    enum Veredicto: String { case listo = "propio", sinEscribir = "estandar", nada }

    /// listo = tiene FFF0 con FFF4 y FFF5 (se puede mandar el giro). Las claves son las del Hub (anilloBleOrdenar_).
    static func veredicto(_ servicios: [DiagAnillo.Servicio]) -> Veredicto {
        if servicios.isEmpty { return .nada }
        guard let s = servicios.first(where: { DiagAnillo.corto($0.uuid) == servicio }) else { return .sinEscribir }
        let cs = s.caracteristicas.map { DiagAnillo.corto($0.uuid) }
        return cs.contains(escucha) && cs.contains(escribe) ? .listo : .sinEscribir
    }

    static func textoVeredicto(_ v: Veredicto) -> String {
        switch v {
        case .listo: return "Tiene el canal de DJI (FFF0: escucha en FFF4, escribe en FFF5). Prueba los botones de giro."
        case .sinEscribir: return "No tiene el canal de DJI (FFF0 con FFF4 y FFF5): no se le pueden mandar giros por aquí. ¿Está cerrada la app Mimo?"
        case .nada: return "No se encontró ningún servicio. Cierra Mimo, acerca el estabilizador y vuelve a intentar."
        }
    }

    // MARK: - El registro para el Hub (mismo formato que el del anillo: anilloBleOrdenar_)

    /// Lo que Juan marca en pantalla. Cada uno cabe en los 20 caracteres del Hub.
    static let gestos = ["joystick", "botón M", "gatillo", "lo giré a mano", "se movió bien", "al revés", "no se movió"]

    static func registro(_ d: DiagAnillo.Dispositivo, servicios: [DiagAnillo.Servicio], eventos: [DiagAnillo.Evento],
                         marcas: [DiagAnillo.Marca], fecha: Date, app: String) -> [String: Any] {
        // Se arma con el del anillo (quita el nombre de una persona, topes, hex) y se cambia el veredicto por el del Osmo.
        var r = DiagAnillo.registro(d, servicios: servicios, eventos: eventos, marcas: marcas, fecha: fecha, app: app)
        let v = veredicto(servicios)
        r["veredicto"] = ["clave": v.rawValue, "texto": textoVeredicto(v)]
        // «sin_datos» del anillo cuenta marcas sin nada en 3 s; en el Osmo cuenta igual (¿llegó algo al tocar el joystick?).
        return DiagAnillo.recortar(r)
    }
}
