import Foundation

/// EL CENTRO DEL GRUPO PRIVADO (Juan, 16-dic-2026; banco v2): el círculo grande con el brillo y la reacción de la roca. En
/// silencio dice cuántas notas nuevas hay; mientras suena una, muestra a quien habla con su nombre (T4). La reacción usa la
/// cuenta de la roca del Núcleo común (RocaPulso, RocaBrillo): nunca otra roca (T2). Cascarón de T1: lo que dice en silencio.
/// Lógica pura: Pruebas/ClubsCentro.
enum ClubsCentroReglas {
    /// Lo que dice el centro en silencio: «1 nueva», «5 nuevas» o «Al día».
    static func etiqueta(nuevas: Int) -> String {
        if nuevas <= 0 { return "Al día" }
        return nuevas == 1 ? "1 nueva" : "\(nuevas) nuevas"
    }
}
