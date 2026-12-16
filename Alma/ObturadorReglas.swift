import Foundation

/// Moments v3, T2: el **Obturador de goma** (Juan, 16-dic-2026: «El botón de Moments / obturador debe mejorar: sentirse
/// analógico, casi de goma, similar al que tenemos para los loops en Music Studio, con háptica, todo conectado. Si el usuario
/// mantiene presionado, graba mientras esté presionado; si suelta, para; máximo cinco segundos. La instrucción: «pulsa y mantén
/// presionado».»). Lógica pura, sin iOS: se prueba sola en Pruebas/Obturador (testflight.yml, «Probar el obturador de Moments»).
/// La usan ObturadorMoment.swift (la vista, el dedo y la háptica) y CamaraEnVivo.swift (grabar, parar y el volumen).
///   · Apretar empieza a grabar al instante (así el Moment no pierde lo que pasó al apretar). Soltar para. A los 5 s para solo.
///     Menos de la presión mínima (`minimo`, 1 s) no queda: la toma se tira y se ve «Pulsa y mantén presionado» (un toque) o
///     «Mantén un poco más».
///   · Toda salida del dedo corta por un solo camino (`Sostener.salir`): soltar, cancelar, perder el dedo, cerrar la Cámara o
///     irse la app. La pantalla deja de contar al soltar y el Moment se corta donde se soltó.
///   · **Marcador del Moment** (Juan eligió A el 16-dic-2026, Pregunta 1): mientras graba, apretar más fuerte deja una marca y la
///     revisión abre centrada en ella. Los iPhone desde 2019 no sienten la fuerza (sin 3D Touch): se mide el dedo que se
///     aplasta (UITouch.majorRadius sube ≥ 35 % y se sostiene ≥ 80 ms). La fuerza real solo si el aparato la da.
///   · Los botones de volumen hacen lo mismo que el dedo: apretar graba, soltar para. Con el dedo grabando, un volumen marca.
enum ObturadorReglas {

    // MARK: - Mantener para grabar

    /// Lo más que dura un Moment (el anillo se llena en este tiempo).
    static let maximo = MomentsReglas.segundos
    /// **Presión mínima** (Juan, 16-dic-2026: «Debe haber una presión mínima de tiempo para el botón moment para no tener
    /// videos que no sirven»): un Moment sostenido menos que esto no se guarda. Este es el único lugar del número: para
    /// cambiarlo, cambia solo esta línea (el tope sigue en `maximo`, 5 s).
    static let minimo = 1.0
    /// Menos que esto ni siquiera fue mantener (un toque): la instrucción es la de siempre, no «un poco más».
    static let toqueCorto = 0.35
    /// Lo que se ve tras un toque.
    static let pulsaYManten = "Pulsa y mantén presionado"
    /// Lo que se ve si se mantuvo, pero menos que el mínimo (amable: casi lo logra).
    static let mantenMas = "Mantén un poco más"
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

    /// ¿Alcanzó la presión mínima? (con un pelo de holgura: justo 1,0 s cuenta).
    static func alcanzaMinimo(_ segundos: Double) -> Bool { segundos >= minimo - 1e-9 }

    /// Lo que queda grabado tras mantener `segundos`: nada si no llegó al mínimo; si no, hasta 5 s.
    static func grabado(apretadoDurante segundos: Double) -> Double {
        alcanzaMinimo(segundos) ? min(maximo, max(0, segundos)) : 0
    }

    /// Al soltar: la toma se tira (no llegó al mínimo) o se revisa.
    enum AlSoltar: Equatable { case tirar, revisar }
    static func alSoltar(_ segundos: Double) -> AlSoltar { alcanzaMinimo(segundos) ? .revisar : .tirar }

    /// Lo que se ve cuando la toma se tira: tras un toque, «Pulsa y mantén presionado»; si mantuvo pero poco, «Mantén un poco
    /// más».
    static func avisoCorto(_ segundos: Double) -> String { esToqueCorto(segundos) ? pulsaYManten : mantenMas }

    // MARK: - Toda salida del dedo corta (Juan, 16-dic-2026: «dejé presionado. Al momento que solté, siguió contando»)

