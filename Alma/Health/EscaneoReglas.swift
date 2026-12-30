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
    /// La cámara que no arranca: cada cuánto se mira su estado, cuánto se espera y qué se dice. Nunca una espera sin fin.
    static let pasoVigia: Double = 0.5
    static let esperaCamara: Double = 12
    static let camaraPegada = "La cámara no arrancó. Cierra las apps que estén usando la cámara y prueba otra vez. Si sigue igual, cierra Alma y vuelve a abrirla."
    static func camaraSePego(lista: Bool, segundos: Double) -> Bool { !lista && segundos >= esperaCamara }

    static func progreso(_ f: Double) -> String {
        guard f.isFinite else { return "0 %" }
        return "\(Int((min(1, max(0, f)) * 100).rounded(.down))) %"
    }

    /// Cada parte tiene su carpeta y un solo escaneo: repetirlo reemplaza el anterior solo cuando el nuevo terminó bien.
    static func carpeta(_ p: EscaneoParte, enCurso: Bool) -> String { p.rawValue + (enCurso ? "-nuevo" : "") }
    static let archivo = "modelo.usdz"

    /// La cámara de Apple puede seguir escribiendo fotos un momento después de cancelar: la limpieza de lo que quedó a medias
    /// se repite sola estos segundos después de soltar un escaneo.
    static let repasos: [Double] = [3, 10]
    static let noSeBorro = "No se pudo borrar todo. Reinicia el teléfono y vuelve a borrarlo."

    /// Qué carpetas se borran. Lo normal: lo guardado y lo que quedó a medias. Solo en curso: lo que quedó a medias (al salir
    /// o al fallar un escaneo). Solo guardado: el modelo y nada más, sin tocar un escaneo que otra ventana tenga a medias.
    static func carpetasQueBorra(_ p: EscaneoParte, soloEnCurso: Bool, soloGuardado: Bool) -> [String] {
        if soloEnCurso { return [carpeta(p, enCurso: true)] }
        if soloGuardado { return [carpeta(p, enCurso: false)] }
        return [carpeta(p, enCurso: false), carpeta(p, enCurso: true)]
    }
    /// La pregunta antes de borrar dice qué se borra.
    static func preguntaBorrar(_ p: EscaneoParte) -> String { p == .cara ? "¿Borrar el escaneo de tu cara?" : "¿Borrar el escaneo de tu cuerpo?" }

    /// La tapa de privacidad, una sola cuenta para la pantalla del escaneo y el avatar de Health: el cuerpo se tapa si esta
    /// ventana no está al frente, o si la pantalla se graba o se duplica. Con una sola ventana abierta, que la app esté al
    /// frente es lo mismo que la ventana lo esté; con varias, cada ventana responde por la suya.
    static func tapada(ventanaAlFrente: Bool, appAlFrente: Bool, ventanas: Int, grabando: Bool) -> Bool {
        let alFrente = ventanaAlFrente || (appAlFrente && ventanas <= 1)
        return !alFrente || grabando
    }
}

/// Por dónde se entra a la pantalla del escaneo: desde el principio, o directo a repetir una parte (desde el avatar de Health).
enum EscaneoEntrada: Identifiable, Equatable {
    case inicio, repetir(EscaneoParte)
    var id: String {
        switch self {
        case .inicio: return "inicio"
        case .repetir(let p): return "repetir-" + p.rawValue
        }
    }
    /// La parte que ya viene elegida. nil = la persona elige.
    var parte: EscaneoParte? {
        if case .repetir(let p) = self { return p }
        return nil
    }
}

/// Tu avatar en Health (Juan, 28-dic-2026: «la persona debería poder verse a ellos mismos»): el modelo guardado, dentro de su
/// cubo, sobre fondo claro y saliendo de la neblina. En Health solo se ve la silueta (Juan, 28-dic-2026: «todo el cuerpo como
/// oscurecido, como que está todo el cuerpo en sombra y todo lo demás iluminado y con el fog»): sin piel ni textura, solo la
/// forma. Aquí va la cuenta, sin pantalla: cuál se muestra, qué tan oscura, hasta dónde sube la neblina, cómo abre, cuánto gira,
/// cuánto se acerca y cómo respira. El modelo se lleva a altura 1 (pies en 0, coronilla en 1): sirve para cualquier persona.
/// Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md).
enum AvatarReglas {
    /// El cuerpo manda; si solo hay cara, la cara. Sin ninguno, el cubo de la portada invita a escanearse.
    static func parte(hayCuerpo: Bool, hayCara: Bool) -> EscaneoParte? {
        if hayCuerpo { return .cuerpo }
        return hayCara ? .cara : nil
    }

