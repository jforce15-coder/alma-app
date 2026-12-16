import Foundation

/// QUÉ SUENA Y EN QUÉ ORDEN (Juan, 16-dic-2026: «quiero escuchar o quiero los últimos 10»; al entrar, lo nuevo primero).
/// Cascarón de T1: lo nuevo en orden y las Últimas 10. T4 le pone dónde seguir, lo oído y el respeto a la llamada (la
/// Ventanilla). Lógica pura: Pruebas/ClubsCola.
enum ClubsColaReglas {
    /// Cuántas suenan con «Últimas 10».
    static let ultimas = 10

    /// Lo que no has oído, de lo más viejo a lo más nuevo (así se escucha en orden).
    static func nuevas(_ notas: [ClubsNota]) -> [ClubsNota] {
        notas.filter { !$0.vista }.sorted { $0.creada < $1.creada }
    }

    /// Las últimas diez (o las que haya), de la décima más reciente a la última.
    static func ultimasDiez(_ notas: [ClubsNota]) -> [ClubsNota] {
        Array(notas.sorted { $0.creada < $1.creada }.suffix(ultimas))
    }
}
