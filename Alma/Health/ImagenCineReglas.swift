import Foundation

/// La imagen de cine del 3D de Body y de Health (Juan, 30-dic-2026: «Todo debe verse cinemático», con el pedido de subir la imagen
/// a nivel de cine en tiempo real; y el mismo día: «Utiliza gobos en tus renders para crear sombras interesantes»). Una sola
/// receta para las escenas de cuerpo: luz de ambiente por imagen, materiales físicos, sombra de contacto y oclusión, neblina con
/// profundidad, reflejos del cielo, HDR con exposición fija, brillo suave, suavizado, desenfoque por movimiento y la luz principal con su
/// plantilla. Aquí van las cuentas, sin pantalla (Pruebas/ImagenCine): qué nivel le toca al aparato, qué lleva cada nivel en cada
/// lugar y cómo se dibujan, por código, el cielo, las plantillas y el relieve (sin archivos de nadie). Quien las pone en la
/// escena es ImagenCineEscena.
///   · Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md): en Health el cuerpo sigue en sombra. La luz principal y
///     su plantilla caen en el piso y en la pared, nunca en el cuerpo (`alCuerpo` es falso en los dos lugares de Health).
///   · Juan quiere nitidez: no hay desenfoque de fondo, y con «Reducir movimiento» no hay desenfoque por movimiento ni brisa.
///   · Sala limpia (Decisión 244 del Hub): receta propia, con lo que trae SceneKit; ni código ni texturas de terceros.
enum ImagenCineNivel: Int, CaseIterable, Comparable {
    case bajo = 0, medio, alto
    static func < (a: ImagenCineNivel, b: ImagenCineNivel) -> Bool { a.rawValue < b.rawValue }
}

/// Dónde se dibuja un cuerpo en 3D.
enum ImagenCineLugar: CaseIterable {
    /// La portada de Health: la silueta, a pantalla completa, con su escenario (piso y pared claros).
    case health
    /// Los cubos chicos de Health (elegir avatar, revisar uno nuevo): la silueta sobre la página, sin escenario.
    case healthChico
    /// La figura de Alma que hace el ejercicio: va sobre la página o sobre la cámara, así que su fondo queda transparente.
    case coach
    /// El modelo con su piel, lo realista (lo de Body): a pantalla completa, con su escenario.
    case body

    /// La escena pinta su propio fondo (piso, pared y neblina). Si no, se dibuja encima de la página.
    var escenario: Bool { self == .health || self == .body }
    /// En Health solo se ve la silueta (Decisión 247 del Hub).
    var silueta: Bool { self == .health || self == .healthChico }
}

/// La plantilla que va delante de la luz principal y le da forma a su sombra (un «gobo»).
enum ImagenCinePlantilla: CaseIterable { case ventana, persiana, hojas }

/// Lo que se sabe del aparato en este momento.
struct ImagenCineAparato: Equatable {
    /// Memoria del aparato, en GB, y sus núcleos.
    var memoria: Double, nucleos: Int
    /// Ahorro de batería encendido.
    var ahorro = false
    /// ProcessInfo.thermalState: 0 normal, 1 tibio, 2 serio, 3 crítico.
    var calor = 0
}

/// Lo que lleva una escena: cada número es el de su propiedad en SceneKit. Las medidas de largo van en alturas del cuerpo.
struct ImagenCineReceta: Equatable {
    // Suavizado
    var muestras = 4, temporal = false
    // HDR con curva de tono y exposición fija
    var hdr = true, exposicion = 0.0, puntoBlanco = 1.0, contraste = 0.0, saturacion = 1.0
    // Brillo suave y viñeta
    var brillo = 0.0, brilloUmbral = 0.95, brilloRadio = 8.0, vineta = 0.0
    // Oclusión de ambiente y sombra de contacto
    var oclusion = 0.0, oclusionRadio = 0.12, contacto = 0.0
    // Luz de ambiente por imagen (el cielo)
    var ambiente = 1.0, cielo = 128
    // Luz principal: fuerza, calidez (kelvin), apertura del cono y si alumbra al cuerpo
    var principal = 0.0, calidez = 5200.0, cono = 36.0, alCuerpo = false
    // Su sombra
    var sombra = false, sombraMapa = 1024, sombraMuestras = 8, sombraRadio = 4.0, sombraFuerza = 0.45
    // Su plantilla: cuál, qué tanto oscurece (0 nada, 1 negro) y si se mece como con brisa
    var plantilla: ImagenCinePlantilla?, plantillaFuerza = 0.0, plantillaLado = 256, brisa = false
    // Materiales físicos del piso y la pared: qué tan claro es su papel (1 = el de la página), cuánto de eso lleva el piso,
    // cuánta luz propia tienen (para que el fondo nunca quede oscuro), rugosidad y relieve
    var papel = 1.0, piso = 1.0, fondo = 0.0, rugosidad = 0.9, relieve = 0.0
    // Neblina con profundidad
    var neblina = false
    // Desenfoque por movimiento
    var movimiento = 0.0
}

