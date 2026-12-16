import Foundation

/// LAS TRES ÓRBITAS (Juan, 16-dic-2026; banco v2): las personas alrededor del centro, con círculos más chicos hacia afuera.
/// La 1ª son las últimas 5 que hablaron; la 2ª, las 6 siguientes; la 3ª, el resto; una persona nueva entra a la 1ª por un
/// tiempo (supuesto S3 del spec: 48 horas o hasta que hablen 5 personas más). Cascarón de T1: los números; T2 pone el orden y
/// el lugar de cada uno (sin cruces). Lógica pura: Pruebas/ClubsOrbitas.
enum ClubsOrbitasReglas {
    /// Cuántas caben en la 1ª y en la 2ª órbita; el resto va a la 3ª.
    static let capacidad = [5, 6]
    /// Cuántas órbitas hay.
    static let orbitas = 3
    /// Una persona nueva se queda en la 1ª este tiempo (horas)…
    static let nuevoHoras: Double = 48
    /// …o hasta que hablen tantas personas más, lo que pase primero.
    static let nuevoTrasPersonas = 5
    /// La 2ª y la 3ª se ordenan por las notas de estos últimos días.
    static let diasActividad: Double = 14

    /// En qué órbita (1, 2 o 3) cae el lugar `i` (0 = quien habló más recién), sin contar a los nuevos.
    static func orbita(lugar i: Int) -> Int {
        if i < capacidad[0] { return 1 }
        if i < capacidad[0] + capacidad[1] { return 2 }
        return 3
    }
}
