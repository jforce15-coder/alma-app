import Foundation

/// **Guía de la toma** (Juan, 1-ene-2027, banco «Guía de la toma»: eligió A · Línea viva; el 18-dic había elegido B · Guía con
/// flecha). En Moments, sobre la imagen en vivo, Alma mira la luz del cuadro EN EL TELÉFONO (4 veces por segundo, nunca mientras graba) y
/// busca una de tres composiciones: **simetría** (un eje vertical en espejo: una puerta, un pasillo), **reflejo** (un eje
/// horizontal en espejo: agua, vidrio) o **capas** (bandas de luz a lo ancho: el horizonte, un primer plano). Dibuja la línea
/// que encontró, la meta punteada (centro o tercio) y una palabra, sin flechas: la línea se aclara al acercarse y, alineada, se
/// asienta (más gruesa), la palabra lleva su punto ámbar y da un toquecito. Hacia dónde mover solo lo dice VoiceOver. Una sola guía
/// a la vez: la más fuerte. No llega al archivo y nada sale del teléfono.
/// **Referencias de composición** (Juan, 18-dic-2026, las del reel que mandó: encuadre dentro de encuadre, primer plano, regla
/// de tercios, simetría y líneas guía): la misma guía suma **marco** (un rectángulo de luz adentro del cuadro: una puerta, una
/// ventana) y **líneas guía** (rectas que se juntan en un punto: un pasillo, una calle), también de la luz, y **tercios** y
/// **primer plano** con las cajas de lo que Alma ya marca (MomentsMarcasReglas: personas, animales, lo que resalta; sin Vision
/// nuevo). Estas cuatro llevan un PUNTO a una meta (centro o esquina de tercios).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/GuiaToma (testflight.yml, «Probar la guía de la toma»). La usan
/// GuiaToma.swift (la vista) y CamaraEnVivo.swift (MedidorCuadros: la rejilla de luz del plano Y que ya se lee).
enum GuiaTomaReglas {

    /// La composición que Alma encontró.
    enum Tipo: String, CaseIterable, Equatable {
        case simetria, reflejo, capas, marco, lineas, tercios, primerPlano

        /// Lo único que se lee en el visor: el nombre de la composición.
        var nombre: String {
            switch self {
            case .simetria: return "Simetría"
            case .reflejo: return "Reflejo"
            case .capas: return "Capas"
            case .marco: return "Marco"
            case .lineas: return "Líneas"
            case .tercios: return "Tercios"
            case .primerPlano: return "Primer plano"
            }
        }

        /// Cómo lo oye VoiceOver.
        var dicho: String {
            switch self {
            case .lineas: return "líneas guía"
            case .primerPlano: return "primer plano"
            default: return nombre.lowercased()
            }
        }

        /// Las que llevan un punto a una meta (en 2D); las otras llevan una línea.
        var dePunto: Bool { self == .marco || self == .lineas || self == .tercios || self == .primerPlano }

        /// El desempate fijo, de más a menos: lo que Juan encuadra (la persona) antes que la luz.
        var orden: Int {
            switch self {
            case .primerPlano: return 0
            case .tercios: return 1
            case .marco: return 2
            case .lineas: return 3
            case .simetria: return 4
            case .reflejo: return 5
            case .capas: return 6
            }
        }
    }

    /// Un punto en la imagen o en la pantalla (0…1, origen arriba a la izquierda).
    struct Punto: Equatable {
        var x: Double, y: Double
        func distancia(_ o: Punto) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
    }

    /// Un rectángulo (0…1, origen arriba a la izquierda).
    struct Rect: Equatable {
        var x: Double, y: Double, ancho: Double, alto: Double
    }

    /// Hacia dónde mover el teléfono (o `lista`: ya está). En la Guía de la toma no se dibuja: la oye VoiceOver. La Guía de
    /// movimiento sí dibuja la suya.
    enum Flecha: Equatable, CaseIterable {
        case izquierda, derecha, arriba, abajo, lista
    }

    // MARK: - La rejilla de luz

    /// La rejilla de luz como llega del sensor (acostado): `columnas` × `filas`. La lee MomentoImagenReglas.lucesZonas (la
    /// misma función que mide el parpadeo; una sola para leer la luz del cuadro) con el paso que da `paso(ancho:alto:)`.
    static let columnas = 32
    static let filas = 24
    /// Cada cuánto se mira un cuadro (s): 4 veces por segundo.
    static let cada = 0.25

    /// Un punto de cada cuántos: unos 8 × 8 puntos por celda (en 4K no se leen medio millón de puntos), y nunca más que una
    /// celda (que ninguna quede sin mirar).
    static func paso(ancho: Int, alto: Int) -> Int {
        max(1, min(ancho / columnas, alto / filas, max(4, ancho / (columnas * 8))))
    }

    /// La rejilla de luz de un cuadro (un byte por punto, `fila` bytes por línea), fila por fila. Vacía si no cabe.
    static func rejilla(_ bytes: UnsafeRawBufferPointer, ancho: Int, alto: Int, fila: Int) -> [Double] {
        guard ancho >= columnas, alto >= filas, fila >= ancho, bytes.count >= fila * (alto - 1) + ancho else { return [] }
        if fila / ancho >= 2, bytes.count >= fila * (alto - 1) + 2 * ancho {
            // Un cuadro de 10 bits (dos bytes por punto): se mira solo el byte alto, el segundo. Con el paso impar, la cuenta de
            // lucesZonas (empieza en medio paso y avanza de a uno) cae siempre en él.
            let p = paso(ancho: ancho, alto: alto)
            return MomentoImagenReglas.lucesZonas(bytes, ancho: 2 * ancho, alto: alto, fila: fila, filas: filas, columnas: columnas,
                                                  paso: 2 * (p % 2 == 0 ? p - 1 : p))
        }
        return MomentoImagenReglas.lucesZonas(bytes, ancho: ancho, alto: alto, fila: fila, filas: filas, columnas: columnas,
                                              paso: paso(ancho: ancho, alto: alto))
    }

