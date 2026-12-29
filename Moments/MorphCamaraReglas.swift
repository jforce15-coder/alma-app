import Foundation

/// Moments v3, T8 (la parte de la app): el **Morph** de la Cámara (Juan, 16-dic-2026: «Presión fuerte en ese botón abre
/// Moments; swipe para arriba presionando el botón también abre Moments, con transición Morph: el botón del menú se convierte
/// en el obturador»; Hub Decisión 064). Lógica pura, sin iOS: se prueba sola en Pruebas/MorphCamara (testflight.yml, «Probar
/// el Morph de la Cámara»). La usan Puente.swift (lo que manda la página), ContentView.swift (abrir sin la subida de siempre)
/// y CamaraVista.swift (MorphCamaraCapa: el círculo que viaja).
///   · La página (Hub js/alma-tablero.js, biMoments) manda `{ accion: "camara", tipo: "moments", desde: { x, y, r, w, h } }`
///     al mantener la Cámara de la Barra del inicio medio segundo o al deslizarla hacia arriba: el botón en puntos (x, y su
///     centro; w, h su tamaño; r el radio de sus esquinas). Un toque manda `{ accion: "camara" }` y la Cámara abre como siempre.
///   · Lo que llega de una página no se cree sin mirar: números de verdad, de un botón (no de media pantalla) y dentro de la
///     pantalla. Si algo falta o es raro, no hay Morph: la Cámara abre como siempre (en Moments, que es lo que se pidió).
///   · El viaje es el **A · «Crece y sube»** del banco que Juan miró («ya escogí A», 16-dic-2026), con sus mismos tiempos: en
///     0,62 s el botón se vuelve círculo en su lugar (crece 35 % y sube 6 pt), viaja hasta el **Obturador de goma**, llega un
///     6 % pasado y se asienta (el rebote). El icono se va en 0,3 s y la cara del obturador aparece en la segunda mitad.
///   · Interrumpible: cada cuadro sale solo del tiempo y de dónde está el obturador AHORA. Si el obturador se mueve a medio
///     viaje (un giro, el acomodo que termina de medirse), el círculo va a su lugar nuevo sin saltar; si la app se va al fondo,
///     al volver ya llegó. Al terminar queda exactamente sobre el obturador.
///   · Con «Reducir movimiento», o si el obturador no aparece a tiempo, no hay viaje: el botón se funde en su lugar.
///   · Mientras viaja, el obturador de verdad espera escondido y sordo: aunque el dedo siga apretado al llegar, no graba solo
///     (se graba con un apretón nuevo).
enum MorphCamaraReglas {

    // MARK: - Lo que manda la página

    /// Un botón en puntos de la pantalla: su centro, su tamaño y el radio de sus esquinas.
    struct Marco: Equatable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
        var r: Double

