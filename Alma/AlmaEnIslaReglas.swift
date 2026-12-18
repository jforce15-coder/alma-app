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
/// Siempre de una línea (el alto de la isla). La roca nunca encima de la isla de la cámara. Sin isla de verdad (iPhone con
/// muesca o acostado, iPad en ventana), la Isla simulada (Hub Decisión 069: isla(), libre, arriba al centro; la barrita en
/// reposo la pinta IslaSimuladaVista). Lógica pura: la prueba Pruebas/AlmaEnIsla.
enum AlmaEnIslaReglas {
    enum Modo: String { case escucha, acompana }

    /// Dónde vive la isla: el iPhone con isla (la de la cámara) o el iPad (una isla propia al centro de la barra de estado).
    /// simulada: la pinta Alma (no es la Dynamic Island de verdad: Hub Decisión 069); libre: la simulada arriba al centro,
    /// debajo de la zona segura (o colgada de la muesca), fuera de la franja de la barra de estado del iPad.
    struct Aparato: Equatable {
        let ipad: Bool
        let ancho: CGFloat
        let arriba: CGFloat
        let isla: CGRect
        var simulada = false
        var libre = false
        /// La simulada libre colgada de la muesca (iPhone con muesca de pie): crece a los lados y llega a la hora.
        var muesca = false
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
            // plegada, la isla mide EXACTAMENTE la barra de estado (la zona segura de arriba) y vive en ella, pegada arriba
            // (Juan, 17-dic-2026: «el island bar tiene que ser de la misma altura que… la batería, el Wi-Fi, la hora»).
            // Hub Decisión 087 (docs/decisiones/087-los-4-del-tamano-de-los-semaforos.md), AlmaIslaReglas.aparato.
            return Aparato(ipad: true, ancho: ancho, arriba: arriba, isla: CGRect(x: ancho / 2 - Ipad.base / 2, y: 0, width: Ipad.base, height: arriba),
                           simulada: true)
        }
        return nil
    }

    // ── La Isla simulada (Hub Decisión 069, docs/decisiones/069-isla-simulada.md; Juan, 16-dic-2026: «en mi iPad ya no viene
    // el Island Bar… vamos a hacer un Island Bar simulado para las pantallas que no lo tienen… siempre arriba en el centro…
    // súper elástico… siempre regresa a su estado original, que es la barrita»). La misma regla que AlmaIslaReglas.isla, con
    // los mismos números (los revisa .github/isla-reglas.js del Hub).

    /// La isla libre (AlmaIslaReglas.VIRTUAL): su aire de arriba, sus tamaños y dónde cuelga de la muesca.
    /// La barra de estado de Apple en el iPad: el alto de la isla plegada cuando no hay barra visible (Hub BARRA_ESTADO,
    /// Decisión 087).
    static let barraEstado: CGFloat = 24

    enum Simulada {
        static let y: CGFloat = 6
        static let iphone = CGSize(width: 126, height: 37.33)
        static let ancha = CGSize(width: 64, height: 26)
        static let muesca: CGFloat = 26
        /// El filo de la barrita en oscuro (para que se lea sobre un fondo oscuro).
        static let filo: Double = 0.18
    }
    /// Las pantallas con Dynamic Island (AlmaIslaReglas.PANTALLAS_CON_ISLA), en pt de pie.
    static let pantallasConIsla: [CGSize] = [CGSize(width: 393, height: 852), CGSize(width: 402, height: 874), CGSize(width: 420, height: 912),
                                             CGSize(width: 430, height: 932), CGSize(width: 440, height: 956)]
    static func tieneIslaReal(_ p: CGSize) -> Bool {
        let a = min(p.width, p.height), b = max(p.width, p.height)
        return pantallasConIsla.contains { $0.width == a && $0.height == b }
    }

    /// LA regla de qué isla hay (AlmaIslaReglas.isla): la de verdad (iPhone con Dynamic Island de pie) o la simulada (la
    /// franja del iPad, o libre: iPhone con muesca, cualquier iPhone acostado, iPad en ventana, la app en la computadora).
    /// Nunca junto a una Dynamic Island de pie (nunca dos islas). pantalla: el tamaño de la pantalla (no de la ventana).
    static func isla(ancho: CGFloat, alto: CGFloat, arriba: CGFloat, pantalla: CGSize) -> Aparato? {
        if let ap = aparato(ancho: ancho, alto: alto, arriba: arriba) { return ap }
        guard ancho > 0 else { return nil }
        if tieneIslaReal(pantalla) && alto > ancho { return nil }
        let t = ancho >= 600 ? Simulada.ancha : Simulada.iphone
        let a = max(0, arriba)
        let cuelga = ancho < 600 && alto > ancho && a >= 40   // sale de la muesca: una sola forma negra
        // Decisión 087 (Juan, 17-dic-2026): plegada, la isla vive EN la barra de estado y mide su alto exacto, pegada arriba
        // (con muesca, sale de la muesca misma). Sin barra de estado (acostado, en ventana), del alto de la del iPad
        // (barraEstado). Nunca se monta debajo. La misma regla que AlmaIslaReglas.isla del Hub.
        let h = a >= 18 ? a : barraEstado
        return Aparato(ipad: ancho >= 600, ancho: ancho, arriba: a, isla: CGRect(x: (ancho - t.width) / 2, y: 0, width: t.width, height: h),
                       simulada: true, libre: true, muesca: cuelga)
    }

    /// Lo que ocupa la isla libre debajo de la zona segura (AlmaIslaReglas.banda): la página le deja ese lugar.
    static func banda(_ ap: Aparato?) -> CGFloat {
        guard let ap, ap.libre else { return 0 }
        // dentro de la barra de estado no empuja nada; sin ella, su alto y su aire (Hub AlmaIslaReglas.banda, Decisión 087)
        let b = ap.isla.maxY - ap.arriba
        return b > 0.01 ? b + Simulada.y : 0
    }

    /// Las páginas del Hub que pintan su propia isla (el inicio: js/alma-isla.js; la Sala de Alma y Pagar, su isla virtual):
    /// ahí la app no pone la barrita ni baja la página (nunca dos islas).
    static let paginasConIsla = ["/alma/inicio.html", "/sala/", "/pagar/"]
    static func paginaConIsla(_ direccion: String) -> Bool {
        guard let u = URL(string: direccion), let h = u.host?.lowercased(), h == "spacioam.com" || h.hasSuffix(".spacioam.com") else { return false }
        return paginasConIsla.contains { u.path == $0 || u.path.hasPrefix($0) || (u.path + "/") == $0 }
    }

    /// La barrita: la isla misma, sin nadie adentro (AlmaIslaReglas.forma sin aviso).
    static func barrita(_ ap: Aparato) -> Forma { Forma(rect: ap.isla, radio: ap.isla.height / 2) }

    /// La elasticidad de la isla simulada (AlmaIslaReglas.ELASTICA): el resorte de la roca, al máximo. ms y hz son del reloj de
    /// la roca (a la base de 0,6: aquí se estiran); amort es el bamboleo de la gelatina de roca.json (la roca usa 0,36).
    enum Elastica {
        static let ms: Double = 1000
        static let hz: Double = 3.6
        static let amort: Double = 0.22
        static let ritmo: Double = 0.6
        /// El resorte en segundos de verdad: rigidez (2π·hz)² y amortiguación 2·z·√rigidez, de masa 1 (lo que pide SwiftUI).
        static var rigidez: Double { let w = 2 * Double.pi * hz * ritmo; return w * w }
        static var amortiguacion: Double { 2 * amort * rigidez.squareRoot() }
        /// Con reducir movimiento: cambia de tamaño suave, sin rebote (s de verdad).
        static let suaveS: Double = 0.42 / 0.6
    }
    /// El golpe háptico de la isla simulada (Puente «isla», golpe): «aviso» al llegar uno, «vuelve» al recogerse. Devuelve la
    /// fuerza (0…1) y si es firme; nil: nada.
    static func golpe(_ que: String?) -> (fuerza: Double, firme: Bool)? {
        switch que {
        case "aviso": return (0.75, true)
        case "vuelve": return (0.4, false)
        default: return nil
        }
    }

    /// ¿Alma en la isla y de qué tamaño? En el inicio no (la pinta la página). Con el modo conferencia o la llamada con su
    /// pantalla abajo, escucha (en toda página). Leyendo una página de fuera (el navegador), acompaña. Las pantallas propias
    /// de Spacio AM (la Cocina, Los 4…) son la app, no el navegador: sin llamada, su roca de siempre (propia).
    /// chat: una pantalla de chat de Spacio AM (paginaChat): Alma vive en la isla y no tapa el encabezado (Juan, 17-dic-2026:
    /// «en pantallas como esta, me gustaría que Alma viviera en el Island Bar para que no interrumpiera con la pantalla»).
    static func modo(enInicio: Bool, propia: Bool, conferencia: Bool, llamada: Bool, pantallaLlamada: Bool, chat: Bool = false) -> Modo? {
        if enInicio { return nil }
        if conferencia || (llamada && !pantallaLlamada) { return .escucha }
        return propia && !chat ? nil : .acompana
    }

    /// Las pantallas de chat del Hub (la Bandeja: las conversaciones con huéspedes y equipo): Alma en la isla, nunca encima de
    /// la flecha de volver ni de la foto. Solo en hub.spacioam.com.
    static let paginasChat = ["/alma/bandeja.html", "/alma/conversaciones.html"]
    static func paginaChat(_ direccion: String) -> Bool {
        guard let u = URL(string: direccion), u.host?.lowercased() == "hub.spacioam.com" else { return false }
        return paginasChat.contains(u.path)
    }

    private static func medida(_ x: CGFloat) -> CGFloat { x.isFinite ? ceil(max(0, x)) + 1 : 1 }

    /// LA forma de Alma en la isla (la misma de AlmaIslaReglas.forma con alma): siempre del alto de la isla.
    /// texto: lo que mide la línea (pt); con escucha no cuenta.
    static func forma(_ m: Modo, _ ap: Aparato, texto: CGFloat) -> Forma {
        let I = ap.isla
        if ap.libre {
            // sin cámara en medio (la simulada libre: AlmaIslaReglas.forma, rama virtual): la roca a la izquierda y lo de Alma
            // a su derecha; escucha, del tamaño de la isla; acompaña crece poco
            let d = ap.ipad ? Tam.rocaIpad : Tam.rocaIphone, dentro = Tam.aire + d + 6
            let tope = ap.ipad ? min(ap.ancho - 2 * margen, Tam.ipadAcompana) : min(ap.ancho - 2 * margen, I.width + 2 * Tam.acompana)
            let w = m == .escucha ? max(I.width, dentro + Tam.pulso + Tam.aire) : max(I.width, min(tope, dentro + medida(texto) + Tam.aire))
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
        }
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
        let cx = ap.ipad || ap.libre ? f.rect.minX + Tam.aire + d / 2 : I.minX - pegado - d / 2
        return Roca(centro: CGPoint(x: cx, y: I.midY), diametro: d)
    }

    /// Dónde va lo de la derecha (el pulso o la línea): x de inicio y ancho, dentro de la forma.
    static func derecha(_ f: Forma, _ ap: Aparato) -> (x: CGFloat, ancho: CGFloat) {
        if !ap.ipad && !ap.libre {
            let x = ap.isla.maxX + pegado
            return (x, max(0, f.rect.maxX - Tam.aire - x))
        }
        let x = f.rect.minX + Tam.aire + (ap.ipad ? Tam.rocaIpad : Tam.rocaIphone) + 6
        return (x, max(0, f.rect.maxX - Tam.aire - x))
    }

    /// ¿Cabe entera, en la forma de acompaña de este aparato, una línea que mide `texto` puntos con la letra de la isla? Lo
    /// que Alma dice por su cuenta (no el título de una página) se escribe para que quepa: nunca cortado con «…».
    static func cabe(texto: CGFloat, _ ap: Aparato) -> Bool {
        guard texto.isFinite, texto >= 0 else { return false }
        return derecha(forma(.acompana, ap, texto: texto), ap).ancho + 0.01 >= medida(texto)
    }

    /// La hora de iOS se esconde solo en el iPhone acompañando (la línea llega a ella); escuchando, no llega.
    /// La simulada colgada de la muesca también llega a la hora (Hub AlmaIslaReglas.escondeHora); la del iPad y la libre de
    /// debajo de la zona segura, nunca.
    static func ocultaHora(_ m: Modo?, _ ap: Aparato?) -> Bool {
        guard m == .acompana, let ap else { return false }
        return (!ap.ipad && !ap.simulada) || ap.muesca
    }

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
