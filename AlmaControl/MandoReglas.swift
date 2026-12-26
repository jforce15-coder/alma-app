import Foundation

/// Un texto que se lee en la pantalla y dónde está. Todo va de 0 a 1, desde arriba a la izquierda.
struct MandoTexto: Equatable, Sendable {
    let texto: String
    let x: Double, y: Double, ancho: Double, alto: Double
    var medioX: Double { x + ancho / 2 }
    var medioY: Double { y + alto / 2 }
}

struct MandoPantalla: Equatable, Sendable {
    var textos: [MandoTexto]
}

enum MandoDireccion: Equatable, Sendable { case arriba, abajo, izquierda, derecha }

/// Lo único que las manos saben hacer. No hay Intro, ni pegar, ni tocar dos veces, ni mantener apretado.
enum MandoAccion: Equatable, Sendable {
    case abrir(MandoApp)
    case inicio
    case tocar(x: Double, y: Double)
    /// Hacia dónde va el dedo.
    case deslizar(MandoDireccion)
    case escribir(String)
    case esperar(Double)
}

enum MandoVeredicto: Equatable, Sendable {
    case permitida
    /// Espera el sí de la persona. `llave` dice a qué exactamente: el sí vale una sola vez y solo para eso.
    case pideSi(pregunta: String, llave: String)
    case prohibida(String)
}

/// Lo que Alma Control nunca hace, en un solo lugar y sin depender de quién piensa los toques: el cerebro propone y esto
/// decide. Ante la duda se detiene. Pruebas en Pruebas/Mando/main.swift.
enum MandoReglas {
    static let maximoAcciones = 40
    static let segundosParaElSi = 60.0
    /// Fuera de esta franja están la hora, el Centro de control y el gesto de inicio.
    static let franja = 0.055...0.95

    // MARK: El tiempo

    static func minutos(_ pedidos: Int) -> Int { min(5, max(1, pedidos)) }

    /// Un reloj raro (que va para atrás) también detiene.
    static func vencio(empezo: Double, ahora: Double, segundos: Double) -> Bool {
        guard empezo.isFinite, ahora.isFinite, ahora >= empezo else { return true }
        return ahora - empezo >= segundos
    }

    // MARK: Pantallas privadas

    private static let privadas: [(String, [String])] = [
        ("contraseñas", [
            "contrasena", "contrasenas", "password", "passwords", "passcode", "clave", "claves", "pin", "nip",
            "iniciar sesion", "inicia sesion", "inicio de sesion", "sign in", "log in", "login",
            "codigo de verificacion", "codigo de seguridad", "codigo de acceso", "codigo de un solo uso", "verification code",
            "security code", "one time code", "otp", "face id", "touch id",
        ]),
        ("pagos", [
            "pagar", "pago", "pagos", "paga", "pay", "payment", "payments", "checkout", "apple pay", "google pay", "paypal",
            "wallet", "billetera", "tarjeta de credito", "tarjeta de debito", "numero de tarjeta", "credit card", "debit card",
            "card number", "cvv", "cvc", "cvv2",
        ]),
        ("bancos", [
            "banco", "bancos", "banca", "bank", "banking", "transferencia", "transferencias", "transferir", "estado de cuenta",
            "saldo disponible", "available balance", "account number", "numero de cuenta", "iban",
        ]),
        ("llaves", [
            "llavero", "keychain", "passkey", "passkeys", "llave de acceso", "llaves de acceso", "llave privada", "private key",
            "api key", "secret key", "secret", "token", "frase de recuperacion", "frase semilla", "seed phrase",
            "recovery phrase", "recovery key",
        ]),
    ]

    /// De qué es la pantalla privada, o nil. También un número largo como el de una tarjeta.
    static func pantallaPrivada(_ p: MandoPantalla) -> String? {
        // Un rótulo puede venir partido en dos renglones: se mira cada uno y todo junto.
        let renglones = p.textos.map { llano($0.texto) }
        let todo = renglones + [renglones.joined(separator: " ")]
        for (de, frases) in privadas where frases.contains(where: { f in todo.contains { dice($0, f) } }) { return de }
        if p.textos.contains(where: { pareceTarjeta($0.texto) }) { return "pagos" }
        return nil
    }

    static func pareceTarjeta(_ texto: String) -> Bool {
        var seguidos = 0
        for c in texto {
            if c.isNumber { seguidos += 1; if seguidos >= 14 { return true } }
            else if c != " " && c != "-" { seguidos = 0 }
        }
        return false
    }

    // MARK: Lo que espera el sí

    private static let conSi: [String] = [
        // Enviar o publicar
        "enviar", "envia", "enviarlo", "send", "mandar", "publicar", "publica", "post", "compartir", "share", "responder",
        "reply", "reenviar", "forward", "comentar", "tuitear", "seguir", "follow", "me gusta", "like", "invitar", "invite",
        // Llamar
        "llamar", "llamada", "call", "videollamada", "facetime",
        // Comprar o contratar
        "comprar", "compra", "buy", "pedir", "ordenar", "order", "reservar", "book", "suscribirse", "suscribirme", "subscribe",
        "agregar al carrito", "add to cart", "obtener", "get", "instalar", "install", "donar", "donate",
        // Borrar o deshacer
        "borrar", "borra", "eliminar", "elimina", "delete", "quitar", "remove", "vaciar", "clear", "restablecer", "reset",
        "archivar", "archive", "descartar", "discard", "bloquear", "block", "reportar", "report", "cancelar suscripcion",
        "cerrar sesion", "log out", "sign out", "salir del grupo", "desinstalar",
        // Decir que sí a algo
        "aceptar", "acepto", "accept", "agree", "confirmar", "confirm", "permitir", "allow", "autorizar", "authorize", "si",
        "yes", "ok", "continuar", "continue", "listo", "done", "guardar", "save",
    ]

