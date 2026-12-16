import Foundation

/// Moments v3, T2: el **Obturador de goma** (Juan, 16-dic-2026: «El botón de Moments / obturador debe mejorar: sentirse
/// analógico, casi de goma, similar al que tenemos para los loops en Music Studio, con háptica, todo conectado. Si el usuario
/// mantiene presionado, graba mientras esté presionado; si suelta, para; máximo cinco segundos. La instrucción: «pulsa y mantén
/// presionado».»). Lógica pura, sin iOS: se prueba sola en Pruebas/Obturador (testflight.yml, «Probar el obturador de Moments»).
/// La usan ObturadorMoment.swift (la vista, el dedo y la háptica) y CamaraEnVivo.swift (grabar, parar y el volumen).
///   · Apretar empieza a grabar al instante (así el Moment no pierde lo que pasó al apretar). Soltar para. A los 5 s para solo.
///     Un toque corto (menos de 0,35 s) no queda: la toma se tira y se ve «Pulsa y mantén presionado».
///   · **Marcador del Moment** (Juan eligió A el 16-dic-2026, Pregunta 1): mientras graba, apretar más fuerte deja una marca y la
///     revisión abre centrada en ella. Los iPhone desde 2019 no sienten la fuerza (sin 3D Touch): se mide el dedo que se
///     aplasta (UITouch.majorRadius sube ≥ 35 % y se sostiene ≥ 80 ms). La fuerza real solo si el aparato la da.
///   · Los botones de volumen hacen lo mismo que el dedo: apretar graba, soltar para. Con el dedo grabando, un volumen marca.
enum ObturadorReglas {

    // MARK: - Mantener para grabar

    /// Lo más que dura un Moment (el anillo se llena en este tiempo).
    static let maximo = MomentsReglas.segundos
    /// Menos que esto es un toque corto: no queda Moment, solo la instrucción (como la cámara del iPhone).
    static let toqueCorto = 0.35
    /// Lo que se ve tras un toque corto.
    static let pulsaYManten = "Pulsa y mantén presionado"
    /// Cuánto se ve esa instrucción.
    static let pulsaYMantenDura = 1.8

    enum Fase: Equatable {
        /// Nadie aprieta.
        case suelto
        /// Apretado y grabando.
        case grabando
        /// Llegó a los 5 s: la cámara ya paró sola (aunque el dedo siga).
        case lleno
    }

    /// La fase con el dedo (o el volumen) `apretado` desde hace `segundos`.
    static func fase(apretado: Bool, segundos: Double) -> Fase {
        guard apretado else { return .suelto }
        return segundos >= maximo ? .lleno : .grabando
    }

    static func esToqueCorto(_ segundos: Double) -> Bool { segundos < toqueCorto }

    /// Lo que queda grabado tras mantener `segundos`: nada si fue un toque corto; si no, hasta 5 s.
    static func grabado(apretadoDurante segundos: Double) -> Double {
        esToqueCorto(segundos) ? 0 : min(maximo, max(0, segundos))
    }

    /// Al soltar: la toma se tira (toque corto) o se revisa.
    enum AlSoltar: Equatable { case tirar, revisar }
    static func alSoltar(_ segundos: Double) -> AlSoltar { esToqueCorto(segundos) ? .tirar : .revisar }

    // MARK: - El marcador: apretar más fuerte

    /// El dedo se aplasta: su ancho sube al menos esto sobre el del primer toque.
    static let subidaAncho = 0.35
    /// Y se sostiene al menos esto (un temblor no marca).
    static let sostener = 0.08
    /// Lo que mide el dedo al tocar sale de sus primeros 0,25 s (lo más ancho mientras se asienta: al caer, el dedo mide menos
    /// de lo que mide quieto, y eso no es apretar más).
    static let ventanaPrimerToque = 0.25
    /// Con fuerza real (iPhone con 3D Touch): la mitad de la fuerza máxima.
    static let fuerzaFuerte = 0.5

    /// ¿Aprieta fuerte en este instante? Con fuerza (fuerzaMax > 0, solo si forceTouchCapability == .available) manda la
    /// fuerza; si no, el ancho del dedo: sube ≥ 35 % sobre `radioInicial` y la subida pasa la tolerancia del sensor
    /// (majorRadiusTolerance: el ancho viene en escalones y un escalón solo no es apretar).
    static func esFuerte(radioInicial: Double, radio: Double, tolerancia: Double, fuerza: Double = 0, fuerzaMax: Double = 0) -> Bool {
        if fuerzaMax > 0 { return fuerza / fuerzaMax >= fuerzaFuerte }
        guard radioInicial > 0 else { return false }
        let subida = radio - radioInicial
        return subida >= radioInicial * subidaAncho && subida > max(0, tolerancia)
    }

    /// ¿Es la presión del marcador? Fuerte y sostenida ≥ 80 ms.
    static func esPresionFuerte(radioInicial: Double, radio: Double, tolerancia: Double, sostenido: Double,
                                fuerza: Double = 0, fuerzaMax: Double = 0) -> Bool {
        esFuerte(radioInicial: radioInicial, radio: radio, tolerancia: tolerancia, fuerza: fuerza, fuerzaMax: fuerzaMax)
            && sostenido >= sostener - 1e-9
    }

