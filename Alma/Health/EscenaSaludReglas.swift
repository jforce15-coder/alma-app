import Foundation

/// La cámara baja a Health (Juan, 31-dic-2026: «zoom down hacia abajo», «seamless, como with ease»; eligió A · Baja recta).
/// Una sola línea, s: 0 es el inicio de Alma, 1 es Health y 2 es Body (la misma figura, más cerca). Todo lo que se mueve sale de s, aquí y en la página
/// (js/alma-salud-escena.js del Hub), que resuelve la misma fórmula para la misma hora: por eso no se mandan los cuadros.
/// Un resorte amortiguado que persigue a su meta suavizada, en forma cerrada: arranca suave, llega suave, no se pasa, y un cambio
/// de rumbo a medio camino sigue con el lugar y la velocidad que traía. Las dos copias se comparan con Pruebas/EscenaSalud/tabla.json.
enum EscenaSaludReglas {
    /// El resorte y cuánto tarda la meta en llegarle: cerca de 1,6 s de punta a punta.
    static let w0 = 4.6, tarda = 6.5
    /// Con «Reducir movimiento» no hay viaje: un cruce corto.
    static let cruce = 0.26
    /// Lo que se espera antes de empezar: los dos lados ya tienen el tramo y la figura ya se montó.
    static let espera = 0.12
    /// Más cerca que esto de la meta, ya llegó.
    static let cerca = 0.0008

    struct Punto: Equatable { var s = 0.0, v = 0.0, g = 0.0 }

    struct Tramo: Equatable {
        /// Dónde estaba y a qué velocidad iba en `empieza` (segundos desde 1970: el reloj que la app y la página comparten).
        var de = Punto()
        var meta = 0.0, empieza = 0.0, n = 0, reducido = false

        func punto(_ hora: Double) -> Punto {
            let t = max(0, hora - empieza)
            if reducido { return Punto(s: de.s + (meta - de.s) * min(1, t / cruce), v: 0, g: meta) }
            let a = tarda, w = w0, d = de.g - meta, k = w * w * d / ((a - w) * (a - w))
            let c = de.s - meta - k, b = de.v + w * c + a * k, ea = exp(-a * t), ew = exp(-w * t)
            return Punto(s: meta + k * ea + (c + b * t) * ew, v: -a * k * ea + (b - w * (c + b * t)) * ew, g: meta + d * ea)
        }
        func llego(_ hora: Double) -> Bool {
            if hora < empieza { return false }
            if reducido { return hora - empieza >= cruce }
            let p = punto(hora)
            return abs(p.s - meta) < cerca && abs(p.v) < cerca * 4
        }
        /// Lo que recibe la página. La hora va en milisegundos, como Date.now().
        var paraPagina: [String: Any] {
            ["s0": de.s, "v0": de.v, "g0": de.g, "meta": meta, "t0": empieza * 1000, "n": n, "reducido": reducido]
        }
    }

    /// El tramo que sigue: sale de donde va el anterior en ese momento. El número de orden siempre sube.
    static func sigue(_ antes: Tramo, meta: Double, ahora: Double, reducido: Bool) -> Tramo {
        // Quieto, espera un poco a que los dos lados estén listos; a medio camino, sigue en seguida para no frenar.
        let quieto = antes.llego(ahora) || antes.n == 0, empieza = ahora + (quieto ? espera : 0.03)
        var p = antes.punto(empieza)
        if quieto { p = Punto(s: antes.meta, v: 0, g: antes.meta) }
        return Tramo(de: p, meta: meta, empieza: empieza, n: antes.n + 1, reducido: reducido)
    }

    /// Lo que pide la página: solo 0 (el inicio), 1 (Health) o 2 (Body); lo demás no se atiende.
    static func meta(_ x: Any?) -> Int? {
        guard let d = (x as? NSNumber)?.doubleValue, d == d.rounded(), (0...2).contains(d) else { return nil }
        return Int(d)
    }
    /// Dónde está el menú de la página: abajo de pie, a un lado acostado.
    enum Lado: String { case abajo, izquierda, derecha }
    /// Lo que ocupa el menú de la página desde su orilla (puntos): lo que Health le deja libre. Con un número raro, el de siempre.
    static func banda(_ x: Any?, largo: Double) -> Double {
        guard let b = (x as? NSNumber)?.doubleValue, b.isFinite, b >= 40, b <= max(40, largo * 0.4) else { return 96 }
        return b
    }

