// La revisión de todo cuerpo que se mueve (Juan, 30-dic-2026: «para los renders de health y body y todos los que generemos»).
// Recibe una vuelta del movimiento, cuadro por cuadro, y dice qué no haría un cuerpo de verdad. No conoce ningún ejercicio: la
// prueba de cada cuerpo arma sus cuadros y le pregunta (hoy, Pruebas/Coach). Las reglas, en español simple: «Cuerpos que se
// mueven», en playbooks/physics-motion.md del Hub.
import Foundation

/// Las articulaciones y hasta dónde llega cada una, en grados. No es un examen médico: es hasta dónde se enseña.
/// Fuente: las láminas I, II y V de 38 CFR 4.71 y 4.71a (rangos normales de movimiento, dominio público,
/// https://www.law.cornell.edu/cfr/text/38/4.71a). La cadera hacia atrás, de la tabla de los CDC para hombres de 20 a 44 años
/// (https://archive.cdc.gov/www_cdc_gov/ncbddd/jointrom/index.html).
enum CuerpoAngulo: String, CaseIterable {
    case columnaAdelante, columnaDeLado, cuelloAdelante
    case hombroDerechoAfuera, hombroIzquierdoAfuera, hombroDerechoAdelante, hombroIzquierdoAdelante, codoDerecho, codoIzquierdo
    /// La muñeca: hacia la palma (+) o hacia el dorso (-), y hacia el meñique (+) o hacia el pulgar (-).
    case munecaPalma, munecaDeLado
    case caderaAdelante, caderaAfuera, rodilla, tobillo

    var tope: ClosedRange<Double> {
        switch self {
        case .columnaAdelante: return -30...90
        case .columnaDeLado: return -30...30
        case .cuelloAdelante: return -45...45
        case .hombroDerechoAfuera, .hombroIzquierdoAfuera, .hombroDerechoAdelante, .hombroIzquierdoAdelante: return 0...180
        case .codoDerecho, .codoIzquierdo: return 0...145
        case .munecaPalma: return -70...80
        case .munecaDeLado: return -20...45
        case .caderaAdelante: return -17...125
        case .caderaAfuera: return 0...45
        case .rodilla: return 0...140
        case .tobillo: return -45...20
        }
    }
}

struct CuerpoCuadro {
    var angulos: [CuerpoAngulo: Double]
    /// Hacia dónde apunta cada hueso, en el mundo. Aquí se ven los saltos.
    var segmentos: [String: SIMD3<Double>]
    /// Hacia dónde apunta la coronilla.
    var cabeza: SIMD3<Double>
    /// Lo que está plantado en el piso en este cuadro, en metros. Un pie en el aire no se pone.
    var apoyados: [String: SIMD3<Double>]
}

enum RevisaCuerpo {
    /// Al moverse una persona, la cabeza se inclina como mucho 20 grados y gira a menos de 140 por segundo (Pozzo, Berthoz y
    /// Lefort, 1990, doi 10.1007/bf00230842).
    static let cabezaQuieta = 20.0, cabezaRapida = 140.0
    /// Propios y orientativos: más rápido que esto (grados por segundo) ya no es un ejercicio guiado; y si la velocidad cambia
    /// más que esto de un cuadro al otro, se ve como un tirón.
    static let rapido = 300.0, tiron = 40.0
    /// Lo que se puede mover un pie plantado (m): nada que se note.
    static let resbala = 0.003

    /// Los grados entre dos direcciones.
    static func entre(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        acos(min(1, max(-1, (a * b).sum() / (largo(a) * largo(b))))) * 180 / .pi
    }

    /// Una vuelta entera, sin repetir el primer cuadro al final. Vacío: todo bien.
    static func fallas(_ c: [CuerpoCuadro], porSegundo f: Double) -> [String] {
        guard c.count > 2, let uno = c.first else { return ["no hay movimiento que revisar"] }
        var r: [String] = []
        for a in CuerpoAngulo.allCases {
            let v = c.compactMap { $0.angulos[a] }
            func pasa(_ x: Double) -> Double { x.isFinite ? max(a.tope.lowerBound - x, x - a.tope.upperBound) : .infinity }
            guard let peor = v.max(by: { pasa($0) < pasa($1) }), pasa(peor) > 1e-6 else { continue }
            r.append("\(a.rawValue) llega a \(redondo(peor)) y su tope es de \(Int(a.tope.lowerBound)) a \(Int(a.tope.upperBound))")
        }
        for s in huesos(uno) {
            guard let g = giros(c, s, f) else { r.append("\(s) no está en todos los cuadros"); continue }
            let v = g.map(largo), t = tirones(g)
            // El último paso es el del final al principio.
            let tope = s == "cabeza" ? cabezaRapida : rapido
            if !(v.dropLast().max()! <= tope) { r.append("\(s) salta: \(redondo(v.dropLast().max()!)) grados por segundo") }
            else if !(t.dropLast(2).max()! <= tiron) { r.append("\(s) da un tirón") }
            if !(v.last! <= tope && t.suffix(2).max()! <= tiron) { r.append("\(s) no cierra: del final al principio hay \(redondo(v.last! / f)) grados") }
        }
        for (p, d) in deslices(c).sorted(by: { $0.key < $1.key }) where !(d <= resbala) { r.append("\(p) resbala \(Int((d * 1000).rounded())) mm") }
        return r
    }