enum ImagenCineReglas {
    // MARK: El nivel

    /// El nivel de fábrica según el aparato: alto con 6 GB o más y 6 núcleos; medio con 4 GB; lo demás, bajo. (Un teléfono de
    /// 6 GB dice tener unos 5,6; uno de 4, unos 3,7.)
    static func deFabrica(memoria: Double, nucleos: Int) -> ImagenCineNivel {
        guard memoria.isFinite, memoria > 0, nucleos > 0 else { return .bajo }
        if memoria >= 5.3, nucleos >= 6 { return .alto }
        return memoria >= 3.4 ? .medio : .bajo
    }
    /// El nivel de ahora: baja solo un escalón con el ahorro de batería y otro si el teléfono está caliente (serio); con el calor
    /// crítico, al más bajo. Nunca sube por encima del de fábrica.
    static func nivel(_ a: ImagenCineAparato) -> ImagenCineNivel {
        let base = deFabrica(memoria: a.memoria, nucleos: a.nucleos)
        if a.calor >= 3 { return .bajo }
        let baja = (a.ahorro ? 1 : 0) + (a.calor == 2 ? 1 : 0)
        return ImagenCineNivel(rawValue: max(0, base.rawValue - baja)) ?? .bajo
    }

    // MARK: La receta

    /// Lo que lleva ese lugar en ese nivel. La misma receta para todos; cambia lo que el lugar no puede llevar: en Health la luz
    /// principal no toca el cuerpo, y sin escenario (fondo transparente) no hay HDR, brillo ni neblina, que necesitan fondo.
    static func receta(_ l: ImagenCineLugar, _ n: ImagenCineNivel, quieto: Bool) -> ImagenCineReceta {
        var r = ImagenCineReceta()
        // Igual en todos los niveles, para que al bajar de nivel no cambien los colores: HDR, exposición fija, cielo y luz principal.
        // El HDR y todo lo que SceneKit dibuja después (brillo, viñeta, oclusión, desenfoque, suavizado en el tiempo) pintan el
        // fondo de negro: solo van donde la escena tiene fondo propio. Sobre la página o la cámara taparían lo de atrás.
        r.hdr = l.escenario
        r.exposicion = 0
        r.puntoBlanco = 1.0
        switch l {
        case .health:
            // La luz pareja de la silueta ya llena el piso y la pared: el cielo suma poco y la principal solo dibuja la ventana.
            r.ambiente = 0.25; r.principal = 0.07; r.papel = 0.9; r.calidez = 5600; r.cono = 34
        case .healthChico:
            r.ambiente = 0.25; r.principal = 0
        case .coach:
            r.ambiente = 1.3; r.principal = 0.087; r.calidez = 6000; r.cono = 40
        case .body:
            // El cielo llena, la principal da la forma; el piso un poco más oscuro que la pared, para que no se queme.
            r.ambiente = 1.6; r.principal = 0.055; r.calidez = 6000; r.cono = 40
            r.piso = 0.75; r.fondo = 0.15
        }
        r.contacto = l == .healthChico ? 0.22 : 0.4
        r.alCuerpo = !l.silueta
        r.plantilla = plantilla(l)
        r.rugosidad = 0.85
        r.neblina = l.escenario
        switch n {
        case .alto:
            r.muestras = 4; r.temporal = true; r.cielo = 256
            r.oclusion = 0.55
            r.sombra = r.principal > 0; r.sombraMapa = 2048; r.sombraMuestras = 16; r.sombraRadio = 6
            r.plantillaFuerza = fuerza(l); r.plantillaLado = 512; r.brisa = !quieto
            r.relieve = 0.35
            r.brillo = l.escenario ? 0.15 : 0
            r.vineta = l.escenario ? 0.15 : 0
            r.movimiento = quieto ? 0 : 0.2
        case .medio:
            r.muestras = 4; r.temporal = false; r.cielo = 128
            r.oclusion = 0
            r.sombra = r.principal > 0; r.sombraMapa = 1024; r.sombraMuestras = 8; r.sombraRadio = 4
            r.plantillaFuerza = fuerza(l); r.plantillaLado = 256; r.brisa = false
            r.relieve = 0.35
            r.brillo = l.escenario ? 0.12 : 0
            r.vineta = l.escenario ? 0.15 : 0
        case .bajo:
            // Lo más barato: sin mapa de sombra, sin plantilla, sin brillo. Queda la sombra de contacto, que es un dibujo.
            r.muestras = 2; r.temporal = false; r.cielo = 64
            r.sombra = false; r.plantilla = nil; r.plantillaFuerza = 0
            r.vineta = l.escenario ? 0.15 : 0
        }
        if !l.escenario { r.temporal = false; r.oclusion = 0; r.movimiento = 0; r.brillo = 0; r.vineta = 0 }
        if r.principal == 0 { r.plantilla = nil; r.plantillaFuerza = 0; r.brisa = false; r.sombra = false }
        if r.plantilla == nil { r.brisa = false }
        return r
    }
    /// La plantilla de cada lugar: en Health, una ventana de cuadros sobre la pared; sobre el cuerpo de Body, una persiana; sobre
    /// la figura del coach, hojas. Los cubos chicos de Health no llevan luz principal.
    static func plantilla(_ l: ImagenCineLugar) -> ImagenCinePlantilla? {
        switch l {
        case .health: return .ventana
        case .healthChico: return nil
        case .coach: return .hojas
        case .body: return .persiana
        }
    }
    /// Qué tanto oscurece la plantilla: en la pared de Health se nota; sobre un cuerpo va suave.
    static func fuerza(_ l: ImagenCineLugar) -> Double { l == .health ? 0.8 : (l == .healthChico ? 0 : (l == .coach ? 0.18 : 0.22)) }

