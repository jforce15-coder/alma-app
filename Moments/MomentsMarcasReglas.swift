import Foundation

/// Moments te dice qué grabar, rebanada 2 (Juan, 17-dic-2026, «otra versión» en Pruebas: «Solo texto en island bar, pero también
/// debería reconocer objetos visualmente y marcarlos en pantalla»): **Alma marca en la imagen lo que reconoce**. La isla sigue
/// solo con texto (MomentsConsejo, la opción A); además, sobre la imagen en vivo, unas esquinas finas enmarcan hasta `maximo`
/// cosas: personas, animales y lo que más resalta, con su nombre en español cuando Alma lo sabe. Lógica pura, sin iOS: se
/// prueba sola en Pruebas/MomentsMarcas (testflight.yml, «Probar Alma marca lo que ve en Moments»). La usan MomentsMarcas.swift
/// (Vision en el teléfono y el dibujo) y MomentsConsejo.swift (le pasa los cuadros que ya mira, 2 por segundo).
///   · Todo en el teléfono, como el consejo: de cada cuadro quedan solo cajas (números de 0 a 1) y un nombre; el cuadro se suelta.
///   · Las cajas de Vision vienen con el origen abajo a la izquierda, en la imagen ya girada; aquí se pasan a arriba a la
///     izquierda (`deVision`) y a la pantalla con el mismo acomodo de la vista previa (llenar, `aPantalla`).
///   · Para que no tiemblen, una marca sigue a su caja (`seguir`): se mueve una parte del camino (`suave`) y vive `vida`
///     segundos sin volver a verse. Mientras se graba, Alma no mira: las marcas se van con el consejo.
enum MomentsMarcasReglas {

    /// Cuántas cosas se marcan a la vez, como mucho.
    static let maximo = 3
    /// Lo más chico que se marca: la parte de la imagen que ocupa la caja.
    static let areaMin = 0.015
    /// Lo más grande: una caja que llena casi todo no marca nada (es la escena, no una cosa).
    static let areaMax = 0.85
    /// La confianza mínima de una caja de Vision.
    static let confianzaMin = 0.35
    /// Desde aquí dos cajas son la misma cosa (intersección sobre unión).
    static let misma = 0.45
    /// Desde aquí una caja nueva sigue a una marca que ya estaba.
    static let sigue = 0.2
    /// La parte del camino que la marca recorre hacia su caja nueva en cada cuadro mirado (el resto lo suaviza la animación).
    static let suave = 0.6
    /// Lo que vive una marca sin volver a verse (s).
    static let vida = 1.2
    /// El tope de letras del nombre (cabe sobre la esquina de una caja chica).
    static let maxLetras = 14

    // MARK: - Las cajas

    /// Qué es lo marcado. El orden manda: primero las personas, luego los animales, luego lo que resalta.
    enum Tipo: Int, Equatable, Comparable {
        case persona = 0, animal = 1, objeto = 2
        static func < (a: Tipo, b: Tipo) -> Bool { a.rawValue < b.rawValue }
    }

    /// Una caja en la imagen ya girada, con el origen ARRIBA a la izquierda y todo de 0 a 1.
    struct Caja: Equatable {
        var x: Double, y: Double, ancho: Double, alto: Double
        var tipo: Tipo
        var confianza: Double = 1
        /// El nombre en español (nil: solo las esquinas).
        var nombre: String?

        var area: Double { max(0, ancho) * max(0, alto) }
        var centroX: Double { x + ancho / 2 }
        var centroY: Double { y + alto / 2 }
    }

    /// De una caja de Vision (origen abajo a la izquierda) a una Caja (origen arriba a la izquierda), recortada a la imagen.
    static func deVision(x: Double, y: Double, ancho: Double, alto: Double, tipo: Tipo, confianza: Double = 1, nombre: String? = nil) -> Caja {
        let x0 = max(0, min(1, x)), x1 = max(0, min(1, x + ancho))
        let arriba = max(0, min(1, 1 - (y + alto))), abajo = max(0, min(1, 1 - y))
        return Caja(x: x0, y: arriba, ancho: max(0, x1 - x0), alto: max(0, abajo - arriba), tipo: tipo, confianza: confianza, nombre: nombre)
    }

