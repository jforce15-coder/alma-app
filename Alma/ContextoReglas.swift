import Foundation

/// El Contexto del momento para Alma guía (Hub js/alma-guia.js; Juan, 14-dic-2026 eligió la C; Decisión 121 del Hub).
/// Reglas puras (solo Foundation): de la actividad que da CoreMotion al contexto que la página entiende.
/// casa · caminando · bici · ruta · parado · creando · sin. No sale del iPhone: solo va a la página del inicio.
/// Lo prueba Pruebas/Contexto/main.swift (testflight.yml, «Probar el contexto del momento»).
enum ContextoReglas {
    enum Actividad: String { case quieto, caminando, corriendo, bici, carro, desconocido }
    enum Contexto: String { case casa, caminando, bici, ruta, parado, creando, sin }

    /// Parado: quieto hasta 3 min después de bici o carro.
    static let paradoDura: TimeInterval = 180
    /// En casa: quieto 10 min o más.
    static let casaDesde: TimeInterval = 600
    /// Creando: cerró la Cámara hace menos de 15 min.
    static let creandoDura: TimeInterval = 900
    static let funcionPagina = "AlmaGuia.contexto"
    static let llaveCamara = "contexto_ultima_camara"

    /// confianza: 0 baja · 1 media · 2 alta (CMMotionActivityConfidence). Prioridad: carro > bici > corriendo > caminando > quieto.
    static func actividad(estacionario: Bool, caminando: Bool, corriendo: Bool, bici: Bool, carro: Bool, confianza: Int) -> Actividad {
        if confianza <= 0 { return .desconocido }
        if carro { return .carro }
        if bici { return .bici }
        if corriendo { return .corriendo }
        if caminando { return .caminando }
        if estacionario { return .quieto }
        return .desconocido
    }

    /// desde: cuándo empezó la actividad actual; anterior: la que hubo antes.
    static func contexto(actual: Actividad, desde: Date, anterior: Actividad?, ultimaCamara: Date?, ahora: Date) -> Contexto {
        if let c = ultimaCamara, ahora.timeIntervalSince(c) >= 0, ahora.timeIntervalSince(c) <= creandoDura { return .creando }
        switch actual {
        case .caminando, .corriendo: return .caminando
        case .bici: return .bici
        case .carro: return .ruta
        case .quieto:
            let quieto = ahora.timeIntervalSince(desde)
            if let a = anterior, a == .bici || a == .carro, quieto <= paradoDura { return .parado }
            if quieto >= casaDesde { return .casa }
            return .sin
        case .desconocido: return .sin
        }
    }

    static func paraPagina(_ c: Contexto, disponible: Bool) -> [String: Any] {
        ["contexto": c.rawValue, "disponible": disponible]
    }
}
