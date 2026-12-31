import Foundation

/// Escanear mi cara (Juan, 31-dic-2026: «toda la parte de la toma es poco intuitiva»): como registrar Face ID, que ya todos
/// conocen. La cara dentro de un círculo y un anillo de rayitas que se llenan. Lo que cuenta es el ángulo entre la cámara y la
/// cabeza: da igual si la persona gira la cabeza, si mueve el teléfono con la mano o si hace las dos cosas. Aquí va lo que se
/// decide sin cámara: qué se dice, cuándo se llena cada tramo, cuándo se rinde y si la toma alcanza. La pantalla:
/// EscaneoRostroVista. La cuenta de la malla: EscaneoCaraMallaReglas y EscaneoCaraSumaReglas. Prueba: Pruebas/EscaneoCara.

/// Lo que se ve de la cara en un cuadro, sin los nombres de Apple.
struct CaraVista: Equatable {
    /// Hay una cara y ARKit la sigue.
    var sigue = false
    /// Metros de la cámara a la cara.
    var lejos = 0.0
    /// Dónde está en el círculo: 0,0 el centro; 1 el borde. x a la derecha de la pantalla, y hacia arriba.
    var x = 0.0, y = 0.0
    /// Hacia dónde apunta la nariz, en grados y como se ve en la pantalla: 0,0 = a la cámara.
    var ladoX = 0.0, ladoY = 0.0
    /// Qué tan claro está el cuadro (0 a 1) y qué tan rápido cambia el ángulo (grados por segundo).
    var luz = 0.5, prisa = 0.0
}

/// Una frase corta a la vez.
enum CaraFrase: Equatable, CaseIterable {
    case abriendo, sinCara, pocaLuz, acercate, alejate, alCentro, alFrente, gira, unPocoMas, masDespacio, falta, listo
    var texto: String {
        switch self {
        case .abriendo: return "Abriendo la cámara…"
        case .sinCara: return "Pon tu cara en el círculo"
        case .pocaLuz: return "Falta luz"
        case .acercate: return "Acércate un poco"
        case .alejate: return "Aléjate un poco"
        case .alCentro: return "Ponla al centro"
        case .alFrente: return "Mira al frente"
        case .gira: return "Mueve la cabeza en círculo"
        case .unPocoMas: return "Un poco más"
        case .masDespacio: return "Más despacio"
        case .falta: return "Sigue la flecha"
        case .listo: return "Listo"
        }
    }
}

/// El anillo: doce tramos, como las horas de un reloj, según hacia dónde apunta la nariz en la pantalla.
struct CaraAnillo: Equatable {
    static let tramos = 12, rayitas = 72
    /// Cuántos cuadros buenos hacen falta para dar un tramo por visto.
    static let cuadros = 2
    private(set) var vistos = [Int](repeating: 0, count: tramos)

    func lleno(_ t: Int) -> Bool { vistos.indices.contains(t) && vistos[t] >= Self.cuadros }
    var llenos: Int { (0..<Self.tramos).filter { lleno($0) }.count }
    var completo: Bool { llenos == Self.tramos }
    var avance: Double { Double(llenos) / Double(Self.tramos) }
    /// Anota un cuadro bueno. true = con este se acaba de llenar (ahí vibra).
    mutating func anota(_ t: Int) -> Bool {
        guard vistos.indices.contains(t), !lleno(t) else { return false }
        vistos[t] += 1
        return lleno(t)
    }
    mutating func vacia(_ ts: [Int]) { for t in ts where vistos.indices.contains(t) { vistos[t] = 0 } }
    /// El que falta más cerca de hacia donde ya apunta (o de arriba, si está al frente).
    func siguiente(desde a: Double?) -> Int? {
        let faltan = (0..<Self.tramos).filter { !lleno($0) }
        let d = a ?? 0
        return faltan.min { Self.separa(Self.angulo($0), d) < Self.separa(Self.angulo($1), d) }
    }
    /// El centro de cada tramo, en grados desde arriba y hacia la derecha, como un reloj.
    static func angulo(_ t: Int) -> Double { Double(t) * 360 / Double(tramos) }
    static func tramo(_ grados: Double) -> Int {
        guard grados.isFinite else { return 0 }
        let v = grados.truncatingRemainder(dividingBy: 360), vuelta: Double = v < 0 ? v + 360 : v
        let t: Double = vuelta * Double(tramos) / 360
        return Int(t.rounded()) % tramos
    }
    static func separa(_ a: Double, _ b: Double) -> Double { let d = abs(a - b).truncatingRemainder(dividingBy: 360); return min(d, 360 - d) }
    static func tramoDe(rayita r: Int) -> Int { tramo((Double(r) + 0.5) * 360 / Double(rayitas)) }
}

enum EscaneoCaraReglas {
    // MARK: Antes de empezar

