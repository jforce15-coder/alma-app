import Foundation

/// Cómo se mueve el coach (Juan, 29-dic-2026: que Alma haga el ejercicio, se mueva libremente y se adapte a la persona). Los
/// movimientos son DATOS: qué ángulo lleva cada unión en cada momento. De esos ángulos sale un esqueleto en metros, y con él
/// se mueve lo que haya:
///   · la figura 3D de Alma (coach-alma.usdz, dentro de la app): cada hueso apunta hacia donde apunta el esqueleto
///     (`CoachHueso` traduce el nombre del hueso; el movimiento no conoce ninguno);
///   · la silueta de muestra, si la figura no se puede leer o no sirve (CoachMuestraQue.sirve).
/// Un ejercicio nuevo se agrega con sus claves en `CoachMovimiento.de` y sus medidas en CoachReglas: la pantalla no se toca.
/// La prueba (Pruebas/Coach) comprueba que lo que se enseña llegue a Excelente en las reglas y no tenga nada que corregir, y que
/// se mueva como un cuerpo de verdad (Pruebas/Cuerpo: topes de cada articulación, saltos, cierre del ciclo y pies que no
/// resbalan). Qué se cuida en todo cuerpo que se mueve: «Cuerpos que se mueven», en playbooks/physics-motion.md del Hub.

