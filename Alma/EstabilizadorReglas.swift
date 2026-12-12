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
///   · hackathon_sciencespo_2026 (github.com/zach0028, nov-2026), probado en un OM3: centrar (04·4C 01 01), dormir o despertar
///     (04·0D b5 2a, alterna), vertical ↔ horizontal (04·3A 01 00) y la actitud (04·05). dji-firmware-tools pone los nombres.
/// Lo que NO está probado en público: los botones y el joystick del OM3 por este canal, la batería (om-research la lee del
/// comando 05·06, sin documentarla) y el modo Sport (no hay bytes). Por eso el explorador muestra crudo todo lo que llega y
/// deja marcar qué tocó Juan. Primera prueba de Juan (11-dic-2026): el canal funciona y los giros se mueven; «Centrar» (con
/// ángulo absoluto 0) no centró, y el registro perdió los botones (solo cabían los últimos 69 paquetes, casi todos el latido
/// 04·57). Fase 1b: el registro sin repetidos y con ±3 s alrededor de cada marca, el centrar de verdad, los candidatos de la
/// segunda vuelta y las reglas del Servicio del estabilizador (EstabilizadorServicio.swift): Sport y reposo automáticos.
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
        case relativoConRoll = 0x00   // desde donde está, también el roll (bits del modo del Onboard SDK: bit 2 = no tocar el roll)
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

    // MARK: - Más comandos del estabilizador (fase 1b, Juan 11-dic-2026)

    /// Los nombres son los de dji-firmware-tools (comm_dissector, dji-dumlv1-gimbal.lua); los bytes, de hackathon_sciencespo_2026
    /// (src/hackathon_osmo/hardware/osmo_ble.py y duml.py), que dice haberlos probado en un OM3. Nada inventado.
    static let cmdModo: UInt8 = 0x4C          // «Gimbal Reset And Set Mode»: modo · orden
    static let cmdReposo: UInt8 = 0x0D        // «Suspend/Resume»
    static let cmdOrientacion: UInt8 = 0x3A   // «Rotate Camera X Axis»
    static let cmdActitud: UInt8 = 0x05       // «Params Get / Push Position»
    static let cmdBotones: UInt8 = 0x57       // «Handheld Stick State Get/Push» (sin documentar: llega ~20 veces por segundo)
    static let cmdCalibrar: UInt8 = 0x08      // «Gimbal Calibration» (AutoCalibration), de un Phantom 3 / Spark: sin probar en un OM3
    /// ¿La segunda prueba de Juan confirmó que 04·08 es la autocalibración del OM3? Hasta entonces «Calibrar» no la manda
    /// (solo el barrido de Alma con 04·14, CentroReglas.swift); queda como candidata en el explorador.
    static let autocalibracionProbada = false
    /// Tipo 0x40 = pedido con respuesta: el estabilizador contesta con el mismo número de paquete.
    static let conRespuesta: UInt8 = 0x40

    /// El comando de Sport: no hay bytes públicos (ni om-research, ni dji-firmware-tools, ni los demás). nil hasta que se sepa;
    /// el Servicio del estabilizador decide igual cuándo pasaría a Sport y lo anota, sin mandar nada.
    static let comandoSport: [UInt8]? = nil

    // MARK: - Los botones del explorador

    enum Orden: String, CaseIterable {
        case izquierda, parar, derecha, pasoIzquierda, pasoDerecha, centrar
        case dormirAlterna, dormir, orientacion, modo0, modo1, calibrar

        /// Los de giro (despacio: 15° o 15°/s) y «Centrar».
        static let giros: [Orden] = [.izquierda, .parar, .derecha, .pasoIzquierda, .pasoDerecha, .centrar]
        /// Los candidatos de la segunda vuelta: públicos, pero sin probar en el OM3 de Juan.
        static let candidatos: [Orden] = [.dormirAlterna, .dormir, .orientacion, .modo0, .modo1, .calibrar]

        var titulo: String {
            switch self {
            case .izquierda: return "Izquierda despacio"
            case .parar: return "Parar"
            case .derecha: return "Derecha despacio"
            case .pasoIzquierda: return "15° a la izquierda"
            case .pasoDerecha: return "15° a la derecha"
            case .centrar: return "Centrar"
            case .dormirAlterna: return "Dormir o despertar"
            case .dormir: return "Dormir (otro)"
            case .orientacion: return "Vertical ↔ horizontal"
            case .modo0: return "Modo 0"
            case .modo1: return "Modo 1"
            case .calibrar: return "Calibrar (04·08)"
            }
        }

        /// De dónde sale cada uno (se ve en el explorador).
        var fuente: String {
            switch self {
            case .izquierda, .parar, .derecha, .pasoIzquierda, .pasoDerecha: return "om-research"
            case .centrar: return "04·4C 01 01, probado en un OM3 (hackathon_sciencespo_2026)"
            case .dormirAlterna: return "04·0D b5 2a: alterna dormir y despertar en un OM3 (hackathon_sciencespo_2026)"
            case .dormir: return "04·0D f2 7e: «suspender» de otro aparato DJI (dji-firmware-tools); sin probar en un OM3"
            case .orientacion: return "04·3A 01 00, probado en un OM3 (hackathon_sciencespo_2026)"
            case .modo0: return "04·4C 00 00: Follow o Lock (las fuentes no coinciden)"
            case .modo1: return "04·4C 01 00: Lock o Follow (las fuentes no coinciden)"
            case .calibrar: return "04·08 00: «Gimbal Calibration», la autocalibración que lanza la app de DJI en un Phantom 3 (dji-firmware-tools); sin probar en un OM3. Ponlo quieto en la mesa antes"
            }
        }

        /// En el Onboard SDK el yaw positivo gira a la derecha visto desde arriba; si el OM3 va al revés, se marca «al revés».
        /// Los giros van con el número de paquete 1, como om-research (así giró el OM3 de Juan); los demás piden respuesta y
        /// llevan su propio número, para que el estabilizador no los tome por un reenvío.
        func paquete(seq: UInt16) -> [UInt8] {
            let e = Estab.setEstabilizador
            switch self {
            case .izquierda: return Estab.girar(yaw: -150, tiempo: 10, modo: .velocidad)
            case .parar: return Estab.girar(yaw: 0, tiempo: 10, modo: .velocidad)
            case .derecha: return Estab.girar(yaw: 150, tiempo: 10, modo: .velocidad)
            case .pasoIzquierda: return Estab.girar(yaw: -150, tiempo: 10, modo: .relativo)
            case .pasoDerecha: return Estab.girar(yaw: 150, tiempo: 10, modo: .relativo)
            case .centrar: return Estab.paquete(conjunto: e, cmd: Estab.cmdModo, datos: [0x01, 0x01], seq: seq, tipo: Estab.conRespuesta)
            case .dormirAlterna: return Estab.paquete(conjunto: e, cmd: Estab.cmdReposo, datos: [0xB5, 0x2A], seq: seq, tipo: Estab.conRespuesta)
            case .dormir: return Estab.paquete(conjunto: e, cmd: Estab.cmdReposo, datos: [0xF2, 0x7E], seq: seq, tipo: Estab.conRespuesta)
            case .orientacion: return Estab.paquete(conjunto: e, cmd: Estab.cmdOrientacion, datos: [0x01, 0x00], seq: seq, tipo: Estab.conRespuesta)
            case .modo0: return Estab.paquete(conjunto: e, cmd: Estab.cmdModo, datos: [0x00, 0x00], seq: seq, tipo: Estab.conRespuesta)
            case .modo1: return Estab.paquete(conjunto: e, cmd: Estab.cmdModo, datos: [0x01, 0x00], seq: seq, tipo: Estab.conRespuesta)
            // dji-firmware-tools (dji-dumlv1-gimbal.lua, 0x08): un byte con la rutina; 0x00 = «JointCoarse», la primera.
            case .calibrar: return Estab.paquete(conjunto: e, cmd: Estab.cmdCalibrar, datos: [0x00], seq: seq, tipo: Estab.conRespuesta)
            }
        }

        var bytes: [UInt8] { paquete(seq: Estab.seqProbado) }
    }

    /// Por qué el «Centrar» de antes (ángulo absoluto 0, 0, 0) no centró: en modo absoluto el 0 no es «al frente del mango»
    /// sino el cero de la referencia del estabilizador (el Onboard SDK de DJI dice que depende de cómo esté configurado), y en
    /// Follow el estabilizador sigue al mango igual. osmobile (docs/protocol.md) ya avisaba: «no igualar absoluto 0 con
    /// recentrar». Recentrar es otra orden: 04·4C con el segundo byte en 01 (el «reset» de «Reset And Set Mode»).

    /// El número de paquete siguiente (1…65535; el 0 se salta).
    static func siguiente(_ s: UInt16) -> UInt16 { s == UInt16.max ? 1 : s + 1 }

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
        case (0x04, 0x4C): return "centrar o modo"
        case (0x04, 0x0D): return "dormir o despertar"
        case (0x04, 0x3A): return "vertical ↔ horizontal"
        case (0x04, 0x05): return "actitud (probable)"
        case (0x04, 0x57): return "botones y joystick (probable)"
        case (0x04, 0x27): return "estado anormal (probable)"
        case (0x04, 0x08): return "calibración (probable)"
        case (0x04, 0x30): return "estado de la autocalibración (probable)"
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
        if p.tipo & 0x80 != 0 { t += " (respuesta)" }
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

    // MARK: - La actitud (04·05), como la lee hackathon_sciencespo_2026 en un OM3

    struct Actitud: Equatable {
        var pitch: Double   // grados; dormido, el teléfono cae (pitch < −25°)
        var roll: Double
        var yaw: Double
        var cuaternion: Bool   // true = de los 4 números del giro (datos de 40 bytes o más)
    }

    static func s16(_ b: [UInt8], _ i: Int) -> Int {
        Int(Int16(bitPattern: UInt16(b[i]) | (UInt16(b[i + 1]) << 8)))
    }

    static func f32(_ b: [UInt8], _ i: Int) -> Double {
        let u = UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
        return Double(Float(bitPattern: u))
    }

    /// Datos de 40 bytes o más: cuaternión (qx, qy, qz, qw en float) desde el byte 24, si mide ~1; si no mide 1, nada.
    /// Más cortos: pitch, roll, yaw en décimas de grado desde el byte 0. Igual que hackathon_sciencespo_2026 (osmo_ble.py).
    static func actitud(_ p: Paquete) -> Actitud? {
        guard p.conjunto == setEstabilizador, p.cmd == cmdActitud, p.emisor == alEstabilizador, p.crcBien else { return nil }
        let d = p.datos
        if d.count >= 40 {
            let qx = f32(d, 24), qy = f32(d, 28), qz = f32(d, 32), qw = f32(d, 36)
            let n2: Double = qx * qx + qy * qy + qz * qz + qw * qw
            let n = n2.squareRoot()
            guard n > 0.9, n < 1.1 else { return nil }
            let g: Double = 180 / Double.pi
            let sinr: Double = 2 * (qw * qx + qy * qz)
            let cosr: Double = 1 - 2 * (qx * qx + qy * qy)
            let sinp: Double = min(1, max(-1, 2 * (qw * qy - qz * qx)))
            let siny: Double = 2 * (qw * qz + qx * qy)
            let cosy: Double = 1 - 2 * (qy * qy + qz * qz)
            return Actitud(pitch: asin(sinp) * g, roll: atan2(sinr, cosr) * g, yaw: atan2(siny, cosy) * g, cuaternion: true)
        }
        guard d.count >= 6 else { return nil }
        return Actitud(pitch: Double(s16(d, 0)) / 10, roll: Double(s16(d, 2)) / 10, yaw: Double(s16(d, 4)) / 10, cuaternion: false)
    }

    /// ¿Está despierto? Dormido, el teléfono cae: pitch < −25° (la misma regla de hackathon_sciencespo_2026). nil = no se sabe.
    static func despierto(_ a: Actitud?) -> Bool? {
        guard let a else { return nil }
        return a.pitch >= -25
    }

    /// ¿El estabilizador puso el teléfono horizontal? Solo con el cuaternión: |yaw| > 135° horizontal; 70–115° con |pitch| < 25°
    /// vertical; lo demás (dormido, a medio girar) no se sabe. La regla es de hackathon_sciencespo_2026.
    static func horizontal(_ a: Actitud?) -> Bool? {
        guard let a, a.cuaternion else { return nil }
        let y = abs(a.yaw)
        if y > 135 { return true }
        if y >= 70, y <= 115, abs(a.pitch) < 25 { return false }
        return nil
    }

    /// La diferencia entre dos ángulos en grados (0…180), dando la vuelta por 360.
    static func angulo(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }

    static func diferencia(_ a: Actitud, _ b: Actitud) -> Double {
        max(angulo(a.pitch, b.pitch), angulo(a.roll, b.roll), angulo(a.yaw, b.yaw))
    }

    static func textoActitud(_ a: Actitud) -> String {
        String(format: "pitch %.0f° · roll %.0f° · yaw %.0f°", a.pitch, a.roll, a.yaw) + (a.cuaternion ? "" : " (corto)")
    }

    // MARK: - Botones y joystick (04·57)

    /// ¿Es el paquete de botones y joystick que manda el estabilizador ~20 veces por segundo?
    static func esBotones(_ p: Paquete) -> Bool {
        p.conjunto == setEstabilizador && p.cmd == cmdBotones && p.emisor != deApp && p.crcBien
    }

    /// Qué bytes cambiaron, para ver en vivo qué hace cada botón: «byte 5: 00→40».
    static func cambios(_ a: [UInt8], _ b: [UInt8]) -> String {
        var partes: [String] = []
        for i in 0..<max(a.count, b.count) {
            let x: UInt8? = i < a.count ? a[i] : nil
            let y: UInt8? = i < b.count ? b[i] : nil
            if x != y { partes.append("byte \(i): " + (x.map { hx($0) } ?? "–") + "→" + (y.map { hx($0) } ?? "–")) }
        }
        return partes.isEmpty ? "igual" : partes.joined(separator: ", ")
    }

    enum Boton: String, CaseIterable { case m = "botón M", gatillo }

    /// Dónde está un botón en los datos de 04·57: el byte y el bit.
    struct Bit: Equatable {
        var byte: Int
        var mascara: UInt8
    }

    /// Qué bit de 04·57 es cada botón. Nadie lo publicó y el registro de la primera prueba perdió esos paquetes: queda vacío
    /// hasta la segunda vuelta de Juan (marcas «M ×1», «gatillo ×1»…). Vacío = el servicio no interpreta botones.
    static let mapaBotones: [Boton: Bit] = [:]

    static func apretado(_ datos: [UInt8], _ b: Bit) -> Bool? {
        guard b.byte >= 0, b.byte < datos.count else { return nil }
        return datos[b.byte] & b.mascara != 0
    }

    enum Gesto: Equatable {
        case toques(Int)            // 1, 2, 3 toques seguidos
        case mantener(antes: Int)   // apretado y sostenido, después de `antes` toques
    }

    /// Cuenta toques de un botón: toques seguidos con menos de `pausa` entre uno y otro; sostenido más de `largo` = mantener.
    struct Toques {
        static let pausa = 0.45
        static let largo = 0.7
        private(set) var apretado = false
        private var abajo = 0.0
        private var soltado = -100.0
        private var n = 0
        private var yaLargo = false
        /// Cuándo fue la primera presión de la serie (para la doble presión del gatillo: el centro es donde miraba antes).
        private(set) var primero = -100.0

        /// Cuando el botón cambia (apretado o suelto). Devuelve «mantener» si se soltó después de sostenerlo y no se había avisado.
        mutating func cambia(_ ap: Bool, t: Double) -> Gesto? {
            guard ap != apretado else { return nil }
            apretado = ap
            if ap {
                if t - soltado > Toques.pausa { n = 0 }
                if n == 0 { primero = t }
                abajo = t
                yaLargo = false
                return nil
            }
            if yaLargo { n = 0; soltado = -100; return nil }
            if t - abajo >= Toques.largo {
                let g = Gesto.mantener(antes: n)
                n = 0; soltado = -100
                return g
            }
            n += 1
            soltado = t
            return nil
        }

        /// Seguido (cada ~0,1 s): los toques, cuando pasó la pausa sin otro; «mantener», apenas dura lo suficiente.
        mutating func revisar(t: Double) -> Gesto? {
            if apretado {
                guard !yaLargo, t - abajo >= Toques.largo else { return nil }
                yaLargo = true
                let g = Gesto.mantener(antes: n)
                n = 0
                return g
            }
            guard n > 0, t - soltado > Toques.pausa else { return nil }
            let g = Gesto.toques(n)
            n = 0
            return g
        }
    }

    enum Accion: String, Equatable {
        case centrar, orientacion, reposo, sport
    }

    /// Lo mismo que hace DJI Mimo (Juan, 11-dic-2026): gatillo ×2 = centrar; gatillo ×2 y mantener = Sport;
    /// M ×2 = vertical ↔ horizontal; M ×3 = modo reposo.
    static func accion(_ b: Boton, _ g: Gesto) -> Accion? {
        switch (b, g) {
        case (.gatillo, .toques(2)): return .centrar
        case (.gatillo, .mantener(let antes)) where antes >= 1: return .sport
        case (.m, .toques(2)): return .orientacion
        case (.m, .toques(3)): return .reposo
        default: return nil
        }
    }

    /// Las acciones de botón que manda la app misma. Vacío: el estabilizador las hace solo (osmobile, docs/protocol.md: centrar
    /// «puede pasar dentro del estabilizador»). Si la segunda prueba muestra que con Mimo cerrada no lo hace, se agregan aquí.
    /// Nunca las dos: «vertical ↔ horizontal» y «dormir» alternan, y hechas dos veces se desharían.
    static let laAppLoManda: Set<Accion> = []

    /// El paquete de cada acción (nil = no hay bytes públicos: Sport).
    static func paquete(_ a: Accion, seq: UInt16) -> [UInt8]? {
        switch a {
        case .centrar: return Orden.centrar.paquete(seq: seq)
        case .orientacion: return Orden.orientacion.paquete(seq: seq)
        case .reposo: return Orden.dormirAlterna.paquete(seq: seq)
        case .sport: return comandoSport
        }
    }

    // MARK: - Modo Sport automático (con histéresis)

    /// Mucho movimiento (caminar rápido, sacudidas) → Sport; cuando se calma, vuelve a como estaba. Se mide la aceleración del
    /// iPhone sin la gravedad (en g), con un promedio suave. Para que no salte a cada rato: entra sobre `entra` sostenido
    /// `entraTras` segundos y sale bajo `sale` (más bajo) sostenido `saleTras` (más largo).
    struct Sport {
        static let entra = 0.35
        static let sale = 0.12
        static let entraTras = 1.5
        static let saleTras = 8.0
        static let suave = 0.5   // segundos del promedio

        enum Cambio: Equatable { case entrar, salir }

        private(set) var activo = false
        private(set) var nivel = 0.0
        private var desde: Double?
        private var ultimo: Double?

        mutating func medir(_ g: Double, t: Double) -> Cambio? {
            let dt: Double = ultimo.map { max(0, min(1, t - $0)) } ?? 0
            ultimo = t
            let a: Double = dt <= 0 ? 1 : min(1, dt / Sport.suave)
            nivel += a * (g - nivel)
            let pasa = activo ? nivel < Sport.sale : nivel > Sport.entra
            guard pasa else { desde = nil; return nil }
            let d0 = desde ?? t
            desde = d0
            guard t - d0 >= (activo ? Sport.saleTras : Sport.entraTras) else { return nil }
            activo.toggle()
            desde = nil
            return activo ? .entrar : .salir
        }
    }

    // MARK: - Reposo automático

    /// Después de un rato sin uso, a dormir (Juan, 11-dic-2026). Valor de fábrica: 10 minutos (se cambia aquí).
    /// Uso = el iPhone se movió, el estabilizador giró más de `giro` grados, o Alma le mandó algo. Se manda una sola vez por
    /// cada rato sin uso y solo si está despierto: 04·0D b5 2a ALTERNA (si ya dormía, lo despertaría).
    struct Reposo {
        static let tras: Double = 600
        static let giro: Double = 5
        private(set) var ultimoUso: Double
        private(set) var mandado = false
        private var referencia: Actitud?

        init(t: Double) { ultimoUso = t }

        mutating func uso(t: Double) {
            ultimoUso = t
            mandado = false
        }

        /// Cada actitud nueva: si se movió más de `giro` grados desde la última vez que se usó, cuenta como uso.
        mutating func actitud(_ a: Actitud, t: Double) {
            guard let r = referencia else { referencia = a; return }
            if Estab.diferencia(r, a) > Reposo.giro { referencia = a; uso(t: t) }
        }

        mutating func toca(t: Double, despierto: Bool?) -> Bool {
            guard !mandado, t - ultimoUso >= Reposo.tras, despierto == true else { return false }
            mandado = true
            return true
        }
    }

    // MARK: - Vertical u horizontal (para el Giro del inicio y del Tablero)

    /// Por la gravedad que mide el iPhone. Los nombres son los de la pantalla (UIInterfaceOrientation): con la gravedad hacia
    /// x negativo el aparato está «landscapeLeft» y la pantalla «landscapeRight».
    enum Lado: String, Equatable {
        case vertical, horizontalDerecha, horizontalIzquierda
        var texto: String { self == .vertical ? "vertical" : "horizontal" }
    }

    /// ¿Se fuerza la pantalla de Alma a ese lado? Solo si el estabilizador dice lo mismo que el iPhone (si no se sabe, no): así
    /// no se le gira la pantalla a Juan cuando mueve el teléfono en la mano con el estabilizador en la mesa.
    static func girarPantalla(lado: Lado, estabilizador horizontal: Bool?) -> Bool {
        guard let h = horizontal else { return false }
        return h == (lado != .vertical)
    }

    struct Orientacion {
        static let umbral = 0.75   // g en ese eje
        static let quieto = 0.6    // segundos estable antes de decidir
        private(set) var lado: Lado?
        private var candidato: Lado?
        private var desde = 0.0

        /// Devuelve el lado nuevo cuando cambia y se queda quieto; nil si no cambió o no se sabe (acostado, de cabeza).
        mutating func medir(gx: Double, gy: Double, t: Double) -> Lado? {
            var l: Lado?
            if gy <= -Orientacion.umbral { l = .vertical }
            else if gx <= -Orientacion.umbral { l = .horizontalDerecha }
            else if gx >= Orientacion.umbral { l = .horizontalIzquierda }
            guard let nuevo = l, nuevo != lado else { candidato = nil; return nil }
            if candidato != nuevo { candidato = nuevo; desde = t; return nil }
            guard t - desde >= Orientacion.quieto else { return nil }
            lado = nuevo
            candidato = nil
            return nuevo
        }
    }

    // MARK: - Sin repetidos (para que el registro guarde lo importante)

    /// ¿Dice lo mismo? Sin contar el número de paquete ni el CRC. La batería, solo por el porcentaje; la actitud, si se movió
    /// menos de 2°. El latido de 04·57 (00 00 00 00 01 00, 20 veces por segundo) sale una vez y luego solo cuando cambia.
    static func igual(_ a: Paquete, _ b: Paquete) -> Bool {
        guard a.crcBien, b.crcBien, a.tipo == b.tipo else { return false }
        if a.conjunto == 0x05, a.cmd == 0x06 { return a.datos.first == b.datos.first }
        if let x = actitud(a), let y = actitud(b) { return diferencia(x, y) < 2 }
        return a.datos == b.datos
    }

    /// Deja pasar un paquete solo si dice algo distinto del último que pasó de su mismo comando.
    struct Filtro {
        private var ultimo: [String: Paquete] = [:]
        private(set) var repetidos = 0

        mutating func nuevo(_ p: Paquete) -> Bool {
            let k = Estab.hx(p.emisor) + Estab.hx(p.receptor) + Estab.hx(p.conjunto) + Estab.hx(p.cmd)
            if let a = ultimo[k], Estab.igual(a, p) { repetidos += 1; return false }
            ultimo[k] = p
            return true
        }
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

    /// Lo que Juan marca en pantalla. Cada uno cabe en los 20 caracteres del Hub. Los de la segunda vuelta dicen cuántos toques.
    static let gestos = ["joystick", "lo giré a mano", "se movió bien", "al revés", "no se movió",
                         "M ×1", "M ×2", "M ×3", "gatillo ×1", "gatillo ×2", "gatillo ×2 mantener",
                         "centró bien", "se durmió", "se despertó", "giró a horizontal", "giró a vertical", "pasó a Sport", "se calibró"]

    /// Segundos antes y después de cada marca que se guardan siempre (Juan marca justo después del gesto).
    static let ventana: Double = 3
    /// Bytes en hex por paquete en el registro: 64 alcanzan para la actitud entera (58 bytes); el Hub guarda hasta 128.
    static let maxHex = 128
    /// Paquetes que se guardan en el teléfono mientras dura la prueba (ya sin repetidos).
    static let maxEventos = 3000
    /// Tope del registro del estabilizador: ~2 KB por marca (±3 s, con la actitud entera), así caben unas 14 marcas. El Hub lo
    /// guarda en partes (anillo.js, bleDiagEscribir_); el del anillo sigue en DiagAnillo.maxBytes.
    static let maxBytes = 30000

    static func hex(_ b: [UInt8]) -> String {
        String(b.map { String(format: "%02x", $0) }.joined().prefix(maxHex))
    }

    /// 0 = cerca de una marca (±3 s); 1 = algo que mandó Alma (FFF5); 2 = lo demás. Se recorta primero lo 2, lo más viejo.
    static func prioridad(_ e: DiagAnillo.Evento, _ marcas: [DiagAnillo.Marca]) -> Int {
        if marcas.contains(where: { abs($0.t - e.t) <= ventana }) { return 0 }
        return DiagAnillo.corto(e.caracteristica) == escribe ? 1 : 2
    }

    /// El registro: los eventos ya vienen sin repetidos (Filtro); `repetidos` dice cuántos se quitaron. Para que quepa en
    /// `maxBytes` se queda con lo de las marcas primero, luego lo que mandó Alma, luego lo más nuevo.
    static func registro(_ d: DiagAnillo.Dispositivo, servicios: [DiagAnillo.Servicio], eventos: [DiagAnillo.Evento],
                         marcas: [DiagAnillo.Marca], repetidos: Int = 0, fecha: Date, app: String,
                         maxBytes: Int = Estab.maxBytes) -> [String: Any] {
        // Se arma con el del anillo (quita el nombre de una persona, topes) y se cambia el veredicto por el del Osmo.
        var r = DiagAnillo.registro(d, servicios: servicios, eventos: [], marcas: marcas, fecha: fecha, app: app)
        let v = veredicto(servicios)
        r["veredicto"] = ["clave": v.rawValue, "texto": textoVeredicto(v)]
        let mks = Array(marcas.suffix(40))
        r["sin_datos"] = DiagAnillo.marcasSinDatos(mks, eventos)
        r["repetidos"] = repetidos
        r["eventos"] = [[String: Any]]()
        let base = DiagAnillo.tamano(r)
        // Cada evento con su tamaño en el JSON; se eligen por prioridad y, dentro de cada una, del más nuevo al más viejo.
        typealias Candidato = (i: Int, p: Int, o: [String: Any], n: Int)
        var todos: [Candidato] = []
        for (i, e) in eventos.enumerated() {
            let o: [String: Any] = ["t": DiagAnillo.redondo(e.t), "s": DiagAnillo.corto(e.servicio),
                                    "c": DiagAnillo.corto(e.caracteristica), "hex": String(e.hex.prefix(maxHex))]
            todos.append((i: i, p: prioridad(e, mks), o: o, n: DiagAnillo.tamano(o) + 1))
        }
        let orden = todos.sorted { (a: Candidato, b: Candidato) -> Bool in a.p != b.p ? a.p < b.p : a.i > b.i }
        var total = base
        var elegidos: [(i: Int, o: [String: Any])] = []
        for x in orden where elegidos.count < 600 && total + x.n <= maxBytes {
            elegidos.append((i: x.i, o: x.o))
            total += x.n
        }
        elegidos.sort { $0.i < $1.i }
        r["eventos"] = elegidos.map { $0.o }
        r["recortados"] = eventos.count - elegidos.count
        return DiagAnillo.recortar(r, maxBytes: maxBytes)
    }
}
