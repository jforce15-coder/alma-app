import Foundation

/// La imagen del Moment sin parpadeo (Moments v3, T1; Juan, 16-dic-2026: «Debemos corregir el flickering del slomotion»).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/MomentoImagen (testflight.yml, «Probar la imagen del Moment»). La usa
/// MomentoImagen.swift, que mide la luz de cada cuadro y arma el videoComposition del Moment.
///   · Por qué parpadea: las bombillas laten con la red eléctrica, 100 veces por segundo en España (50 Hz) y 120 en Guatemala
///     (60 Hz). A 240 cuadros por segundo cada cuadro agarra otra parte del latido y, estirado ×8, se ve como parpadeo.
///   · El arreglo: se mide la luz media de cada cuadro y se empareja con la media de los cuadros de alrededor en una ventana
///     de 1/20 s, que dura justo 5 latidos de 100 Hz y 6 de 120 Hz (y sus armónicos): el latido se borra entero y lo que
///     cambia más despacio (se prende una lámpara, la toma pasa a una zona clara) se queda.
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
}
