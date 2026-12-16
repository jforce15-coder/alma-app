import CoreGraphics
import Foundation

/// Alma vive en la isla (Hub Decisión 059, docs/decisiones/059-alma-vive-en-la-isla.md; Juan, 14-dic-2026: «Me gusta que
/// Alma viva en el Island. Sobre todo cuando Alma está minimizada, que solo está escuchando… Cuando estamos revisando páginas
/// web en el buscador… tal vez un Island más grande porque está más involucrada… en una reunión donde solo escucha y toma
/// notas, del mismo tamaño que el island, pequeñita. El island no crece tanto… en todas las páginas del browser»).
///
/// En el navegador de la app (toda página fuera del inicio) Alma vive en una isla nativa con la
/// misma forma y los mismos números que la del Hub (js/alma-isla-reglas.js, AlmaIslaReglas.forma y rocaEn). En el inicio la
/// pinta la página (js/alma-isla.js), porque ahí la página llega hasta arriba.
/// · escucha: la llamada con su pantalla abajo (minimizada) o el modo conferencia. La roca chiquita junto a la isla de la
///   cámara (iPhone) o dentro de la isla propia (iPad), con un pulso leve. Del tamaño de la isla.
/// · acompaña: leyendo una página. Crece poco hacia los lados, con la roca y una línea (el título de la página).
/// Siempre de una línea (el alto de la isla). La roca nunca encima de la isla de la cámara. Sin isla (iPhone con muesca o
/// acostado), la roca de siempre. Lógica pura: la prueba Pruebas/AlmaEnIsla.
enum AlmaEnIslaReglas {
    enum Modo: String { case escucha, acompana }

    /// Dónde vive la isla: el iPhone con isla (la de la cámara) o el iPad (una isla propia al centro de la barra de estado).
    struct Aparato: Equatable {
        let ipad: Bool
        let ancho: CGFloat
        let arriba: CGFloat
        let isla: CGRect
    }
    struct Forma: Equatable {
        let rect: CGRect
        let radio: CGFloat
    }
    struct Roca: Equatable {
        let centro: CGPoint
        let diametro: CGFloat
    }

    // Los mismos números del Hub (AlmaIslaReglas: ISLA, MARGEN, AIRE, PEGADO, IPAD y ALMA). Lo revisa .github/isla-reglas.js.
    static let islaIphone = CGSize(width: 126, height: 37.33)
    static let margen: CGFloat = 8
    static let aire: CGFloat = 14
    static let pegado: CGFloat = 8
    enum Ipad {
        static let base: CGFloat = 64
        static let izq: CGFloat = 210
        static let der: CGFloat = 100
        static let max: CGFloat = 460
        static let min: CGFloat = 150
    }
    /// Los tamaños de Alma en la isla (AlmaIslaReglas.ALMA): no hay otros números sueltos.
    enum Tam {
        static let rocaIphone: CGFloat = 24
        static let rocaIpad: CGFloat = 14
        static let aire: CGFloat = 8
        static let pulso: CGFloat = 7
        static let escucha: CGFloat = 40
        static let acompana: CGFloat = 108
        static let ipadAcompana: CGFloat = 240
        /// La letra de la línea (11 pt, seminegrita), la misma de la página.
        static let letra: CGFloat = 11
    }

    /// La misma regla que AlmaIslaReglas.aparato: iPhone con isla (vertical, zona segura de arriba de 51 a 70 pt) o iPad
    /// (barra de estado de 18 a 32 pt y pantalla ancha). Cualquier otro caso: nil (la roca de siempre).
    static func aparato(ancho: CGFloat, alto: CGFloat, arriba: CGFloat) -> Aparato? {
        if ancho > 0 && ancho < 500 && alto > ancho && arriba >= 51 && arriba <= 70 {
            let y: CGFloat = arriba >= 62 ? 14 : 11
            return Aparato(ipad: false, ancho: ancho, arriba: arriba,
                           isla: CGRect(x: (ancho - islaIphone.width) / 2, y: y, width: islaIphone.width, height: islaIphone.height))
        }
        if ancho >= 600 && arriba >= 18 && arriba <= 32 {
            let h = min(18, arriba - 6)
            return Aparato(ipad: true, ancho: ancho, arriba: arriba, isla: CGRect(x: ancho / 2 - Ipad.base / 2, y: (arriba - h) / 2, width: Ipad.base, height: h))
        }
        return nil
    }

    /// ¿Alma en la isla y de qué tamaño? En el inicio no (la pinta la página). Con el modo conferencia o la llamada con su
    /// pantalla abajo, escucha (en toda página). Leyendo una página de fuera (el navegador), acompaña. Las pantallas propias
    /// de Spacio AM (la Cocina, Los 4…) son la app, no el navegador: sin llamada, su roca de siempre (propia).
    static func modo(enInicio: Bool, propia: Bool, conferencia: Bool, llamada: Bool, pantallaLlamada: Bool) -> Modo? {
        if enInicio { return nil }
        if conferencia || (llamada && !pantallaLlamada) { return .escucha }
        return propia ? nil : .acompana
    }