    static let antes = "Quítate los lentes y busca buena luz"
    /// Antes de la toma: qué se guarda, dónde se queda y cómo se borra.
    static let queSeGuarda = "Se guardan la forma y el color de tu cara, solo en este aparato: no van a internet ni a iCloud. Los borras cuando quieras en Mejorar mi 3D, con «Borrar mi 3D»."
    static let sinTrueDepth = "Para escanear tu cara hace falta un iPhone o iPad con Face ID."
    static let espacioMinimo: Int64 = 300_000_000
    /// Por qué no se puede empezar, dicho para la persona. nil = adelante.
    static func freno(conTrueDepth: Bool, camaraNegada: Bool, libre: Int64?) -> String? {
        if !conTrueDepth { return sinTrueDepth }
        if camaraNegada { return "Alma no tiene permiso para usar la cámara. Actívalo en Ajustes y vuelve." }
        if let libre, libre < espacioMinimo { return "Falta espacio en tu teléfono. Libera un poco y vuelve." }
        return nil
    }

    // MARK: Lo que se ve

    /// Hacia dónde apunta la nariz, en grados. `nariz`: la dirección en que mira la cara; `aCamara`: de la cara a la cámara; las
    /// dos en los mismos ejes. `derecha` y `arriba`: los ejes de la pantalla. No le importa quién se movió.
    static func mirada(nariz: SIMD3<Float>, aCamara: SIMD3<Float>, derecha: SIMD3<Float>, arriba: SIMD3<Float>) -> (x: Double, y: Double) {
        let n = CaraCuenta.unidad(nariz), c = CaraCuenta.unidad(aCamara)
        let grados = acos(min(1, max(-1, Double(CaraCuenta.punto(n, c))))) * 180 / Double.pi
        let lado = n - c * CaraCuenta.punto(n, c), x = Double(CaraCuenta.punto(lado, CaraCuenta.unidad(derecha))), y = Double(CaraCuenta.punto(lado, CaraCuenta.unidad(arriba)))
        let l = (x * x + y * y).squareRoot()
        guard grados.isFinite, l > 1e-6 else { return (x: 0, y: 0) }
        return (x: x / l * grados, y: y / l * grados)
    }

    static let luzMinima = 0.13
    /// Donde la cámara de Face ID mide mejor una cara, en metros.
    static let cerca = 0.27, lejos = 0.46
    /// Lo que impide medir. nil = se ve bien. Mientras gira se perdona más: la cara se corre sola del centro.
    static func estorbo(_ v: CaraVista, girando: Bool) -> CaraFrase? {
        guard v.sigue, v.lejos.isFinite, v.x.isFinite, v.y.isFinite else { return .sinCara }
        if !(v.luz >= luzMinima) { return .pocaLuz }
        let aire = girando ? 0.04 : 0
        if v.lejos < cerca - aire { return .alejate }
        if v.lejos > lejos + aire { return .acercate }
        if (v.x * v.x + v.y * v.y).squareRoot() > (girando ? 0.75 : 0.45) { return .alCentro }
        return nil
    }
    /// Para empezar hay que mirar más o menos a la cámara.
    static let frente = 14.0
    static func alFrente(_ v: CaraVista) -> Bool { (v.ladoX * v.ladoX + v.ladoY * v.ladoY).squareRoot() <= frente }

    /// Más rápido que esto la foto sale movida, y el cuadro no se usa.
    static let prisaMaxima = 75.0
    /// Cuánto hay que girar para llenar un tramo: de lado bastante, para que se vean las orejas; hacia arriba y abajo, poco.
    static let giroLado = 32.0, giroAlto = 15.0
    /// Hacia qué tramo apunta y cuánto le falta (1 = ya llegó). Se mide desde donde miraba al frente.
    static func apunta(_ v: CaraVista, frente f: (x: Double, y: Double)) -> (tramo: Int, grados: Double, llega: Double) {
        let x = v.ladoX - f.x, y = v.ladoY - f.y, grados = atan2(x, y) * 180 / Double.pi
        let a = x / giroLado, b = y / giroAlto
        return (tramo: CaraAnillo.tramo(grados), grados: grados, llega: (a * a + b * b).squareRoot())
    }
    /// Lo que se dice mientras se llena el anillo. `quietoHace`: segundos sin llenar un tramo nuevo.
    static func frase(_ v: CaraVista, llega: Double, tramoLleno: Bool, quietoHace: Double, llenos: Int) -> CaraFrase {
        if let e = estorbo(v, girando: true) { return e }
        if v.prisa > prisaMaxima { return .masDespacio }
        if quietoHace > 3, llenos > 0 { return .falta }
        if llega > 0.45, llega < 1, !tramoLleno { return .unPocoMas }
        return .gira
    }
    /// Una frase se queda al menos esto, para que se alcance a leer; las que frenan la toma entran de una vez.
    static let fraseMinima = 0.7

