// JouleReglas.swift — la lógica pura del sous vide Joule original de ChefSteps (CS10001) por Bluetooth, sin la app ni la
// nube de Breville: armar y leer los mensajes protobuf a mano (solo los campos que se usan, sin SwiftProtobuf), el sobre de
// cada mensaje (manija, remitente, destinatario), la dirección del Joule en su anuncio y qué paso de la cocción se muestra.
//
// Portado de joule-ble (https://github.com/arcsur/joule-ble, versión c45f1f4: src/joule_ble/client.py, const.py, parser.py,
// proto/joule.proto y docs/PROTOCOL.md), Copyright de sus autores, bajo la Licencia Apache 2.0
// (http://www.apache.org/licenses/LICENSE-2.0). Se distribuye «tal cual», sin garantías.
// Cambios: traducido a Swift, solo el perfil ChefSteps (700b4321-…) y solo los mensajes de la rebanada 1 (emparejar,
// temperatura, tiempo, iniciar, parar y la temperatura en vivo). Los bytes salen de joule.proto; las pruebas de
// Pruebas/Joule/main.swift comparan contra lo que produce el protobuf de joule-ble para los mismos mensajes.
//
// Lo de Bluetooth (CoreBluetooth, el llavero, el registro crudo) vive en Joule.swift; la página es hub.spacioam.com/alma/cocina.html.
import Foundation

enum JouleReglas {

    // MARK: - El perfil ChefSteps (const.py)

    static let servicio = "700B4321-9836-4383-A2B2-31A9098D1473"
    /// Se le escribe el StreamMessage entero, sin trocear, con respuesta (PROTOCOL.md: «unfragmented buffer, response=True»).
    static let escribir = "700B4322-9836-4383-A2B2-31A9098D1473"
    /// Guarda la respuesta pendiente: se lee cuando llega el aviso de 4325.
    static let leer = "700B4323-9836-4383-A2B2-31A9098D1473"
    /// Avisos de 4 bytes (un contador): cada aviso = hay un mensaje para leer en 4323.
    static let avisa = "700B4325-9836-4383-A2B2-31A9098D1473"
    /// ChefSteps en los datos de fabricante del anuncio (345 = 0x0159).
    static let fabricante: UInt16 = 345
    static let manijaFija: UInt32 = 2389
    static let remitenteFijo: [UInt8] = Array("ABCDABCD".utf8)
    static let destinoFijo: [UInt8] = Array("0".utf8)
    /// Cada 3 s un KeepAlive, o el Joule corta la conexión.
    static let cadaKeepAlive: TimeInterval = 3.0
    /// Tras suscribirse a los avisos, el radio del Joule pide ~0,5 s antes de aceptar mensajes.
    static let esperaRadio: TimeInterval = 0.5
    static let tempMin = 20.0
    static let tempMax = 99.0
    /// Esperas de respuesta (client.py): identificar 2,5 s por candidato, órdenes 10 s, emparejar 30 s.
    static let esperaIdentificar: TimeInterval = 2.5
    static let esperaOrden: TimeInterval = 10
    static let esperaEmparejar: TimeInterval = 30

    // MARK: - Números de campo (joule.proto)

    enum Campo {
        static let manija = 1, remitente = 5, destino = 6
        static let iniciar = 50, iniciarR = 51, cambiar = 52, cambiarR = 53
        static let parar = 60, pararR = 61
        static let empezarFeed = 70, empezarFeedR = 71, keepAlive = 72
        static let punto = 90, describirFeed = 95
        static let soltarComida = 102, soltarComidaR = 103, borrarError = 104, borrarErrorR = 105
        static let empezarLlave = 120, empezarLlaveR = 121, mandarLlave = 130, mandarLlaveR = 131
        static let identificar = 152, identificarR = 153
    }
    /// Resultados (enum Result): 0 = bien; 8 = estado inválido (ya está parado, o hay que parar antes de iniciar).
    static let resultadoBien = 0
    static let estadoInvalido = 8
    static let feedCocina: UInt32 = 1          // FeedType.COOK_DATA
    static let tipoManual = 0                  // ProgramType.MANUAL
    static let cambioNormal = 1                // UpdateProgramType.REGULAR

    // MARK: - Protobuf a mano (escribir)

    struct Escritor {
        private(set) var bytes: [UInt8] = []

