import Foundation

/// La figura propia de una persona en Health (Juan, 31-dic-2026: «deberíamos tener una versión muy parecida a mí ya en Health»):
/// qué es un archivo «.almafigura» y cuándo se le cree. Es un dato, nunca un programa: aquí se revisa el formato, los tamaños, que
/// cada pieza quepa y que ningún número salga de lo que un cuerpo puede medir; a la página que lo dibuja solo le llega lo que pasó.
/// El motor que lo dibuja vive en la app y no trae el cuerpo de nadie; el archivo de una persona nunca entra al repo.
///
/// Formato, versión 1 (todo little endian): «ALMAFIG1» · u32 con el largo de la cabecera · cabecera JSON · ceros hasta múltiplo
/// de 4 · las piezas seguidas, cada una en múltiplo de 4. Prueba: Pruebas/CuerpoPropio (arma uno de mentira).
enum CuerpoPropioReglas {
    static let extensionArchivo = "almafigura", tipoArchivo = "com.spacioam.alma.figura"
    static let marca = Array("ALMAFIG1".utf8)
    /// Lo que esta app sabe leer y dibujar.
    static let version = 1, motor = 1
    static let maxArchivo = 40_000_000, maxCabecera = 262_144, maxPiezas = 96, maxValores = 200
    static let puntos = 1_000...200_000, estatura = 1.0...2.3, huesos = 57, ladoFoto = 64...4_096

    enum Fallo: Error, Equatable {
        case noEsFigura, muyPesada, rota, masNueva, sinLentes, sinCara, sinEspacio, noSeGuardo
        var texto: String {
            switch self {
            case .noEsFigura: return "Ese archivo no es una figura de Alma."
            case .muyPesada: return "Esa figura pesa demasiado para abrirla aquí."
            case .rota: return "La figura llegó incompleta o dañada. Pide que te la manden otra vez."
            case .masNueva: return "Esa figura es de una versión más nueva. Actualiza Alma y vuelve a abrirla."
            case .sinLentes: return "A esa figura le faltan sus lentes. Pide que te la manden completa."
            case .sinCara: return "La foto de esa figura no viene como Alma la espera. Pide que te la manden otra vez."
            case .sinEspacio: return "No hay espacio en el teléfono para guardar tu figura."
            case .noSeGuardo: return "No se pudo guardar tu figura. Prueba otra vez."
            }
        }
    }
    enum Tipo: String {
        case u8, i8, u16, i16, u32, f32, jpg
        var bytes: Int { switch self { case .u8, .i8, .jpg: return 1; case .u16, .i16: return 2; case .u32, .f32: return 4 } }
    }
    /// Un pedazo de los datos: dónde está dentro del archivo y cómo se lee.
    struct Pieza: Equatable { let nombre: String, tipo: Tipo, por: Int, cuantos: Int, escala: Double, desde: Int, largo: Int }
    struct Figura: Equatable {
        let id: String, creada: String, estatura: Double, puntos: Int, lentes: Bool
        let piezas: [String: Pieza]
        /// La cabecera escrita de nuevo, solo con lo revisado: es la única que ve la página.
        let cabecera: Data
    }

    /// ¿Este archivo es para Health? Por su nombre: así nunca se carga en el chat, que manda al Hub lo que recibe.
    static func esFigura(_ nombre: String) -> Bool { (nombre as NSString).pathExtension.lowercased() == extensionArchivo }

    // MARK: Leer

