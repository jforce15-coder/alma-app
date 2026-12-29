import Foundation

// Voice ID (Hub #2011, proyecto «Ultron · Voice ID»; idea de OpenUltron, Apache 2.0, escrita de nuevo). Juan eligió para qué
// sirve: «Solo para lo que actúa: enviar, pagar, abrir puertas». Alma sigue platicando con quien sea; lo que cambia es que
// enviar, pagar o dar el código de una puerta por voz se frena si la voz que lo pidió claramente no es la de Juan.
// Decisión 151 del Hub (docs/decisiones/151-voice-id-solo-para-lo-que-actua.md).
//
// La huella de voz vive solo en este aparato (llavero, nunca sale al Hub): al Hub solo va el veredicto (tuya · dudosa · otra ·
// poca · sin_huella). Es una huella ligera, sin modelo: el timbre (12 coeficientes del espectro, su promedio y su variación)
// y el tono de la voz (la mediana de la frecuencia fundamental). Por eso solo «otra» frena, y solo cuando la diferencia es
// clara (otro tono, otro timbre); lo dudoso no frena. Aquí, la lógica pura (sin iOS; se prueba sola en Pruebas/VozID).
enum VozIDReglas {
    static let hz: Double = 16000
    static let marco = 400          // 25 ms
    static let salto = 160          // 10 ms
    static let nfft = 512
    static let bandas = 26
    static let coef = 12            // c1…c12 (sin c0: el volumen no es la voz)
    static let version = 1
    /// Los primeros coeficientes del promedio (c1, c2) son sobre todo la inclinación del micrófono (AirPods, el carro, el
    /// teléfono), no la voz: no se comparan. Así la voz de Juan por otro micrófono no sale «otra» (Pruebas/VozID).
    static let quitar = 2
    /// Segundos de voz (sin silencios) para que el veredicto valga; menos que eso es «poca».
    static let minVoz: Double = 0.8
    /// Lo más que se mira de una frase (los últimos segundos de voz).
    static let maxVoz: Double = 6
    /// Frases para armar la huella.
    static let frasesHuella = 3

    struct Huella: Codable, Equatable {
        var timbre: [Float]   // 2 × coef: promedio y variación de c1…c12
        var tono: Float       // Hz (0 si no se oyó tono)
        var segundos: Double  // de voz
    }

    struct Perfil: Codable, Equatable {
        var centro: [Float]
        var tono: Float
        var radio: Float       // qué tan lejos quedan tus propias frases del centro
        var tonoRadio: Float   // en semitonos
        var frases: Int
        var version: Int
    }

    enum Veredicto: String { case tuya, dudosa, otra, poca, cortada, sinHuella = "sin_huella" }

    // MARK: - Frases que se oyeron cortadas (Juan, 24-dic-2026)

    /// Qué es un trozo del micrófono: tu voz con Alma callada (`limpia`), alguien hablando mientras suena Alma (`encima`), el
    /// ratito del eco justo después (`cola`) o nada que cuente (silencio, el saludo).
    enum Sonido { case limpia, encima, cola, nada }

    /// Desde cuántos segundos encima de Alma la frase se da por cortada (menos es un ruido o un «ajá»).
    static let encimaMin: Double = 0.35
    /// Hasta cuántos segundos encima vale lo que sigue: interrumpir a Alma y seguir hablando es normal. Con más, se repite.
    static let encimaMax: Double = 0.7
    /// Desde cuántos segundos lo dicho es largo: Alma no pide todo otra vez, solo la última parte.
    static let largoMin: Double = 12
    /// Callado este rato, lo que venga es otra frase.
    static let cierre: Double = 3

    /// Lleva la cuenta de lo que se dijo encima de Alma en la frase de ahora.
    struct Encima {
        private(set) var segundos: Double = 0   // con voz, encima de Alma
        private(set) var dicho: Double = 0      // con voz, toda la frase
        private var callado: Double = 0
        private var avisos = 0
        private(set) var clara: Double = 0      // con voz y Alma callada, desde lo último que se dijo encima
        var largo: Bool { dicho >= VozIDReglas.largoMin }