    // MARK: El escenario (en alturas del cuerpo; el cuerpo está de pie en el origen y la cámara lo mira desde +Z)

    /// La pared redonda que rodea al cuerpo: su radio, su alto y en cuántos gajos se parte.
    static let paredRadio = 2.6, paredAlto = 5.0, paredGajos = 48
    /// Dónde va la luz principal y hacia dónde apunta: de arriba y de un lado, como una ventana. En Health apunta a la pared de
    /// atrás (el cuerpo no la recibe); en los demás, al pecho.
    static func foco(_ l: ImagenCineLugar) -> (desde: SIMD3<Double>, hacia: SIMD3<Double>) {
        if l.silueta { return (desde: SIMD3(-1.9, 2.3, 2.4), hacia: SIMD3(0.2, 1.0, -paredRadio)) }
        return (desde: SIMD3(-1.7, 2.2, 2.3), hacia: SIMD3(0, 0.72, 0))
    }
    /// La neblina empieza detrás del cuerpo y termina lejos: la pared queda un poco velada y el piso se pierde. Sale de dónde
    /// está la cámara, para que el cuerpo nunca se aclare al alejarla.
    static func neblina(camara d: Double) -> (desde: Double, hasta: Double) {
        let c = d.isFinite ? max(0, d) : 0
        return (desde: c + 0.9, hasta: c + 0.9 + 9)
    }
    /// La brisa de la plantilla: cuánto se mece (radianes) y cada cuánto va y vuelve (segundos).
    static let brisa = (giro: 0.018, vaiven: 7.0)

    /// La pared: un cilindro visto por dentro. Puntos, hacia dónde mira cada uno (al centro), su lugar en la textura y los
    /// triángulos, con la cara de adentro al frente.
    static func pared(radio: Double = paredRadio, alto: Double = paredAlto, gajos: Int = paredGajos)
        -> (puntos: [Float], normales: [Float], textura: [Float], indices: [UInt32]) {
        let g = max(3, gajos)
        var p: [Float] = [], n: [Float] = [], t: [Float] = [], i: [UInt32] = []
        for k in 0...g {
            let a = 2 * Double.pi * Double(k) / Double(g), c = cos(a), s = sin(a)
            for y in [0.0, alto] {
                p += [Float(radio * c), Float(y), Float(radio * s)]
                n += [Float(-c), 0, Float(-s)]
                t += [Float(Double(k) / Double(g) * 12), Float(y / alto * 4)]
            }
        }
        for k in 0..<g {
            let b0 = UInt32(2 * k), t0 = b0 + 1, b1 = b0 + 2, t1 = b0 + 3
            i += [b0, b1, t1, b0, t1, t0]
        }
        return (p, n, t, i)
    }

    // MARK: Las imágenes, hechas por código

