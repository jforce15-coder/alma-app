import Foundation

/// APRENDER PIANO EN LA APP: lo que se decide, sin iOS (Juan, 28-dic-2026; Hub Decisión 229). La clase vive en la página del
/// Hub (alma/musica-aprender.html); la app solo le presta lo que la web no puede en el iPhone: la segunda pantalla y el piano por
/// cable o Bluetooth. Lo usa Alma/Aprender.swift. Pruebas: Pruebas/Aprender/main.swift («Probar Aprender» de testflight.yml).
enum AprenderReglas {
    static let accion = "aprender"
    private static let host = "hub.spacioam.com", ruta = "/alma/musica-aprender.html"
    /// La segunda pantalla: la misma página, sin botones ni micrófono.
    static let direccionPared = URL(string: "https://hub.spacioam.com/alma/musica-aprender.html?pared=1")!

    /// ¿Es la página de la clase? Solo a ella se le contesta, y al salir de ella la pared se suelta.
    static func esPagina(_ u: URL?) -> Bool { esRuta(u) && !esPared(u) }
    static func esPared(_ u: URL?) -> Bool {
        guard esRuta(u), let u else { return false }
        return URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "pared" && $0.value == "1" } ?? false
    }
    private static func esRuta(_ u: URL?) -> Bool {
        guard let u else { return false }
        return u.scheme?.lowercased() == "https" && u.host?.lowercased() == host && u.path == ruta
    }

    /// Lo que pide la página, ya revisado. Lo que no se entiende no hace nada.
    enum Pedido: Equatable { case hola, adios, midi, despierta(Bool), pared(String) }
    static let topeEstado = 32_000   // el estado de la clase son números y nombres: unos 2 mil caracteres
    static func pedido(_ d: [String: Any]) -> Pedido? {
        switch d["que"] as? String ?? "" {
        case "hola": return .hola
        case "adios": return .adios
        case "midi": return .midi
        case "despierta": return .despierta((d["on"] as? Bool) ?? false)
        case "pared":
            guard let e = d["estado"] as? String, e.utf8.count <= topeEstado, let datos = e.data(using: .utf8),
                  (try? JSONSerialization.jsonObject(with: datos)) is [String: Any] else { return nil }
            return .pared(e)
        default: return nil
        }
    }

    /// La llamada a una función de la página con sus datos en JSON (nunca texto suelto pegado al código).
    static func js(_ funcion: String, _ args: [Any]) -> String? {
        guard let datos = try? JSONSerialization.data(withJSONObject: args), let json = String(data: datos, encoding: .utf8) else { return nil }
        return "try { window.Aprender && Aprender.\(funcion) && Aprender.\(funcion).apply(null, \(json)) } catch (e) {}; 0"
    }

    /// Una tecla del piano: su número MIDI y su fuerza (0 = se soltó).
    struct Tecla: Equatable { let nota: Int; let fuerza: Int }
    /// Los bytes que manda un piano, a teclas. Aguanta el «estado repetido» (varias teclas sin repetir el primer byte), los latidos
    /// (0xF8, 0xFE) metidos en medio y los mensajes que no son teclas (pedal, sonido elegido, sysex). Solo las 88 de un piano.
    static func teclas(_ bytes: [UInt8]) -> [Tecla] {
        var r: [Tecla] = []
        var estado: UInt8 = 0
        var datos: [Int] = []
        for b in bytes {
            if b >= 0xF8 { continue }
            if b >= 0x80 { estado = b < 0xF0 ? b : 0; datos = []; continue }
            guard estado != 0 else { continue }
            datos.append(Int(b))
            let tipo = estado & 0xF0
            let faltan = (tipo == 0xC0 || tipo == 0xD0) ? 1 : 2
            guard datos.count == faltan else { continue }
            if tipo == 0x90 || tipo == 0x80, (21...108).contains(datos[0]) {
                r.append(Tecla(nota: datos[0], fuerza: tipo == 0x90 ? datos[1] : 0))
            }
            datos = []
        }
        return r
    }

    /// ¿Esta entrada MIDI es un piano de verdad? iOS lista también su sesión de red y lo que ya se desconectó.
    static func esPiano(nombre: String, desconectado: Bool) -> Bool {
        !desconectado && nombre.range(of: "^(network|red)\\b|session \\d+$", options: [.regularExpression, .caseInsensitive]) == nil
    }
}