    /// Revisa el archivo entero y da lo que se puede dibujar, o por qué no. `huella` es el SHA-256 en hexadecimal.
    static func lee(_ d: Data, huella: (Data) -> String) throws -> Figura {
        guard d.count <= maxArchivo else { throw Fallo.muyPesada }
        let d = d.startIndex == 0 ? d : Data(d)
        guard d.count > 12, Array(d[0..<7]) == Array(marca[0..<7]) else { throw Fallo.noEsFigura }
        guard d[7] == marca[7] else { throw Fallo.masNueva }
        let largo = Int(d[8]) | Int(d[9]) << 8 | Int(d[10]) << 16 | Int(d[11]) << 24
        guard largo > 1, largo <= maxCabecera, 12 + largo <= d.count else { throw Fallo.rota }
        let base = (12 + largo + 3) / 4 * 4
        guard base < d.count, let c = (try? JSONSerialization.jsonObject(with: d[12..<(12 + largo)])) as? [String: Any],
              c["formato"] as? String == "alma-figura", let v = entero(c["version"]), let mo = entero(c["motor"]) else { throw Fallo.rota }
        guard v <= version, mo <= motor else { throw Fallo.masNueva }
        guard v >= 1, mo >= 1, let id = c["id"] as? String, UUID(uuidString: id) != nil, let creada = c["creada"] as? String, esFecha(creada),
              let alto = numero(c["estatura"]), estatura.contains(alto), let n = entero(c["puntos"]), puntos.contains(n),
              let lista = c["piezas"] as? [[String: Any]], !lista.isEmpty, lista.count <= maxPiezas, let suma = c["sha256"] as? String else { throw Fallo.rota }
        guard huella(d[base...]) == suma.lowercased() else { throw Fallo.rota }

        var piezas: [String: Pieza] = [:]
        for x in lista {
            guard let nombre = x["nombre"] as? String, esNombre(nombre, 32), piezas[nombre] == nil, let desde = entero(x["desde"]), let l = entero(x["largo"]),
                  let cuantos = entero(x["cuantos"]), let por = entero(x["por"]), (1...maxArchivo).contains(cuantos), (1...16).contains(por),
                  desde >= 0, desde <= d.count, desde % 4 == 0, l > 0, l <= d.count - base - desde else { throw Fallo.rota }
            // Una pieza de un tipo que todavía no conocemos no estorba: se deja fuera.
            guard let t = (x["tipo"] as? String).flatMap(Tipo.init) else { continue }
            let escala = x["escala"] == nil ? 1 : numero(x["escala"]) ?? 0
            guard l == cuantos * por * t.bytes, escala != 0, abs(escala) <= 1_000 else { throw Fallo.rota }
            piezas[nombre] = Pieza(nombre: nombre, tipo: t, por: por, cuantos: cuantos, escala: escala, desde: base + desde, largo: l)
        }
        let valores = try revisa(c["valores"] as? [String: Any] ?? [:])
        guard let piel = piezas["piel.p"], piel.cuantos == n, piel.por == 3 else { throw Fallo.rota }
        try cuerpoEntero(piel, d)
        for p in piezas.values { try sana(p, piezas, puntos: n, d) }
        guard let foto = piezas["foto"], foto.tipo == .jpg else { throw Fallo.rota }
        let lentes = piezas["lentes.p"] != nil && (piezas["lentes.i"]?.cuantos ?? 0) >= 50
        if numero(valores["lentes_siempre"]) == 1, !lentes { throw Fallo.sinLentes }

        let limpia: [String: Any] = ["formato": "alma-figura", "version": v, "motor": mo, "estatura": alto, "puntos": n, "valores": valores,
                                     "piezas": piezas.values.filter { $0.tipo != .jpg }.sorted { $0.nombre < $1.nombre }.map {
                                         ["nombre": $0.nombre, "tipo": $0.tipo.rawValue, "por": $0.por, "cuantos": $0.cuantos, "escala": $0.escala] as [String: Any] }]
        guard let j = try? JSONSerialization.data(withJSONObject: limpia, options: .sortedKeys) else { throw Fallo.rota }
        return Figura(id: id, creada: creada, estatura: alto, puntos: n, lentes: lentes, piezas: piezas, cabecera: j)
    }

    // MARK: Cada pieza

