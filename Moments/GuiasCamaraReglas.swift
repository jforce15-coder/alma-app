import Foundation

/// **Guías de cámara** (Juan, 18-dic-2026: «Moments se debe sentir como una herramienta cinematográfica… Permite poner grid
/// en pantalla y algunos indicadores de cámaras profesionales que puedan ser útiles»). Lo que se dibuja encima del visor para
/// grabar como profesional: la cuadrícula (tercios o el marco de cine 2,39), el nivel, los datos de la cámara (cuadros por
/// segundo, obturación, ISO y temperatura) y el histograma. Nunca llegan al archivo. Lógica pura, sin iOS: se prueba sola en
/// Pruebas/GuiasCamara (testflight.yml, «Probar las guías de la cámara»). La usa GuiasCamara.swift (la vista) y
/// CamaraEnVivo.swift (los datos y el histograma). Se guardan en el teléfono (`clave`), nada sale de él.
enum GuiasCamaraReglas {

    /// La cuadrícula del visor.
    enum Cuadricula: String, Codable, CaseIterable {
        case nada, tercios
        /// El marco de cine 2,39:1 (franjas oscuras) con los tercios adentro.
        case cine

        var nombre: String {
            switch self {
            case .nada: return "Sin cuadrícula"
            case .tercios: return "Tercios"
            case .cine: return "Cine 2,39"
            }
        }
    }

    /// Lo que está encendido. De fábrica: tercios, nivel y datos; el histograma apagado; la Guía de la toma encendida (solo se
    /// dibuja en Moments; GuiaTomaReglas).
    struct Guias: Codable, Equatable {
        var cuadricula: Cuadricula = .tercios
        var nivel = true
        var datos = true
        var histograma = false
        var toma = true
    }

    /// Dónde se guardan (UserDefaults, con @AppStorage).
    static let clave = "camara.guias"

    static func leer(_ d: Data?) -> Guias {
        guard let d, !d.isEmpty, let g = try? JSONDecoder().decode(Guias.self, from: d) else { return Guias() }
        return g
    }

    static func guardar(_ g: Guias) -> Data { (try? JSONEncoder().encode(g)) ?? Data() }

    // MARK: - La cuadrícula

    /// Las líneas de los tercios, de 0 a 1 en cada dirección.
    static func lineasTercios() -> [Double] { [1.0 / 3, 2.0 / 3] }

    /// La proporción del cine (2,39:1).
    static let proporcionCine = 2.39

    /// Las franjas del marco de cine: lo que se tapa arriba y abajo (en puntos) para que lo de adentro quede en 2,39:1 a lo
    /// ancho. En vertical (más alto que ancho) el marco va igual de lado a lado: la franja de adentro mide ancho / 2,39.
    static func marcoCine(ancho: Double, alto: Double) -> (arriba: Double, abajo: Double) {
        guard ancho > 0, alto > 0 else { return (0, 0) }
        let dentro = min(alto, ancho / proporcionCine)
        let franja = max(0, (alto - dentro) / 2)
        return (franja, franja)
    }

    // MARK: - El nivel

    /// Desde aquí se considera nivelado (en grados).
    static let toleranciaNivel = 1.0

    /// El ángulo respecto del horizonte más cercano (de −45 a 45: sirve vertical y horizontal) y si está nivelado.
    static func nivel(gradosGiro: Double) -> (angulo: Double, nivelado: Bool) {
        guard gradosGiro.isFinite else { return (0, false) }
        var a = gradosGiro.truncatingRemainder(dividingBy: 90)
        if a > 45 { a -= 90 } else if a < -45 { a += 90 }
        return (a, abs(a) <= toleranciaNivel)
    }

    // MARK: - Los datos

    /// La obturación como en las cámaras: «1/240», «1/120», «1/30»; más de medio segundo, en segundos («1 s»).
    static func obturacion(_ seg: Double) -> String {
        guard seg > 0, seg.isFinite else { return "—" }
        if seg >= 0.5 { return "\(Int(seg.rounded())) s" }
        return "1/\(Int((1 / seg).rounded()))"
    }

    /// La temperatura de color redondeada a 100: «4300K».
    static func kelvin(_ k: Double) -> String {
        guard k > 0, k.isFinite else { return "—" }
        return "\(Int((k / 100).rounded()) * 100)K"
    }

    /// La línea de datos del visor: «240 CUADROS/S · 1/240 · ISO 800 · 4300K» (sin temperatura si no se sabe).
    static func datos(fps: Double, exposicion: Double, iso: Double, kelvin k: Double?) -> String {
        var partes = ["\(Int(fps.rounded())) CUADROS/S", obturacion(exposicion), "ISO \(Int(iso.rounded()))"]
        if let k, k > 0 { partes.append(kelvin(k)) }
        return partes.joined(separator: " · ")
    }

    // MARK: - El histograma

    /// El histograma del brillo (un byte por punto, `fila` bytes por línea), mirando un punto de cada `paso`. Normalizado a
    /// 0…1: la barra más alta vale 1. Vacío si no se puede leer.
    static func histograma(_ bytes: UnsafeRawBufferPointer, ancho: Int, alto: Int, fila: Int, barras: Int = 32, paso: Int = 8) -> [Double] {
        guard barras > 0, ancho > 0, alto > 0, fila >= ancho, bytes.count >= fila * (alto - 1) + ancho else { return [] }
        var cuenta = [Int](repeating: 0, count: barras)
        let p = max(1, paso)
        var y = p / 2
        while y < alto {
            let base = y * fila
            var x = p / 2
            while x < ancho {
                cuenta[min(barras - 1, Int(bytes[base + x]) * barras / 256)] += 1
                x += p
            }
            y += p
        }
        guard let mx = cuenta.max(), mx > 0 else { return [Double](repeating: 0, count: barras) }
        return cuenta.map { Double($0) / Double(mx) }
    }
}

/// Lo guardado se lee aunque le falte un campo (uno que llegó después, como `toma`): lo que falta queda de fábrica y lo que
/// Juan eligió se conserva. Va en una extensión para no perder el init por miembros.
extension GuiasCamaraReglas.Guias {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let f = Self()
        cuadricula = (try? c.decodeIfPresent(GuiasCamaraReglas.Cuadricula.self, forKey: .cuadricula)) ?? f.cuadricula
        nivel = (try? c.decodeIfPresent(Bool.self, forKey: .nivel)) ?? f.nivel
        datos = (try? c.decodeIfPresent(Bool.self, forKey: .datos)) ?? f.datos
        histograma = (try? c.decodeIfPresent(Bool.self, forKey: .histograma)) ?? f.histograma
        toma = (try? c.decodeIfPresent(Bool.self, forKey: .toma)) ?? f.toma
    }
}
