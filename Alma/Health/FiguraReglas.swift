import Foundation

/// Tu figura en Health: la portada abre siempre con un cuerpo. Primero la figura que la persona trajo o mejoró; si no hay, su
/// escaneo de cuerpo; si no hay, el avatar estándar de hombre o de mujer que eligió. Escanear o traer un archivo es una opción
/// para mejorarlo. Aquí va lo que se decide sin pantalla ni archivos: el orden, qué archivo se acepta, si es un cuerpo entero y
/// de pie, y la lectura de un OBJ.
/// Prueba: Pruebas/Figura.
enum FiguraOrigen: String { case figura, escaneo, estandar }

/// El avatar estándar: viene con la app y no es el cuerpo de nadie (la malla base de MakeHuman, CC0: lo dice la cabecera de cada
/// archivo). Lo elige la persona con un toque; nunca se deduce de su nombre, su foto ni sus datos.
enum FiguraEstandar: String, CaseIterable, Identifiable {
    case hombre, mujer
    var id: String { rawValue }
    var nombre: String { self == .hombre ? "Hombre" : "Mujer" }
    /// Su malla en la app: Recursos/Salud/<recurso>.malla
    var recurso: String { "cuerpo-" + rawValue }
    /// Lo guardado en el aparato. Si falta o está roto, nil: se vuelve a preguntar, nunca se adivina.
    static func lee(_ d: Data?) -> FiguraEstandar? { d.flatMap { FiguraEstandar(rawValue: String(decoding: $0, as: UTF8.self)) } }
    var guardado: Data { Data(rawValue.utf8) }
}

enum FiguraTipo: String, CaseIterable { case usdz, obj }

/// Por qué una figura no se puede usar, dicho para la persona.
enum FiguraFallo: String, Error, CaseIterable {
    case noEsTresD, muyPesado, roto, incompleto, acostada, sinEspacio, noSeGuardo, noSeLeyo, sinCuenta
    var texto: String {
        switch self {
        case .noEsTresD: return "Ese archivo no es un 3D que Alma pueda abrir. Tiene que ser USDZ u OBJ. Si te dieron un .zip, tócalo en Archivos para abrirlo y elige el OBJ."
        case .muyPesado: return "Ese 3D pesa demasiado. Expórtalo otra vez con menos detalle."
        case .roto: return "No se pudo abrir ese 3D. Expórtalo otra vez y vuelve a traerlo."
        case .incompleto: return "No se ve un cuerpo entero: falta una parte, o trae el piso alrededor. Tu figura de ahora se queda como está."
        case .acostada: return "La figura está acostada. Ponla de pie en la app donde la hiciste y vuelve a traerla."
        case .sinEspacio: return "Falta espacio en este aparato. Libera un poco y vuelve a intentarlo."
        case .noSeGuardo: return "No se pudo guardar. Tu figura de ahora se queda como está. Prueba otra vez."
        case .noSeLeyo: return "No se pudo leer todo lo que ya tenías guardado, así que no se cambió nada. Reinicia el teléfono y prueba otra vez. Si sigue igual, bórralo y empieza de nuevo."
        case .sinCuenta: return "Entra a tu cuenta de Alma para usar tu 3D. Lo que ya guardaste sigue en su lugar."
        }
    }
}

/// Una malla sencilla: puntos (x, y, z) y triángulos.
struct FiguraMalla {
    var puntos: [SIMD3<Float>] = []
    var indices: [UInt32] = []

    /// Hacia dónde mira cada punto: el promedio de sus triángulos, los grandes pesan más.
    func normales() -> [SIMD3<Float>] {
        var n = [SIMD3<Float>](repeating: .zero, count: puntos.count)
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = Int(indices[t]), b = Int(indices[t + 1]), c = Int(indices[t + 2])
            let u = puntos[b] - puntos[a], v = puntos[c] - puntos[a]
            let x = SIMD3<Float>(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
            n[a] += x; n[b] += x; n[c] += x
        }
        return n.map { v in
            let l = (v * v).sum().squareRoot()
            return l > 0 && l.isFinite ? v / l : SIMD3<Float>(0, 1, 0)
        }
    }
}

enum FiguraReglas {
    // MARK: Qué abre la portada

