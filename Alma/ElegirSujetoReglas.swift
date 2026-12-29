import Foundation

/// **Elegir qué se graba** (Juan, 24-dic-2026: «primero, que fuera inteligente… si estamos grabando a una persona o a un grupo o a
/// una pareja, quién está viendo la cámara, quién no… ¿qué es lo que quiero grabar? Esto. Y entonces ahí sí empezamos a guiarlo
/// con las tomas»). Tres cosas, con lo que Alma ya ve en Moments (MomentsMarcas, 2 cuadros por segundo, nunca grabando):
///   · La **escena**: una persona, dos, un grupo, un lugar con gente de paso, un animal, comida, una cosa, un lugar o nada claro.
///     La gente chica o que cruza no es el sujeto. Con calma: no cambia a cada cuadro.
///   · Quién **mira a la cámara**, por el giro de la cara. Es una estimación: si no se sabe, no se dice. No reconoce a nadie.
///   · Lo **elegido**: un toque en la imagen lo marca, se sigue mientras se mueve y trae de 2 a 3 tomas que le sirven; al tocar
///     una, la lleva la Guía de movimiento. Sin elegir nada, todo sigue en automático.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/ElegirSujeto (testflight.yml, «Probar elegir qué se graba»). La usan
/// ElegirSujeto.swift (el rastro de Vision y los botones) y MomentsMarcas.swift. Nada se guarda ni sale del teléfono.
enum ElegirSujetoReglas {
    typealias K = MomentsMarcasReglas
    typealias Caja = MomentsMarcasReglas.Caja

    // MARK: - Quién mira

    enum Mirada: Equatable { case noSeSabe, mira, noMira }

    /// Hasta aquí (grados de giro de la cara, a los lados o arriba y abajo) mira a la cámara; desde `noMiraDesde`, no. En medio
    /// no se sabe.
    static let miraHasta = 18.0
    static let noMiraDesde = 32.0
    /// Una cara más angosta que esto (parte del ancho de la imagen) no alcanza para decirlo.
    static let caraMin = 0.035

    /// Una cara: su caja y su giro en radianes, como los da Vision (nil: no lo sabe).
    struct Cara: Equatable {
        var caja: Caja
        var giro: Double?
        var inclinacion: Double?
    }

    static func mirada(_ c: Cara) -> Mirada {
        guard c.caja.ancho >= caraMin, let g = c.giro, g.isFinite else { return .noSeSabe }
        let deLado = abs(g) * 180 / .pi, alto = abs(c.inclinacion ?? 0) * 180 / .pi
        if deLado >= noMiraDesde || alto >= noMiraDesde { return .noMira }
        // Sin la inclinación no se afirma que mira (podría estar viendo su plato).
        return deLado <= miraHasta && alto <= miraHasta && c.inclinacion != nil ? .mira : .noSeSabe
    }

    /// La cara de esta persona: la más grande con el centro en la mitad de arriba de su caja.
    static func cara(de p: Caja, _ caras: [Cara]) -> Cara? {
        caras.filter {
            $0.caja.centroX >= p.x && $0.caja.centroX <= p.x + p.ancho
                && $0.caja.centroY >= p.y - 0.02 && $0.caja.centroY <= p.y + 0.55 * p.alto
        }.max { $0.caja.area < $1.caja.area }
    }

    // MARK: - Las personas, cuadro a cuadro

    struct Persona: Equatable {
        var caja: Caja
        /// Desde cuándo se ve y cuándo fue la última vez.
        var desde: Double
        var visto: Double
        /// Lo que se corre a los lados, en anchos suyos por segundo (con calma; + es a la derecha).
        var corre = 0.0
        var mira = Mirada.noSeSabe
        /// La lectura anterior de la mirada: solo dos iguales seguidas cambian lo que se dice.
        var antesMira = Mirada.noSeSabe
    }

