import Foundation

/// Ordenar el teléfono · C · Río (Juan eligió C el 14-dic-2026 en el banco «Ordenar el teléfono › Alma ordenando», proyecto
/// pjmxns2goo703). Un solo botón «Ordenar» analiza y ordena en álbumes de una vez; Alma al centro; las miniaturas bajan del
/// carrete como un río, pasan por Alma y salen a 3 carpetas por año (este año, el pasado, antes); Los 4 cuidan cada desvío y
/// lo que sobra (lo que ya decide OrdenarReglas.sugerencias) cae con peso a «Para revisar». Al final, «Libera X GB».
/// Lógica pura, sin iOS (Pruebas/OrdenarRio): a qué carpeta va cada foto, las tres fases en una sola barra, el contador
/// «2 473 de 8 300», el camino de cada miniatura, cuándo se le cuenta el avance a la isla y qué dice la tarjeta final.
/// La pantalla es RioOrdenarVista (OrdenarVista.swift): un solo reloj (TimelineView + Canvas), como mucho `maxEnPantalla`
/// miniaturas a la vez y, con «Reducir movimiento», nada vuela: las carpetas se llenan en su lugar.
enum OrdenarRioReglas {
    typealias O = OrdenarReglas

    // MARK: - Las carpetas del río

    /// Las 3 carpetas por año y «Para revisar». El orden es el de Los 4: el Coordinador cuida este año, el Buscador el
    /// pasado, el Navegador lo de antes y el Revisor lo que sobra.
    enum Carpeta: Int, CaseIterable {
        case esteAnio, pasado, antes, revisar

        func titulo(hoy: Date) -> String {
            let a = O.calendario.component(.year, from: hoy)
            switch self {
            case .esteAnio: return String(a)
            case .pasado: return String(a - 1)
            case .antes: return "\(a - 2) y antes"
            case .revisar: return "Para revisar"
            }
        }
    }

    /// Lo que sobra va a «Para revisar»; si no, por su año. Sin fecha, a «antes» (no se sabe: mejor con lo viejo).
    static func carpeta(_ f: O.Foto, sobra: Bool, hoy: Date) -> Carpeta {
        if sobra { return .revisar }
        guard let d = f.fecha else { return .antes }
        let a = O.calendario.component(.year, from: d), h = O.calendario.component(.year, from: hoy)
        if a >= h { return .esteAnio }
        return a == h - 1 ? .pasado : .antes
    }

    /// Cuántas van a cada carpeta (en el orden de Carpeta.allCases). Suman todas las fotos.
    static func cuentas(_ fotos: [O.Foto], sobran: Set<String>, hoy: Date) -> [Int] {
        var r = [Int](repeating: 0, count: Carpeta.allCases.count)
        for f in fotos { r[carpeta(f, sobra: sobran.contains(f.id), hoy: hoy).rawValue] += 1 }
        return r
    }

    /// Lo que dice cada carpeta mientras se llena: su parte del avance (nunca más que su total).
    static func lleno(_ total: Int, avance: Double) -> Int {
        let a = avance.isFinite ? min(1, max(0, avance)) : 0
        return min(total, Int((Double(max(0, total)) * a).rounded()))
    }

    // MARK: - Una sola barra para las tres fases

    enum Fase: Equatable { case leyendo, mirando, armando }

    /// Lo que pesa cada fase en la barra: leer es rápido (15 %); mirar de qué es cada foto con Vision es lo largo (60 %, si
    /// hace falta: lo ya mirado se guarda); armar los álbumes, el resto. Sin mirar, armar va del 15 % al 100 %: nunca salta
    /// para atrás.
    static let pesoLeer = 0.15
    static let pesoMirar = 0.6

    static func avance(_ fase: Fase, hechos: Int, total: Int, conMirar: Bool) -> Double {
        let u = total > 0 ? min(1, max(0, Double(hechos) / Double(total))) : 0
        let m = conMirar ? pesoMirar : 0
        switch fase {
        case .leyendo: return pesoLeer * u
        case .mirando: return pesoLeer + pesoMirar * u
        case .armando: return pesoLeer + m + (1 - pesoLeer - m) * u
        }
    }

    /// Cuántas fotos van, según el avance (0…total).
    static func hechos(avance: Double, total: Int) -> Int { lleno(total, avance: avance) }

    /// «2 473 de 8 300».
    static func contador(avance: Double, total: Int) -> String {
        "\(ActividadReglas.miles(hechos(avance: avance, total: total))) de \(ActividadReglas.miles(max(0, total)))"
    }