    /// Alto del cubo cuando nadie le da uno (pt): en la portada de Health llena la pantalla (Juan, 29-dic-2026: «la página
    /// principal de Health… va a ser el 3D»). Y cuánto del cubo cubre la neblina, contado desde abajo: de lejos tapa de la
    /// cintura para abajo; de cerca aclara el pecho y deja la cabeza y los hombros oscuros.
    static let alto = 440.0, neblina = 0.58
    /// El degradado de la neblina, de su borde de arriba (0) al piso del cubo (1): nada, media, casi toda, toda.
    static let neblinaParadas: [(en: Double, alfa: Double)] = [(0, 0), (0.5, 0.55), (0.85, 0.96), (1, 1)]
    /// Hasta qué altura del modelo (0 pies, 1 coronilla) llega la neblina con la cámara a esa distancia.
    static func neblinaLlega(_ p: EscaneoParte, distancia d: Double, forma f: Double = 1) -> Double {
        let medio = d * tan(lente / 2 * Double.pi / 180)
        return altura(p, distancia: d, forma: f) - medio + neblina * 2 * medio
    }

    // MARK: La silueta

    /// El gris del cuerpo en sombra (0 negro, 1 blanco) y la fuerza de cada una de las dos luces de contra, que vienen de
    /// atrás y de los lados y apenas aclaran el borde (1 = igual que la luz pareja que deja el cuerpo en su gris).
    static let silueta = 0.07, contra = 1.3
    /// El gris que se ve cuando a ese gris le llega esa cantidad de luz (la cuenta se hace en luz, no en el número del color).
    static func gris(_ g: Double, luz: Double) -> Double {
        guard g.isFinite, luz.isFinite else { return 0 }
        let c = min(1, max(0, g))
        let lineal = c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        let l = min(1, max(0, lineal * max(0, luz)))
        return l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055
    }

    // MARK: Cómo abre

    /// Abre de perfil, un poco de tres cuartos: 75 grados desde el frente.
    static let perfil = 75 * Double.pi / 180
    /// El giro con que abre. El escaneo no dice dónde está el frente: se supone que el lado ancho son los hombros. Si el
    /// modelo es más ancho que hondo está de frente (o de espaldas) y se gira hasta el perfil; si no, ya está casi de perfil.
    static func giroInicial(ancho: Double, fondo: Double) -> Double {
        guard ancho.isFinite, fondo.isFinite else { return perfil }
        return ancho >= fondo ? perfil : perfil - Double.pi / 2
    }
    /// Abre acercado, hasta el pecho; con dos dedos se aleja hasta el cuerpo entero.
    static func distanciaInicial(_ p: EscaneoParte, forma f: Double = 1) -> Double { cerca(p, forma: f) }

    /// El cubo está a la vista si algo de él cae dentro de la pantalla.
    static func aLaVista(arriba: Double, abajo: Double, pantalla: Double) -> Bool { abajo > 0 && arriba < pantalla }
    /// El modelo solo se dibuja y respira cuando de verdad se ve: sin tapa de privacidad y con el cubo a la vista.
    static func corre(tapada: Bool, aLaVista: Bool) -> Bool { !tapada && aLaVista }

    // MARK: Acercar y alejar (dos dedos)

    /// El lente de la cámara, en grados de alto.
    static let lente = 30.0
    /// La forma del cubo: su ancho entre su alto (1 = cuadrado; un teléfono de pie, cerca de 0,46; acostado, cerca de 2,2).
    /// Con medidas rotas, cuadrado; y nunca tan angosta ni tan ancha que la cámara se vaya lejísimos.
    static func forma(ancho: Double, alto: Double) -> Double {
        guard ancho.isFinite, alto.isFinite, ancho > 0, alto > 0 else { return 1 }
        return min(4, max(0.25, ancho / alto))
    }
    /// Lo que siempre tiene que entrar a lo ancho, en alturas del modelo: de lejos, el cuerpo con los brazos; de cerca, los
    /// hombros. En un cubo angosto (la portada en un teléfono de pie) la cámara se aleja lo justo para que no se corten.
    static func anchoQueEntra(_ p: EscaneoParte) -> (lejos: Double, cerca: Double) { p == .cuerpo ? (lejos: 0.5, cerca: 0.3) : (lejos: 1.0, cerca: 0.55) }
    /// Cuánto de la altura entra en el cuadro: de lejos, el cuerpo entero con aire; de cerca, de la coronilla al pecho. En un
    /// cubo cuadrado o más ancho es eso mismo; en uno angosto entra más altura, para que a lo ancho quepa `anchoQueEntra`.
    static func cuadro(_ p: EscaneoParte, forma f: Double = 1) -> (lejos: Double, cerca: Double) {
        let base = p == .cuerpo ? (lejos: 1.15, cerca: 0.38) : (lejos: 1.3, cerca: 0.7)
        guard f.isFinite, f > 0 else { return base }
        let a = anchoQueEntra(p)
        let lejos = max(base.lejos, a.lejos / f)
        return (lejos: lejos, cerca: min(lejos, max(base.cerca, a.cerca / f)))
    }
    /// A qué altura mira la cámara de cerca: en un cuerpo, a la cara; en una cara sola, a su centro.
    static func miraCerca(_ p: EscaneoParte) -> Double { p == .cuerpo ? 0.84 : 0.5 }
    private static func distancia(cuadro c: Double) -> Double { c / 2 / tan(lente / 2 * Double.pi / 180) }
    static func lejos(_ p: EscaneoParte, forma f: Double = 1) -> Double { distancia(cuadro: cuadro(p, forma: f).lejos) }
    static func cerca(_ p: EscaneoParte, forma f: Double = 1) -> Double { distancia(cuadro: cuadro(p, forma: f).cerca) }