    /// Intersección sobre unión de dos cajas (0: nada en común, 1: la misma).
    static func iou(_ a: Caja, _ b: Caja) -> Double {
        let ix = max(0, min(a.x + a.ancho, b.x + b.ancho) - max(a.x, b.x))
        let iy = max(0, min(a.y + a.alto, b.y + b.alto) - max(a.y, b.y))
        let i = ix * iy
        let u = a.area + b.area - i
        return u > 0 ? i / u : 0
    }

    // MARK: - Los nombres

    /// Los nombres en español de lo que Vision reconoce (etiquetas de VNClassifyImageRequest y de VNRecognizeAnimalsRequest,
    /// en minúsculas). Solo cosas que se pueden enmarcar: la escena (cielo, playa, interior) no se nombra.
    static let nombres: [String: String] = [
        // La llama (el primer consejo del Moment)
        "candle": "Vela", "candlestick": "Vela", "birthday_cake": "Pastel", "fire": "Fuego", "flame": "Llama",
        "campfire": "Fogata", "bonfire": "Fogata", "fireplace": "Chimenea", "lantern": "Farol", "torch": "Antorcha",
        "sparkler": "Bengala",
        // Comida y bebida
        "cake": "Pastel", "dessert": "Postre", "coffee": "Café", "tea": "Té", "wine": "Vino", "cocktail": "Coctel",
        "beer": "Cerveza", "cup": "Taza", "juice": "Jugo", "fruit": "Fruta", "soup": "Sopa", "bread": "Pan", "pizza": "Pizza",
        "food": "Comida", "drink": "Bebida", "bottle": "Botella",
        // Plantas
        "flower": "Flor", "bouquet": "Ramo", "plant": "Planta", "houseplant": "Planta", "tree": "Árbol", "palm_tree": "Palmera",
        // Animales
        "dog": "Perro", "cat": "Gato", "bird": "Pájaro", "horse": "Caballo", "fish": "Pez", "butterfly": "Mariposa",
        // Agua que se enmarca
        "fountain": "Fuente", "waterfall": "Cascada",
        // Cosas de un Moment
        "guitar": "Guitarra", "piano": "Piano", "book": "Libro", "bicycle": "Bicicleta", "ball": "Pelota", "balloon": "Globo",
        "gift": "Regalo", "car": "Carro",
    ]

    /// El nombre en español de una etiqueta de Vision (nil si no está en la lista).
    static func nombre(_ etiqueta: String) -> String? { nombres[etiqueta.lowercased()] }

