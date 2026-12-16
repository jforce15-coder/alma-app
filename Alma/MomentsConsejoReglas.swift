import Foundation

/// Moments v3, T6: **Moments te dice qué grabar**, como el Modo creador (Juan, 16-dic-2026: «qué deberíamos ir a grabar…
/// Alma se va a la Island bar y desde ahí da sus recomendaciones»). Con la Cámara en Moments y sin grabar, Alma vive en la
/// isla (forma acompaña: la roca chiquita y una línea) y cada pocos segundos dice, en una línea corta, qué grabar según lo que
/// ve la cámara. Lógica pura, sin iOS: se prueba sola en Pruebas/MomentsConsejo (testflight.yml, «Probar Moments te dice qué
/// grabar»). La usan MomentsConsejo.swift (Vision en el teléfono y la isla) y CamaraEnVivo.swift (la salida de cuadros).
///   · Todo en el teléfono: Alma mira `porSegundo` cuadros por segundo. De cada uno quedan solo números en memoria (una
///     rejilla de luz de `columnas` × `filas`, las etiquetas de Vision y cuántas personas hay); el cuadro se suelta.
///   · Las frases son una lista fija (`frases`), cortas: caben en la línea de la isla del iPhone (`maxLetras`; la prueba mide
///     su ancho de verdad en la Mac). De lo visto salen los temas en orden (`temas`) y de ellos las candidatas.
///   · El ritmo: el primer consejo tras `primero` segundos de mirar y después uno cada `cada` segundos o más. Nunca el mismo
///     seguido (ni uno de los últimos `memoria`). Mientras se graba, Alma calla (`callar`) y no mira (`tocaMirar`).
enum MomentsConsejoReglas {

    // MARK: - El ritmo

    /// Cuántos cuadros por segundo mira Alma (los demás se sueltan sin tocarlos).
    static let porSegundo = 2.0
    /// Lo menos que pasa entre un consejo y el siguiente (s).
    static let cada = 6.0
    /// Lo que Alma mira antes de su primer consejo (al abrir la Cámara y al volver de grabar) (s).
    static let primero = 2.0
    /// Cuántas de las últimas frases no se repiten.
    static let memoria = 3
    /// El tope de letras de una frase: lo que cabe en la línea de la isla del iPhone (unos 92 pt a 11 pt seminegrita).
    static let maxLetras = 15

    /// ¿Toca mirar este cuadro? Solo con Alma en la isla a la vista (`activo`), nunca mientras se graba, y a lo más
    /// `porSegundo` por segundo. `ultimo`: cuándo se miró el anterior.
    static func tocaMirar(ahora: Double, ultimo: Double?, activo: Bool, grabando: Bool) -> Bool {
        guard activo, !grabando else { return false }
        guard let u = ultimo, ahora >= u else { return true }
        return ahora - u >= 1 / porSegundo
    }

    // MARK: - Lo que Alma ve

    /// Lo que queda de un cuadro: solo números.
    struct Visto: Equatable {
        /// Las etiquetas de Vision (VNClassifyImageRequest) con su confianza de 0 a 1.
        var etiquetas: [String: Double] = [:]
        /// Cuántas personas encontró Vision (VNDetectHumanRectanglesRequest).
        var personas = 0
        /// La luz media, de 0 (negro) a 1.
        var luz = 0.5
        /// Hacia dónde hay más luz en la pantalla: de -1 (izquierda) a 1 (derecha); 0 = pareja.
        var luzLado = 0.0
        /// La parte de la imagen que cambió desde el cuadro anterior, de 0 a 1.
        var movimiento = 0.0
        /// Dónde está ese movimiento en la pantalla: de -1 (izquierda) a 1 (derecha).
        var movLado = 0.0
        /// Cambió casi toda la imagen: se mueve la cámara, no la escena.
        var camaraSeMueve = false
    }

