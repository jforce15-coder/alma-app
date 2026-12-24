import Foundation

/// **Controles profesionales de la Cámara** (Juan, 24-dic-2026: «un modo de cámara con controles profesionales», «automático por
/// defecto»; eligió **C · Imagen** en el banco «Controles de la Cámara»: la imagen es el control). Lógica pura, sin iOS: se prueba
/// en Pruebas/ControlesPro (testflight.yml, «Probar los controles profesionales»). La usan ControlesPro.swift (lo que se ve y
/// lo que se le pide al lente) y CamaraEnVivo.swift.
///   · Todo abre en automático con el look Cine: quien no toca nada, no nota diferencia.
///   · Deslizar sobre la imagen: a los lados cambia el control elegido; hacia arriba da más luz. Un toque enfoca ahí. Dos dedos,
///     el zoom. En Moments deslizar hacia arriba sigue siendo el zoom (también grabando).
///   · Cada escala sale de los límites reales del lente y del formato de ahora. A mano se parte del valor automático.
///   · Con la obturación a mano el ISO sigue a la luz, y al revés; con los dos a mano, la imagen se aclara u oscurece de verdad.
///   · En Moments la obturación, el ISO, los cuadros y el formato los manda el motor del lento (MomentoImagenReglas).
enum ControlesProReglas {
    typealias C = CamaraReglas
    typealias Tipo = MomentsReglas.Tipo

    // MARK: - Los controles

    enum Control: String, CaseIterable, Identifiable {
        case ev, obt, iso, blancos, foco, cuadros, formato, look, color, detalle, luces
        var id: String { rawValue }

        var nombre: String {
            switch self {
            case .ev: return "Exposición"
            case .obt: return "Obturación"
            case .iso: return "ISO"
            case .blancos: return "Blancos"
            case .foco: return "Enfoque"
            case .cuadros: return "Cuadros"
            case .formato: return "Formato"
            case .look: return "Look"
            case .color: return "Color"
            case .detalle: return "Detalle"
            case .luces: return "Luces"
            }
        }
        /// El nombre en el botón de al lado del obturador (64 puntos).
        var corto: String {
            switch self {
            case .ev: return "Luz"
            case .obt: return "Obtur."
            case .formato: return "Form."
            default: return nombre
            }
        }
        /// Vive en el rollo (la receta del color, CamaraReglas.Look y Retoque), no en el lente.
        var delRollo: Bool { [.look, .color, .detalle, .luces].contains(self) }
        /// Solo se puede fijar en un lente suelto: iOS no deja fijarlos en la cámara que junta varios lentes.
        var pideLente: Bool { [.obt, .iso, .blancos, .foco].contains(self) }
    }

    /// Los controles de cada tipo, en el orden de la tira.
    static func controles(_ t: Tipo) -> [Control] {
        switch t {
        case .foto: return [.ev, .obt, .iso, .blancos, .foco, .formato, .look, .color, .detalle, .luces]
        case .video: return Control.allCases
        case .moments: return [.ev, .blancos, .foco, .color, .detalle, .luces]
        }
    }

    /// El control elegido al cambiar de tipo: el mismo si está; si no, el de siempre (la obturación; en Moments, la luz).
    static func elegido(_ c: Control, _ t: Tipo) -> Control {
        let cs = controles(t)
        return cs.contains(c) ? c : cs.contains(.obt) ? .obt : cs[0]
    }

    // MARK: - El formato

    /// Lo que se guarda. HEIF y HEVC son los automáticos: imagen limpia, con el look aparte. RAW y ProRes son la grabación base
    /// de máxima calidad, donde el teléfono los da.
    enum Formato: Int, CaseIterable {
        case normal, maximo
        func nombre(_ t: Tipo) -> String {
            switch self {
            case .normal: return t == .foto ? "HEIF" : "HEVC"
            case .maximo: return t == .foto ? "RAW" : "ProRes"
            }
        }
    }

    /// Lo que pesa un minuto de video, más o menos.
    static func peso(fps: Double, maximo: Bool) -> String {
        let porMinuto: [Double: Double] = [24: 150, 30: 190, 60: 440, 120: 880]
        let hevc = porMinuto[fps] ?? 190
        return maximo ? "unos \(Int((hevc * 32 / 1000).rounded())) GB por minuto" : "unos \(Int(hevc)) MB por minuto"
    }