    /// Lo que vive una persona sin volver a verse (s).
    static let vida = 1.2
    /// Desde aquí (anchos por segundo) va cruzando.
    static let cruza = 0.35
    /// Lo que tiene que quedarse para contar (s).
    static let seQueda = 1.5
    /// Así de alta (parte del cuadro) cuenta enseguida; desde `altaMedia`, si se queda. Más chica, es parte del lugar.
    static let altaCerca = 0.45
    static let altaMedia = 0.22

    static func seguirPersonas(_ antes: [Persona], cajas: [Caja], caras: [Cara], ahora: Double) -> [Persona] {
        var libres = Set(antes.indices)
        var r: [Persona] = []
        for c in cajas.sorted(by: { $0.area > $1.area }) {
            // La de antes que más cerca está, a menos de un ancho (alguien que cruza ya no se encima con su caja de antes).
            // Y de tamaño parecido: quien pasa chico al fondo no se queda con el rastro de quien está cerca.
            let k = libres.filter { (n: Int) -> Bool in
                let a = antes[n].caja
                let lado = abs(a.centroX - c.centroX) <= 1.2 * max(c.ancho, a.ancho), alto = abs(a.centroY - c.centroY) <= 0.35 * c.alto
                return lado && alto && max(a.alto, c.alto) <= tamanoParecido * min(a.alto, c.alto)
            }
                .min { abs(antes[$0].caja.centroX - c.centroX) < abs(antes[$1].caja.centroX - c.centroX) }
            let lee = cara(de: c, caras).map(mirada) ?? .noSeSabe
            guard let k else {
                r.append(Persona(caja: c, desde: ahora, visto: ahora, antesMira: lee))
                continue
            }
            libres.remove(k)
            var p = antes[k]
            let dt = max(0.05, ahora - p.visto)
            let v = (c.centroX - p.caja.centroX) / max(0.01, c.ancho) / dt
            p.corre += 0.5 * (v - p.corre)
            p.caja = c
            p.visto = ahora
            if lee == p.antesMira { p.mira = lee }
            p.antesMira = lee
            r.append(p)
        }
        for k in libres.sorted() where ahora - antes[k].visto < vida { r.append(antes[k]) }
        return r
    }

    /// Las que son el sujeto (de la más grande a la más chica); las demás van de paso.
    static func protagonistas(_ ps: [Persona], ahora: Double) -> [Persona] {
        ps.filter { p in
            guard p.caja.alto >= altaMedia else { return false }
            // Sola en el cuadro, aunque se mueva, es ella (baila, corre); con más gente, quien cruza va de paso.
            if abs(p.corre) >= cruza && ps.count > 1 { return false }
            return p.caja.alto >= altaCerca || ahora - p.desde >= seQueda
        }.sorted { $0.caja.area > $1.caja.area }
    }

    // MARK: - La escena

    enum Escena: Equatable, CaseIterable {
        case nada, persona, dos, grupo, lugarConGente, animal, comida, cosa, lugar

        /// El botón que elige todo junto (nil: no hay conjunto).
        var conjunto: String? {
            switch self {
            case .dos: return "Los dos"
            case .grupo: return "Todos"
            case .lugar, .lugarConGente: return "El lugar"
            default: return nil
            }
        }
        var esLugar: Bool { self == .lugar || self == .lugarConGente }
    }

    /// Las etiquetas de Vision que hablan del lugar entero.
    static let lugares: Set<String> = ["cityscape", "city", "street", "road", "building", "skyscraper", "skyline", "plaza", "town", "crosswalk",
                                       "mountain", "hill", "beach", "ocean", "sea", "shore", "lake", "river", "forest", "field", "landscape",
                                       "bridge", "sunset_sunrise", "sunset", "sunrise", "park", "harbor", "market", "architecture"]

    /// Dos personas van juntas si el aire entre las dos no pasa de esto (partes de su ancho) y son de tamaño parecido.
    static let aireJuntas = 0.8
    static let tamanoParecido = 1.7

    static func juntas(_ a: Caja, _ b: Caja) -> Bool {
        let (i, d) = a.x <= b.x ? (a, b) : (b, a)
        let aire = d.x - (i.x + i.ancho)
        let chica = max(0.01, min(a.alto, b.alto))
        return aire <= aireJuntas * (a.ancho + b.ancho) / 2 && max(a.alto, b.alto) / chica <= tamanoParecido
    }

