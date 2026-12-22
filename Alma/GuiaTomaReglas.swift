import Foundation

/// **Guía de la toma** (Juan, 18-dic-2026, banco del proyecto «Moments · Guía de la toma»: eligió B · Guía con flecha). En
/// Moments, sobre la imagen en vivo, Alma mira la luz del cuadro EN EL TELÉFONO (4 veces por segundo, nunca mientras graba) y
/// busca una de tres composiciones: **simetría** (un eje vertical en espejo: una puerta, un pasillo), **reflejo** (un eje
/// horizontal en espejo: agua, vidrio) o **capas** (bandas de luz a lo ancho: el horizonte, un primer plano). Dibuja la línea
/// que encontró, la meta punteada (centro o tercio) y una flecha que dice hacia dónde mover el teléfono; alineada, la línea se
/// pone ámbar, «LISTA» y un toquecito. Una sola guía a la vez: la más fuerte. No llega al archivo y nada sale del teléfono.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/GuiaToma (testflight.yml, «Probar la guía de la toma»). La usan
/// GuiaToma.swift (la vista) y CamaraEnVivo.swift (MedidorCuadros: la rejilla de luz del plano Y que ya se lee).
enum GuiaTomaReglas {

    /// La composición que Alma encontró.
    enum Tipo: String, CaseIterable, Equatable {
        case simetria, reflejo, capas

        /// Cómo se lee en el visor.
        var nombre: String {
            switch self {
            case .simetria: return "SIMETRÍA"
            case .reflejo: return "REFLEJO"
            case .capas: return "CAPAS"
            }
        }
    }

    /// Hacia dónde mover el teléfono (o `lista`: ya está).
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
    }

    /// Desde aquí se guía (fuerza de 0 a 1). Por debajo, nada que guiar.
    static let umbral = 0.65   // con ruido suavizado (una foto sin forma) la fuerza no pasa de ~0,63
    /// Una imagen con menos contraste que esto (desvío de la luz) está plana: nada que guiar.
    static let plana = 0.04
    /// El salto de luz mínimo entre filas para contar como orilla de una capa, y el que ya vale fuerza 1.
    static let saltoCapa = 0.06
    static let saltoLleno = 0.15
    /// La parte de las columnas que tiene que seguir el mismo salto para que sea una capa a lo ancho. La fuerza cuenta desde
    /// la mitad (en el ruido, la mitad sube y la mitad baja): toda la fila igual vale 1.
    static let anchoCapa = 0.7

    /// Busca la composición más fuerte. nil: imagen plana o nada claro.
    static func analizar(_ r: [Double], columnas c: Int) -> Lectura? {
        guard c > 1, r.count >= 2 * c, r.count % c == 0 else { return nil }
        let f = r.count / c
        guard desvio(r) >= plana else { return nil }
        var mejor: Lectura?
        // Desempate fijo: simetría > reflejo > capas (gana solo el que es más fuerte de verdad).
        for l in [simetria(r, c, f), reflejo(r, c, f), capas(r, c, f)] {
            guard let l, l.fuerza >= umbral else { continue }
            if mejor == nil || l.fuerza > mejor!.fuerza { mejor = l }
        }
        return mejor
    }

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

    // MARK: - En la pantalla

    /// La meta de la línea: simetría y reflejo al centro; capas al tercio más cercano (en 0,5 justo, el de arriba: más suelo).
    /// `antes`: la meta de capas que ya tenía; cerca de la mitad (±0,08) se queda (la flecha no salta de arriba a abajo).
    static func meta(_ t: Tipo, eje: Double, antes: Double? = nil) -> Double {
        switch t {
        case .simetria, .reflejo: return 0.5
        case .capas:
            if let a = antes, abs(eje - 0.5) < 0.08 { return a }
            return eje <= 0.5 ? 1.0 / 3 : 2.0 / 3
        }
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

    /// La flecha apunta hacia donde está la línea respecto de la meta: ahí hay que mover el teléfono. Mover a la izquierda
    /// corre la imagen a la derecha (el eje viene al centro); inclinar hacia abajo sube la línea.
    static func flecha(_ t: Tipo, ejePantalla e: Double, meta m: Double, estaba: Flecha? = nil) -> Flecha {
        if abs(e - m) <= (estaba == .lista ? toleranciaSalir : tolerancia) { return .lista }
        switch t {
        case .simetria: return e < m ? .izquierda : .derecha
        case .reflejo, .capas: return e > m ? .abajo : .arriba
        }
    }

    /// Lo que dice el visor (≤ `maxLetras`, con la flecha al lado): «SIMETRÍA · A LA IZQUIERDA», «CAPAS · LISTA».
    static func etiqueta(_ t: Tipo, _ f: Flecha) -> String { t.nombre + " · " + accion(f, corta: true).uppercased() }

    /// Para VoiceOver: «Guía de la toma: simetría, gira a la izquierda».
    static func voz(_ t: Tipo, _ f: Flecha) -> String { "Guía de la toma: " + t.nombre.lowercased() + ", " + accion(f) }

    static let maxLetras = 28

    private static func accion(_ f: Flecha, corta: Bool = false) -> String {
        switch f {
        case .izquierda: return corta ? "a la izquierda" : "gira a la izquierda"
        case .derecha: return corta ? "a la derecha" : "gira a la derecha"
        case .arriba: return "inclina arriba"
        case .abajo: return "inclina abajo"
        case .lista: return "lista"
        }
    }

    // MARK: - La calma (que no tiemble ni salte)

    /// Lo que vive un tipo sin volver a verse (s).
    static let vida = 1.0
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
    }

    /// La lectura nueva (o nil: nada claro) sobre el estado de antes.
    static func seguir(_ e: Estado, _ l: Lectura?, ahora: Double) -> Estado {
        var n = e
        guard let l else {
            n.candidato = nil
            if n.tipo != nil, ahora - n.visto > vida { n = Estado() }
            return n
        }
        if l.tipo == e.tipo, abs(l.eje - e.eje) <= brinco {
            n.eje += suavizado * (l.eje - e.eje)
            n.capas = l.capas
            n.visto = ahora
            n.candidato = nil
            return n
        }
        if n.candidato != l.tipo || abs(l.eje - n.candidatoEje) > brinco { n.candidato = l.tipo; n.candidatoDesde = ahora }
        n.candidatoEje = l.eje
        if ahora - n.candidatoDesde >= (e.tipo == nil ? entrada : cambio) {
            return Estado(tipo: l.tipo, eje: l.eje, capas: l.capas, visto: ahora)
        }
        if n.tipo != nil, ahora - n.visto > vida { n.tipo = nil; n.capas = [] }
        return n
    }
}
