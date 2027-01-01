import Foundation

/// El Mapa de la foto y la Foto que habla (Hub specs/2026-12-17-foto-que-habla, T2; Juan, 18-dic-2026: «con cada foto de
/// perfil… un mapa de los labios, un mapa de los ojos, un mapa de la figura; si tiene cuerpo, una estructura de palitos con
/// puntos en las uniones… para animar la foto de forma rápida»).
///   · La Lectura de la foto (FotoHablaLectura.swift, Apple Vision en el teléfono) llena un `Mapa`: solo datos (puntos entre
///     0 y 1), nunca una copia de la cara. El mapa vive junto a la foto en el teléfono y se borra con ella (FotoHablaAlmacen).
///   · `clasificar` pone la foto en Habla · Habla sin parpadeo · Parcial · Por defecto (los 20 estereotipos de
///     specs/2026-12-17-foto-que-habla/estereotipos.md). Lo que no cumple los mínimos nunca se mueve (R-04).
///   · `pose` dice cómo está la foto en un instante: párpado, boca, respiración, cabeza y hombros. Es la única función del
///     movimiento: la vista (FotoHablaVista) solo la dibuja, con un solo reloj. «Reducir movimiento» la deja quieta; el Modo
///     calma deja solo la boca y el parpadeo.
///   · La boca solo se mueve con la voz que su dueño grabó (R-01): la entrada es la envolvente de su nota, no un texto.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/FotoHabla («Probar Foto que habla» en testflight.yml).
enum FotoHablaReglas {

    // MARK: - El mapa

    struct Punto: Codable, Equatable {
        var x: Double
        var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
        /// Dentro de la foto (0 a 1), sin NaN.
        var limpio: Punto { Punto(FotoHablaReglas.cero1(x), FotoHablaReglas.cero1(y)) }
    }

    struct Caja: Codable, Equatable {
        var x: Double, y: Double, ancho: Double, alto: Double
        var centro: Punto { Punto(x + ancho / 2, y + alto / 2) }
    }

    /// Una cara de la foto: su caja, cuánto está girada (yaw, en radianes), su calidad (0 a 1, o nil si iOS no la dio) y el
    /// contorno de los ojos y de los labios (por fuera y por dentro). Vacío = no se ve (lentes de sol, boca tapada…).
    struct Cara: Codable, Equatable {
        var caja: Caja
        var giro: Double = 0
        var calidad: Double? = nil
        var ojoIzquierdo: [Punto] = []
        var ojoDerecho: [Punto] = []
        var labiosFuera: [Punto] = []
        var labiosDentro: [Punto] = []
        /// Los ojos se ven abiertos (Vision no da «abierto»: lo deducimos de su alto contra su ancho; lentes de sol = false).
        var ojosVisibles: Bool = true
    }

    /// Las uniones del esqueleto de palitos, con los nombres de Vision traducidos.
    enum Union: String, Codable, CaseIterable {
        case nariz, cuello, hombroIzquierdo, hombroDerecho, codoIzquierdo, codoDerecho, munecaIzquierda, munecaDerecha
        case caderaIzquierda, caderaDerecha, rodillaIzquierda, rodillaDerecha, tobilloIzquierdo, tobilloDerecho, raiz
    }

    /// Los palitos: qué unión va con cuál. Uno solo para todos (la vista y el banco dibujan estos).
    static let palitos: [(Union, Union)] = [
        (.nariz, .cuello), (.cuello, .hombroIzquierdo), (.cuello, .hombroDerecho),
        (.hombroIzquierdo, .codoIzquierdo), (.codoIzquierdo, .munecaIzquierda),
        (.hombroDerecho, .codoDerecho), (.codoDerecho, .munecaDerecha),
        (.cuello, .raiz), (.raiz, .caderaIzquierda), (.raiz, .caderaDerecha),
        (.caderaIzquierda, .rodillaIzquierda), (.rodillaIzquierda, .tobilloIzquierdo),
        (.caderaDerecha, .rodillaDerecha), (.rodillaDerecha, .tobilloDerecho)
    ]