    /// Lo que se ve ahora, sin calma.
    static func escena(_ ps: [Persona], otras: [Caja], etiquetas: [String: Double], ahora: Double) -> Escena {
        let pr = protagonistas(ps, ahora: ahora)
        switch pr.count {
        case 0: break
        case 1: return .persona
        case 2: return juntas(pr[0].caja, pr[1].caja) ? .dos : .persona
        default: return .grupo
        }
        if !ps.isEmpty { return .lugarConGente }
        let ve = { (n: Set<String>) in etiquetas.contains { $0.value >= K.confianzaMin && n.contains($0.key.lowercased()) } }
        let buenas = otras.filter { $0.area >= K.areaMin && $0.confianza >= K.confianzaMin }
        if buenas.contains(where: { $0.tipo == .animal }) { return .animal }
        if ve(MomentsConsejoReglas.etiquetasDe[.comida] ?? []) { return .comida }
        if ve(lugares) { return .lugar }
        return buenas.contains { $0.tipo == .objeto && $0.area <= K.areaMax } ? .cosa : .nada
    }

    /// Lo que otra escena tiene que durar para entrar (s).
    static let calma = 1.2

    /// Lo que se sabe de lo que hay enfrente, con su calma.
    struct Visto: Equatable {
        var personas: [Persona] = []
        var escena = Escena.nada
        var nueva: Escena?
        var nuevaDesde = 0.0
    }

    static func ver(_ v: Visto, personas: [Caja], caras: [Cara], otras: [Caja], etiquetas: [String: Double], ahora: Double) -> Visto {
        var n = v
        n.personas = seguirPersonas(v.personas, cajas: personas.filter { $0.confianza >= K.confianzaMin }, caras: caras, ahora: ahora)
        let e = escena(n.personas, otras: otras, etiquetas: etiquetas, ahora: ahora)
        if e == n.escena { n.nueva = nil }
        else if n.nueva != e { n.nueva = e; n.nuevaDesde = ahora }
        else if ahora - n.nuevaDesde >= (n.escena == .nada ? calma / 3 : calma) { n.escena = e; n.nueva = nil }
        return n
    }

    /// El nombre de una persona en su marca: si mira a la cámara o no, y si no se sabe, solo «Persona».
    static func nombre(_ m: Mirada) -> String {
        switch m {
        case .mira: return "Te mira"
        case .noMira: return "No te mira"
        case .noSeSabe: return "Persona"
        }
    }

    /// Las cajas que se marcan: sin la gente de paso, y cada persona con lo que se sabe de su mirada.
    static func paraMarcar(_ v: Visto, otras: [Caja], ahora: Double) -> [Caja] {
        protagonistas(v.personas, ahora: ahora).filter { $0.visto == ahora }.map { p in
            var c = p.caja
            c.nombre = nombre(p.mira)
            return c
        } + otras.filter { o in o.tipo != .objeto || !v.personas.contains { K.iou($0.caja, o) >= K.sigue } }
    }

    /// Todo lo que se puede tocar: cada persona a la vista, también la que va de paso (a veces es la que se quiere), y lo demás.
    static func paraTocar(_ v: Visto, otras: [Caja], ahora: Double) -> [Caja] {
        v.personas.filter { $0.visto == ahora }.map { p in
            var c = p.caja
            c.nombre = nombre(p.mira)
            return c
        } + otras
    }

    // MARK: - El toque

    /// Hasta aquí (pt) el dedo no se movió; desde aquí es el zoom.
    static let mueve = 6.0
    /// Más largo que esto (s) no es un toque.
    static let toqueMax = 0.5
    static func esZoom(dx: Double, dy: Double) -> Bool { (dx * dx + dy * dy).squareRoot() >= mueve }
    /// Un toque: nunca llegó a ser zoom (`zoomo`) y fue corto.
    static func esToque(zoomo: Bool, dx: Double, dy: Double, dura: Double) -> Bool { !zoomo && !esZoom(dx: dx, dy: dy) && dura <= toqueMax }