    /// Por dónde puede terminar un Moment sostenido. Todas pasan por la misma puerta (`Sostener.salir`) y cortan igual.
    enum Salida: Equatable {
        /// El dedo se levanta (touchesEnded) o el volumen se suelta.
        case soltar
        /// iOS cancela el toque (touchesCancelled) o el volumen (fase cancelled): un gesto del sistema, una llamada.
        case cancelado
        /// El dedo ya no está y nadie avisó: la vista se quitó con el dedo encima o el toque ya terminó sin su aviso.
        case perdido
        /// La Cámara se cierra o se tapa.
        case vistaSeFue
        /// La app se va al fondo.
        case appSeFue

        /// La vista y la app cortan lo que sostenga quien sea; las demás, solo lo de su mano (soltar el volumen no para lo
        /// que sostiene el dedo).
        var deCualquiera: Bool { self == .vistaSeFue || self == .appSeFue }
    }

    /// El Moment sostenido, de apretar a que la cámara termina, con **una sola puerta de salida**. Vive en CamaraEnVivo (hilo
    /// principal); la pantalla cuenta con él (al soltar deja de contar al instante, aunque la cámara tarde en cerrar el
    /// archivo) y el Moment se corta donde se soltó (`Fin.corte`), aunque la cámara haya parado tarde. `t` en segundos de un
    /// mismo reloj (Date.timeIntervalSinceReferenceDate).
    struct Sostener: Equatable {
        enum Estado: Equatable {
            case libre
            case sosteniendo(Mano, desde: Double)
            /// Ya se soltó: la cámara está cerrando el archivo.
            case parando(tirar: Bool)
        }
        enum Accion: Equatable { case grabar, parar(tirar: Bool), nada }
        /// Cómo terminó la toma: si se tira, cuánto de ella sirve (de que la cámara empezó de verdad a que se soltó) y si
        /// llegó a los 5 s con el dedo todavía encima.
        struct Fin: Equatable {
            var tirar: Bool
            var corte: Double?
            var lleno: Bool
        }

        private(set) var estado: Estado = .libre
        private(set) var soltoEn: Double?

        init() {}

        var mano: Mano? { if case .sosteniendo(let m, _) = estado { return m }; return nil }
        var desde: Double? { if case .sosteniendo(_, let d) = estado { return d }; return nil }

        /// Lo que la pantalla cuenta (el anillo, el reloj): solo mientras alguien sostiene, y nunca más de 5 s.
        func cuenta(t: Double) -> Double? {
            guard let d = desde else { return nil }
            return min(ObturadorReglas.maximo, max(0, t - d))
        }

        /// Apretar: graba solo si no hay otro Moment en curso (ni sostenido ni cerrándose).
        mutating func apretar(_ m: Mano, t: Double) -> Accion {
            guard estado == .libre else { return .nada }
            estado = .sosteniendo(m, desde: t)
            soltoEn = nil
            return .grabar
        }

        /// **La única salida.** Soltar, cancelar, perder el dedo, cerrar la Cámara o irse la app: todas cortan aquí, al
        /// instante. Se tira si no llegó a la presión mínima.
        mutating func salir(_ m: Mano?, por s: Salida, t: Double) -> Accion {
            guard case .sosteniendo(let quien, let d) = estado else { return .nada }
            guard s.deCualquiera || m == quien else { return .nada }
            let dura = min(ObturadorReglas.maximo, max(0, t - d))
            let tira = ObturadorReglas.alSoltar(dura) == .tirar
            soltoEn = d + dura
            estado = .parando(tirar: tira)
            return .parar(tirar: tira)
        }

        /// La cámara terminó (soltaron, llegó a los 5 s o iOS la paró). `empezoEn`: cuando la cámara empezó a grabar de verdad.
        mutating func termino(empezoEn: Double?) -> Fin {
            var tira = false, lleno = false
            switch estado {
            case .parando(let x): tira = x
            case .sosteniendo: lleno = true
            case .libre: break
            }
            var corte: Double?
            if let e = empezoEn, let s = soltoEn { corte = min(ObturadorReglas.maximo, max(0, s - e)) }
            estado = .libre
            soltoEn = nil
            return Fin(tirar: tira, corte: corte, lleno: lleno)
        }
    }