    private static func sana(_ p: Pieza, _ todas: [String: Pieza], puntos n: Int, _ d: Data) throws {
        let partes = p.nombre.split(separator: "."), hermana = todas["\(partes[0]).p"]
        switch (p.tipo, partes.last.map(String.init) ?? "") {
        case (.jpg, _):
            guard let t = medidasJpg(d[p.desde..<(p.desde + p.largo)]), ladoFoto.contains(t.ancho), ladoFoto.contains(t.alto) else { throw Fallo.rota }
        case (.f32, _):
            guard todos(p, d, { (x: Float) in x.isFinite && abs(x) < 1e6 }) else { throw Fallo.rota }
        case (_, "i") where partes.count == 2:
            // Un triángulo solo puede nombrar puntos que existen.
            guard p.por == 3, let tope = hermana?.cuantos else { throw Fallo.rota }
            let bien = p.tipo == .u16 ? todos(p, d) { (x: UInt16) in Int(x) < tope } : p.tipo == .u32 ? todos(p, d) { (x: UInt32) in Int(x) < tope } : false
            guard bien else { throw Fallo.rota }
        case (_, "h") where partes.count == 2:
            guard p.tipo == .u8, p.por == 4, p.cuantos == hermana?.cuantos, todos(p, d, { (x: UInt8) in Int(x) < huesos }) else { throw Fallo.rota }
        case (_, "n") where partes.count == 2, (_, "w") where partes.count == 2:
            guard p.cuantos == hermana?.cuantos else { throw Fallo.rota }
        default: break
        }
    }
    private static func todos<T>(_ p: Pieza, _ d: Data, _ vale: (T) -> Bool) -> Bool {
        d.withUnsafeBytes { b in
            for i in stride(from: p.desde, to: p.desde + p.largo, by: MemoryLayout<T>.size) where !vale(b.loadUnaligned(fromByteOffset: i, as: T.self)) { return false }
            return true
        }
    }
    /// De pie y del alto que dice: una cara suelta o una malla aplastada no es un cuerpo.
    private static func cuerpoEntero(_ p: Pieza, _ d: Data) throws {
        guard p.tipo == .i16 || p.tipo == .f32, abs(p.escala) <= 1 else { throw Fallo.rota }
        let paso = p.tipo.bytes
        var menor = [Double](repeating: .infinity, count: 3), mayor = [Double](repeating: -.infinity, count: 3)
        d.withUnsafeBytes { b in
            for i in 0..<(p.cuantos * 3) {
                let o = p.desde + i * paso
                let v = (p.tipo == .i16 ? Double(b.loadUnaligned(fromByteOffset: o, as: Int16.self)) : Double(b.loadUnaligned(fromByteOffset: o, as: Float.self))) * p.escala
                menor[i % 3] = min(menor[i % 3], v); mayor[i % 3] = max(mayor[i % 3], v)
            }
        }
        let alto = mayor[1] - menor[1], ancho = mayor[0] - menor[0], fondo = mayor[2] - menor[2]
        guard alto.isFinite, estatura.contains(alto), ancho > 0.2, ancho < 2.4, fondo > 0.08, fondo < 1.5 else { throw Fallo.rota }
    }

    /// El tamaño que dice un JPG, sin abrirlo: una foto chica por fuera y enorme por dentro no pasa.
    static func medidasJpg(_ d: Data) -> (ancho: Int, alto: Int)? {
        let b = [UInt8](d)
        guard b.count > 11, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
        var i = 2
        while i + 9 < b.count {
            guard b[i] == 0xFF else { return nil }
            let m = b[i + 1]
            if m == 0xFF { i += 1; continue }
            if (0xC0...0xCF).contains(m), m != 0xC4, m != 0xC8, m != 0xCC { return (Int(b[i + 7]) << 8 | Int(b[i + 8]), Int(b[i + 5]) << 8 | Int(b[i + 6])) }
            let l = Int(b[i + 2]) << 8 | Int(b[i + 3])
            guard l >= 2, m != 0xDA else { return nil }
            i += 2 + l
        }
        return nil
    }

    // MARK: Los valores (tono, corte, ojos…)