    /// Lo que se toca de una cosa: 44 pt por lado o más.
    static let zona = 44.0
    /// Lo que se elige al tocar donde no hay nada reconocido: un cuadro de este tamaño (parte del lado angosto de la pantalla).
    static let libre = 0.3

    /// De la pantalla (pt) a la imagen (0…1): la vuelta de MomentsMarcasReglas.aPantalla.
    static func aImagen(x: Double, y: Double, imagen: (ancho: Double, alto: Double), vista: (ancho: Double, alto: Double)) -> (x: Double, y: Double) {
        guard imagen.ancho > 0, imagen.alto > 0, vista.ancho > 0, vista.alto > 0 else { return (0.5, 0.5) }
        let s = max(vista.ancho / imagen.ancho, vista.alto / imagen.alto), w = imagen.ancho * s, h = imagen.alto * s
        return ((x - (vista.ancho - w) / 2) / w, (y - (vista.alto - h) / 2) / h)
    }

    /// Lo que hay bajo el dedo: la cosa más chica cuya zona lo contiene; si no hay ninguna, un cuadro ahí mismo.
    static func tocado(x: Double, y: Double, cajas: [Caja], imagen: (ancho: Double, alto: Double), vista: (ancho: Double, alto: Double)) -> Caja {
        let bajo = cajas.filter { c in
            let r = K.aPantalla(c, imagen: imagen, vista: vista)
            let mx = max(0, (zona - r.ancho) / 2), my = max(0, (zona - r.alto) / 2)
            return x >= r.x - mx && x <= r.x + r.ancho + mx && y >= r.y - my && y <= r.y + r.alto + my
        }
        if let c = bajo.min(by: { $0.area < $1.area }) { return c }
        let l = libre * min(vista.ancho, vista.alto) / 2
        let a = aImagen(x: x - l, y: y - l, imagen: imagen, vista: vista), b = aImagen(x: x + l, y: y + l, imagen: imagen, vista: vista)
        let x0 = max(0, min(0.95, a.x)), y0 = max(0, min(0.95, a.y))
        return Caja(x: x0, y: y0, ancho: max(0.05, min(1, b.x) - x0), alto: max(0.05, min(1, b.y) - y0), tipo: .objeto)
    }

    /// Tocar con algo ya elegido: lo mismo lo suelta (nil); otra cosa la elige.
    static func alTocar(_ e: Elegido?, x: Double, y: Double, cajas: [Caja], imagen: (ancho: Double, alto: Double), vista: (ancho: Double, alto: Double)) -> Caja? {
        let c = tocado(x: x, y: y, cajas: cajas, imagen: imagen, vista: vista)
        guard let e, e.que != .lugar else { return c }
        let nada = !cajas.contains(c)
        if case .uno = e.que, !nada, c.tipo == e.caja.tipo, K.iou(c, e.caja) >= corrige { return nil }
        let r = K.aPantalla(e.caja, imagen: imagen, vista: vista)
        let mx = max(0, (zona - r.ancho) / 2), my = max(0, (zona - r.alto) / 2)
        let dentro = x >= r.x - mx && x <= r.x + r.ancho + mx && y >= r.y - my && y <= r.y + r.alto + my
        return nada && dentro ? nil : c
    }

    // MARK: - Lo elegido

    enum Que: Equatable {
        /// Una sola cosa (con su rastro).
        case uno
        /// Los dos o el grupo: la caja que los junta a todos.
        case juntos(cuantos: Int)
        /// El lugar entero: sin caja que seguir.
        case lugar
    }

    struct Elegido: Equatable {
        var que: Que
        var caja: Caja
        /// La escena al elegir (dice qué tomas le sirven).
        var escena: Escena
        /// La última vez que se vio bien.
        var bien: Double
        /// Lo que hay de un sujeto al otro, de lado a lado (0…1 de la imagen), en `juntos`.
        var separados = 0.0
    }