    /// Los temas de un consejo, en el orden en que mandan.
    enum Tema: CaseIterable {
        case llama, firme, izquierda, derecha, personaSeMueve, persona, animal, agua, comida, planta, cielo, movimiento
        case pocaLuz, luzDeLado, luzPlana, nada
    }

    /// La lista fija de consejos: dos por tema, cortos (caben en la línea de la isla), sin punto final.
    static func frases(_ t: Tema) -> [String] {
        switch t {
        case .llama: return ["Ve a la llama", "Acércate más"]
        case .firme: return ["Sostén firme", "Quieto, respira"]
        case .izquierda: return ["A tu izquierda", "Mira: izquierda"]
        case .derecha: return ["A tu derecha", "Mira: derecha"]
        case .personaSeMueve: return ["Graba ya", "Ahora, grábalo"]
        case .persona: return ["Espera el salto", "Pídele un giro"]
        case .animal: return ["Espera su salto", "Baja a su nivel"]
        case .agua: return ["Espera la gota", "Mira el reflejo"]
        case .comida: return ["Capta el vapor", "Sirve y graba"]
        case .planta: return ["Espera la brisa", "Mira de cerca"]
        case .cielo: return ["Busca siluetas", "Espera un ave"]
        case .movimiento: return ["Algo se mueve", "Síguelo"]
        case .pocaLuz: return ["Busca más luz", "Ve a la luz"]
        case .luzDeLado: return ["Linda luz", "Usa esa luz"]
        case .luzPlana: return ["Luz de lado", "Busca la luz"]
        case .nada: return ["Busca un gesto", "Busca un color"]
        }
    }

    /// Las etiquetas de Vision que cuentan para cada tema (las demás no dicen nada).
    static let etiquetasDe: [Tema: Set<String>] = [
        .llama: ["candle", "candlestick", "fire", "flame", "campfire", "bonfire", "fireplace", "fireworks", "sparkler", "torch",
                 "lantern", "birthday_cake"],
        .persona: ["people", "person", "adult", "child", "baby", "teen", "crowd", "dancing", "dance", "portrait", "selfie"],
        .animal: ["animal", "dog", "cat", "bird", "pet", "horse", "mammal", "canine", "feline", "fish", "butterfly", "insect"],
        .agua: ["water", "waterfall", "fountain", "ocean", "sea", "wave", "river", "lake", "pool", "swimming_pool", "rain",
                "liquid", "shore", "beach", "water_body"],
        .comida: ["food", "drink", "beverage", "coffee", "tea", "wine", "cocktail", "beer", "meal", "dessert", "cake", "fruit",
                  "cup", "juice", "soup"],
        .planta: ["plant", "flower", "tree", "grass", "leaf", "foliage", "garden", "bouquet", "blossom", "shrub", "houseplant",
                  "palm_tree"],
        .cielo: ["sky", "sunset_sunrise", "sunset", "sunrise", "cloudy", "cloud", "blue_sky", "night_sky", "moon", "star",
                 "rainbow"],
    ]

    /// La confianza mínima de una etiqueta de Vision para contar.
    static let confianza = 0.3
    /// Por debajo de esta luz media hay poca luz.
    static let oscuro = 0.14
    /// Desde esta diferencia entre los dos lados, la luz viene de lado.
    static let luzDeLadoMin = 0.18
    /// Desde esta parte de la imagen cambiando, algo se mueve.
    static let movMin = 0.04
    /// Desde aquí el movimiento está a un lado (y no al centro).
    static let movLadoMin = 0.3
    /// Desde esta parte de la imagen cambiando, lo que se mueve es la cámara.
    static let camaraMin = 0.5

    /// ¿Vision ve algo de este tema?
    static func ve(_ t: Tema, _ v: Visto) -> Bool {
        guard let nombres = etiquetasDe[t] else { return false }
        return v.etiquetas.contains { $0.value >= confianza && nombres.contains($0.key) }
    }

