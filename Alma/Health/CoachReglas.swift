import Foundation

/// El coach de Alma, primera parte: «Flexibilidad guiada» (Juan, 29-dic-2026: «primero te sale un video del coach diciéndote
/// qué es lo que tienes que hacer. Luego tú lo haces… viéndote», «poner los palitos y los puntitos en las articulaciones e ir
/// guiando a la persona», «si se está desviando mucho hacia la derecha tenemos que corregirlo»). Aquí va lo que se decide, sin
/// pantalla ni cámara: los ángulos, qué corregir, cuándo decirlo, la mejor marca y los niveles. Se prueba con poses inventadas
/// en Pruebas/Coach (testflight.yml, «Probar el coach»).
///
/// Izquierda y derecha son SIEMPRE las del cuerpo de la persona. Los puntos van de 0 a 1, con el origen arriba a la izquierda,
/// y SIN espejo (como ve la cámara): el espejo se pone solo al dibujar (`aPantalla`). Los ángulos salen de la imagen plana (2D):
/// son una guía para moverse mejor, no una medida médica.

/// Las 19 uniones que ve Vision en un cuerpo.
enum CoachUnion: String, CaseIterable, Codable {
    case nariz, ojoIzquierdo, ojoDerecho, orejaIzquierda, orejaDerecha, cuello
    case hombroIzquierdo, hombroDerecho, codoIzquierdo, codoDerecho, munecaIzquierda, munecaDerecha
    case raiz, caderaIzquierda, caderaDerecha, rodillaIzquierda, rodillaDerecha, tobilloIzquierdo, tobilloDerecho

    /// Los palitos: qué unión va con cuál.
    static let palitos: [(CoachUnion, CoachUnion)] = [
        (.nariz, .cuello), (.cuello, .hombroDerecho), (.cuello, .hombroIzquierdo), (.hombroDerecho, .codoDerecho), (.codoDerecho, .munecaDerecha),
        (.hombroIzquierdo, .codoIzquierdo), (.codoIzquierdo, .munecaIzquierda), (.cuello, .raiz), (.raiz, .caderaDerecha), (.raiz, .caderaIzquierda),
        (.caderaDerecha, .rodillaDerecha), (.rodillaDerecha, .tobilloDerecho), (.caderaIzquierda, .rodillaIzquierda), (.rodillaIzquierda, .tobilloIzquierdo)]
    /// Los puntos de la cara se dibujan más chicos: solo dicen hacia dónde va la cabeza.
    var deLaCara: Bool { [.nariz, .ojoIzquierdo, .ojoDerecho, .orejaIzquierda, .orejaDerecha].contains(self) }
}

struct CoachPunto: Equatable {
    var x: Double, y: Double, confianza: Double
    init(_ x: Double, _ y: Double, _ confianza: Double = 1) { self.x = x; self.y = y; self.confianza = confianza }
}

/// Un punto ya sin deformar: x e y en la misma medida (el alto de la imagen = 1).
struct CoachVector: Equatable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static func + (a: CoachVector, b: CoachVector) -> CoachVector { .init(a.x + b.x, a.y + b.y) }
    static func - (a: CoachVector, b: CoachVector) -> CoachVector { .init(a.x - b.x, a.y - b.y) }
    static func * (a: CoachVector, k: Double) -> CoachVector { .init(a.x * k, a.y * k) }
    var largo: Double { (x * x + y * y).squareRoot() }
}

/// Un cuerpo en un cuadro de la cámara. `proporcion`: ancho entre alto de la imagen derecha.
struct CoachPose: Equatable {
    var puntos: [CoachUnion: CoachPunto]
    var proporcion: Double

    /// La unión, si se ve con confianza suficiente. Con menos ni se dibuja ni se juzga.
    subscript(_ u: CoachUnion) -> CoachVector? {
        guard let p = puntos[u], p.confianza >= CoachUmbral.confianza, p.x.isFinite, p.y.isFinite else { return nil }
        return CoachVector(p.x * proporcion, p.y)
    }
    /// El punto medio de dos uniones; con una sola a la vista, esa.
    func medio(_ a: CoachUnion, _ b: CoachUnion) -> CoachVector? {
        switch (self[a], self[b]) {
        case let (p?, q?): return (p + q) * 0.5
        case let (p?, nil): return p
        case let (nil, q?): return q
        default: return nil
        }
    }
    var cuello: CoachVector? { self[.cuello] ?? medio(.hombroIzquierdo, .hombroDerecho) }
    var cadera: CoachVector? { self[.raiz] ?? medio(.caderaIzquierda, .caderaDerecha) }
    var tobillos: CoachVector? { medio(.tobilloIzquierdo, .tobilloDerecho) }
    /// El recuadro de lo que se ve bien (sin deformar), o nil con menos de cuatro uniones.
    var caja: (centro: CoachVector, alto: Double)? {
        let v = CoachUnion.allCases.compactMap { self[$0] }
        guard v.count >= 4, let x0 = v.map(\.x).min(), let x1 = v.map(\.x).max(), let y0 = v.map(\.y).min(), let y1 = v.map(\.y).max() else { return nil }
        return (CoachVector((x0 + x1) / 2, (y0 + y1) / 2), max(y1 - y0, x1 - x0))
    }
}

enum CoachLado: String, Codable, CaseIterable {
    case derecha, izquierda
    var otro: CoachLado { self == .derecha ? .izquierda : .derecha }
}

enum CoachEjercicio: String, Codable, CaseIterable {
    /// El paso atrás: que la cámara te vea completo. No se mide.
    case encuadre
    case sentadilla, lateral, piernas