    /// Lo que vale un cuadro, de 0 a 1: cerca, con luz y sin prisa. El error de la cámara crece con el cuadrado de la distancia.
    static func calidad(_ v: CaraVista) -> Double {
        guard v.lejos.isFinite, v.lejos > 0, v.prisa.isFinite, v.luz.isFinite else { return 0 }
        let d = min(1, (0.32 / v.lejos) * (0.32 / v.lejos)), l = min(1, max(0, (v.luz - 0.08) / 0.22)), q = min(1, max(0, 1.2 - v.prisa / prisaMaxima))
        return d * (0.4 + 0.6 * l) * q
    }

    // MARK: Los tiempos (segundos): nada espera para siempre

    /// Viéndose bien este rato, empieza sola; de frente se juntan estos cuadros antes de girar.
    static let firme = 0.6, cuadrosFrente = 6
    static let topeAbrir = 12.0, topeEncuadre = 60.0, topeFrente = 20.0, topeGiro = 60.0
    /// Pasado este rato con más de la mitad del anillo, se puede terminar con lo que hay: lo que falte lo suma otra toma.
    static let topeSinSalida = 14.0
    static func puedeTerminar(llenos: Int, pasaron: Double) -> Bool { llenos >= CaraAnillo.tramos / 2 && pasaron >= topeSinSalida }
    static let noTeVi = "No logré ver bien tu cara. Busca más luz y prueba otra vez."
    static let seInterrumpio = "Se interrumpió la toma. Prueba otra vez."
    static let sinCamara = "No se pudo abrir la cámara de enfrente. Prueba otra vez."
    static let sinArmar = "No alcanzó para armar tu cara. Prueba otra vez, más despacio."

    // MARK: La compuerta

    /// Lo que se mide de una toma ya armada.
    struct Medida: Equatable {
        /// Ancho, alto y fondo, en metros; qué parte de los triángulos estaba suelta; cuánto se vio de cada zona (0 a 1).
        var ancho = 0.0, alto = 0.0, fondo = 0.0, suelto = 0.0, zonas: [CaraZona: Double] = [:]
        /// Si acomodada sobre el molde es una cara (CaraSuma.revisa).
        var esCara = false
    }
    enum Compuerta: Equatable {
        case pasa
        /// Es una cara, pero a esa zona le faltó: se puede repetir solo ese tramo, o seguir así.
        case falta(CaraZona)
        /// No sirve: no se ofrece usarla. Con la zona, si se sabe cuál.
        case no(CaraFuera, CaraZona?)
    }
    static let sueltoMaximo = 0.15
    static func compuerta(_ m: Medida) -> Compuerta {
        let floja = CaraSuma.falta(m.zonas)
        guard [m.ancho, m.alto, m.fondo, m.suelto].allSatisfy({ $0.isFinite }) else { return .no(.rota, nil) }
        guard m.suelto <= sueltoMaximo else { return .no(.rota, floja) }
        // Una cara de adulto, de la barbilla al pelo y con las orejas o sin ellas.
        guard m.ancho > 0.10, m.ancho < 0.25, m.alto > 0.13, m.alto < 0.31, m.fondo > 0.05, m.fondo < 0.24, m.esCara else { return .no(.noEsCara, floja) }
        if (m.zonas[.centro] ?? 0) < CaraSuma.zonaBien { return .no(.rota, .centro) }
        return floja.map { .falta($0) } ?? .pasa
    }
    static func texto(_ c: Compuerta) -> String {
        switch c {
        case .pasa: return ""
        case .falta(let z): return "A " + z.nombre + " le faltó un poco."
        case .no(_, let z?): return "No se vio bien " + z.nombre + "."
        case .no(let f, nil): return f.texto
        }
    }
    /// Desde dónde tiene que mirar la cámara para ver esa zona (en los ejes de la cara).
    static func haciaZona(_ z: CaraZona) -> SIMD3<Float> {
        switch z {
        case .centro: return SIMD3<Float>(0, 0, 1)
        case .frente: return SIMD3<Float>(0, 1, 0)
        case .mandibula: return SIMD3<Float>(0, -1, 0)
        case .izquierda: return SIMD3<Float>(1, 0, 0)
        case .derecha: return SIMD3<Float>(-1, 0, 0)
        }
    }
    /// Qué tramos repetir para completar esa zona. `desde[t]`: de dónde miró la cámara (en los ejes de la cara) cuando ese tramo
    /// se llenó; así no hay que suponer si la pantalla va en espejo. Sin saberlo, o para el centro, se repite todo.
    static func repite(_ z: CaraZona?, desde: [SIMD3<Float>?]) -> [Int] {
        let todos = Array(0..<CaraAnillo.tramos)
        guard let z, z != .centro else { return todos }
        let a = haciaZona(z)
        var sabe: [(t: Int, v: Float)] = []
        for (t, d) in desde.enumerated() {
            guard let d else { continue }
            let v: Float = CaraCuenta.punto(CaraCuenta.unidad(d), a)
            if v > 0.1 { sabe.append((t: t, v: v)) }
        }
        sabe.sort { $0.v > $1.v }
        return sabe.isEmpty ? todos : sabe.prefix(3).map(\.t).sorted()
    }