    /// Lo que está haciendo, en palabras simples, debajo del contador.
    static func queHace(_ fase: Fase) -> String {
        switch fase {
        case .leyendo: return "Leyendo tus fotos"
        case .mirando: return "Mirando de qué es cada foto (en tu teléfono)"
        case .armando: return "Armando los álbumes"
        }
    }

    // MARK: - La pantalla (Empezar → Ordenando → Listo → Revisar → Vaciar)

    enum Pantalla: Equatable { case empezar, ordenando, listo, vaciar }

    /// Ordenando mientras trabaja; Listo con los álbumes armados; Vaciar después de mover a Eliminado (el recordatorio de
    /// vaciarlo con «Abrir Fotos»). Lo demás (sin permiso, cancelado, falló) vuelve a Empezar con su botón «Ordenar».
    static func pantalla(trabajando: Bool, ordenado: Bool, eliminadas: Int) -> Pantalla {
        if trabajando { return .ordenando }
        if eliminadas > 0 { return .vaciar }
        return ordenado ? .listo : .empezar
    }

    // MARK: - La tarjeta final: «Libera 6,2 GB»

    static func libera(bytes: Int64) -> String { "Libera " + O.texto(bytes: bytes) }

    /// «412 fotos: 214 repetidas, 121 de ráfagas y 77 capturas de hace más de 30 días. Tú decides cuáles se van.» (y «8
    /// descargas viejas»: Limpieza segura, Juan 15-dic-2026).
    static func detalleSobra(_ s: [O.Sugerencia], sin guardar: Set<String> = []) -> String {
        let quedan = s.filter { !guardar.contains($0.id) }
        guard !quedan.isEmpty else { return "No sobra nada: todo quedó en su lugar." }
        func n(_ m: O.Motivo) -> Int { quedan.filter { $0.motivo == m }.count }
        var partes: [String] = []
        let d = n(.duplicado), r = n(.rafaga), c = n(.capturaVieja), dv = n(.descargaVieja)
        if d > 0 { partes.append(d == 1 ? "1 repetida" : "\(ActividadReglas.miles(d)) repetidas") }
        if r > 0 { partes.append(r == 1 ? "1 de una ráfaga" : "\(ActividadReglas.miles(r)) de ráfagas") }
        if c > 0 { partes.append((c == 1 ? "1 captura" : "\(ActividadReglas.miles(c)) capturas") + " de hace más de \(O.diasCaptura) días") }
        if dv > 0 { partes.append(dv == 1 ? "1 descarga vieja" : "\(ActividadReglas.miles(dv)) descargas viejas") }
        let lista = partes.count > 1 ? partes.dropLast().joined(separator: ", ") + " y " + partes.last! : (partes.first ?? "")
        let total = quedan.count == 1 ? "1 foto" : "\(ActividadReglas.miles(quedan.count)) fotos"
        return lista.isEmpty ? "\(total). Tú decides cuáles se van." : "\(total): \(lista). Tú decides cuáles se van."
    }

    /// El recordatorio después de mover a Eliminado (la pantalla Vaciar).
    static func tituloVaciar(cantidad: Int) -> String {
        cantidad == 1 ? "1 foto en Eliminado" : "\(ActividadReglas.miles(cantidad)) fotos en Eliminado"
    }

    static func textoVaciar(bytes: Int64) -> String {
        "Para liberar los \(O.texto(bytes: bytes)) ya, vacía Eliminado en Fotos. Si no, iOS las borra solo en 30 días."
    }

    // MARK: - La isla (Actividad en vivo de limpieza)

    /// Se le cuenta el avance a la isla la primera vez, al terminar, y si no, cuando sube al menos 1 % y pasaron 2 s
    /// (iOS limita los cambios seguidos de una Actividad en vivo).
    static func islaToca(antes: Double?, ahora: Double, ultima: Date?, reloj: Date) -> Bool {
        guard let a = antes, let u = ultima else { return true }
        if ahora >= 1 && a < 1 { return true }
        return Int(ahora * 100) > Int(a * 100) && reloj.timeIntervalSince(u) >= 2
    }

    // MARK: - El río: dónde está cada cosa

    struct P: Equatable {
        var x: Double
        var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    }

    /// Las piezas del río en un lienzo de `ancho` × `alto` (puntos): el carrete arriba, Alma al centro, las 3 carpetas
    /// abajo y «Para revisar» abajo a la derecha (como el banco, en iPhone y en iPad).
    struct Geometria: Equatable {
        var ancho: Double
        var alto: Double

        init(ancho: Double, alto: Double) {
            self.ancho = max(1, ancho)
            self.alto = max(1, alto)
        }

