import Foundation

/// La Portada con título (Juan, 2-ene-2027: «Me gustaron los títulos implementemos», «Editorial» y «Viste a alma acorde al
/// título»; Hub Decisión 274): una palabra gigante, del color de la foto, con la foto por delante. Es la misma pieza que
/// js/sa-portada.js del Hub: la misma tabla y las mismas cuentas. TODO lo de una sección vive en `tabla`: la palabra, el color y
/// el encuadre de su foto. Una sección que todavía no existe tiene su renglón y no se ve en ningún lado.
/// Las fotos de Alma son privadas: este repo es público y nunca van aquí. Sin su foto, la palabra va sola a lo ancho.
/// Aquí van las cuentas, sin pantalla; la pinta PortadaSeccion. Prueba: Pruebas/PortadaSeccion.
enum PortadaSeccionReglas {
    enum Seccion: String, CaseIterable { case cocina, body, closet, business, health, mindfulness, fe }

    struct Caja: Equatable { let x, y, ancho, alto: Double }

    /// De pie: dónde queda la cabeza en la pantalla (xGrande en el iPad), el ancho de la foto entre el de la pantalla y cuánto
    /// entra en la letra. cabe: la parte del ancho que se ve completa. abre: espacio tras la primera letra, para la cabeza.
    struct Pie { let x, zoom, sube: Double; var xGrande: Double? = nil; var cabe: Double? = nil; var abre = 0.0 }

    /// Acostado: qué parte de la foto queda en el borde de abajo, su centro y dónde empieza el brazo (ahí termina la palabra).
    struct Acostado { let hasta, cuerpo, lado: Double }

    /// El encuadre de una foto de 3 × 4, en fracciones de la foto entera: archivo-fondo-v, archivo-fondo-h y archivo-recorte.
    struct Foto {
        let archivo: String
        let caja: Caja
        let cima, cabeza: Double
        let pie: Pie
        let acostado: Acostado
    }

    struct Datos {
        let palabra: String
        /// El ancho de la palabra en la letra de portada, con tamaño 1.
        let em: Double
        /// Sale de la ropa y se lee sobre el papel.
        let color: UInt32
        let foto: Foto
    }

    static let tabla: [Seccion: Datos] = [
        .cocina: Datos(palabra: "Cocina", em: 3.535, color: 0xBC2F22, foto: Foto(
            archivo: "cocina", caja: Caja(x: 0, y: 0.1535, ancho: 0.7993, alto: 0.8465), cima: 0.166, cabeza: 0.445,
            pie: Pie(x: 0.53, zoom: 1.36, sube: 0.2, xGrande: 0.46, cabe: 0.743), acostado: Acostado(hasta: 0.87, cuerpo: 0.39, lado: 0.06))),
        .body: Datos(palabra: "Fuerza", em: 3.493, color: 0xA3452F, foto: Foto(
            archivo: "fuerza", caja: Caja(x: 0.108, y: 0.104, ancho: 0.7253, alto: 0.896), cima: 0.116, cabeza: 0.497,
            pie: Pie(x: 0.46, zoom: 1.85, sube: 0.22), acostado: Acostado(hasta: 0.74, cuerpo: 0.47, lado: 0.24))),
        .closet: Datos(palabra: "Estilo", em: 3.194, color: 0xA85860, foto: Foto(
            archivo: "estilo", caja: Caja(x: 0.3107, y: 0.1455, ancho: 0.358, alto: 0.8545), cima: 0.156, cabeza: 0.497,
            pie: Pie(x: 0.5, zoom: 1.7, sube: 0.25), acostado: Acostado(hasta: 0.86, cuerpo: 0.49, lado: 0.33))),
        .business: Datos(palabra: "Negocio", em: 4.198, color: 0x1F2E5C, foto: Foto(
            archivo: "negocio", caja: Caja(x: 0.182, y: 0.134, ancho: 0.68, alto: 0.866), cima: 0.149, cabeza: 0.52,
            pie: Pie(x: 0.5, zoom: 1.5, sube: 0.24), acostado: Acostado(hasta: 0.9, cuerpo: 0.52, lado: 0.23))),
        .health: Datos(palabra: "Salud", em: 2.957, color: 0x2F6F92, foto: Foto(
            archivo: "salud", caja: Caja(x: 0.188, y: 0.1475, ancho: 0.6213, alto: 0.8525), cima: 0.163, cabeza: 0.49,
            pie: Pie(x: 0.42, zoom: 1.5, sube: 0.2), acostado: Acostado(hasta: 0.88, cuerpo: 0.5, lado: 0.22))),
        .mindfulness: Datos(palabra: "Calma", em: 3.211, color: 0x5F7358, foto: Foto(
            archivo: "calma", caja: Caja(x: 0.1393, y: 0.2145, ancho: 0.7093, alto: 0.7855), cima: 0.226, cabeza: 0.503,
            pie: Pie(x: 0.42, zoom: 1.4, sube: 0.2), acostado: Acostado(hasta: 0.99, cuerpo: 0.5, lado: 0.22))),
        .fe: Datos(palabra: "Fe", em: 1.103, color: 0x8F6420, foto: Foto(
            archivo: "fe", caja: Caja(x: 0.1587, y: 0.179, ancho: 0.7927, alto: 0.821), cima: 0.192, cabeza: 0.475,
            pie: Pie(x: 0.475, zoom: 1.4, sube: 0.72, abre: 0.44), acostado: Acostado(hasta: 0.95, cuerpo: 0.47, lado: 0.2))),
    ]