/// Un punto o una dirección en el espacio: x hacia la derecha de la imagen, y hacia arriba, z hacia quien mira.
struct CoachEspacio: Equatable {
    var x: Double, y: Double, z: Double
    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: CoachEspacio, b: CoachEspacio) -> CoachEspacio { .init(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: CoachEspacio, b: CoachEspacio) -> CoachEspacio { .init(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: CoachEspacio, k: Double) -> CoachEspacio { .init(a.x * k, a.y * k, a.z * k) }
    var largo: Double { (x * x + y * y + z * z).squareRoot() }
    var unidad: CoachEspacio { largo > 1e-9 ? self * (1 / largo) : .init(0, 1, 0) }
}

/// Los ángulos que se mueven (grados). El tronco y las piernas van contra la vertical; los brazos y la cabeza, contra el tronco.
enum CoachAngulo: CaseIterable {
    case troncoAdelante, troncoASuDerecha, cabezaAdelante
    case brazoDerechoAfuera, brazoDerechoAdelante, codoDerecho, brazoIzquierdoAfuera, brazoIzquierdoAdelante, codoIzquierdo
    case musloAdelante, musloAfuera, rodilla
    /// Cuánto se queda atrás el antebrazo cuando el brazo sube o baja de lado. No se escribe en las claves: sale del desfase.
    case arrastreDerecho, arrastreIzquierdo

    /// Parado, con los brazos sueltos.
    var dePie: Double {
        switch self {
        case .brazoDerechoAfuera, .brazoIzquierdoAfuera: return 10
        case .musloAfuera: return 5
        default: return 0
        }
    }
}

typealias CoachPostura = [CoachAngulo: Double]

struct CoachMovimiento {
    /// Una clave: en qué segundo y con qué ángulos (lo que no se nombra va como de pie). Las `honda` son el punto del
    /// ejercicio: con menos alcance se quedan a medio camino de la clave de antes.
    struct Clave { let t: Double, postura: CoachPostura, honda: Bool; init(_ t: Double, _ p: CoachPostura = [:], honda: Bool = false) { self.t = t; postura = p; self.honda = honda } }
    let claves: [Clave]
    /// Hacia dónde mira el cuerpo: 0 a la cámara, 90 de perfil.
    var giro = 0.0
    /// La cabeza se suelta después del tronco (y al subir llega de última). Si no, va con él: compensa y la mirada no se mueve.
    var cabezaAlFinal = false
    /// Lo que tarda el codo en seguir al hombro (s). Propio y orientativo: se nota, pero no parece un brazo flojo.
    static let desfase = 0.1
    var ciclo: Double { max(0.1, claves.last?.t ?? 1) }
    /// El momento en que está en su punto.
    var punto: Double { let h = claves.filter(\.honda); return ((h.first?.t ?? 0) + (h.last?.t ?? 0)) / 2 }

    /// Las poses clave de cada ejercicio.
    static func de(_ e: CoachEjercicio, lado: CoachLado? = nil) -> CoachMovimiento {
        switch e {
        case .encuadre: return CoachMovimiento(claves: [Clave(0), Clave(7)])
        case .sentadilla:
            let arriba: CoachPostura = [.brazoDerechoAfuera: 172, .brazoIzquierdoAfuera: 172]
            // El tobillo (rodilla menos muslo) no pasa de 20 grados, y el cuello compensa casi todo lo que se inclina el tronco.
            let abajo = arriba.merging([.troncoAdelante: 38, .cabezaAdelante: -28, .musloAdelante: 80, .musloAfuera: 20, .rodilla: 100]) { $1 }
            return CoachMovimiento(claves: [Clave(0), Clave(1.1, arriba), Clave(3.1, abajo, honda: true), Clave(5, abajo, honda: true), Clave(6.4, arriba), Clave(7.8), Clave(8.2)])
        case .lateral:
            let sube: CoachAngulo = lado == .izquierda ? .brazoDerechoAfuera : .brazoIzquierdoAfuera, signo = lado == .izquierda ? -1.0 : 1.0
            // El otro brazo cuelga: se separa del tronco lo que el tronco se inclina, y queda a lo largo de la pierna.
            let baja: CoachAngulo = lado == .izquierda ? .brazoIzquierdoAfuera : .brazoDerechoAfuera
            let brazo: CoachPostura = [sube: 170], inclinada: CoachPostura = [sube: 172, baja: 36, .troncoASuDerecha: 30 * signo]   // 30: lo que da la columna sin mover la cadera
            return CoachMovimiento(claves: [Clave(0), Clave(1.1, brazo), Clave(3.1, inclinada, honda: true), Clave(5, inclinada, honda: true), Clave(6.4, brazo), Clave(7.8), Clave(8.2)])
        case .piernas:
            let abajo: CoachPostura = [.troncoAdelante: 112, .cabezaAdelante: 25, .musloAdelante: 9, .brazoDerechoAdelante: 118, .brazoIzquierdoAdelante: 118,
                                       .brazoDerechoAfuera: 4, .brazoIzquierdoAfuera: 4]
            return CoachMovimiento(claves: [Clave(0), Clave(0.8), Clave(3.2, abajo, honda: true), Clave(5.2, abajo, honda: true), Clave(7), Clave(7.6)], giro: 86, cabezaAlFinal: true)
        }
    }

    /// La postura en el segundo `t` (se repite). `alcance`: 1 llega hasta el punto; menos, se queda antes.
    /// Cada parte sigue a la anterior: el antebrazo va donde estaba el brazo hace un momento. El codo solo se dobla hacia adelante,
    /// así que al llevar el brazo al frente no se queda atrás (sería doblarlo al revés).
    func postura(_ t: Double, alcance: Double = 1) -> CoachPostura {
        var r = enClaves(t, alcance)
        let antes = enClaves(max(0, t) - Self.desfase, alcance)
        func atras(_ a: CoachAngulo) -> Double { (antes[a] ?? a.dePie) - (r[a] ?? a.dePie) }
        let der = (atras(.brazoDerechoAfuera), max(0, atras(.brazoDerechoAdelante))), izq = (atras(.brazoIzquierdoAfuera), max(0, atras(.brazoIzquierdoAdelante)))
        r[.arrastreDerecho] = der.0; r[.arrastreIzquierdo] = izq.0
        r[.codoDerecho] = (antes[.codoDerecho] ?? 0) + der.1; r[.codoIzquierdo] = (antes[.codoIzquierdo] ?? 0) + izq.1
        if cabezaAlFinal { r[.cabezaAdelante] = antes[.cabezaAdelante] }
        return r
    }
    /// Lo que dicen las claves en ese segundo, sin desfase. Un poco antes de empezar es el final de la vuelta anterior.
    private func enClaves(_ t: Double, _ alcance: Double) -> CoachPostura {
        let s = (t < 0 ? t + ciclo : t).truncatingRemainder(dividingBy: ciclo)
        let i = claves.lastIndex { $0.t <= s } ?? 0, j = min(i + 1, claves.count - 1), a = claves[i], b = claves[j]
        let k = b.t > a.t ? CoachMovimiento.suave((s - a.t) / (b.t - a.t)) : 0
        let p = lleva(i, alcance), q = lleva(j, alcance)
        return CoachMovimiento.entre(p, q, k)
    }
    private func lleva(_ i: Int, _ alcance: Double) -> CoachPostura {
        guard claves[i].honda, let antes = claves[..<i].last(where: { !$0.honda }) else { return claves[i].postura }
        return CoachMovimiento.entre(antes.postura, claves[i].postura, min(1, max(0, alcance)))
    }
    private static func entre(_ p: CoachPostura, _ q: CoachPostura, _ k: Double) -> CoachPostura {
        var r: CoachPostura = [:]
        for g in CoachAngulo.allCases { let a = p[g] ?? g.dePie, b = q[g] ?? g.dePie; r[g] = a + (b - a) * k }
        return r
    }
    static func suave(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }
}

/// Lo que miden las piernas (m). La figura 3D trae las suyas: con ellas, sus pies tampoco resbalan.
struct CoachPiernas: Equatable { var muslo = 0.44, pierna = 0.42 }

/// El esqueleto de una postura, en metros y con medidas inventadas (1,75 m), con los pies siempre en su lugar: el pie manda y la
/// pantorrilla sale de dónde pisa y de dónde quedó la rodilla.
struct CoachEsqueleto {
    let uniones: [CoachUnion: CoachEspacio]
    /// Hacia dónde apunta cada segmento, sin el giro del cuerpo (la figura 3D gira entera).
    let direcciones: [CoachSegmento: CoachEspacio]

    private static let tobillo = 0.08, tronco = 0.5, cabeza = 0.17, hombro = 0.18, cadera = 0.1, brazo = 0.29, antebrazo = 0.25
    /// La parte de la inclinación hacia adelante que hace la pelvis; el resto lo dobla la columna.
    static let enPelvis = 0.6

    init(_ p: CoachPostura, giro: Double = 0, piernas: CoachPiernas = CoachPiernas()) {
        typealias E = CoachEspacio
        func g(_ a: CoachAngulo) -> Double { (p[a] ?? a.dePie) * .pi / 180 }
        let suDerecha = E(-1, 0, 0)
        // Tres ejes del tronco: arriba, al frente y hacia su derecha.
        func ejes(_ adelante: Double, _ lado: Double) -> (arriba: E, frente: E, der: E) {
            let u = E(0, cos(adelante), sin(adelante)), f = E(0, -sin(adelante), cos(adelante))
            return (u * cos(lado) + suDerecha * sin(lado), f, suDerecha * cos(lado) - u * sin(lado))
        }
        let t = ejes(g(.troncoAdelante), g(.troncoASuDerecha)), c = ejes(g(.troncoAdelante) + g(.cabezaAdelante), g(.troncoASuDerecha))
        func enPierna(_ lado: Double, _ afuera: Double, _ adelante: Double) -> E { E(-lado * sin(afuera), -cos(afuera) * cos(adelante), cos(afuera) * sin(adelante)) }
        func enTronco(_ lado: Double, _ afuera: Double, _ adelante: Double) -> E {
            let x = t.der * (lado * sin(afuera)), y = t.arriba * (-cos(afuera) * cos(adelante)), z = t.frente * (cos(afuera) * sin(adelante))
            return x + y + z
        }
        var u: [CoachUnion: E] = [.raiz: E(0, 0, 0)], d: [CoachSegmento: E] = [:]
        d[.pelvis] = ejes(g(.troncoAdelante) * Self.enPelvis, 0).arriba   // de lado no se ladea: los dos pies siguen en el piso
        d[.tronco] = t.arriba
        d[.cabeza] = c.arriba

        // Desde la cadera hacia abajo; al final todo se mueve para que los pies queden en su lugar.
        func pierna(_ l: Double, _ cad: CoachUnion, _ rod: CoachUnion, _ tob: CoachUnion, _ m: CoachSegmento, _ q: CoachSegmento) {
            // Cuánto queda cada tobillo hacia afuera de su cadera, de pie. No cambia: ahí pisa.
            let pisada = (piernas.muslo + piernas.pierna) * sin(CoachAngulo.musloAfuera.dePie * .pi / 180)
            let vuelve = asin(min(1, max(-1, (pisada - piernas.muslo * sin(g(.musloAfuera))) / piernas.pierna)))
            let a = enPierna(l, g(.musloAfuera), g(.musloAdelante)), b = enPierna(l, vuelve, g(.musloAdelante) - g(.rodilla))
            let c0 = suDerecha * (l * Self.cadera), r0 = c0 + a * piernas.muslo
            u[cad] = c0; u[rod] = r0; u[tob] = r0 + b * piernas.pierna
            d[m] = a; d[q] = b
        }
        pierna(1, .caderaDerecha, .rodillaDerecha, .tobilloDerecho, .musloDerecho, .piernaDerecha)
        pierna(-1, .caderaIzquierda, .rodillaIzquierda, .tobilloIzquierdo, .musloIzquierdo, .piernaIzquierda)

        let n = t.arriba * Self.tronco, cab = n + c.arriba * Self.cabeza, cara = cab + c.frente * 0.09
        u[.cuello] = n
        u[.nariz] = cara
        u[.ojoDerecho] = cara + c.der * 0.032 + c.arriba * 0.035
        u[.ojoIzquierdo] = cara - c.der * 0.032 + c.arriba * 0.035
        u[.orejaDerecha] = cab + c.der * 0.075 + c.arriba * 0.015
        u[.orejaIzquierda] = cab - c.der * 0.075 + c.arriba * 0.015
        func brazo(_ l: Double, _ h: CoachUnion, _ cod: CoachUnion, _ mun: CoachUnion, _ afuera: Double, _ adelante: Double, _ codo: Double, _ arrastre: Double, _ s1: CoachSegmento, _ s2: CoachSegmento) {
            let x = enTronco(l, afuera, adelante), y = enTronco(l, afuera + arrastre, adelante + codo), h0 = n + t.der * (l * Self.hombro), c0 = h0 + x * Self.brazo
            u[h] = h0; u[cod] = c0; u[mun] = c0 + y * Self.antebrazo
            d[s1] = x; d[s2] = y
        }
        brazo(1, .hombroDerecho, .codoDerecho, .munecaDerecha, g(.brazoDerechoAfuera), g(.brazoDerechoAdelante), g(.codoDerecho), g(.arrastreDerecho), .brazoDerecho, .antebrazoDerecho)
        brazo(-1, .hombroIzquierdo, .codoIzquierdo, .munecaIzquierda, g(.brazoIzquierdoAfuera), g(.brazoIzquierdoAdelante), g(.codoIzquierdo), g(.arrastreIzquierdo), .brazoIzquierdo, .antebrazoIzquierdo)

        let pies = (u[.tobilloDerecho]! + u[.tobilloIzquierdo]!) * 0.5, gira = giro * .pi / 180, alto = Self.tobillo
        uniones = u.mapValues { q in
            let v = q - pies
            return E(v.x * cos(gira) + v.z * sin(gira), v.y + alto, v.z * cos(gira) - v.x * sin(gira))
        }
        direcciones = d
    }

    /// Metros que caben en el alto del dibujo, y dónde queda el piso (0 arriba, 1 abajo).
    static let alto = 2.25, piso = 0.94

    /// Como lo vería la cámara: las mismas 19 uniones de una persona, de 0 a 1.
    var pose: CoachPose { CoachPose(puntos: uniones.mapValues { CoachPunto(0.5 + $0.x / Self.alto, Self.piso - $0.y / Self.alto) }, proporcion: 1) }
}

extension CoachPose {
    /// La demostración de un ejercicio en el segundo `t`. En el encuadre, la figura se aleja hasta caber completa.
    static func muestra(_ e: CoachEjercicio, lado: CoachLado? = nil, t: Double, alcance: Double = 1) -> CoachPose {
        let m = CoachMovimiento.de(e, lado: lado)
        var p = CoachEsqueleto(m.postura(t, alcance: alcance), giro: m.giro).pose
        if e == .encuadre {
            let k = 1.7 - 0.7 * CoachMovimiento.suave(t.truncatingRemainder(dividingBy: m.ciclo) / 2.6)
            p.puntos = p.puntos.mapValues { CoachPunto(0.5 + ($0.x - 0.5) * k, 0.52 + ($0.y - 0.52) * k) }
        }
        return p
    }
}

// MARK: - Se adapta a la persona

/// La demostración en vivo: a qué ritmo va y cuánto baja. Si la persona llega menos, Alma baja un poco menos (siempre un poco
/// más que ella) y sube la meta de a poco conforme mejora. Nunca cambia de golpe: ni el alcance ni el ritmo dan saltos.
struct CoachAdapta {
    static let minimo = 0.35, porSegundo = 0.12, unPocoMas = 1.12
    /// El alcance (0 a 1) al que va y el que lleva ahora; y por dónde va el movimiento (s).
    private(set) var meta: Double, alcance: Double
    private(set) var fase = 0.0
    let tanda: CoachTanda

    /// `antes`: la mejor marca guardada en esa vuelta. La primera vez, el movimiento completo.
    init(_ t: CoachTanda, antes: Double? = nil) {
        tanda = t
        meta = antes.map { Self.alcance(para: $0 * Self.unPocoMas, t) } ?? 1
        alcance = meta
    }
    /// Con menos alcance va también más despacio.
    var ritmo: Double { 0.7 + 0.3 * alcance }

    /// Lo que la cámara midió: `llega` es lo más lejos que llegó bien hecho en esta vuelta.
    mutating func mide(llega: Double) {
        guard llega.isFinite, llega > 0 else { return }
        meta = Self.alcance(para: llega * Self.unPocoMas, tanda)
    }
    mutating func avanza(_ dt: Double) {
        let d = min(0.2, max(0, dt)), paso = Self.porSegundo * d
        alcance += min(paso, max(-paso, meta - alcance))
        fase = (fase + d * ritmo).truncatingRemainder(dividingBy: CoachMovimiento.de(tanda.ejercicio, lado: tanda.lado).ciclo)
    }

    /// Lo que mide la demostración, en su punto, con ese alcance.
    static func valor(_ t: CoachTanda, alcance: Double) -> Double {
        guard let b = CoachBase(.muestra(t.ejercicio, lado: t.lado, t: 0)) else { return 0 }
        return CoachReglas.valor(t, .muestra(t.ejercicio, lado: t.lado, t: CoachMovimiento.de(t.ejercicio, lado: t.lado).punto, alcance: alcance), b) ?? 0
    }
    /// Cuánto alcance hace falta para que la demostración mida `v`.
    static func alcance(para v: Double, _ t: CoachTanda) -> Double {
        var a = minimo, b = 1.0
        if v <= valor(t, alcance: a) { return a }
        if v >= valor(t, alcance: b) { return b }
        for _ in 0..<12 { let m = (a + b) / 2; if valor(t, alcance: m) < v { a = m } else { b = m } }
        return (a + b) / 2
    }
}

// MARK: - La figura 3D

/// Los segmentos del cuerpo que mueven a la figura 3D.
enum CoachSegmento: String, CaseIterable {
    case pelvis, tronco, cabeza, brazoDerecho, antebrazoDerecho, brazoIzquierdo, antebrazoIzquierdo, musloDerecho, piernaDerecha, musloIzquierdo, piernaIzquierda
}

/// La tabla que traduce el nombre de un hueso del modelo a lo que mueve. La primera es la del esqueleto estándar de Unreal
/// Engine 5 (pelvis, spine_01…, upperarm_l, thigh_r); con otro esqueleto se busca por nombre parecido («LeftArm»,
/// «left_arm_joint»). Lo que no se reconoce se queda quieto y sigue a su hueso padre (dedos, giros).
enum CoachHueso: Equatable, Hashable {
    case segmento(CoachSegmento)
    /// Un hueso de la columna: hay de uno a varios y se reparten el doblez.
    case columna
    /// La clavícula sube con el brazo: sin eso, el hombro se hunde al levantarlo.
    case clavicula(CoachLado)
    /// Los pies se quedan planos en el piso, y con ellos se sabe dónde pisa la figura.
    case pie(CoachLado)

    static let estandar: [String: CoachHueso] = [
        "pelvis": .segmento(.pelvis), "spine_01": .columna, "spine_02": .columna, "spine_03": .columna, "spine_04": .columna, "spine_05": .columna, "neck_01": .segmento(.cabeza),
        "clavicle_r": .clavicula(.derecha), "clavicle_l": .clavicula(.izquierda),
        "upperarm_r": .segmento(.brazoDerecho), "lowerarm_r": .segmento(.antebrazoDerecho), "upperarm_l": .segmento(.brazoIzquierdo), "lowerarm_l": .segmento(.antebrazoIzquierdo),
        "thigh_r": .segmento(.musloDerecho), "calf_r": .segmento(.piernaDerecha), "thigh_l": .segmento(.musloIzquierdo), "calf_l": .segmento(.piernaIzquierda),
        "foot_r": .pie(.derecha), "foot_l": .pie(.izquierda)]

    static func de(_ nombre: String) -> CoachHueso? {
        // Lo que va antes de «:», «/» o «|» es la familia o la ruta.
        let corto = nombre.split(whereSeparator: { ":/|".contains($0) }).last.map(String.init) ?? nombre
        return estandar[corto.lowercased()] ?? parecido(corto)
    }

    private static func parecido(_ nombre: String) -> CoachHueso? {
        var piezas = trozos(nombre).filter { !["joint", "bone", "def", "mixamorig", "bip", "j"].contains($0) }
        let numero = piezas.compactMap { Int($0) }.first
        piezas.removeAll { Int($0) != nil }
        let der = piezas.contains { ["right", "r"].contains($0) }, izq = piezas.contains { ["left", "l"].contains($0) }
        let n = piezas.filter { !["right", "r", "left", "l"].contains($0) }.joined()
        guard der != izq else {
            if der { return nil }
            if ["hips", "hip", "pelvis"].contains(n) { return .segmento(.pelvis) }
            if ["spine", "chest", "upperchest"].contains(n) { return .columna }
            return n == "neck" && (numero ?? 1) <= 1 ? .segmento(.cabeza) : nil
        }
        switch n {
        case "shoulder", "clavicle", "collar": return .clavicula(der ? .derecha : .izquierda)
        case "arm", "upperarm": return .segmento(der ? .brazoDerecho : .brazoIzquierdo)
        case "forearm", "lowerarm": return .segmento(der ? .antebrazoDerecho : .antebrazoIzquierdo)
        case "upleg", "upperleg", "thigh": return .segmento(der ? .musloDerecho : .musloIzquierdo)
        case "leg", "lowerleg", "calf", "shin": return .segmento(der ? .piernaDerecha : .piernaIzquierda)
        case "foot": return .pie(der ? .derecha : .izquierda)
        default: return nil
        }
    }
    /// «LeftForeArm» → left, fore, arm; «left_upLeg_joint» → left, up, leg, joint; «spine_07» → spine, 07.
    private static func trozos(_ s: String) -> [String] {
        var r: [String] = [], a = ""
        func corta() { if !a.isEmpty { r.append(a.lowercased()); a = "" } }
        for c in s {
            if !c.isLetter && !c.isNumber { corta(); continue }
            if let u = a.last, c.isUppercase && !u.isUppercase || c.isNumber != u.isNumber { corta() }
            a.append(c)
        }
        corta()
        return r
    }

    /// ¿Con estos huesos la figura puede hacer los ejercicios? Si falta uno, se muestra la silueta en vez de un cuerpo torcido.
    static func alcanza(_ nombres: [String]) -> Bool {
        let h = Set(nombres.compactMap(de))
        return CoachSegmento.allCases.allSatisfy { $0 == .tronco || h.contains(.segmento($0)) } && h.contains(.columna) && h.contains(.pie(.derecha)) && h.contains(.pie(.izquierda))
    }

    /// Cuántos grados sube la clavícula con el brazo: nada si cuelga, hasta 28 con el brazo arriba.
    static func alza(_ l: CoachLado, _ d: [CoachSegmento: CoachEspacio]) -> Double {
        guard let b = d[l == .derecha ? .brazoDerecho : .brazoIzquierdo]?.unidad, let t = d[.tronco]?.unidad else { return 0 }
        return max(0, b.x * t.x + b.y * t.y + b.z * t.z + 0.25) * 22.4
    }

    /// El hueso `i` de los `n` de la columna: de la pelvis al tronco, cada uno se dobla un poco más.
    static func columna(_ i: Int, de n: Int, _ d: [CoachSegmento: CoachEspacio]) -> CoachEspacio {
        let a = d[.pelvis] ?? .init(0, 1, 0), b = d[.tronco] ?? .init(0, 1, 0), k = n > 0 ? min(1, max(0, Double(i + 1) / Double(n))) : 1
        return (a * (1 - k) + b * k).unidad
    }
}

/// Qué se muestra en la demostración, en este orden: la figura 3D de Alma, el video de ese ejercicio y, si no hay ninguno, la
/// silueta. La figura va dentro de la app (Alma/Recursos/Coach/coach-alma.usdz; Juan dio el sí a subirla, 29-dic-2026). Si no
/// está, no se puede leer o no sirve, sale lo que había: nunca una pantalla vacía.
enum CoachMuestraQue: Equatable {
    case figura, video, silueta
    static let archivoFigura = "coach-alma"
    static func toca(hayFigura: Bool, hayVideo: Bool) -> CoachMuestraQue { hayFigura ? .figura : hayVideo ? .video : .silueta }

    /// ¿La figura que se abrió se puede enseñar? Hacen falta sus huesos (CoachHueso.alcanza), un cuerpo con caras pegado a esos
    /// huesos y un alto que se pueda medir (`alto`: del tobillo al cuello, en las unidades del archivo). Si no, lo que había.
    static func sirve(huesos: [String], caras: Int, conPiel: Bool, alto: Double) -> Bool {
        CoachHueso.alcanza(huesos) && caras > 0 && conPiel && alto.isFinite && alto > 1e-3
    }
}

/// La esquina donde el coach, chiquito, hace el movimiento mientras la persona lo hace: nunca encima de su cuerpo ni de los
/// palitos. Si ninguna está libre, se quita.
struct CoachEsquina {
    enum Lugar: CaseIterable { case derecha, izquierda }
    private(set) var lugar: Lugar? = .derecha
    private var tapaDesde: Double?, libreDesde: Double?
    static let aire = 14.0, paciencia = 0.4, vuelve = 1.5

    /// `cuerpo`: los puntos de la persona en la pantalla. `marcos`: dónde cabría en cada esquina.
    mutating func mira(_ cuerpo: [CoachVector], marcos: [Lugar: CoachReglas.Marco], t: Double) -> Lugar? {
        func libre(_ l: Lugar) -> Bool {
            guard let m = marcos[l] else { return false }
            let a = Self.aire
            return !cuerpo.contains { $0.x > m.x - a && $0.x < m.x + m.ancho + a && $0.y > m.y - a && $0.y < m.y + m.alto + a }
        }
        if let l = lugar {
            if libre(l) { tapaDesde = nil } else {
                if tapaDesde == nil { tapaDesde = t }
                if t - (tapaDesde ?? t) >= Self.paciencia { tapaDesde = nil; libreDesde = nil; lugar = Lugar.allCases.first(where: libre) }
            }
        } else if let l = Lugar.allCases.first(where: libre) {
            if libreDesde == nil { libreDesde = t }
            if t - (libreDesde ?? t) >= Self.vuelve { libreDesde = nil; lugar = l }
        } else { libreDesde = nil }
        return lugar
    }
}