        /// El carrete: una tira arriba, centrada, de 44 de alto.
        var carreteAncho: Double { min(ancho * 0.84, 460) }
        var carreteX: Double { (ancho - carreteAncho) / 2 }
        var carreteY: Double { 4 }
        var carreteAlto: Double { 44 }
        var carreteCentroY: Double { carreteY + carreteAlto / 2 }

        var radio: Double { min(84, max(44, min(ancho, alto) * 0.16)) }
        var alma: P { P(ancho / 2, max(carreteY + carreteAlto + radio + 36, alto * 0.34)) }

        /// Separación de las carpetas (centro a centro).
        var paso: Double { min(ancho * 0.3, 170) }
        /// El centro de cada carpeta (y de «Para revisar»).
        func centro(_ c: Carpeta) -> P {
            switch c {
            case .esteAnio: return P(ancho / 2 - paso, alto * 0.7)
            case .pasado: return P(ancho / 2, alto * 0.7 + 10)
            case .antes: return P(ancho / 2 + paso, alto * 0.7)
            case .revisar: return P(ancho / 2 + min(ancho * 0.34, paso * 1.13), alto * 0.88)
            }
        }

        /// La gravedad de la caída (la misma de la web, CAE.g de js/alma-fisica.js: 3 400 px/s² en una pantalla de 844),
        /// en proporción al alto.
        var gravedad: Double { 3400 * alto / 844 }
    }

    // MARK: - El camino de una miniatura

    static func bezier(_ a: P, _ b: P, _ c: P, _ d: P, _ u: Double) -> P {
        let v = 1 - u
        let x = v * v * v * a.x + 3 * v * v * u * b.x + 3 * v * u * u * c.x + u * u * u * d.x
        let y = v * v * v * a.y + 3 * v * v * u * b.y + 3 * v * u * u * c.y + u * u * u * d.y
        return P(x, y)
    }

    static func bezier(_ a: P, _ c: P, _ b: P, _ u: Double) -> P {
        let v = 1 - u
        return P(v * v * a.x + 2 * v * u * c.x + u * u * b.x, v * v * a.y + 2 * v * u * c.y + u * u * b.y)
    }

    /// Entra y sale suave (el río baja hacia Alma).
    static func suave(_ u: Double) -> Double { u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2 }
    /// Sale rápido y frena al llegar (de Alma a su carpeta).
    static func sale(_ u: Double) -> Double { 1 - pow(1 - u, 3) }

    /// El desvío de Alma a una carpeta de año: sale por abajo de Alma y baja a la carpeta.
    static func ramal(_ c: Carpeta, _ g: Geometria) -> [P] {
        let a = g.alma, d = g.centro(c), dy = d.y - a.y
        return [P(a.x, a.y + g.radio * 0.92), P(a.x + (d.x - a.x) * 0.1, a.y + g.radio + dy * 0.25), P(d.x, d.y - dy * 0.4), P(d.x, d.y - 14)]
    }

    /// Dónde cuida cada uno de Los 4 su desvío (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor, junto a «Para revisar»).
    static func guardia(_ i: Int, _ g: Geometria) -> P {
        guard let c = Carpeta(rawValue: i), c != .revisar else {
            let r = g.centro(.revisar)
            return P(r.x - 46, r.y - 30)
        }
        let k = ramal(c, g)
        return bezier(k[0], k[1], k[2], k[3], 0.52)
    }

    /// Una miniatura en el río.
    struct Gota: Equatable {
        enum Tramo: Equatable { case baja, sale, aUnLado, cae, posa, fin }
        var id: String
        var destino: Carpeta
        var tramo: Tramo = .baja
        var t: Double = 0
        var dur: Double
        /// Dónde sale del carrete (x).
        var desdeX: Double
        var pos: P
        var escala: Double = 1
        var giro: Double
        var vy: Double = 0
        /// Ya pasó junto al que cuida su desvío (el punto de Los 4 late una vez).
        var paso: Bool = false
    }

    /// Lo que pasa en un cuadro (la vista hace latir a Alma, al que cuida el desvío o a la carpeta).
    enum Evento: Equatable { case llegaAlma, pasaGuardia(Carpeta), llega(Carpeta) }

    /// Cada cuánto nace una miniatura y cuántas puede haber a la vez como mucho (que no se caiga en el iPhone).
    static let cadencia = 0.16
    static let maxEnPantalla = 24
    /// El lado de una miniatura en el río (puntos).
    static let lado = 34.0

