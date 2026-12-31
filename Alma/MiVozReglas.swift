import Foundation

// Mi voz (Juan, 30-dic-2026: «Quisiera hacer un primer recording para clonar mi voz… un archivo específico de mi voz que voy a
// ir entrenando constantemente»). Este es el primer paso: la primera grabación guiada. Se mide el silencio del cuarto, se leen
// 5 frases y cada toma recibe su semáforo (verde · amarillo · rojo) con qué corregir. Las que sirven entran al Archivo de voz.
//
// El Archivo de voz vive solo en este aparato (MiVoz.swift): ni la voz ni lo que se dijo salen al Hub, al registro ni a ningún
// otro lado. Lo cuida el paso «Probar Mi voz» de testflight.yml.
//
// Los umbrales son los mismos del Mini estudio del Hub (js/estudio-calidad.js, UMBRAL): una toma buena es la misma aquí y allá.
// Aquí, la lógica pura (sin iOS; se prueba sola en Pruebas/MiVoz con señales sintéticas).
enum MiVozReglas {

    // MARK: - Umbrales (dBFS: 0 es el máximo digital; todo lo demás es negativo)

    enum Umbral {
        static let recorte: Float = 0.989     // |x| ≥ −0,1 dBFS: el convertidor ya no da más
        static let recorteSeguidas = 3        // 3 muestras seguidas ahí = recorte de verdad (una sola puede ser un pico limpio)
        static let picoAlto = -1.0            // pico sobre −1 dBFS: no recortó, pero casi
        static let picoBajo = -18.0           // bajo pero usable (se sube después, con algo más de ruido)
        static let picoMuyBajo = -26.0        // tan bajo que el ruido del micrófono pesa: se repite más cerca
        static let snrBien = 35.0             // dB entre la voz y el ruido: 35 o más es limpio para afinar una voz
        static let snrMal = 25.0              // bajo 25 el modelo aprende el ruido del cuarto
        static let salaBien = -60.0           // ruido del cuarto (RMS): −60 o menos, cuarto bueno
        static let salaMal = -50.0            // sobre −50 se oye: apagar ventilador, refri, cerrar ventana
        static let inicioMin = 0.25           // s de silencio antes de hablar (si no, la primera sílaba se corta)
        static let finMin = 0.3               // s de silencio después de la última palabra
        static let silencioLargo = 5.0        // s sin voz en medio de una toma
        static let vozMin = 0.6               // s de voz: menos es que no se dijo nada
        static let cortaRoja = 0.45           // la voz dura menos del 45 % de lo esperado: faltó texto
        static let cortaAmarilla = 0.65
        static let largaVeces = 2.2           // más del doble (+3 s) de lo esperado: probablemente se repitió algo
        static let dc = 0.02                  // desbalance de corriente continua (cable o adaptador)
        static let ruidoNuevo = 10.0          // el piso de ruido de la toma sube 10 dB sobre el del cuarto: entró un ruido
    }

    /// El análisis va en ventanas de 20 ms.
    static let ventana = 0.02
    /// Segundos del silencio del cuarto.
    static let salaSegundos: Double = 10
    /// Lo más que dura una toma: pasado esto, se para sola.
    static let maxToma: Double = 30
    /// Callado este rato después de hablar, la toma se para sola.
    static let silencioFin: Double = 1.4
    /// Al empezar a grabar se espera este rato antes de decir «Lee ahora» (así no se corta la primera sílaba).
    static let esperaInicio: Double = 0.6
    /// Lo más que guarda el Archivo de voz (las tomas las borra su dueño; no vencen solas).
    static let topeTomas = 200
    /// El guion de la primera grabación.
    static let guionPrimera = "primera"

    // MARK: - El semáforo

    enum Semaforo: String, Codable, Comparable {
        case rojo, amarillo, verde
        private var orden: Int {
            switch self {
            case .rojo: return 0
            case .amarillo: return 1
            case .verde: return 2
            }
        }
        static func < (a: Semaforo, b: Semaforo) -> Bool { a.orden < b.orden }
    }

    struct Problema: Equatable {
        var nivel: Semaforo
        var clave: String
        var texto: String
        var arreglo: String
    }

