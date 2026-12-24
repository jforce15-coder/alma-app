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
///   · Nitidez en zoom: los 240 cuadros son la ventaja. Cada cuadro del Moment es un cuadro grabado; solo de noche cerrada
///     se junta con el de justo antes (menos ruido) salvo donde algo se mueve. Después se afila según el zoom con que se grabó.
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
    /// Con `parpadeo` (luces que laten, medido por `Antiparpadeo`) y un formato de 200 cuadros o más, no baja de 2 (240 → 120):
    /// a 120 cuadros cada cuadro puede exponer 1/120 s, un latido entero de la red de 60 Hz, y las franjas desaparecen
    /// (Juan, 18-dic-2026: «solucionar el tema del flickering en las luces en la noche»).
    static func divisorParaLuz(_ actual: Int, luz: Luz, tope: Double, minimo: Double, desdeCambio: Double, grabando: Bool, parpadeo: Bool = false) -> Int {
        let posibles = divisoresPosibles(tope: tope, minimo: minimo)
        let ahora = posibles.contains(actual) ? actual : (posibles.last(where: { $0 <= actual }) ?? posibles[0])
        guard !grabando, tope > 0, luz.isoMax > 0, luz.exposicionMax > 0 else { return ahora }
        if parpadeo, tope >= 200, ahora < 2, posibles.contains(2) {
            return 2
        }
        let usada = max(0, luz.iso) * max(0, luz.exposicion)
        if let i = posibles.firstIndex(of: ahora) {
            // Más oscuro: al siguiente (la mitad de cuadros, el doble de luz por cuadro).
            if i + 1 < posibles.count, desdeCambio >= esperaBajar,
               usada >= usoParaBajar * capacidad(fps: tope / Double(ahora), isoMax: luz.isoMax, exposicionMax: luz.exposicionMax) {
                return posibles[i + 1]
            }
            // Volvió la luz: al anterior, si allá arriba sobraría luz.
            if i > 0, desdeCambio >= esperaSubir, !(parpadeo && tope >= 200 && posibles[i - 1] < 2),
               usada <= usoParaSubir * capacidad(fps: tope / Double(posibles[i - 1]), isoMax: luz.isoMax, exposicionMax: luz.exposicionMax) {
                return posibles[i - 1]
            }
        }
        return ahora
    }

    /// Lo que dice la leyenda del visor en Moments: «240 CUADROS/S · 5 S», con poca luz «120 CUADROS/S · POCA LUZ» y con
    /// el antiparpadeo puesto «120 CUADROS/S · SIN PARPADEO».
    static func leyendaLuz(fps: Double, divisor: Int, antiparpadeo: Bool = false) -> String {
        "\(Int(fps.rounded())) CUADROS/S · " + (antiparpadeo ? "SIN PARPADEO" : divisor > 1 ? "POCA LUZ" : "5 S")
    }

    // MARK: - Luces de noche que laten (Juan, 18-dic-2026: «el flickering en las luces en la noche»)
    //
    // La ganancia de T1 empareja la luz de todo el cuadro, y de noche no alcanza: (a) el sensor lee fila por fila, así que el
    // latido de 120 Hz sale como franjas que suben (cada fila tiene otra luz) y (b) cada lámpara late con su fase. Dos arreglos:
    //   · Al grabar (lo que hacen los profesionales): si se mide parpadeo, Moments baja a 120 cuadros y fija la obturación en
    //     1/120 s (un latido entero por cuadro), con el ISO siguiendo a la escena (`isoCorregido`).
    //   · Al armar: la ganancia va por zonas (`lucesZonas`, `gananciasZonas`), así se borran también las franjas.

    /// Lo que varía la luz, ya sin lo lento, desde lo que se considera parpadeo (4 %).
    static let umbralParpadeo = 0.04
    /// Las muestras mínimas para decidir (en segundos) y los cuadros por segundo mínimos (a menos, cada cuadro ya junta latidos).
    static let muestrasParpadeo = 0.25
    static let fpsParpadeo = 100.0
    /// La obturación anclada a la red de Guatemala (60 Hz → la luz late 120 veces por segundo).
    static let obturacionRed = 1.0 / 120
    /// Lo más que sube o baja el ISO en cada revisión (1/3 de paso): sin saltos de luz.
    static let pasoISO = 1.0 / 3

    /// ¿Las luces laten? A cada luz se le resta la media de su ventana (1/20 s: latidos enteros) y se mira cuánto queda.
    static func hayParpadeo(luces: [Double], fps: Double) -> Bool {
        let n = luces.count
        guard fps >= fpsParpadeo, Double(n) >= muestrasParpadeo * fps else { return false }
        let media = luces.reduce(0, +) / Double(n)
        guard media >= luzMinima else { return false }
        let w = min(n, cuadrosVentana(fps: fps))
        var suma = [Double](repeating: 0, count: n + 1)
        for k in 0 ..< n { suma[k + 1] = suma[k] + luces[k] }
        var lo = Double.infinity, hi = -Double.infinity
        for k in 0 ..< n {
            let a = max(0, min(k - w / 2, n - w))
            let r = luces[k] - (suma[a + w] - suma[a]) / Double(w)
            lo = min(lo, r); hi = max(hi, r)
        }
        return (hi - lo) / media > umbralParpadeo
    }

    /// Lo mínimo que late una luz para corregirla al armar (1 % de su brillo) y qué parte de lo que cambia la zona tiene que
    /// ser ese latido.
    static let latidoMinimo = 0.01
    static let latidoParte = 0.35

    /// ¿Esta luz late **con la red** (100 o 120 veces por segundo)? Antes la ganancia se ponía siempre: alguien que cruzaba una
    /// zona a pleno sol también cambiaba su luz, y el Moment le ponía un halo que subía y bajaba (Juan, 24-dic-2026: el lento
    /// del iPhone sale casi perfecto y el de Moments no). Se busca el latido en su frecuencia, tal como lo ve la cámara (a 120
    /// cuadros, el de 100 se ve como 20), después de quitar lo lento.
    static func lateConLaRed(_ luces: [Double], fps: Double) -> Bool {
        let n = luces.count
        guard fps >= fpsMinimo, Double(n) >= 0.2 * fps else { return false }
        let media = luces.reduce(0, +) / Double(n)
        guard media >= luzMinima else { return false }
        let w = min(n, cuadrosVentana(fps: fps))
        var suma = [Double](repeating: 0, count: n + 1)
        for k in 0 ..< n { suma[k + 1] = suma[k] + luces[k] }
        let r = (0 ..< n).map { k -> Double in
            let a = max(0, min(k - w / 2, n - w))
            return luces[k] - (suma[a + w] - suma[a]) / Double(w)
        }
        let total = r.reduce(0) { $0 + $1 * $1 } / Double(n)
        guard total > 0 else { return false }
        for red in [100.0, 120.0] {
            let vista = abs(red - (red / fps).rounded() * fps)
            guard vista > 1 else { continue }   // cada cuadro junta el mismo latido entero: no se ve
            var c = 0.0, s = 0.0, cc = 0.0, ss = 0.0
            for k in 0 ..< n {
                let x = 2 * Double.pi * vista * Double(k) / fps
                c += r[k] * cos(x); s += r[k] * sin(x)
                cc += cos(x) * cos(x); ss += sin(x) * sin(x)
            }
            // La fuerza media de ese latido (en su mitad de frecuencia, 120 a 240 cuadros, solo hay coseno).
            let fuerza = ((cc > 1e-6 ? c * c / cc : 0) + (ss > 1e-6 * Double(n) ? s * s / ss : 0)) / Double(n)
            if (2 * fuerza).squareRoot() / media >= latidoMinimo, fuerza / total >= latidoParte { return true }
        }
        return false
    }

    /// El ISO que corrige la exposición con la obturación fija: `desfaseEV` es lo que la cámara dice que falta (negativo =
    /// oscuro). Sube o baja como mucho 1/3 de paso por llamada y nunca sale de [minimo, maximo].
    static func isoCorregido(iso: Double, desfaseEV: Double, minimo: Double, maximo: Double) -> Double {
        let ev = max(-pasoISO, min(pasoISO, -desfaseEV))
        return max(minimo, min(maximo, iso * pow(2, ev)))
    }

    /// El ISO con que se arranca la obturación fija: el mismo brillo que tenía la cámara en automático.
    static func isoInicial(iso: Double, exposicion: Double, minimo: Double, maximo: Double) -> Double {
        max(minimo, min(maximo, iso * exposicion / obturacionRed))
    }

    /// Cuándo se pone y se quita el antiparpadeo de captura. Con la obturación en 1/120 el latido ya no se ve, así que no
    /// se puede medir si sigue: queda puesto mientras la escena tenga la misma luz (entre la mitad y el doble de cuando
    /// entró). Si la luz cambia por 2 s seguidos (otra escena), se quita y se vuelve a medir a 240.
    struct Antiparpadeo: Equatable {
        private(set) var puesto = false
        private var luzEntrada = 0.0
        private var fueraDesde: Double?
        static let salida = 2.0

        init() {}

        /// `parpadeo`: lo medido ahora (solo vale sin el antiparpadeo puesto); `luz`: la luz media; `t`: segundos.
        /// Devuelve si queda puesto. Mientras graba no cambia.
        mutating func revisar(parpadeo: Bool, luz: Double, t: Double, grabando: Bool) -> Bool {
            guard !grabando else { return puesto }
            if !puesto {
                if parpadeo { puesto = true; luzEntrada = max(luz, MomentoImagenReglas.luzMinima); fueraDesde = nil }
                return puesto
            }
            let r = luz / luzEntrada
            if r >= 0.5 && r <= 2 { fueraDesde = nil; return true }
            if let f = fueraDesde {
                if t - f >= Self.salida { puesto = false; fueraDesde = nil }
            } else {
                fueraDesde = t
            }
            return puesto
        }

        mutating func quitar() { puesto = false; fueraDesde = nil }
    }

    // MARK: - La ganancia por zonas (al armar)

    /// La rejilla de zonas: 16 filas (las franjas del sensor van por filas) y 4 columnas (cada lámpara en su lado).
    static let filas = 16
    static let columnas = 4

    /// La luz media de cada zona (fila mayor: zona = fila × columnas + columna), mirando un punto de cada `paso`.
    static func lucesZonas(_ bytes: UnsafeRawBufferPointer, ancho: Int, alto: Int, fila: Int, filas: Int = filas, columnas: Int = columnas, paso: Int = 4) -> [Double] {
        let nz = filas * columnas
        guard ancho > 0, alto > 0, filas > 0, columnas > 0, fila >= ancho, bytes.count >= fila * (alto - 1) + ancho else {
            return [Double](repeating: 0, count: max(0, nz))
        }
        var s = [Int](repeating: 0, count: nz), n = [Int](repeating: 0, count: nz)
        let p = max(1, paso)
        var y = p / 2
        while y < alto {
            let zf = min(filas - 1, y * filas / alto), base = y * fila
            var x = p / 2
            while x < ancho {
                let z = zf * columnas + min(columnas - 1, x * columnas / ancho)
                s[z] += Int(bytes[base + x]); n[z] += 1
                x += p
            }
            y += p
        }
        return (0 ..< nz).map { n[$0] > 0 ? Double(s[$0]) / Double(n[$0]) / 255 : 0 }
    }

    /// Las ganancias por zona de cada cuadro (`series[cuadro][zona]`): la de T1 en la serie de cada zona y, en cada cuadro,
    /// un suavizado leve con las filas vecinas de la misma columna (así no se ven bloques). Siempre dentro de los topes.
    static func gananciasZonas(_ series: [[Double]], fps: Double, filas: Int = filas, columnas: Int = columnas) -> [[Double]] {
        let n = series.count, nz = filas * columnas
        guard n > 0, nz > 0, series.allSatisfy({ $0.count == nz }) else { return series.map { $0.map { _ in 1 } } }
        var g = [[Double]](repeating: [Double](repeating: 1, count: nz), count: n)
        for z in 0 ..< nz {
            let serie = series.map { $0[z] }
            guard lateConLaRed(serie, fps: fps) else { continue }   // nada late en esta zona: no se toca
            let gz = ganancias(luces: serie, fps: fps)
            for k in 0 ..< n { g[k][z] = gz[k] }
        }
        guard filas > 2 else { return g }
        for k in 0 ..< n {
            let c = g[k]
            for f in 0 ..< filas {
                for col in 0 ..< columnas {
                    let z = f * columnas + col
                    let arriba = c[max(0, f - 1) * columnas + col], abajo = c[min(filas - 1, f + 1) * columnas + col]
                    g[k][z] = max(gananciaMinima, min(gananciaMaxima, 0.25 * arriba + 0.5 * c[z] + 0.25 * abajo))
                }
            }
        }
        return g
    }

    // MARK: - La toma: con qué zoom y cuánta luz se grabó (T7)

    /// Lo que la cámara sabía al grabar el Moment: el zoom que se veía (×1 = lente normal) y el ISO de ese momento dividido
    /// por su máximo (0 = mucha luz, 1 = la cámara al tope).
    /// `escala`: el ancho del formato con que se grabó dividido por 1920 (4K = 2): con más píxeles, el mismo zoom recorta
    /// menos y se afila como si fuera menos zoom (`zoomEfectivo`).
    struct Toma: Equatable {
        var zoom: Double = 1
        var isoRelativo: Double = 0
        var escala: Double = 1

        var zoomEfectivo: Double { zoom / max(1, escala) }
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
    /// Solo con el ISO muy alto (noche cerrada). Antes también con zoom o con la luz normal de una casa, y con la mano que se
    /// mueve el cuadro de antes no calza con este: salía blando y con estela en lo que se mueve (Juan, 24-dic-2026). El
    /// iPhone ya quita ruido al grabar; el zoom lo cuidan el formato (MomentsReglas.mejorFormato) y la nitidez.
    static let isoConRuido = 0.6

    /// Los pesos para juntar el cuadro con los grabados justo antes: el primero es el cuadro mismo (siempre el que más pesa).
    /// [1] = no se junta, lo normal. De noche cerrada y a 100 cuadros o más, solo el de justo antes (a 1/120 s o menos).
    static func pesos(zoom: Double, fps: Double, isoRelativo: Double) -> [Double] {
        guard fps >= 100, isoRelativo >= isoConRuido else { return [1] }
        return [0.7, 0.3]
    }

    /// La diferencia de color (de 0 a 1, en el brillo que se ve) desde la que ese punto «se movió» y no se junta.
    static let umbralMovimiento = 0.04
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