    struct Mapa: Codable, Equatable {
        static let versionActual = 1
        var version = Mapa.versionActual
        /// Lado de la foto original en píxeles (para el mínimo de 64 px de la cara).
        var anchoPx: Int
        var altoPx: Int
        var caras: [Cara] = []
        /// La que la persona marcó «soy yo» en una foto con varias caras (H4). Nunca la elige Alma sola.
        var soyYo: Int? = nil
        /// El borde de la figura (la persona recortada del fondo), de arriba abajo por la izquierda y de vuelta por la derecha.
        var silueta: [Punto] = []
        /// El esqueleto de palitos: solo las uniones que Vision vio con confianza.
        var cuerpo: [Union: Punto] = [:]
        var hayMascota = false
        var hayTexto = false
    }

    static let maxPuntosSilueta = 64
    static let minCaraPx = 64.0
    static let minCalidad = 0.25
    static let giroDeLado = 45.0 * .pi / 180
    /// Confianza mínima de Vision para guardar una unión del cuerpo.
    static let minConfianzaUnion = 0.3

    static func cero1(_ v: Double) -> Double { v.isFinite ? min(1, max(0, v)) : 0 }

    /// El mapa listo para guardar: puntos dentro de la foto, silueta con tope y «soy yo» solo si existe esa cara.
    static func limpiar(_ m: Mapa) -> Mapa {
        var r = m
        r.caras = m.caras.map { c in
            var k = c
            k.ojoIzquierdo = c.ojoIzquierdo.map { $0.limpio }
            k.ojoDerecho = c.ojoDerecho.map { $0.limpio }
            k.labiosFuera = c.labiosFuera.map { $0.limpio }
            k.labiosDentro = c.labiosDentro.map { $0.limpio }
            k.calidad = c.calidad.map(cero1)
            k.giro = c.giro.isFinite ? c.giro : 0
            return k
        }
        r.silueta = reducir(m.silueta.map { $0.limpio }, a: maxPuntosSilueta)
        r.cuerpo = m.cuerpo.mapValues { $0.limpio }
        if let i = m.soyYo, !(0..<m.caras.count).contains(i) { r.soyYo = nil }
        return r
    }

    /// Deja a lo mucho `n` puntos, tomados parejos (el primero siempre).
    static func reducir(_ p: [Punto], a n: Int) -> [Punto] {
        guard p.count > n, n > 0 else { return p }
        return (0..<n).map { p[$0 * p.count / n] }
    }

    /// Mapa a JSON (lo que se guarda junto a la foto) y de vuelta. Un JSON roto o de otra versión = sin mapa (se vuelve a leer).
    static func json(_ m: Mapa) -> Data? { try? JSONEncoder().encode(limpiar(m)) }
    static func mapa(_ d: Data) -> Mapa? {
        guard let m = try? JSONDecoder().decode(Mapa.self, from: d), m.version == Mapa.versionActual else { return nil }
        return limpiar(m)
    }

    // MARK: - Clasificar (los 20 estereotipos)

    enum Resultado: String, Codable, Equatable {
        case habla, hablaSinParpadeo, parcial, porDefecto

        /// La línea que ve la persona al poner su foto (H3).
        var linea: String {
            switch self {
            case .habla: return "Tu foto va a hablar"
            case .hablaSinParpadeo: return "Tu foto va a hablar, sin parpadear"
            case .parcial: return "Tu foto se mueve, sin labios"
            case .porDefecto: return "Hablarán los ojos de Alma"
            }
        }
    }

    /// La cara que se mueve: la única que hay o la marcada «soy yo». Con varias y sin marca, ninguna (R-05).
    static func caraQueHabla(_ m: Mapa) -> Cara? {
        if m.caras.count == 1 { return m.caras[0] }
        if let i = m.soyYo, m.caras.indices.contains(i) { return m.caras[i] }
        return nil
    }

    static func clasificar(_ m: Mapa) -> Resultado {
        guard let c = caraQueHabla(m) else { return .porDefecto }                       // 1 y 2: sin cara o grupo sin marca
        let ladoPx = min(c.caja.ancho * Double(m.anchoPx), c.caja.alto * Double(m.altoPx))
        if ladoPx < minCaraPx { return .porDefecto }                                     // 3: cara chica (de lejos)
        let boca = c.labiosFuera.count >= 6
        let calidadBaja = (c.calidad ?? 1) < minCalidad
        if abs(c.giro) >= giroDeLado || !boca || calidadBaja { return .parcial }         // 4: de lado, tapada o mala calidad
        return c.ojosVisibles ? .habla : .hablaSinParpadeo                               // 5: con lentes, sin parpadeo
    }

