import Foundation

/// Escaneo en 3D dentro de Alma (Juan, 28-dic-2026): primero tus fotos y, si quieres más parecido, un escaneo con el LiDAR.
/// Aquí va lo que se decide sin cámara: qué se escanea, qué se le dice a la persona y qué se guarda. Prueba: Pruebas/Escaneo.
enum EscaneoParte: String, CaseIterable, Identifiable {
    case cara, cuerpo
    var id: String { rawValue }
    var nombre: String { self == .cara ? "Tu cara" : "Cuerpo completo" }
    /// Lo que hay que preparar antes, en orden. La cámara da la vuelta: lo escaneado tiene que estarse quieto.
    var antes: [String] {
        self == .cara
            ? ["Quítate las gafas y despeja la frente.", "Siéntate con luz pareja, sin sol directo.", "Mira a un punto fijo, con cara tranquila.", "Pídele a alguien que camine despacio a tu alrededor con el teléfono."]
            : ["Ponte ropa pegada al cuerpo o ropa interior, sin brillos.", "Párate con los pies y los brazos un poco abiertos.", "Deja espacio para caminar a tu alrededor, con luz pareja.", "Pídele a alguien que dé la vuelta despacio: a la altura del pecho, luego más arriba y más abajo."]
    }
    var vueltas: Int { self == .cara ? 2 : 3 }
}

/// Lo que la cámara avisa, sin los nombres de Apple: así la regla se prueba sin teléfono.
enum EscaneoAviso: Int, CaseIterable {
    case muyOscuro, muyRapido, fueraDeCuadro, muyCerca, muyLejos, pocaLuz, sinCaja
    var texto: String {
        switch self {
        case .muyOscuro: return "Falta luz. Enciende otra lámpara."
        case .muyRapido: return "Más despacio."
        case .fueraDeCuadro: return "Vuelve a apuntar a la persona."
        case .muyCerca: return "Aléjate un poco."
        case .muyLejos: return "Acércate un poco."
        case .pocaLuz: return "Hay poca luz. Con más, sale mejor."
        case .sinCaja: return "Ajusta la caja con el dedo para que cubra a la persona."
        }
    }
}

enum EscaneoReglas {
    /// Espacio libre que se pide antes de empezar: las fotos y el armado pesan.
    static let espacioMinimo: Int64 = 3_000_000_000
    /// Con menos fotos el modelo casi siempre sale con huecos.
    static let fotosMinimas = 20

    /// Un aviso a la vez: primero el que detiene la captura.
    static func aviso(_ hay: Set<EscaneoAviso>) -> EscaneoAviso? { hay.min { $0.rawValue < $1.rawValue } }

    /// Por qué no se puede empezar, dicho para la persona. nil = adelante.
    static func freno(conLidar: Bool, camaraNegada: Bool, libre: Int64?) -> String? {
        if !conLidar { return "Para escanear hace falta un iPhone o iPad con LiDAR. Con tus fotos también funciona." }
        if camaraNegada { return "Alma no tiene permiso para usar la cámara. Actívalo en Ajustes y vuelve." }
        if let libre, libre < espacioMinimo { return "Falta espacio en tu teléfono. Libera unos 3 GB y vuelve." }
        return nil
    }

    /// Cuándo se deja terminar: una vuelta completa, o suficientes fotos.
    static func puedeTerminar(vueltas: Int, fotos: Int) -> Bool { fotos >= fotosMinimas && (vueltas >= 1 || fotos >= fotosMinimas * 3) }

    static func progreso(_ f: Double) -> String {
        guard f.isFinite else { return "0 %" }
        return "\(Int((min(1, max(0, f)) * 100).rounded(.down))) %"
    }

    /// Cada parte tiene su carpeta y un solo escaneo: repetirlo reemplaza el anterior solo cuando el nuevo terminó bien.
    static func carpeta(_ p: EscaneoParte, enCurso: Bool) -> String { p.rawValue + (enCurso ? "-nuevo" : "") }
    static let archivo = "modelo.usdz"
}
