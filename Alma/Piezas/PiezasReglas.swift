import CoreGraphics

/// Una pieza por cosa (Hub Decisión 136, docs/decisiones/136-una-pieza-por-cosa.md). Juan, 18-dic-2026: «Los mismos Cuatro
/// Fantásticos que vemos en el navegador, en el área de fotos, en la isla, en Pendientes: exactamente los mismos en todas las
/// pantallas». La lógica de las piezas compartidas (sin SwiftUI): la escala común, los estados de la pieza de Los 4 y su aro,
/// y la roca en la escala. Los números salen de PiezasTokens (generado desde ds/tokens/piezas.json del Hub); la pieza que se
/// dibuja es PiezaLos4 (Alma/Piezas/PiezaLos4.swift). Lo prueba «Probar las piezas» (Pruebas/Piezas).
enum PiezasReglas {
    /// La escala común: el lado de la caja de una pieza (su resplandor la llena).
    enum Tam: String, CaseIterable {
        case pequeno, mediano, grande
        var lado: CGFloat {
            switch self {
            case .pequeno: return PiezasTokens.Escala.pequeno
            case .mediano: return PiezasTokens.Escala.mediano
            case .grande: return PiezasTokens.Escala.grande
            }
        }
    }

    /// Los 6 estados de la pieza de Los 4 (los mismos de SAPiezas.los4 en la web).
    enum Estado: String, CaseIterable {
        case descansa, enCola = "en_cola", trabaja, teToca = "te_toca", listo, trabado

        var tokens: PiezasTokens.Estado {
            switch self {
            case .descansa: return PiezasTokens.Estados.descansa
            case .enCola: return PiezasTokens.Estados.enCola
            case .trabaja: return PiezasTokens.Estados.trabaja
            case .teToca: return PiezasTokens.Estados.teToca
            case .listo: return PiezasTokens.Estados.listo
            case .trabado: return PiezasTokens.Estados.trabado
            }
        }

        /// Lee el estado como lo dicen las pantallas («trabajando», «toca», «cola», «apagado»…); lo que no conoce, descansa.
        static func de(_ s: String?) -> Estado {
            let x = (s ?? "").replacingOccurrences(of: "-", with: "_")
            if let e = Estado(rawValue: x) { return e }
            switch x {
            case "trabajando": return .trabaja
            case "toca", "teToca", "permiso", "pide": return .teToca
            case "cola", "espera": return .enCola
            case "trabada", "apagado": return .trabado
            case "hecho": return .listo
            default: return .descansa
            }
        }
    }

    /// El color del aro de un estado (nil: sin aro). «propio»: su color; en claro, su tono hondo (Rol.claroHex), para leerse.
    static func aro(_ e: Estado, rol: Int, claro: Bool) -> UInt32? {
        let k = max(0, min(PiezasTokens.roles.count - 1, rol))
        switch e.tokens.aro {
        case .ninguno: return nil
        case .propio: return claro ? PiezasTokens.claros[k] : PiezasTokens.roles[k][3]
        case .color(let c): return c
        }
    }

    /// El diámetro y el ancho del aro para una caja de lado (con su mínimo).
    static func aroDiametro(lado: CGFloat) -> CGFloat { PiezasTokens.Estados.aroDiametro * lado }
    static func aroAncho(lado: CGFloat) -> CGFloat { max(PiezasTokens.Estados.aroAnchoMin, PiezasTokens.Estados.aroAncho * lado) }

    /// El latido del aro a los t s: cuánto creció y cuánto se ve (sin latido o con reducir movimiento: fijo).
    static func latido(_ e: Estado, t: Double, quieto: Bool) -> (escala: Double, opacidad: Double) {
        let late = e.tokens.late
        guard late > 0, !quieto, t.isFinite else { return (1, 1) }
        let u = (t / late).truncatingRemainder(dividingBy: 1), v = u < 0 ? u + 1 : u
        return (1 + (PiezasTokens.Estados.aroCrece - 1) * v, 1 - v)
    }

    /// Quién es por su color de punto (los puntos de la Actividad en vivo guardan su color): 0…3, o nil si no es de Los 4.
    static func rol(deColor c: UInt32) -> Int? { PiezasTokens.roles.firstIndex(where: { $0[3] == c }) }

    /// La roca en la escala común (su dibujo no cambia): el lado de un uso con nombre de ese tamaño, o el primero.
    static func rocaLado(_ t: Tam, uso: String? = nil) -> CGFloat {
        let l: [(uso: String, lado: CGFloat)]
        switch t {
        case .pequeno: l = PiezasTokens.Roca.pequeno
        case .mediano: l = PiezasTokens.Roca.mediano
        case .grande: l = PiezasTokens.Roca.grande
        }
        return (l.first(where: { $0.uso == uso }) ?? l[0]).lado
    }

    /// La píldora de Los 4 (el botón del navegador): su alto, el lado de cada uno (pequeño) y cuánto se enciman.
    enum Pildora {
        static let alto = PiezasTokens.Escala.pildoraAlto
        static let toque = PiezasTokens.Escala.toque
        static let lado = PiezasTokens.Escala.pequeno
        static let encima: CGFloat = -3
        static let texto = "Los 4"
    }
}