    /// Abrir los dedos acerca y cerrarlos aleja, lo mismo que crece el pellizco; nunca pasa de cuerpo entero ni del pecho.
    static func distancia(_ p: EscaneoParte, desde d: Double, pellizco: Double, forma f: Double = 1) -> Double {
        let l = lejos(p, forma: f), c = cerca(p, forma: f)
        guard d.isFinite, pellizco.isFinite, pellizco > 0 else { return l }
        return min(l, max(c, d / pellizco))
    }
    /// A qué altura mira la cámara según la distancia: de lejos al centro del cuerpo; al acercarse sube hacia la cara.
    static func altura(_ p: EscaneoParte, distancia d: Double, forma f: Double = 1) -> Double {
        let l = lejos(p, forma: f), c = cerca(p, forma: f)
        guard d.isFinite, l - c > 1e-9 else { return 0.5 }
        return 0.5 + (miraCerca(p) - 0.5) * min(1, max(0, (l - d) / (l - c)))
    }
    /// Cuando cambia la forma del cubo (el teléfono se gira): si nadie lo acercó ni lo alejó, vuelve a abrir como abre; si
    /// ya lo movieron, se queda donde estaba, dentro de lo que ahora cabe.
    static func distancia(_ p: EscaneoParte, desde d: Double, movida: Bool, forma f: Double) -> Double {
        movida ? distancia(p, desde: d, pellizco: 1, forma: f) : distanciaInicial(p, forma: f)
    }

    // MARK: Girar (un dedo)

    /// El arrastre es un giro si va más de lado que de arriba abajo: lo vertical se le deja a la página, que sigue bajando.
    static func esGiro(dx: Double, dy: Double) -> Bool { dx.isFinite && dy.isFinite && abs(dx) > abs(dy) }
    /// Solo gira de lado: arrastrar el ancho del cubo es media vuelta.
    static func giro(desde a: Double, arrastre dx: Double, ancho: Double) -> Double {
        guard a.isFinite else { return 0 }
        guard dx.isFinite, ancho.isFinite, ancho > 0 else { return a }
        return a + dx / ancho * Double.pi
    }
    /// Inercia suave: al soltarlo sigue girando y se frena solo en este tiempo (s). La velocidad tiene tope (rad/s).
    static let inercia = 1.5, velocidadMaxima = 9.0
    /// La velocidad del dedo al soltar (pt/s), en giro (rad/s). Con Reducir movimiento se queda donde se soltó.
    static func velocidad(_ v: Double, ancho: Double, quieto: Bool) -> Double {
        guard !quieto, v.isFinite, ancho.isFinite, ancho > 0 else { return 0 }
        return min(velocidadMaxima, max(-velocidadMaxima, v / ancho * Double.pi))
    }
    /// Dónde va el giro `t` segundos después de soltarlo: arranca a la velocidad del dedo y llega a cero sin salto.
    static func giro(desde a: Double, velocidad v: Double, t: Double) -> Double {
        guard a.isFinite else { return 0 }
        guard v.isFinite, t.isFinite else { return a }
        let x = min(1, max(0, t / inercia)), falta = 1 - x
        return a + v * inercia / 3 * (1 - falta * falta * falta)
    }

    // MARK: Respirar

    /// Respira «con el mismo ritmo que respira Alma»: el ciclo y la curva (1 − cos) / 2 de la roca (RocaPulso), apenas un
    /// 1,2 % más grande al inspirar. Con Reducir movimiento, quieto.
    static let ciclo = RocaPulso.periodo, respiro = 0.012
    static func respira(_ t: Double, quieto: Bool) -> Double { quieto ? 1 : 1 + respiro * RocaPulso.fase(t) }
}
