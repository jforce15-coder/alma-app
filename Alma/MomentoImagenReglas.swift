import Foundation

/// La imagen del Moment sin parpadeo (Moments v3, T1; Juan, 16-dic-2026: «Debemos corregir el flickering del slomotion»).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/MomentoImagen (testflight.yml, «Probar la imagen del Moment»). La usa
/// MomentoImagen.swift, que mide la luz de cada cuadro y arma el videoComposition del Moment.
///   · Por qué parpadea: las bombillas laten con la red eléctrica, 100 veces por segundo en España (50 Hz) y 120 en Guatemala
///     (60 Hz). A 240 cuadros por segundo cada cuadro agarra otra parte del latido y, estirado ×8, se ve como parpadeo.
///   · El arreglo: se mide la luz media de cada cuadro y se empareja con la media de los cuadros de alrededor en una ventana
///     de 1/20 s, que dura justo 5 latidos de 100 Hz y 6 de 120 Hz (y sus armónicos): el latido se borra entero y lo que
///     cambia más despacio (se prende una lámpara, la toma pasa a una zona clara) se queda.
/// Imagen propia (Moments v3, T7; Juan, 16-dic-2026: «En el máximo zoom… necesitamos nuestro propio picture enhancement para
/// zoom… Adaptarse a la luz: buscar momentos cálidos, soft shadow, luz Fuji; y de noche con poca luz adaptarse
/// inmediatamente»). Todo en el teléfono, al armar (a 240 cuadros en vivo no alcanza):
///   · Nitidez en zoom: los 240 cuadros son la ventaja. Cada cuadro del Moment se junta con 1 o 2 de los grabados justo antes
///     (menos ruido) salvo donde algo se mueve (la máscara de movimiento), y después se afila según el zoom con que se grabó.
///   · Luz cálida y suave: una curva propia (sombras levantadas, altas luces tibias, contraste suave) debajo del Look del rollo.
///   · Noche al instante: si la cámara llega a su ISO máximo con la exposición al tope (1/240), Moments baja a 120 cuadros
///     (el doble de luz por cuadro) y, si sigue oscuro, a 60; el lento queda ×4 o ×2 (MomentsReglas.factorLento). Con luz, vuelve.
///   · El giro: si el teléfono no gira la toma antes del filtro, se gira aquí (nunca sale un Moment de lado).
enum MomentoImagenReglas {

    /// La ventana de la media: 1/20 s = 5 latidos de 100 Hz = 6 latidos de 120 Hz.
    static let ventana = 0.05
    /// Debajo de esto no hay parpadeo que corregir (a 30 cuadros cada cuadro ya junta varios latidos).
    static let fpsMinimo = 59.0
    /// Lo más que se corrige un cuadro (un LED que se apaga casi entero en cada latido pide el doble).
    static let gananciaMinima = 0.5
    static let gananciaMaxima = 2.0
    /// Un cuadro casi negro no se toca (no hay luz que emparejar y solo se subiría el ruido).
    static let luzMinima = 0.02

    /// Cuántos cuadros entran en la ventana a esos cuadros por segundo (240 → 12, 120 → 6, 60 → 3).
    static func cuadrosVentana(fps: Double, ventanaSeg: Double = ventana) -> Int {
        max(1, Int((ventanaSeg * fps).rounded()))
    }

    /// La ganancia de cada cuadro: la luz media de la ventana alrededor del cuadro dividida por la luz del cuadro. `luces[k]`
    /// es la luz media del cuadro k (de 0 a 1). En las orillas la ventana no se achica: se corre hacia adentro (así sigue
    /// midiendo latidos enteros). Con menos de 59 cuadros por segundo, todo 1.
    static func ganancias(luces: [Double], fps: Double, ventanaSeg: Double = ventana) -> [Double] {
        let n = luces.count
        guard n >= 3, fps >= fpsMinimo else { return [Double](repeating: 1, count: n) }
        let w = min(n, cuadrosVentana(fps: fps, ventanaSeg: ventanaSeg))
        var suma = [Double](repeating: 0, count: n + 1)
        for k in 0 ..< n { suma[k + 1] = suma[k] + luces[k] }
        var g = [Double](repeating: 1, count: n)
        for k in 0 ..< n {
            let a = max(0, min(k - w / 2, n - w))
            let media = (suma[a + w] - suma[a]) / Double(w)
            let v = luces[k]
            guard v >= luzMinima, media >= luzMinima else { continue }
            g[k] = max(gananciaMinima, min(gananciaMaxima, media / v))
        }
        return g
    }