    /// Por debajo de esta confianza el rastro no sabe dónde está.
    static let rastroMin = 0.3
    /// Sin verse bien este rato (s), se perdió.
    static let pierde = 1.5
    /// Una caja reconocida que se parece así al rastro lo corrige (que no se vaya corriendo).
    static let corrige = 0.3

    /// La caja que junta a todos y la distancia entre los de las puntas.
    static func juntar(_ cs: [Caja]) -> (caja: Caja, separados: Double)? {
        guard let f = cs.first else { return nil }
        let x0 = cs.map(\.x).min()!, y0 = cs.map(\.y).min()!
        let x1 = cs.map { $0.x + $0.ancho }.max()!, y1 = cs.map { $0.y + $0.alto }.max()!
        let xs = cs.map(\.centroX)
        return (Caja(x: x0, y: y0, ancho: x1 - x0, alto: y1 - y0, tipo: f.tipo), xs.max()! - xs.min()!)
    }

    /// Un paso del rastro de Vision (nil o poca confianza: no lo vio). nil de vuelta: se perdió.
    static func rastrear(_ e: Elegido, _ c: Caja?, ahora: Double) -> Elegido? {
        guard e.que != .lugar else { return e }
        var n = e
        if let c, c.confianza >= rastroMin, c.ancho > 0.01, c.alto > 0.01, c.centroX > 0, c.centroX < 1, c.centroY > 0, c.centroY < 1 {
            n.caja = K.acercar(e.caja, c)
            n.caja.tipo = e.caja.tipo; n.caja.nombre = e.caja.nombre
            n.bien = ahora
            return n
        }
        return ahora - e.bien > pierde ? nil : n
    }

    /// Una lectura de lo que Alma reconoce (2 por segundo) corrige lo elegido: la misma cosa, en su lugar de verdad. Los juntos se
    /// siguen solo con esto. nil: se perdió.
    static func corregir(_ e: Elegido, _ v: Visto, cajas: [Caja], ahora: Double) -> (elegido: Elegido, corrigio: Bool)? {
        switch e.que {
        case .lugar: return (e, false)
        case .juntos(let n):
            let ps = protagonistas(v.personas, ahora: ahora).map(\.caja)
            if ps.count >= 2, let j = juntar(ps) {
                var r = e
                r.caja = K.acercar(e.caja, j.caja); r.separados = j.separados; r.que = .juntos(cuantos: max(n, ps.count)); r.bien = ahora
                return (r, false)
            }
            return ahora - e.bien > 2 * pierde ? nil : (e, false)
        case .uno:
            guard let c = cajas.filter({ $0.tipo == e.caja.tipo }).max(by: { K.iou($0, e.caja) < K.iou($1, e.caja) }), K.iou(c, e.caja) >= corrige else { return (e, false) }
            var r = e
            r.caja = c
            r.caja.nombre = c.nombre ?? e.caja.nombre
            r.bien = ahora
            return (r, true)
        }
    }

    /// Cada cuánto se sigue lo elegido (s). Solo antes de grabar: a 240 cuadros por segundo no se mira ninguno.
    static let sigueCada = 1.0 / 6
    static func tocaSeguir(ahora: Double, ultimo: Double?, hay: Bool, activo: Bool, grabando: Bool) -> Bool {
        guard hay, activo, !grabando else { return false }
        return ultimo.map { ahora - $0 >= sigueCada || ahora < $0 } ?? true
    }

    // MARK: - Las tomas

    enum Toma: Equatable, CaseIterable {
        case acercar, alrededor, tercios, delUnoAlOtro, abrir, paneo, alCielo, detalle

        var nombre: String {
            switch self {
            case .acercar: return "Acercarte"
            case .alrededor: return "Medio giro"
            case .tercios: return "Retrato"
            case .delUnoAlOtro: return "Del uno al otro"
            case .abrir: return "Que entren todos"
            case .paneo: return "Paneo lento"
            case .alCielo: return "Subir al cielo"
            case .detalle: return "Detalle"
            }
        }
    }

