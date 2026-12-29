import Foundation

/// El giro de la Cámara en vivo (Juan, 14-dic-2026: «hubo un crash en la app, sobre todo porque estaba poniendo la cámara de
/// horizontal a vertical»). Lógica pura, sin iOS: se prueba sola en Pruebas/CamaraGiro (testflight.yml, «Probar el giro de la
/// Cámara»). La usa CamaraEnVivo.swift.
/// Lo que pasaba: al girar, el acomodo cambia (vertical B · Perillas al pulgar ↔ horizontal A · Placa clásica) y SwiftUI rehacía
/// el visor. Cada visor nuevo hacía otra capa de imagen en vivo, la colgaba de la misma sesión de cámara mientras la vieja
/// seguía colgada, armaba al instante otro coordinador de giro (RotationCoordinator) sobre una capa que todavía no estaba en
/// pantalla ni tenía conexión, y después la capa vieja soltaba la sesión. Ahora la capa es UNA sola mientras la cámara vive
/// (CamaraEnVivo.previa): girar solo la cambia de lugar, y el coordinador se rehace únicamente si cambia el lente.
enum CamaraGiroReglas {

    /// ¿Rehacer el coordinador de giro? Solo si no hay uno, o si cambió el lente (otro dispositivo, p. ej. el Moment con el
    /// lente normal solo), y siempre que la capa ya tenga su conexión con la sesión. Nunca porque cambió el acomodo.
    static func rehacerGiro(lenteAntes: String?, lenteAhora: String?, hayCoordinador: Bool, capaConectada: Bool) -> Bool {
        guard let ahora = lenteAhora, capaConectada else { return false }
        return !hayCoordinador || lenteAntes != ahora
    }

    /// El ángulo que se le pone a una conexión (la imagen en vivo, la foto o el video): finito, entre 0 y 360, en el múltiplo
    /// de 90 más cercano (lo único que aceptan). nil si no sirve (y entonces no se toca la conexión).
    static func angulo(_ a: Double) -> Double? {
        guard a.isFinite else { return nil }
        let r = (a / 90).rounded() * 90
        let m = r.truncatingRemainder(dividingBy: 360)
        return m < 0 ? m + 360 : (m == 0 ? 0 : m)
    }

    /// El ángulo para tomar la foto o grabar: el que dice el coordinador; sin coordinador, vertical (90).
    static func anguloCaptura(_ coordinador: Double?) -> Double { coordinador.flatMap(angulo) ?? 90 }

    /// ¿La medida que da SwiftUI sirve para elegir el acomodo? Durante el giro puede llegar 0 × 0 (o algo no finito) por un
    /// cuadro: entonces se queda el acomodo de antes y el visor no salta.
    static func medidaValida(ancho: Double, alto: Double) -> Bool {
        ancho.isFinite && alto.isFinite && ancho > 1 && alto > 1
    }

    /// Horizontal (A · Placa clásica) o vertical (B · Perillas al pulgar); con una medida que no sirve, el de antes.
    static func horizontal(ancho: Double, alto: Double, antes: Bool) -> Bool {
        medidaValida(ancho: ancho, alto: alto) ? ancho > alto : antes
    }

    /// Una medida para .frame: nunca negativa ni infinita (al girar, «alto − 8» puede quedar bajo cero por un cuadro).
    static func medida(_ x: Double) -> Double { x.isFinite ? max(0, x) : 0 }
}
