import Foundation

/// Las esperas fijas de las pestañas de Los 4, sin tiempo de sobra: si la página ya está lista, se sigue antes. No toca el
/// tope por sitio (NavegadorReglas.Tope) ni el azar de la pausa. Prueba: Pruebas/Esperas.
enum EsperasReglas {
    /// Lo que falta de la pausa antes de actuar. La pausa (NavegadorReglas.pausa) separa una acción de la siguiente: cuenta
    /// desde la última acción en esa pestaña, y lo que el agente tardó en pensar ya es parte de ella. Dos acciones nunca
    /// quedan más juntas que la pausa. Sin una acción anterior (o con el reloj movido), la pausa entera.
    static func falta(_ pausa: TimeInterval, desde ultima: Date?, ahora: Date) -> TimeInterval {
        guard let ultima else { return pausa }
        let paso = ahora.timeIntervalSince(ultima)
        return paso < 0 ? pausa : max(0, pausa - paso)
    }

    /// Después de tocar se mira desde aquí, aunque el mínimo sea 1 s.
    static let primeraMirada: TimeInterval = 0.4

    /// ¿Se puede leer antes del mínimo? Solo si se vio la reacción completa: después del toque terminó una petición, la
    /// página cambió con lo que llegó, y ya está armada y quieta. Si no (no reaccionó, o cambió sin bajar nada: puede
    /// venir algo en camino), se espera el mínimo de siempre.
    static func yaReacciono(_ m: NavegadorReglas.Medida, pasado: TimeInterval) -> Bool {
        let ms = pasado * 1000
        return m.estado == "complete" && m.red < ms && m.dom < ms && m.dom <= m.red
            && NavegadorReglas.lista(m, pasado: pasado, tope: .infinity) == .lista
    }

    /// Cuánto falta para volver a mirar: cada 0,2 s, sin pasarse del mínimo (nunca más tarde que antes).
    static func otraMirada(pasado: TimeInterval, minimo: TimeInterval) -> TimeInterval {
        pasado < minimo ? min(0.2, max(0.02, minimo - pasado)) : 0.2
    }
}