    /// En orden: la primera que abra y sea un cuerpo entero es la que se ve. Una cara sola nunca entra; el avatar estándar está
    /// siempre que la persona ya eligió cuál.
    static func candidatas(hayFigura: Bool, hayEscaneo: Bool, hayEstandar: Bool) -> [FiguraOrigen] {
        (hayFigura ? [.figura] : []) + (hayEscaneo ? [.escaneo] : []) + (hayEstandar ? [.estandar] : [])
    }
    /// Se enseñan los dos avatares para elegir solo si no hay nada más que ver: sin figura ni escaneo, o si no abrieron. Así la
    /// portada nunca queda vacía, y quien ya tiene su 3D no tiene que elegir nada.
    static func elige(candidatas c: [FiguraOrigen], ningunaAbre: Bool) -> Bool { !c.contains(.estandar) && (c.isEmpty || ningunaAbre) }
    /// Lo que se avisa en la portada: solo si la figura de la persona está guardada y no se pudo abrir. Nunca se borra sola.
    static func aviso(hayFigura: Bool, seVe: FiguraOrigen?) -> String? {
        hayFigura && seVe != .figura ? "Tu figura no se pudo abrir ahora. Sigue guardada: sal de Health y vuelve a entrar." : nil
    }
    /// El renglón para volver atrás, o nil si no hay a dónde. Cambiar y volver a cambiar deja todo como estaba.
    static func recuperar(hayFigura: Bool, hayAnterior: Bool) -> String? {
        if hayFigura { return hayAnterior ? "Volver a la figura anterior" : "Quitar esta figura" }
        return hayAnterior ? "Recuperar mi figura" : nil
    }
    /// Las carpetas de la figura: la que se ve, la que se está trayendo (todavía sin aceptar), la anterior y la de paso
    /// mientras las dos se cambian de lugar.
    static let carpeta = "figura", carpetaNueva = "figura-nuevo", carpetaAnterior = "figura-anterior", carpetaCambio = "figura-cambio"
    static func archivo(_ t: FiguraTipo) -> String { "modelo." + t.rawValue }
    /// El archivito con el avatar estándar elegido, al lado de esas carpetas.
    static let elegido = "estandar"

    // MARK: Qué archivo se acepta

    /// USDZ: el escaneo de un cuerpo hecho con un teléfono, con su textura, pesa unas decenas de MB como mucho (estimado); 80 deja
    /// margen y frena un archivo inflado antes de abrirlo. OBJ: es texto, por eso pesa más con la misma figura.
    static func tope(_ t: FiguraTipo) -> Int { t == .usdz ? 80_000_000 : 100_000_000 }
    static let triangulosMaximos = 2_000_000, puntosMinimos = 300, puntosPorCara = 1_000

    /// El tipo sale del nombre y del contenido: los dos tienen que decir lo mismo.
    static func tipo(nombre: String, cabeza: [UInt8]) -> FiguraTipo? {
        let zip = cabeza.starts(with: [0x50, 0x4B, 0x03, 0x04])
        switch (nombre as NSString).pathExtension.lowercased() {
        case "usdz": return zip ? .usdz : nil
        case "obj": return !zip && !cabeza.isEmpty && !cabeza.contains(0) ? .obj : nil
        default: return nil
        }
    }