    /// Hay cuerpo para mover hombros: los dos hombros y el cuello.
    static func tieneHombros(_ m: Mapa) -> Bool {
        m.cuerpo[.hombroIzquierdo] != nil && m.cuerpo[.hombroDerecho] != nil && m.cuerpo[.cuello] != nil
    }

    // MARK: - Movimiento

    /// Los tres estilos del banco (Juan elige): Sutil (solo boca y parpadeo), Vivo (más respiración y cabeza), Cuerpo (también
    /// los hombros con el esqueleto).
    enum Estilo: String, Codable, CaseIterable {
        case sutil, vivo, cuerpo
    }

    /// El estilo de la app: A · Sutil (Juan lo eligió en el banco «Foto viva», 1-ene-2027; antes, B · Vivo): la boca y el
    /// parpadeo; la cabeza y los hombros, quietos, y la respiración casi no se nota (0,4 %, la del banco). Uno solo para todos:
    /// la Hoja «Tu foto» y el círculo de Clubs lo usan, nunca otro.
    static let estiloElegido: Estilo = .sutil

    /// ¿Se mueve la foto? Solo si la persona no apagó «Mi foto habla» (H8, R-08: encendida de fábrica) y la foto tiene algo
    /// que mover. Apagada o en el por defecto, la foto se ve quieta.
    static func seMueve(_ m: Mapa, encendida: Bool) -> Bool {
        encendida && clasificar(m) != .porDefecto
    }

    /// La cara que toca la persona para decir «soy yo» (H4): la caja que contiene el punto (0 a 1); si hay varias, la más
    /// chica (la de adelante). Nil = tocó fuera de las caras.
    static func caraTocada(_ m: Mapa, en p: Punto) -> Int? {
        let dentro = m.caras.indices.filter { i in
            let c = m.caras[i].caja
            return p.x >= c.x && p.x <= c.x + c.ancho && p.y >= c.y && p.y <= c.y + c.alto
        }
        return dentro.min { m.caras[$0].caja.ancho * m.caras[$0].caja.alto < m.caras[$1].caja.ancho * m.caras[$1].caja.alto }
    }

    /// Marca la cara «soy yo» (H4). Un índice que no existe la desmarca (nunca la elige Alma sola).
    static func marcarSoyYo(_ m: Mapa, _ i: Int?) -> Mapa {
        var r = m
        r.soyYo = i.flatMap { m.caras.indices.contains($0) ? $0 : nil }
        return r
    }

    /// ¿Hay que preguntarle «¿cuál eres tú?»? Con varias caras y ninguna marcada.
    static func faltaSoyYo(_ m: Mapa) -> Bool { m.caras.count > 1 && m.soyYo == nil }

    /// Los números del movimiento, en un solo lugar (nada suelto en la vista).
    enum Ritmo {
        /// Parpadeo: cada 2,8 a 5,2 s (como una persona en calma), dura 0,16 s.
        static let parpadeoCadaMin = 2.8
        static let parpadeoCadaMax = 5.2
        static let parpadeoDura = 0.16
        /// Respiración: un ciclo cada 4,2 s; la foto crece desde abajo a lo mucho 1,2 % (en Sutil, 0,4 %).
        static let respiraCiclo = 4.2
        static let respiraVivo = 0.012
        static let respiraSutil = 0.004
        /// Cabeza: a lo mucho 1,6° de lado a lado, ciclo de 6,5 s, y un poco más al hablar.
        static let cabezaGrados = 1.6
        static let cabezaCiclo = 6.5
        /// Hombros: suben a lo mucho 0,6 % del alto con la respiración (solo en el estilo Cuerpo).
        static let hombros = 0.006
        /// Boca: sube rápido (0,06 s) y baja más lento (0,12 s), como una voz; bajo 0,04 es silencio.
        static let bocaSube = 0.06
        static let bocaBaja = 0.12
        static let silencio = 0.04
        /// Apertura máxima de la boca: 45 % del alto de los labios.
        static let bocaMax = 0.45
    }