    // MARK: - Los límites del lente

    /// Lo que dan el lente y el formato de ahora. Se vuelve a leer cada vez que cambia el lente, el tipo o el formato.
    struct Limites: Equatable {
        var isoMin = 50.0, isoMax = 6400.0
        /// La obturación más rápida y la más lenta, en segundos.
        var obtMin = 1.0 / 8000, obtMax = 1.0
        var evMin = -8.0, evMax = 8.0
        var cuadros: [Double] = [30]
        var formatos: [Formato] = [.normal]
        var exposicion = true, blancos = true, foco = true
    }

    /// Los cuadros por segundo que se ofrecen, y el automático (CapturaReglas.fpsVideo).
    static let cuadros = [24.0, 30, 60, 120]

    /// Lo más lento de la obturación: en video, un cuadro entero; en foto, lo que da el lente hasta 1 s.
    static func obtMasLenta(_ t: Tipo, _ l: Limites, fps: Double) -> Double {
        t == .foto ? min(1, l.obtMax) : min(l.obtMax, 1 / max(1, fps))
    }

    /// Lo más lenta que se pone sola mientras el ISO está a mano: en foto, 1/15 (más lenta sale movida en la mano).
    static func obtSolaMasLenta(_ t: Tipo, _ l: Limites, fps: Double) -> Double {
        t == .foto ? min(1.0 / 15, l.obtMax) : obtMasLenta(t, l, fps: fps)
    }

    // MARK: - Las escalas

    static let denominadores = [1.0, 2, 4, 8, 15, 24, 30, 40, 48, 50, 60, 80, 96, 100, 120, 160, 240, 320, 480, 640, 1000, 1500, 2000, 4000, 8000]
    static let isos = [25.0, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500,
                       3200, 4000, 5000, 6400, 8000, 10000, 12800]

    /// Los pasos de un control con estos límites, en el orden en que se deslizan. Nunca vacío.
    static func pasos(_ c: Control, _ t: Tipo, _ l: Limites, fps: Double) -> [Double] {
        func serie(_ a: Int, _ b: Int, _ f: (Int) -> Double) -> [Double] { (a ... b).map(f) }
        let v: [Double]
        switch c {
        case .ev: v = serie(-9, 9) { Double($0) / 3 }.filter { $0 >= l.evMin - 1e-6 && $0 <= l.evMax + 1e-6 }
        case .obt:
            let lenta = obtMasLenta(t, l, fps: fps)
            v = denominadores.map { 1 / $0 }.filter { $0 <= lenta * 1.0001 && $0 >= l.obtMin * 0.9999 }
        case .iso:
            // Los extremos de verdad del lente también son pasos (55 y 7680, por ejemplo).
            let dentro = isos.filter { $0 > l.isoMin * 1.03 && $0 < l.isoMax * 0.97 }
            v = [l.isoMin] + dentro + (l.isoMax > l.isoMin ? [l.isoMax] : [])
        case .blancos: v = serie(25, 90) { Double($0) * 100 }
        case .foco: v = serie(0, 40) { Double($0) / 40 }
        case .cuadros: v = l.cuadros
        case .formato: v = l.formatos.map { Double($0.rawValue) }
        case .look: v = C.Look.allCases.indices.map(Double.init)
        case .color, .detalle, .luces: v = serie(-20, 20) { Double($0) / 20 }
        }
        return v.isEmpty ? [0] : v
    }

    /// El paso más cercano a un valor (la obturación y el ISO, por proporción: se leen en pasos de luz).
    static func indice(_ x: Double, _ c: Control, en v: [Double]) -> Int {
        func lejos(_ y: Double) -> Double {
            guard c == .obt || c == .iso else { return abs(y - x) }
            return x > 0 && y > 0 ? abs(log2(y / x)) : .infinity
        }
        return v.indices.min { lejos(v[$0]) < lejos(v[$1]) } ?? 0
    }

    // MARK: - Cómo se lee

    static func coma(_ x: Double, _ decimales: Int = 1) -> String {
        let p = pow(10, Double(decimales)), r = (x * p).rounded() / p
        return r == r.rounded() ? "\(Int(r))" : String(format: "%.\(decimales)f", r).replacingOccurrences(of: ".", with: ",")
    }
    static func signo(_ x: Double) -> String {
        let t = coma(abs(x))
        return t == "0" ? "0" : (x > 0 ? "+" : "−") + t
    }

