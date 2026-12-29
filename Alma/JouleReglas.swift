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
// La cocción en curso (el fin previsto, la corrección con el feed, cuándo suena la alarma) y lo que va al Hub del registro
// están al final («La cocción en curso», «El registro al Hub»); lo de iOS de la cocción vive en CoccionJoule.swift.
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
    /// Tras pedir el feed a un destinatario, si en 4 s no llega ningún dato (ni respuesta al feed) se prueba el siguiente.
    static let esperaDatosFeed: TimeInterval = 4
    /// Iniciar espera hasta 6 s a que llegue un dato del feed (feedId y secuencia reales); si no, se manda igual y se anota.
    static let esperaFeedParaIniciar: TimeInterval = 6
    /// Tras cada aviso se lee 4323 hasta que venga vacío o repetido, como mucho 8 veces seguidas.
    static let maxLecturasSeguidas = 8
    /// Tras cada orden se sondea 4323 cada 0,5 s durante 3 s (por si el aviso no llega).
    static let sondeoCada: TimeInterval = 0.5
    static let sondeoDura: TimeInterval = 3
    /// Los KeepAlive se anotan como contador, uno de cada 5.
    static let keepAliveAnotarCada = 5

    // MARK: - Números de campo (joule.proto)

    enum Campo {
        static let manija = 1, fin = 4, remitente = 5, destino = 6
        static let noop = 14, sinManejar = 15, conexionLista = 16, noDisponible = 17, ping = 18, pong = 19
        static let iniciar = 50, iniciarR = 51, cambiar = 52, cambiarR = 53
        static let parar = 60, pararR = 61
        static let empezarFeed = 70, empezarFeedR = 71, keepAlive = 72
        static let punto = 90, depuracion = 91, describirFeed = 95, describirFeedR = 96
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
        /// recipientUnavailableReply (17): a qué destinatario se refiere y por qué (0 = apagado, 1 = sin permiso).
        var noDisponible: [UInt8]?
        var motivoNoDisponible: Int?
    }

    static let respuestasConocidas: Set<Int> = [Campo.iniciarR, Campo.cambiarR, Campo.pararR, Campo.empezarFeedR,
                                                Campo.soltarComidaR, Campo.borrarErrorR, Campo.empezarLlaveR,
                                                Campo.mandarLlaveR, Campo.identificarR, Campo.describirFeedR]

    static func lectura(_ b: [UInt8]) -> Lectura? {
        guard !b.isEmpty, let cs = campos(b) else { return nil }
        var l = Lectura()
        for (campo, v) in cs {
            l.campos.append(campo)
            guard case let .datos(d) = v else { continue }
            if campo == Campo.remitente { l.remitente = d; continue }
            if campo == Campo.punto { l.punto = punto(d); continue }
            if campo == Campo.noDisponible {
                for (c, x) in campos(d) ?? [] {
                    if c == 1, case let .datos(a) = x { l.noDisponible = a }
                    if c == 2, case let .entero(r) = x { l.motivoNoDisponible = Int(r) }
                }
                continue
            }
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
            } else if campo == Campo.describirFeedR {
                for (c, x) in sub where c == 3 { if case let .entero(r) = x { res = Int(r) } }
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

    /// A quién se le pide el feed, en orden (H1: «¿quién eres?» se contesta a cualquiera, el feed quizá no): la dirección
    /// del anuncio, "0", vacía y, al final, el remitente de la respuesta de identificación si fue distinto. Sin repetidos.
    static func candidatosFeed(delAnuncio: [UInt8]?, remitenteIdentidad: [UInt8]?) -> [[UInt8]] {
        var l = candidatos(delAnuncio: delAnuncio)
        if let r = remitenteIdentidad, !r.isEmpty, !l.contains(r) { l.append(r) }
        return l
    }

    /// El siguiente destinatario que todavía no se probó; nil si ya se probaron todos.
    static func siguienteCandidato(_ lista: [[UInt8]], probados: [[UInt8]]) -> [UInt8]? {
        lista.first { !probados.contains($0) }
    }

    // MARK: - Leer 4323 (H2: tras un aviso puede haber varios mensajes en cola)

    /// ¿Se vuelve a leer 4323? Sí mientras la lectura traiga algo nuevo (ni vacía ni igual a la anterior) y no se pase de
    /// 8 lecturas seguidas. `seguidas` = las lecturas que ya se hicieron en esta tanda, contando esta.
    static func seguirLeyendo(_ leido: [UInt8], anterior: [UInt8]?, seguidas: Int) -> Bool {
        !leido.isEmpty && leido != anterior && seguidas < maxLecturasSeguidas
    }

    /// ¿Se procesa lo leído? No si viene vacío o es el mismo mensaje que ya se procesó y no hubo aviso nuevo desde entonces
    /// (4323 puede quedarse con el último mensaje: así una respuesta vieja no contesta una orden nueva).
    static func esNuevo(_ leido: [UInt8], ultimo: [UInt8]?, huboAviso: Bool) -> Bool {
        !leido.isEmpty && (huboAviso || leido != ultimo)
    }

    /// Dos líneas iguales seguidas del registro se juntan: «vacío» + «vacío» = «vacío ×2», «vacío ×2» + «vacío» = «vacío ×3».
    /// nil si no son la misma.
    static func juntarRepetido(_ previo: String, _ nuevo: String) -> String? {
        if previo == nuevo { return nuevo + " ×2" }
        let pre = nuevo + " ×"
        guard previo.hasPrefix(pre), let n = Int(previo.dropFirst(pre.count)) else { return nil }
        return pre + String(n + 1)
    }

    /// Cada cuántos KeepAlive se anota uno: el 5, el 10, el 15…
    static func anotarKeepAlive(_ n: Int) -> Bool { n > 0 && n % keepAliveAnotarCada == 0 }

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

    /// El nombre del mensaje en joule.proto, con su número, para el registro: «unhandledMessageReply (15)».
    static func nombreProto(_ campo: Int) -> String {
        let n: String
        switch campo {
        case Campo.noop: n = "noop"
        case Campo.sinManejar: n = "unhandledMessageReply"
        case Campo.conexionLista: n = "connectionReadyReply"
        case Campo.noDisponible: n = "recipientUnavailableReply"
        case Campo.ping: n = "ping"
        case Campo.pong: n = "pong"
        case Campo.iniciarR: n = "startProgramReply"
        case Campo.cambiarR: n = "updateProgramReply"
        case Campo.pararR: n = "stopCirculatorReply"
        case Campo.empezarFeedR: n = "beginLiveFeedReply"
        case Campo.punto: n = "circulatorDataPoint"
        case Campo.depuracion: n = "debugMessage"
        case Campo.describirFeedR: n = "describeFeedReply"
        case Campo.soltarComidaR: n = "dropFoodReply"
        case Campo.borrarErrorR: n = "clearErrorReply"
        case Campo.empezarLlaveR: n = "startKeyExchangeReply"
        case Campo.mandarLlaveR: n = "submitKeyReply"
        case Campo.identificarR: n = "identifyCirculatorReply"
        default: n = "desconocido"
        }
        return "\(n) (\(campo))"
    }

    /// Qué trae un mensaje que entra, en palabras, para el registro: cada campo (menos el sobre) con su nombre, el resultado
    /// de cada respuesta y lo que significan las del canal. Sin la llave ni el número de serie.
    static func resumen(_ l: Lectura) -> String {
        var partes: [String] = []
        for c in l.campos where ![Campo.manija, Campo.fin, Campo.remitente, Campo.destino].contains(c) {
            var t = nombreProto(c)
            if let r = l.respuestas[c] { t += " = \(r)" + (r == resultadoBien ? " (bien)" : "") }
            switch c {
            case Campo.sinManejar: t += ": el Joule no aceptó el mensaje"
            case Campo.conexionLista: t += ": el Joule dice que la conexión está lista"
            case Campo.noDisponible:
                let motivo = l.motivoNoDisponible == 1 ? "sin permiso" : l.motivoNoDisponible == 0 ? "apagado" : "sin motivo"
                t += ": destinatario \(nombreDestino(l.noDisponible ?? [])) no disponible (\(motivo))"
            default: break
            }
            partes.append(t)
        }
        if let r = l.remitente { partes.append("remitente " + nombreDestino(r)) }
        return partes.isEmpty ? "sin campos" : partes.joined(separator: " · ")
    }

    /// Un destinatario como se lee en el registro: «vacío», «"0"» si es texto, o en hexadecimal.
    static func nombreDestino(_ d: [UInt8]) -> String {
        if d.isEmpty { return "vacío" }
        if d.allSatisfy({ $0 >= 0x20 && $0 < 0x7F && $0 != 0x22 }) { return "\"" + String(decoding: d, as: UTF8.self) + "\"" }
        return hex(d)
    }

    // MARK: - El diagnóstico (la última línea del registro, en español simple)

    struct Diagnostico: Equatable {
        var identificado = false
        /// Los destinatarios a los que se les pidió el feed, en orden, y cuántos quedan por probar.
        var probados: [[UInt8]] = []
        var quedan = 0
        /// El destinatario que dio datos del feed (nil si ninguno).
        var conDatos: [UInt8]?
        /// Si llegó al menos un dato del feed (CirculatorDataPoint), no solo una respuesta.
        var datos = false
        /// Los campos que entraron desde que se conectó (sin el sobre).
        var vistos: Set<Int> = []
        var avisos = 0
        var lecturasVacias = 0
    }

    static func diagnostico(_ d: Diagnostico) -> String {
        if !d.identificado {
            return "El Joule no contestó a «¿quién eres?» con ningún destinatario" + (d.avisos == 0 ? " y no mandó ningún aviso." : ".")
        }
        if let c = d.conDatos {
            return d.datos ? "El Joule da datos del feed con el destinatario \(nombreDestino(c))."
                           : "El Joule contestó al feed con el destinatario \(nombreDestino(c)), pero todavía no manda datos."
        }
        let n = d.probados.count
        let lista = d.probados.map(nombreDestino).joined(separator: ", ")
        let probe = "probé \(n) destinatario" + (n == 1 ? "" : "s") + (n > 0 ? " (\(lista))" : "")
        if n == 0 { return "El Joule contestó a «¿quién eres?»; todavía no se le pidió el feed." }
        if d.quedan > 0 { return "Probando destinatarios para el feed: \(probe), quedan \(d.quedan), sin datos todavía." }
        var t: String
        if d.vistos.contains(Campo.noDisponible) {
            t = "El Joule dice que el destinatario no está disponible (recipientUnavailableReply): \(probe) y ninguno dio datos."
        } else if d.vistos.contains(Campo.sinManejar) {
            t = "El Joule contesta a «¿quién eres?» pero no acepta lo demás (unhandledMessageReply): \(probe) y ninguno dio datos."
        } else {
            t = "El Joule solo contesta a “¿quién eres?”: \(probe) y ninguno dio datos."
        }
        if d.lecturasVacias > 0 { t += " Las lecturas de 4323 vinieron vacías \(d.lecturasVacias) " + (d.lecturasVacias == 1 ? "vez." : "veces.") }
        return t
    }

    /// Por qué se desconectó, en palabras: lo que dice iOS (o que no dijo nada), a los cuántos segundos y cuándo fue lo
    /// último que mandó el Joule. Cerca de 30 s sin datos suele ser el corte por KeepAlive que el Joule no aceptó.
    static func motivoDesconexion(error: String?, codigo: Int?, segundos: Double, desdeUltimaEntrada: Double?, conDatos: Bool) -> String {
        var t = "Se desconectó a los \(Int(segundos.rounded())) s de conectar"
        if let e = error, !e.isEmpty { t += ": \(e)" + (codigo.map { " (código \($0))" } ?? "") } else { t += " sin motivo de iOS" }
        if let u = desdeUltimaEntrada { t += "; lo último que mandó el Joule fue hace \(Int(u.rounded())) s" }
        else { t += "; el Joule no mandó nada en esta conexión" }
        if !conDatos, segundos >= 25, segundos <= 40 { t += ". Parece el corte de 30 s: el Joule no aceptó los KeepAlive" }
        return t + "."
    }

    // MARK: - La cocción en curso (Juan, 12-dic-2026: «debería empezar un timer y volver a la pantalla de inicio… Debe haber
    // una alarma cuando termine. Y eso debe estar en comunicación con el Joule en todo momento»). Lo de iOS (guardarla, la
    // notificación, la alarma y avisarle a las páginas) vive en CoccionJoule.swift; aquí solo las cuentas.

    /// Lo que se guarda de una cocción (en las preferencias: sin la llave, sin el número de serie, sin nada de personas).
    struct Coccion: Codable, Equatable {
        /// El nombre de la receta ("" = cocción libre).
        var receta: String
        var objetivo: Double
        /// El tiempo pedido (0 = sin tiempo: cocina hasta que Juan lo pare).
        var minutos: Int
        /// Cuando el Joule aceptó Iniciar.
        var empezo: Date
        /// El fin previsto. nil mientras el tiempo no corre: el Joule original lo empieza cuando la comida entra.
        var fin: Date?
        /// Cuándo terminó (el Joule dijo «listo» o se cumplió el fin previsto).
        var termino: Date?
        /// Ya se avisó que el agua está lista (una vez por cocción).
        var avisoAgua: Bool
    }

    /// Lo que la página ve de la cocción (AlmaJoule.estado): calentando, agua lista (falta la comida), cocinando (con los
    /// segundos que faltan), sin señal (sigue contando con el último fin previsto) y terminó.
    enum Fase: String { case calentando, aguaLista = "agua_lista", cocinando, sinSenal = "sin_senal", termino }

    /// La restauración de CoreBluetooth: iOS despierta la app con el Joule aunque la haya cerrado.
    static let restaurar = "com.spacioam.alma.joule"
    /// Sin un dato del feed en 30 s (con el Joule conectado), la cocción queda «sin señal».
    static let senalVieja: TimeInterval = 30
    /// El fin previsto se vuelve a programar solo si cambió 5 s o más (el feed llega a cada rato).
    static let corregirDesde: TimeInterval = 5
    /// La alarma dentro de la app: un pitido cada 2,5 s, como mucho 10 min. La cocción terminada se olvida a la hora.
    static let alarmaCada: TimeInterval = 2.5
    static let alarmaDura: TimeInterval = 10 * 60
    static let terminadaDura: TimeInterval = 60 * 60
    /// Cada cuánto se revisa la cocción con la app abierta (el fin previsto y la señal).
    static let revisarCada: TimeInterval = 5
    /// El registro que va solo al Hub cuando una conexión se corta con error: como mucho uno cada 10 min.
    static let registroCadaCorte: TimeInterval = 10 * 60
    static let registroMaxLineas = 400
    static let registroMaxTexto = 300

    /// El nombre de la receta como se guarda: una línea, sin espacios de más, hasta 60 letras.
    static func recetaLimpia(_ s: String?) -> String {
        let t = (s ?? "").components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return String(t.prefix(60))
    }

    /// Iniciar con éxito: la cocción empieza sin fin previsto (todavía calienta).
    static func empezarCoccion(receta: String?, objetivo: Double, minutos: Int, ahora: Date) -> Coccion {
        Coccion(receta: recetaLimpia(receta), objetivo: acotarTemp(objetivo), minutos: acotarMinutos(minutos), empezo: ahora,
                fin: nil, termino: nil, avisoAgua: false)
    }

    /// El tiempo empezó a correr (la comida entró): fin previsto = ahora + segundos.
    static func ponerFin(_ c: Coccion, segundos: Int, ahora: Date) -> Coccion {
        var x = c
        x.fin = segundos > 0 ? ahora.addingTimeInterval(TimeInterval(segundos)) : nil
        return x
    }

    /// Cada «restante» del feed corrige el fin previsto: manda el Joule. Sin dato, o en 0, queda el de antes (si se pierde
    /// la señal sigue contando con ese). Una cocción terminada ya no se corrige.
    static func corregirFin(_ c: Coccion, restante: Int?, ahora: Date) -> Coccion {
        guard let r = restante, r > 0, c.termino == nil else { return c }
        return ponerFin(c, segundos: r, ahora: ahora)
    }

    /// ¿Se vuelve a programar la notificación del fin? Solo si apareció, se fue o se movió 5 s o más.
    static func reprogramar(antes: Date?, despues: Date?) -> Bool {
        switch (antes, despues) {
        case (nil, nil): return false
        case let (a?, d?): return abs(a.timeIntervalSince(d)) >= corregirDesde
        default: return true
        }
    }

    /// Los segundos que faltan (hacia arriba), nil si el tiempo no corre.
    static func faltan(_ c: Coccion, ahora: Date) -> Int? {
        guard let f = c.fin else { return nil }
        return max(0, Int(f.timeIntervalSince(ahora).rounded(.up)))
    }

    /// ¿Terminó? El Joule dice «listo» con el tiempo corriendo, o se cumplió el fin previsto (con o sin señal).
    static func termino(_ c: Coccion, pasoJoule: Paso, ahora: Date) -> Bool {
        if c.termino != nil { return true }
        guard let f = c.fin else { return false }
        return pasoJoule == .listo || ahora >= f
    }

    /// Con señal: el Joule conectado y con un dato del feed en los últimos 30 s (si el feed todavía no dio ninguno, basta
    /// que esté conectado).
    static func conSenal(conectado: Bool, ultimoDato: Date?, ahora: Date) -> Bool {
        guard conectado else { return false }
        guard let u = ultimoDato else { return true }
        return ahora.timeIntervalSince(u) <= senalVieja
    }

    static func fase(_ c: Coccion, pasoJoule: Paso, conSenal senal: Bool, ahora: Date) -> Fase {
        if termino(c, pasoJoule: pasoJoule, ahora: ahora) { return .termino }
        if !senal { return .sinSenal }
        if c.fin != nil { return .cocinando }
        if c.minutos == 0, pasoJoule == .cocinando { return .cocinando }
        if pasoJoule == .esperandoComida || pasoJoule == .cocinando { return .aguaLista }
        return .calentando
    }

    /// ¿Se olvida la cocción terminada? A la hora de terminar, aunque nadie haya tocado «Parar».
    static func olvidarTerminada(_ c: Coccion, ahora: Date) -> Bool {
        guard let t = c.termino else { return false }
        return ahora.timeIntervalSince(t) >= terminadaDura
    }

    /// Lo que se le pasa a cualquier página (AlmaJoule.estado y el evento «alma-coccion»; js/sa-nav.js del Hub).
    static func estadoCoccion(_ c: Coccion?, fase: Fase?, agua: Double?, sonando: Bool, ahora: Date) -> [String: Any] {
        let t = ahora.timeIntervalSince1970.rounded()
        guard let c, let fase else { return ["activa": false, "t": t] }
        var e: [String: Any] = ["activa": true, "fase": fase.rawValue, "receta": c.receta, "objetivo": c.objetivo, "minutos": c.minutos,
                                "empezo": c.empezo.timeIntervalSince1970.rounded(), "senal": fase != .sinSenal, "alarma": sonando, "t": t]
        if let a = agua { e["agua"] = a }
        if let f = c.fin { e["fin"] = f.timeIntervalSince1970.rounded() }
        if let r = faltan(c, ahora: ahora) { e["restante"] = r; e["restanteTexto"] = tiempo(segundos: r) }
        return e
    }

    /// Para no avisarle a la página en cada dato del feed: solo cuando cambia lo que se ve (la fase, el fin en tramos de
    /// 5 s, el agua de medio en medio grado o la alarma).
    static func huella(fase: Fase?, fin: Date?, agua: Double?, sonando: Bool) -> String {
        guard let fase else { return "nada" }
        let f = fin.map { String(Int(($0.timeIntervalSince1970 / corregirDesde).rounded())) } ?? "-"
        let a = agua.map { String(Int(($0 * 2).rounded())) } ?? "-"
        return [fase.rawValue, f, a, sonando ? "1" : "0"].joined(separator: "|")
    }

    /// El texto de la alarma (la notificación y el aviso dentro de la app).
    static func textoAlarma(receta: String) -> (titulo: String, cuerpo: String) {
        ("Terminó la cocción", receta.isEmpty ? "Lista: saca la comida del agua." : "\(receta): lista. Sácala del agua.")
    }

    /// El aviso de que el agua llegó (sin él, el tiempo no corre: el Joule original espera la comida).
    static func textoAguaLista(objetivo: Double) -> (titulo: String, cuerpo: String) {
        ("El agua está lista", "Llegó a \(grados(objetivo)) °C. Mete la comida y toca «Ya metí la comida» en Cocina.")
    }

    /// ¿Sigue sonando la alarma? Como mucho 10 min desde que empezó.
    static func alarmaSigue(desde: Date, ahora: Date) -> Bool { ahora.timeIntervalSince(desde) < alarmaDura }

    /// En una llamada (Alma hablando, o el teléfono), la alarma no suena encima de la voz: solo vibra; al colgar vuelve a sonar.
    static func pitidoConSonido(enLlamada: Bool) -> Bool { !enLlamada }

    // MARK: - El registro al Hub («Mandar el registro a Claude», y solo al cortarse una conexión con error)

    struct LineaRegistro: Equatable {
        var t: Double
        var que: String
        var texto: String
    }

    /// Lo que va al Hub: las últimas 400 líneas, cada texto hasta 300 letras y sin el nombre del Joule (puede llevar el de
    /// una persona: «Joule de …»); «Joule» a secas se queda. Nunca lleva la llave ni el número de serie (paraRegistro ya
    /// los oculta).
    static func registroParaHub(_ l: [LineaRegistro], nombres: [String]) -> [LineaRegistro] {
        let ns = Set(nombres.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 2 && $0.lowercased() != "joule" })
            .sorted { $0.count > $1.count }
        return l.suffix(registroMaxLineas).map { x in
            var t = x.texto
            for n in ns { t = t.replacingOccurrences(of: n, with: "(nombre)") }
            return LineaRegistro(t: x.t, que: String(x.que.prefix(20)), texto: String(t.prefix(registroMaxTexto)))
        }
    }

    /// ¿Se manda solo el registro al cortarse la conexión? Solo si fue con error, y como mucho uno cada 10 min.
    static func mandarAlCortar(conError: Bool, ultimoEnvio: Date?, ahora: Date) -> Bool {
        guard conError else { return false }
        guard let u = ultimoEnvio else { return true }
        return ahora.timeIntervalSince(u) >= registroCadaCorte
    }

    // MARK: - Un Joule, dos aparatos (Juan, 12-dic-2026: «El Joule acepta una sola conexión Bluetooth. Si la conexión la hizo
    // primero el iPhone, el iPad no conecta, y al revés»). El aparato conectado es el dueño: late al Hub cada 5 s con el
    // estado. El otro no intenta conectar mientras ese latido tenga menos de 20 s: muestra el estado del Hub y lo que se toca
    // (iniciar, temperatura, tiempo, comida, parar) va como orden al dueño, que la ejecuta y responde. Si el dueño deja de
    // latir 20 s, el otro lo releva. «Soltar el Joule» desconecta a propósito. Lo de la red vive en Joule.swift.

    /// El dueño de turno según el Hub: qué aparato (su id de instalación, nunca un número de serie) y hace cuánto latió
    /// (lo cuenta el Hub, así no importa la hora de cada aparato).
    struct Dueno: Equatable {
        var id: String
        var aparato: String
        var hace: TimeInterval
    }

    /// Un latido de más de 20 s ya no cuenta: el otro aparato puede tomar el Joule.
    static let latidoVence: TimeInterval = 20
    /// El dueño late cada 5 s con una cocción; cada 2 s con la cocina abierta aquí o si el otro aparato está mirando (así
    /// toma rápido sus órdenes); conectado sin nada que hacer, cada 15 s (cuida el cupo del Hub y sigue bajo los 20 s).
    static let latidoCada: TimeInterval = 5
    static let latidoRapido: TimeInterval = 2
    static let latidoQuieto: TimeInterval = 15
    /// «El otro está mirando» (lo dice el Hub en el latido) vale 30 s.
    static let otroMiraDura: TimeInterval = 30
    /// Una orden remota caduca a los 30 s; la pantalla del otro aparato espera la respuesta como mucho 10 s.
    static let ordenVence: TimeInterval = 30
    static let ordenEspera: TimeInterval = 10
    /// Las únicas órdenes que se pueden mandar de un aparato al otro (lista cerrada: el Joule calienta agua).
    static let ordenesRemotas: Set<String> = ["iniciar", "temperatura", "tiempo", "comida", "parar"]

    /// «iPhone» o «iPad», para decir quién tiene el Joule.
    static func nombreAparato(_ a: String) -> String { a == "ipad" ? "iPad" : "iPhone" }

    /// «Conectado por el iPhone».
    static func textoDueno(_ a: String) -> String { "Conectado por el " + nombreAparato(a) }

    /// ¿El Joule es de otro aparato ahora? Sí si el Hub dice que otro (no este id) latió hace menos de 20 s.
    static func esDeOtro(miId: String, dueno: Dueno?) -> Bool {
        guard let d = dueno, !d.id.isEmpty, d.id != miId else { return false }
        return d.hace < latidoVence
    }

    /// ¿Este aparato intenta conectar? No si el Joule es de otro; tampoco si lo soltó a propósito (hasta que se toque
    /// «Conectar» otra vez). Sin respuesta del Hub (sin sesión o sin internet) se intenta, como antes.
    static func puedoConectar(miId: String, dueno: Dueno?, solte: Bool) -> Bool {
        !solte && !esDeOtro(miId: miId, dueno: dueno)
    }

    /// ¿Cada cuánto late el dueño? 2 s con la cocina abierta o el otro mirando; 5 s con una cocción; si no, 15 s.
    static func cadaLatido(cocinaAbierta: Bool, coccion: Bool, otroMira: Bool) -> TimeInterval {
        if cocinaAbierta || otroMira { return latidoRapido }
        return coccion ? latidoCada : latidoQuieto
    }

    /// ¿Cada cuánto pregunta al Hub el aparato que no tiene el Joule? 2 s con la cocina abierta o esperando una orden; 10 s
    /// con una cocción (la sigue y su alarma); 30 s si sabe que el otro lo tiene (para tomar el relevo); si no, nada (pregunta
    /// al abrir la cocina o al reconectar).
    static func cadaConsulta(cocinaAbierta: Bool, esperando: Bool, coccion: Bool, hayDueno: Bool) -> TimeInterval? {
        if cocinaAbierta || esperando { return latidoRapido }
        if coccion { return 10 }
        return hayDueno ? 30 : nil
    }

    /// Una orden que llega del otro aparato, ya revisada.
    struct OrdenRemota: Equatable {
        var id: String
        var que: String
        var tempC: Double?
        var minutos: Int?
        var receta: String
    }

    /// Revisa una orden del Hub antes de tocar el Joule: de la lista cerrada, con id, sin caducar (la edad la cuenta el
    /// Hub) y con la temperatura y el tiempo dentro de los límites del Joule (fuera de ellos se rechaza, no se acota).
    static func ordenValida(_ d: [String: Any]) -> OrdenRemota? {
        guard let id = d["id"] as? String, !id.isEmpty, id.count <= 64,
              let que = d["que"] as? String, ordenesRemotas.contains(que) else { return nil }
        let edad = (d["edad_s"] as? NSNumber)?.doubleValue ?? .infinity
        guard edad >= 0, edad < ordenVence else { return nil }
        let t = (d["temp_c"] as? NSNumber)?.doubleValue
        let m = (d["minutos"] as? NSNumber)?.intValue
        if let t, !(t >= tempMin && t <= tempMax) { return nil }
        if let m, !(m >= 0 && m <= 72 * 60) { return nil }
        if que == "iniciar" || que == "temperatura", t == nil { return nil }
        if que == "tiempo", m == nil { return nil }
        return OrdenRemota(id: id, que: que, tempC: t.map(acotarTemp), minutos: m, receta: recetaLimpia(d["receta"] as? String))
    }

    /// Lo que dice el Hub del dueño: nil si no hay o viene mal.
    static func duenoDelHub(_ d: [String: Any]?) -> Dueno? {
        guard let d, let id = d["id"] as? String, !id.isEmpty, let hace = (d["hace_s"] as? NSNumber)?.doubleValue else { return nil }
        return Dueno(id: id, aparato: (d["aparato"] as? String) == "ipad" ? "ipad" : "iphone", hace: max(0, hace))
    }

    /// ¿La pantalla del otro aparato deja de esperar la respuesta del dueño? A los 10 s.
    static func dejarDeEsperar(desde: Date, ahora: Date) -> Bool { ahora.timeIntervalSince(desde) >= ordenEspera }

    // MARK: - El paro forzado (Juan, 29-dic-2026: «ya lo apagué, pero Alma se quedó trabada todavía en cocinando… si en algún
    // momento la persona lo desconecta, deberíamos de tener la capacidad de pararlo aunque el aparato esté desconectado. O
    // sea, como que un force stop… Eso es algo que el usuario va a decidir»). Cuando «Parar» no llega al Joule (sin
    // conexión, no contesta, o el otro aparato no responde) y hay una cocción en curso, Alma pregunta; nunca la cierra sola.
    // «Cerrar de todos modos» acaba la cocción en este aparato, le avisa al Hub (el otro aparato también la cierra) y deja un
    // PARO PENDIENTE: si el Joule vuelve a conectarse y sigue calentando, se le manda el «parar» de verdad y se dice. El paro
    // pendiente se cancela con otra cocción, se quita si el Joule vuelve y ya está quieto, y vence solo a las 12 h. Lo de
    // iOS vive en Joule.swift y CoccionJoule.swift. Decisión 243 del Hub (docs/decisiones/243-paro-forzado-del-joule.md).
    // La pregunta vale 2 min y solo para su cocción (ofertaVale); un paro pendiente que no nació en esta conexión le pregunta
    // antes al Hub si hay otra cocción (paroConElHub); y «quieto» sale solo del paso que dijo el feed (jouleQuieto).

    /// El paro pendiente vence a las 12 h de decidirlo: una cocción larga con el teléfono fuera de casa cabe; más allá, lo
    /// que el Joule esté haciendo ya es otra cosa y no se toca.
    static let paroPendienteDura: TimeInterval = 12 * 60 * 60
    /// Si el «parar» pendiente no llegó, se vuelve a intentar como mucho cada 30 s (el feed llega a cada rato).
    static let paroReintento: TimeInterval = 30
    /// El Joule volvió y lleva 15 s seguidos sin calentar (según el feed de esa conexión): el paro pendiente ya no hace
    /// falta y se quita. Así no para, horas después, algo que la persona prenda con el botón del aparato.
    static let paroQuieto: TimeInterval = 15

    /// Cada cuánto se le vuelve a avisar al Hub de un cierre que no pudo recibir (sin internet): 30 s, 1 min, 2 min… hasta
    /// cada 30 min. Cuida el cupo del Hub.
    static func esperaAvisoCierre(intentos: Int) -> TimeInterval {
        min(30 * 60, paroReintento * pow(2, Double(max(0, min(intentos, 10)))))
    }

    /// Los textos del paro forzado (la página los muestra tal cual: una sola copia).
    static let textoCierrePregunta = "El Joule no responde. ¿Cerrar la cocción aquí?"
    static let textoCierreSi = "Cerrar de todos modos"
    static let textoCierreNo = "Esperar"
    static let textoCierreHecho = "Cerré la cocción aquí. Si el Joule sigue encendido, apágalo en el aparato."
    static let textoParoHecho = "El Joule seguía encendido: ya lo paré."
    /// El paro pendiente se quitó porque hay otra cocción más nueva (del otro aparato): se dice, no se quita callado.
    static let textoParoOtra = "Hay otra cocción en curso: no la paré."

    /// ¿Se pregunta «¿Cerrar la cocción aquí?»? Solo si hay una cocción en curso y «Parar» no llegó al Joule. Con el Joule
    /// contestando (aunque diga que no) no se pregunta: ahí manda el Joule.
    static func ofrecerCierre(coccionActiva: Bool, llego: Bool) -> Bool { coccionActiva && !llego }

    /// La pregunta «¿Cerrar la cocción aquí?» vale 2 minutos y solo para la cocción por la que se hizo. Pasado eso, o con
    /// otra cocción, «cerrar» no vale: hay que tocar «Parar» otra vez (lo decide la persona, con la pregunta delante).
    static let cierreOfertaDura: TimeInterval = 2 * 60
    /// La pregunta que la app hizo: cuándo y para qué cocción (su inicio). No se guarda en disco.
    struct OfertaCierre: Equatable {
        var desde: Date
        var empezo: Double
    }
    /// ¿Vale «Cerrar de todos modos»? Solo con la pregunta hecha hace menos de 2 min y para esta misma cocción. La app la
    /// apaga antes con «Esperar», con un «Parar» que sí llega al Joule, al reconectar y con otra cocción (Joule.swift).
    static func ofertaVale(_ o: OfertaCierre?, coccionEmpezo: Date?, ahora: Date) -> Bool {
        guard let o, let e = coccionEmpezo else { return false }
        let pasaron = ahora.timeIntervalSince(o.desde)
        return pasaron >= 0 && pasaron < cierreOfertaDura && mismaCoccion(o.empezo, e.timeIntervalSince1970)
    }

    /// ¿El Joule está quieto de verdad? Solo si un dato del feed de ESTA conexión trajo el paso y dice reposo o error. Sin
    /// paso todavía (nil), «desconocido» o «actualizando» no cuentan: el paro pendiente se conserva.
    static func jouleQuieto(pasoVisto: Paso?) -> Bool { pasoVisto == .reposo || pasoVisto == .error }

    /// El Hub tiene 4 s para contestar antes de mandar un paro pendiente; sin respuesta se para igual (el lado seguro: la
    /// persona decidió cerrar y el Joule sigue calentando).
    static let paroHubEspera: TimeInterval = 4
    enum ParoHub: Equatable { case preguntar, esperar, seguir }
    /// Un paro pendiente que no nació en esta conexión puede ser viejo: quizá la persona inició otra cocción desde el otro
    /// aparato y este no lo sabe. Antes de mandarlo, y antes del primer latido (que pisa lo que el Hub sabe del dueño), se
    /// le pregunta al Hub una vez (jouleEstado) y se aplica otraCoccionCancela.
    ///   · seguir: nació en esta conexión, el Hub ya contestó, no hay sesión para preguntar o pasaron los 4 s;
    ///   · preguntar: todavía no se le preguntó;
    ///   · esperar: se preguntó hace menos de 4 s.
    /// Una cocción iniciada con el botón del aparato no pasa por el Hub: eso la app no puede saberlo.
    static func paroConElHub(verificado: Bool, preguntado: Date?, hayHub: Bool, ahora: Date) -> ParoHub {
        if verificado { return .seguir }
        guard let d = preguntado else { return hayHub ? .preguntar : .seguir }
        let pasaron = ahora.timeIntervalSince(d)
        return pasaron >= 0 && pasaron < paroHubEspera ? .esperar : .seguir
    }

    /// Lo que queda guardado tras «Cerrar de todos modos» (en las preferencias; nada de personas).
    struct ParoPendiente: Codable, Equatable {
        /// Cuando la persona decidió cerrar.
        var desde: Date
        /// El inicio (en segundos, redondeado) de la cocción que se cerró; nil si no se sabe.
        var empezo: Double?
        /// El Hub ya lo sabe (si no, se le vuelve a avisar).
        var avisado: Bool
    }

    /// ¿Dos inicios son la misma cocción? El del Hub viene redondeado al segundo.
    static func mismaCoccion(_ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b else { return false }
        return abs(a - b) < 1.5
    }

    /// ¿El paro pendiente sigue vigente? Hasta 12 h desde que se decidió.
    static func paroVigente(_ p: ParoPendiente?, ahora: Date) -> Bool {
        guard let p else { return false }
        let pasaron = ahora.timeIntervalSince(p.desde)
        return pasaron >= 0 && pasaron < paroPendienteDura
    }

    enum ParoQue: Equatable { case nada, mandar, quitar }

    /// ¿Qué se hace con el paro pendiente? `pasoJoule`: el paso que dijo el feed de esta conexión (sin dato, «desconocido»).
    /// `quietoDesde`: desde cuándo ese feed dice reposo o error (jouleQuieto; nil sin conexión, sin paso o si calienta).
    ///   · quitar: venció, hay otra cocción (la persona inició una nueva: su decisión de antes ya no cuenta) o el Joule
    ///     volvió y lleva 15 s quieto (ya está parado: no hace falta);
    ///   · mandar: el Joule sigue calentando o cocinando → el «parar» de verdad (como mucho un intento cada 30 s);
    ///   · nada: no hay paro pendiente, el Joule acaba de volver quieto (un solo dato puede no traer el paso) o toca esperar.
    static func paroAlVolver(_ p: ParoPendiente?, pasoJoule: Paso, coccionEmpezo: Date?, quietoDesde: Date?, ultimoIntento: Date?, ahora: Date) -> ParoQue {
        guard let p else { return .nada }
        guard paroVigente(p, ahora: ahora) else { return .quitar }
        if otraCoccionCancela(p, empezo: coccionEmpezo?.timeIntervalSince1970) { return .quitar }
        guard pasoJoule.activo else {
            if let q = quietoDesde, ahora.timeIntervalSince(q) >= paroQuieto { return .quitar }
            return .nada
        }
        if let u = ultimoIntento, ahora.timeIntervalSince(u) < paroReintento { return .nada }
        return .mandar
    }

    /// ¿Otra cocción cancela el paro pendiente? Solo una que empezó DESPUÉS de la que se cerró (la inició la persona
    /// después, aquí o en el otro aparato), como hace el Hub con su cierre (e > empezo + 1). La misma, una anterior (un
    /// estado viejo del Hub) o sin dato no lo cancelan. Si no se sabe el inicio de la cerrada, cuenta cuándo se decidió.
    static func otraCoccionCancela(_ p: ParoPendiente?, empezo: Double?) -> Bool {
        guard let p, let e = empezo else { return false }
        return e > (p.empezo ?? p.desde.timeIntervalSince1970) + 1
    }

    /// El inicio de la cocción más nueva que el Hub conoce (respuesta de jouleEstado): la que late el dueño, si está
    /// activa, o la que latía cuando soltaron el Joule (`ultima`; al soltar se borra al dueño y su estado). nil si ninguna.
    static func coccionDelHub(_ j: [String: Any]?) -> Double? {
        let est = (j?["dueno"] as? [String: Any])?["estado"] as? [String: Any]
        let late = (est?["activa"] as? Bool) == true ? (est?["empezo"] as? NSNumber)?.doubleValue : nil
        let ultima = ((j?["ultima"] as? [String: Any])?["empezo"] as? NSNumber)?.doubleValue
        return [late, ultima].compactMap { $0 }.max()
    }

    /// En el aparato que no tiene el Joule: ¿el dueño late OTRA cocción que la que aquí se sigue? Sí si empezó después
    /// (más de 1,5 s: el inicio del Hub viene redondeado). Entonces la de aquí se cambia por esa, con su inicio; si no, el
    /// inicio local queda viejo y un cierre forzado nombraría la cocción equivocada. Una anterior (un estado viejo) no.
    static func hubLateOtra(local: Date?, hub: Double?) -> Bool {
        guard let l = local, let h = hub else { return false }
        return h > l.timeIntervalSince1970 + 1.5
    }

    enum AvisoCierre: Equatable { case reintentar, avisado, otra }
    /// Lo que el Hub contestó a jouleCierre: lo guardó (avisado), ya sabe de una cocción más nueva (otra: el paro
    /// pendiente se quita, no se para nada) o no contestó bien (se reintenta).
    static func avisoCierre(_ j: [String: Any]?) -> AvisoCierre {
        guard let j, (j["ok"] as? Bool) == true else { return .reintentar }
        return (j["otra"] as? Bool) == true ? .otra : .avisado
    }

    /// El cierre que cuenta el Hub (lo decidió la persona en el otro aparato).
    struct CierreHub: Equatable {
        var id: String
        var empezo: Double?
        /// Hace cuántos segundos se decidió (lo cuenta el Hub: no importa la hora de cada aparato).
        var hace: TimeInterval
    }

    /// Lo que dice el Hub del cierre: nil si no hay, viene mal, lo decidió este mismo aparato, ya se aplicó aquí o venció.
    static func cierreDelHub(_ d: [String: Any]?, miId: String, visto: String?) -> CierreHub? {
        guard let d, let id = d["id"] as? String, !id.isEmpty, id.count <= 64, id != visto,
              let de = d["de"] as? String, !de.isEmpty, de != miId,
              let hace = (d["hace_s"] as? NSNumber)?.doubleValue, hace >= 0, hace < paroPendienteDura else { return nil }
        return CierreHub(id: id, empezo: (d["empezo"] as? NSNumber)?.doubleValue, hace: hace)
    }

    /// ¿El cierre del Hub toca a este aparato? Sí si aquí no hay cocción (queda el paro pendiente) o es la misma; si aquí
    /// hay otra cocción (una más nueva), no se toca.
    static func cierreAplica(_ c: CierreHub, coccionEmpezo: Date?) -> Bool {
        guard let mia = coccionEmpezo else { return true }
        return mismaCoccion(c.empezo, mia.timeIntervalSince1970)
    }

    /// Bytes desde texto hexadecimal (para las pruebas).
    static func bytes(_ h: String) -> [UInt8] {
        var out: [UInt8] = [], s = Substring(h.filter { $0.isHexDigit })
        while s.count >= 2 { out.append(UInt8(s.prefix(2), radix: 16) ?? 0); s = s.dropFirst(2) }
        return out
    }
}
