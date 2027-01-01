import Foundation

/// Abrir una pantalla de Alma en una llamada (Juan, 1-ene-2027, pedido «Abrir el área de entretenimiento»: «abre el área de
/// entretenimiento en la app, en pantalla»). Alma usa la herramienta de cliente `abrir_pantalla` (Hub apps-script/manos.js,
/// VOZ_PANTALLAS_). La app solo la pasa a la página del inicio (AlmaVoz.evento «abrir_pantalla»), que la abre con
/// AlmaTablero.pantalla (Hub alma/inicio.html); la pantalla de la llamada se baja y la llamada sigue.
/// · Solo las pantallas de esta lista, la misma del Hub: otra app del iPhone es abrir_app; una página web, abrir.
/// · Con el teléfono bloqueado o Alma fuera de la vista no se abre nada, y Alma lo dice (no dice que la abrió).
/// Lógica pura, con sus pruebas en Pruebas/PantallaAlma.
enum PantallaAlmaReglas {
    /// La herramienta de cliente de la voz.
    static let herramienta = "abrir_pantalla"

    /// Las pantallas que se abren: [clave, cómo se dice]. La misma lista que VOZ_PANTALLAS_ del Hub (apps-script/manos.js).
    static let pantallas: [(clave: String, nombre: String)] = [
        ("entretenimiento", "Entretenimiento"), ("musica", "Música"), ("lectura", "Lectura"), ("notas", "Notas"),
        ("casa", "Casa"), ("cocina", "la Cocina"), ("tablero", "el Tablero")
    ]

    /// La clave de la pantalla pedida, o nil si no es de la lista. Acepta mayúsculas, acentos y espacios («Música »).
    static func clave(_ p: [String: Any]) -> String? {
        guard let s = p["pantalla"] as? String else { return nil }
        let k = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return pantallas.first(where: { $0.clave == k })?.clave
    }

    static func nombre(_ clave: String) -> String { pantallas.first(where: { $0.clave == clave })?.nombre ?? clave }

    /// Lo que va a la página del inicio.
    static func evento(_ clave: String) -> [String: Any] { ["tipo": herramienta, "pantalla": clave] }

    /// Lo que contesta la herramienta (JSON) y si se abrió. `aLaVista`: Alma está en pantalla (el teléfono no está bloqueado).
    static func respuesta(clave: String?, aLaVista: Bool) -> (texto: String, abierta: Bool) {
        let d: [String: Any]
        let abierta = clave != nil && aLaVista
        if let c = clave, aLaVista {
            d = ["abierta": true, "di": "Listo, ya tienes " + nombre(c) + " en la pantalla.", "instruccion": "Dilo en una frase corta; la llamada sigue."]
        } else if clave == nil {
            d = ["abierta": false, "motivo": "Esa pantalla no está en la lista de las que Alma puede abrir. Díselo en una frase; no digas que la abriste."]
        } else {
            d = ["abierta": false, "motivo": "Juan no tiene la app a la vista (teléfono bloqueado o en otra app): no se abrió. Dile que abra la app de Alma y te lo pida otra vez."]
        }
        let data = (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])) ?? Data()
        return (String(data: data, encoding: .utf8) ?? "{}", abierta)
    }

    /// Para el registro de la llamada.
    static func paso(clave: String?, abierta: Bool) -> String {
        guard let c = clave else { return "Alma quiso abrir una pantalla que no existe" }
        return abierta ? "Alma abre " + nombre(c) + " en la pantalla" : "Alma no pudo abrir " + nombre(c) + " (la app no está a la vista)"
    }
}