    // MARK: Lo que cuelga de s

    /// Suave de 0 a 1 entre dos lugares de s.
    static func tramo(_ s: Double, _ a: Double, _ b: Double) -> Double {
        let t = min(1, max(0, (s - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
    /// Cuánto le falta subir a la figura, en altos de pantalla: derecho, y un poco más rápido que el cuarto porque está más cerca.
    /// Empieza con su neblina entera debajo de la pantalla: en el primer cuadro no aparece nada de golpe.
    static func falta(_ s: Double, reducido: Bool) -> Double { reducido ? 0 : max(0, 1 - s) * (1 + neblina) }
    /// Cuánto se ve Health cuando no hay viaje (Reducir movimiento); con viaje siempre entero, porque llega desde abajo.
    static func seVe(_ s: Double, reducido: Bool) -> Double { reducido ? min(1, max(0, s)) : 1 }
    /// Lo que va encima de la figura llega al final, uno tras otro: 0 la firma, 1… los signos, y al final los botones. Empieza cuando
    /// la cabeza ya pasó por donde van los datos: antes se leían encima de ella.
    static func llega(_ orden: Int, _ s: Double, reducido: Bool) -> Double {
        let a = 0.86 + min(0.08, Double(max(0, orden)) * 0.016)
        return reducido ? seVe(s, reducido: true) : tramo(s, a, a + 0.05)
    }

    // MARK: De Health a Body (s de 1 a 2): la misma figura en el mismo lugar, y la cámara se acerca

    /// Cuánto se acerca y hacia dónde: la cabeza y los hombros, nunca más abajo. Lo de abajo se pierde en la neblina, debajo de los datos.
    static let zoom = 0.22, mira = 0.25
    /// Cuánto gira sola la figura al llegar a Body (radianes); en Health vuelve a como estaba.
    static let giro = -0.9
    static func acerca(_ s: Double, reducido: Bool) -> Double { reducido ? 1 : 1 + zoom * min(1, max(0, s - 1)) }
    /// Hasta dónde sube la neblina maciza, contando de abajo: lo justo para tapar el botón del cubo, que al acercarse baja con la figura
    /// (está «pie» arriba de la orilla con la cámara lejos). Así se ven los hombros, y el botón nunca se asoma.
    static func maciza(pie: Double, alto: Double, _ s: Double, reducido: Bool) -> Double {
        pie - (acerca(s, reducido: reducido) - 1) * (alto * (1 - mira) - pie)
    }
    /// La neblina que sube en Body hasta los datos.
    static func neblinaCuerpo(_ s: Double, reducido: Bool) -> Double { reducido ? min(1, max(0, s - 1)) : tramo(s, 1, 1.4) }
    /// En los mismos lugares: primero se van los datos de Health y después llegan los de Body, uno tras otro. Nunca dos cifras encimadas.
    static func seVa(_ orden: Int, _ s: Double, reducido: Bool) -> Double {
        let a = 1 + min(0.1, Double(max(0, orden)) * 0.02)
        return reducido ? max(0, 1 - 2 * max(0, s - 1)) : 1 - tramo(s, a, a + 0.3)
    }
    static func llegaCuerpo(_ orden: Int, _ s: Double, reducido: Bool) -> Double {
        let a = 1.5 + min(0.2, Double(max(0, orden)) * 0.04)
        return reducido ? max(0, 2 * min(2, max(1, s)) - 3) : tramo(s, a, a + 0.25)
    }
    /// Los datos de Health solo se enseñan si la cámara va a Health: entre el inicio y Body pasa de largo y no parpadean. Va de 0 a 1 poco
    /// a poco, así un cambio de rumbo tampoco los pone o los quita de golpe.
    static let asoma = 0.2
    static func paraHealth(_ antes: Double, meta: Double, seg: Double) -> Double {
        let paso = max(0, seg) / asoma
        return meta == 1 ? min(1, antes + paso) : max(0, antes - paso)
    }

    /// La neblina que va delante de la figura al subir, en altos de pantalla: es lo primero que se ve.
    static let neblina = 0.55
    /// Hasta dónde baja esa neblina sobre la figura, en altos de pantalla: donde se juntan no se nota una orilla. Se va cerrando al
    /// llegar, y con la cámara quieta ya no tapa nada.
    static let velo = 0.3
    static func velo(_ s: Double, reducido: Bool) -> Double { min(velo, max(0, falta(s, reducido: reducido)) * 3) }
}