    /// De 2 a 3 tomas que le sirven a lo elegido.
    static func tomas(_ e: Elegido) -> [Toma] {
        switch e.que {
        case .lugar: return [.paneo, .alCielo]
        case .juntos(let n): return n == 2 ? [.delUnoAlOtro, .acercar, .alrededor] : [.abrir, .paneo, .acercar]
        case .uno:
            switch e.caja.tipo {
            case .persona, .animal: return [.acercar, .alrededor, .tercios]
            case .objeto: return e.escena.esLugar ? [.detalle, .paneo, .alCielo] : [.detalle, .alrededor]
            }
        }
    }

    /// Lo que gira quien camina alrededor de algo sin dejar de mirarlo, en una toma (grados).
    static let gradosAlrededor = 40.0

    /// La toma, como la lleva la Guía de movimiento. `visible`: la parte de la imagen que se ve a lo ancho.
    static func movimiento(_ t: Toma, _ e: Elegido, dePie: Bool, visible: Double) -> GuiaMovimientoReglas.Movimiento {
        typealias G = GuiaMovimientoReglas
        let ancho = dePie ? G.parteAngosta : G.parteLarga, alto = dePie ? G.parteLarga : G.parteAngosta
        switch t {
        case .acercar: return .init(rumbo: .quieto, parte: 0, dice: "ACÉRCATE DESPACIO", camina: true, acerca: 1)
        case .detalle: return .init(rumbo: .quieto, parte: 0, dice: "ACÉRCATE AL DETALLE", camina: true, acerca: 1)
        case .abrir: return .init(rumbo: .quieto, parte: 0, dice: "ALÉJATE DESPACIO", camina: true, acerca: -1)
        // Caminar a la derecha sin dejar de mirarlo es girar a la izquierda.
        case .alrededor: return .init(rumbo: .izquierda, parte: ancho, dice: "CAMINA A TU DERECHA", camina: true, grados: gradosAlrededor)
        case .tercios: return .init(rumbo: .quieto, parte: 0)
        case .delUnoAlOtro: return .init(rumbo: .derecha, parte: max(0.2, min(0.9, e.separados / max(0.1, visible))), dice: "DEL UNO AL OTRO")
        case .paneo: return .init(rumbo: .derecha, parte: ancho)
        case .alCielo: return .init(rumbo: .arriba, parte: alto)
        }
    }

    // MARK: - Lo que se dice

    static let invitacion = "¿Qué quieres grabar?"
    static let perdido = "Se perdió. Tócalo otra vez"
    /// Lo que se ve cada línea (s).
    static let seVe = 5.0

    /// Cómo se llama lo elegido.
    static func nombre(_ e: Elegido) -> String {
        switch e.que {
        case .lugar: return "El lugar"
        case .juntos(let n): return n == 2 ? "Los dos" : "Todos"
        case .uno: return e.caja.tipo == .persona ? "Persona" : (e.caja.nombre ?? "Esto")
        }
    }

    // MARK: - El enfoque

    /// Cada cuánto (s) y desde qué distancia (0…1) el enfoque vuelve a buscar al sujeto que se mueve.
    static let enfocaCada = 0.8
    static let enfocaDesde = 0.07
    /// Dónde enfocar (0…1 de la imagen): la cara de una persona (arriba de su caja) o el centro de la cosa. Con varios, el más
    /// grande: en medio de los dos solo hay fondo. El lugar se queda en automático (nil).
    static func foco(_ e: Elegido, _ v: Visto, ahora: Double) -> (x: Double, y: Double)? {
        var c = e.caja
        switch e.que {
        case .lugar: return nil
        case .juntos: c = protagonistas(v.personas, ahora: ahora).first?.caja ?? e.caja
        case .uno: break
        }
        return (c.centroX, c.tipo == .persona ? c.y + 0.18 * c.alto : c.centroY)
    }

    static func tocaEnfocar(antes: (x: Double, y: Double, en: Double)?, x: Double, y: Double, ahora: Double) -> Bool {
        guard let a = antes else { return true }
        return ahora - a.en >= enfocaCada && ((a.x - x) * (a.x - x) + (a.y - y) * (a.y - y)).squareRoot() >= enfocaDesde
    }
}