        /// Suma un trozo. true: hay que avisarle al Hub que se oyó cortado (al notarlo y otra vez si resulta largo).
        mutating func sumar(_ s: Sonido, voz: Bool, _ dt: Double) -> Bool {
            guard voz, s != .nada else {
                callado += dt
                if callado >= VozIDReglas.cierre { self = Encima() }
                return false
            }
            callado = 0; dicho += dt
            if s == .limpia { clara += dt }
            if s == .encima || (s == .cola && segundos > 0) { segundos += dt; clara = 0 }   // la cola sola es una respuesta rápida: no cuenta
            guard segundos >= VozIDReglas.encimaMin else { return false }
            let nivel = largo ? 2 : 1
            guard nivel > avisos else { return false }
            avisos = nivel
            return true
        }
    }

    /// El veredicto de una frase que empezó encima de Alma. «otra» sigue siendo «otra»; tu voz clara justo después de una
    /// interrupción corta vale si dura al menos el doble (`clara`, en segundos); lo demás se oyó cortado y se repite.
    static func conEncima(_ v: Veredicto, _ segundos: Double, clara: Double) -> Veredicto {
        guard segundos >= encimaMin, v != .otra, v != .sinHuella else { return v }
        return v == .tuya && segundos <= encimaMax && clara >= 2 * segundos ? .tuya : .cortada
    }

    // MARK: - La huella de una frase

    /// La huella de una frase (mono, 16 kHz, de -1 a 1). nil si hay menos de `minVoz` segundos de voz.
    static func huella(_ x: [Float]) -> Huella? {
        guard x.count >= marco else { return nil }
        let n = (x.count - marco) / salto + 1
        var energias = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var e: Float = 0
            let o = i * salto
            for j in 0..<marco { e += x[o + j] * x[o + j] }
            energias[i] = sqrt(e / Float(marco))
        }
        // Voz = lo que suena claro sobre el piso de ruido (el 10 % más bajo) y sobre un mínimo fijo.
        let ordenadas = energias.sorted()
        let piso = ordenadas[min(ordenadas.count - 1, ordenadas.count / 10)]
        let umbral = max(0.008, piso * 2.5, (ordenadas.last ?? 0) * 0.08)
        var conVoz = (0..<n).filter { energias[$0] > umbral }
        let maxMarcos = Int(maxVoz * hz) / salto
        if conVoz.count > maxMarcos { conVoz = Array(conVoz.suffix(maxMarcos)) }
        let segundos = Double(conVoz.count * salto) / hz
        guard segundos >= minVoz else { return nil }

