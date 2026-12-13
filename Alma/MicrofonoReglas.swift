import Foundation

/// El micrófono, la cámara y el sensor de movimiento de las páginas (Juan, 12-dic-2026: «las pruebas dicen que no tienen
/// acceso al micrófono, y Música tampoco»; Hub js/sa-microfono.js). WebKit le pregunta a la app con el origen de la página de
/// arriba y el marco que lo pide. Antes se decidía solo con el de arriba: un iframe de afuera dentro de una página de Spacio AM
/// se llevaba el micrófono sin preguntar. Ahora:
///   · arriba Spacio AM y el marco también → se da sin preguntar (ya lo autorizaste para la app);
///   · arriba Spacio AM y el marco de afuera u opaco (un banco de prueba, un anuncio) → no; el banco oye por el puente del
///     micrófono del Hub (SAMicrofono.servir), que abre el micrófono en la página de arriba y le pasa el sonido;
///   · arriba otro sitio → se pregunta, como en Safari.
/// Lógica pura: la prueba Pruebas/Microfono (testflight.yml, «Probar el micrófono de las páginas»).
enum MicrofonoReglas {
    enum Decision: Equatable { case dar, negar, preguntar }

    static func decidir(arriba: String?, marco: String?) -> Decision {
        guard NavegadorReglas.esDeSpacio(arriba) else { return .preguntar }
        return NavegadorReglas.esDeSpacio(marco) ? .dar : .negar
    }
}