    private static func suave(_ a: Double, _ b: Double, _ x: Double) -> Double {
        // De a (0) a b (1); si b es menor que a, el borde va al revés.
        guard b != a else { return x < a ? 0 : 1 }
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
    private static func octeto(_ v: Double) -> UInt8 { UInt8(min(255, max(0, (v * 255).rounded()))) }

    /// El cielo que alumbra por todos lados: una imagen de 2 de ancho por 1 de alto (toda la vuelta por de arriba abajo), en RGBA.
    /// Arriba, blanco apenas frío; en el horizonte, tibio; abajo, el rebote del piso; y a un lado, el resplandor de una ventana.
    static func cielo(ancho: Int) -> [UInt8] {
        let w = max(8, ancho - ancho % 2), h = w / 2
        var b = [UInt8](repeating: 255, count: w * h * 4)
        for j in 0..<h {
            let arriba = 1 - 2 * (Double(j) + 0.5) / Double(h)          // 1 cenit, 0 horizonte, -1 abajo
            for i in 0..<w {
                let vuelta = (Double(i) + 0.5) / Double(w)               // 0 a 1 alrededor
                var luz: Double, tibio: Double
                if arriba >= 0 { luz = 0.62 + 0.2 * arriba; tibio = 0.5 - 0.5 * arriba } else { luz = 0.62 + 0.3 * arriba; tibio = 0.8 }
                // La ventana: un resplandor ancho y tibio, a un lado y algo arriba.
                let dx = min(abs(vuelta - 0.3), 1 - abs(vuelta - 0.3)) / 0.16, dy = (arriba - 0.35) / 0.4
                let ventana = exp(-(dx * dx + dy * dy))
                luz = min(1, luz + 0.4 * ventana); tibio = min(1, tibio + 0.3 * ventana)
                let o = (j * w + i) * 4
                b[o] = octeto(luz); b[o + 1] = octeto(luz * (1 - 0.035 * tibio)); b[o + 2] = octeto(luz * (1 - 0.1 * tibio))
            }
        }
        return b
    }

    /// Cuánta luz deja pasar la plantilla en ese punto (0 a 1; x de izquierda a derecha, y de arriba abajo), con bordes suaves.
    static func pasa(_ p: ImagenCinePlantilla, x: Double, y: Double) -> Double {
        guard x.isFinite, y.isFinite else { return 0 }
        switch p {
        case .ventana:
            // Una ventana de 3 por 4 cuadros: el marco y los palillos tapan; afuera de la ventana, pared.
            let x0 = 0.2, x1 = 0.8, y0 = 0.12, y1 = 0.88, palo = 0.016, borde = 0.012
            let dentro = suave(x0, x0 + borde, x) * suave(x1, x1 - borde, x) * suave(y0, y0 + borde, y) * suave(y1, y1 - borde, y)
            func cuadro(_ v: Double, _ a: Double, _ z: Double, _ n: Int) -> Double {
                let ancho = (z - a) / Double(n), f = (v - a) / ancho, d = abs(f - f.rounded()) * ancho
                return suave(palo * 0.5, palo * 0.5 + borde, d)
            }
            return dentro * cuadro(x, x0, x1, 3) * cuadro(y, y0, y1, 4)
        case .persiana:
            // Tiras parejas, de lado a lado: un poco más de luz que de sombra.
            let tiras = 11.0, f = y * tiras, d = abs(f - f.rounded())
            let dentro = suave(0.06, 0.1, x) * suave(0.94, 0.9, x) * suave(0.04, 0.08, y) * suave(0.96, 0.92, y)
            return dentro * suave(0.2, 0.3, d)
        case .hojas:
            // Hojas de palma: cada hoja sale de un tallo, con sus tiras a los lados. La sombra es la hoja.
            var tapa = 0.0
            for h in hojas {
                let px = x - h.x, py = y - h.y
                let a = px * h.c + py * h.s, t = -px * h.s + py * h.c                 // a lo largo y a lo ancho de la tira
                guard a > -0.02, a < h.largo + 0.02, abs(t) < h.ancho * 2 else { continue }
                let grueso = h.ancho * sin(Double.pi * min(1, max(0, a / h.largo))).squareRoot()
                tapa = max(tapa, 1 - suave(grueso * 0.6, grueso * 1.4 + 0.004, abs(t)))
            }
            return 1 - tapa
        }
    }
    private struct Hoja { let x: Double, y: Double, c: Double, s: Double, largo: Double, ancho: Double }
    /// Dos palmas que entran desde las orillas, armadas una sola vez.
    private static let hojas: [Hoja] = {
        var todas: [Hoja] = []
        let palmas: [(x: Double, y: Double, giro: Double, largo: Double)] = [(-0.06, 1.02, -0.95, 0.9), (1.06, 0.3, 2.75, 0.8)]
        for p in palmas {
            let c = cos(p.giro), s = sin(p.giro)
            todas.append(Hoja(x: p.x, y: p.y, c: c, s: s, largo: p.largo, ancho: 0.008))   // el tallo
            for k in 1...13 {
                let f = Double(k) / 14, bx = p.x + c * p.largo * f, by = p.y + s * p.largo * f
                let largo = 0.27 * sin(Double.pi * (0.15 + 0.8 * f))
                for lado in [-1.0, 1.0] {
                    let g = p.giro + lado * (1.05 - 0.45 * f)
                    todas.append(Hoja(x: bx, y: by, c: cos(g), s: sin(g), largo: largo, ancho: 0.017))
                }
            }
        }
        return todas
    }()

    /// La plantilla como imagen cuadrada de grises (un número por punto, 255 = pasa toda la luz). Con fuerza 0 no tapa nada; con
    /// fuerza 1 su sombra es negra.
    static func plantilla(_ p: ImagenCinePlantilla, lado: Int, fuerza: Double) -> [UInt8] {
        let n = max(2, lado), f = fuerza.isFinite ? min(1, max(0, fuerza)) : 0
        var b = [UInt8](repeating: 255, count: n * n)
        guard f > 0 else { return b }
        for j in 0..<n {
            for i in 0..<n {
                let luz = pasa(p, x: (Double(i) + 0.5) / Double(n), y: (Double(j) + 0.5) / Double(n))
                b[j * n + i] = octeto(1 - f * (1 - luz))
            }
        }
        return b
    }

    /// Un número fijo entre 0 y 1 para cada cruce de una cuadrícula que da la vuelta cada `celdas`.
    private static func azar(_ x: Int, _ y: Int, _ celdas: Int) -> Double {
        let i = UInt32(truncatingIfNeeded: (x % celdas + celdas) % celdas), j = UInt32(truncatingIfNeeded: (y % celdas + celdas) % celdas)
        var h = i &* 374_761_393 &+ j &* 668_265_263 &+ UInt32(truncatingIfNeeded: celdas) &* 2_246_822_519
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65535
    }
    /// Ruido suave entre los cruces; u y v van de 0 a 1 y al llegar a 1 empata con 0.
    private static func ruido(_ u: Double, _ v: Double, _ celdas: Int) -> Double {
        let x = u * Double(celdas), y = v * Double(celdas), i = Int(x.rounded(.down)), j = Int(y.rounded(.down))
        let a = suave(0, 1, x - Double(i)), b = suave(0, 1, y - Double(j))
        let arriba = azar(i, j, celdas) * (1 - a) + azar(i + 1, j, celdas) * a, abajo = azar(i, j + 1, celdas) * (1 - a) + azar(i + 1, j + 1, celdas) * a
        return arriba * (1 - b) + abajo * b
    }
    /// El relieve fino del piso y la pared (como yeso o papel): un mapa de normales en RGBA, casi liso, que se repite sin costura.
    static func relieve(lado: Int) -> [UInt8] {
        let n = max(4, lado)
        func alto(_ i: Int, _ j: Int) -> Double {
            let u = Double((i % n + n) % n) / Double(n), v = Double((j % n + n) % n) / Double(n)
            return 0.5 * ruido(u, v, 6) + 0.3 * ruido(u, v, 14) + 0.2 * ruido(u, v, 31)
        }
        var b = [UInt8](repeating: 255, count: n * n * 4)
        let empina = Double(n) / 40
        for j in 0..<n {
            for i in 0..<n {
                let dx = (alto(i + 1, j) - alto(i - 1, j)) * empina, dy = (alto(i, j + 1) - alto(i, j - 1)) * empina
                let l = (dx * dx + dy * dy + 1).squareRoot(), o = (j * n + i) * 4
                b[o] = octeto(0.5 - 0.5 * dx / l); b[o + 1] = octeto(0.5 - 0.5 * dy / l); b[o + 2] = octeto(0.5 + 0.5 / l)
            }
        }
        return b
    }

    /// La sombra de contacto: una mancha negra y redonda que se deshace hacia la orilla, en RGBA (el negro ya va por su alfa).
    static func mancha(lado: Int) -> [UInt8] {
        let n = max(2, lado)
        var b = [UInt8](repeating: 0, count: n * n * 4)
        for j in 0..<n {
            for i in 0..<n {
                let x = (Double(i) + 0.5) / Double(n) * 2 - 1, y = (Double(j) + 0.5) / Double(n) * 2 - 1
                let a = 1 - suave(0, 1, (x * x + y * y).squareRoot())
                b[(j * n + i) * 4 + 3] = octeto(a * a)
            }
        }
        return b
    }
}
