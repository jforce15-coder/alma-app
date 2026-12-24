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
/// · presente: en un chat, en el iPhone de pie. Solo la roca, del mismo tamaño que escucha: la hora y la señal se quedan.
/// · acompaña: en iPad y acostado, crece poco hacia los lados con la roca y una línea que cabe entera (lineaQueCabe); y sobre la
///   Cámara y la revisión de un Moment, donde la hora no se ve.
/// · navega: en el navegador (toda página de fuera). La roca y la flecha de abrir a los lados de la cámara, sin llegar a la hora
///   ni a la señal; la frase va debajo de ellas (iPhone) o adentro (iPad y acostado). Tocarla abre el campo (NavegadorIsla).
/// Siempre de una línea (el alto de la isla). La roca nunca encima de la isla de la cámara. Sin isla de verdad (iPhone con
/// muesca o acostado, iPad en ventana), la Isla simulada (Hub Decisión 069: isla(), libre, arriba al centro; la barrita en
/// reposo la pinta IslaSimuladaVista). Lógica pura: la prueba Pruebas/AlmaEnIsla.
enum AlmaEnIslaReglas {
    enum Modo: String { case escucha, presente, acompana, navega }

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
    /// El navegador (navega).
    enum Navega {
        /// Con isla de verdad: lo que sale a cada lado de la cámara. Con dos líneas, la señal empieza a unos 19 pt de la cámara
        /// (medido en el iPhone de Juan, 24-dic-2026); la hora con su dibujito termina a unos 30.
        static let izq: CGFloat = 26, der: CGFloat = 18, roca: CGFloat = 18, pegado: CGFloat = 3
        static let horaLibre: CGFloat = 28, senalLibre: CGFloat = 18
        /// La frase: una pieza más ancha que empieza debajo del renglón de la hora (cubre) y baja esto de la cámara.
        static let frase: CGFloat = 32, fraseAncho: CGFloat = 230, cubre: CGFloat = 4, radio: CGFloat = 17
        /// De una línea (iPad, acostado): en reposo y con la frase; lo de la derecha (la señal de que se abre).
        static let ancha: CGFloat = 250, conFrase: CGFloat = 300, senal: CGFloat = 18
        /// Sin lugar junto a la hora (muesca, botón de inicio): una tira debajo, que la página respeta (bandaNavega).
        static let tira: CGFloat = 28, tiraAncho: CGFloat = 210, rocaTira: CGFloat = 18, aire: CGFloat = 4
        static let tocar: CGFloat = 44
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
    static func banda(_ ap: Aparato?, _ m: Modo? = nil) -> CGFloat {
        guard let ap, ap.libre else { return 0 }
        if let m, chiquita(m, ap) { return bandaNavega(ap) }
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
    static func modo(enInicio: Bool, propia: Bool, conferencia: Bool, llamada: Bool, pantallaLlamada: Bool, chat: Bool = false, navega: Bool = false, conLinea: Bool = true) -> Modo? {
        if enInicio { return nil }
        if navega { return .navega }   // también con la llamada abajo: el campo, las pestañas y salir siguen a la mano
        if conferencia || (llamada && !pantallaLlamada) { return .escucha }
        return propia && !chat ? nil : (conLinea ? .acompana : .presente)
    }

    /// ¿Hay lugar para una línea sin quitar la hora ni la señal? No en el iPhone de pie, con isla o con muesca (Juan,
    /// 24-dic-2026: los avisos chicos «tapan la señal… el texto no sale completo»).
    static func conLinea(_ ap: Aparato?) -> Bool { ap.map { $0.ipad || ($0.libre && !enTira($0)) } ?? true }
    /// Las formas que solo llevan la roca y un punto: a los lados de la cámara, o en la tira debajo de la muesca (navega).
    private static func chiquita(_ m: Modo, _ ap: Aparato) -> Bool { (m == .escucha || m == .presente) && !conLinea(ap) }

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
        if m == .navega || chiquita(m, ap) { return formaNavega(ap, frase: false) }
        if ap.libre {
            // sin cámara en medio (la simulada libre: AlmaIslaReglas.forma, rama virtual): la roca a la izquierda y lo de Alma
            // a su derecha; escucha, del tamaño de la isla; acompaña crece poco
            let d = ap.ipad ? Tam.rocaIpad : Tam.rocaIphone, dentro = Tam.aire + d + 6
            let tope = ap.ipad ? min(ap.ancho - 2 * margen, Tam.ipadAcompana) : min(ap.ancho - 2 * margen, I.width + 2 * Tam.acompana)
            let w = m != .acompana ? max(I.width, dentro + Tam.pulso + Tam.aire) : max(I.width, min(tope, dentro + medida(texto) + Tam.aire))
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
        }
        if !ap.ipad {
            let tope = (ap.ancho - 2 * margen - I.width) / 2
            let lado = min(tope, max(Tam.escucha, min(Tam.acompana, medida(texto) + pegado + Tam.aire)))
            let w = I.width + 2 * lado
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
        }
        let maxW = max(Ipad.min, min(Ipad.max, 2 * (ap.ancho / 2 - Ipad.izq) - 10))
        let base = Tam.aire + Tam.rocaIpad + 6 + Tam.pulso + Tam.aire
        let w = m != .acompana ? max(I.width, base)
            : max(I.width, min(maxW, Tam.ipadAcompana, Tam.aire + Tam.rocaIpad + 6 + medida(texto) + Tam.aire))
        return Forma(rect: CGRect(x: ap.ancho / 2 - w / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
    }

    /// Dónde va la roca (AlmaIslaReglas.rocaEn): iPhone, a la izquierda de la isla de la cámara (nunca encima); iPad, a la
    /// izquierda de su isla propia.
    static func rocaEn(_ f: Forma, _ ap: Aparato, _ m: Modo = .acompana) -> Roca {
        if chiquita(m, ap) { return rocaNavega(f, ap) }
        let I = ap.isla, d = ap.ipad ? Tam.rocaIpad : Tam.rocaIphone
        let cx = ap.ipad || ap.libre ? f.rect.minX + Tam.aire + d / 2 : I.minX - pegado - d / 2
        return Roca(centro: CGPoint(x: cx, y: I.midY), diametro: d)
    }

    /// Dónde va lo de la derecha (el pulso o la línea): x de inicio y ancho, dentro de la forma.
    static func derecha(_ f: Forma, _ ap: Aparato, _ m: Modo = .acompana) -> (x: CGFloat, ancho: CGFloat) {
        if chiquita(m, ap) { return (derechaNavega(f, ap).x - Tam.pulso / 2, Tam.pulso) }
        if !ap.ipad && !ap.libre {
            let x = ap.isla.maxX + pegado
            return (x, max(0, f.rect.maxX - Tam.aire - x))
        }
        let x = f.rect.minX + Tam.aire + (ap.ipad ? Tam.rocaIpad : Tam.rocaIphone) + 6
        return (x, max(0, f.rect.maxX - Tam.aire - x))
    }

    // ── navega: la isla del navegador

    /// ¿Va en una tira debajo de la hora? Con muesca la cámara tapa el centro; con botón de inicio, ahí está la hora.
    static func enTira(_ ap: Aparato) -> Bool { ap.libre && ap.arriba >= 18 }
    /// ¿La frase va adentro, en la misma línea? Solo con isla de verdad sale hacia abajo.
    static func fraseAdentro(_ ap: Aparato) -> Bool { ap.ipad || ap.libre }

    static func formaNavega(_ ap: Aparato, frase: Bool) -> Forma {
        let I = ap.isla, tope = ap.ancho - 2 * margen
        if enTira(ap) {
            let w = min(tope, Navega.tiraAncho)
            // con muesca sale de ella (una sola forma negra); sin muesca, suelta debajo de la hora
            let y = ap.muesca ? 0 : ap.arriba, h = (ap.muesca ? ap.arriba : 0) + Navega.tira
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: y, width: w, height: h), radio: Navega.tira / 2)
        }
        if fraseAdentro(ap) {
            let lugar = ap.libre ? tope : max(Ipad.min, min(tope, 2 * (ap.ancho / 2 - Ipad.izq) - 10))
            let w = min(lugar, frase ? Navega.conFrase : Navega.ancha)
            return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: I.minY, width: w, height: I.height), radio: I.height / 2)
        }
        return Forma(rect: CGRect(x: I.minX - Navega.izq, y: I.minY, width: I.width + Navega.izq + Navega.der, height: I.height), radio: I.height / 2)
    }
    /// Con isla de verdad, la pieza de la frase: debajo de la hora y la señal, nunca encima. Las demás la dicen adentro.
    static func globoNavega(_ ap: Aparato) -> Forma? {
        guard !fraseAdentro(ap) else { return nil }
        let w = min(ap.ancho - 2 * margen, Navega.fraseAncho), y = ap.isla.maxY - Navega.cubre
        return Forma(rect: CGRect(x: (ap.ancho - w) / 2, y: y, width: w, height: Navega.cubre + Navega.frase), radio: Navega.radio)
    }

    /// Lo de la derecha: que se abre, o el aviso de una página sin cifrar. Un candado se leía como «bloqueado» (Juan,
    /// 24-dic-2026: «No puedo hacer click en la isla aparece un candado»); que es segura lo dice el campo abierto.
    static func senalNavega(segura: Bool) -> String { segura ? "chevron.down" : "exclamationmark.triangle.fill" }

    /// La línea de la roca y de la señal: la de la cámara, o la tira.
    private static func lineaNavega(_ f: Forma, _ ap: Aparato) -> CGFloat { enTira(ap) ? f.rect.maxY - Navega.tira / 2 : ap.isla.midY }
    static func rocaNavega(_ f: Forma, _ ap: Aparato) -> Roca {
        let d = enTira(ap) ? Navega.rocaTira : fraseAdentro(ap) ? Tam.rocaIpad : Navega.roca
        let cx = fraseAdentro(ap) ? f.rect.minX + Tam.aire + d / 2 : ap.isla.minX - Navega.pegado - d / 2
        return Roca(centro: CGPoint(x: cx, y: lineaNavega(f, ap)), diametro: d)
    }
    /// La señal, a la derecha y en la misma línea.
    static func derechaNavega(_ f: Forma, _ ap: Aparato) -> CGPoint {
        CGPoint(x: fraseAdentro(ap) ? f.rect.maxX - Tam.aire - Navega.senal / 2 : ap.isla.maxX + Navega.der / 2, y: lineaNavega(f, ap))
    }
    /// Dónde va lo que dice: entre la roca y la señal o, con isla de verdad, debajo de la cámara.
    static func textoNavega(_ f: Forma, _ ap: Aparato) -> CGRect {
        if let g = globoNavega(ap) { return CGRect(x: g.rect.minX + aire, y: ap.isla.maxY, width: g.rect.width - 2 * aire, height: Navega.frase) }
        let r = rocaNavega(f, ap), x0 = r.centro.x + r.diametro / 2 + 6, x1 = derechaNavega(f, ap).x - Navega.senal / 2 - 4
        let alto = enTira(ap) ? Navega.tira : f.rect.height
        return CGRect(x: x0, y: f.rect.maxY - alto, width: max(0, x1 - x0), height: alto)
    }
    /// Lo que la página baja para no quedar debajo de la isla del navegador en reposo, ni de donde se toca.
    static func bandaNavega(_ ap: Aparato) -> CGFloat {
        guard fraseAdentro(ap) else { return 0 }
        let ocupa = enTira(ap) ? formaNavega(ap, frase: false).rect.maxY - ap.arriba + Navega.aire : 0
        return max(ocupa, Navega.tocar - ap.arriba)
    }
    /// Donde se toca: 44 de alto o más, hasta donde empieza la página (sin quitarle toques) y, mientras habla, también la frase.
    /// Con isla de verdad casi todo queda en la barra de estado: si iOS se queda con ese toque, están puertaArriba y el
    /// cuadro de abajo (BarraNavegador), que no depende de ella.
    static func toqueNavega(_ f: Forma, _ ap: Aparato, frase: Bool = false) -> CGRect {
        let abajo = ap.arriba + bandaNavega(ap)
        if frase, let g = globoNavega(ap) { return f.rect.union(g.rect).union(CGRect(x: f.rect.minX, y: 0, width: f.rect.width, height: abajo)) }
        let y = fraseAdentro(ap) ? max(0, min(f.rect.minY, abajo - Navega.tocar)) : 0   // con isla de verdad, desde el borde
        return CGRect(x: f.rect.minX, y: y, width: f.rect.width, height: abajo - y)
    }
    /// iOS convierte un toque arriba en «subir al inicio». Si la página ya estaba arriba (y no acaba de llegar: el segundo toque
    /// de quien sube), no hay nada que subir: abre el campo. Solo con isla de verdad.
    static let quietaArriba: TimeInterval = 0.8
    static func puertaArriba(_ ap: Aparato) -> Bool { !fraseAdentro(ap) }
    static func abreArriba(enTope: Bool, hace: TimeInterval, ocupado: Bool) -> Bool { enTope && !ocupado && hace >= quietaArriba }
    /// El navegador siempre tiene su isla, también si no se sabe cuál es la del aparato: una tira debajo de la hora.
    static func siempre(_ ap: Aparato?, ancho: CGFloat, arriba: CGFloat) -> Aparato {
        if let ap { return ap }
        let a = max(18, arriba)
        return Aparato(ipad: false, ancho: ancho, arriba: a, isla: CGRect(x: (ancho - Simulada.iphone.width) / 2, y: 0, width: Simulada.iphone.width, height: a),
                       simulada: true, libre: true)
    }

    /// ¿Cabe entera, en la forma de acompaña de este aparato, una línea que mide `texto` puntos con la letra de la isla? Lo
    /// que Alma dice por su cuenta (no el título de una página) se escribe para que quepa: nunca cortado con «…».
    static func cabe(texto: CGFloat, _ ap: Aparato) -> Bool {
        guard texto.isFinite, texto >= 0 else { return false }
        return derecha(forma(.acompana, ap, texto: texto), ap).ancho + 0.01 >= medida(texto)
    }

    /// La línea de Alma sin cortar: el título si cabe entero; si no, «Leyendo contigo»; si tampoco, nada. mide: su ancho en la
    /// letra de la isla.
    static func lineaQueCabe(titulo: String, _ ap: Aparato, mide: (String) -> CGFloat) -> String {
        [linea(titulo: titulo), linea(titulo: "")].first { cabe(texto: mide($0), ap) } ?? ""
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
    static func etiqueta(_ m: Modo, linea: String, segura: Bool = true) -> String {
        if m == .navega { return "Alma. Pide, busca o navega." + (linea.isEmpty ? "" : " Estás en " + linea + (segura ? "" : ". Página no segura")) }
        if m == .presente || linea.isEmpty && m == .acompana { return "Alma está contigo. Toca para traerla" }
        return (m == .escucha ? "Alma te escucha" : "Alma está contigo: " + linea) + ". Toca para traerla"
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