    /// Cuántas nacen en este cuadro: una cada `cadencia`, nunca más de `maxEnPantalla` vivas. Devuelve también lo que
    /// queda en el reloj de nacer.
    static func nacen(reloj: Double, dt: Double, vivas: Int) -> (cuantas: Int, reloj: Double) {
        var r = reloj - max(0, dt), n = 0
        while r <= 0 {
            r += cadencia
            if vivas + n < maxEnPantalla { n += 1 }
        }
        return (n, r)
    }

    /// Qué foto toca bajar: la que va por el avance, con un salto para que no bajen siempre vecinas (k cuenta las nacidas).
    static func indice(avance: Double, total: Int, k: Int) -> Int? {
        guard total > 0 else { return nil }
        let base = hechos(avance: avance, total: total)
        return (base + (k * 7) % 37) % total
    }

    /// Una gota nueva: sale del carrete en `azar` (0…1 a lo ancho), con un giro de -8° a 8° (`azarGiro` 0…1).
    static func nueva(id: String, destino: Carpeta, azar: Double, azarGiro: Double, azarDur: Double, _ g: Geometria) -> Gota {
        let x = g.carreteX + 14 + min(1, max(0, azar)) * max(0, g.carreteAncho - 28)
        return Gota(id: id, destino: destino, dur: 1.25 + 0.3 * min(1, max(0, azarDur)), desdeX: x,
                    pos: P(x, g.carreteCentroY), giro: azarGiro * 16 - 8)
    }

    /// Mueve una gota `dt` segundos. Baja del carrete a Alma; de ahí, a su carpeta por su desvío, o (lo que sobra) sale hacia
    /// un lado y cae con peso a «Para revisar» (gravedad, sin rebote largo: un asiento chico y queda).
    static func avanzar(_ o: inout Gota, dt: Double, _ g: Geometria) -> [Evento] {
        var ev: [Evento] = []
        o.t += max(0, dt)
        let u = min(1, o.t / max(0.01, o.dur))
        let a = g.alma
        switch o.tramo {
        case .baja:
            let c0 = P(o.desdeX, g.carreteCentroY)
            let c1 = P(o.desdeX, g.carreteCentroY + (a.y - g.carreteCentroY) * 0.5)
            let c2 = P(a.x + (o.desdeX - a.x) * 0.5, max(g.carreteCentroY, a.y - g.radio * 2))
            o.pos = bezier(c0, c1, c2, a, suave(u))
            o.escala = 1 - 0.6 * u * u
            o.giro *= 0.99
            if u >= 1 {
                ev.append(.llegaAlma)
                o.t = 0
                if o.destino == .revisar { o.tramo = .aUnLado; o.dur = 0.5 } else { o.tramo = .sale; o.dur = 1.05 }
            }
        case .sale:
            let k = ramal(o.destino, g)
            o.pos = bezier(k[0], k[1], k[2], k[3], sale(u))
            o.escala = 0.3 + 0.65 * sin(Double.pi * min(1, u * 1.1)) - (u > 0.85 ? 0.3 * (u - 0.85) / 0.15 : 0)
            if !o.paso && u > 0.5 { o.paso = true; ev.append(.pasaGuardia(o.destino)) }
            if u >= 1 { o.tramo = .fin; ev.append(.llega(o.destino)) }
        case .aUnLado:
            let r = g.centro(.revisar)
            o.pos = bezier(P(a.x + g.radio * 0.7, a.y + g.radio * 0.2), P(a.x + g.radio * 1.4, a.y - g.radio * 0.9), P(r.x, a.y + g.radio * 0.3), sale(u))
            o.escala = 0.5 + 0.3 * u
            o.giro += dt * 200
            if u >= 1 { o.tramo = .cae; o.t = 0; o.vy = 0; o.dur = 10 }
        case .cae:
            // Caída libre con la gravedad de la web: cada cuadro suma velocidad; al tocar el fondo, se asienta.
            let suelo = g.centro(.revisar).y - 6
            o.vy += g.gravedad * max(0, dt)
            o.pos.y = min(suelo, o.pos.y + o.vy * max(0, dt))
            o.giro += dt * 120
            if o.pos.y >= suelo {
                o.tramo = .posa; o.t = 0; o.dur = 0.18
                ev.append(.pasaGuardia(.revisar))
            }
        case .posa:
            let suelo = g.centro(.revisar).y - 6
            o.pos.y = suelo - sin(Double.pi * u) * 4
            if u >= 1 { o.tramo = .fin; ev.append(.llega(.revisar)) }
        case .fin:
            break
        }
        return ev
    }

    /// Lo que late (Alma, Los 4 y las carpetas): vuelve a 0 solo, sin rebote.
    static func apaga(_ v: Double, dt: Double, rapidez: Double = 3.5) -> Double { max(0, v - max(0, dt) * rapidez) }
}