    var nombre: String {
        switch self {
        case .encuadre: return "Tu lugar"
        case .sentadilla: return "Sentadilla"
        case .lateral: return "De lado a lado"
        case .piernas: return "Piernas por detrás"
        }
    }
    /// El video del coach, si está en la app (Alma/Recursos/Coach/coach-<ejercicio>.mp4). Sin él, la demostración animada.
    var video: String { "coach-" + rawValue }
    /// Lo que dice Alma mientras lo muestra.
    var explica: String {
        switch self {
        case .encuadre: return "Apoya el teléfono derecho y da dos pasos atrás, hasta verte de cabeza a pies."
        case .sentadilla: return "Mira. Sube los brazos y baja despacio, como si te sentaras. Las rodillas van hacia afuera."
        case .lateral: return "Mira. Sube un brazo e inclínate despacio hacia el otro lado. La cadera se queda quieta."
        case .piernas: return "Mira. Ponte de lado a la cámara y baja las manos hacia tus pies, con las rodillas estiradas."
        }
    }
    /// En qué se mide. La sentadilla de frente no deja ver el ángulo de la rodilla: se mide cuánto baja la cadera.
    var unidad: String { self == .sentadilla ? "%" : "°" }
    var mide: String {
        switch self {
        case .encuadre: return ""
        case .sentadilla: return "cuánto bajó tu cadera"
        case .lateral: return "cuánto se inclinó tu tronco"
        case .piernas: return "cuánto se dobló tu cadera"
        }
    }
}

/// Una vuelta: el ejercicio y, si toca, hacia qué lado.
struct CoachTanda: Equatable, Hashable {
    let ejercicio: CoachEjercicio
    let lado: CoachLado?

    static let todas: [CoachTanda] = [.init(ejercicio: .sentadilla, lado: nil), .init(ejercicio: .lateral, lado: .derecha),
                                      .init(ejercicio: .lateral, lado: .izquierda), .init(ejercicio: .piernas, lado: nil)]
    var nombre: String { lado.map { ejercicio.nombre + " · " + $0.rawValue } ?? ejercicio.nombre }
    /// Lo que se dice al empezar, corto: se oye a tres metros.
    var empieza: String {
        switch ejercicio {
        case .encuadre: return ejercicio.explica
        case .sentadilla: return "Brazos arriba y baja despacio."
        case .lateral: return lado == .izquierda ? "Sube el brazo derecho e inclínate a tu izquierda." : "Sube el brazo izquierdo e inclínate a tu derecha."
        case .piernas: return "Baja las manos hacia tus pies."
        }
    }
    /// Cómo colocarse antes de empezar.
    var colocate: String { ejercicio == .piernas ? CoachFalla.dePerfil.frase : CoachFalla.deFrente.frase }
}

/// Todos los números que deciden algo, en un solo lugar. Son PROPIOS y ORIENTATIVOS: salen de probar la geometría con poses
/// inventadas y se ajustan con pruebas de verdad. No son una norma médica ni de ningún aparato, y no diagnostican nada.
enum CoachUmbral {
    /// Desde aquí una unión cuenta (0 a 1, lo que dice Vision). Para entrar pide un poco más: así no parpadea.
    static let confianza = 0.3, confianzaEntra = 0.4

    /// Desde cuánto es Normal y desde cuánto es Excelente (menos de Normal es Bajo).
    static func nivel(_ e: CoachEjercicio) -> (normal: Double, excelente: Double, tope: Double) {
        switch e {
        case .encuadre: return (1, 1, 1)
        case .sentadilla: return (25, 42, 60)   // % de la pierna que baja la cadera (a 50 %, el muslo queda casi horizontal)
        case .lateral: return (15, 27, 45)      // grados del tronco hacia ese lado
        case .piernas: return (60, 95, 130)     // grados entre el tronco y las piernas, desde estar de pie
        }
    }

    // Cuándo algo va mal (se corrige) — grados, o partes de la pierna.
    static let troncoTorcido = 9.0            // en la sentadilla, el tronco se va hacia un lado
    static let ladoContrario = 8.0            // se inclinó hacia el otro lado
    static let rodillasJuntas = 0.8           // separación de rodillas entre la de tobillos: menos es «hacia adentro»
    static let rodillaDoblada = 25.0          // lo que le falta a la pierna para estar recta
    static let caderaCorrida = (sentadilla: 0.10, lateral: 0.16)
    static let brazoBajo = (sentadilla: 40.0, lateral: 60.0)   // lo que le falta al brazo para ir arriba
    static let perfil = 0.45, frente = 0.40   // hombros entre tronco: chico es de perfil, grande es de frente
    /// Una corrección entra al llegar a 1 (el umbral) y sale al bajar de esto: en medio se queda como estaba.
    static let sale = 0.7

    // Tiempos (s)
    static let entraTras = 0.6, saleTras = 0.4, minimoEnPantalla = 2.0
    static let entreFrases = 3.5, repetirIgual = 9.0, vecesIgual = 3
    static let gracia = 3.0                   // al empezar se deja acomodar antes de corregir
    static let sostener = 2.0                 // la marca vale si se sostiene esto
    static let anima = 9.0                    // a los tantos segundos sin llegar, una frase de ánimo (una sola vez)
    static let minimo = 6.0, tope = 25.0      // lo que dura midiendo, sin contar cuando no se ve a la persona
    static let colocarse = 25.0, perdida = 20.0
    static let pideColocarse = 2.5, avisaPerdida = 1.2
}

enum CoachNivel: Int, Codable, CaseIterable, Comparable {
    case bajo, normal, excelente
    var nombre: String { ["Bajo", "Normal", "Excelente"][rawValue] }
    static func < (a: CoachNivel, b: CoachNivel) -> Bool { a.rawValue < b.rawValue }
    static func de(_ v: Double, _ e: CoachEjercicio) -> CoachNivel {
        let u = CoachUmbral.nivel(e)
        return v >= u.excelente ? .excelente : v >= u.normal ? .normal : .bajo
    }
}

/// Lo que se corrige, de lo más importante a lo menos: se dice una cosa a la vez.
enum CoachFalla: String, CaseIterable {
    case dePerfil, deFrente, otroLado, troncoDerecha, troncoIzquierda, rodillasAdentro, rodillasDobladas
    case caderaCorrida, peso, brazosAbajo, brazoDerechoAbajo, brazoIzquierdoAbajo, pocoRecorrido

