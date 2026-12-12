import Foundation

/// El Giro sin cortes (Juan, 11-dic-2026, en un video del Tablero del teléfono: «hay un corte en la animación… lo que se ve
/// en pantalla se quita y se corta y hay un gran flash… tiene que fluir. La roca se tiene que mover, los contenidos se tienen
/// que mover con físicas»). Hub, Decisión 037 (docs/decisiones/037-giro-sin-cortes.md).
/// Antes iOS giraba una FOTO de la pantalla, con el fondo lila de la página en lo que faltaba (el flash), y la página
/// aparecía de golpe acostada al final (el corte). Ahora, en las páginas del Hub que giran solas (el inicio y el Tablero, que
/// avisan «sabe»), la app:
///   1. avisa a la página antes del cambio (`jsAviso`: la vuelta de verdad del aparato) para que guarde dónde está cada cosa;
///   2. pone la cubierta: la última imagen, quieta en el vidrio (girada al revés de la vuelta, en su mismo lugar físico) sobre
///      el color del cielo de la fase;
///   3. deja que iOS cambie en un solo cuadro, sin su animación;
///   4. quita la cubierta con un fundido corto cuando la página avisa «listo» (ya pintó su primer cuadro del Giro: la roca
///      con un movimiento de la siesta, el menú en acordeón y cada bloque viajando a su lugar), o a los `esperaPagina` s.
/// Las demás páginas, la vuelta de 180° y el cambio de tamaño sin vuelta (el iPad en multitarea): el giro de iOS de
/// siempre, pero con el fondo del cielo (nunca lila ni blanco). Lógica pura: la prueba es Pruebas/Giro/main.swift.
enum GiroReglas {
    enum Quien: Equatable { case pagina, ios }

    /// Si la página no avisa «listo», la cubierta se va igual (s).
    static let esperaPagina: Double = 0.7
    /// El fundido de la cubierta al irse (s).
    static let fundido: Double = 0.16
    /// Dónde se guarda el último color del cielo (la próxima vez que abre, antes de que la página lo diga).
    static let claveCielo = "giro_cielo"

    /// La vuelta de la interfaz en grados con el reloj (0, 90, 180 o 270), de la transformación del giro de iOS
    /// (UIViewControllerTransitionCoordinator.targetTransform: a = coseno, b = seno).
    static func vuelta(a: Double, b: Double) -> Int {
        guard a.isFinite, b.isFinite, a != 0 || b != 0 else { return 0 }
        let g = atan2(b, a) * 180 / .pi
        let r = Int((g / 90).rounded()) * 90
        return ((r % 360) + 360) % 360
    }

    /// Quién hace el giro: la página, si dijo que sabe y es un cuarto de vuelta (de pie ↔ acostado); si no, iOS.
    static func quien(paginaSabe: Bool, vuelta: Int) -> Quien {
        paginaSabe && (vuelta == 90 || vuelta == 270) ? .pagina : .ios
    }

    /// Lo que gira la cubierta para quedarse quieta en el vidrio (radianes): lo contrario de la vuelta.
    static func giroCubierta(_ vuelta: Int) -> Double { -Double(vuelta) * .pi / 180 }

    /// Dónde queda el centro de la cubierta en la pantalla nueva: el mismo punto del vidrio (como girarFoto de la página:
    /// 90 → (x, y) pasa a (y, −x) respecto del centro; 270 → (−y, x)).
    static func centroCubierta(x: Double, y: Double, antes: (w: Double, h: Double), despues: (w: Double, h: Double), vuelta: Int) -> (x: Double, y: Double) {
        let px = x - antes.w / 2, py = y - antes.h / 2
        switch vuelta {
        case 90: return (py + despues.w / 2, -px + despues.h / 2)
        case 270: return (-py + despues.w / 2, px + despues.h / 2)
        case 180: return (-px + despues.w / 2, -py + despues.h / 2)
        default: return (px + despues.w / 2, py + despues.h / 2)
        }
    }

    /// El aviso a la página, antes de que iOS cambie (js/alma-tablero.js, SAGiro.app).
    static func jsAviso(vuelta: Int, ancho: Double, alto: Double) -> String {
        "window.SAGiro && SAGiro.app({ vuelta: \(vuelta), W: \(Int(ancho.rounded())), H: \(Int(alto.rounded())) })"
    }

    /// «#RRGGBB» del cielo que manda la página → (r, g, b) de 0 a 1; otra cosa → nil (el fondo no cambia).
    static func rgb(_ s: String) -> (r: Double, g: Double, b: Double)? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.count == 7, t.hasPrefix("#"), let v = UInt32(t.dropFirst(), radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// Lo que manda la página por el puente ({ accion: "giro", que, … }).
    enum Mensaje: Equatable { case sabe(cielo: String?), cielo(String), listo, nada }
    static func mensaje(_ d: [String: Any]) -> Mensaje {
        switch d["que"] as? String ?? "" {
        case "sabe": let c = d["cielo"] as? String; return .sabe(cielo: c.flatMap { rgb($0) == nil ? nil : $0 })
        case "cielo": if let c = d["color"] as? String, rgb(c) != nil { return .cielo(c) }; return .nada
        case "listo": return .listo
        default: return .nada
        }
    }

    /// ¿La página a la vista es la que dijo «sabe»? (la misma dirección, sin lo de después de #).
    static func misma(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b, !a.isEmpty else { return false }
        let q = { (s: String) in s.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? s }
        return q(a) == q(b)
    }
}