    struct Pose: Equatable {
        /// 0 abiertos, 1 cerrados.
        var parpado = 0.0
        /// 0 cerrada, 1 lo más abierta.
        var boca = 0.0
        /// Escala de la respiración (1 = quieta).
        var respira = 1.0
        /// Giro de la cabeza en radianes.
        var cabeza = 0.0
        /// Cuánto suben los hombros (fracción del alto).
        var hombros = 0.0
        static let quieta = Pose()
    }

    /// Un número entre 0 y 1 que siempre sale igual para la misma semilla (sin aleatorio: la prueba lo puede repetir).
    static func azar(_ n: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: n &* 2654435761 &+ 97)
        x ^= x >> 13; x = x &* 0x5bd1e995; x ^= x >> 15
        return Double(x % 10_000) / 10_000
    }

    /// Cuánto está cerrado el párpado en el segundo `t`: parpadeos espaciados de forma irregular, un triángulo de 0,16 s.
    static func parpado(t: Double, semilla: Int = 0) -> Double {
        guard t.isFinite, t >= 0 else { return 0 }
        var inicio = 0.0, k = 0
        while k < 10_000 {
            let cada = Ritmo.parpadeoCadaMin + (Ritmo.parpadeoCadaMax - Ritmo.parpadeoCadaMin) * azar(semilla &+ k)
            let fin = inicio + cada
            if t < fin {
                let dentro = t - (fin - Ritmo.parpadeoDura)
                guard dentro >= 0 else { return 0 }
                let f = dentro / Ritmo.parpadeoDura
                return f < 0.5 ? f * 2 : (1 - f) * 2
            }
            inicio = fin; k += 1
        }
        return 0
    }

    /// La boca sigue la envolvente (de 0 a 1, 20 por segundo como ClubsNota) con subida rápida y bajada lenta. `antes` es la
    /// boca del cuadro anterior y `dt` el tiempo desde él.
    static func boca(nivel: Double, antes: Double, dt: Double) -> Double {
        let n = cero1(nivel) < Ritmo.silencio ? 0 : cero1(nivel)
        let tau = n > antes ? Ritmo.bocaSube : Ritmo.bocaBaja
        let a = dt <= 0 ? 0 : 1 - exp(-dt / tau)
        return cero1(antes + (n - antes) * a)
    }

    /// El nivel de la envolvente en el segundo `t` (interpolado; fuera de la nota, 0).
    static func nivel(envolvente: [Double], porSegundo: Double, t: Double) -> Double {
        guard porSegundo > 0, t >= 0, !envolvente.isEmpty else { return 0 }
        let p = t * porSegundo
        let i = Int(p)
        guard i < envolvente.count else { return 0 }
        let a = cero1(envolvente[i]), b = i + 1 < envolvente.count ? cero1(envolvente[i + 1]) : 0
        return a + (b - a) * (p - Double(i))
    }

    /// La pose en el segundo `t`. `boca` ya viene suavizada (FotoHablaReglas.boca). Con reducir movimiento: quieta (la voz se
    /// sigue oyendo). Con Modo calma: solo boca y parpadeo. Lo que la foto no permite (Resultado) apaga sus piezas.
    static func pose(t: Double, boca: Double, resultado: Resultado, estilo: Estilo, hombrosPosibles: Bool,
                     reducirMovimiento: Bool, calma: Bool, semilla: Int = 0) -> Pose {
        if reducirMovimiento || resultado == .porDefecto { return .quieta }
        var p = Pose()
        p.parpado = resultado == .hablaSinParpadeo ? 0 : parpado(t: t, semilla: semilla)
        p.boca = (resultado == .habla || resultado == .hablaSinParpadeo) ? cero1(boca) : 0
        if calma { return p }
        let fase = 2 * Double.pi * t
        let res = sin(fase / Ritmo.respiraCiclo)
        p.respira = 1 + (estilo == .sutil ? Ritmo.respiraSutil : Ritmo.respiraVivo) * (res + 1) / 2
        if estilo != .sutil {
            let grados = Ritmo.cabezaGrados * (0.7 * sin(fase / Ritmo.cabezaCiclo) + 0.3 * cero1(boca))
            p.cabeza = grados * .pi / 180
        }
        if estilo == .cuerpo && hombrosPosibles {
            p.hombros = Ritmo.hombros * (res + 1) / 2
        }
        return p
    }
}