    var orden: Int { CoachFalla.allCases.firstIndex(of: self) ?? 0 }
    var frase: String {
        switch self {
        case .dePerfil: return "Ponte de lado a la cámara."
        case .deFrente: return "Ponte de frente a la cámara."
        case .otroLado: return "Es hacia el otro lado."
        case .troncoDerecha: return "Te vas a tu derecha. Vuelve al centro."
        case .troncoIzquierda: return "Te vas a tu izquierda. Vuelve al centro."
        case .rodillasAdentro: return "Abre las rodillas."
        case .rodillasDobladas: return "Estira un poco las rodillas."
        case .caderaCorrida: return "Deja la cadera quieta."
        case .peso: return "Reparte el peso en los dos pies."
        case .brazosAbajo: return "Sube más los brazos."
        case .brazoDerechoAbajo: return "Sube más el brazo derecho."
        case .brazoIzquierdoAbajo: return "Sube más el brazo izquierdo."
        case .pocoRecorrido: return "Un poco más, solo si no te duele."
        }
    }
    /// Mientras esté así, la marca no cuenta: se llega más lejos haciendo trampa sin querer.
    var anula: Bool { ![.brazosAbajo, .brazoDerechoAbajo, .brazoIzquierdoAbajo, .pocoRecorrido, .peso].contains(self) }
    /// Es una frase de ánimo, no un error: no pone nada en rojo.
    var soloAnima: Bool { self == .pocoRecorrido }
}

/// Una articulación en rojo con su flecha: hacia dónde moverla, en la imagen sin espejo (largo 1). Sin flecha, (0, 0).
struct CoachMarca: Equatable {
    let union: CoachUnion
    let hacia: CoachVector
}

/// El cuerpo de pie, medido al colocarse: con qué se compara lo demás.
struct CoachBase: Equatable {
    /// De la cadera a los tobillos, de pie (en altos de imagen).
    var pierna: Double

    init?(_ p: CoachPose) {
        guard let c = p.cadera, let t = p.tobillos, t.y - c.y > 0.08 else { return nil }
        pierna = t.y - c.y
    }
}

enum CoachReglas {
    // MARK: Ángulos

    /// El ángulo en `v`, en grados (0 a 180). nil si dos puntos caen juntos.
    static func angulo(_ a: CoachVector, _ v: CoachVector, _ b: CoachVector) -> Double? {
        let p = a - v, q = b - v, l = p.largo * q.largo
        guard l > 1e-9 else { return nil }
        return acos(min(1, max(-1, (p.x * q.x + p.y * q.y) / l))) * 180 / .pi
    }

    /// Hacia dónde queda la derecha de la persona en la imagen: -1 hacia la izquierda de la imagen (de frente a la cámara), +1
    /// de espaldas. Sale de sus propios hombros y caderas, así la frase nunca se voltea.
    static func haciaSuDerecha(_ p: CoachPose) -> Double {
        var d = 0.0
        for (der, izq) in [(CoachUnion.hombroDerecho, CoachUnion.hombroIzquierdo), (.caderaDerecha, .caderaIzquierda)] {
            if let a = p[der], let b = p[izq] { d += a.x - b.x }
        }
        return d > 0 ? 1 : -1
    }

    /// Cuánto se inclina el tronco hacia un lado: 0 derecho, + hacia la derecha de la persona, - hacia su izquierda.
    static func inclinacion(_ p: CoachPose) -> Double? {
        guard let n = p.cuello, let c = p.cadera, (n - c).largo > 0.03 else { return nil }
        return atan2(n.x - c.x, c.y - n.y) * 180 / .pi * haciaSuDerecha(p)
    }

    /// Cuánto se separó el brazo del costado: 0 colgando, 180 arriba.
    static func brazo(_ p: CoachPose, _ l: CoachLado) -> Double? {
        guard let h = p[l == .derecha ? .hombroDerecho : .hombroIzquierdo], let c = p[l == .derecha ? .codoDerecho : .codoIzquierdo],
              let n = p.cuello, let k = p.cadera else { return nil }
        // Contra la línea del tronco (no contra la vertical): inclinado también vale.
        return angulo(c, h, h + (k - n))
    }

    static func codo(_ p: CoachPose, _ l: CoachLado) -> Double? {
        guard let h = p[l == .derecha ? .hombroDerecho : .hombroIzquierdo], let c = p[l == .derecha ? .codoDerecho : .codoIzquierdo],
              let m = p[l == .derecha ? .munecaDerecha : .munecaIzquierda] else { return nil }
        return angulo(h, c, m)
    }

    /// La rodilla: 180 es la pierna recta.
    static func rodilla(_ p: CoachPose, _ l: CoachLado) -> Double? {
        guard let c = p[l == .derecha ? .caderaDerecha : .caderaIzquierda], let r = p[l == .derecha ? .rodillaDerecha : .rodillaIzquierda],
              let t = p[l == .derecha ? .tobilloDerecho : .tobilloIzquierdo] else { return nil }
        return angulo(c, r, t)
    }

    /// De perfil: cuánto se dobló la cadera hacia delante (0 de pie).
    static func flexion(_ p: CoachPose) -> Double? {
        guard let n = p.cuello, let c = p.cadera, let r = p.medio(.rodillaIzquierda, .rodillaDerecha), let a = angulo(n, c, r) else { return nil }
        return 180 - a
    }

    /// Cuánto bajó la cadera, en % de la pierna de pie.
    static func bajada(_ p: CoachPose, _ b: CoachBase) -> Double? {
        guard let c = p.cadera, let t = p.tobillos, b.pierna > 0 else { return nil }
        return min(100, max(0, (1 - (t.y - c.y) / b.pierna) * 100))
    }

    /// Ancho de hombros entre largo del tronco: cerca de 0,7 de frente y casi 0 de perfil. De perfil un hombro tapa al otro: con
    /// uno solo a la vista cuenta como perfil.
    static func frontal(_ p: CoachPose) -> Double? {
        guard let n = p.cuello, let c = p.cadera, (n - c).largo > 0.03 else { return nil }
        guard let d = p[.hombroDerecho], let i = p[.hombroIzquierdo] else { return p[.hombroDerecho] == nil && p[.hombroIzquierdo] == nil ? nil : 0 }
        return (d - i).largo / (n - c).largo
    }

    /// Lo que se mide en cada ejercicio (nunca menos de 0). nil: no se ve lo que hace falta.
    static func valor(_ t: CoachTanda, _ p: CoachPose, _ b: CoachBase) -> Double? {
        switch t.ejercicio {
        case .encuadre: return nil
        case .sentadilla: return bajada(p, b)
        case .lateral: return inclinacion(p).map { max(0, t.lado == .izquierda ? -$0 : $0) }
        case .piernas: return flexion(p).map { max(0, $0) }
        }
    }