    /// Pone de pie la rejilla del sensor según el giro de la vista (MomentsConsejoReglas.cuarto), igual que la imagen en la
    /// pantalla: la x de la pantalla es la de MomentsConsejoReglas.xEnPantalla y la y, la que manda la orientación de Vision
    /// (MomentsConsejoReglas.orientacion: 90° = derecha, la primera columna del sensor queda arriba).
    static func girar(_ r: [Double], columnas c: Int, angulo: Double) -> (valores: [Double], columnas: Int) {
        guard c > 0, !r.isEmpty, r.count % c == 0 else { return ([], 0) }
        let f = r.count / c
        let q = MomentsConsejoReglas.cuarto(angulo)
        if q == 0 { return (r, c) }
        if q == 2 { return (Array(r.reversed()), c) }
        // De pie: f columnas y c filas. Celda (i, j) de la pantalla ← celda (x, y) del sensor.
        var v = [Double](repeating: 0, count: r.count)
        for j in 0 ..< c {
            for i in 0 ..< f {
                let x = q == 1 ? j : c - 1 - j
                let y = q == 1 ? f - 1 - i : i
                v[j * f + i] = r[y * c + x]
            }
        }
        return (v, f)
    }

    // MARK: - Lo que Alma encuentra

    /// Lo encontrado en un cuadro, en la imagen ya de pie (0…1, origen arriba a la izquierda).
    struct Lectura: Equatable {
        var tipo: Tipo
        /// Dónde está la línea: la x en simetría, la y en reflejo y capas.
        var eje: Double
        /// Qué tan clara es, de 0 a 1.
        var fuerza: Double
        /// En capas: las y de las orillas más fuertes (hasta 3, la primera es `eje`).
        var capas: [Double] = []
        /// En marco, líneas, tercios y primer plano: el punto que se lleva a la meta (el centro del marco, el punto de fuga, los
        /// ojos o el centro del sujeto). Ahí `eje` es su x.
        var punto: Punto? = nil
        /// En marco: el marco de adentro; en primer plano: el sujeto.
        var caja: Rect? = nil
        /// En líneas: hacia dónde salen las rectas desde el punto de fuga (ángulos en radianes, en la imagen 0…1).
        var rayos: [Double] = []
    }

    /// Desde aquí se guía (fuerza de 0 a 1). Por debajo, nada que guiar.
    static let umbral = 0.65   // con ruido suavizado (una foto sin forma) la fuerza no pasa de ~0,63
    /// Marco y líneas se miden más estricto que las demás: en el ruido no pasan de 0,2 (900 rejillas), así que desde
    /// `ciertaDesde` ya son de verdad y valen lo mismo que una simetría en su umbral. Sin esto, en 756 fotos de lugares salían 3
    /// veces entre las dos (Juan, 24-dic-2026: «ya no lo veo»).
    static let ciertaDesde = 0.25
    /// Lo más que valen las líneas: un pasillo justo al centro también es simetría, y esa sabe el centro con más precisión.
    static let lineasMax = 0.85
    static func calibrada(_ f: Double, max tope: Double = 1) -> Double {
        f < ciertaDesde ? f / ciertaDesde * umbral : umbral + (f - ciertaDesde) / (1 - ciertaDesde) * (tope - umbral)
    }
    /// La que ya se ve sigue hasta esta parte de su umbral: una lectura un poco más floja no la apaga.
    static let sigue = 0.75
    /// Una imagen con menos contraste que esto (desvío de la luz) está plana: nada que guiar.
    static let plana = 0.04
    /// El salto de luz mínimo entre filas para contar como orilla de una capa, y el que ya vale fuerza 1.
    static let saltoCapa = 0.06
    static let saltoLleno = 0.15
    /// La parte de las columnas que tiene que seguir el mismo salto para que sea una capa a lo ancho. La fuerza cuenta desde
    /// la mitad (en el ruido, la mitad sube y la mitad baja): toda la fila igual vale 1.
    static let anchoCapa = 0.7

    /// Busca la composición más fuerte. nil: imagen plana o nada claro. `siguiendo`: si ninguna llega a su umbral, también vale
    /// una un poco más floja (`sigue`); `seguir` la usa solo si es la que ya se ve.
    static func analizar(_ r: [Double], columnas c: Int, siguiendo: Bool = false) -> Lectura? {
        guard c > 1, r.count >= 2 * c, r.count % c == 0 else { return nil }
        let f = r.count / c
        guard desvio(r) >= plana else { return nil }
        // Desempate fijo (Tipo.orden): gana solo el que es más fuerte de verdad.
        return mejorDe([marco(r, c, f), lineas(r, c, f), simetria(r, c, f), reflejo(r, c, f), capas(r, c, f)], siguiendo: siguiendo)
    }

    /// La más fuerte desde su umbral (por `parte`); a igual fuerza, la de `Tipo.orden`.
    private static func mejorDe(_ ls: [Lectura?], siguiendo: Bool, parte: Double = 1) -> Lectura? {
        var mejor: Lectura?
        for l in ls {
            guard let l, l.fuerza >= umbral * parte else { continue }
            if let m = mejor, l.fuerza < m.fuerza || (l.fuerza == m.fuerza && l.tipo.orden >= m.tipo.orden) { continue }
            mejor = l
        }
        return mejor ?? (siguiendo && parte == 1 ? mejorDe(ls, siguiendo: false, parte: sigue) : nil)
    }

    /// La guía de la luz (`analizar`) o la del sujeto (`deSujeto`): la más fuerte. A igual fuerza, la del sujeto.
    static func elegir(_ luz: Lectura?, _ sujeto: Lectura?) -> Lectura? { mejorDe([luz, sujeto], siguiendo: true) }