    /// El nombre para lo que más resalta: la etiqueta con nombre de más confianza (desde `confianzaMin`).
    static func nombreDeLoQueResalta(_ etiquetas: [String: Double]) -> String? {
        etiquetas.filter { $0.value >= confianzaMin && nombre($0.key) != nil }
            .max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }
            .flatMap { nombre($0.key) }
    }

    /// El nombre en la pantalla de cada tipo: la persona, si mira a la cámara o no (ElegirSujetoReglas) o «Persona»; el animal, el suyo o «Animal»; lo que resalta, el
    /// que dio Vision o ninguno.
    static func nombre(de c: Caja) -> String? {
        switch c.tipo {
        case .persona: return c.nombre ?? "Persona"
        case .animal: return c.nombre ?? "Animal"
        case .objeto: return c.nombre
        }
    }

    // MARK: - Qué se marca

    /// De todo lo que encontró Vision a lo que se marca: sin cajas muy chicas, muy grandes ni dudosas; sin repetir la misma
    /// cosa (manda el tipo de más arriba); primero personas, luego animales, luego lo que resalta, y de cada tipo lo más
    /// grande. Lo que resalta y cae encima de una persona o un animal no se marca dos veces. El nombre de lo que resalta va
    /// solo en la caja más grande (es a la que se refiere lo que Vision vio en toda la imagen).
    static func elegir(_ cajas: [Caja], nombreResalta: String? = nil) -> [Caja] {
        let buenas = cajas.filter { $0.area >= areaMin && $0.area <= areaMax && $0.confianza >= confianzaMin }
            .sorted { $0.tipo == $1.tipo ? $0.area > $1.area : $0.tipo < $1.tipo }
        var r: [Caja] = []
        for c in buenas where !r.contains(where: { iou($0, c) >= (c.tipo == .objeto && $0.tipo != .objeto ? sigue : misma) }) {
            r.append(c)
            if r.count == maximo { break }
        }
        if let n = nombreResalta, let k = r.indices.filter({ r[$0].tipo == .objeto }).max(by: { r[$0].area < r[$1].area }) {
            r[k].nombre = n
        }
        return r.map { c -> Caja in
            var n = c
            n.nombre = nombre(de: c)
            return n
        }
    }

    // MARK: - Las marcas que siguen a sus cajas

    struct Marca: Equatable, Identifiable {
        let id: Int
        var caja: Caja
        /// Cuándo se vio por última vez.
        var visto: Double
    }

    struct Estado: Equatable {
        var marcas: [Marca] = []
        var siguiente = 1
    }

    /// Un paso del camino de `a` hacia `b`.
    static func acercar(_ a: Caja, _ b: Caja, _ t: Double = suave) -> Caja {
        func l(_ p: Double, _ q: Double) -> Double { p + (q - p) * t }
        return Caja(x: l(a.x, b.x), y: l(a.y, b.y), ancho: l(a.ancho, b.ancho), alto: l(a.alto, b.alto),
                    tipo: b.tipo, confianza: b.confianza, nombre: b.nombre ?? a.nombre)
    }

    /// Las cajas nuevas de este cuadro (ya elegidas): cada una sigue a la marca del mismo tipo que más se le parece (y se
    /// acerca un paso); las que no tienen marca nacen; las marcas sin caja viven `vida` segundos y se van. Nunca más de `maximo`.
    static func seguir(_ e: Estado, nuevas: [Caja], ahora: Double) -> Estado {
        var n = e
        var libres = Set(e.marcas.indices)
        var marcas: [Marca] = []
        for c in nuevas {
            let k = libres.filter { e.marcas[$0].caja.tipo == c.tipo && iou(e.marcas[$0].caja, c) >= sigue }
                .max { iou(e.marcas[$0].caja, c) < iou(e.marcas[$1].caja, c) }
            if let k {
                libres.remove(k)
                marcas.append(Marca(id: e.marcas[k].id, caja: acercar(e.marcas[k].caja, c), visto: ahora))
            } else {
                marcas.append(Marca(id: n.siguiente, caja: c, visto: ahora))
                n.siguiente += 1
            }
        }
        for k in libres.sorted() where ahora - e.marcas[k].visto < vida && ahora >= e.marcas[k].visto {
            marcas.append(e.marcas[k])
        }
        n.marcas = Array(marcas.sorted { $0.caja.tipo == $1.caja.tipo ? $0.visto > $1.visto : $0.caja.tipo < $1.caja.tipo }.prefix(maximo))
        return n
    }

    // MARK: - En la pantalla

    /// El tamaño de la imagen ya girada: con el teléfono de pie (cuarto de vuelta 1 o 3) el cuadro acostado se para.
    static func imagenGirada(ancho: Double, alto: Double, angulo: Double) -> (ancho: Double, alto: Double) {
        MomentsConsejoReglas.cuarto(angulo) % 2 == 1 ? (alto, ancho) : (ancho, alto)
    }

    /// Dónde cae una caja en la vista previa, que llena su caja recortando lo que sobra (resizeAspectFill), en puntos.
    static func aPantalla(_ c: Caja, imagen: (ancho: Double, alto: Double), vista: (ancho: Double, alto: Double)) -> (x: Double, y: Double, ancho: Double, alto: Double) {
        guard imagen.ancho > 0, imagen.alto > 0, vista.ancho > 0, vista.alto > 0 else { return (0, 0, 0, 0) }
        let s = max(vista.ancho / imagen.ancho, vista.alto / imagen.alto)
        let w = imagen.ancho * s, h = imagen.alto * s
        let dx = (vista.ancho - w) / 2, dy = (vista.alto - h) / 2
        return (dx + c.x * w, dy + c.y * h, c.ancho * w, c.alto * h)
    }

    /// El largo de las esquinas: un quinto del lado más corto, entre 10 y 28 pt.
    static func esquina(ancho: Double, alto: Double) -> Double { max(10, min(28, min(ancho, alto) / 5)) }

    /// Para VoiceOver: lo que Alma marca.
    static func etiqueta(_ marcas: [Marca]) -> String {
        let n = marcas.compactMap { $0.caja.nombre }
        if marcas.isEmpty { return "" }
        if n.isEmpty { return marcas.count == 1 ? "Alma marca algo en la imagen" : "Alma marca \(marcas.count) cosas en la imagen" }
        return "Alma marca: " + n.joined(separator: ", ")
    }
}