    /// ¿Ya está colocado para empezar? De frente (o de perfil) y de pie.
    static func colocado(_ t: CoachTanda, _ p: CoachPose) -> Bool {
        guard let f = frontal(p), p.tobillos != nil, let n = p.cuello, let c = p.cadera, n.y < c.y else { return false }
        if t.ejercicio == .piernas { return f < CoachUmbral.perfil * CoachUmbral.sale + 0.06 }
        return f > CoachUmbral.frente / CoachUmbral.sale - 0.06 && abs(inclinacion(p) ?? 90) < 15
    }

    // MARK: Qué va mal

    /// Lo que va mal ahora, con su fuerza: 1 es el umbral. Lo que no se ve bien no aparece: ni se juzga.
    static func fallas(_ t: CoachTanda, _ p: CoachPose, _ b: CoachBase) -> [CoachFalla: Double] {
        typealias U = CoachUmbral
        var r: [CoachFalla: Double] = [:]
        let f = frontal(p)
        switch t.ejercicio {
        case .encuadre: break
        case .sentadilla:
            if let f { r[.deFrente] = min(3, U.frente / max(0.01, f)) }
            if let i = inclinacion(p) { r[i > 0 ? .troncoDerecha : .troncoIzquierda] = abs(i) / U.troncoTorcido }
            if let k = rodillasJuntas(p, b), (bajada(p, b) ?? 0) > 12 { r[.rodillasAdentro] = (1 - k) / (1 - U.rodillasJuntas) }
            if let c = caderaCorrida(p, b) { r[.peso] = abs(c) / U.caderaCorrida.sentadilla }
            let falta = [brazo(p, .derecha), brazo(p, .izquierda)].compactMap { $0 }.map { (180 - $0) / U.brazoBajo.sentadilla }
            if let peor = falta.max() { r[.brazosAbajo] = peor }
        case .lateral:
            if let f { r[.deFrente] = min(3, U.frente / max(0.01, f)) }
            if let i = inclinacion(p) { r[.otroLado] = (t.lado == .izquierda ? i : -i) / U.ladoContrario }
            if let c = caderaCorrida(p, b) { r[.caderaCorrida] = abs(c) / U.caderaCorrida.lateral }
            let sube = (t.lado ?? .derecha).otro
            if let e = brazo(p, sube) { r[sube == .derecha ? .brazoDerechoAbajo : .brazoIzquierdoAbajo] = (180 - e) / U.brazoBajo.lateral }
        case .piernas:
            if let f { r[.dePerfil] = f / U.perfil }
            // De perfil una pierna tapa a la otra: vale la que se ve más estirada.
            if let k = [rodilla(p, .derecha), rodilla(p, .izquierda)].compactMap({ $0 }).max() { r[.rodillasDobladas] = (180 - k) / U.rodillaDoblada }
        }
        return r
    }

    /// Separación de las rodillas entre la de los tobillos (menos de 1: van hacia adentro). Sin las cuatro uniones, nil.
    static func rodillasJuntas(_ p: CoachPose, _ b: CoachBase) -> Double? {
        guard let rd = p[.rodillaDerecha], let ri = p[.rodillaIzquierda], let td = p[.tobilloDerecho], let ti = p[.tobilloIzquierdo] else { return nil }
        let lado = haciaSuDerecha(p)
        return max(0, (rd.x - ri.x) * lado) / max(0.14 * b.pierna, (td.x - ti.x) * lado)
    }

    /// Cuánto se corrió la cadera del centro de los pies, en partes de la pierna (+ hacia la derecha de la persona).
    static func caderaCorrida(_ p: CoachPose, _ b: CoachBase) -> Double? {
        guard let c = p.cadera, let td = p[.tobilloDerecho], let ti = p[.tobilloIzquierdo], b.pierna > 0 else { return nil }
        return (c.x - (td.x + ti.x) / 2) / b.pierna * haciaSuDerecha(p)
    }

    /// Las articulaciones en rojo de una corrección, y hacia dónde va cada una.
    static func marcas(_ f: CoachFalla, _ p: CoachPose) -> [CoachMarca] {
        let der = haciaSuDerecha(p)
        func h(_ u: CoachUnion, _ x: Double, _ y: Double = 0) -> CoachMarca { CoachMarca(union: u, hacia: CoachVector(x, y)) }
        let centro = p.cadera.flatMap { c in p.tobillos.map { $0.x >= c.x ? 1.0 : -1.0 } } ?? 0
        switch f {
        case .troncoDerecha: return [h(.cuello, -der)]
        case .troncoIzquierda: return [h(.cuello, der)]
        case .otroLado: return [h(.cuello, p.cuello.flatMap { n in p.cadera.map { n.x >= $0.x ? -1.0 : 1.0 } } ?? 0)]
        case .rodillasAdentro: return [h(.rodillaDerecha, der), h(.rodillaIzquierda, -der)]
        case .rodillasDobladas:
            // La rodilla vuelve hacia la línea de la cadera al tobillo.
            guard let r = p.medio(.rodillaDerecha, .rodillaIzquierda), let c = p.cadera, let t = p.tobillos else { return [h(.rodillaDerecha, 0), h(.rodillaIzquierda, 0)] }
            let x = r.x >= (c.x + t.x) / 2 ? -1.0 : 1.0
            return [h(.rodillaDerecha, x), h(.rodillaIzquierda, x)]
        case .caderaCorrida, .peso: return [h(.raiz, centro), h(.caderaDerecha, 0), h(.caderaIzquierda, 0)]
        case .brazosAbajo: return [h(.codoDerecho, 0, -1), h(.codoIzquierdo, 0, -1)]
        case .brazoDerechoAbajo: return [h(.codoDerecho, 0, -1)]
        case .brazoIzquierdoAbajo: return [h(.codoIzquierdo, 0, -1)]
        case .dePerfil, .deFrente: return [h(.hombroDerecho, 0), h(.hombroIzquierdo, 0)]
        case .pocoRecorrido: return []
        }
    }

    // MARK: Izquierda contra derecha

    /// Qué tan parejos quedaron los dos lados. Hasta 5 grados es lo mismo: la cámara no da para más.
    static func simetria(derecha d: Double, izquierda i: Double) -> String {
        let n = Int(abs(d - i).rounded())
        if n <= 5 { return "Los dos lados llegan parejo." }
        return "Tu lado \(d > i ? "derecho" : "izquierdo") llega \(n)° más."
    }