    /// Sigue al dedo de un apretón, muestra por muestra (`t` en segundos desde que tocó). `muestra` devuelve true una sola vez
    /// cuando nace un marcador; para otro, el dedo tiene que aflojar primero. Si el dedo se queda quieto (iOS no manda más
    /// muestras), la vista llama a `revisar` a los 80 ms.
    struct Presion: Equatable {
        /// La fuerza máxima del aparato, o 0 si no siente fuerza.
        var fuerzaMax: Double = 0
        private(set) var radioInicial: Double = 0
        private(set) var fuerteDesde: Double?
        private var ahoraFuerte = false
        private var yaMarco = false

        init(fuerzaMax: Double = 0) { self.fuerzaMax = fuerzaMax }

        mutating func muestra(t: Double, radio: Double, tolerancia: Double, fuerza: Double = 0) -> Bool {
            if t <= ObturadorReglas.ventanaPrimerToque {
                radioInicial = max(radioInicial, radio)
                return false
            }
            ahoraFuerte = ObturadorReglas.esFuerte(radioInicial: radioInicial, radio: radio, tolerancia: tolerancia,
                                                   fuerza: fuerza, fuerzaMax: fuerzaMax)
            guard ahoraFuerte else {
                fuerteDesde = nil
                yaMarco = false
                return false
            }
            if fuerteDesde == nil { fuerteDesde = t }
            return revisar(t: t)
        }

        /// Sin muestra nueva: si sigue fuerte desde hace 80 ms, nace el marcador.
        mutating func revisar(t: Double) -> Bool {
            guard ahoraFuerte, !yaMarco, let d = fuerteDesde, t - d >= ObturadorReglas.sostener - 1e-9 else { return false }
            yaMarco = true
            return true
        }
    }

    /// El segundo del marcador dentro de la toma: desde que la cámara de verdad empezó a grabar, dentro de sus 5 s.
    static func marcaEnToma(_ segundos: Double, duracion: Double = maximo) -> Double {
        max(0, min(max(0, duracion), segundos))
    }

    // MARK: - Los botones de volumen

    /// Quién sostiene el Moment que se graba.
    enum Mano: Equatable { case dedo, volumen }

    enum Volumen: Equatable {
        /// Foto y Video: dispara como siempre (en Video, empieza o para).
        case disparar
        /// Moments: empieza a grabar (como apretar el obturador).
        case apretar
        /// Moments: para (como soltar el obturador).
        case soltar
        /// Moments con el dedo grabando: deja el marcador.
        case marcar
        case nada
    }

    /// Juan, 15 y 16-dic-2026: los botones de volumen son el obturador, como en la cámara del iPhone. En Foto y Video disparan
    /// al apretar. En Moments, apretar empieza y soltar para; si el dedo ya está grabando, un volumen marca.
    static func volumen(_ t: MomentsReglas.Tipo, apretado: Bool, grabandoCon: Mano?) -> Volumen {
        guard t == .moments else { return apretado ? .disparar : .nada }
        if apretado {
            switch grabandoCon {
            case nil: return .apretar
            case .dedo?: return .marcar
            case .volumen?: return .nada
            }
        }
        return grabandoCon == .volumen ? .soltar : .nada
    }

    // MARK: - La goma

    /// Al apretar se aplasta ~8 % y al soltar rebota (resorte blando: respuesta y amortiguación de SwiftUI .spring).
    static let aplastado = 0.92
    /// Al marcar se aplasta un poco más, un instante.
    static let aplastadoMarca = 0.86
    static let resorteRespuesta = 0.32
    static let resorteAmortiguacion = 0.45

    /// Lo chico que se ve el obturador.
    static func escala(apretado: Bool, marcando: Bool) -> Double {
        guard apretado else { return 1 }
        return marcando ? aplastadoMarca : aplastado
    }

    // MARK: - La háptica, todo conectado

    /// Un golpecito del latido mientras graba.
    struct Latido: Equatable {
        var t: Double
        var intensidad: Double
        var nitidez: Double
    }

    /// El latido que sube mientras graba: cada vez más seguido (de cada 0,5 s a cada 0,22 s) y más fuerte, hasta los 5 s.
    static func latidos(hasta: Double = maximo) -> [Latido] {
        var r: [Latido] = []
        var t = 0.0
        while t < hasta - 1e-9 {
            let a = max(0, min(1, t / maximo))
            r.append(Latido(t: t, intensidad: 0.35 + 0.55 * a, nitidez: 0.25 + 0.35 * a))
            t += 0.5 - 0.28 * a
        }
        return r
    }

    /// El zumbido de fondo mientras graba (Core Haptics continuo), de 0 a 1 según lo que va.
    static func zumbido(_ segundos: Double) -> Double { 0.12 + 0.3 * max(0, min(1, segundos / maximo)) }

    /// El punto de la cara late mientras graba (opacidad de 0,55 a 1, dos veces por segundo), sin otra animación.
    static func brilloPunto(_ segundos: Double) -> Double { 0.55 + 0.45 * abs(sin(Double.pi * segundos / 0.5)) }

    // MARK: - Lo que dice

    /// La palabra de la cara del obturador.
    static func palabra(grabando: Bool) -> String { grabando ? "SUELTA" : "MANTÉN" }
}