        let filtros = banco, ventana = ventanaHamming
        var re = [Float](repeating: 0, count: nfft), im = [Float](repeating: 0, count: nfft)
        var potencia = [Float](repeating: 0, count: nfft / 2 + 1), logMel = [Float](repeating: 0, count: bandas)
        var suma = [Double](repeating: 0, count: coef), suma2 = [Double](repeating: 0, count: coef)
        var tonos: [Float] = []
        for (k, i) in conVoz.enumerated() {
            let o = i * salto
            for j in 0..<nfft { re[j] = 0; im[j] = 0 }
            var previo: Float = o > 0 ? x[o - 1] : 0
            for j in 0..<marco {
                let s = x[o + j]
                re[j] = (s - 0.97 * previo) * ventana[j]   // pre-énfasis
                previo = s
            }
            fft(&re, &im)
            for b in 0...(nfft / 2) { potencia[b] = re[b] * re[b] + im[b] * im[b] }
            for (m, f) in filtros.enumerated() {
                var s: Float = 0
                for (b, w) in f { s += potencia[b] * w }
                logMel[m] = log(max(s, 1e-10))
            }
            let c = dct(logMel)
            for m in 0..<coef { suma[m] += Double(c[m]); suma2[m] += Double(c[m] * c[m]) }
            if k % 2 == 0, let t = tonoMarco(x, desde: o) { tonos.append(t) }
        }
        let cuenta = Double(conVoz.count)
        var timbre = [Float](repeating: 0, count: 2 * coef)
        for m in 0..<coef {
            let media = suma[m] / cuenta
            timbre[m] = Float(media)
            timbre[coef + m] = Float(sqrt(max(0, suma2[m] / cuenta - media * media)))
        }
        // El tono solo cuenta si se oyó en al menos un cuarto de los marcos mirados (si no, es ruido o susurro).
        let tono: Float = tonos.count * 8 >= conVoz.count ? mediana(tonos) : 0
        return Huella(timbre: timbre, tono: tono, segundos: segundos)
    }

    /// El tono de un marco de 30 ms por autocorrelación (70 a 400 Hz). nil si no hay tono claro.
    static func tonoMarco(_ x: [Float], desde o: Int) -> Float? {
        let largo = 480
        guard o + largo <= x.count else { return nil }
        let minLag = Int(hz / 400), maxLag = Int(hz / 70)
        var r0: Float = 0
        for j in 0..<largo { r0 += x[o + j] * x[o + j] }
        guard r0 > 1e-6 else { return nil }
        var mejor: Float = 0, lag = 0
        var rs = [Float](repeating: 0, count: maxLag + 2)
        // La energía de la parte corrida, deslizante: e1(l) = Σ x[o+l…o+largo-1]²; al subir l sale una muestra.
        var e1: Float = 0
        for j in minLag..<largo { e1 += x[o + j] * x[o + j] }
        for l in minLag...maxLag {
            if l > minLag { let s = x[o + l - 1]; e1 = max(0, e1 - s * s) }
            var r: Float = 0
            for j in 0..<(largo - l) { r += x[o + j] * x[o + j + l] }
            let norm = r / sqrt(max(r0 * e1, 1e-12))
            rs[l] = norm
            if norm > mejor { mejor = norm; lag = l }
        }
        guard mejor > 0.5, lag > 0 else { return nil }
        // Si la mitad del retardo también es casi igual de fuerte, el tono es el doble (se evita bajar una octava).
        let mitad = lag / 2
        if mitad >= minLag, rs[mitad] > mejor * 0.9 { lag = mitad }
        return Float(hz) / Float(lag)
    }

    // MARK: - La huella de Juan (el perfil) y el veredicto

    /// El perfil a partir de tus frases: hacen falta `frasesHuella` con voz y tono.
    static func perfil(_ hs: [Huella]) -> Perfil? {
        let buenas = hs.filter { $0.tono > 0 && $0.timbre.count == 2 * coef }
        guard buenas.count >= frasesHuella else { return nil }
        var centro = [Float](repeating: 0, count: 2 * coef)
        for h in buenas { for i in 0..<centro.count { centro[i] += h.timbre[i] / Float(buenas.count) } }
        let tono = mediana(buenas.map(\.tono))
        let radio = buenas.map { distanciaTimbre(comparable($0.timbre), comparable(centro)) }.max() ?? 0
        let tonoRadio = buenas.map { semitonos($0.tono, tono) }.max() ?? 0
        guard radio <= radioMax, tonoRadio <= tonoRadioMax else { return nil }   // las frases no se parecen: se leen otra vez
        return Perfil(centro: centro, tono: tono, radio: max(radio, radioMin), tonoRadio: tonoRadio, frases: buenas.count, version: version)
    }

    /// Lo mínimo del radio: con 3 frases muy parecidas el radio sale chico y cualquier día con gripa sería «otra».
    static let radioMin: Float = 1.5
    /// Lo máximo que pueden separarse las 3 frases entre sí. Más que eso, una salió con ruido o la leyó otra persona.
    static let radioMax: Float = 6
    static let tonoRadioMax: Float = 4

    /// Qué tan lejos queda una frase de tu huella, en «radios» (1 = tan lejos como tu frase más distinta).
    static func distancia(_ h: Huella, _ p: Perfil) -> Float {
        distanciaTimbre(comparable(h.timbre), comparable(p.centro)) / max(p.radio, radioMin)
    }

    /// Lo que se compara del timbre: el promedio sin c1 y c2, y la variación completa.
    static func comparable(_ t: [Float]) -> [Float] {
        guard t.count == 2 * coef else { return t }
        return Array(t[quitar..<coef]) + Array(t[coef...])
    }

    /// Semitonos entre dos tonos (0 si falta alguno).
    static func semitonos(_ a: Float, _ b: Float) -> Float {
        guard a > 0, b > 0 else { return 0 }
        return abs(12 * log2(a / b))
    }

    /// El veredicto de una frase. Solo «otra» frena en el Hub, y solo con una diferencia clara.
    static func veredicto(_ h: Huella?, _ p: Perfil?) -> Veredicto {
        guard let p, p.version == version else { return .sinHuella }
        guard let h else { return .poca }
        let d = distancia(h, p)
        let st = h.tono > 0 ? semitonos(h.tono, p.tono) : 0
        let tonoLejos = h.tono > 0 && st > max(5, p.tonoRadio * 2 + 3)
        let tonoCerca = h.tono > 0 && st <= max(3, p.tonoRadio * 1.5 + 1.5)
        if tonoLejos || d > 2.6 { return .otra }
        if tonoCerca && d <= 1.6 { return .tuya }
        return .dudosa
    }

    /// De dos veredictos del mismo turno (todo lo que va y solo lo último que se dijo), el que más cuida.
    static func peor(_ a: Veredicto, _ b: Veredicto) -> Veredicto {
        let orden: [Veredicto] = [.sinHuella, .poca, .tuya, .dudosa, .cortada, .otra]
        return (orden.firstIndex(of: a) ?? 0) >= (orden.firstIndex(of: b) ?? 0) ? a : b
    }

    // MARK: - De qué turno es cada veredicto

    /// Cada tramo de voz (hasta una pausa) lleva su número y su veredicto. Cuando llega escrito un turno, se sabe qué tramos son
    /// suyos: así lo que pidió una voz nunca vale por el veredicto de otra (las notas de una reunión pedidas en una llamada).
    struct Tramos {
        /// `nuevos`: los tramos que empezaron desde el turno anterior. `previos`: los que ya habían empezado y seguían sin veredicto.
        struct Turno: Equatable { var nuevos: [Int]; var previos: [Int] }
        private(set) var ultimo = 0
        private var visto = 0
        private var veredictos: [Int: Veredicto] = [:]
        init() {}

        mutating func abrir(_ n: Int) { ultimo = max(ultimo, n) }
        /// Un tramo puede juzgarse dos veces (empezó encima de Alma y siguió claro): vale el último.
        mutating func juzgar(_ n: Int, _ v: Veredicto) {
            veredictos[n] = v
            veredictos = veredictos.filter { $0.key > ultimo - 200 }
        }
        /// Llegó escrito un turno: sus tramos. El siguiente empieza donde termina este.
        mutating func turno() -> Turno {
            let nuevos = visto < ultimo ? Array((visto + 1)...ultimo) : []
            let t = Turno(nuevos: nuevos, previos: sinJuzgar)
            sinJuzgar = (sinJuzgar + nuevos).filter { veredictos[$0] == nil }
            visto = ultimo
            return t
        }
        private var sinJuzgar: [Int] = []
        /// nil: ese tramo todavía no tiene veredicto.
        func de(_ l: [Int]) -> [Veredicto?] { l.map { veredictos[$0] } }
        /// Otra llamada u otra huella: lo de antes no cuenta.
        mutating func limpiar() { veredictos = [:]; sinJuzgar = []; visto = ultimo }
    }

    /// Lo que se le manda al Hub (sin la huella: solo el veredicto y dos números redondeados).
    static func paraHub(_ v: Veredicto, _ h: Huella?, _ p: Perfil?) -> [String: Any] {
        var r: [String: Any] = ["estado": v.rawValue]
        if let h, let p {
            r["distancia"] = (Double(distancia(h, p)) * 100).rounded() / 100
            if h.tono > 0 { r["semitonos"] = (Double(semitonos(h.tono, p.tono)) * 10).rounded() / 10 }
            r["segundos"] = (h.segundos * 10).rounded() / 10
        }
        return r
    }

    /// ¿Se manda este veredicto al Hub? Si cambió, o si el último ya tiene más de `refresco` segundos.
    static let refresco: TimeInterval = 20
    static func mandar(_ v: Veredicto, ultimo: Veredicto?, hace: TimeInterval) -> Bool {
        guard v != .sinHuella else { return false }   // sin huella el Hub no frena nada: no hace falta avisar
        if v == .cortada, ultimo == .otra, hace < 60 { return false }   // «otra» manda: no se cambia por una frase cortada
        return v != ultimo || hace >= refresco
    }

    /// El texto de cada veredicto para el registro y la pantalla.
    static func texto(_ v: Veredicto) -> String {
        switch v {
        case .tuya: return "Es tu voz"
        case .dudosa: return "No estoy segura de que sea tu voz"
        case .otra: return "No es tu voz"
        case .poca: return "Muy poca voz para saber"
        case .cortada: return "Se oyó cortado"
        case .sinHuella: return "Todavía no tengo tu huella de voz"
        }
    }

    /// Las frases que Juan lee para la huella (largas, con vocales variadas y sin datos de nadie).
    static let frases = [
        "Alma, hoy quiero revisar las llegadas de la semana y los mensajes que quedaron pendientes.",
        "Por favor, avísale al equipo que mañana temprano pasamos a ver el apartamento nuevo.",
        "Los lunes empiezo con un café, leo el resumen del día y después decido qué sigue.",
    ]

    // MARK: - Las piezas de adentro (públicas para las pruebas)

    static func distanciaTimbre(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return .infinity }
        var s: Float = 0
        for i in 0..<a.count { let d = a[i] - b[i]; s += d * d }
        return sqrt(s)
    }

    static func mediana(_ v: [Float]) -> Float {
        guard !v.isEmpty else { return 0 }
        let o = v.sorted()
        return o.count % 2 == 1 ? o[o.count / 2] : (o[o.count / 2 - 1] + o[o.count / 2]) / 2
    }

    /// FFT radix 2 en su lugar (re.count potencia de 2).
    static func fft(_ re: inout [Float], _ im: inout [Float]) {
        let n = re.count
        guard n > 1, n & (n - 1) == 0, im.count == n else { return }
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j |= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var largo = 2
        while largo <= n {
            let ang = -2 * Double.pi / Double(largo)
            let wr = Float(cos(ang)), wi = Float(sin(ang))
            var i = 0
            while i < n {
                var cr: Float = 1, ci: Float = 0
                for k in 0..<(largo / 2) {
                    let a = i + k, b = i + k + largo / 2
                    let tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr
                    re[b] = re[a] - tr; im[b] = im[a] - ti
                    re[a] += tr; im[a] += ti
                    let nr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr; cr = nr
                }
                i += largo
            }
            largo <<= 1
        }
    }

    static let banco = bancoMel()
    static let ventanaHamming: [Float] = (0..<marco).map { Float(0.54 - 0.46 * cos(2 * Double.pi * Double($0) / Double(marco - 1))) }
    static let tablaDCT: [[Float]] = (1...coef).map { k in
        (0..<bandas).map { i in Float(cos(Double.pi * Double(k) * (Double(i) + 0.5) / Double(bandas)) * sqrt(2 / Double(bandas))) }
    }

    /// Filtros triangulares en escala mel de 100 a 4000 Hz: por cada banda, (bin, peso).
    static func bancoMel() -> [[(Int, Float)]] {
        func mel(_ f: Double) -> Double { 2595 * log10(1 + f / 700) }
        func inv(_ m: Double) -> Double { 700 * (pow(10, m / 2595) - 1) }
        let lo = mel(100), hi = mel(4000)
        let puntos = (0...(bandas + 1)).map { inv(lo + (hi - lo) * Double($0) / Double(bandas + 1)) }
        let bin = puntos.map { $0 * Double(nfft) / hz }
        return (1...bandas).map { m in
            var f: [(Int, Float)] = []
            let a = bin[m - 1], c = bin[m], b = bin[m + 1]
            let desde = max(0, Int(a.rounded(.up))), hasta = min(nfft / 2, Int(b.rounded(.down)))
            guard desde <= hasta else { return f }
            for k in desde...hasta {
                let x = Double(k)
                let w = x <= c ? (x - a) / max(c - a, 1e-9) : (b - x) / max(b - c, 1e-9)
                if w > 0 { f.append((k, Float(w))) }
            }
            return f
        }
    }

    /// DCT tipo II de las bandas → c1…c12.
    static func dct(_ v: [Float]) -> [Float] {
        guard v.count == bandas else { return [Float](repeating: 0, count: coef) }
        return tablaDCT.map { fila in
            var s: Float = 0
            for i in 0..<bandas { s += v[i] * fila[i] }
            return s
        }
    }
}