    /// «31°», «44 %».
    static func texto(_ v: Double, _ e: CoachEjercicio) -> String { "\(Int(v.rounded()))" + (e.unidad == "%" ? " %" : e.unidad) }

    // MARK: De la imagen a la pantalla

    /// Un rectángulo cualquiera (en puntos de pantalla o de 0 a 1).
    struct Marco: Equatable { var x: Double, y: Double, ancho: Double, alto: Double }

    /// Dónde cae la imagen entera cuando llena una vista (centrada y recortada). La app usa el marco que da la propia vista
    /// previa; este es el mismo cálculo, para probarlo y por si la vista todavía no lo sabe.
    static func marcoLleno(proporcion p: Double, ancho: Double, alto: Double) -> Marco {
        guard p > 0, ancho > 0, alto > 0 else { return Marco(x: 0, y: 0, ancho: max(0, ancho), alto: max(0, alto)) }
        let h = max(alto, ancho / p), w = h * p
        return Marco(x: (ancho - w) / 2, y: (alto - h) / 2, ancho: w, alto: h)
    }

    /// Un punto de la imagen en la pantalla, con el mismo marco y el mismo espejo que el video: por eso el palito cae sobre el cuerpo.
    static func aPantalla(_ p: CoachPunto, _ m: Marco, espejo: Bool) -> CoachVector {
        CoachVector(m.x + (espejo ? 1 - p.x : p.x) * m.ancho, m.y + p.y * m.alto)
    }

    /// La parte de la imagen que de verdad se ve (0 a 1, sin espejo): lo recortado no cuenta como «te veo completo».
    static func visible(_ m: Marco, ancho: Double, alto: Double, espejo: Bool) -> Marco {
        guard m.ancho > 0, m.alto > 0 else { return Marco(x: 0, y: 0, ancho: 1, alto: 1) }
        let x0 = max(0, -m.x / m.ancho), x1 = min(1, (ancho - m.x) / m.ancho), y0 = max(0, -m.y / m.alto), y1 = min(1, (alto - m.y) / m.alto)
        return Marco(x: espejo ? 1 - x1 : x0, y: y0, ancho: max(0, x1 - x0), alto: max(0, y1 - y0))
    }
}

// MARK: - El encuadre

/// Lo que falta para verte completo. Uno a la vez.
enum CoachEncuadre: String, CaseIterable {
    case sinPersona, pocaLuz, atras, cerca, derecha, izquierda, bien

    var frase: String {
        switch self {
        case .sinPersona: return "Ponte frente al teléfono."
        case .pocaLuz: return "Hace falta más luz."
        case .atras: return "Da un paso atrás, hasta verte completo."
        case .cerca: return "Acércate un paso."
        case .derecha: return "Muévete un poco a tu derecha."
        case .izquierda: return "Muévete un poco a tu izquierda."
        case .bien: return "Ahí. Te veo completo."
        }
    }

    /// `visible`: la parte de la imagen que se ve en la pantalla. Arriba queda aire para los brazos.
    static func mira(_ p: CoachPose?, visible v: CoachReglas.Marco, luz: Double) -> CoachEncuadre {
        guard let p, let caja = p.caja else { return luz < 0.1 ? .pocaLuz : .sinPersona }
        let cara = [CoachUnion.nariz, .ojoDerecho, .ojoIzquierdo, .orejaDerecha, .orejaIzquierda].compactMap { p[$0]?.y }.min()
        guard let cara, let pies = [CoachUnion.tobilloDerecho, .tobilloIzquierdo].compactMap({ p[$0]?.y }).max() else { return .atras }
        // De los ojos a los tobillos es casi el 86 % de la persona: la coronilla queda un poco más arriba.
        let alto = (pies - cara) / 0.86, arriba = cara - alto * 0.07, abajo = pies + alto * 0.05
        guard alto > 0 else { return .atras }
        if arriba < v.y + 0.12 * v.alto || abajo > v.y + v.alto || alto > 0.82 * v.alto { return .atras }
        if alto < 0.38 * v.alto { return .cerca }
        let corrido = (caja.centro.x / p.proporcion - (v.x + v.ancho / 2)) / max(0.01, v.ancho)   // + hacia la derecha de la imagen
        if abs(corrido) > 0.18 { return corrido * CoachReglas.haciaSuDerecha(p) > 0 ? .izquierda : .derecha }
        return luz < 0.1 ? .pocaLuz : .bien
    }
}

// MARK: - La misma persona y puntos que no tiemblan

/// Si salen dos personas, sigue a la misma: la más cercana a donde estaba y de tamaño parecido. Si se pierde, la espera un
/// momento antes de elegir a otra (la más grande).
struct CoachSeguidor {
    static let espera = 2.0
    private var donde: CoachVector?, alto = 0.0, visto = -Double.infinity

    mutating func elige(_ todos: [CoachPose], t: Double) -> CoachPose? {
        let c = todos.compactMap { p in p.caja.map { (p, $0.centro, $0.alto) } }
        var mejor: (CoachPose, CoachVector, Double)?
        if let d = donde, t - visto < Self.espera {
            mejor = c.filter { ($0.1 - d).largo < 0.45 * max(alto, $0.2) && $0.2 > 0.4 * alto && $0.2 < 2.5 * alto }.min { ($0.1 - d).largo < ($1.1 - d).largo }
        } else {
            mejor = c.max { $0.2 < $1.2 }
        }
        guard let m = mejor else { return nil }
        donde = m.1; alto = m.2; visto = t
        return m.0
    }
}

/// Los puntos sin temblor (filtro «one euro»: quieto suaviza mucho, en movimiento casi nada para no quedarse atrás). Un salto
/// imposible de un solo cuadro no se dibuja, y una unión que falta un instante se queda donde estaba en vez de parpadear.
struct CoachSuave {
    private struct Punto { var x: Double, y: Double, vx = 0.0, vy = 0.0, confianza: Double, t: Double, saltos = 0 }
    private var puntos: [CoachUnion: Punto] = [:]
    private var visto = -Double.infinity
    static let aguanta = 0.3, corteQuieto = 1.6, corteRapido = 9.0

    mutating func olvida() { puntos = [:]; visto = -.infinity }

