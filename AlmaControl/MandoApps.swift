import Foundation

/// Una app que Alma Control puede abrir. Solo las de esta lista: ni bancos, ni pagos, ni contraseñas, ni Teléfono (ahí un
/// toque ya llama), ni Atajos (un atajo hace cualquier cosa), ni Ajustes, ni App Store.
struct MandoApp: Equatable, Sendable {
    let numero: UInt32
    let paquete: String
    let nombres: [String]
    var nombre: String { nombres[0] }
}

/// La única lista. Herramientas/adaptar-piezas.py la lee de aquí para la pieza que abre las apps (Rust), que recibe solo el
/// número: así nada de afuera puede pedir una app que no esté aquí. Un renglón por app, con esta misma forma.
enum MandoApps {
    static let todas: [MandoApp] = [
        MandoApp(numero: 1, paquete: "com.apple.mobiletimer", nombres: ["Reloj", "Alarma", "Alarmas"]),
        MandoApp(numero: 2, paquete: "com.spotify.client", nombres: ["Spotify"]),
        MandoApp(numero: 3, paquete: "com.apple.Maps", nombres: ["Mapas", "Mapas de Apple", "Apple Maps"]),
        MandoApp(numero: 4, paquete: "com.apple.calculator", nombres: ["Calculadora"]),
        MandoApp(numero: 5, paquete: "com.apple.mobilenotes", nombres: ["Notas"]),
        MandoApp(numero: 6, paquete: "com.apple.mobilecal", nombres: ["Calendario"]),
        MandoApp(numero: 7, paquete: "com.apple.reminders", nombres: ["Recordatorios"]),
        MandoApp(numero: 8, paquete: "com.apple.weather", nombres: ["Clima", "Tiempo"]),
        MandoApp(numero: 9, paquete: "com.apple.mobileslideshow", nombres: ["Fotos"]),
        MandoApp(numero: 10, paquete: "com.apple.mobilesafari", nombres: ["Safari"]),
        MandoApp(numero: 11, paquete: "com.apple.MobileSMS", nombres: ["Mensajes"]),
        MandoApp(numero: 12, paquete: "com.apple.mobilemail", nombres: ["Mail", "Correo"]),
        MandoApp(numero: 13, paquete: "com.apple.Music", nombres: ["Música", "Apple Music"]),
        MandoApp(numero: 14, paquete: "com.google.Maps", nombres: ["Google Maps"]),
        MandoApp(numero: 15, paquete: "com.google.ios.youtube", nombres: ["YouTube"]),
        MandoApp(numero: 16, paquete: "net.whatsapp.WhatsApp", nombres: ["WhatsApp"]),
        MandoApp(numero: 17, paquete: "com.burbn.instagram", nombres: ["Instagram"]),
    ]

    static func buscar(_ nombre: String) -> MandoApp? {
        let n = MandoReglas.llano(nombre)
        return todas.first { app in app.nombres.contains { MandoReglas.llano($0) == n } }
    }
}