    /// Un USDZ es un zip sin comprimir: la escena primero y al lado solo sus texturas y sonidos. Se revisa su índice antes de
    /// dárselo a Apple: así uno cortado, comprimido, con llave o con rutas hacia afuera ni se intenta abrir.
    /// `lee(desde, cuantos)` da esos bytes, o nil si no los hay.
    static func usdzSano(tamano: Int, lee: (Int, Int) -> [UInt8]?) -> Bool {
        let cola = min(tamano, 65_557)
        guard cola >= 22, let fin = lee(tamano - cola, cola), fin.count == cola else { return false }
        guard let e = stride(from: cola - 22, through: 0, by: -1).first(where: { n(fin, $0, 4) == 0x0605_4B50 && $0 + 22 + n(fin, $0 + 20, 2) == cola }) else { return false }
        let cuantos = n(fin, e + 10, 2), largo = n(fin, e + 12, 4), desde = n(fin, e + 16, 4)
        guard cuantos > 0, cuantos <= 1_000, n(fin, e + 8, 2) == cuantos, largo <= 1_000_000, desde + largo <= tamano - cola + e,
              let indice = lee(desde, largo), indice.count == largo else { return false }
        var i = 0, primero = false
        for _ in 0..<cuantos {
            guard i + 46 <= largo, n(indice, i, 4) == 0x0201_4B50 else { return false }
            let llave = n(indice, i + 8, 2) & 1, metodo = n(indice, i + 10, 2), guardado = n(indice, i + 20, 4), real = n(indice, i + 24, 4)
            let a = n(indice, i + 28, 2), b = n(indice, i + 30, 2), c = n(indice, i + 32, 2), lugar = n(indice, i + 42, 4)
            guard i + 46 + a + b + c <= largo, llave == 0, metodo == 0, guardado == real, lugar + 30 + a + real <= desde,
                  let nombre = String(bytes: indice[(i + 46)..<(i + 46 + a)], encoding: .utf8), nombreSano(nombre) else { return false }
            // La cabecera de cada archivo dice lo mismo que el índice: no se puede enseñar una cosa y traer otra.
            guard let suya = lee(lugar, 30 + a), suya.count == 30 + a, n(suya, 0, 4) == 0x0403_4B50, n(suya, 6, 2) & 1 == 0, n(suya, 8, 2) == 0,
                  n(suya, 26, 2) == a, Array(suya[30...]) == Array(indice[(i + 46)..<(i + 46 + a)]) else { return false }
            if lugar == 0 { primero = ["usd", "usda", "usdc"].contains((nombre as NSString).pathExtension.lowercased()) }
            i += 46 + a + b + c
        }
        return primero
    }
    private static let extensiones: Set<String> = ["usd", "usda", "usdc", "png", "jpg", "jpeg", "heic", "avif", "exr", "m4a", "mp3", "wav"]
    static func nombreSano(_ s: String) -> Bool {
        guard !s.isEmpty, !s.hasPrefix("/"), !s.contains("\\"), !s.contains("\0"), !s.contains(":"), !s.split(separator: "/", omittingEmptySubsequences: false).contains("..") else { return false }
        return s.hasSuffix("/") || extensiones.contains((s as NSString).pathExtension.lowercased())
    }
    private static func n(_ b: [UInt8], _ i: Int, _ k: Int) -> Int {
        guard i >= 0, i + k <= b.count else { return -1 }
        return (0..<k).reduce(0) { $0 | Int(b[i + $1]) << (8 * $1) }
    }

    // MARK: Leer un OBJ

    /// Solo la forma: puntos y caras. Los materiales y sus archivos ni se miran (en Health no hay piel ni textura). Una cara
    /// que apunta a un punto que no existe, o un número roto, es un archivo roto: se dice y no se dibuja nada a medias.
    static func malla(_ b: UnsafeRawBufferPointer) throws -> FiguraMalla {
        var m = FiguraMalla(), i = 0, cara: [UInt32] = []
        let fin = b.count
        func blanco(_ c: UInt8) -> Bool { c == 32 || c == 9 || c == 13 }
        func entero() -> Int? {
            var s = 1, v = 0, hay = false
            if i < fin, b[i] == 45 { s = -1; i += 1 }
            while i < fin, b[i] >= 48, b[i] <= 57 {
                v = v * 10 + Int(b[i] - 48); hay = true; i += 1
                if v > 1_000_000_000 { return nil }
            }
            return hay ? s * v : nil
        }
        func decimal() -> Float? {
            while i < fin, blanco(b[i]) { i += 1 }
            var s = 1.0, v = 0.0, e = 0, hay = false
            if i < fin, b[i] == 45 || b[i] == 43 { if b[i] == 45 { s = -1 }; i += 1 }
            while i < fin, b[i] >= 48, b[i] <= 57 { v = v * 10 + Double(b[i] - 48); hay = true; i += 1 }
            if i < fin, b[i] == 46 {
                i += 1
                while i < fin, b[i] >= 48, b[i] <= 57 { v = v * 10 + Double(b[i] - 48); e -= 1; hay = true; i += 1 }
            }
            if hay, i < fin, b[i] == 101 || b[i] == 69 {
                i += 1
                if i < fin, b[i] == 43 { i += 1 }
                guard let x = entero(), abs(x) < 400 else { return nil }
                e += x
            }
            let r = Float(s * v * pow(10, Double(e)))
            return hay && r.isFinite && abs(r) < 1e9 ? r : nil
        }
        while i < fin {
            while i < fin, blanco(b[i]) { i += 1 }
            if i + 1 < fin, blanco(b[i + 1]), b[i] == 118 {          // v x y z
                i += 1
                guard let x = decimal(), let y = decimal(), let z = decimal() else { throw FiguraFallo.roto }
                guard m.puntos.count < triangulosMaximos * 2 else { throw FiguraFallo.muyPesado }
                m.puntos.append(SIMD3<Float>(x, y, z))
            } else if i + 1 < fin, blanco(b[i + 1]), b[i] == 102 {   // f a/… b/… c/…
                i += 1
                cara.removeAll(keepingCapacity: true)
                while i < fin, b[i] != 10 {
                    if blanco(b[i]) { i += 1; continue }
                    guard let k = entero() else { throw FiguraFallo.roto }
                    let p = k > 0 ? k - 1 : m.puntos.count + k
                    guard k != 0, p >= 0, p < m.puntos.count else { throw FiguraFallo.roto }
                    guard cara.count < puntosPorCara else { throw FiguraFallo.muyPesado }
                    cara.append(UInt32(p))
                    while i < fin, b[i] != 10, !blanco(b[i]) { i += 1 }
                }
                guard cara.count >= 3 else { throw FiguraFallo.roto }
                guard m.indices.count / 3 + cara.count - 2 <= triangulosMaximos else { throw FiguraFallo.muyPesado }
                for k in 1..<(cara.count - 1) { m.indices += [cara[0], cara[k], cara[k + 1]] }
            }
            while i < fin, b[i] != 10 { i += 1 }
            i += 1
        }
        guard m.puntos.count >= puntosMinimos, !m.indices.isEmpty else { throw FiguraFallo.roto }
        return m
    }