    mutating func pasa(_ p: CoachPose?, t: Double) -> CoachPose? {
        guard let p else { if t - visto > Self.aguanta { puntos = [:] }; return nil }
        if t - visto > Self.aguanta { puntos = [:] }   // volvió tras perderse: se empieza de cero, sin venir volando desde donde estaba
        visto = t
        for u in CoachUnion.allCases {
            let antes = puntos[u]
            guard let n = p.puntos[u], n.x.isFinite, n.y.isFinite, n.confianza >= (antes == nil ? CoachUmbral.confianzaEntra : CoachUmbral.confianza) else {
                if let a = antes, t - a.t > Self.aguanta { puntos[u] = nil }
                continue
            }
            guard var a = antes, t > a.t else { puntos[u] = Punto(x: n.x, y: n.y, confianza: n.confianza, t: t); continue }
            let dt = min(0.3, t - a.t)
            if hypot(n.x - a.x, n.y - a.y) > 0.22, dt < 0.25, a.saltos < 2 { a.saltos += 1; a.t = t; puntos[u] = a; continue }
            let kv = Self.peso(1, dt)
            a.vx += ((n.x - a.x) / dt - a.vx) * kv; a.vy += ((n.y - a.y) / dt - a.vy) * kv
            let k = Self.peso(Self.corteQuieto + Self.corteRapido * hypot(a.vx, a.vy), dt)
            a.x += (n.x - a.x) * k; a.y += (n.y - a.y) * k
            a.confianza = n.confianza; a.t = t; a.saltos = 0
            puntos[u] = a
        }
        return CoachPose(puntos: puntos.mapValues { CoachPunto($0.x, $0.y, $0.confianza) }, proporcion: p.proporcion)
    }

    private static func peso(_ hz: Double, _ dt: Double) -> Double { 1 / (1 + 1 / (2 * .pi * hz * dt)) }
}

// MARK: - Corregir sin regañar

/// Cuándo se dice una frase: con pausa entre una y otra, la misma no se repite enseguida y como mucho unas pocas veces.
struct CoachPaciencia {
    private var ultima = -Double.infinity
    private var dichas: [String: (t: Double, veces: Int)] = [:]

    mutating func toca(_ frase: String, t: Double) -> Bool {
        guard t - ultima >= CoachUmbral.entreFrases else { return false }
        let d = dichas[frase] ?? (-.infinity, 0)
        guard t - d.t >= CoachUmbral.repetirIgual, d.veces < CoachUmbral.vecesIgual else { return false }
        ultima = t; dichas[frase] = (t, d.veces + 1)
        return true
    }
    /// Se dijo otra cosa: también cuenta como pausa.
    mutating func hablo(t: Double) { ultima = t }
}

/// Una corrección a la vez, con histéresis en fuerza y en tiempo: ni parpadea ni salta de una a otra.
struct CoachCorrector {
    private var desde: [CoachFalla: Double] = [:], bajo: [CoachFalla: Double] = [:]
    private var activas: Set<CoachFalla> = []
    private(set) var actual: CoachFalla?
    private var actualDesde = 0.0

    /// Las que están activas y anulan la marca.
    var anula: Bool { activas.contains { $0.anula } }

    mutating func lee(_ f: [CoachFalla: Double], t: Double) -> CoachFalla? {
        for x in CoachFalla.allCases {
            let v = f[x] ?? 0
            if activas.contains(x) {
                if v < CoachUmbral.sale { if bajo[x] == nil { bajo[x] = t } } else { bajo[x] = nil }
                if let b = bajo[x], t - b >= CoachUmbral.saleTras { activas.remove(x); desde[x] = nil; bajo[x] = nil }
            } else {
                if v >= 1 { if desde[x] == nil { desde[x] = t } } else { desde[x] = nil }
                if let d = desde[x], t - d >= CoachUmbral.entraTras { activas.insert(x); bajo[x] = nil }
            }
        }
        let primera = activas.min { $0.orden < $1.orden }
        if let a = actual, activas.contains(a) {
            if let p = primera, p.orden < a.orden, t - actualDesde >= CoachUmbral.minimoEnPantalla { actual = p; actualDesde = t }
        } else if actual != primera { actual = primera; actualDesde = t }
        return actual
    }
}

/// La mejor marca que se SOSTUVO: lo más alto que no bajó durante `CoachUmbral.sostener`. Un pico de un cuadro no vale.
struct CoachSostenido {
    private var ventana: [(t: Double, v: Double)] = []
    private(set) var mejor = 0.0

    mutating func corta() { ventana = [] }
    mutating func lee(_ v: Double, t: Double) {
        if let u = ventana.last, t - u.t > 0.5 { ventana = [] }   // hubo un hueco: se empieza a contar otra vez
        ventana.append((t, v))
        while ventana.count > 1, t - ventana[1].t >= CoachUmbral.sostener { ventana.removeFirst() }
        if let p = ventana.first, t - p.t >= CoachUmbral.sostener { mejor = max(mejor, ventana.map(\.v).min() ?? 0) }
    }
}

// MARK: - Una vuelta completa

/// Lleva una vuelta de un ejercicio: colocarse, medir, corregir y saber cuándo terminó. Recibe cada lectura de la cámara (o
/// nil si no se ve a nadie) con su hora, y dice qué se muestra y qué se dice. El reloj se detiene mientras no se ve a la persona.
struct CoachVuelta {
    enum Estado: Equatable { case colocandose, midiendo, lista, rendida }
    struct Salida: Equatable {
        var estado: Estado
        var valor: Double?
        /// 0 a 1: cuánto lleva sosteniendo un buen lugar.
        var sostiene = 0.0
        var falla: CoachFalla?
        var marcas: [CoachMarca] = []
        /// Lo que se escribe en grande.
        var texto: String
        /// Lo que se dice ahora en voz alta (casi siempre, nada).
        var decir: String?
    }

    static let tePerdi = "Te perdí. Vuelve al cuadro.", ahi = "Ahí. Quédate un momento.", eso = "Eso es."

    let tanda: CoachTanda
    private(set) var estado = Estado.colocandose
    private(set) var base: CoachBase?
    private var corrector = CoachCorrector(), paciencia = CoachPaciencia(), sostenido = CoachSostenido()
    private var empezo: Double?, colocadoDesde: Double?, ultimaVista: Double?, antes: Double?, midiendoDesde = 0.0
    private var activo = 0.0, buenLugar: Double?, volvio: Double?, dijoAhi = false, animo = false, habiaFalla = false

