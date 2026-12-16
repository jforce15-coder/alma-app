import Foundation

/// El App Clip de la Sala (Juan, 15-dic-2026: «que el enlace de la Sala abra en nuestra propia app sin instalar nada»). Quien
/// toca hub.spacioam.com/sala/?s=… y no tiene la app de Alma ve la tarjeta «Abrir» de Apple y entra a la Sala a pantalla
/// completa, sin barras, con la isla de la Sala bien hecha (la misma pantalla de la app: SalaVista y SalaReglas, compartidas).
/// Quien sí tiene la app entra en la app (applinks /sala/* del Hub, AlmaApp.onOpenURL → SalaReglas.desdeEnlace).
///   · El Clip es MÍNIMO: solo la Sala. Nada de los SDK pesados de la app (sherpa-onnx, onnxruntime, OneSignal, Google Maps,
///     Spotify) y por debajo del tope de tamaño (testflight.yml, «Probar el App Clip» y la compilación del PR).
///   · Lee la dirección con que lo abrieron (NSUserActivity webpageURL): el enlace de la Sala o el enlace de Apple
///     (https://appclip.apple.com/id?p=com.spacioam.alma.Clip&s=…). Siempre se arma de nuevo con SalaReglas: solo el código.
///   · «Obtener Alma» (SKOverlay de Apple) sale solo al salir de la llamada, discreto; nunca durante la llamada.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Clip. La usa AlmaClip/AlmaClipApp.swift.
enum ClipReglas {
    /// El equipo de Apple y los identificadores (los mismos de project.yml y del apple-app-site-association del Hub).
    static let equipo = "P873UDT96V"
    static let bundleApp = "com.spacioam.alma"
    static let bundleClip = bundleApp + ".Clip"
    /// El enlace por defecto de los App Clips (iOS 17+): sirve aunque no se pase por la página del Hub.
    static let hostApple = "appclip.apple.com"

    /// Tope del Clip en MB, sin comprimir. Apple deja 15 MB para abrirlo desde cualquier lado (enlace, código QR, NFC) en
    /// iOS 16+ y hasta 100 MB solo por enlaces en iOS 17+; nos quedamos en 15 para que abra rápido y desde donde sea.
    static let topeMB = 15
    /// Lo que el Clip nunca enlaza (los SDK pesados de la app). La compilación del PR lo revisa en el binario del Clip.
    static let sdkPesados = ["SherpaOnnx", "sherpa-onnx", "onnxruntime", "OneSignal", "GoogleMaps", "SpotifyiOS"]
    /// Cuánto espera el Clip la dirección con que lo abrieron antes de abrir una sala nueva (s).
    static let esperaInvocacion: TimeInterval = 1.5

    /// La Sala que abre el Clip con la dirección con que lo abrieron (o una sala nueva si no hay o no es de la Sala).
    static func sala(_ invocacion: URL?) -> URL {
        guard let u = invocacion else { return SalaReglas.direccion(codigo: nil) }
        if let d = SalaReglas.desdeEnlace(u) { return d }
        if let s = codigoDeApple(u) { return SalaReglas.direccion(codigo: s) }
        return SalaReglas.direccion(codigo: nil)
    }

    /// El código de la sala en el enlace de Apple: https://appclip.apple.com/id?p=com.spacioam.alma.Clip&s=…
    /// Solo si el enlace es de este Clip (p=); si no, nil.
    static func codigoDeApple(_ u: URL) -> String? {
        guard u.scheme?.lowercased() == "https",
              let c = URLComponents(url: u, resolvingAgainstBaseURL: false),
              c.host?.lowercased() == hostApple, c.path == "/id" else { return nil }
        let q = c.queryItems ?? []
        guard q.first(where: { $0.name == "p" })?.value == bundleClip else { return nil }
        return SalaReglas.codigo(q.first(where: { $0.name == "s" })?.value)
    }

    /// Dónde está el Clip: en la Sala (de la entrada a la llamada) o afuera, después de salir.
    enum Fase: Equatable { case abriendo, enSala, salio }
    /// «Obtener Alma» solo afuera, después de salir de la llamada; nunca mientras abre ni dentro de la Sala.
    static func muestraObtener(_ f: Fase) -> Bool { f == .salio }

    /// ¿El binario o la carpeta del Clip trae un SDK pesado? (los nombres de otool -L o de Frameworks/)
    static func traePesado(_ enlazados: [String]) -> String? {
        for l in enlazados { for p in sdkPesados where l.localizedCaseInsensitiveContains(p) { return p } }
        return nil
    }
}