    /// La letra: Libre Caslon Condensed negrita, solo las mayúsculas. Nada más para la palabra de una portada.
    static let letra = "AlmaPortada-Bold"
    /// El alto de una mayúscula y lo que se juntan las letras, con tamaño 1.
    static let mayuscula = 0.7615, junta = -0.018
    /// El papel de las fotos y su alto ÷ ancho.
    static let papel: UInt32 = 0xF3EDE1, r = 4.0 / 3
    /// Una letra nunca queda tapada más de un cuarto.
    static let tapaMax = 0.25

    /// El tamaño de la letra para que la palabra sola llene el ancho.
    static func letraSola(em: Double, ancho: Double) -> Double { em > 0 && ancho > 0 ? ancho / em : 0 }

    struct Medidas: Equatable { var alto = 0.0, letra = 0.0, base = 0.0, palabraX = 0.0, abre = 0.0, fotoX = 0.0, fotoY = 0.0, fotoAncho = 0.0 }

    /// Dónde va cada cosa en una portada con foto. De pie: la palabra a lo ancho y Alma debajo, que la tapa un poco.
    /// Acostado: la palabra a un lado y Alma al otro. `techo`: hasta dónde llegan los botones de arriba.
    static func medidas(_ d: Datos, ancho w: Double, pantalla h: Double, techo: Double = 62) -> Medidas {
        guard w > 0, h > 0 else { return Medidas() }
        let f = d.foto, grande = min(w, h) >= 600, m: Double = grande ? 20 : (w > h ? 18 : 9)
        var x = Medidas()
        if w > h {
            let a = f.acostado
            x.alto = max(h * 0.66, 212)
            let alto = x.alto * 0.9 / (a.hasta - f.cima)
            x.fotoAncho = alto / r
            x.fotoX = max(w * 0.74, w - (1 - a.cuerpo) * x.fotoAncho) - a.cuerpo * x.fotoAncho
            x.fotoY = min(0, x.alto * 0.1 - alto * f.cima)
            let lugar = x.fotoX + a.lado * x.fotoAncho + w * 0.012 - m
            x.letra = min(lugar / d.em, x.alto * 0.62 / mayuscula, (x.alto * 0.9 - techo) / mayuscula)
            let cap = x.letra * mayuscula
            x.base = max(x.alto * 0.53 + cap / 2, techo + cap)
            x.palabraX = m + (lugar - x.letra * d.em) / 2
        } else {
            let p = f.pie, px = grande ? p.xGrande ?? p.x : p.x
            x.abre = p.abre
            x.alto = max(h * (grande ? 0.74 : 0.66), 330)
            x.letra = min((w - m * 2) / (d.em + p.abre), x.alto * (p.abre > 0 ? 0.55 : 0.24) / mayuscula)
            let cap = x.letra * mayuscula
            x.base = techo + cap
            if let cabe = p.cabe { x.base += min(max(x.alto - x.base + cap * p.sube - (1 - f.cima) * r * w / cabe, 0), x.alto * 0.1) }
            let cima = x.base - cap * p.sube
            x.fotoAncho = max(p.cabe == nil ? w * p.zoom : 0, (x.alto - cima) / ((1 - f.cima) * r), w * 1.03 * px / f.cabeza, w * 1.03 * (1 - px) / (1 - f.cabeza))
            x.fotoX = w * px - x.fotoAncho * f.cabeza
            x.fotoY = cima - x.fotoAncho * r * f.cima
            x.palabraX = (w - x.letra * (d.em + p.abre)) / 2
        }
        return x
    }
}