    // MARK: De la toma al resultado

    /// Con qué se compara y a qué se suma: los moldes que se pueden usar (uno, si ya se eligió) y las tomas de antes.
    struct Base { var moldes: [CaraMolde], tomas: [CaraToma] }
    /// La cara ya con la toma nueva sumada, todavía sin aceptar.
    struct Hecha { let toma: CaraToma, molde: Int, malla: CaraMalla, falta: CaraZona? }

    /// Revisa la toma, la suma y dice si alcanza. Si no pasa, no hay nada que enseñar y lo de antes sigue igual.
    static func arma(_ t: CaraToma, suelto: Double, base b: Base) -> (compuerta: Compuerta, hecha: Hecha?) {
        guard t.sana else { return (compuerta: .no(.rota, nil), hecha: nil) }
        // Sin avatar elegido se usa el molde que mejor le queda; no se supone nada de la persona.
        var mejor: (i: Int, separa: Float)?, porque = CaraFuera.noEsCara
        for (i, m) in b.moldes.enumerated() {
            switch CaraSuma.revisa(t, molde: m, base: nil) {
            case .success(let a): if a.separa < mejor?.separa ?? .infinity { mejor = (i: i, separa: a.separa) }
            case .failure(let e): porque = e
            }
        }
        guard let g = mejor else { return (compuerta: .no(porque, nil), hecha: nil) }
        let m = b.moldes[g.i], antes = CaraSuma.junta(b.tomas, molde: m)
        if antes != nil, case .failure(let e) = CaraSuma.revisa(t, molde: m, base: antes) { return (compuerta: .no(e, nil), hecha: nil) }
        guard let sola = CaraSuma.junta([t], molde: m), let total = antes == nil ? sola : CaraSuma.junta(b.tomas + [t], molde: m) else { return (compuerta: .no(.rota, nil), hecha: nil) }
        let p = t.forma.puntos, x = p.map(\.x), y = p.map(\.y), z = p.map(\.z)
        func largo(_ v: [Float]) -> Double {
            let a: Float = v.min() ?? 0, b: Float = v.max() ?? 0
            return Double(b - a)
        }
        // El centro lo tiene que haber visto esta toma; los lados valen si alguna los vio.
        var zonas = CaraSuma.zonas(total, molde: m)
        zonas[.centro] = CaraSuma.zonas(sola, molde: m)[.centro]
        let c = compuerta(Medida(ancho: largo(x), alto: largo(y), fondo: largo(z), suelto: suelto, zonas: zonas, esCara: true))
        if case .no = c { return (compuerta: c, hecha: nil) }
        return (compuerta: c, hecha: Hecha(toma: t, molde: g.i, malla: CaraSuma.viste(total, molde: m), falta: CaraSuma.falta(zonas)))
    }

    /// Lo que se anota junto a la cara guardada: sobre qué molde se arma (siempre el mismo) y qué zona falta. Nada de medidas.
    struct Resumen: Equatable {
        var molde: String, falta: CaraZona?
        static let archivo = "resumen"
        var guardado: Data { Data((molde + "\n" + (falta.map { String($0.rawValue) } ?? "")).utf8) }
        static func lee(_ d: Data?) -> Resumen? {
            guard let d, d.count < 200, let t = String(data: d, encoding: .utf8) else { return nil }
            let l = t.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard let m = l.first, !m.isEmpty else { return nil }
            return Resumen(molde: m, falta: l.count > 1 ? Int(l[1]).flatMap { CaraZona(rawValue: $0) } : nil)
        }
    }

    // MARK: Lo que se le dice al sumar

    static func tomas(_ n: Int) -> String { n == 1 ? "1 toma" : "\(n) tomas" }
    /// La revisión, antes de aceptar.
    static func seSuma(tomas n: Int, falta z: CaraZona?) -> String {
        (n <= 1 ? "Es la primera toma de tu cara." : "Se suma a tu 3D: ya van \(tomas(n)).") + (z.map { " Para mejorar más, haz otra toma y muestra bien " + $0.nombre + "." } ?? " Cada toma lo afina más.")
    }
    /// Lo guardado, al abrirlo.
    static func van(tomas n: Int, falta z: CaraZona?) -> String { "Tu 3D lleva \(tomas(n))." + (z.map { " Falta mejorar " + $0.nombre + "." } ?? " Se ve bien por todos lados.") }
}
