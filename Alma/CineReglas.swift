import Foundation

/// El Look Cine (Juan, 24-dic-2026: «me gustaría que las tomas fueran como muy cinemáticas… la persona no tuviera que hacer
/// ningún setting»). Lógica pura, sin iOS: se prueba sola en Pruebas/Cine (testflight.yml, «Probar el Look Cine»). La usa
/// ReveladoCamara (CamaraVideo.swift), que la mete en un cubo de color: lo que se prueba aquí es lo que se ve y se guarda.
///   · Dos tonos: lo azul (cielo, mar, sombras) gira a teal y las luces quedan tibias; contraste suave, negros un poco
///     levantados, verdes algo apagados hacia oliva.
///   · La piel se reconoce por su tono y casi no se toca.
///   · Se adapta sola a cada luz con lo medido en la toma (CamaraReglas.MedidaLuz): con sombra azul o neblina entibia; con
///     las lámparas de una casa le quita parte del naranja; de noche afloja el teal y no oscurece.
/// Los números salieron de medir el mismo cuadro antes y después en el video que mandó Juan: es una receta propia, con sus
/// propias cuentas; no copia ningún archivo de color de nadie.
enum CineReglas {
    typealias C = CamaraReglas

    /// La receta para una toma. Todo en el brillo que se ve (0 a 1).
    struct Receta: Equatable {
        var rojo = 1.0, azul = 1.0      // el balance: cuánto se multiplica cada uno
        var teal = 0.62                 // cuánto rojo pierde lo azul
        var menosAzul = 0.20            // y cuánto azul
        var oliva = 0.80, verde = 0.35  // cuánto azul y cuánto verde pierde lo verde
        var gamma = 1.12                // más de 1: los medios bajan un poco
        var negro = 0.024, blanco = 0.985
        var sombras = 0.014, luces = 0.022   // los dos tonos en lo que ya es gris
    }