    /// La parada de la cámara, en su cola: el «para» nunca se pierde, llegue antes o después de que la cámara empiece de
    /// verdad. Antes se miraba AVCaptureMovieFileOutput.isRecording, que ya dice true en cuanto se pide grabar: si se soltaba
    /// mientras la cámara a 240 cuadros todavía arrancaba, el stop llegaba a una grabación que no había empezado y la cámara
    /// seguía hasta su tope de 5 s (el reloj «siguió contando»). Ahora manda el aviso de la propia cámara (didStartRecording).
    struct Parada: Equatable {
        private(set) var pedida = false
        private(set) var empezo = false
        private(set) var pararPedido = false

        init() {}

        /// Se pidió grabar.
        mutating func grabar() { self = Parada(); pedida = true }
        /// Soltar: true si hay que parar ya (la cámara ya graba de verdad); si todavía no empezó, queda pedido.
        mutating func parar() -> Bool {
            guard pedida else { return false }
            pararPedido = true
            return empezo
        }
        /// La cámara avisó que empezó: true si ya habían soltado (se para ahora mismo).
        mutating func empezoDeVerdad() -> Bool {
            guard pedida else { return false }
            empezo = true
            return pararPedido
        }
        /// La cámara cerró el archivo.
        mutating func termino() { self = Parada() }
    }

    /// Si la cámara no cierra el archivo, se le vuelve a pedir cada `esperaParada` segundos, hasta `reintentosParada` veces;
    /// después la pantalla se suelta sola (el obturador nunca se queda tomado).
    static let esperaParada = 0.8
    static let reintentosParada = 2

    /// El Moment que sirve: lo grabado hasta donde se soltó (si se sabe) y nunca más que el archivo.
    static func largoUtil(archivo: Double, corte: Double?) -> Double {
        let a = max(0, archivo)
        guard let c = corte, c > 0.05 else { return a }
        return min(a, c)
    }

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

    // MARK: - Dónde va el obturador (Juan, 16-dic-2026: «La posición del botón debe ser exactamente en el punto que los mapas
    // de calor recomiendan para cada dispositivo en su versión horizontal y vertical»)
    //
    // No hay un estudio propio de mapas de calor (Hub specs/2026-12-13-camara-de-alma/aclaraciones.md: «No hay ningún
    // documento de mapas de calor»). Lo publicado (Steven Hoober, 1.333 personas; «Design for Fingers, Touch, and People»,
    // UXmatters 2017 y A List Apart) dice: en el teléfono lo más fácil y certero es el centro y justo debajo; con una mano,
    // el pulgar vive en la mitad de abajo, al centro, y las esquinas de arriba y de abajo son lejanas. En la tableta, y en el
    // teléfono de lado, se sostiene por los costados: los pulgares viven en los bordes izquierdo y derecho, a media altura;
    // arriba y abajo son zonas hostiles (abajo es la peor). El punto de cada aparato sale de ahí:
    //   · iPhone vertical: al centro, a 80 % de la altura (dentro del tercio de abajo, debajo de la imagen).
    //   · iPhone horizontal, iPad vertical e iPad horizontal: en el borde derecho (la mano diestra), a media altura.

    /// El aparato (el iPad tiene su propio punto: se sostiene por los costados también en vertical).
    enum Aparato: Equatable { case iphone, ipad }
    /// Abajo al centro (iPhone vertical) o en el borde derecho a media altura (lo demás).
    enum Lado: Equatable { case abajoAlCentro, derechaAlMedio }