        var izquierda: Double { x - w / 2 }
        var derecha: Double { x + w / 2 }
        var arriba: Double { y - h / 2 }
        var abajo: Double { y + h / 2 }
    }

    /// Lo que pidió la página al abrir la Cámara.
    enum Pedido: Equatable {
        /// `{ accion: "camara" }`: la Cámara sube como siempre.
        case comoSiempre
        /// `tipo: "moments"`: abre en Moments; con `desde` bueno, con el Morph (sin él, sube como siempre).
        case moments(desde: Marco?)
    }

    /// El único tipo que la página puede pedir (MomentsReglas.Tipo.moments).
    static let tipoMoments = "moments"
    /// Un botón del menú mide 44 de alto y, con su nombre, unos 105 de ancho (más en el iPad). Fuera de esto no es un botón.
    static let ladoMinimo = 20.0
    static let ladoMaximo = 400.0
    /// Cuánto puede asomarse el botón fuera de la pantalla (redondeos de la página).
    static let holgura = 1.0

    /// Lee el pedido de la página. Solo la página principal puede pedir Moments y el Morph: un marco de adentro (un banco de
    /// prueba) mide desde su propia esquina y no sabe dónde está en la pantalla.
    static func pedido(_ d: [String: Any], principal: Bool) -> Pedido {
        guard principal, (d["tipo"] as? String) == tipoMoments else { return .comoSiempre }
        return .moments(desde: desde(d["desde"]))
    }

    /// El botón que manda la página en `desde`, o nil si falta algo o es raro: cinco números de verdad (ni textos, ni
    /// infinitos, ni «no es un número»), del tamaño de un botón. El radio se ajusta a lo que cabe en el botón.
    static func desde(_ crudo: Any?) -> Marco? {
        guard let d = crudo as? [String: Any],
              let x = numero(d["x"]), let y = numero(d["y"]), let w = numero(d["w"]), let h = numero(d["h"]), let r = numero(d["r"]),
              w >= ladoMinimo, w <= ladoMaximo, h >= ladoMinimo, h <= ladoMaximo, r >= 0 else { return nil }
        return Marco(x: x, y: y, w: w, h: h, r: min(r, min(w, h) / 2))
    }

    /// Un número de verdad y finito (los de la página llegan como NSNumber); un texto no vale.
    static func numero(_ v: Any?) -> Double? {
        guard let v, !(v is String), let n = (v as? NSNumber)?.doubleValue, n.isFinite else { return nil }
        return n
    }

    /// El botón cabe entero en la pantalla (con una holgura de 1 pt). Fuera de ella no hay Morph.
    static func cabe(_ m: Marco, ancho: Double, alto: Double) -> Bool {
        guard ancho.isFinite, alto.isFinite, ancho > 0, alto > 0 else { return false }
        return m.izquierda >= -holgura && m.arriba >= -holgura && m.derecha <= ancho + holgura && m.abajo <= alto + holgura
    }

    /// La página a su tamaño (sin acercar con dos dedos): solo así sus puntos son los de la pantalla.
    static func sinZoom(_ escala: Double) -> Bool { escala.isFinite && abs(escala - 1) < 0.01 }

    /// El Obturador de goma donde está ahora (su marco en la pantalla), o nil si todavía no se midió.
    static func obturador(x: Double, y: Double, ancho: Double, alto: Double) -> Marco? {
        guard x.isFinite, y.isFinite, ancho.isFinite, alto.isFinite, ancho >= 1, alto >= 1 else { return nil }
        return Marco(x: x + ancho / 2, y: y + alto / 2, w: ancho, h: alto, r: min(ancho, alto) / 2)
    }

    // MARK: - El viaje A · «Crece y sube» (los tiempos del banco que Juan miró)

    /// Lo que dura el viaje entero.
    static let duracion = 0.62
    /// En su lugar se vuelve un círculo de 1,35 veces su alto…
    static let crece = 1.35
    /// …y sube 6 pt.
    static let sube = 6.0
    /// Hasta aquí crece en su lugar (del avance, no del tiempo).
    static let hastaCrecer = 0.32
    /// Hasta aquí viaja; llega un 6 % pasado y de aquí al final se asienta.
    static let hastaLlegar = 0.86
    static let rebote = 1.06
    /// La curva del viaje entero: sale rápido y frena largo.
    static let curva = Curva(x1: 0.25, y1: 0.8, x2: 0.25, y2: 1)
    /// La curva del tramo que sube hasta el obturador.
    static let curvaSube = Curva(x1: 0.3, y1: 0, x2: 0.2, y2: 1)
    /// El icono de la cámara se va en este tiempo.
    static let iconoSeVa = 0.30
    /// La cara del obturador aparece desde la mitad del tiempo hasta el final.
    static let caraDesde = 0.5
    /// La Cámara aparece detrás en este tiempo, con la curva «ease» de la página.
    static let camaraEntra = 0.42
    static let curvaCamara = Curva(x1: 0.25, y1: 0.1, x2: 0.25, y2: 1)
    /// Sin viaje («Reducir movimiento», o sin obturador a la vista): el botón se funde en su lugar en este tiempo.
    static let fundido = 0.3
    /// Lo más que el botón espera, quieto, a que el obturador diga dónde está (el acomodo de la Cámara tarda uno o dos cuadros).
    static let esperaMaxima = 0.25

    /// Una curva de tiempo como las de la página (cubic-bezier): entra de 0 a 1 y sale de 0 a 1.
    struct Curva: Equatable {
        let x1: Double
        let y1: Double
        let x2: Double
        let y2: Double

        func en(_ x: Double) -> Double {
            guard x.isFinite else { return 1 }
            if x <= 0 { return 0 }
            if x >= 1 { return 1 }
            // x(t) siempre sube (x1 y x2 van de 0 a 1): se busca t partiendo a la mitad.
            var a = 0.0, b = 1.0, t = x
            for _ in 0 ..< 60 {
                let v = Curva.punto(t, x1, x2)
                if abs(v - x) < 1e-9 { break }
                if v < x { a = t } else { b = t }
                t = (a + b) / 2
            }
            return Curva.punto(t, y1, y2)
        }

        private static func punto(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
        }
    }

    /// Lo que se dibuja en un instante: el círculo (su centro, su tamaño y su radio), cuánto se ve el icono de la cámara,
    /// cuánto la cara del obturador (lo que falta para 1 es el blanco del botón) y cuánto el círculo entero.
    struct Cuadro: Equatable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
        var radio: Double
        var icono: Double
        var cara: Double
        var circulo: Double
        /// Terminó: el círculo se quita y queda el obturador de verdad, que ya oye el dedo.
        var llego: Bool
    }

    /// Si el botón viaja o solo se funde: viaja con el obturador a la vista y sin «Reducir movimiento».
    static func viaja(hayObturador: Bool, reducir: Bool) -> Bool { hayObturador && !reducir }

    /// Lo que dura lo que se ve (para quitar el círculo al terminar).
    static func dura(viaja: Bool) -> Double { viaja ? duracion : fundido }

    /// El cuadro a los `t` segundos de empezar, del botón `desde` al obturador `hasta` (donde está ahora). Sin `hasta` no
    /// hay viaje: el botón se funde en su lugar. Un tiempo raro (negativo, infinito) nunca deja el círculo a medias.
    static func cuadro(t crudo: Double, desde a: Marco, hasta: Marco?) -> Cuadro {
        let t = crudo.isNaN ? Double.infinity : max(0, crudo)
        guard let z = hasta else {
            let k = min(1, t / fundido)
            return Cuadro(x: a.x, y: a.y, w: a.w, h: a.h, radio: a.r, icono: 1, cara: 0, circulo: 1 - k, llego: k >= 1)
        }
        if t >= duracion {
            return Cuadro(x: z.x, y: z.y, w: z.w, h: z.h, radio: min(z.w, z.h) / 2, icono: 0, cara: 1, circulo: 1, llego: true)
        }
        let p = curva.en(t / duracion)
        let lado = a.h * crece
        var c = Cuadro(x: a.x, y: a.y, w: a.w, h: a.h, radio: a.r, icono: 0, cara: 0, circulo: 1, llego: false)
        if p < hastaCrecer {
            // Crece en su lugar: de píldora a círculo, y sube un poco.
            let k = p / hastaCrecer
            c.y = a.y - sube * k
            c.w = mezcla(a.w, lado, k)
            c.h = mezcla(a.h, lado, k)
            c.radio = mezcla(a.r, lado / 2, k)
        } else if p < hastaLlegar {
            // Sube hasta el obturador y llega un poco pasado.
            let k = curvaSube.en((p - hastaCrecer) / (hastaLlegar - hastaCrecer))
            c.x = mezcla(a.x, z.x, k)
            c.y = mezcla(a.y - sube, z.y, k)
            c.w = mezcla(lado, z.w * rebote, k)
            c.h = mezcla(lado, z.h * rebote, k)
            c.radio = min(c.w, c.h) / 2
        } else {
            // Se asienta sobre el obturador.
            let k = (p - hastaLlegar) / (1 - hastaLlegar)
            c.x = z.x
            c.y = z.y
            c.w = mezcla(z.w * rebote, z.w, k)
            c.h = mezcla(z.h * rebote, z.h, k)
            c.radio = min(c.w, c.h) / 2
        }
        c.radio = min(c.radio, min(c.w, c.h) / 2)
        c.icono = max(0, 1 - t / iconoSeVa)
        c.cara = max(0, min(1, (t / duracion - caraDesde) / (1 - caraDesde)))
        return c
    }

    private static func mezcla(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
}
