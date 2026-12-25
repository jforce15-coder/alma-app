// GENERADO por tools/piezas-generar.js (Hub) desde ds/tokens/piezas.json: no lo edites a mano.
// Una pieza por cosa (Hub Decisión 136): los mismos números que las piezas de la web (bloque PIEZAS de js/alma-cuatro-colores.js
// y js/sa-nav.js). Lo revisa el robot (testflight.yml): si cambias un número aquí y no en piezas.json, falla.
import CoreGraphics

enum PiezasTokens {
    /// Los 4 en su orden (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor).
    static let orden: [String] = ["coordinador", "buscador", "navegador", "revisor"]
    /// [centro (núcleo), luz, borde (halo), punto] de cada uno, en neón (los de SesionesReglas.Rol).
    static let roles: [[UInt32]] = [
        [0xFFF2EA, 0xFFA675, 0xFF7A45, 0xFF9A62],
        [0xEDFFF4, 0x4DF59A, 0x0FBF5C, 0x22DD77],
        [0xEEF5FF, 0x5EA4FF, 0x1F6BFF, 0x3D8BFF],
        [0xFFFBE3, 0xFFDD3C, 0xEA9600, 0xFFC800]
    ]
    /// Su borde en claro (SesionesReglas.Rol.claroHex).
    static let claros: [UInt32] = [0xD54E00, 0x008C40, 0x1271FF, 0xA87000]

    /// La escala común: el lado de la caja de una pieza (su resplandor la llena), el alto de la píldora y el toque mínimo.
    enum Escala {
        static let pequeno: CGFloat = 16.0, mediano: CGFloat = 24.0, grande: CGFloat = 44.0
        static let pildoraAlto: CGFloat = 36.0, toque: CGFloat = 44.0
    }

    /// Cómo se ve la pieza de Los 4 en cada estado (el aro: diámetro y ancho en fracción de la caja, con un mínimo en pt).
    struct Estado: Equatable {
        enum Aro: Equatable { case ninguno, propio, color(UInt32) }
        let escala: Double, opacidad: Double, borde: Bool, aro: Aro, punteado: Bool, late: Double
    }
    enum Estados {
        static let aroDiametro: CGFloat = 0.82, aroAncho: CGFloat = 0.1, aroAnchoMin: CGFloat = 1.2, aroCrece = 1.25
        static let descansa = Estado(escala: 0.85, opacidad: 1.0, borde: false, aro: .ninguno, punteado: false, late: 0.0)
        static let enCola = Estado(escala: 0.7, opacidad: 0.55, borde: false, aro: .propio, punteado: true, late: 0.0)
        static let trabaja = Estado(escala: 1.0, opacidad: 1.0, borde: true, aro: .propio, punteado: false, late: 0.0)
        static let teToca = Estado(escala: 1.0, opacidad: 1.0, borde: false, aro: .color(0xE9826A), punteado: false, late: 1.4)
        static let listo = Estado(escala: 0.85, opacidad: 1.0, borde: false, aro: .color(0x3F9E6E), punteado: false, late: 0.0)
        static let trabado = Estado(escala: 0.85, opacidad: 1.0, borde: false, aro: .color(0xE3A008), punteado: false, late: 0.0)
        static let todos: [String: Estado] = ["descansa": descansa, "en_cola": enCola, "trabaja": trabaja, "te_toca": teToca, "listo": listo, "trabado": trabado]
    }

    /// La roca en la escala común: cada tamaño nombra sus usos y cada uso es un tamaño de RocaTokens.Tam (roca.json).
    enum Roca {
        static let pequeno: [(uso: String, lado: CGFloat)] = [("chat", 38.0)]
        static let mediano: [(uso: String, lado: CGFloat)] = [("bandeja", 46.0), ("boton", 74.0)]
        static let grande: [(uso: String, lado: CGFloat)] = [("llamada", 180.0)]
    }

    /// Enviar: el círculo gris con la flecha clara; apagado (sin texto) baja a esa opacidad y no se esconde (Hub Decisión 145).
    enum Enviar {
        static let lado: CGFloat = 40.0, toque: CGFloat = 44.0
        static let fondo: UInt32 = 0x3E3F3F, flecha: UInt32 = 0xFFFDFB
        static let apagado = 0.35
    }

    /// Grabar (Record): el pedal Consola del Estudio. El lado de cada tamaño y el color de cada estado.
    enum Grabar {
        static let pequeno: CGFloat = 40.0, mediano: CGFloat = 88.0, grande: CGFloat = 132.0
        static let rojo: UInt32 = 0xFF4D3D, verde: UInt32 = 0x7FD6A2, ambar: UInt32 = 0xF0A64A, gris: UInt32 = 0x8E8983
    }

    /// El Botón Record único (Hub Decisión 159): círculos chico, mediano y grande; la píldora completa con «Record»; su LED.
    enum Record {
        static let chico: CGFloat = 40.0, mediano: CGFloat = 48.0, grande: CGFloat = 72.0
        static let pildoraAlto: CGFloat = 44.0, toque: CGFloat = 44.0, led: CGFloat = 8.0, bajaPx: CGFloat = 1.0
        static let cuerpoLuz: UInt32 = 0x2A2927
        static let cuerpo: UInt32 = 0x1C1B1A
        static let borde: UInt32 = 0x000000
        static let tinta: UInt32 = 0xEDE8E1
        static let ledApagado: UInt32 = 0x2A2826
        static let ledGraba: UInt32 = 0xFF4D3D
        static let ledPendiente: UInt32 = 0xF0A64A
    }
}