    /// De lo visto a los temas, en orden: la llama, la cámara que se mueve, el movimiento a un lado, la persona (quieta o
    /// moviéndose), lo demás que Vision reconoce, algo que se mueve al centro, la luz y, siempre al final, lo general.
    static func temas(_ v: Visto) -> [Tema] {
        var t: [Tema] = []
        let llama = ve(.llama, v)
        let seMueve = !v.camaraSeMueve && v.movimiento >= movMin
        let persona = v.personas > 0 || ve(.persona, v)
        let deLado = seMueve && abs(v.movLado) >= movLadoMin
        if llama { t.append(.llama) }
        if v.camaraSeMueve { t.append(.firme) }
        if deLado { t.append(v.movLado < 0 ? .izquierda : .derecha) }
        if persona { t.append(seMueve ? .personaSeMueve : .persona) }
        for x in [Tema.animal, .agua, .comida, .planta, .cielo] where ve(x, v) { t.append(x) }
        if seMueve && !persona && !deLado { t.append(.movimiento) }
        if v.luz < oscuro {
            if !llama { t.append(.pocaLuz) }
        } else {
            t.append(abs(v.luzLado) >= luzDeLadoMin ? .luzDeLado : .luzPlana)
        }
        t.append(.nada)
        return t
    }

    /// Las frases que caben para lo visto, en orden y sin repetir.
    static func candidatas(_ v: Visto) -> [String] {
        var c: [String] = []
        for t in temas(v) {
            for f in frases(t) where !c.contains(f) { c.append(f) }
        }
        return c
    }

    /// La primera candidata que no se dijo hace poco; si todas se dijeron, la primera que no sea la última. Nunca la misma seguida.
    static func elegir(_ c: [String], dichas: [String]) -> String? {
        c.first { !dichas.contains($0) } ?? c.first { $0 != dichas.last }
    }

    // MARK: - El consejo de ahora

    struct Estado: Equatable {
        /// Desde cuándo mira sin grabar.
        var desde: Double?
        /// Cuándo dio el último consejo.
        var ultima: Double?
        /// Las últimas frases (hasta `memoria`).
        var dichas: [String] = []
        /// Lo que Alma dice ahora en la isla (nil: calla y la isla no se ve).
        var frase: String?
    }

    /// Mientras se graba (o sin la isla a la vista), Alma calla. Se acuerda de lo último que dijo para no repetirlo al volver.
    static func callar(_ e: Estado) -> Estado { Estado(dichas: e.dichas) }

    /// Un cuadro más mirado: si es el primero, desde aquí cuenta.
    static func mirar(_ e: Estado, ahora: Double) -> Estado {
        if let d = e.desde, ahora >= d { return e }
        var n = e
        n.desde = ahora
        n.ultima = nil
        return n
    }

    /// ¿Ya toca dar un consejo? (Vision corre solo entonces, no en cada cuadro.)
    static func tocaConsejo(_ e: Estado, ahora: Double) -> Bool {
        guard let d = e.desde else { return false }
        if let u = e.ultima { return ahora - u >= cada }
        return ahora - d >= primero
    }

    /// El consejo nuevo para lo visto.
    static func aconsejar(_ e: Estado, visto: Visto, ahora: Double) -> Estado {
        guard let f = elegir(candidatas(visto), dichas: e.dichas) else { return e }
        var n = e
        n.frase = f
        n.ultima = ahora
        n.dichas = Array((e.dichas + [f]).suffix(memoria))
        return n
    }

    /// Todo junto, cuadro a cuadro: grabando calla; si no, mira y, cuando toca, aconseja.
    static func paso(_ e: Estado, visto: Visto, ahora: Double, grabando: Bool) -> Estado {
        if grabando { return callar(e) }
        let n = mirar(e, ahora: ahora)
        return tocaConsejo(n, ahora: ahora) ? aconsejar(n, visto: visto, ahora: ahora) : n
    }