        mutating func varint(_ v: UInt64) {
            var x = v
            while x >= 0x80 { bytes.append(UInt8(x & 0x7F) | 0x80); x >>= 7 }
            bytes.append(UInt8(x))
        }
        mutating func llave(_ campo: Int, _ tipo: Int) { varint(UInt64(campo) << 3 | UInt64(tipo)) }
        mutating func entero(_ campo: Int, _ v: UInt32) { llave(campo, 0); varint(UInt64(v)) }
        mutating func fijo32(_ campo: Int, _ v: UInt32) {
            llave(campo, 5)
            bytes += [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24 & 0xFF)]
        }
        mutating func flotante(_ campo: Int, _ v: Double) { fijo32(campo, Float(v).bitPattern) }
        mutating func datos(_ campo: Int, _ d: [UInt8]) { llave(campo, 2); varint(UInt64(d.count)); bytes += d }
    }

    /// El StreamMessage completo: manija (1), remitente (5), destinatario (6) y el mensaje en su campo, en ese orden
    /// (el mismo orden en que lo arma el protobuf de joule-ble).
    static func sobre(_ campo: Int, _ cuerpo: [UInt8], manija: UInt32, remitente: [UInt8], destino: [UInt8]) -> [UInt8] {
        var e = Escritor()
        e.fijo32(Campo.manija, manija)
        e.datos(Campo.remitente, remitente)
        e.datos(Campo.destino, destino)
        e.datos(campo, cuerpo)
        return e.bytes
    }

    /// Los mensajes de servicio (KeepAlive, identificar, el feed, la llave) van con la manija 2389, «ABCDABCD» y el
    /// destinatario que ya se sabe ("0" si todavía no).
    static func deServicio(_ campo: Int, _ cuerpo: [UInt8] = [], destino: [UInt8]) -> [UInt8] {
        sobre(campo, cuerpo, manija: manijaFija, remitente: remitenteFijo, destino: destino)
    }

    /// Las órdenes de cocina en el Joule original van con una manija al azar y remitente y destinatario vacíos (client.py).
    static func deOrden(_ campo: Int, _ cuerpo: [UInt8], manija: UInt32) -> [UInt8] {
        sobre(campo, cuerpo, manija: manija, remitente: [], destino: [])
    }

    static func manijaAlAzar() -> UInt32 { UInt32.random(in: 1...0x7FFF_FFFF) }

    static func keepAlive(destino: [UInt8]) -> [UInt8] { deServicio(Campo.keepAlive, destino: destino) }
    static func identificar(destino: [UInt8]) -> [UInt8] { deServicio(Campo.identificar, destino: destino) }
    /// El feed de la cocina (la temperatura en vivo): primero describeFeedRequest y luego beginLiveFeed, los dos COOK_DATA.
    static func describirFeed(destino: [UInt8]) -> [UInt8] {
        var c = Escritor(); c.entero(1, feedCocina); return deServicio(Campo.describirFeed, c.bytes, destino: destino)
    }
    static func empezarFeed(destino: [UInt8]) -> [UInt8] {
        var c = Escritor(); c.entero(1, feedCocina); return deServicio(Campo.empezarFeed, c.bytes, destino: destino)
    }
    static func empezarLlave(destino: [UInt8]) -> [UInt8] { deServicio(Campo.empezarLlave, destino: destino) }
    static func mandarLlave(_ llave: [UInt8], destino: [UInt8]) -> [UInt8] {
        var c = Escritor(); c.datos(1, llave); return deServicio(Campo.mandarLlave, c.bytes, destino: destino)
    }

    /// Iniciar (start_cook del Joule original): programa MANUAL con la temperatura y sin tiempo; el tiempo se manda cuando
    /// la comida entra (`ponerTiempo`). feedId = el último del feed (o COOK_DATA si todavía no llegó ninguno) y la
    /// secuencia, solo si ya hay una.
    static func iniciar(tempC: Double, feed: UInt32, secuencia: UInt32, manija: UInt32) -> [UInt8] {
        var p = Escritor()
        p.flotante(1, tempC)                            // setPoint
        p.entero(5, UInt32(tipoManual))                 // programType = MANUAL
        var r = Escritor()
        r.datos(1, p.bytes)                             // circulatorProgram
        r.entero(2, feed == 0 ? feedCocina : feed)      // feedId
        if secuencia != 0 { r.entero(3, secuencia) }    // sequenceNumber
        return deOrden(Campo.iniciar, r.bytes, manija: manija)
    }

    /// Cambiar la temperatura mientras cocina (set_temperature): UpdateProgramRequest con setPoint y REGULAR.
    static func cambiarTemperatura(tempC: Double, manija: UInt32) -> [UInt8] {
        var r = Escritor()
        r.flotante(2, tempC)                            // setPoint
        r.entero(4, UInt32(cambioNormal))               // updateProgramType = REGULAR
        return deOrden(Campo.cambiar, r.bytes, manija: manija)
    }

    /// La comida entró (drop_food con tiempo pendiente): UpdateProgramRequest con cookTime (segundos), setPoint y REGULAR.
    static func ponerTiempo(segundos: UInt32, tempC: Double?, manija: UInt32) -> [UInt8] {
        var r = Escritor()
        r.entero(1, segundos)                           // cookTime
        if let t = tempC { r.flotante(2, t) }           // setPoint
        r.entero(4, UInt32(cambioNormal))
        return deOrden(Campo.cambiar, r.bytes, manija: manija)
    }

    /// La comida entró sin tiempo pendiente (DropFoodRequest vacío).
    static func soltarComida(manija: UInt32) -> [UInt8] { deOrden(Campo.soltarComida, [], manija: manija) }

    /// Parar (stop_cook): feedId y secuencia, cada uno solo si ya se conoce.
    static func parar(feed: UInt32, secuencia: UInt32, manija: UInt32) -> [UInt8] {
        var r = Escritor()
        if feed != 0 { r.entero(2, feed) }
        if secuencia != 0 { r.entero(3, secuencia) }
        return deOrden(Campo.parar, r.bytes, manija: manija)
    }

    static func borrarError(manija: UInt32) -> [UInt8] { deOrden(Campo.borrarError, [], manija: manija) }

    // MARK: - Protobuf a mano (leer)

    enum Valor: Equatable {
        case entero(UInt64)
        case fijo32(UInt32)
        case fijo64(UInt64)
        case datos([UInt8])
    }

    /// Lee un mensaje protobuf entero en (campo, valor). nil si está mal formado o cortado (así un aviso de 4 bytes o un
    /// mensaje a medias no se toma por bueno).
    static func campos(_ b: [UInt8]) -> [(Int, Valor)]? {
        var i = 0, out: [(Int, Valor)] = []
        func varint() -> UInt64? {
            var v: UInt64 = 0, corr: UInt64 = 0
            while i < b.count, corr < 64 {
                let x = b[i]; i += 1
                v |= UInt64(x & 0x7F) << corr
                if x & 0x80 == 0 { return v }
                corr += 7
            }
            return nil
        }
        while i < b.count {
            guard let k = varint() else { return nil }
            let campo = Int(k >> 3), tipo = Int(k & 7)
            guard campo > 0 else { return nil }
            switch tipo {
            case 0:
                guard let v = varint() else { return nil }
                out.append((campo, .entero(v)))
            case 1:
                guard i + 8 <= b.count else { return nil }
                var v: UInt64 = 0
                for j in 0..<8 { v |= UInt64(b[i + j]) << (8 * UInt64(j)) }
                i += 8; out.append((campo, .fijo64(v)))
            case 2:
                guard let n = varint(), n <= UInt64(b.count - i) else { return nil }
                out.append((campo, .datos(Array(b[i..<(i + Int(n))])))); i += Int(n)
            case 5:
                guard i + 4 <= b.count else { return nil }
                let v = UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
                i += 4; out.append((campo, .fijo32(v)))
            default:
                return nil
            }
        }
        return out
    }

    /// Un CirculatorDataPoint: lo que se muestra en vivo.
    struct Punto: Equatable {
        var feed: UInt32?
        var secuencia: UInt32?
        var aguaC: Double?
        var paso: Int?
        var restante: Int?
        var error: Int?
        var motorRPM: Int?
        var calentadorC: Double?
    }

    struct Identidad: Equatable {
        var nombre = ""
        var firmware = ""
        var hardware = ""
        var modelo = ""
    }

    /// Lo que trae un mensaje del Joule.
    struct Lectura: Equatable {
        var remitente: [UInt8]?
        var punto: Punto?
        /// Campo de la respuesta → su resultado (0 = bien). Una respuesta sin resultado cuenta como 0 (proto2: por defecto).
        var respuestas: [Int: Int] = [:]
        var identidad: Identidad?
        var llave: [UInt8]?
        var campos: [Int] = []
    }

    static let respuestasConocidas: Set<Int> = [Campo.iniciarR, Campo.cambiarR, Campo.pararR, Campo.empezarFeedR,
                                                Campo.soltarComidaR, Campo.borrarErrorR, Campo.empezarLlaveR,
                                                Campo.mandarLlaveR, Campo.identificarR]

    static func lectura(_ b: [UInt8]) -> Lectura? {
        guard !b.isEmpty, let cs = campos(b) else { return nil }
        var l = Lectura()
        for (campo, v) in cs {
            l.campos.append(campo)
            guard case let .datos(d) = v else { continue }
            if campo == Campo.remitente { l.remitente = d; continue }
            if campo == Campo.punto { l.punto = punto(d); continue }
            guard respuestasConocidas.contains(campo), let sub = campos(d) else { continue }
            var res = resultadoBien
            if campo == Campo.empezarLlaveR {
                for (c, x) in sub { if c == 1, case let .datos(k) = x { l.llave = k }; if c == 2, case let .entero(r) = x { res = Int(r) } }
            } else if campo == Campo.identificarR {
                var id = Identidad()
                for (c, x) in sub {
                    guard case let .datos(s) = x else { continue }
                    let t = String(decoding: s, as: UTF8.self)
                    switch c { case 1: id.nombre = t; case 2: id.firmware = t; case 3: id.hardware = t; case 11: id.modelo = t; default: break }
                }
                l.identidad = id
            } else {
                for (c, x) in sub where c == 1 { if case let .entero(r) = x { res = Int(r) } }
            }
            l.respuestas[campo] = res
        }
        return l
    }

    static func punto(_ d: [UInt8]) -> Punto {
        var p = Punto()
        for (c, v) in campos(d) ?? [] {
            switch (c, v) {
            case (1, .entero(let x)): p.feed = UInt32(truncatingIfNeeded: x)
            case (2, .entero(let x)): p.secuencia = UInt32(truncatingIfNeeded: x)
            case (4, .entero(let x)): p.error = Int(truncatingIfNeeded: x)
            case (10, .fijo32(let x)): p.aguaC = redondo(Double(Float(bitPattern: x)))
            case (11, .entero(let x)): p.paso = Int(truncatingIfNeeded: x)
            case (12, .entero(let x)): p.restante = Int(truncatingIfNeeded: x)
            case (50, .fijo32(let x)): p.calentadorC = redondo(Double(Float(bitPattern: x)))
            case (54, .entero(let x)): p.motorRPM = Int(Int32(truncatingIfNeeded: x))   // int32: los negativos llegan con 10 bytes
            default: break
            }
        }
        return p
    }

    static func redondo(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    // MARK: - El anuncio y la dirección del Joule (parser.py)

    /// ¿Es un Joule? Por su servicio, por los datos de fabricante de ChefSteps (345) o porque su nombre empieza con «joule».
    static func pareceJoule(nombre: String, servicios: [String], fabricante datos: [UInt8]?) -> Bool {
        if servicios.contains(where: { $0.uppercased() == servicio }) { return true }
        if let d = datos, d.count >= 2, UInt16(d[0]) | UInt16(d[1]) << 8 == fabricante { return true }
        return nombre.lowercased().hasPrefix("joule")
    }

    /// La dirección del Joule en su anuncio (MakeRecipientAddress de la app oficial: los bytes de mfg[1:]). En iOS los
    /// datos de fabricante traen antes los 2 bytes del código de empresa (0x59 0x01): se saltan esos y uno más.
    static func destinoDelAnuncio(_ datos: [UInt8]?) -> [UInt8]? {
        guard let d = datos, d.count >= 2, UInt16(d[0]) | UInt16(d[1]) << 8 == fabricante else { return nil }
        let mfg = Array(d.dropFirst(2))
        return mfg.count > 1 ? Array(mfg.dropFirst()) : nil
    }

    /// A quién se le pregunta «¿quién eres?», en orden (_get_recipient_candidates): la dirección del anuncio, "0" y vacía
    /// (la de la app oficial de iOS). Las que salen de la MAC no se pueden: iOS no da la MAC.
    static func candidatos(delAnuncio: [UInt8]?) -> [[UInt8]] {
        var l: [[UInt8]] = []
        if let a = delAnuncio, !a.isEmpty, a != destinoFijo { l.append(a) }
        l.append(destinoFijo)
        l.append([])
        return l
    }

    // MARK: - Lo que se muestra

    enum Paso: String {
        case reposo, precalentando, esperandoComida = "esperando_comida", cocinando, listo, error, actualizando, desconocido

        var texto: String {
            switch self {
            case .reposo: return "En reposo"
            case .precalentando: return "Precalentando"
            case .esperandoComida: return "Listo para la comida"
            case .cocinando: return "Cocinando"
            case .listo: return "Listo: saca la comida"
            case .error: return "Hay un problema"
            case .actualizando: return "Actualizándose"
            case .desconocido: return "Sin dato"
            }
        }
        /// Mientras calienta o cocina, Iniciar pasa a Parar.
        var activo: Bool {
            switch self {
            case .precalentando, .esperandoComida, .cocinando, .listo: return true
            default: return false
            }
        }
    }

    /// ProgramStep → paso. Sin dato o UNKNOWN (0) = reposo: así queda el Joule recién conectado, sin programa.
    static func paso(_ n: Int?) -> Paso {
        switch n {
        case nil, 0: return .reposo
        case 1: return .precalentando
        case 2: return .esperandoComida
        case 3: return .cocinando
        case 4: return .listo
        case 5: return .error
        case 6: return .actualizando
        default: return .desconocido
        }
    }

    /// El Joule original dice «cocinando» apenas llega a la temperatura, aunque el tiempo todavía no corre: si hay un tiempo
    /// pendiente y el temporizador no empezó, se muestra «Listo para la comida» (client.py, _handle_circulator_data_point).
    static func pasoVisible(_ p: Paso, tiempoPendiente: Bool, temporizadorEmpezo: Bool) -> Paso {
        (p == .cocinando && tiempoPendiente && !temporizadorEmpezo) ? .esperandoComida : p
    }

    static func acotarTemp(_ t: Double) -> Double { min(tempMax, max(tempMin, (t * 2).rounded() / 2)) }
    static func acotarMinutos(_ m: Int) -> Int { min(72 * 60, max(0, m)) }

    /// «56», «56,5»: los grados como se dicen en español.
    static func grados(_ t: Double) -> String {
        let medio = (t * 2).rounded() / 2
        return medio == medio.rounded() ? String(Int(medio)) : String(Int(medio)) + ",5"
    }

    /// «1 h 05 min», «45 min», «menos de 1 min».
    static func tiempo(segundos s: Int) -> String {
        if s <= 0 { return "0 min" }
        if s < 60 { return "menos de 1 min" }
        let m = s / 60, h = m / 60, r = m % 60
        if h == 0 { return "\(m) min" }
        return r == 0 ? "\(h) h" : "\(h) h " + (r < 10 ? "0\(r)" : "\(r)") + " min"
    }

    // MARK: - El registro crudo (sin la llave ni el número de serie)

    static func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }

    /// Lo que se anota de cada mensaje que entra o sale. Los que llevan la llave (121, 130) o la identificación (153, trae
    /// el número de serie) se anotan sin sus bytes.
    static func paraRegistro(_ b: [UInt8]) -> String {
        guard let cs = campos(b) else { return hex(b) }
        let nums = Set(cs.map { $0.0 })
        if nums.contains(Campo.empezarLlaveR) || nums.contains(Campo.mandarLlave) { return "(mensaje con la llave: oculto)" }
        if nums.contains(Campo.identificarR) {
            let id = lectura(b)?.identidad ?? Identidad()
            return "(identificación: \(id.nombre) · firmware \(id.firmware) · hardware \(id.hardware); sin número de serie)"
        }
        return hex(b)
    }

    /// Para los eventos de la página y el registro: qué mensaje es.
    static func nombre(_ campo: Int) -> String {
        switch campo {
        case Campo.iniciarR: return "iniciar"
        case Campo.cambiarR: return "cambiar"
        case Campo.pararR: return "parar"
        case Campo.empezarFeedR: return "feed"
        case Campo.soltarComidaR: return "comida"
        case Campo.borrarErrorR: return "borrar_error"
        case Campo.empezarLlaveR: return "emparejar"
        case Campo.mandarLlaveR: return "llave"
        case Campo.identificarR: return "identificar"
        default: return "campo \(campo)"
        }
    }

    /// Bytes desde texto hexadecimal (para las pruebas).
    static func bytes(_ h: String) -> [UInt8] {
        var out: [UInt8] = [], s = Substring(h.filter { $0.isHexDigit })
        while s.count >= 2 { out.append(UInt8(s.prefix(2), radix: 16) ?? 0); s = s.dropFirst(2) }
        return out
    }
}