    /// Los textos que quedan debajo del dedo.
    static func debajo(_ p: MandoPantalla, x: Double, y: Double) -> [MandoTexto] {
        p.textos.filter { t in
            x >= t.x - 0.03 && x <= t.x + t.ancho + 0.03 && y >= t.y - 0.02 && y <= t.y + t.alto + 0.02
        }
    }

    /// La última palabra sobre cada acción. `afuera`: Alma ya no es la app que se ve. `app`: la última que abrió ella.
    static func revisar(_ a: MandoAccion, pantalla p: MandoPantalla, app: MandoApp?, afuera: Bool, aprobada: String?) -> MandoVeredicto {
        if afuera, let de = pantallaPrivada(p) { return .prohibida("Es una pantalla de \(de). Ahí no toco nada.") }
        switch a {
        case .abrir(let otra):
            return MandoApps.todas.contains(otra) ? .permitida : .prohibida("Esa app no está en mi lista.")
        case .inicio:
            return .permitida
        case .esperar(let s):
            return s.isFinite && (0.1...10).contains(s) ? .permitida : .prohibida("Esa espera no vale.")
        case .tocar(let x, let y):
            guard afuera else { return .prohibida(adentro) }
            guard let app else { return .prohibida("Solo toco dentro de una app que yo abrí. Dime cuál abrir.") }
            guard x.isFinite, y.isFinite, (0.0..<1.0).contains(x), franja.contains(y) else {
                return .prohibida("Ese toque cae en el borde de la pantalla.")
            }
            guard !p.textos.isEmpty else { return .prohibida(ciega) }
            let rotulos = debajo(p, x: x, y: y).map { llano($0.texto) }.sorted()
            if rotulos.isEmpty {
                let donde = "\(Int(x * 50)),\(Int(y * 50))"
                return conElSi("¿Toco un botón sin nombre en \(app.nombre)?", "toca|\(app.numero)|sin nombre|\(donde)", aprobada)
            }
            if rotulos.contains(where: { r in conSi.contains { dice(r, $0) } }) {
                let visto = debajo(p, x: x, y: y).map(\.texto).joined(separator: " ")
                return conElSi("¿Toco «\(visto)» en \(app.nombre)?", "toca|\(app.numero)|\(rotulos.joined(separator: "|"))", aprobada)
            }
            return .permitida
        case .deslizar(let hacia):
            guard afuera else { return .prohibida(adentro) }
            guard !p.textos.isEmpty else { return .prohibida(ciega) }
            // En una lista, deslizar de lado puede archivar o borrar un renglón.
            if let app, hacia == .izquierda || hacia == .derecha {
                return conElSi("¿Deslizo de lado en \(app.nombre)? En una lista puede archivar o borrar.", "lado|\(app.numero)|\(hacia)", aprobada)
            }
            return .permitida
        case .escribir(let t):
            guard afuera else { return .prohibida(adentro) }
            guard app != nil else { return .prohibida("Solo escribo dentro de una app que yo abrí. Dime cuál abrir.") }
            guard !p.textos.isEmpty else { return .prohibida(ciega) }
            return seEscribe(t) && t.count <= 32 ? .permitida : .prohibida(letras)
        }
    }

    private static let adentro = "Todavía estoy dentro de Alma. Empieza con «abre…»."
    private static let ciega = "No pude leer la pantalla, así que no toco nada."
    static let letras = "Por ahora escribo letras sin tilde, números, espacios, puntos y comas. La ñ y las tildes todavía no."

    private static func conElSi(_ pregunta: String, _ llave: String, _ aprobada: String?) -> MandoVeredicto {
        aprobada == llave ? .permitida : .pideSi(pregunta: pregunta, llave: llave)
    }

    /// Solo lo que sale igual en un teclado en español y en uno en inglés; nunca Intro, que en un chat envía.
    static func seEscribe(_ t: String) -> Bool {
        !t.isEmpty && t.unicodeScalars.allSatisfy { c in
            (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == " " || c == "." || c == ","
        }
    }

    /// El sí se dio mirando una pantalla: al volver tiene que ser la misma. Alrededor del dedo (`y`), donde está lo que se envía
    /// o se borra, tiene que decir exactamente lo mismo; en el resto puede haber cambiado algo. La hora no cuenta.
    static func mismaPantalla(_ a: MandoPantalla, _ b: MandoPantalla, y: Double) -> Bool {
        func textos(_ p: MandoPantalla, cerca: Double) -> Set<String> {
            Set(p.textos.filter { $0.medioY > franja.lowerBound && abs($0.medioY - y) <= cerca }.map { llano($0.texto) }.filter { !$0.isEmpty })
        }
        let uno = textos(a, cerca: 1), dos = textos(b, cerca: 1)
        guard !uno.isEmpty, !dos.isEmpty, textos(a, cerca: 0.12) == textos(b, cerca: 0.12) else { return false }
        return Double(uno.intersection(dos).count) / Double(uno.union(dos).count) >= 0.8
    }

    // MARK: Textos

    /// En minúsculas, sin tildes y con un solo espacio entre palabras: «¡Envía  YA!» → «envia ya».
    static func llano(_ t: String) -> String {
        t.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "es"))
            .split { !($0.isLetter || $0.isNumber) }.joined(separator: " ")
    }

    /// `frase` como palabras enteras dentro de `texto` (los dos ya llanos): «pin» no está en «pintura».
    static func dice(_ texto: String, _ frase: String) -> Bool {
        " \(texto) ".contains(" \(frase) ")
    }
}