    /// Lo que mide el obturador y el botón Momento mágico (puntos).
    static let lado = 92.0
    static let ladoMagico = 44.0
    /// El aire entre los dos.
    static let separacionMagico = 6.0
    /// Juan: «abajo a la derecha. (Posición 4:30 pm si el botón del obturador fuese un reloj)».
    static let horaMagico = 4.5
    /// El centro del obturador en el iPhone vertical: fracción de la altura del área útil, de arriba hacia abajo.
    static let alturaVertical = 0.80
    /// En el borde derecho: a media altura.
    static let alturaLado = 0.5
    /// Debajo del obturador, en vertical, siempre cabe el Momento mágico y la línea de cómo se usa.
    static let lineaAbajo = 30.0
    /// La columna derecha (horizontal y iPad): su ancho y su margen con el borde de la pantalla. En ella solo van el obturador,
    /// el Momento mágico y la última toma (la X sube a la placa de arriba, para que quepan en el iPhone de lado).
    static let columnaDerecha = 140.0
    static let margenDerecho = 8.0
    /// Lo alto de la placa de arriba (perillas con su nombre y su valor) y lo que ocupa abajo la última toma con su número.
    static let placaArriba = 96.0
    static let ultimaAbajo = 6.0 + 10 + 56 + 6

    /// El ángulo de una hora del reloj, en grados desde las 12, en el sentido de las agujas.
    static func anguloReloj(hora: Double) -> Double { hora.truncatingRemainder(dividingBy: 12) / 12 * 360 }

    /// Dónde queda el centro del Momento mágico respecto al del obturador (x a la derecha, y hacia abajo): a las 4:30,
    /// pegado al anillo.
    static func desplazamientoMagico() -> (x: Double, y: Double) {
        let a = anguloReloj(hora: horaMagico) * Double.pi / 180
        let r = lado / 2 + separacionMagico + ladoMagico / 2
        return (r * sin(a), -r * cos(a))
    }

    /// Lo que el Momento mágico sobresale del obturador hacia la derecha y hacia abajo.
    static var sobresaleMagico: Double { desplazamientoMagico().x + ladoMagico / 2 - lado / 2 }

    /// Lo que necesita debajo el obturador en vertical (desde su borde): el Momento mágico y la línea.
    static var abajoMinimo: Double { sobresaleMagico + 4 + lineaAbajo }

    struct Lugar: Equatable {
        var lado: Lado
        /// El centro del obturador, en puntos del área útil (de arriba a la izquierda).
        var x: Double
        var y: Double
    }

    /// El punto del obturador para un área útil de `ancho` × `alto`.
    static func lugar(ancho: Double, alto: Double, aparato: Aparato) -> Lugar {
        if aparato == .iphone && alto >= ancho {
            let y = min(alto * alturaVertical, alto - lado / 2 - abajoMinimo)
            return Lugar(lado: .abajoAlCentro, x: ancho / 2, y: y)
        }
        // La columna derecha: el obturador y su Momento mágico caben juntos sin pasar el borde.
        let x = ancho - margenDerecho - 4 - (desplazamientoMagico().x + ladoMagico / 2)
        // A media altura; si la placa de arriba no deja, lo justo debajo de ella.
        let y = max(alto * alturaLado, placaArriba + 16 + lado / 2)
        return Lugar(lado: .derechaAlMedio, x: x, y: y)
    }

    /// Un rectángulo (centro y tamaño) para revisar que nada se tape.
    struct Caja: Equatable {
        var x: Double, y: Double, ancho: Double, alto: Double
        var minX: Double { x - ancho / 2 }
        var maxX: Double { x + ancho / 2 }
        var minY: Double { y - alto / 2 }
        var maxY: Double { y + alto / 2 }
        func toca(_ o: Caja) -> Bool { minX < o.maxX && o.minX < maxX && minY < o.maxY && o.minY < maxY }
        func dentro(ancho w: Double, alto h: Double) -> Bool { minX >= 0 && minY >= 0 && maxX <= w && maxY <= h }
        /// Dos botones redondos (su caja es el círculo de adentro) no se tocan.
        func separadoRedondo(_ o: Caja) -> Bool {
            let dx = x - o.x, dy = y - o.y
            return (dx * dx + dy * dy).squareRoot() >= (min(ancho, alto) + min(o.ancho, o.alto)) / 2 - 1e-9
        }
    }

    static func cajaObturador(_ l: Lugar) -> Caja { Caja(x: l.x, y: l.y, ancho: lado, alto: lado) }
    static func cajaMagico(_ l: Lugar) -> Caja {
        let d = desplazamientoMagico()
        return Caja(x: l.x + d.x, y: l.y + d.y, ancho: ladoMagico, alto: ladoMagico)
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