    /// Números, listas de números (hasta dos niveles, 64 por lista) y textos cortos sin signos. Nada más llega a la página.
    private static func revisa(_ v: [String: Any]) throws -> [String: Any] {
        guard v.count <= maxValores else { throw Fallo.rota }
        var r: [String: Any] = [:]
        for (k, x) in v {
            guard esNombre(k, 40, mayusculas: true) else { throw Fallo.rota }
            if nombraRopa(k) { continue }   // de la ropa no opina el archivo
            if let n = numero(x) { r[k] = n } else if let t = x as? String {
                guard t.count <= 40, t.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || " _-#.".unicodeScalars.contains($0) }) else { throw Fallo.rota }
                r[k] = t
            } else if let l = x as? [Any], l.count <= 64 {
                r[k] = try l.map { y -> Any in
                    if let n = numero(y) { return n }
                    guard let ll = y as? [Any], ll.count <= 64 else { throw Fallo.rota }
                    return try ll.map { z -> Double in guard let n = numero(z) else { throw Fallo.rota }; return n }
                }
            } else { throw Fallo.rota }
        }
        return r
    }
    private static func numero(_ x: Any?) -> Double? {
        guard let n = x as? NSNumber, n.doubleValue.isFinite, abs(n.doubleValue) <= 1e9 else { return nil }
        return n.doubleValue
    }
    private static func entero(_ x: Any?) -> Int? { numero(x).flatMap { $0 == $0.rounded() ? Int($0) : nil } }
    private static func esNombre(_ s: String, _ tope: Int, mayusculas: Bool = false) -> Bool {
        guard let p = s.unicodeScalars.first, ("a"..."z").contains(p), s.count <= tope, !s.hasSuffix("."), !s.contains("..") else { return false }
        return s.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "." || $0 == "_" || (mayusculas && ("A"..."Z").contains($0)) }
    }
    private static func esFecha(_ s: String) -> Bool {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return s.count == 10 && p.count == 3 && (2020...2100).contains(p[0]) && (1...12).contains(p[1]) && (1...31).contains(p[2])
    }

    // MARK: La ropa (regla fija: de cuerpo entero, siempre con short y con la parte de arriba puesta)

    /// Lo que lleva puesto un cuerpo entero en Health. Lo decide la app y nunca el archivo: un valor suyo que hable de ropa se deja
    /// fuera, la foto se mira punto por punto (`cuida`) y el 3D solo sale si el motor confirma que lo vistió (cuerpo-visor.js).
    static let ropa = ["short", "top"]
    static func nombraRopa(_ k: String) -> Bool {
        let p = k.lowercased().prefix { $0 != "." && $0 != "_" }
        return ["ropa", "prenda", "prendas", "short", "top", "camisa", "playera", "desnudo"].contains(String(p))
    }
    enum Visto { case entero, busto }
    /// La foto lista para verse. Con la cara en su lugar, tela en el pecho, la cadera y los muslos, y piel a la vista en los dos brazos
    /// y las dos piernas (así se sabe que lo oscuro es tela y no la luz), queda como vino. Si falta tela en
    /// alguno, del busto para abajo se borra de los datos mismos, así ninguna pantalla puede enseñarlo. Si ni la cara está donde
    /// debe, no se sabe qué se vería y la figura no se abre. En la duda se enseña menos: una ropa clara o de color cálido también
    /// deja solo el busto. `px`: RGBA, 4 por punto, la fila de arriba primero.
    static func cuida(_ px: inout [UInt8], ancho: Int, alto: Int) throws -> Visto {
        guard ancho > 0, alto > 0, px.count == ancho * alto * 4, abs(Double(ancho) / Double(alto) / fotoForma - 1) < 0.05 else { throw Fallo.sinCara }
        // El color de la piel tira al rojo con cualquier tono y cualquier luz; la tela que se acepta es gris, azul o negra.
        func parte(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>, _ vale: (Int, Int, Int) -> Bool) -> Double {
            var si = 0, n = 0
            for f in stride(from: Int(y.lowerBound * Double(alto)), to: min(alto, Int(y.upperBound * Double(alto)) + 1), by: max(1, alto / 800)) {
                for c in stride(from: Int(x.lowerBound * Double(ancho)), to: min(ancho, Int(x.upperBound * Double(ancho)) + 1), by: max(1, ancho / 400)) {
                    let i = (f * ancho + c) * 4
                    n += 1; if vale(Int(px[i]), Int(px[i + 1]), Int(px[i + 2])) { si += 1 }
                }
            }
            return n == 0 ? 0 : Double(si) / Double(n)
        }
        let piel = { (r: Int, g: Int, b: Int) in max(r, g, b) > 50 && Double(r - b) > 0.08 * Double(r + g + b) }
        let tela = { (r: Int, g: Int, b: Int) in max(r, g, b) < 150 && Double(r - b) < 0.05 * Double(r + g + b + 1) }
        guard parte(0.43...0.57, 0.17...0.31, piel) > 0.4 else { throw Fallo.sinCara }
        let puesta = [(0.36...0.64, 0.38...0.60), (0.34...0.66, 0.665...0.70), (0.34...0.46, 0.70...0.77), (0.55...0.67, 0.70...0.77)].allSatisfy { parte($0.0, $0.1, tela) > 0.95 }
        // Con el fondo igual de oscuro no se distingue la tela de la sombra.
        let fondo = [0.0...0.06, 0.94...1.0].allSatisfy { parte($0, 0.60...0.80, tela) < 0.05 }
        let piernas = 0.84...0.96, brazos = 0.47...0.57
        let conPiel = [(0.17...0.28, brazos), (0.72...0.83, brazos), (0.32...0.40, piernas), (0.58...0.67, piernas)].allSatisfy { parte($0.0, $0.1, piel) > 0.5 && parte($0.0, $0.1, tela) < 0.05 }
        if puesta, fondo, conPiel { return .entero }
        borraAbajo(&px, ancho: ancho, alto: alto)
        return .busto
    }
    /// Hasta dónde llega el busto en la foto: entero hasta los hombros y de ahí se pierde en el fondo.
    static let busto = 0.30...0.345
    private static func borraAbajo(_ px: inout [UInt8], ancho: Int, alto: Int) {
        let tira = max(1, ancho / 40), desde = busto.lowerBound * Double(alto), hasta = busto.upperBound * Double(alto)
        px.withUnsafeMutableBufferPointer { p in
            for f in Int(desde)..<alto {
                let k = min(1, max(0, (Double(f) - desde) / (hasta - desde))), i0 = f * ancho * 4
                for c in 0..<3 {
                    var izq = 0, der = 0
                    for x in 0..<tira { izq += Int(p[i0 + x * 4 + c]); der += Int(p[i0 + (ancho - 1 - x) * 4 + c]) }
                    let a = Double(izq) / Double(tira), b = Double(der) / Double(tira)
                    for x in 0..<ancho {
                        let i = i0 + x * 4 + c, fondo = a + (b - a) * Double(x) / Double(ancho)
                        p[i] = UInt8(min(255, max(0, Double(p[i]) * (1 - k) + fondo * k)))
                    }
                }
            }
        }
    }

    // MARK: Lo que se ve

    /// Qué enseña el cubo: la foto de la figura al instante, y el 3D encima cuando ya pintó su primer cuadro. Tapada, nada.
    enum Capa { case foto, tresD }
    static func capa(pinto: Bool, fallo: Bool) -> Capa { pinto && !fallo ? .tresD : .foto }
    /// Cómo se acomoda la foto (1170 x 2532, de la cabeza a las rodillas): en un teléfono de pie llena la pantalla; en una pantalla
    /// más ancha se acerca para que la persona no quede chiquita, y sube para que la cabeza siga dentro. `alto` es cuántas veces
    /// el alto de la pantalla; `sube`, qué parte de ese alto se va por arriba.
    static let fotoForma = 1170.0 / 2532, aireArriba = 0.13
    static func encuadre(ancho: Double, alto: Double) -> (alto: Double, sube: Double) {
        guard ancho > 0, alto > 0 else { return (1, 0) }
        let forma = ancho / alto
        if forma <= fotoForma * 1.3 { return (max(1, forma / fotoForma), 0) }
        let a = forma > 1 ? 1.7 : 1.2
        return (a, min(aireArriba * a, a - 1))
    }
    /// El 3D se arma solo si el motor está, la figura se ve y no viene de cerrarse dos veces por falta de memoria.
    static let caidas = 2
    static func arma(hayMotor: Bool, tapada: Bool, aLaVista: Bool, caidas n: Int) -> Bool { hayMotor && !tapada && aLaVista && n < caidas }

    /// Lo que la página puede pedir, y nada más. nil = no existe.
    enum Pedido: Equatable { case pagina, visor, motor, cabecera, pieza(String) }
    static let esquema = "alma-cuerpo", casa = "figura"
    static func pedido(_ u: URL?) -> Pedido? {
        guard let u, u.scheme == esquema, u.host == casa, u.query == nil else { return nil }
        switch u.path {
        case "/": return .pagina
        case "/visor.js": return .visor
        case "/motor.js": return .motor
        case "/figura.json": return .cabecera
        default:
            let n = String(u.path.dropFirst("/pieza/".count))
            return u.path.hasPrefix("/pieza/") && esNombre(n, 32) ? .pieza(n) : nil
        }
    }
    /// Sin red, sin marcos, sin formularios y sin código que no venga en la app.
    static let candado = "default-src 'none'; script-src \(esquema):; connect-src \(esquema):; img-src blob:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
}