    static func texto(_ c: Control, _ x: Double, _ t: Tipo) -> String {
        guard x.isFinite else { return "—" }
        switch c {
        case .ev: return signo(x)
        case .obt: return x <= 0 ? "—" : x > 0.7 ? coma(x) + " s" : "1/\(Int((1 / x).rounded()))"
        case .iso: return "\(Int(x.rounded()))"
        case .blancos: return x <= 0 ? "—" : "\(Int((x / 100).rounded()) * 100) K"
        // iOS no da los metros: solo la posición del lente, de cerca (0) a lejos (100).
        case .foco: return x < 0.013 ? "Cerca" : x > 0.987 ? "Lejos" : "\(Int((x * 100).rounded()))"
        case .cuadros: return "\(Int(x.rounded())) fps"
        case .formato: return (Formato(rawValue: Int(x)) ?? .normal).nombre(t)
        case .look: return look(x).nombre
        case .color, .detalle, .luces: return signo((x * 100).rounded())
        }
    }

    static func look(_ x: Double) -> C.Look {
        let ls = C.Look.allCases, i = Int(x)
        return ls.indices.contains(i) ? ls[i] : .cine
    }

    /// Las rayas largas de la regla (las que llevan número).
    static func mayor(_ c: Control, _ i: Int, _ v: [Double]) -> Bool {
        switch c {
        case .ev: return v.indices.contains(i) && abs(v[i] - v[i].rounded()) < 1e-6
        case .iso: return i % 3 == 0 || i == v.count - 1
        case .blancos: return i % 5 == 0
        case .foco: return i % 8 == 0
        case .color, .detalle, .luces: return i % 5 == 0
        default: return true
        }
    }

    // MARK: - Lo que está a mano

    /// Los valores puestos a mano en el lente. Vacío: todo automático.
    typealias Mano = [Control: Double]

    static func fps(_ m: Mano) -> Double { m[.cuadros] ?? CapturaReglas.fpsVideo }
    static func maximo(_ m: Mano) -> Bool { m[.formato] == Double(Formato.maximo.rawValue) }

    /// Hace falta un lente suelto (los que se fijan a mano; el RAW también).
    static func pideLente(_ m: Mano, _ t: Tipo) -> Bool {
        m.keys.contains { $0.pideLente } || (t == .foto && maximo(m))
    }

    /// Poner un valor a mano. Si la exposición se mueve con la obturación y el ISO fijos, el ISO se suelta (algo tiene que
    /// compensar); y la obturación nunca queda más lenta que un cuadro.
    static func poner(_ m: Mano, _ c: Control, _ x: Double, _ t: Tipo) -> Mano {
        var n = m
        if c == .ev, m[.obt] != nil, m[.iso] != nil { n[.iso] = nil }
        n[c] = x
        // Los de fábrica no cuentan como «a mano».
        if c == .ev && abs(x) < 1e-6 { n[c] = nil }
        if c == .formato && x == 0 { n[c] = nil }
        if c == .cuadros && x == CapturaReglas.fpsVideo { n[c] = nil }
        return cabe(n, t)
    }

    /// La obturación a mano cabe en un cuadro (en video): si no, pasa a la más lenta que sí.
    static func cabe(_ m: Mano, _ t: Tipo) -> Mano {
        guard t == .video, let o = m[.obt], o > 1.0001 / fps(m) else { return m }
        var n = m
        n[.obt] = 1 / fps(m)
        return n
    }

    /// Al cambiar de tipo: se queda lo que ese tipo tiene, y los cuadros y el formato vuelven a automático.
    static func cambiarTipo(_ m: Mano, a t: Tipo) -> Mano {
        cabe(m.filter { controles(t).contains($0.key) && $0.key != .cuadros && $0.key != .formato }, t)
    }

    /// AUTO: todo vuelve de un toque. Grabando se quedan los cuadros y el formato (cambiarlos corta el video).
    static func todoAuto(_ m: Mano, grabando: Bool) -> Mano {
        grabando ? m.filter { $0.key == .cuadros || $0.key == .formato } : [:]
    }