    /// Las cifras de una vuelta, para verlas en la prueba.
    static func resumen(_ c: [CuerpoCuadro], porSegundo f: Double) -> String {
        let v = (c.first.map(huesos) ?? []).compactMap { giros(c, $0, f) }
        return "lo más rápido \(Int((v.compactMap { $0.map(largo).max() }.max() ?? 0).rounded()))°/s, tirón \(redondo(v.compactMap { tirones($0).max() }.max() ?? 0))°/s, pies \(redondo((deslices(c).values.max() ?? 0) * 1000)) mm"
    }

    /// Cuánto se inclina la cabeza de donde empezó.
    static func cabecea(_ c: [CuerpoCuadro]) -> Double { c.map { entre($0.cabeza, c[0].cabeza) }.max() ?? .infinity }

    /// En qué segundo va más rápido un hueso: así se ve quién sigue a quién.
    static func pico(_ c: [CuerpoCuadro], _ s: String, porSegundo f: Double) -> Double {
        guard let v = giros(c, s, f)?.dropLast().map(largo), let m = v.max(), let i = v.firstIndex(of: m) else { return .nan }
        return Double(i) / f
    }

    /// Al caminar a paso normal o rápido, el torso gira al revés que la pelvis (Lamoth, Beek y Meijer, 2002, doi
    /// 10.1016/s0966-6362(01)00146-1). Recibe el giro de cada uno, en grados, a lo largo de una zancada.
    static func contrarrota(pelvis p: [Double], torso t: [Double]) -> Bool {
        guard p.count == t.count, p.count > 2 else { return false }
        let mp = p.reduce(0, +) / Double(p.count), mt = t.reduce(0, +) / Double(t.count)
        return zip(p, t).reduce(0) { $0 + ($1.0 - mp) * ($1.1 - mt) } < 0
    }

    /// Los huesos que se miran: los que trae el cuadro y siempre la cabeza.
    private static func huesos(_ q: CuerpoCuadro) -> [String] { Set(q.segmentos.keys).union(["cabeza"]).sorted() }
    /// Cómo gira un hueso de un cuadro al siguiente: el eje, con largo en grados por segundo. El último, del final al principio.
    private static func giros(_ c: [CuerpoCuadro], _ s: String, _ f: Double) -> [SIMD3<Double>]? {
        let d = c.compactMap { s == "cabeza" ? $0.cabeza : $0.segmentos[s] }
        guard d.count == c.count else { return nil }
        return d.indices.map { i in
            let a = d[i], b = d[(i + 1) % d.count], g = entre(a, b) * f
            let eje = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x), l = largo(eje)
            return l > 0 ? eje * (g / l) : SIMD3(g, 0, 0)
        }
    }
    /// Cuánto cambia ese giro de un cuadro al otro, también de sentido.
    private static func tirones(_ g: [SIMD3<Double>]) -> [Double] { g.indices.map { largo(g[($0 + 1) % g.count] - g[$0]) } }
    private static func largo(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }

    /// Lo más que se aleja cada pie de donde pisó, mientras sigue pisando.
    private static func deslices(_ c: [CuerpoCuadro]) -> [String: Double] {
        var donde: [String: SIMD3<Double>] = [:], peor: [String: Double] = [:]
        for q in c {
            donde = donde.filter { q.apoyados[$0.key] != nil }
            for (p, v) in q.apoyados {
                let d = v - (donde[p] ?? v)
                donde[p] = donde[p] ?? v
                peor[p] = max(peor[p] ?? 0, largo(d))
            }
        }
        return peor
    }
    private static func redondo(_ v: Double) -> Double { v.isFinite ? (v * 10).rounded() / 10 : v }
}