    // MARK: ¿Es un cuerpo entero y de pie?

    enum Postura { case dePie, zArriba, acostada }
    /// Muchas apps de 3D guardan con Z hacia arriba: si lo más alto es Z, se para. Si lo más largo es el ancho, está acostada.
    static func postura(ancho: Float, alto: Float, fondo: Float) -> Postura {
        guard ancho.isFinite, alto.isFinite, fondo.isFinite else { return .acostada }
        if ancho > max(alto, fondo) * 1.15 { return .acostada }
        return fondo > alto * 1.3 ? .zArriba : .dePie
    }

    /// Un cuerpo entero de pie: más alto que ancho (o con los brazos abiertos, casi igual), bastante más alto que hondo, sin
    /// huecos de altura, y con la cabeza en su proporción. En un busto o de la cintura para arriba la cabeza ocupa mucho más
    /// de la altura y el cuello queda más abajo. Un escaneo de este aparato viene en metros: ahí además se mide la altura.
    static func cuerpoEntero(_ puntos: [SIMD3<Float>], enMetros: Bool) -> Bool {
        guard puntos.count >= puntosMinimos, var a = puntos.first else { return false }
        var z = a
        for p in puntos {   // un solo eje roto se cuela en el mínimo y el máximo, y más abajo cierra la app
            guard p.x.isFinite, p.y.isFinite, p.z.isFinite else { return false }
            a = pointwiseMin(a, p); z = pointwiseMax(z, p)
        }
        let t = z - a
        guard t.y.isFinite, t.y > 0, t.x.isFinite, t.z.isFinite, t.y >= t.x * 0.95, t.y >= t.z * 2.2, !enMetros || (t.y >= 1.2 && t.y <= 2.4) else { return false }
        // Rebanadas de alto: qué tan ancho es el cuerpo en cada una.
        let k = 40
        var izq = [Float](repeating: .infinity, count: k), der = [Float](repeating: -.infinity, count: k), atras = izq, frente = der
        for p in puntos {
            let i = min(k - 1, max(0, Int((p.y - a.y) / t.y * Float(k))))
            izq[i] = min(izq[i], p.x); der[i] = max(der[i], p.x); atras[i] = min(atras[i], p.z); frente[i] = max(frente[i], p.z)
        }
        // Una malla con pocos puntos puede saltarse una rebanada (toma la de abajo); tres seguidas ya son un hueco de verdad.
        var grueso: [Float] = [], hueco = 0
        for i in 0..<k {
            let hay = der[i] >= izq[i]
            hueco = hay ? 0 : hueco + 1
            guard hueco < 3 else { return false }
            grueso.append(hay ? max(der[i] - izq[i], frente[i] - atras[i]) / t.y : grueso.last ?? 0)
        }
        let cabeza = grueso[37], cuello = (18...37).min { grueso[$0] < grueso[$1] } ?? 0
        return cabeza <= 0.15 || cuello >= 29
    }
}