    /// Por qué no se puede cambiar ahora (nil: sí se puede). Cambiar de lente, de cuadros o de formato corta el video.
    static func impide(_ c: Control, grabando: Bool, enLente: Bool, _ l: Limites) -> String? {
        if (c == .obt || c == .iso) && !l.exposicion || c == .blancos && !l.blancos || c == .foco && !l.foco {
            return "Este lente no deja mover " + (c == .iso ? "el ISO" : c == .blancos ? "los blancos" : c == .foco ? "el enfoque" : "la obturación") + " a mano"
        }
        guard grabando else { return nil }
        if c == .cuadros || c == .formato { return "Eso se cambia antes de grabar" }
        return c.pideLente && !enLente ? "Para moverlo a mano, ponlo antes de grabar" : nil
    }

    // MARK: - La luz: lo que uno fija, el otro lo compensa

    /// El otro valor con que la imagen queda igual de clara al fijar uno: ISO = ISO de antes × tiempo de antes / tiempo nuevo (y
    /// al revés). Dentro de los límites.
    static func compensa(otro: Double, antes: Double, ahora: Double, minimo: Double, maximo: Double) -> Double {
        guard otro > 0, antes > 0, ahora > 0 else { return max(minimo, min(maximo, otro)) }
        return max(minimo, min(maximo, otro * antes / ahora))
    }

    /// Seguir a la luz sin saltos ni temblor: `desfase` es lo que la cámara dice que sobra (+) o falta (−), en pasos de luz.
    /// nil: ya está bien (o no se puede más).
    static let calma = 0.08, alcance = 1.0 / 3, freno = 0.6
    static func seguir(_ x: Double, desfase: Double, minimo: Double, maximo: Double) -> Double? {
        guard desfase.isFinite, x > 0, abs(desfase) > calma else { return nil }
        let n = max(minimo, min(maximo, x * pow(2, -max(-alcance, min(alcance, desfase * freno)))))
        return abs(n / x - 1) < 0.002 ? nil : n
    }

    // MARK: - El lente

    /// En qué lente cae un zoom visible. `inicios`: desde qué zoom visible entra cada uno, del más abierto al más cerrado.
    static func lente(_ visible: Double, inicios: [Double]) -> Int {
        inicios.lastIndex { $0 <= visible + 0.001 } ?? 0
    }
    /// Desde qué zoom visible entra cada lente. `cambios`: los factores donde la cámara de varios lentes cambia (iOS da uno
    /// menos que lentes); `normal`: el factor que es ×1.
    static func inicios(cambios: [Double], normal: Double) -> [Double] {
        ([1] + cambios).map { $0 / max(normal, 0.0001) }
    }

    // MARK: - Deslizar

    enum Eje: Equatable { case control, luz, zoom }

    /// Menos que esto (puntos) es un toque.
    static let umbral = 9.0

    /// Qué mueve este dedo; nil mientras no se sabe.
    static func eje(dx: Double, dy: Double, _ t: Tipo) -> Eje? {
        guard (dx * dx + dy * dy).squareRoot() >= umbral else { return nil }
        guard abs(dy) > abs(dx) * 1.2 else { return .control }
        return t == .moments ? .zoom : .luz
    }

    /// Los puntos que hay que deslizar por paso: a los lados, según cuántos pasos hay; la luz, parejo.
    static func puntosPorPaso(cuantos n: Int, ancho: Double) -> Double { max(9, min(54, ancho / Double(max(1, n)) * 1.1)) }
    static let puntosLuz = 16.0

    /// Dónde queda la regla (con decimales, para que siga al dedo): a la izquierda sube, como si se arrastrara la regla.
    static func posicion(inicio: Double, dx: Double, dy: Double, eje: Eje, cuantos n: Int, ancho: Double) -> Double {
        let d = eje == .luz ? -dy / puntosLuz : -dx / puntosPorPaso(cuantos: n, ancho: ancho)
        return max(-0.45, min(Double(n) - 0.55, inicio + d))
    }

    // MARK: - Lo que se dice