    static func suave(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
    static func brillo(_ r: Double, _ g: Double, _ b: Double) -> Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    // MARK: - Medir la luz

    /// La luz de una toma a partir de unos cuadros chicos (4 bytes por punto: rojo, verde, azul y uno que no se mira). El
    /// tinte sale solo de lo casi gris: un cielo muy azul o un naranja no cuentan como luz.
    static func medir(_ px: [UInt8]) -> C.MedidaLuz {
        let n = px.count / 4
        guard n > 0 else { return .neutra }
        var luz = 0.0, r = 0.0, b = 0.0, grises = 0
        for i in 0 ..< n {
            let x = Double(px[i * 4]) / 255, y = Double(px[i * 4 + 1]) / 255, z = Double(px[i * 4 + 2]) / 255
            let l = brillo(x, y, z), mx = max(x, y, z), mn = min(x, y, z)
            luz += l
            if l > 0.1, l < 0.7, mx > 0, (mx - mn) / mx < 0.35 { r += x; b += z; grises += 1 }
        }
        let tinte = Double(grises) >= 0.05 * Double(n) && r > 0 && b > 0 ? max(-1, min(1, log2(b / r))) : 0
        return C.MedidaLuz(luz: luz / Double(n), tinte: tinte)
    }

    // MARK: - Adaptarse

    /// Cuánto del tinte de la luz se corrige: ni todo (una casa sigue siendo cálida) ni nada.
    static let corrigeFrio = 0.32
    static let corrigeCalido = 0.35

    /// La receta para esa luz. Cambia pareja con la medida (nada de saltos) y es una sola para toda la toma (no parpadea).
    static func receta(_ m: C.MedidaLuz) -> Receta {
        let t = max(-1, min(1, m.tinte.isFinite ? m.tinte : 0)), l = max(0, min(1, m.luz.isFinite ? m.luz : 0.45))
        var r = Receta()
        let k = t > 0 ? corrigeFrio : corrigeCalido
        r.azul = pow(2, -k * t * 0.75)
        r.rojo = pow(2, k * t * 0.25)
        // De noche (brillo medio de 0,30 para abajo; entero en 0,12): menos teal, sin oscurecer y los negros abajo.
        let noche = 1 - suave(0.12, 0.30, l)
        let casa = max(0, -t)
        r.teal *= (1 - 0.35 * noche) * (1 - 0.3 * casa)
        r.gamma += (1 - r.gamma) * noche
        r.negro += (0.014 - r.negro) * noche
        r.luces *= 1 - 0.6 * casa
        return r
    }

    // MARK: - El color

    /// Cuánto de piel tiene un color (0 a 1): los tonos entre rosado y dorado, ni grises ni muy vivos, de piel clara a oscura.
    static func piel(_ r: Double, _ g: Double, _ b: Double) -> Double {
        guard r >= g, g >= b, r > b else { return 0 }
        let c = r - b, s = c / r, tono = (g - b) / c * 60
        return suave(4, 12, tono) * (1 - suave(36, 48, tono)) * suave(0.10, 0.20, s) * (1 - suave(0.62, 0.78, s))
            * suave(0.12, 0.25, brillo(r, g, b))
    }

    /// Un color, revelado.
    static func revelar(_ r0: Double, _ g0: Double, _ b0: Double, _ k: Receta) -> (Double, Double, Double) {
        func t(_ x: Double) -> Double { max(0, min(1, x)) }
        let r = t(r0 * k.rojo), g = t(g0), b = t(b0 * k.azul)
        let p = piel(r, g, b)
        // Lo azul, a teal; lo verde, a oliva. Los dos se frenan solos en lo muy vivo (nada de colores de neón).
        let f0 = max(0, b - r), f = f0 / (1 + 1.2 * f0)
        let e0 = max(0, g - max(r, b)), e = e0 / (1 + 7 * e0)
        let r1 = r - min(k.teal * f, 0.75 * r) + 0.25 * e
        let g1 = g - k.verde * e
        let b1 = b - k.menosAzul * f - min(k.oliva * e, 0.6 * b)
        // Los dos tonos: teal en las sombras, tibio en las luces.
        let y = t(brillo(r1, g1, b1)), s = (1 - y) * (1 - y) * k.sombras, l = y * y * k.luces
        func fin(_ x: Double, _ antes: Double) -> Double {
            k.negro + (k.blanco - k.negro) * pow(t(x * (1 - p) + antes * p), k.gamma)
        }
        return (fin(r1 - s + 0.6 * l, r), fin(g1 + 0.25 * s + 0.1 * l, g), fin(b1 + 0.75 * s - l, b))
    }

    /// El retoque a mano (CamaraReglas.Retoque): el color sube o baja su viveza y las luces abren o cierran la imagen sin
    /// quemar lo blanco. El detalle no es color: va en la nitidez.
    static func retocar(_ c: (Double, Double, Double), _ q: C.Retoque) -> (Double, Double, Double) {
        guard q.color != 0 || q.luces != 0 else { return c }
        let g = pow(2, -0.7 * max(-1, min(1, q.luces)))
        func l(_ x: Double) -> Double { pow(max(0, min(1, x)), g) }
        let r = l(c.0), v = l(c.1), a = l(c.2), y = brillo(r, v, a), s = 1 + 0.5 * max(-1, min(1, q.color))
        func t(_ x: Double) -> Double { max(0, min(1, y + (x - y) * s)) }
        return (t(r), t(v), t(a))
    }

    /// La nitidez que pone el detalle a mano (0 a 0,6) o lo que suaviza (0 a 1,2 puntos de desenfoque).
    static func nitidez(_ q: C.Retoque) -> Double { 0.6 * max(0, min(1, q.detalle)) }
    static func suavidad(_ q: C.Retoque) -> Double { 1.2 * max(0, min(1, -q.detalle)) }

    // MARK: - El cubo

    /// Los puntos por lado del cubo de color. Con 33, entre punto y punto el error no llega a 1 de 255 en lo común.
    static let lado = 33

    /// El cubo para Core Image: rojo más rápido, luego verde, luego azul; 4 números por punto. `receta` nil: solo el retoque.
    static func cubo(_ receta: Receta?, _ q: C.Retoque, lado n: Int = lado) -> [Float] {
        var d = [Float]()
        d.reserveCapacity(n * n * n * 4)
        let m = Double(n - 1)
        for b in 0 ..< n {
            for g in 0 ..< n {
                for r in 0 ..< n {
                    let x = (Double(r) / m, Double(g) / m, Double(b) / m)
                    let c = retocar(receta.map { revelar(x.0, x.1, x.2, $0) } ?? x, q)
                    d.append(Float(c.0)); d.append(Float(c.1)); d.append(Float(c.2)); d.append(1)
                }
            }
        }
        return d
    }
}
