import CoreGraphics

/// La franja invisible del inicio: deslizar hacia abajo desde arriba trae la barra para escribir una dirección.
/// Vive en la zona de la hora (la barra de estado), nunca encima de los botones de arriba de la página (Pendientes,
/// Notificaciones, Archivos, Navegador, Ajustes). La página los pone en top = max(14, arriba + 6) y su zona de toque empieza
/// 2 pt antes (alma/inicio.html, js/sa-nav.js del Hub). Antes la franja iba debajo de la hora y tapaba la mitad de arriba de
/// esos botones: el toque se perdía (Juan, 3-dic-2026: «esa sección es difícil de presionar»).
/// Lógica pura: la prueba Pruebas/FranjaArriba.
enum FranjaReglas {
    /// Dónde empieza (desde el borde de la pantalla) la zona de toque de los botones de arriba de la página.
    static func botonesDesde(arriba: CGFloat) -> CGFloat { max(14, arriba + 6) - 2 }

    /// Alto de la franja, medido desde el borde de la pantalla: toda la zona de la hora, con 4 pt de aire antes de los botones.
    static func alto(arriba: CGFloat) -> CGFloat { max(0, min(max(arriba, 20), botonesDesde(arriba: arriba) - 4)) }
}