    init(_ t: CoachTanda) { tanda = t }
    var mejor: Double { sostenido.mejor }
    /// Lo más lejos que llegó bien hecho, aunque todavía no lo sostenga: con esto se adapta la demostración (CoachAdapta). Sube
    /// de a poco, así una lectura loca no cuenta.
    private(set) var llega = 0.0
    /// Segundos midiendo de verdad.
    var midio: Double { activo }

    /// `callada`: nadie está hablando ahora, así que se puede decir algo.
    mutating func lee(_ p: CoachPose?, t: Double, callada: Bool = true) -> Salida {
        if empezo == nil { empezo = t; ultimaVista = t }
        let dt = min(0.25, max(0, t - (antes ?? t)))
        antes = t
        if estado == .lista || estado == .rendida { return Salida(estado: estado, texto: "") }

        let ve = p.flatMap { q in q.caja != nil && q.cadera != nil && q.cuello != nil && q.tobillos != nil ? q : nil }
        guard let p = ve else {
            // Sin cuerpo no se juzga nada y la marca no se inventa: se espera, y si no vuelve, se para.
            let sin = t - (ultimaVista ?? t)
            sostenido.corta(); buenLugar = nil; volvio = nil; colocadoDesde = nil
            if sin >= CoachUmbral.perdida { estado = .rendida }
            let avisa = sin >= CoachUmbral.avisaPerdida
            return Salida(estado: estado, texto: avisa ? Self.tePerdi : tanda.empieza, decir: avisa && callada && paciencia.toca(Self.tePerdi, t: t) ? Self.tePerdi : nil)
        }
        ultimaVista = t

        if estado == .colocandose {
            if CoachReglas.colocado(tanda, p) {
                if colocadoDesde == nil { colocadoDesde = t }
                if let b = CoachBase(p), b.pierna > (base?.pierna ?? 0) { base = b }
                if t - (colocadoDesde ?? t) >= 0.7, base != nil {
                    estado = .midiendo; midiendoDesde = t
                    if callada { paciencia.hablo(t: t) }
                    return Salida(estado: estado, texto: tanda.empieza, decir: tanda.empieza)
                }
            } else { colocadoDesde = nil }
            let lleva = t - (empezo ?? t)
            if lleva >= CoachUmbral.colocarse { estado = .rendida }
            return Salida(estado: estado, texto: tanda.colocate, decir: lleva > CoachUmbral.pideColocarse && callada && paciencia.toca(tanda.colocate, t: t) ? tanda.colocate : nil)
        }

        guard let b = base else { estado = .rendida; return Salida(estado: estado, texto: "") }
        activo += dt
        let v = CoachReglas.valor(tanda, p, b), u = CoachUmbral.nivel(tanda.ejercicio)
        var f = t - midiendoDesde >= CoachUmbral.gracia ? CoachReglas.fallas(tanda, p, b) : [:]
        if !animo, activo >= CoachUmbral.anima, mejor < u.normal, (v ?? 0) < u.normal { f[.pocoRecorrido] = 1 }
        let falla = corrector.lee(f, t: t)

        // La marca: solo lo sostenido y bien hecho. Lo torcido no cuenta desde el primer instante (aunque todavía no se diga);
        // un cuadro suelto no borra lo que ya llevaba, una corrección activa sí.
        let acomoda = t - midiendoDesde < CoachUmbral.gracia
        let torcida = CoachReglas.fallas(tanda, p, b).contains { $0.key.anula && $0.value >= 1 }
        if corrector.anula || v == nil { sostenido.corta(); buenLugar = nil }
        else if let v, !torcida {
            llega = max(llega, min(v, llega + 40 * dt))
            sostenido.lee(v, t: t)
            if v >= u.normal { if buenLugar == nil { buenLugar = t } } else { buenLugar = nil }
        }
        let sostiene = buenLugar.map { min(1, (t - $0) / CoachUmbral.sostener) } ?? 0

        // Terminó: ya sostuvo lo excelente, ya volvió de su mejor lugar, o se acabó el tiempo.
        if let v, mejor >= u.normal * 0.6, v < mejor * 0.5 { if volvio == nil { volvio = t } } else { volvio = nil }
        let yaVolvio = volvio.map { t - $0 >= 1.2 } ?? false
        if mejor >= u.excelente || (activo >= CoachUmbral.minimo && yaVolvio) || activo >= CoachUmbral.tope {
            estado = .lista
            return Salida(estado: estado, valor: v, sostiene: sostiene, texto: Self.eso)
        }

        // Una frase a la vez: primero lo que hay que corregir; si no hay nada, «Ahí» una vez y «Eso es» al corregirse.
        var decir: String?
        if let falla {
            if callada, paciencia.toca(falla.frase, t: t) { decir = falla.frase; if falla == .pocoRecorrido { animo = true } }
            if !falla.soloAnima { habiaFalla = true }
        } else if buenLugar != nil, !dijoAhi, !acomoda {
            if callada, paciencia.toca(Self.ahi, t: t) { decir = Self.ahi; dijoAhi = true; habiaFalla = false }
        } else if habiaFalla {
            if callada, paciencia.toca(Self.eso, t: t) { decir = Self.eso }
            habiaFalla = false
        }
        let texto = falla?.frase ?? (buenLugar != nil ? Self.ahi : tanda.empieza)
        return Salida(estado: estado, valor: v, sostiene: sostiene, falla: falla, marcas: falla.map { CoachReglas.marcas($0, p) } ?? [], texto: texto, decir: decir)
    }
}

// MARK: - La ropa de Alma

/// Lo que lleva puesto la figura 3D, según el clima y siempre deportiva (Juan, 29-dic-2026: «si hay calor, entonces que sean
/// shorts. O si hay frío, que use manga larga. Pero siempre athletic»). Es solo la textura de color: la figura es una.
enum CoachRopa: String, CaseIterable {
    /// Shorts y camiseta · leggings y camiseta · leggings y manga larga.
    case calor, templado, frio
    var textura: String { "coach-ropa-" + rawValue }
    /// La que la figura trae pintada dentro de su archivo (coach-alma.usdz): no necesita textura aparte.
    static let deLaFigura = CoachRopa.templado
}

