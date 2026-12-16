import Foundation

/// LOS MOMENTS EN EL GRUPO (Juan, 16-dic-2026: «cada persona debería tener… un circulito con sus moments… su historia
/// vigente… se ve quién subió y quién no»). Supuesto S4 del spec: vigentes son los de las últimas 24 horas; con anillo si hay
/// alguno que no viste; sin circulito si no compartió ninguno. Mirarlos no corta la nota que suena (T5). Cascarón de T1: los
/// vigentes de una persona y si llevan anillo. Lógica pura: Pruebas/ClubsMomentsGrupo.
enum ClubsMomentsGrupoReglas {
    /// Cuánto dura un Moment vigente en el grupo (segundos).
    static let vigencia: TimeInterval = 24 * 3600

    /// Los Moments vigentes de una persona, del más viejo al más nuevo.
    static func vigentes(_ moments: [ClubsMoment], de persona: String, ahora: Date) -> [ClubsMoment] {
        moments.filter { $0.de == persona && ahora.timeIntervalSince($0.creado) < vigencia && $0.creado <= ahora }
            .sorted { $0.creado < $1.creado }
    }

    /// ¿Su circulito lleva anillo? (hay uno vigente que no viste).
    static func anillo(_ moments: [ClubsMoment], de persona: String, ahora: Date) -> Bool {
        vigentes(moments, de: persona, ahora: ahora).contains { !$0.visto }
    }
}
