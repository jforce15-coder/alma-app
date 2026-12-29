import Foundation

/// Cuándo «Mejorar» (dos toques con un cuadro de texto activo) no manda nada al Hub, y qué se le dice a Juan. El texto no se
/// tapa ni se recorta: o va entero o no va. Sin iOS: se prueba sola (Pruebas/Llaves).
enum MejoraCampoReglas {
    static let fraseLlave = "Aquí hay una llave. No la envié."
    static let fraseSinComprobar = "No pude revisar la página. No envié nada; prueba otra vez."

    /// `ahora`: lo que contestó el detector en este momento (nil: no contestó). `deAlma`: el inicio de Alma, sin página de afuera.
    static func noEnvia(etiqueta: String, texto: String, ahora: NavegadorReglas.Senales?, deAlma: Bool) -> String? {
        if ahora?.llave == true || LlavesReglas.hay(etiqueta + ": " + texto) { return fraseLlave }
        return ahora == nil && !deAlma ? fraseSinComprobar : nil
    }
}