/// Qué se le pone a la figura cuando se pide una ropa. Si la textura de esa ropa no está en la app o no se pudo leer, la figura
/// se queda con la que trae (leggings y camiseta): nunca sin ropa, a medias ni con la del clima de antes.
enum CoachVestir: Equatable {
    /// La textura suelta de esa ropa · la que trae la figura en su archivo.
    case textura(CoachRopa), deLaFigura
    /// `hay`: las ropas cuya textura suelta sí se pudo leer.
    static func toca(_ pedida: CoachRopa, hay: Set<CoachRopa>) -> CoachVestir { hay.contains(pedida) ? .textura(pedida) : .deLaFigura }
    /// La ropa que queda a la vista.
    var queda: CoachRopa { if case .textura(let r) = self { return r }; return .deLaFigura }
    /// Los archivos de la figura que van dentro de la app (Alma/Recursos/Coach): la figura con su ropa y una textura por cada otra.
    static let archivos = [CoachMuestraQue.archivoFigura + ".usdz"] + CoachRopa.allCases.filter { $0 != .deLaFigura }.map { $0.textura + ".jpg" }
}

extension CoachReglas {
    /// 24 °C o más, calor; de 15 a 23, templado; 14 o menos, frío. Cuenta el grado redondo, el que se ve en el clima. Sin dato, templado.
    static func ropa(paraGrados g: Double?) -> CoachRopa {
        guard let g, g.isFinite else { return .templado }
        let n = g.rounded()
        return n >= 24 ? .calor : n >= 15 ? .templado : .frio
    }
}

// MARK: - La cámara y la tapa

/// Con la tapa puesta (Alma atrás, o la pantalla grabándose) la cámara no se abre. La pregunta del permiso también pone la
/// tapa: al contestarla se espera un momento a que se quite, y si no se quita, la persona se fue y hay que volver a tocar.
enum CoachPuerta: Equatable {
    case abre, espera, seQueda
    static let paciencia = 3.0
    /// `lleva`: segundos desde que se contestó el permiso.
    static func de(tapada: Bool, lleva: Double) -> CoachPuerta { !tapada ? .abre : lleva < paciencia ? .espera : .seQueda }
}

// MARK: - Lo que se guarda

/// Lo único que queda: la marca y su nivel. Ni imágenes, ni puntos del cuerpo, ni peso.
struct CoachResultado: Codable, Equatable {
    var ejercicio: CoachEjercicio, lado: CoachLado?
    var valor: Double, nivel: CoachNivel
    init(_ t: CoachTanda, _ v: Double) { ejercicio = t.ejercicio; lado = t.lado; valor = (v * 10).rounded() / 10; nivel = .de(v, t.ejercicio) }
    var tanda: CoachTanda { CoachTanda(ejercicio: ejercicio, lado: lado) }
}

struct CoachSesion: Codable, Equatable {
    var fecha: Date
    var resultados: [CoachResultado]
}

struct CoachHistoria: Codable, Equatable {
    static let tope = 60
    var version = 1
    var sesiones: [CoachSesion] = []

    /// Suma una sesión; las más viejas salen al pasar el tope.
    func con(_ s: CoachSesion) -> CoachHistoria {
        guard !s.resultados.isEmpty else { return self }
        var h = self
        h.sesiones = Array((h.sesiones + [s]).sorted { $0.fecha < $1.fecha }.suffix(Self.tope))
        return h
    }
    /// La mejor marca de antes en esa vuelta.
    func mejor(_ t: CoachTanda) -> Double? { sesiones.flatMap(\.resultados).filter { $0.tanda == t }.map(\.valor).max() }
}

enum CoachTexto {
    /// Lo que se dice al terminar una vuelta.
    static func resultado(_ r: CoachResultado, antes: Double?) -> String {
        if r.valor <= 0 { return "Esta vez no alcancé a medirte bien. No pasa nada." }
        if let a = antes, r.valor >= a + 2 { return "Muy bien. Es tu mejor marca." }
        switch r.nivel {
        case .bajo: return "Bien. Con práctica llegas más lejos."
        case .normal: return "Muy bien."
        case .excelente: return "Excelente."
        }
    }
    /// Lo que falta para el siguiente nivel, para la meta.
    static func meta(_ r: CoachResultado) -> String {
        let u = CoachUmbral.nivel(r.ejercicio)
        switch r.nivel {
        case .bajo: return "Tu meta: " + CoachReglas.texto(u.normal, r.ejercicio)
        case .normal: return "Tu meta: " + CoachReglas.texto(u.excelente, r.ejercicio)
        case .excelente: return "Mantenla"
        }
    }
    static let aviso = "Muévete despacio y para si te duele. Es una guía para entrenar, no un examen médico."
    static let privado = "La cámara se usa solo en este teléfono. No se guarda ni sale ninguna imagen."
    static let interrumpido = "Se detuvo la cámara. Cuando quieras, seguimos."
    static let sinPermiso = "Alma necesita la cámara para verte. Dale permiso en Ajustes › Alma › Cámara."
    static let tapada = "La cámara no se abrió porque Alma no estaba a la vista. Toca otra vez para empezar."
    static let sinCamara = "No pude abrir la cámara de enfrente. Cierra las otras apps que la usan y prueba otra vez."
    static let noTeVi = "Dejé de verte. Acomoda el teléfono y seguimos."
    static let noSeGuardo = "No se pudo guardar este resultado en el teléfono."
    static let noSeAbre = "Tus resultados anteriores no se pudieron abrir. No escribo encima."
    static let atras = "Dos pasos atrás", otroLado = "Ahora, hacia el otro lado.", listo = "Terminaste. Mira cómo te fue."

    /// Todo lo que puede decir, para armarlo antes con la voz de Alma y que ninguna corrección se atrase.
    static var todas: [String] {
        var r = CoachEjercicio.allCases.map(\.explica) + ["Tres", "Dos", "Uno"] + CoachEncuadre.allCases.map(\.frase)
        r += CoachTanda.todas.map(\.empieza) + CoachFalla.allCases.map(\.frase) + [CoachVuelta.tePerdi, CoachVuelta.ahi, CoachVuelta.eso, otroLado, listo]
        r += ["Bien. Con práctica llegas más lejos.", "Muy bien.", "Excelente.", "Muy bien. Es tu mejor marca."]
        var vistas = Set<String>()
        return r.filter { vistas.insert($0).inserted }
    }
}