    /// Lo que se midió (dB en dBFS, tiempos en segundos).
    struct Medidas: Equatable {
        var pico = -200.0, rms = -200.0, ruido = -200.0, vozDb = -200.0, snr = 0.0
        var voz = 0.0, inicio = 0.0, fin = 0.0, habla = 0.0, silencioMax = 0.0, dur = 0.0
        var recortes = 0
        var dc = 0.0
    }

    struct Revision: Equatable {
        var estado: Semaforo
        var problemas: [Problema]
        var m: Medidas
    }

    static func estadoDe(_ ps: [Problema]) -> Semaforo {
        if ps.contains(where: { $0.nivel == .rojo }) { return .rojo }
        return ps.contains(where: { $0.nivel == .amarillo }) ? .amarillo : .verde
    }

    /// El semáforo en palabras (también para quien no ve el color).
    static func titulo(_ e: Semaforo) -> String {
        switch e {
        case .verde: return "Verde · sirve"
        case .amarillo: return "Amarillo · sirve, se puede mejorar"
        case .rojo: return "Rojo · hay que repetirla"
        }
    }

    // MARK: - Medir

    static func db(_ x: Double) -> Double { x > 1e-10 ? 20 * log10(x) : -200 }

    /// Un número para leer: coma decimal, el menos largo y sin «,0».
    static func num(_ x: Double, _ d: Int = 1) -> String {
        var t = String(format: "%.\(d)f", x)
        if d > 0, t.hasSuffix("0"), t.contains(".") {
            while t.hasSuffix("0") { t.removeLast() }
            if t.hasSuffix(".") { t.removeLast() }
        }
        if t == "-0" { t = "0" }
        return t.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: ".", with: ",")
    }

    struct Medida {
        var ventanas: [Double]   // el RMS de cada ventana de 20 ms, en dB
        var pico: Double
        var rms: Double
        var recortes: Int
        var dc: Double
        var dur: Double
    }

    /// Ventanas de 20 ms: su RMS en dB. Y de paso pico, recortes y DC de toda la señal (mono, de −1 a 1).
    static func medir(_ x: [Float], hz: Double) -> Medida {
        let n = x.count, w = hz.isFinite && hz > 0 ? max(1, Int((hz * ventana).rounded())) : 1
        var ventanas: [Double] = []
        ventanas.reserveCapacity(n / w + 1)
        var pico: Float = 0
        var recortes = 0, seguidas = 0
        var suma = 0.0, suma2 = 0.0
        var i = 0
        while i < n {
            let fin = min(n, i + w)
            var s2 = 0.0
            for j in i..<fin {
                let v = x[j], a = abs(v)
                if a > pico { pico = a }
                if a >= Umbral.recorte {
                    seguidas += 1
                    if seguidas == Umbral.recorteSeguidas { recortes += 1 }
                } else { seguidas = 0 }
                let d = Double(v)
                s2 += d * d; suma += d
            }
            suma2 += s2
            ventanas.append(db((s2 / Double(fin - i)).squareRoot()))
            i += w
        }
        return Medida(ventanas: ventanas, pico: db(Double(pico)), rms: db((suma2 / Double(max(1, n))).squareRoot()),
                      recortes: recortes, dc: n > 0 ? suma / Double(n) : 0, dur: hz > 0 ? Double(n) / hz : 0)
    }

    static func percentil(_ lista: [Double], _ p: Double) -> Double {
        guard !lista.isEmpty else { return -200 }
        let c = lista.sorted()
        return c[min(c.count - 1, max(0, Int((p * Double(c.count - 1)).rounded(.down))))]
    }

    /// ¿Dónde hay voz? Una ventana es voz si pasa el piso de ruido por 12 dB (y −55 dBFS); se rellenan huecos de 150 ms.
    static func marcasDeVoz(_ ventanas: [Double], piso: Double) -> [Bool] {
        let umbral = max(piso + 12, -55)
        var marca = ventanas.map { $0 > umbral }
        let hueco = Int((0.15 / ventana).rounded())
        var ult = -1
        for i in 0..<marca.count where marca[i] {
            if ult >= 0, i - ult > 1, i - ult <= hueco + 1 {
                for k in (ult + 1)..<i { marca[k] = true }
            }
            ult = i
        }
        return marca
    }

    private static func nivelProblemas(_ m: Medidas, _ ps: inout [Problema]) {
        if m.recortes > 0 {
            ps.append(Problema(nivel: .rojo, clave: "recorte",
                               texto: "Se saturó: la voz llegó al tope \(m.recortes) \(m.recortes == 1 ? "vez" : "veces").",
                               arreglo: "Aléjate un poco del micrófono o habla un poco más suave, y repítela."))
        } else if m.pico > Umbral.picoAlto {
            ps.append(Problema(nivel: .amarillo, clave: "casi", texto: "Muy cerca del tope (pico \(num(m.pico)) dBFS).",
                               arreglo: "Aléjate un poquito del micrófono en la próxima."))
        }
        if m.pico < Umbral.picoMuyBajo {
            ps.append(Problema(nivel: .rojo, clave: "bajo", texto: "Muy bajo (pico \(num(m.pico)) dBFS).",
                               arreglo: "Acércate al micrófono, a unos 20 cm, o habla con más fuerza, y repítela."))
        } else if m.pico < Umbral.picoBajo {
            ps.append(Problema(nivel: .amarillo, clave: "bajo", texto: "Un poco bajo (pico \(num(m.pico)) dBFS; lo ideal es entre −12 y −6).",
                               arreglo: "Acércate un poco al micrófono en la próxima."))
        }
    }

    // MARK: - El tono de sala (el silencio del cuarto)

    /// El tono de sala: los 10 s de silencio del cuarto, para medir su ruido de fondo.
    static func analizarSala(_ x: [Float], hz: Double) -> Revision {
        let md = medir(x, hz: hz)
        var ps: [Problema] = []
        let ruido = percentil(md.ventanas, 0.5)
        let alto = Double(md.ventanas.filter { $0 > ruido + 15 }.count) * ventana
        var m = Medidas()
        m.pico = md.pico; m.rms = md.rms; m.ruido = ruido; m.dur = md.dur; m.recortes = md.recortes; m.dc = md.dc
        if md.dur < 8 {
            ps.append(Problema(nivel: .rojo, clave: "corta", texto: "El silencio duró \(num(md.dur)) s; hacen falta 10.",
                               arreglo: "Mídelo otra vez y espera a que termine la cuenta."))
        }
        if ruido > Umbral.salaMal {
            ps.append(Problema(nivel: .rojo, clave: "ruido", texto: "El cuarto tiene mucho ruido de fondo (\(num(ruido)) dBFS).",
                               arreglo: "Apaga el ventilador, el aire o la tele; cierra la ventana; o prueba otro cuarto con cosas blandas."))
        } else if ruido > Umbral.salaBien {
            ps.append(Problema(nivel: .amarillo, clave: "ruido", texto: "Se oye un poco de ruido de fondo (\(num(ruido)) dBFS; lo ideal es −60 o menos).",
                               arreglo: "Si puedes, apaga lo que zumba. Si no, sirve, pero cuida que no aumente."))
        }
        if alto > 0.3 {
            ps.append(Problema(nivel: .amarillo, clave: "golpe", texto: "Hubo un ruido durante el silencio (un movimiento, un carro, un golpe).",
                               arreglo: "Deja el aparato quieto, no te muevas y mídelo otra vez."))
        }
        if md.recortes > 0 || md.pico > -10 {
            ps.append(Problema(nivel: .amarillo, clave: "voz", texto: "Se oyó algo fuerte durante el silencio.",
                               arreglo: "Mídelo otra vez, sin hablar ni moverte."))
        }
        return Revision(estado: estadoDe(ps), problemas: ps, m: m)
    }

    // MARK: - Una toma

    /// Una toma. `ruidoSala`: el ruido del silencio del cuarto (dBFS). `esperado`: los segundos que debería durar la lectura.
    static func analizarToma(_ x: [Float], hz: Double, ruidoSala: Double? = nil, esperado: Double = 0) -> Revision {
        let md = medir(x, hz: hz)
        var ps: [Problema] = []
        // El ruido se mide en la propia toma (sus ventanas más bajas: el silencio del inicio, del final y de las pausas); el
        // del cuarto solo sirve para notar un ruido que entró después.
        let piso = percentil(md.ventanas, 0.05)
        let marca = marcasDeVoz(md.ventanas, piso: piso)
        let primera = marca.firstIndex(of: true) ?? -1, ultima = marca.lastIndex(of: true) ?? -1
        var pot = 0.0
        var nv = 0, silMax = 0, sil = 0
        for i in 0..<marca.count {
            if marca[i] {
                pot += pow(10, md.ventanas[i] / 10); nv += 1
                if sil > silMax { silMax = sil }
                sil = 0
            } else if primera >= 0, i > primera { sil += 1 }
        }
        var m = Medidas()
        m.pico = md.pico; m.rms = md.rms; m.dur = md.dur; m.recortes = md.recortes; m.dc = md.dc
        m.ruido = piso
        m.vozDb = nv > 0 ? 10 * log10(pot / Double(nv)) : -200
        m.snr = m.vozDb - max(piso, -120)
        m.voz = Double(nv) * ventana
        m.inicio = primera < 0 ? md.dur : Double(primera) * ventana
        m.fin = ultima < 0 ? 0 : md.dur - Double(ultima + 1) * ventana
        m.habla = primera < 0 ? 0 : Double(ultima - primera + 1) * ventana
        m.silencioMax = Double(silMax) * ventana
        if m.voz < Umbral.vozMin {
            ps.append(Problema(nivel: .rojo, clave: "sinvoz", texto: "No escuché voz en la toma.",
                               arreglo: "Lee la frase en voz alta, cerca del micrófono, y repítela."))
            return Revision(estado: .rojo, problemas: ps, m: m)
        }
        nivelProblemas(m, &ps)
        if m.snr < Umbral.snrMal {
            ps.append(Problema(nivel: .rojo, clave: "snr", texto: "Mucho ruido junto a la voz (la voz pasa al ruido por \(num(m.snr, 0)) dB).",
                               arreglo: "Busca qué hace ruido (ventilador, calle, tele), acércate al micrófono y repítela."))
        } else if m.snr < Umbral.snrBien {
            ps.append(Problema(nivel: .amarillo, clave: "snr", texto: "Algo de ruido de fondo (la voz pasa al ruido por \(num(m.snr, 0)) dB; lo ideal es 35 o más).",
                               arreglo: "Sirve, pero si puedes, quita el ruido antes de seguir."))
        }
        if let sala = ruidoSala, sala.isFinite, piso > sala + Umbral.ruidoNuevo {
            ps.append(Problema(nivel: .amarillo, clave: "ruidonuevo", texto: "Entró un ruido que no estaba en el tono de sala.",
                               arreglo: "Si pasó un carro, ladró un perro o rozaste el aparato, repítela."))
        }
        if m.inicio < Umbral.inicioMin {
            ps.append(Problema(nivel: .amarillo, clave: "inicio", texto: "Empezaste a hablar muy pronto: se pudo cortar la primera sílaba.",
                               arreglo: "Espera a que diga «Lee ahora»."))
        }
        if m.fin < Umbral.finMin {
            ps.append(Problema(nivel: .amarillo, clave: "fin", texto: "Paraste muy pronto: se pudo cortar la última palabra.",
                               arreglo: "Al terminar, quédate un segundo en silencio; la toma se para sola."))
        }
        if m.silencioMax > Umbral.silencioLargo {
            ps.append(Problema(nivel: .amarillo, clave: "hueco", texto: "Hubo un silencio de \(num(m.silencioMax, 0)) s en medio.",
                               arreglo: "Si te perdiste, repítela de corrido."))
        }
        if abs(m.dc) > Umbral.dc {
            ps.append(Problema(nivel: .amarillo, clave: "dc", texto: "La señal viene desbalanceada.",
                               arreglo: "Si usas un micrófono aparte, revisa su cable o su adaptador."))
        }
        if esperado > 0 {
            if m.habla < esperado * Umbral.cortaRoja {
                ps.append(Problema(nivel: .rojo, clave: "corta", texto: "Toma demasiado corta (\(num(m.habla)) s de unos \(num(esperado, 0))): parece que faltó texto.",
                                   arreglo: "Lee la frase completa y repítela."))
            } else if m.habla < esperado * Umbral.cortaAmarilla {
                ps.append(Problema(nivel: .amarillo, clave: "corta", texto: "Más corta de lo esperado: ¿leíste muy rápido o saltaste algo?",
                                   arreglo: "Si fue rápido, prueba más despacio, a tu ritmo de siempre."))
            } else if m.habla > esperado * Umbral.largaVeces + 3 {
                ps.append(Problema(nivel: .amarillo, clave: "larga", texto: "Mucho más larga de lo esperado: ¿se repitió algo?",
                                   arreglo: "Si repetiste una parte, repítela de corrido."))
            }
        }
        return Revision(estado: estadoDe(ps), problemas: ps, m: m)
    }

    /// Zona del medidor en vivo para un pico en dBFS: rojo (≥ −3), amarillo (−6…−3 o bajo −18), verde (−18…−6).
    static func zona(_ picoDb: Double) -> Semaforo {
        if picoDb >= -3 { return .rojo }
        if picoDb > -6 { return .amarillo }
        return picoDb >= Umbral.picoBajo ? .verde : .amarillo
    }

    /// El nivel en vivo, en palabras (para quien no ve el color de la barra).
    static func textoNivel(_ picoDb: Double) -> String {
        if picoDb < -45 { return "Silencio." }
        if picoDb >= -3 { return "Muy fuerte: aléjate un poco." }
        if picoDb > -6 { return "Un poco fuerte." }
        if picoDb >= Umbral.picoBajo { return "Buen nivel." }
        return "Un poco bajo: acércate al micrófono."
    }

    /// Cuánto llenar la barra del medidor (0 a 1) para un pico en dBFS: de −60 a 0.
    static func barra(_ picoDb: Double) -> Double { min(1, max(0, (picoDb + 60) / 60)) }

    // MARK: - La toma se para sola

    /// Lleva la cuenta de una toma mientras se graba: cuándo decir «Lee ahora» y cuándo parar sola (después de la voz, 1,4 s
    /// callado; o al llegar al tope). Una pausa corta entre palabras no la para.
    struct ParaSola {
        /// Sobre esto (dB), un trozo es voz: 15 dB sobre el ruido del cuarto y nunca menos de −50.
        let umbral: Double
        private(set) var voz = 0.0, callado = 0.0, total = 0.0

        init(ruidoSala: Double?) {
            let sala = ruidoSala.flatMap { $0.isFinite ? $0 : nil } ?? -70
            umbral = max(sala + 15, -50)
        }

        var puedeLeer: Bool { total >= MiVozReglas.esperaInicio }

        /// Suma un trozo (`db`: su RMS; `dt`: lo que dura). true: la toma se para ahora.
        mutating func sumar(db: Double, dt: Double) -> Bool {
            total += dt
            if db > umbral { voz += dt; callado = 0 } else if voz > 0 { callado += dt }
            return total >= MiVozReglas.maxToma || (voz >= Umbral.vozMin && callado >= MiVozReglas.silencioFin)
        }
    }

    // MARK: - El guion de la primera grabación

    /// Las 5 frases: neutras, sin datos de nadie, con sonidos variados (una pregunta y una exclamación para la entonación).
    static let frases = [
        "El sol de la mañana entra despacio por la ventana y calienta la mesa de madera.",
        "¿Quieres que caminemos hasta el parque antes de que empiece a llover?",
        "Guardé las llaves, el paraguas y un libro pequeño en la mochila azul.",
        "¡Qué alegría volver a verte después de tanto tiempo!",
        "Cuando cae la tarde, el viento mueve las hojas y todo queda en calma.",
    ]

    /// Los segundos que debería durar leer una frase a ritmo tranquilo (unas 14 letras por segundo).
    static func esperado(_ frase: String) -> Double { max(2, Double(frase.count) / 14) }

    // MARK: - El Archivo de voz

    /// Una toma guardada. Del audio solo queda el nombre de su archivo (`id`.wav); lo que se dijo no se guarda: el guion es fijo.
    struct Toma: Codable, Equatable {
        var id: String        // un UUID; el archivo es id + ".wav"
        var guion: String
        var frase: Int
        var cuando: Date
        var estado: Semaforo
        var voz: Double       // segundos de voz (sin silencios)
        var dur: Double       // segundos del archivo
        var hz: Int
        var pico: Double
        var snr: Double

        var archivo: String { id + ".wav" }
    }

    /// La última medida del silencio del cuarto.
    struct Sala: Codable, Equatable {
        var ruido: Double
        var estado: Semaforo
        var cuando: Date
    }

    struct Archivo: Codable, Equatable {
        var version = 1
        var sala: Sala?
        var tomas: [Toma] = []
    }

    /// ¿Esta toma entra al Archivo de voz? Verde y amarillo sirven; rojo nunca.
    static func entra(_ e: Semaforo) -> Bool { e != .rojo }

    /// El nombre de un archivo sale solo de un UUID (letras de la a a la f, números y guiones): nunca una ruta.
    static func idValido(_ id: String) -> Bool {
        id.count == 36 && id.unicodeScalars.allSatisfy { s in
            switch s.value {
            case 48...57, 65...70, 97...102, 45: return true   // 0-9, A-F, a-f y el guion
            default: return false
            }
        }
    }

    enum Guardado: Equatable {
        case nueva                 // entró
        case reemplaza(String)     // entró en lugar de la anterior de esa frase (su id, para borrar su audio)
        case quedaAnterior         // la anterior de esa frase salió mejor: se queda esa
        case noEntra               // rojo: no se guarda
        case lleno                 // el archivo llegó a su tope

        /// ¿La toma quedó en el archivo?
        var entro: Bool {
            switch self {
            case .nueva, .reemplaza: return true
            case .quedaAnterior, .noEntra, .lleno: return false
            }
        }
        /// El id de la toma a la que reemplazó (para borrar su audio).
        var anterior: String? {
            if case .reemplaza(let id) = self { return id }
            return nil
        }
    }

    /// Lo que se le dice a Juan de la toma que acaba de grabar. nil: servía, pero no se pudo escribir en el aparato.
    static func textoGuardado(_ g: Guardado?) -> String {
        guard let g else { return "No pude guardarla en este aparato. Revisa que quede espacio y repítela." }
        switch g {
        case .nueva: return "Guardada en tu Archivo de voz."
        case .reemplaza: return "Guardada en tu Archivo de voz, en lugar de la anterior de esta frase."
        case .quedaAnterior: return "No la guardé: la anterior de esta frase salió mejor y se queda esa."
        case .noEntra: return "No se guardó. Corrige eso y repítela."
        case .lleno: return "No la guardé: tu Archivo de voz está lleno. Borra tomas para hacer lugar."
        }
    }

    /// Pone una toma en el archivo. Cada frase de un guion tiene una sola toma: la mejor; con el mismo semáforo, la más nueva.
    static func poner(_ t: Toma, en a: inout Archivo) -> Guardado {
        guard entra(t.estado), idValido(t.id) else { return .noEntra }
        if let i = a.tomas.firstIndex(where: { $0.guion == t.guion && $0.frase == t.frase }) {
            let vieja = a.tomas[i]
            guard t.estado >= vieja.estado else { return .quedaAnterior }
            a.tomas[i] = t
            return .reemplaza(vieja.id)
        }
        guard a.tomas.count < topeTomas else { return .lleno }
        a.tomas.append(t)
        return .nueva
    }

    /// Quita una toma. true si estaba.
    @discardableResult
    static func quitar(_ id: String, de a: inout Archivo) -> Bool {
        guard let i = a.tomas.firstIndex(where: { $0.id == id }) else { return false }
        a.tomas.remove(at: i)
        return true
    }

    /// Lo que se dice después de borrar una toma. «Listo» solo si el audio ya no está en el aparato y la lista quedó al día.
    static func textoBorrada(audioFuera: Bool, listaAlDia: Bool) -> String {
        if !audioFuera { return "No pude borrar esa toma: sigue en este aparato. Prueba otra vez." }
        if !listaAlDia { return "Borré el audio de esa toma, pero no pude guardar la lista. Cierra Mi voz y ábrela otra vez." }
        return "Listo: borré esa toma de este aparato."
    }

    /// Lo que se dice después de borrar todo el Archivo de voz. «Listo» solo si la carpeta ya no está en el aparato.
    static func textoBorradoTodo(_ fuera: Bool) -> String {
        fuera ? "Listo: borré tu Archivo de voz de este aparato." : "No pude borrar tu Archivo de voz: sigue en este aparato. Prueba otra vez."
    }

    /// Segundos limpios: la voz de las tomas en verde.
    static func segundosLimpios(_ a: Archivo) -> Double { a.tomas.filter { $0.estado == .verde }.reduce(0) { $0 + $1.voz } }
    /// La voz de las tomas en amarillo: sirven, pero se pueden mejorar.
    static func segundosPorMejorar(_ a: Archivo) -> Double { a.tomas.filter { $0.estado == .amarillo }.reduce(0) { $0 + $1.voz } }

    /// La toma guardada de una frase.
    static func toma(_ a: Archivo, guion: String, frase: Int) -> Toma? { a.tomas.first { $0.guion == guion && $0.frase == frase } }

    /// Cuántas frases del guion ya tienen su toma.
    static func hechas(_ a: Archivo, guion: String, de total: Int) -> Int {
        (0..<total).filter { toma(a, guion: guion, frase: $0) != nil }.count
    }

    /// La primera frase del guion que todavía no tiene toma (nil: están todas).
    static func siguiente(_ a: Archivo, guion: String, de total: Int) -> Int? {
        (0..<total).first { toma(a, guion: guion, frase: $0) == nil }
    }

    /// Al abrir: el índice y la carpeta tienen que decir lo mismo. Una toma sin su audio (o con un nombre que no es un UUID) sale
    /// del índice; un audio que no está en el índice sobra y se borra (`sobran`: nombres de archivo).
    static func conciliar(_ a: Archivo, archivos: Set<String>) -> (archivo: Archivo, sobran: [String]) {
        var r = a
        r.tomas = a.tomas.filter { idValido($0.id) && archivos.contains($0.archivo) }
        let buenos = Set(r.tomas.map(\.archivo))
        return (r, archivos.filter { $0.hasSuffix(".wav") && !buenos.contains($0) }.sorted())
    }

    /// Segundos para leer: «42 s» o «1 min 5 s».
    static func textoSegundos(_ s: Double) -> String {
        let n = Int(s.rounded())
        return n < 60 ? "\(n) s" : "\(n / 60) min \(n % 60) s"
    }

    /// Lo que lleva el archivo, en una línea.
    static func resumen(_ a: Archivo) -> String {
        guard !a.tomas.isEmpty else { return "Tu Archivo de voz está vacío." }
        let limpios = segundosLimpios(a), mejorar = segundosPorMejorar(a)
        var t = "\(textoSegundos(limpios)) limpios guardados"
        if mejorar >= 0.5 { t += " · \(textoSegundos(mejorar)) que sirven, pero se pueden mejorar" }
        return t
    }

    /// Una toma del archivo, en una línea: «Frase 2 · Verde · sirve · 4 s».
    static func linea(_ t: Toma) -> String {
        "Frase \(t.frase + 1) · \(titulo(t.estado)) · \(textoSegundos(t.voz))"
    }

    // MARK: - El audio que se guarda

    /// WAV PCM mono de 24 bit: lo que se guarda, sin compresión ni efectos.
    static func wav24(_ x: [Float], hz: Int) -> Data {
        let n = x.count, datos = n * 3
        var b = [UInt8](repeating: 0, count: 44 + datos)
        func txt(_ p: Int, _ s: String) { for (i, c) in s.utf8.enumerated() { b[p + i] = c } }
        func u32(_ p: Int, _ v: Int) {
            let u = UInt32(truncatingIfNeeded: v)
            b[p] = UInt8(u & 0xFF); b[p + 1] = UInt8((u >> 8) & 0xFF); b[p + 2] = UInt8((u >> 16) & 0xFF); b[p + 3] = UInt8((u >> 24) & 0xFF)
        }
        func u16(_ p: Int, _ v: Int) { b[p] = UInt8(v & 0xFF); b[p + 1] = UInt8((v >> 8) & 0xFF) }
        txt(0, "RIFF"); u32(4, 36 + datos); txt(8, "WAVE"); txt(12, "fmt ")
        u32(16, 16); u16(20, 1); u16(22, 1); u32(24, hz); u32(28, hz * 3); u16(32, 3); u16(34, 24)
        txt(36, "data"); u32(40, datos)
        var p = 44
        for s0 in x {
            let s = s0.isFinite ? Double(max(-1, min(1, s0))) : 0
            var e = Int((s < 0 ? s * 8388608 : s * 8388607).rounded())
            if e < 0 { e += 16777216 }
            b[p] = UInt8(e & 0xFF); b[p + 1] = UInt8((e >> 8) & 0xFF); b[p + 2] = UInt8((e >> 16) & 0xFF)
            p += 3
        }
        return Data(b)
    }
}