    /// Para VoiceOver: lo que Alma aconseja.
    static func etiqueta(_ frase: String) -> String { "Alma te aconseja: " + frase }

    // MARK: - La luz y el movimiento (de la rejilla del cuadro)

    /// La rejilla de luz de un cuadro: `columnas` × `filas` celdas (como llega de la cámara, acostado) y `muestras` × `muestras`
    /// puntos por celda.
    static let columnas = 16
    static let filas = 12
    static let muestras = 8
    /// Lo que tiene que cambiar la luz de una celda (de 0 a 1) para contar como movimiento.
    static let celdaSeMueve = 0.05

    struct Medida: Equatable {
        var luz = 0.5
        var luzLado = 0.0
        var movimiento = 0.0
        var movLado = 0.0
        var camaraSeMueve = false
    }

    /// El giro de la vista en cuartos de vuelta a favor del reloj (0, 1, 2 o 3). El teléfono de pie con la cámara de atrás: 1.
    static func cuarto(_ angulo: Double) -> Int {
        guard angulo.isFinite else { return 1 }
        let q = Int((angulo.truncatingRemainder(dividingBy: 360) / 90).rounded()) % 4
        return q < 0 ? q + 4 : q
    }

    /// Dónde cae en la pantalla (0 = izquierda, 1 = derecha) un punto del cuadro como llega de la cámara (x, y de 0 a 1, con
    /// y hacia abajo), según el giro de la vista.
    static func xEnPantalla(x: Double, y: Double, angulo: Double) -> Double {
        switch cuarto(angulo) {
        case 1: return 1 - y
        case 2: return 1 - x
        case 3: return y
        default: return x
        }
    }

    /// La orientación del cuadro para Vision (el número de CGImagePropertyOrientation): 0° arriba (1), 90° derecha (6),
    /// 180° abajo (3), 270° izquierda (8).
    static func orientacion(_ angulo: Double) -> UInt32 { [1, 6, 3, 8][cuarto(angulo)] }

    /// De la rejilla de luz de este cuadro (y la del anterior) a la luz, su lado, el movimiento y su lado en la pantalla.
    /// Un cambio parejo de luz (la exposición que se acomoda) no es movimiento.
    static func medir(_ r: [Double], anterior: [Double]?, columnas c: Int, angulo: Double) -> Medida {
        var m = Medida()
        guard c > 0, !r.isEmpty, r.count % c == 0 else { return m }
        let f = r.count / c
        var xs = [Double](repeating: 0, count: r.count)
        var suma = 0.0, izq = 0.0, der = 0.0
        var nIzq = 0, nDer = 0
        for k in 0 ..< r.count {
            let x = xEnPantalla(x: (Double(k % c) + 0.5) / Double(c), y: (Double(k / c) + 0.5) / Double(f), angulo: angulo)
            xs[k] = x
            suma += r[k]
            if x < 0.5 { izq += r[k]; nIzq += 1 } else { der += r[k]; nDer += 1 }
        }
        m.luz = suma / Double(r.count)
        if nIzq > 0 && nDer > 0 {
            m.luzLado = max(-1, min(1, (der / Double(nDer) - izq / Double(nIzq)) / max(0.05, m.luz)))
        }
        guard let a = anterior, a.count == r.count else { return m }
        let cambio = m.luz - a.reduce(0, +) / Double(a.count)
        var movidas = 0
        var peso = 0.0, lado = 0.0
        for k in 0 ..< r.count {
            let d = abs(r[k] - a[k] - cambio)
            if d > celdaSeMueve {
                movidas += 1
                peso += d
                lado += d * (2 * xs[k] - 1)
            }
        }
        m.movimiento = Double(movidas) / Double(r.count)
        m.movLado = peso > 0 ? lado / peso : 0
        m.camaraSeMueve = m.movimiento >= camaraMin
        return m
    }
}
