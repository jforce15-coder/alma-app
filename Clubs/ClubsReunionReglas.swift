import Foundation

/// LA REUNIÓN DEL GRUPO (Juan, 16-dic-2026: «si se define una reunión… con el Mapa, que nos guíe… y la hora para agregarla a
/// nuestro calendario»). La tarjeta sale cuando hay una reunión acordada y se va 2 horas después de su hora. Cascarón de T1:
/// cuándo sale y la zona de fábrica (la del calendario de Alma). T6 le pone el texto de la tarjeta y el evento. Lógica pura:
/// Pruebas/ClubsReunion.
enum ClubsReunionReglas {
    /// La zona de la hora cuando el grupo no dice otra (la del calendario de Alma).
    static let zonaDeFabrica = "Europe/Madrid"
    /// La tarjeta se va este tiempo después de la hora de la reunión (segundos).
    static let seVaTras: TimeInterval = 2 * 3600

    /// ¿Sale la tarjeta ahora?
    static func sale(_ r: ClubsReunion?, ahora: Date) -> Bool {
        guard let r else { return false }
        return ahora.timeIntervalSince(r.cuando) < seVaTras
    }
}