    /// Cuánto varía una serie de luces: (la más alta − la más baja) / la media. 0 = pareja.
    static func variacion(_ xs: [Double]) -> Double {
        guard let mx = xs.max(), let mn = xs.min(), !xs.isEmpty else { return 0 }
        let media = xs.reduce(0, +) / Double(xs.count)
        return media > 0 ? (mx - mn) / media : 0
    }

    /// La luz se mide en el brillo del video (con su curva); Core Image filtra en luz lineal. Para que el brillo del cuadro
    /// suba `g` veces, la luz lineal sube g^2,2.
    static func gananciaLineal(_ g: Double) -> Double { pow(max(0, g), 2.2) }

    /// El cuadro que se ve en el segundo `t` de la toma: el último que empieza antes (con un cuarto de cuadro de holgura,
    /// por los tiempos que no caen justos). `tiempos` va en orden. nil si no hay cuadros.
    static func indice(en t: Double, tiempos: [Double], fps: Double) -> Int? {
        guard !tiempos.isEmpty else { return nil }
        let holgura = fps > 0 ? 0.25 / fps : 0.001
        let x = t + holgura
        if x < tiempos[0] { return 0 }
        var lo = 0, hi = tiempos.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if tiempos[mid] <= x { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// La ganancia del segundo `t` de la toma (1 si no hay medida).
    static func ganancia(en t: Double, tiempos: [Double], ganancias g: [Double], fps: Double) -> Double {
        guard g.count == tiempos.count, let i = indice(en: t, tiempos: tiempos, fps: fps) else { return 1 }
        return g[i]
    }

    /// La luz media de un cuadro (de 0 a 1) a partir de su plano de brillo (un byte por punto, `fila` bytes por línea),
    /// mirando un punto de cada `paso` en las dos direcciones (rápido y de sobra para la media).
    static func luzMedia(_ bytes: UnsafeRawBufferPointer, ancho: Int, alto: Int, fila: Int, paso: Int = 8) -> Double {
        guard ancho > 0, alto > 0, fila >= ancho, bytes.count >= fila * (alto - 1) + ancho else { return 0 }
        let p = max(1, paso)
        var s = 0, n = 0
        var y = p / 2
        while y < alto {
            var x = p / 2
            let base = y * fila
            while x < ancho { s += Int(bytes[base + x]); n += 1; x += p }
            y += p
        }
        return n > 0 ? Double(s) / Double(n) / 255 : 0
    }

    // MARK: - Noche al instante (T7): 240 → 120 → 60 cuadros según la luz

    /// La luz que ve la cámara ahora: su ISO y su exposición (segundos), con los topes del formato.
    struct Luz: Equatable {
        var iso: Double
        var isoMax: Double
        var exposicion: Double
        var exposicionMax: Double
    }

    /// Entre cuánto se parten los cuadros por segundo: 1 (240), 2 (120) o 4 (60). Así cada cuadro grabado sigue siendo un
    /// cuadro del Moment a 30 (240 → lento ×8, 120 → ×4, 60 → ×2).
    static let divisores = [1, 2, 4]
    /// Se baja cuando la cámara usa el 90 % de lo que da (ISO × exposición) y se sube cuando arriba usaría menos del 45 %:
    /// entre los dos hay el doble de luz, así no va y vuelve.
    static let usoParaBajar = 0.9
    static let usoParaSubir = 0.45
    /// Bajar es al instante (un trompetista a la luz de las velas); subir espera 2 s de luz de sobra.
    static let esperaBajar = 0.3
    static let esperaSubir = 2.0

    /// Lo más que da la cámara a esos cuadros por segundo: ISO máximo × la exposición más larga que cabe en un cuadro.
    static func capacidad(fps: Double, isoMax: Double, exposicionMax: Double) -> Double {
        guard fps > 0 else { return 0 }
        return max(0, isoMax) * max(0, min(exposicionMax, 1 / fps))
    }

    /// Los divisores que caben en el formato: los cuadros por segundo (tope ÷ divisor) no bajan de su mínimo ni de 59
    /// (debajo ya no hay lento que valga ni parpadeo que corregir).
    static func divisoresPosibles(tope: Double, minimo: Double) -> [Int] {
        let piso = max(minimo, fpsMinimo) - 0.01
        let ds = divisores.filter { tope / Double($0) >= piso }
        return ds.isEmpty ? [1] : ds
    }

    /// El divisor que toca con esta luz. `actual` es el de ahora, `tope` los cuadros por segundo del formato (240),
    /// `desdeCambio` los segundos desde el último cambio. Mientras graba no cambia (un Moment va entero a la misma velocidad).
    static func divisorParaLuz(_ actual: Int, luz: Luz, tope: Double, minimo: Double, desdeCambio: Double, grabando: Bool) -> Int {
        let posibles = divisoresPosibles(tope: tope, minimo: minimo)
        let ahora = posibles.contains(actual) ? actual : (posibles.last(where: { $0 <= actual }) ?? posibles[0])
        guard !grabando, tope > 0, luz.isoMax > 0, luz.exposicionMax > 0 else { return ahora }
        let usada = max(0, luz.iso) * max(0, luz.exposicion)
        if let i = posibles.firstIndex(of: ahora) {
            // Más oscuro: al siguiente (la mitad de cuadros, el doble de luz por cuadro).
            if i + 1 < posibles.count, desdeCambio >= esperaBajar,
               usada >= usoParaBajar * capacidad(fps: tope / Double(ahora), isoMax: luz.isoMax, exposicionMax: luz.exposicionMax) {
                return posibles[i + 1]
            }
            // Volvió la luz: al anterior, si allá arriba sobraría luz.
            if i > 0, desdeCambio >= esperaSubir,
               usada <= usoParaSubir * capacidad(fps: tope / Double(posibles[i - 1]), isoMax: luz.isoMax, exposicionMax: luz.exposicionMax) {
                return posibles[i - 1]
            }
        }
        return ahora
    }

    /// Lo que dice la leyenda del visor en Moments: «240 CUADROS/S · 5 S» o, con poca luz, «120 CUADROS/S · POCA LUZ».
    static func leyendaLuz(fps: Double, divisor: Int) -> String {
        "\(Int(fps.rounded())) CUADROS/S · " + (divisor > 1 ? "POCA LUZ" : "5 S")
    }

    // MARK: - La toma: con qué zoom y cuánta luz se grabó (T7)

    /// Lo que la cámara sabía al grabar el Moment: el zoom que se veía (×1 = lente normal) y el ISO de ese momento dividido
    /// por su máximo (0 = mucha luz, 1 = la cámara al tope).
    struct Toma: Equatable {
        var zoom: Double = 1
        var isoRelativo: Double = 0
    }

    // MARK: - Nitidez en zoom (T7)

    /// Hasta ×1,2 no se afila (la imagen es la del sensor); desde ahí sube parejo hasta ×3, el tope de Moments.
    static let zoomSinNitidez = 1.2
    static let zoomNitidezTope = 3.0
    /// La nitidez de Core Image (CISharpenLuminance: solo el brillo, así el color no se ensucia) y su radio, en ×3.
    static let nitidezMaxima = 0.8
    static let radioMinimo = 1.0
    static let radioMaximo = 2.2
    /// Con mucho ISO (noche) se afila menos: afilar el grano lo hace más visible.
    static let nocheDesde = 0.6
    static let nitidezDeNoche = 0.6

    /// Cuánto se afila y con qué radio, según el zoom y la luz de la toma.
    static func nitidez(zoom: Double, isoRelativo: Double = 0) -> (cantidad: Double, radio: Double) {
        let t = max(0, min(1, (zoom - zoomSinNitidez) / (zoomNitidezTope - zoomSinNitidez)))
        guard t > 0 else { return (0, radioMinimo) }
        let noche = isoRelativo >= nocheDesde ? nitidezDeNoche : 1
        return (nitidezMaxima * t * noche, radioMinimo + (radioMaximo - radioMinimo) * t)
    }

    // MARK: - Menos ruido con los cuadros vecinos (T7)

    /// Desde aquí la toma tiene ruido que vale la pena quitar: zoom digital o ISO alto.
    static let zoomConRuido = 1.5
    static let isoConRuido = 0.25

    /// Los pesos para juntar el cuadro con los grabados justo antes: el primero es el cuadro mismo (siempre el que más pesa).
    /// [1] = no se junta. A 100 cuadros o más, 3 cuadros (1/120 s de toma); más lento, 2 (a 60 tres ya se verían corridos).
    static func pesos(zoom: Double, fps: Double, isoRelativo: Double) -> [Double] {
        guard fps >= fpsMinimo, zoom >= zoomConRuido || isoRelativo >= isoConRuido else { return [1] }
        return fps >= 100 ? [0.5, 0.3, 0.2] : [0.6, 0.4]
    }

    /// La diferencia de color (de 0 a 1, en el brillo que se ve) desde la que ese punto «se movió» y no se junta.
    static let umbralMovimiento = 0.08
    /// Cuánto del vecino entra en un punto según cuánto cambió: entero hasta la mitad del umbral, nada desde 1,5 umbrales.
    static func mascara(diferencia d: Double, umbral: Double = umbralMovimiento) -> Double {
        let p = coeficientesMascara(umbral: umbral)
        return max(0, min(1, p.sesgo + p.peso * 3 * max(0, d)))
    }
    /// La misma máscara para Core Image (CIColorMatrix): cada canal = sesgo + peso × (r + g + b).
    static func coeficientesMascara(umbral: Double = umbralMovimiento) -> (peso: Double, sesgo: Double) {
        (-1 / (3 * max(0.0001, umbral)), 1.5)
    }

    /// ¿El cuadro guardado en `guardado` es el vecino número `j` (1 = el de justo antes) del que se pide en `ahora`? Los
    /// cuadros del Moment van cada `paso` (1/30 s); al saltar (el bucle vuelve, el dedo movió el tramo) no lo es.
    static func esVecino(guardado: Double, ahora: Double, j: Int, paso: Double) -> Bool {
        guard paso > 0, j > 0 else { return false }
        return abs((ahora - guardado) - Double(j) * paso) < 0.25 * paso
    }

    // MARK: - Luz cálida y suave (T7): «luz Fuji, soft shadow»

    /// Una curva por canal en el brillo que se ve (0 a 1): f(0) levanta las sombras, f(½) deja el gris medio (casi) igual,
    /// f(1) baja un poco las altas luces y la pendiente en ½ (menos de 1) suaviza el contraste. El rojo sube y el azul baja
    /// en las altas luces: tibias. Va debajo del Look del rollo (que pone su propio color).
    struct Punto: Equatable {
        var negro: Double
        var medio: Double
        var blanco: Double
        var pendiente: Double
    }
    static let curvaRojo = Punto(negro: 0.04, medio: 0.508, blanco: 0.99, pendiente: 0.86)
    static let curvaVerde = Punto(negro: 0.035, medio: 0.5, blanco: 0.975, pendiente: 0.86)
    static let curvaAzul = Punto(negro: 0.03, medio: 0.49, blanco: 0.945, pendiente: 0.86)

    /// Los coeficientes (a, b, c, d) de f(x) = a + b·x + c·x² + d·x³ que pasa por esos puntos (para CIColorPolynomial).
    static func coeficientes(_ p: Punto) -> [Double] {
        let a = p.negro, u = p.blanco - p.negro, m = p.medio - p.negro
        let d = 4 * (u - p.pendiente)
        let b = 4 * m - u + d / 2
        let c = u - d - b
        return [a, b, c, d]
    }

    static func curva(_ x: Double, _ k: [Double]) -> Double {
        guard k.count == 4 else { return x }
        return k[0] + k[1] * x + k[2] * x * x + k[3] * x * x * x
    }

    // MARK: - El giro de la toma (T7)

    /// El giro con que se grabó la toma: su preferredTransform (a, b, c, d) y su tamaño sin girar.
    struct Giro: Equatable {
        var a: Double, b: Double, c: Double, d: Double
        var ancho: Double, alto: Double
    }

    /// La orientación EXIF del preferredTransform: 1 derecho, 6 a la derecha (vertical, lo normal del iPhone), 3 de cabeza,
    /// 8 a la izquierda; 2, 4, 5 y 7 los mismos en espejo.
    static func orientacion(_ g: Giro) -> Int32 {
        let a = g.a.rounded(), b = g.b.rounded(), c = g.c.rounded(), d = g.d.rounded()
        switch (a, b, c, d) {
        case (1, 0, 0, 1): return 1
        case (-1, 0, 0, 1): return 2
        case (-1, 0, 0, -1): return 3
        case (1, 0, 0, -1): return 4
        case (0, 1, 1, 0): return 5
        case (0, 1, -1, 0): return 6
        case (0, -1, -1, 0): return 7
        case (0, -1, 1, 0): return 8
        default: return 1
        }
    }

    /// El tamaño ya girado (de lado: ancho y alto se cambian).
    static func tamanoGirado(_ g: Giro) -> (ancho: Double, alto: Double) {
        orientacion(g) >= 5 ? (g.alto, g.ancho) : (g.ancho, g.alto)
    }

    /// ¿Hay que girar el cuadro que llega al filtro? Solo si la toma va de lado y el cuadro llega con su tamaño sin girar
    /// (el teléfono no lo giró). Si ya llega girado, no se toca (girarlo otra vez lo dejaría de lado).
    static func hayQueGirar(ancho: Double, alto: Double, _ g: Giro) -> Bool {
        guard orientacion(g) >= 5, abs(g.ancho - g.alto) > 1 else { return false }
        return abs(ancho - g.ancho) <= 1 && abs(alto - g.alto) <= 1
    }
}
