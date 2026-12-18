import Foundation

/// Mandado de transporte, «llévame a casa» (Juan, 18-dic-2026; Hub Decisión 110, apps-script/transporte.js y
/// js/alma-transporte.js): en la llamada del inicio Alma pregunta el medio con opciones tocables; con Uber la app abre Uber
/// con la ruta lista (Uber sin API: Juan confirma en Uber y Alma no paga) y la página del inicio muestra la Pantalla del
/// transporte con lo-fi mientras espera. Los demás medios van por la Guía de camino.
/// · recogido: la velocidad del GPS pasa de 4 m/s durante 20 s (al menos 4 muestras) o Juan toca el botón.
/// · llegaste: a menos de 120 m del destino y a menos de 2 m/s. Nunca inventado.
/// Lógica pura, sin UIKit (TransporteEnCurso.swift solo la usa), con sus pruebas en Pruebas/Transporte.
enum TransporteReglas {
    /// La herramienta de cliente de la voz (Hub apps-script/voz.js).
    static let herramienta = "pedir_transporte"
    /// La función de la página del inicio (js/alma-transporte.js).
    static let funcionPagina = "AlmaTransporte.evento"
    /// Los medios que entiende la herramienta. Solo uber lo atiende el transporte; los demás, la Guía de camino.
    static let medios: Set<String> = ["uber", "carro", "caminando", "bici", "bus"]
    /// Recogido: velocidad, ventana y muestras.
    static let velocidadRecogido = 4.0
    static let ventana: TimeInterval = 20
    static let muestrasMinimas = 4
    /// Llegaste: distancia y velocidad.
    static let radioLlegada = 120.0
    static let velocidadLlegada = 2.0
    /// En camino con Juan: cada cuánto se recalcula el fin.
    static let recalcularCada: TimeInterval = 30
    /// Después de «llegaste», cuánto se queda la pantalla antes de cerrarse.
    static let cerrarTras: TimeInterval = 6
    /// El volumen del lo-fi de la espera y su fundido.
    static let volumen: Float = 0.35
    static let fundido: TimeInterval = 1

    enum Fase: String, Codable {
        case pedido, enCamino = "en_camino", contigo, llegaste
        var texto: String { rawValue }
    }

    struct Transporte: Codable, Equatable {
        var medio: String
        var destinoNombre: String
        var finLat: Double
        var finLng: Double
        var minutosViaje: Int
        var fase: Fase
        var fin: Date?
        var totalS: Int
        var empezo: String
        var musica: Bool
        /// Distancia en línea recta al destino cuando empezó «contigo» (para recalcular el fin).
        var distanciaContigo: Double?
    }

    // MARK: - Lo que pide Alma

    /// El medio dicho, en minúsculas y sin espacios. nil: no dijo medio (se muestran las opciones) o no se entiende.
    static func medio(_ p: [String: Any]) -> String? {
        guard let m = (p["medio"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !m.isEmpty else { return nil }
        if m == "a pie" || m == "caminar" { return "caminando" }
        return medios.contains(m) ? m : nil
    }

    /// Los minutos que dijo Juan (número o texto).
    static func minutos(_ p: [String: Any]) -> Int? {
        if let n = p["minutos"] as? NSNumber { return n.intValue }
        if let s = p["minutos"] as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    /// guardar_casa: sí o no (booleano o texto).
    static func guardarCasa(_ p: [String: Any]) -> Bool {
        if let b = p["guardar_casa"] as? Bool { return b }
        if let s = p["guardar_casa"] as? String { return ["true", "si", "sí", "1"].contains(s.lowercased()) }
        return false
    }

    /// El evento que pide las opciones a la página (AlmaVoz.evento).
    static func eventoOpciones(destino: String) -> [String: Any] { ["tipo": "transporte", "que": "opciones", "destino": destino] }

    // MARK: - Las cuentas

    /// Juan dijo en cuántos minutos llega el Uber: el fin de la espera (1 a 60 min).
    static func llegaEn(minutos: Int, ahora: Date) -> (fin: Date, totalS: Int) {
        let m = max(1, min(60, minutos))
        return (ahora.addingTimeInterval(Double(m) * 60), m * 60)
    }

    /// ¿Ya lo recogieron? Las velocidades (m/s) de los últimos 20 s: al menos 4 muestras y todas sobre 4 m/s. `cubre`: cuántos
    /// segundos abarcan las muestras (de la más vieja a ahora); tiene que ser casi toda la ventana (15 s), así 4 lecturas
    /// seguidas en 3 s no cuentan como 20 s.
    static func recogido(_ velocidades: [Double], cubre: TimeInterval = ventana) -> Bool {
        velocidades.count >= muestrasMinimas && cubre >= ventana * 0.75 && velocidades.allSatisfy { $0 > velocidadRecogido }
    }

    /// ¿Llegó? Cerca del destino y casi quieto.
    static func llego(distancia: Double, velocidad: Double) -> Bool {
        distancia >= 0 && distancia < radioLlegada && velocidad >= 0 && velocidad < velocidadLlegada
    }

    /// El fin previsto en camino: los minutos del viaje en proporción a lo que falta (en línea recta). Si faltan más de 300 m,
    /// nunca menos de 60 s.
    static func finContigo(minutosViaje: Int, restante: Double, total: Double, ahora: Date) -> Date {
        let parte = total > 0 ? max(0, min(1, restante / total)) : 1
        var s = Double(max(1, minutosViaje)) * 60 * parte
        if restante > 300 { s = max(60, s) }
        return ahora.addingTimeInterval(s)
    }

    /// Distancia en metros entre dos puntos (haversine).
    static func distancia(_ lat1: Double, _ lng1: Double, _ lat2: Double, _ lng2: Double) -> Double {
        let r = 6_371_000.0, rad = Double.pi / 180
        let dLat = (lat2 - lat1) * rad, dLng = (lng2 - lng1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * rad) * cos(lat2 * rad) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }

    /// Deja solo las muestras de la ventana (los últimos 20 s).
    static func enVentana(_ m: [(Date, Double)], ahora: Date) -> [(Date, Double)] {
        m.filter { ahora.timeIntervalSince($0.0) <= ventana }
    }

    /// ¿Suena el lo-fi? Activo antes de llegar, con la música encendida, sin llamada y con la música de espera de la app.
    static func suena(_ t: Transporte?, enLlamada: Bool, musicaApp: Bool) -> Bool {
        guard let t, musicaApp, t.musica, !enLlamada else { return false }
        return t.fase != .llegaste
    }

    // MARK: - Para la página

    /// El estado con las claves de la página (js/alma-transporte.js). Sin transporte: { activo: false } (cierra todo).
    static func estado(_ t: Transporte?) -> [String: Any] {
        guard let t else { return ["activo": false] }
        var e: [String: Any] = ["activo": true, "medio": t.medio, "destino_nombre": t.destinoNombre, "fase": t.fase.texto,
                                "total_s": t.totalS, "musica": t.musica, "empezo": t.empezo]
        if let f = t.fin { e["fin"] = Int(f.timeIntervalSince1970.rounded()) }
        return e
    }

    /// La notificación corta cuando cambia la fase con la app en segundo plano (nil: no se avisa).
    static func aviso(_ t: Transporte, ahora: Date) -> String? {
        switch t.fase {
        case .contigo:
            let min = t.fin.map { max(1, Int(($0.timeIntervalSince(ahora) / 60).rounded())) } ?? t.minutosViaje
            return "Te recogió: llegas en \(min) min"
        case .llegaste: return "Llegaste a " + t.destinoNombre
        default: return nil
        }
    }
}