    private static func desvio(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let m = v.reduce(0, +) / Double(v.count)
        return (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)).squareRoot()
    }

    /// Los ejes que se prueban, en medias celdas (2·eje), del 30 % al 70 % del lado.
    private static func ejes(_ n: Int) -> ClosedRange<Int> {
        let a = Int((0.6 * Double(n)).rounded(.up)), b = Int((1.4 * Double(n)).rounded(.down))
        return a ... max(a, b)
    }

    /// Qué tanto se parecen dos mitades en espejo: a cada mitad se le quita su media por línea (así unas bandas a lo largo
    /// del eje, que son espejo de cualquier cosa, no cuentan, y un lado con más luz tampoco). 1 = espejo perfecto.
    /// `par(k, m)`: los valores de la línea k a cada lado, el de distancia m del eje. Devuelve nil si no hay forma que comparar.
    private static func espejo(lineas: Int, ancho: Int, _ par: (Int, Int) -> (Double, Double)) -> Double? {
        guard lineas > 0, ancho > 0 else { return nil }
        // Primera pasada: la media de cada lado en cada línea. Segunda: el desvío de lo que queda y la diferencia en espejo.
        var ma = [Double](repeating: 0, count: lineas), mb = ma
        for k in 0 ..< lineas {
            for m in 0 ..< ancho { let p = par(k, m); ma[k] += p.0; mb[k] += p.1 }
            ma[k] /= Double(ancho); mb[k] /= Double(ancho)
        }
        var cuadrados = 0.0, dif = 0.0
        for k in 0 ..< lineas {
            for m in 0 ..< ancho {
                let p = par(k, m), a = p.0 - ma[k], b = p.1 - mb[k]
                cuadrados += a * a + b * b
                dif += abs(a - b)
            }
        }
        let n = Double(lineas * ancho)
        let s = (cuadrados / (2 * n)).squareRoot()   // las dos mitades ya tienen media 0
        guard s >= plana else { return nil }
        return max(0, min(1, 1 - dif / n / (2 * s)))
    }

    private static func simetria(_ r: [Double], _ c: Int, _ f: Int) -> Lectura? {
        var mejor: Lectura?
        for e2 in ejes(c) {
            // Las celdas a la izquierda (i) y su espejo (e2 − 1 − i); con e2 impar la del centro no se compara.
            let ancho = min(e2 / 2, c - (e2 + 1) / 2)
            guard Double(ancho) >= 0.25 * Double(c) else { continue }
            let izq0 = e2 / 2 - 1   // la celda pegada al eje, a la izquierda (sin la del centro)
            guard let fz = espejo(lineas: f, ancho: ancho, { j, m in
                (r[j * c + izq0 - m], r[j * c + (e2 - 1 - izq0) + m])
            }) else { continue }
            if mejor == nil || fz > mejor!.fuerza { mejor = Lectura(tipo: .simetria, eje: Double(e2) / 2 / Double(c), fuerza: fz) }
        }
        return mejor
    }

    private static func reflejo(_ r: [Double], _ c: Int, _ f: Int) -> Lectura? {
        var mejor: Lectura?
        for e2 in ejes(f) {
            let alto = min(e2 / 2, f - (e2 + 1) / 2)
            guard Double(alto) >= 0.25 * Double(f) else { continue }
            let arr0 = e2 / 2 - 1, aba0 = e2 - 1 - arr0   // las filas pegadas al eje (sin la del centro)
            // Cada columna es una «línea» y su espejo va de arriba abajo.
            guard var fz = espejo(lineas: c, ancho: alto, { i, m in (r[(arr0 - m) * c + i], r[(aba0 + m) * c + i]) }) else { continue }
            // El reflejo pierde luz: si abajo hay bastante más luz que arriba, se cree menos.
            var arriba = 0.0, abajo = 0.0
            for m in 0 ..< alto { for i in 0 ..< c { arriba += r[(arr0 - m) * c + i]; abajo += r[(aba0 + m) * c + i] } }
            if (abajo - arriba) / Double(alto * c) > 0.08 { fz *= 0.6 }
            if mejor == nil || fz > mejor!.fuerza { mejor = Lectura(tipo: .reflejo, eje: Double(e2) / 2 / Double(f), fuerza: fz) }
        }
        return mejor
    }

    private static func capas(_ r: [Double], _ c: Int, _ f: Int) -> Lectura? {
        guard f >= 4 else { return nil }
        // El salto de luz de una orilla (entre la fila j y la j+1): la banda de 2 filas de abajo menos la de 2 filas de arriba.
        // Así un horizonte suave (repartido en 2 o 3 filas) cuenta entero.
        let banda = 2
        func luz(_ j0: Int, _ j1: Int, _ i: Int) -> Double {
            var t = 0.0
            for j in j0 ... j1 { t += r[j * c + i] }
            return t / Double(j1 - j0 + 1)
        }
        var saltos = [Double](repeating: 0, count: f - 1), partes = saltos
        for j in 0 ..< f - 1 {
            let a0 = max(0, j - banda + 1), b1 = min(f - 1, j + banda)
            var total = 0.0, suben = 0, bajan = 0
            for i in 0 ..< c {
                let d = luz(j + 1, b1, i) - luz(a0, j, i)
                total += d
                if d > 0.01 { suben += 1 } else if d < -0.01 { bajan += 1 }
            }
            saltos[j] = total / Double(c)
            partes[j] = Double(saltos[j] > 0 ? suben : bajan) / Double(c)
        }
        var orillas: [(y: Double, fuerza: Double)] = []
        for j in 0 ..< f - 1 {
            let a = abs(saltos[j])
            // Una orilla: un salto que pesa, más que el de sus vecinas, y que sigue casi todo el ancho.
            guard a >= saltoCapa, j == 0 || a > abs(saltos[j - 1]), j == f - 2 || a >= abs(saltos[j + 1]),
                  partes[j] >= anchoCapa else { continue }
            orillas.append((Double(j + 1) / Double(f), min(1, a / saltoLleno) * (2 * partes[j] - 1)))
        }
        orillas.sort { $0.fuerza > $1.fuerza }
        guard let o = orillas.first else { return nil }
        return Lectura(tipo: .capas, eje: o.y, fuerza: o.fuerza, capas: orillas.prefix(3).map(\.y))
    }

    /// El salto de luz medio entre celdas vecinas de toda la imagen: la textura. Una orilla de marco tiene que saltar bastante
    /// más que esto (en una pared con grano o en el ruido, todo salta igual y no hay marco).
    private static func textura(_ r: [Double], _ c: Int, _ f: Int) -> Double {
        var t = 0.0, n = 0
        for j in 0 ..< f { for i in 1 ..< c { t += abs(r[j * c + i] - r[j * c + i - 1]); n += 1 } }
        for j in 1 ..< f { for i in 0 ..< c { t += abs(r[j * c + i] - r[(j - 1) * c + i]); n += 1 } }
        return n > 0 ? t / Double(n) : 0
    }

    /// Un marco tiene que saltar esto por encima de la textura para contar, y el doble ya vale fuerza 1.
    static let sobreTextura = 2.5
    /// El marco de adentro mide del 30 % al 85 % del lado, a una celda o más del borde, con lados de 6 celdas o más.
    static let marcoMin = 0.3
    static let marcoMax = 0.85
    static let ladoMin = 6

    /// **Marco** (encuadre dentro de encuadre): un rectángulo cuya orilla salta de luz en los cuatro lados, hacia el mismo lado
    /// (adentro más claro, como una puerta abierta a la calle, o más oscuro). Unas capas solas nunca dan marco: sin los cuatro
    /// lados no hay. Con sumas acumuladas cada rectángulo se mide de una vez (todos los de la rejilla, en ~1 ms).
    private static func marco(_ r: [Double], _ c: Int, _ f: Int) -> Lectura? {
        guard c >= ladoMin + 2, f >= ladoMin + 2 else { return nil }
        let tx = textura(r, c, f)
        // Los saltos de las orillas verticales: v(i, j) = luz(i, j) − luz(i − 1, j), acumulados de arriba abajo por columna i
        // (la suma, cuántos suben y cuántos bajan). Los de las orillas horizontales: h(i, j) = luz(i, j) − luz(i, j − 1),
        // acumulados de izquierda a derecha por fila j.
        let fv = f + 1, ch = c + 1
        var vS = [Double](repeating: 0, count: c * fv), vSube = vS, vBaja = vS
        for i in 1 ..< c {
            for j in 0 ..< f {
                let d = r[j * c + i] - r[j * c + i - 1], k = i * fv + j
                vS[k + 1] = vS[k] + d
                vSube[k + 1] = vSube[k] + (d > 0.01 ? 1 : 0)
                vBaja[k + 1] = vBaja[k] + (d < -0.01 ? 1 : 0)
            }
        }
        var hS = [Double](repeating: 0, count: f * ch), hSube = hS, hBaja = hS
        for j in 1 ..< f {
            for i in 0 ..< c {
                let d = r[j * c + i] - r[(j - 1) * c + i], k = j * ch + i
                hS[k + 1] = hS[k] + d
                hSube[k + 1] = hSube[k] + (d > 0.01 ? 1 : 0)
                hBaja[k + 1] = hBaja[k] + (d < -0.01 ? 1 : 0)
            }
        }
        let minSalto = max(saltoCapa, sobreTextura * tx)
        // La fuerza de un lado: el salto medio (de afuera hacia adentro, con `signo` = +1 si adentro es más claro), la parte de
        // celdas que salta hacia ese lado y qué tanto sobresale de la textura. nil: ese lado no es orilla.
        func lado(_ suma: Double, _ sube: Double, _ baja: Double, _ n: Int, signo: Double) -> Double? {
            let m = suma / Double(n) * signo
            guard m >= minSalto else { return nil }
            let partes = (signo > 0 ? sube : baja) / Double(n)
            guard partes >= anchoCapa else { return nil }
            return min(1, m / saltoLleno) * (2 * partes - 1) * min(1, m / (2 * sobreTextura * max(tx, 0.001)))
        }
        let aMin = max(ladoMin, Int((marcoMin * Double(c)).rounded(.up))), aMax = Int((marcoMax * Double(c)).rounded(.down))
        let bMin = max(ladoMin, Int((marcoMin * Double(f)).rounded(.up))), bMax = Int((marcoMax * Double(f)).rounded(.down))
        guard aMin <= aMax, bMin <= bMax else { return nil }
        var mejor: (fuerza: Double, nota: Double, i0: Int, i1: Int, j0: Int, j1: Int)?
        // Adentro: columnas i0..<i1 y filas j0..<j1. Las orillas: la columna i0 (izquierda), la i1 (derecha), la fila j0
        // (arriba) y la j1 (abajo); todas a una celda o más del borde.
        for i0 in 1 ..< c {
            for i1 in stride(from: i0 + aMin, through: min(c - 1, i0 + aMax), by: 1) {
                for j0 in 1 ..< f {
                    for j1 in stride(from: j0 + bMin, through: min(f - 1, j0 + bMax), by: 1) {
                        let nv = j1 - j0, nh = i1 - i0
                        // Izquierda: luz(i0) − luz(i0 − 1) = adentro − afuera. Derecha: luz(i1) − luz(i1 − 1) = afuera − adentro.
                        let iz = (vS[i0 * fv + j1] - vS[i0 * fv + j0], vSube[i0 * fv + j1] - vSube[i0 * fv + j0], vBaja[i0 * fv + j1] - vBaja[i0 * fv + j0])
                        let signo: Double = iz.0 >= 0 ? 1 : -1
                        guard let fi = lado(iz.0, iz.1, iz.2, nv, signo: signo) else { continue }
                        let de = (vS[i1 * fv + j1] - vS[i1 * fv + j0], vSube[i1 * fv + j1] - vSube[i1 * fv + j0], vBaja[i1 * fv + j1] - vBaja[i1 * fv + j0])
                        guard let fd = lado(-de.0, de.2, de.1, nv, signo: signo) else { continue }
                        let ar = (hS[j0 * ch + i1] - hS[j0 * ch + i0], hSube[j0 * ch + i1] - hSube[j0 * ch + i0], hBaja[j0 * ch + i1] - hBaja[j0 * ch + i0])
                        guard let fa = lado(ar.0, ar.1, ar.2, nh, signo: signo) else { continue }
                        let ab = (hS[j1 * ch + i1] - hS[j1 * ch + i0], hSube[j1 * ch + i1] - hSube[j1 * ch + i0], hBaja[j1 * ch + i1] - hBaja[j1 * ch + i0])
                        guard let fb = lado(-ab.0, ab.2, ab.1, nh, signo: signo) else { continue }
                        let fz = min(fi, fd, fa, fb)
                        // A igual fuerza, el de orillas más marcadas (el marco justo, no uno corrido una celda).
                        let nota = abs(iz.0) / Double(nv) + abs(de.0) / Double(nv) + abs(ar.0) / Double(nh) + abs(ab.0) / Double(nh)
                        if let m = mejor, fz < m.fuerza || (fz == m.fuerza && nota <= m.nota) { continue }
                        mejor = (fz, nota, i0, i1, j0, j1)
                    }
                }
            }
        }
        guard let m = mejor else { return nil }
        let caja = Rect(x: Double(m.i0) / Double(c), y: Double(m.j0) / Double(f),
                        ancho: Double(m.i1 - m.i0) / Double(c), alto: Double(m.j1 - m.j0) / Double(f))
        let p = Punto(x: caja.x + caja.ancho / 2, y: caja.y + caja.alto / 2)
        return Lectura(tipo: .marco, eje: p.x, fuerza: calibrada(m.fuerza), punto: p, caja: caja)
    }

    /// Líneas guía: las rectas casi horizontales (menos de 15°) o casi verticales (a menos de 10°) no cuentan (esas son capas
    /// y simetría). Cada trocito vota por los puntos a `cercaRecta` celdas o menos de su recta; el punto de fuga necesita
    /// rectas inclinadas a un lado y al otro (`ladoMin` de los votos cada uno) y que muchas pasen por él (`juntas`).
    static let anguloHorizontal = 15.0
    static let anguloVertical = 10.0
    static let cercaRecta = 1.0
    /// Lejos del punto, la recta puede desviarse este ángulo (su tangente) y sigue pasando por él: la orilla de la rejilla es
    /// una escalera y su dirección tiembla unos grados.
    static let desvioRecta = 0.18
    /// Los trocitos a menos de esta distancia (en celdas, al cuadrado) del punto no cuentan: ahí se juntan todas las orillas.
    static let pegado = 6.0

    /// ¿Pasa la recta del trocito por el punto (x, y)? Cerca, a `cercaRecta` celdas; lejos, con `desvioRecta` de margen.
    private static func pasa(_ t: (px: Double, py: Double, dx: Double, dy: Double, peso: Double), _ x: Double, _ y: Double, cerca: Double = cercaRecta) -> Bool {
        let ax = x - t.px, ay = y - t.py, d2 = ax * ax + ay * ay
        guard d2 > pegado else { return false }
        let fuera = abs(ax * t.dy - ay * t.dx)
        return fuera <= max(cerca, desvioRecta * d2.squareRoot())
    }
    /// La parte de los trocitos que pasa por el punto: desde `juntasMin` empieza a contar y en `juntasLlenas` vale 1. En el
    /// ruido, cualquier punto junta como mucho un 15 %.
    static let juntasMin = 0.2
    static let juntasLlenas = 0.6
    static let ladoLineas = 0.25
    /// Menos trocitos que esto no son líneas: son unas esquinas sueltas.
    static let trocitosMin = 20
    /// Las inclinadas tienen que ser esta parte de todas las orillas (con las rectas y las de pie): en una puerta o una columna
    /// manda lo vertical, y unas pocas inclinadas del grano no son líneas guía. Desde el doble ya no restan.
    static let parteInclinadas = 0.25

    private static func lineas(_ r: [Double], _ c: Int, _ f: Int) -> Lectura? {
        guard c >= 6, f >= 6 else { return nil }
        // Sobel 3×3 en las celdas de adentro. Cada trocito: dónde está (centro de la celda, en celdas), su dirección (la
        // perpendicular al cambio de luz) y su peso.
        var orillas = 0.0
        var tr: [(px: Double, py: Double, dx: Double, dy: Double, peso: Double)] = []
        let sinH = sin(anguloHorizontal * .pi / 180), cosV = sin(anguloVertical * .pi / 180)
        for j in 1 ..< f - 1 {
            for i in 1 ..< c - 1 {
                func v(_ a: Int, _ b: Int) -> Double { r[(j + b) * c + i + a] }
                let gx = (v(1, -1) + 2 * v(1, 0) + v(1, 1) - v(-1, -1) - 2 * v(-1, 0) - v(-1, 1)) / 4
                let gy = (v(-1, 1) + 2 * v(0, 1) + v(1, 1) - v(-1, -1) - 2 * v(0, -1) - v(1, -1)) / 4
                let mag = (gx * gx + gy * gy).squareRoot()
                guard mag >= saltoCapa else { continue }
                orillas += mag
                let dx = -gy / mag, dy = gx / mag
                guard abs(dy) >= sinH, abs(dx) >= cosV else { continue }
                tr.append((Double(i) + 0.5, Double(j) + 0.5, dx, dy, mag))
            }
        }
        let total = tr.reduce(0) { $0 + $1.peso }
        guard tr.count >= trocitosMin, total >= parteInclinadas * orillas else { return nil }
        // Los puntos que se prueban: uno cada 2 celdas, dentro de la imagen.
        var mejor: (votos: Double, x: Double, y: Double)?
        var y = 1.0
        while y < Double(f) {
            var x = 1.0
            while x < Double(c) {
                var votos = 0.0
                for t in tr where pasa(t, x, y) { votos += t.peso }
                if mejor == nil || votos > mejor!.votos { mejor = (votos, x, y) }
                x += 2
            }
            y += 2
        }
        guard let m = mejor else { return nil }
        // Afina, dos veces: el punto más cerca de las rectas que pasan por él (mínimos cuadrados), sin salir de la imagen. Los
        // trocitos pegados al punto no cuentan: ahí se juntan todas las orillas y su dirección no dice nada.
        var px = m.x, py = m.y
        var votantes = tr
        for ronda in 0 ..< 2 {
            var sxx = 0.0, sxy = 0.0, syy = 0.0, bx = 0.0, by = 0.0
            let cerca = ronda == 0 ? 2 * cercaRecta : cercaRecta
            votantes = tr.filter { pasa($0, px, py, cerca: cerca) }
            for t in votantes {
                // La normal de la recta (−dy, dx): (n·q) = (n·p) para todo q de la recta.
                // Lo lejano pesa menos: su dirección tiembla y, lejos, un grado es mucha distancia.
                let nx = -t.dy, ny = t.dx, d = nx * t.px + ny * t.py
                let lejos = ((t.px - px) * (t.px - px) + (t.py - py) * (t.py - py)).squareRoot(), w = t.peso / max(1, lejos / 2.5)
                sxx += w * nx * nx; sxy += w * nx * ny; syy += w * ny * ny; bx += w * nx * d; by += w * ny * d
            }
            let det = sxx * syy - sxy * sxy
            guard det > 1e-9 else { break }
            px = max(0, min(Double(c), (syy * bx - sxy * by) / det))
            py = max(0, min(Double(f), (sxx * by - sxy * bx) / det))
        }
        // Las inclinadas a un lado (bajan hacia la derecha) y al otro, entre las que pasan por el punto.
        var unLado = 0.0, otro = 0.0
        var cercaDelPunto = 0.0
        for t in tr {
            let ax = px - t.px, ay = py - t.py
            if ax * ax + ay * ay <= pegado { cercaDelPunto += t.peso; continue }
            guard pasa(t, px, py) else { continue }
            if t.dx * t.dy > 0 { unLado += t.peso } else { otro += t.peso }
        }
        let votos = unLado + otro
        guard votos > 0, total - cercaDelPunto > 0, min(unLado, otro) >= ladoLineas * votos else { return nil }
        let juntas = votos / (total - cercaDelPunto)
        let balance = min(1, min(unLado, otro) / (0.4 * votos))
        let fz = max(0, min(1, (juntas - juntasMin) / (juntasLlenas - juntasMin))) * balance * min(1, total / (2 * parteInclinadas * orillas))
        guard fz > 0 else { return nil }
        // Los rayos: hacia dónde quedan los trocitos vistos desde el punto, en 16 rumbos; los 2 a 4 más pesados.
        var rumbos = [(x: Double, y: Double, peso: Double)](repeating: (0, 0, 0), count: 16)
        for t in tr where pasa(t, px, py) {
            let ux = (t.px - px) / Double(c), uy = (t.py - py) / Double(f)
            let largo = (ux * ux + uy * uy).squareRoot()
            guard largo > 0.02 else { continue }
            let a = atan2(uy, ux)
            let k = (Int(((a + .pi) / (2 * .pi) * 16).rounded(.down)) % 16 + 16) % 16
            rumbos[k].x += t.peso * ux / largo; rumbos[k].y += t.peso * uy / largo; rumbos[k].peso += t.peso
        }
        let rayos = rumbos.filter { $0.peso >= 0.15 * votos }.sorted { $0.peso > $1.peso }.prefix(4).map { atan2($0.y, $0.x) }
        let p = Punto(x: px / Double(c), y: py / Double(f))
        return Lectura(tipo: .lineas, eje: p.x, fuerza: calibrada(fz, max: lineasMax), punto: p, rayos: Array(rayos))
    }

    // MARK: - Lo que Alma ya marca (tercios y primer plano)

    /// Un sujeto más chico que esto (parte de la imagen) no se encuadra.
    static let sujetoMin = 0.015
    /// Desde esta área (o este alto) el sujeto llena el cuadro: primer plano.
    static let primerPlanoArea = 0.3
    static let primerPlanoAlto = 0.6

    /// Tercios y primer plano, de las cajas que MomentsMarcas ya sigue (sin Vision nuevo). El sujeto: la persona primero,
    /// si no el animal, si no lo que resalta; entre los del mismo tipo, el más grande. Con una persona o un animal, el punto
    /// son los ojos (un quinto del alto desde arriba); con un objeto, su centro.
    static func deSujeto(_ cajas: [MomentsMarcasReglas.Caja]) -> Lectura? {
        guard let s = cajas.min(by: { $0.tipo != $1.tipo ? $0.tipo < $1.tipo : $0.area > $1.area }), s.area >= sujetoMin else { return nil }
        let vivo = s.tipo != .objeto
        let p = Punto(x: s.centroX, y: vivo ? s.y + 0.2 * s.alto : s.centroY)
        if s.area >= primerPlanoArea || s.alto >= primerPlanoAlto {
            return Lectura(tipo: .primerPlano, eje: p.x, fuerza: 0.85, punto: p, caja: Rect(x: s.x, y: s.y, ancho: s.ancho, alto: s.alto))
        }
        return Lectura(tipo: .tercios, eje: p.x, fuerza: vivo ? 0.8 : 0.7, punto: p)
    }

    // MARK: - En la pantalla

    /// La meta de la línea: simetría y reflejo al centro; capas al tercio más cercano (en 0,5 justo, el de arriba: más suelo).
    /// `antes`: la meta de capas que ya tenía; cerca de la mitad (±0,08) se queda (la flecha no salta de arriba a abajo).
    static func meta(_ t: Tipo, eje: Double, antes: Double? = nil) -> Double {
        switch t {
        case .simetria, .reflejo: return 0.5
        case .capas:
            if let a = antes, abs(eje - 0.5) < 0.08 { return a }
            return eje <= 0.5 ? 1.0 / 3 : 2.0 / 3
        case .marco, .lineas, .tercios, .primerPlano:
            return metaPunto(t, Punto(x: eje, y: 0.5)).x   // los de punto usan metaPunto; esto es solo por si acaso
        }
    }

    /// Las cuatro esquinas de los tercios.
    static let esquinasTercios = [Punto(x: 1.0 / 3, y: 1.0 / 3), Punto(x: 2.0 / 3, y: 1.0 / 3), Punto(x: 1.0 / 3, y: 2.0 / 3), Punto(x: 2.0 / 3, y: 2.0 / 3)]
    /// Una meta nueva tiene que quedar al menos esto más cerca que la de antes para cambiar (la flecha no salta entre esquinas).
    static let cambioMeta = 0.08

    /// La meta de un punto, en la pantalla: marco al centro; líneas al centro o a la esquina de tercios más cercana; tercios a
    /// la esquina más cercana; primer plano con los ojos en el tercio de arriba (la x, entre los dos tercios).
    static func metaPunto(_ t: Tipo, _ p: Punto, antes: Punto? = nil) -> Punto {
        let opciones: [Punto]
        switch t {
        case .marco: return Punto(x: 0.5, y: 0.5)
        case .primerPlano: return Punto(x: max(1.0 / 3, min(2.0 / 3, p.x)), y: 1.0 / 3)
        case .lineas: opciones = [Punto(x: 0.5, y: 0.5)] + esquinasTercios
        default: opciones = esquinasTercios
        }
        let nueva = opciones.min { p.distancia($0) < p.distancia($1) }!
        if let a = antes, opciones.contains(a), a != nueva, p.distancia(nueva) + cambioMeta > p.distancia(a) { return a }
        return nueva
    }

    /// Qué parte de la imagen se ve en la vista, que la llena recortando lo que sobra (aspect-fill; la misma cuenta que
    /// MomentsMarcasReglas.aPantalla). 1 = se ve entera en ese lado.
    static func visible(imagen: (ancho: Double, alto: Double), vista: (ancho: Double, alto: Double)) -> (ancho: Double, alto: Double) {
        guard imagen.ancho > 0, imagen.alto > 0, vista.ancho > 0, vista.alto > 0 else { return (1, 1) }
        let s = max(vista.ancho / imagen.ancho, vista.alto / imagen.alto)
        return (min(1, vista.ancho / (imagen.ancho * s)), min(1, vista.alto / (imagen.alto * s)))
    }

    /// De la imagen (0…1) a la pantalla (0…1), con la parte visible `f` de ese lado.
    static func enPantalla(_ v: Double, visible f: Double) -> Double {
        guard f > 0 else { return v }
        return (v - (1 - f) / 2) / f
    }

    /// Hasta aquí (de la pantalla) entra a alineada; ya lista, sale solo pasado `toleranciaSalir` (con la mano que tiembla
    /// no parpadea ni da toques seguidos).
    static let tolerancia = 0.03
    static let toleranciaSalir = 0.05

    /// Las rayas punteadas de la meta, de orilla a orilla de la pantalla (0…1): `x` de arriba abajo, `y` a lo ancho.
    struct Rayas: Equatable {
        var x: [Double] = [], y: [Double] = []
    }

    /// Las de una línea: su meta.
    static func rayas(_ t: Tipo, meta m: Double) -> Rayas { t == .simetria ? Rayas(x: [m]) : Rayas(y: [m]) }

    /// Las de un punto: se cruzan en su meta. En tercios, los cuatro (cualquier esquina sirve); en primer plano, el tercio de
    /// arriba y, solo si los ojos quedan muy a un lado, el tercio de ese lado.
    static func rayas(_ t: Tipo, _ p: Punto, meta m: Punto) -> Rayas {
        switch t {
        case .tercios: return Rayas(x: [1.0 / 3, 2.0 / 3], y: [1.0 / 3, 2.0 / 3])
        case .primerPlano: return Rayas(x: m.x == p.x ? [] : [m.x], y: [m.y])
        default: return Rayas(x: [m.x], y: [m.y])
        }
    }

    /// Qué tan clara va la línea según lo que le falta para la meta (de la pantalla): de `claridadMin` lejos a 1 al llegar.
    static let claridadMin = 0.6
    static let faltaLejos = 0.25
    static func claridad(falta: Double, lista: Bool) -> Double {
        if lista { return 1 }
        let cerca = 1 - (falta - tolerancia) / (faltaLejos - tolerancia)
        return claridadMin + (1 - claridadMin) * max(0, min(1, cerca))
    }

    /// La flecha apunta hacia donde está la línea respecto de la meta: ahí hay que mover el teléfono. Mover a la izquierda
    /// corre la imagen a la derecha (el eje viene al centro); inclinar hacia abajo sube la línea.
    static func flecha(_ t: Tipo, ejePantalla e: Double, meta m: Double, estaba: Flecha? = nil) -> Flecha {
        if abs(e - m) <= (estaba == .lista ? toleranciaSalir : tolerancia) { return .lista }
        switch t {
        case .simetria, .marco, .lineas, .tercios, .primerPlano: return e < m ? .izquierda : .derecha
        case .reflejo, .capas: return e > m ? .abajo : .arriba
        }
    }

    /// La flecha de un punto: lista si está a `tolerancia` de la meta en los dos ejes (ya lista, sale pasado
    /// `toleranciaSalir`). Si no, por el eje que más falta; para no saltar de un eje al otro, sigue el de antes mientras el
    /// otro no falte 1,5 veces más. Punto a la izquierda de la meta: a la izquierda; punto debajo: inclina abajo.
    static func flecha(_ p: Punto, meta m: Punto, estaba: Flecha? = nil) -> Flecha {
        let tol = estaba == .lista ? toleranciaSalir : tolerancia
        let ex = abs(p.x - m.x), ey = abs(p.y - m.y)
        if ex <= tol, ey <= tol { return .lista }
        let horizontal: Bool
        if ex <= tol { horizontal = false }
        else if ey <= tol { horizontal = true }
        else if estaba == .izquierda || estaba == .derecha { horizontal = ey <= 1.5 * ex }
        else if estaba == .arriba || estaba == .abajo { horizontal = ex > 1.5 * ey }
        else { horizontal = ex >= ey }
        if horizontal { return p.x < m.x ? .izquierda : .derecha }
        return p.y > m.y ? .abajo : .arriba
    }

    /// Para VoiceOver: «Guía de la toma: simetría, gira a la izquierda».
    static func voz(_ t: Tipo, _ f: Flecha) -> String { "Guía de la toma: " + t.dicho + ", " + accion(f) }

    /// Lo que cabe en la letra de las guías del visor (la usa la Guía de movimiento); la vista achica hasta 0,8 si hace falta.
    static let maxLetras = 30

    private static func accion(_ f: Flecha) -> String {
        switch f {
        case .izquierda: return "gira a la izquierda"
        case .derecha: return "gira a la derecha"
        case .arriba: return "inclina arriba"
        case .abajo: return "inclina abajo"
        case .lista: return "lista"
        }
    }

    // MARK: - La calma (que no tiemble ni salte)

    /// Lo que vive un tipo sin volver a verse (s).
    static let vida = 1.5
    /// Lo que otro tipo tiene que ganar seguido para tomar su lugar (s).
    static let cambio = 0.75
    /// Lo que un tipo tiene que verse antes de aparecer la primera vez (s): sin parpadeo de entrada.
    static let entrada = 0.5
    /// Cuánto se acerca el eje a lo nuevo en cada lectura (0…1).
    static let suavizado = 0.5
    /// Más lejos que esto (0…1) es otra línea (en capas, otra orilla): entra con la misma calma que otro tipo, sin promediar.
    static let brinco = 0.12

    /// Lo que se dibuja, con su calma.
    struct Estado: Equatable {
        var tipo: Tipo?
        var eje = 0.5
        var capas: [Double] = []
        /// Cuándo se vio por última vez el tipo de ahora.
        var visto = 0.0
        /// El que quiere entrar y desde cuándo gana.
        var candidato: Tipo?
        var candidatoEje = 0.5
        var candidatoDesde = 0.0
        /// En los tipos de punto: el punto (con su calma), la caja y los rayos.
        var punto: Punto? = nil
        var caja: Rect? = nil
        var rayos: [Double] = []
        var candidatoPunto: Punto? = nil
    }

    /// Qué tan lejos está una lectura de lo de antes: en los de punto, la distancia entre puntos; en los otros, entre ejes.
    private static func lejos(_ l: Lectura, eje: Double, punto: Punto?) -> Double {
        if l.tipo.dePunto, let a = l.punto, let b = punto { return a.distancia(b) }
        return abs(l.eje - eje)
    }

    private static func acercar(_ a: Double, _ b: Double) -> Double { a + suavizado * (b - a) }

    /// La lectura nueva (o nil: nada claro) sobre el estado de antes.
    static func seguir(_ e: Estado, _ l: Lectura?, ahora: Double) -> Estado {
        var n = e
        // Una lectura floja (bajo su umbral) solo vale para la que ya se ve, en el mismo lugar.
        let vale = l.map { $0.fuerza >= umbral || ($0.tipo == e.tipo && lejos($0, eje: e.eje, punto: e.punto) <= brinco) } ?? false
        guard let l, vale else {
            n.candidato = nil
            if n.tipo != nil, ahora - n.visto > vida { n = Estado() }
            return n
        }
        if l.tipo == e.tipo, lejos(l, eje: e.eje, punto: e.punto) <= brinco {
            n.eje += suavizado * (l.eje - e.eje)
            n.capas = l.capas
            if let p = l.punto {
                let a = e.punto ?? p
                n.punto = Punto(x: acercar(a.x, p.x), y: acercar(a.y, p.y))
                n.eje = n.punto!.x
            }
            if let c = l.caja {
                let a = e.caja ?? c
                n.caja = Rect(x: acercar(a.x, c.x), y: acercar(a.y, c.y), ancho: acercar(a.ancho, c.ancho), alto: acercar(a.alto, c.alto))
            } else { n.caja = nil }
            n.rayos = l.rayos
            n.visto = ahora
            n.candidato = nil
            return n
        }
        if n.candidato != l.tipo || lejos(l, eje: n.candidatoEje, punto: n.candidatoPunto) > brinco { n.candidato = l.tipo; n.candidatoDesde = ahora }
        n.candidatoEje = l.eje
        n.candidatoPunto = l.punto
        if ahora - n.candidatoDesde >= (e.tipo == nil ? entrada : cambio) {
            return Estado(tipo: l.tipo, eje: l.eje, capas: l.capas, visto: ahora, punto: l.punto, caja: l.caja, rayos: l.rayos)
        }
        if n.tipo != nil, ahora - n.visto > vida { n.tipo = nil; n.capas = []; n.punto = nil; n.caja = nil; n.rayos = [] }
        return n
    }
}