    private static func medida(_ x: CGFloat) -> CGFloat { x.isFinite ? ceil(max(0, x)) + 1 : 1 }

    /// LA forma de Alma en la isla (la misma de AlmaIslaReglas.forma con alma): siempre del alto de la isla.
    /// texto: lo que mide la línea (pt); con escucha no cuenta.
    static func forma(_ m: Modo, _ ap: Aparato, texto: CGFloat) -> Forma {
        let I = ap.isla
        if !ap.ipad {
            let tope = (ap.ancho - 2 * margen - I.width) / 2
            var lado = m == .escucha ? Tam.escucha : max(Tam.escucha, min(Tam.acompana, medida(texto) + pegado + Tam.aire))
            lado = min(tope, lado)
            let w = I.width + 2 * lado
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
        }
        let maxW = max(Ipad.min, min(Ipad.max, 2 * (ap.ancho / 2 - Ipad.izq) - 10))
        let base = Tam.aire + Tam.rocaIpad + 6 + Tam.pulso + Tam.aire
        let w = m == .escucha ? max(I.width, base)
            : max(I.width, min(maxW, Tam.ipadAcompana, Tam.aire + Tam.rocaIpad + 6 + medida(texto) + Tam.aire))
        return Forma(rect: CGRect(x: ap.ancho / 2 - w / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
    }

    /// Dónde va la roca (AlmaIslaReglas.rocaEn): iPhone, a la izquierda de la isla de la cámara (nunca encima); iPad, a la
    /// izquierda de su isla propia.
    static func rocaEn(_ f: Forma, _ ap: Aparato) -> Roca {
        let I = ap.isla, d = ap.ipad ? Tam.rocaIpad : Tam.rocaIphone
        let cx = ap.ipad ? f.rect.minX + Tam.aire + d / 2 : I.minX - pegado - d / 2
        return Roca(centro: CGPoint(x: cx, y: I.midY), diametro: d)
    }

    /// Dónde va lo de la derecha (el pulso o la línea): x de inicio y ancho, dentro de la forma.
    static func derecha(_ f: Forma, _ ap: Aparato) -> (x: CGFloat, ancho: CGFloat) {
        if !ap.ipad {
            let x = ap.isla.maxX + pegado
            return (x, max(0, f.rect.maxX - Tam.aire - x))
        }
        let x = f.rect.minX + Tam.aire + Tam.rocaIpad + 6
        return (x, max(0, f.rect.maxX - Tam.aire - x))
    }

    /// ¿Cabe entera, en la forma de acompaña de este aparato, una línea que mide `texto` puntos con la letra de la isla? Lo
    /// que Alma dice por su cuenta (no el título de una página) se escribe para que quepa: nunca cortado con «…».
    static func cabe(texto: CGFloat, _ ap: Aparato) -> Bool {
        guard texto.isFinite, texto >= 0 else { return false }
        return derecha(forma(.acompana, ap, texto: texto), ap).ancho + 0.01 >= medida(texto)
    }

    /// La hora de iOS se esconde solo en el iPhone acompañando (la línea llega a ella); escuchando, no llega.
    static func ocultaHora(_ m: Modo?, _ ap: Aparato?) -> Bool { m == .acompana && ap != nil && ap?.ipad == false }

    /// La línea de acompaña: el título de la página (una línea, sin saltos, con tope) o «Leyendo contigo».
    static func linea(titulo: String) -> String {
        let t = titulo.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return t.isEmpty ? "Leyendo contigo" : String(t.prefix(60))
    }

    /// Para VoiceOver: qué es y qué hace tocarla.
    static func etiqueta(_ m: Modo, linea: String) -> String {
        (m == .escucha ? "Alma te escucha" : "Alma está contigo: " + linea) + ". Toca para traerla"
    }

    /// Lo que hacen los toques en la isla: los mismos de la roca del navegador (1: el inicio o la llamada · 2: el chat ·
    /// 3: captura y voz). Más de 3 cuenta como 3.
    static func toques(_ n: Int) -> Int { max(1, min(3, n)) }
    /// Cuánto se espera otro toque antes de contar (s).
    static let entreToques: TimeInterval = 0.32

    /// La página del Hub esconde su botón roca mientras Alma vive en la isla de la app (SANav.enIsla; una sola roca).
    static func jsEnIsla(_ on: Bool) -> String { "window.SANav && SANav.enIsla && SANav.enIsla(\(on))" }
}

extension Notification.Name {
    /// El modo conferencia se encendió o se apagó (Conferencia.emitir): Alma en la isla pasa a escucha o vuelve.
    static let conferenciaCambio = Notification.Name("alma.conferencia.cambio")
}
