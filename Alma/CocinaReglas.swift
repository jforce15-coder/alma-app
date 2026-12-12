import Foundation

/// Alma se queda en la Cocina (Juan, 12-dic-2026; Hub js/alma-cocina.js, specs/2026-12-12-cocina-alma-se-queda):
/// «Alma debería quedarse ahí, siempre disponible… sobre lo que está viendo en pantalla o sobre lo que están hablando de la
/// cocina. Si el usuario le hace un cambio de tema, entonces te vas a la pantalla de inicio nuevamente. Y si vuelves a
/// preguntar sobre la cocina… vuelve a la pantalla donde se quedó.»
/// · La página de la Cocina abre la llamada de siempre con lo que se ve (Puente «voz» · «hablar» con `contexto` y
///   `quedarse`) y, con la llamada abierta, cuenta cada cambio («voz» · «contexto»). Va a Alma como contexto, por el mismo
///   camino que la lectura de la página de los tres toques (VozNativa.verPantalla). Con `quedarse` la pantalla de la llamada
///   se baja para que la Cocina siga a la vista.
/// · El cambio de tema lo dice Alma con la herramienta de cliente `tema_cocina` (Hub apps-script/voz.js, vozTemaCocina_),
///   en el mismo turno: sin otra llamada al modelo. No espera respuesta. La app solo la pasa a la página que está a la vista
///   (AlmaVoz.evento «tema_cocina»); la página decide a dónde ir (el inicio o la Cocina donde quedó).
/// Lógica pura, con sus pruebas en Pruebas/Cocina.
enum CocinaReglas {
    /// La herramienta de cliente del cambio de tema.
    static let herramienta = "tema_cocina"
    /// Lo más largo que llega como contexto de una página (el Hub manda ~600 caracteres).
    static let tope = 1500

    /// ¿Habla de la cocina? true: sigue o vuelve a la cocina; false: cambió de tema; nil: no se entiende (no se hace nada).
    static func tema(_ p: [String: Any]) -> Bool? {
        guard let v = p["cocina"] else { return nil }
        switch v {
        case let b as Bool: return b
        case let n as NSNumber: return n.intValue == 1 ? true : n.intValue == 0 ? false : nil
        case let s as String:
            switch s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "si", "sí", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }

    /// Lo que la página manda como contexto, limpio: sin vacío y con tope. nil si no trae nada.
    static func contexto(_ crudo: Any?) -> String? {
        guard let s = crudo as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        return t.count > tope ? String(t.prefix(tope - 1)) + "…" : t
    }

    /// El evento que la página recibe (AlmaVoz.evento).
    static func evento(cocina: Bool) -> [String: Any] { ["tipo": herramienta, "cocina": cocina] }

    /// Para el registro de la llamada: una línea corta de lo que hizo.
    static func paso(cocina: Bool) -> String { cocina ? "Alma vuelve a la cocina" : "Alma cambió de tema: sale de la cocina" }
}