    /// Una línea corta al mover un control, solo si ayuda.
    static func explica(_ c: Control, _ x: Double, _ m: Mano, _ t: Tipo, desfase: Double) -> String? {
        let video = t != .foto
        switch c {
        case .formato:
            if maximo(m) { return video ? "ProRes: lo más editable, \(peso(fps: fps(m), maximo: true))" : "RAW: para editar a fondo, pesa mucho más" }
            return video ? "HEVC: \(peso(fps: fps(m), maximo: false)), con el look aparte" : "HEIF: lista para usar, con el look aparte"
        case .cuadros: return x < 30 ? "\(Int(x)): el movimiento del cine" : x > 30 ? "El original queda a \(Int(x)); el rollo sale a 30" : nil
        case .detalle: return "El detalle se ve al abrir el rollo"
        case .obt, .iso, .ev:
            if m[.obt] != nil || m[.iso] != nil {
                if desfase < -0.6 { return m[.iso] != nil ? "Falta luz: sube el ISO" : "Falta luz: usa una obturación más lenta" }
                if desfase > 0.6 { return m[.iso] != nil ? "Sobra luz: baja el ISO" : "Sobra luz: usa una obturación más rápida" }
            }
            if c == .obt { return x >= 1.0 / 30 && !video ? "Apóyalo: así de lenta sale movida" : x >= 1.0 / 60 ? "Lo que se mueve deja estela" : x <= 1.0 / 500 ? "Lo que se mueve se congela" : nil }
            return c == .iso && x >= 1600 ? "Más ISO, más grano" : nil
        default: return nil
        }
    }

    // MARK: - La imagen

    /// El look en vivo con el retoque del rollo encima (aproximado, como el resto de la vista previa).
    static func enVivo(_ a: C.AjusteLook, _ q: C.Retoque?) -> C.AjusteLook {
        guard let q, !q.nada else { return a }
        var n = a
        n.saturacion *= 1 + 0.5 * q.color
        n.brillo += 0.10 * q.luces
        return n
    }

    // MARK: - La tira en Moments y las tomas de lo elegido

    /// La tira de controles y lo que la separa de la orilla de la imagen.
    static let altoTira = 54.0, orilla = 12.0
    /// Lo más que ocupan la regla con su aviso; una fila de tomas con su línea («¿Qué quieres grabar?»); y la columna de tomas.
    static let altoRegla = 150.0, altoTomas = 80.0, anchoTomas = 170.0

    /// Desde el borde de abajo de la imagen: dónde empiezan las tomas y la regla; y cuánto se mete la regla de cada lado.
    struct Sitio: Equatable {
        var tomasAbajo, reglaAbajo, reglaLado: Double
        /// Lo que sube la regla sobre la tira.
        var reglaSube: Double { reglaAbajo - orilla - altoTira }
    }

    /// Los botones de tomas de lo elegido (ElegirSujetoVista) nunca quedan debajo de la tira ni de la regla: con la tira abierta
    /// suben. De pie van en fila y la regla sale encima; acostado van en columna a la izquierda y la regla se angosta al centro.
    static func sitio(abierta: Bool, tomas: Bool, acostado: Bool) -> Sitio {
        let libre = orilla + altoTira + 8
        // Cerrada, como siempre: de pie, encima de las marcas del zoom; acostado, a media altura.
        guard abierta else { return Sitio(tomasAbajo: acostado ? 0 : 64, reglaAbajo: libre, reglaLado: 0) }
        guard tomas else { return Sitio(tomasAbajo: libre, reglaAbajo: libre, reglaLado: 0) }
        return Sitio(tomasAbajo: libre, reglaAbajo: acostado ? libre : libre + altoTomas, reglaLado: acostado ? anchoTomas : 0)
    }

    struct Marco: Equatable { var x, y, ancho, alto: Double }

    /// Dónde va la imagen en Foto y Video, en una pantalla de `ancho` × `alto` (entera, con la isla): lo más grande que cabe
    /// **sin cortar lo que se graba** (4:3 la foto, 16:9 el video). De pie, el video sale desde el borde de arriba y la foto
    /// debajo del encabezado; de lado, al centro.
    static func marco(ancho: Double, alto: Double, foto: Bool, encabezado: Double) -> Marco {
        guard ancho > 0, alto > 0 else { return Marco(x: 0, y: 0, ancho: 0, alto: 0) }
        let k = foto ? 4.0 / 3 : 16.0 / 9
        guard alto >= ancho else {
            let w = min(ancho, alto * k), h = w / k
            return Marco(x: (ancho - w) / 2, y: (alto - h) / 2, ancho: w, alto: h)
        }
        let h = min(alto, ancho * k), w = h / k
        return Marco(x: (ancho - w) / 2, y: foto ? min(encabezado, alto - h) : 0, ancho: w, alto: h)
    }
}
